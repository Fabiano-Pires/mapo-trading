//+------------------------------------------------------------------+
//|                                  MATRIOSHKA_BONECA_RUSSA_V14.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                  BONECA_RUSSA_UNICA_COMPLETA.mq5 |
//|           Boneca Russa Matrioshka PRO - Fabiano Correia Monteiro |
//|   ESTRUTURA UNICA COMPLETA: 3 Janelas + Botoes Clicaveis + Auto  |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka PRO - Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "13.00"
#property description "Estrutura Unica Completa: Botoes clicaveis em primeiro plano, Robo Automatizado por consenso/sinal, 3 Janelas (Fractal + M1/Paineis + 10s/3MAs)."

#include <Canvas\Canvas.mqh>
#include <Trade\Trade.mqh>

#define NBTN_MAX 160
#define NVOTOS   16

enum ENUM_MA_TIPO { MA_SMA = 0, MA_EMA = 1, MA_RMA = 2, MA_WMA = 3 };

//--- INPUTS ---------------------------------------------------------
input group "=== IDENTIDADE & CONTA ==="
input ulong        InpMagic            = 20260101;
input long         InpContaPermitida   = 0;

input group "=== DIVISAO DAS 3 JANELAS NA TELA ==="
input double       InpLarguraEsqPct    = 44.0;        // % da tela para Janela Esquerda (Fractal)
input double       InpAlturaDirSupPct  = 58.0;        // % da altura direita para Robo/M1 (resto = 10s)

input group "=== AUTOMACAO & GESTAO EM DOLARES ==="
input bool         InpAuto             = true;        // Iniciar com Robo Automatizado LIGADO
input int          InpMaxPos           = 2;           // Maximo de posicoes simultaneas no Auto
input double       InpLote             = 0.01;        // Lote inicial
input double       InpMetaDisparoUSD   = 3.00;        // Lucro ($) que arma a trava de protecao
input bool         InpDeixarLucroCorrer= true;        // Deixar lucro correr apos bater a meta
input double       InpTravaLucroUSD    = 1.00;        // Recuo maximo ($) permitido apos bater meta
input double       InpAlvoUSD          = 5.0;         // Take Profit ($) por ordem
input double       InpStopUSD          = 5.0;         // Stop Loss ($) por ordem
input double       InpStopMinUSD       = 2.0;         // Stop minimo inteligente ($)
input double       InpStopMaxUSD       = 8.0;         // Stop maximo inteligente ($)
input bool         InpStopInteligente  = true;        // Ajustar SL pela estrutura/ATR
input bool         InpAlvoInteligente  = true;        // Ajustar TP pela volatilidade

input group "=== ORDENS, GRID & RAJADAS ==="
input int          InpDistPend         = 300;
input int          InpOffsetStopLimit  = 100;
input int          InpGridN            = 5;
input int          InpGridDist         = 200;
input int          InpPassoPontos      = 50;
input int          InpSlippage         = 30;
input int          InpTrailInicio      = 50;
input int          InpTrailDist        = 150;

input group "=== GATE OPERACIONAL: SINCRONIA, MARGEM & SEMI-HFT ==="
input bool         InpExigirSincronia = true;         // Bloquear ordens se terminal/conta nao estiverem sincronizados
input double       InpMargemReservaPct= 20.0;         // Reserva minima (% do margin free) que deve sobrar apos a ordem
input double       InpMargemMinimaUSD = 0.0;          // Reserva minima em moeda da conta (0 = usar apenas o %)
input bool         InpSemiHFT         = true;         // Permitir mais de uma entrada por candle (semi-HFT)
input int          InpCooldownMs      = 400;          // Intervalo minimo (ms) entre entradas no Semi-HFT

input group "=== JANELA DIREITA INFERIOR: CANDLES 10S + 3 MEDIAS MOVEIS ==="
input int          InpSegundos10s      = 10;
input int          InpQtdCandles10s    = 55;
input bool         Inp10sHeikenAshi    = true;
input bool         Inp10sSetasUT       = true;
input bool         InpMA1_Ativa        = true;
input ENUM_MA_TIPO InpMA1_Tipo         = MA_EMA;
input int          InpMA1_Periodo      = 9;
input color        InpMA1_Cor          = clrCyan;
input bool         InpMA2_Ativa        = true;
input ENUM_MA_TIPO InpMA2_Tipo         = MA_EMA;
input int          InpMA2_Periodo      = 21;
input color        InpMA2_Cor          = clrGold;
input bool         InpMA3_Ativa        = true;
input ENUM_MA_TIPO InpMA3_Tipo         = MA_RMA;
input int          InpMA3_Periodo      = 50;
input color        InpMA3_Cor          = clrMagenta;

input group "=== CENTRAL DE VOTACAO & INDICADORES ==="
input int          InpMinVotosCompra   = 4;
input int          InpMinVotosVenda    = 4;
input int          InpMaxVotosContra   = 2;
input bool         InpGatilhoConsenso  = true;        // Entrar automaticamente quando atingir consenso
input double       InpUtKey            = 3.0;
input int          InpUtAtr            = 1;
input int          InpHmaPeriodo       = 31;
input string       InpOrbSessao        = "1010-1015";
input int          InpMaLen            = 14;
input double       InpMaGapAtr         = 0.10;
input int          InpSRLookback       = 400;
input int          InpSRPivot          = 3;
input int          InpSRAtr            = 14;
input double       InpSRWidthATR       = 0.18;
input double       InpSRMergeATR       = 0.35;
input int          InpSRReactionBars   = 8;
input int          InpSRMaxZones       = 3;
input int          InpSRMinTouches     = 2;
input double       InpInerciaATR       = 0.30;
input int          InpMediaVol         = 25;
input double       InpVolMin           = 0.5;
input double       InpForcaMin         = 52.0;
input int          InpBiasMin          = 1;

input group "=== CORES & FONTES INICIAIS ==="
input int          InpFontePaineis     = 10;
input color        InpCorFundoEsq      = C'10,12,16';
input color        InpCorFundoDirSup   = C'14,18,26';
input color        InpCorFundoDirInf   = C'8,10,14';
input color        InpCorBorda         = C'75,90,115';

//--- CANVAS & ESTRUTURAS --------------------------------------------
CCanvas  Cv;
CTrade   trade;
string   P = "BR13_" + IntegerToString(ChartID()) + "_";
bool     g_CvOk = false;
int      g_LastW = 0, g_LastH = 0;

int      g_W = 0, g_H = 0;
double   g_UIScale = 1.0, g_HScale = 1.0;
int      g_FontPainel = 10;
int      g_BgIdx = 0;
bool     g_Contorno = true, g_ShowHUD = true, g_ShowHA = false;

// Estado da Janela Esquerda (Fractal)
ENUM_TIMEFRAMES g_MacroTF = PERIOD_M5;
int      g_QtdMacro = 5, g_OffsetMacro = 0;
bool     g_MacroCheio = true, g_MacroPavio = true, g_MacroS10 = true;
double   g_ZoomEsq = 1.0;

// Estado da Janela Direita Inferior (10s)
bool     g_10sHA = true, g_10sSetas = true;
int      g_10sDir = 0;

string   g_bn[NBTN_MAX];
int      g_bw[NBTN_MAX], g_bg[NBTN_MAX], g_nb = 0;
bool     g_GrpOn[6];
int      g_PainelTopY = 110;

bool     g_AutoTrade = true, g_GridArmado = true, g_MetaAtingida = false;
double   g_PicoLucroUSD = 0.0;
bool     g_UseUT = true, g_UseHMA = true, g_UseORB = true, g_UseSR = true, g_UseMAStop = true;
bool     g_SmartTP = true, g_SmartSL = true, g_TrailOn = false, g_GridStop = false;

double   g_Lote = 0.01, g_AlvoUSD = 5.0;
int      g_DistPend = 300, g_GridN = 5, g_GridDist = 200;

double   g_trail = 0, g_hma = 0, g_orbH = 0, g_orbL = 0, g_aimaStop = 0, g_atrNow = 0;
int      g_utPos = 0, g_aimaDir = 0, g_bias = 0;
bool     g_hmaUp = false, g_sigBuy = false, g_sigSell = false;
datetime g_lastBar = 0, g_lastTradeBar = 0;
ulong    g_ultimoEnvioMs = 0;   // timestamp (ms) do ultimo envio aceito, base do cooldown semi-HFT
string   g_StatusAuto = "AGUARDANDO SINAL";

double   g_fC = 50, g_fV = 50, g_vol = 1.0; string g_cls = "ANALISANDO"; color g_clsCor = clrSilver;
double   g_cfC = 50, g_cfV = 50, g_cvol = 1.0;

