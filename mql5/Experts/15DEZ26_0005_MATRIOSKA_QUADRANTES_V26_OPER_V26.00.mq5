//+------------------------------------------------------------------+
//|                             Matrioshka_Quadrantes_V26_OPER.mq5      |
//|   Motor V18 (0-100% + HW_100) + Tela Central Ampla & Flexivel    |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka V26 OPER - Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "26.00"
#property strict

#include <Canvas\Canvas.mqh>
#include <Trade\Trade.mqh>

#define NBTN_MAX 250
#define NVOTOS   16
#define NPAN     7   // 0=A, 1=B, 2=C(Matriz), 3=D(10s), 4=Barra, 5=CENTRO Boneca, 6=OPERACIONAL SMC
#define NLOG     7

enum ENUM_MA_TIPO { MA_SMA = 0, MA_EMA = 1, MA_RMA = 2, MA_WMA = 3 };

//--- INPUTS ---------------------------------------------------------
input group "=== 0. IDENTIDADE, CONTA E LICENCA ==="
input ulong    InpMagic             = 20262424;
input long     InpContaPermitida    = 0;
input string   InpAutor             = "Fabiano Correia Pires Monteiro";
input datetime InpLicencaExpira     = D'2027.12.31 23:59';
input bool     InpLicencaAtiva      = false;      // false = Livre 24h

input double   InpPctBancaLiberada  = 35.0;       // % MAXIMO DA BANCA LIBERADO PARA O ROBO
input double   InpPctRiscoPorOrdem  = 5.0;        // % de Risco (Stop) por Ordem sobre a Banca
input double   InpPctAlvoPorOrdem   = 8.0;        // % de Alvo (TP) por Ordem sobre a Banca

input group "=== 1. AUTOMACAO V18, HFT & GESTAO EM DOLARES (HW_100) ==="
input bool     InpAuto              = true;       // Ativar Robo Automatico
input double   InpMinScoreOperate   = 65.0;       // Nota Minima V18 (0 a 100%) para Entrar
input int      InpMaxPos            = 8;          // Maximo de Posicoes Simultaneas
input int      InpRajadaAuto        = 2;          // Ordens por Sinal
input bool     InpEvitarRajadaAuto  = false;      // false = Usa RajadaAuto; true = 1 por candle
input double   InpLote              = 0.01;       // Lote Base
input double   InpMetaDisparoUSD    = 5.00;       // Lucro ($) que Arma a Trava Global
input bool     InpDeixarLucroCorrer = true;       // Trailing Global apos Meta
input double   InpTravaLucroUSD     = 1.50;       // Recuo Maximo ($) apos Meta
input double   InpPerdaMaxUSD       = 25.00;      // Stop Global ($) (0 = Desliga)
input double   InpAlvoUSD           = 6.00;       // Take Profit por Ordem ($)
input double   InpStopUSD           = 6.00;       // Stop Loss Base ($)
input double   InpStopMinUSD        = 2.00;       // Stop Minimo Inteligente ($)
input double   InpStopMaxUSD        = 10.00;      // Stop Maximo Inteligente ($)
input bool     InpStopInteligente   = true;       // Stop Inteligente AI_MA / UT
input bool     InpAlvoInteligente   = true;
input bool     InpExigirFiltroTend  = true;       // Filtro Vies M5/M15/H1
input int      InpMaxSpread         = 0;          // 0 = Ignora Spread (ideal HW_100)

input group "=== 2. PESOS DA MATRIZ PONDERADA V18 (0 A 20 = 0 A 100%) ==="
input int      InpPeso01_Boneca     = 15;         // [01] Boneca Russa Macro
input int      InpPeso02_EMAs       = 10;         // [02] EMAs 20/50/200
input int      InpPeso03_RadarMTF   = 10;         // [03] Radar Multi-TF (M1-H4)
input int      InpPeso04_PressaoVol = 15;         // [04] Pressao Compradora/Vendedora %
input int      InpPeso05_AntiInerc  = 5;          // [05] Anti-Inercia ATR
input int      InpPeso06_UTBot      = 15;         // [06] UT Bot Heikin Ashi
input int      InpPeso07_FVG_SMC    = 10;         // [07] Zonas FVG / SMC / S&R
input int      InpPeso08_StopAIMA   = 5;          // [08] Trilho Stop AI_MA
input int      InpPeso09_Micro10s   = 10;         // [09] Micro 10s + Rajada HFT
input int      InpPeso10_Setups     = 5;          // [10] Setups Numerados / Felipe

input group "=== 3. FLEXIBILIDADE TOTAL: TAMANHOS, MARGENS E FONTES ==="
input double   InpMargemEsqPct      = 0.5;        // Margem Esquerda (%)
input double   InpMargemDirPct      = 5.5;        // Margem Direita (%) -> Libera Precos e Nome do Robo!
input double   InpMargemTopoPct     = 2.5;        // Margem Topo (%) -> Espaco livre no topo
input double   InpMargemBasePct     = 0.5;        // Margem Inferior (%)
input bool     InpMostrarEscalaPreco= true;       // Deixar Escala de Precos visivel a direita
input bool     InpQuadroInferiorVis = false;      // false = Arranca o quadro cinza abaixo e deixa so botoes!
input double   InpA_X=0,   InpA_Y=0,  InpA_W=24, InpA_H=50;  // Quadro A (Esq Sup)
input double   InpB_X=0,   InpB_Y=50, InpB_W=24, InpB_H=50;  // Quadro B (Esq Inf)
input double   InpCen_X=24, InpCen_Y=0, InpCen_W=46, InpCen_H=92; // CENTRO AMPLIADO (ate o rodape!)
input double   InpC_X=70,  InpC_Y=2,  InpC_W=30, InpC_H=52;  // Quadro C (Dir Sup - Matriz V18)
input double   InpD_X=70,  InpD_Y=54, InpD_W=30, InpD_H=46;  // Quadro D (Dir Inf - 10s HFT)
input double   InpBar_X=24, InpBar_Y=92, InpBar_W=46, InpBar_H=8; // Barra de Botoes no Rodape (sem caixa!)
input int      InpFonteGeral        = 11;         // Fonte Base dos Paineis
input int      InpFonteMatrizC      = 11;         // Fonte Especifica do Quadro C (Indicadores)
input int      InpFonteRodape       = 9;          // Fonte dos Botoes do Rodape
input double   InpZoomA=1.0, InpZoomB=1.0, InpZoomC=1.10, InpZoomD=1.0, InpZoomCen=1.0;

input group "=== 3B. POSICAO EM PIXELS, NOME DO ROBO E CONTROLES ==="
input int        InpOffXPx           = 40;      // Distancia X da borda esquerda (pixels)
input int        InpOffYPx           = 25;      // Distancia Y do topo (pixels)
input int        InpMargemDirPx      = 95;      // Margem direita em pixels (precos/numero livres)
input bool       InpMostrarNomeRobo  = true;    // Placa com o NOME DO ROBO no topo direito
input string     InpNomeRobo         = "MATRIOSHKA V25 PRO";
input int        InpPlacaX           = 0;       // X da placa (0 = automatico na direita)
input int        InpPlacaY           = 6;       // Y da placa
input int        InpFontePlaca       = 12;      // Fonte da placa do nome
input color      InpCorFundoPlaca    = C'120,88,16';
input color      InpCorTextoPlaca    = clrWhite;
input int        InpPassoLargura     = 2;       // Passo (%) dos botoes W- / W+
input int        InpPassoAltura      = 2;       // Passo (%) dos botoes H- / H+
input int        InpFonteMetricas    = 10;      // Fonte do quadro de METRICAS
input int        InpPainelSelecionado= 2;       // Quadrante alvo dos botoes (0=A 1=B 2=C 3=D 4=Barra 5=Centro)

input group "=== 3C. QUADRANTE OPERACIONAL SMC/ICT (DIREITA) ==="
input bool       InpMostrarOper      = true;      // Mostrar o grafico operacional
input ENUM_TIMEFRAMES InpOperTF      = PERIOD_M5; // Timeframe do grafico operacional
input int        InpOperQtd          = 8;         // Candles visiveis no operacional
input double     InpOperX = 24, InpOperY = 0, InpOperW = 46, InpOperH = 92; // Posicao/tamanho do operacional (centro livre por padrao)
input bool       InpOperZonas        = true;      // Plotar zonas (FVG/Breaker/Fibo)
input bool       InpOperSweep        = true;      // Sweep + FVG
input bool       InpOperBreaker      = true;      // Breaker Block
input bool       InpOperFibo         = true;      // Zona de Ouro Fibo
input double     InpOperFiboMin      = 50.0;      // Fibo minimo (%)
input double     InpOperFiboMax      = 61.8;      // Fibo maximo (%)
input int        InpOperLookback     = 5;         // Barras p/ topos e fundos
input bool       InpOperFiltroMacro  = true;      // Filtro de tendencia (TF macro)
input ENUM_TIMEFRAMES InpOperTFMacro = PERIOD_H1; // TF do filtro macro
input int        InpOperMaxZonas     = 6;         // Maximo de zonas simultaneas
input color      InpCorZonaBuy       = C'0,180,100';
input color      InpCorZonaSell      = C'220,50,60';
input color      InpCorZonaFibo      = clrGold;
input bool       InpTemaClaro        = false;     // Fundos mais claros (tema claro)
input bool       InpModoHFT          = false;     // false = NORMAL | true = HFT

input group "=== 4. DIAS E HORARIOS (DESTRAVADO 24H) ==="
input bool     InpAgendaAtiva       = false;
input string   InpHorarioInicio     = "00:00";
input string   InpHorarioFim        = "23:59";
input bool     InpDomingo = true, InpSegunda = true, InpTerca = true, InpQuarta = true, InpQuinta = true, InpSexta = true, InpSabado = true;

input group "=== 5. TIMEFRAMES DAS 3 BONECAS RUSSAS ==="
input ENUM_TIMEFRAMES InpTFDirecao  = PERIOD_H1;  // Boneca Central
input int      InpCentroQtd         = 8;
input ENUM_TIMEFRAMES InpA_TF       = PERIOD_M5;  // Boneca A
input int      InpA_Qtd             = 5;
input ENUM_TIMEFRAMES InpB_TF       = PERIOD_M15; // Boneca B
input int      InpB_Qtd             = 5;
input bool     InpEscalaCentro      = false;

input group "=== 6. ORDENS, GRID & TRAILING ==="
input int      InpDistPend          = 300;
input int      InpOffsetStopLimit   = 100;
input int      InpGridN             = 5;
input int      InpGridDist          = 200;
input int      InpSlippage          = 50;
input int      InpTrailInicio       = 80;
input int      InpTrailDist         = 150;

input group "=== 7. QUADRANTE D: CANDLES 10S + 3 MEDIAS ==="
input int      InpSegundos10s       = 10;
input int      InpQtdCandles10s     = 50;
input bool     Inp10sHeikenAshi     = true;
input bool     Inp10sSetasUT        = true;
input bool     InpMA1_Ativa = true;  input ENUM_MA_TIPO InpMA1_Tipo = MA_EMA; input int InpMA1_Periodo = 9;  input color InpMA1_Cor = clrCyan;
input bool     InpMA2_Ativa = true;  input ENUM_MA_TIPO InpMA2_Tipo = MA_EMA; input int InpMA2_Periodo = 21; input color InpMA2_Cor = clrGold;
input bool     InpMA3_Ativa = true;  input ENUM_MA_TIPO InpMA3_Tipo = MA_RMA; input int InpMA3_Periodo = 50; input color InpMA3_Cor = clrMagenta;
input int      InpImpulseCandles    = 2;
input double   InpBodyMult          = 1.6;
input int      InpBreakBars         = 6;
input double   InpMinMoveSpreadMult = 4.0;

input group "=== 8. INDICADORES, SETUPS & FELIPE ==="
input double   InpUtKey             = 2.5;
input int      InpUtAtr             = 1;
input int      InpHmaPeriodo        = 31;
input string   InpOrbSessao         = "0000-2359";
input int      InpMaLen             = 14;
input double   InpMaGapAtr          = 0.10;
input int      InpSRLookback        = 300;
input int      InpSRPivot           = 3;
input int      InpSRAtr             = 14;
input double   InpSRWidthATR        = 0.18;
input double   InpSRMergeATR        = 0.35;
input int      InpSRReactionBars    = 8;
input int      InpSRMaxZones        = 3;
input int      InpSRMinTouches      = 2;
input double   InpInerciaATR        = 0.25;
input int      InpMediaVol          = 25;
input double   InpVolMin            = 0.3;
input int      InpBiasMin           = 1;
input bool     InpSetupsAtivos      = true;
input ENUM_TIMEFRAMES InpSetupTF    = PERIOD_M5;
input int      InpSwingK            = 2;
input int      InpSetupValidade     = 12;
input bool     InpSetupEntra        = true;
input int      InpSetupOrdens       = 2;
input int      InpSetupVotoMin      = 0;
input bool     InpFelipeDisponivel  = true;
input double   InpFelipeMinRR       = 2.00;
input int      InpFelipeLookback    = 250;
input int      InpFelipeSwing       = 3;
input double   InpFelipeZonaATR     = 0.60;

input group "=== 9. CORES DOS PAINEIS ==="
input color    InpCorFundoEsq       = C'10,12,16';
input color    InpCorFundoDirSup    = C'12,16,24';
input color    InpCorFundoDirInf    = C'8,10,14';
input color    InpCorBorda          = C'85,105,135';

input group "=== 9B. FUNDO INDIVIDUAL DE CADA QUADRANTE ==="
input color      InpCorFundoA        = C'10,12,16';   // Fundo Quadrante A (esq. superior)
input color      InpCorFundoB        = C'10,12,16';   // Fundo Quadrante B (esq. inferior)
input color      InpCorFundoC        = C'12,16,24';   // Fundo Quadrante C (indicadores)
input color      InpCorFundoD        = C'8,10,14';    // Fundo Quadrante D (10s HFT)
input color      InpCorFundoBar      = C'9,11,15';    // Fundo da barra de botoes
input color      InpCorFundoCen      = C'6,8,12';     // Fundo da boneca central
input color      InpCorMetricas      = C'16,20,28';   // Fundo do bloco de metricas

//--- ESTRUTURAS & VARIAVEIS -----------------------------------------
struct FractalCfg
  {
   ENUM_TIMEFRAMES tf, tfDef;
   int    qtd, offset, palette, opac, gap, fonte;
   bool   cheio, pavio, s10;
   bool   lay[3];
   double zoomY, panY;
  };

struct Bar10     { datetime time; double open, high, low, close; long vol; };
struct PriceZone { double center, half_width, rej_sum; int touches; datetime newest, oldest; double score; };

CCanvas g_cv[NPAN];
CTrade  trade;
string  P = "BR26_" + IntegerToString(ChartID()) + "_";
bool    g_cvOk[NPAN];
int     g_px[NPAN], g_py[NPAN], g_pw[NPAN], g_ph[NPAN], g_btnBot[NPAN];
int     g_W = 0, g_H = 0;

double  g_UIScale = 1.0;
int     g_BgIdx = 0;
bool    g_Contorno = true, g_Grade = true, g_EscalaCentro = false;
bool    g_ShowPanels = true, g_ShowGuide = false, g_ShowCen = true, g_ShowQuadroInf = false;
string  g_RobotStatus = "INICIANDO";
double  g_layX[NPAN], g_layY[NPAN], g_layW[NPAN], g_layH[NPAN];
bool    g_layoutReady = false;
//--- V25: controles de layout, cores por quadrante e metricas avancadas
color   g_panBg[NPAN];
int     g_LaySel = 2;
double  g_dayStartBalance = 0.0, g_dayStartEquity = 0.0;
int     g_dayStamp = -1;
double  g_dailyDDPct = 0.0, g_maxDDPct = 0.0, g_maxDDMoney = 0.0;
int     g_BECount = 0;
int     g_IndOk = 0, g_IndTotal = 0;
string  g_IndNome[12], g_IndInfo[12];
bool    g_IndAtivo[12];
double  g_volPct = 0.0;
//--- V26: quadrante operacional SMC/ICT + tema + swap de quadrantes
struct ZonaSMC { string tipo; double topo, fundo, alvo, stop; datetime inicio; bool valida; };
ZonaSMC g_ZS[];
bool    g_ShowOper = true, g_OperZonas = true, g_OperSweep = true, g_OperBreaker = true, g_OperFibo = true;
bool    g_TemaClaro = false, g_ModoHFT = false;
int     g_OperMacro = 0, g_OperMaxZonas = 6;
datetime g_UltBarraOper = 0;
double  g_lastPMax = 0.0, g_lastPMin = 0.0;
int     g_lastTopY = 0, g_lastBotY = 0;
bool    g_FelipeMode = false, g_FelipeBuy = false, g_FelipeSell = false, g_UseHFT = true;
int     g_FelipeTrend = 0;
double  g_FelipeRR = 0.0, g_FelipeSL = 0.0, g_FelipeTP = 0.0;
int     g_Wins = 0, g_Losses = 0;
double  g_DD = 0.0, g_MaxEquity = 0.0;
int     g_PagA = 0; bool g_PagAuto = false;

ENUM_TIMEFRAMES g_Base[9] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_M30, PERIOD_H1, PERIOD_H4, PERIOD_D1, PERIOD_W1, PERIOD_MN1};
FractalCfg g_F[4];

color g_palUp[3][4] = {{C'22,163,74',  C'16,120,55',  C'2,132,199',  C'14,165,233'},
                       {C'0,255,140',  C'0,200,255',  C'120,255,0',  C'0,255,255'},
                       {C'235,242,255',C'120,200,255',C'80,170,255', C'0,229,255'}};
color g_palDn[3][4] = {{C'220,38,38',  C'185,28,28',  C'217,119,6',  C'234,179,8'},
                       {C'255,0,110',  C'255,120,0',  C'255,0,255',  C'255,230,0'},
                       {C'255,120,120',C'255,170,60', C'200,120,255',C'255,80,200'}};

string g_bn[NBTN_MAX];
int    g_bw[NBTN_MAX], g_bg[NBTN_MAX], g_bp[NBTN_MAX], g_nb = 0;
bool   g_GrpOn[5];

bool   g_AutoTrade = true, g_MetaAtingida = false;
double g_PicoLucroUSD = 0.0;
bool   g_UseUT = true, g_UseSR = true, g_UseMAStop = true;
bool   g_SmartTP = true, g_SmartSL = true, g_TrailOn = false, g_GridStop = false;
double g_Lote = 0.01, g_AlvoUSD = 6.0;
int    g_DistPend = 300, g_GridN = 5, g_GridDist = 200, g_RajadaAuto = 2;

double g_trail = 0, g_hma = 0, g_orbH = 0, g_orbL = 0, g_aimaStop = 0, g_atrNow = 0;
int    g_utPos = 0, g_aimaDir = 0, g_bias = 0;
bool   g_hmaUp = false, g_sigBuy = false, g_sigSell = false;
datetime g_lastBar = 0, g_lastTradeBar = 0;
string g_StatusAuto = "AGUARDANDO SINAL";

double g_fC = 50, g_fV = 50, g_vol = 1.0; string g_cls = "ANALISANDO"; color g_clsCor = clrSilver;
double g_cfC = 50, g_cfV = 50, g_cvol = 1.0;

// Matriz Ponderada V18
double g_BuyScore = 0.0, g_SellScore = 0.0;
int    g_vBuy = 0, g_vSell = 0, g_vN = 0;
string g_vNome[NVOTOS], g_vStatus[NVOTOS];
int    g_vVal[NVOTOS], g_vPeso[NVOTOS];
string g_vDecisao = "AGUARDA";
string g_log[NLOG];

int hEMA20, hEMA50, hEMA200, hEMA_H1, hEMA_H4;

PriceZone g_zones[];
double g_srC[], g_srHW[], g_srScore[];
bool   g_srSup[];
int    g_srT[], g_srN = 0;

bool   g_10sHA = true, g_10sSetas = true, g_MaOn[3], g_MarcaRaj = true;
int    g_10sDir = 0, g_Qtd10s = 50;
double g10o[], g10h[], g10l[], g10c[], g10tr[], g10m1[], g10m2[], g10m3[], g10atr[];
bool   g10buy[], g10sell[];
int    g10bd[];
long   g10vol[];
int    g10n = 0;
ulong  g_last10 = 0, g_lastDraw = 0;

int    g_PanFont[NPAN];
double g_CenZoom = 1.0, g_CenOff = 0.0, g_10Zoom = 1.0, g_10Pan = 0.0;
bool   g_10SR = true;

string g_stNome[11] = {"", "BREAKER BLOCK", "GOLDEN ZONE", "OTE 618-786", "SWEEP+CHOCH+FVG", "TOP-DOWN", "SWEEP+BOS+0.71", "ROMPE LINHA", "VELA DIA 50%", "ACEITACAO", "MTF+IFR7"};
string g_stCod[11]  = {"", "BB", "GZ", "OTE", "VCF", "TD", "LSB", "TRL", "PDR", "ACC", "MTF"};
bool   g_stOn[11];
int    g_stCount[11], g_stOrdens = 2;
bool   g_stEntra = true, g_stAtivo = true;
struct SetupSig { int id; int dir; double lo, hi; datetime key; datetime tArm; int state; };
SetupSig g_sig[];
int    g_stMarks = 0;
datetime g_stLastBar = 0;
int    g_oldId[200], g_oldDir[200]; datetime g_oldKey[200]; int g_oldN = 0;
int    SwH[], SwL[];

