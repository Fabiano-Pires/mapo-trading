//+------------------------------------------------------------------+
//|                                        MATRIOSHKA_V7.7_FINAL.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                          MATRIOSHKA_V7_FINAL.mq5 |
//|           Boneca Russa Matrioshka PRO - Fabiano Correia Monteiro |
//|     Robô Semi-HFT 10s + Votação Limpa + Disparo Rápido Rearmável |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka PRO - Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "7.10"
#property description "Matrioshka fractal + automacao por votacao (UT/HMA/AI_MA/S10/Forca/Camadas/SR/ORB) + disparo HFT"

#include <Canvas\Canvas.mqh>
#include <Trade\Trade.mqh>
#include <Impulso10s.mqh>

//--- LICENCA ---------------------------------------------------------
#define LIC_EXPIRA   D'2027.01.01 00:00'
#define LIC_HASH     177697
#define EXT_N        3
#define NBTN_MAX     120
#define NVOTOS       16
#define NGD          30

enum ENUM_BG_MODE  { BG_CHART = 0, BG_CUSTOM = 1, BG_TRANSP = 2 };
enum ENUM_EXT_MODE { EXT_OFF = 0, EXT_GATILHO = 1, EXT_CONFIRMA = 2 };

input group "=== AUTO-MONTAGEM DAS 4 JANELAS ==="
input bool   InpAutoMontar4Telas   = true;       // Abrir e montar os outros 3 graficos ao iniciar
input ENUM_TIMEFRAMES InpTF_Tela1  = PERIOD_H1;  // Janela 1 (Macro)
input ENUM_TIMEFRAMES InpTF_Tela2  = PERIOD_M1;  // Janela 2 (Micro + S10)
input ENUM_TIMEFRAMES InpTF_Tela4  = PERIOD_M5;  // Janela 4 (Setas PRO V4 + Heiken Ashi)

//--- INPUTS DE IDENTIDADE E LICENCA
input group "=== LICENCA E IDENTIDADE ==="
input string   InpNomeAutor        = "Fabiano Correia Pires Monteiro";
input datetime InpDataExpira       = D'2027.01.01 00:00';
input string   InpLogin            = "";
input string   InpSenha            = "";
input long     InpContaPermitida   = 0;

//--- INPUTS DA GESTAO FINANCEIRA (DOLARES)
input group "=== GESTAO DE RISCO EM DOLARES ==="
input ulong    InpMagic            = 20260101;
input double   InpLoteFixo         = 0.01;
input double   InpTrailStart       = 0.75;
input double   InpTrailStep        = 1.25;
input double   InpTrailStepLock    = 1.75;

input group "=== GESTAO EM DOLARES (AUTOMATICA) ==="
input bool     InpTrailUSDAtivo    = true;
input double   InpTrailStartUSD    = 0.75;
input double   InpTrailStepUSD     = 1.25;
input double   InpMetaUSD          = 5.00;

//--- INPUTS DA VOTACAO (CENTRAL DE CONSENSO)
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
input int      InpPesoExtras       = 1;
input int      InpSpreadMaxPts     = 0;
input double   InpMetaDiaUSD       = 0.0;
input double   InpPerdaDiaUSD      = 0.0;

//--- OPERACAO & SEMI-HFT
input group "=== OPERACAO & SEMI-HFT ==="
input double   InpLote             = 0.01;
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
input bool     InpGrafPrincipal    = false;      // Desligado para manter janela limpa
input bool     InpModoManual       = true;       // Modo Semi-HFT: voce dispara, robo protege
input double   InpMetaDisparoUSD   = 3.0;        // Meta minima da rajada HFT (US$)
input bool     InpDeixarLucroCorrer= true;
input double   InpTravaLucroUSD    = 1.0;        // Recuo maximo apos bater a meta (US$)

input group "=== AUTOMACAO ==="
input bool     InpAuto             = false;
input int      InpMaxPos           = 1;
input double   InpVolMin           = 0.8;
input double   InpForcaMin         = 55.0;
input int      InpBiasMin          = 1;

input group "=== UT BOT + HULL + ORB ==="
input bool     InpUsarUT           = true;
input double   InpUtKey            = 3.0;
input int      InpUtAtr            = 1;
input bool     InpUsarHA           = false;
input bool     InpFiltroHMA        = true;
input int      InpHmaPeriodo       = 31;
input bool     InpMostrarORB       = true;
input string   InpOrbSessao        = "1010-1015";

input group "=== STOP AI_MA ==="
input bool     InpMostrarMAStop    = true;
input int      InpMaLen            = 14;
input double   InpMaGapAtr         = 0.10;

input group "=== SUPORTE/RESISTENCIA ADAPTATIVO ==="
input bool     InpMostrarSR        = true;
input int      InpSRLookback       = 1200;
input int      InpSRPivot          = 3;
input int      InpSRAtr            = 14;
input double   InpSRWidthATR       = 0.18;
input double   InpSRMergeATR       = 0.35;
input int      InpSRReactionBars   = 8;
input int      InpSRMaxZones       = 3;
input int      InpSRMinTouches     = 2;
input uchar    InpSROpac           = 60;
input color    InpSRColSup         = clrMediumSeaGreen;
input color    InpSRColRes         = clrIndianRed;

input group "=== RADAR DE FORCA / RELOGIO ==="
input bool     InpMostrarHUD       = false;      // Desligado na janela de execucao para nao sobrepor
input int      InpPeriodoATR       = 14;
input double   InpInerciaATR       = 0.30;
input int      InpMediaVol         = 25;

input group "=== INDICADORES EXTRAS (iCustom) ==="
input int           InpExtJanela   = 3;
input ENUM_EXT_MODE InpExt1Modo    = EXT_OFF;
input string        InpExt1Path    = "";
input int           InpExt1BufC    = 0;
input int           InpExt1BufV    = 1;
input ENUM_EXT_MODE InpExt2Modo    = EXT_OFF;
input string        InpExt2Path    = "";
input int           InpExt2BufC    = 0;
input int           InpExt2BufV    = 1;
input ENUM_EXT_MODE InpExt3Modo    = EXT_OFF;
input string        InpExt3Path    = "";
input int           InpExt3BufC    = 0;
input int           InpExt3BufV    = 1;

input group "=== MICRO TENDENCIA 10 SEGUNDOS (HFT) ==="
input bool     InpUsarS10          = true;
input int      InpS10MinCandles    = 3;
input int      InpS10EmaRapida     = 9;
input int      InpS10EmaLenta      = 21;