int      g_vBuy = 0, g_vSell = 0, g_vN = 0;
string   g_vNome[NVOTOS];
int      g_vVal[NVOTOS];
string   g_vDecisao = "AGUARDA";

struct Bar10 { datetime time; double open, high, low, close; long vol; };
struct PriceZone { double center, half_width, rej_sum; int touches; datetime newest, oldest; double score; };
PriceZone g_zones[];
double   g_srC[], g_srHW[], g_srScore[];
bool     g_srSup[];
int      g_srT[], g_srN = 0;

//--- UTILITARIOS ----------------------------------------------------
double ClampVal(double v, double mn, double mx) { return MathMax(mn, MathMin(mx, v)); }
string TFName(const ENUM_TIMEFRAMES tf) { string s = EnumToString(tf); StringReplace(s, "PERIOD_", ""); return s; }

datetime AgoraChart()
  {
   datetime t = TimeCurrent();
   if(t <= 0) t = iTime(_Symbol, PERIOD_M1, 0);
   return t;
  }

int PrecoY(double p, double pMax, double pMin, int topY, int botY)
  {
   if(pMax <= pMin) return (topY + botY) / 2;
   int y = topY + (int)MathRound(((pMax - p) / (pMax - pMin)) * (botY - topY));
   return MathMax(topY, MathMin(botY, y));
  }

string TempoRestante(ENUM_TIMEFRAMES tf)
  {
   datetime t0 = iTime(_Symbol, tf, 0);
   int rest = (int)((t0 + PeriodSeconds(tf)) - AgoraChart());
   if(rest < 0) rest = 0;
   int h = rest / 3600, m = (rest % 3600) / 60, s = rest % 60;
   if(h > 0) return StringFormat("%02d:%02d:%02d", h, m, s);
   return StringFormat("%02d:%02d", m, s);
  }

ENUM_TIMEFRAMES NextTF(ENUM_TIMEFRAMES tf, int dir)
  {
   ENUM_TIMEFRAMES list[] = {PERIOD_M1, PERIOD_M2, PERIOD_M3, PERIOD_M5, PERIOD_M15, PERIOD_M30, PERIOD_H1, PERIOD_H4, PERIOD_D1};
   int n = ArraySize(list), idx = 3;
   for(int i = 0; i < n; i++) if(list[i] == tf) { idx = i; break; }
   idx = MathMax(0, MathMin(n - 1, idx + dir));
   return list[idx];
  }

double DistMoney(const double lot, const double usd)
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0 || ts <= 0 || lot <= 0) return _Point * 200;
   return (usd / (lot * tv)) * ts;
  }

double NormLot(double l)
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(st <= 0) st = 0.01;
   if(mn <= 0) mn = 0.01;
   if(mx <= 0) mx = 100.0;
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

//--- CALCULOS DE SINAIS & VOTACAO -----------------------------------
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

//--- COLETA DE CANDLES DE 10 SEGUNDOS (FUNCIONA EM LIVE E BACKTEST) --
int ColetarBars10s(const int maxBars, Bar10 &bars[])
  {
   ArrayResize(bars, 0);
   int sec = MathMax(2, InpSegundos10s);
   datetime now = AgoraChart();
   datetime from = now - (datetime)(sec * (maxBars + 25));

   MqlTick ticks[];
   int total = CopyTicksRange(_Symbol, ticks, COPY_TICKS_INFO, (ulong)from * 1000, (ulong)(now + 2) * 1000);
   if(total > 0 && ArraySize(ticks) >= total)
     {
      int idx = 0;
      while(idx < total)
        {
         long bucket = ((long)ticks[idx].time / sec) * sec;
         double o = ticks[idx].bid; if(o <= 0) o = ticks[idx].last;
         double h = o, l = o, c = o;
         long tv = 0;
         while(idx < total && ((long)ticks[idx].time / sec) * sec == bucket)
           {
            double pr = ticks[idx].bid; if(pr <= 0) pr = ticks[idx].last;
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
            bars[k].low = l; bars[k].close = c; bars[k].vol = tv;
           }
        }
     }

   if(ArraySize(bars) < 12)
     {
      ArrayResize(bars, 0);
      int m1Need = (maxBars / 6) + 5;
      MqlRates m1[]; ArraySetAsSeries(m1, false);
      int nm = CopyRates(_Symbol, PERIOD_M1, 0, m1Need, m1);
      if(nm > 0 && ArraySize(m1) >= nm)
        {
         for(int i = 0; i < nm; i++)
           {
            double stepP = (m1[i].close - m1[i].open) / 6.0;
            for(int s = 0; s < 6; s++)
              {
               int k = ArraySize(bars);
               ArrayResize(bars, k + 1);
               double o = m1[i].open + stepP * s;
               double c = m1[i].open + stepP * (s + 1);
               bars[k].time = m1[i].time + s * 10;
               bars[k].open = o;
               bars[k].close = c;
               bars[k].high = (s == 2) ? m1[i].high : MathMax(o, c);
               bars[k].low  = (s == 4) ? m1[i].low  : MathMin(o, c);
               bars[k].vol  = MathMax(1, m1[i].tick_volume / 6);
              }
           }
        }
     }

   int n = ArraySize(bars);
   if(n > maxBars)
     {
      Bar10 trim[]; ArrayResize(trim, maxBars);
      for(int i = 0; i < maxBars; i++) trim[i] = bars[n - maxBars + i];
      ArrayCopy(bars, trim);
      return maxBars;
     }
   return n;
  }

void CalcMA_Array(const double &src[], const int n, const int periodo, const ENUM_MA_TIPO tipo, double &out[])
  {
   ArrayResize(out, n);
   if(n <= 0 || periodo <= 0) return;
   double alpha = (tipo == MA_RMA) ? (1.0 / periodo) : (2.0 / (periodo + 1.0));
   for(int i = 0; i < n; i++)
     {
      if(tipo == MA_SMA)
        {
         int ini = MathMax(0, i - periodo + 1); double s = 0;
         for(int k = ini; k <= i; k++) s += src[k];
         out[i] = s / (i - ini + 1);
        }
      else if(tipo == MA_WMA)
        {
         int ini = MathMax(0, i - periodo + 1); double s = 0, w = 0;
         for(int k = ini; k <= i; k++) { double ww = (k - ini + 1); s += src[k] * ww; w += ww; }
         out[i] = (w > 0) ? s / w : src[i];
        }
      else out[i] = (i == 0) ? src[0] : (src[i] * alpha + out[i - 1] * (1.0 - alpha));
     }
  }

//--- EXECUCAO DE ORDENS & AUTOMACAO ----------------------------------
bool CalcSLTP(const bool buy, const double entry, const double lot, double &sl, double &tp)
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
   tpD = MathMax(tpD, stopLvl + _Point * 10);
   slD = MathMax(slD, stopLvl + _Point * 10);
   sl = NormalizeDouble(buy ? entry - slD : entry + slD, _Digits);
   tp = NormalizeDouble(buy ? entry + tpD : entry - tpD, _Digits);
   return true;
  }

//--- GATE OPERACIONAL: sincronia, margem e volume --------------------
bool TerminalSincronizado()
  {
   if(!(bool)TerminalInfoInteger(TERMINAL_CONNECTED))     return false;
   if(!(bool)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return false;
   if(!(bool)MQLInfoInteger(MQL_TRADE_ALLOWED))           return false;
   if(!(bool)AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))   return false;
   if(!(bool)AccountInfoInteger(ACCOUNT_TRADE_EXPERT))    return false;
   long modo = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(modo == SYMBOL_TRADE_MODE_DISABLED || modo == SYMBOL_TRADE_MODE_CLOSEONLY) return false;
   return true;
  }

// Verifica se existe "espaco" (margem livre + volume valido) para a ordem
bool EspacoPara(const bool buy, const double lot, string &motivo)
  {
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(lot < minL - 1e-9 || lot > maxL + 1e-9)
     { motivo = StringFormat("LOTE FORA DA FAIXA (%.2f..%.2f)", minL, maxL); return false; }

   double preco = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(preco <= 0.0) { motivo = "SEM COTACAO"; return false; }

   double margem = 0.0;
   if(!OrderCalcMargin(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, lot, preco, margem) || margem <= 0.0)
     { motivo = "MARGEM NAO CALCULADA"; return false; }

   double livre   = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double reserva = MathMax(InpMargemMinimaUSD, livre * MathMax(0.0, InpMargemReservaPct) / 100.0);
   if(livre - margem < reserva)
     { motivo = StringFormat("ESPACO INSUFICIENTE (livre %.2f / ordem %.2f / reserva %.2f)", livre, margem, reserva); return false; }
   return true;
  }

