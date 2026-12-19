//+------------------------------------------------------------------+
//|                                          GEMINIANO_PRIDE.mq5     |
//|        GEMINIANO PRIDE - Fabiano Correia Pires Monteiro & Gemini |
//|  Areas A (Maior), B (Inf. Esq) e C (Inf. Dir) configuraveis por  |
//|  input + pergunta interativa ao arrastar indicador para o chart  |
//+------------------------------------------------------------------+
#property copyright "GEMINIANO PRIDE - Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "1.10"
#property description "GEMINIANO PRIDE: Areas A, B, C + Filtro 95% + Micro/Medio/Longo + Seletor de Quadrante"

#include <Canvas\Canvas.mqh>
#include <Trade\Trade.mqh>

#define NBTN_MAX 280
#define NVOTOS   17
#define NPAN     4      // 0=AREA A (MAIOR), 1=AREA B (INF ESQ), 2=AREA C (INF DIR), 3=TOPBAR
#define NLOG     7

enum ENUM_MA_TIPO { MA_SMA = 0, MA_EMA = 1, MA_RMA = 2, MA_WMA = 3 };
enum ENUM_HORIZONTE_MODO { MODO_TODOS = 0, MODO_MICRO = 1, MODO_MEDIO = 2, MODO_LONGO = 3 };
enum ENUM_CONTEUDO_AREA
  {
   CONTEUDO_BONECA_MAIOR = 0,  // Boneca Russa / Grafico Principal
   CONTEUDO_PAINEL_B     = 1,  // Votacao + Forca + Relogios
   CONTEUDO_PAINEL_C_10S = 2,  // Candles 10s + Status + Gate + Exaustao 95%
   CONTEUDO_VAZIO        = 3   // Area limpa / livre
  };

//--- INPUTS ---------------------------------------------------------
input group "=== IDENTIDADE, CONTA E LICENCA ==="
input ulong        InpMagic            = 20261211;
input long         InpContaPermitida   = 0;
input string       InpAutor            = "Fabiano Correia Pires Monteiro";
input string       InpEmail            = "cpm.fabiano@gmail.com";
input datetime     InpLicencaExpira    = D'2027.12.31 23:59';

input group "=== AREAS A (MAIOR), B (INF ESQ) E C (INF DIR) ==="
input ENUM_CONTEUDO_AREA InpAreaA_Tipo = CONTEUDO_BONECA_MAIOR; // Area A (Maior)
input ENUM_CONTEUDO_AREA InpAreaB_Tipo = CONTEUDO_PAINEL_B;     // Area B (Inferior Esquerda)
input ENUM_CONTEUDO_AREA InpAreaC_Tipo = CONTEUDO_PAINEL_C_10S; // Area C (Inferior Direita)
input double       InpAltAreaAPct      = 68.0;                  // % da altura para Area A (Maior)
input int          InpShiftPainelX     = 0;                     // Ajuste horizontal (-250 a +250)
input int          InpShiftPainelY     = 0;                     // Ajuste vertical (-150 a +150)
input bool         InpEscalaCentro     = true;                  // Ajusta escala do grafico principal
input bool         InpPerguntarQuadranteAoArrastar = true;       // Pergunta quadrante A/B/C ao arrastar indicador

input group "=== HORIZONTES: MICRO / MEDIO / LONGO ==="
input ENUM_HORIZONTE_MODO InpModoHorizonte = MODO_TODOS;
input bool         InpAtivarMicro      = true;
input bool         InpAtivarMedio      = true;
input bool         InpAtivarLongo      = true;
input double       InpAlvoMinimoUSD    = 5.00;

input group "=== FILTRO EXAUSTAO / CORRECAO (95%) ==="
input bool         InpFiltroExaustao95 = true;
input double       InpLimiteExaustao   = 95.0;
input double       InpDistMediaMaxATR  = 0.85;

input group "=== BONECA RUSSA (AREA A) ==="
input ENUM_TIMEFRAMES InpA_TF          = PERIOD_M5;
input int          InpA_Qtd            = 5;

input group "=== ESTRUTURA + ZONAS D/S ==="
input bool            InpEstr_On       = true;
input ENUM_TIMEFRAMES InpEstr_TF       = PERIOD_M15;
input int             InpEstr_Piv      = 3;
input int             InpEstr_Lookback = 300;
input double          InpEstr_BodyMult = 1.8;
input int             InpEstr_MaxZonas = 6;
input double          InpEstr_RRmin    = 2.5;

input group "=== FVG + CONTEXTO ==="
input bool            InpFVG_On        = true;
input ENUM_TIMEFRAMES InpFVG_TF        = PERIOD_M15;
input ENUM_TIMEFRAMES InpFVG_HTF       = PERIOD_H4;
input int             InpFVG_Lookback  = 200;
input double          InpFVG_BodyMult  = 1.6;
input double          InpFVG_MinGapPts = 2.0;
input int             InpFVG_SweepBars = 12;
input double          InpFVG_DispMult  = 1.5;
input int             InpFVG_ExpireBars= 60;
input double          InpFVG_RRmin     = 2.5;
input bool            InpGatilhoEstrategia = true;

input group "=== GATE OPERACIONAL: SINCRONIA, MARGEM & SEMI-HFT ==="
input bool   InpExigirSincronia  = true;
input double InpMargemReservaPct = 20.0;
input double InpMargemMinimaUSD  = 50.0;
input bool   InpSemiHFT          = true;
input int    InpCooldownMs       = 400;

input group "=== AUTOMACAO & GESTAO EM DOLARES ==="
input bool         InpAuto             = true;
input int          InpMaxPos           = 6;
input int          InpRajadaAuto       = 3;
input double       InpLote             = 0.01;
input double       InpMetaDisparoUSD   = 5.00;
input bool         InpDeixarLucroCorrer= true;
input double       InpTravaLucroUSD    = 1.50;
input double       InpPerdaMaxUSD      = 15.0;
input int          InpMaxSpread        = 0;
input double       InpAlvoUSD          = 5.00;
input double       InpStopUSD          = 5.00;
input double       InpStopMinUSD       = 2.00;
input double       InpStopMaxUSD       = 8.00;
input bool         InpStopInteligente  = true;
input bool         InpAlvoInteligente  = true;

input group "=== ORDENS, GRID & RAJADAS ==="
input int          InpDistPend         = 300;
input int          InpOffsetStopLimit  = 100;
input int          InpGridN            = 5;
input int          InpGridDist         = 200;
input int          InpPassoPontos      = 50;
input int          InpSlippage         = 30;
input int          InpTrailInicio      = 50;
input int          InpTrailDist        = 150;

input group "=== AREA C: CANDLES 10S + 3 MEDIAS ==="
input int          InpSegundos10s      = 10;
input int          InpQtdCandles10s    = 45;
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

input group "=== RAJADA DOS 10S ==="
input int          InpImpulseCandles   = 2;
input double       InpBodyMult         = 1.8;
input int          InpBreakBars        = 6;
input double       InpMinMoveSpreadMult= 8.0;

input group "=== CENTRAL DE VOTACAO & INDICADORES ==="
input int          InpMinVotosCompra   = 4;
input int          InpMinVotosVenda    = 4;
input int          InpMaxVotosContra   = 2;
input bool         InpGatilhoConsenso  = true;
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
input double       InpExtremoForca     = 70.0;
input int          InpBiasMin          = 1;

input group "=== MOTOR FUNIL (MetaTrader Assistant) ==="
input bool             InpMotorFunil        = false;   // liga o motor do funil e desliga o motor GP
input double           InpFunilRiscoPct     = 0.50;    // risco por trade (% do saldo)
input ENUM_TIMEFRAMES  InpFunilMacroA       = PERIOD_H4;
input ENUM_TIMEFRAMES  InpFunilMacroB       = PERIOD_D1;
input int              InpFunilMacroMA      = 50;
input int              InpFunilMacroSlope   = 10;
input ENUM_TIMEFRAMES  InpFunilDirA         = PERIOD_M15;
input ENUM_TIMEFRAMES  InpFunilDirB         = PERIOD_M5;
input int              InpFunilBolPeriod    = 20;
input double           InpFunilBolDev       = 2.0;
input int              InpFunilMaRapida     = 9;
input int              InpFunilMaLenta      = 21;
input int              InpFunilAtrPeriod    = 14;
input double           InpFunilFolgaSpread  = 3.5;     // teto pratico = ATR_M1 / spread
input bool             InpFunilExigirMicro  = true;
input double           InpFunilSlAtr        = 1.00;
input double           InpFunilTpAtr        = 1.50;
input int              InpFunilSlMinPts     = 400;
input int              InpFunilTpMinPts     = 600;
input int              InpFunilMaxSpreadPts = 120;
input int              InpFunilMaxMinutos   = 25;
input int              InpFunilCooldownSeg  = 45;
input bool             InpFunilBreakeven    = true;

input group "=== CORES & FONTES ==="
input int          InpFontePaineis     = 10;
input color        InpCorFundoEsq      = C'10,12,16';
input color        InpCorFundoDirSup   = C'14,18,26';
input color        InpCorBorda         = C'75,90,115';

//--- ESTRUTURAS & ESTADO --------------------------------------------
struct FractalCfg
  {
   ENUM_TIMEFRAMES tf, tfDef;
   int    qtd, offset, palette, opac, gap, fonte;
   bool   cheio, pavio, s10;
   bool   lay[3];
   double zoomY;
  };

struct Bar10 { datetime time; double open, high, low, close; long vol; };
struct PriceZone { double center, half_width, rej_sum; int touches; datetime newest, oldest; double score; };
struct ZonaDS { double top, bot; datetime t; int tipo; bool ativo; int toques; };
struct FVGbox { double top, bot; datetime t; int dir; bool touched; bool used; int idades; };

CCanvas  g_cv[NPAN];
CTrade   trade;
string   P = "GP1_" + IntegerToString(ChartID()) + "_";
bool     g_cvOk[NPAN];
int      g_px[NPAN], g_py[NPAN], g_pw[NPAN], g_ph[NPAN], g_btnBot[NPAN];
int      g_W = 0, g_H = 0, g_centroH = 0, g_barH = 26, g_scaleW = 72;
int      g_offX = 0, g_offY = 0;

ENUM_CONTEUDO_AREA g_AreaTipo[3] = {CONTEUDO_BONECA_MAIOR, CONTEUDO_PAINEL_B, CONTEUDO_PAINEL_C_10S};
int      g_SubWinPrev = 1;
bool     g_PromptQuadrante = false;
string   g_QuadranteAlvo = "NENHUM";

double   g_UIScale = 1.0;
int      g_FontPainel = 10;
int      g_BgIdx = 0;
bool     g_Contorno = true, g_Grade = true, g_ShowAssin = true, g_EscalaCentro = true;

ENUM_TIMEFRAMES g_Base[7] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_H1, PERIOD_H4, PERIOD_D1, PERIOD_W1};
FractalCfg g_F[2];

color g_palUp[3][4] = {{C'22,163,74', C'16,120,55', C'2,132,199', C'14,165,233'},
                       {C'0,255,140', C'0,200,255', C'120,255,0', C'0,255,255'},
                       {C'235,242,255', C'120,200,255', C'80,170,255', C'0,229,255'}};
color g_palDn[3][4] = {{C'220,38,38', C'185,28,28', C'217,119,6', C'234,179,8'},
                       {C'255,0,110', C'255,120,0', C'255,0,255', C'255,230,0'},
                       {C'255,120,120', C'255,170,60', C'200,120,255', C'255,80,200'}};

string   g_bn[NBTN_MAX];
int      g_bw[NBTN_MAX], g_bg[NBTN_MAX], g_bp[NBTN_MAX], g_nb = 0;
bool     g_GrpOn[4];

// Horizontes e exaustao
ENUM_HORIZONTE_MODO g_ModoHorizonte = MODO_TODOS;
bool     g_UseMicro = true, g_UseMedio = true, g_UseLongo = true;
bool     g_ExaustaoAtiva = true;
int      g_AlvoExaustaoDir = 0;
string   g_AlertaExaustao = "NORMAL";
int      g_M15Dir = 0;

bool     g_AutoTrade = true, g_GridArmado = true, g_MetaAtingida = false;
double   g_PicoLucroUSD = 0.0;
bool     g_UseUT = true, g_UseHMA = true, g_UseORB = true, g_UseSR = true, g_UseMAStop = true, g_UseRev = true;
bool     g_SmartTP = true, g_SmartSL = true, g_TrailOn = false, g_GridStop = false;
double   g_Lote = 0.01, g_AlvoUSD = 5.0;
int      g_DistPend = 300, g_GridN = 5, g_GridDist = 200, g_RajadaAuto = 3;

double   g_trail = 0, g_hma = 0, g_orbH = 0, g_orbL = 0, g_aimaStop = 0, g_atrNow = 0;
int      g_utPos = 0, g_aimaDir = 0, g_bias = 0;
bool     g_hmaUp = false, g_sigBuy = false, g_sigSell = false;
datetime g_lastBar = 0, g_lastTradeBar = 0;
string   g_StatusAuto = "AGUARDANDO SINAL";
string   g_statusAnterior = "";
//--- estado do MOTOR FUNIL
int      hFunilMacro[2] = {INVALID_HANDLE, INVALID_HANDLE};
int      hFunilBol[2]   = {INVALID_HANDLE, INVALID_HANDLE};
int      hFunilMaF[2]   = {INVALID_HANDLE, INVALID_HANDLE};
int      hFunilMaS[2]   = {INVALID_HANDLE, INVALID_HANDLE};
int      hFunilMacd[2]  = {INVALID_HANDLE, INVALID_HANDLE};
int      hFunilAtr      = INVALID_HANDLE;
double   g_fSpread = 0.0, g_fAtrPts = 0.0, g_fConsumido = 0.0, g_fRestante = 0.0;
string   g_fEstado = "INATIVO";
datetime g_fUltimaOrdem = 0;

double   g_fC = 50, g_fV = 50, g_vol = 1.0; string g_cls = "ANALISANDO"; color g_clsCor = clrSilver;
double   g_cfC = 50, g_cfV = 50, g_cvol = 1.0;

int      g_vBuy = 0, g_vSell = 0, g_vN = 0;
string   g_vNome[NVOTOS];
int      g_vVal[NVOTOS];
string   g_vDecisao = "AGUARDA";
string   g_log[NLOG];

PriceZone g_zones[];
double   g_srC[], g_srHW[], g_srScore[];
bool     g_srSup[];
int      g_srT[], g_srN = 0;

ZonaDS   g_zonasDS[];
int      g_trend = 0;
double   g_validLow = 0, g_validHigh = 0, g_lastPH = 0, g_lastPL = 0;
int      g_zonaSig = 0;
double   g_zonaTop = 0, g_zonaBot = 0, g_zonaAlvo = 0;
bool     g_EstrOn = true, g_FvgOn = true;

FVGbox   g_fvgs[];
int      g_htfDir = 0, g_fvgSig = 0, g_fvgVivo = 0;
double   g_fvgTop = 0, g_fvgBot = 0, g_fvgAlvo = 0;

ulong    g_ultimoEnvioMs = 0;
string   g_UltRet = "--";

// 10s
bool     g_10sHA = true, g_10sSetas = true, g_MaOn[3], g_MarcaRaj = true;
int      g_10sDir = 0, g_Qtd10s = 45;
double   g10o[], g10h[], g10l[], g10c[], g10tr[], g10m1[], g10m2[], g10m3[], g10atr[];
bool     g10buy[], g10sell[];
int      g10bd[];
long     g10vol[];
int      g10n = 0;
ulong    g_last10 = 0, g_lastDraw = 0;

//--- UTILITARIOS ----------------------------------------------------
double ClampVal(double v, double mn, double mx) { return MathMax(mn, MathMin(mx, v)); }
string TFName(const ENUM_TIMEFRAMES tf) { string s = EnumToString(tf); StringReplace(s, "PERIOD_", ""); return s; }

string HorizonteNome()
  {
   if(g_ModoHorizonte == MODO_MICRO) return "MICRO";
   if(g_ModoHorizonte == MODO_MEDIO) return "MEDIO";
   if(g_ModoHorizonte == MODO_LONGO) return "LONGO";
   return "TODOS";
  }

string NomeConteudo(const ENUM_CONTEUDO_AREA c)
  {
   if(c == CONTEUDO_BONECA_MAIOR) return "BONECA";
   if(c == CONTEUDO_PAINEL_B)     return "PAINEL B";
   if(c == CONTEUDO_PAINEL_C_10S) return "10s/OP";
   return "VAZIO";
  }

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

int BaseIdx(const ENUM_TIMEFRAMES tf)
  {
   for(int i = 0; i < 7; i++) if(g_Base[i] == tf) return i;
   return -1;
  }

ENUM_TIMEFRAMES NextBaseTF(const ENUM_TIMEFRAMES tf, const int dir)
  {
   int i = BaseIdx(tf);
   if(i < 0) i = 1;
   i = MathMax(0, MathMin(6, i + dir));
   return g_Base[i];
  }

ENUM_TIMEFRAMES LayerTF(const ENUM_TIMEFRAMES macro, const int k)
  {
   int im = BaseIdx(macro);
   if(im < 0) return PERIOD_CURRENT;
   int s = im - 1 - k;
   if(s < 0) return PERIOD_CURRENT;
   return g_Base[s];
  }

bool LicencaOk() { return (TimeCurrent() < InpLicencaExpira); }
int  DiasLicenca() { return (int)((InpLicencaExpira - TimeCurrent()) / 86400); }

