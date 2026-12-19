//+------------------------------------------------------------------+
//|                                              MATRIOSHKA_V7.1.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                              MATRIOSHKA_V7.1.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka PRO - Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "7.10"
#property description "Matrioshka fractal + votacao (UT/HMA/AI_MA/Micro10s/Forca/Camadas/SR/ORB/Extras) + modo reversao + ordens manuais + licenca"

#include <Canvas\Canvas.mqh>
#include <Trade\Trade.mqh>
// OBS: o arquivo Impulso10s.mqh NAO e mais necessario (os candles de 10s agora sao montados aqui dentro).

//--- LICENCA ---------------------------------------------------------
#define LIC_EXPIRA   D'2027.01.01 00:00'   // expiracao da licenca
#define LIC_HASH 177697                     // = login e senha vazios
//#define LIC_HASH     0                      // 0 = modo desenvolvedor (imprime o hash no Diario). Cole aqui o hash gerado.
#define EXT_N        3                      // quantidade de slots de indicadores extras
#define NBTN_MAX     120
#define NVOTOS       16                     // maximo de votantes
#define NGD          30                     // posicoes acompanhadas pela gestao em dolares

enum ENUM_BG_MODE  { BG_CHART = 0, BG_CUSTOM = 1, BG_TRANSP = 2 };
enum ENUM_EXT_MODE { EXT_OFF = 0, EXT_GATILHO = 1, EXT_CONFIRMA = 2 };

//--- INPUTS DE IDENTIDADE E LICENÇA
input group "=== LICENÇA E IDENTIDADE ==="
input string InpNomeAutor   = "Fabiano Correia Pires Monteiro";
input datetime InpDataExpira = D'2027.01.01 00:00'; // Data de Expiração

//--- INPUTS DA GESTÃO FINANCEIRA (DÓLARES)
input group "=== GESTÃO DE RISCO EM DÓLARES ==="
input ulong  InpMagic        = 20260101;
input double InpLoteFixo     = 0.01;     // Lote Mínimo
input double InpTrailStart   = 0.75;     // (reserva) Trailing Start (US$)
input double InpTrailStep    = 1.25;     // (reserva) Trailing Step (US$)
input double InpTrailStepLock= 1.75;     // Trailing Step após bater a meta (US$)

input group "=== GESTAO EM DOLARES (AUTOMATICA) ==="
input bool   InpTrailUSDAtivo = true;  // Liga a gestao em dolares (trailing + breakeven) no modo automatico
input double InpTrailStartUSD = 0.75;  // Ativa o trailing com este lucro
input double InpTrailStepUSD  = 1.25;  // Distancia do trailing inicial (US$ atras do preco)
input double InpMetaUSD       = 5.00;  // Meta: ao atingir, move stop p/ entrada e usa o passo "Lock"

//--- INPUTS DA VOTAÇÃO (CENTRAL DE CONSENSO)
input group "=== CENTRAL DE VOTAÇÃO ==="
input int    InpMinVotosCompra = 4;      // Mínimo de Votos p/ Compra
input int    InpMinVotosVenda  = 4;      // Mínimo de Votos p/ Venda
input int    InpMaxVotosContra = 1;      // Máximo de votos contra permitido
input bool   InpGatilhoConsenso= false;  // Entrar também só pelo consenso (sem esperar seta do UT)
input int    InpPesoUT         = 1;      // Peso: UT Bot
input int    InpPesoHMA        = 1;      // Peso: Hull MA
input int    InpPesoMA         = 1;      // Peso: AI_MA
input int    InpPesoS10        = 1;      // Peso: Micro tendência 10s
input int    InpPesoForca      = 1;      // Peso: Força/Volume
input int    InpPesoBias       = 1;      // Peso: Camadas (Matrioshka)
input int    InpPesoSR         = 1;      // Peso: Suporte/Resistência
input int    InpPesoORB        = 1;      // Peso: ORB
input int    InpPesoExtras     = 1;      // Peso: indicadores extras
input int    InpSpreadMaxPts   = 0;      // Spread máximo em pontos (0 = desligado)
input double InpMetaDiaUSD     = 0.0;    // Para de operar ao lucrar no dia (0 = desligado)
input double InpPerdaDiaUSD    = 0.0;    // Para de operar ao perder no dia (0 = desligado)
input string InpCaminhoAI_MA   = "Indicadores Novos\\AI_MA"; // Caminho AI_MA (reserva)
input string InpCaminhoCIW     = "Indicadores Novos\\CIW_UTBOT_INDICADOR"; // Caminho CIW (reserva)
input string InpCaminhoSR      = "Indicadores Novos\\Adaptive_Suport_Resistence"; // Caminho S/R (reserva)
input string InpCaminhoSetas   = "Indicadores Novos\\Indicador_Grafico_Setas_Timer_Pro"; // Caminho Setas (reserva)

input group "=== MICRO TENDENCIA 10 SEGUNDOS (HFT) ==="
input bool   InpUsarS10       = true;  // Votar com base nos candles de 10s
input int    InpS10MinCandles = 3;     // Candles de 10s alinhados para voto
input int    InpS10EmaRapida  = 9;     // EMA Rápida (10s)
input int    InpS10EmaLenta   = 21;    // EMA Lenta (10s)

input group "=== MODO REVERSAO (EXTREMO DA FORCA) ==="
input bool   InpRevAtivo      = false; // Liga entradas por reversao do extremo da forca
input bool   InpRevSoReversao = false; // TRUE = desliga a entrada por tendencia (votacao) e usa so a reversao
input double InpRevExtremo    = 80.0;  // Forca do lado oposto considerada extrema (%)
input double InpRevVirada     = 55.0;  // Forca minima do novo lado na virada (%)
input int    InpRevJanela     = 3;     // Velas anteriores onde procurar o extremo
input bool   InpRevVelaViva   = false; // Virada pela vela viva (mais rapido, mais ruido)
input bool   InpRevExigeSR    = false; // Exige estar perto de zona S/R do lado certo
input int    InpRevMaxPos     = 3;     // Maximo de posicoes no modo reversao
input int    InpRevOrdens     = 1;     // Ordens a mercado por sinal (rajada)
input bool   InpRevGrid       = false; // Alem disso, coloca grid de limites contra (CUIDADO)

//--- Entradas --------------------------------------------------------
input group "=== LICENCA ==="
input string          InpLogin             = "";         // Login da licenca
input string          InpSenha             = "";         // Senha da licenca
input long            InpContaPermitida    = 0;          // Conta MT5 permitida (0 = qualquer)

input group "=== OPERACAO ==="
input double          InpLote              = 0.01;       // Lote
input double          InpAlvoUSD           = 5.0;        // Alvo por operacao (US$)
input double          InpStopUSD           = 5.0;        // Stop padrao (US$)
input double          InpStopMinUSD        = 2.0;        // Stop inteligente: minimo (US$)
input double          InpStopMaxUSD        = 8.0;        // Stop inteligente: maximo (US$)
input double          InpMinRR             = 0.6;        // Automacao: relacao minima alvo/stop
input bool            InpStopInteligente   = true;       // Stop segue estrutura (UT trail / AI_MA)
input bool            InpAlvoInteligente   = true;       // Alvo respeita barreiras (S/R, maxima/minima macro)
input int             InpDistPend          = 300;        // Distancia das ordens pendentes (pontos)
input int             InpOffsetStopLimit   = 100;        // Stop Limit: distancia gatilho->limite (pontos)
input int             InpGridN             = 5;          // Grid/Rajada: quantidade de ordens
input int             InpGridDist          = 200;        // Grid: distancia entre ordens (pontos)
input int             InpPassoPontos       = 50;         // Passo dos botoes de distancia (pontos)
input int             InpSlippage          = 30;         // Slippage (pontos)
input int             InpTrailInicio       = 50;         // Trailing (botao TRAIL): inicia com lucro de (pontos)
input int             InpTrailDist         = 150;        // Trailing (botao TRAIL): distancia do preco (pontos)
input bool            InpGrafPrincipal     = true;       // Desenhar indicadores no GRAFICO principal
input bool            InpModoManual        = false;      // Modo manual assistido (TRUE = sem entradas automaticas)
input double          InpMetaDisparoUSD    = 5.0;        // Meta minima agregada da sequencia manual
input bool            InpDeixarLucroCorrer = true;       // Mantem a operacao se o lucro continuar
input double          InpTravaLucroUSD     = 2.0;        // Recuo financeiro apos a meta (protecao)

input group "=== AUTOMACAO ==="
input bool            InpAuto              = false;      // Automacao ligada ao iniciar (false = voce liga no botao AUTO)
input int             InpMaxPos            = 1;          // Maximo de posicoes abertas (automacao)
input double          InpVolMin            = 0.8;        // Filtro: volume relativo minimo
input double          InpForcaMin          = 55.0;       // Voto de forca: forca minima do lado (%)
input int             InpBiasMin           = 1;          // Voto das camadas: soma minima de candles a favor

input group "=== UT BOT + HULL + ORB ==="
input bool            InpUsarUT            = true;       // Usar UT Bot como gatilho
input double          InpUtKey             = 3.0;        // UT Key (sensibilidade)
input int             InpUtAtr             = 1;          // UT ATR periodo
input bool            InpUsarHA            = false;      // Fonte Heikin Ashi
input bool            InpFiltroHMA         = true;       // Hull MA vota
input int             InpHmaPeriodo        = 31;         // Hull MA periodo
input bool            InpMostrarORB        = true;       // Mostrar ORB high/low
input string          InpOrbSessao         = "1010-1015";// ORB sessao (HHMM-HHMM, hora do servidor)

input group "=== STOP AI_MA ==="
input bool            InpMostrarMAStop     = true;       // Mostrar stop da media
input int             InpMaLen             = 14;         // Periodo da media (SMMA/RMA)
input double          InpMaGapAtr          = 0.10;       // Folga do stop em ATR

input group "=== SUPORTE/RESISTENCIA ADAPTATIVO ==="
input bool            InpMostrarSR         = true;       // Mostrar zonas S/R
input int             InpSRLookback        = 1200;       // Barras analisadas
input int             InpSRPivot           = 3;          // Pivot (barras de cada lado)
input int             InpSRAtr             = 14;         // ATR
input double          InpSRWidthATR        = 0.18;       // Meia largura da zona (ATR)
input double          InpSRMergeATR        = 0.35;       // Distancia de fusao (ATR)
input int             InpSRReactionBars    = 8;          // Barras para medir rejeicao
input int             InpSRMaxZones        = 3;          // Zonas por lado
input int             InpSRMinTouches      = 2;          // Toques minimos
input uchar           InpSROpac            = 60;         // Opacidade das zonas
input color           InpSRColSup          = clrMediumSeaGreen; // Cor suporte
input color           InpSRColRes          = clrIndianRed;      // Cor resistencia

input group "=== RADAR DE FORCA / RELOGIO ==="
input bool            InpMostrarHUD        = true;       // Mostrar radar de forca
input int             InpPeriodoATR        = 14;         // ATR do radar
input double          InpInerciaATR        = 0.30;       // Limite de inercia (x ATR)
input int             InpMediaVol          = 25;         // Media de volume

input group "=== INDICADORES EXTRAS (iCustom) ==="
input int             InpExtJanela         = 3;          // Janela (barras) para confirmar sinal
input ENUM_EXT_MODE   InpExt1Modo          = EXT_OFF;    // Extra 1: modo
input string          InpExt1Path          = "";         // Extra 1: caminho (ex: Indicadores\\MeuInd)
input int             InpExt1BufC          = 0;          // Extra 1: buffer compra
input int             InpExt1BufV          = 1;          // Extra 1: buffer venda
input ENUM_EXT_MODE   InpExt2Modo          = EXT_OFF;    // Extra 2: modo
input string          InpExt2Path          = "";         // Extra 2: caminho
input int             InpExt2BufC          = 0;          // Extra 2: buffer compra
input int             InpExt2BufV          = 1;          // Extra 2: buffer venda
input ENUM_EXT_MODE   InpExt3Modo          = EXT_OFF;    // Extra 3: modo
input string          InpExt3Path          = "";         // Extra 3: caminho
input int             InpExt3BufC          = 0;          // Extra 3: buffer compra
input int             InpExt3BufV          = 1;          // Extra 3: buffer venda

input group "=== TIMEFRAMES (MATRIOSHKA) ==="
input bool            InpAutoTF            = true;       // Automatico (segue o TF do grafico)
input bool            InpIncluirTFGrafico  = false;      // Auto: incluir TF do grafico como camada
input ENUM_TIMEFRAMES InpManualMacro       = PERIOD_H1;  // Manual: TF macro

input group "=== VISUAL ==="
input int             InpQtdPrincipal      = 5;          // Candles macro (1 a 12)
input bool            InpMacroPreenchido   = false;      // Macro preenchido
input bool            InpMostrarPavios     = true;       // Mostrar pavios
input uchar           InpOpacidadeCheio    = 255;        // Opacidade dos corpos cheios
input bool            InpMostrarS10        = false;      // Camada de 10 segundos (macro <= M15)
input int             InpFonteLegenda      = 14;         // Fonte da legenda
input int             InpFonteData         = 11;         // Fonte da data/hora
input double          InpPassoZoomY        = 1.25;       // Passo do zoom vertical
input int             InpAlturaPct         = 55;         // Altura inicial do painel (% do grafico)
input int             InpLarguraPct        = 100;        // Largura inicial do painel (% do grafico)

input group "=== FUNDO ==="
input ENUM_BG_MODE    InpBgMode            = BG_TRANSP;  // Modo do fundo
input color           InpCorFundo          = clrWhite;   // Cor do fundo (personalizada)
input uchar           InpFundoOpacidade    = 255;        // Opacidade do fundo personalizado
input color           InpCorTexto          = clrNONE;    // Cor do texto (clrNONE = automatica)
input color           InpCorBordaCheio     = clrBlack;   // Borda dos candles cheios
input bool            InpDesenharAtras     = false;      // Desenhar atras dos candles do grafico

input group "=== CORES ==="
input color           InpMacroAlta         = C'22,163,74';
input color           InpMacroBaixa        = C'220,38,38';
input color           InpSub1Alta          = C'16,120,55';
input color           InpSub1Baixa         = C'185,28,28';
input color           InpSub2Alta          = C'2,132,199';
input color           InpSub2Baixa         = C'217,119,6';
input color           InpMicroAlta         = C'14,165,233';
input color           InpMicroBaixa        = C'234,179,8';

input group "=== FEED PARA O HTML (TV) ==="
input bool            InpFeed              = true;       // Gravar feed JSON em MQL5\\Files
input string          InpFeedArquivo       = "matrioshka_feed.json"; // Nome do arquivo (ex: tv\\matrioshka_feed.json)

//--- Estado geral ----------------------------------------------------
CCanvas  ExtCanvas;
CTrade   trade;
string   P = "BR5_";
bool     g_CanvasOk = false;
bool     g_LicOk    = false;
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
int      g_TopY = 60, g_BotMargin = 50;
int      g_FontAdj = 0;
int      g_FooterFontSize = 9;
bool     g_ShowFooter = true;

//--- geometria do painel
int      g_W = 0, g_H = 0;
int      g_CvX = 0, g_CvY = 0, g_CvW = 0, g_CvH = 0;
double   g_UIScale = 1.0;       // escala visual do painel/canvas (responsiva)
int      g_BtnH = 24, g_BtnGap = 3, g_BtnFont = 8;
int      g_WPct = 100, g_HPct = 55;
int      g_CandleX1[], g_CandleX2[];

//--- botoes
string   g_bn[NBTN_MAX];
int      g_bw[NBTN_MAX];
int      g_bg[NBTN_MAX];
int      g_nb = 0;
bool     g_GrpOn[5];

//--- modulos (toggles em tempo de execucao)
bool     g_AutoTrade = false;
bool     g_ManualLock = false;       // trava para novos disparos apos meta/protecao
bool     g_MetaAtingida = false;     // meta minima ja foi alcancada
bool     g_GridArmado = false;       // preparacao manual, sem envio de ordens
double   g_PicoLucroUSD = 0.0;        // maior lucro aberto da sequencia
bool     g_UseUT = true, g_UseHMA = true, g_UseORB = true, g_UseSR = true, g_UseMAStop = true;
bool     g_UseHUD = true, g_UseHA = false, g_SmartTP = true, g_SmartSL = true;

