//+------------------------------------------------------------------+
//|                                  FiboAutoCharts_V6_ESCADA_PRO.mq5|
//|           MetaTreidar.com.br // Robo Fibo + Escada Progressiva   |
//|   Sem SL Inicial + Trava $0.25 + Escada $0.75/$3/$7 + Cockpit    |
//+------------------------------------------------------------------+
#property copyright "MetaTreidar.com.br - Fabiano Correia Pires Monteiro"
#property link      "https://www.metatreidar.com.br"
#property version   "6.00"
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

//========================= Inputs ===========================
input group "=== 1. CONFIGURACOES PRINCIPAIS FIBO ==="
input bool               InpForceTF                  = true;
input ENUM_TIMEFRAMES    InpTF                       = PERIOD_M5;
input int                InpRecentBars               = 100;   // Janela B (recente)
input int                InpPriorBars                = 50;    // Janela A (anterior)
input bool               InpAUseShift1               = false;
input int                InpRefreshSeconds           = 1;

input group "=== 2. ESCADA DE STOP MOVEL PROGRESSIVO (USD) ==="
input int                MAGIC_NUMBER                = 47744774;
input double             InpLot                      = 0.01;
input int                InpDeviationPoints          = 30;
input int                InpMaxSpreadPoints          = 40;
input bool               InpOnlyOnePositionPerSymbol = true;
input bool               InpUsarEscadaProgressiva    = true;  // Ativa sua escada de $0.25 -> $0.75 -> $3 -> $7
input double             InpGatilhoInicialUSD        = 0.25;  // Ativa trava ao bater $0.25
input double             InpTravaInicialUSD          = 0.25;  // Piso travado ao bater $0.25 (use 0.15 se quiser margem)
input double             InpAlvoMaximoHardUSD        = 0.0;   // 0 = deixa correr infinito na escada!
input int                InpCooldownSeconds          = 120;   // Pausa apos fechar (s)
input bool               InpRecalcFiboAfterClose     = true;

input group "=== 3. BLINDAGEM ANTI-DD (VERIFICACAO DE ENTRADA) ==="
input bool               InpUseRadar6TF              = true;  // Exige Placar Macro >= Minimo
input int                InpMinTFsAlinhados          = 4;     // Minimo de TFs (de 6) alinhados
input bool               InpUseProjFilter            = true;  // Exige projecao +15m a favor
input double             InpMinProj15mPts            = 60.0;  // Projecao minima em pontos (+15m)
input double             InpMaxDistEMA20_ATR         = 1.8;   // ANTI-ESTILINGUE: nao entra se longe demais da EMA20
input int                InpJanelaVelSeg             = 15;

input group "=== 4. FILTRO VWAP INSTITUCIONAL & UT BOT ==="
input bool               InpUseDailyVWAP             = true;  // Preco a favor da VWAP Diaria
input bool               InpUseWeeklyVWAP            = true;  // Preco a favor da VWAP Semanal
input double             InpMaxDistVWAP_ATR          = 3.0;   // Bloqueia exaustao longe da VWAP
input bool               InpUseUTBotFilter           = true;  // UT Bot + Hull MA + Forca Candle
input double             InpUtKey                    = 3.0;
input int                InpUtAtr                    = 1;
input int                InpHmaPeriodo               = 31;
input double             InpMinCandleForcePct        = 55.0;  // Forca minima C% ou V%

input group "=== 5. ESCUDO S/R & LATERALIDADE ==="
input bool               InpUseSRSpaceFilter         = true;  // Verifica se cabe pelo menos $0.50 antes da S/R
input double             InpMinSpaceCheckUSD         = 0.50;  // Espaco livre minimo exigido ate S/R
input int                InpSRLookback               = 300;
input int                InpSRPivotDepth             = 3;
input int                InpADXPeriod                = 14;
input double             InpADXMin                   = 16.0;
input int                InpATRPeriod                = 14;
input double             InpRangeATRMult             = 1.8;
input int                InpSidewaysWindow           = 70;

input group "=== 6. VISUAL DO PAINEL COCKPIT ==="
input ENUM_BASE_CORNER   InpCantoPainel              = CORNER_LEFT_LOWER;
input int                InpPainelX                  = 18;
input int                InpPainelY                  = 22;
input color              InpCorFundo                 = C'12,18,32';
input color              InpCorBorda                 = clrDeepSkyBlue;
input color              InpColorBuy                 = clrLime;
input color              InpColorSell                = clrTomato;

//====================== Constantes OBJ ======================
#define OBJ_FIBO_BUY_BASE     "FIBO_Buy_"
#define OBJ_FIBO_SELL_BASE    "FIBO_Sell_"
#define PFX                   "MT_FAC6_"

//===================== Estruturas & Globais =================
struct TFNode
{
   ENUM_TIMEFRAMES tf;
   string          nome;
   int             h20;
   int             h50;
   int             h200;
   double          v20;
   double          v50;
   double          v200;
   double          dist20_50;
   double          dist20_50_ant;
   double          velPtsMin;
   int             direcao;
};

TFNode   g_radar[6];
ulong    g_ultimaAmostraMs = 0;

string   gSymbols[];
long     gCharts[];

double   g_buyA[];   datetime g_buyAt[];
double   g_buyB[];   datetime g_buyBt[];
double   g_sellA[];  datetime g_sellAt[];
double   g_sellB[];  datetime g_sellBt[];

int      g_adx_handles[];
int      g_atr_handles[];

bool     g_readyToTrade[];
datetime g_lastCloseTime[];
bool     g_trailingOn[];
datetime g_lastClosedBarTime[];

// Memória da Escada Progressiva por Ticket
ulong    g_escadaTicket     = 0;
double   g_picoLucroUSD     = 0.0;
double   g_pisoProtegidoUSD = -999999.0;
bool     g_escadaAtivada    = false;
string   g_faixaEscadaTxt   = "AGUARDANDO GATILHO ($0.25)";

datetime last_buy_attempt   = 0;
datetime last_sell_attempt  = 0;

// Estado Interativo do Cockpit
bool     g_roboAtivo        = true;
bool     g_painelMinimizado = false;
string   g_motivoStatus     = "AGUARDANDO ROMPIMENTO FIBO 61.8...";
color    g_corStatus        = clrAqua;

//======================== Utils ============================
string TrimStr(string s){ StringTrimLeft(s); StringTrimRight(s); return s; }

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