//--- DECLARACOES PREVIAS --------------------------------------------
void   Refresh();
double LucroEA();

//--- UTILITARIOS ----------------------------------------------------
double ClampVal(double v, double mn, double mx) { return MathMax(mn, MathMin(mx, v)); }
string TFName(const ENUM_TIMEFRAMES tf) { string s = EnumToString(tf); StringReplace(s, "PERIOD_", ""); return s; }
datetime AgoraChart() { datetime t = TimeCurrent(); return (t > 0) ? t : iTime(_Symbol, PERIOD_M1, 0); }

int PrecoY(double p, double pMax, double pMin, int topY, int botY)
  {
   if(pMax <= pMin) return (topY + botY) / 2;
   int y = topY + (int)MathRound(((pMax - p) / (pMax - pMin)) * (botY - topY));
   return MathMax(topY, MathMin(botY, y));
  }

string TempoRestante(ENUM_TIMEFRAMES tf)
  {
   datetime t0 = iTime(_Symbol, tf, 0);
   int rest = MathMax(0, (int)((t0 + PeriodSeconds(tf)) - AgoraChart()));
   int h = rest / 3600, m = (rest % 3600) / 60, s = rest % 60;
   return (h > 0) ? StringFormat("%02d:%02d:%02d", h, m, s) : StringFormat("%02d:%02d", m, s);
  }

int RestanteSeg(ENUM_TIMEFRAMES tf) { return MathMax(0, (int)((iTime(_Symbol, tf, 0) + PeriodSeconds(tf)) - AgoraChart())); }
int BaseIdx(const ENUM_TIMEFRAMES tf) { for(int i = 0; i < 9; i++) if(g_Base[i] == tf) return i; return 2; }
ENUM_TIMEFRAMES NextBaseTF(const ENUM_TIMEFRAMES tf, const int dir) { return g_Base[MathMax(0, MathMin(8, BaseIdx(tf) + dir))]; }
ENUM_TIMEFRAMES LayerTF(const ENUM_TIMEFRAMES macro, const int k) { int s = BaseIdx(macro) - 1 - k; return (s < 0) ? PERIOD_CURRENT : g_Base[s]; }
bool LicencaOk() { return (!InpLicencaAtiva || TimeCurrent() < InpLicencaExpira); }

void AddLog(const string s)
  {
   for(int i = NLOG - 1; i > 0; i--) g_log[i] = g_log[i - 1];
   g_log[0] = TimeToString(TimeCurrent(), TIME_SECONDS) + " " + s;
  }

double DistMoney(const double lot, const double usd)
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0.0) tv = 1.0;
   if(ts <= 0.0) ts = _Point;
   if(lot <= 0.0) return _Point * 200;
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
   return NormalizeDouble(MathMax(mn, MathMin(mx, l)), 2);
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

//--- ROBOS, RANKING, FELIPE, AGENDA E BANNER --------------------------
#define RB_N 5
#define RB_SETUP 0
#define RB_AUTO 1
#define RB_FELIPE 2
#define RB_HFT 3
#define RB_MANUAL 4
string g_rbNome[RB_N] = {"SETUPS", "AUTO", "FELIPE", "HFT 10s", "MANUAL"};
bool   g_RbOn[RB_N];
int    g_rbTr[RB_N], g_rbW[RB_N], g_rbL[RB_N];
double g_rbNet[RB_N];
ulong  g_pgLastMs = 0;

int RbDoComment(const string c)
  {
   if(StringFind(c, "SETUP") == 0) return RB_SETUP;
   if(StringFind(c, "AUTO") == 0)  return RB_AUTO;
   if(StringFind(c, "FELIPE") == 0) return RB_FELIPE;
   if(StringFind(c, "HFT") == 0)   return RB_HFT;
   return RB_MANUAL;
  }

//--- V25: quantas posicoes ja estao no Break Even (ou melhor)
void ContarBE()
  {
   g_BECount = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      double op = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL);
      if(sl <= 0.0) continue;
      bool isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if(isBuy && sl >= op) g_BECount++;
      else if(!isBuy && sl <= op) g_BECount++;
     }
  }

//--- V25: saude dos indicadores (handles reais + modulos internos)
void SaudeIndicadores()
  {
   g_IndTotal = 0; g_IndOk = 0;
   int    hs[5];   hs[0] = hEMA20; hs[1] = hEMA50; hs[2] = hEMA200; hs[3] = hEMA_H1; hs[4] = hEMA_H4;
   string nm[5];   nm[0] = "EMA 20"; nm[1] = "EMA 50"; nm[2] = "EMA 200"; nm[3] = "EMA H1"; nm[4] = "EMA H4";
   for(int i = 0; i < 5; i++)
     {
      bool ok = (hs[i] != INVALID_HANDLE) && (BarsCalculated(hs[i]) > 0);
      g_IndNome[g_IndTotal] = nm[i];
      g_IndAtivo[g_IndTotal] = ok;
      g_IndInfo[g_IndTotal] = (hs[i] == INVALID_HANDLE) ? "SEM HANDLE" : (ok ? "OK " + IntegerToString(BarsCalculated(hs[i])) : "AGUARDA");
      if(ok) g_IndOk++;
      g_IndTotal++;
     }
   string nm2[7];  nm2[0] = "UT BOT";    nm2[1] = "HMA/ORB";   nm2[2] = "ZONAS S/R"; nm2[3] = "STOP AI_MA";
   bool   on2[7];  on2[0] = g_UseUT;     on2[1] = true;        on2[2] = g_UseSR;     on2[3] = g_UseMAStop;
   string inf2[7]; inf2[0] = (g_utPos != 0) ? "SINAL" : "NEUTRO"; inf2[1] = (g_hma != 0.0) ? "OK" : "AGUARDA";
   inf2[2] = IntegerToString(ArraySize(g_zones)) + " ZONAS";      inf2[3] = (g_aimaStop > 0.0) ? "OK" : "AGUARDA";
   nm2[4] = "SETUPS";    nm2[5] = "FELIPE SMC";   nm2[6] = "HFT 10s";
   on2[4] = g_stAtivo;   on2[5] = InpFelipeDisponivel; on2[6] = g_UseHFT;
   inf2[4] = IntegerToString(g_stCount[1] + g_stCount[2] + g_stCount[3]) + " DISP";
   inf2[5] = g_FelipeMode ? "ARMADO" : (InpFelipeDisponivel ? "PRONTO" : "OFF");
   inf2[6] = IntegerToString(g10n) + " TICKS";
   for(int i = 0; i < 7; i++)
     {
      g_IndNome[g_IndTotal] = nm2[i];
      g_IndAtivo[g_IndTotal] = on2[i];
      g_IndInfo[g_IndTotal] = inf2[i];
      if(on2[i]) g_IndOk++;
      g_IndTotal++;
     }
  }

void AtualizarMetricas()
  {
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq > g_MaxEquity) g_MaxEquity = eq;
   g_DD = MathMax(0.0, g_MaxEquity - eq);
   double ddPct = (g_MaxEquity > 0.0) ? (g_DD / g_MaxEquity * 100.0) : 0.0;
   if(ddPct > g_maxDDPct) { g_maxDDPct = ddPct; g_maxDDMoney = g_DD; }
   MqlDateTime dnow; TimeToStruct(TimeCurrent(), dnow);
   int stamp = dnow.year * 10000 + dnow.mon * 100 + dnow.day;
   if(stamp != g_dayStamp) { g_dayStamp = stamp; g_dayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE); g_dayStartEquity = eq; }
   g_dailyDDPct = MathMax(0.0, (g_dayStartEquity - eq) / MathMax(1.0, g_dayStartEquity) * 100.0);
   ulong agora = GetTickCount();
   if(agora - g_pgLastMs < 2000) return;
   g_pgLastMs = agora;
   ContarBE(); SaudeIndicadores();
   double pxVol = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   g_volPct = (pxVol > 0.0) ? (g_atrNow / pxVol * 100.0) : 0.0;
   for(int k = 0; k < RB_N; k++) { g_rbTr[k] = 0; g_rbW[k] = 0; g_rbL[k] = 0; g_rbNet[k] = 0.0; }
   g_Wins = 0; g_Losses = 0;
   if(!HistorySelect(0, TimeCurrent())) return;
   int n = HistoryDealsTotal();
   ulong posId[]; int posRb[];
   for(int i = 0; i < n; i++)
     {
      ulong tk = HistoryDealGetTicket(i);
      if(tk == 0 || HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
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

bool AgendaPermitida()
  {
   if(!InpAgendaAtiva) return true;
   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   bool dia = (dt.day_of_week == 0 && InpDomingo) || (dt.day_of_week == 1 && InpSegunda) ||
              (dt.day_of_week == 2 && InpTerca)   || (dt.day_of_week == 3 && InpQuarta)  ||
              (dt.day_of_week == 4 && InpQuinta)  || (dt.day_of_week == 5 && InpSexta)   ||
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
   if(!g_FelipeMode && g_RbOn[RB_AUTO]) r += "V18-MATRIZ ";
   if(g_FelipeMode && g_RbOn[RB_FELIPE]) r += "FELIPE ";
   if(g_UseHFT) r += "HFT10s ";
   return (StringLen(r) == 0) ? "NENHUM" : r;
  }

bool PivotHigh(const MqlRates &r[], const int i, const int d) { for(int o = 1; o <= d; o++) if(r[i].high <= r[i - o].high || r[i].high < r[i + o].high) return false; return true; }
bool PivotLow(const MqlRates &r[], const int i, const int d)  { for(int o = 1; o <= d; o++) if(r[i].low >= r[i - o].low   || r[i].low > r[i + o].low)   return false; return true; }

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
      if(hi[0] < 0 && PivotHigh(r, i, d)) hi[0] = i; else if(hi[1] < 0 && PivotHigh(r, i, d)) hi[1] = i;
      if(lo[0] < 0 && PivotLow(r, i, d))  lo[0] = i; else if(lo[1] < 0 && PivotLow(r, i, d))  lo[1] = i;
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
   if(px < zl - margem || px > zh + margem) return;
   double entry = up ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl = up ? zl - atr * 0.10 : zh + atr * 0.10;
   double target = up ? r[hi[0]].high : r[lo[0]].low;
   double risco = MathAbs(entry - sl), ganho = MathAbs(target - entry);
   if(risco <= _Point || ganho <= _Point) return;
   g_FelipeRR = ganho / risco; g_FelipeSL = NormalizeDouble(sl, _Digits); g_FelipeTP = NormalizeDouble(target, _Digits);
   if(g_FelipeRR < MathMax(1.0, InpFelipeMinRR)) return;
   if(up) g_FelipeBuy = true; else g_FelipeSell = true;
  }

//--- BANNER NO TOPO DIREITO (ESPACO LIVRE ACIMA DO QUADRO C) ----------
void AtualizarBanner()
  {
   string o = P + "BANNER";
   if(ObjectFind(0, o) < 0)
     {
      ObjectCreate(0, o, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetString(0, o, OBJPROP_FONT, "Segoe UI Bold");
      ObjectSetInteger(0, o, OBJPROP_FONTSIZE, 10);
      ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, o, OBJPROP_ZORDER, 200);
     }
   string txt = StringFormat("MATRIOSHKA V26 OPER | %s | C:%.0f%% V:%.0f%% | IND %d/%d | %s", _Symbol, g_BuyScore, g_SellScore, g_IndOk, g_IndTotal, g_RobotStatus);
   //-- (argumentos incorporados na linha anterior)
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, o, OBJPROP_COLOR, (g_BuyScore >= InpMinScoreOperate || g_SellScore >= InpMinScoreOperate) ? clrLime : clrGold);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, g_px[2] + 4);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, 3);
  }

//--- CALCULOS DE SINAIS, S&R, FORCA E 10S OTIMIZADO --------------------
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
   int sqn = MathMax(1, (int)MathRound(MathSqrt((double)InpHmaPeriodo)));
   int hmaStart = InpHmaPeriodo - 1 + sqn - 1;
   int atrP = MathMax(1, InpUtAtr);
   double alpha = 1.0 / MathMax(1, InpMaLen);

   for(int t = 0; t < n; t++)
     {
      src[t] = r[t].close;
      double tr = (t == 0) ? (r[0].high - r[0].low) : MathMax(r[t].high - r[t].low, MathMax(MathAbs(r[t].high - r[t - 1].close), MathAbs(r[t].low - r[t - 1].close)));
      atr[t] = (t == 0) ? tr : (atr[t - 1] * (atrP - 1) + tr) / atrP;
      atr14[t] = (t == 0) ? tr : (atr14[t - 1] * 13.0 + tr) / 14.0;
      rma[t] = (t == 0) ? r[0].close : rma[t - 1] * (1.0 - alpha) + r[t].close * alpha;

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
   g_sigBuy = (src[c - 1] < trail[c - 1] && src[c] > trail[c]);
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
      if(PivotLow(r, i, InpSRPivot))  AddCand(r[i].low, atr[i], RejBull(r, n, i, atr[i]), r[i].time);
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

int ColetarBars10s(const int maxBars, Bar10 &bars[])
  {
   ArrayResize(bars, 0);
   int sec = MathMax(2, InpSegundos10s);
   datetime now = AgoraChart();
   datetime from = now - (datetime)(sec * (maxBars + 10));

   MqlTick ticks[];
   int total = CopyTicksRange(_Symbol, ticks, COPY_TICKS_INFO, (ulong)from * 1000, (ulong)(now + 1) * 1000);
   int startIdx = (total > 15000) ? (total - 15000) : 0;

   if(total > 0 && ArraySize(ticks) >= total)
     {
      int idx = startIdx;
      while(idx < total)
        {
         long bucket = ((long)ticks[idx].time / sec) * sec;
         double o = (ticks[idx].bid > 0) ? ticks[idx].bid : ticks[idx].last;
         double h = o, l = o, c = o;
         long tv = 0;
         while(idx < total && ((long)ticks[idx].time / sec) * sec == bucket)
           {
            double pr = (ticks[idx].bid > 0) ? ticks[idx].bid : ticks[idx].last;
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
            int k = ArraySize(bars); ArrayResize(bars, k + 1);
            bars[k].time = (datetime)bucket; bars[k].open = o; bars[k].high = h; bars[k].low = l; bars[k].close = c; bars[k].vol = tv;
           }
        }
     }

   if(ArraySize(bars) < 12)
     {
      ArrayResize(bars, 0);
      MqlRates m1[]; ArraySetAsSeries(m1, false);
      int nm = CopyRates(_Symbol, PERIOD_M1, 0, (maxBars / 6) + 4, m1);
      if(nm > 0 && ArraySize(m1) >= nm)
        {
         for(int i = 0; i < nm; i++)
           {
            double stepP = (m1[i].close - m1[i].open) / 6.0;
            for(int s = 0; s < 6; s++)
              {
               int k = ArraySize(bars); ArrayResize(bars, k + 1);
               double o = m1[i].open + stepP * s, c = m1[i].open + stepP * (s + 1);
               bars[k].time = m1[i].time + s * 10; bars[k].open = o; bars[k].close = c;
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
      if(tipo == MA_SMA) { int ini = MathMax(0, i - periodo + 1); double s = 0; for(int k = ini; k <= i; k++) s += src[k]; out[i] = s / (i - ini + 1); }
      else if(tipo == MA_WMA) { int ini = MathMax(0, i - periodo + 1); double s = 0, w = 0; for(int k = ini; k <= i; k++) { double ww = (k - ini + 1); s += src[k] * ww; w += ww; } out[i] = (w > 0) ? s / w : src[i]; }
      else out[i] = (i == 0) ? src[0] : (src[i] * alpha + out[i - 1] * (1.0 - alpha));
     }
  }

void Calc10s()
  {
   ulong now = GetTickCount();
   if(now - g_last10 < 350) return;
   g_last10 = now;

   Bar10 bars[];
   int n = ColetarBars10s(g_Qtd10s + 45, bars);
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
         g10l[i] = MathMin(bars[i].low, MathMin(g10o[i], g10c[i]));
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
            int j = i - k; double corpo = bars[j].close - bars[j].open;
            if(corpo <= 0.0 || MathAbs(corpo) < meanBody * InpBodyMult) up = false;
            if(corpo >= 0.0 || MathAbs(corpo) < meanBody * InpBodyMult) dn = false;
            somaMove += MathAbs(corpo);
           }
         if((!up && !dn) || somaMove < minMove) continue;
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

//--- CATALOGO DOS 10 SETUPS NUMERADOS ---------------------------------
void FindSwings(const MqlRates &r[], const int n, const int k)
  {
   ArrayResize(SwH, 0); ArrayResize(SwL, 0);
   for(int i = k; i <= n - 2 - k; i++)
     {
      bool h = true, l = true;
      for(int o = 1; o <= k; o++)
        {
         if(r[i].high <= r[i - o].high || r[i].high < r[i + o].high) h = false;
         if(r[i].low >= r[i - o].low   || r[i].low > r[i + o].low)   l = false;
        }
      if(h) { int q = ArraySize(SwH); ArrayResize(SwH, q + 1); SwH[q] = i; }
      if(l) { int q = ArraySize(SwL); ArrayResize(SwL, q + 1); SwL[q] = i; }
     }
  }

bool SigExists(const int id, const int dir, const datetime key)
  {
   for(int i = 0; i < ArraySize(g_sig); i++) if(g_sig[i].id == id && g_sig[i].dir == dir && g_sig[i].key == key) return true;
   int m = MathMin(g_oldN, 200);
   for(int i = 0; i < m; i++) if(g_oldId[i] == id && g_oldDir[i] == dir && g_oldKey[i] == key) return true;
   return false;
  }

string SigObj(const int i, const string pre) { return P + pre + IntegerToString(g_sig[i].id) + "_" + IntegerToString(g_sig[i].dir > 0 ? 1 : 2) + "_" + IntegerToString((long)g_sig[i].key); }

void SigDesenha(const int i)
  {
   datetime t1 = g_sig[i].key, t2 = t1 + (datetime)(PeriodSeconds(InpSetupTF) * MathMax(2, InpSetupValidade));
   color cor = (g_sig[i].dir > 0) ? C'0,120,80' : C'170,40,60';
   string rn = SigObj(i, "ZR");
   if(ObjectFind(0, rn) < 0) ObjectCreate(0, rn, OBJ_RECTANGLE, 0, t1, g_sig[i].hi, t2, g_sig[i].lo);
   ObjectSetInteger(0, rn, OBJPROP_COLOR, cor); ObjectSetInteger(0, rn, OBJPROP_FILL, true);
   ObjectSetInteger(0, rn, OBJPROP_BACK, true); ObjectSetInteger(0, rn, OBJPROP_SELECTABLE, false);
   string tn = SigObj(i, "ZT");
   if(ObjectFind(0, tn) < 0) ObjectCreate(0, tn, OBJ_TEXT, 0, t1, (g_sig[i].dir > 0) ? g_sig[i].lo : g_sig[i].hi);
   ObjectSetString(0, tn, OBJPROP_TEXT, StringFormat("#%d %s", g_sig[i].id, g_stNome[g_sig[i].id]));
   ObjectSetString(0, tn, OBJPROP_FONT, "Segoe UI Bold"); ObjectSetInteger(0, tn, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, tn, OBJPROP_COLOR, clrWhite); ObjectSetInteger(0, tn, OBJPROP_ANCHOR, (g_sig[i].dir > 0) ? ANCHOR_LEFT_UPPER : ANCHOR_LEFT_LOWER);
   ObjectSetInteger(0, tn, OBJPROP_SELECTABLE, false);
  }

void RemoveSig(const int i)
  {
   int slot = g_oldN % 200;
   g_oldId[slot] = g_sig[i].id; g_oldDir[slot] = g_sig[i].dir; g_oldKey[slot] = g_sig[i].key; g_oldN++;
   ObjectDelete(0, SigObj(i, "ZR")); ObjectDelete(0, SigObj(i, "ZT"));
   int n = ArraySize(g_sig);
   for(int k = i; k < n - 1; k++) g_sig[k] = g_sig[k + 1];
   ArrayResize(g_sig, n - 1);
  }

void AddSig(const int id, const int dir, const double lo, const double hi, const datetime key)
  {
   if(!g_stOn[id] || hi <= lo || SigExists(id, dir, key)) return;
   if(ArraySize(g_sig) >= 40) RemoveSig(0);
   int n = ArraySize(g_sig); ArrayResize(g_sig, n + 1);
   g_sig[n].id = id; g_sig[n].dir = dir; g_sig[n].lo = lo; g_sig[n].hi = hi;
   g_sig[n].key = key; g_sig[n].tArm = TimeCurrent(); g_sig[n].state = 0;
   SigDesenha(n);
   AddLog(StringFormat("SETUP #%d %s armado (%s)", id, g_stNome[id], dir > 0 ? "COMPRA" : "VENDA"));
  }

void Emite(const int id, const int dir, const double zlo, const double zhi, const datetime key) { double a = dir * zlo, b = dir * zhi; AddSig(id, dir, MathMin(a, b), MathMax(a, b), key); }
bool ZonaLivre(const MqlRates &r[], const int iT, const int c, const double zhi) { for(int j = iT + 1; j <= c; j++) if(r[j].low <= zhi) return false; return true; }

bool Confluencia(const MqlRates &r[], const int iL, const int iT, const double zlo, const double zhi)
  {
   for(int mm = iL + 1; mm <= iT - 1; mm++)
      if(r[mm + 1].low > r[mm - 1].high && r[mm + 1].low >= zlo && r[mm - 1].high <= zhi) return true;
   for(int j = iL; j >= MathMax(0, iL - 3); j--)
      if(r[j].close < r[j].open) { if(r[j].high >= zlo && r[j].low <= zhi) return true; break; }
   return false;
  }

void DetectBull(const MqlRates &r[], const int n, const double &atr[], const int dir, const double htfLvl, const bool htfOk)
  {
   int c = n - 2; double A = atr[c]; if(A <= 0.0) return;
   int nl = ArraySize(SwL), nh = ArraySize(SwH); if(nl < 2 || nh < 2) return;
   for(int m = nl - 1; m >= MathMax(1, nl - 3); m--)
     {
      int iL = SwL[m], iP = SwL[m - 1], iH0 = -1;
      for(int q = nh - 1; q >= 0; q--) if(SwH[q] < iL) { iH0 = SwH[q]; break; }
      if(iH0 < 0) continue;
      int bos = -1;
      for(int j = iL + 1; j <= c; j++) if(r[j].close > r[iH0].high) { bos = j; break; }
      if(bos < 0) continue;
      double top = r[bos].high; int iT = bos;
      for(int j = bos; j <= c; j++) if(r[j].high > top) { top = r[j].high; iT = j; }
      double low = r[iL].low, R = top - low;
      if(R < 1.2 * A) continue;
      bool lost = false; for(int j = bos; j <= c; j++) if(r[j].low < low) { lost = true; break; }
      if(lost || c - iT > InpSetupValidade * 3) continue;

      bool lowerLow = (iL - iP <= 60 && r[iL].low < r[iP].low);
      bool sweep = lowerLow && (r[iL].close > r[iP].low || r[iL + 1].close > r[iP].low);
      datetime key = r[iL].time; double hi, lo;

      if(lowerLow)
        {
         hi = top - 0.5 * R; lo = top - 0.618 * R; if(ZonaLivre(r, iT, c, hi)) Emite(2, dir, lo, hi, key);
         hi = top - 0.618 * R; lo = top - 0.786 * R; if(ZonaLivre(r, iT, c, hi)) Emite(3, dir, lo, hi, key);
         for(int j = iL - 1; j >= MathMax(0, iL - 20); j--)
            if(r[j].close > r[j].open) { if(r[j].high < top && r[j].low > low && ZonaLivre(r, iT, c, r[j].high)) Emite(1, dir, r[j].low, r[j].high, key); break; }
        }
      if(sweep)
        {
         hi = top - 0.66 * R; lo = top - 0.76 * R; if(ZonaLivre(r, iT, c, hi) && Confluencia(r, iL, iT, lo, hi)) Emite(6, dir, lo, hi, key);
         if(htfOk && low <= htfLvl + 0.25 * A) { hi = top - 0.5 * R; lo = top - 0.618 * R; if(ZonaLivre(r, iT, c, hi)) Emite(5, dir, lo, hi, key); }
         for(int mm = iT - 1; mm >= iL + 1; mm--)
            if(r[mm + 1].low > r[mm - 1].high)
              {
               double gLo = r[mm - 1].high, gHi = r[mm + 1].low; bool tocado = false;
               for(int j = mm + 2; j <= c; j++) if(r[j].low <= gHi) { tocado = true; break; }
               if(!tocado && gHi - gLo >= 0.1 * A) Emite(4, dir, gLo, gHi, key);
               break;
              }
        }
     }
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
               double zhi = ln + 0.3 * A, zlo = ln - 0.3 * A; bool tocado = false;
               for(int q = j + 1; q <= c; q++) if(r[q].low <= zhi) { tocado = true; break; }
               if(!tocado) Emite(7, dir, zlo, zhi, r[b].time);
              }
            break;
           }
        }
     }
  }

