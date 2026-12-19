//+------------------------------------------------------------------+
//|                                          MAPO_UTBot_Robot.mq5     |
//|   EA de confluencia: seta do UT Bot + confirmacao no histograma   |
//|   MAPO [LuxAlgo]. Painel completo + modo automatico.             |
//+------------------------------------------------------------------+
//  COMPRA = seta compra (buffer 7) na barra fechada + MAPO > nivel
//  VENDA  = seta venda  (buffer 8) na barra fechada + MAPO <= nivel
//
//  AGORA COM: trailing (start/dist/step), breakeven, cooldown,
//  limites diarios (DD %/ meta %), validacao de margem, spread,
//  painel com equity/flutuante/DD/dia/spread/posicao/sinal.
//+------------------------------------------------------------------+
#property copyright "EA de confluencia MAPO + UT Bot"
#property version   "1.20"
#property description "Seta UT Bot + histograma MAPO. Trailing, breakeven, cooldown, limites diarios."

#include <Trade\Trade.mqh>

#define OBJ_PREFIX "MAPOUT_"

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input group "========== OPERACAO =========="
input double InpVolume          = 0.01;      // Volume (lotes)
input ulong  InpMagic           = 20261122;  // Magic number
input int    InpSlippage        = 20;        // Desvio maximo (pontos)
input bool   InpAutoStart       = true;      // Iniciar em modo automatico
input bool   InpRequireHisto    = true;      // Exigir confirmacao do histograma
input bool   InpCloseOnOpposite = true;      // Fechar no sinal contrario
input bool   InpOneTradePerBar  = true;      // Uma entrada por barra
input int    InpCooldownSec     = 60;        // Intervalo minimo entre entradas (s)
input int    InpMaxSpreadPoints = 0;         // Spread maximo em pontos (0 = off)

input group "========== STOP LOSS / TAKE PROFIT =========="
input bool   InpUseUtTrailAsSL  = true;      // Usar trailing do UT Bot como SL
input int    InpSLPoints        = 500;       // SL fixo em pontos (fallback)
input int    InpTPPoints        = 0;         // TP em pontos (0 = sem TP)

input group "========== TRAILING STOP =========="
input bool   InpUseTrailing     = true;      // Usar trailing stop
input int    InpTrailStart      = 300;       // Inicia apos X pontos de lucro
input int    InpTrailDist       = 200;       // Distancia do trailing (pontos)
input int    InpTrailStep       = 50;        // Passo minimo para mover (pontos)

input group "========== BREAKEVEN =========="
input bool   InpUseBreakEven    = true;      // Usar breakeven
input int    InpBETrigger       = 200;       // Lucro para acionar (pontos)
input int    InpBEOffset        = 20;        // Offset acima do preco de entrada

input group "========== LIMITES DIARIOS =========="
input double InpDailyLossPct    = 3.5;       // Perda maxima do dia (%)
input double InpDailyProfitPct  = 5.0;       // Meta de lucro do dia (%)
input bool   InpCloseAtLimit    = true;      // Fechar tudo ao bater o limite

input group "========== MAPO [LuxAlgo] =========="
input int                InpMapoMin        = 5;           // Minimum Length
input int                InpMapoMax        = 100;         // Maximum Length
input int                InpMapoSmooth     = 3;           // Smoothing
input bool               InpMapoNormalized = true;        // Normalized
input ENUM_APPLIED_PRICE InpMapoSource     = PRICE_CLOSE; // Applied Price

input group "========== UT BOT =========="
input double InpUtKey          = 3.0;          // UT: Key
input int    InpUtAtrPeriod    = 1;            // UT: ATR Period
input bool   InpUtHeikinAshi   = false;        // UT: Heikin Ashi
input int    InpUtHmaPeriod    = 31;           // UT: Hull MA Period
input string InpUtOrbSession   = "1010-1015";  // UT: ORB Session
input int    InpUtOrbMaxMinutes= 5;            // UT: ORB minutes

input group "========== PAINEL =========="
input bool   InpShowPanel      = true;         // Mostrar painel
input int    InpPanelX         = 12;           // Painel X
input int    InpPanelY         = 22;           // Painel Y