//--- parametros de operacao em tempo de execucao
double   g_Lote = 0.01, g_AlvoUSD = 5.0;
int      g_DistPend = 300, g_GridN = 5, g_GridDist = 200;
bool     g_GridStop = false;

//--- sinais
double   g_trail = 0, g_hma = 0, g_orbH = 0, g_orbL = 0, g_aimaStop = 0, g_atrNow = 0;
int      g_utPos = 0, g_aimaDir = 0;
bool     g_hmaUp = false, g_sigBuy = false, g_sigSell = false;
datetime g_sigT[];
int      g_sigD[];
double   g_sigP[];
int      g_bias = 0;
datetime g_lastBar = 0, g_lastTradeBar = 0, g_lastRevBar = 0;

//--- forca (vela viva = HUD; vela fechada = filtro)
double   g_fC = 50, g_fV = 50, g_vol = 1.0; string g_cls = "ANALISANDO"; color g_clsCor = clrSilver;
double   g_cfC = 50, g_cfV = 50, g_cvol = 1.0;

//--- votacao
int      g_vBuy = 0, g_vSell = 0, g_vN = 0;
string   g_vNome[NVOTOS];
int      g_vVal[NVOTOS];
string   g_vDecisao = "AGUARDA";
int      g_s10Cache = 0;
datetime g_s10Time = 0;

//--- gestao em dolares (estado por posicao)
ulong    g_gdTk[NGD];
bool     g_gdMeta[NGD];
int      g_gdN = 0;

//--- S/R
struct PriceZone { double center, half_width, rej_sum; int touches; datetime newest, oldest; double score; };
PriceZone g_zones[];
double   g_srC[], g_srHW[], g_srScore[];
bool     g_srSup[];
int      g_srT[];
int      g_srN = 0;

//--- extras
int      g_extH[EXT_N];
bool     g_extTB[EXT_N], g_extTS[EXT_N], g_extCB[EXT_N], g_extCS[EXT_N];

int      g_tick = 0;
bool     g_ShowGraf = true, g_ScaleLvl = true, g_TrailOn = false;
#define  NG 200
datetime g_aT[];
double   g_aTrail[], g_aHma[], g_aMa[];
bool     g_aUp[];
int      g_aPos[];
int      g_aN = 0;

//+------------------------------------------------------------------+
//| Licenca                                                           |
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
   if(TimeCurrent() >= LIC_EXPIRA)
     { msg = "Licenca EXPIRADA (01/01/2027)"; return false; }
   if(InpContaPermitida > 0 && AccountInfoInteger(ACCOUNT_LOGIN) != InpContaPermitida)
     { msg = "Conta MT5 nao autorizada"; return false; }
   ulong h = HashStr(InpLogin + "|" + InpSenha);
   if(LIC_HASH == 0)
     {
      Print("MODO DESENVOLVEDOR - hash do login/senha digitados = ", (string)h,
            "  -> cole em #define LIC_HASH e recompile.");
      msg = "Licenca (modo desenvolvedor)";
      return true;
     }
   if(h != (ulong)LIC_HASH)
     { msg = "Login/senha invalidos"; return false; }
   msg = "Licenca OK ate 01/01/2027";
   return true;
  }

//+------------------------------------------------------------------+
//| Utilidades                                                        |
//+------------------------------------------------------------------+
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

color CorFundoAtual()
  {
   if(g_BgMode == BG_CUSTOM) return InpCorFundo;
   return (color)ChartGetInteger(0, CHART_COLOR_BACKGROUND);
  }

color CorTextoAtual()
  {
   if(InpCorTexto != clrNONE) return InpCorTexto;
   color bg = CorFundoAtual();
   int r = (int)(bg & 0xFF), g = (int)((bg >> 8) & 0xFF), b = (int)((bg >> 16) & 0xFF);
   double lum = 0.299 * r + 0.587 * g + 0.114 * b;
   return (lum > 140.0) ? clrBlack : clrWhite;
  }

double ClampVal(double v, double mn, double mx)
  {
   if(v < mn) return mn;
   if(v > mx) return mx;
   return v;
  }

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
      int s = PeriodSeconds(_Period);
      int im = nb - 1;
      for(int i = 0; i < nb; i++)
         if(PeriodSeconds(g_Base[i]) > s) { im = i; break; }
      g_LTF[g_LN++] = g_Base[im];
      if(InpIncluirTFGrafico && s < PeriodSeconds(g_Base[im]))
         g_LTF[g_LN++] = _Period;
      int cnt = 0;
      for(int i = nb - 1; i >= 0 && cnt < 2 && g_LN < 4; i--)
         if(PeriodSeconds(g_Base[i]) < s) { g_LTF[g_LN++] = g_Base[i]; cnt++; }
     }
   else
     {
      int im = IndiceBase(g_ManualTF);
      if(im < 0) im = 3;
      g_LTF[g_LN++] = g_Base[im];
      for(int i = im - 1; i >= 0 && g_LN < 4; i--)
         g_LTF[g_LN++] = g_Base[i];
     }
  }

//+------------------------------------------------------------------+
//| Dinheiro <-> distancia de preco                                   |
//+------------------------------------------------------------------+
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
   if(l < mn) l = mn;
   if(l > mx) l = mx;
   return NormalizeDouble(l, 8);
  }

//+------------------------------------------------------------------+
//| ATR / WMA                                                         |
//+------------------------------------------------------------------+
double WmaOf(const double &a[], const int t, const int len)
  {
   double s = 0.0, w = 0.0;
   for(int i = 0; i < len; i++)
     {
      double ww = (double)(len - i);
      s += a[t - i] * ww;
      w += ww;
     }
   return (w == 0.0) ? 0.0 : s / w;
  }

void BuildATR(const MqlRates &r[], const int n, double &atr[], const int period)
  {
   ArrayResize(atr, n);
   ArrayInitialize(atr, 0.0);
   double run = 0.0;
   for(int i = 1; i < n; i++)
     {
      double tr = MathMax(r[i].high - r[i].low,
                  MathMax(MathAbs(r[i].high - r[i - 1].close), MathAbs(r[i].low - r[i - 1].close)));
      if(i <= period)
        {
         run += tr;
         if(i == period) atr[i] = run / period;
        }
      else
         atr[i] = (atr[i - 1] * (period - 1) + tr) / period;
     }
  }

//+------------------------------------------------------------------+
//| UT Bot + Hull MA + ORB + stop AI_MA (graf. atual, barras fechadas)|
//+------------------------------------------------------------------+
int ParseHHMM(const string v)
  {
   int n = StringLen(v);
   if(n == 4)
     {
      int h = (int)StringToInteger(StringSubstr(v, 0, 2)), m = (int)StringToInteger(StringSubstr(v, 2, 2));
      if(h < 0 || h > 23 || m < 0 || m > 59) return -1;
      return h * 60 + m;
     }
   if(n == 3)
     {
      int h = (int)StringToInteger(StringSubstr(v, 0, 1)), m = (int)StringToInteger(StringSubstr(v, 1, 2));
      if(h < 0 || h > 23 || m < 0 || m > 59) return -1;
      return h * 60 + m;
     }
   return -1;
  }

bool ParseSessao(const string text, int &a, int &b)
  {
   int dash = StringFind(text, "-");
   if(dash <= 0) return false;
   string s1 = StringSubstr(text, 0, dash), s2 = StringSubstr(text, dash + 1);
   StringTrimLeft(s1); StringTrimRight(s1); StringTrimLeft(s2); StringTrimRight(s2);
   a = ParseHHMM(s1);
   b = ParseHHMM(s2);
   return (a >= 0 && b >= 0);
  }

bool InSessao(const datetime when, const int a, const int b)
  {
   MqlDateTime dt;
   TimeToStruct(when, dt);
   int m = dt.hour * 60 + dt.min;
   if(a <= b) return (m >= a && m < b);
   return (m >= a || m < b);
  }

void CalcSignals()
  {
   MqlRates r[];
   ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, _Period, 0, 700, r);
   if(n < InpHmaPeriodo + 50) return;

   double src[], atr[], trail[], diff[], hma[], rma[], atr14[];
   int pos[];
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
      //--- fonte
      if(g_UseHA)
        {
         double nC = (r[t].open + r[t].high + r[t].low + r[t].close) / 4.0;
         double nO = (t == 0) ? (r[0].open + r[0].close) / 2.0 : (haO + haC) / 2.0;
         haO = nO; haC = nC;
         src[t] = haC;
        }
      else
         src[t] = r[t].close;

      //--- ATRs (RMA)
      double tr = (t == 0) ? (r[0].high - r[0].low)
                  : MathMax(r[t].high - r[t].low,
                    MathMax(MathAbs(r[t].high - r[t - 1].close), MathAbs(r[t].low - r[t - 1].close)));
      atr[t]   = (t == 0) ? tr : (atr[t - 1] * (atrP - 1) + tr) / atrP;
      atr14[t] = (t == 0) ? tr : (atr14[t - 1] * 13.0 + tr) / 14.0;
      rma[t]   = (t == 0) ? r[0].close : rma[t - 1] * (1.0 - alpha) + r[t].close * alpha;

      //--- UT trailing stop
      double nLoss = InpUtKey * atr[t];
      if(t == 0)
        { trail[0] = src[0] - nLoss; pos[0] = 0; }
      else
        {
         double tp = trail[t - 1], sp = src[t - 1], s = src[t];
         double tl;
         if(s > tp && sp > tp)       tl = MathMax(tp, s - nLoss);
         else if(s < tp && sp < tp)  tl = MathMin(tp, s + nLoss);
         else if(s > tp)             tl = s - nLoss;
         else                        tl = s + nLoss;
         trail[t] = tl;
         if(sp < tp && s > tp)       pos[t] = 1;
         else if(sp > tp && s < tp)  pos[t] = -1;
         else                        pos[t] = pos[t - 1];
        }

      diff[t] = 0.0;
      hma[t]  = 0.0;
     }
   //--- (Hull calculado em passo separado, pois WMA precisa de array de closes)
   double cl[];
   ArrayResize(cl, n);
   for(int t = 0; t < n; t++) cl[t] = r[t].close;
   for(int t = 0; t < n; t++)
     {
      diff[t] = 0.0;
      if(t >= InpHmaPeriodo - 1)
         diff[t] = 2.0 * WmaOf(cl, t, half) - WmaOf(cl, t, InpHmaPeriodo);
     }
   for(int t = 0; t < n; t++)
     {
      hma[t] = 0.0;
      if(t >= hmaStart) hma[t] = WmaOf(diff, t, sqn);
     }

   int c = n - 2; // ultima barra fechada
   g_utPos   = pos[c];
   g_trail   = trail[c];
   g_atrNow  = atr14[c];
   g_hma     = hma[c];
   g_hmaUp   = (c > hmaStart && hma[c] > hma[c - 1]);
   g_aimaDir = (r[c].close > rma[c]) ? 1 : -1;
   g_aimaStop = (g_aimaDir > 0) ? rma[c] - InpMaGapAtr * atr14[c] : rma[c] + InpMaGapAtr * atr14[c];

   //--- historico para desenhar no grafico principal
   int st0 = MathMax(hmaStart + 1, c - NG + 1);
   g_aN = c - st0 + 1;
   if(g_aN < 2) g_aN = 0;
   ArrayResize(g_aT, g_aN); ArrayResize(g_aTrail, g_aN); ArrayResize(g_aHma, g_aN);
   ArrayResize(g_aMa, g_aN); ArrayResize(g_aUp, g_aN); ArrayResize(g_aPos, g_aN);
   for(int j = 0; j < g_aN; j++)
     {
      int i = st0 + j;
      g_aT[j] = r[i].time; g_aTrail[j] = trail[i]; g_aHma[j] = hma[i];
      g_aUp[j] = (hma[i] > hma[i - 1]); g_aPos[j] = pos[i];
      g_aMa[j] = (r[i].close > rma[i]) ? rma[i] - InpMaGapAtr * atr14[i] : rma[i] + InpMaGapAtr * atr14[i];
     }

   //--- sinais (lista + ultima barra)
   ArrayResize(g_sigT, 0); ArrayResize(g_sigD, 0); ArrayResize(g_sigP, 0);
   g_sigBuy = false; g_sigSell = false;
   for(int i = MathMax(1, n - 400); i <= c; i++)
     {
      bool buy  = (src[i - 1] < trail[i - 1] && src[i] > trail[i]);
      bool sell = (trail[i - 1] < src[i - 1] && trail[i] > src[i]);
      if(!buy && !sell) continue;
      int k = ArraySize(g_sigT);
      ArrayResize(g_sigT, k + 1); ArrayResize(g_sigD, k + 1); ArrayResize(g_sigP, k + 1);
      g_sigT[k] = r[i].time;
      g_sigD[k] = buy ? 1 : -1;
      g_sigP[k] = buy ? r[i].low : r[i].high;
      if(i == c) { g_sigBuy = buy; g_sigSell = sell; }
     }

   //--- ORB (ultima sessao encontrada)
   g_orbH = 0; g_orbL = 0;
   int sa, sb;
   if(ParseSessao(InpOrbSessao, sa, sb))
     {
      double h = 0, l = 0;
      bool prevS = false;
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

//+------------------------------------------------------------------+
//| Suporte/Resistencia adaptativo                                    |
//+------------------------------------------------------------------+
bool PivotHigh(const MqlRates &r[], const int i, const int d)
  {
   for(int o = 1; o <= d; o++)
      if(r[i].high <= r[i - o].high || r[i].high < r[i + o].high) return false;
   return true;
  }

bool PivotLow(const MqlRates &r[], const int i, const int d)
  {
   for(int o = 1; o <= d; o++)
      if(r[i].low >= r[i - o].low || r[i].low > r[i + o].low) return false;
   return true;
  }

double RejBear(const MqlRates &r[], const int n, const int i, const double atr)
  {
   double lo = r[i].low;
   int fin = MathMin(n - 1, i + MathMax(1, InpSRReactionBars));
   for(int k = i + 1; k <= fin; k++) lo = MathMin(lo, r[k].low);
   return MathMax(0.0, r[i].high - lo) / atr;
  }

double RejBull(const MqlRates &r[], const int n, const int i, const double atr)
  {
   double hi = r[i].high;
   int fin = MathMin(n - 1, i + MathMax(1, InpSRReactionBars));
   for(int k = i + 1; k <= fin; k++) hi = MathMax(hi, r[k].high);
   return MathMax(0.0, hi - r[i].low) / atr;
  }

void AddCand(const double price, const double atr, const double rej, const datetime t)
  {
   double w   = MathMax(_Point * 2.0, atr * InpSRWidthATR);
   double mrg = MathMax(w, atr * InpSRMergeATR);
   int nearest = -1;
   double nd = DBL_MAX;
   for(int i = 0; i < ArraySize(g_zones); i++)
     {
      double d = MathAbs(price - g_zones[i].center);
      if(d <= MathMax(mrg, g_zones[i].half_width) && d < nd) { nearest = i; nd = d; }
     }
   if(nearest < 0)
     {
      int s = ArraySize(g_zones);
      ArrayResize(g_zones, s + 1);
      g_zones[s].center = price; g_zones[s].half_width = w; g_zones[s].rej_sum = rej;
      g_zones[s].touches = 1; g_zones[s].newest = t; g_zones[s].oldest = t; g_zones[s].score = 0;
      return;
     }
   double ow = (double)g_zones[nearest].touches;
   g_zones[nearest].center = (g_zones[nearest].center * ow + price) / (ow + 1.0);
   g_zones[nearest].half_width = MathMax(g_zones[nearest].half_width, w);
   g_zones[nearest].rej_sum += rej;
   g_zones[nearest].touches++;
   if(t > g_zones[nearest].newest) g_zones[nearest].newest = t;
   if(t < g_zones[nearest].oldest) g_zones[nearest].oldest = t;
  }

void SortIdx(int &idx[])
  {
   for(int i = 0; i < ArraySize(idx) - 1; i++)
      for(int j = i + 1; j < ArraySize(idx); j++)
         if(g_zones[idx[j]].score > g_zones[idx[i]].score)
           { int tmp = idx[i]; idx[i] = idx[j]; idx[j] = tmp; }
  }

void CalcSR()
  {
   g_srN = 0;
   MqlRates r[];
   ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, _Period, 1, MathMax(100, InpSRLookback), r);
   if(n < InpSRAtr + InpSRPivot * 2 + 10) return;
   double atr[];
   BuildATR(r, n, atr, InpSRAtr);
   ArrayResize(g_zones, 0);
   int first = MathMax(InpSRAtr, InpSRPivot), last = n - InpSRPivot - 1;
   for(int i = first; i <= last; i++)
     {
      if(atr[i] <= 0.0) continue;
      if(PivotHigh(r, i, InpSRPivot)) AddCand(r[i].high, atr[i], RejBear(r, n, i, atr[i]), r[i].time);
      if(PivotLow(r, i, InpSRPivot))  AddCand(r[i].low,  atr[i], RejBull(r, n, i, atr[i]), r[i].time);
     }
   double ps = (double)MathMax(60, PeriodSeconds(_Period));
   double lb = (double)MathMax(1, InpSRLookback);
   datetime newest = r[n - 1].time;
   for(int i = 0; i < ArraySize(g_zones); i++)
     {
      double age = (double)(newest - g_zones[i].newest) / ps;
      double rec = MathMax(0.0, 1.0 - age / lb);
      double avg = g_zones[i].rej_sum / MathMax(1, g_zones[i].touches);
      g_zones[i].score = 100.0 * (0.45 * MathMin(1.0, g_zones[i].touches / 5.0) +
                                  0.35 * MathMin(1.0, avg / 3.0) + 0.20 * rec);
     }
   double px = r[n - 1].close;
   int sup[], res[];
   for(int i = 0; i < ArraySize(g_zones); i++)
     {
      if(g_zones[i].touches < MathMax(1, InpSRMinTouches)) continue;
      if(g_zones[i].center <= px) { int k = ArraySize(sup); ArrayResize(sup, k + 1); sup[k] = i; }
      else                        { int k = ArraySize(res); ArrayResize(res, k + 1); res[k] = i; }
     }
   SortIdx(sup);
   SortIdx(res);
   int m = MathMax(1, InpSRMaxZones);
   int tot = MathMin(ArraySize(sup), m) + MathMin(ArraySize(res), m);
   ArrayResize(g_srC, tot); ArrayResize(g_srHW, tot); ArrayResize(g_srScore, tot);
   ArrayResize(g_srSup, tot); ArrayResize(g_srT, tot);
   for(int k = 0; k < MathMin(ArraySize(sup), m); k++)
     {
      PriceZone z = g_zones[sup[k]];
      g_srC[g_srN] = z.center; g_srHW[g_srN] = z.half_width; g_srScore[g_srN] = z.score;
      g_srSup[g_srN] = true; g_srT[g_srN] = z.touches; g_srN++;
     }
   for(int k = 0; k < MathMin(ArraySize(res), m); k++)
     {
      PriceZone z = g_zones[res[k]];
      g_srC[g_srN] = z.center; g_srHW[g_srN] = z.half_width; g_srScore[g_srN] = z.score;
      g_srSup[g_srN] = false; g_srT[g_srN] = z.touches; g_srN++;
     }
  }