input group "=== TIMEFRAMES & PAINEL ==="
input bool            InpAutoTF           = true;
input bool            InpIncluirTFGrafico = false;
input ENUM_TIMEFRAMES InpManualMacro      = PERIOD_H1;
input int             InpQtdPrincipal     = 5;
input bool            InpMacroPreenchido  = false;
input bool            InpMostrarPavios    = true;
input uchar           InpOpacidadeCheio   = 255;
input bool            InpMostrarS10       = false;
input int             InpFonteLegenda     = 12;
input int             InpFonteData        = 10;
input double          InpPassoZoomY       = 1.25;
input int             InpAlturaPct        = 28;        // Compacto para janela menor da direita
input int             InpLarguraPct       = 100;

input group "=== FUNDO & CORES ==="
input ENUM_BG_MODE InpBgMode         = BG_TRANSP;
input color        InpCorFundo       = clrBlack;
input uchar        InpFundoOpacidade = 255;
input color        InpCorTexto       = clrNONE;
input color        InpCorBordaCheio  = clrBlack;
input bool         InpDesenharAtras  = false;
input color        InpMacroAlta      = C'22,163,74';
input color        InpMacroBaixa     = C'220,38,38';
input color        InpSub1Alta       = C'16,120,55';
input color        InpSub1Baixa      = C'185,28,28';
input color        InpSub2Alta       = C'2,132,199';
input color        InpSub2Baixa      = C'217,119,6';
input color        InpMicroAlta      = C'14,165,233';
input color        InpMicroBaixa     = C'234,179,8';

input group "=== FEED PARA O HTML (TV) ==="
input bool     InpFeed             = true;
input string   InpFeedArquivo      = "matrioshka_feed.json";

//--- ESTADO GERAL ----------------------------------------------------
CCanvas  ExtCanvas;
CTrade   trade;
string   P = "BR5_";
bool     g_CanvasOk = false, g_LicOk = false;
string   g_LicMsg   = "";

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
bool     g_MacroCheio = false, g_ShowPavios = true, g_ShowS10 = false;
ENUM_BG_MODE g_BgMode = BG_TRANSP;
bool     g_dirty = true;
double   g_ZoomY = 1.0;
int      g_TopY = 60, g_BotMargin = 30;
int      g_FontAdj = 0, g_FooterFontSize = 8;
bool     g_ShowFooter = true;

int      g_W = 0, g_H = 0, g_CvX = 0, g_CvY = 0, g_CvW = 0, g_CvH = 0;
double   g_UIScale = 1.0;
int      g_BtnH = 22, g_BtnGap = 3, g_BtnFont = 8;
int      g_WPct = 100, g_HPct = 28;
int      g_CandleX1[], g_CandleX2[];

string   g_bn[NBTN_MAX];
int      g_bw[NBTN_MAX], g_bg[NBTN_MAX], g_nb = 0;
bool     g_GrpOn[5];

bool     g_AutoTrade = false, g_ManualLock = false, g_MetaAtingida = false, g_GridArmado = true;
double   g_PicoLucroUSD = 0.0;
bool     g_UseUT = true, g_UseHMA = true, g_UseORB = true, g_UseSR = true, g_UseMAStop = true;
bool     g_UseHUD = false, g_UseHA = false, g_SmartTP = true, g_SmartSL = true;

double   g_Lote = 0.01, g_AlvoUSD = 5.0;
int      g_DistPend = 300, g_GridN = 5, g_GridDist = 200;
bool     g_GridStop = false;

double   g_trail = 0, g_hma = 0, g_orbH = 0, g_orbL = 0, g_aimaStop = 0, g_atrNow = 0;
int      g_utPos = 0, g_aimaDir = 0;
bool     g_hmaUp = false, g_sigBuy = false, g_sigSell = false;
datetime g_sigT[];
int      g_sigD[];
double   g_sigP[];
int      g_bias = 0;
datetime g_lastBar = 0, g_lastTradeBar = 0;

double   g_fC = 50, g_fV = 50, g_vol = 1.0; string g_cls = "ANALISANDO"; color g_clsCor = clrSilver;
double   g_cfC = 50, g_cfV = 50, g_cvol = 1.0;

int      g_vBuy = 0, g_vSell = 0, g_vN = 0;
string   g_vNome[NVOTOS];
int      g_vVal[NVOTOS];
string   g_vDecisao = "AGUARDA";

ulong    g_gdTk[NGD];
bool     g_gdMeta[NGD];
int      g_gdN = 0;

struct PriceZone { double center, half_width, rej_sum; int touches; datetime newest, oldest; double score; };
PriceZone g_zones[];
double   g_srC[], g_srHW[], g_srScore[];
bool     g_srSup[];
int      g_srT[], g_srN = 0;

int      g_extH[EXT_N];
bool     g_extTB[EXT_N], g_extTS[EXT_N], g_extCB[EXT_N], g_extCS[EXT_N];
int      g_tick = 0;
bool     g_ShowGraf = false, g_ScaleLvl = true, g_TrailOn = false;

#define  NG 200
datetime g_aT[];
double   g_aTrail[], g_aHma[], g_aMa[];
bool     g_aUp[];
int      g_aPos[], g_aN = 0;

//+------------------------------------------------------------------+
//| LICENCA                                                          |
//+------------------------------------------------------------------+
ulong HashStr(const string s)
  {
   ulong h = 5381;
   for(int i = 0; i < StringLen(s); i++)
      h = h * 33 + (ulong)StringGetCharacter(s, i);
   return h;
  }

bool VerificarLicenca(string &msg)
  {
   if(TimeCurrent() >= LIC_EXPIRA) { msg = "Licenca EXPIRADA (01/01/2027)"; return false; }
   if(InpContaPermitida > 0 && AccountInfoInteger(ACCOUNT_LOGIN) != InpContaPermitida)
     { msg = "Conta MT5 nao autorizada"; return false; }
   ulong h = HashStr(InpLogin + "|" + InpSenha);
   if(LIC_HASH == 0) { msg = "Licenca (modo dev)"; return true; }
   if(h != (ulong)LIC_HASH) { msg = "Login/senha invalidos"; return false; }
   msg = "Licenca OK ate 01/01/2027";
   return true;
  }

string TFName(const ENUM_TIMEFRAMES tf)
  {
   string s = EnumToString(tf);
   StringReplace(s, "PERIOD_", "");
   return s;
  }

