//+------------------------------------------------------------------+
//|                                             SVMKR_ONE_EA.mq5     |
//| EA UNICO - nada externo: UT Bot + Hull MA + ORB + MAPO [LuxAlgo] |
//| Setas de entrada, linha de STOP, TP1, TP2, TP3 e painel grafico. |
//+------------------------------------------------------------------+
//  TUDO CALCULADO DENTRO DESTE ARQUIVO. Nao usa iCustom, nao depende
//  de indicador compilado. Basta compilar este .mq5.
//
//  CORRECAO v1.20 (bug que voce encontrou):
//    O crossover de venda estava invertido:
//        errado: below = (trail < src) && (trail < src)
//        certo : below = (trail_prev < src_prev) && (trail_now > src_now)
//    Com a condicao errada, "sell" exigia trail<src E src<trail ao
//    mesmo tempo -> nunca era verdade -> so aparecia seta de COMPRA
//    e o EA nunca vendia.
//
//  Corrigido tambem o off-by-one do MAPO: a media tem de incluir a
//  barra avaliada (Pine: csum - csum[i] = soma de src[t-i+1..t]).
//
//  SINAL (barra FECHADA, shift 1 - sem repintura):
//    COMPRA = UT cruzou p/ cima + MAPO >= nivel + HMA subindo + ORB (opcional)
//    VENDA  = UT cruzou p/ baixo + MAPO <  nivel + HMA descendo + ORB (opcional)
//
//  RISCO: EA de confluencia, sem garantia de lucro. Teste em demo e no
//  Strategy Tester. Ajuste lote, SL e TPs ao simbolo (BTC != EURUSD).
//+------------------------------------------------------------------+
#property copyright "SVMKR_ONE_EA - UT Bot + HMA + ORB + MAPO"
#property version   "1.20"
#property description "EA unico: UT Bot + Hull MA + ORB + MAPO. Setas, SL, TP1/TP2/TP3 e painel."

#include <Trade\Trade.mqh>

//+------------------------------------------------------------------+
//| ENUMS                                                            |
//+------------------------------------------------------------------+
enum ENUM_RISK_MODE
{
   RISK_FIXED_POINTS = 0,   // Pontos fixos
   RISK_UT_TRAIL     = 1,   // Trailing stop do UT Bot
   RISK_ATR_MULT     = 2    // Multiplo de ATR
};

//+------------------------------------------------------------------+
//| INPUTS                                                           |
//+------------------------------------------------------------------+
input group "========== UT BOT =========="
input double          InpUTKey        = 3.0;    // UT Key (sensibilidade)
input int             InpUTATRPeriod  = 1;      // UT ATR Period
input bool            InpHeikinAshi   = false;  // Usar Heikin Ashi

input group "========== HULL MA =========="
input int             InpHMAPeriod    = 31;     // Hull MA Period
input bool            InpUseHMAFilter = true;   // Exigir inclinacao da HMA

input group "========== OPEN RANGE BREAKOUT =========="
input string          InpORBStart     = "10:10"; // Sessao inicio (HH:MM)
input string          InpORBEnd       = "10:15"; // Sessao fim (HH:MM)
input bool            InpUseORBFilter = false;   // Exigir rompimento do ORB
input bool            InpPlotORB      = true;    // Desenhar linhas do ORB

input group "========== MAPO [LuxAlgo] =========="
input int             InpMAPOMin      = 5;       // Minimum Length
input int             InpMAPOMax      = 100;     // Maximum Length
input int             InpMAPOSmooth   = 3;       // Smoothing
input bool            InpMAPONorm     = true;    // Normalizado (0..100)
input bool            InpUseMAPOFilter= true;    // Exigir confirmacao do histograma
input double          InpMAPOLevel    = 50.0;    // Nivel de confirmacao

input group "========== EXECUCAO =========="
input bool            InpAutoTrading  = true;    // Modo automatico ligado
input bool            InpAllowBuy     = true;    // Permitir compra
input bool            InpAllowSell    = true;    // Permitir venda
input bool            InpOnePosition  = true;    // Uma posicao por vez
input bool            InpCloseOnReverse = true;  // Fechar no sinal contrario
input double          InpLots         = 0.01;    // Volume (lotes)
input ulong           InpMagic        = 20261122;// Magic number
input int             InpDeviation    = 20;      // Desvio maximo (pontos)
input int             InpMaxSpread    = 0;       // Spread maximo (0 = off)
input int             InpCooldownSec  = 0;       // Intervalo minimo entre entradas (s)

input group "========== STOPS E ALVOS =========="
input ENUM_RISK_MODE  InpRiskMode     = RISK_UT_TRAIL; // Modo do Stop Loss
input int             InpSLPoints     = 500;     // SL fixo (pontos)
input double          InpSLATRMult    = 2.0;     // SL = ATR x este valor
input int             InpTP1Points    = 500;     // TP1 (pontos)
input int             InpTP2Points    = 1000;    // TP2 (pontos)
input int             InpTP3Points    = 1500;    // TP3 (pontos)
input bool            InpUsePartialTP = true;    // Fechar parcial em TP1/TP2
input double          InpTP1Percent   = 33.0;    // % fechado em TP1
input double          InpTP2Percent   = 33.0;    // % fechado em TP2

input group "========== TRAILING =========="
input bool            InpUseTrailing  = true;    // Usar trailing stop
input int             InpTrailStart   = 300;     // Inicia apos X pontos
input int             InpTrailDist    = 200;     // Distancia do trailing (pontos)
input int             InpTrailStep    = 50;      // Passo minimo (pontos)

input group "========== LIMITES DIARIOS =========="
input double          InpDailyLossPct = 3.5;     // Perda maxima do dia (%)
input double          InpDailyProfitPct= 5.0;    // Meta de lucro do dia (%)
input bool            InpCloseAtLimit = true;    // Fechar tudo ao bater o limite

