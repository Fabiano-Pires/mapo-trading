//+------------------------------------------------------------------+
//|                             MATRIOSHKA_MAMUSKA_QUADRANTE_V17.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                   MATRIOSHKA_QUADRANTES_V17.mq5  |
//|        Boneca Russa Matrioshka PRO - Fabiano Correia Monteiro    |
//|  LAYOUT: Grafico nativo ao centro + quadrantes A B C D + caixas  |
//|  E F G H (forca multi-TF, relogios, operacao, assinatura)        |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka PRO - Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "17.00"
#property description "A/B: Bonecas Russas | C: grafico central | D E F G: forca, relogios, operacao, assinatura | H: comando | I: micro 10s"
#property description "V17: 10 setups numerados no grafico (catalogo dos videos), multi-entrada, ajuste de fonte/posicao por painel."

#include <Canvas\Canvas.mqh>
#include <Trade\Trade.mqh>

#define NBTN_MAX 240
#define NVOTOS   16
#define NPAN     6      // 0=A(carrossel) 1=B 2=C(comando) 3=D(10s) 4=faixa EFGH 5=CENTRO Boneca
#define NLOG     7

enum ENUM_MA_TIPO { MA_SMA = 0, MA_EMA = 1, MA_RMA = 2, MA_WMA = 3 };

//--- INPUTS ---------------------------------------------------------
input group "=== IDENTIDADE, CONTA E LICENCA ==="
input ulong        InpMagic            = 20260101;
input long         InpContaPermitida   = 0;
input string       InpAutor            = "Fabiano Correia Pires Monteiro";
input string       InpEmail            = "cpm.fabiano@gmail.com";
input datetime     InpLicencaExpira    = D'2027.01.01 00:00';
input bool         InpLicencaAtiva     = true;        // false = desliga a trava de licenca
input group "=== DIAS E HORARIOS DE OPERACAO ==="
input bool         InpAgendaAtiva      = true;
input string       InpHorarioInicio    = "09:00";
input string       InpHorarioFim       = "17:00";
input bool         InpDomingo          = false;
input bool         InpSegunda          = true;
input bool         InpTerca            = true;
input bool         InpQuarta           = true;
input bool         InpQuinta           = true;
input bool         InpSexta            = true;
input bool         InpSabado           = false;

input group "=== LAYOUT DOS QUADRANTES ==="
input double       InpColEsqPct        = 27.0;        // % da largura: coluna esquerda (A/B)
input double       InpColDirPct        = 27.0;        // % da largura: coluna direita (C/D)
input double       InpAltCentroPct     = 56.0;        // % da altura: grafico central (resto = E/F/G/H)
input bool         InpEscalaCentro     = false;       // false = ajuste manual no grafico
input double       InpMargemEsqPct     = 2.0;         // margem geral esquerda (%)
input double       InpMargemDirPct     = 2.0;
input double       InpMargemTopoPct    = 4.0;         // reserva para os controles do terminal
input double       InpMargemBasePct    = 2.0;
input group "=== POSICAO E TAMANHO DOS PAINEIS (% DA AREA UTIL) ==="
input double       InpA_X=0,  InpA_Y=0,  InpA_W=27, InpA_H=50;      // A: carrossel (Boneca / Gestao / Ranking / Estrategias / Setups)
input double       InpB_X=0,  InpB_Y=50, InpB_W=27, InpB_H=50;      // B: Boneca inferior esquerda
input double       InpC_X=73, InpC_Y=0,  InpC_W=27, InpC_H=50;      // C: comando (topo direito)
input double       InpD_X=73, InpD_Y=50, InpD_W=27, InpD_H=50;      // D: candles 10s
input double       InpEFGH_X=24, InpEFGH_Y=78, InpEFGH_W=52, InpEFGH_H=22; // faixa inferior
input double       InpCen_X=27, InpCen_Y=0, InpCen_W=46, InpCen_H=78;      // CENTRO: Boneca Russa multi-TF
input group "=== ZOOM DO CONTEUDO POR PAINEL (botoes nao mudam) ==="
input double       InpZoomA=1.0, InpZoomB=1.0, InpZoomC=1.0, InpZoomD=1.0, InpZoomEFGH=1.0, InpZoomCen=1.0;
input group "=== CENTRO E TIMEFRAMES DO ROBO ==="
input ENUM_TIMEFRAMES InpTFDirecao = PERIOD_H1;   // contexto / direcao (video: direcao no maior TF)
input int          InpCentroQtd     = 8;          // candles no painel central

input group "=== BONECA RUSSA A (esq. superior) E B (esq. inferior) ==="
input ENUM_TIMEFRAMES InpA_TF          = PERIOD_M5;
input int          InpA_Qtd            = 5;
input ENUM_TIMEFRAMES InpB_TF          = PERIOD_H1;
input int          InpB_Qtd            = 5;

input group "=== AUTOMACAO & GESTAO EM DOLARES ==="
input bool         InpAuto             = true;
input int          InpMaxPos           = 6;           // Maximo de posicoes simultaneas
input int          InpRajadaAuto       = 3;           // Ordens por sinal (metralhada)
input double       InpLote             = 0.01;
input double       InpMetaDisparoUSD   = 3.00;        // Lucro ($) que arma a trava
input bool         InpDeixarLucroCorrer= true;
input double       InpTravaLucroUSD    = 1.00;        // Recuo maximo ($) apos a meta
input double       InpPerdaMaxUSD      = 15.0;        // Perda ($) que fecha tudo (0 = desliga)
input int          InpMaxSpread        = 0;           // Spread maximo em pontos (0 = ignora)
input double       InpAlvoUSD          = 5.0;
input double       InpStopUSD          = 5.0;
input double       InpStopMinUSD       = 2.0;
input double       InpStopMaxUSD       = 8.0;
input bool         InpStopInteligente  = true;
input bool         InpAlvoInteligente  = true;
input bool         InpExigirFiltroTend = true;        // evita entrada contra o vies M5/M15/H1
input bool         InpEvitarRajadaAuto = true;        // uma ordem por candle no automatico
input group "=== ORDENS, GRID & RAJADAS ==="
input int          InpDistPend         = 300;
input int          InpOffsetStopLimit  = 100;
input int          InpGridN            = 5;
input int          InpGridDist         = 200;
input int          InpPassoPontos      = 50;
input int          InpSlippage         = 30;
input int          InpTrailInicio      = 50;
input int          InpTrailDist        = 150;

input group "=== QUADRANTE D: CANDLES 10S + 3 MEDIAS ==="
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

input group "=== RAJADA DOS 10S (mesma regra do S10 VISOR) ==="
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
input double       InpExtremoForca     = 70.0;        // Extremo da forca para o voto de Reversao
input int          InpBiasMin          = 1;

input group "=== SETUPS DOS VIDEOS (numerados no grafico) ==="
input bool         InpSetupsAtivos     = true;        // Detectar e numerar setups no grafico
input ENUM_TIMEFRAMES InpSetupTF       = PERIOD_M5;   // TF da estrutura (swings, BOS, fibo)
input int          InpSwingK           = 2;           // Barras de cada lado para confirmar um swing
input int          InpSetupValidade    = 12;          // Validade do setup armado (em barras do TF)
input bool         InpSetupEntra       = true;        // Robo entra quando o setup dispara
input int          InpSetupOrdens      = 2;           // Ordens por setup disparado
input int          InpSetupVotoMin     = 0;           // Votos minimos a favor para entrar (0 = ignora)
input group "=== ESTRATEGIA FELIPE: ESTRUTURA + OFERTA/DEMANDA ==="
input bool         InpFelipeDisponivel = true;
input double       InpFelipeMinRR      = 2.50;
input int          InpFelipeLookback   = 250;
input int          InpFelipeSwing      = 3;
input double       InpFelipeZonaATR    = 0.60;
input group "=== CORES & FONTES ==="
input int          InpFontePaineis     = 10;
input color        InpCorFundoEsq      = C'10,12,16';
input color        InpCorFundoDirSup   = C'14,18,26';
input color        InpCorFundoDirInf   = C'8,10,14';
input color        InpCorBorda         = C'75,90,115';

//--- ESTRUTURAS & ESTADO --------------------------------------------
struct FractalCfg
  {
   ENUM_TIMEFRAMES tf, tfDef;
   int    qtd, offset, palette, opac, gap, fonte;
   bool   cheio, pavio, s10;
   bool   lay[3];
   double zoomY, panY;
  };

struct Bar10 { datetime time; double open, high, low, close; long vol; };
struct PriceZone { double center, half_width, rej_sum; int touches; datetime newest, oldest; double score; };

CCanvas  g_cv[NPAN];
CTrade   trade;
string   P = "BR17_" + IntegerToString(ChartID()) + "_";
bool     g_cvOk[NPAN];
int      g_px[NPAN], g_py[NPAN], g_pw[NPAN], g_ph[NPAN], g_btnBot[NPAN];
int      g_W = 0, g_H = 0, g_centroH = 0;

double   g_UIScale = 1.0;
int      g_FontPainel = 10;
int      g_BgIdx = 0;
bool     g_Contorno = true, g_Grade = true, g_ShowAssin = true, g_EscalaCentro = false;
bool     g_ShowPanels = true, g_ShowGuide = false, g_ShowCen = true;
string   g_RobotStatus = "INICIANDO";
double   g_layX[NPAN], g_layY[NPAN], g_layW[NPAN], g_layH[NPAN];
bool     g_layoutReady = false;
bool     g_FelipeMode = false, g_FelipeBuy = false, g_FelipeSell = false;
bool     g_UseHFT = true;
int      g_FelipeTrend = 0;
double   g_FelipeRR = 0.0, g_FelipeSL = 0.0, g_FelipeTP = 0.0;
int      g_Wins = 0, g_Losses = 0;
double   g_DD = 0.0, g_MaxEquity = 0.0;
int      g_PagA = 0; bool g_PagAuto = false; ulong g_pgLastRot = 0;

ENUM_TIMEFRAMES g_Base[7] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_H1, PERIOD_H4, PERIOD_D1, PERIOD_W1};
FractalCfg g_F[3];

color g_palUp[3][4] = {{C'22,163,74', C'16,120,55', C'2,132,199', C'14,165,233'},
                       {C'0,255,140', C'0,200,255', C'120,255,0', C'0,255,255'},
                       {C'235,242,255', C'120,200,255', C'80,170,255', C'0,229,255'}};
color g_palDn[3][4] = {{C'220,38,38', C'185,28,28', C'217,119,6', C'234,179,8'},
                       {C'255,0,110', C'255,120,0', C'255,0,255', C'255,230,0'},
                       {C'255,120,120', C'255,170,60', C'200,120,255', C'255,80,200'}};

string   g_bn[NBTN_MAX];
int      g_bw[NBTN_MAX], g_bg[NBTN_MAX], g_bp[NBTN_MAX], g_nb = 0;
bool     g_GrpOn[5];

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

// 10s
bool     g_10sHA = true, g_10sSetas = true, g_MaOn[3], g_MarcaRaj = true;
int      g_10sDir = 0, g_Qtd10s = 55;
double   g10o[], g10h[], g10l[], g10c[], g10tr[], g10m1[], g10m2[], g10m3[], g10atr[];
bool     g10buy[], g10sell[];
int      g10bd[];
long     g10vol[];
int      g10n = 0;
ulong    g_last10 = 0, g_lastDraw = 0;

// controles por painel (conteudo) e do grafico central
int      g_PanFont[NPAN], g_PanOff[NPAN];
double   g_CenZoom = 1.0, g_CenOff = 0.0, g_10Zoom = 1.0, g_10Pan = 0.0;
bool     g_10Forca = true, g_10SR = true;

// setups
string   g_stNome[11] = {"", "BREAKER BLOCK", "GOLDEN ZONE", "OTE 618-786", "SWEEP+CHOCH+FVG", "TOP-DOWN", "SWEEP+BOS+0.71", "ROMPE LINHA", "VELA DIA 50%", "ACEITACAO", "MTF+IFR7"};
string   g_stCod[11]  = {"", "BB", "GZ", "OTE", "VCF", "TD", "LSB", "TRL", "PDR", "ACC", "MTF"};
bool     g_stOn[11];
int      g_stCount[11];
int      g_stOrdens = 2;
bool     g_stEntra = true, g_stAtivo = true;
struct SetupSig { int id; int dir; double lo, hi; datetime key; datetime tArm; int state; };  // state: 0 armado 1 disparado 2 expirado 3 invalidado
SetupSig g_sig[];
int      g_stMarks = 0;
datetime g_stLastBar = 0;
int      g_oldId[200], g_oldDir[200]; datetime g_oldKey[200]; int g_oldN = 0;
int      SwH[], SwL[];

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

int RestanteSeg(ENUM_TIMEFRAMES tf)
  {
   datetime t0 = iTime(_Symbol, tf, 0);
   int rest = (int)((t0 + PeriodSeconds(tf)) - AgoraChart());
   return MathMax(0, rest);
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

string DataBR(const datetime t)
  {
   MqlDateTime d; TimeToStruct(t, d);
   return StringFormat("%02d/%02d/%04d", d.day, d.mon, d.year);
  }

bool LicencaOk() { return (!InpLicencaAtiva || TimeCurrent() < InpLicencaExpira); }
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

//--- ROBOS, RANKING, FELIPE, AGENDA E BANNER -------------------------
#define RB_N      5
#define RB_SETUP  0
#define RB_AUTO   1
#define RB_FELIPE 2
#define RB_HFT    3
#define RB_MANUAL 4
string g_rbNome[RB_N] = {"SETUPS", "AUTO", "FELIPE", "HFT 10s", "MANUAL"};
bool   g_RbOn[RB_N];
int    g_rbTr[RB_N], g_rbW[RB_N], g_rbL[RB_N];
double g_rbNet[RB_N];
ulong  g_pgLastMs = 0;

int RbDoComment(const string c)
  {
   if(StringFind(c, "SETUP") == 0) return RB_SETUP;
   if(StringFind(c, "AUTO") == 0) return RB_AUTO;
   if(StringFind(c, "FELIPE") == 0) return RB_FELIPE;
   if(StringFind(c, "HFT") == 0) return RB_HFT;
   return RB_MANUAL;
  }

void AtualizarMetricas()
  {
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq > g_MaxEquity) g_MaxEquity = eq;
   g_DD = MathMax(0.0, g_MaxEquity - eq);
   ulong agora = GetTickCount();
   if(agora - g_pgLastMs < 2000) return;
   g_pgLastMs = agora;
   for(int k = 0; k < RB_N; k++) { g_rbTr[k] = 0; g_rbW[k] = 0; g_rbL[k] = 0; g_rbNet[k] = 0.0; }
   g_Wins = 0; g_Losses = 0;
   if(!HistorySelect(0, TimeCurrent())) return;
   int n = HistoryDealsTotal();
   ulong posId[]; int posRb[];
   for(int i = 0; i < n; i++)
     {
      ulong tk = HistoryDealGetTicket(i);
      if(tk == 0) continue;
      if(HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
      if((ulong)HistoryDealGetInteger(tk, DEAL_MAGIC) != InpMagic) continue;
      ENUM_DEAL_ENTRY en = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(tk, DEAL_ENTRY);
      ulong pid = (ulong)HistoryDealGetInteger(tk, DEAL_POSITION_ID);
      if(en == DEAL_ENTRY_IN)
        {
         string cm = HistoryDealGetString(tk, DEAL_COMMENT);
         int q = ArraySize(posId); ArrayResize(posId, q + 1); ArrayResize(posRb, q + 1);
         posId[q] = pid; posRb[q] = RbDoComment(cm);
         continue;
        }
      if(en != DEAL_ENTRY_OUT) continue;
      int rb = RB_MANUAL;
      for(int q = ArraySize(posId) - 1; q >= 0; q--) if(posId[q] == pid) { rb = posRb[q]; break; }
      double r = HistoryDealGetDouble(tk, DEAL_PROFIT) + HistoryDealGetDouble(tk, DEAL_SWAP) + HistoryDealGetDouble(tk, DEAL_COMMISSION);
      g_rbTr[rb]++; g_rbNet[rb] += r;
      if(r > 0.0) { g_rbW[rb]++; g_Wins++; }
      else if(r < 0.0) { g_rbL[rb]++; g_Losses++; }
     }
  }

int ContarBE()
  {
   int c = 0;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      double op = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL);
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if(sl > 0.0 && ((isb && sl >= op) || (!isb && sl <= op))) c++;
     }
   return c;
  }