int IndiceBase(const ENUM_TIMEFRAMES tf)
  {
   for(int i = 0; i < ArraySize(g_Base); i++)
      if(g_Base[i] == tf) return i;
   return -1;
  }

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
   int nb = ArraySize(g_Base);
   g_LN = 0;
   if(g_Auto)
     {
      int s = PeriodSeconds(_Period), im = nb - 1;
      for(int i = 0; i < nb; i++) if(PeriodSeconds(g_Base[i]) > s) { im = i; break; }
      g_LTF[g_LN++] = g_Base[im];
      if(InpIncluirTFGrafico && s < PeriodSeconds(g_Base[im])) g_LTF[g_LN++] = _Period;
      int cnt = 0;
      for(int i = nb - 1; i >= 0 && cnt < 2 && g_LN < 4; i--)
         if(PeriodSeconds(g_Base[i]) < s) { g_LTF[g_LN++] = g_Base[i]; cnt++; }
     }
   else
     {
      int im = IndiceBase(g_ManualTF);
      if(im < 0) im = 3;
      g_LTF[g_LN++] = g_Base[im];
      for(int i = im - 1; i >= 0 && g_LN < 4; i--) g_LTF[g_LN++] = g_Base[i];
     }
  }

double DistMoney(const double lot, const double usd)
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0 || ts <= 0 || lot <= 0) return 0;
   return usd / (lot * tv) * ts;
  }

double NormLot(double l)
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(st <= 0) st = 0.01;
   l = MathFloor(l / st + 1e-9) * st;
   return NormalizeDouble(MathMax(mn, MathMin(mx, l)), 8);
  }

double WmaOf(const double &a[], const int t, const int len)
  {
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
   int dash = StringFind(text, "-");
   if(dash <= 0) return false;
   string s1 = StringSubstr(text, 0, dash), s2 = StringSubstr(text, dash + 1);
   StringTrimLeft(s1); StringTrimRight(s1); StringTrimLeft(s2); StringTrimRight(s2);
   a = ParseHHMM(s1); b = ParseHHMM(s2);
   return (a >= 0 && b >= 0);
  }

bool InSessao(const datetime when, const int a, const int b)
  {
   MqlDateTime dt; TimeToStruct(when, dt);
   int m = dt.hour * 60 + dt.min;
   return (a <= b) ? (m >= a && m < b) : (m >= a || m < b);
  }

void CalcSignals()
  {
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, _Period, 0, 700, r);
   if(n < InpHmaPeriodo + 50) return;

   double src[], atr[], trail[], diff[], hma[], rma[], atr14[]; int pos[];
   ArrayResize(src, n); ArrayResize(atr, n); ArrayResize(trail, n);
   ArrayResize(diff, n); ArrayResize(hma, n); ArrayResize(pos, n);
   ArrayResize(rma, n); ArrayResize(atr14, n);

   int half = (int)MathRound(InpHmaPeriodo / 2.0);
   int sqn  = (int)MathRound(MathSqrt((double)InpHmaPeriodo));
   int hmaStart = InpHmaPeriodo - 1 + sqn - 1;
   int atrP = MathMax(1, InpUtAtr);
   double alpha = 1.0 / MathMax(1, InpMaLen);
   double haO = 0, haC = 0;

   for(int t = 0; t < n; t++)
     {
      if(g_UseHA)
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

   ArrayResize(g_sigT, 0); ArrayResize(g_sigD, 0); ArrayResize(g_sigP, 0);
   g_sigBuy = false; g_sigSell = false;
   for(int i = MathMax(1, n - 400); i <= c; i++)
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
   if(n < InpSRAtr + InpSRPivot * 2 + 10) return;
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
   if(n < InpMediaVol + sh + 1) return;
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

void ExtCfg(const int i, ENUM_EXT_MODE &m, string &p, int &bc, int &bv)
  {
   if(i == 0) { m = InpExt1Modo; p = InpExt1Path; bc = InpExt1BufC; bv = InpExt1BufV; }
   else if(i == 1) { m = InpExt2Modo; p = InpExt2Path; bc = InpExt2BufC; bv = InpExt2BufV; }
   else { m = InpExt3Modo; p = InpExt3Path; bc = InpExt3BufC; bv = InpExt3BufV; }
  }

bool ExtVal(const double v) { return (v != EMPTY_VALUE && v != 0.0 && MathAbs(v) < 1.0e10); }

void InitExtras()
  {
   for(int i = 0; i < EXT_N; i++)
     {
      g_extH[i] = INVALID_HANDLE; ENUM_EXT_MODE m; string p; int bc, bv; ExtCfg(i, m, p, bc, bv);
      if(m != EXT_OFF && p != "") g_extH[i] = iCustom(_Symbol, _Period, p);
     }
  }

void CalcExtras()
  {
   int w = MathMax(1, InpExtJanela);
   for(int i = 0; i < EXT_N; i++)
     {
      g_extTB[i] = g_extTS[i] = g_extCB[i] = g_extCS[i] = false;
      if(g_extH[i] == INVALID_HANDLE) continue;
      ENUM_EXT_MODE m; string p; int bc, bv; ExtCfg(i, m, p, bc, bv); double b[]; ArraySetAsSeries(b, true);
      if(CopyBuffer(g_extH[i], bc, 1, w, b) == w) { g_extTB[i] = ExtVal(b[0]); for(int j = 0; j < w; j++) if(ExtVal(b[j])) g_extCB[i] = true; }
      if(CopyBuffer(g_extH[i], bv, 1, w, b) == w) { g_extTS[i] = ExtVal(b[0]); for(int j = 0; j < w; j++) if(ExtVal(b[j])) g_extCS[i] = true; }
     }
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
   if(!g_LicOk) return false;
   double entry = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID), sl, tp;
   if(!CalcSLTP(buy, entry, lot, sl, tp, automatico)) return false;
   return buy ? trade.Buy(lot, _Symbol, 0, sl, tp, cmt) : trade.Sell(lot, _Symbol, 0, sl, tp, cmt);
  }

