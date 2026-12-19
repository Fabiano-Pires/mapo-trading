//+------------------------------------------------------------------+
//|                                           MATRIOSHKA_PRO_V10.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                           MATRIOSHKA_PRO_V10.mq5 |
//|           Boneca Russa Matrioshka PRO - Fabiano Correia Monteiro |
//|   Painel Completo (Manual + Auto) + 2 Paineis Grandes Ajustaveis |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka PRO - Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "10.00"
#property description "Painel Semi-HFT e Automatico Completo com 2 Paineis Grandes (Votacao + Forca/Timer), Contorno, Cores e Ajuste de Fonte (F-/F+)."

#include <Canvas\Canvas.mqh>
#include <Trade\Trade.mqh>

#define NBTN_MAX 150
#define NVOTOS   16

enum ENUM_BG_MODE { BG_CHART = 0, BG_CUSTOM = 1, BG_TRANSP = 2 };

//--- INPUTS ---------------------------------------------------------
input group "=== IDENTIDADE & CONTA ==="
input ulong    InpMagic            = 20260101;
input long     InpContaPermitida   = 0;

input group "=== GESTAO EM DOLARES (SEMI-HFT) ==="
input double   InpLote             = 0.01;
input double   InpMetaDisparoUSD   = 3.00;
input bool     InpDeixarLucroCorrer= true;
input double   InpTravaLucroUSD    = 1.00;
input double   InpAlvoUSD          = 5.0;
input double   InpStopUSD          = 5.0;
input double   InpStopMinUSD       = 2.0;
input double   InpStopMaxUSD       = 8.0;
input double   InpMinRR            = 0.6;
input bool     InpStopInteligente  = true;
input bool     InpAlvoInteligente  = true;

input group "=== ORDENS, GRID & RAJADAS ==="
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

input group "=== CENTRAL DE VOTACAO & INDICADORES ==="
input int      InpMinVotosCompra   = 4;
input int      InpMinVotosVenda    = 4;
input int      InpMaxVotosContra   = 1;
input bool     InpGatilhoConsenso  = false;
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
input int      InpSRLookback       = 400;
input int      InpSRPivot          = 3;
input int      InpSRAtr            = 14;
input double   InpSRWidthATR       = 0.18;
input double   InpSRMergeATR       = 0.35;
input int      InpSRReactionBars   = 8;
input int      InpSRMaxZones       = 3;
input int      InpSRMinTouches     = 2;
input double   InpInerciaATR       = 0.30;
input int      InpMediaVol         = 25;
input double   InpVolMin           = 0.8;
input double   InpForcaMin         = 55.0;
input int      InpBiasMin          = 1;

input group "=== VISUAL & TAMANHO DAS FONTES ==="
input int      InpFontePaineis     = 11;          // Fonte inicial dos 2 Paineis Grandes (Votacao e Forca)
input color    InpCorFundoPainel   = C'14,18,26';
input color    InpCorBordaPainel   = C'70,85,110';

//--- ESTADO ---------------------------------------------------------
CCanvas  Cv;
CTrade   trade;
string   P = "BR10_" + IntegerToString(ChartID()) + "_";
bool     g_CvOk = false;

int      g_W = 0, g_H = 0;
double   g_UIScale = 1.0, g_HScale = 1.0;
int      g_FontPainel = 11;
int      g_BgIdx = 0; // 0=Escuro Azul, 1=Preto Puro, 2=Transparente
bool     g_Contorno = true, g_ShowHUD = true, g_ShowHA = false, g_ShowGraf = true;

string   g_bn[NBTN_MAX];
int      g_bw[NBTN_MAX], g_bg[NBTN_MAX], g_nb = 0;
bool     g_GrpOn[5]; // 0=Topo, 1=Visual/Cores, 2=Modulos, 3=Parametros, 4=Ordens

bool     g_AutoTrade = false, g_GridArmado = true, g_MetaAtingida = false;
double   g_PicoLucroUSD = 0.0;
bool     g_UseUT = true, g_UseHMA = true, g_UseORB = true, g_UseSR = true, g_UseMAStop = true;
bool     g_SmartTP = true, g_SmartSL = true, g_TrailOn = false, g_GridStop = false;

double   g_Lote = 0.01, g_AlvoUSD = 5.0;
int      g_DistPend = 300, g_GridN = 5, g_GridDist = 200;

