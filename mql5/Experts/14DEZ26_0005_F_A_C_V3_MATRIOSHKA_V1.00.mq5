//+------------------------------------------------------------------+
//|                              14DEZ26_F.A.C.V3_MATRIOSHKA_V22.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                               FiboAutoCharts_V4_Matrioshka_PRO.mq5|
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "4.00"
#property strict

#include <Trade/Trade.mqh>
#include <Trade/PositionInfo.mqh>
CTrade trade;
CPositionInfo positionInfo;

//========================= Símbolos ==========================
string InpSymbolsList[] =
{
   "XAUUSD"
};

//========================= Inputs Originais ===========================
input group "=== 1. CONFIGURACOES PRINCIPAIS FIBO ==="
input bool               InpForceTF                  = true;
input ENUM_TIMEFRAMES    InpTF                       = PERIOD_M5;
input int                InpRecentBars               = 100;   // janela B (recente, exclui o atual)
input int                InpPriorBars                = 50;    // janela A (mais antiga)
input bool               InpAUseShift1               = false; // A = close candle fechado
input int                InpRefreshSeconds           = 1;     // timer (s)

input group "=== 2. EXECUCAO E GESTAO EM DOLARES ==="
input int                MAGIC_NUMBER                = 47744774;
input double             InpLot                      = 0.01;
input int                InpDeviationPoints          = 30;
input int                InpMaxSpreadPoints          = 40;
input bool               InpOnlyOnePositionPerSymbol = true;
input double             InpCloseProfitDollars       = 5.0;   // Alvo mínimo em dólares ($5.00)
input double             InpTotalProfitTarget        = 1000.0;
input int                InpCooldownSeconds          = 300;   // Pausa após fechar (s)
input bool               InpRecalcFiboAfterClose     = true;

input group "=== 3. FILTRO MATRIOSHKA (MULTI-TIMEFRAME) ==="
input bool               InpEnableMatrioshka         = true;
input ENUM_TIMEFRAMES    InpTF_Macro1                = PERIOD_M15; // Camada 2
input ENUM_TIMEFRAMES    InpTF_Macro2                = PERIOD_H1;  // Camada 3
input ENUM_TIMEFRAMES    InpTF_Macro3                = PERIOD_H4;  // Camada 4
input int                InpMALength                 = 100;
input int                InpMATrendLookback          = 10;
input double             InpEMAReversalPct           = 2.0;
input int                InpMATrendPeriod            = 50;
input ENUM_MA_METHOD     InpMATrendMethod            = MODE_EMA;
input ENUM_APPLIED_PRICE InpMATrendPrice             = PRICE_CLOSE;

input group "=== 4. FILTRO VWAP INSTITUCIONAL (D / W / M) ==="
input bool               InpUseDailyVWAP             = true;  // Exigir preco a favor da VWAP Diaria
input bool               InpUseWeeklyVWAP            = true;  // Exigir preco a favor da VWAP Semanal
input bool               InpUseMonthlyVWAP           = false; // Exigir preco a favor da VWAP Mensal
input double             InpMaxDistVWAP_ATR          = 3.5;   // Bloqueia se esticado > X ATR da VWAP Daily

input group "=== 5. FILTRO UT BOT + HULL MA + FORCA CANDLE ==="
input bool               InpUseUTBotFilter           = true;
input double             InpUtKey                    = 3.0;
input int                InpUtAtr                    = 1;
input int                InpHmaPeriodo               = 31;
input double             InpMinCandleForcePct        = 55.0;  // Forca minima C% ou V% (50 a 95)

input group "=== 6. ESCUDO S/R & ESPACO MINIMO PARA ALVO ==="
input bool               InpUseSRSpaceFilter         = true;  // Verifica se cabe o alvo ($5) antes da S/R
input int                InpSRLookback               = 300;   // Barras para mapear Topo/Fundo
input int                InpSRPivotDepth             = 3;
input double             InpSpaceSafetyMult          = 1.2;   // Exige 1.2x a distancia do alvo livre

input group "=== 7. MICRO-VISOR S10 (TICKS 10 SEGUNDOS) ==="
input bool               InpUseS10Filter             = true;  // Confirma fluxo nos ultimos candles de 10s
input int                InpS10MinAligned            = 2;     // Minimo de candles 10s a favor

input group "=== 8. FILTRO MERCADO LATERAL & PAINEL ==="
input int                InpADXPeriod                = 14;
input double             InpADXMin                   = 15.0;
input int                InpATRPeriod                = 14;
input double             InpRangeATRMult             = 1.8;
input int                InpSidewaysWindow           = 70;
input bool               InpShowHUDPanel             = true;  // Mostrar Mini-Painel no grafico
input color              InpColorBuy                 = clrLime;
input color              InpColorSell                = clrTomato;

//====================== Constantes OBJ ======================
#define OBJ_FIBO_BUY_BASE     "FIBO_Buy_"
#define OBJ_FIBO_SELL_BASE    "FIBO_Sell_"
#define HUD_PREFIX            "FAC_V4_HUD_"

//===================== Estado/Globais =======================
string   gSymbols[];
long     gCharts[];

double   g_buyA[];   datetime g_buyAt[];
double   g_buyB[];   datetime g_buyBt[];
double   g_sellA[];  datetime g_sellAt[];
double   g_sellB[];  datetime g_sellBt[];

int      g_ma_handles[];
int      g_adx_handles[];
int      g_atr_handles[];

bool     g_readyToTrade[];
datetime g_lastCloseTime[];
bool     g_trackActive[];
double   g_ma_peak[];
double   g_ma_trough[];
bool     g_trailingOn[];
datetime g_lastClosedBarTime[];

datetime last_buy_attempt = 0;
datetime last_sell_attempt = 0;

// Status para o Mini-Painel HUD
string   g_hudStatusLine1 = "INICIALIZANDO...";
string   g_hudStatusLine2 = "";
string   g_hudStatusLine3 = "";
color    g_hudColor       = clrSilver;

//======================== Utils ============================
string TrimStr(string s){ StringTrimLeft(s); StringTrimRight(s); return s; }

int IndexOfSymbol(const string sym)
{
   int n = ArraySize(gSymbols);
   for(int i=0;i<n;i++) if(gSymbols[i]==sym) return i;
   return -1;
}