double GetPoint(const string sym)
{
   double pt=0.0;
   if(!SymbolInfoDouble(sym, SYMBOL_POINT, pt) || pt<=0.0)
   {
      int d = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      pt = MathPow(10.0, -(d <= 0 ? (int)Digits() : d));
   }
   return pt;
}

double DollarsToPriceDistance(const string sym, double lot, double dollars)
{
   double tv = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0.0 || ts <= 0.0 || lot <= 0.0) return 0.0;
   return (dollars / (lot * tv)) * ts;
}

bool LerUltimoValorMA(int handle, double &valor)
{
   if(handle == INVALID_HANDLE) return false;
   double buf[2];
   int copied = CopyBuffer(handle, 0, 0, 2, buf);
   if(copied <= 0) return false;
   double v = (copied == 2 && buf[1] > 0.0 && buf[1] != EMPTY_VALUE) ? buf[1] : buf[0];
   if(v <= 0.0 || v == EMPTY_VALUE) return false;
   valor = v;
   return true;
}

//======================== CÁLCULO DA SUA ESCADA PROGRESSIVA =================
// Calcula exatamente o piso protegido em USD baseado no Pico de Lucro atingido
double CalcularPisoEscadaUSD(double picoUSD, string &faixaOut)
{
   if(picoUSD < InpGatilhoInicialUSD)
   {
      faixaOut = StringFormat("AGUARDANDO $%.2f (Atual: $%.2f)", InpGatilhoInicialUSD, picoUSD);
      return -999999.0; // Ainda não ativou
   }

   // Fase 1: Entre $0.25 e $0.74 -> Fica travado em $0.25 (ou InpTravaInicialUSD)
   if(picoUSD < 0.75)
   {
      faixaOut = StringFormat("FAIXA 1 (TRAVA INICIAL $%.2f)", InpTravaInicialUSD);
      return InpTravaInicialUSD;
   }

   // Fase 2: De $0.75 até $2.99 -> Em $0.75 protege $0.35, e sobe $0.10 a cada $0.25
   // Ex: 0.75->0.35 | 1.00->0.45 | 1.25->0.55 | 1.50->0.65 | 1.75->0.75 | 2.75->1.15
   if(picoUSD < 3.00)
   {
      int degraus = (int)MathFloor((picoUSD - 0.75 + 0.00001) / 0.25);
      double piso = 0.35 + (degraus * 0.10);
      faixaOut = StringFormat("FAIXA 2 (+0.10 a cada +0.25 | Degrau %d)", degraus + 1);
      return NormalizeDouble(piso, 2);
   }

   // Fase 3: De $3.00 até $6.99 -> Sobe $0.50 a cada $1.00
   // Base em $3.00 = $1.25 (continuidade exata de 2.75->1.15 + 0.10)
   if(picoUSD < 7.00)
   {
      int degraus = (int)MathFloor((picoUSD - 3.00 + 0.00001) / 1.00);
      double piso = 1.25 + (degraus * 0.50);
      faixaOut = StringFormat("FAIXA 3 (+0.50 a cada +1.00 | Degrau %d)", degraus + 1);
      return NormalizeDouble(piso, 2);
   }

   // Fase 4: A partir de $7.00 -> Sobe $1.00 a cada $1.00 (1 pra 1)
   // Base em $7.00 = $3.25 (continuidade exata de 6.00->2.75 + 0.50)
   int degraus = (int)MathFloor((picoUSD - 7.00 + 0.00001) / 1.00);
   double piso = 3.25 + (degraus * 1.00);
   faixaOut = StringFormat("FAIXA 4 TURBO (+1.00 a cada +1.00 | Degrau %d)", degraus + 1);
   return NormalizeDouble(piso, 2);
}

//======================== RADAR 6-TF & PROJECAO 5/10/15m ===================
void AtualizarRadar6TF(const string sym)
{
   ulong agoraMs = GetTickCount64();
   ulong janelaMs = (ulong)MathMax(5, InpJanelaVelSeg) * 1000;
   bool atualizarDerivada = (g_ultimaAmostraMs == 0 || (agoraMs - g_ultimaAmostraMs) >= janelaMs);
   double dtMin = (g_ultimaAmostraMs > 0) ? MathMax(0.08, (double)(agoraMs - g_ultimaAmostraMs) / 60000.0) : 0.25;
   double pt = GetPoint(sym);

   for(int i = 0; i < 6; i++)
   {
      double v20, v50, v200;
      if(!LerUltimoValorMA(g_radar[i].h20,  v20))  continue;
      if(!LerUltimoValorMA(g_radar[i].h50,  v50))  continue;
      if(!LerUltimoValorMA(g_radar[i].h200, v200)) continue;

      g_radar[i].v20  = v20;
      g_radar[i].v50  = v50;
      g_radar[i].v200 = v200;
      g_radar[i].dist20_50 = MathAbs(v20 - v50) / pt;

      if(v20 > v50 && v50 > v200)      g_radar[i].direcao = +1;
      else if(v20 < v50 && v50 < v200) g_radar[i].direcao = -1;
      else                             g_radar[i].direcao = 0;

      if(atualizarDerivada)
      {
         double signedDist = (v20 - v50) / pt;
         if(g_radar[i].dist20_50_ant != 0.0)
            g_radar[i].velPtsMin = (signedDist - g_radar[i].dist20_50_ant) / dtMin;
         g_radar[i].dist20_50_ant = signedDist;
      }
   }

   if(atualizarDerivada)
      g_ultimaAmostraMs = agoraMs;
}

void GetRadarPlacar(int &qtdAlta, int &qtdBaixa, double &proj5m, double &proj10m, double &proj15m, double fCompraPct, double atrPts)
{
   qtdAlta = 0; qtdBaixa = 0;
   for(int i = 0; i < 6; i++)
   {
      if(g_radar[i].direcao == 1) qtdAlta++;
      else if(g_radar[i].direcao == -1) qtdBaixa++;
   }

   double ritmo = (g_radar[0].velPtsMin * 0.4) + (g_radar[1].velPtsMin * 0.6);
   if(MathAbs(ritmo) < 1.0 && atrPts > 0.0)
      ritmo = ((fCompraPct - 50.0) / 50.0) * atrPts * 0.08;

   proj5m  = ritmo * 5.0;
   proj10m = ritmo * 10.0;
   proj15m = ritmo * 15.0;
}