double   g_trail = 0, g_hma = 0, g_orbH = 0, g_orbL = 0, g_aimaStop = 0, g_atrNow = 0;
int      g_utPos = 0, g_aimaDir = 0, g_bias = 0;
bool     g_hmaUp = false, g_sigBuy = false, g_sigSell = false;
datetime g_lastBar = 0, g_lastTradeBar = 0;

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

double ClampVal(double v, double mn, double mx) { return MathMax(mn, MathMin(mx, v)); }

string TFName(const ENUM_TIMEFRAMES tf) { string s = EnumToString(tf); StringReplace(s, "PERIOD_", ""); return s; }

string TempoRestante()
  {
   datetime t0 = iTime(_Symbol, _Period, 0);
   int rest = (int)((t0 + PeriodSeconds(_Period)) - TimeCurrent());
   if(rest < 0) rest = 0;
   int h = rest / 3600, m = (rest % 3600) / 60, s = rest % 60;
   if(h > 0) return StringFormat("%02d:%02d:%02d", h, m, s);
   return StringFormat("%02d:%02d", m, s);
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
   int n = CopyRates(_Symbol, _Period, 0, 300, r);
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

   int c = n - 2;
   g_utPos = pos[c]; g_trail = trail[c]; g_atrNow = atr14[c]; g_hma = hma[c];
   g_hmaUp = (c > hmaStart && hma[c] > hma[c - 1]);
   g_aimaDir = (r[c].close > rma[c]) ? 1 : -1;
   g_aimaStop = (g_aimaDir > 0) ? rma[c] - InpMaGapAtr * atr14[c] : rma[c] + InpMaGapAtr * atr14[c];
   g_sigBuy  = (src[c - 1] < trail[c - 1] && src[c] > trail[c]);
   g_sigSell = (trail[c - 1] < src[c - 1] && trail[c] > src[c]);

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
   else if(fc >= 75.0) { cl = (vr > 1.5) ? "AGRESSAO COMPRADOR" : "CONTROLE COMPRADOR"; cc = C'0,220,135'; }
   else if(fv >= 75.0) { cl = (vr > 1.5) ? "AGRESSAO VENDEDOR" : "CONTROLE VENDEDOR"; cc = C'245,60,75'; }
   else { cl = "MERCADO EQUILIBRADO"; cc = clrSilver; }
  }

void CalcForca() { ForcaDe(0, g_fC, g_fV, g_vol, g_cls, g_clsCor); string c2; color cc2; ForcaDe(1, g_cfC, g_cfV, g_cvol, c2, cc2); }

void CalcBias()
  {
   ENUM_TIMEFRAMES tfs[3] = {PERIOD_M5, PERIOD_M15, PERIOD_H1};
   g_bias = 0;
   for(int k = 0; k < 3; k++) { MqlRates x[]; if(CopyRates(_Symbol, tfs[k], 0, 1, x) == 1) g_bias += (x[0].close > x[0].open) ? 1 : ((x[0].close < x[0].open) ? -1 : 0); }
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
   tpD = MathMax(tpD, stopLvl + _Point); slD = MathMax(slD, stopLvl + _Point);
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
   double meta = MathMax(0.01, InpMetaDisparoUSD), recuo = MathMax(0.01, InpTravaLucroUSD), lucro = LucroEA();
   if(lucro > g_PicoLucroUSD) g_PicoLucroUSD = lucro;
   if(!g_MetaAtingida && lucro >= meta) { g_MetaAtingida = true; CancelarPendentes(); }
   if(!g_MetaAtingida) return;
   double piso = InpDeixarLucroCorrer ? MathMax(meta, g_PicoLucroUSD - recuo) : meta;
   if(lucro < piso) { FecharTudo(); CancelarPendentes(); g_MetaAtingida = false; g_PicoLucroUSD = 0.0; }
  }

void DisparoManual(const bool buy, const int quantidade)
  {
   if(!g_GridArmado) { Alert("Clique em ARMAR GRID antes de disparar!"); return; }
   int n = MathMax(1, MathMin(20, quantidade));
   double lot = NormLot(g_Lote);
   for(int k = 1; k <= n; k++) EnviarMercado(buy, lot, "HFT DISPARO " + IntegerToString(k), false);
  }