bool EnviarPendente(const ENUM_ORDER_TYPE type, const double lot, const double price, const double limitPrice, const string cmt)
  {
   if(!g_LicOk) return false;
   bool buy = (type == ORDER_TYPE_BUY_LIMIT || type == ORDER_TYPE_BUY_STOP || type == ORDER_TYPE_BUY_STOP_LIMIT);
   double entry = (type == ORDER_TYPE_BUY_STOP_LIMIT || type == ORDER_TYPE_SELL_STOP_LIMIT) ? limitPrice : price, sl, tp;
   if(!CalcSLTP(buy, entry, lot, sl, tp, false)) return false;
   if(type == ORDER_TYPE_BUY_LIMIT) return trade.BuyLimit(lot, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   if(type == ORDER_TYPE_BUY_STOP) return trade.BuyStop(lot, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   if(type == ORDER_TYPE_SELL_LIMIT) return trade.SellLimit(lot, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   if(type == ORDER_TYPE_SELL_STOP) return trade.SellStop(lot, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   return trade.OrderOpen(_Symbol, type, lot, limitPrice, price, sl, tp, ORDER_TIME_GTC, 0, cmt);
  }

void OrdemPendenteManual(const bool buy, const int tipo)
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double d = g_DistPend * _Point, off = InpOffsetStopLimit * _Point, lot = NormLot(g_Lote);
   if(tipo == 0) EnviarPendente(buy ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_SELL_LIMIT, lot, NormalizeDouble(buy ? ask - d : bid + d, _Digits), 0, "LIMIT");
   else if(tipo == 1) EnviarPendente(buy ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP, lot, NormalizeDouble(buy ? ask + d : bid - d, _Digits), 0, "STOP");
   else { double trig = NormalizeDouble(buy ? ask + d : bid - d, _Digits); double lim = NormalizeDouble(buy ? trig - off : trig + off, _Digits); EnviarPendente(buy ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT, lot, trig, lim, "STOPLIMIT"); }
  }

void GridPendentes(const bool buy)
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), lot = NormLot(g_Lote);
   for(int k = 1; k <= g_GridN; k++)
     {
      double d = g_GridDist * _Point * k;
      if(g_GridStop) EnviarPendente(buy ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP, lot, NormalizeDouble(buy ? ask + d : bid - d, _Digits), 0, "GRID STP " + IntegerToString(k));
      else EnviarPendente(buy ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_SELL_LIMIT, lot, NormalizeDouble(buy ? ask - d : bid + d, _Digits), 0, "GRID LMT " + IntegerToString(k));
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

//--- PROTECAO SEMI-HFT COM REARMAMENTO AUTOMATICO ---------------------
void ProtegerMetaManual()
  {
   if(g_ManualLock) return;
   double meta  = MathMax(0.01, InpMetaDisparoUSD);
   double recuo = MathMax(0.01, InpTravaLucroUSD);
   double lucro = LucroEA();
   if(lucro > g_PicoLucroUSD) g_PicoLucroUSD = lucro;
   if(!g_MetaAtingida && lucro >= meta)
     {
      g_MetaAtingida = true;
      CancelarPendentes();
      Print("META HFT ATINGIDA: $", DoubleToString(meta, 2), ". Lucro protegido.");
     }
   if(!g_MetaAtingida) return;
   double piso = InpDeixarLucroCorrer ? MathMax(meta, g_PicoLucroUSD - recuo) : meta;
   if(lucro < piso)
     {
      FecharTudo();
      CancelarPendentes();
      g_MetaAtingida = false;
      g_PicoLucroUSD = 0.0;
      g_ManualLock   = false;
      Print("LUCRO HFT PROTEGIDO E REARMADO: fechamento em $", DoubleToString(lucro, 2));
     }
  }

void DisparoManual(const bool buy, const int quantidade)
  {
   int n = MathMax(1, MathMin(20, quantidade));
   double lot = NormLot(g_Lote);
   for(int k = 1; k <= n; k++)
      EnviarMercado(buy, lot, "HFT DISPARO " + IntegerToString(k) + "/" + IntegerToString(n), false);
  }

//+------------------------------------------------------------------+
//| CENTRAL DE VOTACAO LIMPA + MICRO 10 SEGUNDOS (S10)               |
//+------------------------------------------------------------------+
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
   int count = Imp10_BuildBars(_Symbol, 10, 50, bars);
   if(count < InpS10EmaLenta + 2) return 0;
   double emaFast[], emaSlow[]; ArrayResize(emaFast, count); ArrayResize(emaSlow, count);
   double alphaFast = 2.0 / (InpS10EmaRapida + 1.0), alphaSlow = 2.0 / (InpS10EmaLenta + 1.0);
   for(int i = 0; i < count; i++)
     {
      if(i == 0) { emaFast[i] = bars[i].close; emaSlow[i] = bars[i].close; }
      else { emaFast[i] = (bars[i].close * alphaFast) + (emaFast[i-1] * (1 - alphaFast)); emaSlow[i] = (bars[i].close * alphaSlow) + (emaSlow[i-1] * (1 - alphaSlow)); }
     }
   int last = count - 1;
   bool chainUp = true, chainDown = true;
   for(int i = last; i > last - InpS10MinCandles; i--)
     {
      if(bars[i].close <= bars[i].open) chainUp = false;
      if(bars[i].close >= bars[i].open) chainDown = false;
     }
   if(chainUp && emaFast[last] > emaSlow[last]) return 1;
   if(chainDown && emaFast[last] < emaSlow[last]) return -1;
   return 0;
  }

void CalcVotos()
  {
   g_vN = 0; g_vBuy = 0; g_vSell = 0;
   double px  = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double atr = (g_atrNow > 0) ? g_atrNow : _Point * 10;

   if(g_UseUT)     AddVoto("UT Bot",  (g_utPos > 0) ? 1 : ((g_utPos < 0) ? -1 : 0), InpPesoUT);
   if(g_UseHMA)    AddVoto("Hull MA", g_hmaUp ? 1 : -1, InpPesoHMA);
   if(g_UseMAStop) AddVoto("AI_MA",   g_aimaDir, InpPesoMA);

   int vS10 = VotoS10();
   if(vS10 != 0)   AddVoto("Micro 10s", vS10, InpPesoS10);

   if(g_UseHUD)    AddVoto("Forca",   (g_cfC >= InpForcaMin) ? 1 : ((g_cfV >= InpForcaMin) ? -1 : 0), InpPesoForca);
   AddVoto("Camadas", (g_bias >= MathMax(1, InpBiasMin)) ? 1 : ((g_bias <= -MathMax(1, InpBiasMin)) ? -1 : 0), InpPesoBias);

   if(g_UseSR)
     {
      int sr = 0;
      for(int z = 0; z < g_srN; z++)
         if(MathAbs(px - g_srC[z]) <= g_srHW[z] + 0.5 * atr) sr += g_srSup[z] ? 1 : -1;
      AddVoto("Suporte/Resist.", (sr > 0) ? 1 : ((sr < 0) ? -1 : 0), InpPesoSR);
     }
   if(g_UseORB && g_orbH > 0)
      AddVoto("ORB", (px > g_orbH) ? 1 : ((px < g_orbL) ? -1 : 0), InpPesoORB);

   for(int i = 0; i < EXT_N; i++)
     {
      if(g_extH[i] == INVALID_HANDLE) continue;
      int v = 0;
      if(g_extCB[i] && !g_extCS[i]) v = 1;
      if(g_extCS[i] && !g_extCB[i]) v = -1;
      AddVoto("Extra " + IntegerToString(i + 1), v, InpPesoExtras);
     }

   g_vDecisao = "AGUARDA";
   if(g_vBuy  >= InpMinVotosCompra && g_vSell <= InpMaxVotosContra && g_vBuy  > g_vSell) g_vDecisao = "COMPRA";
   if(g_vSell >= InpMinVotosVenda  && g_vBuy  <= InpMaxVotosContra && g_vSell > g_vBuy)  g_vDecisao = "VENDA";
  }

double LucroDia()
  {
   MqlDateTime d; TimeToStruct(TimeCurrent(), d); d.hour = 0; d.min = 0; d.sec = 0;
   double t = 0.0;
   if(HistorySelect(StructToTime(d), TimeCurrent() + 60))
      for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
        {
         ulong tk = HistoryDealGetTicket(i);
         if(tk > 0 && HistoryDealGetString(tk, DEAL_SYMBOL) == _Symbol && (ulong)HistoryDealGetInteger(tk, DEAL_MAGIC) == InpMagic)
           {
            long e = HistoryDealGetInteger(tk, DEAL_ENTRY);
            if(e == DEAL_ENTRY_OUT || e == DEAL_ENTRY_INOUT)
               t += HistoryDealGetDouble(tk, DEAL_PROFIT) + HistoryDealGetDouble(tk, DEAL_SWAP) + HistoryDealGetDouble(tk, DEAL_COMMISSION);
           }
        }
   return t + LucroEA();
  }

bool FiltrosGlobaisOk()
  {
   if(InpSpreadMaxPts > 0 && (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / _Point > InpSpreadMaxPts) return false;
   if(InpMetaDiaUSD > 0 || InpPerdaDiaUSD > 0)
     {
      double l = LucroDia();
      if(InpMetaDiaUSD > 0 && l >= InpMetaDiaUSD) return false;
      if(InpPerdaDiaUSD > 0 && l <= -InpPerdaDiaUSD) return false;
     }
   return true;
  }

void Automacao()
  {
   if(!g_AutoTrade || !g_LicOk || !FiltrosGlobaisOk() || ContarPosicoes() >= InpMaxPos) return;
   datetime bar = iTime(_Symbol, _Period, 1);
   if(bar == g_lastTradeBar) return;

   bool bt = false, st = false;
   if(g_UseUT) { bt = g_sigBuy; st = g_sigSell; }
   if(InpGatilhoConsenso) { if(g_vDecisao == "COMPRA") bt = true; if(g_vDecisao == "VENDA") st = true; }
   if(!bt && !st) return;
   g_lastTradeBar = bar;
   if(bt && st) return;

   if(g_cvol >= InpVolMin)
     {
      if(bt && g_vDecisao == "COMPRA") EnviarMercado(true, NormLot(g_Lote), "AUTO COMPRA", true);
      if(st && g_vDecisao == "VENDA")  EnviarMercado(false, NormLot(g_Lote), "AUTO VENDA", true);
     }
  }

int GdIdx(const ulong tk)
  {
   for(int i = 0; i < g_gdN; i++) if(g_gdTk[i] == tk) return i;
   if(g_gdN >= NGD) { for(int i = 1; i < NGD; i++) { g_gdTk[i - 1] = g_gdTk[i]; g_gdMeta[i - 1] = g_gdMeta[i]; } g_gdN = NGD - 1; }
   g_gdTk[g_gdN] = tk; g_gdMeta[g_gdN] = false;
   return g_gdN++;
  }

void GerenciarPosicaoDolar()
  {
   double stopLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      double lucro = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double op = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP), vol = PositionGetDouble(POSITION_VOLUME);
      int gi = GdIdx(tk);

      if(lucro >= InpMetaUSD && !g_gdMeta[gi])
        {
         g_gdMeta[gi] = true; double be = NormalizeDouble(op, _Digits);
         if(isb && (sl == 0 || sl < be) && be < bid - stopLvl && trade.PositionModify(tk, be, tp)) sl = be;
         if(!isb && (sl == 0 || sl > be) && be > ask + stopLvl && trade.PositionModify(tk, be, tp)) sl = be;
        }
      if(lucro < InpTrailStartUSD) continue;
      double dist = DistMoney(vol, g_gdMeta[gi] ? InpTrailStepLock : InpTrailStepUSD);
      if(dist <= 0) continue;
      if(isb) { double ns = NormalizeDouble(bid - dist, _Digits); if((sl == 0 || ns > sl + _Point * 5) && ns < bid - stopLvl) trade.PositionModify(tk, ns, tp); }
      else    { double ns = NormalizeDouble(ask + dist, _Digits); if((sl == 0 || ns < sl - _Point * 5) && ns > ask + stopLvl) trade.PositionModify(tk, ns, tp); }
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
   EnviarMercado(tipo != POSITION_TYPE_BUY, NormLot(g_Lote), "REVERSAO", false);
  }

void CalcAll() { CalcSignals(); CalcSR(); CalcExtras(); CalcBias(); CalcForca(); CalcVotos(); }

//+------------------------------------------------------------------+
//| PAINEL DE BOTOES                                                 |
//+------------------------------------------------------------------+
void CalcGeom()
  {
   g_W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   g_H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(g_W <= 0 || g_H <= 0) return;
   g_CvW = MathMax(220, g_W * g_WPct / 100);
   g_CvH = MathMax(90, g_H * g_HPct / 100);
   g_CvX = 0; g_CvY = 0; // Fixado no topo da janela menor
   g_UIScale = ClampVal((double)g_CvW / 900.0, 0.65, 1.0);
   g_BtnH = MathMax(18, (int)MathRound(22.0 * g_UIScale));
   g_BtnGap = MathMax(2, (int)MathRound(3.0 * g_UIScale));
   g_BtnFont = MathMax(7, (int)MathRound(8.0 * g_UIScale));
  }

void CriarCanvas()
  {
   CalcGeom();
   if(g_W <= 0 || g_H <= 0) return;
   string nm = P + "Canvas";
   if(!g_CanvasOk)
     {
      if(!ExtCanvas.CreateBitmapLabel(nm, g_CvX, g_CvY, g_CvW, g_CvH, COLOR_FORMAT_ARGB_NORMALIZE)) return;
      g_CanvasOk = true;
      ObjectSetInteger(0, nm, OBJPROP_ZORDER, 0);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
     }
   else ExtCanvas.Resize(g_CvW, g_CvH);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, g_CvX);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, g_CvY);
  }