//+------------------------------------------------------------------+
//| Forca de volume / classificacao (vela sh: 0 = viva, 1 = fechada)  |
//+------------------------------------------------------------------+
void ForcaDe(const int sh, double &fc, double &fv, double &vr, string &cl, color &cc)
  {
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, _Period, 0, InpMediaVol + sh + 2, r);
   if(n < InpMediaVol + sh + 1) return;
   double soma = 0;
   for(int k = sh + 1; k <= sh + InpMediaVol; k++) soma += (double)r[k].tick_volume;
   double med = soma / InpMediaVol;
   double rng = r[sh].high - r[sh].low;
   if(rng <= 0.0) rng = _Point;
   double corpo = r[sh].close - r[sh].open;
   double pc = corpo / rng;
   double clv = ((r[sh].close - r[sh].low) - (r[sh].high - r[sh].close)) / rng;
   vr = (med > 0.0) ? (double)r[sh].tick_volume / med : 1.0;
   double base = 50.0 + pc * 30.0 + clv * 20.0;
   if(vr > 1.2)
     {
      if(pc > 0) base += MathMin(15.0, (vr - 1.0) * 10.0);
      else if(pc < 0) base -= MathMin(15.0, (vr - 1.0) * 10.0);
     }
   fc = ClampVal(base, 5.0, 95.0);
   fv = 100.0 - fc;
   double atr = (g_atrNow > 0) ? g_atrNow : rng;
   if(rng <= InpInerciaATR * atr || MathAbs(corpo) / rng < 0.12)
     { cl = "INERCIA / COMPRESSAO"; cc = C'230,190,65'; }
   else if(fc >= 75.0)
     { cl = (vr > 1.5) ? "AGRESSAO COMPRADORA" : "CONTROLE COMPRADOR"; cc = C'0,220,135'; }
   else if(fv >= 75.0)
     { cl = (vr > 1.5) ? "AGRESSAO VENDEDORA" : "CONTROLE VENDEDOR"; cc = C'245,60,75'; }
   else if(clv > 0.3 && pc <= 0)
     { cl = "ABSORCAO COMPRADORA"; cc = C'0,220,135'; }
   else if(clv < -0.3 && pc >= 0)
     { cl = "REJEICAO / EXAUSTAO"; cc = C'245,60,75'; }
   else
     { cl = "MERCADO EQUILIBRADO"; cc = clrSilver; }
  }

void CalcForca()
  {
   ForcaDe(0, g_fC, g_fV, g_vol, g_cls, g_clsCor);
   string c2; color cc2;
   ForcaDe(1, g_cfC, g_cfV, g_cvol, c2, cc2);
  }

//+------------------------------------------------------------------+
//| Vies das camadas (candle atual de cada TF do Matrioshka)          |
//+------------------------------------------------------------------+
void CalcBias()
  {
   g_bias = 0;
   for(int k = 0; k < g_LN; k++)
     {
      MqlRates x[];
      if(CopyRates(_Symbol, g_LTF[k], 0, 1, x) == 1)
         g_bias += (x[0].close > x[0].open) ? 1 : ((x[0].close < x[0].open) ? -1 : 0);
     }
  }

//+------------------------------------------------------------------+
//| Indicadores extras (iCustom)                                      |
//+------------------------------------------------------------------+
void ExtCfg(const int i, ENUM_EXT_MODE &m, string &p, int &bc, int &bv)
  {
   if(i == 0)      { m = InpExt1Modo; p = InpExt1Path; bc = InpExt1BufC; bv = InpExt1BufV; }
   else if(i == 1) { m = InpExt2Modo; p = InpExt2Path; bc = InpExt2BufC; bv = InpExt2BufV; }
   else            { m = InpExt3Modo; p = InpExt3Path; bc = InpExt3BufC; bv = InpExt3BufV; }
  }

bool ExtVal(const double v)
  {
   return (v != EMPTY_VALUE && v != 0.0 && MathAbs(v) < 1.0e10);
  }

void InitExtras()
  {
   for(int i = 0; i < EXT_N; i++)
     {
      g_extH[i] = INVALID_HANDLE;
      ENUM_EXT_MODE m; string p; int bc, bv;
      ExtCfg(i, m, p, bc, bv);
      if(m != EXT_OFF && p != "")
        {
         g_extH[i] = iCustom(_Symbol, _Period, p);
         if(g_extH[i] == INVALID_HANDLE) Print("Extra ", i + 1, ": falha ao carregar ", p, " erro ", GetLastError());
        }
     }
  }

void CalcExtras()
  {
   int w = MathMax(1, InpExtJanela);
   for(int i = 0; i < EXT_N; i++)
     {
      g_extTB[i] = g_extTS[i] = g_extCB[i] = g_extCS[i] = false;
      if(g_extH[i] == INVALID_HANDLE) continue;
      ENUM_EXT_MODE m; string p; int bc, bv;
      ExtCfg(i, m, p, bc, bv);
      double b[];
      ArraySetAsSeries(b, true);
      if(CopyBuffer(g_extH[i], bc, 1, w, b) == w)
        {
         g_extTB[i] = ExtVal(b[0]);
         for(int j = 0; j < w; j++) if(ExtVal(b[j])) g_extCB[i] = true;
        }
      if(CopyBuffer(g_extH[i], bv, 1, w, b) == w)
        {
         g_extTS[i] = ExtVal(b[0]);
         for(int j = 0; j < w; j++) if(ExtVal(b[j])) g_extCS[i] = true;
        }
     }
  }

//+------------------------------------------------------------------+
//| Alvo / Stop inteligentes                                          |
//+------------------------------------------------------------------+
double BarreiraZona(const bool buy, const double entry)
  {
   double best = 0;
   if(g_UseSR)
      for(int i = 0; i < g_srN; i++)
        {
         double d = 0;
         if(buy && !g_srSup[i])  d = (g_srC[i] - g_srHW[i]) - entry;
         if(!buy && g_srSup[i])  d = entry - (g_srC[i] + g_srHW[i]);
         if(d > _Point * 5 && (best == 0 || d < best)) best = d;
        }
   return best;
  }

double BarreiraMacro(const bool buy, const double entry)
  {
   double best = 0;
   if(g_LN > 0)
     {
      MqlRates x[];
      if(CopyRates(_Symbol, g_LTF[0], 0, 2, x) > 0)
         for(int i = 0; i < ArraySize(x); i++)
           {
            double d = buy ? x[i].high - entry : entry - x[i].low;
            if(d > _Point * 5 && (best == 0 || d < best)) best = d;
           }
     }
   if(g_UseORB && g_orbH > 0)
     {
      double d = buy ? g_orbH - entry : entry - g_orbL;
      if(d > _Point * 5 && (best == 0 || d < best)) best = d;
     }
   return best;
  }

bool CalcSLTP(const bool buy, const double entry, const double lot, double &sl, double &tp, const bool automatico)
  {
   double stopLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double tpD = DistMoney(lot, g_AlvoUSD);
   double slD = DistMoney(lot, InpStopUSD);
   if(tpD <= 0 || slD <= 0) return false;

   if(g_SmartSL)
     {
      double lvl = 0;
      double c1 = g_trail, c2 = g_aimaStop;
      if(buy)
        {
         if(c1 > 0 && c1 < entry) lvl = c1;
         if(c2 > 0 && c2 < entry && c2 > lvl) lvl = c2;
        }
      else
        {
         if(c1 > entry) lvl = c1;
         if(c2 > entry && (lvl == 0 || c2 < lvl)) lvl = c2;
        }
      if(lvl > 0)
        {
         double d = MathAbs(entry - lvl) + g_atrNow * 0.1;
         slD = MathMax(DistMoney(lot, InpStopMinUSD), MathMin(DistMoney(lot, InpStopMaxUSD), d));
        }
     }
   if(g_SmartTP)
     {
      double bz = BarreiraZona(buy, entry), bm = BarreiraMacro(buy, entry);
      double bd = 0;
      if(bz > 0) bd = bz;
      if(bm > 0 && (bd == 0 || bm < bd)) bd = bm;
      if(bd > 0 && bd < tpD)
        {
         if(bd >= 0.5 * tpD) tpD = bd;
         else if(automatico && bz > 0 && bz == bd) return false; // zona S/R colada no alvo
        }
     }
   tpD = MathMax(tpD, stopLvl + _Point);
   slD = MathMax(slD, stopLvl + _Point);
   if(automatico && (tpD / slD) < InpMinRR) return false;
   sl = NormalizeDouble(buy ? entry - slD : entry + slD, _Digits);
   tp = NormalizeDouble(buy ? entry + tpD : entry - tpD, _Digits);
   return true;
  }

//+------------------------------------------------------------------+
//| Ordens                                                            |
//+------------------------------------------------------------------+
bool EnviarMercado(const bool buy, const double lot, const string cmt, const bool automatico)
  {
   if(!g_LicOk) { Print("Licenca invalida - ordem bloqueada."); return false; }
   double entry = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl, tp;
   if(!CalcSLTP(buy, entry, lot, sl, tp, automatico))
     { Print("Entrada barrada pela logica inteligente (", cmt, ")"); return false; }
   bool ok = buy ? trade.Buy(lot, _Symbol, 0, sl, tp, cmt) : trade.Sell(lot, _Symbol, 0, sl, tp, cmt);
   if(!ok) Print("Falha ordem a mercado: ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
   return ok;
  }

bool EnviarPendente(const ENUM_ORDER_TYPE type, const double lot, const double price, const double limitPrice, const string cmt)
  {
   if(!g_LicOk) { Print("Licenca invalida - ordem bloqueada."); return false; }
   bool buy = (type == ORDER_TYPE_BUY_LIMIT || type == ORDER_TYPE_BUY_STOP || type == ORDER_TYPE_BUY_STOP_LIMIT);
   double entry = (type == ORDER_TYPE_BUY_STOP_LIMIT || type == ORDER_TYPE_SELL_STOP_LIMIT) ? limitPrice : price;
   double sl, tp;
   if(!CalcSLTP(buy, entry, lot, sl, tp, false)) return false;
   bool ok = false;
   if(type == ORDER_TYPE_BUY_LIMIT)       ok = trade.BuyLimit(lot, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   else if(type == ORDER_TYPE_BUY_STOP)   ok = trade.BuyStop(lot, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   else if(type == ORDER_TYPE_SELL_LIMIT) ok = trade.SellLimit(lot, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   else if(type == ORDER_TYPE_SELL_STOP)  ok = trade.SellStop(lot, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   else ok = trade.OrderOpen(_Symbol, type, lot, limitPrice, price, sl, tp, ORDER_TIME_GTC, 0, cmt);
   if(!ok) Print("Falha ordem pendente: ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
   return ok;
  }

void OrdemPendenteManual(const bool buy, const int tipo) // 0=limit 1=stop 2=stop limit
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double d = g_DistPend * _Point, off = InpOffsetStopLimit * _Point;
   double lot = NormLot(g_Lote);
   if(tipo == 0)
      EnviarPendente(buy ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_SELL_LIMIT, lot,
                     NormalizeDouble(buy ? ask - d : bid + d, _Digits), 0, "LIMIT");
   else if(tipo == 1)
      EnviarPendente(buy ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP, lot,
                     NormalizeDouble(buy ? ask + d : bid - d, _Digits), 0, "STOP");
   else
     {
      double trig = NormalizeDouble(buy ? ask + d : bid - d, _Digits);
      double lim  = NormalizeDouble(buy ? trig - off : trig + off, _Digits);
      EnviarPendente(buy ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT, lot, trig, lim, "STOPLIMIT");
     }
  }

void GridPendentes(const bool buy)
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double lot = NormLot(g_Lote);
   for(int k = 1; k <= g_GridN; k++)
     {
      double d = g_GridDist * _Point * k;
      if(g_GridStop)
         EnviarPendente(buy ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP, lot,
                        NormalizeDouble(buy ? ask + d : bid - d, _Digits), 0, "GRID STP " + IntegerToString(k));
      else
         EnviarPendente(buy ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_SELL_LIMIT, lot,
                        NormalizeDouble(buy ? ask - d : bid + d, _Digits), 0, "GRID LMT " + IntegerToString(k));
     }
  }

void Rajada(const bool buy)
  {
   double lot = NormLot(g_Lote);
   for(int k = 1; k <= g_GridN; k++)
      EnviarMercado(buy, lot, "RAJADA " + IntegerToString(k), false);
  }

void FecharTudo()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      trade.PositionClose(tk);
     }
  }

void CancelarPendentes()
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      trade.OrderDelete(tk);
     }
  }

int ContarPosicoes()
  {
   int c = 0;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic) c++;
     }
   return c;
  }

double LucroEA()
  {
   double total = 0.0;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      total += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
   return total;
  }

void ProtegerMetaManual()
  {
   if(!InpModoManual || g_ManualLock) return;
   double meta = MathMax(0.01, InpMetaDisparoUSD);
   double recuo = MathMax(0.01, InpTravaLucroUSD);
   double lucro = LucroEA();
   if(lucro > g_PicoLucroUSD) g_PicoLucroUSD = lucro;
   if(!g_MetaAtingida && lucro >= meta)
     {
      g_MetaAtingida = true;
      CancelarPendentes();
      Print("META MINIMA ATINGIDA: $", DoubleToString(meta, 2), ". Ordens pendentes canceladas; lucro protegido.");
     }
   if(!g_MetaAtingida) return;
   double piso = InpDeixarLucroCorrer ? MathMax(meta, g_PicoLucroUSD - recuo) : meta;
   if(lucro < piso)
     {
      g_ManualLock = true;
      g_GridArmado = false;
      FecharTudo();
      CancelarPendentes();
      Print("LUCRO PROTEGIDO: fechamento em $", DoubleToString(lucro, 2), " | pico $", DoubleToString(g_PicoLucroUSD, 2));
     }
  }