void AddVoto(const string nome, const int v, const int peso)
  {
   if(peso <= 0 || g_vN >= NVOTOS) return;
   g_vNome[g_vN] = nome; g_vVal[g_vN] = v; g_vN++;
   if(v > 0) g_vBuy += peso;
   if(v < 0) g_vSell += peso;
  }

void CalcVotos()
  {
   g_vN = 0; g_vBuy = 0; g_vSell = 0;
   double px = SymbolInfoDouble(_Symbol, SYMBOL_BID), atr = (g_atrNow > 0) ? g_atrNow : _Point * 10;
   if(g_UseUT)     AddVoto("UT Bot",  (g_utPos > 0) ? 1 : ((g_utPos < 0) ? -1 : 0), 1);
   if(g_UseHMA)    AddVoto("Hull MA", g_hmaUp ? 1 : -1, 1);
   if(g_UseMAStop) AddVoto("AI_MA",   g_aimaDir, 1);
   AddVoto("Forca",   (g_cfC >= InpForcaMin) ? 1 : ((g_cfV >= InpForcaMin) ? -1 : 0), 1);
   AddVoto("Camadas", (g_bias >= MathMax(1, InpBiasMin)) ? 1 : ((g_bias <= -MathMax(1, InpBiasMin)) ? -1 : 0), 1);
   if(g_UseSR)
     {
      int sr = 0;
      for(int z = 0; z < g_srN; z++) if(MathAbs(px - g_srC[z]) <= g_srHW[z] + 0.5 * atr) sr += g_srSup[z] ? 1 : -1;
      AddVoto("Suporte/Resist.", (sr > 0) ? 1 : ((sr < 0) ? -1 : 0), 1);
     }
   if(g_UseORB && g_orbH > 0) AddVoto("ORB", (px > g_orbH) ? 1 : ((px < g_orbL) ? -1 : 0), 1);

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
//| DESENHO DOS 2 PAINEIS GRANDES (IGUAL AO PRINT DE REFERENCIA)     |
//+------------------------------------------------------------------+
int g_PainelTopY = 120;

void Desenhar()
  {
   g_W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   g_H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(g_W <= 50 || g_H <= 50) return;

   string cnm = P + "Canvas";
   if(!g_CvOk)
     {
      if(!Cv.CreateBitmapLabel(cnm, 0, 0, g_W, g_H, COLOR_FORMAT_ARGB_NORMALIZE)) return;
      g_CvOk = true;
      ObjectSetInteger(0, cnm, OBJPROP_ZORDER, 0);
      ObjectSetInteger(0, cnm, OBJPROP_SELECTABLE, false);
     }
   else Cv.Resize(g_W, g_H);

   Cv.Erase(0);
   if(!g_ShowHUD) { Cv.Update(); return; }

   uchar bgAlpha = (g_BgIdx == 0) ? 235 : ((g_BgIdx == 1) ? 255 : 150);
   color bgCol   = (g_BgIdx == 1) ? clrBlack : InpCorFundoPainel;
   int   fSz     = g_FontPainel;
   int   rowH    = fSz + 7;

   //--- PAINEL ESQUERDO: CENTRAL DE VOTACAO (C x V) -------------------
   int boxW = MathMax(220, MathMin(340, (g_W - 30) / 2));
   int boxH = (g_vN + 3) * rowH + 12;
   int x1L  = 10, y1L = g_PainelTopY + 8;

   Cv.FillRectangle(x1L, y1L, x1L + boxW, y1L + boxH, ColorToARGB(bgCol, bgAlpha));
   if(g_Contorno) Cv.Rectangle(x1L, y1L, x1L + boxW, y1L + boxH, ColorToARGB(InpCorBordaPainel, 255));

   Cv.FontSet("Segoe UI", fSz, FW_BOLD);
   Cv.TextOut(x1L + 10, y1L + 6, StringFormat("VOTACAO  C %d x V %d  (min %d)", g_vBuy, g_vSell, InpMinVotosCompra), ColorToARGB(clrDeepSkyBlue, 255));

   int cy = y1L + 6 + rowH;
   for(int i = 0; i < g_vN; i++)
     {
      Cv.FontSet("Segoe UI", fSz - 1, FW_NORMAL);
      Cv.TextOut(x1L + 10, cy, g_vNome[i], ColorToARGB(clrWhiteSmoke, 240));
      string st = (g_vVal[i] > 0) ? "COMPRA" : ((g_vVal[i] < 0) ? "VENDA" : "--");
      color  sc = (g_vVal[i] > 0) ? clrLime : ((g_vVal[i] < 0) ? clrTomato : clrGray);
      Cv.FontSet("Segoe UI", fSz - 1, FW_BOLD);
      Cv.TextOut(x1L + boxW - 85, cy, st, ColorToARGB(sc, 255));
      cy += rowH;
     }
   color decCol = (g_vDecisao == "COMPRA") ? clrLime : ((g_vDecisao == "VENDA") ? clrRed : clrGold);
   Cv.FontSet("Segoe UI", fSz, FW_BOLD);
   Cv.TextOut(x1L + 10, cy + 2, "DECISAO: " + g_vDecisao, ColorToARGB(decCol, 255));

   //--- PAINEL DIREITO: TIMER + FORCA COMPRA/VENDA + LUCRO & ALVO -----
   int boxWR = MathMax(250, MathMin(380, (g_W - 30) / 2));
   int boxHR = rowH * 5 + 26;
   int x1R   = g_W - boxWR - 10, y1R = g_PainelTopY + 8;

   Cv.FillRectangle(x1R, y1R, x1R + boxWR, y1R + boxHR, ColorToARGB(bgCol, bgAlpha));
   if(g_Contorno) Cv.Rectangle(x1R, y1R, x1R + boxWR, y1R + boxHR, ColorToARGB(InpCorBordaPainel, 255));

   Cv.FontSet("Segoe UI", fSz + 1, FW_BOLD);
   Cv.TextOut(x1R + 10, y1R + 6, StringFormat("%s  [%s]", TempoRestante(), TFName(_Period)), ColorToARGB(clrWhite, 255));
   Cv.TextOut(x1R + 10, y1R + 6 + rowH, g_cls, ColorToARGB(g_clsCor, 255));

   // Barra Verde/Vermelha de Forca
   int barY = y1R + 8 + rowH * 2;
   int barW = boxWR - 20;
   int wC   = (int)MathRound(barW * (g_fC / 100.0));
   Cv.FillRectangle(x1R + 10, barY, x1R + 10 + wC, barY + 12, ColorToARGB(C'0,200,115', 255));
   Cv.FillRectangle(x1R + 10 + wC, barY, x1R + 10 + barW, barY + 12, ColorToARGB(C'225,50,65', 255));

   Cv.FontSet("Segoe UI", fSz - 1, FW_BOLD);
   Cv.TextOut(x1R + 10, barY + 16, StringFormat("COMPRA %.0f%% | VENDA %.0f%% | Vol %.1fx", g_fC, g_fV, g_vol), ColorToARGB(clrWhite, 255));
   Cv.TextOut(x1R + 10, barY + 16 + rowH, StringFormat("UT: %s | HMA: %s | Vies: %+d",
              (g_utPos > 0 ? "ALTA" : "BAIXA"), (g_hmaUp ? "SOBE" : "DESCE"), g_bias), ColorToARGB(clrSilver, 240));

   double pl = LucroEA();
   Cv.TextOut(x1R + 10, barY + 16 + rowH * 2,
              StringFormat("SINAL: %s | %s | Alvo $%.0f | Lucro %+.2f",
                           g_vDecisao, (g_AutoTrade ? "AUTO ON" : "AUTO OFF"), g_AlvoUSD, pl),
              ColorToARGB(pl >= 0 ? clrLime : clrTomato, 255));

   Cv.Update();
  }

//+------------------------------------------------------------------+
//| TODOS OS BOTOES DO SEU PAINEL COMPLETO                           |
//+------------------------------------------------------------------+
void AddBtn(const int grp, const string nome, const int w, const string texto)
  {
   if(g_nb >= NBTN_MAX) return;
   string obj = P + nome;
   ObjectCreate(0, obj, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w); ObjectSetInteger(0, obj, OBJPROP_YSIZE, 21);
   ObjectSetString(0, obj, OBJPROP_TEXT, texto); ObjectSetString(0, obj, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, 8); ObjectSetInteger(0, obj, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, C'35,39,46'); ObjectSetInteger(0, obj, OBJPROP_BORDER_COLOR, C'70,75,85');
   ObjectSetInteger(0, obj, OBJPROP_ZORDER, 100);
   g_bn[g_nb] = nome; g_bw[g_nb] = w; g_bg[g_nb] = grp; g_nb++;
  }

void OrganizarBotoes()
  {
   g_W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int x = 8, y = 6, maxX = MathMax(300, g_W - 8);
   int bh = MathMax(18, (int)MathRound(21 * g_HScale));
   int fs = MathMax(7, (int)MathRound(8 * g_UIScale));

   for(int i = 0; i < g_nb; i++)
     {
      string o = P + g_bn[i];
      if(!g_GrpOn[g_bg[i]]) { ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_NO_PERIODS); continue; }
      ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);
      int bw = MathMax(22, (int)MathRound(g_bw[i] * g_UIScale));
      if(x + bw > maxX && x > 8) { x = 8; y += bh + 2; }
      ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, o, OBJPROP_XSIZE, bw);
      ObjectSetInteger(0, o, OBJPROP_YSIZE, bh);
      ObjectSetInteger(0, o, OBJPROP_FONTSIZE, fs);
      x += bw + 2;
     }
   g_PainelTopY = y + bh + 4;
  }

