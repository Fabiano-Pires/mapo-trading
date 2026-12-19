//+------------------------------------------------------------------+
//|                                 MATRIOSHKA_PRO_COMPLETO_V9.0.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                       MATRIOSHKA_TUDO_JUNTO_V9.mq5 |
//|           Boneca Russa Matrioshka PRO - Fabiano Correia Monteiro |
//|   TUDO EM 1: Boneca Russa (Esq) + Mini-Grafico & Painel HFT (Dir)|
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka PRO - Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "9.00"
#property description "Tudo em 1 unico grafico: Fractal Boneca Russa (Esquerda) + Mini-Grafico com Indicadores, Painel de Forca, Votacao e Botoes Completos (Direita)."

#include <Canvas\Canvas.mqh>
#include <Trade\Trade.mqh>

#define NBTN_MAX     140
#define NVOTOS       16
#define NGD          30

enum ENUM_BG_MODE  { BG_CHART = 0, BG_CUSTOM = 1, BG_TRANSP = 2 };

//--- INPUTS DE IDENTIDADE -------------------------------------------
input group "=== IDENTIDADE & CONTA ==="
input ulong    InpMagic            = 20260101;
input long     InpContaPermitida   = 0;

//--- LAYOUT DIVIDIDO (1 UNICO GRAFICO) ------------------------------
input group "=== LAYOUT DIVIDIDO (1 UNICO GRAFICO) ==="
input int      InpLarguraBonecaPct = 56;         // Largura da Boneca Russa na esquerda (% da tela)
input int      InpQtdCandlesDir    = 45;         // Quantidade de candles no Mini-Grafico da direita
input bool     InpMostrarHA        = false;      // Mini-Grafico em Heiken Ashi
input bool     InpTextoNosCandles  = true;       // Mostrar C%/V% nos ultimos candles do Mini-Grafico

//--- GESTAO EM DOLARES (SEMI-HFT) -----------------------------------
input group "=== GESTAO EM DOLARES (SEMI-HFT) ==="
input double   InpLote             = 0.01;
input double   InpMetaDisparoUSD   = 3.00;       // Meta minima da rajada HFT (US$)
input bool     InpDeixarLucroCorrer= true;
input double   InpTravaLucroUSD    = 1.00;       // Recuo maximo apos bater a meta (US$)
input bool     InpTrailUSDAtivo    = true;
input double   InpTrailStartUSD    = 0.75;
input double   InpTrailStepUSD     = 1.25;
input double   InpTrailStepLock    = 1.75;
input double   InpMetaUSD          = 5.00;

//--- CENTRAL DE VOTACAO ---------------------------------------------
input group "=== CENTRAL DE VOTACAO ==="
input int      InpMinVotosCompra   = 4;
input int      InpMinVotosVenda    = 4;
input int      InpMaxVotosContra   = 1;
input bool     InpGatilhoConsenso  = false;
input int      InpPesoUT           = 1;
input int      InpPesoHMA          = 1;
input int      InpPesoMA           = 1;
input int      InpPesoS10          = 1;
input int      InpPesoForca        = 1;
input int      InpPesoBias         = 1;
input int      InpPesoSR           = 1;
input int      InpPesoORB          = 1;
input int      InpSpreadMaxPts     = 0;
input double   InpMetaDiaUSD       = 0.0;
input double   InpPerdaDiaUSD      = 0.0;

//--- OPERACAO & AUTOMACAO -------------------------------------------
input group "=== OPERACAO & AUTOMACAO ==="
input double   InpAlvoUSD          = 5.0;
input double   InpStopUSD          = 5.0;
input double   InpStopMinUSD       = 2.0;
input double   InpStopMaxUSD       = 8.0;
input double   InpMinRR            = 0.6;
input bool     InpStopInteligente  = true;
input bool     InpAlvoInteligente  = true;
input int      InpDistPend         = 300;
input int      InpOffsetStopLimit  = 100;
input int      InpGridN            = 5;
input int      InpGridDist         = 200;
input int      InpPassoPontos      = 50;
input int      InpSlippage         = 30;
input int      InpTrailInicio      = 50;
input int      InpTrailDist        = 150;
input bool     InpAuto             = false;
input int      InpMaxPos           = 1;
input double   InpVolMin           = 0.8;
input double   InpForcaMin         = 55.0;
input int      InpBiasMin          = 1;

//--- INDICADORES EMBUTIDOS ------------------------------------------
input group "=== UT BOT + HULL + ORB + S/R ==="
input bool     InpUsarUT           = true;
input double   InpUtKey            = 3.0;
input int      InpUtAtr            = 1;
input bool     InpFiltroHMA        = true;
input int      InpHmaPeriodo       = 31;
input bool     InpMostrarORB       = true;
input string   InpOrbSessao        = "1010-1015";
input bool     InpMostrarMAStop    = true;
input int      InpMaLen            = 14;
input double   InpMaGapAtr         = 0.10;
input bool     InpMostrarSR        = true;
input int      InpSRLookback       = 600;
input int      InpSRPivot          = 3;
input int      InpSRAtr            = 14;
input double   InpSRWidthATR       = 0.18;
input double   InpSRMergeATR       = 0.35;
input int      InpSRReactionBars   = 8;
input int      InpSRMaxZones       = 3;
input int      InpSRMinTouches     = 2;
input int      InpPeriodoATR       = 14;
input double   InpInerciaATR       = 0.30;
input int      InpMediaVol         = 25;

//--- MICRO TENDENCIA 10 SEGUNDOS ------------------------------------
input group "=== MICRO TENDENCIA 10 SEGUNDOS (S10) ==="
input bool     InpUsarS10          = true;
input int      InpS10MinCandles    = 3;
input int      InpS10EmaRapida     = 9;
input int      InpS10EmaLenta      = 21;

//--- VISUAL FRACTAL BONECA RUSSA ------------------------------------
input group "=== VISUAL FRACTAL (ESQUERDA) ==="
input bool            InpAutoTF           = true;
input bool            InpIncluirTFGrafico = false;
input ENUM_TIMEFRAMES InpManualMacro      = PERIOD_H1;
input int             InpQtdPrincipal     = 5;
input bool            InpMacroPreenchido  = true;
input bool            InpMostrarPavios    = true;
input uchar           InpOpacidadeCheio   = 255;
input bool            InpMostrarS10       = true;
input int             InpFonteLegenda     = 11;
input int             InpFonteData        = 9;
input double          InpPassoZoomY       = 1.25;
input color           InpCorFundoBoneca   = C'10,12,18';
input color           InpCorFundoDir      = C'14,17,24';
input color           InpCorBordaCheio    = clrBlack;
input color           InpMacroAlta        = C'22,163,74';
input color           InpMacroBaixa       = C'220,38,38';
input color           InpSub1Alta         = C'16,120,55';
input color           InpSub1Baixa        = C'185,28,28';
input color           InpSub2Alta         = C'2,132,199';
input color           InpSub2Baixa        = C'217,119,6';
input color           InpMicroAlta        = C'14,165,233';
input color           InpMicroBaixa       = C'234,179,8';

//--- ESTADO GLOBAL --------------------------------------------------
CCanvas  ExtCanvas;
CTrade   trade;
string   P = "BR9_" + IntegerToString(ChartID()) + "_";
bool     g_CanvasOk = false;

ENUM_TIMEFRAMES g_Base[] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_M30,
                              PERIOD_H1, PERIOD_H2, PERIOD_H4, PERIOD_H8,
                              PERIOD_D1, PERIOD_W1, PERIOD_MN1};

bool            g_Auto = true;
ENUM_TIMEFRAMES g_ManualTF = PERIOD_H1;
ENUM_TIMEFRAMES g_LTF[4];
int             g_LN = 0;
bool            g_ShowL[4];
color           g_ColUp[4], g_ColDn[4];

int      g_QtdCandles = 5, g_ShiftInicio = 0;
bool     g_MacroCheio = true, g_ShowPavios = true, g_ShowS10 = true;
bool     g_dirty = true;
double   g_ZoomY = 1.0;
int      g_TopYL = 60, g_TopYR = 140, g_BotMargin = 38;

int      g_W = 0, g_H = 0, g_SplitX = 0;
double   g_UIScale = 1.0;
int      g_BtnH = 20, g_BtnGap = 2, g_BtnFont = 7;

string   g_bn[NBTN_MAX];
int      g_bw[NBTN_MAX], g_bg[NBTN_MAX], g_nb = 0;
bool     g_GrpOn[6]; // 0=GatilhosHFT, 1=BonecaEsq, 2=Modulos, 3=Parametros, 4=Ordens, 5=PainelVotos

bool     g_AutoTrade = false, g_MetaAtingida = false, g_GridArmado = true, g_ShowHUD = true, g_ShowHA = false;
double   g_PicoLucroUSD = 0.0;
bool     g_UseUT = true, g_UseHMA = true, g_UseORB = true, g_UseSR = true, g_UseMAStop = true;
bool     g_SmartTP = true, g_SmartSL = true, g_TrailOn = false, g_GridStop = false;

double   g_Lote = 0.01, g_AlvoUSD = 5.0;
int      g_DistPend = 300, g_GridN = 5, g_GridDist = 200;

double   g_trail = 0, g_hma = 0, g_orbH = 0, g_orbL = 0, g_aimaStop = 0, g_atrNow = 0;
int      g_utPos = 0, g_aimaDir = 0;
bool     g_hmaUp = false, g_sigBuy = false, g_sigSell = false;
datetime g_sigT[];
int      g_sigD[];
double   g_sigP[];
int      g_bias = 0;
datetime g_lastBar = 0, g_lastTradeBar = 0;

// Arrays historicos para desenhar no Mini-Grafico da direita
double   g_arrTrail[], g_arrHma[], g_arrAima[];
datetime g_arrTime[];
int      g_arrHistN = 0;

double   g_fC = 50, g_fV = 50, g_vol = 1.0; string g_cls = "ANALISANDO"; color g_clsCor = clrSilver;
double   g_cfC = 50, g_cfV = 50, g_cvol = 1.0;

int      g_vBuy = 0, g_vSell = 0, g_vN = 0;
string   g_vNome[NVOTOS];
int      g_vVal[NVOTOS];
string   g_vDecisao = "AGUARDA";

struct PriceZone { double center, half_width, rej_sum; int touches; datetime newest, oldest; double score; };
PriceZone g_zones[];
double   g_srC[], g_srHW[], g_srScore[];
bool     g_srSup[];
int      g_srT[], g_srN = 0;
int      g_tick = 0;