string DiasTxt()
  {
   string s = "";
   if(InpSegunda) s += "SEG ";
   if(InpTerca)   s += "TER ";
   if(InpQuarta)  s += "QUA ";
   if(InpQuinta)  s += "QUI ";
   if(InpSexta)   s += "SEX ";
   if(InpSabado)  s += "SAB ";
   if(InpDomingo) s += "DOM ";
   return s;
  }

bool AgendaPermitida()
  {
   if(!InpAgendaAtiva) return true;
   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   bool dia = (dt.day_of_week == 0 && InpDomingo) || (dt.day_of_week == 1 && InpSegunda) ||
              (dt.day_of_week == 2 && InpTerca) || (dt.day_of_week == 3 && InpQuarta) ||
              (dt.day_of_week == 4 && InpQuinta) || (dt.day_of_week == 5 && InpSexta) ||
              (dt.day_of_week == 6 && InpSabado);
   if(!dia) return false;
   int a = 0, b = 0;
   if(!ParseSessao(InpHorarioInicio + "-" + InpHorarioFim, a, b)) return false;
   return InSessao(TimeCurrent(), a, b);
  }

string RobosAtivos()
  {
   string r = "";
   if(g_stAtivo && g_RbOn[RB_SETUP]) r += "SETUPS ";
   if(!g_FelipeMode && g_RbOn[RB_AUTO]) r += "AUTO ";
   if(g_FelipeMode && g_RbOn[RB_FELIPE]) r += "FELIPE ";
   if(g_UseHFT) r += "HFT10s ";
   if(g_UseUT) r += "UT "; if(g_UseHMA) r += "HMA "; if(g_UseORB) r += "ORB ";
   if(g_UseSR) r += "SR "; if(g_UseMAStop) r += "MA "; if(g_UseRev) r += "REV ";
   if(StringLen(r) == 0) r = "NENHUM";
   return r;
  }

bool PivotHigh(const MqlRates &r[], const int i, const int d);
bool PivotLow(const MqlRates &r[], const int i, const int d);
void Refresh();

void CalcFelipe()
  {
   g_FelipeBuy = false; g_FelipeSell = false; g_FelipeTrend = 0; g_FelipeRR = 0.0; g_FelipeSL = 0.0; g_FelipeTP = 0.0;
   if(!InpFelipeDisponivel) return;
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, _Period, 1, MathMax(80, InpFelipeLookback), r);
   int d = MathMax(1, InpFelipeSwing);
   if(n < d * 2 + 20) return;
   int hi[2] = {-1, -1}, lo[2] = {-1, -1};
   for(int i = n - d - 1; i >= d && (hi[1] < 0 || lo[1] < 0); i--)
     {
      if(hi[0] < 0 && PivotHigh(r, i, d)) hi[0] = i;
      else if(hi[1] < 0 && PivotHigh(r, i, d)) hi[1] = i;
      if(lo[0] < 0 && PivotLow(r, i, d)) lo[0] = i;
      else if(lo[1] < 0 && PivotLow(r, i, d)) lo[1] = i;
     }
   if(hi[0] < 0 || hi[1] < 0 || lo[0] < 0 || lo[1] < 0) return;
   bool up = r[hi[0]].high > r[hi[1]].high && r[lo[0]].low > r[lo[1]].low;
   bool dn = r[hi[0]].high < r[hi[1]].high && r[lo[0]].low < r[lo[1]].low;
   if(!up && !dn) return;
   g_FelipeTrend = up ? 1 : -1;
   double atr = (g_atrNow > 0.0) ? g_atrNow : MathMax(_Point * 10.0, r[n - 1].high - r[n - 1].low);
   double px = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   int z = -1;
   for(int i = n - 2; i >= MathMax(0, n - 40); i--)
     {
      if(up && r[i].close < r[i].open) { z = i; break; }
      if(dn && r[i].close > r[i].open) { z = i; break; }
     }
   if(z < 0) return;
   double zl = r[z].low, zh = r[z].high, margem = atr * MathMax(0.1, InpFelipeZonaATR);
   bool naZona = (px >= zl - margem && px <= zh + margem);
   if(!naZona) return;
   double entry = up ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl = up ? zl - atr * 0.10 : zh + atr * 0.10;
   double target = up ? r[hi[0]].high : r[lo[0]].low;
   double risco = MathAbs(entry - sl), ganho = MathAbs(target - entry);
   if(risco <= _Point || ganho <= _Point) return;
   g_FelipeRR = ganho / risco; g_FelipeSL = NormalizeDouble(sl, _Digits); g_FelipeTP = NormalizeDouble(target, _Digits);
   if(g_FelipeRR < MathMax(1.0, InpFelipeMinRR)) return;
   if(up) g_FelipeBuy = true; else g_FelipeSell = true;
  }

void AtualizarBanner()
  {
   string o = P + "BANNER";
   if(ObjectFind(0, o) < 0)
     {
      ObjectCreate(0, o, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetString(0, o, OBJPROP_FONT, "Segoe UI Bold");
      ObjectSetInteger(0, o, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, o, OBJPROP_ZORDER, 200);
     }
   bool certo = (_Period == InpSetupTF);
   string txt = "ESTRATEGIA: " + RobosAtivos() + "| DIRECAO " + TFName(InpTFDirecao) +
                " | ENTRADA " + TFName(InpSetupTF) + " | GRAFICO " + TFName(_Period) +
                (certo ? " (OK)" : " -> OPERE NO " + TFName(InpSetupTF)) + " | " + g_RobotStatus;
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, o, OBJPROP_COLOR, certo ? clrLime : clrOrange);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, g_px[5] + 8);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, g_py[5] + 2);
  }

//--- CALCULOS DE SINAIS ---------------------------------------------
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

// Forca de compra/venda do candle "sh" em qualquer timeframe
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

//--- CANDLES DE 10 SEGUNDOS (ticks reais; fallback a partir do M1) ---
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

// Calcula tudo do quadrante D (independente do desenho: o robo vota mesmo no testador)
void Calc10s()
  {
   ulong now = GetTickCount();
   if(now - g_last10 < 150) return;
   g_last10 = now;

   Bar10 bars[];
   int n = ColetarBars10s(g_Qtd10s + 60, bars);
   if(n < 6) { g10n = 0; return; }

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

   //--- rajada (candles reais, igual ao S10 VISOR)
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
  }

//+------------------------------------------------------------------+
//| CATALOGO DE SETUPS (formulas extraidas dos 10 videos)             |
//|  #1 Breaker Block            #2 Golden Zone 0.5-0.618             |
//|  #3 OTE 0.618-0.786          #4 Varredura + CHoCH + FVG           |
//|  #5 Top-down (fundo do TF maior)  #6 Sweep + BOS + 0.71 + OB/FVG |
//|  #7 Rompimento de linha + reteste #8 Vela diaria anterior 50%    |
//|  #9 Aceitacao fora da area de valor #10 Alinhamento MTF + IFR7   |
//+------------------------------------------------------------------+
void FindSwings(const MqlRates &r[], const int n, const int k)
  {
   ArrayResize(SwH, 0); ArrayResize(SwL, 0);
   for(int i = k; i <= n - 2 - k; i++)
     {
      bool h = true, l = true;
      for(int o = 1; o <= k; o++)
        {
         if(r[i].high <= r[i - o].high || r[i].high < r[i + o].high) h = false;
         if(r[i].low  >= r[i - o].low  || r[i].low  > r[i + o].low)  l = false;
        }
      if(h) { int q = ArraySize(SwH); ArrayResize(SwH, q + 1); SwH[q] = i; }
      if(l) { int q = ArraySize(SwL); ArrayResize(SwL, q + 1); SwL[q] = i; }
     }
  }

bool SigExists(const int id, const int dir, const datetime key)
  {
   for(int i = 0; i < ArraySize(g_sig); i++)
      if(g_sig[i].id == id && g_sig[i].dir == dir && g_sig[i].key == key) return true;
   int m = MathMin(g_oldN, 200);
   for(int i = 0; i < m; i++)
      if(g_oldId[i] == id && g_oldDir[i] == dir && g_oldKey[i] == key) return true;
   return false;
  }

string SigObj(const int i, const string pre)
  {
   return P + pre + IntegerToString(g_sig[i].id) + "_" + IntegerToString(g_sig[i].dir > 0 ? 1 : 2) + "_" + IntegerToString((long)g_sig[i].key);
  }

void SigDesenha(const int i)
  {
   datetime t1 = g_sig[i].key;
   datetime t2 = t1 + (datetime)(PeriodSeconds(InpSetupTF) * MathMax(2, InpSetupValidade));
   color cor = (g_sig[i].dir > 0) ? C'0,120,80' : C'170,40,60';
   string rn = SigObj(i, "ZR");
   if(ObjectFind(0, rn) < 0) ObjectCreate(0, rn, OBJ_RECTANGLE, 0, t1, g_sig[i].hi, t2, g_sig[i].lo);
   ObjectSetInteger(0, rn, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, rn, OBJPROP_FILL, true);
   ObjectSetInteger(0, rn, OBJPROP_BACK, true);
   ObjectSetInteger(0, rn, OBJPROP_SELECTABLE, false);
   string tn = SigObj(i, "ZT");
   if(ObjectFind(0, tn) < 0) ObjectCreate(0, tn, OBJ_TEXT, 0, t1, (g_sig[i].dir > 0) ? g_sig[i].lo : g_sig[i].hi);
   ObjectSetString(0, tn, OBJPROP_TEXT, StringFormat("#%d %s", g_sig[i].id, g_stNome[g_sig[i].id]));
   ObjectSetString(0, tn, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, tn, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, tn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, tn, OBJPROP_ANCHOR, (g_sig[i].dir > 0) ? ANCHOR_LEFT_UPPER : ANCHOR_LEFT_LOWER);
   ObjectSetInteger(0, tn, OBJPROP_SELECTABLE, false);
  }

void RemoveSig(const int i)
  {
   int slot = g_oldN % 200;
   g_oldId[slot] = g_sig[i].id; g_oldDir[slot] = g_sig[i].dir; g_oldKey[slot] = g_sig[i].key; g_oldN++;
   ObjectDelete(0, SigObj(i, "ZR"));
   ObjectDelete(0, SigObj(i, "ZT"));
   int n = ArraySize(g_sig);
   for(int k = i; k < n - 1; k++) g_sig[k] = g_sig[k + 1];
   ArrayResize(g_sig, n - 1);
  }

void AddSig(const int id, const int dir, const double lo, const double hi, const datetime key)
  {
   if(!g_stOn[id] || hi <= lo || SigExists(id, dir, key)) return;
   if(ArraySize(g_sig) >= 40) RemoveSig(0);
   int n = ArraySize(g_sig);
   ArrayResize(g_sig, n + 1);
   g_sig[n].id = id; g_sig[n].dir = dir; g_sig[n].lo = lo; g_sig[n].hi = hi;
   g_sig[n].key = key; g_sig[n].tArm = TimeCurrent(); g_sig[n].state = 0;
   SigDesenha(n);
   AddLog(StringFormat("SETUP #%d %s armado (%s)", id, g_stNome[id], dir > 0 ? "COMPRA" : "VENDA"));
  }

void Emite(const int id, const int dir, const double zlo, const double zhi, const datetime key)
  {
   double a = dir * zlo, b = dir * zhi;
   AddSig(id, dir, MathMin(a, b), MathMax(a, b), key);
  }

bool ZonaLivre(const MqlRates &r[], const int iT, const int c, const double zhi)
  {
   for(int j = iT + 1; j <= c; j++) if(r[j].low <= zhi) return false;
   return true;
  }

bool Confluencia(const MqlRates &r[], const int iL, const int iT, const double zlo, const double zhi)
  {
   for(int mm = iL + 1; mm <= iT - 1; mm++)            // FVG de alta dentro da perna
      if(r[mm + 1].low > r[mm - 1].high && r[mm + 1].low >= zlo && r[mm - 1].high <= zhi) return true;
   for(int j = iL; j >= MathMax(0, iL - 3); j--)        // order block: ultima vela de baixa no fundo
      if(r[j].close < r[j].open) { if(r[j].high >= zlo && r[j].low <= zhi) return true; break; }
   return false;
  }

// Deteccao de COMPRA sobre dados ja espelhados quando dir < 0 (vale para #1 #2 #3 #4 #5 #6 #7)
void DetectBull(const MqlRates &r[], const int n, const double &atr[], const int dir, const double htfLvl, const bool htfOk)
  {
   int c = n - 2;
   double A = atr[c];
   if(A <= 0.0) return;
   int nl = ArraySize(SwL), nh = ArraySize(SwH);
   if(nl < 2 || nh < 2) return;

   for(int m = nl - 1; m >= MathMax(1, nl - 3); m--)
     {
      int iL = SwL[m], iP = SwL[m - 1];
      int iH0 = -1;
      for(int q = nh - 1; q >= 0; q--) if(SwH[q] < iL) { iH0 = SwH[q]; break; }
      if(iH0 < 0) continue;
      int bos = -1;                                     // quebra de estrutura (BOS / MSS / CHoCH)
      for(int j = iL + 1; j <= c; j++) if(r[j].close > r[iH0].high) { bos = j; break; }
      if(bos < 0) continue;
      double top = r[bos].high; int iT = bos;
      for(int j = bos; j <= c; j++) if(r[j].high > top) { top = r[j].high; iT = j; }
      double low = r[iL].low, R = top - low;
      if(R < 1.2 * A) continue;
      bool lost = false;
      for(int j = bos; j <= c; j++) if(r[j].low < low) { lost = true; break; }
      if(lost) continue;
      if(c - iT > InpSetupValidade * 3) continue;

      bool lowerLow = (iL - iP <= 60 && r[iL].low < r[iP].low);
      bool sweep = lowerLow && (r[iL].close > r[iP].low || r[iL + 1].close > r[iP].low);
      datetime key = r[iL].time;
      double hi, lo;

      if(lowerLow)
        {
         hi = top - 0.5 * R;   lo = top - 0.618 * R;                       // #2 Golden Zone
         if(ZonaLivre(r, iT, c, hi)) Emite(2, dir, lo, hi, key);
         hi = top - 0.618 * R; lo = top - 0.786 * R;                       // #3 OTE
         if(ZonaLivre(r, iT, c, hi)) Emite(3, dir, lo, hi, key);

         for(int j = iL - 1; j >= MathMax(0, iL - 20); j--)                // #1 Breaker Block
            if(r[j].close > r[j].open)
              {
               if(r[j].high < top && r[j].low > low && ZonaLivre(r, iT, c, r[j].high)) Emite(1, dir, r[j].low, r[j].high, key);
               break;
              }
        }

      if(sweep)
        {
         hi = top - 0.66 * R; lo = top - 0.76 * R;                         // #6 0.71 + OB/FVG
         if(ZonaLivre(r, iT, c, hi) && Confluencia(r, iL, iT, lo, hi)) Emite(6, dir, lo, hi, key);

         if(htfOk && low <= htfLvl + 0.25 * A)                             // #5 fundo do TF maior
           {
            hi = top - 0.5 * R; lo = top - 0.618 * R;
            if(ZonaLivre(r, iT, c, hi)) Emite(5, dir, lo, hi, key);
           }

         for(int mm = iT - 1; mm >= iL + 1; mm--)                          // #4 FVG da perna
            if(r[mm + 1].low > r[mm - 1].high)
              {
               double gLo = r[mm - 1].high, gHi = r[mm + 1].low;
               bool tocado = false;
               for(int j = mm + 2; j <= c; j++) if(r[j].low <= gHi) { tocado = true; break; }
               if(!tocado && gHi - gLo >= 0.1 * A) Emite(4, dir, gLo, gHi, key);
               break;
              }
        }
     }

   // #7 rompimento de linha de tendencia + reteste
   int b = SwH[nh - 1], a = SwH[nh - 2];
   if(b - a >= 3 && r[b].high < r[a].high && c - b <= 40)
     {
      double slope = (r[b].high - r[a].high) / (double)(b - a);
      for(int j = b + 1; j <= c; j++)
        {
         double ln = r[b].high + slope * (j - b), lp = r[b].high + slope * (j - 1 - b);
         if(r[j].close > ln && r[j - 1].close <= lp)
           {
            if(c - j <= InpSetupValidade)
              {
               double zhi = ln + 0.3 * A, zlo = ln - 0.3 * A;
               bool tocado = false;
               for(int q = j + 1; q <= c; q++) if(r[q].low <= zhi) { tocado = true; break; }
               if(!tocado) Emite(7, dir, zlo, zhi, r[b].time);
              }
            break;
           }
        }
     }
  }