void CriarPainel()
  {
   g_nb = 0;
   // Grupo 0: Abas + Auto + Grid Armado + Disparo + Escala + Fechar Tudo
   AddBtn(0, "BTN_G1", 36, "VIS"); AddBtn(0, "BTN_G2", 38, "MOD"); AddBtn(0, "BTN_G3", 36, "PAR"); AddBtn(0, "BTN_G4", 36, "ORD");
   AddBtn(0, "BTN_AUTO", 66, "AUTO: OFF");
   AddBtn(0, "BTN_ARM", 84, "GRID ARMADO");
   AddBtn(0, "BTN_D5", 50, "DISP 5"); AddBtn(0, "BTN_D10", 54, "DISP 10");
   AddBtn(0, "BTN_S5", 50, "SELL 5"); AddBtn(0, "BTN_DS10", 54, "SELL 10");
   AddBtn(0, "BTN_TM", 36, "TAM-"); AddBtn(0, "BTN_TP", 36, "TAM+");
   AddBtn(0, "BTN_ALM", 34, "ALT-"); AddBtn(0, "BTN_ALP", 34, "ALT+");
   AddBtn(0, "BTN_FECHAR", 78, "FECHAR TUDO");

   // Grupo 1: Contorno, Fundo, Cores e Fonte dos Paineis (F-/F+)
   AddBtn(1, "BTN_CONT", 88, "CONTORNO: ON");
   AddBtn(1, "BTN_BG", 88, "FUNDO: AZUL");
   AddBtn(1, "BTN_FM", 26, "F-"); AddBtn(1, "BTN_FV", 52, "FONTE 11"); AddBtn(1, "BTN_FP", 26, "F+");
   AddBtn(1, "BTN_HUD", 60, "HUD: ON");

   // Grupo 2: Modulos
   AddBtn(2, "BTN_UT", 54, "UT: ON"); AddBtn(2, "BTN_HMA", 58, "HMA: ON");
   AddBtn(2, "BTN_ORB", 58, "ORB: ON"); AddBtn(2, "BTN_SR", 52, "S/R: ON");
   AddBtn(2, "BTN_MAS", 68, "STOP MA: ON"); AddBtn(2, "BTN_HA", 54, "HA: OFF");
   AddBtn(2, "BTN_STP", 68, "ALVO INT"); AddBtn(2, "BTN_STS", 68, "STOP INT");

   // Grupo 3: Parametros
   AddBtn(3, "BTN_LM", 22, "L-"); AddBtn(3, "BTN_LV", 62, "LOTE 0.01"); AddBtn(3, "BTN_LP", 22, "L+");
   AddBtn(3, "BTN_AM", 22, "$-"); AddBtn(3, "BTN_AV", 58, "ALVO $5"); AddBtn(3, "BTN_AP", 22, "$+");
   AddBtn(3, "BTN_DM", 22, "D-"); AddBtn(3, "BTN_DV", 60, "DIST 300"); AddBtn(3, "BTN_DP", 22, "D+");
   AddBtn(3, "BTN_NM", 22, "N-"); AddBtn(3, "BTN_NV", 52, "GRID 5"); AddBtn(3, "BTN_NP", 22, "N+");
   AddBtn(3, "BTN_GM", 22, "G-"); AddBtn(3, "BTN_GV", 66, "PASSO 200"); AddBtn(3, "BTN_GP", 22, "G+");

   // Grupo 4: Ordens & Gestao Completa
   AddBtn(4, "BTN_BUY", 56, "BUY MKT"); AddBtn(4, "BTN_SELL", 56, "SELL MKT");
   AddBtn(4, "BTN_BLMT", 58, "BUY LMT"); AddBtn(4, "BTN_SLMT", 58, "SELL LMT");
   AddBtn(4, "BTN_BSTP", 58, "BUY STP"); AddBtn(4, "BTN_SSTP", 58, "SELL STP");
   AddBtn(4, "BTN_BSTL", 58, "BUY STL"); AddBtn(4, "BTN_SSTL", 58, "SELL STL");
   AddBtn(4, "BTN_GBUY", 62, "GRID BUY"); AddBtn(4, "BTN_GSELL", 62, "GRID SELL");
   AddBtn(4, "BTN_GTIPO", 64, "GRID: LMT");
   AddBtn(4, "BTN_RBUY", 58, "RAJ BUY"); AddBtn(4, "BTN_RSELL", 58, "RAJ SELL");
   AddBtn(4, "BTN_CANC", 78, "CANCELAR PEND");
   AddBtn(4, "BTN_FBUY", 72, "FECHAR BUY"); AddBtn(4, "BTN_FSELL", 74, "FECHAR SELL");
   AddBtn(4, "BTN_FLUC", 76, "FECHAR LUCRO"); AddBtn(4, "BTN_FPREJ", 74, "FECHAR PREJ.");
   AddBtn(4, "BTN_BE", 36, "BE"); AddBtn(4, "BTN_TRL", 64, "TRAIL: OFF"); AddBtn(4, "BTN_REV", 62, "REVERTER");
   AtualizarTextos();
  }

