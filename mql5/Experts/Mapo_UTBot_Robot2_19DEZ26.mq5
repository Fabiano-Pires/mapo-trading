//+------------------------------------------------------------------+
//|                                      MAPO_UTBot_Robot_V2.mq5     |
//|   EA Completo: MAPO + UT Bot + RadarX MTF + ALMA + Calculadora   |
//|   Modos: MARKET / LIMIT / STOP / STOP LIMIT                      |
//|   SL: ALMA / UT Trail / Manual   TP: US$ / % / Pontos            |
//|   Desenvolvido para MERCADO REAL (com validacoes de seguranca)   |
//+------------------------------------------------------------------+
#property copyright "EA de confluencia MAPO + UT Bot + RadarX"
#property version   "2.00"
#property description "Robo completo: painel editavel, todos os modos de ordem, TP em US$/%/pontos, SL por ALMA/UT/Manual, trailing e breakeven."

#include <Trade\Trade.mqh>

#define OBJ_PREFIX "MAPOUT2_"

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input group "========== OPERACAO =========="
input double InpVolume          = 0.01;      // Volume padrao (lotes)
input ulong  InpMagic           = 20261122;  // Magic number
input int    InpSlippage        = 20;        // Desvio maximo (pontos)
input bool   InpAutoStart       = true;      // Iniciar em modo automatico
input bool   InpRequireHisto    = true;      // Exigir confirmacao do histograma
input bool   InpCloseOnOpposite = true;      // Fechar no sinal contrario
input bool   InpOneTradePerBar  = true;      // Uma entrada por barra
input int    InpCooldownSec     = 60;        // Intervalo minimo entre entradas (s)
input int    InpMaxSpreadPoints = 0;         // Spread maximo em pontos (0 = off)

input group "========== RADARX (CONFLUENCIA MTF) =========="
input bool   InpUsarRadarX      = true;      // Exigir confluencia do RadarX
input string InpRadarPrefix     = "RADARX_"; // Prefixo das variaveis globais
input bool   InpRadarUsarAlma   = true;      // Usar ALMA Stop do RadarX como SL

input group "========== STOP LOSS / TAKE PROFIT =========="
input bool   InpUseUtTrailAsSL  = true;      // Usar trailing do UT Bot como SL
input int    InpSLPoints        = 500;       // SL fixo em pontos (fallback)
input int    InpTPPoints        = 0;         // TP em pontos (se nao usar US$ ou %)
input bool   InpUseAlmaSL       = true;      // Usar ALMA Stop como SL (prioritario)
input double InpAlmaSlBufPts    = 5.0;       // Folga do ALMA Stop em pontos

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
input int                InpMapoMin        = 5;
input int                InpMapoMax        = 100;
input int                InpMapoSmooth     = 3;
input bool               InpMapoNormalized = true;
input ENUM_APPLIED_PRICE InpMapoSource     = PRICE_CLOSE;

input group "========== UT BOT =========="
input double InpUtKey          = 3.0;
input int    InpUtAtrPeriod    = 1;
input bool   InpUtHeikinAshi   = false;
input int    InpUtHmaPeriod    = 31;
input string InpUtOrbSession   = "1010-1015";
input int    InpUtOrbMaxMinutes= 5;

input group "========== PAINEL =========="
input bool   InpShowPanel      = true;
input int    InpPanelX         = 12;
input int    InpPanelY         = 22;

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

//--- Variavel de estado do trailing (substitui InpUseTrailing no clique)
bool     gUseTrailing = true;

enum ENUM_ORDER_MODE { ORD_MARKET, ORD_LIMIT, ORD_STOP, ORD_STOP_LIMIT };
enum ENUM_SL_MODE    { SL_ALMA, SL_UT, SL_MANUAL };
enum ENUM_TP_MODE    { TP_USD, TP_PCT, TP_POINTS };

ENUM_ORDER_MODE gOrderMode = ORD_MARKET;
ENUM_SL_MODE    gSlMode    = SL_ALMA;
ENUM_TP_MODE    gTpMode    = TP_USD;

double gPanelLote       = 0.01;
double gPanelPrice      = 0.0;
double gPanelTPValue    = 5.0;
int    gPanelSLPoints   = 500;
int    gPanelTrailStart = 300;
int    gPanelTrailDist  = 200;
int    gPanelTrailStep  = 50;

//--- RadarX cache
double gRadarSinal     = 0.0;
double gRadarTfAlvo    = 0.0;
double gRadarPontos    = 0.0;
double gRadarAlvoOk    = 0.0;
double gRadarAlmaStop  = 0.0;
double gRadarAlmaCanal = 0.0;

//--- ALMA nativo
double gAlmaNativaStop = 0.0;

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
double Pt() { return SymbolInfoDouble(_Symbol, SYMBOL_POINT); }
int    Dg() { return (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS); }

double AlignPrice(const double price)
{
   const double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0.0) return NormalizeDouble(price, Dg());
   return NormalizeDouble(MathRound(price / tick) * tick, Dg());
}