//+------------------------------------------------------------------+
//| MINI-CANDLES DE 10 SEGUNDOS (EMBUTIDO)                           |
//+------------------------------------------------------------------+
int BuildBars10s(const string sym, const int sec, const int maxBars, MqlRates &bars[])
  {
   ArrayResize(bars, 0);
   if(sec <= 0 || maxBars <= 0) return 0;
   datetime now = TimeCurrent();
   datetime from = now - (datetime)(sec * (maxBars + 5));
   MqlTick ticks[];
   int total = CopyTicksRange(sym, ticks, COPY_TICKS_INFO, (ulong)from * 1000, (ulong)(now + 2) * 1000);
   if(total <= 0 || ArraySize(ticks) < total) return 0;

   int idx = 0;
   while(idx < total)
     {
      long bucket = ((long)ticks[idx].time / sec) * sec;
      double o = ticks[idx].bid;
      if(o <= 0) o = ticks[idx].last;
      double h = o, l = o, c = o;
      long tv = 0;
      while(idx < total && ((long)ticks[idx].time / sec) * sec == bucket)
        {
         double pr = ticks[idx].bid;
         if(pr <= 0) pr = ticks[idx].last;
         if(pr > 0)
           {
            if(o <= 0) { o = h = l = c = pr; }
            if(pr > h) h = pr;
            if(pr < l) l = pr;
            c = pr; tv++;
           }
         idx++;
        }
      if(o > 0)
        {
         int k = ArraySize(bars);
         ArrayResize(bars, k + 1);
         bars[k].time = (datetime)bucket; bars[k].open = o; bars[k].high = h;
         bars[k].low = l; bars[k].close = c; bars[k].tick_volume = tv;
        }
     }
   int n = ArraySize(bars);
   if(n > maxBars)
     {
      MqlRates trimmed[]; ArrayResize(trimmed, maxBars);
      for(int i = 0; i < maxBars; i++) trimmed[i] = bars[n - maxBars + i];
      ArrayCopy(bars, trimmed);
      return maxBars;
     }
   return n;
  }

string TFName(const ENUM_TIMEFRAMES tf) { string s = EnumToString(tf); StringReplace(s, "PERIOD_", ""); return s; }
int IndiceBase(const ENUM_TIMEFRAMES tf) { for(int i = 0; i < ArraySize(g_Base); i++) if(g_Base[i] == tf) return i; return -1; }
double ClampVal(double v, double mn, double mx) { return MathMax(mn, MathMin(mx, v)); }

string TempoRestante()
  {
   datetime t0 = iTime(_Symbol, _Period, 0);
   int rest = (int)((t0 + PeriodSeconds(_Period)) - TimeCurrent());
   if(rest < 0) rest = 0;
   int h = rest / 3600, m = (rest % 3600) / 60, s = rest % 60;
   if(h > 0) return StringFormat("%02d:%02d:%02d", h, m, s);
   return StringFormat("%02d:%02d", m, s);
  }

void ConstruirCamadas()
  {
   int nb = ArraySize(g_Base); g_LN = 0;
   if(g_Auto)
     {
      int s = PeriodSeconds(_Period), im = nb - 1;
      for(int i = 0; i < nb; i++) if(PeriodSeconds(g_Base[i]) > s) { im = i; break; }
      g_LTF[g_LN++] = g_Base[im];
      if(InpIncluirTFGrafico && s < PeriodSeconds(g_Base[im]) && g_LN < 4) g_LTF[g_LN++] = _Period;
      int cnt = 0;
      for(int i = nb - 1; i >= 0 && cnt < 2 && g_LN < 4; i--)
         if(PeriodSeconds(g_Base[i]) < s) { g_LTF[g_LN++] = g_Base[i]; cnt++; }
     }
   else
     {
      int im = IndiceBase(g_ManualTF); if(im < 0) im = 3;
      g_LTF[g_LN++] = g_Base[im];
      for(int i = im - 1; i >= 0 && g_LN < 4; i--) g_LTF[g_LN++] = g_Base[i];
     }
  }

double DistMoney(const double lot, const double usd)
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE), ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0 || ts <= 0 || lot <= 0) return 0;
   return usd / (lot * tv) * ts;
  }

double NormLot(double l)
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(st <= 0) st = 0.01;
   l = MathFloor(l / st + 1e-9) * st;
   return NormalizeDouble(MathMax(mn, MathMin(mx, l)), 8);
  }

double WmaOf(const double &a[], const int t, const int len)
  {
   if(t < len - 1 || len <= 0) return a[t];
   double s = 0.0, w = 0.0;
   for(int i = 0; i < len; i++) { double ww = (double)(len - i); s += a[t - i] * ww; w += ww; }
   return (w == 0.0) ? 0.0 : s / w;
  }

void BuildATR(const MqlRates &r[], const int n, double &atr[], const int period)
  {
   ArrayResize(atr, n); ArrayInitialize(atr, 0.0);
   double run = 0.0;
   for(int i = 1; i < n; i++)
     {
      double tr = MathMax(r[i].high - r[i].low, MathMax(MathAbs(r[i].high - r[i - 1].close), MathAbs(r[i].low - r[i - 1].close)));
      if(i <= period) { run += tr; if(i == period) atr[i] = run / period; }
      else atr[i] = (atr[i - 1] * (period - 1) + tr) / period;
     }
  }

int ParseHHMM(const string v)
  {
   int n = StringLen(v);
   if(n == 4) { int h = (int)StringToInteger(StringSubstr(v, 0, 2)), m = (int)StringToInteger(StringSubstr(v, 2, 2)); return (h >= 0 && h <= 23 && m >= 0 && m <= 59) ? h * 60 + m : -1; }
   if(n == 3) { int h = (int)StringToInteger(StringSubstr(v, 0, 1)), m = (int)StringToInteger(StringSubstr(v, 1, 2)); return (h >= 0 && h <= 23 && m >= 0 && m <= 59) ? h * 60 + m : -1; }
   return -1;
  }

bool ParseSessao(const string text, int &a, int &b)
  {
   int dash = StringFind(text, "-"); if(dash <= 0) return false;
   string s1 = StringSubstr(text, 0, dash), s2 = StringSubstr(text, dash + 1);
   StringTrimLeft(s1); StringTrimRight(s1); StringTrimLeft(s2); StringTrimRight(s2);
   a = ParseHHMM(s1); b = ParseHHMM(s2);
   return (a >= 0 && b >= 0);
  }

bool InSessao(const datetime when, const int a, const int b)
  {
   MqlDateTime dt; TimeToStruct(when, dt); int m = dt.hour * 60 + dt.min;
   return (a <= b) ? (m >= a && m < b) : (m >= a || m < b);
  }

void CalcSignals()
  {
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, _Period, 0, 350, r);
   if(n < InpHmaPeriodo + 30 || ArraySize(r) < n) return;

   double src[], atr[], trail[], diff[], hma[], rma[], atr14[]; int pos[];
   ArrayResize(src, n); ArrayResize(atr, n); ArrayResize(trail, n);
   ArrayResize(diff, n); ArrayResize(hma, n); ArrayResize(pos, n);
   ArrayResize(rma, n); ArrayResize(atr14, n);

   int half = MathMax(1, (int)MathRound(InpHmaPeriodo / 2.0));
   int sqn  = MathMax(1, (int)MathRound(MathSqrt((double)InpHmaPeriodo)));
   int hmaStart = InpHmaPeriodo - 1 + sqn - 1;
   int atrP = MathMax(1, InpUtAtr);
   double alpha = 1.0 / MathMax(1, InpMaLen);
   double haO = 0, haC = 0;

   for(int t = 0; t < n; t++)
     {
      if(g_ShowHA)
        {
         double nC = (r[t].open + r[t].high + r[t].low + r[t].close) / 4.0;
         double nO = (t == 0) ? (r[0].open + r[0].close) / 2.0 : (haO + haC) / 2.0;
         haO = nO; haC = nC; src[t] = haC;
        }
      else src[t] = r[t].close;

      double tr = (t == 0) ? (r[0].high - r[0].low) : MathMax(r[t].high - r[t].low, MathMax(MathAbs(r[t].high - r[t - 1].close), MathAbs(r[t].low - r[t - 1].close)));
      atr[t]   = (t == 0) ? tr : (atr[t - 1] * (atrP - 1) + tr) / atrP;
      atr14[t] = (t == 0) ? tr : (atr14[t - 1] * 13.0 + tr) / 14.0;
      rma[t]   = (t == 0) ? r[0].close : rma[t - 1] * (1.0 - alpha) + r[t].close * alpha;

      double nLoss = InpUtKey * atr[t];
      if(t == 0) { trail[0] = src[0] - nLoss; pos[0] = 0; }
      else
        {
         double tp = trail[t - 1], sp = src[t - 1], s = src[t], tl;
         if(s > tp && sp > tp) tl = MathMax(tp, s - nLoss);
         else if(s < tp && sp < tp) tl = MathMin(tp, s + nLoss);
         else if(s > tp) tl = s - nLoss;
         else tl = s + nLoss;
         trail[t] = tl;
         if(sp < tp && s > tp) pos[t] = 1;
         else if(sp > tp && s < tp) pos[t] = -1;
         else pos[t] = pos[t - 1];
        }
     }
   double cl[]; ArrayResize(cl, n);
   for(int t = 0; t < n; t++) cl[t] = r[t].close;
   for(int t = 0; t < n; t++) diff[t] = (t >= InpHmaPeriodo - 1) ? 2.0 * WmaOf(cl, t, half) - WmaOf(cl, t, InpHmaPeriodo) : 0.0;
   for(int t = 0; t < n; t++) hma[t] = (t >= hmaStart) ? WmaOf(diff, t, sqn) : 0.0;

   // Guarda historico para desenhar linhas no Mini-Grafico da direita
   g_arrHistN = n;
   ArrayResize(g_arrTime, n); ArrayResize(g_arrTrail, n); ArrayResize(g_arrHma, n); ArrayResize(g_arrAima, n);
   for(int t = 0; t < n; t++)
     {
      g_arrTime[t]  = r[t].time;
      g_arrTrail[t] = trail[t];
      g_arrHma[t]   = hma[t];
      int d = (r[t].close > rma[t]) ? 1 : -1;
      g_arrAima[t]  = (d > 0) ? rma[t] - InpMaGapAtr * atr14[t] : rma[t] + InpMaGapAtr * atr14[t];
     }

   int c = n - 2;
   g_utPos = pos[c]; g_trail = trail[c]; g_atrNow = atr14[c]; g_hma = hma[c];
   g_hmaUp = (c > hmaStart && hma[c] > hma[c - 1]);
   g_aimaDir = (r[c].close > rma[c]) ? 1 : -1;
   g_aimaStop = g_arrAima[c];

   ArrayResize(g_sigT, 0); ArrayResize(g_sigD, 0); ArrayResize(g_sigP, 0);
   g_sigBuy = false; g_sigSell = false;
   for(int i = MathMax(1, n - 120); i <= n - 1; i++)
     {
      bool buy = (src[i - 1] < trail[i - 1] && src[i] > trail[i]);
      bool sell = (trail[i - 1] < src[i - 1] && trail[i] > src[i]);
      if(!buy && !sell) continue;
      int k = ArraySize(g_sigT);
      ArrayResize(g_sigT, k + 1); ArrayResize(g_sigD, k + 1); ArrayResize(g_sigP, k + 1);
      g_sigT[k] = r[i].time; g_sigD[k] = buy ? 1 : -1; g_sigP[k] = buy ? r[i].low : r[i].high;
      if(i == c) { g_sigBuy = buy; g_sigSell = sell; }
     }

   g_orbH = 0; g_orbL = 0; int sa, sb;
   if(ParseSessao(InpOrbSessao, sa, sb))
     {
      double h = 0, l = 0; bool prevS = false;
      for(int t = 0; t < n; t++)
        {
         bool inS = InSessao(r[t].time, sa, sb);
         if(inS && !prevS) { h = r[t].high; l = r[t].low; }
         else if(inS) { if(r[t].high > h) h = r[t].high; if(r[t].low < l) l = r[t].low; }
         prevS = inS;
        }
      g_orbH = h; g_orbL = l;
     }
  }