void CriarBotaoObj(const string nome, const int w, const string texto, const string dica)
  {
   string obj = P + nome;
   ObjectCreate(0, obj, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w); ObjectSetInteger(0, obj, OBJPROP_YSIZE, 22);
   ObjectSetString(0, obj, OBJPROP_TEXT, texto); ObjectSetString(0, obj, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, 8); ObjectSetInteger(0, obj, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, C'35,39,46'); ObjectSetInteger(0, obj, OBJPROP_BORDER_COLOR, C'70,75,85');
   ObjectSetInteger(0, obj, OBJPROP_ZORDER, 100); ObjectSetString(0, obj, OBJPROP_TOOLTIP, dica);
  }

void AddBtn(const int grp, const string nome, const int w, const string texto, const string dica)
  {
   if(g_nb >= NBTN_MAX) return;
   CriarBotaoObj(nome, w, texto, dica);
   g_bn[g_nb] = nome; g_bw[g_nb] = w; g_bg[g_nb] = grp; g_nb++;
  }

void AddBr(const int grp) { if(g_nb < NBTN_MAX) { g_bn[g_nb] = "BR"; g_bw[g_nb] = 0; g_bg[g_nb] = grp; g_nb++; } }

void OrganizarBotoes()
  {
   int h = g_BtnH, gap = g_BtnGap, x0 = 8, x = x0, y = 6, maxX = g_CvW - 8;
   for(int i = 0; i < g_nb; i++)
     {
      if(g_bn[i] == "BR") { if(g_GrpOn[g_bg[i]] && x > x0) { x = x0; y += h + gap; } continue; }
      string o = P + g_bn[i];
      if(!g_GrpOn[g_bg[i]]) { ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_NO_PERIODS); continue; }
      ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);
      int bw = MathMax(20, (int)MathRound(g_bw[i] * g_UIScale));
      if(x + bw > maxX && x > x0) { x = x0; y += h + gap; }
      ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, o, OBJPROP_XSIZE, bw); ObjectSetInteger(0, o, OBJPROP_YSIZE, h);
      ObjectSetInteger(0, o, OBJPROP_FONTSIZE, g_BtnFont);
      x += bw + gap;
     }
  }