void DisparoManual(const bool buy, const int quantidade)
  {
   if(!InpModoManual || g_ManualLock || !g_GridArmado) return;
   int n = MathMax(1, MathMin(10, quantidade));
   double lot = NormLot(g_Lote);
   for(int k = 1; k <= n; k++)
      EnviarMercado(buy, lot, "DISPARO MANUAL " + IntegerToString(k) + "/" + IntegerToString(n), false);
  }

//+------------------------------------------------------------------+
//| MICRO TENDENCIA 10s (monta os candles de 10s a partir dos ticks)  |
//+------------------------------------------------------------------+
int Montar10s(const int nBars, double &op[], double &cl[])
  {
   ArrayResize(op, 0);
   ArrayResize(cl, 0);
   datetime to = TimeCurrent();
   datetime from = to - (datetime)((nBars + 2) * 10);
   MqlTick tk[];
   int n = CopyTicksRange(_Symbol, tk, COPY_TICKS_INFO, (ulong)from * 1000, (ulong)to * 1000 + 999);
   if(n <= 0) return 0;
   long cur = -1;
   int k = -1;
   for(int i = 0; i < n; i++)
     {
      double p = tk[i].bid;
      if(p <= 0) continue;
      long b = ((long)tk[i].time / 10) * 10;
      if(b != cur)
        {
         cur = b;
         k++;
         ArrayResize(op, k + 1);
         ArrayResize(cl, k + 1);
         op[k] = p;
         cl[k] = p;
        }
      else
         cl[k] = p;
     }
   return k + 1;
  }

int VotoS10()
  {
   if(!InpUsarS10) return 0;
   datetime agora = TimeCurrent();
   if(agora == g_s10Time) return g_s10Cache;      // no maximo 1 calculo por segundo
   g_s10Time = agora;
   g_s10Cache = 0;

   int emaL = MathMax(2, InpS10EmaLenta), emaF = MathMax(1, InpS10EmaRapida);
   int chain = MathMax(1, InpS10MinCandles);
   double op[], cl[];
   int total = Montar10s(emaL * 3 + chain + 5, op, cl);
   int count = total - 1;                         // descarta o candle de 10s ainda formando
   if(count < emaL + 2 || count < chain) return 0;

   double aF = 2.0 / (emaF + 1.0), aS = 2.0 / (emaL + 1.0);
   double eF = cl[0], eS = cl[0];
   for(int i = 1; i < count; i++)
     {
      eF = cl[i] * aF + eF * (1.0 - aF);
      eS = cl[i] * aS + eS * (1.0 - aS);
     }
   bool up = true, dn = true;
   for(int i = count - 1; i > count - 1 - chain; i--)
     {
      if(cl[i] <= op[i]) up = false;
      if(cl[i] >= op[i]) dn = false;
     }
   if(up && eF > eS) g_s10Cache = 1;
   else if(dn && eF < eS) g_s10Cache = -1;
   return g_s10Cache;
  }

//+------------------------------------------------------------------+
//| CENTRAL DE VOTACAO                                                |
//+------------------------------------------------------------------+
void AddVoto(const string nome, const int v, const int peso)
  {
   if(peso <= 0 || g_vN >= NVOTOS) return;
   g_vNome[g_vN] = nome;
   g_vVal[g_vN]  = v;
   g_vN++;
   if(v > 0) g_vBuy  += peso;
   if(v < 0) g_vSell += peso;
  }

void CalcVotos()
  {
   g_vN = 0; g_vBuy = 0; g_vSell = 0;
   double px  = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double atr = (g_atrNow > 0) ? g_atrNow : _Point * 10;

   if(g_UseUT)     AddVoto("UT Bot",    (g_utPos > 0) ? 1 : ((g_utPos < 0) ? -1 : 0), InpPesoUT);
   if(g_UseHMA)    AddVoto("Hull MA",   g_hmaUp ? 1 : -1, InpPesoHMA);
   if(g_UseMAStop) AddVoto("AI_MA",     g_aimaDir, InpPesoMA);
   if(InpUsarS10)  AddVoto("Micro 10s", VotoS10(), InpPesoS10);
   if(g_UseHUD)    AddVoto("Forca",     (g_cfC >= InpForcaMin) ? 1 : ((g_cfV >= InpForcaMin) ? -1 : 0), InpPesoForca);
   AddVoto("Camadas", (g_bias >= MathMax(1, InpBiasMin)) ? 1 : ((g_bias <= -MathMax(1, InpBiasMin)) ? -1 : 0), InpPesoBias);

   if(g_UseSR)
     {
      int sr = 0;
      for(int z = 0; z < g_srN; z++)
         if(MathAbs(px - g_srC[z]) <= g_srHW[z] + 0.5 * atr)
            sr += g_srSup[z] ? 1 : -1;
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
   MqlDateTime d;
   TimeToStruct(TimeCurrent(), d);
   d.hour = 0; d.min = 0; d.sec = 0;
   double t = 0.0;
   if(HistorySelect(StructToTime(d), TimeCurrent() + 60))
      for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
        {
         ulong tk = HistoryDealGetTicket(i);
         if(tk == 0) continue;
         if(HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
         if((ulong)HistoryDealGetInteger(tk, DEAL_MAGIC) != InpMagic) continue;
         long e = HistoryDealGetInteger(tk, DEAL_ENTRY);
         if(e != DEAL_ENTRY_OUT && e != DEAL_ENTRY_INOUT) continue;
         t += HistoryDealGetDouble(tk, DEAL_PROFIT) + HistoryDealGetDouble(tk, DEAL_SWAP) + HistoryDealGetDouble(tk, DEAL_COMMISSION);
        }
   return t + LucroEA();
  }

bool FiltrosGlobaisOk()
  {
   if(InpSpreadMaxPts > 0)
     {
      double sp = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / _Point;
      if(sp > InpSpreadMaxPts) return false;
     }
   if(InpMetaDiaUSD > 0 || InpPerdaDiaUSD > 0)
     {
      double l = LucroDia();
      if(InpMetaDiaUSD  > 0 && l >=  InpMetaDiaUSD)  return false;
      if(InpPerdaDiaUSD > 0 && l <= -InpPerdaDiaUSD) return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Automacao por tendencia/votacao (roda uma vez por barra nova)     |
//+------------------------------------------------------------------+
void Automacao()
  {
   if(!g_AutoTrade || !g_LicOk) return;
   if(!FiltrosGlobaisOk()) return;
   if(ContarPosicoes() >= InpMaxPos) return;
   datetime bar = iTime(_Symbol, _Period, 1);
   if(bar == g_lastTradeBar) return;

   bool bt = false, st = false;
   if(g_UseUT) { bt = g_sigBuy; st = g_sigSell; }
   for(int i = 0; i < EXT_N; i++)
     {
      if(g_extH[i] == INVALID_HANDLE) continue;
      ENUM_EXT_MODE m; string p; int b1, b2;
      ExtCfg(i, m, p, b1, b2);
      if(m == EXT_GATILHO) { bt = bt || g_extTB[i]; st = st || g_extTS[i]; }
     }
   if(InpGatilhoConsenso)
     {
      if(g_vDecisao == "COMPRA") bt = true;
      if(g_vDecisao == "VENDA")  st = true;
     }
   if(!bt && !st) return;
   g_lastTradeBar = bar;
   if(bt && st) return; // sinais conflitantes

   bool volOk = (g_cvol >= InpVolMin);
   string placar = StringFormat("votos C=%d V=%d (min %d/%d, contra max %d)", g_vBuy, g_vSell, InpMinVotosCompra, InpMinVotosVenda, InpMaxVotosContra);
   if(bt)
     {
      if(volOk && g_vDecisao == "COMPRA") EnviarMercado(true, NormLot(g_Lote), "AUTO COMPRA", true);
      else Print("Compra barrada: ", placar, " | volume ok=", volOk);
     }
   else
     {
      if(volOk && g_vDecisao == "VENDA") EnviarMercado(false, NormLot(g_Lote), "AUTO VENDA", true);
      else Print("Venda barrada: ", placar, " | volume ok=", volOk);
     }
  }

// Compatibilidade com o nome usado em versoes anteriores
void ExecutarVotacao()
  {
   Automacao();
  }

//+------------------------------------------------------------------+
//| MODO REVERSAO (extremo da forca -> virada)                        |
//+------------------------------------------------------------------+
int SinalReversao()   // +1 compra, -1 venda, 0 nada
  {
   int w = MathMax(1, InpRevJanela);
   int shTurn = InpRevVelaViva ? 0 : 1;
   double fcT = 50, fvT = 50, vrT = 1; string cl; color cc;
   ForcaDe(shTurn, fcT, fvT, vrT, cl, cc);

   bool extV = false, extC = false;
   for(int k = shTurn + 1; k <= shTurn + w; k++)
     {
      double fc = 50, fv = 50, vr = 1; string c2; color cc2;
      ForcaDe(k, fc, fv, vr, c2, cc2);
      if(fv >= InpRevExtremo) extV = true;
      if(fc >= InpRevExtremo) extC = true;
     }
   if(extV == extC) return 0;                       // nenhum extremo, ou os dois: ambiguo

   int sig = 0;
   if(extV && fcT >= InpRevVirada) sig = 1;         // extremo de venda + virada p/ compra
   if(extC && fvT >= InpRevVirada) sig = -1;        // extremo de compra + virada p/ venda
   if(sig == 0) return 0;

   if(InpRevExigeSR)
     {
      double px = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double atr = (g_atrNow > 0) ? g_atrNow : _Point * 10;
      bool perto = false;
      for(int z = 0; z < g_srN; z++)
         if(MathAbs(px - g_srC[z]) <= g_srHW[z] + 0.5 * atr && g_srSup[z] == (sig > 0)) perto = true;
      if(!perto) return 0;
     }
   return sig;
  }

void AutomacaoReversao()
  {
   if(!InpRevAtivo || !g_AutoTrade || !g_LicOk) return;
   if(!FiltrosGlobaisOk()) return;
   datetime b = iTime(_Symbol, _Period, 0);
   if(b == g_lastRevBar) return;                    // no maximo um sinal por vela
   if(ContarPosicoes() >= InpRevMaxPos) return;
   int sig = SinalReversao();
   if(sig == 0) return;
   g_lastRevBar = b;
   bool buy = (sig > 0);
   int n = MathMax(1, InpRevOrdens);
   for(int k = 0; k < n; k++)
     {
      if(ContarPosicoes() >= InpRevMaxPos) break;
      EnviarMercado(buy, NormLot(g_Lote), buy ? "REV COMPRA" : "REV VENDA", false);
     }
   if(InpRevGrid) GridPendentes(buy);
   Print("Reversao: ", buy ? "COMPRA" : "VENDA", " | forca virou do extremo");
  }

//+------------------------------------------------------------------+
//| GESTAO EM DOLARES (breakeven na meta + trailing por posicao)      |
//+------------------------------------------------------------------+
int GdIdx(const ulong tk)
  {
   for(int i = 0; i < g_gdN; i++)
      if(g_gdTk[i] == tk) return i;
   if(g_gdN >= NGD)
     {
      for(int i = 1; i < NGD; i++) { g_gdTk[i - 1] = g_gdTk[i]; g_gdMeta[i - 1] = g_gdMeta[i]; }
      g_gdN = NGD - 1;
     }
   g_gdTk[g_gdN] = tk;
   g_gdMeta[g_gdN] = false;
   return g_gdN++;
  }

void GerenciarPosicaoDolar()
  {
   double stopLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      double lucro = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double op = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
      double vol = PositionGetDouble(POSITION_VOLUME);
      int gi = GdIdx(tk);

      //--- meta atingida: leva o stop para a entrada (breakeven)
      if(lucro >= InpMetaUSD && !g_gdMeta[gi])
        {
         g_gdMeta[gi] = true;
         double be = NormalizeDouble(op, _Digits);
         if(isb && (sl == 0 || sl < be) && be < bid - stopLvl)
           { if(trade.PositionModify(tk, be, tp)) sl = be; }
         if(!isb && (sl == 0 || sl > be) && be > ask + stopLvl)
           { if(trade.PositionModify(tk, be, tp)) sl = be; }
        }

      //--- trailing em dolares
      if(lucro < InpTrailStartUSD) continue;
      double stepUSD = g_gdMeta[gi] ? InpTrailStepLock : InpTrailStepUSD;
      double dist = DistMoney(vol, stepUSD);
      if(dist <= 0) continue;
      if(isb)
        {
         double ns = NormalizeDouble(bid - dist, _Digits);
         if((sl == 0 || ns > sl + _Point * 5) && ns < bid - stopLvl) trade.PositionModify(tk, ns, tp);
        }
      else
        {
         double ns = NormalizeDouble(ask + dist, _Digits);
         if((sl == 0 || ns < sl - _Point * 5) && ns > ask + stopLvl) trade.PositionModify(tk, ns, tp);
        }
     }
  }

//+------------------------------------------------------------------+
//| Indicadores desenhados no GRAFICO principal (objetos)             |
//+------------------------------------------------------------------+
void SegG(const string nm, const datetime t1, const double p1, const datetime t2, const double p2,
          const color c, const int w, const ENUM_LINE_STYLE st)
  {
   if(!ObjectCreate(0, nm, OBJ_TREND, 0, t1, p1, t2, p2)) return;
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, w);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, st);
   ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void DesenharGrafico()
  {
   ObjectsDeleteAll(0, P + "G_");
   if(!g_ShowGraf || g_aN < 2) { ChartRedraw(0); return; }
   datetime tFut = g_aT[g_aN - 1] + PeriodSeconds(_Period) * 20;
   for(int j = 1; j < g_aN; j++)
     {
      string k = IntegerToString(j);
      if(g_UseUT)
         SegG(P + "G_UT" + k, g_aT[j - 1], g_aTrail[j - 1], g_aT[j], g_aTrail[j],
              (g_aPos[j] >= 0) ? clrLime : clrRed, 2, STYLE_SOLID);
      if(g_UseHMA && g_aHma[j - 1] > 0 && g_aHma[j] > 0)
         SegG(P + "G_HM" + k, g_aT[j - 1], g_aHma[j - 1], g_aT[j], g_aHma[j],
              g_aUp[j] ? clrDodgerBlue : clrMagenta, 2, STYLE_SOLID);
      if(g_UseMAStop && InpMostrarMAStop)
         SegG(P + "G_MA" + k, g_aT[j - 1], g_aMa[j - 1], g_aT[j], g_aMa[j], clrOrange, 1, STYLE_DOT);
     }
   if(g_UseUT)
      for(int s2 = 0; s2 < ArraySize(g_sigT); s2++)
        {
         if(g_sigT[s2] < g_aT[0]) continue;
         string nm = P + "G_SG" + IntegerToString(s2);
         if(!ObjectCreate(0, nm, OBJ_ARROW, 0, g_sigT[s2], g_sigP[s2])) continue;
         ObjectSetInteger(0, nm, OBJPROP_ARROWCODE, g_sigD[s2] > 0 ? 233 : 234);
         ObjectSetInteger(0, nm, OBJPROP_COLOR, g_sigD[s2] > 0 ? clrLime : clrRed);
         ObjectSetInteger(0, nm, OBJPROP_WIDTH, 3);
         ObjectSetInteger(0, nm, OBJPROP_ANCHOR, g_sigD[s2] > 0 ? ANCHOR_TOP : ANCHOR_BOTTOM);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
        }
   if(g_UseSR)
      for(int z = 0; z < g_srN; z++)
        {
         string nm = P + "G_SR" + IntegerToString(z);
         if(!ObjectCreate(0, nm, OBJ_RECTANGLE, 0, g_aT[0], g_srC[z] + g_srHW[z], tFut, g_srC[z] - g_srHW[z])) continue;
         color zc = g_srSup[z] ? InpSRColSup : InpSRColRes;
         ObjectSetInteger(0, nm, OBJPROP_COLOR, (color)ColorToARGB(zc, InpSROpac));
         ObjectSetInteger(0, nm, OBJPROP_FILL, true);
         ObjectSetInteger(0, nm, OBJPROP_BACK, true);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
        }
   if(g_UseORB && InpMostrarORB && g_orbH > 0)
     {
      SegG(P + "G_ORBH", g_aT[0], g_orbH, tFut, g_orbH, clrGreen, 1, STYLE_DASH);
      SegG(P + "G_ORBL", g_aT[0], g_orbL, tFut, g_orbL, clrRed, 1, STYLE_DASH);
     }
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Gestao de posicoes                                                |
//+------------------------------------------------------------------+
void FecharPorFiltro(const int modo) // 0=buys 1=sells 2=so lucro 3=so prejuizo
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double pr = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if((modo == 0 && isb) || (modo == 1 && !isb) || (modo == 2 && pr > 0) || (modo == 3 && pr < 0))
         trade.PositionClose(tk);
     }
  }

void BreakEvenTodas()
  {
   double sl0 = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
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
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double op = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
      if(isb && bid - op >= InpTrailInicio * _Point)
        {
         double ns = NormalizeDouble(bid - InpTrailDist * _Point, _Digits);
         if((sl == 0 || ns > sl) && ns < bid - sl0) trade.PositionModify(tk, ns, tp);
        }
      if(!isb && op - ask >= InpTrailInicio * _Point)
        {
         double ns = NormalizeDouble(ask + InpTrailDist * _Point, _Digits);
         if((sl == 0 || ns < sl) && ns > ask + sl0) trade.PositionModify(tk, ns, tp);
        }
     }
  }