bool PivotHigh(const MqlRates &r[], const int i, const int d) { for(int o = 1; o <= d; o++) if(r[i].high <= r[i - o].high || r[i].high < r[i + o].high) return false; return true; }
bool PivotLow(const MqlRates &r[], const int i, const int d)  { for(int o = 1; o <= d; o++) if(r[i].low >= r[i - o].low || r[i].low > r[i + o].low) return false; return true; }
double RejBear(const MqlRates &r[], const int n, const int i, const double atr) { double lo = r[i].low; int fin = MathMin(n - 1, i + MathMax(1, InpSRReactionBars)); for(int k = i + 1; k <= fin; k++) lo = MathMin(lo, r[k].low); return MathMax(0.0, r[i].high - lo) / atr; }
double RejBull(const MqlRates &r[], const int n, const int i, const double atr) { double hi = r[i].high; int fin = MathMin(n - 1, i + MathMax(1, InpSRReactionBars)); for(int k = i + 1; k <= fin; k++) hi = MathMax(hi, r[k].high); return MathMax(0.0, hi - r[i].low) / atr; }

void AddCand(const double price, const double atr, const double rej, const datetime t)
  {
   double w = MathMax(_Point * 2.0, atr * InpSRWidthATR), mrg = MathMax(w, atr * InpSRMergeATR);
   int nearest = -1; double nd = DBL_MAX;
   for(int i = 0; i < ArraySize(g_zones); i++) { double d = MathAbs(price - g_zones[i].center); if(d <= MathMax(mrg, g_zones[i].half_width) && d < nd) { nearest = i; nd = d; } }
   if(nearest < 0) { int s = ArraySize(g_zones); ArrayResize(g_zones, s + 1); g_zones[s].center = price; g_zones[s].half_width = w; g_zones[s].rej_sum = rej; g_zones[s].touches = 1; g_zones[s].newest = t; g_zones[s].oldest = t; g_zones[s].score = 0; return; }
   double ow = (double)g_zones[nearest].touches;
   g_zones[nearest].center = (g_zones[nearest].center * ow + price) / (ow + 1.0);
   g_zones[nearest].half_width = MathMax(g_zones[nearest].half_width, w);
   g_zones[nearest].rej_sum += rej; g_zones[nearest].touches++;
   if(t > g_zones[nearest].newest) g_zones[nearest].newest = t;
   if(t < g_zones[nearest].oldest) g_zones[nearest].oldest = t;
  }

void SortIdx(int &idx[]) { for(int i = 0; i < ArraySize(idx) - 1; i++) for(int j = i + 1; j < ArraySize(idx); j++) if(g_zones[idx[j]].score > g_zones[idx[i]].score) { int tmp = idx[i]; idx[i] = idx[j]; idx[j] = tmp; } }

void CalcSR()
  {
   g_srN = 0; MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, _Period, 1, MathMax(100, InpSRLookback), r);
   if(n < InpSRAtr + InpSRPivot * 2 + 10 || ArraySize(r) < n) return;
   double atr[]; BuildATR(r, n, atr, InpSRAtr); ArrayResize(g_zones, 0);
   for(int i = MathMax(InpSRAtr, InpSRPivot); i <= n - InpSRPivot - 1; i++)
     {
      if(atr[i] <= 0.0) continue;
      if(PivotHigh(r, i, InpSRPivot)) AddCand(r[i].high, atr[i], RejBear(r, n, i, atr[i]), r[i].time);
      if(PivotLow(r, i, InpSRPivot))  AddCand(r[i].low,  atr[i], RejBull(r, n, i, atr[i]), r[i].time);
     }
   double ps = (double)MathMax(60, PeriodSeconds(_Period)), lb = (double)MathMax(1, InpSRLookback);
   datetime newest = r[n - 1].time;
   for(int i = 0; i < ArraySize(g_zones); i++)
     {
      double age = (double)(newest - g_zones[i].newest) / ps, rec = MathMax(0.0, 1.0 - age / lb), avg = g_zones[i].rej_sum / MathMax(1, g_zones[i].touches);
      g_zones[i].score = 100.0 * (0.45 * MathMin(1.0, g_zones[i].touches / 5.0) + 0.35 * MathMin(1.0, avg / 3.0) + 0.20 * rec);
     }
   double px = r[n - 1].close; int sup[], res[];
   for(int i = 0; i < ArraySize(g_zones); i++)
     {
      if(g_zones[i].touches < MathMax(1, InpSRMinTouches)) continue;
      if(g_zones[i].center <= px) { int k = ArraySize(sup); ArrayResize(sup, k + 1); sup[k] = i; }
      else { int k = ArraySize(res); ArrayResize(res, k + 1); res[k] = i; }
     }
   SortIdx(sup); SortIdx(res);
   int m = MathMax(1, InpSRMaxZones), tot = MathMin(ArraySize(sup), m) + MathMin(ArraySize(res), m);
   ArrayResize(g_srC, tot); ArrayResize(g_srHW, tot); ArrayResize(g_srScore, tot); ArrayResize(g_srSup, tot); ArrayResize(g_srT, tot);
   for(int k = 0; k < MathMin(ArraySize(sup), m); k++) { PriceZone z = g_zones[sup[k]]; g_srC[g_srN] = z.center; g_srHW[g_srN] = z.half_width; g_srScore[g_srN] = z.score; g_srSup[g_srN] = true; g_srT[g_srN] = z.touches; g_srN++; }
   for(int k = 0; k < MathMin(ArraySize(res), m); k++) { PriceZone z = g_zones[res[k]]; g_srC[g_srN] = z.center; g_srHW[g_srN] = z.half_width; g_srScore[g_srN] = z.score; g_srSup[g_srN] = false; g_srT[g_srN] = z.touches; g_srN++; }
  }

void ForcaDe(const int sh, double &fc, double &fv, double &vr, string &cl, color &cc)
  {
   MqlRates r[]; ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, _Period, 0, InpMediaVol + sh + 2, r);
   if(n < InpMediaVol + sh + 1 || ArraySize(r) < n) return;
   double soma = 0; for(int k = sh + 1; k <= sh + InpMediaVol; k++) soma += (double)r[k].tick_volume;
   double med = soma / InpMediaVol, rng = MathMax(_Point, r[sh].high - r[sh].low);
   double corpo = r[sh].close - r[sh].open, pc = corpo / rng, clv = ((r[sh].close - r[sh].low) - (r[sh].high - r[sh].close)) / rng;
   vr = (med > 0.0) ? (double)r[sh].tick_volume / med : 1.0;
   double base = 50.0 + pc * 30.0 + clv * 20.0;
   if(vr > 1.2) { if(pc > 0) base += MathMin(15.0, (vr - 1.0) * 10.0); else if(pc < 0) base -= MathMin(15.0, (vr - 1.0) * 10.0); }
   fc = ClampVal(base, 5.0, 95.0); fv = 100.0 - fc;
   double atr = (g_atrNow > 0) ? g_atrNow : rng;
   if(rng <= InpInerciaATR * atr || MathAbs(corpo) / rng < 0.12) { cl = "INERCIA / COMPRESSAO"; cc = C'230,190,65'; }
   else if(fc >= 75.0) { cl = (vr > 1.5) ? "AGRESSAO COMPRADORA" : "CONTROLE COMPRADOR"; cc = C'0,220,135'; }
   else if(fv >= 75.0) { cl = (vr > 1.5) ? "AGRESSAO VENDEDORA" : "CONTROLE VENDEDOR"; cc = C'245,60,75'; }
   else { cl = "MERCADO EQUILIBRADO"; cc = clrSilver; }
  }

void CalcForca() { ForcaDe(0, g_fC, g_fV, g_vol, g_cls, g_clsCor); string c2; color cc2; ForcaDe(1, g_cfC, g_cfV, g_cvol, c2, cc2); }

void CalcBias()
  {
   g_bias = 0;
   for(int k = 0; k < g_LN; k++) { MqlRates x[]; if(CopyRates(_Symbol, g_LTF[k], 0, 1, x) == 1) g_bias += (x[0].close > x[0].open) ? 1 : ((x[0].close < x[0].open) ? -1 : 0); }
  }

double BarreiraZona(const bool buy, const double entry)
  {
   double best = 0;
   if(g_UseSR) for(int i = 0; i < g_srN; i++)
     {
      double d = buy && !g_srSup[i] ? (g_srC[i] - g_srHW[i]) - entry : (!buy && g_srSup[i] ? entry - (g_srC[i] + g_srHW[i]) : 0);
      if(d > _Point * 5 && (best == 0 || d < best)) best = d;
     }
   return best;
  }

double BarreiraMacro(const bool buy, const double entry)
  {
   double best = 0;
   if(g_LN > 0) { MqlRates x[]; if(CopyRates(_Symbol, g_LTF[0], 0, 2, x) > 0) for(int i = 0; i < ArraySize(x); i++) { double d = buy ? x[i].high - entry : entry - x[i].low; if(d > _Point * 5 && (best == 0 || d < best)) best = d; } }
   if(g_UseORB && g_orbH > 0) { double d = buy ? g_orbH - entry : entry - g_orbL; if(d > _Point * 5 && (best == 0 || d < best)) best = d; }
   return best;
  }

bool CalcSLTP(const bool buy, const double entry, const double lot, double &sl, double &tp, const bool automatico)
  {
   double stopLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double tpD = DistMoney(lot, g_AlvoUSD), slD = DistMoney(lot, InpStopUSD);
   if(tpD <= 0 || slD <= 0) return false;
   if(g_SmartSL)
     {
      double lvl = 0, c1 = g_trail, c2 = g_aimaStop;
      if(buy) { if(c1 > 0 && c1 < entry) lvl = c1; if(c2 > 0 && c2 < entry && c2 > lvl) lvl = c2; }
      else    { if(c1 > entry) lvl = c1; if(c2 > entry && (lvl == 0 || c2 < lvl)) lvl = c2; }
      if(lvl > 0) { double d = MathAbs(entry - lvl) + g_atrNow * 0.1; slD = MathMax(DistMoney(lot, InpStopMinUSD), MathMin(DistMoney(lot, InpStopMaxUSD), d)); }
     }
   if(g_SmartTP)
     {
      double bz = BarreiraZona(buy, entry), bm = BarreiraMacro(buy, entry), bd = 0;
      if(bz > 0) bd = bz;
      if(bm > 0 && (bd == 0 || bm < bd)) bd = bm;
      if(bd > 0 && bd < tpD) { if(bd >= 0.5 * tpD) tpD = bd; else if(automatico && bz > 0 && bz == bd) return false; }
     }
   tpD = MathMax(tpD, stopLvl + _Point); slD = MathMax(slD, stopLvl + _Point);
   if(automatico && (tpD / slD) < InpMinRR) return false;
   sl = NormalizeDouble(buy ? entry - slD : entry + slD, _Digits);
   tp = NormalizeDouble(buy ? entry + tpD : entry - tpD, _Digits);
   return true;
  }