void AddLog(const string s)
  {
   for(int i = NLOG - 1; i > 0; i--) g_log[i] = g_log[i - 1];
   g_log[0] = TimeToString(TimeCurrent(), TIME_SECONDS) + "  " + s;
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
   if(t < len - 1 || len <= 0 || t < 0 || t >= ArraySize(a)) return (t >= 0 && t < ArraySize(a)) ? a[t] : 0.0;
   double s = 0.0, w = 0.0;
   for(int i = 0; i < len; i++) { double ww = (double)(len - i); s += a[t - i] * ww; w += ww; }
   return (w == 0.0) ? 0.0 : s / w;
  }

void BuildATR(const MqlRates &r[], const int n, double &atr[], const int period)
  {
   ArrayResize(atr, n); ArrayInitialize(atr, 0.0);
   if(n <= 1 || ArraySize(r) < n) return;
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

//--- GATE OPERACIONAL ------------------------------------------------
bool TerminalSincronizado()
  {
   if(!TerminalInfoInteger(TERMINAL_CONNECTED))     return false;
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return false;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))           return false;
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))   return false;
   if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))    return false;
   ENUM_SYMBOL_TRADE_MODE tm = (ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(tm == SYMBOL_TRADE_MODE_DISABLED || tm == SYMBOL_TRADE_MODE_CLOSEONLY) return false;
   return true;
  }

bool MargemOk(const ENUM_ORDER_TYPE ot, const double lot, const double price)
  {
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(lot < vmin || lot > vmax || price <= 0.0) return false;
   double margem = 0.0;
   if(!OrderCalcMargin(ot, _Symbol, lot, price, margem)) return false;
   double livre   = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double reserva = InpMargemMinimaUSD + livre * (InpMargemReservaPct / 100.0);
   return (livre - margem) >= reserva;
  }

bool PodeEnviar(const ENUM_ORDER_TYPE ot, const double lot, const double price)
  {
   if(InpExigirSincronia && !TerminalSincronizado()) return false;
   return MargemOk(ot, lot, price);
  }

bool DentroCooldown()
  {
   if(!InpSemiHFT) return false;
   if(MQLInfoInteger(MQL_TESTER)) return false;
   return (GetTickCount64() - g_ultimoEnvioMs) < (ulong)MathMax(0, InpCooldownMs);
  }

//--- EXAUSTAO / CORRECAO ------------------------------------------
void AvaliarExaustao10s()
  {
   g_AlvoExaustaoDir = 0;
   g_AlertaExaustao = "NORMAL";
   if(g10n < 3 || ArraySize(g10c) < g10n || ArraySize(g10o) < g10n || ArraySize(g10h) < g10n || ArraySize(g10l) < g10n) return;

   int last = g10n - 1;
   double rngL = MathMax(_Point, g10h[last] - g10l[last]);
   double fcNow = ClampVal(50.0 + ((g10c[last] - g10o[last]) / rngL) * 45.0, 5.0, 95.0);
   double fvNow = 100.0 - fcNow;
   double atr10 = (ArraySize(g10atr) > last && g10atr[last] > _Point) ? g10atr[last] : rngL;
   double maRef = (ArraySize(g10m1) > last && g10m1[last] > 0) ? g10m1[last] : g10c[last];
   double distATR = MathAbs(g10c[last] - maRef) / MathMax(_Point, atr10);

   if(fcNow >= InpLimiteExaustao && distATR >= InpDistMediaMaxATR)
     {
      g_AlvoExaustaoDir = 1;
      g_AlertaExaustao = StringFormat("EXAUSTAO C%.0f%% -> CORRECAO BAIXA", fcNow);
     }
   else if(fvNow >= InpLimiteExaustao && distATR >= InpDistMediaMaxATR)
     {
      g_AlvoExaustaoDir = -1;
      g_AlertaExaustao = StringFormat("EXAUSTAO V%.0f%% -> CORRECAO ALTA", fvNow);
     }
   else if(fcNow >= InpLimiteExaustao)
     g_AlertaExaustao = StringFormat("PICO C%.0f%% (PERTO MA1)", fcNow);
   else if(fvNow >= InpLimiteExaustao)
     g_AlertaExaustao = StringFormat("PICO V%.0f%% (PERTO MA1)", fvNow);
  }

bool BloqueadoPorCorrecao(const bool wantBuy)
  {
   if(!g_ExaustaoAtiva || !InpFiltroExaustao95) return false;
   if(wantBuy && g_AlvoExaustaoDir > 0) return true;
   if(!wantBuy && g_AlvoExaustaoDir < 0) return true;
   return false;
  }

//--- CALCULOS DE SINAIS & M15 --------------------------------------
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

   for(int t = 0; t < n; t++)
     {
      src[t] = r[t].close;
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

   MqlRates m15[]; ArraySetAsSeries(m15, false);
   int nm15 = CopyRates(_Symbol, PERIOD_M15, 0, 35, m15);
   if(nm15 >= 22 && ArraySize(m15) >= nm15)
     {
      double eFast = m15[0].close, eSlow = m15[0].close;
      double aFast = 2.0 / 10.0, aSlow = 2.0 / 22.0;
      for(int i = 1; i < nm15; i++)
        {
         eFast = m15[i].close * aFast + eFast * (1.0 - aFast);
         eSlow = m15[i].close * aSlow + eSlow * (1.0 - aSlow);
        }
      g_M15Dir = (eFast > eSlow) ? 1 : ((eFast < eSlow) ? -1 : 0);
     }
  }

bool PivotHigh(const MqlRates &r[], const int i, const int d) { if(i - d < 0 || i + d >= ArraySize(r)) return false; for(int o = 1; o <= d; o++) if(r[i].high <= r[i - o].high || r[i].high < r[i + o].high) return false; return true; }
bool PivotLow(const MqlRates &r[], const int i, const int d)  { if(i - d < 0 || i + d >= ArraySize(r)) return false; for(int o = 1; o <= d; o++) if(r[i].low >= r[i - o].low || r[i].low > r[i + o].low) return false; return true; }
double RejBear(const MqlRates &r[], const int n, const int i, const double atr) { double lo = r[i].low; int fin = MathMin(n - 1, i + MathMax(1, InpSRReactionBars)); for(int k = i + 1; k <= fin; k++) lo = MathMin(lo, r[k].low); return MathMax(0.0, r[i].high - lo) / atr; }
double RejBull(const MqlRates &r[], const int n, const int i, const double atr) { double hi = r[i].high; int fin = MathMin(n - 1, i + MathMax(1, InpSRReactionBars)); for(int k = i + 1; k <= fin; k++) hi = MathMax(hi, r[k].high); return MathMax(0.0, hi - r[i].low) / atr; }

void AddCand(const double price, const double atr, const double rej, const datetime t)
  {
   double w = MathMax(_Point * 2.0, atr * InpSRWidthATR), mrg = MathMax(w, atr * InpSRMergeATR);
   int nearest = -1; double nd = DBL_MAX;
   for(int i = 0; i < ArraySize(g_zones); i++) { double d = MathAbs(price - g_zones[i].center); if(d <= MathMax(mrg, g_zones[i].half_width) && d < nd) { nearest = i; nd = d; } }
   if(nearest < 0) { int s = ArraySize(g_zones); ArrayResize(g_zones, s + 1); g_zones[s].center = price; g_zones[s].half_width = w; g_zones[s].rej_sum = rej; g_zones[s].touches = 1; g_zones[s].newest = t; g_zones[s].oldest = t; g_zones[s].score = 0; return; }
   double ow = (double)MathMax(1, g_zones[nearest].touches);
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

void CalcEstrutura()
  {
   g_zonaSig = 0;
   if(!g_EstrOn) { g_trend = 0; return; }
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, InpEstr_TF, 1, InpEstr_Lookback, r);
   if(n < InpEstr_Piv * 4 + 30 || ArraySize(r) < n) return;
   int d = MathMax(1, InpEstr_Piv);
   double atr[]; BuildATR(r, n, atr, 14);

   double somaB = 0; for(int i = 1; i < n; i++) somaB += MathAbs(r[i].close - r[i].open);
   double avgB = somaB / MathMax(1, n - 1);

   int dir = 0; double lastPH = 0, lastPL = 0, vLow = 0, vHigh = 0;
   for(int i = d; i < n - d; i++)
     {
      bool ph = true, pl = true;
      for(int o = 1; o <= d; o++)
        {
         if(r[i].high <= r[i - o].high || r[i].high < r[i + o].high) ph = false;
         if(r[i].low  >= r[i - o].low  || r[i].low  >  r[i + o].low) pl = false;
        }
      if(ph && (dir >= 0) && r[i].high > lastPH) { lastPH = r[i].high; if(dir == 0) dir = 1; if(lastPL > 0) vLow = lastPL; }
      if(pl && (dir <= 0) && r[i].low  < lastPL) { lastPL = r[i].low;  if(dir == 0) dir = -1; if(lastPH > 0) vHigh = lastPH; }
      if(dir == 1  && vLow  > 0 && r[i].close < vLow)  { dir = -1; vHigh = lastPH; vLow = 0; }
      if(dir == -1 && vHigh > 0 && r[i].close > vHigh) { dir = 1;  vLow  = lastPL; vHigh = 0; }
     }
   g_trend = dir; g_validLow = vLow; g_validHigh = vHigh; g_lastPH = lastPH; g_lastPL = lastPL;

   ArrayResize(g_zonasDS, 0);
   for(int i = d + 1; i < n - 1; i++)
     {
      if(atr[i] <= 0) continue;
      double corpo = r[i].close - r[i].open;
      bool bull = (corpo >= avgB * InpEstr_BodyMult && r[i].close > r[i].open && (r[i].high - r[i].low) >= atr[i] * 1.2);
      bool bear = (corpo <= -avgB * InpEstr_BodyMult && (r[i].high - r[i].low) >= atr[i] * 1.2);
      if(!bull && !bear) continue;
      int tipo = bull ? 1 : -1;
      double zt = r[i - 1].high, zb = r[i - 1].low;
      if(zt - zb <= 0) continue;
      bool dup = false;
      for(int k = 0; k < ArraySize(g_zonasDS); k++)
         if(g_zonasDS[k].tipo == tipo && !(zt < g_zonasDS[k].bot || zb > g_zonasDS[k].top)) { dup = true; break; }
      if(dup || ArraySize(g_zonasDS) >= InpEstr_MaxZonas) continue;
      int s = ArraySize(g_zonasDS); ArrayResize(g_zonasDS, s + 1);
      g_zonasDS[s].top = zt; g_zonasDS[s].bot = zb; g_zonasDS[s].t = r[i - 1].time;
      g_zonasDS[s].tipo = tipo; g_zonasDS[s].ativo = true; g_zonasDS[s].toques = 0;
     }

   double c0 = r[n - 1].close, h0 = r[n - 1].high, l0 = r[n - 1].low;
   for(int z = 0; z < ArraySize(g_zonasDS); z++)
     {
      if(!g_zonasDS[z].ativo) continue;
      if(g_zonasDS[z].tipo > 0)
        {
         if(c0 < g_zonasDS[z].bot) { g_zonasDS[z].ativo = false; continue; }
         if(l0 <= g_zonasDS[z].top && c0 > g_zonasDS[z].top && g_trend > 0)
           {
            g_zonaSig = 1; g_zonaTop = g_zonasDS[z].top; g_zonaBot = g_zonasDS[z].bot;
            g_zonaAlvo = (g_lastPH > c0) ? g_lastPH : c0 + atr[n - 1] * 3.0;
            g_zonasDS[z].toques++;
           }
        }
      else
        {
         if(c0 > g_zonasDS[z].top) { g_zonasDS[z].ativo = false; continue; }
         if(h0 >= g_zonasDS[z].bot && c0 < g_zonasDS[z].bot && g_trend < 0)
           {
            g_zonaSig = -1; g_zonaTop = g_zonasDS[z].top; g_zonaBot = g_zonasDS[z].bot;
            g_zonaAlvo = (g_lastPL > 0 && g_lastPL < c0) ? g_lastPL : c0 - atr[n - 1] * 3.0;
            g_zonasDS[z].toques++;
           }
        }
     }
  }

bool SweptLiquidity(const MqlRates &r[], const int i, const int dir)
  {
   int lb = MathMax(3, InpFVG_SweepBars);
   int ini = MathMax(1, i - 1 - lb);
   if(i - 3 < ini || i >= ArraySize(r)) return false;
   double base = (dir > 0) ? DBL_MAX : -DBL_MAX;
   for(int k = ini; k <= i - 3; k++)
      if(dir > 0) base = MathMin(base, r[k].low); else base = MathMax(base, r[k].high);
   for(int k = i - 2; k <= i - 1; k++)
     {
      if(dir > 0 && r[k].low  < base && r[k].close > base) return true;
      if(dir < 0 && r[k].high > base && r[k].close < base) return true;
     }
   return false;
  }

double UltimoTopo(const MqlRates &r[], const int n) { double h = 0; for(int i = MathMax(0, n - 40); i < n; i++) if(r[i].high > h) h = r[i].high; return h; }
double UltimoFundo(const MqlRates &r[], const int n) { double l = 0; for(int i = MathMax(0, n - 40); i < n; i++) if(l == 0 || r[i].low < l) l = r[i].low; return l; }

void AddFVG(const double top, const double bot, const datetime t, const int dir)
  {
   for(int k = 0; k < ArraySize(g_fvgs); k++)
      if(g_fvgs[k].dir == dir && MathAbs((long)(g_fvgs[k].t - t)) < PeriodSeconds(InpFVG_TF) * 2) return;
   int s = ArraySize(g_fvgs);
   if(s >= 8) { for(int k = 0; k < s - 1; k++) g_fvgs[k] = g_fvgs[k + 1]; s--; ArrayResize(g_fvgs, s); }
   ArrayResize(g_fvgs, s + 1);
   g_fvgs[s].top = top; g_fvgs[s].bot = bot; g_fvgs[s].t = t; g_fvgs[s].dir = dir;
   g_fvgs[s].touched = false; g_fvgs[s].used = false; g_fvgs[s].idades = 0;
  }

void CalcFVG()
  {
   g_fvgSig = 0;
   if(!g_FvgOn) { g_fvgVivo = 0; return; }
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, InpFVG_TF, 1, InpFVG_Lookback, r);
   if(n < 40 || ArraySize(r) < n) return;

   double hc[];
   int nh = CopyClose(_Symbol, InpFVG_HTF, 1, 30, hc);
   if(nh >= 25 && ArraySize(hc) >= nh)
     {
      double a = 2.0 / 21.0, em = hc[0];
      for(int i = 1; i < nh; i++) em = hc[i] * a + em * (1.0 - a);
      g_htfDir = (hc[nh - 1] > em) ? 1 : ((hc[nh - 1] < em) ? -1 : g_htfDir);
     }

   double somaB = 0; for(int i = 1; i < n; i++) somaB += MathAbs(r[i].close - r[i].open);
   double avgB = somaB / MathMax(1, n - 1);
   double atr[]; BuildATR(r, n, atr, 14);

   for(int i = 2; i < n; i++)
     {
      if(atr[i - 1] <= 0) continue;
      double corpo = r[i - 1].close - r[i - 1].open;
      bool forte = (MathAbs(corpo) >= avgB * InpFVG_BodyMult && MathAbs(corpo) >= atr[i - 1] * 0.8);
      if(!forte) continue;
      if(corpo > 0 && r[i].low > r[i - 2].high + _Point * InpFVG_MinGapPts && g_htfDir >= 0 && SweptLiquidity(r, i, 1))
         AddFVG(r[i].low, r[i - 2].high, r[i].time, 1);
      else if(corpo < 0 && r[i].high < r[i - 2].low - _Point * InpFVG_MinGapPts && g_htfDir <= 0 && SweptLiquidity(r, i, -1))
         AddFVG(r[i - 2].low, r[i].high, r[i].time, -1);
     }

   for(int k = 0; k < ArraySize(g_fvgs); k++)
     {
      if(g_fvgs[k].used) continue;
      g_fvgs[k].idades++;
      if(g_fvgs[k].idades > InpFVG_ExpireBars) { g_fvgs[k].used = true; continue; }
      double top = g_fvgs[k].top, bot = g_fvgs[k].bot;
      double corpo = r[n - 1].close - r[n - 1].open;
      if(g_fvgs[k].dir > 0)
        {
         if(r[n - 1].close < bot) { g_fvgs[k].used = true; continue; }
         if(!g_fvgs[k].touched && r[n - 1].low <= top) g_fvgs[k].touched = true;
         if(g_fvgs[k].touched && corpo >= avgB * InpFVG_DispMult && r[n - 1].close > top && g_htfDir > 0)
           {
            g_fvgSig = 1; g_fvgTop = top; g_fvgBot = bot; g_fvgAlvo = UltimoTopo(r, n);
            g_fvgs[k].used = true;
           }
        }
      else
        {
         if(r[n - 1].close > top) { g_fvgs[k].used = true; continue; }
         if(!g_fvgs[k].touched && r[n - 1].high >= bot) g_fvgs[k].touched = true;
         if(g_fvgs[k].touched && corpo <= -avgB * InpFVG_DispMult && r[n - 1].close < bot && g_htfDir < 0)
           {
            g_fvgSig = -1; g_fvgTop = top; g_fvgBot = bot; g_fvgAlvo = UltimoFundo(r, n);
            g_fvgs[k].used = true;
           }
        }
     }
   g_fvgVivo = 0; for(int k = 0; k < ArraySize(g_fvgs); k++) if(!g_fvgs[k].used) g_fvgVivo++;
  }