input group "========== PAINEL =========="
input bool            InpShowPanel    = true;    // Mostrar painel
input int             InpPanelX       = 15;      // Painel X
input int             InpPanelY       = 25;      // Painel Y

//+------------------------------------------------------------------+
//| CONSTANTES / ESTADO                                              |
//+------------------------------------------------------------------+
#define PFX "SVMKR1_"

CTrade   trade;

int      g_atr         = INVALID_HANDLE;
datetime g_lastBar     = 0;
datetime g_lastTrade   = 0;
datetime g_lastPanel   = 0;

int      g_dayKey         = -1;
double   g_dayStartEquity = 0.0;
bool     g_paused         = false;
bool     g_stopped        = false;
bool     g_auto           = true;

double   g_mapo           = 50.0;
double   g_mapoLen        = 0.0;
double   g_utTrail        = 0.0;
double   g_hma            = 0.0;
bool     g_sigBuy         = false;
bool     g_sigSell        = false;

double   g_orbHigh        = 0.0;
double   g_orbLow         = 0.0;
bool     g_orbReady       = false;
int      g_orbDayKey      = -1;

//--- posicao gerenciada
ulong    g_ticket         = 0;
long     g_posType        = -1;
double   g_initVolume     = 0.0;
double   g_lineSL         = 0.0;
double   g_lineTP1        = 0.0;
double   g_lineTP2        = 0.0;
double   g_lineTP3        = 0.0;
bool     g_tp1Done        = false;
bool     g_tp2Done        = false;

//+------------------------------------------------------------------+
//| HELPERS BASICOS                                                  |
//+------------------------------------------------------------------+
double Pt()  { return SymbolInfoDouble(_Symbol, SYMBOL_POINT); }
int    Dg()  { return (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS); }
double NP(const double v) { return NormalizeDouble(v, Dg()); }

double AlignPrice(const double price)
{
   const double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0.0)
      return NP(price);
   return NP(MathRound(price / tick) * tick);
}

int DayKey(const datetime t)
{
   MqlDateTime d;
   TimeToStruct(t, d);
   return d.year * 10000 + d.mon * 100 + d.day;
}

bool ParseClock(const string value, int &minutes)
{
   minutes = -1;
   string parts[];
   if(StringSplit(value, ':', parts) != 2)
      return false;
   const int hh = (int)StringToInteger(parts[0]);
   const int mm = (int)StringToInteger(parts[1]);
   if(hh < 0 || hh > 23 || mm < 0 || mm > 59)
      return false;
   minutes = hh * 60 + mm;
   return true;
}

bool SessionBounds(int &startMin, int &endMin)
{
   if(!ParseClock(InpORBStart, startMin))
      return false;
   if(!ParseClock(InpORBEnd, endMin))
      return false;
   return true;
}

bool IsInSession(const datetime when)
{
   int st = -1, en = -1;
   if(!SessionBounds(st, en))
      return false;
   MqlDateTime d;
   TimeToStruct(when, d);
   const int now = d.hour * 60 + d.min;
   if(st <= en)
      return(now >= st && now < en);
   return(now >= st || now < en);
}

bool IsAfterSession(const datetime when)
{
   int st = -1, en = -1;
   if(!SessionBounds(st, en))
      return false;
   MqlDateTime d;
   TimeToStruct(when, d);
   const int now = d.hour * 60 + d.min;
   if(st <= en)
      return(now >= en);
   return(now >= en && now < st);
}

double SrcVal(const MqlRates &r[], const int i)
{
   if(!InpHeikinAshi)
      return r[i].close;
   return (r[i].open + r[i].high + r[i].low + r[i].close) / 4.0;
}

//+------------------------------------------------------------------+
//| WMA / HULL MA                                                    |
//+------------------------------------------------------------------+
double WMAAt(const MqlRates &r[], const int shift, const int period)
{
   if(period < 1)
      return 0.0;
   double sum = 0.0;
   double den = 0.0;
   for(int k = 0; k < period; k++)
   {
      const double w = (double)(period - k);
      sum += r[shift + k].close * w;
      den += w;
   }
   if(den <= 0.0)
      return 0.0;
   return sum / den;
}

double HMAAt(const MqlRates &r[], const int shift, const int period)
{
   if(period < 2)
      return 0.0;
   const int half = (int)MathMax(1.0, MathRound(period / 2.0));
   const int root = (int)MathMax(1.0, MathRound(MathSqrt((double)period)));

   double sum = 0.0;
   double den = 0.0;
   for(int k = 0; k < root; k++)
   {
      const double raw = 2.0 * WMAAt(r, shift + k, half) - WMAAt(r, shift + k, period);
      const double w   = (double)(root - k);
      sum += raw * w;
      den += w;
   }
   if(den <= 0.0)
      return 0.0;
   return sum / den;
}

//+------------------------------------------------------------------+
//| MAPO - Moving Averages Proximity Oscillator                      |
//| A SMA inclui a barra avaliada: soma src[b .. b+L-1]              |
//+------------------------------------------------------------------+
void MapoRaw(const MqlRates &r[], const int b, double &per, double &len)
{
   const double src = SrcVal(r, b);

   double sum = 0.0;
   for(int k = 0; k < InpMAPOMin; k++)
      sum += SrcVal(r, b + k);

   double bestDist = MathAbs(src - sum / InpMAPOMin);
   double bestLen  = InpMAPOMin;
   per = 0.0;

   for(int L = InpMAPOMin; L <= InpMAPOMax; L++)
   {
      if(L > InpMAPOMin)
         sum += SrcVal(r, b + L - 1);

      const double ma = sum / L;
      if(src > ma)
         per += 1.0;

      const double d = MathAbs(src - ma);
      if(d <= bestDist)
      {
         bestDist = d;
         bestLen  = L;
      }
   }
   len = bestLen;
}