bool EnviarMercado(const bool buy, const double lot, const string cmt, const bool automatico)
  {
   double entry = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID), sl, tp;
   if(!CalcSLTP(buy, entry, lot, sl, tp, automatico)) return false;
   return buy ? trade.Buy(lot, _Symbol, 0, sl, tp, cmt) : trade.Sell(lot, _Symbol, 0, sl, tp, cmt);
  }

void OrdemPendenteManual(const bool buy, const int tipo)
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double d = g_DistPend * _Point, off = InpOffsetStopLimit * _Point, lot = NormLot(g_Lote), sl, tp;
   if(tipo == 0) { double pr = NormalizeDouble(buy ? ask - d : bid + d, _Digits); if(CalcSLTP(buy, pr, lot, sl, tp, false)) { if(buy) trade.BuyLimit(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "LIMIT"); else trade.SellLimit(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "LIMIT"); } }
   else if(tipo == 1) { double pr = NormalizeDouble(buy ? ask + d : bid - d, _Digits); if(CalcSLTP(buy, pr, lot, sl, tp, false)) { if(buy) trade.BuyStop(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "STOP"); else trade.SellStop(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "STOP"); } }
   else { double trig = NormalizeDouble(buy ? ask + d : bid - d, _Digits), lim = NormalizeDouble(buy ? trig - off : trig + off, _Digits); if(CalcSLTP(buy, lim, lot, sl, tp, false)) trade.OrderOpen(_Symbol, buy ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT, lot, lim, trig, sl, tp, ORDER_TIME_GTC, 0, "STOPLIMIT"); }
  }

void GridPendentes(const bool buy)
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), lot = NormLot(g_Lote);
   for(int k = 1; k <= g_GridN; k++)
     {
      double d = g_GridDist * _Point * k, sl, tp;
      double pr = NormalizeDouble(g_GridStop ? (buy ? ask + d : bid - d) : (buy ? ask - d : bid + d), _Digits);
      if(!CalcSLTP(buy, pr, lot, sl, tp, false)) continue;
      if(g_GridStop) { if(buy) trade.BuyStop(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GRID STP"); else trade.SellStop(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GRID STP"); }
      else           { if(buy) trade.BuyLimit(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GRID LMT"); else trade.SellLimit(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GRID LMT"); }
     }
  }

void Rajada(const bool buy) { double lot = NormLot(g_Lote); for(int k = 1; k <= g_GridN; k++) EnviarMercado(buy, lot, "RAJADA " + IntegerToString(k), false); }

void FecharTudo()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic) trade.PositionClose(tk);
     }
  }

void CancelarPendentes()
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && (ulong)OrderGetInteger(ORDER_MAGIC) == InpMagic) trade.OrderDelete(tk);
     }
  }

int ContarPosicoes()
  {
   int c = 0;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic) c++;
     }
   return c;
  }

double LucroEA()
  {
   double total = 0.0;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic)
         total += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
   return total;
  }

void ProtegerMetaManual()
  {
   double meta  = MathMax(0.01, InpMetaDisparoUSD);
   double recuo = MathMax(0.01, InpTravaLucroUSD);
   double lucro = LucroEA();
   if(lucro > g_PicoLucroUSD) g_PicoLucroUSD = lucro;
   if(!g_MetaAtingida && lucro >= meta) { g_MetaAtingida = true; CancelarPendentes(); }
   if(!g_MetaAtingida) return;
   double piso = InpDeixarLucroCorrer ? MathMax(meta, g_PicoLucroUSD - recuo) : meta;
   if(lucro < piso)
     {
      FecharTudo(); CancelarPendentes();
      g_MetaAtingida = false; g_PicoLucroUSD = 0.0;
     }
  }

void DisparoManual(const bool buy, const int quantidade)
  {
   if(!g_GridArmado)
     {
      Alert("Clique em ARMAR GRID antes de disparar!");
      return;
     }
   int n = MathMax(1, MathMin(20, quantidade));
   double lot = NormLot(g_Lote);
   for(int k = 1; k <= n; k++)
      EnviarMercado(buy, lot, "HFT DISPARO " + IntegerToString(k) + "/" + IntegerToString(n), false);
  }

void AddVoto(const string nome, const int v, const int peso)
  {
   if(peso <= 0 || g_vN >= NVOTOS) return;
   g_vNome[g_vN] = nome; g_vVal[g_vN] = v; g_vN++;
   if(v > 0) g_vBuy += peso;
   if(v < 0) g_vSell += peso;
  }

int VotoS10()
  {
   if(!InpUsarS10) return 0;
   MqlRates bars[];
   int count = BuildBars10s(_Symbol, 10, 40, bars);
   if(count < InpS10EmaLenta + 2) return 0;
   double emaFast[], emaSlow[]; ArrayResize(emaFast, count); ArrayResize(emaSlow, count);
   double af = 2.0 / (InpS10EmaRapida + 1.0), as = 2.0 / (InpS10EmaLenta + 1.0);
   for(int i = 0; i < count; i++)
     {
      if(i == 0) { emaFast[i] = bars[i].close; emaSlow[i] = bars[i].close; }
      else { emaFast[i] = (bars[i].close * af) + (emaFast[i-1] * (1 - af)); emaSlow[i] = (bars[i].close * as) + (emaSlow[i-1] * (1 - as)); }
     }
   int last = count - 1;
   bool up = true, dn = true;
   for(int i = last; i > last - InpS10MinCandles && i >= 0; i--)
     {
      if(bars[i].close <= bars[i].open) up = false;
      if(bars[i].close >= bars[i].open) dn = false;
     }
   if(up && emaFast[last] > emaSlow[last]) return 1;
   if(dn && emaFast[last] < emaSlow[last]) return -1;
   return 0;
  }

void CalcVotos()
  {
   g_vN = 0; g_vBuy = 0; g_vSell = 0;
   double px = SymbolInfoDouble(_Symbol, SYMBOL_BID), atr = (g_atrNow > 0) ? g_atrNow : _Point * 10;
   if(g_UseUT)     AddVoto("UT Bot",  (g_utPos > 0) ? 1 : ((g_utPos < 0) ? -1 : 0), InpPesoUT);
   if(g_UseHMA)    AddVoto("Hull MA", g_hmaUp ? 1 : -1, InpPesoHMA);
   if(g_UseMAStop) AddVoto("AI_MA",   g_aimaDir, InpPesoMA);
   int vS10 = VotoS10();
   if(vS10 != 0)   AddVoto("Micro 10s", vS10, InpPesoS10);
   AddVoto("Forca",   (g_cfC >= InpForcaMin) ? 1 : ((g_cfV >= InpForcaMin) ? -1 : 0), InpPesoForca);
   AddVoto("Camadas", (g_bias >= MathMax(1, InpBiasMin)) ? 1 : ((g_bias <= -MathMax(1, InpBiasMin)) ? -1 : 0), InpPesoBias);
   if(g_UseSR)
     {
      int sr = 0;
      for(int z = 0; z < g_srN; z++) if(MathAbs(px - g_srC[z]) <= g_srHW[z] + 0.5 * atr) sr += g_srSup[z] ? 1 : -1;
      AddVoto("S/R", (sr > 0) ? 1 : ((sr < 0) ? -1 : 0), InpPesoSR);
     }
   if(g_UseORB && g_orbH > 0) AddVoto("ORB", (px > g_orbH) ? 1 : ((px < g_orbL) ? -1 : 0), InpPesoORB);

   g_vDecisao = "AGUARDA";
   if(g_vBuy  >= InpMinVotosCompra && g_vSell <= InpMaxVotosContra && g_vBuy  > g_vSell) g_vDecisao = "COMPRA";
   if(g_vSell >= InpMinVotosVenda  && g_vBuy  <= InpMaxVotosContra && g_vSell > g_vBuy)  g_vDecisao = "VENDA";
  }

void Automacao()
  {
   if(!g_AutoTrade || ContarPosicoes() >= InpMaxPos) return;
   datetime bar = iTime(_Symbol, _Period, 1);
   if(bar == g_lastTradeBar) return;
   bool bt = g_UseUT ? g_sigBuy : false, st = g_UseUT ? g_sigSell : false;
   if(InpGatilhoConsenso) { if(g_vDecisao == "COMPRA") bt = true; if(g_vDecisao == "VENDA") st = true; }
   if(!bt && !st) return;
   g_lastTradeBar = bar;
   if(bt && !st && g_vDecisao == "COMPRA" && g_cvol >= InpVolMin) EnviarMercado(true, NormLot(g_Lote), "AUTO COMPRA", true);
   if(st && !bt && g_vDecisao == "VENDA"  && g_cvol >= InpVolMin) EnviarMercado(false, NormLot(g_Lote), "AUTO VENDA", true);
  }

void FecharPorFiltro(const int modo)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double pr = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if((modo == 0 && isb) || (modo == 1 && !isb) || (modo == 2 && pr > 0) || (modo == 3 && pr < 0)) trade.PositionClose(tk);
     }
  }

void BreakEvenTodas()
  {
   double sl0 = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double op = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      if(isb && bid > op + sl0 && (sl == 0 || sl < op)) trade.PositionModify(tk, NormalizeDouble(op, _Digits), tp);
      if(!isb && ask < op - sl0 && (sl == 0 || sl > op)) trade.PositionModify(tk, NormalizeDouble(op, _Digits), tp);
     }
  }

void TrailingTodas()
  {
   double sl0 = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double op = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
      if(isb && bid - op >= InpTrailInicio * _Point) { double ns = NormalizeDouble(bid - InpTrailDist * _Point, _Digits); if((sl == 0 || ns > sl) && ns < bid - sl0) trade.PositionModify(tk, ns, tp); }
      if(!isb && op - ask >= InpTrailInicio * _Point) { double ns = NormalizeDouble(ask + InpTrailDist * _Point, _Digits); if((sl == 0 || ns < sl) && ns > ask + sl0) trade.PositionModify(tk, ns, tp); }
     }
  }

void ReverterPosicao()
  {
   int tipo = -1;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic) { tipo = (int)PositionGetInteger(POSITION_TYPE); break; }
     }
   if(tipo < 0) return;
   FecharTudo();
   EnviarMercado(tipo != POSITION_TYPE_BUY, NormLot(g_Lote), "REVERSAO", false);
  }