bool PodeOperar(const bool buy, const double lot, string &motivo)
  {
   if(InpExigirSincronia && !TerminalSincronizado()) { motivo = "TERMINAL/CONTA SEM SINCRONIA"; return false; }
   return EspacoPara(buy, lot, motivo);
  }

bool EnviarMercado(const bool buy, const double lot, const string cmt)
  {
   string motivo = "";
   if(!PodeOperar(buy, lot, motivo)) { g_StatusAuto = motivo; return false; }
   double entry = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID), sl, tp;
   if(!CalcSLTP(buy, entry, lot, sl, tp)) { g_StatusAuto = "SL/TP INVALIDO"; return false; }
   bool ok = buy ? trade.Buy(lot, _Symbol, 0, sl, tp, cmt) : trade.Sell(lot, _Symbol, 0, sl, tp, cmt);
   if(!ok) { g_StatusAuto = StringFormat("ERRO %d: %s", (int)trade.ResultRetcode(), trade.ResultComment()); return false; }
   g_ultimoEnvioMs = GetTickCount();
   return true;
  }

void OrdemPendenteManual(const bool buy, const int tipo)
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double d = g_DistPend * _Point, off = InpOffsetStopLimit * _Point, lot = NormLot(g_Lote), sl, tp;
   if(tipo == 0) { double pr = NormalizeDouble(buy ? ask - d : bid + d, _Digits); if(CalcSLTP(buy, pr, lot, sl, tp)) { if(buy) trade.BuyLimit(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "LIMIT"); else trade.SellLimit(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "LIMIT"); } }
   else if(tipo == 1) { double pr = NormalizeDouble(buy ? ask + d : bid - d, _Digits); if(CalcSLTP(buy, pr, lot, sl, tp)) { if(buy) trade.BuyStop(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "STOP"); else trade.SellStop(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "STOP"); } }
   else { double trig = NormalizeDouble(buy ? ask + d : bid - d, _Digits), lim = NormalizeDouble(buy ? trig - off : trig + off, _Digits); if(CalcSLTP(buy, lim, lot, sl, tp)) trade.OrderOpen(_Symbol, buy ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT, lot, lim, trig, sl, tp, ORDER_TIME_GTC, 0, "STOPLIMIT"); }
  }

void GridPendentes(const bool buy)
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), lot = NormLot(g_Lote);
   for(int k = 1; k <= g_GridN; k++)
     {
      double d = g_GridDist * _Point * k, sl, tp;
      double pr = NormalizeDouble(g_GridStop ? (buy ? ask + d : bid - d) : (buy ? ask - d : bid + d), _Digits);
      if(!CalcSLTP(buy, pr, lot, sl, tp)) continue;
      if(g_GridStop) { if(buy) trade.BuyStop(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GRID STP"); else trade.SellStop(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GRID STP"); }
      else           { if(buy) trade.BuyLimit(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GRID LMT"); else trade.SellLimit(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GRID LMT"); }
     }
  }

void Rajada(const bool buy) { double lot = NormLot(g_Lote); for(int k = 1; k <= g_GridN; k++) EnviarMercado(buy, lot, "RAJADA " + IntegerToString(k)); }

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
   if(!g_GridArmado) { g_GridArmado = true; }
   int n = MathMax(1, MathMin(20, quantidade));
   double lot = NormLot(g_Lote);
   for(int k = 1; k <= n; k++) EnviarMercado(buy, lot, "HFT DISPARO " + IntegerToString(k));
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
   if(g_UseUT)     AddVoto("UT Bot",   (g_utPos > 0) ? 1 : ((g_utPos < 0) ? -1 : 0), 1);
   if(g_UseHMA)    AddVoto("Hull MA",  g_hmaUp ? 1 : -1, 1);
   if(g_UseMAStop) AddVoto("AI_MA",    g_aimaDir, 1);
   AddVoto("Micro 10s", g_10sDir, 1);
   AddVoto("Forca",    (g_cfC >= InpForcaMin) ? 1 : ((g_cfV >= InpForcaMin) ? -1 : 0), 1);
   AddVoto("Camadas",  (g_bias >= MathMax(1, InpBiasMin)) ? 1 : ((g_bias <= -MathMax(1, InpBiasMin)) ? -1 : 0), 1);
   if(g_UseSR)
     {
      int sr = 0;
      for(int z = 0; z < g_srN; z++) if(MathAbs(px - g_srC[z]) <= g_srHW[z] + 0.5 * atr) sr += g_srSup[z] ? 1 : -1;
      AddVoto("Suporte/Resist.", (sr > 0) ? 1 : ((sr < 0) ? -1 : 0), 1);
     }
   if(g_UseORB)
     {
      int orbV = (g_orbH > 0) ? ((px > g_orbH) ? 1 : ((px < g_orbL) ? -1 : 0)) : 0;
      AddVoto("ORB", orbV, 1);
     }

   g_vDecisao = "AGUARDA";
   if(g_vBuy  >= InpMinVotosCompra && g_vSell <= InpMaxVotosContra && g_vBuy  > g_vSell) g_vDecisao = "COMPRA";
   if(g_vSell >= InpMinVotosVenda  && g_vBuy  <= InpMaxVotosContra && g_vSell > g_vBuy)  g_vDecisao = "VENDA";
  }

void Automacao()
  {
   if(!g_AutoTrade) { g_StatusAuto = "AUTO DESLIGADO"; return; }
   if(InpExigirSincronia && !TerminalSincronizado()) { g_StatusAuto = "TERMINAL/CONTA SEM SINCRONIA"; return; }
   int posAtual = ContarPosicoes();
   if(posAtual >= InpMaxPos) { g_StatusAuto = StringFormat("MAX POS (%d/%d)", posAtual, InpMaxPos); return; }

   datetime bar = iTime(_Symbol, _Period, 0);
   if(InpSemiHFT)
     {
      // Semi-HFT: nao trava por candle; usa cooldown em milissegundos
      if(g_ultimoEnvioMs > 0 && (GetTickCount() - g_ultimoEnvioMs) < (ulong)MathMax(50, InpCooldownMs))
        { g_StatusAuto = StringFormat("SEMI-HFT COOLDOWN (%d ms)", (int)(GetTickCount() - g_ultimoEnvioMs)); return; }
     }
   else if(bar == g_lastTradeBar) { g_StatusAuto = "AGUARDANDO PROX. CANDLE"; return; }

   bool bt = (g_UseUT && g_sigBuy);
   bool st = (g_UseUT && g_sigSell);
   if(InpGatilhoConsenso)
     {
      if(g_vDecisao == "COMPRA") bt = true;
      if(g_vDecisao == "VENDA")  st = true;
     }

   if(!bt && !st) { g_StatusAuto = "FILTRANDO ENTRADA..."; return; }
   if(g_cvol < InpVolMin) { g_StatusAuto = StringFormat("VOL BAIXO (%.2f < %.2f)", g_cvol, InpVolMin); return; }

   if(bt && !st && g_vDecisao == "COMPRA")
     {
      if(EnviarMercado(true, NormLot(g_Lote), "AUTO COMPRA"))
        { g_lastTradeBar = bar; g_StatusAuto = "COMPRA EXECUTADA!"; }
     }
   else if(st && !bt && g_vDecisao == "VENDA")
     {
      if(EnviarMercado(false, NormLot(g_Lote), "AUTO VENDA"))
        { g_lastTradeBar = bar; g_StatusAuto = "VENDA EXECUTADA!"; }
     }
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
   EnviarMercado(tipo != POSITION_TYPE_BUY, NormLot(g_Lote), "REVERSAO");
  }