bool CopyBar(const string sym, ENUM_TIMEFRAMES tf, int index,
             datetime &t, double &o,double &h,double &l,double &c)
{
   datetime T[1]; double O[1],H[1],L[1],C[1];
   if(CopyTime(sym,tf,index,1,T)!=1)   return false;
   if(CopyOpen(sym,tf,index,1,O)!=1)   return false;
   if(CopyHigh(sym,tf,index,1,H)!=1)   return false;
   if(CopyLow(sym,tf,index,1,L)!=1)    return false;
   if(CopyClose(sym,tf,index,1,C)!=1)  return false;
   t=T[0]; o=O[0]; h=H[0]; l=L[0]; c=C[0];
   return true;
}

int GetDigitsSafe(const string sym)
{
   int d = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   return (d <= 0) ? (int)Digits() : d;
}

double GetPoint(const string sym)
{
   double pt=0.0;
   if(!SymbolInfoDouble(sym, SYMBOL_POINT, pt) || pt<=0.0)
      pt = MathPow(10.0, -GetDigitsSafe(sym));
   return pt;
}

// Calcula a distância em preço necessária para atingir X dólares
double DollarsToPriceDistance(const string sym, double lot, double dollars)
{
   double tv = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0.0 || ts <= 0.0 || lot <= 0.0) return 0.0;
   return (dollars / (lot * tv)) * ts;
}

//======================== [NOVO] CÁLCULO VWAP D/W/M ========================
// Calcula VWAP ancorada no início do Dia, Semana ou Mês
double CalcAnchoredVWAP(const string sym, ENUM_TIMEFRAMES tf, int mode /*0=Daily, 1=Weekly, 2=Monthly*/)
{
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   int barsToCopy = (mode == 0) ? 300 : ((mode == 1) ? 1500 : 3000);
   int copied = CopyRates(sym, tf, 0, barsToCopy, rates);
   if(copied <= 1) return 0.0;

   MqlDateTime dt0;
   TimeToStruct(rates[0].time, dt0);

   // Encontra o início do período atual (Dia, Semana ou Mês)
   int startIdx = 0;
   for(int i = 1; i < copied; i++)
   {
      MqlDateTime dti;
      TimeToStruct(rates[i].time, dti);
      bool samePeriod = false;
      if(mode == 0) samePeriod = (dti.day == dt0.day && dti.mon == dt0.mon && dti.year == dt0.year);
      else if(mode == 1)
      {
         // Mesma semana (domingo a sábado)
         datetime w0 = rates[0].time - dt0.day_of_week * 86400;
         datetime wi = rates[i].time - dti.day_of_week * 86400;
         MqlDateTime dw0, dwi;
         TimeToStruct(w0, dw0); TimeToStruct(wi, dwi);
         samePeriod = (dw0.day == dwi.day && dw0.mon == dwi.mon && dw0.year == dwi.year);
      }
      else if(mode == 2) samePeriod = (dti.mon == dt0.mon && dti.year == dt0.year);

      if(samePeriod) startIdx = i;
      else break;
   }

   double cumTPV = 0.0, cumVol = 0.0;
   for(int i = startIdx; i >= 0; i--)
   {
      double tp = (rates[i].high + rates[i].low + rates[i].close) / 3.0;
      double vol = (rates[i].tick_volume > 0) ? (double)rates[i].tick_volume : 1.0;
      cumTPV += tp * vol;
      cumVol += vol;
   }
   return (cumVol > 0.0) ? (cumTPV / cumVol) : 0.0;
}

//======================== [NOVO] UT BOT + HULL MA + FORÇA ==================
double WmaArr(const double &a[], const int t, const int len)
{
   int sz = ArraySize(a);
   if(t < len - 1 || t >= sz || len <= 0) return (t >= 0 && t < sz) ? a[t] : 0.0;
   double s = 0.0, w = 0.0;
   for(int i = 0; i < len; i++)
   {
      double ww = (double)(len - i);
      s += a[t - i] * ww;
      w += ww;
   }
   return (w > 0.0) ? s / w : a[t];
}