void DetectPDR(const MqlRates &r[], const int n, const double &atr[])
  {
   int c = n - 2; double A = atr[c]; if(A <= 0.0) return;
   MqlRates d[]; ArraySetAsSeries(d, false);
   if(CopyRates(_Symbol, PERIOD_D1, 1, 1, d) != 1) return;
   double pdh = d[0].high, pdl = d[0].low, mid = (pdh + pdl) / 2.0;
   for(int b = c; b >= c - 1; b--)
     {
      if(r[b].high > pdh && r[b].close < pdh && r[c].close > mid) AddSig(8, -1, r[c].close - 0.3 * A, r[c].close + 0.3 * A, r[b].time);
      if(r[b].low < pdl && r[b].close > pdl && r[c].close < mid)  AddSig(8, 1, r[c].close - 0.3 * A, r[c].close + 0.3 * A, r[b].time);
     }
  }

void DetectMTF(const MqlRates &r[], const int n, const double &atr[])
  {
   int c = n - 2; double A = atr[c]; if(A <= 0.0) return;
   ENUM_TIMEFRAMES tt[3]; tt[0] = InpSetupTF; tt[1] = NextBaseTF(tt[0], +1); tt[2] = NextBaseTF(tt[1], +1);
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
   int per = 7; double g = 0.0, l = 0.0;
   for(int i = 1; i <= per; i++) { double ch = r[i].close - r[i - 1].close; if(ch > 0) g += ch; else l -= ch; }
   g /= per; l /= per;
   for(int i = per + 1; i <= c; i++) { double ch = r[i].close - r[i - 1].close; g = (g * (per - 1) + (ch > 0 ? ch : 0.0)) / per; l = (l * (per - 1) + (ch < 0 ? -ch : 0.0)) / per; }
   double rsi = (l == 0.0) ? 100.0 : 100.0 - 100.0 / (1.0 + g / l);
   if(up == 3 && rsi <= 30.0) AddSig(10, 1, r[c].close - 0.3 * A, r[c].close + 0.3 * A, r[c].time);
   if(dn == 3 && rsi >= 70.0) AddSig(10, -1, r[c].close - 0.3 * A, r[c].close + 0.3 * A, r[c].time);
  }

void DetectACC(const MqlRates &r[], const int n, const double &atr[])
  {
   int c = n - 2; double A = atr[c]; if(A <= 0.0) return;
   int i1 = c - 3, i0 = MathMax(1, i1 - 120); if(i1 - i0 < 40) return;
   double mx = -DBL_MAX, mn = DBL_MAX;
   for(int i = i0; i <= i1; i++) { mx = MathMax(mx, r[i].high); mn = MathMin(mn, r[i].low); }
   int NB = 30; double step = (mx - mn) / NB; if(step <= 0.0) return;
   double vb[]; ArrayResize(vb, NB); ArrayInitialize(vb, 0.0); double vsum = 0.0;
   for(int i = i0; i <= i1; i++)
     {
      int b1 = MathMax(0, MathMin(NB - 1, (int)MathFloor((r[i].low - mn) / step)));
      int b2 = MathMax(0, MathMin(NB - 1, (int)MathFloor((r[i].high - mn) / step)));
      double v = (double)r[i].tick_volume / (double)(b2 - b1 + 1);
      for(int b = b1; b <= b2; b++) vb[b] += v;
      vsum += (double)r[i].tick_volume;
     }
   int poc = ArrayMaximum(vb); double tot = 0.0; for(int b = 0; b < NB; b++) tot += vb[b];
   int ivl = poc, ivh = poc; double acc = vb[poc];
   while(acc < 0.7 * tot && (ivl > 0 || ivh < NB - 1))
     {
      double dnV = (ivl > 0) ? vb[ivl - 1] : -1.0, upV = (ivh < NB - 1) ? vb[ivh + 1] : -1.0;
      if(upV >= dnV) { ivh++; acc += vb[ivh]; } else { ivl--; acc += vb[ivl]; }
     }
   double vah = mn + (ivh + 1) * step, val = mn + ivl * step, avgV = vsum / (double)(i1 - i0 + 1);
   double c0 = r[c - 2].close, c1 = r[c - 1].close, c2 = r[c].close;
   double v1 = (double)r[c - 1].tick_volume, v2 = (double)r[c].tick_volume;
   if(c0 <= vah && c1 > vah && c2 > vah && (v1 + v2) >= 1.6 * avgV) AddSig(9, 1, vah - 0.3 * A, vah + 0.2 * A, r[c].time);
   if(c0 >= val && c1 < val && c2 < val && (v1 + v2) >= 1.6 * avgV) AddSig(9, -1, val - 0.2 * A, val + 0.3 * A, r[c].time);
   if(c0 <= vah && c1 > vah && c2 <= vah && v1 < 0.8 * avgV)         AddSig(9, -1, vah - 0.3 * A, vah, r[c].time);
   if(c0 >= val && c1 < val && c2 >= val && v1 < 0.8 * avgV)         AddSig(9, 1, val, val + 0.3 * A, r[c].time);
  }

void DetectarSetups()
  {
   if(!g_stAtivo) return;
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, InpSetupTF, 0, 300, r); if(n < 80) return;
   double atr[]; BuildATR(r, n, atr, 14);
   int k = MathMax(1, MathMin(5, InpSwingK));
   ENUM_TIMEFRAMES th = NextBaseTF(InpSetupTF, +1);
   MqlRates hr[]; ArraySetAsSeries(hr, false);
   int nh = CopyRates(_Symbol, th, 1, 24, hr);
   bool hOk = (nh >= 10 && th != InpSetupTF);
   double hMax = -DBL_MAX, hMin = DBL_MAX;
   if(hOk) for(int i = 0; i < nh; i++) { hMax = MathMax(hMax, hr[i].high); hMin = MathMin(hMin, hr[i].low); }
   FindSwings(r, n, k); DetectBull(r, n, atr, +1, hOk ? hMin : 0.0, hOk);
   MqlRates mr[]; ArrayResize(mr, n);
   for(int i = 0; i < n; i++) { mr[i] = r[i]; mr[i].high = -r[i].low; mr[i].low = -r[i].high; mr[i].open = -r[i].open; mr[i].close = -r[i].close; }
   FindSwings(mr, n, k); DetectBull(mr, n, atr, -1, hOk ? -hMax : 0.0, hOk);
   DetectPDR(r, n, atr); DetectMTF(r, n, atr); DetectACC(r, n, atr);
  }

void MarcaDisparo(const int id, const int dir)
  {
   g_stMarks++;
   string nm = P + "TG" + IntegerToString(g_stMarks);
   ObjectCreate(0, nm, OBJ_TEXT, 0, TimeCurrent(), SymbolInfoDouble(_Symbol, SYMBOL_BID));
   ObjectSetString(0, nm, OBJPROP_TEXT, StringFormat("%s #%d", dir > 0 ? "^" : "v", id));
   ObjectSetString(0, nm, OBJPROP_FONT, "Segoe UI Bold"); ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 12);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, dir > 0 ? clrLime : clrRed);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, dir > 0 ? ANCHOR_UPPER : ANCHOR_LOWER);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   if(g_stMarks > 60) ObjectDelete(0, P + "TG" + IntegerToString(g_stMarks - 60));
  }

int SetupNet()
  {
   int net = 0; datetime now = TimeCurrent();
   int vsec = PeriodSeconds(InpSetupTF) * MathMax(2, InpSetupValidade);
   for(int i = 0; i < ArraySize(g_sig); i++)
      if((g_sig[i].state == 0 || g_sig[i].state == 1) && now - g_sig[i].tArm <= vsec) net += g_sig[i].dir;
   return (net > 0) ? 1 : ((net < 0) ? -1 : 0);
  }

//--- MATRIZ PONDERADA V18 (0 A 100%) --------------------------------
void CalcMatrizV18()
  {
   g_vN = 0; g_vBuy = 0; g_vSell = 0;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double e20[], e50[], e200[], eh1[], eh4[];
   ArraySetAsSeries(e20, true); ArraySetAsSeries(e50, true); ArraySetAsSeries(e200, true);
   ArraySetAsSeries(eh1, true); ArraySetAsSeries(eh4, true);
   CopyBuffer(hEMA20, 0, 0, 2, e20); CopyBuffer(hEMA50, 0, 0, 2, e50); CopyBuffer(hEMA200, 0, 0, 2, e200);
   CopyBuffer(hEMA_H1, 0, 0, 2, eh1); CopyBuffer(hEMA_H4, 0, 0, 2, eh4);

   double totPeso = 0.0, sumBuy = 0.0, sumSell = 0.0;
   int pesos[10] = {InpPeso01_Boneca, InpPeso02_EMAs, InpPeso03_RadarMTF, InpPeso04_PressaoVol, InpPeso05_AntiInerc,
                    InpPeso06_UTBot, InpPeso07_FVG_SMC, InpPeso08_StopAIMA, InpPeso09_Micro10s, InpPeso10_Setups};
   string nomes[10] = {"01. Boneca Russa", "02. EMAs 20/50/200", "03. Radar MTF", "04. Pressao Vol %", "05. Anti-Inercia",
                       "06. UT Bot HA", "07. S/R & FVG", "08. Stop AI_MA", "09. Micro 10s HFT", "10. Setups/Felipe"};

   for(int i = 0; i < 10; i++)
     {
      int w = MathMax(0, MathMin(20, pesos[i]));
      double bp = 0.0, sp = 0.0; int dir = 0; string st = "--";

      if(i == 0)
        {
         double o = iOpen(_Symbol, g_F[2].tf, 0), c = iClose(_Symbol, g_F[2].tf, 0);
         if(c >= o) { bp = w; dir = 1; st = "ALTA"; } else { sp = w; dir = -1; st = "BAIXA"; }
        }
      else if(i == 1)
        {
         if(ArraySize(e20) > 0 && ArraySize(e50) > 0)
           {
            if(bid > e20[0] && e20[0] > e50[0])      { bp = w; dir = 1; st = "ALTA"; }
            else if(bid < e20[0] && e20[0] < e50[0]) { sp = w; dir = -1; st = "BAIXA"; }
            else { bp = w * 0.4; sp = w * 0.4; dir = 0; st = "CRUZ."; }
           }
        }
      else if(i == 2)
        {
         int bull = (g_bias > 0 ? 3 : (g_bias < 0 ? 1 : 2));
         if(ArraySize(eh1) > 0 && bid > eh1[0]) bull++;
         if(ArraySize(eh4) > 0 && bid > eh4[0]) bull++;
         bp = w * (bull / 5.0); sp = w * ((5 - bull) / 5.0);
         dir = (bull >= 3) ? 1 : ((bull <= 2) ? -1 : 0);
         st = IntegerToString(bull) + "/5";
        }
      else if(i == 3)
        {
         bp = (g_fC >= 55.0) ? w : w * (g_fC / 100.0);
         sp = (g_fV >= 55.0) ? w : w * (g_fV / 100.0);
         dir = (g_fC >= 55.0) ? 1 : ((g_fV >= 55.0) ? -1 : 0);
         st = StringFormat("C%.0f%%", g_fC);
        }
      else if(i == 4)
        {
         bool ok = (g_cls != "INERCIA / COMPRESSAO");
         if(ok) { bp = w; sp = w; st = "ATIVO"; } else { dir = 0; st = "INERCIA"; }
        }
      else if(i == 5)
        {
         if(!g_UseUT) { w = 0; st = "OFF"; }
         else if(g_utPos > 0) { bp = w; dir = 1; st = "COMPRA"; }
         else if(g_utPos < 0) { sp = w; dir = -1; st = "VENDA"; }
        }
      else if(i == 6)
        {
         if(!g_UseSR) { w = 0; st = "OFF"; }
         else
           {
            int sr = 0; double atr = (g_atrNow > 0) ? g_atrNow : _Point * 10;
            for(int z = 0; z < g_srN; z++) if(MathAbs(bid - g_srC[z]) <= g_srHW[z] + 0.5 * atr) sr += g_srSup[z] ? 1 : -1;
            if(sr > 0) { bp = w; dir = 1; st = "SUPORTE"; }
            else if(sr < 0) { sp = w; dir = -1; st = "RESIST."; }
            else { bp = w * 0.5; sp = w * 0.5; st = "LIVRE"; }
           }
        }
      else if(i == 7)
        {
         if(!g_UseMAStop) { w = 0; st = "OFF"; }
         else if(g_aimaDir > 0) { bp = w; dir = 1; st = "ACIMA"; }
         else { sp = w; dir = -1; st = "ABAIXO"; }
        }
      else if(i == 8)
        {
         if(!g_UseHFT) { w = 0; st = "OFF"; }
         else
           {
            int rj = (g10n > 2 && g10bd[g10n - 1] != 0) ? g10bd[g10n - 1] : g_10sDir;
            if(rj > 0) { bp = w; dir = 1; st = "10s ALTA"; }
            else if(rj < 0) { sp = w; dir = -1; st = "10s BAIXA"; }
           }
        }
      else if(i == 9)
        {
         int snet = g_FelipeMode ? (g_FelipeBuy ? 1 : (g_FelipeSell ? -1 : 0)) : SetupNet();
         if(snet > 0) { bp = w; dir = 1; st = "COMPRA"; }
         else if(snet < 0) { sp = w; dir = -1; st = "VENDA"; }
         else { bp = w * 0.5; sp = w * 0.5; st = "NEUTRO"; }
        }

      g_vNome[g_vN] = nomes[i]; g_vVal[g_vN] = dir; g_vPeso[g_vN] = w; g_vStatus[g_vN] = st; g_vN++;
      if(dir > 0) g_vBuy++; else if(dir < 0) g_vSell++;
      if(w > 0) { totPeso += w; sumBuy += bp; sumSell += sp; }
     }

   g_BuyScore  = (totPeso > 0.0) ? (sumBuy / totPeso) * 100.0 : 0.0;
   g_SellScore = (totPeso > 0.0) ? (sumSell / totPeso) * 100.0 : 0.0;

   g_vDecisao = "AGUARDA";
   if(g_BuyScore >= InpMinScoreOperate && g_BuyScore > g_SellScore) g_vDecisao = "COMPRA";
   else if(g_SellScore >= InpMinScoreOperate && g_SellScore > g_BuyScore) g_vDecisao = "VENDA";
  }

//--- PROTECAO PROPORCIONAL DA BANCA & EXECUCAO DE ORDENS --------------
double LimiteBancaUSD(const double pct)
  {
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   if(bal <= 0.0) bal = AccountInfoDouble(ACCOUNT_EQUITY);
   return MathMax(0.50, bal * (ClampVal(pct, 1.0, 100.0) / 100.0));
  }

bool MargemExcedida()
  {
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   if(bal <= 0.0) return true;
   double limiteUSD = LimiteBancaUSD(InpPctBancaLiberada);
   double margemUsada = AccountInfoDouble(ACCOUNT_MARGIN);
   double flutuante = LucroEA();
   if(margemUsada >= limiteUSD) return true;
   if(flutuante < 0.0 && MathAbs(flutuante) >= limiteUSD) return true;
   return false;
  }

void DesenharSetaEntrada(const bool buy, const double preco, const string txt)
  {
   string nm = P + "ENT_" + IntegerToString(GetTickCount());
   ObjectCreate(0, nm, OBJ_ARROW_BUY, 0, TimeCurrent(), preco);
   if(!buy) { ObjectDelete(0, nm); ObjectCreate(0, nm, OBJ_ARROW_SELL, 0, TimeCurrent(), preco); }
   ObjectSetInteger(0, nm, OBJPROP_COLOR, buy ? clrLime : clrRed);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, nm, OBJPROP_BACK, false);
   ObjectSetInteger(0, nm, OBJPROP_ZORDER, 150);
   ObjectSetString(0, nm, OBJPROP_TOOLTIP, txt);
  }

bool CalcSLTP(const bool buy, const double entry, const double lot, double &sl, double &tp)
  {
   if(!LicencaOk()) return false;
   if(MargemExcedida()) return false;

   double stopLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;

   double alvoDin = (InpPctAlvoPorOrdem > 0.0) ? LimiteBancaUSD(InpPctAlvoPorOrdem) : g_AlvoUSD;
   double stopDin = (InpPctRiscoPorOrdem > 0.0) ? LimiteBancaUSD(InpPctRiscoPorOrdem) : InpStopUSD;

   if(InpPctBancaLiberada > 0.0)
      stopDin = MathMin(stopDin, LimiteBancaUSD(InpPctBancaLiberada));

   double tpD = DistMoney(lot, alvoDin), slD = DistMoney(lot, stopDin);
   if(tpD <= 0 || slD <= 0) return false;

   if(g_SmartSL)
     {
      double lvl = 0, c1 = g_trail, c2 = g_aimaStop;
      if(buy) { if(c1 > 0 && c1 < entry) lvl = c1; if(c2 > 0 && c2 < entry && c2 > lvl) lvl = c2; }
      else    { if(c1 > entry) lvl = c1; if(c2 > entry && (lvl == 0 || c2 < lvl)) lvl = c2; }
      if(lvl > 0)
        {
         double d = MathAbs(entry - lvl) + g_atrNow * 0.1;
         double minD = DistMoney(lot, (InpPctRiscoPorOrdem > 0.0) ? stopDin * 0.6 : InpStopMinUSD);
         double maxD = DistMoney(lot, (InpPctRiscoPorOrdem > 0.0) ? stopDin : InpStopMaxUSD);
         slD = MathMax(minD, MathMin(maxD, d));
        }
     }

   if(g_FelipeMode && ((buy && g_FelipeBuy) || (!buy && g_FelipeSell)) && g_FelipeSL > 0 && g_FelipeTP > 0)
     {
      sl = g_FelipeSL; tp = g_FelipeTP;
      if(MathAbs(entry - sl) > slD)
         sl = NormalizeDouble(buy ? entry - slD : entry + slD, _Digits);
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
   if(MargemExcedida())
     {
      AddLog(StringFormat("BLOQUEADO: Limite %.0f%% da banca atingido", InpPctBancaLiberada));
      return false;
     }
   double entry = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID), sl, tp;
   if(!CalcSLTP(buy, entry, lot, sl, tp)) return false;
   bool ok = buy ? trade.Buy(lot, _Symbol, 0, sl, tp, cmt) : trade.Sell(lot, _Symbol, 0, sl, tp, cmt);
   if(ok) DesenharSetaEntrada(buy, entry, cmt);
   return ok;
  }