void ReverterPosicao()
  {
   int tipo = -1;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      tipo = (int)PositionGetInteger(POSITION_TYPE);
      break;
     }
   if(tipo < 0) return;
   FecharTudo();
   EnviarMercado(tipo != POSITION_TYPE_BUY, NormLot(g_Lote), "REVERSAO", false);
  }

void CalcAll()
  {
   CalcSignals();
   CalcSR();
   CalcExtras();
   CalcBias();
   CalcForca();
   CalcVotos();
   DesenharGrafico();
  }

//+------------------------------------------------------------------+
//| Geometria / Canvas                                                |
//+------------------------------------------------------------------+
void CalcGeom()
  {
   g_W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   g_H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(g_W <= 0 || g_H <= 0) return;
   g_CvW = MathMax(220, g_W * g_WPct / 100);
   g_CvH = MathMax(120, g_H * g_HPct / 100);
   if(g_CvW > g_W) g_CvW = g_W;
   if(g_CvH > g_H) g_CvH = g_H;
   g_CvX = 0;
   g_CvY = g_H - g_CvH;
   // O painel acompanha a largura real disponível. Nunca aumenta além do tamanho-base.
   g_UIScale = ClampVal((double)g_CvW / 1100.0, 0.55, 1.0);
   g_BtnH = MathMax(18, (int)MathRound(24.0 * g_UIScale));
   g_BtnGap = MathMax(1, (int)MathRound(3.0 * g_UIScale));
   g_BtnFont = MathMax(7, (int)MathRound(8.0 * g_UIScale));
  }

void CriarCanvas()
  {
   CalcGeom();
   if(g_W <= 0 || g_H <= 0) return;
   string nm = P + "Canvas";
   if(!g_CanvasOk)
     {
      if(!ExtCanvas.CreateBitmapLabel(nm, g_CvX, g_CvY, g_CvW, g_CvH, COLOR_FORMAT_ARGB_NORMALIZE))
        { Print("Falha ao criar canvas: ", GetLastError()); return; }
      g_CanvasOk = true;
      ObjectSetInteger(0, nm, OBJPROP_ZORDER, 0);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetString(0, nm, OBJPROP_TOOLTIP, "\n");
     }
   else
      ExtCanvas.Resize(g_CvW, g_CvH);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, g_CvX);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, g_CvY);
   ObjectSetInteger(0, nm, OBJPROP_BACK, InpDesenharAtras);
  }

//+------------------------------------------------------------------+
//| Painel de botoes                                                  |
//+------------------------------------------------------------------+
void CriarBotaoObj(const string nome, const int w, const string texto, const string dica)
  {
   string obj = P + nome;
   ObjectCreate(0, obj, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, 8);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, obj, OBJPROP_YSIZE, 24);
   ObjectSetString(0, obj, OBJPROP_TEXT, texto);
   ObjectSetString(0, obj, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, obj, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, C'35,39,46');
   ObjectSetInteger(0, obj, OBJPROP_BORDER_COLOR, C'70,75,85');
   ObjectSetInteger(0, obj, OBJPROP_ZORDER, 100);
   ObjectSetString(0, obj, OBJPROP_TOOLTIP, dica);
  }

void AddBtn(const int grp, const string nome, const int w, const string texto, const string dica)
  {
   if(g_nb >= NBTN_MAX) return;
   CriarBotaoObj(nome, w, texto, dica);
   g_bn[g_nb] = nome; g_bw[g_nb] = w; g_bg[g_nb] = grp;
   g_nb++;
  }

void AddBr(const int grp)
  {
   if(g_nb >= NBTN_MAX) return;
   g_bn[g_nb] = "BR"; g_bw[g_nb] = 0; g_bg[g_nb] = grp;
   g_nb++;
  }

bool BotaoVisivel(const int i)
  {
   if(!g_GrpOn[g_bg[i]]) return false;
   string n = g_bn[i];
   if(n == "BTN_C2") return (g_LN > 1);
   if(n == "BTN_C3") return (g_LN > 2);
   if(n == "BTN_C4") return (g_LN > 3);
   return true;
  }

void OrganizarBotoes()
  {
   // Largura, altura, fonte e espaçamento são recalculados a cada resize.
   // Assim, os botões nunca ficam fora do canvas quando o gráfico é reduzido.
   int h = g_BtnH, gap = g_BtnGap;
   int x0 = g_CvX + MathMax(5, (int)MathRound(10.0 * g_UIScale));
   int x = x0, y = g_CvY + MathMax(3, (int)MathRound(6.0 * g_UIScale));
   int maxX = g_CvX + g_CvW - MathMax(5, (int)MathRound(10.0 * g_UIScale));
   for(int i = 0; i < g_nb; i++)
     {
      if(g_bn[i] == "BR")
        {
         if(g_GrpOn[g_bg[i]] && x > x0) { x = x0; y += h + gap; }
         continue;
        }
      string o = P + g_bn[i];
      if(!BotaoVisivel(i)) { ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_NO_PERIODS); continue; }
      ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);
      int bw = MathMax(18, (int)MathRound(g_bw[i] * g_UIScale));
      if(x + bw > maxX && x > x0) { x = x0; y += h + gap; }
      ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, o, OBJPROP_XSIZE, bw);
      ObjectSetInteger(0, o, OBJPROP_YSIZE, h);
      ObjectSetInteger(0, o, OBJPROP_FONTSIZE, g_BtnFont);
      x += bw + gap;
     }
   int novoTop = (y - g_CvY) + h + MathMax(5, (int)MathRound(8.0 * g_UIScale));
   if(novoTop != g_TopY) { g_TopY = novoTop; g_dirty = true; }
  }

void CriarPainel()
  {
   g_nb = 0;
   // grupo 0: sempre visivel
   AddBtn(0, "BTN_G1", 40, "MTR",  "Mostra/oculta botoes do Matrioshka");
   AddBtn(0, "BTN_G2", 40, "MOD",  "Mostra/oculta botoes dos modulos (TRUE/FALSE)");
   AddBtn(0, "BTN_G3", 40, "PAR",  "Mostra/oculta parametros de operacao");
   AddBtn(0, "BTN_G4", 40, "ORD",  "Mostra/oculta botoes de ordens");
   AddBtn(0, "BTN_AUTO", 78, "AUTO: OFF", "Liga/desliga a automacao (desligada no modo manual)");
   AddBtn(0, "BTN_ARM", 78, "ARMAR GRID", "Prepara o disparo manual sem enviar ordens");
   AddBtn(0, "BTN_D5", 62, "DISP 5", "Dispara 5 operacoes manuais");
   AddBtn(0, "BTN_D10", 62, "DISP 10", "Dispara 10 operacoes manuais de compra");
   AddBtn(0, "BTN_S5", 62, "SELL 5", "Dispara 5 operacoes manuais de venda");
   AddBtn(0, "BTN_DS10", 62, "SELL 10", "Dispara 10 operacoes manuais de venda");
   AddBtn(0, "BTN_TAMM", 34, "TAM-", "Diminui o painel (largura e altura)");
   AddBtn(0, "BTN_TAMP", 34, "TAM+", "Aumenta o painel (largura e altura)");
   AddBtn(0, "BTN_ALTM", 34, "ALT-", "Diminui so a altura");
   AddBtn(0, "BTN_ALTP", 34, "ALT+", "Aumenta so a altura");
   AddBtn(0, "BTN_FECHAR", 84, "FECHAR TUDO", "Fecha todas as posicoes deste EA");
   AddBr(0);
   // grupo 1: Matrioshka
   AddBtn(1, "BTN_TF", 78, "TF: AUTO", "Modo do timeframe");
   AddBtn(1, "BTN_NDN", 34, "TF-", "Desce um nivel");
   AddBtn(1, "BTN_NUP", 34, "TF+", "Sobe um nivel");
   AddBtn(1, "BTN_Q1", 24, "1", "1 candle macro");
   AddBtn(1, "BTN_Q2", 24, "2", "2 candles macro");
   AddBtn(1, "BTN_Q3", 24, "3", "3 candles macro");
   AddBtn(1, "BTN_Q5", 24, "5", "5 candles macro");
   AddBtn(1, "BTN_MENOS", 22, "-", "Um candle a menos");
   AddBtn(1, "BTN_QTD", 36, "5", "Qtd candles macro");
   AddBtn(1, "BTN_MAIS", 22, "+", "Um candle a mais");
   AddBtn(1, "BTN_ANT", 26, "<", "Voltar no tempo");
   AddBtn(1, "BTN_ATUAL", 48, "ATUAL", "Candle mais recente");
   AddBtn(1, "BTN_PROX", 26, ">", "Avancar no tempo");
   AddBtn(1, "BTN_INV", 118, "MACRO: CONTORNO", "Preenchido ou contorno");
   AddBtn(1, "BTN_PAVIO", 74, "PAVIO: ON", "Liga/desliga pavios");
   AddBtn(1, "BTN_C2", 60, "-", "Subcamada 1");
   AddBtn(1, "BTN_C3", 60, "-", "Subcamada 2");
   AddBtn(1, "BTN_C4", 60, "-", "Subcamada 3");
   AddBtn(1, "BTN_S10", 60, "S10: OFF", "Candles de 10 segundos");
   AddBtn(1, "BTN_BG", 110, "FUNDO: TRANSP.", "Modo do fundo");
   AddBtn(1, "BTN_YM", 28, "Y-", "Zoom vertical -");
   AddBtn(1, "BTN_YR", 58, "Y:1.0x", "Zoom vertical reset");
   AddBtn(1, "BTN_YP", 28, "Y+", "Zoom vertical +");
   AddBtn(1, "BTN_FM", 34, "F-", "Diminui fontes do painel");
   AddBtn(1, "BTN_FP", 34, "F+", "Aumenta fontes do painel");
   AddBtn(1, "BTN_TXT_MENOS", 34, "TXT-", "Diminui fonte da autoria");
   AddBtn(1, "BTN_TXT_VIS", 58, "TXT: ON", "Mostra/oculta autoria");
   AddBtn(1, "BTN_TXT_MAIS", 34, "TXT+", "Aumenta fonte da autoria");
   AddBr(1);
   // grupo 2: modulos
   AddBtn(2, "BTN_UT", 62, "UT: ON", "UT Bot como gatilho");
   AddBtn(2, "BTN_HMA", 66, "HMA: ON", "Filtro Hull MA");
   AddBtn(2, "BTN_ORB", 66, "ORB: ON", "Linhas ORB");
   AddBtn(2, "BTN_SR", 60, "S/R: ON", "Zonas de suporte/resistencia");
   AddBtn(2, "BTN_MAS", 76, "STOP MA: ON", "Stop da media AI_MA");
   AddBtn(2, "BTN_HUD", 66, "HUD: ON", "Radar de forca + relogio + votacao");
   AddBtn(2, "BTN_HA", 56, "HA: OFF", "Fonte Heikin Ashi no UT");
   AddBtn(2, "BTN_STP", 76, "ALVO INT: ON", "Alvo inteligente (barreiras)");
   AddBtn(2, "BTN_STS", 76, "STOP INT: ON", "Stop inteligente (estrutura)");
   AddBtn(2, "BTN_GRAF", 70, "GRAF: ON", "Desenha UT/HMA/S-R/setas no grafico principal");
   AddBtn(2, "BTN_ESC", 90, "ESCALA: NIVEIS", "Matrioshka inclui os niveis na escala de preco");
   AddBr(2);
   // grupo 3: parametros
   AddBtn(3, "BTN_LM", 26, "L-", "Lote -");
   AddBtn(3, "BTN_LV", 70, "LOTE 0.01", "Lote atual");
   AddBtn(3, "BTN_LP", 26, "L+", "Lote +");
   AddBtn(3, "BTN_AM", 26, "$-", "Alvo -1 US$");
   AddBtn(3, "BTN_AV", 70, "ALVO $5", "Alvo por operacao");
   AddBtn(3, "BTN_AP", 26, "$+", "Alvo +1 US$");
   AddBtn(3, "BTN_DM", 26, "D-", "Distancia pendente -");
   AddBtn(3, "BTN_DV", 80, "DIST 300", "Distancia das pendentes (pontos)");
   AddBtn(3, "BTN_DP", 26, "D+", "Distancia pendente +");
   AddBtn(3, "BTN_NM", 26, "N-", "Ordens do grid -");
   AddBtn(3, "BTN_NV", 60, "GRID 5", "Quantidade do grid/rajada");
   AddBtn(3, "BTN_NP", 26, "N+", "Ordens do grid +");
   AddBtn(3, "BTN_GM", 26, "G-", "Distancia do grid -");
   AddBtn(3, "BTN_GV", 80, "PASSO 200", "Distancia entre ordens do grid (pontos)");
   AddBtn(3, "BTN_GP", 26, "G+", "Distancia do grid +");
   AddBr(3);
   // grupo 4: ordens
   AddBtn(4, "BTN_BUY", 62, "BUY MKT", "Compra a mercado");
   AddBtn(4, "BTN_SELL", 62, "SELL MKT", "Venda a mercado");
   AddBtn(4, "BTN_BLMT", 62, "BUY LMT", "Buy Limit abaixo do preco");
   AddBtn(4, "BTN_SLMT", 62, "SELL LMT", "Sell Limit acima do preco");
   AddBtn(4, "BTN_BSTP", 62, "BUY STP", "Buy Stop acima do preco");
   AddBtn(4, "BTN_SSTP", 62, "SELL STP", "Sell Stop abaixo do preco");
   AddBtn(4, "BTN_BSTL", 62, "BUY STL", "Buy Stop Limit");
   AddBtn(4, "BTN_SSTL", 62, "SELL STL", "Sell Stop Limit");
   AddBtn(4, "BTN_GBUY", 70, "GRID BUY", "Grid de compras pendentes");
   AddBtn(4, "BTN_GSELL", 70, "GRID SELL", "Grid de vendas pendentes");
   AddBtn(4, "BTN_GTIPO", 74, "GRID: LMT", "Tipo do grid: Limit ou Stop");
   AddBtn(4, "BTN_RBUY", 66, "RAJ BUY", "Rajada de compras a mercado");
   AddBtn(4, "BTN_RSELL", 66, "RAJ SELL", "Rajada de vendas a mercado");
   AddBtn(4, "BTN_CANC", 96, "CANCELAR PEND.", "Cancela ordens pendentes");
   AddBr(4);
   AddBtn(4, "BTN_FBUY", 70, "FECHAR BUY", "Fecha todas as compras");
   AddBtn(4, "BTN_FSELL", 74, "FECHAR SELL", "Fecha todas as vendas");
   AddBtn(4, "BTN_FLUC", 84, "FECHAR LUCRO", "Fecha so as posicoes no lucro");
   AddBtn(4, "BTN_FPREJ", 90, "FECHAR PREJ.", "Fecha so as posicoes no prejuizo");
   AddBtn(4, "BTN_BE", 50, "BE", "Move o stop para o preco de entrada");
   AddBtn(4, "BTN_TRL", 76, "TRAIL: OFF", "Trailing stop automatico (pontos)");
   AddBtn(4, "BTN_REV", 76, "REVERTER", "Fecha e abre no sentido contrario");
   AtualizarTextosPainel();
  }