// Retorna +1 Compra, -1 Venda, 0 Neutro baseado no UT Bot + HMA + Força Candle
int CheckUTBot_HMA_Force(const string sym, ENUM_TIMEFRAMES tf, double &outForceBuy, double &outForceSell)
{
   outForceBuy = 50.0; outForceSell = 50.0;
   int need = MathMax(InpHmaPeriodo + 30, 80);
   MqlRates r[];
   ArraySetAsSeries(r, false); // cronológico: 0 = mais antigo
   int n = CopyRates(sym, tf, 0, need, r);
   if(n < InpHmaPeriodo + 10) return 0;

   double trail[], diff[], hma[], atr[], haO[], haC[];
   ArrayResize(trail, n); ArrayResize(diff, n); ArrayResize(hma, n);
   ArrayResize(atr, n); ArrayResize(haO, n); ArrayResize(haC, n);

   int half = MathMax(1, (int)MathRound(InpHmaPeriodo / 2.0));
   int sqn  = MathMax(1, (int)MathRound(MathSqrt((double)InpHmaPeriodo)));
   int atrP = MathMax(1, InpUtAtr);

   double cl[]; ArrayResize(cl, n);

   for(int i = 0; i < n; i++)
   {
      cl[i] = r[i].close;
      // Heiken Ashi Close (como no Setas PRO V4)
      if(i == 0) { haO[i] = (r[i].open + r[i].close)/2.0; haC[i] = (r[i].open + r[i].high + r[i].low + r[i].close)/4.0; }
      else       { haO[i] = (haO[i-1] + haC[i-1])/2.0;    haC[i] = (r[i].open + r[i].high + r[i].low + r[i].close)/4.0; }

      double tr = (i == 0) ? (r[i].high - r[i].low)
                  : MathMax(r[i].high - r[i].low, MathMax(MathAbs(r[i].high - r[i-1].close), MathAbs(r[i].low - r[i-1].close)));
      atr[i] = (i == 0) ? tr : (atr[i-1] * (atrP - 1) + tr) / atrP;

      double nLoss = InpUtKey * atr[i];
      if(i == 0) trail[i] = haC[i] - nLoss;
      else
      {
         double tp = trail[i-1], sp = haC[i-1], s = haC[i];
         if(s > tp && sp > tp)      trail[i] = MathMax(tp, s - nLoss);
         else if(s < tp && sp < tp) trail[i] = MathMin(tp, s + nLoss);
         else if(s > tp)            trail[i] = s - nLoss;
         else                       trail[i] = s + nLoss;
      }
      diff[i] = 2.0 * WmaArr(cl, i, half) - WmaArr(cl, i, InpHmaPeriodo);
   }

   for(int i = 0; i < n; i++)
      hma[i] = WmaArr(diff, i, sqn);

   int lastClosed = n - 2; // último candle fechado
   bool utBull = (haC[lastClosed] > trail[lastClosed]);
   bool utBear = (haC[lastClosed] < trail[lastClosed]);
   bool hmaUp  = (hma[lastClosed] > hma[lastClosed - 1]);

   // Cálculo de Força Compradora/Vendedora % no último candle fechado
   double somaVol = 0.0; int cntVol = 0;
   for(int k = lastClosed - 1; k >= MathMax(0, lastClosed - 25); k--)
   {
      somaVol += (double)r[k].tick_volume;
      cntVol++;
   }
   double medVol = (cntVol > 0) ? somaVol / cntVol : 1.0;
   double relVol = (medVol > 0.0) ? (double)r[lastClosed].tick_volume / medVol : 1.0;

   double rng   = MathMax(GetPoint(sym), r[lastClosed].high - r[lastClosed].low);
   double corpo = r[lastClosed].close - r[lastClosed].open;
   double pc    = corpo / rng;
   double clv   = ((r[lastClosed].close - r[lastClosed].low) - (r[lastClosed].high - r[lastClosed].close)) / rng;

   double base = 50.0 + pc * 30.0 + clv * 20.0;
   if(relVol > 1.2)
   {
      if(pc > 0) base += MathMin(15.0, (relVol - 1.0) * 10.0);
      else if(pc < 0) base -= MathMin(15.0, (relVol - 1.0) * 10.0);
   }
   outForceBuy  = MathMax(5.0, MathMin(95.0, base));
   outForceSell = 100.0 - outForceBuy;

   if(utBull && hmaUp && outForceBuy >= InpMinCandleForcePct) return +1;
   if(utBear && !hmaUp && outForceSell >= InpMinCandleForcePct) return -1;
   return 0;
}

//======================== [NOVO] ESCUDO S/R (ESPAÇO LIVRE) =================
// Verifica se existe resistência (para BUY) ou suporte (para SELL) bloqueando o alvo de $5
bool HasClearPathToTarget(const string sym, ENUM_TIMEFRAMES tf, ENUM_POSITION_TYPE dir, double currentPrice, double requiredDist)
{
   if(!InpUseSRSpaceFilter || requiredDist <= 0.0) return true;

   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   int copied = CopyRates(sym, tf, 1, InpSRLookback, rates);
   if(copied < InpSRPivotDepth * 2 + 5) return true;

   double minTargetDist = requiredDist * InpSpaceSafetyMult;

   if(dir == POSITION_TYPE_BUY)
   {
      // Procura pivôs de topo (resistência) acima do preço atual
      for(int i = InpSRPivotDepth; i < copied - InpSRPivotDepth; i++)
      {
         bool isHigh = true;
         for(int d = 1; d <= InpSRPivotDepth; d++)
         {
            if(rates[i].high <= rates[i-d].high || rates[i].high < rates[i+d].high) { isHigh = false; break; }
         }
         if(isHigh && rates[i].high > currentPrice)
         {
            double dist = rates[i].high - currentPrice;
            if(dist < minTargetDist) return false; // Resistência muito perto! Não cabe o alvo
         }
      }
   }
   else
   {
      // Procura pivôs de fundo (suporte) abaixo do preço atual
      for(int i = InpSRPivotDepth; i < copied - InpSRPivotDepth; i++)
      {
         bool isLow = true;
         for(int d = 1; d <= InpSRPivotDepth; d++)
         {
            if(rates[i].low >= rates[i-d].low || rates[i].low > rates[i+d].low) { isLow = false; break; }
         }
         if(isLow && rates[i].low < currentPrice)
         {
            double dist = currentPrice - rates[i].low;
            if(dist < minTargetDist) return false; // Suporte muito perto! Não cabe o alvo
         }
      }
   }
   return true;
}

//======================== [NOVO] MICRO-VISOR S10 ===========================
// Confirma micro-fluxo nos candles de 10 segundos (montados via ticks reais)
bool CheckS10MicroFlow(const string sym, ENUM_POSITION_TYPE dir)
{
   if(!InpUseS10Filter) return true;
   // No Strategy Tester sem ticks reais, não bloqueia se não houver ticks
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE))
   {
      MqlTick testTick[];
      if(CopyTicksRange(sym, testTick, COPY_TICKS_INFO, (ulong)(TimeCurrent()-30)*1000, (ulong)TimeCurrent()*1000) <= 2)
         return true;
   }

   datetime now = TimeCurrent();
   datetime from = now - 60; // últimos 60 segundos (6 candles de 10s)
   MqlTick ticks[];
   int tot = CopyTicksRange(sym, ticks, COPY_TICKS_INFO, (ulong)from * 1000, (ulong)(now + 2) * 1000);
   if(tot < 5) return true; // sem ticks suficientes no momento, não trava

   long buckets[]; double o[], c[]; int bCount = 0;
   for(int i = 0; i < tot; i++)
   {
      double pr = ticks[i].bid;
      if(pr <= 0.0) continue;
      long b = (long)(ticks[i].time / 10);
      if(bCount == 0 || buckets[bCount-1] != b)
      {
         ArrayResize(buckets, bCount+1); ArrayResize(o, bCount+1); ArrayResize(c, bCount+1);
         buckets[bCount] = b; o[bCount] = pr; c[bCount] = pr;
         bCount++;
      }
      else c[bCount-1] = pr;
   }

   if(bCount < InpS10MinAligned + 1) return true;

   int aligned = 0;
   // Verifica os últimos candles fechados de 10s (exclui o atual em formação)
   for(int k = bCount - 2; k >= MathMax(0, bCount - 1 - InpS10MinAligned); k--)
   {
      if(dir == POSITION_TYPE_BUY  && c[k] > o[k]) aligned++;
      if(dir == POSITION_TYPE_SELL && c[k] < o[k]) aligned++;
   }
   return (aligned >= InpS10MinAligned);
}