// #8 vela diaria anterior: maxima / minima / 50% + varredura
void DetectPDR(const MqlRates &r[], const int n, const double &atr[])
  {
   int c = n - 2;
   double A = atr[c];
   if(A <= 0.0) return;
   MqlRates d[]; ArraySetAsSeries(d, false);
   if(CopyRates(_Symbol, PERIOD_D1, 1, 1, d) != 1) return;
   double pdh = d[0].high, pdl = d[0].low, mid = (pdh + pdl) / 2.0;
   for(int b = c; b >= c - 1; b--)
     {
      if(r[b].high > pdh && r[b].close < pdh && r[c].close > mid) AddSig(8, -1, r[c].close - 0.3 * A, r[c].close + 0.3 * A, r[b].time);
      if(r[b].low  < pdl && r[b].close > pdl && r[c].close < mid) AddSig(8, 1,  r[c].close - 0.3 * A, r[c].close + 0.3 * A, r[b].time);
     }
  }

// #10 alinhamento de 3 tempos (EMA21) + IFR7 em pullback
void DetectMTF(const MqlRates &r[], const int n, const double &atr[])
  {
   int c = n - 2;
   double A = atr[c];
   if(A <= 0.0) return;
   ENUM_TIMEFRAMES tt[3];
   tt[0] = InpSetupTF; tt[1] = NextBaseTF(tt[0], +1); tt[2] = NextBaseTF(tt[1], +1);
   if(tt[1] == tt[0] || tt[2] == tt[1]) return;
   int up = 0, dn = 0;
   for(int k = 0; k < 3; k++)
     {
      double cl[]; ArraySetAsSeries(cl, false);
      if(CopyClose(_Symbol, tt[k], 1, 60, cl) < 40) return;
      double ema = cl[0], al = 2.0 / 22.0;
      for(int i = 1; i < ArraySize(cl); i++) ema = cl[i] * al + ema * (1.0 - al);
      int z = ArraySize(cl) - 1;
      if(cl[z] > ema) up++; else if(cl[z] < ema) dn++;
     }
   int per = 7;
   double g = 0.0, l = 0.0;
   for(int i = 1; i <= per; i++) { double ch = r[i].close - r[i - 1].close; if(ch > 0) g += ch; else l -= ch; }
   g /= per; l /= per;
   for(int i = per + 1; i <= c; i++)
     {
      double ch = r[i].close - r[i - 1].close;
      g = (g * (per - 1) + (ch > 0 ? ch : 0.0)) / per;
      l = (l * (per - 1) + (ch < 0 ? -ch : 0.0)) / per;
     }
   double rsi = (l == 0.0) ? 100.0 : 100.0 - 100.0 / (1.0 + g / l);
   if(up == 3 && rsi <= 30.0) AddSig(10, 1,  r[c].close - 0.3 * A, r[c].close + 0.3 * A, r[c].time);
   if(dn == 3 && rsi >= 70.0) AddSig(10, -1, r[c].close - 0.3 * A, r[c].close + 0.3 * A, r[c].time);
  }

// #9 perfil de volume (tick volume): aceitacao fora da area de valor ou rompimento sem aceitacao
void DetectACC(const MqlRates &r[], const int n, const double &atr[])
  {
   int c = n - 2;
   double A = atr[c];
   if(A <= 0.0) return;
   int i1 = c - 3, i0 = MathMax(1, i1 - 120);
   if(i1 - i0 < 40) return;
   double mx = -DBL_MAX, mn = DBL_MAX;
   for(int i = i0; i <= i1; i++) { mx = MathMax(mx, r[i].high); mn = MathMin(mn, r[i].low); }
   int NB = 30;
   double step = (mx - mn) / NB;
   if(step <= 0.0) return;
   double vb[]; ArrayResize(vb, NB); ArrayInitialize(vb, 0.0);
   double vsum = 0.0;
   for(int i = i0; i <= i1; i++)
     {
      int b1 = (int)MathFloor((r[i].low - mn) / step), b2 = (int)MathFloor((r[i].high - mn) / step);
      b1 = MathMax(0, MathMin(NB - 1, b1)); b2 = MathMax(0, MathMin(NB - 1, b2));
      double v = (double)r[i].tick_volume / (double)(b2 - b1 + 1);
      for(int b = b1; b <= b2; b++) vb[b] += v;
      vsum += (double)r[i].tick_volume;
     }
   int poc = ArrayMaximum(vb);
   double tot = 0.0;
   for(int b = 0; b < NB; b++) tot += vb[b];
   int ivl = poc, ivh = poc;
   double acc = vb[poc];
   while(acc < 0.7 * tot && (ivl > 0 || ivh < NB - 1))
     {
      double dnV = (ivl > 0) ? vb[ivl - 1] : -1.0, upV = (ivh < NB - 1) ? vb[ivh + 1] : -1.0;
      if(upV >= dnV) { ivh++; acc += vb[ivh]; } else { ivl--; acc += vb[ivl]; }
     }
   double vah = mn + (ivh + 1) * step, val = mn + ivl * step;
   double avgV = vsum / (double)(i1 - i0 + 1);
   double c0 = r[c - 2].close, c1 = r[c - 1].close, c2 = r[c].close;
   double v1 = (double)r[c - 1].tick_volume, v2 = (double)r[c].tick_volume;

   if(c0 <= vah && c1 > vah && c2 > vah && (v1 + v2) >= 1.6 * avgV) AddSig(9, 1,  vah - 0.3 * A, vah + 0.2 * A, r[c].time);   // aceitacao acima: compra no reteste
   if(c0 >= val && c1 < val && c2 < val && (v1 + v2) >= 1.6 * avgV) AddSig(9, -1, val - 0.2 * A, val + 0.3 * A, r[c].time);   // aceitacao abaixo: venda no reteste
   if(c0 <= vah && c1 > vah && c2 <= vah && v1 < 0.8 * avgV)        AddSig(9, -1, vah - 0.3 * A, vah, r[c].time);                // sem aceitacao: fade
   if(c0 >= val && c1 < val && c2 >= val && v1 < 0.8 * avgV)        AddSig(9, 1,  val, val + 0.3 * A, r[c].time);
  }

void DetectarSetups()
  {
   if(!g_stAtivo) return;
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, InpSetupTF, 0, 300, r);
   if(n < 80) return;
   double atr[]; BuildATR(r, n, atr, 14);
   int k = MathMax(1, MathMin(5, InpSwingK));

   ENUM_TIMEFRAMES th = NextBaseTF(InpSetupTF, +1);
   MqlRates hr[]; ArraySetAsSeries(hr, false);
   int nh = CopyRates(_Symbol, th, 1, 24, hr);
   bool hOk = (nh >= 10 && th != InpSetupTF);
   double hMax = -DBL_MAX, hMin = DBL_MAX;
   if(hOk) for(int i = 0; i < nh; i++) { hMax = MathMax(hMax, hr[i].high); hMin = MathMin(hMin, hr[i].low); }

   FindSwings(r, n, k);
   DetectBull(r, n, atr, +1, hOk ? hMin : 0.0, hOk);

   MqlRates mr[]; ArrayResize(mr, n);
   for(int i = 0; i < n; i++) { mr[i] = r[i]; mr[i].high = -r[i].low; mr[i].low = -r[i].high; mr[i].open = -r[i].open; mr[i].close = -r[i].close; }
   FindSwings(mr, n, k);
   DetectBull(mr, n, atr, -1, hOk ? -hMax : 0.0, hOk);

   DetectPDR(r, n, atr);
   DetectMTF(r, n, atr);
   DetectACC(r, n, atr);
  }

void MarcaDisparo(const int id, const int dir)
  {
   g_stMarks++;
   string nm = P + "TG" + IntegerToString(g_stMarks);
   ObjectCreate(0, nm, OBJ_TEXT, 0, TimeCurrent(), SymbolInfoDouble(_Symbol, SYMBOL_BID));
   ObjectSetString(0, nm, OBJPROP_TEXT, StringFormat("%s #%d", dir > 0 ? "^" : "v", id));
   ObjectSetString(0, nm, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 12);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, dir > 0 ? clrLime : clrRed);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, dir > 0 ? ANCHOR_UPPER : ANCHOR_LOWER);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   if(g_stMarks > 60) ObjectDelete(0, P + "TG" + IntegerToString(g_stMarks - 60));
  }

void ChecarSetups()
  {
   if(!g_stAtivo) return;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(bid <= 0.0) return;
   datetime now = TimeCurrent();
   int vsec = PeriodSeconds(InpSetupTF) * MathMax(2, InpSetupValidade);

   for(int i = ArraySize(g_sig) - 1; i >= 0; i--)
     {
      if(g_sig[i].state != 0)
        {
         if(now - g_sig[i].tArm > vsec * 3) RemoveSig(i);
         continue;
        }
      int id = g_sig[i].id, dir = g_sig[i].dir;
      double h = g_sig[i].hi - g_sig[i].lo;
      if(now - g_sig[i].tArm > vsec)
        { g_sig[i].state = 2; ObjectSetInteger(0, SigObj(i, "ZR"), OBJPROP_COLOR, clrDimGray); continue; }
      bool broke = (dir > 0) ? (bid < g_sig[i].lo - 0.5 * h) : (bid > g_sig[i].hi + 0.5 * h);
      if(broke)
        { g_sig[i].state = 3; ObjectSetInteger(0, SigObj(i, "ZR"), OBJPROP_COLOR, clrDimGray); continue; }
      bool touch = (dir > 0) ? (bid <= g_sig[i].hi && bid >= g_sig[i].lo - 0.5 * h)
                             : (bid >= g_sig[i].lo && bid <= g_sig[i].hi + 0.5 * h);
      if(!touch) continue;

      g_sig[i].state = 1;
      g_stCount[id]++;
      MarcaDisparo(id, dir);
      AddLog(StringFormat("SETUP #%d %s DISPAROU (%s)", id, g_stCod[id], dir > 0 ? "COMPRA" : "VENDA"));

      int posAtual = ContarPosicoes();
      bool votoOk = (InpSetupVotoMin <= 0) || ((dir > 0 ? g_vBuy : g_vSell) >= InpSetupVotoMin);
      bool spreadOk = (InpMaxSpread <= 0) || (SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) <= InpMaxSpread);
      if(g_stEntra && g_AutoTrade && g_RbOn[RB_SETUP] && AgendaPermitida() && LicencaOk() && votoOk && spreadOk && posAtual < InpMaxPos)
        {
         int nOrd = MathMax(1, MathMin(InpMaxPos - posAtual, g_stOrdens));
         int ok = 0;
         for(int q = 1; q <= nOrd; q++)
            if(EnviarMercado(dir > 0, NormLot(g_Lote), StringFormat("SETUP %d", id))) ok++;
         if(ok > 0) AddLog(StringFormat("ENTRADA #%d %s x%d", id, dir > 0 ? "COMPRA" : "VENDA", ok));
        }
     }
  }

int SetupNet()
  {
   int net = 0;
   datetime now = TimeCurrent();
   int vsec = PeriodSeconds(InpSetupTF) * MathMax(2, InpSetupValidade);
   for(int i = 0; i < ArraySize(g_sig); i++)
      if((g_sig[i].state == 0 || g_sig[i].state == 1) && now - g_sig[i].tArm <= vsec) net += g_sig[i].dir;
   return (net > 0) ? 1 : ((net < 0) ? -1 : 0);
  }

//--- EXECUCAO DE ORDENS & AUTOMACAO ---------------------------------
bool CalcSLTP(const bool buy, const double entry, const double lot, double &sl, double &tp)
  {
   if(!LicencaOk()) return false;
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
   if(g_FelipeMode && ((buy && g_FelipeBuy) || (!buy && g_FelipeSell)) && g_FelipeSL > 0 && g_FelipeTP > 0)
     {
      sl = g_FelipeSL; tp = g_FelipeTP;
      if((buy && sl < entry && tp > entry) || (!buy && sl > entry && tp < entry)) return true;
     }
   tpD = MathMax(tpD, stopLvl + _Point * 10);
   slD = MathMax(slD, stopLvl + _Point * 10);
   sl = NormalizeDouble(buy ? entry - slD : entry + slD, _Digits);
   tp = NormalizeDouble(buy ? entry + tpD : entry - tpD, _Digits);
   return true;
  }

bool EnviarMercado(const bool buy, const double lot, const string cmt)
  {
   double entry = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID), sl, tp;
   if(!CalcSLTP(buy, entry, lot, sl, tp)) return false;
   return buy ? trade.Buy(lot, _Symbol, 0, sl, tp, cmt) : trade.Sell(lot, _Symbol, 0, sl, tp, cmt);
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
   if(ContarPosicoes() == 0) { g_MetaAtingida = false; g_PicoLucroUSD = 0.0; return; }
   double meta = MathMax(0.01, InpMetaDisparoUSD), recuo = MathMax(0.01, InpTravaLucroUSD), lucro = LucroEA();

   if(InpPerdaMaxUSD > 0.0 && lucro <= -InpPerdaMaxUSD)
     {
      FecharTudo(); CancelarPendentes();
      g_lastTradeBar = iTime(_Symbol, _Period, 0);
      g_MetaAtingida = false; g_PicoLucroUSD = 0.0;
      AddLog(StringFormat("PERDA MAX %.2f -> FECHOU TUDO", lucro));
      return;
     }

   if(lucro > g_PicoLucroUSD) g_PicoLucroUSD = lucro;
   if(!g_MetaAtingida && lucro >= meta) { g_MetaAtingida = true; CancelarPendentes(); AddLog(StringFormat("META %.2f ARMADA (trava)", lucro)); }
   if(!g_MetaAtingida) return;
   double piso = InpDeixarLucroCorrer ? MathMax(meta, g_PicoLucroUSD - recuo) : meta;
   if(lucro < piso)
     {
      FecharTudo(); CancelarPendentes();
      AddLog(StringFormat("TRAVA: fechou com %.2f (pico %.2f)", lucro, g_PicoLucroUSD));
      g_MetaAtingida = false; g_PicoLucroUSD = 0.0;
     }
  }