bool MapoAt(const MqlRates &r[], const int count, const int shift,
            double &perOut, double &lenOut)
{
   perOut = InpMAPOLevel;
   lenOut = 0.0;

   if(shift + InpMAPOSmooth + InpMAPOMax + 2 >= count)
      return false;

   double perSum = 0.0;
   double lenSum = 0.0;
   for(int k = 0; k < InpMAPOSmooth; k++)
   {
      double p = 0.0, l = 0.0;
      MapoRaw(r, shift + k, p, l);
      perSum += p;
      lenSum += l;
   }

   double p = perSum / InpMAPOSmooth;
   double l = lenSum / InpMAPOSmooth;

   if(InpMAPONorm)
   {
      const double divisor = (double)(InpMAPOMax - InpMAPOMin + 1);
      l = (l - InpMAPOMin) / divisor * 100.0;
      p = p / divisor * 100.0;
   }
   else
      p += InpMAPOMin;

   perOut = p;
   lenOut = l;
   return true;
}

//+------------------------------------------------------------------+
//| UT BOT - trailing stop recursivo                                 |
//| buy  : src_prev < trail_prev  E  src_now > trail_now             |
//| sell : trail_prev < src_prev  E  trail_now > src_now             |
//+------------------------------------------------------------------+
bool CalcUT(const MqlRates &r[], const double &atr[], const int count,
            const int shift, bool &buy, bool &sell, double &trailOut)
{
   buy  = false;
   sell = false;
   trailOut = 0.0;

   if(count < 5 || shift + 2 >= count)
      return false;

   double prevTrail  = 0.0;
   double prevSource = 0.0;
   double trailPrev  = 0.0;
   double srcPrev    = 0.0;
   double trailCur   = 0.0;
   double srcCur     = 0.0;
   bool   init       = false;

   for(int i = count - 1; i >= shift; i--)
   {
      const double src  = SrcVal(r, i);
      double loss = InpUTKey * atr[i];
      if(loss < 0.0)
         loss = 0.0;

      double trail;
      if(!init)
      {
         trail = src - loss;
         init  = true;
      }
      else if(src > prevTrail && prevSource > prevTrail)
         trail = MathMax(prevTrail, src - loss);
      else if(src < prevTrail && prevSource < prevTrail)
         trail = MathMin(prevTrail, src + loss);
      else if(src > prevTrail)
         trail = src - loss;
      else
         trail = src + loss;

      if(i == shift + 1)
      {
         trailPrev = trail;
         srcPrev   = src;
      }
      if(i == shift)
      {
         trailCur = trail;
         srcCur   = src;
      }

      prevTrail  = trail;
      prevSource = src;
   }

   trailOut = trailCur;

   const bool above = (srcPrev < trailPrev) && (srcCur > trailCur);
   const bool below = (trailPrev < srcPrev) && (trailCur > srcCur);

   buy  = above && (srcCur > trailCur);
   sell = below && (srcCur < trailCur);
   return true;
}

//+------------------------------------------------------------------+
//| VOLUME                                                           |
//+------------------------------------------------------------------+
double VolumeStep() { return SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP); }
double VolumeMin()  { return SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN); }
double VolumeMax()  { return SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX); }

double ValidVolume(const double volume)
{
   const double step = VolumeStep();
   const double vmin = VolumeMin();
   const double vmax = VolumeMax();
   if(step <= 0.0)
      return 0.0;
   double v = MathFloor(volume / step + 1e-8) * step;
   if(v < vmin) v = vmin;
   if(v > vmax) v = vmax;
   int digits = 2;
   if(step >= 1.0)       digits = 0;
   else if(step >= 0.1)  digits = 1;
   else if(step >= 0.01) digits = 2;
   else                  digits = 3;
   return NormalizeDouble(v, digits);
}

//+------------------------------------------------------------------+
//| POSICAO DO EA                                                    |
//+------------------------------------------------------------------+
bool SelectOurs(const ulong ticket)
{
   if(ticket == 0)
      return false;
   if(!PositionSelectByTicket(ticket))
      return false;
   return(PositionGetString(POSITION_SYMBOL) == _Symbol &&
          (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic);
}

bool FindOurs(ulong &ticket, long &type)
{
   ticket = 0;
   type   = -1;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong t = PositionGetTicket(i);
      if(!SelectOurs(t))
         continue;
      ticket = t;
      type   = PositionGetInteger(POSITION_TYPE);
      return true;
   }
   return false;
}

int CountOurs()
{
   int total = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(SelectOurs(PositionGetTicket(i)))
         total++;
   return total;
}

void ResetPositionState()
{
   g_ticket     = 0;
   g_posType    = -1;
   g_initVolume = 0.0;
   g_lineSL     = 0.0;
   g_lineTP1    = 0.0;
   g_lineTP2    = 0.0;
   g_lineTP3    = 0.0;
   g_tp1Done    = false;
   g_tp2Done    = false;
   ObjectsDeleteAll(0, PFX + "LVL_");
}

void CloseOurs()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong t = PositionGetTicket(i);
      if(!SelectOurs(t))
         continue;
      if(!trade.PositionClose(t, (ulong)InpDeviation))
         Print("Falha ao fechar #", t, " / ", trade.ResultRetcodeDescription());
   }
   ResetPositionState();
}