//======================== FUNÇÕES DE TENDÊNCIA E LATERALIDADE ==============
bool EnsureChartTF(long cid, const string sym, ENUM_TIMEFRAMES tf)
{
   if(!InpForceTF) return true;
   return ChartSetSymbolPeriod(cid, sym, tf);
}

bool DrawFibo(long cid, const string name, datetime tA, double pA, datetime tB, double pB, color col)
{
   if(ObjectFind(cid,name)>=0) ObjectDelete(cid,name);
   if(!ObjectCreate(cid,name,OBJ_FIBO,0,tA,pA,tB,pB)) return false;
   ObjectSetInteger(cid,name,OBJPROP_LEVELCOLOR,col);
   return true;
}

bool WindowCloseExtremes(const string sym, ENUM_TIMEFRAMES tf, int startIndex, int count,
                         double &topClose, datetime &topT, int &topShift,
                         double &botClose, datetime &botT, int &botShift)
{
   if(count < 1 || Bars(sym, tf) < startIndex + count) return false;
   double C[]; datetime T[];
   if(CopyClose(sym, tf, startIndex, count, C)!=count || CopyTime(sym, tf, startIndex, count, T)!=count) return false;

   int iTop=0, iBot=0;
   double maxC=C[0], minC=C[0];
   for(int i=1;i<count;i++)
   {
      if(C[i]>maxC){ maxC=C[i]; iTop=i; }
      if(C[i]<minC){ minC=C[i]; iBot=i; }
   }
   topClose = maxC; botClose = minC;
   topT     = T[iTop]; botT  = T[iBot];
   topShift = startIndex + iTop;
   botShift = startIndex + iBot;
   return true;
}

long GetOrOpenChart(const string sym)
{
   for(long cid=ChartFirst(); cid>=0; cid=ChartNext(cid))
      if(ChartSymbol(cid)==sym) return cid;
   return ChartOpen(sym, InpTF);
}

bool GetADX_WindowAvg(const string sym, ENUM_TIMEFRAMES tf, int period, int lookback, double &adx_avg)
{
   int idx = IndexOfSymbol(sym);
   if(idx<0) return false;
   if(lookback < 2) lookback = 2;
   if(g_adx_handles[idx]==INVALID_HANDLE) g_adx_handles[idx] = iADX(sym, tf, period);
   if(g_adx_handles[idx]==INVALID_HANDLE || Bars(sym, tf) < period + lookback + 5) return false;

   double buf[];
   int copied = CopyBuffer(g_adx_handles[idx], 0, 1, lookback, buf);
   if(copied <= 0) return false;

   double sum = 0.0; int cnt = 0;
   for(int i=0;i<copied;i++){ if(buf[i]!=EMPTY_VALUE){ sum += buf[i]; cnt++; } }
   if(cnt==0) return false;
   adx_avg = sum / cnt;
   return true;
}

bool GetATR_WindowAvg(const string sym, ENUM_TIMEFRAMES tf, int period, int lookback, double &atr_avg)
{
   int idx = IndexOfSymbol(sym);
   if(idx<0) return false;
   if(lookback < 2) lookback = 2;
   if(g_atr_handles[idx]==INVALID_HANDLE) g_atr_handles[idx] = iATR(sym, tf, period);
   if(g_atr_handles[idx]==INVALID_HANDLE || Bars(sym, tf) < period + lookback + 5) return false;

   double buf[];
   int copied = CopyBuffer(g_atr_handles[idx], 0, 1, lookback, buf);
   if(copied <= 0) return false;

   double sum = 0.0; int cnt = 0;
   for(int i=0;i<copied;i++){ if(buf[i]!=EMPTY_VALUE){ sum += buf[i]; cnt++; } }
   if(cnt==0) return false;
   atr_avg = sum / cnt;
   return true;
}

bool GetRangeHHLL(const string sym, ENUM_TIMEFRAMES tf, int lookback, double &range_val)
{
   if(lookback < 2) lookback = 2;
   double H[], L[];
   if(CopyHigh(sym, tf, 1, lookback, H)!=lookback || CopyLow(sym, tf, 1, lookback, L)!=lookback) return false;
   double hh = H[0], ll = L[0];
   for(int i=1;i<lookback;i++) { if(H[i] > hh) hh = H[i]; if(L[i] < ll) ll = L[i]; }
   range_val = hh - ll;
   return true;
}

bool IsMarketRanging(const string sym, ENUM_TIMEFRAMES tf)
{
   const int L = (InpSidewaysWindow < 2 ? 2 : InpSidewaysWindow);
   double adx_avg;
   if(GetADX_WindowAvg(sym, tf, InpADXPeriod, L, adx_avg) && adx_avg < InpADXMin) return true;

   double range_hhll, atr_avg;
   if(GetRangeHHLL(sym, tf, L, range_hhll) && GetATR_WindowAvg(sym, tf, InpATRPeriod, L, atr_avg))
      if(atr_avg > 0.0 && range_hhll < (InpRangeATRMult * atr_avg)) return true;

   return false;
}

int CheckMATrend(const string sym, ENUM_TIMEFRAMES tf, int ma_period, ENUM_MA_METHOD ma_method, ENUM_APPLIED_PRICE applied_price)
{
   int ma_handle = iMA(sym, tf, ma_period, 0, ma_method, applied_price);
   if(ma_handle == INVALID_HANDLE) return 0;

   double ma_recent[1], ma_previous[1];
   bool okRecent   = (CopyBuffer(ma_handle, 0, 1, 1, ma_recent) == 1);
   bool okPrevious = (CopyBuffer(ma_handle, 0, 2, 1, ma_previous) == 1);
   IndicatorRelease(ma_handle);
   if(!okRecent || !okPrevious || ma_recent[0] == EMPTY_VALUE || ma_previous[0] == EMPTY_VALUE) return 0;

   if(ma_recent[0] > ma_previous[0]) return 1;
   if(ma_recent[0] < ma_previous[0]) return -1;
   return 0;
}