void DesenharZonasChart()
  {
   ObjectsDeleteAll(0, P + "ZN");
   int secE = PeriodSeconds(InpEstr_TF), secF = PeriodSeconds(InpFVG_TF);
   for(int z = 0; z < ArraySize(g_zonasDS); z++)
     {
      if(!g_zonasDS[z].ativo) continue;
      string nm = P + "ZN_" + IntegerToString(z);
      ObjectCreate(0, nm, OBJ_RECTANGLE, 0, g_zonasDS[z].t, g_zonasDS[z].bot, g_zonasDS[z].t + secE * 40, g_zonasDS[z].top);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, g_zonasDS[z].tipo > 0 ? C'22,163,74' : C'220,38,38');
      ObjectSetInteger(0, nm, OBJPROP_FILL, true); ObjectSetInteger(0, nm, OBJPROP_BACK, true);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
     }
   for(int k = 0; k < ArraySize(g_fvgs); k++)
     {
      if(g_fvgs[k].used) continue;
      string nm = P + "ZN_F" + IntegerToString(k);
      ObjectCreate(0, nm, OBJ_RECTANGLE, 0, g_fvgs[k].t, g_fvgs[k].bot, g_fvgs[k].t + secF * (g_fvgs[k].idades + 6), g_fvgs[k].top);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, g_fvgs[k].dir > 0 ? C'0,150,220' : C'250,204,21');
      ObjectSetInteger(0, nm, OBJPROP_FILL, true); ObjectSetInteger(0, nm, OBJPROP_BACK, true);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
     }
  }

bool ForcaDe(const ENUM_TIMEFRAMES tf, const int sh, double &fc, double &fv, double &vr, string &cl, color &cc)
  {
   MqlRates r[]; ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, tf, 0, InpMediaVol + sh + 2, r);
   if(n < InpMediaVol + sh + 1 || ArraySize(r) < n) return false;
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
   return true;
  }

void CalcForca()
  {
   ForcaDe(_Period, 0, g_fC, g_fV, g_vol, g_cls, g_clsCor);
   string c2; color cc2;
   ForcaDe(_Period, 1, g_cfC, g_cfV, g_cvol, c2, cc2);
  }

void CalcBias()
  {
   ENUM_TIMEFRAMES tfs[3] = {PERIOD_M5, PERIOD_M15, PERIOD_H1};
   g_bias = 0;
   for(int k = 0; k < 3; k++) { MqlRates x[]; if(CopyRates(_Symbol, tfs[k], 0, 1, x) == 1) g_bias += (x[0].close > x[0].open) ? 1 : ((x[0].close < x[0].open) ? -1 : 0); }
  }

//--- CANDLES DE 10 SEGUNDOS ------------------------------------------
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
      ArrayResize(bars, maxBars);
      for(int i = 0; i < maxBars; i++) bars[i] = trim[i];
      return maxBars;
     }
   return n;
  }

void CalcMA_Array(const double &src[], const int n, const int periodo, const ENUM_MA_TIPO tipo, double &out[])
  {
   ArrayResize(out, n);
   if(n <= 0 || periodo <= 0 || ArraySize(src) < n) return;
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

void Calc10s()
  {
   ulong now = GetTickCount();
   if(now - g_last10 < 150) return;
   g_last10 = now;

   Bar10 bars[];
   int n = ColetarBars10s(g_Qtd10s + 60, bars);
   if(n < 6 || ArraySize(bars) < n) { g10n = 0; AvaliarExaustao10s(); return; }

   ArrayResize(g10o, n); ArrayResize(g10h, n); ArrayResize(g10l, n); ArrayResize(g10c, n);
   ArrayResize(g10tr, n); ArrayResize(g10atr, n); ArrayResize(g10buy, n); ArrayResize(g10sell, n);
   ArrayResize(g10bd, n); ArrayResize(g10vol, n);

   for(int i = 0; i < n; i++)
     {
      if(g_10sHA)
        {
         g10c[i] = (bars[i].open + bars[i].high + bars[i].low + bars[i].close) / 4.0;
         g10o[i] = (i == 0) ? (bars[0].open + bars[0].close) / 2.0 : (g10o[i - 1] + g10c[i - 1]) / 2.0;
         g10h[i] = MathMax(bars[i].high, MathMax(g10o[i], g10c[i]));
         g10l[i] = MathMin(bars[i].low,  MathMin(g10o[i], g10c[i]));
        }
      else { g10o[i] = bars[i].open; g10h[i] = bars[i].high; g10l[i] = bars[i].low; g10c[i] = bars[i].close; }
      g10vol[i] = bars[i].vol;

      double tr = (i == 0) ? (bars[0].high - bars[0].low)
                  : MathMax(bars[i].high - bars[i].low, MathMax(MathAbs(bars[i].high - bars[i - 1].close), MathAbs(bars[i].low - bars[i - 1].close)));
      g10atr[i] = (i == 0) ? tr : (g10atr[i - 1] * 9.0 + tr) / 10.0;

      double nLoss = 1.8 * g10atr[i];
      if(i == 0) g10tr[i] = g10c[0] - nLoss;
      else
        {
         if(g10c[i] > g10tr[i - 1] && g10c[i - 1] > g10tr[i - 1]) g10tr[i] = MathMax(g10tr[i - 1], g10c[i] - nLoss);
         else if(g10c[i] < g10tr[i - 1] && g10c[i - 1] < g10tr[i - 1]) g10tr[i] = MathMin(g10tr[i - 1], g10c[i] + nLoss);
         else if(g10c[i] > g10tr[i - 1]) g10tr[i] = g10c[i] - nLoss;
         else g10tr[i] = g10c[i] + nLoss;
        }
      g10buy[i]  = (i > 0 && g10c[i - 1] < g10tr[i - 1] && g10c[i] > g10tr[i]);
      g10sell[i] = (i > 0 && g10c[i - 1] > g10tr[i - 1] && g10c[i] < g10tr[i]);
     }
   g_10sDir = (g10c[n - 1] > g10tr[n - 1]) ? 1 : -1;

   CalcMA_Array(g10c, n, InpMA1_Periodo, InpMA1_Tipo, g10m1);
   CalcMA_Array(g10c, n, InpMA2_Periodo, InpMA2_Tipo, g10m2);
   CalcMA_Array(g10c, n, InpMA3_Periodo, InpMA3_Tipo, g10m3);

   ArrayInitialize(g10bd, 0);
   double soma = 0.0;
   for(int i = 0; i < n; i++) soma += MathAbs(bars[i].close - bars[i].open);
   double meanBody = soma / n;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double spr = (ask > 0.0 && bid > 0.0) ? (ask - bid) : _Point;
   double minMove = spr * InpMinMoveSpreadMult;
   if(meanBody > 0.0 && n >= InpImpulseCandles + InpBreakBars + 3)
     {
      for(int i = n - 1; i >= InpImpulseCandles + InpBreakBars; i--)
        {
         bool up = true, dn = true; double somaMove = 0.0;
         for(int k = 0; k < InpImpulseCandles; k++)
           {
            int j = i - k;
            double corpo = bars[j].close - bars[j].open;
            if(corpo <= 0.0 || MathAbs(corpo) < meanBody * InpBodyMult) up = false;
            if(corpo >= 0.0 || MathAbs(corpo) < meanBody * InpBodyMult) dn = false;
            somaMove += MathAbs(corpo);
           }
         if(!up && !dn) continue;
         if(somaMove < minMove) continue;
         double hi = bars[i - InpImpulseCandles].high, lo = bars[i - InpImpulseCandles].low;
         for(int k = InpImpulseCandles + 1; k <= InpBreakBars; k++)
           {
            int j = i - k; if(j < 0) break;
            hi = MathMax(hi, bars[j].high); lo = MathMin(lo, bars[j].low);
           }
         if(up && bars[i].close < hi) continue;
         if(dn && bars[i].close > lo) continue;
         g10bd[i] = up ? 1 : -1;
        }
     }
   g10n = n;
   AvaliarExaustao10s();
  }

//--- EXECUCAO DE ORDENS & AUTOMACAO ---------------------------------
double AlvoEfetivoUSD() { return MathMax(InpAlvoMinimoUSD, g_AlvoUSD); }

bool CalcSLTP(const bool buy, const double entry, const double lot, double &sl, double &tp)
  {
   if(!LicencaOk()) return false;
   double stopLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double tpD = DistMoney(lot, AlvoEfetivoUSD()), slD = DistMoney(lot, InpStopUSD);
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

bool EnviarMercado(const bool buy, const double lot, const string cmt)
  {
   if(BloqueadoPorCorrecao(buy))
     {
      g_StatusAuto = buy ? "CORRECAO 95%: COMPRA SEGURA" : "CORRECAO 95%: VENDA SEGURA";
      return false;
     }
   double entry = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(!PodeEnviar(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, lot, entry))
     {
      g_StatusAuto = TerminalSincronizado() ? "GATE: SEM MARGEM" : "GATE: SEM SINCRONIA";
      return false;
     }
   double sl, tp;
   if(!CalcSLTP(buy, entry, lot, sl, tp)) return false;
   bool ok = buy ? trade.Buy(lot, _Symbol, 0, sl, tp, cmt) : trade.Sell(lot, _Symbol, 0, sl, tp, cmt);
   g_UltRet = StringFormat("%u %s", trade.ResultRetcode(), trade.ResultRetcodeDescription());
   if(!ok) { g_StatusAuto = "FALHA " + g_UltRet; AddLog("ENVIO FALHOU: " + g_UltRet); return false; }
   g_ultimoEnvioMs = GetTickCount64();
   return true;
  }

bool EnviarComSLTP(const bool buy, const double lot, double sl, double tp, const string cmt)
  {
   if(BloqueadoPorCorrecao(buy))
     {
      g_StatusAuto = buy ? "CORRECAO 95%: COMPRA SEGURA" : "CORRECAO 95%: VENDA SEGURA";
      return false;
     }
   double entry = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(!PodeEnviar(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, lot, entry))
     {
      g_StatusAuto = TerminalSincronizado() ? "GATE: SEM MARGEM" : "GATE: SEM SINCRONIA";
      return false;
     }
   double stopLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   if(buy) { sl = NormalizeDouble(MathMin(sl, entry - stopLvl - _Point), _Digits); tp = NormalizeDouble(MathMax(tp, entry + stopLvl + _Point), _Digits); }
   else    { sl = NormalizeDouble(MathMax(sl, entry + stopLvl + _Point), _Digits); tp = NormalizeDouble(MathMin(tp, entry - stopLvl - _Point), _Digits); }
   bool ok = buy ? trade.Buy(lot, _Symbol, 0, sl, tp, cmt) : trade.Sell(lot, _Symbol, 0, sl, tp, cmt);
   g_UltRet = StringFormat("%u %s", trade.ResultRetcode(), trade.ResultRetcodeDescription());
   if(!ok) { g_StatusAuto = "FALHA " + g_UltRet; AddLog("ESTRAT FALHOU: " + g_UltRet); return false; }
   g_ultimoEnvioMs = GetTickCount64();
   return true;
  }

void OrdemPendenteManual(const bool buy, const int tipo)
  {
   if(BloqueadoPorCorrecao(buy)) { g_StatusAuto = "PEND: EXAUSTAO 95%"; AddLog(g_StatusAuto); return; }
   double lotG = NormLot(g_Lote);
   double pxG = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(!PodeEnviar(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, lotG, pxG)) { g_StatusAuto = "PEND: GATE BLOQUEOU"; AddLog(g_StatusAuto); return; }
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double d = g_DistPend * _Point, off = InpOffsetStopLimit * _Point, lot = lotG, sl, tp;
   if(tipo == 0) { double pr = NormalizeDouble(buy ? ask - d : bid + d, _Digits); if(CalcSLTP(buy, pr, lot, sl, tp)) { if(buy) trade.BuyLimit(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GP LIMIT"); else trade.SellLimit(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GP LIMIT"); } }
   else if(tipo == 1) { double pr = NormalizeDouble(buy ? ask + d : bid - d, _Digits); if(CalcSLTP(buy, pr, lot, sl, tp)) { if(buy) trade.BuyStop(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GP STOP"); else trade.SellStop(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GP STOP"); } }
   else { double trig = NormalizeDouble(buy ? ask + d : bid - d, _Digits), lim = NormalizeDouble(buy ? trig - off : trig + off, _Digits); if(CalcSLTP(buy, lim, lot, sl, tp)) trade.OrderOpen(_Symbol, buy ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT, lot, lim, trig, sl, tp, ORDER_TIME_GTC, 0, "GP STOPLIMIT"); }
  }

void GridPendentes(const bool buy)
  {
   if(BloqueadoPorCorrecao(buy)) { g_StatusAuto = "GRID: EXAUSTAO 95%"; AddLog(g_StatusAuto); return; }
   double lotG = NormLot(g_Lote);
   double pxG = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(!PodeEnviar(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, lotG, pxG)) { g_StatusAuto = "GRID: GATE BLOQUEOU"; AddLog(g_StatusAuto); return; }
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), lot = lotG;
   for(int k = 1; k <= g_GridN; k++)
     {
      double d = g_GridDist * _Point * k, sl, tp;
      double pr = NormalizeDouble(g_GridStop ? (buy ? ask + d : bid - d) : (buy ? ask - d : bid + d), _Digits);
      if(!CalcSLTP(buy, pr, lot, sl, tp)) continue;
      if(g_GridStop) { if(buy) trade.BuyStop(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GP GRID STP"); else trade.SellStop(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GP GRID STP"); }
      else           { if(buy) trade.BuyLimit(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GP GRID LMT"); else trade.SellLimit(lot, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GP GRID LMT"); }
     }
  }

void Rajada(const bool buy)
  {
   double lot = NormLot(g_Lote);
   for(int k = 1; k <= g_RajadaAuto; k++)
      if(!EnviarMercado(buy, lot, "GP RAJADA " + IntegerToString(k))) break;
  }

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
   if(ContarPosicoes() == 0) { g_MetaAtingida = false; g_PicoLucroUSD = 0.0; return; }
   double meta = MathMax(InpAlvoMinimoUSD, InpMetaDisparoUSD), recuo = MathMax(0.01, InpTravaLucroUSD), lucro = LucroEA();

   if(InpPerdaMaxUSD > 0.0 && lucro <= -InpPerdaMaxUSD)
     {
      FecharTudo(); CancelarPendentes();
      g_lastTradeBar = iTime(_Symbol, _Period, 0);
      g_MetaAtingida = false; g_PicoLucroUSD = 0.0;
      AddLog(StringFormat("PERDA MAX %.2f -> FECHOU TUDO", lucro));
      return;
     }

   if(lucro > g_PicoLucroUSD) g_PicoLucroUSD = lucro;
   if(!g_MetaAtingida && lucro >= meta) { g_MetaAtingida = true; CancelarPendentes(); AddLog(StringFormat("META $%.2f ARMADA", lucro)); }
   if(!g_MetaAtingida) return;
   double piso = InpDeixarLucroCorrer ? MathMax(meta, g_PicoLucroUSD - recuo) : meta;
   if(lucro < piso)
     {
      FecharTudo(); CancelarPendentes();
      AddLog(StringFormat("TRAVA: fechou $%.2f (pico %.2f)", lucro, g_PicoLucroUSD));
      g_MetaAtingida = false; g_PicoLucroUSD = 0.0;
     }
  }

void DisparoManual(const bool buy, const int quantidade)
  {
   int n = MathMax(1, MathMin(20, quantidade));
   double lot = NormLot(g_Lote);
   int env = 0;
   for(int k = 1; k <= n; k++)
     {
      if(EnviarMercado(buy, lot, "GP METRALHA " + IntegerToString(k))) env++;
      else break;
     }
   AddLog(StringFormat("METRALHA %s %d/%d", buy ? "BUY" : "SELL", env, n));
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
   if(g10n > 3 && ArraySize(g10bd) >= g10n)
     {
      int rj = (g10bd[g10n - 1] != 0) ? g10bd[g10n - 1] : g10bd[g10n - 2];
      AddVoto("Rajada 10s", rj, 1);
     }
   AddVoto("Forca",    (g_cfC >= InpForcaMin) ? 1 : ((g_cfV >= InpForcaMin) ? -1 : 0), 1);
   if(g_UseRev)
     {
      int rev = 0;
      if(g_cfV >= InpExtremoForca && g_fC > g_cfC) rev = 1;
      else if(g_cfC >= InpExtremoForca && g_fV > g_cfV) rev = -1;
      AddVoto("Reversao", rev, 1);
     }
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
   if(g_EstrOn) { AddVoto("Estrutura", g_trend, 1); if(g_zonaSig != 0) AddVoto("Zona D/S", g_zonaSig, 2); }
   if(g_FvgOn)  { AddVoto("HTF", g_htfDir, 1); if(g_fvgSig != 0) AddVoto("FVG", g_fvgSig, 2); }
   AddVoto("M15 Fluxo", g_M15Dir, 1);

   g_vDecisao = "AGUARDA";
   if(g_vBuy  >= InpMinVotosCompra && g_vSell <= InpMaxVotosContra && g_vBuy  > g_vSell) g_vDecisao = "COMPRA";
   if(g_vSell >= InpMinVotosVenda  && g_vBuy  <= InpMaxVotosContra && g_vSell > g_vBuy)  g_vDecisao = "VENDA";
  }

bool HorizontePermite(const bool wantBuy)
  {
   int dir = wantBuy ? 1 : -1;
   bool microOk = g_UseMicro && InpAtivarMicro && (g_10sDir == dir);
   bool medioOk = g_UseMedio && InpAtivarMedio && (g_M15Dir == dir || g_bias == dir || g_zonaSig == dir || g_fvgSig == dir);
   bool longoOk = g_UseLongo && InpAtivarLongo && (g_htfDir == dir || g_trend == dir) && (g_M15Dir == dir || g_M15Dir == 0);

   if(g_ModoHorizonte == MODO_MICRO) return microOk;
   if(g_ModoHorizonte == MODO_MEDIO) return medioOk;
   if(g_ModoHorizonte == MODO_LONGO) return longoOk;
   return (microOk || medioOk || longoOk);
  }