void DisparoManual(const bool buy, const int quantidade)
  {
   int n = MathMax(1, MathMin(20, quantidade));
   double lot = NormLot(g_Lote);
   for(int k = 1; k <= n; k++) EnviarMercado(buy, lot, "HFT DISPARO " + IntegerToString(k));
   AddLog(StringFormat("DISPARO %s x%d", buy ? "BUY" : "SELL", n));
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
   if(g_UseHFT) AddVoto("Micro 10s", g_10sDir, 1);
   if(g_UseHFT && g10n > 3)
     {
      int rj = (g10bd[g10n - 1] != 0) ? g10bd[g10n - 1] : g10bd[g10n - 2];
      AddVoto("Rajada 10s", rj, 1);
     }
   AddVoto("Forca",    (g_cfC >= InpForcaMin) ? 1 : ((g_cfV >= InpForcaMin) ? -1 : 0), 1);
   if(g_UseRev)
     {
      int rev = 0;
      if(g_cfV >= InpExtremoForca && g_fC > g_cfC) rev = 1;        // extremo de venda e virando
      else if(g_cfC >= InpExtremoForca && g_fV > g_cfV) rev = -1;  // extremo de compra e virando
      AddVoto("Reversao", rev, 1);
     }
   if(g_stAtivo) AddVoto("Setups", SetupNet(), 1);
   if(g_FelipeMode) AddVoto("Felipe", g_FelipeBuy ? 1 : (g_FelipeSell ? -1 : 0), 2);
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
   if(!g_AutoTrade) { g_StatusAuto = "AUTO DESLIGADO"; g_RobotStatus = "MANUAL"; return; }
   if(!LicencaOk()) { g_StatusAuto = "LICENCA EXPIRADA"; g_RobotStatus = "LICENCA EXPIRADA"; return; }
   if(!AgendaPermitida()) { g_StatusAuto = "FORA DA AGENDA"; g_RobotStatus = "FORA DO HORARIO"; return; }
   int robo = g_FelipeMode ? RB_FELIPE : RB_AUTO;
   if(!g_RbOn[robo]) { g_StatusAuto = "ROBO " + g_rbNome[robo] + " OFF"; g_RobotStatus = "ROBO DESABILITADO"; return; }
   int posAtual = ContarPosicoes();
   if(posAtual >= InpMaxPos) { g_StatusAuto = StringFormat("MAX POS (%d/%d)", posAtual, InpMaxPos); g_RobotStatus = "LIMITE DE POSICOES"; return; }

   datetime bar = iTime(_Symbol, _Period, 0);
   if(bar == g_lastTradeBar) { g_StatusAuto = "AGUARDANDO PROX. CANDLE"; g_RobotStatus = "COOLDOWN DO CANDLE"; return; }

   bool bt = (g_UseUT && g_sigBuy);
   bool st = (g_UseUT && g_sigSell);
   if(InpGatilhoConsenso)
     {
      if(g_vDecisao == "COMPRA") bt = true;
      if(g_vDecisao == "VENDA")  st = true;
     }
   if(!bt && !st) { g_StatusAuto = "FILTRANDO ENTRADA..."; g_RobotStatus = "AGUARDANDO SINAL"; return; }
   if(g_FelipeMode && ((!g_FelipeBuy && bt) || (!g_FelipeSell && st))) { g_StatusAuto = "FELIPE: SEM ZONA/CONFIRMACAO"; g_RobotStatus = "FELIPE AGUARDANDO"; return; }
   if(InpExigirFiltroTend && ((bt && g_bias < 0) || (st && g_bias > 0))) { g_StatusAuto = "CONTRA VIES - BLOQUEADO"; g_RobotStatus = "BLOQUEADO PELO VIES"; return; }
   if(g_cvol < InpVolMin) { g_StatusAuto = StringFormat("VOL BAIXO (%.2f < %.2f)", g_cvol, InpVolMin); g_RobotStatus = "BLOQUEADO: VOLATILIDADE"; return; }
   if(InpMaxSpread > 0 && SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > InpMaxSpread) { g_StatusAuto = "SPREAD ALTO"; g_RobotStatus = "BLOQUEADO: SPREAD"; return; }

   int n = InpEvitarRajadaAuto ? 1 : MathMax(1, MathMin(InpMaxPos - posAtual, g_RajadaAuto));
   string pref = g_FelipeMode ? "FELIPE " : "AUTO ";
   bool ok = false;
   if(bt && !st && g_vDecisao == "COMPRA")
     {
      for(int k = 1; k <= n; k++) if(EnviarMercado(true, NormLot(g_Lote), pref + "COMPRA " + IntegerToString(k))) ok = true;
      if(ok) { g_lastTradeBar = bar; g_StatusAuto = "COMPRA EXECUTADA!"; g_RobotStatus = "OPERANDO COMPRA"; AddLog(StringFormat("%sCOMPRA x%d (C%d x V%d)", pref, n, g_vBuy, g_vSell)); }
     }
   else if(st && !bt && g_vDecisao == "VENDA")
     {
      for(int k = 1; k <= n; k++) if(EnviarMercado(false, NormLot(g_Lote), pref + "VENDA " + IntegerToString(k))) ok = true;
      if(ok) { g_lastTradeBar = bar; g_StatusAuto = "VENDA EXECUTADA!"; g_RobotStatus = "OPERANDO VENDA"; AddLog(StringFormat("%sVENDA x%d (C%d x V%d)", pref, n, g_vBuy, g_vSell)); }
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
   AddLog("REVERSAO de posicao");
  }

//+------------------------------------------------------------------+
//| GEOMETRIA & CANVAS                                                |
//+------------------------------------------------------------------+
bool Geometria()
  {
   int W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(W < 400 || H < 300) return false;
   g_W = W; g_H = H;
   double ml = ClampVal(InpMargemEsqPct, 0.0, 20.0) / 100.0 * W;
   double mr = ClampVal(InpMargemDirPct, 0.0, 20.0) / 100.0 * W;
   double mt = ClampVal(InpMargemTopoPct, 0.0, 20.0) / 100.0 * H;
   double mb = ClampVal(InpMargemBasePct, 0.0, 20.0) / 100.0 * H;
   double aw = MathMax(300.0, W - ml - mr), ah = MathMax(220.0, H - mt - mb);
   if(!g_layoutReady)
     {
      g_layX[0] = InpA_X;    g_layY[0] = InpA_Y;    g_layW[0] = InpA_W;    g_layH[0] = InpA_H;
      g_layX[1] = InpB_X;    g_layY[1] = InpB_Y;    g_layW[1] = InpB_W;    g_layH[1] = InpB_H;
      g_layX[2] = InpC_X;    g_layY[2] = InpC_Y;    g_layW[2] = InpC_W;    g_layH[2] = InpC_H;
      g_layX[3] = InpD_X;    g_layY[3] = InpD_Y;    g_layW[3] = InpD_W;    g_layH[3] = InpD_H;
      g_layX[4] = InpEFGH_X; g_layY[4] = InpEFGH_Y; g_layW[4] = InpEFGH_W; g_layH[4] = InpEFGH_H;
      g_layX[5] = InpCen_X;  g_layY[5] = InpCen_Y;  g_layW[5] = InpCen_W;  g_layH[5] = InpCen_H;
      g_layoutReady = true;
     }
   for(int p = 0; p < NPAN; p++)
     {
      double xx = ClampVal(g_layX[p], 0.0, 99.0), yy = ClampVal(g_layY[p], 0.0, 99.0);
      double ww = ClampVal(g_layW[p], 5.0, 100.0 - xx), hh = ClampVal(g_layH[p], 5.0, 100.0 - yy);
      g_px[p] = (int)MathRound(ml + aw * xx / 100.0);
      g_py[p] = (int)MathRound(mt + ah * yy / 100.0);
      g_pw[p] = (int)MathRound(aw * ww / 100.0);
      g_ph[p] = (int)MathRound(ah * hh / 100.0);
      if(g_pw[p] < 60) g_pw[p] = 60;
      if(g_ph[p] < 60) g_ph[p] = 60;
     }
   g_centroH = (int)MathRound(H * ClampVal(InpAltCentroPct, 35.0, 80.0) / 100.0);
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

void CriarAlcas()
  {
   for(int p = 0; p < NPAN; p++)
     {
      string mv = P + "MOVE" + IntegerToString(p), sz = P + "SIZE" + IntegerToString(p);
      if(ObjectFind(0, mv) < 0) ObjectCreate(0, mv, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      if(ObjectFind(0, sz) < 0) ObjectCreate(0, sz, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      for(int k = 0; k < 2; k++)
        {
         string o = (k == 0 ? mv : sz);
         ObjectSetInteger(0, o, OBJPROP_XSIZE, k == 0 ? 42 : 12);
         ObjectSetInteger(0, o, OBJPROP_YSIZE, k == 0 ? 8 : 12);
         ObjectSetInteger(0, o, OBJPROP_BGCOLOR, k == 0 ? C'90,120,160' : C'230,170,35');
         ObjectSetInteger(0, o, OBJPROP_BORDER_COLOR, clrWhite);
         ObjectSetInteger(0, o, OBJPROP_BACK, false);
         ObjectSetInteger(0, o, OBJPROP_SELECTABLE, true);
         ObjectSetInteger(0, o, OBJPROP_SELECTED, false);
         ObjectSetInteger(0, o, OBJPROP_ZORDER, 120);
        }
      ObjectSetInteger(0, mv, OBJPROP_XDISTANCE, g_px[p] + 3);
      ObjectSetInteger(0, mv, OBJPROP_YDISTANCE, g_py[p] + 2);
      ObjectSetInteger(0, sz, OBJPROP_XDISTANCE, g_px[p] + g_pw[p] - 13);
      ObjectSetInteger(0, sz, OBJPROP_YDISTANCE, g_py[p] + g_ph[p] - 13);
      ObjectSetInteger(0, mv, OBJPROP_TIMEFRAMES, g_ShowPanels ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
      ObjectSetInteger(0, sz, OBJPROP_TIMEFRAMES, g_ShowPanels ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
     }
  }

void AtualizarAlcaArrastada(const string obj)
  {
   int p = -1; bool mover = false;
   if(StringFind(obj, P + "MOVE") == 0) { p = (int)StringToInteger(StringSubstr(obj, StringLen(P + "MOVE"))); mover = true; }
   else if(StringFind(obj, P + "SIZE") == 0) p = (int)StringToInteger(StringSubstr(obj, StringLen(P + "SIZE")));
   if(p < 0 || p >= NPAN || !Geometria()) return;
   double ml = ClampVal(InpMargemEsqPct, 0.0, 20.0) / 100.0 * g_W, mt = ClampVal(InpMargemTopoPct, 0.0, 20.0) / 100.0 * g_H;
   double aw = MathMax(300.0, g_W - ml - ClampVal(InpMargemDirPct, 0.0, 20.0) / 100.0 * g_W);
   double ah = MathMax(220.0, g_H - mt - ClampVal(InpMargemBasePct, 0.0, 20.0) / 100.0 * g_H);
   int x = (int)ObjectGetInteger(0, obj, OBJPROP_XDISTANCE), y = (int)ObjectGetInteger(0, obj, OBJPROP_YDISTANCE);
   if(mover)
     {
      g_layX[p] = ClampVal((x - ml) / aw * 100.0, 0.0, 94.0);
      g_layY[p] = ClampVal((y - mt) / ah * 100.0, 0.0, 94.0);
     }
   else
     {
      g_layW[p] = ClampVal((x + 12 - g_px[p]) / aw * 100.0, 5.0, 100.0 - g_layX[p]);
      g_layH[p] = ClampVal((y + 12 - g_py[p]) / ah * 100.0, 5.0, 100.0 - g_layY[p]);
     }
   Refresh();
  }

//--- helpers de desenho ---------------------------------------------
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

void FundoPainel(CCanvas &cv, const int w, const int h, const color fundo)
  {
   cv.Erase(ColorToARGB(fundo, 255));
   if(g_Contorno) cv.Rectangle(0, 0, w - 1, h - 1, ColorToARGB(InpCorBorda, 255));
  }

color PalUp(const int pal, const int k) { return g_palUp[pal % 3][k % 4]; }
color PalDn(const int pal, const int k) { return g_palDn[pal % 3][k % 4]; }

//--- candle generico da Boneca Russa --------------------------------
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
   if(tot <= 0 || tot > 300000) return;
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

//+------------------------------------------------------------------+
//| QUADRANTES A e B: BONECA RUSSA                                    |
//+------------------------------------------------------------------+
void DrawFractal(CCanvas &cv, const int w, const int h, const int topArea, FractalCfg &f, const string tag)
  {
   FundoPainel(cv, w, h, InpCorFundoEsq);
   int fs = MathMax(7, (int)MathRound(f.fonte * ClampVal((tag == "A") ? InpZoomA : ((tag == "B") ? InpZoomB : InpZoomCen), 0.60, 2.00)));
   MqlRates m[]; ArraySetAsSeries(m, true);
   int nm = CopyRates(_Symbol, f.tf, f.offset, f.qtd, m);
   if(nm <= 0) { Txt(cv, 10, topArea + 10, "Carregando " + TFName(f.tf) + "...", clrSilver, fs); return; }

   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = 0; i < nm; i++) { if(m[i].high > pMax) pMax = m[i].high; if(m[i].low < pMin) pMin = m[i].low; }
   double mg = (pMax - pMin) * 0.06; if(mg <= 0) mg = _Point * 10;
   pMax += mg; pMin -= mg;
   if(MathAbs(f.zoomY - 1.0) > 0.001)
     {
      double ctr = m[0].close, half = (pMax - pMin) / 2.0 / f.zoomY;
      pMax = ctr + half; pMin = ctr - half;
     }
   if(MathAbs(f.panY) > 0.001) { double sh = f.panY * (pMax - pMin); pMax += sh; pMin += sh; }

   int topY = topArea + 4;
   int botY = h - 2 * (fs + 6) - 6;
   if(botY - topY < 40) return;
   int mx = 8, areaW = w - mx - 56;
   int gap = (nm > 1) ? f.gap : 0;
   int cw = (areaW - gap * (nm - 1)) / nm;
   if(cw < 6) { Txt(cv, 10, topArea + 10, "Largura insuficiente: reduza a quantidade", clrOrange, fs); return; }

   //--- grade de preco + escala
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
         if(n <= 0) continue;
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

   //--- linha do preco atual
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(bid > pMin && bid < pMax && f.offset == 0)
     {
      int yb = PrecoY(bid, pMax, pMin, topY, botY);
      for(int x = mx; x < w - 56; x += 8) cv.LineHorizontal(x, x + 3, yb, ColorToARGB(clrWhite, 140));
      cv.FillRectangle(w - 56, yb - fs / 2 - 3, w - 2, yb + fs / 2 + 3, ColorToARGB(C'0,120,200', 255));
      Txt(cv, w - 54, yb - fs / 2 - 1, DoubleToString(bid, _Digits), clrWhite, MathMax(7, fs - 2), true);
     }

   //--- legenda: TFs plotados + relogio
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

//+------------------------------------------------------------------+
//| QUADRANTE C: COMANDO + VOTACAO + STATUS + EVENTOS                 |
//+------------------------------------------------------------------+
void DrawPanelC(CCanvas &cv, const int w, const int h, const int top)
  {
   FundoPainel(cv, w, h, InpCorFundoDirSup);
   int fs = g_PanFont[2], rowH = fs + 5;
   int y0 = top + 2;
   if(g_ShowGuide)
     {
      BoxP(cv, 8, y0, w - 8, h - 8);
      Txt(cv, 18, y0 + 8, "GUIA RAPIDO", clrGold, fs + 2, true);
      Txt(cv, 18, y0 + 8 + rowH * 1, "A: PAG troca a pagina (Boneca, Gestao, Ranking, Estrategias, Setups). AUTO 10s rotaciona.", clrWhite, fs);
      Txt(cv, 18, y0 + 8 + rowH * 2, "CENTRO: Boneca Russa no TF de direcao. CENTRO ON/OFF mostra o grafico nativo.", clrWhite, fs);
      Txt(cv, 18, y0 + 8 + rowH * 3, "Entrada: o setup dispara no TF de entrada (M5). Opere no TF que o banner mostrar.", clrWhite, fs);
      Txt(cv, 18, y0 + 8 + rowH * 4, "Robos: SETUPS, AUTO, FELIPE e HFT podem ser habilitados/desabilitados na faixa.", clrWhite, fs);
      Txt(cv, 18, y0 + 8 + rowH * 5, "Arraste as alcas (quadradinhos nos cantos) para mover e redimensionar paineis.", clrWhite, fs);
      Txt(cv, 18, y0 + 8 + rowH * 6, "ROBOS ATIVOS: " + RobosAtivos(), clrDeepSkyBlue, fs, true);
      Txt(cv, 18, y0 + 8 + rowH * 7, "LICENCA: " + (LicencaOk() ? "LIBERADA" : "BLOQUEADA") + " | AGENDA: " + (AgendaPermitida() ? "LIBERADA" : "BLOQUEADA"), LicencaOk() ? clrLime : clrRed, fs, true);
      Txt(cv, 18, y0 + 8 + rowH * 8, "GUIA fecha esta tela.", clrSilver, fs - 1);
      return;
     }
   //--- caixa de votacao
   int pxL = 8, bw1 = (w - 24) / 2;
   int bh1 = (g_vN + 3) * rowH + 10;
   BoxP(cv, pxL, y0, pxL + bw1, y0 + bh1);
   Txt(cv, pxL + 8, y0 + 4, StringFormat("VOTACAO C %d x V %d (min %d)", g_vBuy, g_vSell, InpMinVotosCompra), clrDeepSkyBlue, fs, true);
   int cy = y0 + 4 + rowH;
   for(int i = 0; i < g_vN; i++)
     {
      Txt(cv, pxL + 8, cy, g_vNome[i], clrWhiteSmoke, fs - 1, false, 240);
      string st = (g_vVal[i] > 0) ? "COMPRA" : ((g_vVal[i] < 0) ? "VENDA" : "--");
      color  sc = (g_vVal[i] > 0) ? clrLime : ((g_vVal[i] < 0) ? clrTomato : clrGray);
      Txt(cv, pxL + bw1 - 68, cy, st, sc, fs - 1, true);
      cy += rowH;
     }
   color decCol = (g_vDecisao == "COMPRA") ? clrLime : ((g_vDecisao == "VENDA") ? clrRed : clrGold);
   Txt(cv, pxL + 8, cy + 2, "DECISAO: " + g_vDecisao, decCol, fs, true);

   //--- caixa de status
   int pxR = pxL + bw1 + 8, bw2 = w - pxR - 8;
   int bh2 = rowH * 8 + 14;
   BoxP(cv, pxR, y0, pxR + bw2, y0 + bh2);
   Txt(cv, pxR + 8, y0 + 4, StringFormat("%s [%s] | %s", TempoRestante(_Period), TFName(_Period), g_cls), g_clsCor, fs, true);
   int barY = y0 + 6 + rowH, barW = bw2 - 16;
   int wC = (int)MathRound(barW * (g_fC / 100.0));
   cv.FillRectangle(pxR + 8, barY, pxR + 8 + wC, barY + 10, ColorToARGB(C'0,200,115', 255));
   cv.FillRectangle(pxR + 8 + wC, barY, pxR + 8 + barW, barY + 10, ColorToARGB(C'225,50,65', 255));
   int ty = barY + 14;
   double pl = LucroEA();
   Txt(cv, pxR + 8, ty, StringFormat("C:%.0f%% V:%.0f%% | Vol:%.1fx", g_fC, g_fV, g_vol), clrWhite, fs - 1, true); ty += rowH;
   Txt(cv, pxR + 8, ty, StringFormat("Pos:%d/%d | Lote:%.2f | Raj:%d | Alvo:$%.0f", ContarPosicoes(), InpMaxPos, g_Lote, g_RajadaAuto, g_AlvoUSD), clrWhite, fs - 1, true); ty += rowH;
   Txt(cv, pxR + 8, ty, StringFormat("Lucro:%+.2f | Pico:%.2f | Meta:%s", pl, g_PicoLucroUSD, g_MetaAtingida ? "ARMADA" : "--"), pl >= 0 ? clrLime : clrTomato, fs - 1, true); ty += rowH;
   Txt(cv, pxR + 8, ty, StringFormat("%s: %s", (g_AutoTrade ? "AUTO ON" : "AUTO OFF"), g_StatusAuto), g_AutoTrade ? clrLime : clrOrange, fs - 1, true); ty += rowH;
   long spr = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   Txt(cv, pxR + 8, ty, StringFormat("SPREAD:%d | ATR:%.0f | VIES:%+d | UT:%s", spr, g_atrNow / _Point, g_bias, (g_utPos > 0 ? "ALTA" : "BAIXA")), clrGold, fs - 1, true);

   //--- setups numerados
   int yS = y0 + MathMax(bh1, bh2) + 8;
   int rowsS = 5, bhS = rowH * (rowsS + 1) + 10;
   int yEnd = yS;
   if(yS + bhS < h - 4)
     {
      BoxP(cv, 8, yS, w - 9, yS + bhS);
      Txt(cv, 16, yS + 4, g_stAtivo ? "SETUPS (numerados no grafico)  A=armados D=disparos" : "SETUPS DESLIGADOS", clrDeepSkyBlue, fs, true);
      int colW = (w - 24) / 2;
      for(int s = 1; s <= 10; s++)
        {
         int armed = 0;
         for(int q = 0; q < ArraySize(g_sig); q++) if(g_sig[q].id == s && g_sig[q].state == 0) armed++;
         int colS = (s - 1) / rowsS, rowS = (s - 1) % rowsS;
         int sx = 16 + colS * colW, sy = yS + 4 + rowH * (rowS + 1);
         color sc = !g_stOn[s] ? clrGray : (armed > 0 ? clrGold : clrWhiteSmoke);
         Txt(cv, sx, sy, StringFormat("#%d %s", s, g_stNome[s]), sc, fs - 1, armed > 0);
         Txt(cv, sx + colW - 62, sy, StringFormat("A%d D%d", armed, g_stCount[s]), sc, fs - 1, false);
        }
      yEnd = yS + bhS;
     }

   //--- eventos
   int yLog = yEnd + 8;
   int linhas = (h - yLog - 8 - rowH - 6) / rowH;
   if(linhas >= 2)
     {
      linhas = MathMin(linhas, NLOG);
      BoxP(cv, 8, yLog, w - 9, yLog + rowH * (linhas + 1) + 8);
      Txt(cv, 16, yLog + 4, "ULTIMOS EVENTOS", clrDeepSkyBlue, fs, true);
      for(int i = 0; i < linhas; i++)
         Txt(cv, 16, yLog + 4 + rowH * (i + 1), g_log[i], clrWhiteSmoke, fs - 1, false, 230);
     }
  }

//+------------------------------------------------------------------+
//| QUADRANTE D: CANDLES DE 10 SEGUNDOS (HFT)                         |
//+------------------------------------------------------------------+
void DrawPanelD(CCanvas &cv, const int w, const int h, const int top)
  {
   FundoPainel(cv, w, h, InpCorFundoDirInf);
   int fs = g_PanFont[3];
   if(g10n < 6) { Txt(cv, 12, top + 10, "Aguardando ticks para montar os candles de 10s...", clrOrange, fs, true); return; }

   int n = g10n, showN = MathMin(n, g_Qtd10s), st = n - showN;
   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = st; i < n; i++) { if(g10h[i] > pMax) pMax = g10h[i]; if(g10l[i] < pMin) pMin = g10l[i]; }
   double hiVis = pMax, loVis = pMin;
   double mg = (pMax - pMin) * 0.14; if(mg <= 0) mg = _Point * 10;
   pMax += mg; pMin -= mg;
   if(MathAbs(g_10Zoom - 1.0) > 0.01) { double mid = g10c[n - 1], half = (pMax - pMin) / 2.0 / g_10Zoom; pMax = mid + half; pMin = mid - half; }
   if(MathAbs(g_10Pan) > 0.001) { double sh = g_10Pan * (pMax - pMin); pMax += sh; pMin += sh; }

   int topY = top + fs + 12, botY = h - fs - 14;
   int padL = 10, padR = w - 60;
   if(botY - topY < 40) return;
   double stepX = (double)MathMax(40, padR - padL) / (double)showN;
   int cw = MathMax(3, (int)MathFloor(stepX * 0.72));

   if(g_Grade)
      for(int g = 0; g <= 4; g++)
        {
         double pr = pMin + (pMax - pMin) * (double)g / 4.0;
         int y = PrecoY(pr, pMax, pMin, topY, botY);
         for(int x = padL; x < padR; x += 10) cv.LineHorizontal(x, MathMin(x + 4, padR), y, ColorToARGB(C'30,38,50', 255));
         Txt(cv, padR + 4, y - 6, DoubleToString(pr, _Digits), C'120,135,155', 8);
        }

   if(g_10SR)
     {
      int yRs = PrecoY(hiVis, pMax, pMin, topY, botY), ySp = PrecoY(loVis, pMax, pMin, topY, botY);
      cv.LineHorizontal(padL, padR, yRs, ColorToARGB(clrIndianRed, 150));
      cv.LineHorizontal(padL, padR, ySp, ColorToARGB(clrMediumSeaGreen, 150));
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
         Txt(cv, cx - 5, g10buy[i] ? yL + 2 : yH - 14, g10buy[i] ? "^" : "v", g10buy[i] ? clrLime : clrRed, fs, true);

      if(g_10Forca && (n - 1 - i) < 6)
        {
         double rngB = MathMax(_Point, g10h[i] - g10l[i]);
         double fcB = ClampVal(50.0 + ((g10c[i] - g10o[i]) / rngB) * 45.0, 5.0, 95.0);
         bool domC = (fcB >= 50.0);
         Txt(cv, cx - 10, domC ? yT - 15 : yB + 3, domC ? StringFormat("C%.0f%%", fcB) : StringFormat("V%.0f%%", 100.0 - fcB), domC ? clrLime : clrTomato, MathMax(8, fs - 2), true);
        }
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
   Txt(cv, 10, top + 3, StringFormat("I | MICRO 10s [%s] | C:%.0f%% V:%.0f%% | VOL:%d | ATR:%.1f | FECHA 00:%02d",
       (g_10sHA ? "HA" : "NORMAL"), fcNow, 100.0 - fcNow, (int)g10vol[last], g10atr[last] / _Point, rest10), fcNow >= 50.0 ? clrLime : clrTomato, fs, true);

   int lx = 10, ly = h - fs - 10;
   if(InpMA1_Ativa && g_MaOn[0]) { string t1 = StringFormat("MA1(%d)  ", InpMA1_Periodo); Txt(cv, lx, ly, t1, InpMA1_Cor, fs, true); lx += cv.TextWidth(t1); }
   if(InpMA2_Ativa && g_MaOn[1]) { string t2 = StringFormat("MA2(%d)  ", InpMA2_Periodo); Txt(cv, lx, ly, t2, InpMA2_Cor, fs, true); lx += cv.TextWidth(t2); }
   if(InpMA3_Ativa && g_MaOn[2]) { string t3 = StringFormat("MA3(%d)  ", InpMA3_Periodo); Txt(cv, lx, ly, t3, InpMA3_Cor, fs, true); lx += cv.TextWidth(t3); }
   Txt(cv, lx + 10, ly, "^ rajada = amarelo", C'250,204,21', fs - 1, false, 220);

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(bid > pMin && bid < pMax)
     {
      int yb = PrecoY(bid, pMax, pMin, topY, botY);
      cv.LineHorizontal(padL, padR, yb, ColorToARGB(clrWhite, 130));
      cv.FillRectangle(padR, yb - 8, w - 2, yb + 8, ColorToARGB(C'0,120,200', 255));
      Txt(cv, padR + 3, yb - 6, DoubleToString(bid, _Digits), clrWhite, 8, true);
     }
  }

//+------------------------------------------------------------------+
//| FAIXA CENTRAL INFERIOR: E (forca) G (operacao) F (relogios) H     |
//+------------------------------------------------------------------+
void DrawStrip(CCanvas &cv, const int w, const int h, const int top)
  {
   FundoPainel(cv, w, h, C'9,11,15');
   int fs = g_PanFont[4], rowH = fs + 5;
   int y0 = top + 3, hh = (h - y0 - 6) / 2, ww = (w - 9) / 2;
   if(hh < rowH * 3 || ww < 120) return;

   int xE = 3, yE = y0, xG = 6 + ww, yG = y0, xF = 3, yF = y0 + hh + 3, xH = 6 + ww, yH = y0 + hh + 3;
   int bwid = ww - 3, bhei = hh - 3;

   //--- E: forca multi-timeframe
   BoxP(cv, xE, yE, xE + bwid, yE + bhei);
   Txt(cv, xE + 8, yE + 4, "D | FORCA COMPRA x VENDA", clrDeepSkyBlue, fs, true);
   ENUM_TIMEFRAMES tfs[4] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_H1};
   for(int k = 0; k < 4; k++)
     {
      int ry = yE + 6 + rowH * (k + 1) + 4;
      if(ry + rowH > yE + bhei) break;
      double fc = 50, fv = 50, vr = 1; string cl; color cc;
      ForcaDe(tfs[k], 0, fc, fv, vr, cl, cc);
      Txt(cv, xE + 8, ry, TFName(tfs[k]), clrWhite, fs, true);
      int bx = xE + 52, bwb = bwid - 52 - 96;
      if(bwb < 40) bwb = 40;
      int wC = (int)MathRound(bwb * fc / 100.0);
      cv.FillRectangle(bx, ry + 2, bx + wC, ry + rowH - 4, ColorToARGB(C'0,200,115', 255));
      cv.FillRectangle(bx + wC, ry + 2, bx + bwb, ry + rowH - 4, ColorToARGB(C'225,50,65', 255));
      Txt(cv, bx + bwb + 6, ry, StringFormat("C%.0f V%.0f", fc, fv), fc >= fv ? clrLime : clrTomato, fs - 1, true);
     }

   //--- G: operacao
   BoxP(cv, xG, yG, xG + bwid, yG + bhei);
   Txt(cv, xG + 8, yG + 4, "F | OPERACAO", clrDeepSkyBlue, fs, true);
   double pl = LucroEA();
   int gy = yG + 6 + rowH;
   Txt(cv, xG + 8, gy, StringFormat("LUCRO %+.2f", pl), pl >= 0 ? clrLime : clrTomato, fs + 3, true); gy += rowH + 6;
   Txt(cv, xG + 8, gy, StringFormat("Pos %d/%d | Pico %.2f | Meta $%.1f", ContarPosicoes(), InpMaxPos, g_PicoLucroUSD, InpMetaDisparoUSD), clrWhite, fs - 1, true); gy += rowH;
   Txt(cv, xG + 8, gy, StringFormat("Trava $%.1f | Perda max $%.0f | Saldo %.2f", InpTravaLucroUSD, InpPerdaMaxUSD, AccountInfoDouble(ACCOUNT_BALANCE)), clrSilver, fs - 1); gy += rowH;
   color dc = (g_vDecisao == "COMPRA") ? clrLime : ((g_vDecisao == "VENDA") ? clrRed : clrGold);
   Txt(cv, xG + 8, gy, "DECISAO: " + g_vDecisao + StringFormat("  (C%d x V%d)", g_vBuy, g_vSell), dc, fs, true); gy += rowH;
   if(gy + rowH < yG + bhei) Txt(cv, xG + 8, gy, (g_AutoTrade ? "AUTO ON: " : "AUTO OFF: ") + g_StatusAuto, g_AutoTrade ? clrLime : clrOrange, fs - 1, true);

   //--- F: relogios de fechamento
   BoxP(cv, xF, yF, xF + bwid, yF + bhei);
   Txt(cv, xF + 8, yF + 4, "E | RELOGIOS DE FECHAMENTO", clrDeepSkyBlue, fs, true);
   ENUM_TIMEFRAMES tt[5] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_H1, PERIOD_H4};
   int cols = (bwid > 330) ? 2 : 1;
   for(int k = 0; k < 6; k++)
     {
      int cx0 = xF + 8 + (k % cols) * (bwid / cols);
      int ry = yF + 6 + rowH * (1 + k / cols) + 4;
      if(ry + rowH > yF + bhei) break;
      string nome, tempo; double frac;
      if(k < 5)
        {
         nome = TFName(tt[k]); tempo = TempoRestante(tt[k]);
         frac = 1.0 - (double)RestanteSeg(tt[k]) / (double)MathMax(1, PeriodSeconds(tt[k]));
        }
      else
        {
         int sec = MathMax(2, InpSegundos10s), r10 = sec - (int)(AgoraChart() % sec);
         nome = "S10"; tempo = StringFormat("00:%02d", r10); frac = 1.0 - (double)r10 / sec;
        }
      Txt(cv, cx0, ry, nome, clrWhite, fs, true);
      Txt(cv, cx0 + 44, ry, tempo, clrLime, fs, true);
      int bx = cx0 + 44 + 70, bw = MathMax(20, (bwid / cols) - 44 - 70 - 20);
      cv.FillRectangle(bx, ry + 4, bx + bw, ry + rowH - 5, ColorToARGB(C'40,48,62', 255));
      cv.FillRectangle(bx, ry + 4, bx + (int)MathRound(bw * ClampVal(frac, 0.0, 1.0)), ry + rowH - 5, ColorToARGB(C'0,150,220', 255));
     }

   //--- H: assinatura e licenca
   BoxP(cv, xH, yH, xH + bwid, yH + bhei);
   Txt(cv, xH + 8, yH + 4, "G | ASSINATURA", clrDeepSkyBlue, fs, true);
   if(g_ShowAssin)
     {
      int hy = yH + 6 + rowH;
      Txt(cv, xH + 8, hy, "BONECA RUSSA MATRIOSHKA PRO V17", clrGold, fs + 1, true); hy += rowH + 2;
      Txt(cv, xH + 8, hy, "Autor Intelectual: " + InpAutor, clrWhite, fs - 1); hy += rowH;
      Txt(cv, xH + 8, hy, "Contato por Email: " + InpEmail, clrWhite, fs - 1); hy += rowH;
      bool ok = LicencaOk();
      string ltxt = ok ? StringFormat("Licenca ate %s  (%d dias)", DataBR(InpLicencaExpira), DiasLicenca()) : "LICENCA EXPIRADA em " + DataBR(InpLicencaExpira);
      Txt(cv, xH + 8, hy, ltxt, ok ? clrYellow : clrRed, fs, true); hy += rowH;
      if(hy + rowH < yH + bhei) Txt(cv, xH + 8, hy, _Symbol + " | " + TFName(_Period) + " | HFT ATIVO", clrSilver, fs - 1);
     }
  }

//+------------------------------------------------------------------+
//| ESCALA DO GRAFICO CENTRAL & ROTULO DE PRECO                       |
//+------------------------------------------------------------------+
void DrawPageGestao(CCanvas &cv, const int w, const int h, const int top, const int fs)
  {
   int rowH = fs + 6, y = top + 6, x = 12;
   double eq = AccountInfoDouble(ACCOUNT_EQUITY), bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double mg = AccountInfoDouble(ACCOUNT_MARGIN), mf = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   long spr = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   int tot = g_Wins + g_Losses;
   double wr = (tot > 0) ? 100.0 * g_Wins / tot : 0.0;
   Txt(cv, x, y, "GESTAO DE CONTA E RISCO", clrDeepSkyBlue, fs + 1, true); y += rowH + 4;
   Txt(cv, x, y, StringFormat("EQUITY %.2f   CAPITAL %.2f   LUCRO ABERTO %+.2f", eq, bal, LucroEA()), clrWhite, fs, true); y += rowH;
   string nivel = (mg > 0.0) ? StringFormat("%.0f%%", 100.0 * eq / mg) : "--";
   Txt(cv, x, y, StringFormat("MARGEM %.2f   MARGEM LIVRE %.2f   NIVEL %s", mg, mf, nivel), clrWhite, fs, true); y += rowH;
   bool sprRuim = (InpMaxSpread > 0 && spr > InpMaxSpread);
   Txt(cv, x, y, StringFormat("SPREAD %d pts   DD ATUAL %.2f   PICO %.2f", (int)spr, g_DD, g_MaxEquity), sprRuim ? clrTomato : clrWhite, fs, true); y += rowH;
   Txt(cv, x, y, StringFormat("WINS %d   LOSS %d   WIN%% %.0f   BE ATIVOS %d", g_Wins, g_Losses, wr, ContarBE()), clrLime, fs, true); y += rowH;
   Txt(cv, x, y, StringFormat("POSICOES %d/%d   LOTE %.2f   PERDA MAX $%.0f   META $%.1f", ContarPosicoes(), InpMaxPos, g_Lote, InpPerdaMaxUSD, InpMetaDisparoUSD), clrSilver, fs, true); y += rowH;
   Txt(cv, x, y, "COOLDOWN: novo candle em " + TempoRestante(_Period) + (InpEvitarRajadaAuto ? "  (1 ordem por candle)" : ""), clrGold, fs, true); y += rowH;
   bool ag = AgendaPermitida();
   Txt(cv, x, y, "AGENDA: " + (ag ? "LIBERADA" : "BLOQUEADA") + "   " + InpHorarioInicio + " ate " + InpHorarioFim, ag ? clrLime : clrOrange, fs, true); y += rowH;
   Txt(cv, x, y, "DIAS PERMITIDOS: " + DiasTxt(), clrSilver, fs, false); y += rowH;
   bool lic = LicencaOk();
   Txt(cv, x, y, "LICENCA: " + (lic ? "LIBERADA" : "BLOQUEADA") + " ate " + DataBR(InpLicencaExpira) + " (" + IntegerToString(DiasLicenca()) + " dias)", lic ? clrYellow : clrRed, fs, true);
  }

void DrawPageRanking(CCanvas &cv, const int w, const int h, const int top, const int fs)
  {
   int rowH = fs + 6, y = top + 6, x = 12;
   int best = -1;
   for(int k = 0; k < RB_N; k++) if(g_rbTr[k] > 0 && (best < 0 || g_rbNet[k] > g_rbNet[best])) best = k;
   Txt(cv, x, y, "RANKING DOS ROBOS (lucro realizado)", clrDeepSkyBlue, fs + 1, true); y += rowH + 4;
   Txt(cv, x, y, "ROBO        ESTADO  TR   W   L  WIN%      NET$", clrSilver, fs, true); y += rowH;
   for(int k = 0; k < RB_N; k++)
     {
      int t = g_rbTr[k];
      double wr = (t > 0) ? 100.0 * g_rbW[k] / t : 0.0;
      color c = (best == k) ? clrGold : (g_rbNet[k] >= 0.0 ? clrLime : clrTomato);
      Txt(cv, x, y, StringFormat("%-10s  %-6s %3d %3d %3d %5.0f%% %+9.2f", g_rbNome[k], g_RbOn[k] ? "ON" : "OFF", t, g_rbW[k], g_rbL[k], wr, g_rbNet[k]), c, fs, best == k);
      y += rowH;
     }
   y += 4;
   Txt(cv, x, y, (best >= 0) ? ("MELHOR AGORA: " + g_rbNome[best]) : "Sem trades realizados ainda", clrGold, fs, true); y += rowH;
   Txt(cv, x, y, "Use os botoes SETUPS / AUTO / FELIPE na faixa inferior para habilitar ou desabilitar.", clrSilver, fs - 1, false);
  }

void DrawPageEstrategias(CCanvas &cv, const int w, const int h, const int top, const int fs)
  {
   int rowH = fs + 5, y = top + 4;
   Txt(cv, 12, y, "DIRECAO: " + TFName(InpTFDirecao) + "   ENTRADA: " + TFName(InpSetupTF) + "   GRAFICO: " + TFName(_Period), clrGold, fs, true); y += rowH + 2;
   Txt(cv, 12, y, "VOTOS C " + IntegerToString(g_vBuy) + " x V " + IntegerToString(g_vSell) + "   DECISAO: " + g_vDecisao, clrDeepSkyBlue, fs, true); y += rowH;
   Txt(cv, 12, y, "ROBOS: " + RobosAtivos(), clrWhite, fs, true); y += rowH;
   for(int i = 0; i < g_vN && y < h - rowH; i++)
     {
      string st = (g_vVal[i] > 0) ? "COMPRA" : ((g_vVal[i] < 0) ? "VENDA" : "--");
      color sc = (g_vVal[i] > 0) ? clrLime : ((g_vVal[i] < 0) ? clrTomato : clrGray);
      Txt(cv, 12, y, g_vNome[i] + "  " + st, sc, fs - 1, true);
      y += rowH;
     }
   if(y < h - rowH) Txt(cv, 12, y + 2, "ULTIMO EVENTO: " + g_log[0], clrSilver, fs - 1);
  }

void DrawPageSetups(CCanvas &cv, const int w, const int h, const int top, const int fs)
  {
   int rowH = fs + 5, y = top + 4;
   for(int s = 1; s <= 10; s++)
     {
      int armed = 0;
      for(int q = 0; q < ArraySize(g_sig); q++) if(g_sig[q].id == s && g_sig[q].state == 0) armed++;
      color sc = !g_stOn[s] ? clrGray : (armed > 0 ? clrGold : clrWhiteSmoke);
      Txt(cv, 12, y, StringFormat("#%d %-18s armados %d  disparos %d  %s", s, g_stNome[s], armed, g_stCount[s], g_stOn[s] ? "ON" : "OFF"), sc, fs, armed > 0);
      y += rowH;
      if(y > h - rowH) break;
     }
  }

void DrawPageA(CCanvas &cv, const int w, const int h, const int top)
  {
   FundoPainel(cv, w, h, InpCorFundoEsq);
   int fs = g_PanFont[0];
   string nomes[5] = {"BONECA A", "GESTAO E RISCO", "RANKING DOS ROBOS", "ESTRATEGIAS", "SETUPS"};
   Txt(cv, 10, top + 2, "PAG " + IntegerToString(g_PagA + 1) + "/5: " + nomes[g_PagA] + (g_PagAuto ? "  [AUTO 10s]" : ""), clrGold, fs, true);
   int t2 = top + fs + 12;
   if(g_PagA == 1) DrawPageGestao(cv, w, h, t2, fs);
   else if(g_PagA == 2) DrawPageRanking(cv, w, h, t2, fs);
   else if(g_PagA == 3) DrawPageEstrategias(cv, w, h, t2, fs);
   else DrawPageSetups(cv, w, h, t2, fs);
  }

void AjustarEscalaCentro()
  {
   if(!g_EscalaCentro || g_H <= 0) { ChartSetInteger(0, CHART_SCALEFIX, false); return; }
   int first = (int)ChartGetInteger(0, CHART_FIRST_VISIBLE_BAR);
   int vis = (int)ChartGetInteger(0, CHART_VISIBLE_BARS);
   if(vis < 5) return;
   int r0 = MathMax(0, first - vis + 1);
   double hi[], lo[];
   if(CopyHigh(_Symbol, _Period, r0, vis, hi) <= 0 || CopyLow(_Symbol, _Period, r0, vis, lo) <= 0) return;
   double mx = hi[ArrayMaximum(hi)], mn = lo[ArrayMinimum(lo)];
   double mg = (mx - mn) * 0.12; if(mg <= 0) mg = _Point * 20;
   mx += mg; mn -= mg;
   double rng = (mx - mn) / MathMax(0.2, g_CenZoom);
   double mid = (mx + mn) / 2.0 + g_CenOff * (mx - mn);
   ChartSetInteger(0, CHART_SCALEFIX, true);
   ChartSetDouble(0, CHART_FIXED_MAX, mid + rng / 2.0);
   ChartSetDouble(0, CHART_FIXED_MIN, mid - rng / 2.0);
  }

void AtualizarRotuloPreco()
  {
   string o = P + "PX";
   if(ObjectFind(0, o) < 0)
     {
      ObjectCreate(0, o, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, o, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
      ObjectSetString(0, o, OBJPROP_FONT, "Segoe UI");
      ObjectSetInteger(0, o, OBJPROP_FONTSIZE, 12);
      ObjectSetInteger(0, o, OBJPROP_COLOR, clrWhite);
      ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, o, OBJPROP_ZORDER, 50);
     }
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, g_px[2] - 8);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, 6);
   ObjectSetString(0, o, OBJPROP_TEXT, _Symbol + "  " + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_BID), _Digits));
  }