//+------------------------------------------------------------------+
//| DESENHO UNIFICADO DAS 3 JANELAS (CANVAS EM PLANO DE FUNDO)       |
//+------------------------------------------------------------------+
void DesenharJanelaEsquerda(int x0, int y0, int x1, int y1)
  {
   Cv.FillRectangle(x0, y0, x1, y1, ColorToARGB(InpCorFundoEsq, 255));
   if(g_Contorno) Cv.Rectangle(x0, y0, x1, y1, ColorToARGB(InpCorBorda, 255));

   MqlRates macro[]; ArraySetAsSeries(macro, false);
   int nm = CopyRates(_Symbol, g_MacroTF, g_OffsetMacro, g_QtdMacro, macro);
   if(nm <= 0 || ArraySize(macro) < nm) return;

   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = 0; i < nm; i++) { if(macro[i].high > pMax) pMax = macro[i].high; if(macro[i].low < pMin) pMin = macro[i].low; }
   double mg = (pMax - pMin) * 0.12; if(mg <= 0) mg = _Point * 10;
   pMax += mg; pMin -= mg;
   if(MathAbs(g_ZoomEsq - 1.0) > 0.01)
     {
      double mid = (pMax + pMin) / 2.0, half = (pMax - pMin) / 2.0 / g_ZoomEsq;
      pMax = mid + half; pMin = mid - half;
     }

   int topY = y0 + 54, botY = y1 - 24;
   int padR = x1 - 54;
   int wArea = MathMax(40, (padR - x0) - 16);
   double step = (double)wArea / (double)nm;
   int cw = MathMax(8, (int)MathFloor(step * 0.78));

   for(int i = 0; i < nm; i++)
     {
      int cx = x0 + 10 + (int)MathRound((i + 0.5) * step);
      int bx1 = cx - cw / 2, bx2 = cx + cw / 2;
      bool alta = (macro[i].close >= macro[i].open);
      color col = alta ? C'22,163,74' : C'220,38,38';

      int yO = PrecoY(macro[i].open, pMax, pMin, topY, botY);
      int yC = PrecoY(macro[i].close, pMax, pMin, topY, botY);
      int yH = PrecoY(macro[i].high, pMax, pMin, topY, botY);
      int yL = PrecoY(macro[i].low, pMax, pMin, topY, botY);
      int yT = MathMin(yO, yC), yB = MathMax(yO, yC);
      if(yB - yT < 3) yB = yT + 3;

      if(g_MacroPavio) Cv.LineVertical(cx, yH, yL, ColorToARGB(col, 255));
      if(g_MacroCheio) Cv.FillRectangle(bx1, yT, bx2, yB, ColorToARGB(col, 225));
      Cv.Rectangle(bx1, yT, bx2, yB, ColorToARGB(g_MacroCheio ? clrWhite : col, 220));

      datetime tIni = macro[i].time;
      datetime tFim = tIni + PeriodSeconds(g_MacroTF);
      MqlRates sub[]; ArraySetAsSeries(sub, false);
      int ns = CopyRates(_Symbol, PERIOD_M1, tIni, tFim - 1, sub);
      if(ns > 0 && ArraySize(sub) >= ns)
        {
         double sStep = (double)cw / (double)ns;
         int sw = MathMax(2, (int)MathFloor(sStep * 0.72));
         for(int k = 0; k < ns; k++)
           {
            int sx = bx1 + (int)MathRound((k + 0.5) * sStep);
            bool sAlta = (sub[k].close >= sub[k].open);
            color sCol = sAlta ? clrDeepSkyBlue : clrOrange;
            int syO = PrecoY(sub[k].open, pMax, pMin, topY, botY);
            int syC = PrecoY(sub[k].close, pMax, pMin, topY, botY);
            int syH = PrecoY(sub[k].high, pMax, pMin, topY, botY);
            int syL = PrecoY(sub[k].low, pMax, pMin, topY, botY);
            Cv.LineVertical(sx, syH, syL, ColorToARGB(sCol, 255));
            Cv.Rectangle(sx - sw / 2, MathMin(syO, syC), sx + sw / 2, MathMax(syO, syC) + 1, ColorToARGB(sCol, 255));

            if(g_MacroS10 && sw >= 4)
              {
               double pStep = (sub[k].close - sub[k].open) / 6.0;
               for(int s = 0; s < 6; s++)
                 {
                  int m10x = (sx - sw / 2) + (int)MathRound(((s + 0.5) / 6.0) * sw);
                  double mO = sub[k].open + pStep * s, mC = sub[k].open + pStep * (s + 1);
                  int ymO = PrecoY(mO, pMax, pMin, topY, botY), ymC = PrecoY(mC, pMax, pMin, topY, botY);
                  Cv.LineVertical(m10x, MathMin(ymO, ymC), MathMax(ymO, ymC) + 1, ColorToARGB(mC >= mO ? clrLime : clrYellow, 220));
                 }
              }
           }
        }

      MqlDateTime dt; TimeToStruct(macro[i].time, dt);
      Cv.FontSet("Segoe UI", 8, FW_NORMAL);
      Cv.TextOut(bx1, botY + 4, StringFormat("%02d:%02d", dt.hour, dt.min), ColorToARGB(clrSilver, 220));
     }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   int yBid = PrecoY(bid, pMax, pMin, topY, botY);
   Cv.LineHorizontal(x0 + 6, padR, yBid, ColorToARGB(clrWhite, 120));
   Cv.FillRectangle(padR, yBid - 8, x1 - 2, yBid + 8, ColorToARGB(C'0,120,200', 255));
   Cv.FontSet("Segoe UI", 8, FW_BOLD);
   Cv.TextOut(padR + 3, yBid - 6, DoubleToString(bid, _Digits), ColorToARGB(clrWhite, 255));

   Cv.FontSet("Segoe UI", g_FontPainel, FW_BOLD);
   Cv.TextOut(x0 + 12, y1 - 20, StringFormat("%s | FECHA: %s", TFName(g_MacroTF), TempoRestante(g_MacroTF)), ColorToARGB(clrLime, 255));
  }