int MARecentTrend(const int idx, int lookback)
{
   if(g_ma_handles[idx] == INVALID_HANDLE) return 0;
   if(lookback < 2) lookback = 2;
   double recentArr[1], oldArr[1];
   if(CopyBuffer(g_ma_handles[idx], 0, 1, 1, recentArr) != 1 || recentArr[0] == EMPTY_VALUE) return 0;
   if(CopyBuffer(g_ma_handles[idx], 0, lookback, 1, oldArr) != 1 || oldArr[0] == EMPTY_VALUE) return 0;
   double delta = recentArr[0] - oldArr[0];
   return (delta > 0) ? 1 : ((delta < 0) ? -1 : 0);
}

//======================== VALIDAÇÃO COMPLETA MATRIOSHKA PRO ==================
bool ValidateTradeConditions(const int idx, ENUM_POSITION_TYPE dir, double entryPrice)
{
   const string sym = gSymbols[idx];
   int reqDir = (dir == POSITION_TYPE_BUY) ? 1 : -1;

   // 1. Tendência M5 (Principal)
   if(MARecentTrend(idx, InpMATrendLookback) != reqDir)
   {
      g_hudStatusLine2 = "BLOQUEADO: Tendencia M5 contraria";
      g_hudColor = clrOrange;
      return false;
   }

   // 2. Filtro Matrioshka Multi-Timeframe (M15 + H1 + H4)
   if(InpEnableMatrioshka)
   {
      int t_m15 = CheckMATrend(sym, InpTF_Macro1, InpMATrendPeriod, InpMATrendMethod, InpMATrendPrice);
      int t_h1  = CheckMATrend(sym, InpTF_Macro2, InpMATrendPeriod, InpMATrendMethod, InpMATrendPrice);
      int t_h4  = CheckMATrend(sym, InpTF_Macro3, InpMATrendPeriod, InpMATrendMethod, InpMATrendPrice);

      if(t_m15 != reqDir || t_h1 != reqDir || t_h4 != reqDir)
      {
         g_hudStatusLine2 = StringFormat("BLOQUEADO MATRIOSHKA: M15(%d) H1(%d) H4(%d)", t_m15, t_h1, t_h4);
         g_hudColor = clrOrange;
         return false;
      }
   }

   // 3. Filtro de Mercado Lateral
   if(IsMarketRanging(sym, InpTF))
   {
      g_hudStatusLine2 = "BLOQUEADO: Mercado Lateral (ADX/Range)";
      g_hudColor = clrSilver;
      return false;
   }

   // 4. Filtro VWAP Institucional (Diária, Semanal, Mensal)
   double atr_now = 0.0;
   GetATR_WindowAvg(sym, InpTF, InpATRPeriod, 5, atr_now);

   if(InpUseDailyVWAP)
   {
      double dVwap = CalcAnchoredVWAP(sym, InpTF, 0);
      if(dVwap > 0.0)
      {
         if(dir == POSITION_TYPE_BUY  && entryPrice < dVwap) { g_hudStatusLine2 = "BLOQUEADO: Preco abaixo VWAP Diaria"; g_hudColor = clrTomato; return false; }
         if(dir == POSITION_TYPE_SELL && entryPrice > dVwap) { g_hudStatusLine2 = "BLOQUEADO: Preco acima VWAP Diaria";  g_hudColor = clrTomato; return false; }
         // Evita entrar esticado demais longe da VWAP (exaustão)
         if(atr_now > 0.0 && MathAbs(entryPrice - dVwap) > (atr_now * InpMaxDistVWAP_ATR))
         {
            g_hudStatusLine2 = "BLOQUEADO: Esticado demais da VWAP Diaria";
            g_hudColor = clrGold;
            return false;
         }
      }
   }

   if(InpUseWeeklyVWAP)
   {
      double wVwap = CalcAnchoredVWAP(sym, PERIOD_M15, 1);
      if(wVwap > 0.0)
      {
         if(dir == POSITION_TYPE_BUY  && entryPrice < wVwap) { g_hudStatusLine2 = "BLOQUEADO: Preco abaixo VWAP Semanal"; g_hudColor = clrTomato; return false; }
         if(dir == POSITION_TYPE_SELL && entryPrice > wVwap) { g_hudStatusLine2 = "BLOQUEADO: Preco acima VWAP Semanal";  g_hudColor = clrTomato; return false; }
      }
   }

   if(InpUseMonthlyVWAP)
   {
      double mVwap = CalcAnchoredVWAP(sym, PERIOD_H1, 2);
      if(mVwap > 0.0)
      {
         if(dir == POSITION_TYPE_BUY  && entryPrice < mVwap) { g_hudStatusLine2 = "BLOQUEADO: Preco abaixo VWAP Mensal"; g_hudColor = clrTomato; return false; }
         if(dir == POSITION_TYPE_SELL && entryPrice > mVwap) { g_hudStatusLine2 = "BLOQUEADO: Preco acima VWAP Mensal";  g_hudColor = clrTomato; return false; }
      }
   }

   // 5. Filtro UT Bot + Hull MA + Força do Candle %
   if(InpUseUTBotFilter)
   {
      double fBuy = 50.0, fSell = 50.0;
      int utDir = CheckUTBot_HMA_Force(sym, InpTF, fBuy, fSell);
      if(utDir != reqDir)
      {
         g_hudStatusLine2 = StringFormat("BLOQUEADO UT/HMA/FORCA: C:%.0f%% V:%.0f%%", fBuy, fSell);
         g_hudColor = clrOrange;
         return false;
      }
   }

   // 6. Escudo S/R: Verifica se cabe o alvo de $5,00 antes da próxima Resistência/Suporte
   if(InpUseSRSpaceFilter && InpCloseProfitDollars > 0.0)
   {
      double reqDist = DollarsToPriceDistance(sym, InpLot, InpCloseProfitDollars);
      if(!HasClearPathToTarget(sym, InpTF_Macro1, dir, entryPrice, reqDist))
      {
         g_hudStatusLine2 = "BLOQUEADO S/R: Sem espaco livre p/ alvo $5";
         g_hudColor = clrRed;
         return false;
      }
   }

   // 7. Micro-Visor S10 (Confirmação nos candles de 10 segundos)
   if(!CheckS10MicroFlow(sym, dir))
   {
      g_hudStatusLine2 = "BLOQUEADO S10: Fluxo 10s contrario";
      g_hudColor = clrOrange;
      return false;
   }

   g_hudStatusLine2 = (dir == POSITION_TYPE_BUY) ? "SINAL APROVADO: COMPRA (CONFLUENCIA TOTAL)" : "SINAL APROVADO: VENDA (CONFLUENCIA TOTAL)";
   g_hudColor = clrLime;
   return true;
}