//+------------------------------------------------------------------+
//| DESENHO UNIFICADO: BONECA RUSSA (ESQ) + MINI-GRAFICO & HUD (DIR) |
//+------------------------------------------------------------------+
int PrecoParaY(const double preco, const double pMax, const double pMin, const int topY, const int botY)
  {
   if(pMax <= pMin) return (topY + botY) / 2;
   int y = topY + (int)MathRound(((pMax - preco) / (pMax - pMin)) * (botY - topY));
   return MathMax(topY, MathMin(botY, y));
  }

void DesenharCandle(int x1, int x2, double open, double high, double low, double close,
                    double pMax, double pMin, int topY, int botY,
                    color corAlta, color corBaixa, bool preenchido, int espLinha)
  {
   if(x2 < x1) return;
   bool alta = (close >= open);
   color cor = alta ? corAlta : corBaixa;
   uint colLinha = ColorToARGB(cor, 255);
   uint colCorpo = ColorToARGB(cor, InpOpacidadeCheio);
   int yOpen = PrecoParaY(open, pMax, pMin, topY, botY), yClose = PrecoParaY(close, pMax, pMin, topY, botY);
   int yHigh = PrecoParaY(high, pMax, pMin, topY, botY), yLow = PrecoParaY(low, pMax, pMin, topY, botY);
   int yTop = MathMin(yOpen, yClose), yBot = MathMax(yOpen, yClose);
   if(yBot - yTop < 2) yBot = yTop + 2;
   if(x2 - x1 < 2) { ExtCanvas.LineVertical(x1, yHigh, yLow, colLinha); return; }
   if(g_ShowPavios)
     {
      int xMid = (x1 + x2) / 2;
      if(preenchido) ExtCanvas.LineVertical(xMid, yHigh, yLow, colLinha);
      else { if(yHigh < yTop) ExtCanvas.LineVertical(xMid, yHigh, yTop, colLinha); if(yLow > yBot) ExtCanvas.LineVertical(xMid, yBot, yLow, colLinha); }
     }
   if(preenchido)
     {
      ExtCanvas.FillRectangle(x1, yTop, x2, yBot, colCorpo);
      ExtCanvas.Rectangle(x1, yTop, x2, yBot, ColorToARGB(InpCorBordaCheio, 160));
     }
   else
      for(int b = 0; b < espLinha; b++)
         if(x1 + b < x2 - b && yTop + b < yBot - b) ExtCanvas.Rectangle(x1 + b, yTop + b, x2 - b, yBot - b, colLinha);
  }

void DesenharCamadaS10(datetime tInicio, datetime tFim, int secMacro, int xStart, int xEnd,
                       double pMax, double pMin, int topY, int botY, bool preenchido)
  {
   if(secMacro <= 0 || xEnd <= xStart) return;
   double pxs = (double)(xEnd - xStart) / (double)secMacro;
   if(pxs * 10.0 < 2.0) return;
   MqlTick ticks[];
   int total = CopyTicksRange(_Symbol, ticks, COPY_TICKS_INFO, (ulong)tInicio * 1000, (ulong)tFim * 1000);
   if(total <= 0 || total > 300000 || ArraySize(ticks) < total) return;
   int idx = 0;
   while(idx < total)
     {
      long b10 = ((long)ticks[idx].time / 10) * 10;
      double o = ticks[idx].bid, h = o, l = o, c = o;
      while(idx < total && ((long)ticks[idx].time / 10) * 10 == b10)
        {
         double pr = ticks[idx].bid;
         if(pr > 0) { if(pr > h) h = pr; if(pr < l) l = pr; c = pr; }
         idx++;
        }
      int seg = (int)(b10 - (long)tInicio);
      if(seg >= 0 && seg < secMacro)
        {
         int bx1 = xStart + (int)MathRound(seg * pxs);
         int bx2 = xStart + (int)MathRound((seg + 10) * pxs) - 1;
         if(bx2 >= bx1) DesenharCandle(bx1, bx2, o, h, l, c, pMax, pMin, topY, botY, g_ColUp[3], g_ColDn[3], preenchido, 1);
        }
     }
  }

//--- MINI-GRAFICO AO VIVO NA METADE DIREITA (CANDLES + INDICADORES + FORCA) ---
void DesenharMiniGraficoDireita(int xStart, int xEnd, int yTop, int yBot)
  {
   int wArea = xEnd - xStart;
   int hArea = yBot - yTop;
   if(wArea < 120 || hArea < 100) return;

   int qtd = MathMax(15, MathMin(90, InpQtdCandlesDir));
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, _Period, 0, qtd, r);
   if(n <= 2 || ArraySize(r) < n) return;

   // Calcula Heiken Ashi se ativado
   double cO[], cH[], cL[], cC[];
   ArrayResize(cO, n); ArrayResize(cH, n); ArrayResize(cL, n); ArrayResize(cC, n);
   for(int i = 0; i < n; i++)
     {
      if(g_ShowHA)
        {
         cC[i] = (r[i].open + r[i].high + r[i].low + r[i].close) / 4.0;
         cO[i] = (i == 0) ? (r[0].open + r[0].close) / 2.0 : (cO[i - 1] + cC[i - 1]) / 2.0;
         cH[i] = MathMax(r[i].high, MathMax(cO[i], cC[i]));
         cL[i] = MathMin(r[i].low,  MathMin(cO[i], cC[i]));
        }
      else { cO[i] = r[i].open; cH[i] = r[i].high; cL[i] = r[i].low; cC[i] = r[i].close; }
     }

   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = 0; i < n; i++)
     {
      if(cH[i] > pMax) pMax = cH[i];
      if(cL[i] < pMin) pMin = cL[i];
     }
   double margem = (pMax - pMin) * 0.12;
   if(margem <= 0) margem = _Point * 10;
   pMax += margem; pMin -= margem;

   // Zonas de Suporte e Resistencia no Mini-Grafico
   if(g_UseSR)
      for(int z = 0; z < g_srN; z++)
        {
         if(g_srC[z] < pMin || g_srC[z] > pMax) continue;
         int y1 = PrecoParaY(g_srC[z] + g_srHW[z], pMax, pMin, yTop, yBot);
         int y2 = PrecoParaY(g_srC[z] - g_srHW[z], pMax, pMin, yTop, yBot);
         color col = g_srSup[z] ? clrMediumSeaGreen : clrIndianRed;
         ExtCanvas.FillRectangle(xStart, y1, xEnd, MathMax(y1 + 2, y2), ColorToARGB(col, 45));
         ExtCanvas.LineHorizontal(xStart, xEnd, (y1 + y2) / 2, ColorToARGB(col, 180));
        }

   // Linhas ORB
   if(g_UseORB && g_orbH > 0)
     {
      if(g_orbH >= pMin && g_orbH <= pMax) ExtCanvas.LineHorizontal(xStart, xEnd, PrecoParaY(g_orbH, pMax, pMin, yTop, yBot), ColorToARGB(clrDodgerBlue, 180));
      if(g_orbL >= pMin && g_orbL <= pMax) ExtCanvas.LineHorizontal(xStart, xEnd, PrecoParaY(g_orbL, pMax, pMin, yTop, yBot), ColorToARGB(clrOrangeRed, 180));
     }

   // Candles + Linhas UT Bot / Hull MA / AI_MA + Setas + % Forca
   int padL = 8, padR = 52; // espaco para escala de preco na direita
   int plotW = MathMax(20, wArea - padL - padR);
   double stepX = (double)plotW / (double)n;
   int cw = MathMax(2, (int)MathFloor(stepX * 0.70));

   int prevX = -1, prevYut = -1, prevYhma = -1, prevYma = -1;
   for(int i = 0; i < n; i++)
     {
      int cx = xStart + padL + (int)MathRound((i + 0.5) * stepX);
      int x1 = cx - cw / 2, x2 = cx + cw / 2;
      DesenharCandle(x1, x2, cO[i], cH[i], cL[i], cC[i], pMax, pMin, yTop, yBot, C'22,163,74', C'220,38,38', true, 1);

      // Mapeia indicadores historicos deste timestamp
      int hIdx = g_arrHistN - (n - i);
      if(hIdx >= 0 && hIdx < g_arrHistN)
        {
         int yUt  = PrecoParaY(g_arrTrail[hIdx], pMax, pMin, yTop, yBot);
         int yHma = PrecoParaY(g_arrHma[hIdx],   pMax, pMin, yTop, yBot);
         int yMa  = PrecoParaY(g_arrAima[hIdx],  pMax, pMin, yTop, yBot);
         if(prevX >= 0)
           {
            if(g_UseUT)     ExtCanvas.Line(prevX, prevYut,  cx, yUt,  ColorToARGB(clrGold, 220));
            if(g_UseHMA && g_arrHma[hIdx] > 0) ExtCanvas.Line(prevX, prevYhma, cx, yHma, ColorToARGB(clrDeepSkyBlue, 220));
            if(g_UseMAStop) ExtCanvas.Line(prevX, prevYma,  cx, yMa,  ColorToARGB(clrMagenta, 200));
           }
         prevX = cx; prevYut = yUt; prevYhma = yHma; prevYma = yMa;
        }

      // Setas de Compra/Venda
      for(int s = 0; s < ArraySize(g_sigT); s++)
        {
         if(g_sigT[s] == r[i].time)
           {
            bool isB = (g_sigD[s] > 0);
            int sy = PrecoParaY(isB ? cL[i] : cH[i], pMax, pMin, yTop, yBot) + (isB ? 10 : -18);
            ExtCanvas.FontSet("Segoe UI", 10, FW_BOLD);
            ExtCanvas.TextOut(cx - 4, sy, isB ? "▲" : "▼", ColorToARGB(isB ? clrLime : clrRed, 255));
           }
        }

      // % Forca em cima dos ultimos 6 candles
      int shiftFromLast = (n - 1) - i;
      if(InpTextoNosCandles && shiftFromLast < 6)
        {
         double fc, fv, vr; string cl; color cc;
         ForcaDe(shiftFromLast, fc, fv, vr, cl, cc);
         bool domC = (fc >= fv);
         string pTxt = domC ? StringFormat("C%.0f", fc) : StringFormat("V%.0f", fv);
         int py = PrecoParaY(domC ? cH[i] : cL[i], pMax, pMin, yTop, yBot) + (domC ? -14 : 4);
         ExtCanvas.FontSet("Segoe UI", 7, FW_BOLD);
         ExtCanvas.TextOut(cx - 8, py, pTxt, ColorToARGB(domC ? clrLime : clrTomato, 255));
        }
     }

   // Linha de Preco Atual (Bid) e Regua de Precos
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   int yBid = PrecoParaY(bid, pMax, pMin, yTop, yBot);
   ExtCanvas.LineHorizontal(xStart, xEnd - padR, yBid, ColorToARGB(clrWhite, 160));
   ExtCanvas.FillRectangle(xEnd - padR, yBid - 8, xEnd - 2, yBid + 8, ColorToARGB(C'0,120,200', 255));
   ExtCanvas.FontSet("Segoe UI", 7, FW_BOLD);
   ExtCanvas.TextOut(xEnd - padR + 3, yBid - 6, DoubleToString(bid, _Digits), ColorToARGB(clrWhite, 255));

   // Linhas das Posicoes Abertas no Mini-Grafico
   for(int i = 0; i < PositionsTotal(); i++)
     {
      if(PositionGetTicket(i) == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      double op = PositionGetDouble(POSITION_PRICE_OPEN);
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      int yOp = PrecoParaY(op, pMax, pMin, yTop, yBot);
      ExtCanvas.LineHorizontal(xStart, xEnd - padR, yOp, ColorToARGB(isb ? clrLime : clrRed, 230));
     }
  }