//=== MOTOR FUNIL (Implementacao: MetaTrader Assistant) ==============
// Funil de 4 etapas para RECUSAR entradas, nao para acertar mais:
//   1) MACRO  : preco x EMA e inclinacao em H4 + D1 (sentimento maior)
//   2) DIRECAO: M15 + M5, 2 de 3 votos (BB base, EMA9 x EMA21, MACD)
//   3) ESPACO : quanto do ATR(M1) ainda resta depois do candle atual
//   4) GATILHO: candle de 10s apontando no mesmo sentido
// Geometria SEMPRE em PONTOS derivada do ATR(M1): alvo/stop em dolar com
// lote alto produz alvo menor que o spread (expectativa negativa).
double FunilSpreadPts()
  {
   // Em sinteticos SYMBOL_SPREAD retorna 0; o spread real e ask - bid.
   double sp = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / _Point;
   return (sp > 0.0) ? sp : 0.0;
  }

int FunilVotoMacro(const ENUM_TIMEFRAMES tf, const int h)
  {
   if(h == INVALID_HANDLE) return 0;
   int slope = MathMax(1, InpFunilMacroSlope);
   int need  = slope + 1;
   double ma[]; ArraySetAsSeries(ma, true);
   if(CopyBuffer(h, 0, 0, need, ma) < need) return 0;
   double cl[]; ArraySetAsSeries(cl, true);
   if(CopyClose(_Symbol, tf, 0, 2, cl) < 2) return 0;

   int vPreco = (cl[0] > ma[0]) ? 1 : ((cl[0] < ma[0]) ? -1 : 0);
   int vIncl  = (ma[0] > ma[slope]) ? 1 : ((ma[0] < ma[slope]) ? -1 : 0);
   if(vPreco == 0 || vIncl == 0) return 0;
   if(vPreco != vIncl) return 0;
   return vPreco;
  }

int FunilVotoDirecao(const int idx, const ENUM_TIMEFRAMES tf)
  {
   double cl[]; ArraySetAsSeries(cl, true);
   if(CopyClose(_Symbol, tf, 0, 3, cl) < 3) return 0;

   int votos = 0, lidos = 0;
   double bb[]; ArraySetAsSeries(bb, true);
   if(hFunilBol[idx] != INVALID_HANDLE && CopyBuffer(hFunilBol[idx], 0, 0, 2, bb) >= 2 && bb[0] > 0.0)
     {
      votos += (cl[0] > bb[0]) ? 1 : ((cl[0] < bb[0]) ? -1 : 0);
      lidos++;
     }
   double mf[]; ArraySetAsSeries(mf, true);
   double ms[]; ArraySetAsSeries(ms, true);
   if(hFunilMaF[idx] != INVALID_HANDLE && hFunilMaS[idx] != INVALID_HANDLE &&
      CopyBuffer(hFunilMaF[idx], 0, 0, 2, mf) >= 2 && CopyBuffer(hFunilMaS[idx], 0, 0, 2, ms) >= 2)
     {
      votos += (mf[0] > ms[0]) ? 1 : ((mf[0] < ms[0]) ? -1 : 0);
      lidos++;
     }
   double md[]; ArraySetAsSeries(md, true);
   double sg[]; ArraySetAsSeries(sg, true);
   if(hFunilMacd[idx] != INVALID_HANDLE &&
      CopyBuffer(hFunilMacd[idx], 0, 0, 2, md) >= 2 && CopyBuffer(hFunilMacd[idx], 1, 0, 2, sg) >= 2)
     {
      votos += (md[0] > sg[0]) ? 1 : ((md[0] < sg[0]) ? -1 : 0);
      lidos++;
     }

   if(lidos < 2) return 0;
   if(votos >= 2) return 1;
   if(votos <= -2) return -1;
   return 0;
  }

void FunilAvaliar(int &dir, double &slPts, double &tpPts)
  {
   dir = 0; slPts = 0.0; tpPts = 0.0;
   g_fSpread = FunilSpreadPts();
   if(g_fSpread <= 0.0) { g_fEstado = "SEM SPREAD"; return; }

   if(InpFunilMaxSpreadPts > 0 && g_fSpread > (double)InpFunilMaxSpreadPts)
     { g_fEstado = StringFormat("SPREAD ALTO (%.0f > %d)", g_fSpread, InpFunilMaxSpreadPts); return; }

   double atrArr[]; ArraySetAsSeries(atrArr, true);
   if(hFunilAtr == INVALID_HANDLE || CopyBuffer(hFunilAtr, 0, 0, 3, atrArr) < 3)
     { g_fEstado = "SEM ATR"; return; }
   g_fAtrPts = atrArr[0] / _Point;
   if(g_fAtrPts <= 0.0) { g_fEstado = "SEM ATR"; return; }

   //--- ETAPA 1: MACRO
   int vA = FunilVotoMacro(InpFunilMacroA, hFunilMacro[0]);
   int vB = FunilVotoMacro(InpFunilMacroB, hFunilMacro[1]);
   int macro = vA + vB;
   if(macro == 0) { g_fEstado = "BLOQUEADO: MACRO"; return; }
   int d = (macro > 0) ? 1 : -1;

   //--- ETAPA 2: DIRECAO (M15 e M5 precisam concordar)
   int dA = FunilVotoDirecao(0, InpFunilDirA);
   int dB = FunilVotoDirecao(1, InpFunilDirB);
   if(dA != d || dB != d) { g_fEstado = "BLOQUEADO: DIRECAO"; return; }

   //--- ETAPA 3: ESPACO (quanto do ATR do candle M1 ainda sobra)
   double hi = iHigh(_Symbol, PERIOD_M1, 0);
   double lo = iLow(_Symbol, PERIOD_M1, 0);
   double cl = iClose(_Symbol, PERIOD_M1, 0);
   if(hi <= 0.0 || lo <= 0.0 || cl <= 0.0) { g_fEstado = "SEM CANDLE M1"; return; }
   g_fConsumido = (d > 0) ? (cl - lo) / _Point : (hi - cl) / _Point;
   if(g_fConsumido < 0.0) g_fConsumido = 0.0;
   g_fRestante = g_fAtrPts - g_fConsumido;
   if(g_fRestante < InpFunilFolgaSpread * g_fSpread)
     {
      g_fEstado = StringFormat("ESTICADO (resta %.0f < %.0f)", g_fRestante, InpFunilFolgaSpread * g_fSpread);
      return;
     }

   //--- ETAPA 4: GATILHO 10s
   if(InpFunilExigirMicro)
     {
      bool microOk = (g_10sDir == d) && ((d > 0) ? (g_fC >= 55.0) : (g_fC <= 45.0));
      if(!microOk) { g_fEstado = StringFormat("ESPERA GATILHO 10s (dir=%d forca=%.0f)", g_10sDir, g_fC); return; }
     }

   //--- GEOMETRIA em pontos
   slPts = MathMax((double)InpFunilSlMinPts, InpFunilSlAtr * g_fAtrPts);
   tpPts = MathMax((double)InpFunilTpMinPts, InpFunilTpAtr * g_fAtrPts);
   if(tpPts < 8.0 * g_fSpread)
     {
      g_fEstado = StringFormat("BLOQUEADO: ALVO %.0f vs SPREAD %.0f", tpPts, g_fSpread);
      return;
     }

   dir = d;
   g_fEstado = "ENTRA";
  }

double FunilLote(const double slPts)
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(ts <= 0.0) ts = _Point;
   if(tv <= 0.0 || slPts <= 0.0) return NormLot(InpLote);
   double valorPontoPorLote = tv * (_Point / ts);
   if(valorPontoPorLote <= 0.0) return NormLot(InpLote);
   double riscoUSD = AccountInfoDouble(ACCOUNT_BALANCE) * InpFunilRiscoPct / 100.0;
   double lot = riscoUSD / (slPts * valorPontoPorLote);
   if(lot <= 0.0) lot = InpLote;
   return NormLot(lot);
  }

void FunilGestao()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != (ulong)InpMagic) continue;
      if(StringFind(PositionGetString(POSITION_COMMENT), "FUNIL") < 0) continue;

      double entry = PositionGetDouble(POSITION_PRICE_OPEN);
      double cur   = PositionGetDouble(POSITION_PRICE_CURRENT);
      double sl    = PositionGetDouble(POSITION_SL);
      double tp    = PositionGetDouble(POSITION_TP);
      bool   ehBuy = ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      long   tOpen = (long)PositionGetInteger(POSITION_TIME);

      if(InpFunilMaxMinutos > 0 && tOpen > 0 && (TimeCurrent() - (datetime)tOpen) >= (long)InpFunilMaxMinutos * 60)
        {
         trade.PositionClose(tk);
         AddLog("FUNIL SAIDA POR TEMPO");
         continue;
        }

      if(InpFunilBreakeven && sl > 0.0 && entry > 0.0)
        {
         double risco = MathAbs(entry - sl);
         double ganho = ehBuy ? (cur - entry) : (entry - cur);
         if(risco > 0.0 && ganho >= risco)
           {
            double novo = NormalizeDouble(ehBuy ? entry + _Point * 10.0 : entry - _Point * 10.0, _Digits);
            bool melhora = ehBuy ? (novo > sl) : (novo < sl);
            if(melhora && MathAbs(novo - cur) > _Point * 20.0)
               trade.PositionModify(tk, novo, tp);
           }
        }
     }
  }

void FunilAutomacao()
  {
   if(!g_AutoTrade) { g_fEstado = "AUTO DESLIGADO"; return; }
   if(!LicencaOk()) { g_fEstado = "LICENCA EXPIRADA"; return; }
   if(InpExigirSincronia && !TerminalSincronizado()) { g_fEstado = "SEM SINCRONIA"; return; }

   FunilGestao();

   int posAtual = ContarPosicoes();
   if(posAtual >= InpMaxPos) { g_fEstado = StringFormat("MAX POS %d/%d", posAtual, InpMaxPos); return; }
   if(g_fUltimaOrdem > 0 && (TimeCurrent() - g_fUltimaOrdem) < (long)InpFunilCooldownSeg)
     { g_fEstado = "COOLDOWN"; return; }

   int dir = 0; double slPts = 0.0, tpPts = 0.0;
   FunilAvaliar(dir, slPts, tpPts);
   if(dir == 0) return;

   double lot = FunilLote(slPts);
   if(lot <= 0.0) { g_fEstado = "LOTE INVALIDO"; return; }

   double entry = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(entry <= 0.0) { g_fEstado = "SEM PRECO"; return; }
   double sl = NormalizeDouble(dir > 0 ? entry - slPts * _Point : entry + slPts * _Point, _Digits);
   double tp = NormalizeDouble(dir > 0 ? entry + tpPts * _Point : entry - tpPts * _Point, _Digits);
   if(!PodeEnviar(dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, lot, entry))
     { g_fEstado = "GATE: MARGEM/SINCRONIA"; return; }

   bool ok = (dir > 0) ? trade.Buy(lot, _Symbol, 0.0, sl, tp, "FUNIL BUY")
                       : trade.Sell(lot, _Symbol, 0.0, sl, tp, "FUNIL SELL");
   g_UltRet = StringFormat("%u %s", trade.ResultRetcode(), trade.ResultRetcodeDescription());
   if(!ok)
     {
      g_fEstado = "FALHA " + g_UltRet;
      AddLog("FUNIL FALHOU: " + g_UltRet);
      return;
     }

   g_fUltimaOrdem = TimeCurrent();
   g_fEstado = "EXECUTADO";
   g_StatusAuto = StringFormat("FUNIL %s lote %.2f SL %.0f TP %.0f pts",
                               dir > 0 ? "COMPRA" : "VENDA", lot, slPts, tpPts);
   AddLog(g_StatusAuto);
  }

void Automacao()
  {
   if(InpMotorFunil) { FunilAutomacao(); return; }
   if(!g_AutoTrade) { g_StatusAuto = "AUTO DESLIGADO"; return; }
   if(!LicencaOk()) { g_StatusAuto = "LICENCA EXPIRADA"; return; }
   if(InpExigirSincronia && !TerminalSincronizado()) { g_StatusAuto = "SEM SINCRONIA COM SERVIDOR"; return; }
   int posAtual = ContarPosicoes();
   if(posAtual >= InpMaxPos) { g_StatusAuto = StringFormat("MAX POS (%d/%d)", posAtual, InpMaxPos); return; }

   if(DentroCooldown()) { g_StatusAuto = "COOLDOWN SEMI-HFT"; return; }
   datetime bar = iTime(_Symbol, _Period, 0);
   if(!InpSemiHFT || MQLInfoInteger(MQL_TESTER))
      if(bar == g_lastTradeBar) { g_StatusAuto = "AGUARDANDO PROX. CANDLE"; return; }

   bool bt = (g_UseUT && g_sigBuy);
   bool st = (g_UseUT && g_sigSell);
   if(InpGatilhoConsenso)
     {
      if(g_vDecisao == "COMPRA") bt = true;
      if(g_vDecisao == "VENDA")  st = true;
     }

   if(bt && BloqueadoPorCorrecao(true))  { bt = false; g_StatusAuto = "CORRECAO 95%: COMPRA SEGURA"; }
   if(st && BloqueadoPorCorrecao(false)) { st = false; g_StatusAuto = "CORRECAO 95%: VENDA SEGURA"; }
   if(bt && !HorizontePermite(true))     { bt = false; g_StatusAuto = "FILTRO HORIZONTE [" + HorizonteNome() + "]"; }
   if(st && !HorizontePermite(false))    { st = false; g_StatusAuto = "FILTRO HORIZONTE [" + HorizonteNome() + "]"; }

   if(!bt && !st) { if(g_AlvoExaustaoDir == 0 && StringFind(g_StatusAuto, "CORRECAO") < 0 && StringFind(g_StatusAuto, "FILTRO HORIZONTE") < 0) g_StatusAuto = "FILTRANDO ENTRADA..."; return; }
   if(g_cvol < InpVolMin) { g_StatusAuto = StringFormat("VOL BAIXO (%.2f < %.2f)", g_cvol, InpVolMin); return; }
   if(InpMaxSpread > 0 && SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > InpMaxSpread) { g_StatusAuto = "SPREAD ALTO"; return; }

   if(InpGatilhoEstrategia)
     {
      double atrE = (g_atrNow > 0) ? g_atrNow : _Point * 10;
      bool btV = false, stV = false; double vSL = 0, vTP = 0;
      if(bt && g_EstrOn && g_zonaSig > 0 && g_trend > 0)
        {
         double entry = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         double sl = g_zonaBot - atrE * 0.15, tp = g_zonaAlvo;
         if(tp > entry && (tp - entry) / MathMax(_Point, entry - sl) >= InpEstr_RRmin) { btV = true; vSL = sl; vTP = tp; }
        }
      else if(st && g_EstrOn && g_zonaSig < 0 && g_trend < 0)
        {
         double entry = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         double sl = g_zonaTop + atrE * 0.15, tp = g_zonaAlvo;
         if(tp < entry && (entry - tp) / MathMax(_Point, sl - entry) >= InpEstr_RRmin) { stV = true; vSL = sl; vTP = tp; }
        }
      if(!btV && !stV && g_FvgOn && g_fvgSig != 0 && g_htfDir == g_fvgSig)
        {
         if(bt && g_fvgSig > 0)
           {
            double entry = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
            double sl = g_fvgBot - atrE * 0.15, tp = g_fvgAlvo;
            if(tp > entry && (tp - entry) / MathMax(_Point, entry - sl) >= InpFVG_RRmin) { btV = true; vSL = sl; vTP = tp; }
           }
         else if(st && g_fvgSig < 0)
           {
            double entry = SymbolInfoDouble(_Symbol, SYMBOL_BID);
            double sl = g_fvgTop + atrE * 0.15, tp = g_fvgAlvo;
            if(tp < entry && (entry - tp) / MathMax(_Point, sl - entry) >= InpFVG_RRmin) { stV = true; vSL = sl; vTP = tp; }
           }
        }
      if(btV || stV)
        {
         bool ok2 = btV ? EnviarComSLTP(true, NormLot(g_Lote), vSL, vTP, "GP ESTRAT BUY")
                        : EnviarComSLTP(false, NormLot(g_Lote), vSL, vTP, "GP ESTRAT SELL");
         if(ok2)
           {
            g_lastTradeBar = bar; g_StatusAuto = "SINAL ESTRATEGIA GP!";
            AddLog(StringFormat("GP ESTRAT %s SL=%.5f TP=%.5f", btV ? "BUY" : "SELL", vSL, vTP));
            g_zonaSig = 0; g_fvgSig = 0;
            return;
           }
        }
     }

   int n = MathMax(1, MathMin(InpMaxPos - posAtual, g_RajadaAuto));
   bool ok = false;
   if(bt && !st && g_vDecisao == "COMPRA")
     {
      for(int k = 1; k <= n; k++) if(EnviarMercado(true, NormLot(g_Lote), "GP COMPRA " + IntegerToString(k))) ok = true;
      if(ok) { g_lastTradeBar = bar; g_StatusAuto = "COMPRA EXECUTADA!"; AddLog(StringFormat("GP COMPRA x%d [%s]", n, HorizonteNome())); }
     }
   else if(st && !bt && g_vDecisao == "VENDA")
     {
      for(int k = 1; k <= n; k++) if(EnviarMercado(false, NormLot(g_Lote), "GP VENDA " + IntegerToString(k))) ok = true;
      if(ok) { g_lastTradeBar = bar; g_StatusAuto = "VENDA EXECUTADA!"; AddLog(StringFormat("GP VENDA x%d [%s]", n, HorizonteNome())); }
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
   EnviarMercado(tipo != POSITION_TYPE_BUY, NormLot(g_Lote), "GP REVERSAO");
   AddLog("REVERSAO de posicao");
  }

//+------------------------------------------------------------------+
//| GEOMETRIA & CANVAS (AREAS A, B, C + TOPBAR)                      |
//+------------------------------------------------------------------+
bool Geometria()
  {
   int W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(W < 600 || H < 300) return false;
   g_W = W; g_H = H;
   int barH = MathMax(24, (int)MathRound(26 * g_UIScale));
   int areaAH = (int)MathRound(H * ClampVal(InpAltAreaAPct, 45.0, 82.0) / 100.0);
   int halfW = W / 2;
   g_barH = barH; g_centroH = areaAH - barH;

   int sx = (int)ClampVal(g_offX, -250, 250);
   int sy = (int)ClampVal(g_offY, -150, 150);

   // Area A (Maior / Principal)
   g_px[0] = (int)ClampVal(sx, 0, MathMax(0, W - 160));
   g_py[0] = barH;
   g_pw[0] = MathMax(120, W - g_px[0] - g_scaleW - 2);
   g_ph[0] = MathMax(60, areaAH - barH);

   // Area B (Inferior Esquerda)
   g_px[1] = (int)ClampVal(sx, 0, MathMax(0, halfW - 60));
   g_py[1] = (int)ClampVal(areaAH + 2 + sy, barH, MathMax(barH, H - 50));
   g_pw[1] = MathMax(80, halfW - g_px[1] - 2);
   g_ph[1] = MathMax(45, H - g_py[1]);

   // Area C (Inferior Direita)
   g_px[2] = (int)ClampVal(halfW + 2 + sx, 0, MathMax(0, W - 120));
   g_py[2] = (int)ClampVal(areaAH + 2 + sy, barH, MathMax(barH, H - 50));
   g_pw[2] = MathMax(80, W - g_px[2] - g_scaleW - 2);
   g_ph[2] = MathMax(45, H - g_py[2]);

   // TopBar (3)
   g_px[3] = 0;
   g_py[3] = 0;
   g_pw[3] = MathMax(120, W - g_scaleW - 2);
   g_ph[3] = barH - 2;

   ChartSetDouble(0, CHART_SHIFT_SIZE, MathMin(60.0, MathMax(5.0, (g_scaleW + 6) * 100.0 / (double)W)));
   return true;
  }

bool EnsureCanvas(const int p)
  {
   string nm = P + "CV" + IntegerToString(p);
   if(!g_cvOk[p])
     {
      if(!g_cv[p].CreateBitmapLabel(0, 0, nm, g_px[p], g_py[p], g_pw[p], g_ph[p], COLOR_FORMAT_ARGB_NORMALIZE)) return false;
      g_cvOk[p] = true;
      ObjectSetInteger(0, nm, OBJPROP_BACK, false);
      ObjectSetInteger(0, nm, OBJPROP_ZORDER, 0);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
     }
   else
     {
      if(g_cv[p].Width() != g_pw[p] || g_cv[p].Height() != g_ph[p]) g_cv[p].Resize(g_pw[p], g_ph[p]);
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, g_px[p]);
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, g_py[p]);
     }
   return true;
  }