//======================== MINI-PAINEL HUD NO GRÁFICO =======================
void UpdateHUDPanel(const int idx)
{
   if(!InpShowHUDPanel) return;
   long cid = gCharts[idx];
   if(cid <= 0) return;

   const string sym = gSymbols[idx];
   double fB = 50.0, fS = 50.0;
   int ut = CheckUTBot_HMA_Force(sym, InpTF, fB, fS);
   double dVwap = CalcAnchoredVWAP(sym, InpTF, 0);
   double bid = SymbolInfoDouble(sym, SYMBOL_BID);

   g_hudStatusLine1 = StringFormat("MATRIOSHKA V4 | %s | Forca C:%.0f%% V:%.0f%% | VWAP_D: %.2f", sym, fB, fS, dVwap);
   g_hudStatusLine3 = StringFormat("Preco: %.2f (%s VWAP) | Alvo: $%.2f | Posicoes: %d",
                                   bid, (bid >= dVwap ? "ACIMA" : "ABAIXO"), InpCloseProfitDollars, PositionsTotal());

   string lines[3] = { g_hudStatusLine1, g_hudStatusLine2, g_hudStatusLine3 };
   color  cols[3]  = { clrAqua, g_hudColor, clrWhite };

   for(int i = 0; i < 3; i++)
   {
      string obj = HUD_PREFIX + sym + "_" + IntegerToString(i);
      if(ObjectFind(cid, obj) < 0)
      {
         ObjectCreate(cid, obj, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(cid, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(cid, obj, OBJPROP_XDISTANCE, 12);
         ObjectSetInteger(cid, obj, OBJPROP_YDISTANCE, 18 + (i * 16));
         ObjectSetString(cid, obj, OBJPROP_FONT, "Segoe UI Bold");
         ObjectSetInteger(cid, obj, OBJPROP_FONTSIZE, 9);
         ObjectSetInteger(cid, obj, OBJPROP_SELECTABLE, false);
      }
      ObjectSetString(cid, obj, OBJPROP_TEXT, lines[i]);
      ObjectSetInteger(cid, obj, OBJPROP_COLOR, cols[i]);
   }
   ChartRedraw(cid);
}

//---------------- Cálculo e desenho do Fibo (A/B) ----------
void CalculateAndDrawOnceForSymbol(const int idx)
{
   const string sym = gSymbols[idx];
   if(sym=="") return;
   SymbolSelect(sym, true);

   long cid = gCharts[idx];
   if(cid<=0 || ChartSymbol(cid)!=sym) { cid = GetOrOpenChart(sym); gCharts[idx] = cid; }
   if(cid<=0) return;

   EnsureChartTF(cid, sym, InpTF);

   double aTop, aBot; datetime aTopT, aBotT; int aTopShift, aBotShift;
   bool haveA=false;

   if(InpAUseShift1)
   {
      datetime t1; double o1,h1,l1,c1;
      if(!CopyBar(sym, InpTF, 1, t1,o1,h1,l1,c1)) return;
      aTop=aBot=c1; aTopT=aBotT=t1; aTopShift=aBotShift=1; haveA=true;
   }
   else
   {
      int aBars = (InpPriorBars  < 2 ? 2 : InpPriorBars);
      int bBarsTmp = (InpRecentBars < 1 ? 1 : InpRecentBars);
      haveA = WindowCloseExtremes(sym, InpTF, 1 + bBarsTmp, aBars, aTop, aTopT, aTopShift, aBot, aBotT, aBotShift);
      if(!haveA) return;
   }

   int bBars = (InpRecentBars < 1 ? 1 : InpRecentBars);
   double bTop, bBot; datetime bTopT, bBotT; int bTopShift, bBotShift;
   if(!WindowCloseExtremes(sym, InpTF, 1, bBars, bTop, bTopT, bTopShift, bBot, bBotT, bBotShift)) return;

   if(DrawFibo(cid, OBJ_FIBO_BUY_BASE + sym, aBotT, aBot, bTopT, bTop, InpColorBuy))
   {
      g_buyA[idx]=aBot; g_buyAt[idx]=aBotT; g_buyB[idx]=bTop; g_buyBt[idx]=bTopT;
   }
   if(DrawFibo(cid, OBJ_FIBO_SELL_BASE + sym, aTopT, aTop, bBotT, bBot, InpColorSell))
   {
      g_sellA[idx]=aTop; g_sellAt[idx]=aTopT; g_sellB[idx]=bBot; g_sellBt[idx]=bBotT;
   }
   ChartRedraw(cid);
}

//==================== Trading helpers =====================
bool HasOpenPosition(const string sym)
{
   if(!InpOnlyOnePositionPerSymbol) return false;
   for(int i=PositionsTotal()-1; i>=0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) == sym) return true;
   }
   return false;
}

bool CheckSpreadOK(const string sym, const int maxSpreadPoints)
{
   MqlTick tk;
   if(!SymbolInfoTick(sym, tk)) return false;
   int spread_points = (int)MathRound((tk.ask - tk.bid)/GetPoint(sym));
   return (spread_points <= maxSpreadPoints);
}

bool GetMA_ClosedNow(const int idx, double &ma1)
{
   if(g_ma_handles[idx] == INVALID_HANDLE) return false;
   double buf[1];
   if(CopyBuffer(g_ma_handles[idx], 0, 1, 1, buf) != 1 || buf[0]==EMPTY_VALUE) return false;
   ma1 = buf[0];
   return true;
}

bool InitTrackingOnEntry(const int idx)
{
   double ma_now;
   if(!GetMA_ClosedNow(idx, ma_now)) return false;
   g_ma_peak[idx] = ma_now; g_ma_trough[idx] = ma_now; g_trackActive[idx] = true;
   return true;
}

double NormalizeVolume(string symbol, double volume)
{
   double min_v = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   double max_v = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
   double step  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0) return volume;
   volume = MathRound(volume / step) * step;
   return MathMax(min_v, MathMin(max_v, volume));
}