//======================== VWAP ANCORADA D/W ================================
double CalcAnchoredVWAP(const string sym, ENUM_TIMEFRAMES tf, int mode /*0=Daily, 1=Weekly*/)
{
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   int barsToCopy = (mode == 0) ? 300 : 1500;
   int copied = CopyRates(sym, tf, 0, barsToCopy, rates);
   if(copied <= 1) return 0.0;

   MqlDateTime dt0;
   TimeToStruct(rates[0].time, dt0);

   int startIdx = 0;
   for(int i = 1; i < copied; i++)
   {
      MqlDateTime dti;
      TimeToStruct(rates[i].time, dti);
      bool samePeriod = false;
      if(mode == 0) samePeriod = (dti.day == dt0.day && dti.mon == dt0.mon && dti.year == dt0.year);
      else
      {
         datetime w0 = rates[0].time - dt0.day_of_week * 86400;
         datetime wi = rates[i].time - dti.day_of_week * 86400;
         MqlDateTime dw0, dwi;
         TimeToStruct(w0, dw0); TimeToStruct(wi, dwi);
         samePeriod = (dw0.day == dwi.day && dw0.mon == dwi.mon && dw0.year == dwi.year);
      }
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

//======================== UT BOT + HULL MA + FORCA CANDLE ==================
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

int CheckUTBot_HMA_Force(const string sym, ENUM_TIMEFRAMES tf, double &outForceBuy, double &outForceSell)
{
   outForceBuy = 50.0; outForceSell = 50.0;
   int need = MathMax(InpHmaPeriodo + 30, 80);
   MqlRates r[];
   ArraySetAsSeries(r, false);
   int n = CopyRates(sym, tf, 0, need, r);
   if(n < InpHmaPeriodo + 10) return 0;

   double trail[], diff[], hma[], atr[], haO[], haC[], cl[];
   ArrayResize(trail, n); ArrayResize(diff, n); ArrayResize(hma, n);
   ArrayResize(atr, n); ArrayResize(haO, n); ArrayResize(haC, n); ArrayResize(cl, n);

   int half = MathMax(1, (int)MathRound(InpHmaPeriodo / 2.0));
   int sqn  = MathMax(1, (int)MathRound(MathSqrt((double)InpHmaPeriodo)));
   int atrP = MathMax(1, InpUtAtr);

   for(int i = 0; i < n; i++)
   {
      cl[i] = r[i].close;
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

   for(int i = 0; i < n; i++) hma[i] = WmaArr(diff, i, sqn);

   int lastClosed = n - 2;
   bool utBull = (haC[lastClosed] > trail[lastClosed]);
   bool utBear = (haC[lastClosed] < trail[lastClosed]);
   bool hmaUp  = (hma[lastClosed] > hma[lastClosed - 1]);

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

//======================== ESCUDO S/R & LATERALIDADE ========================
bool HasClearPathToTarget(const string sym, ENUM_TIMEFRAMES tf, ENUM_POSITION_TYPE dir, double currentPrice, double requiredDist)
{
   if(!InpUseSRSpaceFilter || requiredDist <= 0.0) return true;
   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   int copied = CopyRates(sym, tf, 1, InpSRLookback, rates);
   if(copied < InpSRPivotDepth * 2 + 5) return true;

   if(dir == POSITION_TYPE_BUY)
   {
      for(int i = InpSRPivotDepth; i < copied - InpSRPivotDepth; i++)
      {
         bool isHigh = true;
         for(int d = 1; d <= InpSRPivotDepth; d++)
            if(rates[i].high <= rates[i-d].high || rates[i].high < rates[i+d].high) { isHigh = false; break; }
         if(isHigh && rates[i].high > currentPrice && (rates[i].high - currentPrice) < requiredDist) return false;
      }
   }
   else
   {
      for(int i = InpSRPivotDepth; i < copied - InpSRPivotDepth; i++)
      {
         bool isLow = true;
         for(int d = 1; d <= InpSRPivotDepth; d++)
            if(rates[i].low >= rates[i-d].low || rates[i].low > rates[i+d].low) { isLow = false; break; }
         if(isLow && rates[i].low < currentPrice && (currentPrice - rates[i].low) < requiredDist) return false;
      }
   }
   return true;
}

bool GetADX_WindowAvg(const int idx, int lookback, double &adx_avg)
{
   if(g_adx_handles[idx] == INVALID_HANDLE) return false;
   double buf[];
   int copied = CopyBuffer(g_adx_handles[idx], 0, 1, MathMax(2, lookback), buf);
   if(copied <= 0) return false;
   double sum = 0.0; int cnt = 0;
   for(int i=0;i<copied;i++) if(buf[i]!=EMPTY_VALUE){ sum += buf[i]; cnt++; }
   if(cnt==0) return false;
   adx_avg = sum / cnt;
   return true;
}

bool GetATR_WindowAvg(const int idx, int lookback, double &atr_avg)
{
   if(g_atr_handles[idx] == INVALID_HANDLE) return false;
   double buf[];
   int copied = CopyBuffer(g_atr_handles[idx], 0, 1, MathMax(2, lookback), buf);
   if(copied <= 0) return false;
   double sum = 0.0; int cnt = 0;
   for(int i=0;i<copied;i++) if(buf[i]!=EMPTY_VALUE){ sum += buf[i]; cnt++; }
   if(cnt==0) return false;
   atr_avg = sum / cnt;
   return true;
}

bool IsMarketRanging(const int idx)
{
   const string sym = gSymbols[idx];
   const int L = MathMax(2, InpSidewaysWindow);
   double adx_avg;
   if(GetADX_WindowAvg(idx, L, adx_avg) && adx_avg < InpADXMin) return true;

   double H[], L_arr[], atr_avg;
   if(CopyHigh(sym, InpTF, 1, L, H)==L && CopyLow(sym, InpTF, 1, L, L_arr)==L && GetATR_WindowAvg(idx, L, atr_avg))
   {
      double hh = H[0], ll = L_arr[0];
      for(int i=1;i<L;i++) { if(H[i] > hh) hh = H[i]; if(L_arr[i] < ll) ll = L_arr[i]; }
      if(atr_avg > 0.0 && (hh - ll) < (InpRangeATRMult * atr_avg)) return true;
   }
   return false;
}

//======================== VALIDACAO ANTI-DD COCKPIT PRO ====================
bool ValidateTradeConditions(const int idx, ENUM_POSITION_TYPE dir, double entryPrice)
{
   if(!g_roboAtivo)
   {
      g_motivoStatus = "PAUSADO PELO USUARIO NO PAINEL";
      g_corStatus = clrGold;
      return false;
   }

   const string sym = gSymbols[idx];
   int reqDir = (dir == POSITION_TYPE_BUY) ? 1 : -1;

   double fBuy = 50.0, fSell = 50.0;
   int utDir = CheckUTBot_HMA_Force(sym, InpTF, fBuy, fSell);
   double atrNow = 0.0;
   GetATR_WindowAvg(idx, 5, atrNow);

   int qAlta = 0, qBaixa = 0;
   double p5 = 0, p10 = 0, p15 = 0;
   GetRadarPlacar(qAlta, qBaixa, p5, p10, p15, fBuy, atrNow / GetPoint(sym));

   // 1. Placar 6-TF (M1 a H4)
   if(InpUseRadar6TF)
   {
      if(dir == POSITION_TYPE_BUY && qAlta < InpMinTFsAlinhados)
      {
         g_motivoStatus = StringFormat("BLOQUEADO RADAR: So %d/6 TFs em Alta (Min: %d)", qAlta, InpMinTFsAlinhados);
         g_corStatus = clrOrange;
         return false;
      }
      if(dir == POSITION_TYPE_SELL && qBaixa < InpMinTFsAlinhados)
      {
         g_motivoStatus = StringFormat("BLOQUEADO RADAR: So %d/6 TFs em Baixa (Min: %d)", qBaixa, InpMinTFsAlinhados);
         g_corStatus = clrOrange;
         return false;
      }
   }

   // 2. Filtro Anti-Estilingue (Não compra longe demais da EMA 20 do M5)
   if(InpMaxDistEMA20_ATR > 0.0 && atrNow > 0.0 && g_radar[1].v20 > 0.0)
   {
      double distEma20 = MathAbs(entryPrice - g_radar[1].v20);
      if(distEma20 > atrNow * InpMaxDistEMA20_ATR)
      {
         g_motivoStatus = "BLOQUEADO ANTI-TOPO: Preco esticado longe da EMA20 M5";
         g_corStatus = clrGold;
         return false;
      }
   }

   // 3. Projeção Espaço-Tempo +15 min
   if(InpUseProjFilter)
   {
      if(dir == POSITION_TYPE_BUY && p15 < InpMinProj15mPts)
      {
         g_motivoStatus = StringFormat("BLOQUEADO PROJ +15m: %+.0f pts (Min: +%.0f pts)", p15, InpMinProj15mPts);
         g_corStatus = clrOrange;
         return false;
      }
      if(dir == POSITION_TYPE_SELL && p15 > -InpMinProj15mPts)
      {
         g_motivoStatus = StringFormat("BLOQUEADO PROJ +15m: %+.0f pts (Min: -%.0f pts)", p15, InpMinProj15mPts);
         g_corStatus = clrOrange;
         return false;
      }
   }

   // 4. Mercado Lateral
   if(IsMarketRanging(idx))
   {
      g_motivoStatus = "BLOQUEADO: Mercado Lateral (ADX/Range baixo)";
      g_corStatus = clrSilver;
      return false;
   }

   // 5. VWAP Diária e Semanal
   if(InpUseDailyVWAP)
   {
      double dVwap = CalcAnchoredVWAP(sym, InpTF, 0);
      if(dVwap > 0.0)
      {
         if(dir == POSITION_TYPE_BUY  && entryPrice < dVwap) { g_motivoStatus = "BLOQUEADO: Preco abaixo da VWAP Diaria"; g_corStatus = clrTomato; return false; }
         if(dir == POSITION_TYPE_SELL && entryPrice > dVwap) { g_motivoStatus = "BLOQUEADO: Preco acima da VWAP Diaria";  g_corStatus = clrTomato; return false; }
         if(atrNow > 0.0 && MathAbs(entryPrice - dVwap) > (atrNow * InpMaxDistVWAP_ATR))
         {
            g_motivoStatus = "BLOQUEADO: Esticado demais longe da VWAP";
            g_corStatus = clrGold;
            return false;
         }
      }
   }

   if(InpUseWeeklyVWAP)
   {
      double wVwap = CalcAnchoredVWAP(sym, PERIOD_M15, 1);
      if(wVwap > 0.0)
      {
         if(dir == POSITION_TYPE_BUY  && entryPrice < wVwap) { g_motivoStatus = "BLOQUEADO: Preco abaixo da VWAP Semanal"; g_corStatus = clrTomato; return false; }
         if(dir == POSITION_TYPE_SELL && entryPrice > wVwap) { g_motivoStatus = "BLOQUEADO: Preco acima da VWAP Semanal";  g_corStatus = clrTomato; return false; }
      }
   }

   // 6. UT Bot + Hull MA + Força Candle
   if(InpUseUTBotFilter && utDir != reqDir)
   {
      g_motivoStatus = StringFormat("BLOQUEADO UT/HMA/FORCA: C:%.0f%% V:%.0f%%", fBuy, fSell);
      g_corStatus = clrOrange;
      return false;
   }

   // 7. Escudo S/R (Verifica se cabe pelo menos $0.50 livre antes da S/R)
   if(InpUseSRSpaceFilter && InpMinSpaceCheckUSD > 0.0)
   {
      double reqDist = DollarsToPriceDistance(sym, InpLot, InpMinSpaceCheckUSD);
      if(!HasClearPathToTarget(sym, PERIOD_M15, dir, entryPrice, reqDist))
      {
         g_motivoStatus = StringFormat("BLOQUEADO S/R: Sem espaco livre para $%.2f", InpMinSpaceCheckUSD);
         g_corStatus = clrRed;
         return false;
      }
   }

   g_motivoStatus = (dir == POSITION_TYPE_BUY) ? "SINAL APROVADO! DISPARANDO COMPRA..." : "SINAL APROVADO! DISPARANDO VENDA...";
   g_corStatus = clrLime;
   return true;
}

//======================== PAINEL COCKPIT VISUAL + BOTOES ===================
void DesenharBotaoCockpit(long cid, string id, int xDist, int yDist, int w, int h, string txt, color bgCol)
{
   string nm = PFX + id;
   if(ObjectFind(cid, nm) < 0) ObjectCreate(cid, nm, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(cid, nm, OBJPROP_CORNER, InpCantoPainel);
   ObjectSetInteger(cid, nm, OBJPROP_XDISTANCE, xDist);
   ObjectSetInteger(cid, nm, OBJPROP_YDISTANCE, yDist);
   ObjectSetInteger(cid, nm, OBJPROP_XSIZE, w);
   ObjectSetInteger(cid, nm, OBJPROP_YSIZE, h);
   ObjectSetString(cid, nm, OBJPROP_TEXT, txt);
   ObjectSetInteger(cid, nm, OBJPROP_BGCOLOR, bgCol);
   ObjectSetInteger(cid, nm, OBJPROP_COLOR, clrWhite);
   ObjectSetString(cid, nm, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(cid, nm, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(cid, nm, OBJPROP_STATE, false);
}

void AtualizarCockpitVisual(const int idx)
{
   long cid = gCharts[idx];
   if(cid <= 0) return;

   const string sym = gSymbols[idx];
   bool isLower = (InpCantoPainel == CORNER_LEFT_LOWER || InpCantoPainel == CORNER_RIGHT_LOWER);

   if(g_painelMinimizado)
   {
      ObjectsDeleteAll(cid, PFX + "L_");
      ObjectsDeleteAll(cid, PFX + "BTN_");
      string bg = PFX + "BG";
      if(ObjectFind(cid, bg) < 0) ObjectCreate(cid, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(cid, bg, OBJPROP_CORNER, InpCantoPainel);
      ObjectSetInteger(cid, bg, OBJPROP_XDISTANCE, InpPainelX);
      ObjectSetInteger(cid, bg, OBJPROP_YDISTANCE, isLower ? (InpPainelY + 32) : InpPainelY);
      ObjectSetInteger(cid, bg, OBJPROP_XSIZE, 280);
      ObjectSetInteger(cid, bg, OBJPROP_YSIZE, 32);
      ObjectSetInteger(cid, bg, OBJPROP_BGCOLOR, InpCorFundo);
      ObjectSetInteger(cid, bg, OBJPROP_COLOR, InpCorBorda);

      int yB = isLower ? (InpPainelY + 27) : (InpPainelY + 5);
      DesenharBotaoCockpit(cid, "BTN_MIN", InpPainelX + 8, yB, 264, 22, "EXPANDIR COCKPIT FIBO V6 [+]", C'25,65,120');
      ChartRedraw(cid);
      return;
   }

   int larg = 550;
   int alt  = 295;

   string bg = PFX + "BG";
   if(ObjectFind(cid, bg) < 0) ObjectCreate(cid, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(cid, bg, OBJPROP_CORNER, InpCantoPainel);
   ObjectSetInteger(cid, bg, OBJPROP_XDISTANCE, InpPainelX);
   ObjectSetInteger(cid, bg, OBJPROP_YDISTANCE, isLower ? (InpPainelY + alt) : InpPainelY);
   ObjectSetInteger(cid, bg, OBJPROP_XSIZE, larg);
   ObjectSetInteger(cid, bg, OBJPROP_YSIZE, alt);
   ObjectSetInteger(cid, bg, OBJPROP_BGCOLOR, InpCorFundo);
   ObjectSetInteger(cid, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(cid, bg, OBJPROP_COLOR, InpCorBorda);

   double fBuy = 50.0, fSell = 50.0;
   CheckUTBot_HMA_Force(sym, InpTF, fBuy, fSell);
   double atrNow = 0.0;
   GetATR_WindowAvg(idx, 5, atrNow);

   int qAlta = 0, qBaixa = 0;
   double p5 = 0, p10 = 0, p15 = 0;
   GetRadarPlacar(qAlta, qBaixa, p5, p10, p15, fBuy, atrNow / GetPoint(sym));

   double dVwap = CalcAnchoredVWAP(sym, InpTF, 0);
   double bid   = SymbolInfoDouble(sym, SYMBOL_BID);
   double ask   = SymbolInfoDouble(sym, SYMBOL_ASK);
   int spreadPts = (int)MathRound((ask - bid) / GetPoint(sym));

   double flutuante = 0.0;
   int abertas = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk != 0 && PositionSelectByTicket(tk) && PositionGetString(POSITION_SYMBOL) == sym && (long)PositionGetInteger(POSITION_MAGIC) == MAGIC_NUMBER)
      {
         flutuante += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
         abertas++;
      }
   }

   string tfBar = "";
   for(int i = 0; i < 6; i++)
   {
      string st = (g_radar[i].direcao == 1) ? "UP" : ((g_radar[i].direcao == -1) ? "DN" : "--");
      tfBar += StringFormat("%s:%s ", TrimStr(g_radar[i].nome), st);
   }

   string linhas[12];
   color  cores[12];

   linhas[0] = StringFormat("METATREIDAR // FIBO AUTOCHARTS V6 ESCADA PRO [%s]", sym);
   cores[0]  = clrDeepSkyBlue;

   linhas[1] = StringFormat("PLACAR 6-TF: ALTA %d x %d BAIXA | %s", qAlta, qBaixa, tfBar);
   cores[1]  = (qAlta >= InpMinTFsAlinhados) ? clrLime : ((qBaixa >= InpMinTFsAlinhados) ? clrTomato : clrGold);

   linhas[2] = StringFormat("FORCA CANDLE: Compra %.0f%% vs Venda %.0f%% | Spread: %d pts", fBuy, fSell, spreadPts);
   cores[2]  = (fBuy >= InpMinCandleForcePct) ? clrLimeGreen : ((fSell >= InpMinCandleForcePct) ? clrTomato : clrSilver);

   linhas[3] = StringFormat("VWAP DIARIA: %.2f (Preco %s) | Gatilho Escada: $%.2f",
                            dVwap, (bid >= dVwap ? "ACIMA - COMPRA" : "ABAIXO - VENDA"), InpGatilhoInicialUSD);
   cores[3]  = (bid >= dVwap) ? clrAqua : clrOrange;

   linhas[4] = "-----------------------------------------------------------------";
   cores[4]  = clrSlateGray;

   linhas[5] = StringFormat("PROJECAO +05 MIN: %." + IntegerToString(_Digits) + "f  (%+.0f pts)", bid + p5*_Point, p5);
   cores[5]  = (p5 >= 0) ? clrLime : clrTomato;

   linhas[6] = StringFormat("PROJECAO +10 MIN: %." + IntegerToString(_Digits) + "f  (%+.0f pts)", bid + p10*_Point, p10);
   cores[6]  = (p10 >= 0) ? clrLime : clrTomato;

   linhas[7] = StringFormat("PROJECAO +15 MIN: %." + IntegerToString(_Digits) + "f  (%+.0f pts)", bid + p15*_Point, p15);
   cores[7]  = (p15 >= 0) ? clrLime : clrTomato;

   linhas[8] = "-----------------------------------------------------------------";
   cores[8]  = clrSlateGray;

   linhas[9] = StringFormat("ORDEM: %d | Atual: %+.2f USD | Pico: $%.2f | PISO TRAVADO: %s",
                            abertas, flutuante, g_picoLucroUSD,
                            (g_escadaAtivada ? StringFormat("$%.2f", g_pisoProtegidoUSD) : "LIVRE"));
   cores[9]  = g_escadaAtivada ? clrLime : ((flutuante < 0) ? clrTomato : clrWhite);

   linhas[10] = "ESCADA: " + g_faixaEscadaTxt;
   cores[10]  = g_escadaAtivada ? clrAqua : clrSilver;

   linhas[11] = "STATUS: " + g_motivoStatus;
   cores[11]  = g_corStatus;

   for(int i = 0; i < 12; i++)
   {
      string nm = PFX + "L_" + IntegerToString(i);
      if(ObjectFind(cid, nm) < 0) ObjectCreate(cid, nm, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(cid, nm, OBJPROP_CORNER, InpCantoPainel);
      ObjectSetInteger(cid, nm, OBJPROP_ANCHOR, isLower ? ANCHOR_LEFT_LOWER : ANCHOR_LEFT_UPPER);
      ObjectSetInteger(cid, nm, OBJPROP_XDISTANCE, InpPainelX + 12);
      int yPos = isLower ? (InpPainelY + alt - 20 - (i * 20)) : (InpPainelY + 10 + (i * 20));
      ObjectSetInteger(cid, nm, OBJPROP_YDISTANCE, yPos);
      ObjectSetString(cid, nm, OBJPROP_TEXT, linhas[i]);
      ObjectSetString(cid, nm, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(cid, nm, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(cid, nm, OBJPROP_COLOR, cores[i]);
      ObjectSetInteger(cid, nm, OBJPROP_SELECTABLE, false);
   }

   int yBtn = isLower ? (InpPainelY + 28) : (InpPainelY + alt - 30);
   DesenharBotaoCockpit(cid, "BTN_TOGGLE", InpPainelX + 12,  yBtn, 130, 22,
                        g_roboAtivo ? "ROBO: ATIVO [ON]" : "ROBO: PAUSADO",
                        g_roboAtivo ? C'16,130,65' : C'160,90,10');
   DesenharBotaoCockpit(cid, "BTN_FIBO",   InpPainelX + 148, yBtn, 120, 22, "RECALC FIBO", C'25,85,150');
   DesenharBotaoCockpit(cid, "BTN_CLOSE",  InpPainelX + 274, yBtn, 135, 22, "FECHAR ORDEM", C'165,35,35');
   DesenharBotaoCockpit(cid, "BTN_MIN",    InpPainelX + 415, yBtn, 120, 22, "MINIMIZAR [-]", C'55,65,85');

   ChartRedraw(cid);
}

//---------------- Cálculo e desenho do Fibo (A/B) ----------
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
   if(InpAUseShift1)
   {
      datetime t1; double o1,h1,l1,c1;
      if(!CopyBar(sym, InpTF, 1, t1,o1,h1,l1,c1)) return;
      aTop=aBot=c1; aTopT=aBotT=t1;
   }
   else
   {
      int aBars = MathMax(2, InpPriorBars);
      int bBarsTmp = MathMax(1, InpRecentBars);
      if(!WindowCloseExtremes(sym, InpTF, 1 + bBarsTmp, aBars, aTop, aTopT, aTopShift, aBot, aBotT, aBotShift)) return;
   }

   int bBars = MathMax(1, InpRecentBars);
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

void ResetEscadaEstado()
{
   g_escadaTicket     = 0;
   g_picoLucroUSD     = 0.0;
   g_pisoProtegidoUSD = -999999.0;
   g_escadaAtivada    = false;
   g_faixaEscadaTxt   = StringFormat("AGUARDANDO GATILHO ($%.2f)", InpGatilhoInicialUSD);
}

bool SendBuyAtBreak(const int idx)
{
   const string sym = gSymbols[idx];
   if(!g_readyToTrade[idx] || HasOpenPosition(sym) || !CheckSpreadOK(sym, InpMaxSpreadPoints) || !CheckTradingConditions(sym)) return false;
   if(TimeCurrent() - last_buy_attempt < 60) return false;

   double vol = NormalizeVolume(sym, InpLot);
   trade.SetExpertMagicNumber(MAGIC_NUMBER);
   trade.SetDeviationInPoints(InpDeviationPoints);

   bool ok = trade.Buy(vol, sym, 0.0, 0.0, 0.0, "FIBO_V6_ESCADA_BUY");
   last_buy_attempt = TimeCurrent();
   if(!ok) return false;

   ResetEscadaEstado();
   g_trailingOn[idx] = true;
   datetime t1; double o1,h1,l1,c1;
   if(CopyBar(sym, InpTF, 1, t1,o1,h1,l1,c1)) g_lastClosedBarTime[idx] = t1;
   g_motivoStatus = "COMPRA ABERTA! AGUARDANDO $0.25 P/ TRAVAR ESCADA...";
   g_corStatus = clrLime;
   return true;
}

bool SendSellAtBreak(const int idx)
{
   const string sym = gSymbols[idx];
   if(!g_readyToTrade[idx] || HasOpenPosition(sym) || !CheckSpreadOK(sym, InpMaxSpreadPoints) || !CheckTradingConditions(sym)) return false;
   if(TimeCurrent() - last_sell_attempt < 60) return false;

   double vol = NormalizeVolume(sym, InpLot);
   trade.SetExpertMagicNumber(MAGIC_NUMBER);
   trade.SetDeviationInPoints(InpDeviationPoints);

   bool ok = trade.Sell(vol, sym, 0.0, 0.0, 0.0, "FIBO_V6_ESCADA_SELL");
   last_sell_attempt = TimeCurrent();
   if(!ok) return false;

   ResetEscadaEstado();
   g_trailingOn[idx] = true;
   datetime t1; double o1,h1,l1,c1;
   if(CopyBar(sym, InpTF, 1, t1,o1,h1,l1,c1)) g_lastClosedBarTime[idx] = t1;
   g_motivoStatus = "VENDA ABERTA! AGUARDANDO $0.25 P/ TRAVAR ESCADA...";
   g_corStatus = clrTomato;
   return true;
}

void FecharTodasPosicoesRobo(const string sym)
{
   for(int i=PositionsTotal()-1; i>=0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) == sym && (long)PositionGetInteger(POSITION_MAGIC) == MAGIC_NUMBER)
         trade.PositionClose(ticket);
   }
   ResetEscadaEstado();
}

//======================== GESTÃO DA ESCADA PROGRESSIVA EM DÓLARES ==========
void ManageExitEscada(const int idx)
{
   const string sym = gSymbols[idx];
   bool achouPos = false;

   for(int i=PositionsTotal()-1; i>=0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != sym || (long)PositionGetInteger(POSITION_MAGIC) != MAGIC_NUMBER) continue;

      achouPos = true;
      if(g_escadaTicket != ticket)
      {
         ResetEscadaEstado();
         g_escadaTicket = ticket;
      }

      double profit = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);

      // Alvo Hard opcional (se usuário quiser teto máximo)
      if(InpAlvoMaximoHardUSD > 0.0 && profit >= InpAlvoMaximoHardUSD)
      {
         if(trade.PositionClose(ticket))
         {
            g_readyToTrade[idx]  = false;
            g_lastCloseTime[idx] = TimeCurrent();
            g_trailingOn[idx]    = false;
            g_motivoStatus = StringFormat("TETO MAXIMO ATINGIDO (+$%.2f)!", profit);
            g_corStatus = clrLime;
            ResetEscadaEstado();
            if(InpRecalcFiboAfterClose) CalculateAndDrawOnceForSymbol(idx);
         }
         return;
      }

      if(!InpUsarEscadaProgressiva) return;

      // Atualiza Pico de Lucro
      if(profit > g_picoLucroUSD)
         g_picoLucroUSD = profit;

      // Calcula o novo piso da Escada Progressiva
      string faixaTxt = "";
      double novoPiso = CalcularPisoEscadaUSD(g_picoLucroUSD, faixaTxt);
      g_faixaEscadaTxt = faixaTxt;

      if(novoPiso > -900000.0)
      {
         g_escadaAtivada = true;
         if(novoPiso > g_pisoProtegidoUSD)
         {
            g_pisoProtegidoUSD = novoPiso;

            // Tenta espelhar o SL físico no servidor (se respeitar StopsLevel da corretora)
            double openP = PositionGetDouble(POSITION_PRICE_OPEN);
            double lot   = PositionGetDouble(POSITION_VOLUME);
            long   tipo  = PositionGetInteger(POSITION_TYPE);
            double distPiso = DollarsToPriceDistance(sym, lot, g_pisoProtegidoUSD);
            int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
            double stopsLvl = SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL) * GetPoint(sym);

            if(distPiso > 0.0)
            {
               if(tipo == POSITION_TYPE_BUY)
               {
                  double bid = SymbolInfoDouble(sym, SYMBOL_BID);
                  double slTarget = NormalizeDouble(openP + distPiso, digits);
                  if((bid - slTarget) > stopsLvl && slTarget > PositionGetDouble(POSITION_SL))
                     trade.PositionModify(ticket, slTarget, 0.0);
               }
               else
               {
                  double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
                  double slTarget = NormalizeDouble(openP - distPiso, digits);
                  double curSL = PositionGetDouble(POSITION_SL);
                  if((slTarget - ask) > stopsLvl && (curSL == 0.0 || slTarget < curSL))
                     trade.PositionModify(ticket, slTarget, 0.0);
               }
            }
         }

         g_motivoStatus = StringFormat("ESCADA ATIVA! Pico: $%.2f | Protegendo: $%.2f", g_picoLucroUSD, g_pisoProtegidoUSD);
         g_corStatus = clrLime;

         // Execução instantânea do fechamento se recuar até o Piso Protegido
         if(profit <= g_pisoProtegidoUSD)
         {
            if(trade.PositionClose(ticket))
            {
               g_readyToTrade[idx]  = false;
               g_lastCloseTime[idx] = TimeCurrent();
               g_trailingOn[idx]    = false;
               g_motivoStatus = StringFormat("ESCADA EXECUTADA! Lucro garantido: +$%.2f (Pico: $%.2f)", profit, g_picoLucroUSD);
               g_corStatus = clrAqua;
               ResetEscadaEstado();
               if(InpRecalcFiboAfterClose) CalculateAndDrawOnceForSymbol(idx);
            }
            return;
         }
      }
   }

   if(!achouPos && g_escadaTicket != 0)
      ResetEscadaEstado();
}

void CheckBreaks618ForSymbol(const int idx)
{
   const string sym = gSymbols[idx];
   if(HasOpenPosition(sym)) return;

   if(!g_readyToTrade[idx])
   {
      int faltam = InpCooldownSeconds - (int)(TimeCurrent() - g_lastCloseTime[idx]);
      g_motivoStatus = StringFormat("PAUSA POS-GAIN (COOLDOWN): %d seg restantes", MathMax(0, faltam));
      g_corStatus = clrAqua;
      return;
   }

   if(sym=="" || !CheckTradingConditions(sym)) return;

   datetime t1; double o1,h1,l1,c1;
   if(!CopyBar(sym, InpTF, 1, t1,o1,h1,l1,c1)) return;

   bool gatilhoFibo = false;

   if(g_buyA[idx]>0.0 && g_buyB[idx]>0.0 && MathAbs(g_buyB[idx]-g_buyA[idx]) > _Point)
   {
      double lvlBuy = g_buyB[idx] - 0.618*(g_buyB[idx] - g_buyA[idx]);
      if(c1 > lvlBuy)
      {
         gatilhoFibo = true;
         double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
         if(ValidateTradeConditions(idx, POSITION_TYPE_BUY, ask))
            SendBuyAtBreak(idx);
      }
   }

   if(g_sellA[idx]>0.0 && g_sellB[idx]>0.0 && MathAbs(g_sellA[idx]-g_sellB[idx]) > _Point)
   {
      double lvlSell = g_sellB[idx] + 0.618*(g_sellA[idx] - g_sellB[idx]);
      if(c1 < lvlSell)
      {
         gatilhoFibo = true;
         double bid = SymbolInfoDouble(sym, SYMBOL_BID);
         if(ValidateTradeConditions(idx, POSITION_TYPE_SELL, bid))
            SendSellAtBreak(idx);
      }
   }

   if(!gatilhoFibo && g_roboAtivo)
   {
      g_motivoStatus = "MONITORANDO MERCADO (AGUARDANDO ROMPIMENTO 61.8)";
      g_corStatus = clrSilver;
   }
}

void TrailingFiboUpdateIfNeeded(const int idx)
{
   const string sym = gSymbols[idx];
   if(sym=="" || !g_trailingOn[idx]) return;
   if(!HasOpenPosition(sym)) { g_trailingOn[idx] = false; return; }

   datetime t1; double o1,h1,l1,c1;
   if(!CopyBar(sym, InpTF, 1, t1,o1,h1,l1,c1)) return;
   if(g_lastClosedBarTime[idx] == 0 || t1 != g_lastClosedBarTime[idx])
   {
      CalculateAndDrawOnceForSymbol(idx);
      g_lastClosedBarTime[idx] = t1;
   }
}

//================== Ciclo de vida & Eventos =================
int OnInit()
{
   int n = ArraySize(InpSymbolsList);
   if(n<=0) return INIT_FAILED;
   ArrayResize(gSymbols, n);
   for(int i=0;i<n;i++) gSymbols[i] = TrimStr(InpSymbolsList[i]);

   ENUM_TIMEFRAMES tfs[6] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_M30, PERIOD_H1, PERIOD_H4};
   string nomes[6]        = {"M1", "M5", "M15", "M30", "H1", "H4"};
   for(int i = 0; i < 6; i++)
   {
      g_radar[i].tf   = tfs[i];
      g_radar[i].nome = nomes[i];
      g_radar[i].h20  = iMA(gSymbols[0], tfs[i], 20,  0, MODE_EMA, PRICE_CLOSE);
      g_radar[i].h50  = iMA(gSymbols[0], tfs[i], 50,  0, MODE_EMA, PRICE_CLOSE);
      g_radar[i].h200 = iMA(gSymbols[0], tfs[i], 200, 0, MODE_EMA, PRICE_CLOSE);
      g_radar[i].dist20_50_ant = 0.0;
      g_radar[i].velPtsMin     = 0.0;
      g_radar[i].direcao       = 0;
   }

   ArrayResize(gCharts, n); ArrayInitialize(gCharts, 0);
   ArrayResize(g_buyA, n); ArrayInitialize(g_buyA, 0.0);
   ArrayResize(g_buyB, n); ArrayInitialize(g_buyB, 0.0);
   ArrayResize(g_buyAt, n); ArrayInitialize(g_buyAt, 0);
   ArrayResize(g_buyBt, n); ArrayInitialize(g_buyBt, 0);
   ArrayResize(g_sellA, n); ArrayInitialize(g_sellA, 0.0);
   ArrayResize(g_sellB, n); ArrayInitialize(g_sellB, 0.0);
   ArrayResize(g_sellAt, n); ArrayInitialize(g_sellAt, 0);
   ArrayResize(g_sellBt, n); ArrayInitialize(g_sellBt, 0);

   ArrayResize(g_adx_handles, n); ArrayInitialize(g_adx_handles, INVALID_HANDLE);
   ArrayResize(g_atr_handles, n); ArrayInitialize(g_atr_handles, INVALID_HANDLE);

   ArrayResize(g_readyToTrade, n); ArrayInitialize(g_readyToTrade, true);
   ArrayResize(g_lastCloseTime, n); ArrayInitialize(g_lastCloseTime, 0);
   ArrayResize(g_trailingOn, n); ArrayInitialize(g_trailingOn, false);
   ArrayResize(g_lastClosedBarTime, n); ArrayInitialize(g_lastClosedBarTime, 0);

   for(int i=0;i<n;i++)
   {
      const string sym = gSymbols[i];
      SymbolSelect(sym, true);
      long cid = GetOrOpenChart(sym);
      gCharts[i] = cid;
      if(cid>0) EnsureChartTF(cid, sym, InpTF);

      g_adx_handles[i] = iADX(sym, InpTF, InpADXPeriod);
      g_atr_handles[i] = iATR(sym, InpTF, InpATRPeriod);

      CalculateAndDrawOnceForSymbol(i);
      AtualizarRadar6TF(sym);
      AtualizarCockpitVisual(i);
   }

   // Usamos OnTick + Timer para reagir no milissegundo exato quando bater $0.25 / $0.75
   EventSetTimer(MathMax(1, InpRefreshSeconds));
   trade.SetExpertMagicNumber(MAGIC_NUMBER);
   trade.SetDeviationInPoints(InpDeviationPoints);
   return INIT_SUCCEEDED;
}

void OnTick()
{
   // Verifica a Escada Progressiva a cada tick real (precisao imediata em centavos!)
   int n = ArraySize(gSymbols);
   for(int i=0;i<n;i++)
      ManageExitEscada(i);
}

void OnTimer()
{
   int n = ArraySize(gSymbols);
   for(int i=0;i<n;i++)
   {
      AtualizarRadar6TF(gSymbols[i]);
      TrailingFiboUpdateIfNeeded(i);

      if(!g_readyToTrade[i])
      {
         if(InpCooldownSeconds <= 0 || (int)(TimeCurrent() - g_lastCloseTime[i]) >= InpCooldownSeconds)
            g_readyToTrade[i] = true;
      }

      CheckBreaks618ForSymbol(i);
      ManageExitEscada(i);
      AtualizarCockpitVisual(i);
   }
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_OBJECT_CLICK)
   {
      if(sparam == PFX + "BTN_TOGGLE")
      {
         g_roboAtivo = !g_roboAtivo;
         g_motivoStatus = g_roboAtivo ? "ROBO REATIVADO PELO USUARIO" : "PAUSADO PELO USUARIO";
         g_corStatus = g_roboAtivo ? clrLime : clrGold;
      }
      else if(sparam == PFX + "BTN_FIBO")
      {
         CalculateAndDrawOnceForSymbol(0);
         g_motivoStatus = "FIBONACCI RECALCULADO MANUALMENTE!";
         g_corStatus = clrAqua;
      }
      else if(sparam == PFX + "BTN_CLOSE")
      {
         FecharTodasPosicoesRobo(gSymbols[0]);
         g_motivoStatus = "ORDENS FECHADAS MANUALMENTE!";
         g_corStatus = clrTomato;
      }
      else if(sparam == PFX + "BTN_MIN")
      {
         g_painelMinimizado = !g_painelMinimizado;
      }
      AtualizarCockpitVisual(0);
   }
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, PFX);
   for(int i = 0; i < 6; i++)
   {
      if(g_radar[i].h20  != INVALID_HANDLE) IndicatorRelease(g_radar[i].h20);
      if(g_radar[i].h50  != INVALID_HANDLE) IndicatorRelease(g_radar[i].h50);
      if(g_radar[i].h200 != INVALID_HANDLE) IndicatorRelease(g_radar[i].h200);
   }
   for(int i=0;i<ArraySize(g_adx_handles);i++)
   {
      if(g_adx_handles[i] != INVALID_HANDLE) IndicatorRelease(g_adx_handles[i]);
      if(g_atr_handles[i] != INVALID_HANDLE) IndicatorRelease(g_atr_handles[i]);
   }
}