void CriarPainel()
  {
   g_nb = 0;
   AddBtn(0, "BTN_G2", 42, "MOD", "Modulos");
   AddBtn(0, "BTN_G3", 42, "PAR", "Parametros");
   AddBtn(0, "BTN_G4", 42, "ORD", "Ordens");
   AddBtn(0, "BTN_AUTO", 74, "AUTO: OFF", "Liga/desliga automacao");
   AddBtn(0, "BTN_D5", 58, "DISP 5", "Dispara 5 compras HFT");
   AddBtn(0, "BTN_D10", 62, "DISP 10", "Dispara 10 compras HFT");
   AddBtn(0, "BTN_S5", 58, "SELL 5", "Dispara 5 vendas HFT");
   AddBtn(0, "BTN_DS10", 62, "SELL 10", "Dispara 10 vendas HFT");
   AddBtn(0, "BTN_FECHAR", 82, "FECHAR TUDO", "Fecha todas as posicoes");
   AddBr(0);

   AddBtn(2, "BTN_UT", 60, "UT: ON", "UT Bot");
   AddBtn(2, "BTN_HMA", 64, "HMA: ON", "Hull MA");
   AddBtn(2, "BTN_ORB", 64, "ORB: ON", "ORB");
   AddBtn(2, "BTN_SR", 58, "S/R: ON", "Suporte/Resistencia");
   AddBtn(2, "BTN_MAS", 74, "STOP MA: ON", "Stop AI_MA");
   AddBtn(2, "BTN_STP", 74, "ALVO INT: ON", "Alvo inteligente");
   AddBtn(2, "BTN_STS", 74, "STOP INT: ON", "Stop inteligente");
   AddBr(2);

   AddBtn(3, "BTN_LM", 26, "L-", "Lote -");
   AddBtn(3, "BTN_LV", 68, "LOTE 0.01", "Lote atual");
   AddBtn(3, "BTN_LP", 26, "L+", "Lote +");
   AddBtn(3, "BTN_AM", 26, "$-", "Alvo -1 US$");
   AddBtn(3, "BTN_AV", 68, "ALVO $5", "Alvo por operacao");
   AddBtn(3, "BTN_AP", 26, "$+", "Alvo +1 US$");
   AddBtn(3, "BTN_NM", 26, "N-", "Grid -");
   AddBtn(3, "BTN_NV", 58, "GRID 5", "Qtd grid/rajada");
   AddBtn(3, "BTN_NP", 26, "N+", "Grid +");
   AddBtn(3, "BTN_GM", 26, "G-", "Passo -");
   AddBtn(3, "BTN_GV", 74, "PASSO 200", "Passo grid");
   AddBtn(3, "BTN_GP", 26, "G+", "Passo +");
   AddBr(3);

   AddBtn(4, "BTN_BUY", 60, "BUY MKT", "Compra mercado");
   AddBtn(4, "BTN_SELL", 60, "SELL MKT", "Venda mercado");
   AddBtn(4, "BTN_GBUY", 68, "GRID BUY", "Grid compras");
   AddBtn(4, "BTN_GSELL", 68, "GRID SELL", "Grid vendas");
   AddBtn(4, "BTN_GTIPO", 72, "GRID: LMT", "Tipo grid");
   AddBtn(4, "BTN_RBUY", 64, "RAJ BUY", "Rajada compra");
   AddBtn(4, "BTN_RSELL", 64, "RAJ SELL", "Rajada venda");
   AddBtn(4, "BTN_CANC", 88, "CANC. PEND", "Cancela pendentes");
   AddBtn(4, "BTN_FLUC", 80, "FECH LUCRO", "Fecha lucro");
   AddBtn(4, "BTN_FPREJ", 80, "FECH PREJ", "Fecha prejuizo");
   AddBtn(4, "BTN_BE", 46, "BE", "BreakEven");
   AddBtn(4, "BTN_TRL", 72, "TRAIL: OFF", "Trailing");
   AddBtn(4, "BTN_REV", 70, "REVERTER", "Reverter");
   AtualizarTextosPainel();
  }

void SetBtn(const string nome, const string txt, const color bg) { ObjectSetString(0, P + nome, OBJPROP_TEXT, txt); ObjectSetInteger(0, P + nome, OBJPROP_BGCOLOR, bg); }