void Txt(CCanvas &cv, const int x, const int y, const string s, const color c, const int fs, const bool bold = false, const uchar a = 255)
  {
   cv.FontSet("Segoe UI", fs, bold ? FW_BOLD : FW_NORMAL);
   cv.TextOut(x, y, s, ColorToARGB(c, a));
  }

void BoxP(CCanvas &cv, const int x1, const int y1, const int x2, const int y2)
  {
   uchar bgA = (g_BgIdx == 0) ? 235 : ((g_BgIdx == 1) ? 255 : 165);
   color bgC = (g_BgIdx == 1) ? clrBlack : C'18,24,34';
   cv.FillRectangle(x1, y1, x2, y2, ColorToARGB(bgC, bgA));
   if(g_Contorno) cv.Rectangle(x1, y1, x2, y2, ColorToARGB(InpCorBorda, 255));
  }

color PalUp(const int pal, const int k) { return g_palUp[pal % 3][k % 4]; }
color PalDn(const int pal, const int k) { return g_palDn[pal % 3][k % 4]; }

void DrawCandleF(CCanvas &cv, const int x1, const int x2, const double o, const double hi, const double lo, const double c,
                 const double pMax, const double pMin, const int topY, const int botY,
                 const color cu, const color cd, const bool fill, const int esp, const bool pavio, const uchar opac)
  {
   if(x2 < x1) return;
   bool up = (c >= o);
   color col = up ? cu : cd;
   uint cl = ColorToARGB(col, 255), cb = ColorToARGB(col, opac);
   int yO = PrecoY(o, pMax, pMin, topY, botY), yC = PrecoY(c, pMax, pMin, topY, botY);
   int yH = PrecoY(hi, pMax, pMin, topY, botY), yL = PrecoY(lo, pMax, pMin, topY, botY);
   int yT = MathMin(yO, yC), yB = MathMax(yO, yC);
   if(yB - yT < 2) yB = yT + 2;
   if(x2 - x1 < 2) { cv.LineVertical(x1, yH, yL, cl); return; }
   if(pavio)
     {
      int xm = (x1 + x2) / 2;
      for(int w = 0; w < MathMax(1, esp - 1); w++)
        {
         int off = (w == 0) ? 0 : ((w % 2 == 1) ? 1 : -1);
         if(fill) cv.LineVertical(xm + off, yH, yL, cl);
         else
           {
            if(yH < yT) cv.LineVertical(xm + off, yH, yT, cl);
            if(yL > yB) cv.LineVertical(xm + off, yB, yL, cl);
           }
        }
     }
   if(fill)
     {
      cv.FillRectangle(x1, yT, x2, yB, cb);
      cv.Rectangle(x1, yT, x2, yB, ColorToARGB(clrBlack, 160));
     }
   else
     {
      for(int b = 0; b < esp; b++)
         if(x1 + b < x2 - b && yT + b < yB - b) cv.Rectangle(x1 + b, yT + b, x2 - b, yB - b, cl);
     }
  }

void DrawS10Layer(CCanvas &cv, const datetime tI, const datetime tF, const int secM, const int xs, const int xe,
                  const double pMax, const double pMin, const int topY, const int botY, const bool fill,
                  const color cu, const color cd, const bool pavio, const uchar opac)
  {
   double pps = (double)(xe - xs) / (double)secM;
   if(pps * 10.0 < 2.0) return;
   MqlTick tk[];
   int tot = CopyTicksRange(_Symbol, tk, COPY_TICKS_INFO, (ulong)tI * 1000, (ulong)tF * 1000);
   if(tot <= 0 || tot > 300000 || ArraySize(tk) < tot) return;
   int i = 0;
   while(i < tot)
     {
      long b = ((long)tk[i].time / 10) * 10;
      double o = tk[i].bid, h = o, l = o, c = o;
      while(i < tot && ((long)tk[i].time / 10) * 10 == b)
        {
         double pr = tk[i].bid;
         if(pr > 0) { if(o <= 0) { o = h = l = c = pr; } if(pr > h) h = pr; if(pr < l) l = pr; c = pr; }
         i++;
        }
      int sb = (int)(b - (long)tI);
      if(o > 0 && sb >= 0 && sb < secM)
        {
         int bx1 = xs + (int)MathRound(sb * pps);
         int bx2 = xs + (int)MathRound((sb + 10) * pps) - 1;
         if(bx2 >= bx1) DrawCandleF(cv, bx1, bx2, o, h, l, c, pMax, pMin, topY, botY, cu, cd, fill, 1, pavio, opac);
        }
     }
  }

void DrawFractal(CCanvas &cv, const int w, const int h, const int topArea, FractalCfg &f, const string tag)
  {
   int fs = f.fonte;
   MqlRates m[]; ArraySetAsSeries(m, true);
   int nm = CopyRates(_Symbol, f.tf, f.offset, f.qtd, m);
   if(nm <= 0 || ArraySize(m) < nm) { Txt(cv, 10, topArea + 10, "Carregando " + TFName(f.tf) + "...", clrSilver, fs); return; }

   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = 0; i < nm; i++) { if(m[i].high > pMax) pMax = m[i].high; if(m[i].low < pMin) pMin = m[i].low; }
   double mg = (pMax - pMin) * 0.06; if(mg <= 0) mg = _Point * 10;
   pMax += mg; pMin -= mg;
   if(MathAbs(f.zoomY - 1.0) > 0.001)
     {
      double ctr = m[0].close, half = (pMax - pMin) / 2.0 / f.zoomY;
      pMax = ctr + half; pMin = ctr - half;
     }

   int topY = topArea + 4;
   int botY = h - 2 * (fs + 6) - 6;
   if(botY - topY < 28) return;
   int mx = 8, areaW = w - mx - 56;
   int gap = (nm > 1) ? f.gap : 0;
   int cw = (areaW - gap * (nm - 1)) / nm;
   if(cw < 6) { Txt(cv, 10, topArea + 10, "Largura insuficiente", clrOrange, fs); return; }

   if(g_Grade)
     {
      for(int g = 0; g <= 4; g++)
        {
         double pr = pMin + (pMax - pMin) * (double)g / 4.0;
         int y = PrecoY(pr, pMax, pMin, topY, botY);
         for(int x = mx; x < w - 56; x += 10) cv.LineHorizontal(x, MathMin(x + 4, w - 56), y, ColorToARGB(C'34,42,56', 255));
         Txt(cv, w - 54, y - fs / 2 - 2, DoubleToString(pr, _Digits), C'120,135,155', MathMax(7, fs - 2));
        }
     }

   bool fillL[4];
   fillL[0] = f.cheio;
   for(int k = 1; k < 4; k++) fillL[k] = !fillL[k - 1];
   int secM = PeriodSeconds(f.tf);
   uchar op = (uchar)f.opac;

   for(int i = 0; i < nm; i++)
     {
      int mi = nm - 1 - i;
      datetime tI = m[mi].time, tF = tI + secM;
      int x1 = mx + i * (cw + gap), x2 = x1 + cw;

      MqlDateTime dt; TimeToStruct(tI, dt);
      string lbl = (secM >= 86400) ? StringFormat("%02d/%02d", dt.day, dt.mon) : StringFormat("%02d/%02d %02d:%02d", dt.day, dt.mon, dt.hour, dt.min);
      Txt(cv, x1 + 2, botY + 3, lbl, clrSilver, MathMax(7, fs - 1), true, 220);

      color mu = PalUp(f.palette, 0), md = PalDn(f.palette, 0);
      if(fillL[0]) DrawCandleF(cv, x1, x2, m[mi].open, m[mi].high, m[mi].low, m[mi].close, pMax, pMin, topY, botY, mu, md, true, 3, f.pavio, op);

      int xs = x1 + 3, xe = x2 - 3, lastK = 0;
      double pxs = (double)(xe - xs) / (double)secM;
      for(int k = 0; k < 3; k++)
        {
         if(!f.lay[k]) continue;
         ENUM_TIMEFRAMES tk = LayerTF(f.tf, k);
         if(tk == PERIOD_CURRENT) continue;
         int ts = PeriodSeconds(tk);
         if(ts <= 0 || ts >= secM || pxs * ts < 1.0) continue;
         MqlRates r[]; ArraySetAsSeries(r, false);
         int n = CopyRates(_Symbol, tk, tI, tF - 1, r);
         if(n <= 0 || ArraySize(r) < n) continue;
         lastK = k + 1;
         int esp = (k == 0) ? 2 : 1;
         for(int j = 0; j < n; j++)
           {
            int sx1 = xs + (int)MathRound((double)(r[j].time - tI) * pxs);
            int sx2 = xs + (int)MathRound((double)(r[j].time + ts - tI) * pxs) - 1;
            DrawCandleF(cv, sx1, sx2, r[j].open, r[j].high, r[j].low, r[j].close, pMax, pMin, topY, botY,
                        PalUp(f.palette, k + 1), PalDn(f.palette, k + 1), fillL[k + 1], esp, f.pavio, op);
           }
        }
      if(f.s10 && secM <= 900)
         DrawS10Layer(cv, tI, tF, secM, xs, xe, pMax, pMin, topY, botY, !fillL[lastK], PalUp(f.palette, 3), PalDn(f.palette, 3), f.pavio, op);

      if(!fillL[0]) DrawCandleF(cv, x1, x2, m[mi].open, m[mi].high, m[mi].low, m[mi].close, pMax, pMin, topY, botY, mu, md, false, 3, f.pavio, op);
     }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(bid > pMin && bid < pMax && f.offset == 0)
     {
      int yb = PrecoY(bid, pMax, pMin, topY, botY);
      for(int x = mx; x < w - 56; x += 8) cv.LineHorizontal(x, x + 3, yb, ColorToARGB(clrWhite, 140));
      cv.FillRectangle(w - 56, yb - fs / 2 - 3, w - 2, yb + fs / 2 + 3, ColorToARGB(C'0,120,200', 255));
      Txt(cv, w - 54, yb - fs / 2 - 1, DoubleToString(bid, _Digits), clrWhite, MathMax(7, fs - 2), true);
     }

   int ly = h - fs - 10, lx = 10;
   Txt(cv, lx, ly, tag + ": ", clrGold, fs + 1, true); lx += cv.TextWidth(tag + ": ");
   string nm0 = TFName(f.tf);
   Txt(cv, lx, ly, nm0, PalUp(f.palette, 0), fs + 1, true); lx += cv.TextWidth(nm0);
   for(int k = 0; k < 3; k++)
     {
      ENUM_TIMEFRAMES tk = LayerTF(f.tf, k);
      if(tk == PERIOD_CURRENT || !f.lay[k]) continue;
      Txt(cv, lx, ly, "  |  ", clrSilver, fs, false, 200); lx += cv.TextWidth("  |  ");
      string t = TFName(tk);
      Txt(cv, lx, ly, t, PalUp(f.palette, k + 1), fs + 1, true); lx += cv.TextWidth(t);
     }
   if(f.s10 && secM <= 900) { Txt(cv, lx, ly, "  |  ", clrSilver, fs, false, 200); lx += cv.TextWidth("  |  "); Txt(cv, lx, ly, "S10", PalUp(f.palette, 3), fs + 1, true); lx += cv.TextWidth("S10"); }
   string rest = StringFormat("   FECHA %s: %s%s", TFName(f.tf), TempoRestante(f.tf), (f.offset > 0 ? StringFormat("   (-%d)", f.offset) : ""));
   Txt(cv, lx, ly + 1, rest, clrLime, MathMax(8, fs - 1), true);
  }

void DrawBlocoBoneca(CCanvas &cv, const int w, const int h, const int top)
  {
   int fs = g_FontPainel;
   int infoH = (fs + 5) * 2 + 8;
   int areaH = h - infoH;
   if(areaH > top + 40) DrawFractal(cv, w, areaH, top, g_F[0], "A");

   int iy = MathMax(top + 2, h - infoH + 2);
   Txt(cv, 6, iy, "FORCA", clrDeepSkyBlue, fs - 1, true);
   ENUM_TIMEFRAMES tfs[3] = {PERIOD_M1, PERIOD_M5, PERIOD_H1};
   int bx = 48, bw2 = MathMax(28, (w - bx - 60) / 3);
   for(int k = 0; k < 3; k++)
     {
      double fc = 50, fv = 50, vr = 1; string cl; color cc;
      ForcaDe(tfs[k], 0, fc, fv, vr, cl, cc);
      int x0 = bx + k * (bw2 + 4);
      Txt(cv, x0, iy, TFName(tfs[k]), clrWhite, fs - 1, true);
      int wC = (int)MathRound((bw2 - 40) * fc / 100.0);
      cv.FillRectangle(x0 + 30, iy + 2, x0 + 30 + wC, iy + fs - 1, ColorToARGB(C'0,200,115', 255));
      cv.FillRectangle(x0 + 30 + wC, iy + 2, x0 + 30 + bw2 - 40, iy + fs - 1, ColorToARGB(C'225,50,65', 255));
      Txt(cv, x0 + bw2 - 8, iy, StringFormat("%.0f", fc), fc >= fv ? clrLime : clrTomato, fs - 1, true);
     }
   Txt(cv, 6, iy + fs + 5, StringFormat("M1 %s | M5 %s | M15 %s | H1 %s", TempoRestante(PERIOD_M1), TempoRestante(PERIOD_M5), TempoRestante(PERIOD_M15), TempoRestante(PERIOD_H1)), clrLime, fs - 1, true);
  }