void SetBtn(const string nome, const string txt, const color bg)
  {
   string o = P + nome;
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, bg);
  }

void AtualizarBotaoCamada(const string nome, const int k, const color corOn)
  {
   if(k < g_LN)
      SetBtn(nome, TFName(g_LTF[k]) + (g_ShowL[k] ? ": ON" : ": OFF"), g_ShowL[k] ? corOn : C'70,70,75');
  }

void AtualizarTextosPainel()
  {
   color on = C'25,115,60', off = C'70,70,75';
   SetBtn("BTN_G1", "MTR", g_GrpOn[1] ? C'0,105,180' : off);
   SetBtn("BTN_G2", "MOD", g_GrpOn[2] ? C'0,105,180' : off);
   SetBtn("BTN_G3", "PAR", g_GrpOn[3] ? C'0,105,180' : off);
   SetBtn("BTN_G4", "ORD", g_GrpOn[4] ? C'0,105,180' : off);
   SetBtn("BTN_AUTO", g_AutoTrade ? "AUTO: ON" : "AUTO: OFF", g_AutoTrade ? C'200,40,40' : off);
   SetBtn("BTN_ARM", g_GridArmado ? "GRID ARMADO" : "ARMAR GRID", g_GridArmado ? C'180,120,0' : off);
   SetBtn("BTN_D5", "DISP 5", g_ManualLock ? off : C'22,120,60');
   SetBtn("BTN_D10", "DISP 10", g_ManualLock ? off : C'22,120,60');
   SetBtn("BTN_S5", "SELL 5", g_ManualLock ? off : C'170,40,40');
   SetBtn("BTN_DS10", "SELL 10", g_ManualLock ? off : C'170,40,40');
   SetBtn("BTN_FECHAR", "FECHAR TUDO", C'150,40,40');
   SetBtn("BTN_TF", g_Auto ? "TF: AUTO" : "TF: " + TFName(g_ManualTF), g_Auto ? on : C'0,105,180');
   SetBtn("BTN_QTD", IntegerToString(g_QtdCandles), C'35,39,46');
   SetBtn("BTN_ATUAL", "ATUAL", g_ShiftInicio == 0 ? on : C'160,90,0');
   SetBtn("BTN_INV", g_MacroCheio ? "MACRO: CHEIO" : "MACRO: CONTORNO", g_MacroCheio ? C'130,60,160' : C'50,110,140');
   SetBtn("BTN_PAVIO", g_ShowPavios ? "PAVIO: ON" : "PAVIO: OFF", g_ShowPavios ? on : off);
   AtualizarBotaoCamada("BTN_C2", 1, on);
   AtualizarBotaoCamada("BTN_C3", 2, C'0,110,170');
   AtualizarBotaoCamada("BTN_C4", 3, C'180,110,0');
   SetBtn("BTN_S10", g_ShowS10 ? "S10: ON" : "S10: OFF", g_ShowS10 ? C'180,120,0' : off);
   string bgTxt = (g_BgMode == BG_CHART) ? "FUNDO: GRAFICO" : (g_BgMode == BG_CUSTOM ? "FUNDO: COR" : "FUNDO: TRANSP.");
   SetBtn("BTN_BG", bgTxt, C'60,60,100');
   SetBtn("BTN_YR", StringFormat("Y:%.1fx", g_ZoomY), MathAbs(g_ZoomY - 1.0) < 0.001 ? C'35,39,46' : C'160,90,0');
   SetBtn("BTN_TXT_VIS", g_ShowFooter ? "TXT: ON" : "TXT: OFF", g_ShowFooter ? on : off);
   SetBtn("BTN_UT",  g_UseUT ? "UT: ON" : "UT: OFF", g_UseUT ? on : off);
   SetBtn("BTN_HMA", g_UseHMA ? "HMA: ON" : "HMA: OFF", g_UseHMA ? on : off);
   SetBtn("BTN_ORB", g_UseORB ? "ORB: ON" : "ORB: OFF", g_UseORB ? on : off);
   SetBtn("BTN_SR",  g_UseSR ? "S/R: ON" : "S/R: OFF", g_UseSR ? on : off);
   SetBtn("BTN_MAS", g_UseMAStop ? "STOP MA: ON" : "STOP MA: OFF", g_UseMAStop ? on : off);
   SetBtn("BTN_HUD", g_UseHUD ? "HUD: ON" : "HUD: OFF", g_UseHUD ? on : off);
   SetBtn("BTN_HA",  g_UseHA ? "HA: ON" : "HA: OFF", g_UseHA ? on : off);
   SetBtn("BTN_STP", g_SmartTP ? "ALVO INT: ON" : "ALVO INT: OFF", g_SmartTP ? on : off);
   SetBtn("BTN_STS", g_SmartSL ? "STOP INT: ON" : "STOP INT: OFF", g_SmartSL ? on : off);
   SetBtn("BTN_LV", "LOTE " + DoubleToString(g_Lote, 2), C'35,39,46');
   SetBtn("BTN_AV", "ALVO $" + DoubleToString(g_AlvoUSD, 0), C'35,39,46');
   SetBtn("BTN_DV", "DIST " + IntegerToString(g_DistPend), C'35,39,46');
   SetBtn("BTN_NV", "GRID " + IntegerToString(g_GridN), C'35,39,46');
   SetBtn("BTN_GV", "PASSO " + IntegerToString(g_GridDist), C'35,39,46');
   SetBtn("BTN_BUY", "BUY MKT", C'22,120,60');   SetBtn("BTN_SELL", "SELL MKT", C'170,40,40');
   SetBtn("BTN_BLMT", "BUY LMT", C'22,120,60');  SetBtn("BTN_SLMT", "SELL LMT", C'170,40,40');
   SetBtn("BTN_BSTP", "BUY STP", C'22,120,60');  SetBtn("BTN_SSTP", "SELL STP", C'170,40,40');
   SetBtn("BTN_BSTL", "BUY STL", C'22,120,60');  SetBtn("BTN_SSTL", "SELL STL", C'170,40,40');
   SetBtn("BTN_GBUY", "GRID BUY", C'22,120,60'); SetBtn("BTN_GSELL", "GRID SELL", C'170,40,40');
   SetBtn("BTN_GTIPO", g_GridStop ? "GRID: STP" : "GRID: LMT", C'60,60,100');
   SetBtn("BTN_RBUY", "RAJ BUY", C'22,120,60');  SetBtn("BTN_RSELL", "RAJ SELL", C'170,40,40');
   SetBtn("BTN_CANC", "CANCELAR PEND.", C'120,90,20');
   SetBtn("BTN_FBUY", "FECHAR BUY", C'150,40,40'); SetBtn("BTN_FSELL", "FECHAR SELL", C'150,40,40');
   SetBtn("BTN_FLUC", "FECHAR LUCRO", C'22,120,60'); SetBtn("BTN_FPREJ", "FECHAR PREJ.", C'150,40,40');
   SetBtn("BTN_BE", "BE", C'0,105,180'); SetBtn("BTN_REV", "REVERTER", C'130,60,160');
   SetBtn("BTN_TRL", g_TrailOn ? "TRAIL: ON" : "TRAIL: OFF", g_TrailOn ? on : off);
   SetBtn("BTN_GRAF", g_ShowGraf ? "GRAF: ON" : "GRAF: OFF", g_ShowGraf ? on : off);
   SetBtn("BTN_ESC", g_ScaleLvl ? "ESCALA: NIVEIS" : "ESCALA: CANDLES", g_ScaleLvl ? on : off);
   OrganizarBotoes();
  }

void MudarNivel(const int dir)
  {
   int im = IndiceBase(g_LTF[0]);
   if(im < 0) im = 3;
   int ni = im + dir;
   if(ni < 0 || ni >= ArraySize(g_Base)) return;
   g_Auto = false;
   g_ManualTF = g_Base[ni];
   g_ShiftInicio = 0;
   ConstruirCamadas();
  }

//+------------------------------------------------------------------+
//| Desenho de candle                                                 |
//+------------------------------------------------------------------+
int PrecoParaY(const double preco, const double pMax, const double pMin, const int topY, const int botY)
  {
   if(pMax <= pMin) return (topY + botY) / 2;
   double ratio = (pMax - preco) / (pMax - pMin);
   int y = topY + (int)MathRound(ratio * (botY - topY));
   if(y < topY) y = topY;
   if(y > botY) y = botY;
   return y;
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
   int yOpen = PrecoParaY(open, pMax, pMin, topY, botY);
   int yClose = PrecoParaY(close, pMax, pMin, topY, botY);
   int yHigh = PrecoParaY(high, pMax, pMin, topY, botY);
   int yLow = PrecoParaY(low, pMax, pMin, topY, botY);
   int yTop = MathMin(yOpen, yClose), yBot = MathMax(yOpen, yClose);
   if(yBot - yTop < 2) yBot = yTop + 2;
   if(x2 - x1 < 2) { ExtCanvas.LineVertical(x1, yHigh, yLow, colLinha); return; }
   if(g_ShowPavios)
     {
      int xMid = (x1 + x2) / 2;
      for(int w = 0; w < MathMax(1, espLinha - 1); w++)
        {
         int offset = (w == 0) ? 0 : ((w % 2 == 1) ? 1 : -1);
         if(preenchido) ExtCanvas.LineVertical(xMid + offset, yHigh, yLow, colLinha);
         else
           {
            if(yHigh < yTop) ExtCanvas.LineVertical(xMid + offset, yHigh, yTop, colLinha);
            if(yLow > yBot)  ExtCanvas.LineVertical(xMid + offset, yBot, yLow, colLinha);
           }
        }
     }
   if(preenchido)
     {
      ExtCanvas.FillRectangle(x1, yTop, x2, yBot, colCorpo);
      ExtCanvas.Rectangle(x1, yTop, x2, yBot, ColorToARGB(InpCorBordaCheio, 160));
     }
   else
      for(int b = 0; b < espLinha; b++)
         if(x1 + b < x2 - b && yTop + b < yBot - b)
            ExtCanvas.Rectangle(x1 + b, yTop + b, x2 - b, yBot - b, colLinha);
  }

void DesenharCamadaS10(datetime tInicio, datetime tFim, int secMacro, int xStart, int xEnd,
                       double pMax, double pMin, int topY, int botY, bool preenchido)
  {
   double pxs = (double)(xEnd - xStart) / (double)secMacro;
   if(pxs * 10.0 < 2.0) return;
   MqlTick ticks[];
   int total = CopyTicksRange(_Symbol, ticks, COPY_TICKS_INFO, (ulong)tInicio * 1000, (ulong)tFim * 1000);
   if(total <= 0 || total > 300000) return;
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
         if(bx2 >= bx1)
            DesenharCandle(bx1, bx2, o, h, l, c, pMax, pMin, topY, botY, g_ColUp[3], g_ColDn[3], preenchido, 1);
        }
     }
  }

void NivelH(const double price, const double pMax, const double pMin, const int topY, const int botY,
            const uint clr, const string txt, const int xL, const int xR)
  {
   if(price <= 0 || price > pMax || price < pMin) return;
   int y = PrecoParaY(price, pMax, pMin, topY, botY);
   for(int x = xL; x < xR; x += 8) ExtCanvas.LineHorizontal(x, MathMin(x + 4, xR), y, clr);
   if(txt != "")
     {
      ExtCanvas.FontSet("Segoe UI", 8, FW_BOLD);
      ExtCanvas.TextOut(xL + 4, y - 13, txt, clr);
     }
  }