void GridPendentes(const bool buy)
  {
   if(MargemExcedida()) return;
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

void FecharTudo() { for(int i = PositionsTotal() - 1; i >= 0; i--) { ulong tk = PositionGetTicket(i); if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic) trade.PositionClose(tk); } }
void CancelarPendentes() { for(int i = OrdersTotal() - 1; i >= 0; i--) { ulong tk = OrderGetTicket(i); if(tk > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && (ulong)OrderGetInteger(ORDER_MAGIC) == InpMagic) trade.OrderDelete(tk); } }

int ContarPosicoes()
  {
   int c = 0;
   for(int i = 0; i < PositionsTotal(); i++) { ulong tk = PositionGetTicket(i); if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic) c++; }
   return c;
  }

double LucroEA()
  {
   double total = 0.0;
   for(int i = 0; i < PositionsTotal(); i++) { ulong tk = PositionGetTicket(i); if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic) total += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP); }
   return total;
  }

void ChecarSetups()
  {
   if(!g_stAtivo || MargemExcedida()) return;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID); if(bid <= 0.0) return;
   datetime now = TimeCurrent(); int vsec = PeriodSeconds(InpSetupTF) * MathMax(2, InpSetupValidade);
   for(int i = ArraySize(g_sig) - 1; i >= 0; i--)
     {
      if(g_sig[i].state != 0) { if(now - g_sig[i].tArm > vsec * 3) RemoveSig(i); continue; }
      int id = g_sig[i].id, dir = g_sig[i].dir; double h = g_sig[i].hi - g_sig[i].lo;
      if(now - g_sig[i].tArm > vsec) { g_sig[i].state = 2; ObjectSetInteger(0, SigObj(i, "ZR"), OBJPROP_COLOR, clrDimGray); continue; }
      bool broke = (dir > 0) ? (bid < g_sig[i].lo - 0.5 * h) : (bid > g_sig[i].hi + 0.5 * h);
      if(broke) { g_sig[i].state = 3; ObjectSetInteger(0, SigObj(i, "ZR"), OBJPROP_COLOR, clrDimGray); continue; }
      bool touch = (dir > 0) ? (bid <= g_sig[i].hi && bid >= g_sig[i].lo - 0.5 * h) : (bid >= g_sig[i].lo && bid <= g_sig[i].hi + 0.5 * h);
      if(!touch) continue;

      g_sig[i].state = 1; g_stCount[id]++; MarcaDisparo(id, dir);
      AddLog(StringFormat("SETUP #%d %s DISPAROU (%s)", id, g_stCod[id], dir > 0 ? "COMPRA" : "VENDA"));
      int posAtual = ContarPosicoes();
      bool votoOk = (InpSetupVotoMin <= 0) || ((dir > 0 ? g_vBuy : g_vSell) >= InpSetupVotoMin);
      bool spreadOk = (InpMaxSpread <= 0) || (SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) <= InpMaxSpread);
      if(g_stEntra && g_AutoTrade && g_RbOn[RB_SETUP] && AgendaPermitida() && LicencaOk() && votoOk && spreadOk && posAtual < InpMaxPos)
        {
         int nOrd = MathMax(1, MathMin(InpMaxPos - posAtual, g_stOrdens)), ok = 0;
         for(int q = 1; q <= nOrd; q++) if(EnviarMercado(dir > 0, NormLot(g_Lote), StringFormat("SETUP %d", id))) ok++;
         if(ok > 0) AddLog(StringFormat("ENTRADA #%d %s x%d", id, dir > 0 ? "COMPRA" : "VENDA", ok));
        }
     }
  }

void ProtegerMetaManual()
  {
   if(ContarPosicoes() == 0) { g_MetaAtingida = false; g_PicoLucroUSD = 0.0; return; }
   double meta = MathMax(0.01, InpMetaDisparoUSD), recuo = MathMax(0.01, InpTravaLucroUSD), lucro = LucroEA();
   double perdaMaxDin = (InpPctBancaLiberada > 0.0) ? LimiteBancaUSD(InpPctBancaLiberada) : InpPerdaMaxUSD;

   if(perdaMaxDin > 0.0 && lucro <= -perdaMaxDin)
     {
      FecharTudo(); CancelarPendentes(); g_lastTradeBar = iTime(_Symbol, _Period, 0); g_MetaAtingida = false; g_PicoLucroUSD = 0.0;
      AddLog(StringFormat("LIMITE BANCA (%.0f%% / $%.2f) -> ZEROU TUDO", InpPctBancaLiberada, perdaMaxDin)); return;
     }
   if(lucro > g_PicoLucroUSD) g_PicoLucroUSD = lucro;
   if(!g_MetaAtingida && lucro >= meta) { g_MetaAtingida = true; CancelarPendentes(); AddLog(StringFormat("META %.2f ARMADA (trava)", lucro)); }
   if(!g_MetaAtingida) return;
   double piso = InpDeixarLucroCorrer ? MathMax(meta, g_PicoLucroUSD - recuo) : meta;
   if(lucro < piso) { FecharTudo(); CancelarPendentes(); AddLog(StringFormat("TRAVA: fechou com %.2f (pico %.2f)", lucro, g_PicoLucroUSD)); g_MetaAtingida = false; g_PicoLucroUSD = 0.0; }
  }

void DisparoManual(const bool buy, const int quantidade)
  {
   if(MargemExcedida()) { AddLog("DISPARO BLOQUEADO: Limite % banca"); return; }
   int n = MathMax(1, MathMin(20, quantidade)); double lot = NormLot(g_Lote);
   for(int k = 1; k <= n; k++) if(!EnviarMercado(buy, lot, "HFT DISPARO " + IntegerToString(k))) break;
   AddLog(StringFormat("DISPARO %s x%d", buy ? "BUY" : "SELL", n));
  }

void Automacao()
  {
   if(!g_AutoTrade) { g_StatusAuto = "AUTO DESLIGADO"; g_RobotStatus = "MANUAL"; return; }
   if(!LicencaOk()) { g_StatusAuto = "LICENCA EXPIRADA"; g_RobotStatus = "LICENCA EXPIRADA"; return; }
   if(!AgendaPermitida()) { g_StatusAuto = "FORA DA AGENDA"; g_RobotStatus = "FORA DO HORARIO"; return; }
   if(MargemExcedida()) { g_StatusAuto = StringFormat("LIMITE %.0f%% BANCA", InpPctBancaLiberada); g_RobotStatus = "BANCA PROTEGIDA"; return; }

   int robo = g_FelipeMode ? RB_FELIPE : RB_AUTO;
   if(!g_RbOn[robo]) { g_StatusAuto = "ROBO " + g_rbNome[robo] + " OFF"; g_RobotStatus = "ROBO DESABILITADO"; return; }
   int posAtual = ContarPosicoes();
   if(posAtual >= InpMaxPos) { g_StatusAuto = StringFormat("MAX POS (%d/%d)", posAtual, InpMaxPos); g_RobotStatus = "LIMITE DE POSICOES"; return; }

   datetime bar = iTime(_Symbol, _Period, 0);
   if(bar == g_lastTradeBar) { g_StatusAuto = "AGUARDANDO PROX. CANDLE"; g_RobotStatus = "COOLDOWN DO CANDLE"; return; }

   bool bt = (g_vDecisao == "COMPRA");
   bool st = (g_vDecisao == "VENDA");
   if(!bt && !st) { g_StatusAuto = StringFormat("SCORE < %.0f%%", InpMinScoreOperate); g_RobotStatus = "AGUARDANDO SCORE"; return; }
   if(g_FelipeMode && ((!g_FelipeBuy && bt) || (!g_FelipeSell && st))) { g_StatusAuto = "FELIPE: SEM ZONA"; g_RobotStatus = "FELIPE AGUARDANDO"; return; }
   if(InpExigirFiltroTend && ((bt && g_bias < 0) || (st && g_bias > 0))) { g_StatusAuto = "CONTRA VIES MTF"; g_RobotStatus = "BLOQUEADO VIES"; return; }
   if(g_cvol < InpVolMin) { g_StatusAuto = "VOL BAIXO"; g_RobotStatus = "BLOQUEADO VOL"; return; }
   if(InpMaxSpread > 0 && SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > InpMaxSpread) { g_StatusAuto = "SPREAD ALTO"; g_RobotStatus = "BLOQUEADO SPREAD"; return; }

   int n = InpEvitarRajadaAuto ? 1 : MathMax(1, MathMin(InpMaxPos - posAtual, g_RajadaAuto));
   string pref = g_FelipeMode ? "FELIPE " : "AUTO ";
   bool ok = false;
   if(bt)
     {
      for(int k = 1; k <= n; k++) if(EnviarMercado(true, NormLot(g_Lote), pref + "COMPRA " + IntegerToString(k))) ok = true;
      if(ok) { g_lastTradeBar = bar; g_StatusAuto = StringFormat("COMPRA (%.0f%%)", g_BuyScore); g_RobotStatus = "OPERANDO COMPRA"; AddLog(StringFormat("%sCOMPRA x%d (Score %.1f%%)", pref, n, g_BuyScore)); }
     }
   else if(st)
     {
      for(int k = 1; k <= n; k++) if(EnviarMercado(false, NormLot(g_Lote), pref + "VENDA " + IntegerToString(k))) ok = true;
      if(ok) { g_lastTradeBar = bar; g_StatusAuto = StringFormat("VENDA (%.0f%%)", g_SellScore); g_RobotStatus = "OPERANDO VENDA"; AddLog(StringFormat("%sVENDA x%d (Score %.1f%%)", pref, n, g_SellScore)); }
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
   for(int i = 0; i < PositionsTotal(); i++) { ulong tk = PositionGetTicket(i); if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic) { tipo = (int)PositionGetInteger(POSITION_TYPE); break; } }
   if(tipo < 0) return;
   FecharTudo(); EnviarMercado(tipo != POSITION_TYPE_BUY, NormLot(g_Lote), "REVERSAO"); AddLog("REVERSAO de posicao");
  }

//--- V25: area util em PIXELS (offset X/Y do topo + margem direita livre p/ precos)
void CalcArea(double &ml, double &mt, double &aw, double &ah)
  {
   ml = (double)MathMax(0, InpOffXPx);
   mt = (double)MathMax(0, InpOffYPx);
   double mr = (double)MathMax(10, InpMargemDirPx);
   double mb = ClampVal(InpMargemBasePct, 0.0, 20.0) / 100.0 * (double)g_H;
   aw = MathMax(200.0, (double)g_W - ml - mr);
   ah = MathMax(150.0, (double)g_H - mt - mb);
  }

//--- GEOMETRIA & CANVAS FLEXIVEL (SEM QUADRO INFERIOR, MARGEM DIREITA LIVRE) ---
bool Geometria()
  {
   int W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS), H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(W < 400 || H < 300) return false;
   g_W = W; g_H = H;
   double ml = 0, mt = 0, aw = 0, ah = 0;
   CalcArea(ml, mt, aw, ah);
   // mr/mt/mb/aw/ah calculados em CalcArea() com offsets em pixels
   //-- mt
   //-- mb
   //-- aw/ah
   if(!g_layoutReady)
     {
      g_layX[0] = InpA_X;   g_layY[0] = InpA_Y;   g_layW[0] = InpA_W;   g_layH[0] = InpA_H;
      g_layX[1] = InpB_X;   g_layY[1] = InpB_Y;   g_layW[1] = InpB_W;   g_layH[1] = InpB_H;
      g_layX[2] = InpC_X;   g_layY[2] = InpC_Y;   g_layW[2] = InpC_W;   g_layH[2] = InpC_H;
      g_layX[3] = InpD_X;   g_layY[3] = InpD_Y;   g_layW[3] = InpD_W;   g_layH[3] = InpD_H;
      g_layX[4] = InpBar_X; g_layY[4] = InpBar_Y; g_layW[4] = InpBar_W; g_layH[4] = InpBar_H;
      g_layX[5] = InpCen_X; g_layY[5] = InpCen_Y; g_layW[5] = InpCen_W; g_layH[5] = InpCen_H;
   g_layX[6] = InpOperX; g_layY[6] = InpOperY; g_layW[6] = InpOperW; g_layH[6] = InpOperH;
      g_layX[6] = InpOperX; g_layY[6] = InpOperY; g_layW[6] = InpOperW; g_layH[6] = InpOperH;
      g_layoutReady = true;
     }
   for(int p = 0; p < NPAN; p++)
     {
      double xx = ClampVal(g_layX[p], 0.0, 99.0), yy = ClampVal(g_layY[p], 0.0, 99.0);
      double ww = ClampVal(g_layW[p], 5.0, 100.0 - xx), hh = ClampVal(g_layH[p], 3.0, 100.0 - yy);
      g_px[p] = (int)MathRound(ml + aw * xx / 100.0); g_py[p] = (int)MathRound(mt + ah * yy / 100.0);
      g_pw[p] = MathMax(60, (int)MathRound(aw * ww / 100.0)); g_ph[p] = MathMax(28, (int)MathRound(ah * hh / 100.0));
     }
   return true;
  }

bool EnsureCanvas(const int p)
  {
   string nm = P + "CV" + IntegerToString(p);
   if(!g_cvOk[p])
     {
      if(!g_cv[p].CreateBitmapLabel(0, 0, nm, g_px[p], g_py[p], g_pw[p], g_ph[p], COLOR_FORMAT_ARGB_NORMALIZE)) return false;
      g_cvOk[p] = true; ObjectSetInteger(0, nm, OBJPROP_BACK, false); ObjectSetInteger(0, nm, OBJPROP_ZORDER, 0); ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
     }
   else
     {
      if(g_cv[p].Width() != g_pw[p] || g_cv[p].Height() != g_ph[p]) g_cv[p].Resize(g_pw[p], g_ph[p]);
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, g_px[p]); ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, g_py[p]);
     }
   return true;
  }