double NormalizeVolume(const double volume)
{
   const double vmin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   const double vmax  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   const double vstep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(vstep <= 0.0) return 0.0;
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
   if(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) == 0) { err = "AutoTrading desligado"; return false; }
   if(MQLInfoInteger(MQL_TRADE_ALLOWED) == 0)           { err = "trading nao permitido"; return false; }
   if(AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) == 0)   { err = "conta sem permissao"; return false; }
   if(AccountInfoInteger(ACCOUNT_TRADE_EXPERT) == 0)    { err = "conta sem EA"; return false; }
   return true;
}

double CurrentSpreadPoints()
{
   return (SymbolInfoDouble(_Symbol, SYMBOL_ASK) -
           SymbolInfoDouble(_Symbol, SYMBOL_BID)) / Pt();
}

//+------------------------------------------------------------------+
//| ALMA nativo                                                      |
//+------------------------------------------------------------------+
double AlvoAlma(const double &src[], int length, double offset, int sigma, int index)
{
   double m = MathFloor(offset * (double)(length - 1));
   double s = (double)length / (double)sigma;
   double norm = 0.0, sum = 0.0;
   for(int i = 0; i < length; i++)
   {
      int idx = index + i;
      if(idx >= ArraySize(src)) break;
      double w = MathExp(-1.0 * MathPow((double)i - m, 2.0) / (2.0 * MathPow(s, 2.0)));
      norm += w;
      sum  += src[idx] * w;
   }
   return (norm > 0.0) ? (sum / norm) : EMPTY_VALUE;
}

double LerAlmaAtual(int length, double offset, int sigma)
{
   double closeBuf[];
   ArraySetAsSeries(closeBuf, true);
   int copied = CopyClose(_Symbol, _Period, 0, length + 2, closeBuf);
   if(copied < length + 1) return 0.0;
   double v = AlvoAlma(closeBuf, length, offset, sigma, 1);
   if(v == EMPTY_VALUE || v <= 0.0) return 0.0;
   return v;
}

//+------------------------------------------------------------------+
//| RadarX: leitura das variaveis globais                            |
//+------------------------------------------------------------------+
void UpdateRadarX()
{
   if(!InpUsarRadarX) return;
   if(!GlobalVariableCheck(InpRadarPrefix + "SINAL")) return;
   gRadarSinal     = GlobalVariableGet(InpRadarPrefix + "SINAL");
   gRadarTfAlvo    = GlobalVariableGet(InpRadarPrefix + "TF_ALVO");
   gRadarPontos    = GlobalVariableGet(InpRadarPrefix + "PONTOS");
   gRadarAlvoOk    = GlobalVariableGet(InpRadarPrefix + "ALVO_OK");
   if(GlobalVariableCheck(InpRadarPrefix + "ALMA_STOP"))
      gRadarAlmaStop = GlobalVariableGet(InpRadarPrefix + "ALMA_STOP");
   if(GlobalVariableCheck(InpRadarPrefix + "ALMA_CANAL"))
      gRadarAlmaCanal = GlobalVariableGet(InpRadarPrefix + "ALMA_CANAL");
}

bool RadarXOk(const int dirDesejado)
{
   if(!InpUsarRadarX) return true;
   if(!GlobalVariableCheck(InpRadarPrefix + "ALVO_OK")) return false;
   if(gRadarAlvoOk < 0.5) return false;
   if(dirDesejado > 0 && gRadarSinal <= 0.5) return false;
   if(dirDesejado < 0 && gRadarSinal >= -0.5) return false;
   return true;
}

double GetAlmaStop()
{
   if(InpRadarUsarAlma && gRadarAlmaStop > 0.0) return gRadarAlmaStop;
   if(gAlmaNativaStop > 0.0) return gAlmaNativaStop;
   return 0.0;
}

//+------------------------------------------------------------------+
//| Posicao do EA                                                    |
//+------------------------------------------------------------------+
bool CurrentPosition(int &dir, ulong &ticket)
{
   dir = 0; ticket = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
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
   dir = 0; why = "";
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
      if(!RadarXOk(1)) { why = "RadarX vetou COMPRA"; return true; }
      dir = 1;
      return true;
   }
   if(arrowSell && (!InpRequireHisto || (histoOk && per[1] <= lvl)))
   {
      if(!RadarXOk(-1)) { why = "RadarX vetou VENDA"; return true; }
      dir = -1;
      return true;
   }
   return true;
}

//+------------------------------------------------------------------+
//| TP em pontos segundo o modo                                      |
//+------------------------------------------------------------------+
double CalcTPPoints(const int dir, const double vol)
{
   double pontos = 0.0;
   if(gTpMode == TP_USD)
   {
      double pt = Pt();
      double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double pontoValor = (tickSize > 0.0) ? (tickValue / tickSize) * pt : 0.0;
      if(pontoValor > 0.0 && vol > 0.0)
         pontos = gPanelTPValue / (pontoValor * vol);
   }
   else if(gTpMode == TP_PCT)
   {
      double eq = AccountInfoDouble(ACCOUNT_EQUITY);
      double alvoUSD = eq * (gPanelTPValue / 100.0);
      double pt = Pt();
      double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double pontoValor = (tickSize > 0.0) ? (tickValue / tickSize) * pt : 0.0;
      if(pontoValor > 0.0 && vol > 0.0)
         pontos = alvoUSD / (pontoValor * vol);
   }
   else
      pontos = gPanelTPValue;

   if(pontos < 0.0) pontos = 0.0;
   return pontos;
}