//+------------------------------------------------------------------+
//| Renderizacao principal                                            |
//+------------------------------------------------------------------+
void DesenharTudo()
  {
   if(!g_CanvasOk || g_CvW <= 0 || g_CvH <= 0) return;
   uint bgArgb;
   if(g_BgMode == BG_TRANSP) bgArgb = 0;
   else if(g_BgMode == BG_CUSTOM) bgArgb = ColorToARGB(InpCorFundo, InpFundoOpacidade);
   else bgArgb = ColorToARGB((color)ChartGetInteger(0, CHART_COLOR_BACKGROUND), 255);
   ExtCanvas.Erase(bgArgb);
   color corTxt = CorTextoAtual();
   if(g_LN <= 0) { ExtCanvas.Update(); return; }

   int fLeg = MathMax(7, MathMin(24, (int)MathRound((InpFonteLegenda + g_FontAdj) * g_UIScale)));
   g_BotMargin = fLeg * 2 + MathMax(5, (int)MathRound(8.0 * g_UIScale)) + (g_ShowFooter ? MathMax(6, (int)MathRound((g_FooterFontSize + 10) * g_UIScale)) : 0);

   ENUM_TIMEFRAMES tfMacro = g_LTF[0];
   int secMacro = PeriodSeconds(tfMacro);
   if(secMacro <= 0) { ExtCanvas.Update(); return; }

   MqlRates macroRates[];
   ArraySetAsSeries(macroRates, true);
   int copied = CopyRates(_Symbol, tfMacro, g_ShiftInicio, g_QtdCandles, macroRates);
   if(copied <= 0) { g_dirty = true; ExtCanvas.Update(); return; }

   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = 0; i < copied; i++)
     {
      if(macroRates[i].high > pMax) pMax = macroRates[i].high;
      if(macroRates[i].low < pMin) pMin = macroRates[i].low;
     }
   if(g_ScaleLvl)
     {
      double rg = MathMax(pMax - pMin, _Point * 10), lo = pMin - rg * 1.5, hi = pMax + rg * 1.5;
      double lv[];
      int nl = 0;
      ArrayResize(lv, 4 + 2 * g_srN);
      if(g_UseUT) lv[nl++] = g_trail;
      if(g_UseMAStop) lv[nl++] = g_aimaStop;
      if(g_UseORB && g_orbH > 0) { lv[nl++] = g_orbH; lv[nl++] = g_orbL; }
      if(g_UseSR) for(int i = 0; i < g_srN; i++) { lv[nl++] = g_srC[i] + g_srHW[i]; lv[nl++] = g_srC[i] - g_srHW[i]; }
      for(int i = 0; i < nl; i++)
         if(lv[i] > 0 && lv[i] >= lo && lv[i] <= hi) { if(lv[i] > pMax) pMax = lv[i]; if(lv[i] < pMin) pMin = lv[i]; }
     }
   double margem = (pMax - pMin) * 0.05;
   if(margem <= 0) margem = _Point * 10;
   pMax += margem; pMin -= margem;
   if(MathAbs(g_ZoomY - 1.0) > 0.001)
     {
      double centro = macroRates[0].close;
      double meia = (pMax - pMin) / 2.0 / g_ZoomY;
      pMax = centro + meia; pMin = centro - meia;
     }

   int topY = g_TopY, botY = g_CvH - g_BotMargin;
   if(botY - topY < 40) { ExtCanvas.Update(); return; }
   int margemX = MathMax(8, (int)MathRound(24.0 * g_UIScale));
   int areaLargura = MathMax(1, g_CvW - margemX * 2);
   int gap = (copied > 1) ? MathMax(2, (int)MathRound(12.0 * g_UIScale)) : 0;
   int larguraMacro = (areaLargura - gap * (copied - 1)) / copied;
   if(larguraMacro < 6) { ExtCanvas.Update(); return; }
   ArrayResize(g_CandleX1, copied);
   ArrayResize(g_CandleX2, copied);

   bool cheio[4];
   cheio[0] = g_MacroCheio;
   for(int k = 1; k < 4; k++) cheio[k] = !cheio[k - 1];

   //--- zonas S/R (atras dos candles)
   if(g_UseSR)
      for(int i = 0; i < g_srN; i++)
        {
         double zt = g_srC[i] + g_srHW[i], zb = g_srC[i] - g_srHW[i];
         if(zt < pMin || zb > pMax) continue;
         int y1 = PrecoParaY(zt, pMax, pMin, topY, botY), y2 = PrecoParaY(zb, pMax, pMin, topY, botY);
         if(y2 - y1 < 2) y2 = y1 + 2;
         color zc = g_srSup[i] ? InpSRColSup : InpSRColRes;
         ExtCanvas.FillRectangle(margemX, y1, g_CvW - margemX, y2, ColorToARGB(zc, InpSROpac));
         ExtCanvas.FontSet("Segoe UI", 8, FW_NORMAL);
         ExtCanvas.TextOut(g_CvW - margemX - 150, y1 - 1,
                           (g_srSup[i] ? "SUP " : "RES ") + IntegerToString((int)MathRound(g_srScore[i])) + "% " +
                           IntegerToString(g_srT[i]) + "x", ColorToARGB(zc, 230));
        }

   //--- candles
   for(int idx = 0; idx < copied; idx++)
     {
      int mIdx = copied - 1 - idx;
      datetime tInicio = macroRates[mIdx].time;
      datetime tFim = tInicio + secMacro;
      int x1 = margemX + idx * (larguraMacro + gap);
      int x2 = x1 + larguraMacro;
      g_CandleX1[idx] = x1; g_CandleX2[idx] = x2;

      string lbl = (secMacro >= 86400) ? TimeToString(tInicio, TIME_DATE) : TimeToString(tInicio, TIME_DATE | TIME_MINUTES);
      ExtCanvas.FontSet("Segoe UI", MathMax(6, (int)MathRound((InpFonteData + g_FontAdj) * g_UIScale)), FW_BOLD);
      ExtCanvas.TextOut(x1 + 4, botY + 5, lbl, ColorToARGB(corTxt, 220));

      if(cheio[0])
         DesenharCandle(x1, x2, macroRates[mIdx].open, macroRates[mIdx].high, macroRates[mIdx].low,
                        macroRates[mIdx].close, pMax, pMin, topY, botY, g_ColUp[0], g_ColDn[0], true, 3);

      int pad = MathMax(1, (int)MathRound(4.0 * g_UIScale));
      int xs = x1 + pad, xe = x2 - pad;
      double pxs = (double)(xe - xs) / (double)secMacro;
      int ultimaAtiva = 0;
      for(int k = 1; k < g_LN; k++)
        {
         if(!g_ShowL[k]) continue;
         int ts = PeriodSeconds(g_LTF[k]);
         if(ts <= 0 || ts >= secMacro) continue;
         if(pxs * ts < 1.0) continue;
         MqlRates r[];
         int n = CopyRates(_Symbol, g_LTF[k], tInicio, tFim - 1, r);
         if(n <= 0) continue;
         ultimaAtiva = k;
         int esp = (k == 1) ? 2 : 1;
         for(int i = 0; i < n; i++)
           {
            int sx1 = xs + (int)MathRound((double)(r[i].time - tInicio) * pxs);
            int sx2 = xs + (int)MathRound((double)(r[i].time + ts - tInicio) * pxs) - 1;
            DesenharCandle(sx1, sx2, r[i].open, r[i].high, r[i].low, r[i].close, pMax, pMin, topY, botY,
                           g_ColUp[k], g_ColDn[k], cheio[k], esp);
           }
        }
      if(g_ShowS10 && secMacro <= 900)
         DesenharCamadaS10(tInicio, tFim, secMacro, xs, xe, pMax, pMin, topY, botY, !cheio[ultimaAtiva]);
      if(!cheio[0])
         DesenharCandle(x1, x2, macroRates[mIdx].open, macroRates[mIdx].high, macroRates[mIdx].low,
                        macroRates[mIdx].close, pMax, pMin, topY, botY, g_ColUp[0], g_ColDn[0], false, 3);

      //--- setas de sinal (UT) dentro do candle macro
      if(g_UseUT)
         for(int s = 0; s < ArraySize(g_sigT); s++)
           {
            if(g_sigT[s] < tInicio || g_sigT[s] >= tFim) continue;
            if(g_sigP[s] > pMax || g_sigP[s] < pMin) continue;
            int sx = xs + (int)MathRound((double)(g_sigT[s] - tInicio) * pxs);
            int sy = PrecoParaY(g_sigP[s], pMax, pMin, topY, botY);
            int ar = MathMax(3, MathMin(8, larguraMacro / 12));
            int av = MathMax(7, (int)MathRound(13.0 * g_UIScale));
            if(g_sigD[s] > 0) ExtCanvas.FillTriangle(sx, sy + 3, sx - ar, sy + av, sx + ar, sy + av, ColorToARGB(clrLime, 255));
            else              ExtCanvas.FillTriangle(sx, sy - 3, sx - ar, sy - av, sx + ar, sy - av, ColorToARGB(clrRed, 255));
           }
     }

   //--- niveis horizontais
   int xL = margemX, xR = g_CvW - margemX;
   if(g_UseUT && g_trail > 0)
      NivelH(g_trail, pMax, pMin, topY, botY, ColorToARGB(g_utPos >= 0 ? clrLime : clrRed, 200),
             "UT STOP " + DoubleToString(g_trail, _Digits), xL, xR);
   if(g_UseMAStop && InpMostrarMAStop && g_aimaStop > 0)
      NivelH(g_aimaStop, pMax, pMin, topY, botY, ColorToARGB(clrOrange, 200),
             "STOP MA " + DoubleToString(g_aimaStop, _Digits), xL, xR);
   if(g_UseORB && InpMostrarORB && g_orbH > 0)
     {
      NivelH(g_orbH, pMax, pMin, topY, botY, ColorToARGB(clrGreen, 200), "ORB H", xL, xR);
      NivelH(g_orbL, pMax, pMin, topY, botY, ColorToARGB(clrRed, 200), "ORB L", xL, xR);
     }
   for(int i = 0; i < PositionsTotal(); i++)
     {
      if(PositionGetTicket(i) == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      NivelH(PositionGetDouble(POSITION_PRICE_OPEN), pMax, pMin, topY, botY, ColorToARGB(clrWhite, 230),
             (isb ? "BUY " : "SELL ") + DoubleToString(PositionGetDouble(POSITION_PRICE_OPEN), _Digits), xL, xR);
      if(PositionGetDouble(POSITION_TP) > 0) NivelH(PositionGetDouble(POSITION_TP), pMax, pMin, topY, botY, ColorToARGB(clrLime, 230), "TP", xL, xR);
      if(PositionGetDouble(POSITION_SL) > 0) NivelH(PositionGetDouble(POSITION_SL), pMax, pMin, topY, botY, ColorToARGB(clrRed, 230), "SL", xL, xR);
     }
   for(int i = 0; i < OrdersTotal(); i++)
     {
      if(OrderGetTicket(i) == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      NivelH(OrderGetDouble(ORDER_PRICE_OPEN), pMax, pMin, topY, botY, ColorToARGB(clrYellow, 200), "PEND", xL, xR);
     }

   //--- legenda
   string nomes[]; color cores[]; int cnt = 0;
   for(int k = 0; k < g_LN; k++)
     {
      if(k > 0 && !g_ShowL[k]) continue;
      ArrayResize(nomes, cnt + 1); ArrayResize(cores, cnt + 1);
      nomes[cnt] = TFName(g_LTF[k]); cores[cnt] = g_ColUp[k]; cnt++;
     }
   string sep = "  |  ";
   string modo = g_Auto ? "   AUTO (grafico " + TFName(_Period) + ")" : "   MANUAL";
   ExtCanvas.FontSet("Segoe UI", fLeg, FW_BOLD);
   int total = 0;
   for(int i = 0; i < cnt; i++) total += ExtCanvas.TextWidth(nomes[i]) + ((i < cnt - 1) ? ExtCanvas.TextWidth(sep) : 0);
   ExtCanvas.FontSet("Segoe UI", MathMax(8, fLeg - 4), FW_NORMAL);
   int wModo = ExtCanvas.TextWidth(modo);
   int lx = g_CvW - 10 - total - wModo;
   if(lx < 10) lx = 10;
   int ly = botY + 3;
   ExtCanvas.FontSet("Segoe UI", fLeg, FW_BOLD);
   for(int i = 0; i < cnt; i++)
     {
      ExtCanvas.TextOut(lx, ly, nomes[i], ColorToARGB(cores[i], 255));
      lx += ExtCanvas.TextWidth(nomes[i]);
      if(i < cnt - 1) { ExtCanvas.TextOut(lx, ly, sep, ColorToARGB(corTxt, 200)); lx += ExtCanvas.TextWidth(sep); }
     }
   ExtCanvas.FontSet("Segoe UI", MathMax(8, fLeg - 4), FW_NORMAL);
   ExtCanvas.TextOut(lx, ly + 4, modo, ColorToARGB(corTxt, 200));

   //--- radar de forca + relogio
   if(g_UseHUD)
     {
      int fs = MathMax(8, 9 + g_FontAdj / 2);
      int hw = 270 + g_FontAdj * 8, hh = fs * 7 + 26;
      int hx = g_CvW - hw - 10, hy = topY + 4;
      ExtCanvas.FillRectangle(hx, hy, hx + hw, hy + hh, ColorToARGB(C'12,15,22', 200));
      ExtCanvas.Rectangle(hx, hy, hx + hw, hy + hh, ColorToARGB(C'45,55,75', 255));
      ExtCanvas.FontSet("Consolas", fs + 1, FW_BOLD);
      ExtCanvas.TextOut(hx + 8, hy + 5, TempoRestante() + " [" + TFName(_Period) + "]", ColorToARGB(clrAqua, 255));
      ExtCanvas.FontSet("Segoe UI", fs, FW_BOLD);
      ExtCanvas.TextOut(hx + 8, hy + 5 + fs + 6, g_cls, ColorToARGB(g_clsCor, 255));
      int by = hy + 5 + (fs + 6) * 2, bw = hw - 16;
      int wc = (int)MathRound(bw * g_fC / 100.0);
      ExtCanvas.FillRectangle(hx + 8, by, hx + 8 + wc, by + 7, ColorToARGB(C'0,220,135', 255));
      ExtCanvas.FillRectangle(hx + 8 + wc, by, hx + 8 + bw, by + 7, ColorToARGB(C'245,60,75', 255));
      ExtCanvas.FontSet("Segoe UI", fs, FW_NORMAL);
      ExtCanvas.TextOut(hx + 8, by + 10, StringFormat("COMPRA %.0f%% | VENDA %.0f%% | Vol %.1fx", g_fC, g_fV, g_vol), ColorToARGB(clrWhite, 255));
      string sUT = (g_utPos > 0) ? "ALTA" : ((g_utPos < 0) ? "BAIXA" : "NEUTRO");
      ExtCanvas.TextOut(hx + 8, by + 10 + fs + 4,
                        StringFormat("UT: %s | HMA: %s | Vies: %+d", sUT, g_hmaUp ? "SOBE" : "DESCE", g_bias), ColorToARGB(clrSilver, 255));
      string sg = g_sigBuy ? "SINAL: COMPRA" : (g_sigSell ? "SINAL: VENDA" : "SINAL: --");
      ExtCanvas.TextOut(hx + 8, by + 10 + (fs + 4) * 2,
                        sg + (g_AutoTrade ? "  | AUTO ON" : "  | AUTO OFF") + StringFormat("  | Alvo $%.0f", g_AlvoUSD),
                        ColorToARGB(g_sigBuy ? clrLime : (g_sigSell ? clrRed : clrSilver), 255));
     }

   //--- central de votacao (lado esquerdo)
   if(g_UseHUD && g_vN > 0)
     {
      int fs = MathMax(8, 8 + g_FontAdj / 2), lh = fs + 6;
      int vw = 220, vh = (g_vN + 3) * lh + 8;
      int vx = margemX + 4, vy = topY + 4;
      ExtCanvas.FillRectangle(vx, vy, vx + vw, vy + vh, ColorToARGB(C'12,15,22', 200));
      ExtCanvas.Rectangle(vx, vy, vx + vw, vy + vh, ColorToARGB(C'45,55,75', 255));
      ExtCanvas.FontSet("Segoe UI", fs, FW_BOLD);
      ExtCanvas.TextOut(vx + 8, vy + 5, StringFormat("VOTACAO  C %d x V %d  (min %d)", g_vBuy, g_vSell, InpMinVotosCompra), ColorToARGB(clrAqua, 255));
      ExtCanvas.FontSet("Segoe UI", fs, FW_NORMAL);
      for(int i = 0; i < g_vN; i++)
        {
         string t = (g_vVal[i] > 0) ? "COMPRA" : ((g_vVal[i] < 0) ? "VENDA" : "--");
         uint c = (g_vVal[i] > 0) ? ColorToARGB(C'0,220,135', 255) : ((g_vVal[i] < 0) ? ColorToARGB(C'245,60,75', 255) : ColorToARGB(clrSilver, 255));
         ExtCanvas.TextOut(vx + 8,   vy + 5 + (i + 1) * lh, g_vNome[i], ColorToARGB(clrWhite, 255));
         ExtCanvas.TextOut(vx + 140, vy + 5 + (i + 1) * lh, t, c);
        }
      uint cd = (g_vDecisao == "COMPRA") ? ColorToARGB(C'0,220,135', 255) : ((g_vDecisao == "VENDA") ? ColorToARGB(C'245,60,75', 255) : ColorToARGB(C'230,190,65', 255));
      ExtCanvas.FontSet("Segoe UI", fs + 1, FW_BOLD);
      ExtCanvas.TextOut(vx + 8, vy + 5 + (g_vN + 1) * lh + 2, "DECISAO: " + g_vDecisao, cd);
     }

   //--- rodape: autoria + licenca (uma linha)
   if(g_ShowFooter)
     {
      int fh = g_FooterFontSize + 6;
      int fy = g_CvH - fh - 2;
      ExtCanvas.FillRectangle(0, fy - 2, g_CvW - 1, g_CvH - 1, ColorToARGB(C'20,20,20', 215));
      ExtCanvas.FontSet("Segoe UI", g_FooterFontSize, FW_NORMAL);
      ExtCanvas.TextOut(10, fy, "Autor Intelectual: Fabiano Correia Pires Monteiro  |  cpm.fabiano@gmail.com", ColorToARGB(clrWhite, 255));
      string lic = g_LicOk ? ("Licenca ate 01/01/2027") : ("LICENCA INVALIDA: " + g_LicMsg);
      int wl = ExtCanvas.TextWidth(lic);
      ExtCanvas.TextOut(g_CvW - wl - 10, fy, lic, ColorToARGB(g_LicOk ? clrYellow : clrRed, 255));
     }
   ExtCanvas.Update();
  }

//+------------------------------------------------------------------+
//| Feed JSON (para o HTML da TV)                                     |
//+------------------------------------------------------------------+
string CandleJson(const MqlRates &x)
  {
   return "[" + IntegerToString((long)x.time) + "," + DoubleToString(x.open, _Digits) + "," + DoubleToString(x.high, _Digits) + "," +
          DoubleToString(x.low, _Digits) + "," + DoubleToString(x.close, _Digits) + "]";
  }

void EscreverFeed()
  {
   if(!InpFeed || g_LN <= 0) return;
   MqlRates m[];
   ArraySetAsSeries(m, false);
   int nm = CopyRates(_Symbol, g_LTF[0], g_ShiftInicio, g_QtdCandles, m);
   if(nm <= 0) return;
   int secM = PeriodSeconds(g_LTF[0]);
   string s = "{";
   s += "\"symbol\":\"" + _Symbol + "\",\"digits\":" + IntegerToString(_Digits) + ",\"server\":" + IntegerToString((long)TimeCurrent());
   s += ",\"bid\":" + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_BID), _Digits);
   s += ",\"ask\":" + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_ASK), _Digits);
   s += ",\"chartTF\":\"" + TFName(_Period) + "\",\"clock\":\"" + TempoRestante() + "\"";
   s += ",\"licensed\":" + (g_LicOk ? "true" : "false") + ",\"auto\":" + (g_AutoTrade ? "true" : "false") +
        ",\"manualMode\":" + (InpModoManual ? "true" : "false") + ",\"gridArmed\":" + (g_GridArmado ? "true" : "false") +
        ",\"manualLock\":" + (g_ManualLock ? "true" : "false") + ",\"metaReached\":" + (g_MetaAtingida ? "true" : "false") +
        ",\"profitEA\":" + DoubleToString(LucroEA(), 2) + ",\"profitPeak\":" + DoubleToString(g_PicoLucroUSD, 2);
   s += ",\"lote\":" + DoubleToString(g_Lote, 2) + ",\"alvoUSD\":" + DoubleToString(g_AlvoUSD, 2);
   s += ",\"forca\":{\"compra\":" + DoubleToString(g_fC, 1) + ",\"venda\":" + DoubleToString(g_fV, 1) + ",\"vol\":" + DoubleToString(g_vol, 2) + ",\"cls\":\"" + g_cls + "\"}";
   s += ",\"ut\":{\"pos\":" + IntegerToString(g_utPos) + ",\"trail\":" + DoubleToString(g_trail, _Digits) + ",\"hmaUp\":" + (g_hmaUp ? "true" : "false") +
        ",\"maStop\":" + DoubleToString(g_aimaStop, _Digits) + ",\"orbH\":" + DoubleToString(g_orbH, _Digits) + ",\"orbL\":" + DoubleToString(g_orbL, _Digits) +
        ",\"sigBuy\":" + (g_sigBuy ? "true" : "false") + ",\"sigSell\":" + (g_sigSell ? "true" : "false") + ",\"bias\":" + IntegerToString(g_bias) + "}";
   //--- votacao
   s += ",\"votes\":{\"buy\":" + IntegerToString(g_vBuy) + ",\"sell\":" + IntegerToString(g_vSell) +
        ",\"min\":" + IntegerToString(InpMinVotosCompra) + ",\"dec\":\"" + g_vDecisao + "\",\"items\":[";
   for(int i = 0; i < g_vN; i++)
     {
      if(i > 0) s += ",";
      s += "[\"" + g_vNome[i] + "\"," + IntegerToString(g_vVal[i]) + "]";
     }
   s += "]}";
   s += ",\"layers\":[";
   for(int k = 0; k < g_LN; k++)
     {
      if(k > 0 && !g_ShowL[k]) continue;
      MqlRates r[];
      ArraySetAsSeries(r, false);
      int n = 0;
      if(k == 0) { ArrayCopy(r, m); n = nm; }
      else
        {
         if(PeriodSeconds(g_LTF[k]) >= secM) continue;
         n = CopyRates(_Symbol, g_LTF[k], m[0].time, m[nm - 1].time + secM - 1, r);
         if(n > 600) { n = 600; }
        }
      if(n <= 0) continue;
      if(StringLen(s) > 0 && StringGetCharacter(s, StringLen(s) - 1) == '}') s += ",";
      s += "{\"tf\":\"" + TFName(g_LTF[k]) + "\",\"c\":[";
      for(int i = 0; i < n; i++) { if(i > 0) s += ","; s += CandleJson(r[i]); }
      s += "]}";
     }
   s += "]";
   s += ",\"zones\":[";
   for(int i = 0; i < g_srN; i++)
     {
      if(i > 0) s += ",";
      s += "{\"c\":" + DoubleToString(g_srC[i], _Digits) + ",\"hw\":" + DoubleToString(g_srHW[i], _Digits) + ",\"sup\":" + (g_srSup[i] ? "true" : "false") +
           ",\"score\":" + DoubleToString(g_srScore[i], 0) + "}";
     }
   s += "],\"signals\":[";
   int ns = ArraySize(g_sigT), from = MathMax(0, ns - 30);
   for(int i = from; i < ns; i++)
     {
      if(i > from) s += ",";
      s += "[" + IntegerToString((long)g_sigT[i]) + "," + IntegerToString(g_sigD[i]) + "," + DoubleToString(g_sigP[i], _Digits) + "]";
     }
   s += "],\"positions\":[";
   bool first = true;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      if(PositionGetTicket(i) == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(!first) s += ",";
      first = false;
      s += "{\"type\":\"" + (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? "BUY" : "SELL") + "\",\"open\":" + DoubleToString(PositionGetDouble(POSITION_PRICE_OPEN), _Digits) +
           ",\"sl\":" + DoubleToString(PositionGetDouble(POSITION_SL), _Digits) + ",\"tp\":" + DoubleToString(PositionGetDouble(POSITION_TP), _Digits) +
           ",\"profit\":" + DoubleToString(PositionGetDouble(POSITION_PROFIT), 2) + "}";
     }
   s += "]}";
   int h = FileOpen(InpFeedArquivo, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_SHARE_READ | FILE_SHARE_WRITE);
   if(h == INVALID_HANDLE) return;
   FileWriteString(h, s);
   FileClose(h);
  }