//+------------------------------------------------------------------+
//| DESENHO: A carrossel, B, CENTRO Boneca, C, D, faixa EFGH          |
//+------------------------------------------------------------------+
void DesenharTudo()
  {
   if(!Geometria()) return;
   for(int p = 0; p < NPAN; p++)
     {
      if(!EnsureCanvas(p)) return;
      ObjectSetInteger(0, P + "CV" + IntegerToString(p), OBJPROP_TIMEFRAMES, g_ShowPanels ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
     }
   CriarAlcas();
   if(!g_ShowPanels) { ChartSetInteger(0, CHART_SCALEFIX, false); AtualizarRotuloPreco(); AtualizarBanner(); return; }

   if(g_PagA == 0) DrawFractal(g_cv[0], g_pw[0], g_ph[0], g_btnBot[0], g_F[0], "A");
   else            DrawPageA(g_cv[0], g_pw[0], g_ph[0], g_btnBot[0]);
   DrawFractal(g_cv[1], g_pw[1], g_ph[1], g_btnBot[1], g_F[1], "B");
   if(g_ShowCen) DrawFractal(g_cv[5], g_pw[5], g_ph[5], g_btnBot[5], g_F[2], "C");
   else          g_cv[5].Erase(0);
   DrawPanelC(g_cv[2], g_pw[2], g_ph[2], g_btnBot[2]);
   DrawPanelD(g_cv[3], g_pw[3], g_ph[3], g_btnBot[3]);
   DrawStrip(g_cv[4], g_pw[4], g_ph[4], g_btnBot[4]);
   for(int p = 0; p < NPAN; p++) g_cv[p].Update();
   AtualizarRotuloPreco();
   AtualizarBanner();
   AjustarEscalaCentro();
  }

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
      if(!g_ShowPanels && g_bn[i] != "S_PNL") vis = false;   // modo NAVEGAR: so o botao PAINEIS fica
      if(!vis) { ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_NO_PERIODS); continue; }
      ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);
      int bw = MathMax(24, (int)MathRound(g_bw[i] * g_UIScale));
      int need = (int)MathRound(StringLen(ObjectGetString(0, o, OBJPROP_TEXT)) * fs * 0.85) + 8;
      if(bw < need) bw = need;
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
   AddBtn(pan, 0, pre + "_PU", 26, "^");   AddBtn(pan, 0, pre + "_PD", 26, "v");
   AddBtn(pan, 0, pre + "_PAL", 70, "PALETA 1");
   AddBtn(pan, 0, pre + "_OM", 26, "O-");  AddBtn(pan, 0, pre + "_OP", 26, "O+");
   AddBtn(pan, 0, pre + "_GM", 26, "G-");  AddBtn(pan, 0, pre + "_GP", 26, "G+");
   AddBtn(pan, 0, pre + "_FM", 26, "F-");  AddBtn(pan, 0, pre + "_FP", 26, "F+");
  }