void CriarAlcas()
  {
   for(int p = 0; p < NPAN; p++)
     {
      bool visAlca = g_ShowPanels && !(p == 4 && !g_ShowQuadroInf) && !(p == 5 && !g_ShowCen) && !(p == 6 && !g_ShowOper);
      string mv = P + "MOVE" + IntegerToString(p), sz = P + "SIZE" + IntegerToString(p);
      if(ObjectFind(0, mv) < 0) ObjectCreate(0, mv, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      if(ObjectFind(0, sz) < 0) ObjectCreate(0, sz, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      for(int k = 0; k < 2; k++)
        {
         string o = (k == 0 ? mv : sz);
         ObjectSetInteger(0, o, OBJPROP_XSIZE, k == 0 ? 42 : 12); ObjectSetInteger(0, o, OBJPROP_YSIZE, k == 0 ? 8 : 12);
         ObjectSetInteger(0, o, OBJPROP_BGCOLOR, k == 0 ? C'90,120,160' : C'230,170,35'); ObjectSetInteger(0, o, OBJPROP_BORDER_COLOR, clrWhite);
         ObjectSetInteger(0, o, OBJPROP_BACK, false); ObjectSetInteger(0, o, OBJPROP_SELECTABLE, true); ObjectSetInteger(0, o, OBJPROP_SELECTED, false); ObjectSetInteger(0, o, OBJPROP_ZORDER, 120);
        }
      ObjectSetInteger(0, mv, OBJPROP_XDISTANCE, g_px[p] + 3); ObjectSetInteger(0, mv, OBJPROP_YDISTANCE, g_py[p] + 2);
      ObjectSetInteger(0, sz, OBJPROP_XDISTANCE, g_px[p] + g_pw[p] - 13); ObjectSetInteger(0, sz, OBJPROP_YDISTANCE, g_py[p] + g_ph[p] - 13);
      ObjectSetInteger(0, mv, OBJPROP_TIMEFRAMES, visAlca ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
      ObjectSetInteger(0, sz, OBJPROP_TIMEFRAMES, visAlca ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
     }
  }

void AtualizarAlcaArrastada(const string obj)
  {
   int p = -1; bool mover = false;
   if(StringFind(obj, P + "MOVE") == 0) { p = (int)StringToInteger(StringSubstr(obj, StringLen(P + "MOVE"))); mover = true; }
   else if(StringFind(obj, P + "SIZE") == 0) p = (int)StringToInteger(StringSubstr(obj, StringLen(P + "SIZE")));
   if(p < 0 || p >= NPAN || !Geometria()) return;
   double ml = 0, mt = 0, aw = 0, ah = 0; CalcArea(ml, mt, aw, ah);
   //-- aw via CalcArea
   //-- ah via CalcArea
   int x = (int)ObjectGetInteger(0, obj, OBJPROP_XDISTANCE), y = (int)ObjectGetInteger(0, obj, OBJPROP_YDISTANCE);
   if(mover) { g_layX[p] = ClampVal((x - ml) / aw * 100.0, 0.0, 94.0); g_layY[p] = ClampVal((y - mt) / ah * 100.0, 0.0, 94.0); }
   else      { g_layW[p] = ClampVal((x + 12 - g_px[p]) / aw * 100.0, 5.0, 100.0 - g_layX[p]); g_layH[p] = ClampVal((y + 12 - g_py[p]) / ah * 100.0, 3.0, 100.0 - g_layY[p]); }
   Refresh();
  }

//--- V26: tema claro opcional (fundos mais claros sem perder contraste)
color Claro(const color c)
  {
   if(!g_TemaClaro) return c;
   int r = (int)(c & 0xFF), g = (int)((c >> 8) & 0xFF), b = (int)((c >> 16) & 0xFF);
   r = (int)(r + (255 - r) * 0.88); g = (int)(g + (255 - g) * 0.88); b = (int)(b + (255 - b) * 0.88);
   return (color)(r | (g << 8) | (b << 16));
  }

color CorGrade() { return g_TemaClaro ? C'195,200,208' : C'34,42,56'; }

color TemaCor(const color c)
  {
   if(!g_TemaClaro) return c;
   if(c == clrWhite || c == clrWhiteSmoke) return C'18,22,30';
   if(c == clrSilver || c == clrGray)     return C'70,76,86';
   if(c == clrLime)                       return C'0,110,60';
   if(c == clrGold)                       return C'150,105,0';
   if(c == clrCyan)                       return C'0,105,130';
   if(c == clrOrange)                     return C'190,110,0';
   if(c == clrDeepSkyBlue)                return C'0,90,160';
   if(c == clrTomato)                     return C'170,50,40';
   return c;
  }

void Txt(CCanvas &cv, const int x, const int y, const string s, const color c, const int fs, const bool bold = false, const uchar a = 255) { cv.FontSet("Segoe UI", fs, bold ? FW_BOLD : FW_NORMAL); cv.TextOut(x, y, s, ColorToARGB(TemaCor(c), a)); }
void BoxP(CCanvas &cv, const int x1, const int y1, const int x2, const int y2) { uchar bgA = (g_BgIdx == 0) ? 245 : ((g_BgIdx == 1) ? 255 : 175); color bgC = g_TemaClaro ? C'214,220,229' : ((g_BgIdx == 1) ? clrBlack : C'16,22,32'); cv.FillRectangle(x1, y1, x2, y2, ColorToARGB(bgC, bgA)); if(g_Contorno) cv.Rectangle(x1, y1, x2, y2, ColorToARGB(InpCorBorda, 255)); }
void FundoPainel(CCanvas &cv, const int w, const int h, const color fundo) { cv.Erase(ColorToARGB(Claro(fundo), 255)); if(g_Contorno) cv.Rectangle(0, 0, w - 1, h - 1, ColorToARGB(InpCorBorda, 255)); }
color PalUp(const int pal, const int k) { return g_palUp[pal % 3][k % 4]; }
color PalDn(const int pal, const int k) { return g_palDn[pal % 3][k % 4]; }

void DrawCandleF(CCanvas &cv, const int x1, const int x2, const double o, const double hi, const double lo, const double c, const double pMax, const double pMin, const int topY, const int botY, const color cu, const color cd, const bool fill, const int esp, const bool pavio, const uchar opac)
  {
   if(x2 < x1) return;
   bool up = (c >= o); color col = up ? cu : cd; uint cl = ColorToARGB(col, 255), cb = ColorToARGB(col, opac);
   int yO = PrecoY(o, pMax, pMin, topY, botY), yC = PrecoY(c, pMax, pMin, topY, botY), yH = PrecoY(hi, pMax, pMin, topY, botY), yL = PrecoY(lo, pMax, pMin, topY, botY);
   int yT = MathMin(yO, yC), yB = MathMax(yO, yC); if(yB - yT < 2) yB = yT + 2;
   if(x2 - x1 < 2) { cv.LineVertical(x1, yH, yL, cl); return; }
   if(pavio) { int xm = (x1 + x2) / 2; if(fill) cv.LineVertical(xm, yH, yL, cl); else { if(yH < yT) cv.LineVertical(xm, yH, yT, cl); if(yL > yB) cv.LineVertical(xm, yB, yL, cl); } }
   if(fill) { cv.FillRectangle(x1, yT, x2, yB, cb); cv.Rectangle(x1, yT, x2, yB, ColorToARGB(clrBlack, 160)); }
   else { for(int b = 0; b < esp; b++) if(x1 + b < x2 - b && yT + b < yB - b) cv.Rectangle(x1 + b, yT + b, x2 - b, yB - b, cl); }
  }

void DrawS10Layer(CCanvas &cv, const datetime tI, const datetime tF, const int secM, const int xs, const int xe, const double pMax, const double pMin, const int topY, const int botY, const bool fill, const color cu, const color cd, const bool pavio, const uchar opac)
  {
   if(secM > 900) return;
   double pps = (double)(xe - xs) / (double)secM; if(pps * 10.0 < 2.0) return;
   MqlTick tk[]; int tot = CopyTicksRange(_Symbol, tk, COPY_TICKS_INFO, (ulong)tI * 1000, (ulong)tF * 1000);
   if(tot <= 0 || tot > 30000) return;
   int i = 0;
   while(i < tot)
     {
      long b = ((long)tk[i].time / 10) * 10; double o = tk[i].bid, h = o, l = o, c = o;
      while(i < tot && ((long)tk[i].time / 10) * 10 == b) { double pr = tk[i].bid; if(pr > 0) { if(o <= 0) { o = h = l = c = pr; } if(pr > h) h = pr; if(pr < l) l = pr; c = pr; } i++; }
      int sb = (int)(b - (long)tI);
      if(o > 0 && sb >= 0 && sb < secM) { int bx1 = xs + (int)MathRound(sb * pps), bx2 = xs + (int)MathRound((sb + 10) * pps) - 1; if(bx2 >= bx1) DrawCandleF(cv, bx1, bx2, o, h, l, c, pMax, pMin, topY, botY, cu, cd, fill, 1, pavio, opac); }
     }
  }

void DrawFractal(CCanvas &cv, const int w, const int h, const int topArea, FractalCfg &f, const string tag)
  {
   FundoPainel(cv, w, h, (tag == "A") ? g_panBg[0] : ((tag == "B") ? g_panBg[1] : g_panBg[5]));
   int fs = MathMax(7, (int)MathRound(f.fonte * ClampVal((tag == "A") ? InpZoomA : ((tag == "B") ? InpZoomB : InpZoomCen), 0.60, 2.00)));
   MqlRates m[]; ArraySetAsSeries(m, true);
   int nm = CopyRates(_Symbol, f.tf, f.offset, f.qtd, m);
   if(nm <= 0) { Txt(cv, 10, topArea + 10, "Carregando " + TFName(f.tf) + "...", clrSilver, fs); return; }

   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = 0; i < nm; i++) { if(m[i].high > pMax) pMax = m[i].high; if(m[i].low < pMin) pMin = m[i].low; }
   double mg = MathMax(_Point * 10, (pMax - pMin) * 0.06); pMax += mg; pMin -= mg;
   if(MathAbs(f.zoomY - 1.0) > 0.001) { double ctr = m[0].close, half = (pMax - pMin) / 2.0 / f.zoomY; pMax = ctr + half; pMin = ctr - half; }
   if(MathAbs(f.panY) > 0.001) { double sh = f.panY * (pMax - pMin); pMax += sh; pMin += sh; }

   int topY = topArea + 4, botY = h - 2 * (fs + 6) - 6; if(botY - topY < 40) return;
   g_lastPMax = pMax; g_lastPMin = pMin; g_lastTopY = topY; g_lastBotY = botY;
   int mx = 8, areaW = w - mx - 58, gap = (nm > 1) ? f.gap : 0, cw = (areaW - gap * (nm - 1)) / nm;
   if(cw < 6) { Txt(cv, 10, topArea + 10, "Reduza qtd de candles", clrOrange, fs); return; }

   if(g_Grade)
      for(int g = 0; g <= 4; g++)
        {
         double pr = pMin + (pMax - pMin) * (double)g / 4.0; int y = PrecoY(pr, pMax, pMin, topY, botY);
         for(int x = mx; x < w - 58; x += 10) cv.LineHorizontal(x, MathMin(x + 4, w - 58), y, ColorToARGB(CorGrade(), 255));
         Txt(cv, w - 56, y - fs / 2 - 2, DoubleToString(pr, _Digits), C'140,155,175', MathMax(7, fs - 1));
        }

   bool fillL[4]; fillL[0] = f.cheio; for(int k = 1; k < 4; k++) fillL[k] = !fillL[k - 1];
   int secM = PeriodSeconds(f.tf); uchar op = (uchar)f.opac;

   for(int i = 0; i < nm; i++)
     {
      int mi = nm - 1 - i; datetime tI = m[mi].time, tF = tI + secM;
      int x1 = mx + i * (cw + gap), x2 = x1 + cw;
      MqlDateTime dt; TimeToStruct(tI, dt);
      string lbl = (secM >= 86400) ? StringFormat("%02d/%02d", dt.day, dt.mon) : StringFormat("%02d/%02d %02d:%02d", dt.day, dt.mon, dt.hour, dt.min);
      Txt(cv, x1 + 2, botY + 3, lbl, clrSilver, MathMax(7, fs - 1), true, 220);

      color mu = PalUp(f.palette, 0), md = PalDn(f.palette, 0);
      if(fillL[0]) DrawCandleF(cv, x1, x2, m[mi].open, m[mi].high, m[mi].low, m[mi].close, pMax, pMin, topY, botY, mu, md, true, 3, f.pavio, op);

      int xs = x1 + 3, xe = x2 - 3, lastK = 0; double pxs = (double)(xe - xs) / (double)secM;
      for(int k = 0; k < 3; k++)
        {
         if(!f.lay[k]) continue;
         ENUM_TIMEFRAMES tk = LayerTF(f.tf, k); if(tk == PERIOD_CURRENT) continue;
         int ts = PeriodSeconds(tk); if(ts <= 0 || ts >= secM || pxs * ts < 1.0) continue;
         MqlRates r[]; ArraySetAsSeries(r, false); int n = CopyRates(_Symbol, tk, tI, tF - 1, r); if(n <= 0) continue;
         lastK = k + 1; int esp = (k == 0) ? 2 : 1;
         for(int j = 0; j < n; j++)
           {
            int sx1 = xs + (int)MathRound((double)(r[j].time - tI) * pxs), sx2 = xs + (int)MathRound((double)(r[j].time + ts - tI) * pxs) - 1;
            DrawCandleF(cv, sx1, sx2, r[j].open, r[j].high, r[j].low, r[j].close, pMax, pMin, topY, botY, PalUp(f.palette, k + 1), PalDn(f.palette, k + 1), fillL[k + 1], esp, f.pavio, op);
           }
        }
      if(f.s10 && secM <= 900) DrawS10Layer(cv, tI, tF, secM, xs, xe, pMax, pMin, topY, botY, !fillL[lastK], PalUp(f.palette, 3), PalDn(f.palette, 3), f.pavio, op);
      if(!fillL[0]) DrawCandleF(cv, x1, x2, m[mi].open, m[mi].high, m[mi].low, m[mi].close, pMax, pMin, topY, botY, mu, md, false, 3, f.pavio, op);
     }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(bid > pMin && bid < pMax && f.offset == 0)
     {
      int yb = PrecoY(bid, pMax, pMin, topY, botY);
      for(int x = mx; x < w - 58; x += 8) cv.LineHorizontal(x, x + 3, yb, ColorToARGB(clrWhite, 140));
      cv.FillRectangle(w - 58, yb - fs / 2 - 3, w - 2, yb + fs / 2 + 3, ColorToARGB(C'0,120,200', 255));
      Txt(cv, w - 56, yb - fs / 2 - 1, DoubleToString(bid, _Digits), clrWhite, MathMax(7, fs - 1), true);
     }

   int ly = h - fs - 10, lx = 10;
   Txt(cv, lx, ly, tag + ": ", clrGold, fs + 1, true); lx += cv.TextWidth(tag + ": ");
   string nm0 = TFName(f.tf); Txt(cv, lx, ly, nm0, PalUp(f.palette, 0), fs + 1, true); lx += cv.TextWidth(nm0);
   for(int k = 0; k < 3; k++)
     {
      ENUM_TIMEFRAMES tk = LayerTF(f.tf, k); if(tk == PERIOD_CURRENT || !f.lay[k]) continue;
      Txt(cv, lx, ly, " | ", clrSilver, fs, false, 200); lx += cv.TextWidth(" | ");
      string t = TFName(tk); Txt(cv, lx, ly, t, PalUp(f.palette, k + 1), fs + 1, true); lx += cv.TextWidth(t);
     }
   if(f.s10 && secM <= 900) { Txt(cv, lx, ly, " | ", clrSilver, fs, false, 200); lx += cv.TextWidth(" | "); Txt(cv, lx, ly, "S10", PalUp(f.palette, 3), fs + 1, true); lx += cv.TextWidth("S10"); }
   Txt(cv, lx, ly + 1, StringFormat(" FECHA %s: %s", TFName(f.tf), TempoRestante(f.tf)), clrLime, MathMax(8, fs - 1), true);
  }

//--- V26: MOTOR SMC/ICT DO QUADRANTE OPERACIONAL ---------------------
void AdicionarZS(const string tipo, const double topo, const double fundo, const double alvo, const double stop, const datetime t)
  {
   for(int i = 0; i < ArraySize(g_ZS); i++)
      if(g_ZS[i].tipo == tipo && MathAbs(g_ZS[i].topo - topo) < _Point * 20) return;
   if(ArraySize(g_ZS) >= MathMax(1, g_OperMaxZonas)) ArrayRemove(g_ZS, 0, 1);
   int s = ArraySize(g_ZS);
   ArrayResize(g_ZS, s + 1);
   g_ZS[s].tipo = tipo; g_ZS[s].topo = topo; g_ZS[s].fundo = fundo;
   g_ZS[s].alvo = alvo; g_ZS[s].stop = stop; g_ZS[s].inicio = t; g_ZS[s].valida = true;
  }

void EscanearSMC()
  {
   for(int i = ArraySize(g_ZS) - 1; i >= 0; i--) if(!g_ZS[i].valida) ArrayRemove(g_ZS, i, 1);
   if(!g_OperZonas) { ArrayResize(g_ZS, 0); return; }
   MqlRates r[]; ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, InpOperTF, 0, 80, r);
   if(n < 50) return;
   double sh = 0.0, sl = DBL_MAX; int ih = 0, il = 0;
   for(int i = 3; i < 35; i++)
     {
      if(r[i].high > sh) { sh = r[i].high; ih = i; }
      if(r[i].low  < sl) { sl = r[i].low;  il = i; }
     }
   if(g_OperSweep)
     {
      bool vf = (r[2].low < sl || r[3].low < sl) && r[1].close > sl;
      if(vf && r[1].low > r[3].high + _Point * 5)
         AdicionarZS("FVG_BUY", r[1].low, r[3].high, sh, r[2].low - _Point * 15, r[2].time);
      bool vt = (r[2].high > sh || r[3].high > sh) && r[1].close < sh;
      if(vt && r[1].high < r[3].low - _Point * 5)
         AdicionarZS("FVG_SELL", r[3].low, r[1].high, sl, r[2].high + _Point * 15, r[2].time);
     }
   if(g_OperBreaker)
     {
      if(r[3].close < r[3].open && r[2].low < r[3].low && r[1].close > r[3].high &&
         (r[1].close - r[1].open) > (r[3].open - r[3].close) * 1.3)
         AdicionarZS("BRK_BUY", r[3].high, r[3].low, sh, r[2].low - _Point * 15, r[3].time);
      if(r[3].close > r[3].open && r[2].high > r[3].high && r[1].close < r[3].low &&
         (r[1].open - r[1].close) > (r[3].close - r[3].open) * 1.3)
         AdicionarZS("BRK_SELL", r[3].high, r[3].low, sl, r[2].high + _Point * 15, r[3].time);
     }
   if(g_OperFibo && sh > sl)
     {
      double amp = sh - sl;
      if(il > ih)
        {
         double f50 = sh - amp * (InpOperFiboMin / 100.0), f61 = sh - amp * (InpOperFiboMax / 100.0);
         AdicionarZS("FIBO_BUY", f50, f61, sh, sl, r[ih].time);
        }
      else
        {
         double f50 = sl + amp * (InpOperFiboMin / 100.0), f61 = sl + amp * (InpOperFiboMax / 100.0);
         AdicionarZS("FIBO_SELL", f61, f50, sl, sh, r[il].time);
        }
     }

   g_OperMacro = 0;
   double c[]; ArraySetAsSeries(c, true);
   if(CopyClose(_Symbol, InpOperTFMacro, 0, 55, c) >= 55)
     {
      double e21 = c[50], e50 = c[50];
      double k21 = 2.0 / 22.0, k50 = 2.0 / 51.0;
      for(int i = 49; i >= 0; i--) { e21 = c[i] * k21 + e21 * (1.0 - k21); e50 = c[i] * k50 + e50 * (1.0 - k50); }
      if(c[0] > e21 && e21 > e50) g_OperMacro = 1;
      else if(c[0] < e21 && e21 < e50) g_OperMacro = -1;
     }
  }

void DesenharZonas(CCanvas &cv, const int w)
  {
   if(!g_OperZonas || ArraySize(g_ZS) <= 0) return;
   if(g_lastPMax <= g_lastPMin || g_lastBotY - g_lastTopY < 20) return;
   for(int i = 0; i < ArraySize(g_ZS); i++)
     {
      if(!g_ZS[i].valida) continue;
      double pt = MathMax(g_ZS[i].topo, g_ZS[i].fundo), pb = MathMin(g_ZS[i].topo, g_ZS[i].fundo);
      if(pb > g_lastPMax || pt < g_lastPMin) continue;
      int y1 = PrecoY(pt, g_lastPMax, g_lastPMin, g_lastTopY, g_lastBotY);
      int y2 = PrecoY(pb, g_lastPMax, g_lastPMin, g_lastTopY, g_lastBotY);
      if(y2 - y1 < 3) y2 = y1 + 3;
      color cz = InpCorZonaFibo;
      if(StringFind(g_ZS[i].tipo, "BUY") > 0)  cz = InpCorZonaBuy;
      if(StringFind(g_ZS[i].tipo, "SELL") > 0) cz = InpCorZonaSell;
      cv.FillRectangle(8, y1, w - 62, y2, ColorToARGB(cz, 55));
      cv.Rectangle(8, y1, w - 62, y2, ColorToARGB(cz, 210));
      Txt(cv, 12, y1 + 1, g_ZS[i].tipo, cz, 8, true);
     }
  }

void DrawPanelOper(CCanvas &cv, const int w, const int h, const int topArea)
  {
   DrawFractal(cv, w, h, topArea, g_F[3], "OP");
   DesenharZonas(cv, w);
  }

void TextosOper()
  {
   color on = C'25,115,60', off = C'65,70,78';
   SetBtn("O_TF", "TF: " + TFName(g_F[3].tf), g_F[3].tf == g_F[3].tfDef ? on : C'0,105,180');
   SetBtn("O_QV", IntegerToString(g_F[3].qtd), C'35,39,46');
   SetBtn("O_AT", "ATUAL", g_F[3].offset == 0 ? on : C'160,90,0');
   SetBtn("O_MAC", g_F[3].cheio ? "MACRO: CHEIO" : "MACRO: CONTORNO", C'130,60,160');
   SetBtn("O_PAV", g_F[3].pavio ? "PAVIO: ON" : "PAVIO: OFF", g_F[3].pavio ? on : off);
   SetBtn("O_YR", StringFormat("Y:%.1fx", g_F[3].zoomY), C'35,39,46');
   SetBtn("O_ZON", g_OperZonas ? "ZONAS: ON" : "ZONAS: OFF", g_OperZonas ? on : off);
   for(int k = 0; k < 3; k++)
     {
      ENUM_TIMEFRAMES tk = LayerTF(g_F[3].tf, k);
      SetBtn("O_L" + IntegerToString(k + 1), (tk == PERIOD_CURRENT) ? "-" : TFName(tk) + (g_F[3].lay[k] ? ":ON" : ":OFF"),
             (tk != PERIOD_CURRENT && g_F[3].lay[k]) ? C'0,110,170' : off);
     }
   SetBtn("O_S10", g_F[3].s10 ? "S10: ON" : "S10: OFF", (g_F[3].s10 && PeriodSeconds(g_F[3].tf) <= 900) ? C'180,120,20' : off);
  }

void AddOperBtns(const int pan, const string pre)
  {
   AddBtn(pan, 0, pre + "_TF", 60, "TF"); AddBtn(pan, 0, pre + "_TFM", 30, "TF-"); AddBtn(pan, 0, pre + "_TFP", 30, "TF+");
   AddBtn(pan, 0, pre + "_QM", 24, "-"); AddBtn(pan, 0, pre + "_QV", 26, "8"); AddBtn(pan, 0, pre + "_QP", 24, "+");
   AddBtn(pan, 0, pre + "_PU", 24, "^"); AddBtn(pan, 0, pre + "_PD", 24, "v"); AddBtn(pan, 0, pre + "_AT", 46, "ATUAL");
   AddBtn(pan, 0, pre + "_YM", 24, "Y-"); AddBtn(pan, 0, pre + "_YR", 48, "Y:1.0x"); AddBtn(pan, 0, pre + "_YP", 24, "Y+");
   AddBtn(pan, 0, pre + "_MAC", 92, "MACRO: CHEIO"); AddBtn(pan, 0, pre + "_PAV", 62, "PAVIO: ON"); AddBtn(pan, 0, pre + "_ZON", 62, "ZONAS: ON");
   AddBtn(pan, 0, pre + "_L1", 52, "-"); AddBtn(pan, 0, pre + "_L2", 52, "-"); AddBtn(pan, 0, pre + "_L3", 52, "-");
   AddBtn(pan, 0, pre + "_S10", 54, "S10: ON");
  }

void TrocarOperBoneca()
  {
   double x = g_layX[5], y = g_layY[5], w = g_layW[5], h = g_layH[5];
   g_layX[5] = g_layX[6]; g_layY[5] = g_layY[6]; g_layW[5] = g_layW[6]; g_layH[5] = g_layH[6];
   g_layX[6] = x; g_layY[6] = y; g_layW[6] = w; g_layH[6] = h;
   bool t = g_ShowCen; g_ShowCen = g_ShowOper; g_ShowOper = t;
   AddLog("Quadrantes OPER <-> BONECA trocados");
  }

//--- V25: metricas completas no quadro de indicadores (coluna direita)
void MetricasExtraC(CCanvas &cv, const int pxR, int &ty, const int rowH, const int fs)
  {
   double eq = AccountInfoDouble(ACCOUNT_EQUITY), bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double mg = AccountInfoDouble(ACCOUNT_MARGIN), fm = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double mlv = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL), flut = AccountInfoDouble(ACCOUNT_PROFIT);
   int tot = g_Wins + g_Losses;
   double wr = (tot > 0) ? (100.0 * g_Wins / (double)tot) : 0.0;
   double ddPct = (g_MaxEquity > 0.0) ? (g_DD / g_MaxEquity * 100.0) : 0.0;
   Txt(cv, pxR + 8, ty, StringFormat("EQUITY %.2f | CAPITAL %.2f", eq, bal), (eq >= bal) ? clrLime : clrTomato, fs, true); ty += rowH;
   Txt(cv, pxR + 8, ty, StringFormat("MARGEM %.2f | LIVRE %.2f | NIVEL %s", mg, fm, (mlv > 0.0) ? StringFormat("%.0f%%", mlv) : "--"), clrGold, fs, true); ty += rowH;
   Txt(cv, pxR + 8, ty, StringFormat("DD %.1f%% (%.2f) | MAX %.1f%% | DIA %.1f%%", ddPct, g_DD, g_maxDDPct, g_dailyDDPct), clrOrange, fs, true); ty += rowH;
   Txt(cv, pxR + 8, ty, StringFormat("W %d | L %d | WR %.0f%% | BE %d | AB %+.2f", g_Wins, g_Losses, wr, g_BECount, flut), clrWhite, fs, true); ty += rowH;
   Txt(cv, pxR + 8, ty, StringFormat("INDICADORES %d/%d OK | VOL %.2f%%", g_IndOk, g_IndTotal, g_volPct), (g_IndOk == g_IndTotal) ? clrLime : clrOrange, fs, true); ty += rowH;
   for(int b = 0; b < 3; b++)
     {
      MqlRates rb[]; ArraySetAsSeries(rb, true);
      int nb = CopyRates(_Symbol, g_F[b].tf, 0, 3, rb);
      string dirB = "SEM DADOS"; color cb = clrGray;
      if(nb >= 2)
        {
         double db = rb[0].close - rb[1].close;
         dirB = (db > 0.0) ? "ALTA" : ((db < 0.0) ? "BAIXA" : "LATERAL");
         cb = (db > 0.0) ? clrLime : ((db < 0.0) ? clrTomato : clrGold);
        }
      Txt(cv, pxR + 8, ty, StringFormat("BONECA %s %s: %s", (b == 0 ? "A" : (b == 1 ? "B" : "C")), TFName(g_F[b].tf), dirB), cb, fs - 1, true);
      ty += rowH;
     }
   Txt(cv, pxR + 8, ty, StringFormat("AGENDA %s | %s-%s | %s", AgendaPermitida() ? "LIBERADA" : "BLOQUEADA", InpHorarioInicio, InpHorarioFim, g_PagAuto ? "PAG AUTO" : "PAG MANUAL"), clrSilver, fs, true); ty += rowH;
  }

//--- PAINEL C MELHORADO: VISIBILIDADE ALTA DOS INDICADORES V18 --------
void DrawPanelC(CCanvas &cv, const int w, const int h, const int top)
  {
   FundoPainel(cv, w, h, g_panBg[2]);
   int fs = MathMax(8, g_PanFont[2]);
   int rowH = fs + 6, y0 = top + 2;

   if(g_ShowGuide)
     {
      BoxP(cv, 8, y0, w - 8, h - 8);
      Txt(cv, 16, y0 + 8, "GUIA MATRIOSHKA V26 OPER", clrGold, fs + 1, true);
      Txt(cv, 16, y0 + 8 + rowH * 1, "CENTRO: OFF mostra o grafico nativo + setas/linhas de ordens.", clrLime, fs);
      Txt(cv, 16, y0 + 8 + rowH * 2, "QUADRO INF: OFF remove a caixa cinza e deixa so os botoes.", clrWhite, fs);
      Txt(cv, 16, y0 + 8 + rowH * 3, "Use as alcas azuis (mover) e amarelas (redimensionar).", clrWhite, fs);
      return;
     }

   int pxL = 6, bw1 = (w - 18) / 2, bh1 = (g_vN + 3) * rowH + 8;
   BoxP(cv, pxL, y0, pxL + bw1, y0 + bh1);
   Txt(cv, pxL + 8, y0 + 4, StringFormat("MATRIZ C:%.0f%% V:%.0f%%", g_BuyScore, g_SellScore), clrDeepSkyBlue, fs, true);
   int cy = y0 + 4 + rowH;
   for(int i = 0; i < g_vN; i++)
     {
      Txt(cv, pxL + 8, cy, g_vNome[i], clrWhite, fs - 1, true);
      color sc = (g_vVal[i] > 0) ? clrLime : ((g_vVal[i] < 0) ? clrTomato : clrGold);
      Txt(cv, pxL + bw1 - 76, cy, StringFormat("P%d %s", g_vPeso[i], g_vStatus[i]), sc, fs - 1, true);
      cy += rowH;
     }
   color decCol = (g_vDecisao == "COMPRA") ? clrLime : ((g_vDecisao == "VENDA") ? clrRed : clrGold);
   Txt(cv, pxL + 8, cy + 2, "DECISAO: " + g_vDecisao, decCol, fs + 1, true);

   int pxR = pxL + bw1 + 6, bw2 = w - pxR - 6, bh2 = rowH * 18 + 12;
   BoxP(cv, pxR, y0, pxR + bw2, y0 + bh2);
   Txt(cv, pxR + 8, y0 + 4, StringFormat("%s [%s] | %s", TempoRestante(_Period), TFName(_Period), g_cls), g_clsCor, fs, true);
   int barY = y0 + 6 + rowH, barW = bw2 - 16, wC = (int)MathRound(barW * (g_fC / 100.0));
   cv.FillRectangle(pxR + 8, barY, pxR + 8 + wC, barY + 11, ColorToARGB(C'0,210,120', 255));
   cv.FillRectangle(pxR + 8 + wC, barY, pxR + 8 + barW, barY + 11, ColorToARGB(C'235,55,70', 255));
   int ty = barY + 15; double pl = LucroEA();
   Txt(cv, pxR + 8, ty, StringFormat("Forca C:%.0f%% V:%.0f%% | Vol:%.1fx", g_fC, g_fV, g_vol), clrWhite, fs, true); ty += rowH;
   Txt(cv, pxR + 8, ty, StringFormat("Pos:%d/%d | Lote:%.2f | Raj:%d", ContarPosicoes(), InpMaxPos, g_Lote, g_RajadaAuto), clrWhite, fs, true); ty += rowH;
   Txt(cv, pxR + 8, ty, StringFormat("Lucro:%+.2f | Pico:%.2f | Meta:%s", pl, g_PicoLucroUSD, g_MetaAtingida ? "ARMADA" : "--"), pl >= 0 ? clrLime : clrTomato, fs, true); ty += rowH;
   Txt(cv, pxR + 8, ty, StringFormat("%s: %s", (g_AutoTrade ? "AUTO ON" : "AUTO OFF"), g_StatusAuto), g_AutoTrade ? clrLime : clrOrange, fs, true); ty += rowH;
   Txt(cv, pxR + 8, ty, StringFormat("SPREAD:%d | ATR:%.0f | VIES:%+d", (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), g_atrNow / _Point, g_bias), clrGold, fs, true); ty += rowH;
   Txt(cv, pxR + 8, ty, StringFormat("UT:%s | AI_MA:%s | HFT:%s", (g_utPos > 0 ? "ALTA" : "BAIXA"), (g_aimaDir > 0 ? "ALTA" : "BAIXA"), (g_10sDir > 0 ? "ALTA" : "BAIXA")), clrCyan, fs, true);
   MetricasExtraC(cv, pxR, ty, rowH, fs);

   int yS = y0 + MathMax(bh1, bh2) + 6, rowsS = 5, bhS = rowH * (rowsS + 1) + 8, yEnd = yS;
   if(yS + bhS < h - 4)
     {
      BoxP(cv, 6, yS, w - 6, yS + bhS);
      Txt(cv, 14, yS + 4, g_stAtivo ? "SETUPS ATIVOS (A=armados D=disparos)" : "SETUPS DESLIGADOS", clrDeepSkyBlue, fs, true);
      int colW = (w - 20) / 2;
      for(int s = 1; s <= 10; s++)
        {
         int armed = 0; for(int q = 0; q < ArraySize(g_sig); q++) if(g_sig[q].id == s && g_sig[q].state == 0) armed++;
         int colS = (s - 1) / rowsS, rowS = (s - 1) % rowsS, sx = 14 + colS * colW, sy = yS + 4 + rowH * (rowS + 1);
         color sc = !g_stOn[s] ? clrGray : (armed > 0 ? clrGold : clrWhite);
         Txt(cv, sx, sy, StringFormat("#%d %s", s, g_stNome[s]), sc, fs - 1, true);
         Txt(cv, sx + colW - 60, sy, StringFormat("A%d D%d", armed, g_stCount[s]), sc, fs - 1, true);
        }
      yEnd = yS + bhS;
     }

   int yLog = yEnd + 6, linhas = (h - yLog - 6 - rowH) / rowH;
   if(linhas >= 2)
     {
      linhas = MathMin(linhas, NLOG);
      BoxP(cv, 6, yLog, w - 6, yLog + rowH * (linhas + 1) + 6);
      Txt(cv, 14, yLog + 3, "EVENTOS & ENTRADAS", clrDeepSkyBlue, fs, true);
      for(int i = 0; i < linhas; i++) Txt(cv, 14, yLog + 3 + rowH * (i + 1), g_log[i], clrWhite, fs - 1, false);
     }
  }

//--- PAINEL D (10S HFT) E PAGINAS DE A ---------------------------------
void DrawPanelD(CCanvas &cv, const int w, const int h, const int top)
  {
   FundoPainel(cv, w, h, g_panBg[3]);
   int fs = g_PanFont[3];
   if(g10n < 6) { Txt(cv, 12, top + 10, "Aguardando ticks 10s...", clrOrange, fs, true); return; }

   int n = g10n, showN = MathMin(n, g_Qtd10s), st = n - showN;
   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = st; i < n; i++) { if(g10h[i] > pMax) pMax = g10h[i]; if(g10l[i] < pMin) pMin = g10l[i]; }
   double hiVis = pMax, loVis = pMin, mg = MathMax(_Point * 10, (pMax - pMin) * 0.14);
   pMax += mg; pMin -= mg;
   if(MathAbs(g_10Zoom - 1.0) > 0.01) { double mid = g10c[n - 1], half = (pMax - pMin) / 2.0 / g_10Zoom; pMax = mid + half; pMin = mid - half; }

   int topY = top + fs + 12, botY = h - fs - 12, padL = 10, padR = w - 60; if(botY - topY < 40) return;
   double stepX = (double)MathMax(40, padR - padL) / (double)showN; int cw = MathMax(3, (int)MathFloor(stepX * 0.72));

   if(g_Grade) for(int g = 0; g <= 4; g++) { double pr = pMin + (pMax - pMin) * (double)g / 4.0; int y = PrecoY(pr, pMax, pMin, topY, botY); for(int x = padL; x < padR; x += 10) cv.LineHorizontal(x, MathMin(x + 4, padR), y, ColorToARGB(C'30,38,50', 255)); Txt(cv, padR + 4, y - 6, DoubleToString(pr, _Digits), C'140,155,175', 8); }
   if(g_10SR) { cv.LineHorizontal(padL, padR, PrecoY(hiVis, pMax, pMin, topY, botY), ColorToARGB(clrIndianRed, 150)); cv.LineHorizontal(padL, padR, PrecoY(loVis, pMax, pMin, topY, botY), ColorToARGB(clrMediumSeaGreen, 150)); }

   int prevX = -1, py1 = 0, py2 = 0, py3 = 0;
   for(int k = 0; k < showN; k++)
     {
      int i = st + k, cx = padL + (int)MathRound((k + 0.5) * stepX), bx1 = cx - cw / 2, bx2 = cx + cw / 2;
      color col = (g10c[i] >= g10o[i]) ? C'22,163,74' : C'220,38,38';
      int yO = PrecoY(g10o[i], pMax, pMin, topY, botY), yC = PrecoY(g10c[i], pMax, pMin, topY, botY), yH = PrecoY(g10h[i], pMax, pMin, topY, botY), yL = PrecoY(g10l[i], pMax, pMin, topY, botY);
      int yT = MathMin(yO, yC), yB = MathMax(yO, yC); if(yB - yT < 2) yB = yT + 2;
      cv.LineVertical(cx, yH, yL, ColorToARGB(col, 255)); cv.FillRectangle(bx1, yT, bx2, yB, ColorToARGB(col, 240));
      if(g_Contorno) cv.Rectangle(bx1, yT, bx2, yB, ColorToARGB(clrWhite, 130));

      int cy1 = PrecoY(g10m1[i], pMax, pMin, topY, botY), cy2 = PrecoY(g10m2[i], pMax, pMin, topY, botY), cy3 = PrecoY(g10m3[i], pMax, pMin, topY, botY);
      if(prevX >= 0)
        {
         if(InpMA1_Ativa && g_MaOn[0]) cv.Line(prevX, py1, cx, cy1, ColorToARGB(InpMA1_Cor, 245));
         if(InpMA2_Ativa && g_MaOn[1]) cv.Line(prevX, py2, cx, cy2, ColorToARGB(InpMA2_Cor, 245));
         if(InpMA3_Ativa && g_MaOn[2]) cv.Line(prevX, py3, cx, cy3, ColorToARGB(InpMA3_Cor, 245));
        }
      prevX = cx; py1 = cy1; py2 = cy2; py3 = cy3;
      if(g_10sSetas && (g10buy[i] || g10sell[i])) Txt(cv, cx - 5, g10buy[i] ? yL + 2 : yH - 14, g10buy[i] ? "^" : "v", g10buy[i] ? clrLime : clrRed, fs, true);
      if(g_MarcaRaj && g10bd[i] != 0) cv.Rectangle(bx1, yT, bx2, yB, ColorToARGB(C'250,204,21', 255));
     }

   int last = n - 1; double rngL = MathMax(_Point, g10h[last] - g10l[last]), fcNow = ClampVal(50.0 + ((g10c[last] - g10o[last]) / rngL) * 45.0, 5.0, 95.0);
   int sec = MathMax(2, InpSegundos10s), rest10 = sec - (int)(AgoraChart() % sec);
   Txt(cv, 10, top + 3, StringFormat("D | MICRO 10s [%s] | C:%.0f%% V:%.0f%% | FECHA 00:%02d", (g_10sHA ? "HA" : "NORMAL"), fcNow, 100.0 - fcNow, rest10), fcNow >= 50.0 ? clrLime : clrTomato, fs, true);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(bid > pMin && bid < pMax) { int yb = PrecoY(bid, pMax, pMin, topY, botY); cv.FillRectangle(padR, yb - 8, w - 2, yb + 8, ColorToARGB(C'0,120,200', 255)); Txt(cv, padR + 3, yb - 6, DoubleToString(bid, _Digits), clrWhite, 8, true); }
  }