void DeleteOursPending()
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      const ulong t = OrderGetTicket(i);
      if(t == 0 || !OrderSelect(t))
         continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol)
         continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != InpMagic)
         continue;
      const ENUM_ORDER_TYPE type = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      if(type == ORDER_TYPE_BUY_LIMIT || type == ORDER_TYPE_SELL_LIMIT ||
         type == ORDER_TYPE_BUY_STOP  || type == ORDER_TYPE_SELL_STOP)
      {
         if(!trade.OrderDelete(t))
            Print("Falha ao excluir ordem #", t);
      }
   }
}

//+------------------------------------------------------------------+
//| LINHAS DE STOP / ALVOS                                           |
//+------------------------------------------------------------------+
void DrawLevelLine(const string name, const double price,
                   const color clr, const int style, const string label)
{
   const string obj = PFX + "LVL_" + name;
   if(price <= 0.0)
   {
      ObjectDelete(0, obj);
      return;
   }
   if(ObjectFind(0, obj) < 0)
      ObjectCreate(0, obj, OBJ_HLINE, 0, 0, price);
   ObjectSetDouble(0, obj, OBJPROP_PRICE1, price);
   ObjectSetInteger(0, obj, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, obj, OBJPROP_STYLE, style);
   ObjectSetInteger(0, obj, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, obj, OBJPROP_BACK, true);
   ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
   ObjectSetString(0, obj, OBJPROP_TEXT, label + " " + DoubleToString(price, Dg()));
}

void DrawLevels()
{
   if(g_ticket == 0)
   {
      ObjectsDeleteAll(0, PFX + "LVL_");
      return;
   }
   DrawLevelLine("SL",  g_lineSL,  clrTomato,      STYLE_SOLID, "STOP");
   DrawLevelLine("TP1", g_lineTP1, clrLimeGreen,   STYLE_DOT,   "TP1");
   DrawLevelLine("TP2", g_lineTP2, clrGreenYellow, STYLE_DOT,   "TP2");
   DrawLevelLine("TP3", g_lineTP3, clrDarkGreen,   STYLE_DOT,   "TP3");
}

//+------------------------------------------------------------------+
//| CALCULO DE NIVELSS                                               |
//+------------------------------------------------------------------+
void BuildLevels(const bool isBuy, const double atrValue, const double entry,
                 double &sl, double &tp1, double &tp2, double &tp3)
{
   const double point = Pt();
   double slDist;

   if(InpRiskMode == RISK_UT_TRAIL && g_utTrail > 0.0)
   {
      sl = isBuy ? MathMin(g_utTrail, entry - point)
                 : MathMax(g_utTrail, entry + point);
      slDist = MathAbs(entry - sl);
      if(slDist <= 0.0)
         slDist = (double)MathMax(1, InpSLPoints) * point;
   }
   else if(InpRiskMode == RISK_ATR_MULT && atrValue > 0.0)
   {
      slDist = InpSLATRMult * atrValue;
      sl = isBuy ? entry - slDist : entry + slDist;
   }
   else
   {
      slDist = (double)MathMax(1, InpSLPoints) * point;
      sl = isBuy ? entry - slDist : entry + slDist;
   }

   tp1 = isBuy ? entry + (double)MathMax(0, InpTP1Points) * point
               : entry - (double)MathMax(0, InpTP1Points) * point;
   tp2 = isBuy ? entry + (double)MathMax(0, InpTP2Points) * point
               : entry - (double)MathMax(0, InpTP2Points) * point;
   tp3 = isBuy ? entry + (double)MathMax(0, InpTP3Points) * point
               : entry - (double)MathMax(0, InpTP3Points) * point;

   const long   stops = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   const double minD  = (double)stops * point;
   if(minD > 0.0)
   {
      if(isBuy)
      {
         if((entry - sl) < minD)
            sl = entry - minD;
      }
      else
      {
         if((sl - entry) < minD)
            sl = entry + minD;
      }
   }

   sl  = AlignPrice(sl);
   if(tp1 > 0.0) tp1 = AlignPrice(tp1);
   if(tp2 > 0.0) tp2 = AlignPrice(tp2);
   if(tp3 > 0.0) tp3 = AlignPrice(tp3);
}

//+------------------------------------------------------------------+
//| ENTRADA                                                          |
//+------------------------------------------------------------------+
bool SpreadOK()
{
   if(InpMaxSpread <= 0)
      return true;
   const double spread = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) -
                          SymbolInfoDouble(_Symbol, SYMBOL_BID)) / Pt();
   return(spread <= (double)InpMaxSpread);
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