void DrawBloco10s(CCanvas &cv, const int w, const int h, const int top)
  {
   int fs = g_FontPainel;
   if(g10n < 6 || ArraySize(g10c) < g10n) { Txt(cv, 12, top + 2, "Aguardando ticks 10s...", clrOrange, fs, true); return; }

   int n = g10n, showN = MathMin(n, g_Qtd10s), st = n - showN;
   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = st; i < n; i++) { if(g10h[i] > pMax) pMax = g10h[i]; if(g10l[i] < pMin) pMin = g10l[i]; }
   double mg = (pMax - pMin) * 0.14; if(mg <= 0) mg = _Point * 10;
   pMax += mg; pMin -= mg;

   int topY = top + fs + 10, botY = h - fs - 12;
   int padL = 10, padR = w - 58;
   if(botY - topY < 24) return;
   double stepX = (double)MathMax(40, padR - padL) / (double)showN;
   int cw = MathMax(3, (int)MathFloor(stepX * 0.72));

   if(g_Grade)
      for(int g = 0; g <= 3; g++)
        {
         double pr = pMin + (pMax - pMin) * (double)g / 3.0;
         int y = PrecoY(pr, pMax, pMin, topY, botY);
         for(int x = padL; x < padR; x += 10) cv.LineHorizontal(x, MathMin(x + 4, padR), y, ColorToARGB(C'30,38,50', 255));
         Txt(cv, padR + 3, y - 6, DoubleToString(pr, _Digits), C'120,135,155', 8);
        }

   int prevX = -1, py1 = 0, py2 = 0, py3 = 0;
   for(int k = 0; k < showN; k++)
     {
      int i = st + k;
      int cx = padL + (int)MathRound((k + 0.5) * stepX);
      int bx1 = cx - cw / 2, bx2 = cx + cw / 2;
      bool alta = (g10c[i] >= g10o[i]);
      color col = alta ? C'22,163,74' : C'220,38,38';
      int yO = PrecoY(g10o[i], pMax, pMin, topY, botY), yC = PrecoY(g10c[i], pMax, pMin, topY, botY);
      int yH = PrecoY(g10h[i], pMax, pMin, topY, botY), yL = PrecoY(g10l[i], pMax, pMin, topY, botY);
      int yT = MathMin(yO, yC), yB = MathMax(yO, yC);
      if(yB - yT < 2) yB = yT + 2;
      cv.LineVertical(cx, yH, yL, ColorToARGB(col, 255));
      cv.FillRectangle(bx1, yT, bx2, yB, ColorToARGB(col, 240));
      if(g_Contorno) cv.Rectangle(bx1, yT, bx2, yB, ColorToARGB(clrWhite, 130));

      int cy1 = PrecoY(g10m1[i], pMax, pMin, topY, botY), cy2 = PrecoY(g10m2[i], pMax, pMin, topY, botY), cy3 = PrecoY(g10m3[i], pMax, pMin, topY, botY);
      if(prevX >= 0)
        {
         if(InpMA1_Ativa && g_MaOn[0]) { cv.Line(prevX, py1, cx, cy1, ColorToARGB(InpMA1_Cor, 245)); cv.Line(prevX, py1 + 1, cx, cy1 + 1, ColorToARGB(InpMA1_Cor, 245)); }
         if(InpMA2_Ativa && g_MaOn[1]) { cv.Line(prevX, py2, cx, cy2, ColorToARGB(InpMA2_Cor, 245)); cv.Line(prevX, py2 + 1, cx, cy2 + 1, ColorToARGB(InpMA2_Cor, 245)); }
         if(InpMA3_Ativa && g_MaOn[2]) { cv.Line(prevX, py3, cx, cy3, ColorToARGB(InpMA3_Cor, 245)); cv.Line(prevX, py3 + 1, cx, cy3 + 1, ColorToARGB(InpMA3_Cor, 245)); }
        }
      prevX = cx; py1 = cy1; py2 = cy2; py3 = cy3;

      if(g_10sSetas && (g10buy[i] || g10sell[i]))
         Txt(cv, cx - 5, g10buy[i] ? yL + 2 : yH - 14, g10buy[i] ? "▲" : "▼", g10buy[i] ? clrLime : clrRed, fs, true);

      if(g_MarcaRaj && g10bd[i] != 0)
        {
         int ar = MathMax(3, MathMin(7, (int)(stepX / 3.0)));
         uint raj = ColorToARGB(C'250,204,21', 255);
         if(g10bd[i] > 0) cv.FillTriangle(cx, yH - 3, cx - ar, yH - 3 - ar * 2, cx + ar, yH - 3 - ar * 2, raj);
         else             cv.FillTriangle(cx, yL + 3, cx - ar, yL + 3 + ar * 2, cx + ar, yL + 3 + ar * 2, raj);
         cv.Rectangle(bx1, yT, bx2, yB, raj);
        }
     }

   int last = n - 1;
   double rngL = MathMax(_Point, g10h[last] - g10l[last]);
   double fcNow = ClampVal(50.0 + ((g10c[last] - g10o[last]) / rngL) * 45.0, 5.0, 95.0);
   int sec = MathMax(2, InpSegundos10s);
   int rest10 = sec - (int)(AgoraChart() % sec);
   color corEx = (g_AlvoExaustaoDir != 0) ? clrYellow : (fcNow >= 50.0 ? clrLime : clrTomato);
   Txt(cv, 10, top + 2, StringFormat("10s [%s] C:%.0f%% V:%.0f%% | %s | FECHA 00:%02d",
       (g_10sHA ? "HA" : "NORM"), fcNow, 100.0 - fcNow, g_AlertaExaustao, rest10), corEx, fs - 1, true);

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(bid > pMin && bid < pMax)
     {
      int yb = PrecoY(bid, pMax, pMin, topY, botY);
      cv.LineHorizontal(padL, padR, yb, ColorToARGB(clrWhite, 130));
      cv.FillRectangle(padR, yb - 8, w - 2, yb + 8, ColorToARGB(C'0,120,200', 255));
      Txt(cv, padR + 2, yb - 6, DoubleToString(bid, _Digits), clrWhite, 8, true);
     }
  }

void DrawBlocoPainelB(CCanvas &cv, const int w, const int h, const int top)
  {
   int fs = g_FontPainel, rowH = fs + 4;
   int y0 = top + 2;

   int pxL = 6, bw1 = MathMax(90, (w - 18) / 2);
   int rows = (g_vN + 1) / 2;
   int bh1 = MathMin(h - y0 - 8, (rows + 2) * rowH + 8);
   BoxP(cv, pxL, y0, pxL + bw1, y0 + bh1);
   Txt(cv, pxL + 6, y0 + 3, StringFormat("VOTACAO C%d x V%d", g_vBuy, g_vSell), clrDeepSkyBlue, fs, true);
   for(int i = 0; i < g_vN; i++)
     {
      int col = (i < rows) ? 0 : 1;
      int lin = (col == 0) ? i : i - rows;
      int cx0 = pxL + 6 + col * (bw1 / 2);
      int cy = y0 + 4 + rowH * (lin + 1);
      if(cy + rowH > y0 + bh1) break;
      Txt(cv, cx0, cy, g_vNome[i], clrWhiteSmoke, fs - 2, false, 240);
      string st = (g_vVal[i] > 0) ? "+" : ((g_vVal[i] < 0) ? "-" : "--");
      color  sc = (g_vVal[i] > 0) ? clrLime : ((g_vVal[i] < 0) ? clrTomato : clrGray);
      Txt(cv, cx0 + bw1 / 2 - 20, cy, st, sc, fs - 2, true);
     }

   int pxR = pxL + bw1 + 6, bw2 = MathMax(90, w - pxR - 6);
   int bh2 = MathMin(h - y0 - 8, rowH * 8 + 8);
   BoxP(cv, pxR, y0, pxR + bw2, y0 + bh2);
   int ty = y0 + 3;
   Txt(cv, pxR + 6, ty, StringFormat("MODO:%s | %s", HorizonteNome(), g_AlertaExaustao), (g_AlvoExaustaoDir != 0) ? clrYellow : clrAqua, fs - 2, true); ty += rowH;
   double pl = LucroEA();
   Txt(cv, pxR + 6, ty, StringFormat("C:%.0f%% V:%.0f%% Vol:%.1fx | LUCRO %+.2f", g_fC, g_fV, g_vol, pl), pl >= 0 ? clrLime : clrTomato, fs - 1, true); ty += rowH;
   Txt(cv, pxR + 6, ty, StringFormat("Pos:%d/%d Lot:%.2f Raj:%d Alvo:$%.0f", ContarPosicoes(), InpMaxPos, g_Lote, g_RajadaAuto, AlvoEfetivoUSD()), clrWhite, fs - 1, true); ty += rowH;
   Txt(cv, pxR + 6, ty, (g_AutoTrade ? "AUTO ON: " : "AUTO OFF: ") + g_StatusAuto, g_AutoTrade ? clrLime : clrOrange, fs - 1, true); ty += rowH;
   Txt(cv, pxR + 6, ty, StringFormat("GATE %s | LIVRE $%.0f | %s", TerminalSincronizado() ? "OK" : "OFF", AccountInfoDouble(ACCOUNT_MARGIN_FREE), InpSemiHFT ? StringFormat("HFT %dms", InpCooldownMs) : "CANDLE"), TerminalSincronizado() ? clrLime : clrRed, fs - 1, true); ty += rowH;
   Txt(cv, pxR + 6, ty, StringFormat("M15:%s EST:%s FVG:%s HTF:%s", g_M15Dir > 0 ? "ALTA" : (g_M15Dir < 0 ? "BAIXA" : "--"),
       g_trend > 0 ? "ALTA" : (g_trend < 0 ? "BAIXA" : "--"), g_fvgSig != 0 ? "SIM" : "--", g_htfDir > 0 ? "ALTA" : (g_htfDir < 0 ? "BAIXA" : "--")), clrGold, fs - 1, true); ty += rowH;
   Txt(cv, pxR + 6, ty, StringFormat("SPREAD:%d ATR:%.0f VIES:%+d", (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), g_atrNow / _Point, g_bias), clrSilver, fs - 1, true);
  }

void RenderAreaConteudo(CCanvas &cv, const int areaIdx, const ENUM_CONTEUDO_AREA tipo, const int w, const int h, const int top)
  {
   color bg = (areaIdx == 0) ? C'8,10,14' : ((areaIdx == 1) ? InpCorFundoEsq : InpCorFundoDirSup);
   uchar alpha = (areaIdx == 0) ? 140 : 255;
   cv.Erase(ColorToARGB(bg, alpha));
   if(g_Contorno) cv.Rectangle(0, 0, w - 1, h - 1, ColorToARGB(InpCorBorda, 255));

   string rotulo = (areaIdx == 0) ? "AREA A (MAIOR)" : ((areaIdx == 1) ? "AREA B (INF ESQ)" : "AREA C (INF DIR)");
   Txt(cv, w - 145, 3, rotulo + " [" + NomeConteudo(tipo) + "]", clrGold, 8, true, 220);

   if(g_PromptQuadrante && areaIdx == 2)
     {
      BoxP(cv, 8, top + 2, w - 8, top + 46);
      Txt(cv, 14, top + 5, "INDICADOR ARRASTADO AO CHART! Para qual quadrante direcionar?", clrYellow, 9, true);
     }

   int topUso = (g_PromptQuadrante && areaIdx == 2) ? (top + 50) : top;

   if(tipo == CONTEUDO_BONECA_MAIOR) DrawBlocoBoneca(cv, w, h, topUso);
   else if(tipo == CONTEUDO_PAINEL_B) DrawBlocoPainelB(cv, w, h, topUso);
   else if(tipo == CONTEUDO_PAINEL_C_10S) DrawBloco10s(cv, w, h, topUso);
  }

void DrawTopBar(CCanvas &cv, const int w, const int h)
  {
   cv.Erase(ColorToARGB(C'10,12,16', 255));
   if(g_Contorno) cv.Rectangle(0, 0, w - 1, h - 1, ColorToARGB(InpCorBorda, 255));
   int fs = g_FontPainel;
   if(g_ShowAssin)
     {
      Txt(cv, MathMax(10, w - 340), 4, "GEMINIANO PRIDE - A / B / C", clrGold, fs, true);
      bool ok = LicencaOk();
      Txt(cv, MathMax(10, w - 340), 4 + fs + 2, ok ? StringFormat("%s | Lic %d dias", InpAutor, DiasLicenca()) : "LICENCA EXPIRADA", ok ? clrSilver : clrRed, fs - 2, false, 220);
     }
  }

void AjustarEscalaCentro()
  {
   if(!g_EscalaCentro || g_H <= 0 || g_AreaTipo[0] == CONTEUDO_VAZIO) { ChartSetInteger(0, CHART_SCALEFIX, false); return; }
   int first = (int)ChartGetInteger(0, CHART_FIRST_VISIBLE_BAR);
   int vis   = (int)ChartGetInteger(0, CHART_VISIBLE_BARS);
   if(vis < 5) return;
   int r0 = MathMax(0, first - vis + 1);
   int r1 = first - (int)MathRound(vis * 0.08);
   if(r1 < r0 + 3) r1 = r0 + 3;
   int cnt = r1 - r0 + 1;
   double hi[], lo[];
   if(CopyHigh(_Symbol, _Period, r0, cnt, hi) <= 0 || CopyLow(_Symbol, _Period, r0, cnt, lo) <= 0) return;
   double mx = hi[ArrayMaximum(hi)], mn = lo[ArrayMinimum(lo)];
   double mg = (mx - mn) * 0.12; if(mg <= 0) mg = _Point * 20;
   mx += mg; mn -= mg;
   double frac = (double)g_centroH / (double)g_H;
   double full = (mx - mn) / MathMax(0.3, frac);
   ChartSetInteger(0, CHART_SCALEFIX, true);
   ChartSetDouble(0, CHART_FIXED_MAX, mx);
   ChartSetDouble(0, CHART_FIXED_MIN, mx - full);
  }

void DesenharTudo()
  {
   if(!Geometria()) return;
   for(int p = 0; p < NPAN; p++) if(!EnsureCanvas(p)) return;
   RenderAreaConteudo(g_cv[0], 0, g_AreaTipo[0], g_pw[0], g_ph[0], g_btnBot[0]);
   RenderAreaConteudo(g_cv[1], 1, g_AreaTipo[1], g_pw[1], g_ph[1], g_btnBot[1]);
   RenderAreaConteudo(g_cv[2], 2, g_AreaTipo[2], g_pw[2], g_ph[2], g_btnBot[2]);
   DrawTopBar(g_cv[3], g_pw[3], g_ph[3]);
   for(int p = 0; p < NPAN; p++) g_cv[p].Update();
   AjustarEscalaCentro();
  }

//+------------------------------------------------------------------+
//| BOTOES                                                            |
//+------------------------------------------------------------------+
void AddBtn(const int pan, const int grp, const string nome, const int w, const string texto)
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
   g_bn[g_nb] = nome; g_bw[g_nb] = w; g_bg[g_nb] = grp; g_bp[g_nb] = pan; g_nb++;
  }

void OrganizarBotoes()
  {
   int bh = MathMax(18, (int)MathRound(20 * g_UIScale));
   int fs = MathMax(7, (int)MathRound(8 * g_UIScale));
   int xs[NPAN], ys[NPAN]; bool tem[NPAN];
   for(int p = 0; p < NPAN; p++) { xs[p] = 4; ys[p] = 4; tem[p] = false; }

   for(int i = 0; i < g_nb; i++)
     {
      string o = P + g_bn[i];
      int p = g_bp[i];
      bool vis = (g_bg[i] == 0 || g_GrpOn[g_bg[i]]);
      if(g_bn[i] == "Q_A" || g_bn[i] == "Q_B" || g_bn[i] == "Q_C" || g_bn[i] == "Q_X")
         vis = g_PromptQuadrante;
      if(!vis) { ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_NO_PERIODS); continue; }
      ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);
      int bw = MathMax(24, (int)MathRound(g_bw[i] * g_UIScale));
      if(xs[p] + bw > g_pw[p] - 4 && xs[p] > 4) { xs[p] = 4; ys[p] += bh + 2; }
      ObjectSetInteger(0, o, OBJPROP_XDISTANCE, g_px[p] + xs[p]);
      ObjectSetInteger(0, o, OBJPROP_YDISTANCE, g_py[p] + ys[p]);
      ObjectSetInteger(0, o, OBJPROP_XSIZE, bw);
      ObjectSetInteger(0, o, OBJPROP_YSIZE, bh);
      ObjectSetInteger(0, o, OBJPROP_FONTSIZE, fs);
      ObjectSetInteger(0, o, OBJPROP_BACK, false);
      xs[p] += bw + 2;
      tem[p] = true;
     }
   for(int p = 0; p < NPAN; p++) g_btnBot[p] = tem[p] ? (ys[p] + bh + 6) : 4;
  }

void AddFractalBtns(const int pan, const string pre)
  {
   AddBtn(pan, 0, pre + "_TF", 64, "TF");
   AddBtn(pan, 0, pre + "_TFM", 32, "TF-");  AddBtn(pan, 0, pre + "_TFP", 32, "TF+");
   AddBtn(pan, 0, pre + "_QM", 24, "-");     AddBtn(pan, 0, pre + "_QV", 26, "5");  AddBtn(pan, 0, pre + "_QP", 24, "+");
   AddBtn(pan, 0, pre + "_OL", 24, "<");     AddBtn(pan, 0, pre + "_AT", 46, "ATUAL"); AddBtn(pan, 0, pre + "_OR", 24, ">");
   AddBtn(pan, 0, pre + "_MAC", 100, "MACRO: CHEIO");
   AddBtn(pan, 0, pre + "_PAV", 68, "PAVIO: ON");
   AddBtn(pan, 0, pre + "_L1", 56, "-");  AddBtn(pan, 0, pre + "_L2", 56, "-");  AddBtn(pan, 0, pre + "_L3", 56, "-");
   AddBtn(pan, 0, pre + "_S10", 56, "S10: ON");
   AddBtn(pan, 0, pre + "_YM", 26, "Y-");  AddBtn(pan, 0, pre + "_YR", 52, "Y:1.0x"); AddBtn(pan, 0, pre + "_YP", 26, "Y+");
   AddBtn(pan, 0, pre + "_PAL", 70, "PALETA 1");
  }