void SetBtn(const string nome, const string txt, const color bg) { ObjectSetString(0, P + nome, OBJPROP_TEXT, txt); ObjectSetInteger(0, P + nome, OBJPROP_BGCOLOR, bg); }

void AtualizarTextos()
  {
   color on = C'25,115,60', off = C'70,70,75';
   SetBtn("BTN_G1", "VIS", g_GrpOn[1] ? C'0,105,180' : off);
   SetBtn("BTN_G2", "MOD", g_GrpOn[2] ? C'0,105,180' : off);
   SetBtn("BTN_G3", "PAR", g_GrpOn[3] ? C'0,105,180' : off);
   SetBtn("BTN_G4", "ORD", g_GrpOn[4] ? C'0,105,180' : off);
   SetBtn("BTN_AUTO", g_AutoTrade ? "AUTO: ON" : "AUTO: OFF", g_AutoTrade ? C'200,40,40' : off);
   SetBtn("BTN_ARM", g_GridArmado ? "GRID ARMADO" : "ARMAR GRID", g_GridArmado ? on : C'180,110,0');
   SetBtn("BTN_D5", "DISP 5", g_GridArmado ? C'22,120,60' : off);
   SetBtn("BTN_D10", "DISP 10", g_GridArmado ? C'22,120,60' : off);
   SetBtn("BTN_S5", "SELL 5", g_GridArmado ? C'170,40,40' : off);
   SetBtn("BTN_DS10", "SELL 10", g_GridArmado ? C'170,40,40' : off);
   SetBtn("BTN_FECHAR", "FECHAR TUDO", C'150,40,40');

   SetBtn("BTN_CONT", g_Contorno ? "CONTORNO: ON" : "CONTORNO: OFF", g_Contorno ? on : off);
   SetBtn("BTN_BG", (g_BgIdx == 0) ? "FUNDO: AZUL" : (g_BgIdx == 1 ? "FUNDO: PRETO" : "FUNDO: TRANSP"), C'60,60,100');
   SetBtn("BTN_FV", "FONTE " + IntegerToString(g_FontPainel), C'35,39,46');
   SetBtn("BTN_HUD", g_ShowHUD ? "HUD: ON" : "HUD: OFF", g_ShowHUD ? on : off);

   SetBtn("BTN_UT", g_UseUT ? "UT: ON" : "UT: OFF", g_UseUT ? on : off);
   SetBtn("BTN_HMA", g_UseHMA ? "HMA: ON" : "HMA: OFF", g_UseHMA ? on : off);
   SetBtn("BTN_ORB", g_UseORB ? "ORB: ON" : "ORB: OFF", g_UseORB ? on : off);
   SetBtn("BTN_SR", g_UseSR ? "S/R: ON" : "S/R: OFF", g_UseSR ? on : off);
   SetBtn("BTN_MAS", g_UseMAStop ? "STOP MA: ON" : "STOP MA: OFF", g_UseMAStop ? on : off);
   SetBtn("BTN_HA", g_ShowHA ? "HA: ON" : "HA: OFF", g_ShowHA ? C'130,60,160' : off);
   SetBtn("BTN_STP", g_SmartTP ? "ALVO INT" : "ALVO FIX", g_SmartTP ? on : off);
   SetBtn("BTN_STS", g_SmartSL ? "STOP INT" : "STOP FIX", g_SmartSL ? on : off);

   SetBtn("BTN_LV", "LOTE " + DoubleToString(g_Lote, 2), C'35,39,46');
   SetBtn("BTN_AV", "ALVO $" + DoubleToString(g_AlvoUSD, 0), C'35,39,46');
   SetBtn("BTN_DV", "DIST " + IntegerToString(g_DistPend), C'35,39,46');
   SetBtn("BTN_NV", "GRID " + IntegerToString(g_GridN), C'35,39,46');
   SetBtn("BTN_GV", "PASSO " + IntegerToString(g_GridDist), C'35,39,46');

   SetBtn("BTN_BUY", "BUY MKT", C'22,120,60'); SetBtn("BTN_SELL", "SELL MKT", C'170,40,40');
   SetBtn("BTN_BLMT", "BUY LMT", C'20,90,140'); SetBtn("BTN_SLMT", "SELL LMT", C'140,60,20');
   SetBtn("BTN_BSTP", "BUY STP", C'20,90,140'); SetBtn("BTN_SSTP", "SELL STP", C'140,60,20');
   SetBtn("BTN_BSTL", "BUY STL", C'20,90,140'); SetBtn("BTN_SSTL", "SELL STL", C'140,60,20');
   SetBtn("BTN_GBUY", "GRID BUY", C'22,120,60'); SetBtn("BTN_GSELL", "GRID SELL", C'170,40,40');
   SetBtn("BTN_GTIPO", g_GridStop ? "GRID: STP" : "GRID: LMT", C'60,60,100');
   SetBtn("BTN_RBUY", "RAJ BUY", C'22,120,60'); SetBtn("BTN_RSELL", "RAJ SELL", C'170,40,40');
   SetBtn("BTN_CANC", "CANCELAR PEND", C'120,90,20');
   SetBtn("BTN_FBUY", "FECHAR BUY", C'150,40,40'); SetBtn("BTN_FSELL", "FECHAR SELL", C'150,40,40');
   SetBtn("BTN_FLUC", "FECHAR LUCRO", C'22,120,60'); SetBtn("BTN_FPREJ", "FECHAR PREJ.", C'150,40,40');
   SetBtn("BTN_BE", "BE", C'0,105,180'); SetBtn("BTN_TRL", g_TrailOn ? "TRAIL: ON" : "TRAIL: OFF", g_TrailOn ? on : off);
   SetBtn("BTN_REV", "REVERTER", C'130,60,160');
   OrganizarBotoes();
  }