void DesenharTudo()
  {
   if(!g_CanvasOk || g_W <= 0 || g_H <= 0) return;
   ExtCanvas.Erase(ColorToARGB(InpCorFundoDir, 255));
   ExtCanvas.FillRectangle(0, 0, g_SplitX, g_H, ColorToARGB(InpCorFundoBoneca, 255));
   ExtCanvas.LineVertical(g_SplitX, 0, g_H, ColorToARGB(C'70,80,100', 255));

   //--- 1. BONECA RUSSA FRACTAL (ESQUERDA) ----------------------------
   if(g_LN > 0)
     {
      ENUM_TIMEFRAMES tfMacro = g_LTF[0];
      int secMacro = PeriodSeconds(tfMacro);
      MqlRates macroRates[]; ArraySetAsSeries(macroRates, true);
      int copied = CopyRates(_Symbol, tfMacro, g_ShiftInicio, g_QtdCandles, macroRates);
      if(secMacro > 0 && copied > 0 && ArraySize(macroRates) >= copied)
        {
         double pMax = -DBL_MAX, pMin = DBL_MAX;
         for(int i = 0; i < copied; i++) { if(macroRates[i].high > pMax) pMax = macroRates[i].high; if(macroRates[i].low < pMin) pMin = macroRates[i].low; }
         double margem = (pMax - pMin) * 0.05; if(margem <= 0) margem = _Point * 10;
         pMax += margem; pMin -= margem;
         if(MathAbs(g_ZoomY - 1.0) > 0.001) { double centro = macroRates[0].close, meia = (pMax - pMin) / 2.0 / g_ZoomY; pMax = centro + meia; pMin = centro - meia; }

         int topY = g_TopYL, botY = g_H - g_BotMargin;
         int margemX = 10, areaLargura = MathMax(1, g_SplitX - margemX * 2);
         int gap = (copied > 1) ? 8 : 0;
         int larguraMacro = (areaLargura - gap * (copied - 1)) / copied;
         if(botY - topY > 40 && larguraMacro >= 6)
           {
            bool cheio[4]; cheio[0] = g_MacroCheio; for(int k = 1; k < 4; k++) cheio[k] = !cheio[k - 1];
            for(int idx = 0; idx < copied; idx++)
              {
               int mIdx = copied - 1 - idx;
               datetime tInicio = macroRates[mIdx].time, tFim = tInicio + secMacro;
               int x1 = margemX + idx * (larguraMacro + gap), x2 = x1 + larguraMacro;

               string lbl = (secMacro >= 86400) ? TimeToString(tInicio, TIME_DATE) : TimeToString(tInicio, TIME_MINUTES);
               ExtCanvas.FontSet("Segoe UI", InpFonteData, FW_BOLD);
               ExtCanvas.TextOut(x1 + 2, botY + 4, lbl, ColorToARGB(clrSilver, 220));

               if(cheio[0])
                  DesenharCandle(x1, x2, macroRates[mIdx].open, macroRates[mIdx].high, macroRates[mIdx].low,
                                 macroRates[mIdx].close, pMax, pMin, topY, botY, g_ColUp[0], g_ColDn[0], true, 3);

               int xs = x1 + 4, xe = x2 - 4;
               double pxs = (double)(xe - xs) / (double)secMacro;
               int ultimaAtiva = 0;
               for(int k = 1; k < g_LN && k < 4; k++)
                 {
                  if(!g_ShowL[k]) continue;
                  int ts = PeriodSeconds(g_LTF[k]);
                  if(ts <= 0 || ts >= secMacro || pxs * ts < 1.0) continue;
                  MqlRates r[]; int n = CopyRates(_Symbol, g_LTF[k], tInicio, tFim - 1, r);
                  if(n <= 0 || ArraySize(r) < n) continue;
                  ultimaAtiva = k;
                  for(int i = 0; i < n; i++)
                    {
                     int sx1 = xs + (int)MathRound((double)(r[i].time - tInicio) * pxs);
                     int sx2 = xs + (int)MathRound((double)(r[i].time + ts - tInicio) * pxs) - 1;
                     DesenharCandle(sx1, sx2, r[i].open, r[i].high, r[i].low, r[i].close, pMax, pMin, topY, botY,
                                    g_ColUp[k], g_ColDn[k], cheio[k], (k == 1 ? 2 : 1));
                    }
                 }
               if(g_ShowS10 && secMacro <= 900 && ultimaAtiva >= 0 && ultimaAtiva < 4)
                  DesenharCamadaS10(tInicio, tFim, secMacro, xs, xe, pMax, pMin, topY, botY, !cheio[ultimaAtiva]);
               if(!cheio[0])
                  DesenharCandle(x1, x2, macroRates[mIdx].open, macroRates[mIdx].high, macroRates[mIdx].low,
                                 macroRates[mIdx].close, pMax, pMin, topY, botY, g_ColUp[0], g_ColDn[0], false, 3);
              }
           }
         int lx = margemX, ly = g_H - 19;
         ExtCanvas.FontSet("Segoe UI", InpFonteLegenda, FW_BOLD);
         for(int k = 0; k < g_LN && k < 4; k++)
           {
            if(k > 0 && !g_ShowL[k]) continue;
            string nm = TFName(g_LTF[k]);
            ExtCanvas.TextOut(lx, ly, nm, ColorToARGB(g_ColUp[k], 255));
            lx += ExtCanvas.TextWidth(nm) + 10;
           }
        }
     }

   //--- 2. PAINEL DE FORCA E VOTACAO (RODAPE DA DIREITA) --------------
   int rx = g_SplitX + 10;
   int rw = g_W - rx - 10;
   int footerH = g_ShowHUD ? 105 : 28;
   int chartBot = g_H - footerH - 6;

   // Mini-Grafico ao vivo no meio da metade direita
   DesenharMiniGraficoDireita(g_SplitX + 4, g_W - 4, g_TopYR + 4, chartBot);

   // Rodape da Direita: Painel de Forca + Central de Votacao
   int fy = g_H - footerH;
   ExtCanvas.FillRectangle(g_SplitX + 1, fy, g_W, g_H, ColorToARGB(C'18,22,30', 255));
   ExtCanvas.LineHorizontal(g_SplitX + 1, g_W, fy, ColorToARGB(C'60,70,85', 255));

   double pl = LucroEA();
   ExtCanvas.FontSet("Segoe UI", 8, FW_BOLD);
   string statusLine = StringFormat("SEMI-HFT 10s | %s (%s) | FECHA: %s | Pos: %d | Lucro: %+.2f USD",
                                    _Symbol, TFName(_Period), TempoRestante(), ContarPosicoes(), pl);
   ExtCanvas.TextOut(rx, fy + 4, statusLine, ColorToARGB(pl >= 0 ? clrLime : clrRed, 255));

   if(g_ShowHUD && rw > 160)
     {
      // Barra de Forca Compradora x Vendedora
      int by = fy + 22, bh = 12;
      int wC = (int)MathRound(rw * (g_fC / 100.0));
      ExtCanvas.FillRectangle(rx, by, rx + wC, by + bh, ColorToARGB(C'22,163,74', 255));
      ExtCanvas.FillRectangle(rx + wC, by, rx + rw, by + bh, ColorToARGB(C'220,38,38', 255));
      ExtCanvas.FontSet("Segoe UI", 7, FW_BOLD);
      ExtCanvas.TextOut(rx + 4, by + 1, StringFormat("COMPRA %.0f%%", g_fC), ColorToARGB(clrWhite, 255));
      ExtCanvas.TextOut(rx + rw - 62, by + 1, StringFormat("VENDA %.0f%%", g_fV), ColorToARGB(clrWhite, 255));

      ExtCanvas.TextOut(rx, by + 15, StringFormat("%s | Vol: %.1fx | ATR: %.1f pts | Vies Camadas: %+d",
                                                   g_cls, g_vol, g_atrNow / _Point, g_bias), ColorToARGB(g_clsCor, 255));

      // Placar Central de Votacao
      string vLine = StringFormat("VOTOS: COMPRA %d x VENDA %d  =>  %s", g_vBuy, g_vSell, g_vDecisao);
      color vCol = (g_vDecisao == "COMPRA") ? clrLime : ((g_vDecisao == "VENDA") ? clrTomato : clrGold);
      ExtCanvas.TextOut(rx, by + 32, vLine, ColorToARGB(vCol, 255));

      string det = "";
      for(int i = 0; i < g_vN; i++)
         det += g_vNome[i] + (g_vVal[i] > 0 ? "(+)" : (g_vVal[i] < 0 ? "(-)" : "(0)")) + " ";
      ExtCanvas.FontSet("Segoe UI", 7, FW_NORMAL);
      ExtCanvas.TextOut(rx, by + 48, det, ColorToARGB(clrSilver, 230));
     }

   ExtCanvas.Update();
  }

//+------------------------------------------------------------------+
//| BOTOES COMPLETOS (ESQUERDA: BONECA | DIREITA: TODOS OS DO V7)    |
//+------------------------------------------------------------------+
void CalcGeom()
  {
   g_W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   g_H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(g_W <= 0 || g_H <= 0) return;
   g_SplitX = MathMax(260, g_W * MathMax(40, MathMin(70, InpLarguraBonecaPct)) / 100);
   int dirW = g_W - g_SplitX;
   g_UIScale = ClampVal((double)dirW / 540.0, 0.72, 1.0);
   g_BtnH = MathMax(18, (int)MathRound(20.0 * g_UIScale));
   g_BtnGap = 2;
   g_BtnFont = MathMax(7, (int)MathRound(8.0 * g_UIScale));
  }

void CriarCanvas()
  {
   CalcGeom();
   if(g_W <= 0 || g_H <= 0) return;
   string nm = P + "Canvas";
   if(!g_CanvasOk)
     {
      if(!ExtCanvas.CreateBitmapLabel(nm, 0, 0, g_W, g_H, COLOR_FORMAT_ARGB_NORMALIZE)) return;
      g_CanvasOk = true;
      ObjectSetInteger(0, nm, OBJPROP_ZORDER, 0);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
     }
   else ExtCanvas.Resize(g_W, g_H);
  }

void AddBtn(const int grp, const string nome, const int w, const string texto)
  {
   if(g_nb >= NBTN_MAX) return;
   string obj = P + nome;
   ObjectCreate(0, obj, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w); ObjectSetInteger(0, obj, OBJPROP_YSIZE, g_BtnH);
   ObjectSetString(0, obj, OBJPROP_TEXT, texto); ObjectSetString(0, obj, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, g_BtnFont); ObjectSetInteger(0, obj, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, C'35,39,46'); ObjectSetInteger(0, obj, OBJPROP_BORDER_COLOR, C'70,75,85');
   ObjectSetInteger(0, obj, OBJPROP_ZORDER, 100);
   g_bn[g_nb] = nome; g_bw[g_nb] = w; g_bg[g_nb] = grp; g_nb++;
  }