//+------------------------------------------------------------------+
//| Stops                                                            |
//+------------------------------------------------------------------+
void CalcStops(const int dir, const double vol, double &sl, double &tp)
{
   sl = 0.0; tp = 0.0;
   const double point = Pt();
   const double entry = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                                  : SymbolInfoDouble(_Symbol, SYMBOL_BID);

   if(gSlMode == SL_ALMA && InpUseAlmaSL)
   {
      double a = GetAlmaStop();
      if(a > 0.0)
      {
         if(dir > 0 && a < entry) sl = a - InpAlmaSlBufPts * point;
         if(dir < 0 && a > entry) sl = a + InpAlmaSlBufPts * point;
      }
   }
   if(sl == 0.0 && gSlMode == SL_UT && InpUseUtTrailAsSL && hUt != INVALID_HANDLE)
   {
      double trail[2];
      if(CopyBuffer(hUt, 11, 0, 2, trail) >= 2 && trail[1] != EMPTY_VALUE)
      {
         const double t = trail[1];
         if(dir > 0 && t < entry) sl = t;
         if(dir < 0 && t > entry) sl = t;
      }
   }
   if(sl == 0.0 && gSlMode == SL_MANUAL && gPanelSLPoints > 0)
      sl = (dir > 0) ? entry - gPanelSLPoints * point : entry + gPanelSLPoints * point;
   if(sl == 0.0 && InpSLPoints > 0)
      sl = (dir > 0) ? entry - InpSLPoints * point : entry + InpSLPoints * point;

   double tpPts = CalcTPPoints(dir, vol);
   if(tpPts > 0.0)
      tp = (dir > 0) ? entry + tpPts * point : entry - tpPts * point;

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
//| Ordem STOP LIMIT via OrderSend nativo                            |
//+------------------------------------------------------------------+
bool EnviarStopLimit(const int dir, const double vol, const double price,
                     const double sl, const double tp, const string cmt)
{
   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action       = TRADE_ACTION_PENDING;
   req.symbol       = _Symbol;
   req.volume       = vol;
   req.type         = (dir > 0) ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT;
   req.price        = price;
   req.stoplimit    = price;
   req.sl           = sl;
   req.tp           = tp;
   req.deviation    = (ulong)InpSlippage;
   req.magic        = InpMagic;
   req.comment      = cmt;
   req.type_time    = ORDER_TIME_GTC;
   req.type_filling = ORDER_FILLING_RETURN;

   if(!OrderSend(req, res))
   {
      Print("OrderSend STOP LIMIT falhou. retcode=", res.retcode, " / ", res.comment);
      return false;
   }
   return (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED);
}

//+------------------------------------------------------------------+
//| Entrada                                                          |
//+------------------------------------------------------------------+
bool ExecuteEntry(const int dir, const bool manual)
{
   string err;
   if(!TradingAllowed(err)) { Print("Entrada bloqueada: ", err); return false; }
   if(InpMaxSpreadPoints > 0 && CurrentSpreadPoints() > InpMaxSpreadPoints)
   { Print("Entrada bloqueada: spread."); return false; }

   if(!manual)
   {
      if(!gAuto || gPaused || gStopped) return false;
      if(InpCooldownSec > 0 && (TimeCurrent() - gLastTrade) < InpCooldownSec) return false;
   }

   int curDir = 0; ulong curTicket = 0;
   if(CurrentPosition(curDir, curTicket))
   {
      if(curDir == dir) { Print("Ja existe posicao mesmo sentido #", curTicket); return false; }
      if(!InpCloseOnOpposite) { Print("Posicao oposta #", curTicket, " e InpCloseOnOpposite=false."); return false; }
      if(!trade.PositionClose(curTicket, (ulong)InpSlippage))
      { Print("Falha ao fechar #", curTicket, " / ", trade.ResultRetcodeDescription()); return false; }
   }

   const double vol = NormalizeVolume(gPanelLote);
   if(vol <= 0.0) { Print("Volume invalido."); return false; }

   double price = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                            : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(gOrderMode != ORD_MARKET && gPanelPrice > 0.0)
      price = gPanelPrice;

   double margin = 0.0;
   if(!OrderCalcMargin(dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, vol, price, margin))
   { Print("OrderCalcMargin falhou. erro=", GetLastError()); return false; }
   if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
   { Print("Margem insuficiente. necessario=", DoubleToString(margin, 2)); return false; }

   double sl = 0.0, tp = 0.0;
   CalcStops(dir, vol, sl, tp);
   if(sl == 0.0) Print("AVISO: entrada sem Stop Loss.");

   const string cmt = manual ? "MAPOUT2_MAN" : "MAPOUT2_AUTO";
   bool ok = false;

   if(gOrderMode == ORD_MARKET)
   {
      ok = (dir > 0) ? trade.Buy(vol, _Symbol, 0.0, sl, tp, cmt)
                     : trade.Sell(vol, _Symbol, 0.0, sl, tp, cmt);
   }
   else if(gOrderMode == ORD_LIMIT)
   {
      ok = (dir > 0) ? trade.BuyLimit(vol, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt)
                     : trade.SellLimit(vol, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   }
   else if(gOrderMode == ORD_STOP)
   {
      ok = (dir > 0) ? trade.BuyStop(vol, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt)
                     : trade.SellStop(vol, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   }
   else if(gOrderMode == ORD_STOP_LIMIT)
   {
      ok = EnviarStopLimit(dir, vol, price, sl, tp, cmt);
   }

   const uint rc = trade.ResultRetcode();
   if(!ok || (gOrderMode != ORD_STOP_LIMIT &&
              rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED &&
              rc != TRADE_RETCODE_DONE_PARTIAL))
   {
      Print("Ordem recusada retcode=", rc, " / ", trade.ResultRetcodeDescription());
      return false;
   }

   gLastTrade = TimeCurrent();
   Print((manual ? "Entrada MANUAL " : "Entrada AUTO "), (dir > 0 ? "COMPRA" : "VENDA"),
         " vol=", DoubleToString(vol, 2),
         " SL=", DoubleToString(sl, Dg()), " TP=", DoubleToString(tp, Dg()));
   return true;
}

void CloseAllEaPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(!trade.PositionClose(t, (ulong)InpSlippage))
         Print("Falha ao fechar #", t, " / ", trade.ResultRetcodeDescription());
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      const ulong t = OrderGetTicket(i);
      if(t == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      trade.OrderDelete(t);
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
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      const long   type = PositionGetInteger(POSITION_TYPE);
      const double open = PositionGetDouble(POSITION_PRICE_OPEN);
      const double tp   = PositionGetDouble(POSITION_TP);
      const double oldSL= PositionGetDouble(POSITION_SL);
      double newSL = oldSL;

      if(type == POSITION_TYPE_BUY)
      {
         const double gain = (bid - open) / point;
         if(InpUseBreakEven && gain >= InpBETrigger)
         {
            const double be = AlignPrice(open + InpBEOffset * point);
            if(be > newSL + point * 0.5 && (bid - be) >= minD) newSL = be;
         }
         if(gUseTrailing && gain >= gPanelTrailStart)
         {
            double sl = AlignPrice(bid - gPanelTrailDist * point);
            if((bid - sl) < minD) sl = AlignPrice(bid - minD);
            if(sl > newSL + gPanelTrailStep * point) newSL = sl;
         }
      }
      else
      {
         const double gain = (open - ask) / point;
         if(InpUseBreakEven && gain >= InpBETrigger)
         {
            const double be = AlignPrice(open - InpBEOffset * point);
            if((newSL == 0.0 || be < newSL - point * 0.5) && (be - ask) >= minD) newSL = be;
         }
         if(gUseTrailing && gain >= gPanelTrailStart)
         {
            double sl = AlignPrice(ask + gPanelTrailDist * point);
            if((sl - ask) < minD) sl = AlignPrice(ask + minD);
            if(newSL == 0.0 || sl < newSL - gPanelTrailStep * point) newSL = sl;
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
   if(eq > gPeakEquity) gPeakEquity = eq;
   if(gDayStartEquity <= 0.0) return true;

   const double change = (eq - gDayStartEquity) / gDayStartEquity * 100.0;
   const bool lossHit = (InpDailyLossPct > 0.0 && change <= -InpDailyLossPct);
   const bool profitHit = (InpDailyProfitPct > 0.0 && change >= InpDailyProfitPct);

   if(lossHit || profitHit)
   {
      if(!gPaused)
      {
         gPaused = true;
         Print("Limite diario atingido (", DoubleToString(change, 2), "%). Pausando.");
         if(InpCloseAtLimit) CloseAllEaPositions();
      }
      return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| Painel - helpers                                                 |
//+------------------------------------------------------------------+
bool MakeLabel(const string name, const string text, const int x, const int y,
               const color clr, const int size)
{
   if(ObjectFind(0, name) < 0)
      if(!ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0)) return false;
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
      if(!ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0)) return false;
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

bool MakeEdit(const string name, const string text, const int x, const int y,
              const int w, const int h, const color bg, const color fg)
{
   if(ObjectFind(0, name) < 0)
      if(!ObjectCreate(0, name, OBJ_EDIT, 0, 0, 0)) return false;
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   return true;
}

bool MakeBar(const string name, const int x, const int y, const int w, const int h, const color clr)
{
   if(ObjectFind(0, name) < 0)
      if(!ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0)) return false;
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   return true;
}

//+------------------------------------------------------------------+
//| Construcao do painel                                             |
//+------------------------------------------------------------------+
void BuildPanel()
{
   if(!InpShowPanel) return;

   const int x = InpPanelX, y = InpPanelY;
   const int w = 110, h = 24, gap = 6;
   const int x2 = x + w + gap;
   const int y1 = y + 20;
   const int y2 = y1 + h + gap;
   const int y3 = y2 + h + gap;
   const int y4 = y3 + h + gap;

   MakeLabel(OBJ_PREFIX + "TTL", "MAPO + UT BOT + RADARX", x, y, clrWhite, 10);

   MakeButton(OBJ_PREFIX + "BUY",  "COMPRAR", x,  y1, w, h, clrForestGreen);
   MakeButton(OBJ_PREFIX + "SELL", "VENDER",  x2, y1, w, h, clrFireBrick);

   MakeButton(OBJ_PREFIX + "CLOSE", "FECHAR", x,  y2, w, h, clrDimGray);
   MakeButton(OBJ_PREFIX + "AUTO",  "AUTO ON", x2, y2, w, h, clrDarkSlateGray);
   MakeButton(OBJ_PREFIX + "PAUSE", "PAUSAR", x,  y3, w, h, clrDarkSlateGray);

   MakeButton(OBJ_PREFIX + "ORD_MKT", "MKT", x2, y3, w/2 - 2, h, clrSteelBlue);
   MakeButton(OBJ_PREFIX + "ORD_LIM", "LIM", x2 + w/2 + 2, y3, w/2 - 2, h, clrSteelBlue);
   MakeButton(OBJ_PREFIX + "ORD_STP", "STP", x, y4, w/2 - 2, h, clrSteelBlue);
   MakeButton(OBJ_PREFIX + "ORD_STL", "STL", x + w/2 + 2, y4, w/2 - 2, h, clrSteelBlue);

   const int y5 = y4 + h + gap;
   MakeLabel(OBJ_PREFIX + "LBL_PRICE", "Preco:", x, y5 + 4, clrSilver, 9);
   MakeEdit (OBJ_PREFIX + "EDT_PRICE", DoubleToString(gPanelPrice, Dg()), x + 50, y5, w - 50, h, clrBlack, clrWhite);
   MakeLabel(OBJ_PREFIX + "LBL_LOTE", "Lote:", x2, y5 + 4, clrSilver, 9);
   MakeEdit (OBJ_PREFIX + "EDT_LOTE",  DoubleToString(gPanelLote, 2),  x2 + 50, y5, w - 50, h, clrBlack, clrWhite);

   const int y6 = y5 + h + gap;
   MakeButton(OBJ_PREFIX + "TP_USD", "TP US$", x,  y6, 60, h, clrCadetBlue);
   MakeButton(OBJ_PREFIX + "TP_PCT", "TP %",   x + 62, y6, 48, h, clrCadetBlue);
   MakeButton(OBJ_PREFIX + "TP_PTS", "TP pts", x2, y6, 60, h, clrCadetBlue);
   MakeEdit  (OBJ_PREFIX + "EDT_TP",  DoubleToString(gPanelTPValue, 2), x2 + 62, y6, w - 62, h, clrBlack, clrWhite);

   const int y7 = y6 + h + gap;
   MakeButton(OBJ_PREFIX + "SL_ALMA", "SL ALMA", x,  y7, 60, h, clrCadetBlue);
   MakeButton(OBJ_PREFIX + "SL_UT",   "SL UT",   x + 62, y7, 48, h, clrCadetBlue);
   MakeButton(OBJ_PREFIX + "SL_MAN",  "SL pts",  x2, y7, 60, h, clrCadetBlue);
   MakeEdit  (OBJ_PREFIX + "EDT_SL",  IntegerToString(gPanelSLPoints), x2 + 62, y7, w - 62, h, clrBlack, clrWhite);

   const int y8 = y7 + h + gap;
   MakeButton(OBJ_PREFIX + "TRL_ON", "TRAILING", x,  y8, 60, h, clrCadetBlue);
   MakeLabel (OBJ_PREFIX + "LBL_TS", "Start",   x + 62, y8 + 4, clrSilver, 9);
   MakeEdit  (OBJ_PREFIX + "EDT_TS", IntegerToString(gPanelTrailStart), x + 95, y8, 60, h, clrBlack, clrWhite);
   MakeLabel (OBJ_PREFIX + "LBL_TD", "Dist",   x2, y8 + 4, clrSilver, 9);
   MakeEdit  (OBJ_PREFIX + "EDT_TD", IntegerToString(gPanelTrailDist),  x2 + 30, y8, 60, h, clrBlack, clrWhite);
   MakeLabel (OBJ_PREFIX + "LBL_TST", "Step",   x2 + 92, y8 + 4, clrSilver, 9);
   MakeEdit  (OBJ_PREFIX + "EDT_TST", IntegerToString(gPanelTrailStep), x2 + 120, y8, 40, h, clrBlack, clrWhite);

   const int y9 = y8 + h + gap;
   MakeButton(OBJ_PREFIX + "TRL_RST", "RESET TRAILING", x,  y9, 120, h, clrDarkOrange);
   MakeButton(OBJ_PREFIX + "INFO",    "INFO",           x2, y9, 110, h, clrDimGray);

   const int yb = y9 + h + gap + 4;
   MakeBar(OBJ_PREFIX + "BAR_BG", x, yb, 380, 14, C'30,41,59');
   MakeBar(OBJ_PREFIX + "BAR_1",  x + 2, yb + 2, 80, 10, clrTomato);
   MakeBar(OBJ_PREFIX + "BAR_2",  x + 84, yb + 2, 80, 10, clrGold);
   MakeBar(OBJ_PREFIX + "BAR_3",  x + 166, yb + 2, 80, 10, clrLime);
   MakeBar(OBJ_PREFIX + "BAR_4",  x + 248, yb + 2, 130, 10, clrDodgerBlue);

   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Atualiza textos do painel                                        |
//+------------------------------------------------------------------+
void UpdatePanel()
{
   if(!InpShowPanel) return;
   if(TimeCurrent() == gLastPanel) return;
   gLastPanel = TimeCurrent();

   const int x = InpPanelX, y = InpPanelY;
   const int lineY = y + 20 + 8 * (24 + 6) + 28;

   const double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   const double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   const double flt = AccountInfoDouble(ACCOUNT_PROFIT);
   const double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   const double ddBal = (bal > 0.0) ? (bal - eq) / bal * 100.0 : 0.0;
   const double ddPeak = (gPeakEquity > 0.0) ? (gPeakEquity - eq) / gPeakEquity * 100.0 : 0.0;
   const double daily = (gDayStartEquity > 0.0)
                        ? (eq - gDayStartEquity) / gDayStartEquity * 100.0 : 0.0;

   int dir = 0; ulong ticket = 0;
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

   int sdir = 0; string why = "";
   if(GetSignals(sdir, why))
      gSigTxt = (sdir > 0) ? "Sinal: COMPRA" : ((sdir < 0) ? "Sinal: VENDA" : "Sinal: neutro");
   else
      gSigTxt = "Sinal: " + why;

   const string mode = gStopped ? "STOP TOTAL" : (gPaused ? "PAUSADO"
                       : (gAuto ? "AUTO ON" : "AUTO OFF"));

   const string orderStr = (gOrderMode == ORD_MARKET) ? "MARKET"
                         : (gOrderMode == ORD_LIMIT)  ? "LIMIT"
                         : (gOrderMode == ORD_STOP)   ? "STOP"
                         : "STOP LIMIT";
   const string slStr = (gSlMode == SL_ALMA) ? "ALMA"
                      : (gSlMode == SL_UT)   ? "UT Bot"
                      : "Manual";
   const string tpStr = (gTpMode == TP_USD) ? "US$"
                      : (gTpMode == TP_PCT) ? "%"
                      : "Pontos";

   const string l1 = StringFormat("Balance %.2f  Equity %.2f  Flutuante %.2f",
                                  bal, eq, flt);
   const string l2 = StringFormat("DD %.2f%%  DD pico %.2f%%  Dia %.2f%%  Spread %.0f pts",
                                  ddBal, ddPeak, daily, gSpreadPts);
   const string l3 = StringFormat("Modo %s  Ordem %s  SL %s  TP %s",
                                  mode, orderStr, slStr, tpStr);
   const string l4 = StringFormat("RadarX: SINAL %.0f  ALVO_OK %.0f  TF_ALVO %.0f  PONTOS %.0f",
                                  gRadarSinal, gRadarAlvoOk, gRadarTfAlvo, gRadarPontos);
   const string l5 = StringFormat("ALMA Stop %.5f  Canal %.5f  Stop Nati %.5f",
                                  gRadarAlmaStop, gRadarAlmaCanal, gAlmaNativaStop);
   const string l6 = gSigTxt;
   const string l7 = gPosTxt;

   MakeLabel(OBJ_PREFIX + "L1", l1, x, lineY,        clrWhite, 9);
   MakeLabel(OBJ_PREFIX + "L2", l2, x, lineY + 16,   (daily >= 0.0 ? clrLime : clrTomato), 9);
   MakeLabel(OBJ_PREFIX + "L3", l3, x, lineY + 32,   clrAqua, 9);
   MakeLabel(OBJ_PREFIX + "L4", l4, x, lineY + 48,   clrDeepSkyBlue, 9);
   MakeLabel(OBJ_PREFIX + "L5", l5, x, lineY + 64,   clrSilver, 9);
   MakeLabel(OBJ_PREFIX + "L6", l6, x, lineY + 80,   clrSilver, 9);
   MakeLabel(OBJ_PREFIX + "L7", l7, x, lineY + 96,   clrWhite, 9);

   ObjectSetString(0, OBJ_PREFIX + "AUTO", OBJPROP_TEXT, gAuto ? "AUTO ON" : "AUTO OFF");
   ObjectSetInteger(0, OBJ_PREFIX + "AUTO", OBJPROP_BGCOLOR, gAuto ? clrForestGreen : clrDarkSlateGray);
   ObjectSetString(0, OBJ_PREFIX + "PAUSE", OBJPROP_TEXT, gPaused ? "RETOMAR" : "PAUSAR");

   ObjectSetInteger(0, OBJ_PREFIX + "ORD_MKT", OBJPROP_BGCOLOR, (gOrderMode == ORD_MARKET) ? clrLime : clrSteelBlue);
   ObjectSetInteger(0, OBJ_PREFIX + "ORD_LIM", OBJPROP_BGCOLOR, (gOrderMode == ORD_LIMIT) ? clrLime : clrSteelBlue);
   ObjectSetInteger(0, OBJ_PREFIX + "ORD_STP", OBJPROP_BGCOLOR, (gOrderMode == ORD_STOP)  ? clrLime : clrSteelBlue);
   ObjectSetInteger(0, OBJ_PREFIX + "ORD_STL", OBJPROP_BGCOLOR, (gOrderMode == ORD_STOP_LIMIT) ? clrLime : clrSteelBlue);
   ObjectSetInteger(0, OBJ_PREFIX + "SL_ALMA", OBJPROP_BGCOLOR, (gSlMode == SL_ALMA)   ? clrLime : clrCadetBlue);
   ObjectSetInteger(0, OBJ_PREFIX + "SL_UT",   OBJPROP_BGCOLOR, (gSlMode == SL_UT)     ? clrLime : clrCadetBlue);
   ObjectSetInteger(0, OBJ_PREFIX + "SL_MAN",  OBJPROP_BGCOLOR, (gSlMode == SL_MANUAL) ? clrLime : clrCadetBlue);
   ObjectSetInteger(0, OBJ_PREFIX + "TP_USD",  OBJPROP_BGCOLOR, (gTpMode == TP_USD)    ? clrLime : clrCadetBlue);
   ObjectSetInteger(0, OBJ_PREFIX + "TP_PCT",  OBJPROP_BGCOLOR, (gTpMode == TP_PCT)    ? clrLime : clrCadetBlue);
   ObjectSetInteger(0, OBJ_PREFIX + "TP_PTS",  OBJPROP_BGCOLOR, (gTpMode == TP_POINTS) ? clrLime : clrCadetBlue);
   ObjectSetInteger(0, OBJ_PREFIX + "TRL_ON",  OBJPROP_BGCOLOR, gUseTrailing ? clrLime : clrCadetBlue);

   const color cBg   = C'30,41,59';
   const color cNeg  = clrTomato;
   const color cNeut = clrGold;
   const color cPos  = clrLime;
   const color cInfo = clrDodgerBlue;

   ObjectSetInteger(0, OBJ_PREFIX + "BAR_1", OBJPROP_BGCOLOR, (flt < 0.0) ? cNeg : cBg);
   ObjectSetInteger(0, OBJ_PREFIX + "BAR_2", OBJPROP_BGCOLOR, (flt == 0.0) ? cNeut : cBg);
   ObjectSetInteger(0, OBJ_PREFIX + "BAR_3", OBJPROP_BGCOLOR, (flt > 0.0) ? cPos : cBg);
   ObjectSetInteger(0, OBJ_PREFIX + "BAR_4", OBJPROP_BGCOLOR,
                    (gRadarAlvoOk >= 0.5 ? cPos : cInfo));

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

   gPanelLote       = InpVolume;
   gPanelTPValue    = 5.0;
   gPanelSLPoints   = InpSLPoints;
   gPanelTrailStart = InpTrailStart;
   gPanelTrailDist  = InpTrailDist;
   gPanelTrailStep  = InpTrailStep;
   gUseTrailing     = InpUseTrailing;

   BuildPanel();
   UpdatePanel();
   Print("MAPO_UTBot_Robot V2.00 iniciado | ", _Symbol, " | AUTO=", gAuto ? "ON" : "OFF");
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
   UpdateRadarX();
   gAlmaNativaStop = LerAlmaAtual(14, 0.25, 6);

   ManageTrailingBreakEven();
   DailyGuard();
   UpdatePanel();

   const datetime barTime = iTime(_Symbol, _Period, 0);
   if(barTime == gLastBar) return;

   int dir = 0; string why = "";
   if(!GetSignals(dir, why)) return;

   gLastBar = barTime;

   if(!gAuto || gPaused || gStopped || dir == 0) return;
   if(InpOneTradePerBar && TimeCurrent() - gLastTrade < PeriodSeconds(_Period)) return;

   ExecuteEntry(dir, false);
}

//+------------------------------------------------------------------+
//| OnChartEvent - clique de botoes e edicao de campos               |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_OBJECT_CLICK)
   {
      if(StringFind(sparam, OBJ_PREFIX) != 0) return;

      if(sparam == OBJ_PREFIX + "BUY")         ExecuteEntry(1, true);
      else if(sparam == OBJ_PREFIX + "SELL")   ExecuteEntry(-1, true);
      else if(sparam == OBJ_PREFIX + "CLOSE")  CloseAllEaPositions();
      else if(sparam == OBJ_PREFIX + "PAUSE")  gPaused = !gPaused;
      else if(sparam == OBJ_PREFIX + "AUTO")   { if(!gStopped) gAuto = !gAuto; }
      else if(sparam == OBJ_PREFIX + "ORD_MKT") gOrderMode = ORD_MARKET;
      else if(sparam == OBJ_PREFIX + "ORD_LIM") gOrderMode = ORD_LIMIT;
      else if(sparam == OBJ_PREFIX + "ORD_STP") gOrderMode = ORD_STOP;
      else if(sparam == OBJ_PREFIX + "ORD_STL") gOrderMode = ORD_STOP_LIMIT;
      else if(sparam == OBJ_PREFIX + "SL_ALMA") gSlMode = SL_ALMA;
      else if(sparam == OBJ_PREFIX + "SL_UT")   gSlMode = SL_UT;
      else if(sparam == OBJ_PREFIX + "SL_MAN")  gSlMode = SL_MANUAL;
      else if(sparam == OBJ_PREFIX + "TP_USD")  gTpMode = TP_USD;
      else if(sparam == OBJ_PREFIX + "TP_PCT")  gTpMode = TP_PCT;
      else if(sparam == OBJ_PREFIX + "TP_PTS")  gTpMode = TP_POINTS;
      else if(sparam == OBJ_PREFIX + "TRL_ON")  gUseTrailing = !gUseTrailing;
      else if(sparam == OBJ_PREFIX + "TRL_RST")
      {
         gPanelTrailStart = InpTrailStart;
         gPanelTrailDist  = InpTrailDist;
         gPanelTrailStep  = InpTrailStep;
         ObjectSetString(0, OBJ_PREFIX + "EDT_TS", OBJPROP_TEXT, IntegerToString(gPanelTrailStart));
         ObjectSetString(0, OBJ_PREFIX + "EDT_TD", OBJPROP_TEXT, IntegerToString(gPanelTrailDist));
         ObjectSetString(0, OBJ_PREFIX + "EDT_TST", OBJPROP_TEXT, IntegerToString(gPanelTrailStep));
      }
      else if(sparam == OBJ_PREFIX + "INFO")
      {
         Print("=== INFO MAPO_UTBot_Robot V2.0 ===");
         Print("Sinal RadarX=", gRadarSinal, " ALVO_OK=", gRadarAlvoOk,
               " TF_ALVO=", gRadarTfAlvo, " PONTOS=", gRadarPontos);
         Print("ALMA STOP=", gRadarAlmaStop, " ALMA CANAL=", gRadarAlmaCanal,
               " ALMA nativo=", gAlmaNativaStop);
         Print("Modo ordem=", gOrderMode, " SL=", gSlMode, " TP=", gTpMode,
               " Lote=", gPanelLote, " TPVal=", gPanelTPValue);
      }

      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      UpdatePanel();
      ChartRedraw();
   }
   else if(id == CHARTEVENT_OBJECT_ENDEDIT)
   {
      if(StringFind(sparam, OBJ_PREFIX) != 0) return;

      if(sparam == OBJ_PREFIX + "EDT_PRICE")
      {
         string s = ObjectGetString(0, sparam, OBJPROP_TEXT);
         gPanelPrice = StringToDouble(s);
      }
      else if(sparam == OBJ_PREFIX + "EDT_LOTE")
      {
         string s = ObjectGetString(0, sparam, OBJPROP_TEXT);
         gPanelLote = StringToDouble(s);
      }
      else if(sparam == OBJ_PREFIX + "EDT_TP")
      {
         string s = ObjectGetString(0, sparam, OBJPROP_TEXT);
         gPanelTPValue = StringToDouble(s);
      }
      else if(sparam == OBJ_PREFIX + "EDT_SL")
      {
         string s = ObjectGetString(0, sparam, OBJPROP_TEXT);
         gPanelSLPoints = (int)StringToInteger(s);
      }
      else if(sparam == OBJ_PREFIX + "EDT_TS")
      {
         string s = ObjectGetString(0, sparam, OBJPROP_TEXT);
         gPanelTrailStart = (int)StringToInteger(s);
      }
      else if(sparam == OBJ_PREFIX + "EDT_TD")
      {
         string s = ObjectGetString(0, sparam, OBJPROP_TEXT);
         gPanelTrailDist = (int)StringToInteger(s);
      }
      else if(sparam == OBJ_PREFIX + "EDT_TST")
      {
         string s = ObjectGetString(0, sparam, OBJPROP_TEXT);
         gPanelTrailStep = (int)StringToInteger(s);
      }
      UpdatePanel();
      ChartRedraw();
   }
}
//+------------------------------------------------------------------+