bool CheckTradingConditions(const string symbol)
{
   if(SymbolInfoInteger(symbol, SYMBOL_TRADE_MODE) != SYMBOL_TRADE_MODE_FULL) return false;
   if(!TerminalInfoInteger(TERMINAL_CONNECTED)) return false;
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED)) return false;
   return true;
}

bool SendBuyAtBreak(const int idx, const double entryPrice)
{
   const string sym = gSymbols[idx];
   if(!g_readyToTrade[idx] || HasOpenPosition(sym) || !CheckSpreadOK(sym, InpMaxSpreadPoints) || !CheckTradingConditions(sym)) return false;
   if(TimeCurrent() - last_buy_attempt < 60) return false;

   double vol = NormalizeVolume(sym, InpLot);
   trade.SetExpertMagicNumber(MAGIC_NUMBER);
   trade.SetDeviationInPoints(InpDeviationPoints);

   bool ok = trade.Buy(vol, sym, 0.0, 0.0, 0.0, "FIBO_V4_BUY");
   last_buy_attempt = TimeCurrent();
   if(!ok) return false;

   InitTrackingOnEntry(idx);
   g_trailingOn[idx] = true;
   datetime t1; double o1,h1,l1,c1;
   if(CopyBar(sym, InpTF, 1, t1,o1,h1,l1,c1)) g_lastClosedBarTime[idx] = t1;
   return true;
}

bool SendSellAtBreak(const int idx, const double entryPrice)
{
   const string sym = gSymbols[idx];
   if(!g_readyToTrade[idx] || HasOpenPosition(sym) || !CheckSpreadOK(sym, InpMaxSpreadPoints) || !CheckTradingConditions(sym)) return false;
   if(TimeCurrent() - last_sell_attempt < 60) return false;

   double vol = NormalizeVolume(sym, InpLot);
   trade.SetExpertMagicNumber(MAGIC_NUMBER);
   trade.SetDeviationInPoints(InpDeviationPoints);

   bool ok = trade.Sell(vol, sym, 0.0, 0.0, 0.0, "FIBO_V4_SELL");
   last_sell_attempt = TimeCurrent();
   if(!ok) return false;

   InitTrackingOnEntry(idx);
   g_trailingOn[idx] = true;
   datetime t1; double o1,h1,l1,c1;
   if(CopyBar(sym, InpTF, 1, t1,o1,h1,l1,c1)) g_lastClosedBarTime[idx] = t1;
   return true;
}

//===================== Gestão de Saída =====================
int GetPositionType(const string sym, double &price_open, ulong &ticket_out)
{
   ticket_out = 0;
   for(int i=PositionsTotal()-1; i>=0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != sym || (long)PositionGetInteger(POSITION_MAGIC) != MAGIC_NUMBER) continue;
      ticket_out = ticket;
      price_open = PositionGetDouble(POSITION_PRICE_OPEN);
      return (int)PositionGetInteger(POSITION_TYPE);
   }
   return -1;
}

void AfterClose_SetCooldownAndBlock(const int idx)
{
   g_readyToTrade[idx]  = false;
   g_lastCloseTime[idx] = TimeCurrent();
   g_trackActive[idx]   = false;
   g_trailingOn[idx]    = false;
}

void ManageExit(const int idx)
{
   const string sym = gSymbols[idx];
   double open_price=0.0; ulong ticket=0;
   int type = GetPositionType(sym, open_price, ticket);
   if(type<0) { g_trackActive[idx]=false; return; }
   if(!PositionSelectByTicket(ticket)) return;

   if(InpCloseProfitDollars > 0.0)
   {
      double profit = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if(profit >= InpCloseProfitDollars)
      {
         if(trade.PositionClose(ticket))
         {
            AfterClose_SetCooldownAndBlock(idx);
            if(InpRecalcFiboAfterClose) CalculateAndDrawOnceForSymbol(idx);
         }
         return;
      }
      return;
   }

   double ma_now;
   if(!GetMA_ClosedNow(idx, ma_now)) return;
   if(type==POSITION_TYPE_BUY)
   {
      if(ma_now > g_ma_peak[idx]) g_ma_peak[idx] = ma_now;
      if(g_ma_peak[idx] > 0.0 && (g_ma_peak[idx]-ma_now)/g_ma_peak[idx]*100.0 >= InpEMAReversalPct)
      {
         if(trade.PositionClose(ticket)) { AfterClose_SetCooldownAndBlock(idx); if(InpRecalcFiboAfterClose) CalculateAndDrawOnceForSymbol(idx); }
      }
   }
   else if(type==POSITION_TYPE_SELL)
   {
      if(g_ma_trough[idx] == 0.0 || ma_now < g_ma_trough[idx]) g_ma_trough[idx] = ma_now;
      if(g_ma_trough[idx] > 0.0 && (ma_now-g_ma_trough[idx])/g_ma_trough[idx]*100.0 >= InpEMAReversalPct)
      {
         if(trade.PositionClose(ticket)) { AfterClose_SetCooldownAndBlock(idx); if(InpRecalcFiboAfterClose) CalculateAndDrawOnceForSymbol(idx); }
      }
   }
}

void CheckBreaks618ForSymbol(const int idx)
{
   if(!g_readyToTrade[idx]) return;
   const string sym = gSymbols[idx];
   if(sym=="" || !CheckTradingConditions(sym) || HasOpenPosition(sym)) return;

   datetime t1; double o1,h1,l1,c1;
   if(!CopyBar(sym, InpTF, 1, t1,o1,h1,l1,c1)) return;

   // BUY
   if(g_buyA[idx]>0.0 && g_buyB[idx]>0.0 && MathAbs(g_buyB[idx]-g_buyA[idx]) > _Point)
   {
      double lvlBuy = g_buyB[idx] - 0.618*(g_buyB[idx] - g_buyA[idx]);
      if(c1 > lvlBuy)
      {
         double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
         if(ValidateTradeConditions(idx, POSITION_TYPE_BUY, ask))
            SendBuyAtBreak(idx, ask);
      }
   }

   // SELL
   if(g_sellA[idx]>0.0 && g_sellB[idx]>0.0 && MathAbs(g_sellA[idx]-g_sellB[idx]) > _Point)
   {
      double lvlSell = g_sellB[idx] + 0.618*(g_sellA[idx] - g_sellB[idx]);
      if(c1 < lvlSell)
      {
         double bid = SymbolInfoDouble(sym, SYMBOL_BID);
         if(ValidateTradeConditions(idx, POSITION_TYPE_SELL, bid))
            SendSellAtBreak(idx, bid);
      }
   }
}