void DesenharJanelaDireitaSuperior(int x0, int y0, int x1, int y1)
  {
   Cv.FillRectangle(x0, y0, x1, y1, ColorToARGB(InpCorFundoDirSup, 255));
   if(g_Contorno) Cv.Rectangle(x0, y0, x1, y1, ColorToARGB(InpCorBorda, 255));

   int wArea = x1 - x0;
   int fSz   = g_FontPainel;
   int rowH  = fSz + 5;
   int topP  = g_PainelTopY + 4;
   uchar bgA = (g_BgIdx == 0) ? 235 : ((g_BgIdx == 1) ? 255 : 165);
   color bgC = (g_BgIdx == 1) ? clrBlack : C'18,24,34';

   int botPanelsY = topP + 10;

   if(g_ShowHUD)
     {
      //--- PAINEL ESQUERDO: CENTRAL DE VOTACAO (C x V) -------------------
      int boxWL = MathMax(165, (wArea - 24) / 2);
      int boxHL = (g_vN + 2) * rowH + 12;
      int pxL   = x0 + 8;

      Cv.FillRectangle(pxL, topP, pxL + boxWL, topP + boxHL, ColorToARGB(bgC, bgA));
      if(g_Contorno) Cv.Rectangle(pxL, topP, pxL + boxWL, topP + boxHL, ColorToARGB(InpCorBorda, 255));

      Cv.FontSet("Segoe UI", fSz, FW_BOLD);
      Cv.TextOut(pxL + 8, topP + 4, StringFormat("VOTACAO C %d x V %d (min %d)", g_vBuy, g_vSell, InpMinVotosCompra), ColorToARGB(clrDeepSkyBlue, 255));

      int cy = topP + 4 + rowH;
      for(int i = 0; i < g_vN; i++)
        {
         Cv.FontSet("Segoe UI", fSz - 1, FW_NORMAL);
         Cv.TextOut(pxL + 8, cy, g_vNome[i], ColorToARGB(clrWhiteSmoke, 240));
         string st = (g_vVal[i] > 0) ? "COMPRA" : ((g_vVal[i] < 0) ? "VENDA" : "--");
         color  sc = (g_vVal[i] > 0) ? clrLime : ((g_vVal[i] < 0) ? clrTomato : clrGray);
         Cv.FontSet("Segoe UI", fSz - 1, FW_BOLD);
         Cv.TextOut(pxL + boxWL - 68, cy, st, ColorToARGB(sc, 255));
         cy += rowH;
        }
      color decCol = (g_vDecisao == "COMPRA") ? clrLime : ((g_vDecisao == "VENDA") ? clrRed : clrGold);
      Cv.FontSet("Segoe UI", fSz, FW_BOLD);
      Cv.TextOut(pxL + 8, cy + 2, "DECISAO: " + g_vDecisao, ColorToARGB(decCol, 255));

      //--- PAINEL DIREITO: CONTROLE / FORCA / STATUS DO ROBO -----------
      int boxWR = MathMax(180, wArea - boxWL - 24);
      int boxHR = rowH * 5 + 22;
      int pxR   = pxL + boxWL + 8;

      Cv.FillRectangle(pxR, topP, pxR + boxWR, topP + boxHR, ColorToARGB(bgC, bgA));
      if(g_Contorno) Cv.Rectangle(pxR, topP, pxR + boxWR, topP + boxHR, ColorToARGB(InpCorBorda, 255));

      Cv.FontSet("Segoe UI", fSz, FW_BOLD);
      Cv.TextOut(pxR + 8, topP + 4, StringFormat("%s [%s] | %s", TempoRestante(_Period), TFName(_Period), g_cls), ColorToARGB(g_clsCor, 255));

      int barY = topP + 6 + rowH;
      int barW = boxWR - 16;
      int wC   = (int)MathRound(barW * (g_fC / 100.0));
      Cv.FillRectangle(pxR + 8, barY, pxR + 8 + wC, barY + 10, ColorToARGB(C'0,200,115', 255));
      Cv.FillRectangle(pxR + 8 + wC, barY, pxR + 8 + barW, barY + 10, ColorToARGB(C'225,50,65', 255));

      Cv.FontSet("Segoe UI", fSz - 1, FW_BOLD);
      Cv.TextOut(pxR + 8, barY + 13, StringFormat("C:%.0f%% V:%.0f%% | Vol:%.1fx | Pos:%d/%d", g_fC, g_fV, g_vol, ContarPosicoes(), InpMaxPos), ColorToARGB(clrWhite, 255));

      double pl = LucroEA();
      Cv.TextOut(pxR + 8, barY + 13 + rowH,
                 StringFormat("Lote:%.2f | Alvo:$%.0f | Lucro:%+.2f", g_Lote, g_AlvoUSD, pl),
                 ColorToARGB(pl >= 0 ? clrLime : clrTomato, 255));

      Cv.TextOut(pxR + 8, barY + 13 + rowH * 2,
                 StringFormat("%s: %s", (g_AutoTrade ? "AUTO ON" : "AUTO OFF"), g_StatusAuto),
                 ColorToARGB(g_AutoTrade ? clrLime : clrOrange, 255));

      //--- MINI-PAINEL PEQUENO DE RESUMO RAPIDO ------------------------
      int miniY = topP + boxHR + 6;
      int miniH = rowH + 10;
      if(miniY + miniH < y1 - 40)
        {
         Cv.FillRectangle(pxR, miniY, pxR + boxWR, miniY + miniH, ColorToARGB(bgC, bgA));
         if(g_Contorno) Cv.Rectangle(pxR, miniY, pxR + boxWR, miniY + miniH, ColorToARGB(InpCorBorda, 255));
         long spr = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
         Cv.FontSet("Segoe UI", fSz - 1, FW_BOLD);
         Cv.TextOut(pxR + 8, miniY + 4,
                    StringFormat("SPREAD:%d | ATR:%.0f | VIES:%+d | UT:%s", spr, g_atrNow / _Point, g_bias, (g_utPos > 0 ? "ALTA" : "BAIXA")),
                    ColorToARGB(clrGold, 255));
         botPanelsY = MathMax(topP + boxHL, miniY + miniH) + 6;
        }
      else botPanelsY = MathMax(topP + boxHL, topP + boxHR) + 6;
     }

   //--- MINI-GRAFICO M1 + INDICADORES + SETAS NO ESPACO ABAIXO DOS PAINEIS ---
   if(y1 - botPanelsY >= 55)
     {
      MqlRates r[]; ArraySetAsSeries(r, false);
      int n = CopyRates(_Symbol, _Period, 0, 55, r);
      if(n >= 10 && ArraySize(r) >= n)
        {
         double pMax = -DBL_MAX, pMin = DBL_MAX;
         for(int i = 0; i < n; i++) { if(r[i].high > pMax) pMax = r[i].high; if(r[i].low < pMin) pMin = r[i].low; }
         double mg = (pMax - pMin) * 0.12; if(mg <= 0) mg = _Point * 10;
         pMax += mg; pMin -= mg;

         int padL = x0 + 8, padR = x1 - 56;
         int plotW = MathMax(40, padR - padL);
         double stepX = (double)plotW / (double)n;
         int cw = MathMax(3, (int)MathFloor(stepX * 0.72));

         for(int i = 0; i < n; i++)
           {
            int cx = padL + (int)MathRound((i + 0.5) * stepX);
            bool alta = (r[i].close >= r[i].open);
            color col = alta ? C'22,163,74' : C'220,38,38';
            int yO = PrecoY(r[i].open, pMax, pMin, botPanelsY, y1 - 8);
            int yC = PrecoY(r[i].close, pMax, pMin, botPanelsY, y1 - 8);
            int yH = PrecoY(r[i].high, pMax, pMin, botPanelsY, y1 - 8);
            int yL = PrecoY(r[i].low, pMax, pMin, botPanelsY, y1 - 8);
            Cv.LineVertical(cx, yH, yL, ColorToARGB(col, 230));
            Cv.FillRectangle(cx - cw / 2, MathMin(yO, yC), cx + cw / 2, MathMax(yO, yC) + 2, ColorToARGB(col, 230));
           }

         if(g_trail > pMin && g_trail < pMax)
           {
            int yTr = PrecoY(g_trail, pMax, pMin, botPanelsY, y1 - 8);
            Cv.LineHorizontal(padL, padR, yTr, ColorToARGB(g_utPos > 0 ? clrLime : clrTomato, 200));
           }
         double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         int yBid = PrecoY(bid, pMax, pMin, botPanelsY, y1 - 8);
         Cv.LineHorizontal(padL, padR, yBid, ColorToARGB(clrWhite, 120));
         Cv.FillRectangle(padR, yBid - 7, x1 - 2, yBid + 7, ColorToARGB(C'0,120,200', 255));
         Cv.FontSet("Segoe UI", 8, FW_BOLD);
         Cv.TextOut(padR + 3, yBid - 5, DoubleToString(bid, _Digits), ColorToARGB(clrWhite, 255));
        }
     }
  }