//+------------------------------------------------------------------+
//| Estado                                                           |
//+------------------------------------------------------------------+
CTrade   trade;
int      hMapo = INVALID_HANDLE;
int      hUt   = INVALID_HANDLE;
bool     gAuto = false;
bool     gPaused = false;
bool     gStopped = false;
datetime gLastBar = 0;
datetime gLastTrade = 0;
datetime gLastPanel = 0;
int      gDayKey = -1;
double   gDayStartEquity = 0.0;
double   gPeakEquity = 0.0;
double   gSpreadPts = 0.0;
string   gPosTxt = "-";
string   gSigTxt = "-";

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
double Pt() { return SymbolInfoDouble(_Symbol, SYMBOL_POINT); }
int    Dg() { return (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS); }

double AlignPrice(const double price)
{
   const double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0.0)
      return NormalizeDouble(price, Dg());
   return NormalizeDouble(MathRound(price / tick) * tick, Dg());
}

double NormalizeVolume(const double volume)
{
   const double vmin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   const double vmax  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   const double vstep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(vstep <= 0.0)
      return 0.0;
   double v = MathFloor(volume / vstep + 1e-8) * vstep;
   if(v < vmin) v = vmin;
   if(v > vmax) v = vmax;
   int digits = 2;
   if(vstep >= 1.0)       digits = 0;
   else if(vstep >= 0.1)  digits = 1;
   else if(vstep >= 0.01) digits = 2;
   else                   digits = 3;
   return NormalizeDouble(v, digits);
}

int DayKey(const datetime t)
{
   MqlDateTime d;
   TimeToStruct(t, d);
   return d.year * 10000 + d.mon * 100 + d.day;
}

bool TradingAllowed(string &err)
{
   err = "";
   if(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) == 0) { err = "AutoTrading do terminal desligado"; return false; }
   if(MQLInfoInteger(MQL_TRADE_ALLOWED) == 0)           { err = "trading nao permitido para o EA"; return false; }
   if(AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) == 0)   { err = "conta sem permissao de trading"; return false; }
   if(AccountInfoInteger(ACCOUNT_TRADE_EXPERT) == 0)    { err = "conta sem permissao para EAs"; return false; }
   return true;
}

double CurrentSpreadPoints()
{
   return (SymbolInfoDouble(_Symbol, SYMBOL_ASK) -
           SymbolInfoDouble(_Symbol, SYMBOL_BID)) / Pt();
}