bool IsOurPositionOpen(const string sym)
{
   for(int i=PositionsTotal()-1; i>=0; --i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket!=0 && PositionSelectByTicket(ticket) && PositionGetString(POSITION_SYMBOL)==sym && (long)PositionGetInteger(POSITION_MAGIC)==MAGIC_NUMBER)
         return true;
   }
   return false;
}

void TrailingFiboUpdateIfNeeded(const int idx)
{
   const string sym = gSymbols[idx];
   if(sym=="" || !g_trailingOn[idx]) return;
   if(!IsOurPositionOpen(sym)) { g_trailingOn[idx] = false; return; }

   datetime t1; double o1,h1,l1,c1;
   if(!CopyBar(sym, InpTF, 1, t1,o1,h1,l1,c1)) return;
   if(g_lastClosedBarTime[idx] == 0 || t1 != g_lastClosedBarTime[idx])
   {
      CalculateAndDrawOnceForSymbol(idx);
      g_lastClosedBarTime[idx] = t1;
   }
}

void CheckTotalProfitAndMaybeClose()
{
   if(InpTotalProfitTarget <= 0.0) return;
   double totalProfit = 0.0;
   for(int i=PositionsTotal()-1; i>=0; --i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket!=0 && PositionSelectByTicket(ticket) && (long)PositionGetInteger(POSITION_MAGIC)==MAGIC_NUMBER)
         totalProfit += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
   if(totalProfit < InpTotalProfitTarget) return;

   for(int i=PositionsTotal()-1; i>=0; --i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket!=0 && PositionSelectByTicket(ticket) && (long)PositionGetInteger(POSITION_MAGIC)==MAGIC_NUMBER)
         trade.PositionClose(ticket);
   }
}

//================== Ciclo de vida ===========================
int OnInit()
{
   int n = ArraySize(InpSymbolsList);
   if(n<=0) return INIT_FAILED;
   ArrayResize(gSymbols, n);
   for(int i=0;i<n;i++) gSymbols[i] = TrimStr(InpSymbolsList[i]);

   ArrayResize(gCharts, n); ArrayInitialize(gCharts, 0);
   ArrayResize(g_buyA, n); ArrayInitialize(g_buyA, 0.0);
   ArrayResize(g_buyB, n); ArrayInitialize(g_buyB, 0.0);
   ArrayResize(g_buyAt, n); ArrayInitialize(g_buyAt, 0);
   ArrayResize(g_buyBt, n); ArrayInitialize(g_buyBt, 0);
   ArrayResize(g_sellA, n); ArrayInitialize(g_sellA, 0.0);
   ArrayResize(g_sellB, n); ArrayInitialize(g_sellB, 0.0);
   ArrayResize(g_sellAt, n); ArrayInitialize(g_sellAt, 0);
   ArrayResize(g_sellBt, n); ArrayInitialize(g_sellBt, 0);

   ArrayResize(g_ma_handles, n); ArrayInitialize(g_ma_handles, INVALID_HANDLE);
   ArrayResize(g_adx_handles, n); ArrayInitialize(g_adx_handles, INVALID_HANDLE);
   ArrayResize(g_atr_handles, n); ArrayInitialize(g_atr_handles, INVALID_HANDLE);

   ArrayResize(g_readyToTrade, n); ArrayInitialize(g_readyToTrade, true);
   ArrayResize(g_lastCloseTime, n); ArrayInitialize(g_lastCloseTime, 0);
   ArrayResize(g_trackActive, n); ArrayInitialize(g_trackActive, false);
   ArrayResize(g_ma_peak, n); ArrayInitialize(g_ma_peak, 0.0);
   ArrayResize(g_ma_trough, n); ArrayInitialize(g_ma_trough, 0.0);
   ArrayResize(g_trailingOn, n); ArrayInitialize(g_trailingOn, false);
   ArrayResize(g_lastClosedBarTime, n); ArrayInitialize(g_lastClosedBarTime, 0);

   for(int i=0;i<n;i++)
   {
      const string sym = gSymbols[i];
      SymbolSelect(sym, true);
      long cid = GetOrOpenChart(sym);
      gCharts[i] = cid;
      if(cid>0) EnsureChartTF(cid, sym, InpTF);

      g_ma_handles[i]  = iMA(sym, InpTF, InpMALength, 0, MODE_SMA, PRICE_CLOSE);
      g_adx_handles[i] = iADX(sym, InpTF, InpADXPeriod);
      g_atr_handles[i] = iATR(sym, InpTF, InpATRPeriod);

      CalculateAndDrawOnceForSymbol(i);
   }

   if(InpRefreshSeconds < 1) return INIT_PARAMETERS_INCORRECT;
   EventSetTimer(InpRefreshSeconds);
   trade.SetExpertMagicNumber(MAGIC_NUMBER);
   trade.SetDeviationInPoints(InpDeviationPoints);
   return INIT_SUCCEEDED;
}

void OnTimer()
{
   int n = ArraySize(gSymbols);
   for(int i=0;i<n;i++)
   {
      TrailingFiboUpdateIfNeeded(i);

      if(!g_readyToTrade[i])
      {
         if(InpCooldownSeconds <= 0 || (int)(TimeCurrent() - g_lastCloseTime[i]) >= InpCooldownSeconds)
            g_readyToTrade[i] = true;
      }

      CheckBreaks618ForSymbol(i);
      ManageExit(i);
      UpdateHUDPanel(i);
   }
   CheckTotalProfitAndMaybeClose();
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, HUD_PREFIX);
   for(int i=0;i<ArraySize(g_ma_handles);i++)
   {
      if(g_ma_handles[i]  != INVALID_HANDLE) IndicatorRelease(g_ma_handles[i]);
      if(g_adx_handles[i] != INVALID_HANDLE) IndicatorRelease(g_adx_handles[i]);
      if(g_atr_handles[i] != INVALID_HANDLE) IndicatorRelease(g_atr_handles[i]);
   }
}