void DesenharJanelaDireitaInferior10s(int x0, int y0, int x1, int y1)
  {
   Cv.FillRectangle(x0, y0, x1, y1, ColorToARGB(InpCorFundoDirInf, 255));
   if(g_Contorno) Cv.Rectangle(x0, y0, x1, y1, ColorToARGB(InpCorBorda, 255));

   Bar10 bars[];
   int n = ColetarBars10s(InpQtdCandles10s + 60, bars);
   if(n < 6) return;

   double o[], h[], l[], c[], atr[], trail[];
   ArrayResize(o, n); ArrayResize(h, n); ArrayResize(l, n); ArrayResize(c, n);
   ArrayResize(atr, n); ArrayResize(trail, n);

   for(int i = 0; i < n; i++)
     {
      if(g_10sHA)
        {
         c[i] = (bars[i].open + bars[i].high + bars[i].low + bars[i].close) / 4.0;
         o[i] = (i == 0) ? (bars[0].open + bars[0].close) / 2.0 : (o[i - 1] + c[i - 1]) / 2.0;
         h[i] = MathMax(bars[i].high, MathMax(o[i], c[i]));
         l[i] = MathMin(bars[i].low,  MathMin(o[i], c[i]));
        }
      else { o[i] = bars[i].open; h[i] = bars[i].high; l[i] = bars[i].low; c[i] = bars[i].close; }

      double tr = (i == 0) ? (bars[0].high - bars[0].low)
                  : MathMax(bars[i].high - bars[i].low, MathMax(MathAbs(bars[i].high - bars[i - 1].close), MathAbs(bars[i].low - bars[i - 1].close)));
      atr[i] = (i == 0) ? tr : (atr[i - 1] * 9.0 + tr) / 10.0;

      double nLoss = 1.8 * atr[i];
      if(i == 0) trail[i] = c[0] - nLoss;
      else
        {
         if(c[i] > trail[i - 1] && c[i - 1] > trail[i - 1]) trail[i] = MathMax(trail[i - 1], c[i] - nLoss);
         else if(c[i] < trail[i - 1] && c[i - 1] < trail[i - 1]) trail[i] = MathMin(trail[i - 1], c[i] + nLoss);
         else if(c[i] > trail[i - 1]) trail[i] = c[i] - nLoss;
         else trail[i] = c[i] + nLoss;
        }
     }
   g_10sDir = (c[n - 1] > trail[n - 1]) ? 1 : -1;

   double ma1[], ma2[], ma3[];
   CalcMA_Array(c, n, InpMA1_Periodo, InpMA1_Tipo, ma1);
   CalcMA_Array(c, n, InpMA2_Periodo, InpMA2_Tipo, ma2);
   CalcMA_Array(c, n, InpMA3_Periodo, InpMA3_Tipo, ma3);

   int showN = MathMin(n, InpQtdCandles10s);
   int startIdx = n - showN;

   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = startIdx; i < n; i++) { if(h[i] > pMax) pMax = h[i]; if(l[i] < pMin) pMin = l[i]; }
   double mg = (pMax - pMin) * 0.14; if(mg <= 0) mg = _Point * 10;
   pMax += mg; pMin -= mg;

   int topY = y0 + g_FontPainel + 16;
   int botY = y1 - g_FontPainel - 12;
   int padL = x0 + 10, padR = x1 - 58;
   int plotW = MathMax(40, padR - padL);
   double stepX = (double)plotW / (double)showN;
   int cw = MathMax(3, (int)MathFloor(stepX * 0.72));

   int prevX = -1, py1 = -1, py2 = -1, py3 = -1;
   for(int k = 0; k < showN; k++)
     {
      int i = startIdx + k;
      int cx = padL + (int)MathRound((k + 0.5) * stepX);
      int bx1 = cx - cw / 2, bx2 = cx + cw / 2;

      bool alta = (c[i] >= o[i]);
      color col = alta ? C'22,163,74' : C'220,38,38';
      int yO = PrecoY(o[i], pMax, pMin, topY, botY), yC = PrecoY(c[i], pMax, pMin, topY, botY);
      int yH = PrecoY(h[i], pMax, pMin, topY, botY), yL = PrecoY(l[i], pMax, pMin, topY, botY);
      int yT = MathMin(yO, yC), yB = MathMax(yO, yC);
      if(yB - yT < 2) yB = yT + 2;

      Cv.LineVertical(cx, yH, yL, ColorToARGB(col, 255));
      Cv.FillRectangle(bx1, yT, bx2, yB, ColorToARGB(col, 240));
      if(g_Contorno) Cv.Rectangle(bx1, yT, bx2, yB, ColorToARGB(clrWhite, 130));

      int cy1 = PrecoY(ma1[i], pMax, pMin, topY, botY);
      int cy2 = PrecoY(ma2[i], pMax, pMin, topY, botY);
      int cy3 = PrecoY(ma3[i], pMax, pMin, topY, botY);
      if(prevX >= 0)
        {
         if(InpMA1_Ativa) { Cv.Line(prevX, py1, cx, cy1, ColorToARGB(InpMA1_Cor, 245)); Cv.Line(prevX, py1 + 1, cx, cy1 + 1, ColorToARGB(InpMA1_Cor, 245)); }
         if(InpMA2_Ativa) { Cv.Line(prevX, py2, cx, cy2, ColorToARGB(InpMA2_Cor, 245)); Cv.Line(prevX, py2 + 1, cx, cy2 + 1, ColorToARGB(InpMA2_Cor, 245)); }
         if(InpMA3_Ativa) { Cv.Line(prevX, py3, cx, cy3, ColorToARGB(InpMA3_Cor, 245)); Cv.Line(prevX, py3 + 1, cx, cy3 + 1, ColorToARGB(InpMA3_Cor, 245)); }
        }
      prevX = cx; py1 = cy1; py2 = cy2; py3 = cy3;

      if(g_10sSetas && i > 0)
        {
         bool buy = (c[i - 1] < trail[i - 1] && c[i] > trail[i]);
         bool sell = (c[i - 1] > trail[i - 1] && c[i] < trail[i]);
         if(buy || sell)
           {
            Cv.FontSet("Segoe UI", g_FontPainel, FW_BOLD);
            Cv.TextOut(cx - 5, buy ? yL + 2 : yH - 14, buy ? "▲" : "▼", ColorToARGB(buy ? clrLime : clrRed, 255));
           }
        }
     }

   int last = n - 1;
   double rngL = MathMax(_Point, bars[last].high - bars[last].low);
   double fcNow = ClampVal(50.0 + ((bars[last].close - bars[last].open) / rngL) * 45.0, 5.0, 95.0);
   int sec = MathMax(2, InpSegundos10s);
   int rest10 = sec - (int)(AgoraChart() % sec);

   Cv.FontSet("Segoe UI", g_FontPainel, FW_BOLD);
   Cv.TextOut(x0 + 10, y0 + 5,
              StringFormat("MICRO 10s [%s] | C:%.0f%% V:%.0f%% | VOL:%d | ATR:%.1f | FECHA: 00:%02d",
                           (g_10sHA ? "HA" : "NORMAL"), fcNow, 100.0 - fcNow, (int)bars[last].vol, atr[last] / _Point, rest10),
              ColorToARGB(fcNow >= 50.0 ? clrLime : clrTomato, 255));

   Cv.FontSet("Segoe UI", g_FontPainel, FW_BOLD);
   int lx = x0 + 10, ly = y1 - g_FontPainel - 6;
   if(InpMA1_Ativa) { string t1 = StringFormat("MA1(%d)  ", InpMA1_Periodo); Cv.TextOut(lx, ly, t1, ColorToARGB(InpMA1_Cor, 255)); lx += Cv.TextWidth(t1); }
   if(InpMA2_Ativa) { string t2 = StringFormat("MA2(%d)  ", InpMA2_Periodo); Cv.TextOut(lx, ly, t2, ColorToARGB(InpMA2_Cor, 255)); lx += Cv.TextWidth(t2); }
   if(InpMA3_Ativa) { string t3 = StringFormat("MA3(%d)  ", InpMA3_Periodo); Cv.TextOut(lx, ly, t3, ColorToARGB(InpMA3_Cor, 255)); }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   int yBid = PrecoY(bid, pMax, pMin, topY, botY);
   Cv.LineHorizontal(padL, padR, yBid, ColorToARGB(clrWhite, 130));
   Cv.FillRectangle(padR, yBid - 8, x1 - 2, yBid + 8, ColorToARGB(C'0,120,200', 255));
   Cv.FontSet("Segoe UI", 8, FW_BOLD);
   Cv.TextOut(padR + 3, yBid - 6, DoubleToString(bid, _Digits), ColorToARGB(clrWhite, 255));
  }

void DesenharTudo()
  {
   g_W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   g_H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(g_W <= 80 || g_H <= 80) return;

   string cnm = P + "Canvas";
   if(!g_CvOk)
     {
      if(!Cv.CreateBitmapLabel(0, 0, cnm, 0, 0, g_W, g_H, COLOR_FORMAT_ARGB_NORMALIZE)) return;
      g_CvOk = true;
      g_LastW = g_W; g_LastH = g_H;
      // COLOCA O CANVAS EM PLANO DE FUNDO PARA TODOS OS BOTOES FICAREM NA FRENTE E CLICAVEIS
      ObjectSetInteger(0, cnm, OBJPROP_BACK, true);
      ObjectSetInteger(0, cnm, OBJPROP_ZORDER, 0);
      ObjectSetInteger(0, cnm, OBJPROP_SELECTABLE, false);
     }
   else if(g_W != g_LastW || g_H != g_LastH)
     {
      Cv.Resize(g_W, g_H);
      g_LastW = g_W; g_LastH = g_H;
     }

   Cv.Erase(ColorToARGB(clrBlack, 255));

   int splitX = (int)MathRound(g_W * (ClampVal(InpLarguraEsqPct, 25.0, 75.0) / 100.0));
   int splitY = (int)MathRound(g_H * (ClampVal(InpAlturaDirSupPct, 30.0, 75.0) / 100.0));

   DesenharJanelaEsquerda(2, 2, splitX - 2, g_H - 2);
   DesenharJanelaDireitaSuperior(splitX + 2, 2, g_W - 2, splitY - 2);
   DesenharJanelaDireitaInferior10s(splitX + 2, splitY + 2, g_W - 2, g_H - 2);

   Cv.Update();
  }

//+------------------------------------------------------------------+
//| BOTOES EM PRIMEIRO PLANO (CLICAVEIS EM REAL E TESTADOR)          |
//+------------------------------------------------------------------+
void AddBtn(const int grp, const string nome, const int w, const string texto)
  {
   if(g_nb >= NBTN_MAX) return;
   string obj = P + nome;
   ObjectCreate(0, obj, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w); ObjectSetInteger(0, obj, OBJPROP_YSIZE, 20);
   ObjectSetString(0, obj, OBJPROP_TEXT, texto); ObjectSetString(0, obj, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, 8); ObjectSetInteger(0, obj, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, C'35,39,46'); ObjectSetInteger(0, obj, OBJPROP_BORDER_COLOR, C'90,100,115');
   ObjectSetInteger(0, obj, OBJPROP_BACK, false);
   ObjectSetInteger(0, obj, OBJPROP_ZORDER, 100);
   ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
   g_bn[g_nb] = nome; g_bw[g_nb] = w; g_bg[g_nb] = grp; g_nb++;
  }