void DrawPageA(CCanvas &cv, const int w, const int h, const int top)
  {
   FundoPainel(cv, w, h, g_panBg[0]);
   int fs = g_PanFont[0], rowH = fs + 6, y = top + fs + 16, x = 12;
   string nomes[6] = {"BONECA A", "GESTAO E RISCO", "RANKING DOS ROBOS", "MATRIZ V18 DETALHE", "SETUPS", "INDICADORES"};
   Txt(cv, 10, top + 2, "PAG " + IntegerToString(g_PagA + 1) + "/6: " + nomes[g_PagA], clrGold, fs, true);

   if(g_PagA == 1)
     {
      double eq = AccountInfoDouble(ACCOUNT_EQUITY), bal = AccountInfoDouble(ACCOUNT_BALANCE);
      Txt(cv, x, y, StringFormat("EQUITY %.2f | CAPITAL %.2f | LUCRO %+.2f", eq, bal, LucroEA()), clrWhite, fs, true); y += rowH;
      Txt(cv, x, y, StringFormat("SPREAD %d pts | DD %.2f | WINS %d LOSS %d", (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), g_DD, g_Wins, g_Losses), clrLime, fs, true); y += rowH;
      Txt(cv, x, y, StringFormat("POSICOES %d/%d | LOTE %.2f | AGENDA: %s", ContarPosicoes(), InpMaxPos, g_Lote, AgendaPermitida() ? "24H LIBERADA" : "BLOQ"), clrGold, fs, true);
     }
   else if(g_PagA == 2)
     {
      for(int k = 0; k < RB_N; k++) { Txt(cv, x, y, StringFormat("%-10s %s | TR:%d W:%d L:%d | %+.2f", g_rbNome[k], g_RbOn[k] ? "ON" : "OFF", g_rbTr[k], g_rbW[k], g_rbL[k], g_rbNet[k]), g_rbNet[k] >= 0 ? clrLime : clrTomato, fs, true); y += rowH; }
     }
   else if(g_PagA == 3)
     {
      Txt(cv, x, y, StringFormat("SCORE COMPRA: %.1f%% | SCORE VENDA: %.1f%%", g_BuyScore, g_SellScore), clrDeepSkyBlue, fs, true); y += rowH;
      for(int i = 0; i < g_vN && y < h - rowH; i++) { color sc = (g_vVal[i] > 0) ? clrLime : ((g_vVal[i] < 0) ? clrTomato : clrGray); Txt(cv, x, y, StringFormat("%s (Peso %d): %s", g_vNome[i], g_vPeso[i], g_vStatus[i]), sc, fs - 1, true); y += rowH; }
     }
   else
     {
      if(g_PagA == 5)
        {
         Txt(cv, x, y, StringFormat("INDICADORES: %d de %d FUNCIONANDO", g_IndOk, g_IndTotal), (g_IndOk == g_IndTotal) ? clrLime : clrOrange, fs + 1, true); y += rowH;
         for(int i = 0; i < g_IndTotal && y < h - rowH; i++)
           {
            color ci = g_IndAtivo[i] ? clrLime : clrTomato;
            Txt(cv, x, y, StringFormat("%-11s %-6s %s", g_IndNome[i], g_IndAtivo[i] ? "ATIVO" : "FALHA", g_IndInfo[i]), ci, fs - 1, true);
            y += rowH;
           }
        }
      else
        {
         for(int s = 1; s <= 10 && y < h - rowH; s++) { int armed = 0; for(int q = 0; q < ArraySize(g_sig); q++) if(g_sig[q].id == s && g_sig[q].state == 0) armed++; Txt(cv, x, y, StringFormat("#%d %-16s A:%d D:%d %s", s, g_stNome[s], armed, g_stCount[s], g_stOn[s] ? "ON" : "OFF"), armed > 0 ? clrGold : clrWhiteSmoke, fs - 1); y += rowH; }
        }
     }
  }

void AjustarEscalaCentro()
  {
   if(!g_EscalaCentro || g_H <= 0) { ChartSetInteger(0, CHART_SCALEFIX, false); return; }
   int first = (int)ChartGetInteger(0, CHART_FIRST_VISIBLE_BAR), vis = (int)ChartGetInteger(0, CHART_VISIBLE_BARS); if(vis < 5) return;
   int r0 = MathMax(0, first - vis + 1); double hi[], lo[];
   if(CopyHigh(_Symbol, _Period, r0, vis, hi) <= 0 || CopyLow(_Symbol, _Period, r0, vis, lo) <= 0) return;
   double mx = hi[ArrayMaximum(hi)], mn = lo[ArrayMinimum(lo)], mg = MathMax(_Point * 20, (mx - mn) * 0.12);
   mx += mg; mn -= mg; double rng = (mx - mn) / MathMax(0.2, g_CenZoom), mid = (mx + mn) / 2.0 + g_CenOff * (mx - mn);
   ChartSetInteger(0, CHART_SCALEFIX, true); ChartSetDouble(0, CHART_FIXED_MAX, mid + rng / 2.0); ChartSetDouble(0, CHART_FIXED_MIN, mid - rng / 2.0);
  }