//+------------------------------------------------------------------+
//| Posicao do EA                                                    |
//+------------------------------------------------------------------+
bool CurrentPosition(int &dir, ulong &ticket)
{
   dir = 0;
   ticket = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong t = PositionGetTicket(i);
      if(t == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;
      dir = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      ticket = t;
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Sinais                                                           |
//+------------------------------------------------------------------+
bool GetSignals(int &dir, string &why)
{
   dir = 0;
   why = "";
   if(hMapo == INVALID_HANDLE || hUt == INVALID_HANDLE)
   { why = "handles invalidos"; return false; }
   if(BarsCalculated(hMapo) < 3 || BarsCalculated(hUt) < 3)
   { why = "indicadores calculando"; return false; }

   double buy[2], sell[2], per[2];
   if(CopyBuffer(hUt, 7, 0, 2, buy) < 2)   { why = "buffer 7"; return false; }
   if(CopyBuffer(hUt, 8, 0, 2, sell) < 2)  { why = "buffer 8"; return false; }
   if(CopyBuffer(hMapo, 1, 0, 2, per) < 2) { why = "buffer 1"; return false; }

   const bool arrowBuy  = (buy[1]  != EMPTY_VALUE && buy[1]  != 0.0);
   const bool arrowSell = (sell[1] != EMPTY_VALUE && sell[1] != 0.0);

   const double lvl = InpMapoNormalized ? 50.0
                                        : ((double)(InpMapoMax + InpMapoMin + 1) / 2.0);
   const bool histoOk = (per[1] != EMPTY_VALUE);

   if(arrowBuy && (!InpRequireHisto || (histoOk && per[1] > lvl)))
   {
      dir = 1;
      return true;
   }
   if(arrowSell && (!InpRequireHisto || (histoOk && per[1] <= lvl)))
   {
      dir = -1;
      return true;
   }
   return true;
}

//+------------------------------------------------------------------+
//| Stops                                                            |
//+------------------------------------------------------------------+
void CalcStops(const int dir, double &sl, double &tp)
{
   sl = 0.0;
   tp = 0.0;
   const double point = Pt();
   const double entry = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                                  : SymbolInfoDouble(_Symbol, SYMBOL_BID);

   if(InpUseUtTrailAsSL && hUt != INVALID_HANDLE)
   {
      double trail[2];
      if(CopyBuffer(hUt, 11, 0, 2, trail) >= 2 && trail[1] != EMPTY_VALUE)
      {
         const double t = trail[1];
         if(dir > 0 && t < entry) sl = t;
         if(dir < 0 && t > entry) sl = t;
      }
   }
   if(sl == 0.0 && InpSLPoints > 0)
      sl = (dir > 0) ? entry - InpSLPoints * point : entry + InpSLPoints * point;
   if(InpTPPoints > 0)
      tp = (dir > 0) ? entry + InpTPPoints * point : entry - InpTPPoints * point;

   const double minD = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * point;
   if(dir > 0)
   {
      if(sl > 0.0 && (entry - sl) < minD) sl = entry - minD;
      if(tp > 0.0 && (tp - entry) < minD) tp = entry + minD;
   }
   else
   {
      if(sl > 0.0 && (sl - entry) < minD) sl = entry + minD;
      if(tp > 0.0 && (entry - tp) < minD) tp = entry - minD;
   }
   if(sl > 0.0) sl = AlignPrice(sl);
   if(tp > 0.0) tp = AlignPrice(tp);
}

//+------------------------------------------------------------------+
//| Entrada                                                          |
//+------------------------------------------------------------------+
bool ExecuteEntry(const int dir, const bool manual)
{
   string err;
   if(!TradingAllowed(err))
   {
      Print("Entrada bloqueada: ", err);
      return false;
   }
   if(InpMaxSpreadPoints > 0 && CurrentSpreadPoints() > InpMaxSpreadPoints)
   {
      Print("Entrada bloqueada: spread acima do limite.");
      return false;
   }
   if(!manual)
   {
      if(!gAuto || gPaused || gStopped) return false;
      if(InpCooldownSec > 0 && (TimeCurrent() - gLastTrade) < InpCooldownSec) return false;
   }

   int   curDir = 0;
   ulong curTicket = 0;
   if(CurrentPosition(curDir, curTicket))
   {
      if(curDir == dir)
      {
         Print("Ja existe posicao no mesmo sentido #", curTicket);
         return false;
      }
      if(!InpCloseOnOpposite)
      {
         Print("Posicao oposta #", curTicket, " e InpCloseOnOpposite=false.");
         return false;
      }
      if(!trade.PositionClose(curTicket, (ulong)InpSlippage))
      {
         Print("Falha ao fechar #", curTicket, " / ", trade.ResultRetcodeDescription());
         return false;
      }
   }

   const double vol = NormalizeVolume(InpVolume);
   if(vol <= 0.0) { Print("Volume invalido."); return false; }

   const double price = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                                  : SymbolInfoDouble(_Symbol, SYMBOL_BID);

   double margin = 0.0;
   if(!OrderCalcMargin(dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL,
                       _Symbol, vol, price, margin))
   {
      Print("OrderCalcMargin falhou. erro=", GetLastError());
      return false;
   }
   if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
   {
      Print("Margem insuficiente. necessario=", DoubleToString(margin, 2));
      return false;
   }

   double sl = 0.0, tp = 0.0;
   CalcStops(dir, sl, tp);
   if(sl == 0.0)
      Print("AVISO: entrada sem Stop Loss.");

   const string cmt = manual ? "MAPOUT_MAN" : "MAPOUT_AUTO";
   const bool ok = (dir > 0) ? trade.Buy(vol, _Symbol, 0.0, sl, tp, cmt)
                             : trade.Sell(vol, _Symbol, 0.0, sl, tp, cmt);

   const uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED &&
              rc != TRADE_RETCODE_DONE_PARTIAL))
   {
      Print("Ordem recusada retcode=", rc, " / ", trade.ResultRetcodeDescription());
      return false;
   }

   gLastTrade = TimeCurrent();
   Print((manual ? "Entrada MANUAL " : "Entrada AUTO "), (dir > 0 ? "COMPRA" : "VENDA"),
         " vol=", DoubleToString(vol, 2),
         " SL=", DoubleToString(sl, Dg()),
         " TP=", DoubleToString(tp, Dg()));
   return true;
}

void CloseAllEaPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong t = PositionGetTicket(i);
      if(t == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;
      if(!trade.PositionClose(t, (ulong)InpSlippage))
         Print("Falha ao fechar #", t, " / ", trade.ResultRetcodeDescription());
   }
}

//+------------------------------------------------------------------+
//| Trailing + Breakeven                                             |
//+------------------------------------------------------------------+
void ManageTrailingBreakEven()
{
   const double point = Pt();
   const double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   const double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   const double minD = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * point;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong t = PositionGetTicket(i);
      if(t == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      const long   type = PositionGetInteger(POSITION_TYPE);
      const double open = PositionGetDouble(POSITION_PRICE_OPEN);
      const double tp   = PositionGetDouble(POSITION_TP);
      const double oldSL= PositionGetDouble(POSITION_SL);
      double newSL = oldSL;

      if(type == POSITION_TYPE_BUY)
      {
         const double gain = (bid - open) / point;

         //--- breakeven
         if(InpUseBreakEven && gain >= InpBETrigger)
         {
            const double be = AlignPrice(open + InpBEOffset * point);
            if(be > newSL + point * 0.5 && (bid - be) >= minD)
               newSL = be;
         }
         //--- trailing
         if(InpUseTrailing && gain >= InpTrailStart)
         {
            double sl = AlignPrice(bid - InpTrailDist * point);
            if((bid - sl) < minD)
               sl = AlignPrice(bid - minD);
            if(sl > newSL + InpTrailStep * point)
               newSL = sl;
         }
      }
      else
      {
         const double gain = (open - ask) / point;

         if(InpUseBreakEven && gain >= InpBETrigger)
         {
            const double be = AlignPrice(open - InpBEOffset * point);
            if((newSL == 0.0 || be < newSL - point * 0.5) && (be - ask) >= minD)
               newSL = be;
         }
         if(InpUseTrailing && gain >= InpTrailStart)
         {
            double sl = AlignPrice(ask + InpTrailDist * point);
            if((sl - ask) < minD)
               sl = AlignPrice(ask + minD);
            if(newSL == 0.0 || sl < newSL - InpTrailStep * point)
               newSL = sl;
         }
      }

      if(newSL != oldSL && newSL > 0.0)
      {
         if(!trade.PositionModify(t, newSL, tp))
            Print("SL nao modificado #", t, " / ", trade.ResultRetcodeDescription());
      }
   }
}

//+------------------------------------------------------------------+
//| Limites diarios                                                  |
//+------------------------------------------------------------------+
bool DailyGuard()
{
   const int key = DayKey(TimeCurrent());
   if(key != gDayKey)
   {
      gDayKey = key;
      gDayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      gPaused = false;
   }
   const double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq > gPeakEquity)
      gPeakEquity = eq;

   if(gDayStartEquity <= 0.0)
      return true;

   const double change = (eq - gDayStartEquity) / gDayStartEquity * 100.0;
   const bool lossHit = (InpDailyLossPct > 0.0 && change <= -InpDailyLossPct);
   const bool profitHit = (InpDailyProfitPct > 0.0 && change >= InpDailyProfitPct);

   if(lossHit || profitHit)
   {
      if(!gPaused)
      {
         gPaused = true;
         Print("Limite diario atingido (", DoubleToString(change, 2), "%). Pausando.");
         if(InpCloseAtLimit)
            CloseAllEaPositions();
      }
      return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| Painel                                                           |
//+------------------------------------------------------------------+
bool MakeLabel(const string name, const string text, const int x, const int y,
               const color clr, const int size)
{
   if(ObjectFind(0, name) < 0)
      if(!ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0))
         return false;
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, size);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   return true;
}

bool MakeButton(const string name, const string text, const int x, const int y,
                const int w, const int h, const color bg)
{
   if(ObjectFind(0, name) < 0)
      if(!ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0))
         return false;
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_STATE, false);
   return true;
}