void OrganizarBotoes()
  {
   int xL = 8, yL = 6, maxL = g_SplitX - 8;
   int xR = g_SplitX + 8, yR = 6, maxR = g_W - 8;

   for(int i = 0; i < g_nb; i++)
     {
      string o = P + g_bn[i];
      int grp = g_bg[i];
      if(!g_GrpOn[grp] || (g_bn[i] == "C2" && g_LN <= 1) || (g_bn[i] == "C3" && g_LN <= 2) || (g_bn[i] == "C4" && g_LN <= 3))
        { ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_NO_PERIODS); continue; }
      ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);

      if(grp == 1)
        {
         if(xL + g_bw[i] > maxL && xL > 8) { xL = 8; yL += g_BtnH + g_BtnGap; }
         ObjectSetInteger(0, o, OBJPROP_XDISTANCE, xL); ObjectSetInteger(0, o, OBJPROP_YDISTANCE, yL);
         xL += g_bw[i] + g_BtnGap;
        }
      else
        {
         int bw = MathMax(20, (int)MathRound(g_bw[i] * g_UIScale));
         if(xR + bw > maxR && xR > g_SplitX + 8) { xR = g_SplitX + 8; yR += g_BtnH + g_BtnGap; }
         ObjectSetInteger(0, o, OBJPROP_XDISTANCE, xR); ObjectSetInteger(0, o, OBJPROP_YDISTANCE, yR);
         ObjectSetInteger(0, o, OBJPROP_XSIZE, bw); ObjectSetInteger(0, o, OBJPROP_YSIZE, g_BtnH);
         ObjectSetInteger(0, o, OBJPROP_FONTSIZE, g_BtnFont);
         xR += bw + g_BtnGap;
        }
     }
   g_TopYL = yL + g_BtnH + 6;
   g_TopYR = yR + g_BtnH + 6;
  }

void CriarPainel()
  {
   g_nb = 0;
   // Grupo 1 (Esquerda - Controles Boneca Russa)
   AddBtn(1, "TF", 68, "TF: AUTO"); AddBtn(1, "NDN", 28, "TF-"); AddBtn(1, "NUP", 28, "TF+");
   AddBtn(1, "Q1", 20, "1"); AddBtn(1, "Q2", 20, "2"); AddBtn(1, "Q3", 20, "3"); AddBtn(1, "Q5", 20, "5");
   AddBtn(1, "MENOS", 20, "-"); AddBtn(1, "QTD", 26, "5"); AddBtn(1, "MAIS", 20, "+");
   AddBtn(1, "ANT", 20, "<"); AddBtn(1, "ATUAL", 42, "ATUAL"); AddBtn(1, "PROX", 20, ">");
   AddBtn(1, "INV", 96, "MACRO: CHEIO"); AddBtn(1, "PAV", 62, "PAVIO: ON");
   AddBtn(1, "C2", 52, "-"); AddBtn(1, "C3", 52, "-"); AddBtn(1, "C4", 52, "-");
   AddBtn(1, "S10", 52, "S10: ON");
   AddBtn(1, "YM", 22, "Y-"); AddBtn(1, "YR", 46, "Y:1.0x"); AddBtn(1, "YP", 22, "Y+");

   // Grupo 0 (Direita - Gatilhos Semi-HFT & Abas)
   AddBtn(0, "BTN_G2", 36, "MOD"); AddBtn(0, "BTN_G3", 36, "PAR"); AddBtn(0, "BTN_G4", 36, "ORD");
   AddBtn(0, "BTN_HUD", 42, "HUD");
   AddBtn(0, "BTN_AUTO", 66, "AUTO: OFF");
   AddBtn(0, "BTN_ARM", 84, "GRID ARMADO");
   AddBtn(0, "BTN_D5", 50, "DISP 5"); AddBtn(0, "BTN_D10", 54, "DISP 10");
   AddBtn(0, "BTN_S5", 50, "SELL 5"); AddBtn(0, "BTN_DS10", 54, "SELL 10");
   AddBtn(0, "BTN_FECHAR", 78, "FECHAR TUDO");

   // Grupo 2 (Direita - Modulos)
   AddBtn(2, "BTN_UT", 54, "UT: ON"); AddBtn(2, "BTN_HMA", 58, "HMA: ON");
   AddBtn(2, "BTN_ORB", 58, "ORB: ON"); AddBtn(2, "BTN_SR", 52, "S/R: ON");
   AddBtn(2, "BTN_MAS", 66, "AI_MA: ON"); AddBtn(2, "BTN_HA", 54, "HA: OFF");
   AddBtn(2, "BTN_STP", 66, "ALVO INT"); AddBtn(2, "BTN_STS", 66, "STOP INT");

   // Grupo 3 (Direita - Parametros)
   AddBtn(3, "BTN_LM", 22, "L-"); AddBtn(3, "BTN_LV", 62, "LOTE 0.01"); AddBtn(3, "BTN_LP", 22, "L+");
   AddBtn(3, "BTN_AM", 22, "$-"); AddBtn(3, "BTN_AV", 58, "ALVO $5"); AddBtn(3, "BTN_AP", 22, "$+");
   AddBtn(3, "BTN_NM", 22, "N-"); AddBtn(3, "BTN_NV", 52, "GRID 5"); AddBtn(3, "BTN_NP", 22, "N+");
   AddBtn(3, "BTN_GM", 22, "G-"); AddBtn(3, "BTN_GV", 66, "PASSO 200"); AddBtn(3, "BTN_GP", 22, "G+");

   // Grupo 4 (Direita - Ordens, Rajadas & Gestao)
   AddBtn(4, "BTN_BUY", 56, "BUY MKT"); AddBtn(4, "BTN_SELL", 56, "SELL MKT");
   AddBtn(4, "BTN_BLMT", 58, "BUY LMT"); AddBtn(4, "BTN_SLMT", 58, "SELL LMT");
   AddBtn(4, "BTN_BSTP", 58, "BUY STP"); AddBtn(4, "BTN_SSTP", 58, "SELL STP");
   AddBtn(4, "BTN_GBUY", 62, "GRID BUY"); AddBtn(4, "BTN_GSELL", 62, "GRID SELL");
   AddBtn(4, "BTN_GTIPO", 64, "GRID: LMT");
   AddBtn(4, "BTN_RBUY", 58, "RAJ BUY"); AddBtn(4, "BTN_RSELL", 58, "RAJ SELL");
   AddBtn(4, "BTN_CANC", 72, "CANC PEND");
   AddBtn(4, "BTN_FLUC", 68, "FECH LUC"); AddBtn(4, "BTN_FPREJ", 68, "FECH PRJ");
   AddBtn(4, "BTN_BE", 36, "BE"); AddBtn(4, "BTN_TRL", 64, "TRAIL: OFF"); AddBtn(4, "BTN_REV", 62, "REVERTER");
   AtualizarTextosPainel();
  }

void SetBtn(const string nome, const string txt, const color bg) { ObjectSetString(0, P + nome, OBJPROP_TEXT, txt); ObjectSetInteger(0, P + nome, OBJPROP_BGCOLOR, bg); }

void AtualizarTextosPainel()
  {
   color on = C'25,115,60', off = C'70,70,75';
   SetBtn("TF", g_Auto ? "TF: AUTO" : "TF: " + TFName(g_ManualTF), g_Auto ? on : C'0,105,180');
   SetBtn("QTD", IntegerToString(g_QtdCandles), C'35,39,46');
   SetBtn("ATUAL", "ATUAL", g_ShiftInicio == 0 ? on : C'160,90,0');
   SetBtn("INV", g_MacroCheio ? "MACRO: CHEIO" : "MACRO: CONTORNO", g_MacroCheio ? C'130,60,160' : C'50,110,140');
   SetBtn("PAV", g_ShowPavios ? "PAVIO: ON" : "PAVIO: OFF", g_ShowPavios ? on : off);
   if(g_LN > 1) SetBtn("C2", TFName(g_LTF[1]) + (g_ShowL[1] ? ": ON" : ": OFF"), g_ShowL[1] ? on : off);
   if(g_LN > 2) SetBtn("C3", TFName(g_LTF[2]) + (g_ShowL[2] ? ": ON" : ": OFF"), g_ShowL[2] ? C'0,110,170' : off);
   if(g_LN > 3) SetBtn("C4", TFName(g_LTF[3]) + (g_ShowL[3] ? ": ON" : ": OFF"), g_ShowL[3] ? C'180,110,0' : off);
   SetBtn("S10", g_ShowS10 ? "S10: ON" : "S10: OFF", g_ShowS10 ? C'180,120,0' : off);
   SetBtn("YR", StringFormat("Y:%.1fx", g_ZoomY), MathAbs(g_ZoomY - 1.0) < 0.001 ? C'35,39,46' : C'160,90,0');

   SetBtn("BTN_G2", "MOD", g_GrpOn[2] ? C'0,105,180' : off);
   SetBtn("BTN_G3", "PAR", g_GrpOn[3] ? C'0,105,180' : off);
   SetBtn("BTN_G4", "ORD", g_GrpOn[4] ? C'0,105,180' : off);
   SetBtn("BTN_HUD", "HUD", g_ShowHUD ? C'0,105,180' : off);
   SetBtn("BTN_AUTO", g_AutoTrade ? "AUTO: ON" : "AUTO: OFF", g_AutoTrade ? C'200,40,40' : off);
   SetBtn("BTN_ARM", g_GridArmado ? "GRID ARMADO" : "ARMAR GRID", g_GridArmado ? on : C'180,110,0');
   SetBtn("BTN_D5", "DISP 5", g_GridArmado ? C'22,120,60' : off);
   SetBtn("BTN_D10", "DISP 10", g_GridArmado ? C'22,120,60' : off);
   SetBtn("BTN_S5", "SELL 5", g_GridArmado ? C'170,40,40' : off);
   SetBtn("BTN_DS10", "SELL 10", g_GridArmado ? C'170,40,40' : off);
   SetBtn("BTN_FECHAR", "FECHAR TUDO", C'150,40,40');

   SetBtn("BTN_UT", g_UseUT ? "UT: ON" : "UT: OFF", g_UseUT ? on : off);
   SetBtn("BTN_HMA", g_UseHMA ? "HMA: ON" : "HMA: OFF", g_UseHMA ? on : off);
   SetBtn("BTN_ORB", g_UseORB ? "ORB: ON" : "ORB: OFF", g_UseORB ? on : off);
   SetBtn("BTN_SR", g_UseSR ? "S/R: ON" : "S/R: OFF", g_UseSR ? on : off);
   SetBtn("BTN_MAS", g_UseMAStop ? "AI_MA: ON" : "AI_MA: OFF", g_UseMAStop ? on : off);
   SetBtn("BTN_HA", g_ShowHA ? "HA: ON" : "HA: OFF", g_ShowHA ? C'130,60,160' : off);
   SetBtn("BTN_STP", g_SmartTP ? "ALVO INT" : "ALVO FIX", g_SmartTP ? on : off);
   SetBtn("BTN_STS", g_SmartSL ? "STOP INT" : "STOP FIX", g_SmartSL ? on : off);

   SetBtn("BTN_LV", "LOTE " + DoubleToString(g_Lote, 2), C'35,39,46');
   SetBtn("BTN_AV", "ALVO $" + DoubleToString(g_AlvoUSD, 0), C'35,39,46');
   SetBtn("BTN_NV", "GRID " + IntegerToString(g_GridN), C'35,39,46');
   SetBtn("BTN_GV", "PASSO " + IntegerToString(g_GridDist), C'35,39,46');

   SetBtn("BTN_BUY", "BUY MKT", C'22,120,60'); SetBtn("BTN_SELL", "SELL MKT", C'170,40,40');
   SetBtn("BTN_BLMT", "BUY LMT", C'20,90,140'); SetBtn("BTN_SLMT", "SELL LMT", C'140,60,20');
   SetBtn("BTN_BSTP", "BUY STP", C'20,90,140'); SetBtn("BTN_SSTP", "SELL STP", C'140,60,20');
   SetBtn("BTN_GBUY", "GRID BUY", C'22,120,60'); SetBtn("BTN_GSELL", "GRID SELL", C'170,40,40');
   SetBtn("BTN_GTIPO", g_GridStop ? "GRID: STP" : "GRID: LMT", C'60,60,100');
   SetBtn("BTN_RBUY", "RAJ BUY", C'22,120,60'); SetBtn("BTN_RSELL", "RAJ SELL", C'170,40,40');
   SetBtn("BTN_CANC", "CANC PEND", C'120,90,20');
   SetBtn("BTN_FLUC", "FECH LUC", C'22,120,60'); SetBtn("BTN_FPREJ", "FECH PRJ", C'150,40,40');
   SetBtn("BTN_BE", "BE", C'0,105,180'); SetBtn("BTN_TRL", g_TrailOn ? "TRAIL: ON" : "TRAIL: OFF", g_TrailOn ? on : off);
   SetBtn("BTN_REV", "REVERTER", C'130,60,160');
   OrganizarBotoes();
  }