void TratarBotao(const string b)
  {
   if(b == "BTN_G1") g_GrpOn[1] = !g_GrpOn[1];
   else if(b == "BTN_G2") g_GrpOn[2] = !g_GrpOn[2];
   else if(b == "BTN_G3") g_GrpOn[3] = !g_GrpOn[3];
   else if(b == "BTN_G4") g_GrpOn[4] = !g_GrpOn[4];
   else if(b == "BTN_AUTO") g_AutoTrade = !g_AutoTrade;
   else if(b == "BTN_ARM") g_GridArmado = !g_GridArmado;
   else if(b == "BTN_D5") DisparoManual(true, 5);
   else if(b == "BTN_D10") DisparoManual(true, 10);
   else if(b == "BTN_S5") DisparoManual(false, 5);
   else if(b == "BTN_DS10") DisparoManual(false, 10);
   else if(b == "BTN_TP") g_UIScale = MathMin(1.30, g_UIScale + 0.05);
   else if(b == "BTN_TM") g_UIScale = MathMax(0.75, g_UIScale - 0.05);
   else if(b == "BTN_ALP") g_HScale = MathMin(1.40, g_HScale + 0.10);
   else if(b == "BTN_ALM") g_HScale = MathMax(0.80, g_HScale - 0.10);
   else if(b == "BTN_FECHAR") FecharTudo();

   else if(b == "BTN_CONT") g_Contorno = !g_Contorno;
   else if(b == "BTN_BG") g_BgIdx = (g_BgIdx + 1) % 3;
   else if(b == "BTN_FP") g_FontPainel = MathMin(20, g_FontPainel + 1);
   else if(b == "BTN_FM") g_FontPainel = MathMax(8, g_FontPainel - 1);
   else if(b == "BTN_HUD") g_ShowHUD = !g_ShowHUD;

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
   else if(b == "BTN_DP") g_DistPend += InpPassoPontos;
   else if(b == "BTN_DM") g_DistPend = MathMax(InpPassoPontos, g_DistPend - InpPassoPontos);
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
   else if(b == "BTN_BSTL") OrdemPendenteManual(true, 2);
   else if(b == "BTN_SSTL") OrdemPendenteManual(false, 2);
   else if(b == "BTN_GBUY") GridPendentes(true);
   else if(b == "BTN_GSELL") GridPendentes(false);
   else if(b == "BTN_GTIPO") g_GridStop = !g_GridStop;
   else if(b == "BTN_RBUY") Rajada(true);
   else if(b == "BTN_RSELL") Rajada(false);
   else if(b == "BTN_CANC") CancelarPendentes();
   else if(b == "BTN_FBUY") FecharPorFiltro(0);
   else if(b == "BTN_FSELL") FecharPorFiltro(1);
   else if(b == "BTN_FLUC") FecharPorFiltro(2);
   else if(b == "BTN_FPREJ") FecharPorFiltro(3);
   else if(b == "BTN_BE") BreakEvenTodas();
   else if(b == "BTN_TRL") g_TrailOn = !g_TrailOn;
   else if(b == "BTN_REV") ReverterPosicao();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE) { AtualizarTextos(); Desenhar(); }
   else if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(StringFind(sparam, P) != 0) return;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      TratarBotao(StringSubstr(sparam, StringLen(P)));
      AtualizarTextos(); Desenhar(); ChartRedraw();
     }
  }