//+------------------------------------------------------------------+
//| Cliques                                                           |
//+------------------------------------------------------------------+
void TratarBotao(const string b)
  {
   if(b == "BTN_G1") g_GrpOn[1] = !g_GrpOn[1];
   else if(b == "BTN_G2") g_GrpOn[2] = !g_GrpOn[2];
   else if(b == "BTN_G3") g_GrpOn[3] = !g_GrpOn[3];
   else if(b == "BTN_G4") g_GrpOn[4] = !g_GrpOn[4];
   else if(b == "BTN_AUTO") { if(InpModoManual) g_AutoTrade = false; else { g_AutoTrade = !g_AutoTrade; if(g_AutoTrade && !g_LicOk) g_AutoTrade = false; } }
   else if(b == "BTN_ARM")
     {
      if(!g_GridArmado)
        { g_ManualLock = false; g_MetaAtingida = false; g_PicoLucroUSD = 0.0; }
      g_GridArmado = !g_GridArmado;
     }
   else if(b == "BTN_D5") DisparoManual(true, 5);
   else if(b == "BTN_D10") DisparoManual(true, 10);
   else if(b == "BTN_S5") DisparoManual(false, 5);
   else if(b == "BTN_DS10") DisparoManual(false, 10);
   else if(b == "BTN_TAMM") { g_WPct = MathMax(40, g_WPct - 5); g_HPct = MathMax(25, g_HPct - 5); CriarCanvas(); }
   else if(b == "BTN_TAMP") { g_WPct = MathMin(100, g_WPct + 5); g_HPct = MathMin(100, g_HPct + 5); CriarCanvas(); }
   else if(b == "BTN_ALTM") { g_HPct = MathMax(25, g_HPct - 5); CriarCanvas(); }
   else if(b == "BTN_ALTP") { g_HPct = MathMin(100, g_HPct + 5); CriarCanvas(); }
   else if(b == "BTN_FECHAR") FecharTudo();
   else if(b == "BTN_TF")
     {
      if(g_Auto) { g_Auto = false; g_ManualTF = g_Base[0]; }
      else
        {
         int im = IndiceBase(g_ManualTF);
         if(im < 0 || im >= ArraySize(g_Base) - 1) g_Auto = true; else g_ManualTF = g_Base[im + 1];
        }
      g_ShiftInicio = 0;
      ConstruirCamadas();
     }
   else if(b == "BTN_NUP") MudarNivel(+1);
   else if(b == "BTN_NDN") MudarNivel(-1);
   else if(b == "BTN_YP") g_ZoomY = MathMin(20.0, g_ZoomY * MathMax(1.05, InpPassoZoomY));
   else if(b == "BTN_YM") g_ZoomY = MathMax(0.4, g_ZoomY / MathMax(1.05, InpPassoZoomY));
   else if(b == "BTN_YR") g_ZoomY = 1.0;
   else if(b == "BTN_Q1") g_QtdCandles = 1;
   else if(b == "BTN_Q2") g_QtdCandles = 2;
   else if(b == "BTN_Q3") g_QtdCandles = 3;
   else if(b == "BTN_Q5") g_QtdCandles = 5;
   else if(b == "BTN_MENOS") g_QtdCandles = MathMax(1, g_QtdCandles - 1);
   else if(b == "BTN_MAIS") g_QtdCandles = MathMin(12, g_QtdCandles + 1);
   else if(b == "BTN_ANT") g_ShiftInicio++;
   else if(b == "BTN_PROX") g_ShiftInicio = MathMax(0, g_ShiftInicio - 1);
   else if(b == "BTN_ATUAL") g_ShiftInicio = 0;
   else if(b == "BTN_INV") g_MacroCheio = !g_MacroCheio;
   else if(b == "BTN_PAVIO") g_ShowPavios = !g_ShowPavios;
   else if(b == "BTN_C2") g_ShowL[1] = !g_ShowL[1];
   else if(b == "BTN_C3") g_ShowL[2] = !g_ShowL[2];
   else if(b == "BTN_C4") g_ShowL[3] = !g_ShowL[3];
   else if(b == "BTN_S10") g_ShowS10 = !g_ShowS10;
   else if(b == "BTN_BG") g_BgMode = (ENUM_BG_MODE)(((int)g_BgMode + 1) % 3);
   else if(b == "BTN_FP") g_FontAdj = MathMin(10, g_FontAdj + 1);
   else if(b == "BTN_FM") g_FontAdj = MathMax(-4, g_FontAdj - 1);
   else if(b == "BTN_TXT_MAIS") g_FooterFontSize = MathMin(20, g_FooterFontSize + 1);
   else if(b == "BTN_TXT_MENOS") g_FooterFontSize = MathMax(6, g_FooterFontSize - 1);
   else if(b == "BTN_TXT_VIS") g_ShowFooter = !g_ShowFooter;
   else if(b == "BTN_UT") { g_UseUT = !g_UseUT; CalcVotos(); DesenharGrafico(); }
   else if(b == "BTN_HMA") { g_UseHMA = !g_UseHMA; CalcVotos(); DesenharGrafico(); }
   else if(b == "BTN_ORB") { g_UseORB = !g_UseORB; CalcVotos(); DesenharGrafico(); }
   else if(b == "BTN_SR") { g_UseSR = !g_UseSR; CalcVotos(); DesenharGrafico(); }
   else if(b == "BTN_MAS") { g_UseMAStop = !g_UseMAStop; CalcVotos(); DesenharGrafico(); }
   else if(b == "BTN_HUD") { g_UseHUD = !g_UseHUD; CalcVotos(); }
   else if(b == "BTN_HA") { g_UseHA = !g_UseHA; CalcSignals(); CalcVotos(); }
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
   else if(b == "BTN_GTIPO") g_GridStop = !g_GridStop;
   else if(b == "BTN_BUY")  EnviarMercado(true, NormLot(g_Lote), "MANUAL BUY", false);
   else if(b == "BTN_SELL") EnviarMercado(false, NormLot(g_Lote), "MANUAL SELL", false);
   else if(b == "BTN_BLMT") OrdemPendenteManual(true, 0);
   else if(b == "BTN_SLMT") OrdemPendenteManual(false, 0);
   else if(b == "BTN_BSTP") OrdemPendenteManual(true, 1);
   else if(b == "BTN_SSTP") OrdemPendenteManual(false, 1);
   else if(b == "BTN_BSTL") OrdemPendenteManual(true, 2);
   else if(b == "BTN_SSTL") OrdemPendenteManual(false, 2);
   else if(b == "BTN_GBUY") GridPendentes(true);
   else if(b == "BTN_GSELL") GridPendentes(false);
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
   else if(b == "BTN_GRAF") { g_ShowGraf = !g_ShowGraf; DesenharGrafico(); }
   else if(b == "BTN_ESC") g_ScaleLvl = !g_ScaleLvl;
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE)
     {
      CriarCanvas();
      if(g_Auto) ConstruirCamadas();
      OrganizarBotoes();
      DesenharTudo();
      ChartRedraw(0);
      g_dirty = true;
     }
   else if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(StringFind(sparam, P) != 0) return;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      TratarBotao(StringSubstr(sparam, StringLen(P)));
      AtualizarTextosPainel();
      DesenharTudo();
      ChartRedraw();
     }
   else if(id == CHARTEVENT_CLICK)
     {
      int cx = (int)lparam - g_CvX, cy = (int)dparam - g_CvY;
      if(cx < 0 || cy < 0 || cx > g_CvW || cy > g_CvH) return;
      if(cy > g_TopY + 1 && cy < g_CvH - g_BotMargin)
        {
         int total = ArraySize(g_CandleX1);
         for(int i = 0; i < total; i++)
            if(cx >= g_CandleX1[i] && cx <= g_CandleX2[i])
              {
               if(g_QtdCandles > 1) { g_ShiftInicio += (total - 1 - i); g_QtdCandles = 1; }
               else
                 {
                  int im = IndiceBase(g_LTF[0]);
                  if(im > 0) { g_Auto = false; g_ManualTF = g_Base[im - 1]; g_QtdCandles = 6; g_ShiftInicio = 0; ConstruirCamadas(); }
                 }
               AtualizarTextosPainel();
               DesenharTudo();
               break;
              }
        }
     }
  }

//+------------------------------------------------------------------+
//| Ciclo de vida                                                     |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_LicOk = VerificarLicenca(g_LicMsg);
   if(!g_LicOk)
     {
      Alert("Matrioshka PRO: ", g_LicMsg);
      return INIT_FAILED;
     }
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_QtdCandles = MathMax(1, MathMin(12, InpQtdPrincipal));
   g_MacroCheio = InpMacroPreenchido;
   g_ShowPavios = InpMostrarPavios;
   g_ShowS10 = InpMostrarS10;
   g_BgMode = InpBgMode;
   g_Auto = InpAutoTF;
   g_ManualTF = (IndiceBase(InpManualMacro) >= 0) ? InpManualMacro : PERIOD_H1;
   g_WPct = MathMax(40, MathMin(100, InpLarguraPct));
   g_HPct = MathMax(25, MathMin(100, InpAlturaPct));
   g_AutoTrade = InpModoManual ? false : InpAuto;
   g_ShowGraf = InpGrafPrincipal;
   g_UseUT = InpUsarUT; g_UseHMA = InpFiltroHMA; g_UseORB = InpMostrarORB; g_UseSR = InpMostrarSR;
   g_UseMAStop = InpMostrarMAStop; g_UseHUD = InpMostrarHUD; g_UseHA = InpUsarHA;
   g_SmartTP = InpAlvoInteligente; g_SmartSL = InpStopInteligente;
   g_Lote = NormLot(InpLote); g_AlvoUSD = InpAlvoUSD;
   g_DistPend = InpDistPend; g_GridN = InpGridN; g_GridDist = InpGridDist;
   g_GrpOn[0] = true; g_GrpOn[1] = true; g_GrpOn[2] = false; g_GrpOn[3] = false; g_GrpOn[4] = true;

   for(int k = 0; k < 4; k++) { g_ShowL[k] = true; g_LTF[k] = PERIOD_CURRENT; }
   g_ColUp[0] = InpMacroAlta; g_ColDn[0] = InpMacroBaixa;
   g_ColUp[1] = InpSub1Alta;  g_ColDn[1] = InpSub1Baixa;
   g_ColUp[2] = InpSub2Alta;  g_ColDn[2] = InpSub2Baixa;
   g_ColUp[3] = InpMicroAlta; g_ColDn[3] = InpMicroBaixa;

   ConstruirCamadas();
   InitExtras();
   CriarCanvas();
   CriarPainel();
   CalcAll();
   g_lastBar = iTime(_Symbol, _Period, 0);
   EventSetMillisecondTimer(400);
   g_dirty = true;
   DesenharTudo();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   for(int i = 0; i < EXT_N; i++)
      if(g_extH[i] != INVALID_HANDLE) IndicatorRelease(g_extH[i]);
   ExtCanvas.Destroy();
   ObjectsDeleteAll(0, P);
   ChartRedraw();
  }

void OnTick()
  {
   bool novaBarra = false;
   datetime b0 = iTime(_Symbol, _Period, 0);
   if(b0 != g_lastBar)
     {
      g_lastBar = b0;
      novaBarra = true;
      CalcAll();
      if(!InpRevSoReversao) Automacao();   // entrada por tendencia (votacao)
     }
   if(InpRevAtivo)
     {
      static datetime ult = 0;
      if(!InpRevVelaViva) { if(novaBarra) AutomacaoReversao(); }
      else if(TimeCurrent() != ult) { ult = TimeCurrent(); AutomacaoReversao(); }
     }
   ProtegerMetaManual();
   if(g_TrailOn) TrailingTodas();
   if(InpTrailUSDAtivo && !InpModoManual && !g_TrailOn) GerenciarPosicaoDolar();
   g_dirty = true;
  }

void OnTimer()
  {
   g_tick++;
   if(g_tick % 150 == 0) // ~1 min
     {
      string m;
      bool ok = VerificarLicenca(m);
      if(!ok && g_LicOk) { g_LicOk = false; g_LicMsg = m; g_AutoTrade = false; Alert("Matrioshka PRO: ", m); }
     }
   if(g_tick % 3 == 0) { CalcForca(); CalcVotos(); EscreverFeed(); }
   ProtegerMetaManual();
   if(!g_dirty) return;
   g_dirty = false;
   DesenharTudo();
  }
//+------------------------------------------------------------------+