void TratarBotao(const string b)
  {
   if(b == "TF") { g_Auto = !g_Auto; ConstruirCamadas(); }
   else if(b == "NUP" || b == "NDN") { int im = IndiceBase(g_LTF[0]) + (b == "NUP" ? 1 : -1); if(im >= 0 && im < ArraySize(g_Base)) { g_Auto = false; g_ManualTF = g_Base[im]; ConstruirCamadas(); } }
   else if(b == "Q1") g_QtdCandles = 1; else if(b == "Q2") g_QtdCandles = 2; else if(b == "Q3") g_QtdCandles = 3; else if(b == "Q5") g_QtdCandles = 5;
   else if(b == "MENOS") g_QtdCandles = MathMax(1, g_QtdCandles - 1); else if(b == "MAIS") g_QtdCandles = MathMin(12, g_QtdCandles + 1);
   else if(b == "ANT") g_ShiftInicio++; else if(b == "PROX") g_ShiftInicio = MathMax(0, g_ShiftInicio - 1); else if(b == "ATUAL") g_ShiftInicio = 0;
   else if(b == "INV") g_MacroCheio = !g_MacroCheio; else if(b == "PAV") g_ShowPavios = !g_ShowPavios;
   else if(b == "C2") g_ShowL[1] = !g_ShowL[1]; else if(b == "C3") g_ShowL[2] = !g_ShowL[2]; else if(b == "C4") g_ShowL[3] = !g_ShowL[3];
   else if(b == "S10") g_ShowS10 = !g_ShowS10;
   else if(b == "YP") g_ZoomY = MathMin(20.0, g_ZoomY * InpPassoZoomY); else if(b == "YM") g_ZoomY = MathMax(0.4, g_ZoomY / InpPassoZoomY); else if(b == "YR") g_ZoomY = 1.0;

   else if(b == "BTN_G2") g_GrpOn[2] = !g_GrpOn[2];
   else if(b == "BTN_G3") g_GrpOn[3] = !g_GrpOn[3];
   else if(b == "BTN_G4") g_GrpOn[4] = !g_GrpOn[4];
   else if(b == "BTN_HUD") g_ShowHUD = !g_ShowHUD;
   else if(b == "BTN_AUTO") g_AutoTrade = !g_AutoTrade;
   else if(b == "BTN_ARM") g_GridArmado = !g_GridArmado;
   else if(b == "BTN_D5") DisparoManual(true, 5);
   else if(b == "BTN_D10") DisparoManual(true, 10);
   else if(b == "BTN_S5") DisparoManual(false, 5);
   else if(b == "BTN_DS10") DisparoManual(false, 10);
   else if(b == "BTN_FECHAR") FecharTudo();

   else if(b == "BTN_UT") { g_UseUT = !g_UseUT; CalcVotos(); }
   else if(b == "BTN_HMA") { g_UseHMA = !g_UseHMA; CalcVotos(); }
   else if(b == "BTN_ORB") { g_UseORB = !g_UseORB; CalcVotos(); }
   else if(b == "BTN_SR") { g_UseSR = !g_UseSR; CalcVotos(); }
   else if(b == "BTN_MAS") { g_UseMAStop = !g_UseMAStop; CalcVotos(); }
   else if(b == "BTN_HA") { g_ShowHA = !g_ShowHA; CalcSignals(); }
   else if(b == "BTN_STP") g_SmartTP = !g_SmartTP;
   else if(b == "BTN_STS") g_SmartSL = !g_SmartSL;

   else if(b == "BTN_LP") g_Lote = NormLot(g_Lote + SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
   else if(b == "BTN_LM") g_Lote = NormLot(g_Lote - SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
   else if(b == "BTN_AP") g_AlvoUSD = MathMin(500.0, g_AlvoUSD + 1.0);
   else if(b == "BTN_AM") g_AlvoUSD = MathMax(1.0, g_AlvoUSD - 1.0);
   else if(b == "BTN_NP") g_GridN = MathMin(30, g_GridN + 1);
   else if(b == "BTN_NM") g_GridN = MathMax(1, g_GridN - 1);
   else if(b == "BTN_GP") g_GridDist += InpPassoPontos;
   else if(b == "BTN_GM") g_GridDist = MathMax(InpPassoPontos, g_GridDist - InpPassoPontos);

   else if(b == "BTN_BUY") EnviarMercado(true, NormLot(g_Lote), "MANUAL BUY", false);
   else if(b == "BTN_SELL") EnviarMercado(false, NormLot(g_Lote), "MANUAL SELL", false);
   else if(b == "BTN_BLMT") OrdemPendenteManual(true, 0);
   else if(b == "BTN_SLMT") OrdemPendenteManual(false, 0);
   else if(b == "BTN_BSTP") OrdemPendenteManual(true, 1);
   else if(b == "BTN_SSTP") OrdemPendenteManual(false, 1);
   else if(b == "BTN_GBUY") GridPendentes(true);
   else if(b == "BTN_GSELL") GridPendentes(false);
   else if(b == "BTN_GTIPO") g_GridStop = !g_GridStop;
   else if(b == "BTN_RBUY") Rajada(true);
   else if(b == "BTN_RSELL") Rajada(false);
   else if(b == "BTN_CANC") CancelarPendentes();
   else if(b == "BTN_FLUC") FecharPorFiltro(2);
   else if(b == "BTN_FPREJ") FecharPorFiltro(3);
   else if(b == "BTN_BE") BreakEvenTodas();
   else if(b == "BTN_TRL") g_TrailOn = !g_TrailOn;
   else if(b == "BTN_REV") ReverterPosicao();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE) { CriarCanvas(); if(g_Auto) ConstruirCamadas(); AtualizarTextosPainel(); DesenharTudo(); }
   else if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(StringFind(sparam, P) != 0) return;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      TratarBotao(StringSubstr(sparam, StringLen(P)));
      AtualizarTextosPainel(); DesenharTudo(); ChartRedraw();
     }
  }

void CalcAll() { CalcSignals(); CalcSR(); CalcBias(); CalcForca(); CalcVotos(); }

int OnInit()
  {
   if(InpContaPermitida > 0 && AccountInfoInteger(ACCOUNT_LOGIN) != InpContaPermitida) return INIT_FAILED;
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_QtdCandles = MathMax(1, MathMin(12, InpQtdPrincipal));
   g_MacroCheio = InpMacroPreenchido; g_ShowPavios = InpMostrarPavios; g_ShowS10 = InpMostrarS10;
   g_Auto = InpAutoTF; g_ManualTF = InpManualMacro; g_AutoTrade = InpAuto; g_ShowHA = InpMostrarHA;
   g_UseUT = InpUsarUT; g_UseHMA = InpFiltroHMA; g_UseORB = InpMostrarORB; g_UseSR = InpMostrarSR;
   g_UseMAStop = InpMostrarMAStop; g_SmartTP = InpAlvoInteligente; g_SmartSL = InpStopInteligente;
   g_Lote = NormLot(InpLote); g_AlvoUSD = InpAlvoUSD; g_DistPend = InpDistPend; g_GridN = InpGridN; g_GridDist = InpGridDist;

   for(int k = 0; k < 4; k++) g_ShowL[k] = true;
   g_ColUp[0] = InpMacroAlta; g_ColDn[0] = InpMacroBaixa;
   g_ColUp[1] = InpSub1Alta;  g_ColDn[1] = InpSub1Baixa;
   g_ColUp[2] = InpSub2Alta;  g_ColDn[2] = InpSub2Baixa;
   g_ColUp[3] = InpMicroAlta; g_ColDn[3] = InpMicroBaixa;

   // Todos os grupos importantes ja iniciam abertos e visiveis
   g_GrpOn[0] = true; g_GrpOn[1] = true; g_GrpOn[2] = false; g_GrpOn[3] = true; g_GrpOn[4] = true; g_GrpOn[5] = true;

   ConstruirCamadas();
   CriarCanvas();
   CriarPainel();
   CalcAll();
   g_lastBar = iTime(_Symbol, _Period, 0);
   EventSetMillisecondTimer(400);
   DesenharTudo();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ExtCanvas.Destroy();
   ObjectsDeleteAll(0, P);
   ChartRedraw();
  }

void OnTick()
  {
   datetime b0 = iTime(_Symbol, _Period, 0);
   if(b0 != g_lastBar) { g_lastBar = b0; CalcAll(); Automacao(); }
   ProtegerMetaManual();
   if(g_TrailOn) TrailingTodas();
   g_dirty = true;
  }

void OnTimer()
  {
   g_tick++;
   if(g_tick % 3 == 0) { CalcForca(); CalcVotos(); }
   ProtegerMetaManual();
   if(g_dirty) { g_dirty = false; DesenharTudo(); }
  }
//+------------------------------------------------------------------+