void CriarPainel()
  {
   g_nb = 0;
   AddFractalBtns(0, "A");
   AddFractalBtns(1, "B");
   AddBtn(0, 0, "A_PG", 84, "PAG 1/5");
   AddBtn(0, 0, "A_PGA", 84, "AUTO 10s: OFF");
   AddFractalBtns(5, "M");

   // Quadrante C: comando
   AddBtn(2, 0, "C_G1", 40, "MOD"); AddBtn(2, 0, "C_G2", 40, "PAR"); AddBtn(2, 0, "C_G3", 40, "ORD"); AddBtn(2, 0, "C_G4", 40, "SET");
   AddBtn(2, 0, "C_AUTO", 72, "AUTO: ON");
   AddBtn(2, 0, "C_ARM", 88, "GRID ARMADO");
   AddBtn(2, 0, "C_D5", 50, "DISP 5"); AddBtn(2, 0, "C_D10", 56, "DISP 10");
   AddBtn(2, 0, "C_S5", 50, "SELL 5"); AddBtn(2, 0, "C_S10", 56, "SELL 10");
   AddBtn(2, 0, "C_FECHAR", 82, "FECHAR TUDO");
   AddBtn(2, 0, "C_FM", 26, "F-"); AddBtn(2, 0, "C_FP", 26, "F+"); AddBtn(2, 0, "C_UP", 26, "^"); AddBtn(2, 0, "C_DN", 26, "v");
   // grupo 1: modulos
   AddBtn(2, 1, "C_UT", 56, "UT: ON"); AddBtn(2, 1, "C_HMA", 60, "HMA: ON"); AddBtn(2, 1, "C_ORB", 60, "ORB: ON");
   AddBtn(2, 1, "C_SR", 56, "S/R: ON"); AddBtn(2, 1, "C_MAS", 76, "STOP MA: ON"); AddBtn(2, 1, "C_REV", 70, "REVERS: ON");
   AddBtn(2, 1, "C_STP", 68, "ALVO INT"); AddBtn(2, 1, "C_STS", 68, "STOP INT");
   // grupo 2: parametros
   AddBtn(2, 2, "C_LM", 24, "L-"); AddBtn(2, 2, "C_LV", 66, "LOTE 0.01"); AddBtn(2, 2, "C_LP", 24, "L+");
   AddBtn(2, 2, "C_AM", 24, "$-"); AddBtn(2, 2, "C_AV", 60, "ALVO $5"); AddBtn(2, 2, "C_AP", 24, "$+");
   AddBtn(2, 2, "C_DM", 24, "D-"); AddBtn(2, 2, "C_DV", 64, "DIST 300"); AddBtn(2, 2, "C_DP", 24, "D+");
   AddBtn(2, 2, "C_NM", 24, "N-"); AddBtn(2, 2, "C_NV", 54, "GRID 5"); AddBtn(2, 2, "C_NP", 24, "N+");
   AddBtn(2, 2, "C_GM", 24, "G-"); AddBtn(2, 2, "C_GV", 70, "PASSO 200"); AddBtn(2, 2, "C_GP", 24, "G+");
   AddBtn(2, 2, "C_RM", 24, "R-"); AddBtn(2, 2, "C_RV", 66, "RAJADA 3"); AddBtn(2, 2, "C_RP", 24, "R+");
   // grupo 3: ordens
   AddBtn(2, 3, "C_BUY", 58, "BUY MKT"); AddBtn(2, 3, "C_SELL", 60, "SELL MKT");
   AddBtn(2, 3, "C_BLMT", 60, "BUY LMT"); AddBtn(2, 3, "C_SLMT", 60, "SELL LMT");
   AddBtn(2, 3, "C_BSTP", 60, "BUY STP"); AddBtn(2, 3, "C_SSTP", 60, "SELL STP");
   AddBtn(2, 3, "C_BSTL", 60, "BUY STL"); AddBtn(2, 3, "C_SSTL", 60, "SELL STL");
   AddBtn(2, 3, "C_GBUY", 64, "GRID BUY"); AddBtn(2, 3, "C_GSELL", 64, "GRID SELL"); AddBtn(2, 3, "C_GTIPO", 66, "GRID: LMT");
   AddBtn(2, 3, "C_RBUY", 60, "RAJ BUY"); AddBtn(2, 3, "C_RSELL", 60, "RAJ SELL");
   AddBtn(2, 3, "C_CANC", 88, "CANCELAR PEND");
   AddBtn(2, 3, "C_FBUY", 74, "FECHAR BUY"); AddBtn(2, 3, "C_FSELL", 76, "FECHAR SELL");
   AddBtn(2, 3, "C_FLUC", 82, "FECHAR LUCRO"); AddBtn(2, 3, "C_FPREJ", 80, "FECHAR PREJ.");
   AddBtn(2, 3, "C_BE", 36, "BE"); AddBtn(2, 3, "C_TRL", 66, "TRAIL: OFF"); AddBtn(2, 3, "C_REVP", 66, "REVERTER");
   // grupo 4: setups
   AddBtn(2, 4, "C_SMASTER", 84, "SETUPS: ON"); AddBtn(2, 4, "C_SENT", 84, "ENTRA: ON");
   AddBtn(2, 4, "C_SOM", 24, "O-"); AddBtn(2, 4, "C_SOV", 62, "ORDENS 2"); AddBtn(2, 4, "C_SOP", 24, "O+");
   for(int s = 1; s <= 10; s++) AddBtn(2, 4, "C_T" + IntegerToString(s), 60, "#" + IntegerToString(s));

   // Quadrante D: 10s
   AddBtn(3, 0, "D_HA", 72, "10s HA: ON"); AddBtn(3, 0, "D_ST", 72, "10s SETAS");
   AddBtn(3, 0, "D_NM", 30, "N-"); AddBtn(3, 0, "D_NV", 44, "55"); AddBtn(3, 0, "D_NP", 30, "N+");
   AddBtn(3, 0, "D_M1", 50, "MA1"); AddBtn(3, 0, "D_M2", 50, "MA2"); AddBtn(3, 0, "D_M3", 50, "MA3");
   AddBtn(3, 0, "D_RAJ", 72, "RAJADA: ON");
   AddBtn(3, 0, "D_SR", 60, "S/R: ON"); AddBtn(3, 0, "D_FRC", 80, "FORCA %: ON");
   AddBtn(3, 0, "D_YM", 26, "Y-"); AddBtn(3, 0, "D_YR", 52, "Y:1.0x"); AddBtn(3, 0, "D_YP", 26, "Y+");
   AddBtn(3, 0, "D_UP", 26, "^"); AddBtn(3, 0, "D_DN", 26, "v");
   AddBtn(3, 0, "D_FM", 26, "F-"); AddBtn(3, 0, "D_FP", 26, "F+");

   // Faixa E F G H
   AddBtn(4, 0, "S_ESC", 94, "ESCALA CENTRO"); AddBtn(4, 0, "S_GRD", 70, "GRADE: ON");
   AddBtn(4, 0, "S_CNT", 94, "CONTORNO: ON"); AddBtn(4, 0, "S_BG", 92, "FUNDO: AZUL");
   AddBtn(4, 0, "S_FM", 28, "F-"); AddBtn(4, 0, "S_FV", 60, "FONTE 10"); AddBtn(4, 0, "S_FP", 28, "F+");
   AddBtn(4, 0, "S_TM", 70, "BOTOES-"); AddBtn(4, 0, "S_TP", 70, "BOTOES+");
   AddBtn(4, 0, "S_UP", 26, "^"); AddBtn(4, 0, "S_DN", 26, "v");
   AddBtn(4, 0, "S_CYM", 40, "C Y-"); AddBtn(4, 0, "S_CYR", 64, "C Y:1.0x"); AddBtn(4, 0, "S_CYP", 40, "C Y+");
   AddBtn(4, 0, "S_CUP", 34, "C^"); AddBtn(4, 0, "S_CDN", 34, "Cv");
   AddBtn(4, 0, "S_HZM", 60, "CAND-"); AddBtn(4, 0, "S_HZP", 60, "CAND+");
   AddBtn(4, 0, "S_CEN", 84, "CENTRO: ON");
   AddBtn(4, 0, "S_RSET", 84, "SETUPS: ON");
   AddBtn(4, 0, "S_RAUT", 84, "AUTO: ON");
   AddBtn(4, 0, "S_RFEL", 84, "FELIPE: ON");
   AddBtn(4, 0, "S_FEL", 92, "FELIPE MODO");
   AddBtn(4, 0, "S_HFT", 72, "HFT: ON");
   AddBtn(4, 0, "S_GUI", 72, "GUIA");
   AddBtn(4, 0, "S_PNL", 92, "PAINEIS: ON");
   AddBtn(4, 0, "S_SIG", 88, "ASSIN.: ON");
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
   TextosFractal("B", g_F[1]);

   SetBtn("C_G1", "MOD", g_GrpOn[1] ? C'0,105,180' : off);
   SetBtn("C_G2", "PAR", g_GrpOn[2] ? C'0,105,180' : off);
   SetBtn("C_G3", "ORD", g_GrpOn[3] ? C'0,105,180' : off);
   SetBtn("C_G4", "SET", g_GrpOn[4] ? C'0,105,180' : off);
   SetBtn("C_AUTO", g_AutoTrade ? "AUTO: ON" : "AUTO: OFF", g_AutoTrade ? C'22,140,65' : C'170,40,40');
   SetBtn("C_ARM", g_GridArmado ? "GRID ARMADO" : "ARMAR GRID", g_GridArmado ? on : C'180,110,0');
   SetBtn("C_D5", "DISP 5", C'22,120,60'); SetBtn("C_D10", "DISP 10", C'22,120,60');
   SetBtn("C_S5", "SELL 5", C'170,40,40'); SetBtn("C_S10", "SELL 10", C'170,40,40');
   SetBtn("C_FECHAR", "FECHAR TUDO", C'150,40,40');

   SetBtn("C_UT", g_UseUT ? "UT: ON" : "UT: OFF", g_UseUT ? on : off);
   SetBtn("C_HMA", g_UseHMA ? "HMA: ON" : "HMA: OFF", g_UseHMA ? on : off);
   SetBtn("C_ORB", g_UseORB ? "ORB: ON" : "ORB: OFF", g_UseORB ? on : off);
   SetBtn("C_SR", g_UseSR ? "S/R: ON" : "S/R: OFF", g_UseSR ? on : off);
   SetBtn("C_MAS", g_UseMAStop ? "STOP MA: ON" : "STOP MA: OFF", g_UseMAStop ? on : off);
   SetBtn("C_REV", g_UseRev ? "REVERS: ON" : "REVERS: OFF", g_UseRev ? on : off);
   SetBtn("C_STP", g_SmartTP ? "ALVO INT" : "ALVO FIX", g_SmartTP ? on : off);
   SetBtn("C_STS", g_SmartSL ? "STOP INT" : "STOP FIX", g_SmartSL ? on : off);

   SetBtn("C_LV", "LOTE " + DoubleToString(g_Lote, 2), C'35,39,46');
   SetBtn("C_AV", "ALVO $" + DoubleToString(g_AlvoUSD, 0), C'35,39,46');
   SetBtn("C_DV", "DIST " + IntegerToString(g_DistPend), C'35,39,46');
   SetBtn("C_NV", "GRID " + IntegerToString(g_GridN), C'35,39,46');
   SetBtn("C_GV", "PASSO " + IntegerToString(g_GridDist), C'35,39,46');
   SetBtn("C_RV", "RAJADA " + IntegerToString(g_RajadaAuto), C'35,39,46');

   SetBtn("C_BUY", "BUY MKT", C'22,120,60'); SetBtn("C_SELL", "SELL MKT", C'170,40,40');
   SetBtn("C_BLMT", "BUY LMT", C'20,90,140'); SetBtn("C_SLMT", "SELL LMT", C'140,60,20');
   SetBtn("C_BSTP", "BUY STP", C'20,90,140'); SetBtn("C_SSTP", "SELL STP", C'140,60,20');
   SetBtn("C_BSTL", "BUY STL", C'20,90,140'); SetBtn("C_SSTL", "SELL STL", C'140,60,20');
   SetBtn("C_GBUY", "GRID BUY", C'22,120,60'); SetBtn("C_GSELL", "GRID SELL", C'170,40,40');
   SetBtn("C_GTIPO", g_GridStop ? "GRID: STP" : "GRID: LMT", C'60,60,100');
   SetBtn("C_RBUY", "RAJ BUY", C'22,120,60'); SetBtn("C_RSELL", "RAJ SELL", C'170,40,40');
   SetBtn("C_CANC", "CANCELAR PEND", C'120,90,20');
   SetBtn("C_FBUY", "FECHAR BUY", C'150,40,40'); SetBtn("C_FSELL", "FECHAR SELL", C'150,40,40');
   SetBtn("C_FLUC", "FECHAR LUCRO", C'22,120,60'); SetBtn("C_FPREJ", "FECHAR PREJ.", C'150,40,40');
   SetBtn("C_BE", "BE", C'0,105,180'); SetBtn("C_TRL", g_TrailOn ? "TRAIL: ON" : "TRAIL: OFF", g_TrailOn ? on : off);
   SetBtn("C_REVP", "REVERTER", C'130,60,160');
   SetBtn("C_SMASTER", g_stAtivo ? "SETUPS: ON" : "SETUPS: OFF", g_stAtivo ? on : off);
   SetBtn("C_SENT", g_stEntra ? "ENTRA: ON" : "ENTRA: OFF", g_stEntra ? on : C'170,40,40');
   SetBtn("C_SOV", "ORDENS " + IntegerToString(g_stOrdens), C'35,39,46');
   for(int s = 1; s <= 10; s++) SetBtn("C_T" + IntegerToString(s), "#" + IntegerToString(s) + " " + g_stCod[s] + (g_stOn[s] ? "" : " OFF"), g_stOn[s] ? on : off);

   SetBtn("D_HA", g_10sHA ? "10s HA: ON" : "10s HA: OFF", g_10sHA ? C'130,60,160' : off);
   SetBtn("D_ST", g_10sSetas ? "10s SETAS" : "10s S/SET", g_10sSetas ? on : off);
   SetBtn("D_NV", IntegerToString(g_Qtd10s), C'35,39,46');
   SetBtn("D_M1", "MA1 " + IntegerToString(InpMA1_Periodo), g_MaOn[0] ? C'0,110,130' : off);
   SetBtn("D_M2", "MA2 " + IntegerToString(InpMA2_Periodo), g_MaOn[1] ? C'150,120,0' : off);
   SetBtn("D_M3", "MA3 " + IntegerToString(InpMA3_Periodo), g_MaOn[2] ? C'130,40,130' : off);
   SetBtn("D_RAJ", g_MarcaRaj ? "RAJADA: ON" : "RAJADA: OFF", g_MarcaRaj ? C'180,120,20' : off);
   SetBtn("D_SR", g_10SR ? "S/R: ON" : "S/R: OFF", g_10SR ? on : off);
   SetBtn("D_FRC", g_10Forca ? "FORCA %: ON" : "FORCA %: OFF", g_10Forca ? on : off);
   SetBtn("D_YR", StringFormat("Y:%.1fx", g_10Zoom), MathAbs(g_10Zoom - 1.0) < 0.001 ? C'35,39,46' : C'160,90,0');

   SetBtn("S_ESC", g_EscalaCentro ? "ESCALA CENTRO" : "ESCALA LIVRE", g_EscalaCentro ? on : off);
   SetBtn("S_GRD", g_Grade ? "GRADE: ON" : "GRADE: OFF", g_Grade ? on : off);
   SetBtn("S_CNT", g_Contorno ? "CONTORNO: ON" : "CONTORNO: OFF", g_Contorno ? on : off);
   SetBtn("S_BG", (g_BgIdx == 0) ? "FUNDO: AZUL" : (g_BgIdx == 1 ? "FUNDO: PRETO" : "FUNDO: TRANSP"), C'60,60,100');
   SetBtn("S_FV", "FONTE " + IntegerToString(g_PanFont[4]), C'35,39,46');
   SetBtn("S_CYR", StringFormat("C Y:%.1fx", g_CenZoom), MathAbs(g_CenZoom - 1.0) < 0.001 && MathAbs(g_CenOff) < 0.001 ? C'35,39,46' : C'160,90,0');
   SetBtn("S_SIG", g_ShowAssin ? "ASSIN.: ON" : "ASSIN.: OFF", g_ShowAssin ? on : off);
   TextosFractal("M", g_F[2]);
   SetBtn("A_PG", "PAG " + IntegerToString(g_PagA + 1) + "/5", C'60,60,100');
   SetBtn("A_PGA", g_PagAuto ? "AUTO 10s: ON" : "AUTO 10s: OFF", g_PagAuto ? on : off);
   SetBtn("S_CEN", g_ShowCen ? "CENTRO: ON" : "CENTRO: OFF", g_ShowCen ? on : off);
   SetBtn("S_RSET", g_RbOn[RB_SETUP] ? "SETUPS: ON" : "SETUPS: OFF", g_RbOn[RB_SETUP] ? on : C'170,40,40');
   SetBtn("S_RAUT", g_RbOn[RB_AUTO] ? "AUTO: ON" : "AUTO: OFF", g_RbOn[RB_AUTO] ? on : C'170,40,40');
   SetBtn("S_RFEL", g_RbOn[RB_FELIPE] ? "FELIPE: ON" : "FELIPE: OFF", g_RbOn[RB_FELIPE] ? on : C'170,40,40');
   SetBtn("S_FEL", g_FelipeMode ? "FELIPE MODO: ON" : "FELIPE MODO: OFF", g_FelipeMode ? C'150,110,20' : off);
   SetBtn("S_HFT", g_UseHFT ? "HFT: ON" : "HFT: OFF", g_UseHFT ? C'150,110,20' : off);
   SetBtn("S_GUI", g_ShowGuide ? "FECHAR GUIA" : "GUIA", g_ShowGuide ? C'160,90,0' : C'60,60,100');
   SetBtn("S_PNL", g_ShowPanels ? "PAINEIS: ON" : "NAVEGAR (PAINEIS OFF)", g_ShowPanels ? on : C'150,110,20');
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
   else if(c == "YR") { f.zoomY = 1.0; f.panY = 0.0; }
   else if(c == "PU") f.panY -= 0.10;
   else if(c == "PD") f.panY += 0.10;
   else if(c == "PAL") f.palette = (f.palette + 1) % 3;
   else if(c == "OM") f.opac = MathMax(40, f.opac - 25);
   else if(c == "OP") f.opac = MathMin(255, f.opac + 25);
   else if(c == "GM") f.gap = MathMax(0, f.gap - 2);
   else if(c == "GP") f.gap = MathMin(40, f.gap + 2);
   else if(c == "FM") f.fonte = MathMax(7, f.fonte - 1);
   else if(c == "FP") f.fonte = MathMin(16, f.fonte + 1);
  }