void OrganizarBotoes()
  {
   g_W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int splitX = (int)MathRound(g_W * (ClampVal(InpLarguraEsqPct, 25.0, 75.0) / 100.0));
   int bh = MathMax(18, (int)MathRound(20 * g_HScale));
   int fs = MathMax(7, (int)MathRound(8 * g_UIScale));

   int xE = 8, yE = 6, maxE = MathMax(150, splitX - 8);
   int xD = splitX + 8, yD = 6, maxD = MathMax(splitX + 200, g_W - 8);

   for(int i = 0; i < g_nb; i++)
     {
      string o = P + g_bn[i];
      if(!g_GrpOn[g_bg[i]]) { ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_NO_PERIODS); continue; }
      ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);
      ObjectSetInteger(0, o, OBJPROP_BACK, false);
      int bw = MathMax(24, (int)MathRound(g_bw[i] * g_UIScale));

      if(g_bg[i] == 0)
        {
         if(xE + bw > maxE && xE > 8) { xE = 8; yE += bh + 2; }
         ObjectSetInteger(0, o, OBJPROP_XDISTANCE, xE); ObjectSetInteger(0, o, OBJPROP_YDISTANCE, yE);
         ObjectSetInteger(0, o, OBJPROP_XSIZE, bw); ObjectSetInteger(0, o, OBJPROP_YSIZE, bh);
         ObjectSetInteger(0, o, OBJPROP_FONTSIZE, fs);
         xE += bw + 2;
        }
      else
        {
         if(xD + bw > maxD && xD > splitX + 8) { xD = splitX + 8; yD += bh + 2; }
         ObjectSetInteger(0, o, OBJPROP_XDISTANCE, xD); ObjectSetInteger(0, o, OBJPROP_YDISTANCE, yD);
         ObjectSetInteger(0, o, OBJPROP_XSIZE, bw); ObjectSetInteger(0, o, OBJPROP_YSIZE, bh);
         ObjectSetInteger(0, o, OBJPROP_FONTSIZE, fs);
         xD += bw + 2;
        }
     }
   g_PainelTopY = yD + bh + 4;
  }

void CriarPainel()
  {
   g_nb = 0;
   // Grupo 0: Botoes da Janela Esquerda (Fractal)
   AddBtn(0, "E_TF", 68, "TF: M5"); AddBtn(0, "E_TFM", 32, "TF-"); AddBtn(0, "E_TFP", 32, "TF+");
   AddBtn(0, "E_QM", 26, "-"); AddBtn(0, "E_QV", 28, "5"); AddBtn(0, "E_QP", 26, "+");
   AddBtn(0, "E_OL", 26, "<"); AddBtn(0, "E_AT", 50, "ATUAL"); AddBtn(0, "E_OR", 26, ">");
   AddBtn(0, "E_MAC", 104, "MACRO: CHEIO");
   AddBtn(0, "E_PAV", 70, "PAVIO: ON");
   AddBtn(0, "E_S10", 60, "S10: ON");
   AddBtn(0, "E_YM", 28, "Y-"); AddBtn(0, "E_YP", 28, "Y+");

   // Grupo 1: Direita Topo
   AddBtn(1, "BTN_G2", 36, "VIS"); AddBtn(1, "BTN_G3", 38, "MOD"); AddBtn(1, "BTN_G4", 36, "PAR"); AddBtn(1, "BTN_G5", 36, "ORD");
   AddBtn(1, "BTN_AUTO", 72, "AUTO: ON");
   AddBtn(1, "BTN_ARM", 88, "GRID ARMADO");
   AddBtn(1, "BTN_D5", 50, "DISP 5"); AddBtn(1, "BTN_D10", 56, "DISP 10");
   AddBtn(1, "BTN_S5", 50, "SELL 5"); AddBtn(1, "BTN_DS10", 56, "SELL 10");
   AddBtn(1, "BTN_FECHAR", 82, "FECHAR TUDO");

   // Grupo 2: Visual, Contorno, Cores, Fonte (F-/F+) e Controles do 10s
   AddBtn(2, "BTN_CONT", 94, "CONTORNO: ON");
   AddBtn(2, "BTN_BG", 92, "FUNDO: AZUL");
   AddBtn(2, "BTN_FM", 28, "F-"); AddBtn(2, "BTN_FV", 60, "FONTE 10"); AddBtn(2, "BTN_FP", 28, "F+");
   AddBtn(2, "BTN_TM", 38, "TAM-"); AddBtn(2, "BTN_TP", 38, "TAM+");
   AddBtn(2, "BTN_10HA", 72, "10s HA: ON"); AddBtn(2, "BTN_10ST", 72, "10s SETAS");

   // Grupo 3: Modulos
   AddBtn(3, "BTN_UT", 56, "UT: ON"); AddBtn(3, "BTN_HMA", 60, "HMA: ON");
   AddBtn(3, "BTN_ORB", 60, "ORB: ON"); AddBtn(3, "BTN_SR", 56, "S/R: ON");
   AddBtn(3, "BTN_MAS", 76, "STOP MA: ON"); AddBtn(3, "BTN_STP", 68, "ALVO INT"); AddBtn(3, "BTN_STS", 68, "STOP INT");

   // Grupo 4: Parametros
   AddBtn(4, "BTN_LM", 24, "L-"); AddBtn(4, "BTN_LV", 66, "LOTE 0.01"); AddBtn(4, "BTN_LP", 24, "L+");
   AddBtn(4, "BTN_AM", 24, "$-"); AddBtn(4, "BTN_AV", 60, "ALVO $5"); AddBtn(4, "BTN_AP", 24, "$+");
   AddBtn(4, "BTN_DM", 24, "D-"); AddBtn(4, "BTN_DV", 64, "DIST 300"); AddBtn(4, "BTN_DP", 24, "D+");
   AddBtn(4, "BTN_NM", 24, "N-"); AddBtn(4, "BTN_NV", 54, "GRID 5"); AddBtn(4, "BTN_NP", 24, "N+");
   AddBtn(4, "BTN_GM", 24, "G-"); AddBtn(4, "BTN_GV", 70, "PASSO 200"); AddBtn(4, "BTN_GP", 24, "G+");

   // Grupo 5: Ordens & Gestao
   AddBtn(5, "BTN_BUY", 58, "BUY MKT"); AddBtn(5, "BTN_SELL", 60, "SELL MKT");
   AddBtn(5, "BTN_BLMT", 60, "BUY LMT"); AddBtn(5, "BTN_SLMT", 60, "SELL LMT");
   AddBtn(5, "BTN_BSTP", 60, "BUY STP"); AddBtn(5, "BTN_SSTP", 60, "SELL STP");
   AddBtn(5, "BTN_BSTL", 60, "BUY STL"); AddBtn(5, "BTN_SSTL", 60, "SELL STL");
   AddBtn(5, "BTN_GBUY", 64, "GRID BUY"); AddBtn(5, "BTN_GSELL", 64, "GRID SELL");
   AddBtn(5, "BTN_GTIPO", 66, "GRID: LMT");
   AddBtn(5, "BTN_RBUY", 60, "RAJ BUY"); AddBtn(5, "BTN_RSELL", 60, "RAJ SELL");
   AddBtn(5, "BTN_CANC", 88, "CANCELAR PEND");
   AddBtn(5, "BTN_FBUY", 74, "FECHAR BUY"); AddBtn(5, "BTN_FSELL", 76, "FECHAR SELL");
   AddBtn(5, "BTN_FLUC", 82, "FECHAR LUCRO"); AddBtn(5, "BTN_FPREJ", 80, "FECHAR PREJ.");
   AddBtn(5, "BTN_BE", 36, "BE"); AddBtn(5, "BTN_TRL", 66, "TRAIL: OFF"); AddBtn(5, "BTN_REV", 66, "REVERTER");
   AtualizarTextos();
  }

void SetBtn(const string nome, const string txt, const color bg) { ObjectSetString(0, P + nome, OBJPROP_TEXT, txt); ObjectSetInteger(0, P + nome, OBJPROP_BGCOLOR, bg); }