void AtualizarTextosPainel()
  {
   color on = C'25,115,60', off = C'70,70,75';
   SetBtn("BTN_G2", "MOD", g_GrpOn[2] ? C'0,105,180' : off);
   SetBtn("BTN_G3", "PAR", g_GrpOn[3] ? C'0,105,180' : off);
   SetBtn("BTN_G4", "ORD", g_GrpOn[4] ? C'0,105,180' : off);
   SetBtn("BTN_AUTO", g_AutoTrade ? "AUTO: ON" : "AUTO: OFF", g_AutoTrade ? C'200,40,40' : off);
   SetBtn("BTN_D5", "DISP 5", C'22,120,60'); SetBtn("BTN_D10", "DISP 10", C'22,120,60');
   SetBtn("BTN_S5", "SELL 5", C'170,40,40'); SetBtn("BTN_DS10", "SELL 10", C'170,40,40');
   SetBtn("BTN_FECHAR", "FECHAR TUDO", C'150,40,40');
   SetBtn("BTN_UT", g_UseUT ? "UT: ON" : "UT: OFF", g_UseUT ? on : off);
   SetBtn("BTN_HMA", g_UseHMA ? "HMA: ON" : "HMA: OFF", g_UseHMA ? on : off);
   SetBtn("BTN_ORB", g_UseORB ? "ORB: ON" : "ORB: OFF", g_UseORB ? on : off);
   SetBtn("BTN_SR", g_UseSR ? "S/R: ON" : "S/R: OFF", g_UseSR ? on : off);
   SetBtn("BTN_MAS", g_UseMAStop ? "STOP MA: ON" : "STOP MA: OFF", g_UseMAStop ? on : off);
   SetBtn("BTN_STP", g_SmartTP ? "ALVO INT: ON" : "ALVO INT: OFF", g_SmartTP ? on : off);
   SetBtn("BTN_STS", g_SmartSL ? "STOP INT: ON" : "STOP INT: OFF", g_SmartSL ? on : off);
   SetBtn("BTN_LV", "LOTE " + DoubleToString(g_Lote, 2), C'35,39,46');
   SetBtn("BTN_AV", "ALVO $" + DoubleToString(g_AlvoUSD, 0), C'35,39,46');
   SetBtn("BTN_NV", "GRID " + IntegerToString(g_GridN), C'35,39,46');
   SetBtn("BTN_GV", "PASSO " + IntegerToString(g_GridDist), C'35,39,46');
   SetBtn("BTN_BUY", "BUY MKT", C'22,120,60'); SetBtn("BTN_SELL", "SELL MKT", C'170,40,40');
   SetBtn("BTN_GBUY", "GRID BUY", C'22,120,60'); SetBtn("BTN_GSELL", "GRID SELL", C'170,40,40');
   SetBtn("BTN_GTIPO", g_GridStop ? "GRID: STP" : "GRID: LMT", C'60,60,100');
   SetBtn("BTN_RBUY", "RAJ BUY", C'22,120,60'); SetBtn("BTN_RSELL", "RAJ SELL", C'170,40,40');
   SetBtn("BTN_CANC", "CANC. PEND", C'120,90,20');
   SetBtn("BTN_FLUC", "FECH LUCRO", C'22,120,60'); SetBtn("BTN_FPREJ", "FECH PREJ", C'150,40,40');
   SetBtn("BTN_BE", "BE", C'0,105,180'); SetBtn("BTN_REV", "REVERTER", C'130,60,160');
   SetBtn("BTN_TRL", g_TrailOn ? "TRAIL: ON" : "TRAIL: OFF", g_TrailOn ? on : off);
   OrganizarBotoes();
  }

void DesenharTudo()
  {
   if(!g_CanvasOk) return;
   ExtCanvas.Erase(ColorToARGB(C'12,15,22', 210));
   ExtCanvas.FontSet("Segoe UI", 9, FW_BOLD);
   double pl = LucroEA();
   string st = StringFormat("SEMI-HFT 10s | Placar Votos: C %d x V %d (%s) | Posicoes: %d | Flutuante: %+.2f USD",
                            g_vBuy, g_vSell, g_vDecisao, ContarPosicoes(), pl);
   ExtCanvas.TextOut(10, g_CvH - 22, st, ColorToARGB(pl >= 0 ? clrLime : clrRed, 255));
   ExtCanvas.Update();
  }

string CandleJson(const MqlRates &x) { return "[" + IntegerToString((long)x.time) + "," + DoubleToString(x.open, _Digits) + "," + DoubleToString(x.high, _Digits) + "," + DoubleToString(x.low, _Digits) + "," + DoubleToString(x.close, _Digits) + "]"; }

void EscreverFeed()
  {
   if(!InpFeed || g_LN <= 0) return;
   MqlRates m[]; ArraySetAsSeries(m, false);
   int nm = CopyRates(_Symbol, g_LTF[0], g_ShiftInicio, g_QtdCandles, m);
   if(nm <= 0) return;
   int secM = PeriodSeconds(g_LTF[0]);
   string s = "{\"symbol\":\"" + _Symbol + "\",\"digits\":" + IntegerToString(_Digits) + ",\"bid\":" + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_BID), _Digits) +
              ",\"chartTF\":\"" + TFName(_Period) + "\",\"clock\":\"" + TempoRestante() + "\",\"auto\":" + (g_AutoTrade ? "true" : "false") +
              ",\"manualMode\":" + (InpModoManual ? "true" : "false") + ",\"gridArmed\":true,\"profitEA\":" + DoubleToString(LucroEA(), 2) +
              ",\"lote\":" + DoubleToString(g_Lote, 2) + ",\"alvoUSD\":" + DoubleToString(g_AlvoUSD, 2) +
              ",\"forca\":{\"compra\":" + DoubleToString(g_fC, 1) + ",\"venda\":" + DoubleToString(g_fV, 1) + ",\"vol\":" + DoubleToString(g_vol, 2) + ",\"cls\":\"" + g_cls + "\"}" +
              ",\"ut\":{\"pos\":" + IntegerToString(g_utPos) + ",\"trail\":" + DoubleToString(g_trail, _Digits) + ",\"hmaUp\":" + (g_hmaUp ? "true" : "false") +
              ",\"maStop\":" + DoubleToString(g_aimaStop, _Digits) + ",\"orbH\":" + DoubleToString(g_orbH, _Digits) + ",\"orbL\":" + DoubleToString(g_orbL, _Digits) +
              ",\"sigBuy\":" + (g_sigBuy ? "true" : "false") + ",\"sigSell\":" + (g_sigSell ? "true" : "false") + ",\"bias\":" + IntegerToString(g_bias) + "},\"layers\":[";
   for(int k = 0; k < g_LN; k++)
     {
      MqlRates r[]; ArraySetAsSeries(r, false); int n = 0;
      if(k == 0) { ArrayCopy(r, m); n = nm; }
      else { if(PeriodSeconds(g_LTF[k]) >= secM) continue; n = CopyRates(_Symbol, g_LTF[k], m[0].time, m[nm - 1].time + secM - 1, r); }
      if(n <= 0) continue;
      if(StringGetCharacter(s, StringLen(s) - 1) == '}') s += ",";
      s += "{\"tf\":\"" + TFName(g_LTF[k]) + "\",\"c\":[";
      for(int i = 0; i < n; i++) { if(i > 0) s += ","; s += CandleJson(r[i]); }
      s += "]}";
     }
   s += "],\"zones\":[";
   for(int i = 0; i < g_srN; i++) { if(i > 0) s += ","; s += "{\"c\":" + DoubleToString(g_srC[i], _Digits) + ",\"hw\":" + DoubleToString(g_srHW[i], _Digits) + ",\"sup\":" + (g_srSup[i] ? "true" : "false") + ",\"score\":" + DoubleToString(g_srScore[i], 0) + "}"; }
   s += "],\"signals\":[";
   int ns = ArraySize(g_sigT), from = MathMax(0, ns - 30);
   for(int i = from; i < ns; i++) { if(i > from) s += ","; s += "[" + IntegerToString((long)g_sigT[i]) + "," + IntegerToString(g_sigD[i]) + "," + DoubleToString(g_sigP[i], _Digits) + "]"; }
   s += "],\"positions\":[";
   bool first = true;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      if(PositionGetTicket(i) == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(!first) s += ","; first = false;
      s += "{\"type\":\"" + (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? "BUY" : "SELL") + "\",\"open\":" + DoubleToString(PositionGetDouble(POSITION_PRICE_OPEN), _Digits) +
           ",\"sl\":" + DoubleToString(PositionGetDouble(POSITION_SL), _Digits) + ",\"tp\":" + DoubleToString(PositionGetDouble(POSITION_TP), _Digits) + ",\"profit\":" + DoubleToString(PositionGetDouble(POSITION_PROFIT), 2) + "}";
     }
   s += "]}";
   int h = FileOpen(InpFeedArquivo, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_SHARE_READ | FILE_SHARE_WRITE);
   if(h != INVALID_HANDLE) { FileWriteString(h, s); FileClose(h); }
  }