void CriarPainel()
  {
   g_nb = 0;
   // Area A (0): Boneca Russa no grafico maior
   AddFractalBtns(0, "A");

   // Area B (1): Painel de controle / modos / parametros / ordens
   AddBtn(1, 0, "C_G1", 40, "MOD"); AddBtn(1, 0, "C_G2", 40, "PAR"); AddBtn(1, 0, "C_G3", 40, "ORD");
   AddBtn(1, 0, "C_HOR", 82, "MODO: TODOS");
   AddBtn(1, 0, "C_EX95", 76, "EX95: ON");
   AddBtn(1, 0, "C_AUTO", 72, "AUTO: ON");
   AddBtn(1, 0, "C_ARM", 88, "GRID ARMADO");
   AddBtn(1, 0, "C_D5", 50, "DISP 5"); AddBtn(1, 0, "C_D10", 56, "DISP 10");
   AddBtn(1, 0, "C_S5", 50, "SELL 5"); AddBtn(1, 0, "C_S10", 56, "SELL 10");
   AddBtn(1, 0, "C_FECHAR", 82, "FECHAR TUDO");

   AddBtn(1, 1, "C_MIC", 64, "MICRO: ON"); AddBtn(1, 1, "C_MED", 64, "MEDIO: ON"); AddBtn(1, 1, "C_LNG", 64, "LONGO: ON");
   AddBtn(1, 1, "C_UT", 56, "UT: ON"); AddBtn(1, 1, "C_HMA", 60, "HMA: ON"); AddBtn(1, 1, "C_ORB", 60, "ORB: ON");
   AddBtn(1, 1, "C_SR", 56, "S/R: ON"); AddBtn(1, 1, "C_MAS", 76, "STOP MA: ON"); AddBtn(1, 1, "C_REV", 70, "REVERS: ON");
   AddBtn(1, 1, "C_ESTR", 78, "ESTRUT: ON"); AddBtn(1, 1, "C_FVG", 64, "FVG: ON");
   AddBtn(1, 1, "C_STP", 68, "ALVO INT"); AddBtn(1, 1, "C_STS", 68, "STOP INT");

   AddBtn(1, 2, "C_LM", 24, "L-"); AddBtn(1, 2, "C_LV", 66, "LOTE 0.01"); AddBtn(1, 2, "C_LP", 24, "L+");
   AddBtn(1, 2, "C_AM", 24, "$-"); AddBtn(1, 2, "C_AV", 60, "ALVO $5"); AddBtn(1, 2, "C_AP", 24, "$+");
   AddBtn(1, 2, "C_DM", 24, "D-"); AddBtn(1, 2, "C_DV", 64, "DIST 300"); AddBtn(1, 2, "C_DP", 24, "D+");
   AddBtn(1, 2, "C_NM", 24, "N-"); AddBtn(1, 2, "C_NV", 54, "GRID 5"); AddBtn(1, 2, "C_NP", 24, "N+");
   AddBtn(1, 2, "C_GM", 24, "G-"); AddBtn(1, 2, "C_GV", 70, "PASSO 200"); AddBtn(1, 2, "C_GP", 24, "G+");
   AddBtn(1, 2, "C_RM", 24, "R-"); AddBtn(1, 2, "C_RV", 66, "RAJADA 3"); AddBtn(1, 2, "C_RP", 24, "R+");

   AddBtn(1, 3, "C_BUY", 58, "BUY MKT"); AddBtn(1, 3, "C_SELL", 60, "SELL MKT");
   AddBtn(1, 3, "C_BLMT", 60, "BUY LMT"); AddBtn(1, 3, "C_SLMT", 60, "SELL LMT");
   AddBtn(1, 3, "C_BSTP", 60, "BUY STP"); AddBtn(1, 3, "C_SSTP", 60, "SELL STP");
   AddBtn(1, 3, "C_GBUY", 64, "GRID BUY"); AddBtn(1, 3, "C_GSELL", 64, "GRID SELL"); AddBtn(1, 3, "C_GTIPO", 66, "GRID: LMT");
   AddBtn(1, 3, "C_RBUY", 60, "RAJ BUY"); AddBtn(1, 3, "C_RSELL", 60, "RAJ SELL");
   AddBtn(1, 3, "C_CANC", 88, "CANCELAR PEND");
   AddBtn(1, 3, "C_FBUY", 74, "FECHAR BUY"); AddBtn(1, 3, "C_FSELL", 76, "FECHAR SELL");
   AddBtn(1, 3, "C_FLUC", 82, "FECHAR LUCRO"); AddBtn(1, 3, "C_FPREJ", 80, "FECHAR PREJ.");
   AddBtn(1, 3, "C_BE", 36, "BE"); AddBtn(1, 3, "C_TRL", 66, "TRAIL: OFF"); AddBtn(1, 3, "C_REVP", 66, "REVERTER");

   // Area C (2): Controles dos 10s + seletor de quadrante ao arrastar indicador
   AddBtn(2, 0, "Q_A", 74, "QUAD. A"); AddBtn(2, 0, "Q_B", 74, "QUAD. B"); AddBtn(2, 0, "Q_C", 74, "QUAD. C"); AddBtn(2, 0, "Q_X", 74, "FECHAR");
   AddBtn(2, 0, "D_HA", 72, "10s HA: ON"); AddBtn(2, 0, "D_ST", 72, "10s SETAS");
   AddBtn(2, 0, "D_NM", 30, "N-"); AddBtn(2, 0, "D_NV", 44, "45"); AddBtn(2, 0, "D_NP", 30, "N+");
   AddBtn(2, 0, "D_M1", 50, "MA1"); AddBtn(2, 0, "D_M2", 50, "MA2"); AddBtn(2, 0, "D_M3", 50, "MA3");
   AddBtn(2, 0, "D_RAJ", 72, "RAJADA: ON");

   // TopBar (3): Seletores A/B/C, escala, fonte e mover X/Y
   AddBtn(3, 0, "A_TGL", 76, "A: BONECA");
   AddBtn(3, 0, "B_TGL", 84, "B: PAINEL B");
   AddBtn(3, 0, "C_TGL", 80, "C: 10s/OP");
   AddBtn(3, 0, "S_ESC", 88, "ESCALA CENTRO");
   AddBtn(3, 0, "S_GRD", 66, "GRADE: ON");
   AddBtn(3, 0, "S_BG", 86, "FUNDO: AZUL");
   AddBtn(3, 0, "S_FM", 26, "F-"); AddBtn(3, 0, "S_FV", 56, "FONTE 10"); AddBtn(3, 0, "S_FP", 26, "F+");
   AddBtn(3, 0, "S_XL", 26, "X-"); AddBtn(3, 0, "S_XR", 38, "0,0"); AddBtn(3, 0, "S_XP", 26, "X+");
   AddBtn(3, 0, "S_YM", 26, "Y-"); AddBtn(3, 0, "S_YP", 26, "Y+");
  }

void SetBtn(const string nome, const string txt, const color bg)
  {
   ObjectSetString(0, P + nome, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, P + nome, OBJPROP_BGCOLOR, bg);
  }

void TextosFractal(const string pre, FractalCfg &f)
  {
   color on = C'25,115,60', off = C'65,70,78';
   SetBtn(pre + "_TF", "TF: " + TFName(f.tf), f.tf == f.tfDef ? on : C'0,105,180');
   SetBtn(pre + "_QV", IntegerToString(f.qtd), C'35,39,46');
   SetBtn(pre + "_AT", "ATUAL", f.offset == 0 ? on : C'160,90,0');
   SetBtn(pre + "_MAC", f.cheio ? "MACRO: CHEIO" : "MACRO: CONTORNO", C'130,60,160');
   SetBtn(pre + "_PAV", f.pavio ? "PAVIO: ON" : "PAVIO: OFF", f.pavio ? on : off);
   for(int k = 0; k < 3; k++)
     {
      ENUM_TIMEFRAMES t = LayerTF(f.tf, k);
      string nm = (t == PERIOD_CURRENT) ? "-" : TFName(t) + (f.lay[k] ? ": ON" : ": OFF");
      SetBtn(pre + "_L" + IntegerToString(k + 1), nm, (t != PERIOD_CURRENT && f.lay[k]) ? C'0,110,170' : off);
     }
   bool s10ok = (PeriodSeconds(f.tf) <= 900);
   SetBtn(pre + "_S10", f.s10 ? "S10: ON" : "S10: OFF", (f.s10 && s10ok) ? C'180,120,20' : off);
   SetBtn(pre + "_YR", StringFormat("Y:%.1fx", f.zoomY), MathAbs(f.zoomY - 1.0) < 0.001 ? C'35,39,46' : C'160,90,0');
   SetBtn(pre + "_PAL", "PALETA " + IntegerToString(f.palette + 1), C'60,60,100');
  }

void AtualizarTextos()
  {
   color on = C'25,115,60', off = C'65,70,78';
   TextosFractal("A", g_F[0]);

   SetBtn("C_G1", "MOD", g_GrpOn[1] ? C'0,105,180' : off);
   SetBtn("C_G2", "PAR", g_GrpOn[2] ? C'0,105,180' : off);
   SetBtn("C_G3", "ORD", g_GrpOn[3] ? C'0,105,180' : off);
   SetBtn("C_HOR", "MODO: " + HorizonteNome(), C'0,110,170');
   SetBtn("C_EX95", g_ExaustaoAtiva ? "EX95: ON" : "EX95: OFF", g_ExaustaoAtiva ? C'180,120,20' : off);
   SetBtn("C_AUTO", g_AutoTrade ? "AUTO: ON" : "AUTO: OFF", g_AutoTrade ? C'22,140,65' : C'170,40,40');
   SetBtn("C_ARM", g_GridArmado ? "GRID ARMADO" : "ARMAR GRID", g_GridArmado ? on : C'180,110,0');
   SetBtn("C_D5", "DISP 5", C'22,120,60'); SetBtn("C_D10", "DISP 10", C'22,120,60');
   SetBtn("C_S5", "SELL 5", C'170,40,40'); SetBtn("C_S10", "SELL 10", C'170,40,40');
   SetBtn("C_FECHAR", "FECHAR TUDO", C'150,40,40');

   SetBtn("C_MIC", g_UseMicro ? "MICRO: ON" : "MICRO: OFF", g_UseMicro ? on : off);
   SetBtn("C_MED", g_UseMedio ? "MEDIO: ON" : "MEDIO: OFF", g_UseMedio ? on : off);
   SetBtn("C_LNG", g_UseLongo ? "LONGO: ON" : "LONGO: OFF", g_UseLongo ? on : off);
   SetBtn("C_UT", g_UseUT ? "UT: ON" : "UT: OFF", g_UseUT ? on : off);
   SetBtn("C_HMA", g_UseHMA ? "HMA: ON" : "HMA: OFF", g_UseHMA ? on : off);
   SetBtn("C_ORB", g_UseORB ? "ORB: ON" : "ORB: OFF", g_UseORB ? on : off);
   SetBtn("C_SR", g_UseSR ? "S/R: ON" : "S/R: OFF", g_UseSR ? on : off);
   SetBtn("C_MAS", g_UseMAStop ? "STOP MA: ON" : "STOP MA: OFF", g_UseMAStop ? on : off);
   SetBtn("C_REV", g_UseRev ? "REVERS: ON" : "REVERS: OFF", g_UseRev ? on : off);
   SetBtn("C_ESTR", g_EstrOn ? "ESTRUT: ON" : "ESTRUT: OFF", g_EstrOn ? on : off);
   SetBtn("C_FVG", g_FvgOn ? "FVG: ON" : "FVG: OFF", g_FvgOn ? on : off);
   SetBtn("C_STP", g_SmartTP ? "ALVO INT" : "ALVO FIX", g_SmartTP ? on : off);
   SetBtn("C_STS", g_SmartSL ? "STOP INT" : "STOP FIX", g_SmartSL ? on : off);

   SetBtn("C_LV", "LOTE " + DoubleToString(g_Lote, 2), C'35,39,46');
   SetBtn("C_AV", "ALVO $" + DoubleToString(AlvoEfetivoUSD(), 0), C'35,39,46');
   SetBtn("C_DV", "DIST " + IntegerToString(g_DistPend), C'35,39,46');
   SetBtn("C_NV", "GRID " + IntegerToString(g_GridN), C'35,39,46');
   SetBtn("C_GV", "PASSO " + IntegerToString(g_GridDist), C'35,39,46');
   SetBtn("C_RV", "RAJADA " + IntegerToString(g_RajadaAuto), C'35,39,46');

   SetBtn("C_BUY", "BUY MKT", C'22,120,60'); SetBtn("C_SELL", "SELL MKT", C'170,40,40');
   SetBtn("C_BLMT", "BUY LMT", C'20,90,140'); SetBtn("C_SLMT", "SELL LMT", C'140,60,20');
   SetBtn("C_BSTP", "BUY STP", C'20,90,140'); SetBtn("C_SSTP", "SELL STP", C'140,60,20');
   SetBtn("C_GBUY", "GRID BUY", C'22,120,60'); SetBtn("C_GSELL", "GRID SELL", C'170,40,40');
   SetBtn("C_GTIPO", g_GridStop ? "GRID: STP" : "GRID: LMT", C'60,60,100');
   SetBtn("C_RBUY", "RAJ BUY", C'22,120,60'); SetBtn("C_RSELL", "RAJ SELL", C'170,40,40');
   SetBtn("C_CANC", "CANCELAR PEND", C'120,90,20');
   SetBtn("C_FBUY", "FECHAR BUY", C'150,40,40'); SetBtn("C_FSELL", "FECHAR SELL", C'150,40,40');
   SetBtn("C_FLUC", "FECHAR LUCRO", C'22,120,60'); SetBtn("C_FPREJ", "FECHAR PREJ.", C'150,40,40');
   SetBtn("C_BE", "BE", C'0,105,180'); SetBtn("C_TRL", g_TrailOn ? "TRAIL: ON" : "TRAIL: OFF", g_TrailOn ? on : off);
   SetBtn("C_REVP", "REVERTER", C'130,60,160');

   SetBtn("Q_A", "QUAD. A", C'0,110,170');
   SetBtn("Q_B", "QUAD. B", C'25,115,60');
   SetBtn("Q_C", "QUAD. C", C'180,120,20');
   SetBtn("Q_X", "FECHAR", C'150,40,40');

   SetBtn("D_HA", g_10sHA ? "10s HA: ON" : "10s HA: OFF", g_10sHA ? C'130,60,160' : off);
   SetBtn("D_ST", g_10sSetas ? "10s SETAS" : "10s S/SET", g_10sSetas ? on : off);
   SetBtn("D_NV", IntegerToString(g_Qtd10s), C'35,39,46');
   SetBtn("D_M1", "MA1 " + IntegerToString(InpMA1_Periodo), g_MaOn[0] ? C'0,110,130' : off);
   SetBtn("D_M2", "MA2 " + IntegerToString(InpMA2_Periodo), g_MaOn[1] ? C'150,120,0' : off);
   SetBtn("D_M3", "MA3 " + IntegerToString(InpMA3_Periodo), g_MaOn[2] ? C'130,40,130' : off);
   SetBtn("D_RAJ", g_MarcaRaj ? "RAJADA: ON" : "RAJADA: OFF", g_MarcaRaj ? C'180,120,20' : off);

   SetBtn("A_TGL", "A: " + NomeConteudo(g_AreaTipo[0]), C'35,39,46');
   SetBtn("B_TGL", "B: " + NomeConteudo(g_AreaTipo[1]), C'35,39,46');
   SetBtn("C_TGL", "C: " + NomeConteudo(g_AreaTipo[2]), C'35,39,46');
   SetBtn("S_ESC", g_EscalaCentro ? "ESCALA CENTRO" : "ESCALA LIVRE", g_EscalaCentro ? on : off);
   SetBtn("S_GRD", g_Grade ? "GRADE: ON" : "GRADE: OFF", g_Grade ? on : off);
   SetBtn("S_BG", (g_BgIdx == 0) ? "FUNDO: AZUL" : (g_BgIdx == 1 ? "FUNDO: PRETO" : "FUNDO: TRANSP"), C'60,60,100');
   SetBtn("S_FV", "FONTE " + IntegerToString(g_FontPainel), C'35,39,46');
   SetBtn("S_XR", StringFormat("%d,%d", g_offX, g_offY), C'35,39,46');
   OrganizarBotoes();
  }

void FractalAction(FractalCfg &f, const string c)
  {
   if(c == "TF") { f.tf = f.tfDef; f.offset = 0; }
   else if(c == "TFM") { f.tf = NextBaseTF(f.tf, -1); f.offset = 0; }
   else if(c == "TFP") { f.tf = NextBaseTF(f.tf, +1); f.offset = 0; }
   else if(c == "QM") f.qtd = MathMax(1, f.qtd - 1);
   else if(c == "QP") f.qtd = MathMin(12, f.qtd + 1);
   else if(c == "OL") f.offset++;
   else if(c == "AT") f.offset = 0;
   else if(c == "OR") f.offset = MathMax(0, f.offset - 1);
   else if(c == "MAC") f.cheio = !f.cheio;
   else if(c == "PAV") f.pavio = !f.pavio;
   else if(c == "L1") f.lay[0] = !f.lay[0];
   else if(c == "L2") f.lay[1] = !f.lay[1];
   else if(c == "L3") f.lay[2] = !f.lay[2];
   else if(c == "S10") f.s10 = !f.s10;
   else if(c == "YP") f.zoomY = MathMin(20.0, f.zoomY * 1.25);
   else if(c == "YM") f.zoomY = MathMax(0.4, f.zoomY / 1.25);
   else if(c == "YR") f.zoomY = 1.0;
   else if(c == "PAL") f.palette = (f.palette + 1) % 3;
  }

void AplicarQuadranteIndicador(const string quad)
  {
   g_QuadranteAlvo = quad;
   g_PromptQuadrante = false;
   if(quad == "A") { g_AreaTipo[0] = CONTEUDO_BONECA_MAIOR; g_EscalaCentro = false; ChartSetInteger(0, CHART_SCALEFIX, false); AddLog("Indicador direcionado ao QUADRANTE A (Maior)"); }
   else if(quad == "B") { g_AreaTipo[1] = CONTEUDO_PAINEL_B; AddLog("Indicador direcionado ao QUADRANTE B (Inf. Esq)"); }
   else if(quad == "C") { g_AreaTipo[2] = CONTEUDO_PAINEL_C_10S; AddLog("Indicador direcionado ao QUADRANTE C (Inf. Dir)"); }
   else AddLog("Mantido no grafico principal");
  }