bool SendEntry(const bool isBuy, const bool manual, const double atrValue)
{
   string err;
   if(!TradingAllowed(err))
   {
      Print("Entrada bloqueada: ", err);
      return false;
   }
   if(!SpreadOK())
   {
      Print("Entrada bloqueada: spread acima do limite.");
      return false;
   }
   if(!manual)
   {
      if(!g_auto || g_paused || g_stopped)
         return false;
      if(isBuy && !InpAllowBuy)
         return false;
      if(!isBuy && !InpAllowSell)
         return false;
      if(InpCooldownSec > 0 && (TimeCurrent() - g_lastTrade) < InpCooldownSec)
         return false;
      if(InpOnePosition && CountOurs() > 0)
         return false;
   }

   const double vol = ValidVolume(InpLots);
   if(vol <= 0.0)
   {
      Print("Volume invalido.");
      return false;
   }

   const double ask   = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   const double bid   = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   const double entry = isBuy ? ask : bid;

   double sl = 0.0, tp1 = 0.0, tp2 = 0.0, tp3 = 0.0;
   BuildLevels(isBuy, atrValue, entry, sl, tp1, tp2, tp3);

   const double tpFinal = (tp3 > 0.0) ? tp3 : ((tp1 > 0.0) ? tp1 : 0.0);

   double margin = 0.0;
   if(!OrderCalcMargin(isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL,
                       _Symbol, vol, entry, margin))
   {
      Print("OrderCalcMargin falhou. erro=", GetLastError());
      return false;
   }
   if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
   {
      Print("Margem insuficiente. necessario=", DoubleToString(margin, 2),
            " livre=", DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN_FREE), 2));
      return false;
   }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints((ulong)InpDeviation);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetMarginMode();

   const string cmt = manual ? "SVMKR1_MAN" : "SVMKR1_AUTO";
   const bool ok = isBuy ? trade.Buy(vol, _Symbol, 0.0, sl, tpFinal, cmt)
                         : trade.Sell(vol, _Symbol, 0.0, sl, tpFinal, cmt);

   const uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED &&
              rc != TRADE_RETCODE_DONE_PARTIAL))
   {
      Print("Ordem recusada. retcode=", rc, " / ", trade.ResultRetcodeDescription());
      return false;
   }

   g_lastTrade  = TimeCurrent();
   g_ticket     = trade.ResultOrder();
   g_posType    = isBuy ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
   g_initVolume = vol;
   g_lineSL     = sl;
   g_lineTP1    = tp1;
   g_lineTP2    = tp2;
   g_lineTP3    = tp3;
   g_tp1Done    = false;
   g_tp2Done    = false;

   if(sl <= 0.0)
      Print("AVISO: entrada sem Stop Loss.");

   Print((manual ? "Entrada MANUAL " : "Entrada AUTO "),
         isBuy ? "COMPRA" : "VENDA",
         " vol=", DoubleToString(vol, 2),
         " SL=",  DoubleToString(sl, Dg()),
         " TP1=", DoubleToString(tp1, Dg()),
         " TP2=", DoubleToString(tp2, Dg()),
         " TP3=", DoubleToString(tp3, Dg()));

   DrawLevels();
   return true;
}

//+------------------------------------------------------------------+
//| GESTAO DA POSICAO                                                |
//+------------------------------------------------------------------+
void SyncPosition()
{
   ulong ticket = 0;
   long  type   = -1;
   if(!FindOurs(ticket, type))
   {
      if(g_ticket != 0)
         ResetPositionState();
      return;
   }

   if(ticket != g_ticket)
   {
      const bool isBuy = (type == POSITION_TYPE_BUY);
      const double point = Pt();
      const double open  = PositionGetDouble(POSITION_PRICE_OPEN);

      g_ticket     = ticket;
      g_posType    = type;
      g_initVolume = PositionGetDouble(POSITION_VOLUME);
      g_lineSL     = PositionGetDouble(POSITION_SL);
      g_lineTP3    = PositionGetDouble(POSITION_TP);
      g_lineTP1    = isBuy ? open + (double)MathMax(0, InpTP1Points) * point
                           : open - (double)MathMax(0, InpTP1Points) * point;
      g_lineTP2    = isBuy ? open + (double)MathMax(0, InpTP2Points) * point
                           : open - (double)MathMax(0, InpTP2Points) * point;
      g_tp1Done    = false;
      g_tp2Done    = false;
   }
}

void ClosePartial(const ulong ticket, const double percent)
{
   if(percent <= 0.0 || g_initVolume <= 0.0)
      return;
   if(!SelectOurs(ticket))
      return;

   const double remain = PositionGetDouble(POSITION_VOLUME);
   const double vmin   = VolumeMin();
   const double vol    = ValidVolume(g_initVolume * percent / 100.0);
   if(vol < vmin)
      return;
   if((remain - vol) < (vmin - 1e-8))
      return;

   if(!trade.PositionClosePartial(ticket, vol, (ulong)InpDeviation))
      Print("Falha no fechamento parcial #", ticket, " / ",
            trade.ResultRetcodeDescription());
   else
      Print("Fechamento parcial #", ticket, " vol=", DoubleToString(vol, 2));
}

void ManagePosition()
{
   SyncPosition();

   if(g_ticket == 0)
   {
      DrawLevels();
      return;
   }
   if(!SelectOurs(g_ticket))
   {
      ResetPositionState();
      return;
   }

   const double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   const double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   if(InpUsePartialTP)
   {
      if(g_posType == POSITION_TYPE_BUY)
      {
         if(!g_tp1Done && g_lineTP1 > 0.0 && bid >= g_lineTP1)
         {
            ClosePartial(g_ticket, InpTP1Percent);
            g_tp1Done = true;
         }
         if(!g_tp2Done && g_lineTP2 > 0.0 && bid >= g_lineTP2)
         {
            ClosePartial(g_ticket, InpTP2Percent);
            g_tp2Done = true;
         }
      }
      else
      {
         if(!g_tp1Done && g_lineTP1 > 0.0 && ask <= g_lineTP1)
         {
            ClosePartial(g_ticket, InpTP1Percent);
            g_tp1Done = true;
         }
         if(!g_tp2Done && g_lineTP2 > 0.0 && ask <= g_lineTP2)
         {
            ClosePartial(g_ticket, InpTP2Percent);
            g_tp2Done = true;
         }
      }
   }

   if(!InpUseTrailing || InpTrailDist <= 0)
   {
      DrawLevels();
      return;
   }
   if(!SelectOurs(g_ticket))
   {
      DrawLevels();
      return;
   }

   const double point = Pt();
   const long   stops = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   const double minD  = (double)stops * point;
   const double open  = PositionGetDouble(POSITION_PRICE_OPEN);
   const double oldSL = PositionGetDouble(POSITION_SL);
   const double tp    = PositionGetDouble(POSITION_TP);

   if(g_posType == POSITION_TYPE_BUY)
   {
      const double gain = (bid - open) / point;
      if(gain < InpTrailStart)
      {
         DrawLevels();
         return;
      }
      double sl = AlignPrice(bid - InpTrailDist * point);
      if(minD > 0.0 && (bid - sl) < minD)
         sl = AlignPrice(bid - minD);
      if(oldSL <= 0.0 || sl > oldSL + InpTrailStep * point)
      {
         if(trade.PositionModify(g_ticket, sl, tp))
            g_lineSL = sl;
         else
            Print("Trailing BUY nao aplicado: ", trade.ResultRetcodeDescription());
      }
   }
   else
   {
      const double gain = (open - ask) / point;
      if(gain < InpTrailStart)
      {
         DrawLevels();
         return;
      }
      double sl = AlignPrice(ask + InpTrailDist * point);
      if(minD > 0.0 && (sl - ask) < minD)
         sl = AlignPrice(ask + minD);
      if(oldSL <= 0.0 || sl < oldSL - InpTrailStep * point)
      {
         if(trade.PositionModify(g_ticket, sl, tp))
            g_lineSL = sl;
         else
            Print("Trailing SELL nao aplicado: ", trade.ResultRetcodeDescription());
      }
   }

   DrawLevels();
}