void TratarBotao(const string b)
  {
   if(b == "BTN_G2") g_GrpOn[2] = !g_GrpOn[2];
   else if(b == "BTN_G3") g_GrpOn[3] = !g_GrpOn[3];
   else if(b == "BTN_G4") g_GrpOn[4] = !g_GrpOn[4];
   else if(b == "BTN_AUTO") { g_AutoTrade = !g_AutoTrade; if(g_AutoTrade && !g_LicOk) g_AutoTrade = false; }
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
   else if(b == "BTN_GTIPO") g_GridStop = !g_GridStop;
   else if(b == "BTN_BUY")  EnviarMercado(true, NormLot(g_Lote), "MANUAL BUY", false);
   else if(b == "BTN_SELL") EnviarMercado(false, NormLot(g_Lote), "MANUAL SELL", false);
   else if(b == "BTN_GBUY") GridPendentes(true);
   else if(b == "BTN_GSELL") GridPendentes(false);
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
   if(id == CHARTEVENT_CHART_CHANGE) { CriarCanvas(); OrganizarBotoes(); DesenharTudo(); }
   else if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(StringFind(sparam, P) != 0) return;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      TratarBotao(StringSubstr(sparam, StringLen(P)));
      AtualizarTextosPainel();
      DesenharTudo();
      ChartRedraw();
     }
  }

void MontarOutras3Telas()
  {
   // Fecha graficos antigos do mesmo ativo (exceto o atual) para nao duplicar
   long curr = ChartID();
   long id = ChartFirst();
   while(id >= 0)
     {
      long next = ChartNext(id);
      if(id != curr && ChartSymbol(id) == _Symbol)
         ChartClose(id);
      id = next;
     }

   // Abre Tela 1 (Macro) e injeta BONECA_RUSSA_VISUAL_PRO
   long c1 = ChartOpen(_Symbol, InpTF_Tela1);
   if(c1 > 0)
     {
      int h1 = iCustom(_Symbol, InpTF_Tela1, "BONECA_RUSSA_VISUAL_PRO");
      if(h1 != INVALID_HANDLE) ChartIndicatorAdd(c1, 0, h1);
     }

   // Abre Tela 2 (Micro + S10) e injeta BONECA_RUSSA_VISUAL_PRO
   long c2 = ChartOpen(_Symbol, InpTF_Tela2);
   if(c2 > 0)
     {
      int h2 = iCustom(_Symbol, InpTF_Tela2, "BONECA_RUSSA_VISUAL_PRO");
      if(h2 != INVALID_HANDLE) ChartIndicatorAdd(c2, 0, h2);
     }

   // Abre Tela 4 (Setas PRO V4 + HA + Forca %) e injeta INDICADOR_GRAFICO_DE_SETAS_PRO_V4
   long c4 = ChartOpen(_Symbol, InpTF_Tela4);
   if(c4 > 0)
     {
      int h4 = iCustom(_Symbol, InpTF_Tela4, "INDICADOR_GRAFICO_DE_SETAS_PRO_V4");
      if(h4 != INVALID_HANDLE) ChartIndicatorAdd(c4, 0, h4);
     }

   // Sincroniza simbolo ativo via Variavel Global do Terminal
   GlobalVariableSet("MATRIOSHKA_ACTIVE_SYMBOL", 1.0);
   Print("4 Telas montadas automaticamente para ", _Symbol);
  }

int OnInit()
  {
   g_LicOk = VerificarLicenca(g_LicMsg);
   if(!g_LicOk) { Alert("Matrioshka PRO: ", g_LicMsg); return INIT_FAILED; }
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_QtdCandles = MathMax(1, MathMin(12, InpQtdPrincipal));
   g_Auto = InpAutoTF; g_ManualTF = InpManualMacro;
   g_WPct = InpLarguraPct; g_HPct = InpAlturaPct;
   g_AutoTrade = InpModoManual ? false : InpAuto;
   g_UseUT = InpUsarUT; g_UseHMA = InpFiltroHMA; g_UseORB = InpMostrarORB; g_UseSR = InpMostrarSR;
   g_UseMAStop = InpMostrarMAStop; g_UseHUD = InpMostrarHUD; g_UseHA = InpUsarHA;
   g_SmartTP = InpAlvoInteligente; g_SmartSL = InpStopInteligente;
   g_Lote = NormLot(InpLote); g_AlvoUSD = InpAlvoUSD; g_DistPend = InpDistPend; g_GridN = InpGridN; g_GridDist = InpGridDist;
   g_GrpOn[0] = true; g_GrpOn[1] = false; g_GrpOn[2] = false; g_GrpOn[3] = true; g_GrpOn[4] = true;

   ConstruirCamadas();
   InitExtras();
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
   for(int i = 0; i < EXT_N; i++) if(g_extH[i] != INVALID_HANDLE) IndicatorRelease(g_extH[i]);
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
   if(InpTrailUSDAtivo && !InpModoManual && !g_TrailOn) GerenciarPosicaoDolar();
   g_dirty = true;
  }

void OnTimer()
  {
   g_tick++;
   if(g_tick % 3 == 0) { CalcForca(); CalcVotos(); EscreverFeed(); }
   ProtegerMetaManual();
   if(g_dirty) { g_dirty = false; DesenharTudo(); }
  }
//+------------------------------------------------------------------+