void BuildPanel()
{
   if(!InpShowPanel)
      return;

   const int x = InpPanelX, y = InpPanelY, w = 110, h = 24, gap = 6;

   MakeLabel(OBJ_PREFIX + "TTL", "MAPO + UT BOT", x, y, clrWhite, 10);

   MakeButton(OBJ_PREFIX + "BUY",  "COMPRAR", x, y + 20, w, h, clrForestGreen);
   MakeButton(OBJ_PREFIX + "SELL", "VENDER", x + w + gap, y + 20, w, h, clrFireBrick);
   MakeButton(OBJ_PREFIX + "CLOSE", "FECHAR", x, y + 20 + h + gap, w, h, clrDimGray);
   MakeButton(OBJ_PREFIX + "AUTO", "AUTO ON", x + w + gap, y + 20 + h + gap, w, h, clrDarkSlateGray);
   MakeButton(OBJ_PREFIX + "PAUSE", "PAUSAR", x, y + 20 + 2 * (h + gap), w, h, clrDarkSlateGray);

   ChartRedraw();
}

void UpdatePanel()
{
   if(!InpShowPanel)
      return;
   if(TimeCurrent() == gLastPanel)
      return;
   gLastPanel = TimeCurrent();

   const int x = InpPanelX, y = InpPanelY;
   const int lineY = y + 20 + 3 * (24 + 6) + 6;

   const double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   const double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   const double flt = AccountInfoDouble(ACCOUNT_PROFIT);
   const double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   const double ddBal = (bal > 0.0) ? (bal - eq) / bal * 100.0 : 0.0;
   const double ddPeak = (gPeakEquity > 0.0) ? (gPeakEquity - eq) / gPeakEquity * 100.0 : 0.0;
   const double daily = (gDayStartEquity > 0.0)
                        ? (eq - gDayStartEquity) / gDayStartEquity * 100.0 : 0.0;

   int dir = 0;
   ulong ticket = 0;
   if(CurrentPosition(dir, ticket))
   {
      const double profit = PositionGetDouble(POSITION_PROFIT);
      const double sl = PositionGetDouble(POSITION_SL);
      const double tp = PositionGetDouble(POSITION_TP);
      gPosTxt = (dir > 0 ? "COMPRA" : "VENDA") + " #" + (string)ticket +
                "  P/L " + DoubleToString(profit, 2) +
                "  SL " + DoubleToString(sl, Dg()) +
                "  TP " + DoubleToString(tp, Dg());
   }
   else
      gPosTxt = "Sem posicao";

   int sdir = 0;
   string why = "";
   if(GetSignals(sdir, why))
      gSigTxt = (sdir > 0) ? "Sinal: COMPRA" : ((sdir < 0) ? "Sinal: VENDA" : "Sinal: neutro");
   else
      gSigTxt = "Sinal: " + why;

   const string mode = gStopped ? "STOP TOTAL" : (gPaused ? "PAUSADO"
                       : (gAuto ? "AUTO ON" : "AUTO OFF"));

   MakeLabel(OBJ_PREFIX + "L1", "Balance " + DoubleToString(bal, 2) +
             "   Equity " + DoubleToString(eq, 2), x, lineY, clrWhite, 9);
   MakeLabel(OBJ_PREFIX + "L2", "Flutuante " + DoubleToString(flt, 2) +
             "   Margem livre " + DoubleToString(freeMargin, 2),
             x, lineY + 16, (flt >= 0.0 ? clrLime : clrTomato), 9);
   MakeLabel(OBJ_PREFIX + "L3", "DD " + DoubleToString(ddBal, 2) + "%" +
             "   DD pico " + DoubleToString(ddPeak, 2) + "%" +
             "   Dia " + DoubleToString(daily, 2) + "%",
             x, lineY + 32, (daily >= 0.0 ? clrLime : clrTomato), 9);
   MakeLabel(OBJ_PREFIX + "L4", "Spread " + DoubleToString(gSpreadPts, 0) +
             " pts   Modo " + mode, x, lineY + 48,
             (gStopped ? clrTomato : (gPaused ? clrOrange : clrLime)), 9);
   MakeLabel(OBJ_PREFIX + "L5", gSigTxt, x, lineY + 64, clrSilver, 9);
   MakeLabel(OBJ_PREFIX + "L6", gPosTxt, x, lineY + 80, clrWhite, 9);

   ObjectSetString(0, OBJ_PREFIX + "AUTO", OBJPROP_TEXT, gAuto ? "AUTO ON" : "AUTO OFF");
   ObjectSetInteger(0, OBJ_PREFIX + "AUTO", OBJPROP_BGCOLOR,
                    gAuto ? clrForestGreen : clrDarkSlateGray);
   ObjectSetString(0, OBJ_PREFIX + "PAUSE", OBJPROP_TEXT, gPaused ? "RETOMAR" : "PAUSAR");

   ChartRedraw();
}

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpMapoMin < 1 || InpMapoMax < InpMapoMin || InpMapoSmooth < 1 ||
      InpUtAtrPeriod < 1 || InpUtKey <= 0.0 || InpVolume <= 0.0)
   {
      Print("Parametros invalidos.");
      return(INIT_PARAMETERS_INCORRECT);
   }

   hMapo = iCustom(_Symbol, _Period, "MAPO_LuxAlgo",
                   InpMapoMin, InpMapoMax, InpMapoSmooth, InpMapoNormalized,
                   InpMapoSource, clrTeal, clrRed, clrDodgerBlue);
   if(hMapo == INVALID_HANDLE)
   {
      Print("Falha no handle MAPO_LuxAlgo. Compile o indicador.");
      return(INIT_FAILED);
   }

   hUt = iCustom(_Symbol, _Period, "UT_HMA_ORB",
                 InpUtKey, InpUtAtrPeriod, InpUtHeikinAshi, InpUtHmaPeriod,
                 true, true, InpUtOrbSession, InpUtOrbMaxMinutes,
                 clrLime, clrRed, clrGreen, clrRed, clrGreen, clrRed);
   if(hUt == INVALID_HANDLE)
   {
      Print("Falha no handle UT_HMA_ORB. Compile o indicador.");
      return(INIT_FAILED);
   }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints((ulong)InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetMarginMode();
   trade.LogLevel(LOG_LEVEL_ERRORS);

   gAuto    = InpAutoStart;
   gPaused  = false;
   gStopped = false;
   gLastBar = 0;
   gLastTrade = 0;
   gLastPanel = 0;
   gDayKey = DayKey(TimeCurrent());
   gDayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   gPeakEquity = gDayStartEquity;

   if(!InpUseUtTrailAsSL && InpSLPoints <= 0)
      Print("AVISO: sem Stop Loss configurado.");

   BuildPanel();
   UpdatePanel();
   Print("MAPO_UTBot_Robot iniciado | ", _Symbol, " | AUTO=", gAuto ? "ON" : "OFF");
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| OnDeinit                                                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(hMapo != INVALID_HANDLE) { IndicatorRelease(hMapo); hMapo = INVALID_HANDLE; }
   if(hUt   != INVALID_HANDLE) { IndicatorRelease(hUt);   hUt   = INVALID_HANDLE; }
   ObjectsDeleteAll(0, OBJ_PREFIX);
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| OnTick                                                           |
//+------------------------------------------------------------------+
void OnTick()
{
   gSpreadPts = CurrentSpreadPoints();
   ManageTrailingBreakEven();
   DailyGuard();
   UpdatePanel();

   const datetime barTime = iTime(_Symbol, _Period, 0);
   if(barTime == gLastBar)
      return;

   int dir = 0;
   string why = "";
   if(!GetSignals(dir, why))
      return;

   gLastBar = barTime;

   if(!gAuto || gPaused || gStopped || dir == 0)
      return;
   if(InpOneTradePerBar && TimeCurrent() - gLastTrade < PeriodSeconds(_Period))
      return;

   ExecuteEntry(dir, false);
}

//+------------------------------------------------------------------+
//| OnChartEvent                                                     |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK)
      return;
   if(StringFind(sparam, OBJ_PREFIX) != 0)
      return;

   if(sparam == OBJ_PREFIX + "BUY")
      ExecuteEntry(1, true);
   else if(sparam == OBJ_PREFIX + "SELL")
      ExecuteEntry(-1, true);
   else if(sparam == OBJ_PREFIX + "CLOSE")
      CloseAllEaPositions();
   else if(sparam == OBJ_PREFIX + "PAUSE")
      gPaused = !gPaused;
   else if(sparam == OBJ_PREFIX + "AUTO")
   {
      if(!gStopped)
         gAuto = !gAuto;
   }

   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   UpdatePanel();
   ChartRedraw();
}
//+------------------------------------------------------------------+