//+------------------------------------------------------------------+
//| LIMITES DIARIOS                                                  |
//+------------------------------------------------------------------+
bool DailyGuard()
{
   const int key = DayKey(TimeCurrent());
   if(key != g_dayKey)
   {
      g_dayKey         = key;
      g_dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      g_paused         = false;
   }
   if(g_dayStartEquity <= 0.0)
      return true;

   const double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   const double change = (equity - g_dayStartEquity) / g_dayStartEquity * 100.0;

   const bool lossHit   = (InpDailyLossPct   > 0.0 && change <= -InpDailyLossPct);
   const bool profitHit = (InpDailyProfitPct > 0.0 && change >=  InpDailyProfitPct);

   if(lossHit || profitHit)
   {
      if(!g_paused)
      {
         g_paused = true;
         Print("Limite diario atingido (", DoubleToString(change, 2),
               "%). Pausando novas entradas.");
         if(InpCloseAtLimit)
         {
            CloseOurs();
            DeleteOursPending();
         }
      }
      return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| ORB                                                              |
//+------------------------------------------------------------------+
void UpdateORB(const datetime barTime, const double high, const double low)
{
   const int key = DayKey(barTime);
   if(key != g_orbDayKey)
   {
      g_orbDayKey = key;
      g_orbHigh   = 0.0;
      g_orbLow    = 0.0;
      g_orbReady  = false;
   }

   if(IsInSession(barTime))
   {
      if(g_orbHigh <= 0.0 || high > g_orbHigh)
         g_orbHigh = high;
      if(g_orbLow <= 0.0 || low < g_orbLow)
         g_orbLow = low;
   }

   if(g_orbHigh > 0.0 && g_orbLow > 0.0 && IsAfterSession(barTime))
      g_orbReady = true;

   if(!InpPlotORB)
      return;

   const string hi = PFX + "ORB_H";
   const string lo = PFX + "ORB_L";

   if(g_orbHigh > 0.0)
   {
      if(ObjectFind(0, hi) < 0)
         ObjectCreate(0, hi, OBJ_HLINE, 0, 0, g_orbHigh);
      ObjectSetDouble(0, hi, OBJPROP_PRICE1, g_orbHigh);
      ObjectSetInteger(0, hi, OBJPROP_COLOR, clrSeaGreen);
      ObjectSetInteger(0, hi, OBJPROP_STYLE, STYLE_DASH);
      ObjectSetInteger(0, hi, OBJPROP_BACK, true);
      ObjectSetInteger(0, hi, OBJPROP_SELECTABLE, false);
      ObjectSetString(0, hi, OBJPROP_TEXT, "ORB H");
   }
   if(g_orbLow > 0.0)
   {
      if(ObjectFind(0, lo) < 0)
         ObjectCreate(0, lo, OBJ_HLINE, 0, 0, g_orbLow);
      ObjectSetDouble(0, lo, OBJPROP_PRICE1, g_orbLow);
      ObjectSetInteger(0, lo, OBJPROP_COLOR, clrIndianRed);
      ObjectSetInteger(0, lo, OBJPROP_STYLE, STYLE_DASH);
      ObjectSetInteger(0, lo, OBJPROP_BACK, true);
      ObjectSetInteger(0, lo, OBJPROP_SELECTABLE, false);
      ObjectSetString(0, lo, OBJPROP_TEXT, "ORB L");
   }
}

//+------------------------------------------------------------------+
//| DESENHO                                                          |
//+------------------------------------------------------------------+
void DrawArrow(const bool isBuy, const datetime when, const double price)
{
   const string obj = PFX + (isBuy ? "ARR_B_" : "ARR_S_") +
                      IntegerToString((long)when);
   if(ObjectFind(0, obj) >= 0)
      return;
   if(!ObjectCreate(0, obj, OBJ_ARROW, 0, when, price))
      return;
   ObjectSetInteger(0, obj, OBJPROP_ARROWCODE, isBuy ? 233 : 234);
   ObjectSetInteger(0, obj, OBJPROP_COLOR, isBuy ? clrLime : clrRed);
   ObjectSetInteger(0, obj, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
}

void MakeLabel(const string name, const string text,
               const int x, const int y, const color clr, const int size)
{
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, size);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial");
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void MakeRect(const string name, const int x, const int y,
              const int w, const int h, const color bg)
{
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, clrDimGray);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void MakeButton(const string name, const string caption,
                const int x, const int y, const int w, const color bg)
{
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, 24);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, clrDimGray);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetString(0, name, OBJPROP_TEXT, caption);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void DrawMiniHistogram(const int x, const int y,
                       const int width, const int height,
                       const MqlRates &r[], const int count)
{
   MakeRect(PFX + "HIST_BG", x, y, width, height, C'28,32,40');
   MakeLabel(PFX + "HIST_TTL",
             "MAPO " + DoubleToString(g_mapo, 1) +
             "   Prox " + DoubleToString(g_mapoLen, 1),
             x + 4, y - 14, clrSilver, 8);

   const int midY = y + height / 2;
   MakeRect(PFX + "HIST_MID", x, midY, width, 1, clrSlateGray);

   const int bars = 30;
   const int bw   = (int)MathMax(2, width / bars - 1);

   for(int b = 0; b < bars; b++)
   {
      double p = 50.0, l = 0.0;
      if(!MapoAt(r, count, b + 1, p, l))
         continue;

      double norm = p;
      if(!InpMAPONorm)
      {
         const double span = (double)MathMax(1, InpMAPOMax - InpMAPOMin);
         norm = (p - InpMAPOMin) / span * 100.0;
      }
      norm = MathMax(0.0, MathMin(100.0, norm));

      int barH = (int)MathRound(MathAbs(norm - 50.0) / 50.0 * (height / 2 - 4));
      barH = MathMax(2, barH);

      const int bx = x + b * (width / bars);
      const int by = (norm >= 50.0) ? (midY - barH) : midY;

      const string bar = PFX + "HIST_B_" + IntegerToString(b);
      MakeRect(bar, bx, by, bw, barH, (norm >= 50.0) ? clrTeal : clrTomato);
   }
}

void DrawPanel(const MqlRates &r[], const int count)
{
   if(!InpShowPanel)
      return;
   if(MQLInfoInteger(MQL_OPTIMIZATION) != 0)
      return;

   const int x = InpPanelX;
   const int y = InpPanelY;

   MakeRect(PFX + "PANEL", x, y, 352, 320, C'22,25,32');

   const double balance  = AccountInfoDouble(ACCOUNT_BALANCE);
   const double equity   = AccountInfoDouble(ACCOUNT_EQUITY);
   const double floating = AccountInfoDouble(ACCOUNT_PROFIT);
   const double dd = (balance > 0.0) ? (balance - equity) / balance * 100.0 : 0.0;
   const double daily = (g_dayStartEquity > 0.0)
                        ? (equity - g_dayStartEquity) / g_dayStartEquity * 100.0
                        : 0.0;

   MakeLabel(PFX + "TTL", "SVMKR ONE  |  UT + HMA + ORB + MAPO",
             x + 10, y + 7, clrWhite, 10);
   MakeLabel(PFX + "BAL",
             "Balance: " + DoubleToString(balance, 2) +
             "   Equity: " + DoubleToString(equity, 2),
             x + 10, y + 28, clrWhite, 9);
   MakeLabel(PFX + "FLT",
             "Flutuante: " + DoubleToString(floating, 2) +
             "   DD: " + DoubleToString(dd, 2) + "%",
             x + 10, y + 46, (floating >= 0.0 ? clrLime : clrTomato), 9);
   MakeLabel(PFX + "DAY",
             "Dia: " + DoubleToString(daily, 2) + "%   MAPO: " +
             DoubleToString(g_mapo, 1),
             x + 10, y + 64, (daily >= 0.0 ? clrLime : clrTomato), 9);

   const string mode = g_stopped ? "STOP TOTAL"
                       : (g_paused ? "PAUSADO"
                          : (g_auto ? "AUTOMATICO ON" : "AUTOMATICO OFF"));
   MakeLabel(PFX + "MODE", mode, x + 10, y + 82,
             (g_stopped ? clrTomato : (g_paused ? clrOrange : clrLime)), 9);

   const string sig = g_sigBuy ? "COMPRA" : (g_sigSell ? "VENDA" : "AGUARDANDO");
   MakeLabel(PFX + "SIG",
             "Sinal: " + sig + "   Pos: " + IntegerToString(CountOurs()),
             x + 10, y + 100, clrWhite, 9);

   DrawMiniHistogram(x + 10, y + 138, 332, 56, r, count);

   MakeButton(PFX + "BTN_BUY",   "COMPRAR", x + 10,  y + 212, 76, clrForestGreen);
   MakeButton(PFX + "BTN_SELL",  "VENDER",  x + 90,  y + 212, 76, clrFireBrick);
   MakeButton(PFX + "BTN_PAUSE", "PAUSAR",  x + 170, y + 212, 80, clrDarkSlateGray);
   MakeButton(PFX + "BTN_STOP",  "STOP",    x + 254, y + 212, 66, clrMaroon);
   MakeButton(PFX + "BTN_CLOSE", "FECHAR",  x + 10,  y + 240, 156, clrDarkSlateGray);
   MakeButton(PFX + "BTN_AUTO",  g_auto ? "AUTO ON" : "AUTO OFF",
              x + 170, y + 240, 150, clrDarkSlateGray);

   MakeLabel(PFX + "FOOT",
             "Magic " + (string)InpMagic + "   Lote " +
             DoubleToString(InpLots, 2) + "   Risco " +
             IntegerToString((int)InpRiskMode),
             x + 10, y + 272, clrSilver, 8);

   ObjectSetString(0, PFX + "BTN_PAUSE", OBJPROP_TEXT,
                   g_paused ? "RETOMAR" : "PAUSAR");
   ObjectSetString(0, PFX + "BTN_AUTO", OBJPROP_TEXT,
                   g_auto ? "AUTO ON" : "AUTO OFF");

   ChartRedraw();
}

//+------------------------------------------------------------------+
//| AVALIACAO DO SINAL (barra fechada = shift 1)                     |
//+------------------------------------------------------------------+
void EvaluateSignal(const MqlRates &r[], const int count, const double &atr[])
{
   bool   utBuy  = false;
   bool   utSell = false;
   double trail  = 0.0;
   if(!CalcUT(r, atr, count, 1, utBuy, utSell, trail))
      return;
   g_utTrail = trail;

   double per = InpMAPOLevel;
   double len = 0.0;
   if(!MapoAt(r, count, 1, per, len))
      return;
   g_mapo    = per;
   g_mapoLen = len;

   const double hmaNow  = HMAAt(r, 1, InpHMAPeriod);
   const double hmaPrev = HMAAt(r, 2, InpHMAPeriod);
   g_hma = hmaNow;

   const bool hmaUp = (!InpUseHMAFilter) || (hmaNow > hmaPrev);
   const bool hmaDn = (!InpUseHMAFilter) || (hmaNow < hmaPrev);

   const bool mapoBull = (!InpUseMAPOFilter) || (per >= InpMAPOLevel);
   const bool mapoBear = (!InpUseMAPOFilter) || (per <  InpMAPOLevel);

   bool orbBull = true;
   bool orbBear = true;
   if(InpUseORBFilter)
   {
      orbBull = g_orbReady && (r[1].close > g_orbHigh);
      orbBear = g_orbReady && (r[1].close < g_orbLow);
   }

   const bool buy  = utBuy  && mapoBull && hmaUp && orbBull;
   const bool sell = utSell && mapoBear && hmaDn && orbBear;

   g_sigBuy  = buy;
   g_sigSell = sell;

   if(buy)
      DrawArrow(true,  r[1].time, r[1].low  - 5.0 * Pt());
   if(sell)
      DrawArrow(false, r[1].time, r[1].high + 5.0 * Pt());

   if(!buy && !sell)
      return;

   ulong ticket = 0;
   long  type   = -1;
   if(FindOurs(ticket, type))
   {
      const long want = buy ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
      if(type == want)
         return;
      if(!InpCloseOnReverse)
         return;
      CloseOurs();
   }

   SendEntry(buy, false, atr[1]);
}

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpUTATRPeriod < 1 || InpHMAPeriod < 2 || InpUTKey <= 0.0)
   {
      Print("Parametros UT/HMA invalidos.");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpMAPOMin < 1 || InpMAPOMax < InpMAPOMin || InpMAPOSmooth < 1)
   {
      Print("Parametros MAPO invalidos.");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpLots <= 0.0)
   {
      Print("InpLots deve ser maior que zero.");
      return(INIT_PARAMETERS_INCORRECT);
   }

   g_atr = iATR(_Symbol, _Period, InpUTATRPeriod);
   if(g_atr == INVALID_HANDLE)
   {
      Print("Falha ao criar o ATR. erro=", GetLastError());
      return(INIT_FAILED);
   }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints((ulong)InpDeviation);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetMarginMode();
   trade.LogLevel(LOG_LEVEL_ERRORS);

   g_auto           = InpAutoTrading;
   g_dayKey         = DayKey(TimeCurrent());
   g_dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   g_paused         = false;
   g_stopped        = false;
   g_lastBar        = 0;
   g_lastPanel      = 0;
   ResetPositionState();

   if(InpRiskMode == RISK_FIXED_POINTS && InpSLPoints <= 0)
      Print("AVISO: SL fixo em 0 pontos -> operando SEM Stop Loss.");

   Print("SVMKR ONE iniciado | ", _Symbol, " ", EnumToString(_Period),
         " | AUTO=", g_auto ? "ON" : "OFF");
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| OnDeinit                                                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_atr != INVALID_HANDLE)
   {
      IndicatorRelease(g_atr);
      g_atr = INVALID_HANDLE;
   }
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| OnTick                                                           |
//+------------------------------------------------------------------+
void OnTick()
{
   ManagePosition();

   const datetime barTime = iTime(_Symbol, _Period, 0);
   if(barTime == 0)
      return;

   const int want = MathMax(1200, InpMAPOMax + InpMAPOSmooth + InpHMAPeriod + 200);

   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   const int copied = CopyRates(_Symbol, _Period, 0, want, rates);
   if(copied < 60)
      return;

   if(barTime != g_lastBar)
   {
      g_lastBar = barTime;

      if(copied > 2)
         UpdateORB(rates[1].time, rates[1].high, rates[1].low);

      if(!g_paused && !g_stopped && DailyGuard())
      {
         double atr[];
         ArraySetAsSeries(atr, true);
         if(CopyBuffer(g_atr, 0, 0, copied, atr) >= copied)
            EvaluateSignal(rates, copied, atr);
      }
   }

   if(InpShowPanel && (TimeCurrent() - g_lastPanel) >= 2)
   {
      g_lastPanel = TimeCurrent();
      DrawPanel(rates, copied);
   }
}

//+------------------------------------------------------------------+
//| OnChartEvent                                                     |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam,
                  const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK)
      return;
   if(StringFind(sparam, PFX) != 0)
      return;

   if(sparam == PFX + "BTN_BUY")
      SendEntry(true, true, 0.0);
   else if(sparam == PFX + "BTN_SELL")
      SendEntry(false, true, 0.0);
   else if(sparam == PFX + "BTN_CLOSE")
   {
      CloseOurs();
      DeleteOursPending();
   }
   else if(sparam == PFX + "BTN_PAUSE")
      g_paused = !g_paused;
   else if(sparam == PFX + "BTN_STOP")
   {
      g_stopped = true;
      g_paused  = true;
      g_auto    = false;
      CloseOurs();
      DeleteOursPending();
   }
   else if(sparam == PFX + "BTN_AUTO")
   {
      if(!g_stopped)
         g_auto = !g_auto;
   }

   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   ChartRedraw();
}
//+------------------------------------------------------------------+