void TratarBotao(const string b)
  {
   if(b == "A_PG") { g_PagA = (g_PagA + 1) % 5; return; }
   if(b == "A_PGA") { g_PagAuto = !g_PagAuto; g_pgLastRot = GetTickCount(); return; }
   string pre = StringSubstr(b, 0, 2);
   if(pre == "A_") { FractalAction(g_F[0], StringSubstr(b, 2)); return; }
   if(pre == "B_") { FractalAction(g_F[1], StringSubstr(b, 2)); return; }
   if(pre == "M_") { FractalAction(g_F[2], StringSubstr(b, 2)); return; }

   if(b == "C_G1") g_GrpOn[1] = !g_GrpOn[1];
   else if(b == "C_G2") g_GrpOn[2] = !g_GrpOn[2];
   else if(b == "C_G3") g_GrpOn[3] = !g_GrpOn[3];
   else if(b == "C_AUTO") { g_AutoTrade = !g_AutoTrade; g_StatusAuto = g_AutoTrade ? "AUTO ATIVADO" : "AUTO DESLIGADO"; AddLog(g_StatusAuto); }
   else if(b == "C_ARM") g_GridArmado = !g_GridArmado;
   else if(b == "C_D5") DisparoManual(true, 5);
   else if(b == "C_D10") DisparoManual(true, 10);
   else if(b == "C_S5") DisparoManual(false, 5);
   else if(b == "C_S10") DisparoManual(false, 10);
   else if(b == "C_FECHAR") { FecharTudo(); AddLog("FECHAR TUDO (manual)"); }

   else if(b == "C_UT") { g_UseUT = !g_UseUT; CalcVotos(); }
   else if(b == "C_HMA") { g_UseHMA = !g_UseHMA; CalcVotos(); }
   else if(b == "C_ORB") { g_UseORB = !g_UseORB; CalcVotos(); }
   else if(b == "C_SR") { g_UseSR = !g_UseSR; CalcVotos(); }
   else if(b == "C_MAS") { g_UseMAStop = !g_UseMAStop; CalcVotos(); }
   else if(b == "C_REV") { g_UseRev = !g_UseRev; CalcVotos(); }
   else if(b == "C_STP") g_SmartTP = !g_SmartTP;
   else if(b == "C_STS") g_SmartSL = !g_SmartSL;

   else if(b == "C_LP") g_Lote = NormLot(g_Lote + SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
   else if(b == "C_LM") g_Lote = NormLot(g_Lote - SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
   else if(b == "C_AP") g_AlvoUSD = MathMin(500.0, g_AlvoUSD + 1.0);
   else if(b == "C_AM") g_AlvoUSD = MathMax(1.0, g_AlvoUSD - 1.0);
   else if(b == "C_DP") g_DistPend += InpPassoPontos;
   else if(b == "C_DM") g_DistPend = MathMax(InpPassoPontos, g_DistPend - InpPassoPontos);
   else if(b == "C_NP") g_GridN = MathMin(30, g_GridN + 1);
   else if(b == "C_NM") g_GridN = MathMax(1, g_GridN - 1);
   else if(b == "C_GP") g_GridDist += InpPassoPontos;
   else if(b == "C_GM") g_GridDist = MathMax(InpPassoPontos, g_GridDist - InpPassoPontos);
   else if(b == "C_RP") g_RajadaAuto = MathMin(20, g_RajadaAuto + 1);
   else if(b == "C_RM") g_RajadaAuto = MathMax(1, g_RajadaAuto - 1);

   else if(b == "C_BUY") EnviarMercado(true, NormLot(g_Lote), "MANUAL BUY");
   else if(b == "C_SELL") EnviarMercado(false, NormLot(g_Lote), "MANUAL SELL");
   else if(b == "C_BLMT") OrdemPendenteManual(true, 0);
   else if(b == "C_SLMT") OrdemPendenteManual(false, 0);
   else if(b == "C_BSTP") OrdemPendenteManual(true, 1);
   else if(b == "C_SSTP") OrdemPendenteManual(false, 1);
   else if(b == "C_BSTL") OrdemPendenteManual(true, 2);
   else if(b == "C_SSTL") OrdemPendenteManual(false, 2);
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
   else if(b == "C_G4") g_GrpOn[4] = !g_GrpOn[4];
   else if(b == "C_SMASTER") g_stAtivo = !g_stAtivo;
   else if(b == "C_SENT") g_stEntra = !g_stEntra;
   else if(b == "C_SOP") g_stOrdens = MathMin(10, g_stOrdens + 1);
   else if(b == "C_SOM") g_stOrdens = MathMax(1, g_stOrdens - 1);
   else if(b == "C_FP") g_PanFont[2] = MathMin(18, g_PanFont[2] + 1);
   else if(b == "C_FM") g_PanFont[2] = MathMax(7, g_PanFont[2] - 1);
   else if(b == "C_UP") g_PanOff[2] -= 20;
   else if(b == "C_DN") g_PanOff[2] += 20;
   else if(StringSubstr(b, 0, 3) == "C_T" && StringLen(b) <= 5)
     {
      int sn = (int)StringToInteger(StringSubstr(b, 3));
      if(sn >= 1 && sn <= 10) g_stOn[sn] = !g_stOn[sn];
     }

   else if(b == "D_HA") { g_10sHA = !g_10sHA; g_last10 = 0; Calc10s(); }
   else if(b == "D_ST") g_10sSetas = !g_10sSetas;
   else if(b == "D_NP") { g_Qtd10s = MathMin(150, g_Qtd10s + 5); g_last10 = 0; Calc10s(); }
   else if(b == "D_NM") { g_Qtd10s = MathMax(15, g_Qtd10s - 5); g_last10 = 0; Calc10s(); }
   else if(b == "D_M1") g_MaOn[0] = !g_MaOn[0];
   else if(b == "D_M2") g_MaOn[1] = !g_MaOn[1];
   else if(b == "D_M3") g_MaOn[2] = !g_MaOn[2];
   else if(b == "D_RAJ") g_MarcaRaj = !g_MarcaRaj;
   else if(b == "D_SR") g_10SR = !g_10SR;
   else if(b == "D_FRC") g_10Forca = !g_10Forca;
   else if(b == "D_YP") g_10Zoom = MathMin(15.0, g_10Zoom * 1.25);
   else if(b == "D_YM") g_10Zoom = MathMax(0.4, g_10Zoom / 1.25);
   else if(b == "D_YR") { g_10Zoom = 1.0; g_10Pan = 0.0; }
   else if(b == "D_UP") g_10Pan -= 0.10;
   else if(b == "D_DN") g_10Pan += 0.10;
   else if(b == "D_FP") g_PanFont[3] = MathMin(18, g_PanFont[3] + 1);
   else if(b == "D_FM") g_PanFont[3] = MathMax(7, g_PanFont[3] - 1);

   else if(b == "S_ESC") { g_EscalaCentro = !g_EscalaCentro; if(!g_EscalaCentro) ChartSetInteger(0, CHART_SCALEFIX, false); }
   else if(b == "S_GRD") g_Grade = !g_Grade;
   else if(b == "S_CNT") g_Contorno = !g_Contorno;
   else if(b == "S_BG") g_BgIdx = (g_BgIdx + 1) % 3;
   else if(b == "S_FP") g_PanFont[4] = MathMin(18, g_PanFont[4] + 1);
   else if(b == "S_FM") g_PanFont[4] = MathMax(7, g_PanFont[4] - 1);
   else if(b == "S_TP") g_UIScale = MathMin(1.4, g_UIScale + 0.05);
   else if(b == "S_TM") g_UIScale = MathMax(0.75, g_UIScale - 0.05);
   else if(b == "S_SIG") g_ShowAssin = !g_ShowAssin;
   else if(b == "S_UP") g_PanOff[4] -= 20;
   else if(b == "S_DN") g_PanOff[4] += 20;
   else if(b == "S_CYP") g_CenZoom = MathMin(8.0, g_CenZoom * 1.25);
   else if(b == "S_CYM") g_CenZoom = MathMax(0.3, g_CenZoom / 1.25);
   else if(b == "S_CYR") { g_CenZoom = 1.0; g_CenOff = 0.0; }
   else if(b == "S_CUP") g_CenOff -= 0.08;
   else if(b == "S_CDN") g_CenOff += 0.08;
   else if(b == "S_CEN") g_ShowCen = !g_ShowCen;
   else if(b == "S_RSET") g_RbOn[RB_SETUP] = !g_RbOn[RB_SETUP];
   else if(b == "S_RAUT") g_RbOn[RB_AUTO] = !g_RbOn[RB_AUTO];
   else if(b == "S_RFEL") g_RbOn[RB_FELIPE] = !g_RbOn[RB_FELIPE];
   else if(b == "S_FEL") { g_FelipeMode = !g_FelipeMode; CalcFelipe(); AddLog(g_FelipeMode ? "MODO FELIPE ATIVADO" : "MODO FELIPE DESATIVADO"); }
   else if(b == "S_HFT") { g_UseHFT = !g_UseHFT; CalcVotos(); }
   else if(b == "S_GUI") g_ShowGuide = !g_ShowGuide;
   else if(b == "S_PNL") { g_ShowPanels = !g_ShowPanels; if(!g_ShowPanels) g_ShowCen = false; else g_ShowCen = true; }
   else if(b == "S_HZP") ChartSetInteger(0, CHART_SCALE, MathMin(5, (int)ChartGetInteger(0, CHART_SCALE) + 1));
   else if(b == "S_HZM") ChartSetInteger(0, CHART_SCALE, MathMax(0, (int)ChartGetInteger(0, CHART_SCALE) - 1));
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

//+------------------------------------------------------------------+
//| EVENTOS                                                           |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_OBJECT_DRAG)
     {
      if(StringFind(sparam, P + "MOVE") == 0 || StringFind(sparam, P + "SIZE") == 0) AtualizarAlcaArrastada(sparam);
     }
   else if(id == CHARTEVENT_CHART_CHANGE)
     {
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

//+------------------------------------------------------------------+
//| CICLO DE VIDA                                                     |
//+------------------------------------------------------------------+
void CalcAll() { CalcSignals(); CalcSR(); CalcBias(); CalcForca(); CalcVotos(); }

void InitFractal(FractalCfg &f, const ENUM_TIMEFRAMES tf, const int qtd, const bool cheio)
  {
   f.tf = tf; f.tfDef = tf;
   f.qtd = MathMax(1, MathMin(12, qtd));
   f.offset = 0; f.palette = 0; f.opac = 225; f.gap = 10;
   f.fonte = MathMax(8, MathMin(14, InpFontePaineis - 1));
   f.cheio = cheio; f.pavio = true; f.s10 = true;
   f.lay[0] = true; f.lay[1] = true; f.lay[2] = true;
   f.zoomY = 1.0; f.panY = 0.0;
  }

void Passo()
  {
   datetime b0 = iTime(_Symbol, _Period, 0);
   if(b0 != g_lastBar) { g_lastBar = b0; CalcAll(); }
   CalcForca();
   Calc10s();
   if(g_stAtivo)
     {
      datetime bs = iTime(_Symbol, InpSetupTF, 0);
      if(bs != g_stLastBar) { g_stLastBar = bs; DetectarSetups(); }
      ChecarSetups();
     }
   CalcFelipe();
   CalcVotos();
   AtualizarMetricas();
   Automacao();
   ProtegerMetaManual();
   if(g_TrailOn) TrailingTodas();
  }

int OnInit()
  {
   if(InpContaPermitida > 0 && AccountInfoInteger(ACCOUNT_LOGIN) != InpContaPermitida) return INIT_FAILED;
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_layoutReady = false;
   for(int rr = 0; rr < RB_N; rr++) g_RbOn[rr] = true;
   InitFractal(g_F[2], InpTFDirecao, InpCentroQtd, true);
   g_FontPainel = InpFontePaineis;
   g_AutoTrade  = InpAuto;
   g_10sHA      = Inp10sHeikenAshi;
   g_10sSetas   = Inp10sSetasUT;
   g_Qtd10s     = MathMax(15, MathMin(150, InpQtdCandles10s));
   g_EscalaCentro = InpEscalaCentro;
   g_Lote = NormLot(InpLote); g_AlvoUSD = InpAlvoUSD; g_DistPend = InpDistPend;
   g_GridN = InpGridN; g_GridDist = InpGridDist; g_RajadaAuto = MathMax(1, InpRajadaAuto);
   g_MaOn[0] = true; g_MaOn[1] = true; g_MaOn[2] = true;
   g_GrpOn[0] = true; g_GrpOn[1] = false; g_GrpOn[2] = false; g_GrpOn[3] = true; g_GrpOn[4] = false;
   double zooms[NPAN] = {InpZoomA, InpZoomB, InpZoomC, InpZoomD, InpZoomEFGH, InpZoomCen};
   for(int p = 0; p < NPAN; p++) { g_PanFont[p] = MathMax(7, (int)MathRound(g_FontPainel * zooms[p])); g_PanOff[p] = 0; }
   for(int q = 1; q <= 10; q++) { g_stOn[q] = true; g_stCount[q] = 0; }
   g_stAtivo = InpSetupsAtivos; g_stEntra = InpSetupEntra; g_stOrdens = MathMax(1, MathMin(10, InpSetupOrdens));
   ChartSetInteger(0, CHART_SCALE, 3);
   InitFractal(g_F[0], InpA_TF, InpA_Qtd, true);
   InitFractal(g_F[1], InpB_TF, InpB_Qtd, false);

   // grafico central nativo, sem escalas (os quadrantes ocupam as bordas)
   ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, clrBlack);
   ChartSetInteger(0, CHART_COLOR_CANDLE_BULL, C'22,163,74');
   ChartSetInteger(0, CHART_COLOR_CANDLE_BEAR, C'220,38,38');
   ChartSetInteger(0, CHART_COLOR_CHART_UP, C'22,163,74');
   ChartSetInteger(0, CHART_COLOR_CHART_DOWN, C'220,38,38');
   ChartSetInteger(0, CHART_SHOW_PRICE_SCALE, false);
   ChartSetInteger(0, CHART_SHOW_DATE_SCALE, false);
   ChartSetInteger(0, CHART_SHIFT, true);
   ChartSetDouble(0, CHART_SHIFT_SIZE, MathMin(50.0, MathMax(10.0, InpColDirPct + 1.0)));
   ChartSetInteger(0, CHART_AUTOSCROLL, true);

   if(!Geometria()) { g_W = 1200; g_H = 800; }
   for(int p = 0; p < NPAN; p++) EnsureCanvas(p);   // canvases primeiro, botoes por cima
   CriarPainel();
   AtualizarTextos();
   CalcAll();
   g_lastBar = iTime(_Symbol, _Period, 0);
   Calc10s();
   CalcVotos();
   AddLog("MATRIOSHKA V17 iniciado");
   EventSetMillisecondTimer(350);
   DesenharTudo();
   ChartRedraw();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   for(int p = 0; p < NPAN; p++) if(g_cvOk[p]) g_cv[p].Destroy();
   ObjectsDeleteAll(0, P);
   ChartSetInteger(0, CHART_SCALEFIX, false);
   ChartSetInteger(0, CHART_SHOW_PRICE_SCALE, true);
   ChartSetInteger(0, CHART_SHOW_DATE_SCALE, true);
   ChartRedraw();
  }

ulong g_pgLastRotTick = 0;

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
   if(g_PagAuto && GetTickCount() - g_pgLastRotTick > 10000)
     {
      g_pgLastRotTick = GetTickCount();
      g_PagA = (g_PagA + 1) % 5;
     }
   Passo();
   DesenharTudo();
   ChartRedraw();
  }
//+------------------------------------------------------------------+