void AtualizarTextos()
  {
   color on = C'25,115,60', off = C'65,70,78';
   SetBtn("E_TF", "TF: " + TFName(g_MacroTF), on);
   SetBtn("E_QV", IntegerToString(g_QtdMacro), C'35,39,46');
   SetBtn("E_AT", "ATUAL", g_OffsetMacro == 0 ? on : off);
   SetBtn("E_MAC", g_MacroCheio ? "MACRO: CHEIO" : "MACRO: CONTORNO", C'130,60,160');
   SetBtn("E_PAV", g_MacroPavio ? "PAVIO: ON" : "PAVIO: OFF", g_MacroPavio ? on : off);
   SetBtn("E_S10", g_MacroS10 ? "S10: ON" : "S10: OFF", g_MacroS10 ? C'180,120,20' : off);

   SetBtn("BTN_G2", "VIS", g_GrpOn[2] ? C'0,105,180' : off);
   SetBtn("BTN_G3", "MOD", g_GrpOn[3] ? C'0,105,180' : off);
   SetBtn("BTN_G4", "PAR", g_GrpOn[4] ? C'0,105,180' : off);
   SetBtn("BTN_G5", "ORD", g_GrpOn[5] ? C'0,105,180' : off);
   SetBtn("BTN_AUTO", g_AutoTrade ? "AUTO: ON" : "AUTO: OFF", g_AutoTrade ? C'22,140,65' : C'170,40,40');
   SetBtn("BTN_ARM", g_GridArmado ? "GRID ARMADO" : "ARMAR GRID", g_GridArmado ? on : C'180,110,0');
   SetBtn("BTN_D5", "DISP 5", C'22,120,60');
   SetBtn("BTN_D10", "DISP 10", C'22,120,60');
   SetBtn("BTN_S5", "SELL 5", C'170,40,40');
   SetBtn("BTN_DS10", "SELL 10", C'170,40,40');
   SetBtn("BTN_FECHAR", "FECHAR TUDO", C'150,40,40');

   SetBtn("BTN_CONT", g_Contorno ? "CONTORNO: ON" : "CONTORNO: OFF", g_Contorno ? on : off);
   SetBtn("BTN_BG", (g_BgIdx == 0) ? "FUNDO: AZUL" : (g_BgIdx == 1 ? "FUNDO: PRETO" : "FUNDO: TRANSP"), C'60,60,100');
   SetBtn("BTN_FV", "FONTE " + IntegerToString(g_FontPainel), C'35,39,46');
   SetBtn("BTN_10HA", g_10sHA ? "10s HA: ON" : "10s HA: OFF", g_10sHA ? C'130,60,160' : off);
   SetBtn("BTN_10ST", g_10sSetas ? "10s SETAS" : "10s S/SET", g_10sSetas ? on : off);

   SetBtn("BTN_UT", g_UseUT ? "UT: ON" : "UT: OFF", g_UseUT ? on : off);
   SetBtn("BTN_HMA", g_UseHMA ? "HMA: ON" : "HMA: OFF", g_UseHMA ? on : off);
   SetBtn("BTN_ORB", g_UseORB ? "ORB: ON" : "ORB: OFF", g_UseORB ? on : off);
   SetBtn("BTN_SR", g_UseSR ? "S/R: ON" : "S/R: OFF", g_UseSR ? on : off);
   SetBtn("BTN_MAS", g_UseMAStop ? "STOP MA: ON" : "STOP MA: OFF", g_UseMAStop ? on : off);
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
   if(b == "E_TFM") g_MacroTF = NextTF(g_MacroTF, -1);
   else if(b == "E_TFP") g_MacroTF = NextTF(g_MacroTF, +1);
   else if(b == "E_QM") g_QtdMacro = MathMax(2, g_QtdMacro - 1);
   else if(b == "E_QP") g_QtdMacro = MathMin(20, g_QtdMacro + 1);
   else if(b == "E_OL") g_OffsetMacro++;
   else if(b == "E_AT") g_OffsetMacro = 0;
   else if(b == "E_OR") g_OffsetMacro = MathMax(0, g_OffsetMacro - 1);
   else if(b == "E_MAC") g_MacroCheio = !g_MacroCheio;
   else if(b == "E_PAV") g_MacroPavio = !g_MacroPavio;
   else if(b == "E_S10") g_MacroS10 = !g_MacroS10;
   else if(b == "E_YP") g_ZoomEsq = MathMin(10.0, g_ZoomEsq * 1.2);
   else if(b == "E_YM") g_ZoomEsq = MathMax(0.5, g_ZoomEsq / 1.2);

   else if(b == "BTN_G2") g_GrpOn[2] = !g_GrpOn[2];
   else if(b == "BTN_G3") g_GrpOn[3] = !g_GrpOn[3];
   else if(b == "BTN_G4") g_GrpOn[4] = !g_GrpOn[4];
   else if(b == "BTN_G5") g_GrpOn[5] = !g_GrpOn[5];
   else if(b == "BTN_AUTO") { g_AutoTrade = !g_AutoTrade; g_StatusAuto = g_AutoTrade ? "AUTO ATIVADO" : "AUTO DESLIGADO"; }
   else if(b == "BTN_ARM") g_GridArmado = !g_GridArmado;
   else if(b == "BTN_D5") DisparoManual(true, 5);
   else if(b == "BTN_D10") DisparoManual(true, 10);
   else if(b == "BTN_S5") DisparoManual(false, 5);
   else if(b == "BTN_DS10") DisparoManual(false, 10);
   else if(b == "BTN_FECHAR") FecharTudo();

   else if(b == "BTN_CONT") g_Contorno = !g_Contorno;
   else if(b == "BTN_BG") g_BgIdx = (g_BgIdx + 1) % 3;
   else if(b == "BTN_FP") g_FontPainel = MathMin(18, g_FontPainel + 1);
   else if(b == "BTN_FM") g_FontPainel = MathMax(8, g_FontPainel - 1);
   else if(b == "BTN_TP") g_UIScale = MathMin(1.25, g_UIScale + 0.05);
   else if(b == "BTN_TM") g_UIScale = MathMax(0.75, g_UIScale - 0.05);
   else if(b == "BTN_10HA") g_10sHA = !g_10sHA;
   else if(b == "BTN_10ST") g_10sSetas = !g_10sSetas;

   else if(b == "BTN_UT") { g_UseUT = !g_UseUT; CalcVotos(); }
   else if(b == "BTN_HMA") { g_UseHMA = !g_UseHMA; CalcVotos(); }
   else if(b == "BTN_ORB") { g_UseORB = !g_UseORB; CalcVotos(); }
   else if(b == "BTN_SR") { g_UseSR = !g_UseSR; CalcVotos(); }
   else if(b == "BTN_MAS") { g_UseMAStop = !g_UseMAStop; CalcVotos(); }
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

   else if(b == "BTN_BUY") EnviarMercado(true, NormLot(g_Lote), "MANUAL BUY");
   else if(b == "BTN_SELL") EnviarMercado(false, NormLot(g_Lote), "MANUAL SELL");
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

void VerificarCliquesTestador()
  {
   for(int i = 0; i < g_nb; i++)
     {
      string obj = P + g_bn[i];
      if(ObjectGetInteger(0, obj, OBJPROP_STATE))
        {
         ObjectSetInteger(0, obj, OBJPROP_STATE, false);
         TratarBotao(g_bn[i]);
         AtualizarTextos();
         DesenharTudo();
         ChartRedraw();
        }
     }
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE) { AtualizarTextos(); DesenharTudo(); }
   else if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(StringFind(sparam, P) != 0) return;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      TratarBotao(StringSubstr(sparam, StringLen(P)));
      AtualizarTextos(); DesenharTudo(); ChartRedraw();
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
   g_AutoTrade  = InpAuto;
   g_10sHA      = Inp10sHeikenAshi;
   g_10sSetas   = Inp10sSetasUT;
   g_Lote = NormLot(InpLote); g_AlvoUSD = InpAlvoUSD; g_DistPend = InpDistPend; g_GridN = InpGridN; g_GridDist = InpGridDist;

   for(int i = 0; i < 6; i++) g_GrpOn[i] = true;

   ChartSetInteger(0, CHART_MODE, CHART_LINE);
   ChartSetInteger(0, CHART_COLOR_CHART_LINE, clrNONE);
   ChartSetInteger(0, CHART_SHOW_GRID, false);
   ChartSetInteger(0, CHART_FOREGROUND, false);

   DesenharTudo();
   CriarPainel();
   CalcAll();
   g_lastBar = iTime(_Symbol, _Period, 0);
   EventSetMillisecondTimer(350);
   DesenharTudo();
   ChartRedraw();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   Cv.Destroy();
   ObjectsDeleteAll(0, P);
   ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
   ChartRedraw();
  }

void OnTick()
  {
   VerificarCliquesTestador();
   datetime b0 = iTime(_Symbol, _Period, 0);
   if(b0 != g_lastBar)
     {
      g_lastBar = b0;
      CalcAll();
     }
   CalcForca();
   CalcVotos();
   Automacao();
   ProtegerMetaManual();
   if(g_TrailOn) TrailingTodas();
   if(MQLInfoInteger(MQL_TESTER)) { DesenharTudo(); ChartRedraw(); }
  }

void OnTimer()
  {
   VerificarCliquesTestador();
   CalcForca(); CalcVotos();
   Automacao();
   ProtegerMetaManual();
   DesenharTudo();
   ChartRedraw();
  }
//+------------------------------------------------------------------+