//--- V25: PLACA COM O NOME DO ROBO NO TOPO DIREITO (area livre)
void DesenharPlacaRobo()
  {
   string ob = P + "PLACA", ol = P + "PLACATXT", os = P + "PLACASUB";
   if(!InpMostrarNomeRobo)
     {
      if(ObjectFind(0, ob) >= 0) ObjectDelete(0, ob);
      if(ObjectFind(0, ol) >= 0) ObjectDelete(0, ol);
      if(ObjectFind(0, os) >= 0) ObjectDelete(0, os);
      return;
     }
   int fs = MathMax(8, MathMin(24, InpFontePlaca));
   int txtW = (int)MathRound(StringLen(InpNomeRobo) * fs * 0.68) + 26;
   int hh = fs + 12;
   int mrPx = MathMax(10, InpMargemDirPx);
   int x = (InpPlacaX > 0) ? InpPlacaX : (g_W - mrPx - txtW - 6);
   int y = MathMax(0, InpPlacaY);
   if(ObjectFind(0, ob) < 0) ObjectCreate(0, ob, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   if(ObjectFind(0, ol) < 0) ObjectCreate(0, ol, OBJ_LABEL, 0, 0, 0);
   if(ObjectFind(0, os) < 0) ObjectCreate(0, os, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, ob, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, ob, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, ob, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, ob, OBJPROP_XSIZE, txtW);
   ObjectSetInteger(0, ob, OBJPROP_YSIZE, hh);
   ObjectSetInteger(0, ob, OBJPROP_BGCOLOR, InpCorFundoPlaca);
   ObjectSetInteger(0, ob, OBJPROP_BORDER_COLOR, InpCorBorda);
   ObjectSetInteger(0, ob, OBJPROP_BACK, false);
   ObjectSetInteger(0, ob, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, ob, OBJPROP_ZORDER, 150);
   ObjectSetInteger(0, ob, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);
   ObjectSetInteger(0, ol, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetString(0, ol, OBJPROP_TEXT, InpNomeRobo);
   ObjectSetString(0, ol, OBJPROP_FONT, "Segoe UI Black");
   ObjectSetInteger(0, ol, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, ol, OBJPROP_COLOR, InpCorTextoPlaca);
   ObjectSetInteger(0, ol, OBJPROP_XDISTANCE, x + 12);
   ObjectSetInteger(0, ol, OBJPROP_YDISTANCE, y + 5);
   ObjectSetInteger(0, ol, OBJPROP_BACK, false);
   ObjectSetInteger(0, ol, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, ol, OBJPROP_ZORDER, 151);
   ObjectSetInteger(0, os, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetString(0, os, OBJPROP_TEXT, _Symbol + " | " + TFName(_Period) + " | " + RobosAtivos());
   ObjectSetString(0, os, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, os, OBJPROP_FONTSIZE, MathMax(7, fs - 4));
   ObjectSetInteger(0, os, OBJPROP_COLOR, clrSilver);
   ObjectSetInteger(0, os, OBJPROP_XDISTANCE, x + 12);
   ObjectSetInteger(0, os, OBJPROP_YDISTANCE, y + hh + 1);
   ObjectSetInteger(0, os, OBJPROP_BACK, false);
   ObjectSetInteger(0, os, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, os, OBJPROP_ZORDER, 151);
  }

void DesenharTudo()
  {
   if(!Geometria()) return;
   DesenharPlacaRobo();
   for(int p = 0; p < NPAN; p++)
     {
      if(!EnsureCanvas(p)) return;
      bool visP = g_ShowPanels;
      if(p == 4 && !g_ShowQuadroInf) visP = false;
      if(p == 5 && !g_ShowCen) visP = false;
      if(p == 6 && !g_ShowOper) visP = false;
      ObjectSetInteger(0, P + "CV" + IntegerToString(p), OBJPROP_TIMEFRAMES, visP ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
     }
   CriarAlcas();
   if(!g_ShowPanels) { ChartSetInteger(0, CHART_SCALEFIX, false); AtualizarBanner(); return; }
   if(g_PagA == 0) DrawFractal(g_cv[0], g_pw[0], g_ph[0], g_btnBot[0], g_F[0], "A"); else DrawPageA(g_cv[0], g_pw[0], g_ph[0], g_btnBot[0]);
   DrawFractal(g_cv[1], g_pw[1], g_ph[1], g_btnBot[1], g_F[1], "B");
   if(g_ShowCen) DrawFractal(g_cv[5], g_pw[5], g_ph[5], g_btnBot[5], g_F[2], "C"); else g_cv[5].Erase(0);
   if(g_ShowOper) DrawPanelOper(g_cv[6], g_pw[6], g_ph[6], g_btnBot[6]); else g_cv[6].Erase(0);
   DrawPanelC(g_cv[2], g_pw[2], g_ph[2], g_btnBot[2]);
   DrawPanelD(g_cv[3], g_pw[3], g_ph[3], g_btnBot[3]);
   if(g_ShowQuadroInf) FundoPainel(g_cv[4], g_pw[4], g_ph[4], g_panBg[4]); else g_cv[4].Erase(0);
   for(int p = 0; p < NPAN; p++) g_cv[p].Update();
   AtualizarBanner(); AjustarEscalaCentro();
  }

//--- BOTOES INTERATIVOS ---------------------------------------------
void AddBtn(const int pan, const int grp, const string nome, const int w, const string texto)
  {
   if(g_nb >= NBTN_MAX) return;
   string obj = P + nome; ObjectCreate(0, obj, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w); ObjectSetInteger(0, obj, OBJPROP_YSIZE, 20); ObjectSetString(0, obj, OBJPROP_TEXT, texto); ObjectSetString(0, obj, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, 8); ObjectSetInteger(0, obj, OBJPROP_COLOR, clrWhite); ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, C'35,39,46'); ObjectSetInteger(0, obj, OBJPROP_BORDER_COLOR, C'90,100,115');
   ObjectSetInteger(0, obj, OBJPROP_BACK, false); ObjectSetInteger(0, obj, OBJPROP_ZORDER, 100); ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
   g_bn[g_nb] = nome; g_bw[g_nb] = w; g_bg[g_nb] = grp; g_bp[g_nb] = pan; g_nb++;
  }

void OrganizarBotoes()
  {
   int bh = MathMax(18, (int)MathRound(20 * g_UIScale)), fs = MathMax(7, (int)MathRound(8 * g_UIScale));
   int xs[NPAN], ys[NPAN]; bool tem[NPAN];
   for(int p = 0; p < NPAN; p++) { xs[p] = 4; ys[p] = 4; tem[p] = false; }
   for(int i = 0; i < g_nb; i++)
     {
      string o = P + g_bn[i]; int p = g_bp[i];
      bool vis = (g_bg[i] == 0 || g_GrpOn[g_bg[i]]);
      if(!g_ShowPanels && g_bn[i] != "S_PNL") vis = false;
      if(p == 5 && !g_ShowCen && g_bn[i] != "S_CEN") vis = false;
      if(p == 6 && !g_ShowOper && g_bn[i] != "S_OP") vis = false;
      if(!vis) { ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_NO_PERIODS); continue; }
      ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);
      int fUse = (p == 4) ? MathMax(7, InpFonteRodape) : fs;
      int bw = MathMax(24, (int)MathRound(g_bw[i] * g_UIScale)), need = (int)MathRound(StringLen(ObjectGetString(0, o, OBJPROP_TEXT)) * fUse * 0.85) + 8;
      if(bw < need) bw = need;
      if(xs[p] + bw > g_pw[p] - 4 && xs[p] > 4) { xs[p] = 4; ys[p] += bh + 2; }
      ObjectSetInteger(0, o, OBJPROP_XDISTANCE, g_px[p] + xs[p]); ObjectSetInteger(0, o, OBJPROP_YDISTANCE, g_py[p] + ys[p]);
      ObjectSetInteger(0, o, OBJPROP_XSIZE, bw); ObjectSetInteger(0, o, OBJPROP_YSIZE, bh); ObjectSetInteger(0, o, OBJPROP_FONTSIZE, fUse); ObjectSetInteger(0, o, OBJPROP_BACK, false);
      xs[p] += bw + 2; tem[p] = true;
     }
   for(int p = 0; p < NPAN; p++) g_btnBot[p] = tem[p] ? (ys[p] + bh + 6) : 4;
  }

void AddFractalBtns(const int pan, const string pre)
  {
   AddBtn(pan, 0, pre + "_TF", 64, "TF"); AddBtn(pan, 0, pre + "_TFM", 32, "TF-"); AddBtn(pan, 0, pre + "_TFP", 32, "TF+");
   AddBtn(pan, 0, pre + "_QM", 24, "-"); AddBtn(pan, 0, pre + "_QV", 26, "5"); AddBtn(pan, 0, pre + "_QP", 24, "+");
   AddBtn(pan, 0, pre + "_OL", 24, "<"); AddBtn(pan, 0, pre + "_AT", 46, "ATUAL"); AddBtn(pan, 0, pre + "_OR", 24, ">");
   AddBtn(pan, 0, pre + "_MAC", 96, "MACRO: CHEIO"); AddBtn(pan, 0, pre + "_PAV", 66, "PAVIO: ON");
   AddBtn(pan, 0, pre + "_L1", 52, "-"); AddBtn(pan, 0, pre + "_L2", 52, "-"); AddBtn(pan, 0, pre + "_L3", 52, "-");
   AddBtn(pan, 0, pre + "_S10", 54, "S10: ON"); AddBtn(pan, 0, pre + "_YM", 26, "Y-"); AddBtn(pan, 0, pre + "_YR", 50, "Y:1.0x"); AddBtn(pan, 0, pre + "_YP", 26, "Y+");
   AddBtn(pan, 0, pre + "_PU", 24, "^"); AddBtn(pan, 0, pre + "_PD", 24, "v"); AddBtn(pan, 0, pre + "_PAL", 66, "PALETA 1");
  }

//--- V25: controles de layout (largura, altura, fonte e cor por quadrante)
string NomePainel(const int p)
  {
   string n[NPAN]; n[0] = "A"; n[1] = "B"; n[2] = "C-IND"; n[3] = "D-10s"; n[4] = "BARRA"; n[5] = "CENTRO";
   return (p >= 0 && p < NPAN) ? n[p] : "?";
  }

void CiclarCor(const int p)
  {
   if(p < 0 || p >= NPAN) return;
   color pal[8]; pal[0] = C'10,12,16'; pal[1] = C'8,10,14'; pal[2] = C'16,20,28'; pal[3] = C'22,28,40';
   pal[4] = C'2,2,2';        pal[5] = C'30,22,8';  pal[6] = C'8,26,20';  pal[7] = C'26,8,12';
   int idx = -1;
   for(int i = 0; i < 8; i++) if(g_panBg[p] == pal[i]) { idx = i; break; }
   g_panBg[p] = pal[(idx + 1) % 8];
  }

void ResetLayout()
  {
   g_layX[0] = InpA_X;   g_layY[0] = InpA_Y;   g_layW[0] = InpA_W;   g_layH[0] = InpA_H;
   g_layX[1] = InpB_X;   g_layY[1] = InpB_Y;   g_layW[1] = InpB_W;   g_layH[1] = InpB_H;
   g_layX[2] = InpC_X;   g_layY[2] = InpC_Y;   g_layW[2] = InpC_W;   g_layH[2] = InpC_H;
   g_layX[3] = InpD_X;   g_layY[3] = InpD_Y;   g_layW[3] = InpD_W;   g_layH[3] = InpD_H;
   g_layX[4] = InpBar_X; g_layY[4] = InpBar_Y; g_layW[4] = InpBar_W; g_layH[4] = InpBar_H;
   g_layX[5] = InpCen_X; g_layY[5] = InpCen_Y; g_layW[5] = InpCen_W; g_layH[5] = InpCen_H;
   g_layX[6] = InpOperX; g_layY[6] = InpOperY; g_layW[6] = InpOperW; g_layH[6] = InpOperH;
   double zooms[NPAN] = {InpZoomA, InpZoomB, InpZoomC, InpZoomD, 1.0, InpZoomCen, 1.0};
   for(int p = 0; p < NPAN; p++) g_PanFont[p] = MathMax(8, (int)MathRound(InpFonteGeral * zooms[p]));
   g_PanFont[2] = MathMax(8, InpFonteMatrizC);
   g_LaySel = MathMax(0, MathMin(NPAN - 1, InpPainelSelecionado));
   AddLog("LAYOUT restaurado (alvo " + NomePainel(g_LaySel) + ")");
  }

void CriarPainel()
  {
   g_nb = 0;
   AddFractalBtns(0, "A"); AddFractalBtns(1, "B");
   AddBtn(0, 0, "A_PG", 78, "PAG 1/5"); AddBtn(0, 0, "A_PGA", 80, "AUTO 10s: OFF");
   AddFractalBtns(5, "M"); AddOperBtns(6, "O");

   AddBtn(2, 0, "C_G1", 38, "MOD"); AddBtn(2, 0, "C_G2", 38, "PAR"); AddBtn(2, 0, "C_G3", 38, "ORD"); AddBtn(2, 0, "C_G4", 38, "SET");
   AddBtn(2, 0, "C_AUTO", 70, "AUTO: ON"); AddBtn(2, 0, "C_D5", 48, "DISP 5"); AddBtn(2, 0, "C_S5", 48, "SELL 5"); AddBtn(2, 0, "C_FECHAR", 80, "FECHAR TUDO");
   AddBtn(2, 1, "C_UT", 54, "UT: ON"); AddBtn(2, 1, "C_SR", 54, "S/R: ON"); AddBtn(2, 1, "C_MAS", 74, "STOP MA: ON"); AddBtn(2, 1, "C_STP", 66, "ALVO INT"); AddBtn(2, 1, "C_STS", 66, "STOP INT");
   AddBtn(2, 2, "C_LM", 22, "L-"); AddBtn(2, 2, "C_LV", 64, "LOTE 0.01"); AddBtn(2, 2, "C_LP", 22, "L+");
   AddBtn(2, 2, "C_AM", 22, "$-"); AddBtn(2, 2, "C_AV", 58, "ALVO $6"); AddBtn(2, 2, "C_AP", 22, "$+");
   AddBtn(2, 2, "C_RM", 22, "R-"); AddBtn(2, 2, "C_RV", 64, "RAJADA 2"); AddBtn(2, 2, "C_RP", 22, "R+");
   AddBtn(2, 3, "C_BUY", 56, "BUY MKT"); AddBtn(2, 3, "C_SELL", 58, "SELL MKT"); AddBtn(2, 3, "C_GBUY", 62, "GRID BUY"); AddBtn(2, 3, "C_GSELL", 62, "GRID SELL");
   AddBtn(2, 3, "C_CANC", 84, "CANCELAR PEND"); AddBtn(2, 3, "C_BE", 34, "BE"); AddBtn(2, 3, "C_TRL", 64, "TRAIL: OFF"); AddBtn(2, 3, "C_REVP", 64, "REVERTER");
   AddBtn(2, 4, "C_SMASTER", 80, "SETUPS: ON"); AddBtn(2, 4, "C_SENT", 80, "ENTRA: ON");
   AddBtn(2, 2, "C_FM", 22, "A-"); AddBtn(2, 2, "C_FP", 22, "A+");
   for(int s = 1; s <= 10; s++) AddBtn(2, 4, "C_T" + IntegerToString(s), 58, "#" + IntegerToString(s));

   AddBtn(3, 0, "D_HA", 70, "10s HA: ON"); AddBtn(3, 0, "D_ST", 70, "10s SETAS");
   AddBtn(3, 0, "D_NM", 28, "N-"); AddBtn(3, 0, "D_NV", 42, "50"); AddBtn(3, 0, "D_NP", 28, "N+");
   AddBtn(3, 0, "D_M1", 48, "MA1"); AddBtn(3, 0, "D_M2", 48, "MA2"); AddBtn(3, 0, "D_M3", 48, "MA3");
   AddBtn(3, 0, "D_RAJ", 70, "RAJADA: ON"); AddBtn(3, 0, "D_YM", 24, "Y-"); AddBtn(3, 0, "D_YR", 50, "Y:1.0x"); AddBtn(3, 0, "D_YP", 24, "Y+");

   // Barra de botoes solta no rodape (sem caixa cinza!)
   AddBtn(4, 0, "S_CEN", 82, "CENTRO: OFF"); AddBtn(4, 0, "S_ESC", 88, "ESCALA LIVRE"); AddBtn(4, 0, "S_GRD", 68, "GRADE: ON");
   AddBtn(4, 0, "S_BG", 84, "FUNDO: AZUL"); AddBtn(4, 0, "S_QINF", 86, "CAIXA INF: OFF");
   AddBtn(4, 0, "S_RSET", 76, "SETUPS: ON"); AddBtn(4, 0, "S_RAUT", 74, "AUTO: ON"); AddBtn(4, 0, "S_FEL", 82, "FELIPE: OFF");
   AddBtn(4, 0, "S_HFT", 68, "HFT: ON"); AddBtn(4, 0, "S_GUI", 60, "GUIA"); AddBtn(4, 0, "S_PNL", 82, "PAINEIS: ON");
   // V25: alvo + largura + altura + fonte + cor (por quadrante)
   AddBtn(4, 0, "L_SEL", 78, "ALVO: C-IND"); AddBtn(4, 0, "L_WM", 26, "W-"); AddBtn(4, 0, "L_WP", 26, "W+");
   AddBtn(4, 0, "L_HM", 26, "H-"); AddBtn(4, 0, "L_HP", 26, "H+"); AddBtn(4, 0, "L_FM", 26, "A-"); AddBtn(4, 0, "L_FP", 26, "A+");
   AddBtn(4, 0, "L_COL", 62, "COR"); AddBtn(4, 0, "L_RST", 76, "RESET LAY");
   AddBtn(4, 0, "OP_SWAP", 84, "TROCAR OP"); AddBtn(4, 0, "OP_UP", 46, "OP ^"); AddBtn(4, 0, "OP_DN", 46, "OP v");
   AddBtn(4, 0, "TEMA", 62, "TEMA"); AddBtn(4, 0, "S_OP", 76, "OPER: ON");
   AddBtn(4, 0, "MODO_HF", 60, "HFT"); AddBtn(4, 0, "MODO_NR", 72, "NORMAL");
  }

void SetBtn(const string nome, const string txt, const color bg) { ObjectSetString(0, P + nome, OBJPROP_TEXT, txt); ObjectSetInteger(0, P + nome, OBJPROP_BGCOLOR, bg); }

void TextosFractal(const string pre, FractalCfg &f)
  {
   color on = C'25,115,60', off = C'65,70,78';
   SetBtn(pre + "_TF", "TF: " + TFName(f.tf), f.tf == f.tfDef ? on : C'0,105,180');
   SetBtn(pre + "_QV", IntegerToString(f.qtd), C'35,39,46');
   SetBtn(pre + "_AT", "ATUAL", f.offset == 0 ? on : C'160,90,0');
   SetBtn(pre + "_MAC", f.cheio ? "MACRO: CHEIO" : "MACRO: CONTORNO", C'130,60,160');
   SetBtn(pre + "_PAV", f.pavio ? "PAVIO: ON" : "PAVIO: OFF", f.pavio ? on : off);
   for(int k = 0; k < 3; k++) { ENUM_TIMEFRAMES t = LayerTF(f.tf, k); SetBtn(pre + "_L" + IntegerToString(k + 1), (t == PERIOD_CURRENT) ? "-" : TFName(t) + (f.lay[k] ? ":ON" : ":OFF"), (t != PERIOD_CURRENT && f.lay[k]) ? C'0,110,170' : off); }
   SetBtn(pre + "_S10", f.s10 ? "S10: ON" : "S10: OFF", (f.s10 && PeriodSeconds(f.tf) <= 900) ? C'180,120,20' : off);
   SetBtn(pre + "_YR", StringFormat("Y:%.1fx", f.zoomY), C'35,39,46');
   SetBtn(pre + "_PAL", "PALETA " + IntegerToString(f.palette + 1), C'60,60,100');
  }

void AtualizarTextos()
  {
   color on = C'25,115,60', off = C'65,70,78';
   TextosFractal("A", g_F[0]); TextosFractal("B", g_F[1]); TextosFractal("M", g_F[2]); TextosOper();
   SetBtn("C_G1", "MOD", g_GrpOn[1] ? C'0,105,180' : off); SetBtn("C_G2", "PAR", g_GrpOn[2] ? C'0,105,180' : off);
   SetBtn("C_G3", "ORD", g_GrpOn[3] ? C'0,105,180' : off); SetBtn("C_G4", "SET", g_GrpOn[4] ? C'0,105,180' : off);
   SetBtn("C_AUTO", g_AutoTrade ? "AUTO: ON" : "AUTO: OFF", g_AutoTrade ? C'22,140,65' : C'170,40,40');
   SetBtn("C_D5", "DISP 5", C'22,120,60'); SetBtn("C_S5", "SELL 5", C'170,40,40'); SetBtn("C_FECHAR", "FECHAR TUDO", C'150,40,40');
   SetBtn("C_UT", g_UseUT ? "UT: ON" : "UT: OFF", g_UseUT ? on : off); SetBtn("C_SR", g_UseSR ? "S/R: ON" : "S/R: OFF", g_UseSR ? on : off);
   SetBtn("C_MAS", g_UseMAStop ? "STOP MA: ON" : "STOP MA: OFF", g_UseMAStop ? on : off); SetBtn("C_STP", g_SmartTP ? "ALVO INT" : "ALVO FIX", g_SmartTP ? on : off); SetBtn("C_STS", g_SmartSL ? "STOP INT" : "STOP FIX", g_SmartSL ? on : off);
   SetBtn("C_LV", "LOTE " + DoubleToString(g_Lote, 2), C'35,39,46'); SetBtn("C_AV", "ALVO $" + DoubleToString(g_AlvoUSD, 0), C'35,39,46'); SetBtn("C_RV", "RAJADA " + IntegerToString(g_RajadaAuto), C'35,39,46');
   SetBtn("C_BUY", "BUY MKT", C'22,120,60'); SetBtn("C_SELL", "SELL MKT", C'170,40,40'); SetBtn("C_GBUY", "GRID BUY", C'22,120,60'); SetBtn("C_GSELL", "GRID SELL", C'170,40,40');
   SetBtn("C_CANC", "CANCELAR PEND", C'120,90,20'); SetBtn("C_BE", "BE", C'0,105,180'); SetBtn("C_TRL", g_TrailOn ? "TRAIL: ON" : "TRAIL: OFF", g_TrailOn ? on : off); SetBtn("C_REVP", "REVERTER", C'130,60,160');
   SetBtn("C_SMASTER", g_stAtivo ? "SETUPS: ON" : "SETUPS: OFF", g_stAtivo ? on : off); SetBtn("C_SENT", g_stEntra ? "ENTRA: ON" : "ENTRA: OFF", g_stEntra ? on : C'170,40,40');
   for(int s = 1; s <= 10; s++) SetBtn("C_T" + IntegerToString(s), "#" + IntegerToString(s) + " " + g_stCod[s], g_stOn[s] ? on : off);
   SetBtn("D_HA", g_10sHA ? "10s HA: ON" : "10s HA: OFF", g_10sHA ? C'130,60,160' : off); SetBtn("D_ST", g_10sSetas ? "10s SETAS" : "10s S/SET", g_10sSetas ? on : off);
   SetBtn("D_NV", IntegerToString(g_Qtd10s), C'35,39,46'); SetBtn("D_M1", "MA1", g_MaOn[0] ? C'0,110,130' : off); SetBtn("D_M2", "MA2", g_MaOn[1] ? C'150,120,0' : off); SetBtn("D_M3", "MA3", g_MaOn[2] ? C'130,40,130' : off);
   SetBtn("D_RAJ", g_MarcaRaj ? "RAJADA: ON" : "RAJADA: OFF", g_MarcaRaj ? C'180,120,20' : off); SetBtn("D_YR", StringFormat("Y:%.1fx", g_10Zoom), C'35,39,46');
   SetBtn("S_CEN", g_ShowCen ? "CENTRO: ON" : "CENTRO: OFF", g_ShowCen ? C'180,110,20' : on);
   SetBtn("S_ESC", g_EscalaCentro ? "ESCALA CENTRO" : "ESCALA LIVRE", g_EscalaCentro ? on : off); SetBtn("S_GRD", g_Grade ? "GRADE: ON" : "GRADE: OFF", g_Grade ? on : off);
   SetBtn("S_BG", (g_BgIdx == 0) ? "FUNDO: AZUL" : (g_BgIdx == 1 ? "FUNDO: PRETO" : "FUNDO: TRANSP"), C'60,60,100');
   SetBtn("S_QINF", g_ShowQuadroInf ? "CAIXA INF: ON" : "CAIXA INF: OFF", g_ShowQuadroInf ? on : off);
   SetBtn("A_PG", "PAG " + IntegerToString(g_PagA + 1) + "/6", C'60,60,100'); SetBtn("A_PGA", g_PagAuto ? "AUTO 10s: ON" : "AUTO 10s: OFF", g_PagAuto ? on : off);
   SetBtn("S_RSET", g_RbOn[RB_SETUP] ? "SETUPS: ON" : "SETUPS: OFF", g_RbOn[RB_SETUP] ? on : C'170,40,40');
   SetBtn("S_RAUT", g_RbOn[RB_AUTO] ? "AUTO: ON" : "AUTO: OFF", g_RbOn[RB_AUTO] ? on : C'170,40,40');
   SetBtn("S_FEL", g_FelipeMode ? "FELIPE: ON" : "FELIPE: OFF", g_FelipeMode ? C'150,110,20' : off);
   SetBtn("S_HFT", g_UseHFT ? "HFT: ON" : "HFT: OFF", g_UseHFT ? C'150,110,20' : off);
   SetBtn("S_GUI", g_ShowGuide ? "FECHAR GUIA" : "GUIA", g_ShowGuide ? C'160,90,0' : C'60,60,100'); SetBtn("S_PNL", g_ShowPanels ? "PAINEIS: ON" : "PAINEIS: OFF", g_ShowPanels ? on : C'150,110,20');
   SetBtn("L_SEL", "ALVO: " + NomePainel(g_LaySel), C'0,105,180');
   SetBtn("L_WM", "W-", C'35,39,46'); SetBtn("L_WP", "W+", C'35,39,46');
   SetBtn("L_HM", "H-", C'35,39,46'); SetBtn("L_HP", "H+", C'35,39,46');
   SetBtn("L_FM", "A-", C'35,39,46'); SetBtn("L_FP", "A+", C'35,39,46');
   SetBtn("L_COL", "COR FUNDO", C'60,60,100'); SetBtn("L_RST", "RESET LAY", C'120,90,20');
   SetBtn("C_FM", "A-", C'35,39,46'); SetBtn("C_FP", "A+", C'35,39,46');
   SetBtn("OP_SWAP", "TROCAR OP", C'130,60,160'); SetBtn("OP_UP", "OP ^", C'35,39,46'); SetBtn("OP_DN", "OP v", C'35,39,46');
   SetBtn("TEMA", g_TemaClaro ? "TEMA: CLARO" : "TEMA: ESCURO", g_TemaClaro ? C'150,140,60' : C'60,60,100');
   SetBtn("S_OP", g_ShowOper ? "OPER: ON" : "OPER: OFF", g_ShowOper ? on : C'150,110,20');
   SetBtn("MODO_HF", g_ModoHFT ? "HFT ON" : "HFT", g_ModoHFT ? C'180,120,20' : C'45,50,60');
   SetBtn("MODO_NR", g_ModoHFT ? "NORMAL" : "NORMAL ON", g_ModoHFT ? C'45,50,60' : on);
   OrganizarBotoes();
  }

void FractalAction(FractalCfg &f, const string c)
  {
   if(c == "TF") { f.tf = f.tfDef; f.offset = 0; } else if(c == "TFM") { f.tf = NextBaseTF(f.tf, -1); f.offset = 0; } else if(c == "TFP") { f.tf = NextBaseTF(f.tf, +1); f.offset = 0; }
   else if(c == "QM") f.qtd = MathMax(1, f.qtd - 1); else if(c == "QP") f.qtd = MathMin(12, f.qtd + 1); else if(c == "OL") f.offset++; else if(c == "AT") f.offset = 0; else if(c == "OR") f.offset = MathMax(0, f.offset - 1);
   else if(c == "MAC") f.cheio = !f.cheio; else if(c == "PAV") f.pavio = !f.pavio; else if(c == "L1") f.lay[0] = !f.lay[0]; else if(c == "L2") f.lay[1] = !f.lay[1]; else if(c == "L3") f.lay[2] = !f.lay[2];
   else if(c == "S10") f.s10 = !f.s10; else if(c == "YP") f.zoomY = MathMin(20.0, f.zoomY * 1.25); else if(c == "YM") f.zoomY = MathMax(0.4, f.zoomY / 1.25); else if(c == "YR") { f.zoomY = 1.0; f.panY = 0.0; }
   else if(c == "PU") f.panY -= 0.10; else if(c == "PD") f.panY += 0.10; else if(c == "PAL") f.palette = (f.palette + 1) % 3;
  }

void TratarBotao(const string b)
  {
   if(b == "L_SEL") { g_LaySel = (g_LaySel + 1) % NPAN; return; }
   if(b == "OP_SWAP") { TrocarOperBoneca(); return; }
   if(b == "OP_UP") { g_layY[6] = ClampVal(g_layY[6] - 2.0, 0.0, 100.0 - g_layH[6]); return; }
   if(b == "OP_DN") { g_layY[6] = ClampVal(g_layY[6] + 2.0, 0.0, 100.0 - g_layH[6]); return; }
   if(b == "S_OP") { g_ShowOper = !g_ShowOper; return; }
   if(b == "TEMA") { g_TemaClaro = !g_TemaClaro; ChartSetInteger(0, CHART_COLOR_BACKGROUND, g_TemaClaro ? C'236,239,244' : clrBlack); return; }
   if(b == "MODO_HF") { g_ModoHFT = true; g_UseHFT = true; g_RajadaAuto = MathMax(2, InpRajadaAuto); g_ShowCen = false; AddLog("Modo HFT ativado"); return; }
   if(b == "MODO_NR") { g_ModoHFT = false; g_UseHFT = false; g_RajadaAuto = 1; g_ShowCen = true; AddLog("Modo NORMAL ativado"); return; }
   if(b == "O_ZON") { g_OperZonas = !g_OperZonas; EscanearSMC(); return; }
   if(b == "L_WM") { g_layW[g_LaySel] = ClampVal(g_layW[g_LaySel] - InpPassoLargura, 5.0, 100.0 - g_layX[g_LaySel]); return; }
   if(b == "L_WP") { g_layW[g_LaySel] = ClampVal(g_layW[g_LaySel] + InpPassoLargura, 5.0, 100.0 - g_layX[g_LaySel]); return; }
   if(b == "L_HM") { g_layH[g_LaySel] = ClampVal(g_layH[g_LaySel] - InpPassoAltura, 3.0, 100.0 - g_layY[g_LaySel]); return; }
   if(b == "L_HP") { g_layH[g_LaySel] = ClampVal(g_layH[g_LaySel] + InpPassoAltura, 3.0, 100.0 - g_layY[g_LaySel]); return; }
   if(b == "L_FM") { g_PanFont[g_LaySel] = MathMax(7, g_PanFont[g_LaySel] - 1); return; }
   if(b == "L_FP") { g_PanFont[g_LaySel] = MathMin(28, g_PanFont[g_LaySel] + 1); return; }
   if(b == "L_COL") { CiclarCor(g_LaySel); return; }
   if(b == "L_RST") { ResetLayout(); return; }
   if(b == "C_FM") { g_PanFont[2] = MathMax(7, g_PanFont[2] - 1); return; }
   if(b == "C_FP") { g_PanFont[2] = MathMin(28, g_PanFont[2] + 1); return; }
   if(b == "A_PG") { g_PagA = (g_PagA + 1) % 6; return; }
   if(b == "A_PGA") { g_PagAuto = !g_PagAuto; return; }
   string pre = StringSubstr(b, 0, 2);
   if(pre == "A_") { FractalAction(g_F[0], StringSubstr(b, 2)); return; }
   if(pre == "B_") { FractalAction(g_F[1], StringSubstr(b, 2)); return; }
   if(pre == "M_") { FractalAction(g_F[2], StringSubstr(b, 2)); return; }
   if(pre == "O_") { FractalAction(g_F[3], StringSubstr(b, 2)); return; }
   if(b == "C_G1") g_GrpOn[1] = !g_GrpOn[1]; else if(b == "C_G2") g_GrpOn[2] = !g_GrpOn[2]; else if(b == "C_G3") g_GrpOn[3] = !g_GrpOn[3]; else if(b == "C_G4") g_GrpOn[4] = !g_GrpOn[4];
   else if(b == "C_AUTO") { g_AutoTrade = !g_AutoTrade; AddLog(g_AutoTrade ? "AUTO ON" : "AUTO OFF"); }
   else if(b == "C_D5") DisparoManual(true, 5); else if(b == "C_S5") DisparoManual(false, 5); else if(b == "C_FECHAR") FecharTudo();
   else if(b == "C_UT") g_UseUT = !g_UseUT; else if(b == "C_SR") g_UseSR = !g_UseSR; else if(b == "C_MAS") g_UseMAStop = !g_UseMAStop;
   else if(b == "C_STP") g_SmartTP = !g_SmartTP; else if(b == "C_STS") g_SmartSL = !g_SmartSL;
   else if(b == "C_LP") g_Lote = NormLot(g_Lote + 0.01); else if(b == "C_LM") g_Lote = NormLot(g_Lote - 0.01);
   else if(b == "C_AP") g_AlvoUSD += 1.0; else if(b == "C_AM") g_AlvoUSD = MathMax(1.0, g_AlvoUSD - 1.0);
   else if(b == "C_RP") g_RajadaAuto = MathMin(20, g_RajadaAuto + 1); else if(b == "C_RM") g_RajadaAuto = MathMax(1, g_RajadaAuto - 1);
   else if(b == "C_BUY") EnviarMercado(true, NormLot(g_Lote), "MANUAL BUY"); else if(b == "C_SELL") EnviarMercado(false, NormLot(g_Lote), "MANUAL SELL");
   else if(b == "C_GBUY") GridPendentes(true); else if(b == "C_GSELL") GridPendentes(false); else if(b == "C_CANC") CancelarPendentes();
   else if(b == "C_BE") BreakEvenTodas(); else if(b == "C_TRL") g_TrailOn = !g_TrailOn; else if(b == "C_REVP") ReverterPosicao();
   else if(b == "C_SMASTER") g_stAtivo = !g_stAtivo; else if(b == "C_SENT") g_stEntra = !g_stEntra;
   else if(StringSubstr(b, 0, 3) == "C_T") { int sn = (int)StringToInteger(StringSubstr(b, 3)); if(sn >= 1 && sn <= 10) g_stOn[sn] = !g_stOn[sn]; }
   else if(b == "D_HA") { g_10sHA = !g_10sHA; g_last10 = 0; Calc10s(); } else if(b == "D_ST") g_10sSetas = !g_10sSetas;
   else if(b == "D_NP") { g_Qtd10s = MathMin(150, g_Qtd10s + 5); g_last10 = 0; Calc10s(); } else if(b == "D_NM") { g_Qtd10s = MathMax(15, g_Qtd10s - 5); g_last10 = 0; Calc10s(); }
   else if(b == "D_M1") g_MaOn[0] = !g_MaOn[0]; else if(b == "D_M2") g_MaOn[1] = !g_MaOn[1]; else if(b == "D_M3") g_MaOn[2] = !g_MaOn[2];
   else if(b == "D_RAJ") g_MarcaRaj = !g_MarcaRaj; else if(b == "D_YP") g_10Zoom *= 1.25; else if(b == "D_YM") g_10Zoom /= 1.25; else if(b == "D_YR") g_10Zoom = 1.0;
   else if(b == "S_ESC") g_EscalaCentro = !g_EscalaCentro; else if(b == "S_GRD") g_Grade = !g_Grade; else if(b == "S_BG") g_BgIdx = (g_BgIdx + 1) % 3;
   else if(b == "S_QINF") g_ShowQuadroInf = !g_ShowQuadroInf;
   else if(b == "S_CEN") g_ShowCen = !g_ShowCen; else if(b == "S_RSET") g_RbOn[RB_SETUP] = !g_RbOn[RB_SETUP]; else if(b == "S_RAUT") g_RbOn[RB_AUTO] = !g_RbOn[RB_AUTO];
   else if(b == "S_FEL") { g_FelipeMode = !g_FelipeMode; CalcFelipe(); }
   else if(b == "S_HFT") g_UseHFT = !g_UseHFT; else if(b == "S_GUI") g_ShowGuide = !g_ShowGuide;
   else if(b == "S_PNL") { g_ShowPanels = !g_ShowPanels; }
  }

void Refresh() { AtualizarTextos(); DesenharTudo(); ChartRedraw(); }
void VerificarCliquesTestador() { for(int i = 0; i < g_nb; i++) { string obj = P + g_bn[i]; if(ObjectGetInteger(0, obj, OBJPROP_STATE)) { ObjectSetInteger(0, obj, OBJPROP_STATE, false); TratarBotao(g_bn[i]); Refresh(); } } }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_OBJECT_DRAG && (StringFind(sparam, P + "MOVE") == 0 || StringFind(sparam, P + "SIZE") == 0)) AtualizarAlcaArrastada(sparam);
   else if(id == CHARTEVENT_CHART_CHANGE && Geometria()) Refresh();
   else if(id == CHARTEVENT_OBJECT_CLICK && StringFind(sparam, P) == 0) { ObjectSetInteger(0, sparam, OBJPROP_STATE, false); TratarBotao(StringSubstr(sparam, StringLen(P))); Refresh(); }
  }