void CalcAll() { CalcSignals(); CalcSR(); CalcBias(); CalcForca(); CalcVotos(); }

int OnInit()
  {
   if(InpContaPermitida > 0 && AccountInfoInteger(ACCOUNT_LOGIN) != InpContaPermitida) return INIT_FAILED;
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_FontPainel = InpFontePaineis;
   g_AutoTrade  = InpAuto; g_ShowHA = false;
   g_UseUT = InpUsarUT; g_UseHMA = InpFiltroHMA; g_UseORB = InpMostrarORB; g_UseSR = InpMostrarSR;
   g_UseMAStop = InpMostrarMAStop; g_SmartTP = InpAlvoInteligente; g_SmartSL = InpStopInteligente;
   g_Lote = NormLot(InpLote); g_AlvoUSD = InpAlvoUSD; g_DistPend = InpDistPend; g_GridN = InpGridN; g_GridDist = InpGridDist;

   // Todos os grupos visiveis por padrao
   g_GrpOn[0] = true; g_GrpOn[1] = true; g_GrpOn[2] = true; g_GrpOn[3] = true; g_GrpOn[4] = true;

   CriarPainel();
   CalcAll();
   g_lastBar = iTime(_Symbol, _Period, 0);
   EventSetMillisecondTimer(400);
   Desenhar();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   Cv.Destroy();
   ObjectsDeleteAll(0, P);
   ChartRedraw();
  }

void OnTick()
  {
   datetime b0 = iTime(_Symbol, _Period, 0);
   if(b0 != g_lastBar) { g_lastBar = b0; CalcAll(); Automacao(); }
   ProtegerMetaManual();
   if(g_TrailOn) TrailingTodas();
  }

void OnTimer()
  {
   CalcForca(); CalcVotos();
   ProtegerMetaManual();
   Desenhar();
  }
//+------------------------------------------------------------------+