void TratarBotao(const string b)
  {
   string pre = StringSubstr(b, 0, 2);
   if(pre == "A_") { FractalAction(g_F[0], StringSubstr(b, 2)); return; }

   if(b == "Q_A") { AplicarQuadranteIndicador("A"); return; }
   if(b == "Q_B") { AplicarQuadranteIndicador("B"); return; }
   if(b == "Q_C") { AplicarQuadranteIndicador("C"); return; }
   if(b == "Q_X") { g_PromptQuadrante = false; return; }

   if(b == "A_TGL") g_AreaTipo[0] = (ENUM_CONTEUDO_AREA)(((int)g_AreaTipo[0] + 1) % 4);
   else if(b == "B_TGL") g_AreaTipo[1] = (ENUM_CONTEUDO_AREA)(((int)g_AreaTipo[1] + 1) % 4);
   else if(b == "C_TGL") g_AreaTipo[2] = (ENUM_CONTEUDO_AREA)(((int)g_AreaTipo[2] + 1) % 4);

   else if(b == "C_G1") g_GrpOn[1] = !g_GrpOn[1];
   else if(b == "C_G2") g_GrpOn[2] = !g_GrpOn[2];
   else if(b == "C_G3") g_GrpOn[3] = !g_GrpOn[3];
   else if(b == "C_HOR") g_ModoHorizonte = (ENUM_HORIZONTE_MODO)(((int)g_ModoHorizonte + 1) % 4);
   else if(b == "C_EX95") { g_ExaustaoAtiva = !g_ExaustaoAtiva; AvaliarExaustao10s(); }
   else if(b == "C_AUTO") { g_AutoTrade = !g_AutoTrade; g_StatusAuto = g_AutoTrade ? "AUTO ATIVADO" : "AUTO DESLIGADO"; AddLog(g_StatusAuto); }
   else if(b == "C_ARM") g_GridArmado = !g_GridArmado;
   else if(b == "C_D5") DisparoManual(true, 5);
   else if(b == "C_D10") DisparoManual(true, 10);
   else if(b == "C_S5") DisparoManual(false, 5);
   else if(b == "C_S10") DisparoManual(false, 10);
   else if(b == "C_FECHAR") { FecharTudo(); AddLog("FECHAR TUDO (manual)"); }

   else if(b == "C_MIC") g_UseMicro = !g_UseMicro;
   else if(b == "C_MED") g_UseMedio = !g_UseMedio;
   else if(b == "C_LNG") g_UseLongo = !g_UseLongo;
   else if(b == "C_UT") { g_UseUT = !g_UseUT; CalcVotos(); }
   else if(b == "C_HMA") { g_UseHMA = !g_UseHMA; CalcVotos(); }
   else if(b == "C_ORB") { g_UseORB = !g_UseORB; CalcVotos(); }
   else if(b == "C_SR") { g_UseSR = !g_UseSR; CalcVotos(); }
   else if(b == "C_MAS") { g_UseMAStop = !g_UseMAStop; CalcVotos(); }
   else if(b == "C_REV") { g_UseRev = !g_UseRev; CalcVotos(); }
   else if(b == "C_ESTR") { g_EstrOn = !g_EstrOn; if(g_EstrOn) CalcEstrutura(); DesenharZonasChart(); CalcVotos(); }
   else if(b == "C_FVG")  { g_FvgOn = !g_FvgOn; if(g_FvgOn) CalcFVG(); DesenharZonasChart(); CalcVotos(); }
   else if(b == "C_STP") g_SmartTP = !g_SmartTP;
   else if(b == "C_STS") g_SmartSL = !g_SmartSL;

   else if(b == "C_LP") g_Lote = NormLot(g_Lote + SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
   else if(b == "C_LM") g_Lote = NormLot(g_Lote - SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
   else if(b == "C_AP") g_AlvoUSD = MathMin(500.0, AlvoEfetivoUSD() + 1.0);
   else if(b == "C_AM") g_AlvoUSD = MathMax(InpAlvoMinimoUSD, AlvoEfetivoUSD() - 1.0);
   else if(b == "C_DP") g_DistPend += InpPassoPontos;
   else if(b == "C_DM") g_DistPend = MathMax(InpPassoPontos, g_DistPend - InpPassoPontos);
   else if(b == "C_NP") g_GridN = MathMin(30, g_GridN + 1);
   else if(b == "C_NM") g_GridN = MathMax(1, g_GridN - 1);
   else if(b == "C_GP") g_GridDist += InpPassoPontos;
   else if(b == "C_GM") g_GridDist = MathMax(InpPassoPontos, g_GridDist - InpPassoPontos);
   else if(b == "C_RP") g_RajadaAuto = MathMin(20, g_RajadaAuto + 1);
   else if(b == "C_RM") g_RajadaAuto = MathMax(1, g_RajadaAuto - 1);

   else if(b == "C_BUY") EnviarMercado(true, NormLot(g_Lote), "GP MANUAL BUY");
   else if(b == "C_SELL") EnviarMercado(false, NormLot(g_Lote), "GP MANUAL SELL");
   else if(b == "C_BLMT") OrdemPendenteManual(true, 0);
   else if(b == "C_SLMT") OrdemPendenteManual(false, 0);
   else if(b == "C_BSTP") OrdemPendenteManual(true, 1);
   else if(b == "C_SSTP") OrdemPendenteManual(false, 1);
   else if(b == "C_GBUY") GridPendentes(true);
   else if(b == "C_GSELL") GridPendentes(false);
   else if(b == "C_GTIPO") g_GridStop = !g_GridStop;
   else if(b == "C_RBUY") Rajada(true);
   else if(b == "C_RSELL") Rajada(false);
   else if(b == "C_CANC") CancelarPendentes();
   else if(b == "C_FBUY") FecharPorFiltro(0);
   else if(b == "C_FSELL") FecharPorFiltro(1);
   else if(b == "C_FLUC") FecharPorFiltro(2);
   else if(b == "C_FPREJ") FecharPorFiltro(3);
   else if(b == "C_BE") BreakEvenTodas();
   else if(b == "C_TRL") g_TrailOn = !g_TrailOn;
   else if(b == "C_REVP") ReverterPosicao();

   else if(b == "D_HA") { g_10sHA = !g_10sHA; g_last10 = 0; Calc10s(); }
   else if(b == "D_ST") g_10sSetas = !g_10sSetas;
   else if(b == "D_NP") { g_Qtd10s = MathMin(150, g_Qtd10s + 5); g_last10 = 0; Calc10s(); }
   else if(b == "D_NM") { g_Qtd10s = MathMax(15, g_Qtd10s - 5); g_last10 = 0; Calc10s(); }
   else if(b == "D_M1") g_MaOn[0] = !g_MaOn[0];
   else if(b == "D_M2") g_MaOn[1] = !g_MaOn[1];
   else if(b == "D_M3") g_MaOn[2] = !g_MaOn[2];
   else if(b == "D_RAJ") g_MarcaRaj = !g_MarcaRaj;

   else if(b == "S_ESC") { g_EscalaCentro = !g_EscalaCentro; if(!g_EscalaCentro) ChartSetInteger(0, CHART_SCALEFIX, false); }
   else if(b == "S_GRD") g_Grade = !g_Grade;
   else if(b == "S_BG") g_BgIdx = (g_BgIdx + 1) % 3;
   else if(b == "S_FP") g_FontPainel = MathMin(18, g_FontPainel + 1);
   else if(b == "S_FM") g_FontPainel = MathMax(8, g_FontPainel - 1);
   else if(b == "S_XL") g_offX = (int)ClampVal(g_offX - 20, -250, 250);
   else if(b == "S_XP") g_offX = (int)ClampVal(g_offX + 20, -250, 250);
   else if(b == "S_YM") g_offY = (int)ClampVal(g_offY - 15, -150, 150);
   else if(b == "S_YP") g_offY = (int)ClampVal(g_offY + 15, -150, 150);
   else if(b == "S_XR") { g_offX = 0; g_offY = 0; }
  }

void DetectarNovoIndicador()
  {
   if(!InpPerguntarQuadranteAoArrastar) return;
   int sw = (int)ChartGetInteger(0, CHART_WINDOWS_TOTAL);
   if(sw > g_SubWinPrev)
     {
      g_SubWinPrev = sw;
      g_PromptQuadrante = true;
      AddLog("Novo indicador detectado: escolha quadrante A/B/C");
     }
   else if(sw < g_SubWinPrev)
     {
      g_SubWinPrev = sw;
     }
  }

void Refresh()
  {
   AtualizarTextos();
   DesenharTudo();
   ChartRedraw();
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
         Refresh();
        }
     }
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE)
     {
      DetectarNovoIndicador();
      if(Geometria()) Refresh();
     }
   else if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(StringFind(sparam, P) != 0) return;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      TratarBotao(StringSubstr(sparam, StringLen(P)));
      Refresh();
     }
  }

void CalcAll() { CalcSignals(); CalcSR(); CalcBias(); CalcForca(); CalcEstrutura(); CalcFVG(); CalcVotos(); }

void InitFractal(FractalCfg &f, const ENUM_TIMEFRAMES tf, const int qtd, const bool cheio)
  {
   f.tf = tf; f.tfDef = tf;
   f.qtd = MathMax(1, MathMin(12, qtd));
   f.offset = 0; f.palette = 0; f.opac = 225; f.gap = 10;
   f.fonte = MathMax(8, MathMin(14, InpFontePaineis - 1));
   f.cheio = cheio; f.pavio = true; f.s10 = true;
   f.lay[0] = true; f.lay[1] = true; f.lay[2] = true;
   f.zoomY = 1.0;
  }

void Passo()
  {
   datetime b0 = iTime(_Symbol, _Period, 0);
   if(b0 != g_lastBar) { g_lastBar = b0; CalcAll(); DesenharZonasChart(); }
   CalcForca();
   Calc10s();
   CalcVotos();
   Automacao();
   ProtegerMetaManual();
   //--- rastro no journal: por que (nao) operou
   if(g_StatusAuto != g_statusAnterior)
     {
      g_statusAnterior = g_StatusAuto;
      PrintFormat("GP STATUS: %s | votos C=%d V=%d dec=%s | vol=%.2f | dir10s=%d | spread=%.0f pts | funil=%s",
                  g_StatusAuto, g_vBuy, g_vSell, g_vDecisao, g_cvol, g_10sDir, FunilSpreadPts(), g_fEstado);
     }
   if(g_TrailOn) TrailingTodas();
  }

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
   g_Qtd10s     = MathMax(15, MathMin(150, InpQtdCandles10s));
   g_EscalaCentro = InpEscalaCentro;
   g_SmartTP = InpAlvoInteligente; g_SmartSL = InpStopInteligente;
   g_EstrOn = InpEstr_On; g_FvgOn = InpFVG_On;
   g_ModoHorizonte = InpModoHorizonte;
   g_UseMicro = InpAtivarMicro; g_UseMedio = InpAtivarMedio; g_UseLongo = InpAtivarLongo;
   g_ExaustaoAtiva = InpFiltroExaustao95;
   g_offX = (int)ClampVal(InpShiftPainelX, -250, 250);
   g_offY = (int)ClampVal(InpShiftPainelY, -150, 150);

   g_AreaTipo[0] = InpAreaA_Tipo;
   g_AreaTipo[1] = InpAreaB_Tipo;
   g_AreaTipo[2] = InpAreaC_Tipo;
   g_SubWinPrev  = (int)ChartGetInteger(0, CHART_WINDOWS_TOTAL);

   g_Lote = NormLot(InpLote);
   g_AlvoUSD = AlvoEfetivoUSD();
   g_DistPend = InpDistPend;
   g_GridN = InpGridN; g_GridDist = InpGridDist; g_RajadaAuto = MathMax(1, InpRajadaAuto);
   g_MaOn[0] = true; g_MaOn[1] = true; g_MaOn[2] = true;
   g_GrpOn[0] = true; g_GrpOn[1] = false; g_GrpOn[2] = false; g_GrpOn[3] = true;
   InitFractal(g_F[0], InpA_TF, InpA_Qtd, true);
   InitFractal(g_F[1], InpA_TF, InpA_Qtd, false);

   if(InpMotorFunil)
     {
      hFunilMacro[0] = iMA(_Symbol, InpFunilMacroA, InpFunilMacroMA, 0, MODE_EMA, PRICE_CLOSE);
      hFunilMacro[1] = iMA(_Symbol, InpFunilMacroB, InpFunilMacroMA, 0, MODE_EMA, PRICE_CLOSE);
      hFunilBol[0]   = iBands(_Symbol, InpFunilDirA, InpFunilBolPeriod, 0, InpFunilBolDev, PRICE_CLOSE);
      hFunilBol[1]   = iBands(_Symbol, InpFunilDirB, InpFunilBolPeriod, 0, InpFunilBolDev, PRICE_CLOSE);
      hFunilMaF[0]   = iMA(_Symbol, InpFunilDirA, InpFunilMaRapida, 0, MODE_EMA, PRICE_CLOSE);
      hFunilMaF[1]   = iMA(_Symbol, InpFunilDirB, InpFunilMaRapida, 0, MODE_EMA, PRICE_CLOSE);
      hFunilMaS[0]   = iMA(_Symbol, InpFunilDirA, InpFunilMaLenta, 0, MODE_EMA, PRICE_CLOSE);
      hFunilMaS[1]   = iMA(_Symbol, InpFunilDirB, InpFunilMaLenta, 0, MODE_EMA, PRICE_CLOSE);
      hFunilMacd[0]  = iMACD(_Symbol, InpFunilDirA, 12, 26, 9, PRICE_CLOSE);
      hFunilMacd[1]  = iMACD(_Symbol, InpFunilDirB, 12, 26, 9, PRICE_CLOSE);
      hFunilAtr      = iATR(_Symbol, PERIOD_M1, InpFunilAtrPeriod);

      bool hOk = (hFunilMacro[0] != INVALID_HANDLE && hFunilMacro[1] != INVALID_HANDLE &&
                  hFunilBol[0]   != INVALID_HANDLE && hFunilBol[1]   != INVALID_HANDLE &&
                  hFunilMaF[0]   != INVALID_HANDLE && hFunilMaF[1]   != INVALID_HANDLE &&
                  hFunilMaS[0]   != INVALID_HANDLE && hFunilMaS[1]   != INVALID_HANDLE &&
                  hFunilMacd[0]  != INVALID_HANDLE && hFunilMacd[1]  != INVALID_HANDLE &&
                  hFunilAtr      != INVALID_HANDLE);
      if(!hOk) { Print("FUNIL: falha ao criar handles de indicador"); return INIT_FAILED; }

      PrintFormat("FUNIL ATIVO: macro %s/%s | direcao %s/%s | risco %.2f%% | SL %.2f ATR | TP %.2f ATR",
                  TFName(InpFunilMacroA), TFName(InpFunilMacroB),
                  TFName(InpFunilDirA), TFName(InpFunilDirB),
                  InpFunilRiscoPct, InpFunilSlAtr, InpFunilTpAtr);
     }

   ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, clrBlack);
   ChartSetInteger(0, CHART_COLOR_CANDLE_BULL, C'22,163,74');
   ChartSetInteger(0, CHART_COLOR_CANDLE_BEAR, C'220,38,38');
   ChartSetInteger(0, CHART_COLOR_CHART_UP, C'22,163,74');
   ChartSetInteger(0, CHART_COLOR_CHART_DOWN, C'220,38,38');
   ChartSetInteger(0, CHART_SHOW_PRICE_SCALE, true);
   ChartSetInteger(0, CHART_SHOW_DATE_SCALE, true);
   ChartSetInteger(0, CHART_SHIFT, true);
   ChartSetInteger(0, CHART_AUTOSCROLL, true);

   if(!Geometria()) { g_W = 1200; g_H = 800; }
   for(int p = 0; p < NPAN; p++) EnsureCanvas(p);
   CriarPainel();
   AtualizarTextos();
   CalcAll();
   g_lastBar = iTime(_Symbol, _Period, 0);
   Calc10s();
   CalcVotos();
   AddLog("GEMINIANO PRIDE A/B/C iniciado");
   EventSetMillisecondTimer(350);
   DesenharTudo();
   ChartRedraw();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   int hFunilAll[11] = {hFunilMacro[0], hFunilMacro[1], hFunilBol[0], hFunilBol[1],
                        hFunilMaF[0], hFunilMaF[1], hFunilMaS[0], hFunilMaS[1],
                        hFunilMacd[0], hFunilMacd[1], hFunilAtr};
   for(int k = 0; k < 11; k++) if(hFunilAll[k] != INVALID_HANDLE) IndicatorRelease(hFunilAll[k]);
   for(int p = 0; p < NPAN; p++) if(g_cvOk[p]) g_cv[p].Destroy();
   ObjectsDeleteAll(0, P);
   ChartSetInteger(0, CHART_SCALEFIX, false);
   ChartRedraw();
  }

void OnTick()
  {
   if(MQLInfoInteger(MQL_TESTER)) VerificarCliquesTestador();
   Passo();
   if(MQLInfoInteger(MQL_TESTER))
     {
      ulong now = GetTickCount();
      if(now - g_lastDraw > 250) { g_lastDraw = now; DesenharTudo(); ChartRedraw(); }
     }
  }

void OnTimer()
  {
   DetectarNovoIndicador();
   Passo();
   DesenharTudo();
   ChartRedraw();
  }
//+------------------------------------------------------------------+