void CalcAll() { CalcSignals(); CalcSR(); CalcBias(); CalcForca(); CalcMatrizV18(); }

void InitFractal(FractalCfg &f, const ENUM_TIMEFRAMES tf, const int qtd, const bool cheio)
  {
   f.tf = tf; f.tfDef = tf; f.qtd = MathMax(1, MathMin(12, qtd)); f.offset = 0; f.palette = 0; f.opac = 225; f.gap = 10;
   f.fonte = MathMax(8, MathMin(15, InpFonteGeral - 1)); f.cheio = cheio; f.pavio = true; f.s10 = true;
   f.lay[0] = true; f.lay[1] = true; f.lay[2] = true; f.zoomY = 1.0; f.panY = 0.0;
  }

void Passo()
  {
   datetime b0 = iTime(_Symbol, _Period, 0);
   if(b0 != g_lastBar) { g_lastBar = b0; CalcAll(); }
   CalcForca(); Calc10s();
   if(g_stAtivo) { datetime bs = iTime(_Symbol, InpSetupTF, 0); if(bs != g_stLastBar) { g_stLastBar = bs; DetectarSetups(); } ChecarSetups(); }
   CalcFelipe(); CalcMatrizV18(); AtualizarMetricas(); Automacao(); ProtegerMetaManual();
   datetime bo = iTime(_Symbol, InpOperTF, 0);
   if(bo != g_UltBarraOper) { g_UltBarraOper = bo; EscanearSMC(); }
   if(g_TrailOn) TrailingTodas();
  }

int OnInit()
  {
   if(InpContaPermitida > 0 && AccountInfoInteger(ACCOUNT_LOGIN) != InpContaPermitida) return INIT_FAILED;
   trade.SetExpertMagicNumber(InpMagic); trade.SetDeviationInPoints(InpSlippage); trade.SetTypeFillingBySymbol(_Symbol);

   hEMA20  = iMA(_Symbol, _Period, 20, 0, MODE_EMA, PRICE_CLOSE);
   hEMA50  = iMA(_Symbol, _Period, 50, 0, MODE_EMA, PRICE_CLOSE);
   hEMA200 = iMA(_Symbol, _Period, 200, 0, MODE_EMA, PRICE_CLOSE);
   hEMA_H1 = iMA(_Symbol, PERIOD_H1, 20, 0, MODE_EMA, PRICE_CLOSE);
   hEMA_H4 = iMA(_Symbol, PERIOD_H4, 20, 0, MODE_EMA, PRICE_CLOSE);

   g_layoutReady = false; for(int rr = 0; rr < RB_N; rr++) g_RbOn[rr] = true;
   InitFractal(g_F[2], InpTFDirecao, InpCentroQtd, true);
   InitFractal(g_F[3], InpOperTF, InpOperQtd, true);
   g_ShowOper = InpMostrarOper; g_OperZonas = InpOperZonas; g_OperSweep = InpOperSweep;
   g_OperBreaker = InpOperBreaker; g_OperFibo = InpOperFibo; g_OperMaxZonas = MathMax(1, InpOperMaxZonas);
   g_TemaClaro = InpTemaClaro; g_ModoHFT = InpModoHFT;
   if(g_ModoHFT) { g_UseHFT = true; g_RajadaAuto = MathMax(2, InpRajadaAuto); }
   EscanearSMC();
   g_AutoTrade = InpAuto; g_10sHA = Inp10sHeikenAshi; g_10sSetas = Inp10sSetasUT;
   g_Qtd10s = MathMax(15, MathMin(150, InpQtdCandles10s)); g_EscalaCentro = InpEscalaCentro;
   g_ShowQuadroInf = InpQuadroInferiorVis;
   g_ShowCen = false;
   g_Lote = NormLot(InpLote); g_AlvoUSD = InpAlvoUSD; g_DistPend = InpDistPend; g_GridN = InpGridN; g_GridDist = InpGridDist; g_RajadaAuto = MathMax(1, InpRajadaAuto);
   g_MaOn[0] = true; g_MaOn[1] = true; g_MaOn[2] = true;
   g_GrpOn[0] = true; g_GrpOn[1] = false; g_GrpOn[2] = false; g_GrpOn[3] = true; g_GrpOn[4] = false;
   double zooms[NPAN] = {InpZoomA, InpZoomB, InpZoomC, InpZoomD, 1.0, InpZoomCen, 1.0};
   for(int p = 0; p < NPAN; p++) g_PanFont[p] = MathMax(8, (int)MathRound(InpFonteGeral * zooms[p]));
   g_PanFont[2] = MathMax(8, InpFonteMatrizC);
   g_LaySel = MathMax(0, MathMin(NPAN - 1, InpPainelSelecionado));
   g_panBg[0] = InpCorFundoA; g_panBg[1] = InpCorFundoB; g_panBg[2] = InpCorFundoC;
   g_panBg[3] = InpCorFundoD; g_panBg[4] = InpCorFundoBar; g_panBg[5] = InpCorFundoCen;
   g_dayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   g_dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   g_MaxEquity = MathMax(g_dayStartEquity, g_dayStartBalance);
   g_dayStamp = -1;
   ContarBE(); SaudeIndicadores();
   for(int q = 1; q <= 10; q++) { g_stOn[q] = true; g_stCount[q] = 0; }
   g_stAtivo = InpSetupsAtivos; g_stEntra = InpSetupEntra; g_stOrdens = MathMax(1, MathMin(10, InpSetupOrdens));
   ChartSetInteger(0, CHART_SCALE, 3);
   InitFractal(g_F[0], InpA_TF, InpA_Qtd, true); InitFractal(g_F[1], InpB_TF, InpB_Qtd, false);

   ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, g_TemaClaro ? C'236,239,244' : clrBlack);
   ChartSetInteger(0, CHART_COLOR_CANDLE_BULL, C'22,163,74');
   ChartSetInteger(0, CHART_COLOR_CANDLE_BEAR, C'220,38,38');
   ChartSetInteger(0, CHART_SHOW_PRICE_SCALE, InpMostrarEscalaPreco);
   ChartSetInteger(0, CHART_SHOW_DATE_SCALE, true);
   ChartSetInteger(0, CHART_SHOW_TRADE_LEVELS, true);
   ChartSetInteger(0, CHART_SHOW_TRADE_HISTORY, true);
   ChartSetInteger(0, CHART_SHIFT, true);
   ChartSetDouble(0, CHART_SHIFT_SIZE, ClampVal(InpMargemDirPx / 5.0, 10.0, 50.0));
   ChartSetInteger(0, CHART_AUTOSCROLL, true);

   if(!Geometria()) { g_W = 1200; g_H = 800; }
   for(int p = 0; p < NPAN; p++) EnsureCanvas(p);
   CriarPainel(); AtualizarTextos(); CalcAll(); g_lastBar = iTime(_Symbol, _Period, 0); Calc10s(); CalcMatrizV18();
   AddLog("MATRIOSHKA V26 OPER iniciado");
   EventSetMillisecondTimer(350); DesenharTudo(); ChartRedraw();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   for(int p = 0; p < NPAN; p++) if(g_cvOk[p]) g_cv[p].Destroy();
   ObjectsDeleteAll(0, P);
   IndicatorRelease(hEMA20); IndicatorRelease(hEMA50); IndicatorRelease(hEMA200); IndicatorRelease(hEMA_H1); IndicatorRelease(hEMA_H4);
   ChartSetInteger(0, CHART_SCALEFIX, false); ChartSetInteger(0, CHART_SHOW_PRICE_SCALE, true); ChartSetInteger(0, CHART_SHOW_DATE_SCALE, true); ChartRedraw();
  }

ulong g_pgLastRotTick = 0;

void OnTick()
  {
   if(MQLInfoInteger(MQL_TESTER)) VerificarCliquesTestador();
   Passo();
   if(MQLInfoInteger(MQL_TESTER)) { ulong now = GetTickCount(); if(now - g_lastDraw > 300) { g_lastDraw = now; DesenharTudo(); ChartRedraw(); } }
  }

void OnTimer()
  {
   if(g_PagAuto && GetTickCount() - g_pgLastRotTick > 10000) { g_pgLastRotTick = GetTickCount(); g_PagA = (g_PagA + 1) % 6; }
   Passo(); DesenharTudo(); ChartRedraw();
  }
//+------------------------------------------------------------------+
