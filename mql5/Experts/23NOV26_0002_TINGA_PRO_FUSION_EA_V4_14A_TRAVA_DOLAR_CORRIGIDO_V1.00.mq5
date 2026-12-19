//+------------------------------------------------------------------+
//|                                    TINGA_PRO_FUSION_EA_V4.13.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                       TINGA_PRO_FUSION_EA.mq5    |
//|        Motor Unificado: TINGA + Adaptive S/R + Pavio + Setas ATR |
//|   Cockpit Aviao Multipaginas + Transmissao Ao Vivo p/ Link Web   |
//+------------------------------------------------------------------+
#property copyright "Tinga HFT Cockpit Educativo"
#property version   "4.13"
#property strict
#property description "Tinga Fusion V4.13 - Cofre do dia, trailing em ATR, disciplina de entradas, regiao obrigatoria, relogios sem delay"

#include <Trade\Trade.mqh>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

//====================================================================
// 1. PARAMETROS DE ENTRADA (INPUTS)
//====================================================================
input group "=== 1. Identificacao e Nucleo Tinga ==="
input long           InpMagic              = 37532;
input string         InpOrderComment       = "TINGA_FUSION";
input int            InpSlippagePoints     = 50;
input double         InpLotFix             = 0.02;
input bool           InpUseFixedLotOnly    = true;
input double         InpLotDivide          = 500000.0;
input int            InpDistancePips       = 22;
input int            InpClosePips          = 20;
input int            InpEmaFast            = 5;
input int            InpEmaSlow            = 12;
input int            InpEmaDistancePips    = 7;      // V4.10: era 4 (muito sensivel)
input int            InpPipPoints          = 0;         // Points por pip (0=Auto: 1 em 2-dig, 10 em 3/5-dig)
input bool           InpUseReversal        = false;     // V4.11: OFF = so um lado (sem flip de cesta)
input bool           InpUseATRGrid         = true;
input int            InpATRPeriod          = 14;

input group "=== 1B. Calibragem Automatica p/ CRIPTO (V4) ==="
input bool           InpAutoPipATR          = true;   // Escalar grade/alvo pelo ATR (essencial em cripto)
input double         InpTargetATRmult       = 1.5;    // Alvo da cesta = ATR x este multiplicador
input double         InpMinTargetSpreadMult = 3.0;   // Nao abrir se alvo < N x spread (0=off)
input int            InpMaxSignalAgeBars    = 2;     // Sinal expira em N barras (0=nunca expira)

input group "=== 2. Fusao Educacional: 3 Motores Integrados ==="
input bool           InpUseSetasFilter     = true;   // Bloquear Inercia ATR + Exigir Forca %
input double         InpInerciaATR         = 0.28;      // V4.10: era 0.35 (mais rigoroso)
input double         InpDeslocamentoATR    = 0.45;      // Deslocamento minimo para seta vertical
input double         InpMinForcePct        = 60.0;   // V4.10: era 58 (muito permissivo)

input bool           InpUseAdaptiveSR      = true;   // Bloquear entradas coladas em Suporte/Resistencia
input int            InpSRLookback         = 300;       // Barras para calculo de zonas S/R
input int            InpSRPivotDepth       = 3;         // Profundidade dos pivos
input double         InpSRMinScore         = 55.0;      // Score minimo da zona para bloquear (0..100)
input int            InpSRMinClearancePips = 18;   // Espaco livre minimo ate zona oposta (pips)

input bool           InpUsePavioFilter     = true;   // Filtrar por Pavio Dominante + Intensidade de Volume
input int            InpVolNormPeriod      = 50;        // Media de referencia do volume
input double         InpMinVolIntensity    = 90.0;  // V4.10: era 85 (abaixo da media)
input double         InpMaxOpposingWick    = 32.0;   // V4.10: era 38 (mais rigoroso)
input bool           InpSmartGridClimax    = true;   // Pausar grade durante climax institucional contra

input group "=== 3. Protecoes de Risco ==="
input int            InpMaxOrders          = 8;
input bool           InpUseEmergencySL     = true;
input double         InpEmergencySL_ATR    = 6.0;
input int            InpEmergencySLMinPips = 150;
input bool           InpUseBasketStop      = true;
input double         InpBasketStopPct      = 6.0;
input bool           InpUseBasketLock      = true;
input double         InpBasketLockAtPct    = 60.0;
input int            InpMaxSpreadPoints    = 2000;      // Trava spread maximo em pontos (0=off) - CRIPTO: 1000 a 2000
input double         InpMaxDailyLossPct    = 5.0;       // Limite de perda diaria % saldo (0=off)
input double         InpDailyProfitTargetPct = 0.0;     // Meta lucro diario % p/ pausar novas entradas (0=off)
input bool           InpUseBasketTrailing  = true;      // Trailing Stop inteligente da cesta em lucro
input int            InpTrailStartPips     = 14;        // Armar trailing ao atingir X pips de lucro
input int            InpTrailStepPips      = 5;         // Fechar protegendo se recuar X pips do pico
input bool           InpTargetTightens     = true;      // V4.13: ALVO nao fecha a cesta: aperta o trailing e deixa correr
input double         InpMinLockSpreadMult  = 1.5;       // V4.13: lucro minimo travado = N x spread (nunca devolve o custo)

input group "=== 3B. COFRE DO DIA: guardar o que ganha (V4.13) ==="
input bool           InpUseDayVault        = true;      // Cofre diario: trava o dia se devolver demais
input double         InpVaultStartPct      = 0.30;      // Arma o cofre quando o dia lucra X% do saldo
input double         InpVaultGivebackPct   = 35.0;      // Pode devolver ate X% do PICO do dia; passou disso, fecha tudo e para ate amanha

input group "=== 3C. DISCIPLINA: menos tiros (V4.13) ==="
input int            InpCooldownBars       = 1;         // Barras de espera apos cesta no lucro
input int            InpCooldownLossBars   = 4;        // Barras de espera apos cesta no prejuizo
input int            InpMaxEntriesPerDay   = 10;        // Maximo de entradas novas por dia (0=off)
input int            InpMaxConsecLosses    = 3;         // Perdas seguidas para pausar (0=off)
input int            InpPauseMinAfterLoss  = 60;        // Minutos de pausa apos a sequencia de perdas
input bool           InpRequireRegion      = false;      // So entra perto de REGIAO: compra em suporte, venda em resistencia
input double         InpRegionMaxATR       = 1.5;       // Distancia maxima da regiao (em ATR)
input double         InpRegionMinScore     = 45.0;      // Score minimo da regiao (0..100)
input bool           InpUseTimeFilter      = false;     // Ativar janela de horario (hora servidor)
input int            InpStartHour          = 1;         // Hora inicial permitida (0..23)
input int            InpEndHour            = 23;        // Hora final permitida (0..23)

input group "=== 4. Cockpit Aviao, Tema, Idioma & Visual ==="
enum ENUM_TINGA_LANG
  {
   LANG_PT = 0, // Portugues (PT)
   LANG_EN = 1, // English (EN)
   LANG_ES = 2, // Espanol (ES)
   LANG_AR = 3  // Arabic (AR)
  };
enum ENUM_TINGA_THEME
  {
   THM_ABYSS       = 0, // Escuro 1: Cockpit Abismo
   THM_MATRIX      = 1, // Escuro 2: Radar Carbono
   THM_AMBER       = 2, // Escuro 3: Cabine Ambar
   THM_LIGHT_ICE   = 3, // Claro 1: Dia Institucional
   THM_LIGHT_PAPER = 4  // Claro 2: Papel Tecnico
  };
input ENUM_TINGA_LANG  InpLanguage          = LANG_PT; // Idioma do Cockpit (PT/EN/ES/AR)
input ENUM_TINGA_THEME InpThemePreset       = THM_ABYSS; // Pre-configuracao de Cores (3 Escuras / 2 Claras)
input bool           InpAutoTradeOnInit    = true;      // Iniciar com motor automatico ligado
input bool           InpShowPanel          = true;      // Exibir painel multipaginas clicavel
input bool           InpShowGauges         = true;      // Exibir relogios analogicos + luzes de aviso
input bool           InpShowFlightTicker   = true;      // Exibir fita de voo rolante no cabecalho
input bool           InpApplyCockpitTheme  = true;      // Aplicar paleta do tema selecionado no grafico
input bool           InpShowEMAOnChart     = true;      // Desenhar EMA Rapida (Ciano) e Lenta (Ambar)
input bool           InpShowSetasOnChart   = true;      // Desenhar Setas ATR PRO V3 + Caixas de Inercia
input bool           InpShowZonesOnChart   = true;      // Desenhar Zonas Adaptive S/R + Losangos
input bool           InpShowPavioOnChart   = true;      // Desenhar Tags de Volume (1.6x/2.1x) + Rejeicao
input bool           InpShowBasketLines    = true;      // Desenhar Preco Medio e Alvo da Cesta
input int            InpPanelX             = 40;        // Posicao X do painel (V4.11: longe do canto)
input int            InpPanelY             = 30;        // Posicao Y do painel (V4.11)
input int            InpTimerMs            = 250;       // Taxa de atualizacao do cockpit (ms)

input group "=== 5. Transmissao Ao Vivo (Link Web / Site / Redes) ==="
input bool           InpLiveStreamOn       = false;     // Ligar transmissao ao vivo p/ Site e Link Publico
input string         InpLiveServerURL      = "https://ais-dev-oy3drqx3eed4rmvw7ywh6o-387407055114.us-west2.run.app/api/mt5/ingest"; // URL de ingestao do Cockpit
input string         InpLiveChannelId      = "tinga-xauusd"; // Nome do canal publico (slug)
input string         InpLiveSecretKey      = "Tinga2026"; // Chave secreta do canal
input int            InpLiveIntervalMs     = 250;       // Intervalo entre pulsos ao vivo (ms)

//====================================================================
// 2. PALETA DINAMICA (5 TEMAS), IDIOMAS (PT/EN/ES/AR) & CONSTANTES
//====================================================================
#define PF        "TTXF_P_"
#define PG        "TTXF_G_"
#define GS        80

int   g_lang  = 0;
int   g_theme = 0;

color g_cBg=C'12,16,22', g_cHdr=C'26,34,46', g_cCard=C'20,26,36', g_cBrd=C'48,60,76';
color g_cTit=C'160,176,192', g_cTxt=C'232,238,244', g_cBuy=C'0,200,130', g_cSell=C'226,70,82';
color g_cNeu=C'104,116,128', g_cWarn=C'224,180,70', g_cAcc=C'0,200,180';
color g_cBtn=C'36,46,60', g_cOnb=C'0,115,195', g_cBtns=C'158,48,56', g_cBtnTxt=clrWhite;
color g_cChartBg=C'9,14,26', g_cChartFg=C'148,163,184', g_cGrid=C'22,32,50';
color g_cBidLine=C'245,158,11', g_cAskLine=C'56,189,248';
color g_cGaugeBg=C'8,12,18', g_cLedBg=C'5,8,12', g_cLedHdr=C'12,20,28';
color g_cSupZone=C'14,62,46', g_cResZone=C'74,22,30';

#define C_BG      g_cBg
#define C_HDR     g_cHdr
#define C_CARD    g_cCard
#define C_BRD     g_cBrd
#define C_TIT     g_cTit
#define C_TXT     g_cTxt
#define C_BUY     g_cBuy
#define C_SELL    g_cSell
#define C_NEU     g_cNeu
#define C_WARN    g_cWarn
#define C_ACC     g_cAcc
#define C_BTN     g_cBtn
#define C_ONB     g_cOnb
#define C_BTNS    g_cBtns

//====================================================================
// 3. ESTRUTURAS & VARIAVEIS GLOBAIS (TODAS DECLARADAS ANTES DAS FUNCOES)
//====================================================================
struct BasketInfo
  {
   int      count;
   double   volume;
   double   avgPrice;
   double   lastPrice;
   double   floatingProfit;
   datetime lastTime;
  };

struct PriceZone
  {
   double   center;
   double   half_width;
   double   rejection_sum;
   int      touches;
   datetime newest_touch;
   double   score;
   bool     is_support;
  };

struct FusionTelemetry
  {
   // Camada 1: EMA 5/12
   double   emaFastVal;
   double   emaSlowVal;
   double   emaSpreadPips;
   double   atrVal;
   // Camada 2: Setas PRO V3
   bool     isInertia;
   double   buyerForce;
   double   sellerForce;
   double   atrDisp;
   string   regimeLabel;
   // Camada 3: Adaptive S/R
   double   nearestSup;
   double   supScore;
   double   supDistPips;
   double   nearestRes;
   double   resScore;
   double   resDistPips;
   // Camada 4: Pavio + Volume
   double   volIntensity;
   double   velocityTps;
   double   dominantWick;
   double   pressureTopBot;
   // Status das 4 travas (1=OK, -1=BLOQ, 0=AGUARDA, 2=OFF)
   int      gateEma;
   int      gateSetas;
   int      gateSR;
   int      gatePavio;
   string   lastGateStatus;
   string   lastDecisionReason;
  };

CTrade           trade;
int              m_hFast = INVALID_HANDLE;
int              m_hSlow = INVALID_HANDLE;
int              m_hATR  = INVALID_HANDLE;
double           m_pip = 0.0, m_point = 0.0;
int              m_digits = 0;
int              m_cw = 0, m_ch = 0;

// Estado do motor e chaves clicaveis em tempo real
bool             g_autoOn      = true;
bool             g_paused      = false;
bool             g_useSetas    = true;
bool             g_useSR       = true;
bool             g_usePavio    = true;
bool             g_useSmartGrd = true;
bool             g_useBELock   = true;

//+------------------------------------------------------------------+
//| V4.14 - TRAVA DE LUCRO EM DINHEIRO                              |
//+------------------------------------------------------------------+
input bool           InpUseMoneyLock        = true;   // Liga/desliga a trava financeira da cesta
input double         InpMoneyLockStep       = 5.0;    // Degrau financeiro: $5, $10, $15, $20...
input double         InpMoneyLockBreath     = 2.0;    // Respiro permitido abaixo do degrau conquistado
input double         InpMoneyLockStart      = 5.0;    // Primeiro lucro que arma a trava
input double         InpCycleProfitTarget   = 100.0;  // Meta do ciclo; 0 = desliga

bool             g_trailOn     = true;   // V4.11: trailing runtime (botao no painel)
bool             g_moneyLockOn = true;   // Trava financeira runtime
bool             g_cycleTargetHit = false;
double           g_buyMoneyPeak = 0.0;
double           g_sellMoneyPeak = 0.0;
double           g_buyMoneyFloor = 0.0;
double           g_moneyLockStep = 5.0;
double           g_moneyLockBreath = 2.0;
double           g_sellMoneyFloor = 0.0;
int              g_trailStart  = 14;     // runtime start pips
int              g_trailStep   = 5;      // runtime step pips
bool             g_useFixedLot = true;
bool             g_visTheme    = true;
bool             g_visEMA      = true;
bool             g_visSetas    = true;
bool             g_visSR       = true;
bool             g_visPavio    = true;
bool             g_visBasket   = true;
bool             g_climaxHit   = false;
bool             g_beBuyLocked = false;
bool             g_beSellLocked= false;

// Estado do painel multipaginas
int              g_page        = 0;     // 0=VOO, 1=MOTORES, 2=CESTA, 3=CONTROLES
bool             g_collapsed   = false;
int              g_tickerPos   = 0;
string           g_ledLog[5];
ulong            g_lastPushMs  = 0;
bool             g_liveHistorySent = false;
bool             g_webReqWarned = false;
string           g_lastEvId    = "";
string           g_lastEvCat   = "entry";
string           g_lastEvTitle = "";
string           g_lastEvTag   = "";

// Estatisticas, Protecoes & Sinais
int              m_lastSignal  = 0;
datetime         m_lastSignalBar = 0;
datetime         m_lastCrossOriginTime = 0;
datetime         m_lastSRCalc  = 0;
int              g_approvedCnt = 0;
int              g_blockedCnt  = 0;
int              g_closedCnt   = 0;
int              g_winsCnt     = 0;
double           g_closedPL    = 0.0;
double           g_dailyClosedPL = 0.0;
double           g_buyPeakPips = 0.0;
double           g_sellPeakPips= 0.0;
double           g_buyPeakPrice= 0.0;  // V4.12: pico em preco
double           g_sellPeakPrice=0.0;
bool             g_spreadBlocked = false;
bool             g_dailyLimitHit = false;
bool             g_timeBlocked   = false;
datetime         g_lastProtLog   = 0;
// V4.13: COFRE + DISCIPLINA + cache
datetime         g_dayKey        = 0;
double           g_dayPeak       = 0.0;
bool             g_vaultHalt     = false;
int              g_entriesToday  = 0;
int              g_consecLoss    = 0;
datetime         g_pauseUntil    = 0;
datetime         g_cooldownUntil = 0;
int              g_prevBuyCnt    = 0;
int              g_prevSellCnt   = 0;
datetime         g_buyOpenTime   = 0;
datetime         g_sellOpenTime  = 0;
double           g_buyTrailLine  = 0.0;
double           g_sellTrailLine = 0.0;
ulong            g_dailyCacheMs  = 0;
double           g_dailyCache    = 0.0;
ulong            g_pushBackoffUntil = 0;

PriceZone        g_zones[];
FusionTelemetry  g_tel;

// Cache de renderizacao ultra-rapida (0-delay nos relogios e tick momentum ao vivo)
uint             g_gaugeBase[6 * GS * GS];
int              g_gaugeLastVal[6];
int              g_gaugeLastTheme = -1;
datetime         g_lastVisBarTime = 0;
bool             g_visForceRedraw = true;
ulong            g_lastFastDrawMs = 0;
ulong            g_lastSlowDrawMs = 0;
double           g_tickPrevBid    = 0.0;
double           g_tickMomentum   = 0.0;

//====================================================================
// 4. UTILITARIOS E TELEMETRIA LED
//====================================================================
double ClampVal(const double v, const double lo, const double hi)
  {
   if(v < lo) return lo;
   if(v > hi) return hi;
   return v;
  }

void LedLog(const string msg)
  {
   for(int i = 4; i > 0; i--) g_ledLog[i] = g_ledLog[i - 1];
   g_ledLog[0] = StringFormat("[%s] %s", TimeToString(TimeCurrent(), TIME_SECONDS), msg);
  }

void SetLiveEvent(const string cat, const string tag, const string title)
  {
   g_lastEvId = IntegerToString((long)TimeCurrent()) + "_" + IntegerToString(GetTickCount());
   g_lastEvCat = cat;
   g_lastEvTag = tag;
   g_lastEvTitle = title;
  }

double NormalizePrice(double price)
  {
   double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0.0) tick = m_point;
   if(tick > 0.0) price = MathRound(price / tick) * tick;
   return NormalizeDouble(price, m_digits);
  }

double NormalizeVolume(double vol)
  {
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double vstep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(vol < vmin) vol = vmin;
   if(vmax > 0.0 && vol > vmax) vol = vmax;
   if(vstep > 0.0) vol = MathFloor(vol / vstep + 1e-7) * vstep;
   return NormalizeDouble(MathMax(vmin, vol), 8);
  }

double GridLot()
  {
   if(g_useFixedLot || InpLotDivide <= 0.0)
      return NormalizeVolume(InpLotFix);
   return NormalizeVolume(AccountInfoDouble(ACCOUNT_BALANCE) / InpLotDivide);
  }

//--------------------------------------------------------------------
// V4 CRIPTO: calibragem do "pip" pelo ATR.
// Em BTCUST/ETHUST/BNBUST o point (0,01) e minusculo perto do preco:
// 20 "pips" viram 0,20 USD, menos que o spread. Aqui o pip passa a valer
// (ATR x InpTargetATRmult) / InpClosePips, de modo que o ALVO da cesta
// e a GRADE fiquem na escala do ativo. Em Forex o valor continua
// proximo do point, porque o ATR la tambem e pequeno.
void UpdateDynamicPip()
  {
   if(!InpAutoPipATR) return;
   double abuf[];
   ArraySetAsSeries(abuf, true);
   if(CopyBuffer(m_hATR, 0, 0, 2, abuf) < 1 || abuf[0] <= 0.0) return; // ATR ainda nao pronto
   double atr    = abuf[0];
   double newPip = atr * InpTargetATRmult / MathMax(1.0, (double)InpClosePips);
   double price  = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(price > 0.0 && newPip > price / 50.0) newPip = price / 50.0;     // trava de seguranca
   if(newPip < m_point) newPip = m_point;
   m_pip = newPip;
  }

datetime g_v4LogTime = 0;

// V4 CRIPTO: o alvo da cesta precisa pagar o spread, senao a cesta nasce perdendo.
bool V4TargetPaysSpread()
  {
   if(InpMinTargetSpreadMult <= 0.0) return true;
   double spr = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(spr <= 0.0) return true;
   double tgt = InpClosePips * m_pip;
   if(tgt >= spr * InpMinTargetSpreadMult) return true;
   if(TimeCurrent() - g_v4LogTime >= 30)
     {
      g_v4LogTime = TimeCurrent();
      LedLog(StringFormat("VETADO Spread: alvo %s < %.1fx spread %s",
                          DoubleToString(tgt, m_digits), InpMinTargetSpreadMult, DoubleToString(spr, m_digits)));
     }
   return false;
  }

double CurrentATR()
  {
   double buf[];
   ArraySetAsSeries(buf, true);
   if(CopyBuffer(m_hATR, 0, 0, 2, buf) >= 1 && buf[0] > 0.0) return buf[0];
   return m_point * 30.0;
  }

//====================================================================
// 5. MOTOR 2: ADAPTIVE SUPPORT & RESISTANCE (INTEGRADO)
//====================================================================
void UpdateLiveSRDistances()
  {
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid <= 0.0 || ask <= 0.0) return;
   double curPrice = bid;
   g_tel.nearestSup = 0.0; g_tel.supScore = 0.0; g_tel.supDistPips = 999.0;
   g_tel.nearestRes = 0.0; g_tel.resScore = 0.0; g_tel.resDistPips = 999.0;

   for(int i = 0; i < ArraySize(g_zones); i++)
     {
      if(g_zones[i].touches < 2) continue;
      if(g_zones[i].center <= curPrice)
        {
         if(g_tel.nearestSup == 0.0 || g_zones[i].center > g_tel.nearestSup)
           {
            g_tel.nearestSup = g_zones[i].center;
            g_tel.supScore = g_zones[i].score;
            g_tel.supDistPips = MathMax(0.0, (bid - g_zones[i].center) / m_pip);
           }
        }
      else
        {
         if(g_tel.nearestRes == 0.0 || g_zones[i].center < g_tel.nearestRes)
           {
            g_tel.nearestRes = g_zones[i].center;
            g_tel.resScore = g_zones[i].score;
            g_tel.resDistPips = MathMax(0.0, (g_zones[i].center - ask) / m_pip);
           }
        }
     }
  }

void UpdateAdaptiveSR()
  {
   if(TimeCurrent() - m_lastSRCalc < 3 && m_lastSRCalc > 0)
     {
      UpdateLiveSRDistances();
      return;
     }
   m_lastSRCalc = TimeCurrent();

   MqlRates rates[];
   int copied = CopyRates(_Symbol, PERIOD_CURRENT, 1, InpSRLookback, rates);
   if(copied < InpATRPeriod + InpSRPivotDepth * 2 + 5) return;
   ArraySetAsSeries(rates, false);
   ArrayResize(g_zones, 0);

   double atr[];
   ArrayResize(atr, copied);
   ArrayInitialize(atr, 0.0);
   double run = 0.0;
   for(int i = 1; i < copied; i++)
     {
      double tr = MathMax(rates[i].high - rates[i].low,
                  MathMax(MathAbs(rates[i].high - rates[i-1].close), MathAbs(rates[i].low - rates[i-1].close)));
      if(i <= InpATRPeriod) { run += tr; if(i == InpATRPeriod) atr[i] = run / InpATRPeriod; }
      else atr[i] = (atr[i-1] * (InpATRPeriod - 1) + tr) / InpATRPeriod;
     }

   for(int i = MathMax(InpATRPeriod, InpSRPivotDepth); i <= copied - InpSRPivotDepth - 1; i++)
     {
      if(atr[i] <= 0.0) continue;
      bool pH = true, pL = true;
      for(int o = 1; o <= InpSRPivotDepth; o++)
        {
         if(rates[i].high <= rates[i-o].high || rates[i].high < rates[i+o].high) pH = false;
         if(rates[i].low  >= rates[i-o].low  || rates[i].low  > rates[i+o].low)  pL = false;
        }
      if(pH || pL)
        {
         double px = pH ? rates[i].high : rates[i].low;
         double ext = px;
         int fin = MathMin(copied - 1, i + 8);
         for(int k = i + 1; k <= fin; k++)
            ext = pH ? MathMin(ext, rates[k].low) : MathMax(ext, rates[k].high);
         double rej = (pH ? MathMax(0.0, px - ext) : MathMax(0.0, ext - px)) / atr[i];

         double mergeD = atr[i] * 0.35;
         int nearestIdx = -1; double bestD = DBL_MAX;
         for(int z = 0; z < ArraySize(g_zones); z++)
           {
            double d = MathAbs(px - g_zones[z].center);
            if(d <= MathMax(mergeD, g_zones[z].half_width) && d < bestD) { nearestIdx = z; bestD = d; }
           }
         if(nearestIdx < 0)
           {
            int s = ArraySize(g_zones);
            ArrayResize(g_zones, s + 1);
            g_zones[s].center = px; g_zones[s].half_width = atr[i] * 0.18;
            g_zones[s].rejection_sum = rej; g_zones[s].touches = 1;
            g_zones[s].newest_touch = rates[i].time;
            g_zones[s].is_support = pL;
           }
         else
           {
            double w = (double)g_zones[nearestIdx].touches;
            g_zones[nearestIdx].center = (g_zones[nearestIdx].center * w + px) / (w + 1.0);
            g_zones[nearestIdx].rejection_sum += rej;
            g_zones[nearestIdx].touches++;
            if(rates[i].time > g_zones[nearestIdx].newest_touch)
               g_zones[nearestIdx].newest_touch = rates[i].time;
           }
        }
     }

   datetime newest = rates[copied - 1].time;
   double pSec = MathMax(60.0, (double)PeriodSeconds(PERIOD_CURRENT));
   for(int i = 0; i < ArraySize(g_zones); i++)
     {
      if(g_zones[i].touches < 2) continue;
      double age = (double)(newest - g_zones[i].newest_touch) / pSec;
      double recency = MathMax(0.0, 1.0 - age / (double)InpSRLookback);
      double avgRej = g_zones[i].rejection_sum / MathMax(1, g_zones[i].touches);
      g_zones[i].score = 100.0 * (0.45 * MathMin(1.0, g_zones[i].touches / 5.0)
                                + 0.35 * MathMin(1.0, avgRej / 3.0)
                                + 0.20 * recency);
     }
   UpdateLiveSRDistances();
  }

//====================================================================
// 6. MOTORES 3 & 4: PAVIO + VOLUME + SETAS PRO V3 (ATR + FORCA AO VIVO)
//====================================================================
void UpdateCandleAndFlowTelemetry()
  {
   double f[], s[];
   ArraySetAsSeries(f, true); ArraySetAsSeries(s, true);
   if(CopyBuffer(m_hFast, 0, 0, 2, f) >= 2 && CopyBuffer(m_hSlow, 0, 0, 2, s) >= 2)
     {
      g_tel.emaFastVal = f[0];
      g_tel.emaSlowVal = s[0];
      g_tel.emaSpreadPips = (f[0] - s[0]) / m_pip;
     }

   MqlRates r[];
   ArraySetAsSeries(r, true);
   int need = MathMax(InpVolNormPeriod + 2, 25);
   if(CopyRates(_Symbol, PERIOD_CURRENT, 0, need, r) < need) return;

   double atr = CurrentATR();
   g_tel.atrVal = atr;

   double sumV = 0.0;
   for(int k = 1; k <= InpVolNormPeriod; k++) sumV += (double)r[k].tick_volume;
   double avgV = sumV / (double)InpVolNormPeriod;

   // Projecao de ritmo em tempo real: funciona igual em M1, M5, M15 e H1!
   double psec = MathMax(60.0, (double)PeriodSeconds(PERIOD_CURRENT));
   double elapsed = MathMax(1.0, (double)(TimeCurrent() - r[0].time));
   double frac = MathMax(0.05, MathMin(1.0, elapsed / psec));
   double pacedVol = (r[0].tick_volume >= 3) ? ((double)r[0].tick_volume / frac) : (double)r[1].tick_volume;
   if(elapsed < 4.0 && r[0].tick_volume < 8)
      pacedVol = 0.5 * pacedVol + 0.5 * (double)r[1].tick_volume;

   g_tel.volIntensity = (avgV > 0.0) ? MathMin(300.0, 100.0 * pacedVol / avgV) : 100.0;
   g_tel.velocityTps = (double)r[0].tick_volume / elapsed;

   // SEMPRE le a vela AO VIVO r[0] para os relogios acompanharem cada movimento do grafico
   double rng = MathMax(m_point, r[0].high - r[0].low);
   double upW = r[0].high - MathMax(r[0].open, r[0].close);
   double loW = MathMin(r[0].open, r[0].close) - r[0].low;
   // V4.13: nos primeiros 25% da barra o pavio ao vivo ainda nao e confiavel -> usa a barra fechada anterior
   int wi = (frac < 0.25 && r[1].high > r[1].low) ? 1 : 0;
   double wRng = MathMax(m_point, r[wi].high - r[wi].low);
   double wUp  = r[wi].high - MathMax(r[wi].open, r[wi].close);
   double wLo  = MathMin(r[wi].open, r[wi].close) - r[wi].low;
   g_tel.dominantWick = (r[wi].high > r[wi].low) ? (100.0 * (wUp - wLo) / wRng) : 0.0;
   g_tel.pressureTopBot = (r[wi].high > r[wi].low) ? (100.0 * (2.0 * (r[wi].close - r[wi].low) / wRng - 1.0)) : 0.0;

   double body = r[0].close - r[0].open;
   double propCorpo = (r[0].high > r[0].low) ? (body / rng) : 0.0;
   double clv = (r[0].high > r[0].low) ? (((r[0].close - r[0].low) - (r[0].high - r[0].close)) / rng) : 0.0;
   double volRatio = g_tel.volIntensity / 100.0;

   double base = 50.0 + (propCorpo * 28.0) + (clv * 18.0) + g_tickMomentum;
   if(volRatio > 1.2)
     {
      if(propCorpo > 0) base += MathMin(14.0, (volRatio - 1.0) * 9.0);
      else if(propCorpo < 0) base -= MathMin(14.0, (volRatio - 1.0) * 9.0);
     }
   g_tel.buyerForce  = ClampVal(base, 5.0, 95.0);
   g_tel.sellerForce = 100.0 - g_tel.buyerForce;
   g_tel.atrDisp     = (r[0].close - r[1].close) / MathMax(m_point, atr);
   g_tel.isInertia   = (rng <= InpInerciaATR * atr && elapsed > psec * 0.20) || (r[0].high > r[0].low && MathAbs(body) / rng < 0.12 && elapsed > psec * 0.25);

   if(g_tel.isInertia)                 g_tel.regimeLabel = "INERCIA / COMPRESSAO";
   else if(g_tel.buyerForce >= 75.0)   g_tel.regimeLabel = "AGRESSAO COMPRADORA";
   else if(g_tel.sellerForce >= 75.0)  g_tel.regimeLabel = "AGRESSAO VENDEDORA";
   else if(clv > 0.3 && propCorpo<=0)  g_tel.regimeLabel = "ABSORCAO NO FUNDO";
   else if(clv < -0.3 && propCorpo>=0) g_tel.regimeLabel = "REJEICAO NO TOPO";
   else                                g_tel.regimeLabel = "FLUXO EQUILIBRADO";

   // Atualiza status em tempo real das 4 camadas (para LEDs do Cockpit)
   g_tel.gateEma   = (MathAbs(g_tel.emaSpreadPips) >= InpEmaDistancePips ? 1 : 0);
   g_tel.gateSetas = !g_useSetas ? 2 : (g_tel.isInertia ? -1 : (MathMax(g_tel.buyerForce, g_tel.sellerForce) >= InpMinForcePct ? 1 : 0));

   bool srTight = (g_tel.nearestRes > 0 && g_tel.resScore >= InpSRMinScore && g_tel.resDistPips < InpSRMinClearancePips) ||
                  (g_tel.nearestSup > 0 && g_tel.supScore >= InpSRMinScore && g_tel.supDistPips < InpSRMinClearancePips);
   g_tel.gateSR    = !g_useSR ? 2 : (srTight ? -1 : 1);

   bool volLow = (g_tel.volIntensity < InpMinVolIntensity);
   bool wickBad = (MathAbs(g_tel.dominantWick) > InpMaxOpposingWick);
   g_tel.gatePavio = !g_usePavio ? 2 : ((volLow || wickBad) ? -1 : 1);
  }

//====================================================================
// 7. PORTAO DE APROVACAO UNIFICADO (4 CAMADAS)
//====================================================================
bool ApproveFusionEntry(const int dir, string &reason)
  {
   // V4.13: o alvo precisa pagar o spread (antes essa funcao existia mas nunca era chamada)
   if(!V4TargetPaysSpread())
     { reason = "VETADO Custo: alvo nao paga N x spread"; return false; }

   // V4.10: filtro de qualidade - nao entrar contra deslocamento ATR forte
   if(dir > 0 && g_tel.atrDisp < -0.55)
     { reason = StringFormat("VETADO Qualidade: Desloc ATR contra compra (%.2f)", g_tel.atrDisp); return false; }
   if(dir < 0 && g_tel.atrDisp > 0.55)
     { reason = StringFormat("VETADO Qualidade: Desloc ATR contra venda (%.2f)", g_tel.atrDisp); return false; }

   if(g_useSetas)
     {
      if(g_tel.isInertia)
        { reason = "VETADO Setas: Mercado em INERCIA ATR"; return false; }
      double force = (dir > 0) ? g_tel.buyerForce : g_tel.sellerForce;
      if(force < InpMinForcePct)
        { reason = StringFormat("VETADO Setas: Forca %.0f%% < %.0f%%", force, InpMinForcePct); return false; }
     }

   if(g_useSR)
     {
      if(dir > 0 && g_tel.nearestRes > 0.0 && g_tel.resScore >= InpSRMinScore && g_tel.resDistPips < InpSRMinClearancePips)
        { reason = StringFormat("VETADO S/R: Resistencia %.0f%% a %.0fp", g_tel.resScore, g_tel.resDistPips); return false; }
      if(dir < 0 && g_tel.nearestSup > 0.0 && g_tel.supScore >= InpSRMinScore && g_tel.supDistPips < InpSRMinClearancePips)
        { reason = StringFormat("VETADO S/R: Suporte %.0f%% a %.0fp", g_tel.supScore, g_tel.supDistPips); return false; }
     }

   // V4.13: REGIAO obrigatoria - compra perto de suporte, venda perto de resistencia (distancia em ATR)
   if(InpRequireRegion)
     {
      double atrR = MathMax(g_tel.atrVal, m_point);
      if(dir > 0)
        {
         double dS = SymbolInfoDouble(_Symbol, SYMBOL_BID) - g_tel.nearestSup;
         if(!(g_tel.nearestSup > 0.0 && g_tel.supScore >= InpRegionMinScore && dS <= InpRegionMaxATR * atrR))
           { reason = "VETADO Regiao: compra longe de suporte"; return false; }
        }
      else
        {
         double dR = g_tel.nearestRes - SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         if(!(g_tel.nearestRes > 0.0 && g_tel.resScore >= InpRegionMinScore && dR <= InpRegionMaxATR * atrR))
           { reason = "VETADO Regiao: venda longe de resistencia"; return false; }
        }
     }

   if(g_usePavio)
     {
      if(g_tel.volIntensity < InpMinVolIntensity)
        { reason = StringFormat("VETADO Pavio: Volume fraco (%.0f%%)", g_tel.volIntensity); return false; }
      if(dir > 0 && g_tel.dominantWick > InpMaxOpposingWick)
        { reason = StringFormat("VETADO Pavio: Rejeicao topo (+%.0f)", g_tel.dominantWick); return false; }
      if(dir < 0 && g_tel.dominantWick < -InpMaxOpposingWick)
        { reason = StringFormat("VETADO Pavio: Rejeicao fundo (%.0f)", g_tel.dominantWick); return false; }
     }

   reason = "APROVADO PELOS 4 MOTORES + QUALIDADE";
   return true;
  }

//====================================================================
// 8. GESTAO DE CESTA, REVERSAO E PROTECOES DE RISCO
//====================================================================
int EntrySignal()
  {
   double f[], s[];
   ArraySetAsSeries(f, true); ArraySetAsSeries(s, true);
   if(CopyBuffer(m_hFast, 0, 0, 6, f) < 5 || CopyBuffer(m_hSlow, 0, 0, 6, s) < 5) return 0;

   double dNow = f[0] - s[0], minD = InpEmaDistancePips * m_pip;
   if(dNow > minD)
     {
      for(int k = 1; k <= 4; k++)
        {
         double dk = f[k] - s[k];
         if(dk <= 0.0)
           {
            datetime ot = iTime(_Symbol, PERIOD_CURRENT, k);
            if(ot != m_lastCrossOriginTime) { m_lastCrossOriginTime = ot; return 1; }
            return 0;
           }
         if(dk > minD * 1.15) break;
        }
     }
   else if(dNow < -minD)
     {
      for(int k = 1; k <= 4; k++)
        {
         double dk = f[k] - s[k];
         if(dk >= 0.0)
           {
            datetime ot = iTime(_Symbol, PERIOD_CURRENT, k);
            if(ot != m_lastCrossOriginTime) { m_lastCrossOriginTime = ot; return -1; }
            return 0;
           }
         if(dk < -minD * 1.15) break;
        }
     }
   return 0;
  }

void ConfigureTradeFilling()
  {
   long fm = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((fm & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
      trade.SetTypeFilling(ORDER_FILLING_IOC);
   else if((fm & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
      trade.SetTypeFilling(ORDER_FILLING_FOK);
   else
      trade.SetTypeFilling(ORDER_FILLING_RETURN);
   trade.SetTypeFillingBySymbol(_Symbol);
  }

bool TradeEnvAllowed(string &why)
  {
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
     { why = "Ligue 'Algo Trading' na barra superior do MT5"; return false; }
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
     { why = "Marque 'Permitir Algo Trading' nas propriedades (F7) do EA"; return false; }
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))
     { why = "Conta sem permissao de negociacao"; return false; }
   long mode = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(mode == SYMBOL_TRADE_MODE_DISABLED || mode == SYMBOL_TRADE_MODE_CLOSEONLY)
     { why = "Mercado fechado ou apenas fechamento neste ativo"; return false; }
   return true;
  }

double MinStopDistance()
  {
   double d = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * m_point;
   double spread = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(spread > 0.0 && d < spread) d = spread;
   double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick > 0.0 && d < 2.0 * tick) d = 2.0 * tick;
   if(d <= 0.0) d = 10.0 * m_point;
   return d;
  }

void GetBasket(const ENUM_POSITION_TYPE type, BasketInfo &info)
  {
   info.count = 0; info.volume = 0.0; info.avgPrice = 0.0; info.lastPrice = 0.0; info.floatingProfit = 0.0; info.lastTime = 0;
   double w = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) != type) continue;
      double vol = PositionGetDouble(POSITION_VOLUME), op = PositionGetDouble(POSITION_PRICE_OPEN);
      datetime ot = (datetime)PositionGetInteger(POSITION_TIME);
      info.count++; info.volume += vol; w += op * vol;
      info.floatingProfit += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if(ot >= info.lastTime) { info.lastTime = ot; info.lastPrice = op; }
     }
   if(info.volume > 0.0) info.avgPrice = w / info.volume;
  }

double GetDailyClosedProfitRaw()
  {
   datetime dayStart = iTime(_Symbol, PERIOD_D1, 0);
   if(dayStart <= 0)
     {
      MqlDateTime dt;
      TimeCurrent(dt);
      dt.hour = 0; dt.min = 0; dt.sec = 0;
      dayStart = StructToTime(dt);
     }
   if(!HistorySelect(dayStart, TimeCurrent())) return 0.0;
   double sum = 0.0;
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
     {
      ulong dticket = HistoryDealGetTicket(i);
      if(dticket == 0) continue;
      if(HistoryDealGetString(dticket, DEAL_SYMBOL) != _Symbol) continue;
      if(HistoryDealGetInteger(dticket, DEAL_MAGIC) != InpMagic) continue;
      long entry = HistoryDealGetInteger(dticket, DEAL_ENTRY);
      if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY)
         sum += HistoryDealGetDouble(dticket, DEAL_PROFIT) + HistoryDealGetDouble(dticket, DEAL_SWAP) + HistoryDealGetDouble(dticket, DEAL_COMMISSION);
     }
   return sum;
  }

// V4.13: HistorySelect a cada tick pesava o EA; agora relê a cada 1,5 s ou quando a quantidade de posicoes muda
double GetDailyClosedProfit()
  {
   ulong nowMs = (ulong)GetTickCount();
   if(g_dailyCacheMs > 0 && nowMs >= g_dailyCacheMs && nowMs - g_dailyCacheMs < 1500) return g_dailyCache;
   g_dailyCache = GetDailyClosedProfitRaw();
   g_dailyCacheMs = (nowMs > 0 ? nowMs : 1);
   return g_dailyCache;
  }

bool ProtectionEnvOk(const BasketInfo &bu, const BasketInfo &se, string &why)
  {
   int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   g_spreadBlocked = (InpMaxSpreadPoints > 0 && spread > InpMaxSpreadPoints);

   MqlDateTime dt;
   TimeCurrent(dt);
   bool inHours = true;
   if(InpUseTimeFilter)
     {
      if(InpStartHour <= InpEndHour) inHours = (dt.hour >= InpStartHour && dt.hour <= InpEndHour);
      else inHours = (dt.hour >= InpStartHour || dt.hour <= InpEndHour);
     }
   g_timeBlocked = !inHours;

   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double dayNet = g_dailyClosedPL + bu.floatingProfit + se.floatingProfit;
   bool lossHit = (InpMaxDailyLossPct > 0.0 && bal > 0.0 && dayNet <= -bal * (InpMaxDailyLossPct / 100.0));
   bool targetHit = (InpDailyProfitTargetPct > 0.0 && bal > 0.0 && g_dailyClosedPL >= bal * (InpDailyProfitTargetPct / 100.0));
   g_dailyLimitHit = (lossHit || targetHit);

   if(g_dailyLimitHit)
     {
      why = lossHit
         ? StringFormat("PROTECAO: Limite perda diaria %.1f%% ($%.2f)", InpMaxDailyLossPct, dayNet)
         : StringFormat("META DIARIA ATINGIDA: %.1f%% ($%+.2f)", InpDailyProfitTargetPct, g_dailyClosedPL);
      return false;
     }
   if(g_spreadBlocked)
     {
      why = StringFormat("PROTECAO SPREAD: %d pts > max %d pts", spread, InpMaxSpreadPoints);
      return false;
     }
   if(g_timeBlocked)
     {
      why = StringFormat("PROTECAO HORARIO: %02dh fora %02d-%02dh", dt.hour, InpStartHour, InpEndHour);
      return false;
     }
   return true;
  }

// V4.14: TRAVA FINANCEIRA EM ESCADA.
// Exemplo padrao: pico $20, degrau $5, respiro $2 -> piso protegido $18.
// A cesta so e fechada quando o lucro atual devolve ate o piso ja conquistado.
double MoneyLockFloor(const double peakProfit)
  {
   if(!g_moneyLockOn || !InpUseMoneyLock) return 0.0;
   if(g_moneyLockStep <= 0.0 || peakProfit < InpMoneyLockStart) return 0.0;
   double level = MathFloor(peakProfit / g_moneyLockStep) * g_moneyLockStep;
   if(level < InpMoneyLockStart) return 0.0;
   double floorValue = level - MathMax(0.0, g_moneyLockBreath);
   return MathMax(0.0, floorValue);
  }

bool MoneyLockHit(const ENUM_POSITION_TYPE type, const double floatingProfit)
  {
   double peak = (type == POSITION_TYPE_BUY ? g_buyMoneyPeak : g_sellMoneyPeak);
   if(floatingProfit > peak) peak = floatingProfit;
   double floorValue = MoneyLockFloor(peak);
   if(type == POSITION_TYPE_BUY)
     {
      g_buyMoneyPeak = peak;
      g_buyMoneyFloor = floorValue;
     }
   else
     {
      g_sellMoneyPeak = peak;
      g_sellMoneyFloor = floorValue;
     }
   return (floorValue > 0.0 && floatingProfit <= floorValue);
  }

// V4.13: TRAILING REAL e CONSISTENTE.
// - "pip" agora e dinamico (ATR) e congelado durante a vida da cesta (ver OnTick)
// - arma ao lucrar InpTrailStartPips sobre o preco medio; trava (pico - step); nunca abaixo de N x spread
// - depois do ALVO o step cai pela metade (aperta) em vez de fechar e deixar o lucro para tras
double TrailLine(const ENUM_POSITION_TYPE type, const double avg)
  {
   if(!g_trailOn || m_pip <= 0.0) return 0.0;
   bool buy = (type == POSITION_TYPE_BUY);
   double peak = buy ? g_buyPeakPrice : g_sellPeakPrice;
   if(peak <= 0.0) return 0.0;
   double gain = buy ? (peak - avg) : (avg - peak);
   double armD = (double)g_trailStart * m_pip;
   if(gain < armD) return 0.0;
   double stepD = (double)g_trailStep * m_pip;
   double tgtD  = (double)InpClosePips * m_pip;
   if(InpTargetTightens && gain >= tgtD) stepD = MathMax(stepD * 0.5, m_point);
   double spr = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double floorD = MathMax(InpMinLockSpreadMult * spr, 0.0);
   double lockD = MathMax(gain - stepD, floorD);
   if(lockD > gain) lockD = gain;
   return buy ? NormalizePrice(avg + lockD) : NormalizePrice(avg - lockD);
  }

bool TrailHit(const ENUM_POSITION_TYPE type, const double avg)
  {
   double ln = TrailLine(type, avg);
   if(type == POSITION_TYPE_BUY) g_buyTrailLine = ln; else g_sellTrailLine = ln;
   if(ln <= 0.0) return false;
   if(type == POSITION_TYPE_BUY) return (SymbolInfoDouble(_Symbol, SYMBOL_BID) <= ln);
   return (SymbolInfoDouble(_Symbol, SYMBOL_ASK) >= ln);
  }

// Backup na corretora: move o SL das ordens para a linha do trailing (so melhora, nunca piora)
void ApplyTrailingSL(const ENUM_POSITION_TYPE type, const double avgPrice, const double peakPips)
  {
   double line = TrailLine(type, avgPrice);
   if(type == POSITION_TYPE_BUY) g_buyTrailLine = line; else g_sellTrailLine = line;
   if(line <= 0.0) return;

   double minDist = MinStopDistance();
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) != type) continue;
      double curSL = PositionGetDouble(POSITION_SL);
      if(type == POSITION_TYPE_BUY)
        {
         if(line > bid - minDist) continue;
         if(curSL > 0.0 && line <= curSL + m_pip) continue;
         trade.PositionModify(tk, line, PositionGetDouble(POSITION_TP));
        }
      else
        {
         if(line < ask + minDist) continue;
         if(curSL > 0.0 && line >= curSL - m_pip) continue;
         trade.PositionModify(tk, line, PositionGetDouble(POSITION_TP));
        }
     }
  }

void CloseBasket(const ENUM_POSITION_TYPE type, const string tag)
  {
   double plSum = 0.0;
   int closedHere = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic &&
         (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == type)
        {
         double pl = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
         if(trade.PositionClose(tk)) { plSum += pl; closedHere++; }
         else
           {
            string err = StringFormat("ERRO FECHAR #%I64u (%u): %s", tk, trade.ResultRetcode(), trade.ResultComment());
            LedLog(err); Print(err);
           }
        }
     }
   if(closedHere > 0)
     {
      g_dailyCacheMs = 0;
      g_closedCnt += closedHere;
      g_closedPL += plSum;
      if(plSum >= 0.0) g_winsCnt += closedHere;
      if(type == POSITION_TYPE_BUY) { g_beBuyLocked = false; g_buyPeakPips = 0.0; g_buyPeakPrice = 0.0; }
      else { g_beSellLocked = false; g_sellPeakPips = 0.0; g_sellPeakPrice = 0.0; }
      LedLog(StringFormat("%s: %dx %s ($%+.2f)", tag, closedHere, (type == POSITION_TYPE_BUY ? "BUY" : "SELL"), plSum));
     }
  }

bool OpenOrder(const int dir, const double vol, const string ctx)
  {
   string envErr = "";
   if(!TradeEnvAllowed(envErr))
     {
      g_tel.lastGateStatus = "ALGO OFF / BLOQ";
      g_tel.lastDecisionReason = envErr;
      LedLog(envErr);
      Print("[TINGA_FUSION] ", envErr);
      return false;
     }

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0) return false;

   double sl = 0.0;
   if(InpUseEmergencySL)
     {
      double atrPips = (CurrentATR() / m_pip) * InpEmergencySL_ATR;
      double d = MathMax(MathMax((double)InpEmergencySLMinPips, atrPips) * m_pip, MinStopDistance());
      sl = (dir > 0) ? NormalizePrice(bid - d) : NormalizePrice(ask + d);
     }
   bool ok = (dir > 0) ? trade.Buy(vol, _Symbol, 0.0, sl, 0.0, InpOrderComment)
                       : trade.Sell(vol, _Symbol, 0.0, sl, 0.0, InpOrderComment);
   if(!ok && trade.ResultRetcode() == 10030)
     {
      // Fallback automatico se corretora rejeitar modo de preenchimento
      ENUM_ORDER_TYPE_FILLING tries[3];
      tries[0] = ORDER_FILLING_IOC;
      tries[1] = ORDER_FILLING_FOK;
      tries[2] = ORDER_FILLING_RETURN;
      for(int t = 0; t < 3 && !ok; t++)
        {
         trade.SetTypeFilling(tries[t]);
         ok = (dir > 0) ? trade.Buy(vol, _Symbol, 0.0, sl, 0.0, InpOrderComment)
                        : trade.Sell(vol, _Symbol, 0.0, sl, 0.0, InpOrderComment);
        }
     }
   if(ok)
      LedLog(StringFormat("%s %s %.2f @ %s", ctx, (dir > 0 ? "BUY" : "SELL"), vol, DoubleToString(dir > 0 ? ask : bid, m_digits)));
   else
     {
      string err = StringFormat("ERRO ORDEM %u: %s", trade.ResultRetcode(), trade.ResultComment());
      g_tel.lastGateStatus = "ERRO CORRETORA";
      g_tel.lastDecisionReason = err;
      LedLog(err);
      Print("[TINGA_FUSION] ", err);
     }
   return ok;
  }

//====================================================================
// 8B. V4.13: COFRE DO DIA + DISCIPLINA DE ENTRADAS
//====================================================================
void NewDayCheck()
  {
   datetime d = iTime(_Symbol, PERIOD_D1, 0);
   if(d <= 0 || d == g_dayKey) return;
   g_dayKey = d;
   g_dayPeak = 0.0;
   g_vaultHalt = false;
   g_entriesToday = 0;
   g_consecLoss = 0;
   g_pauseUntil = 0;
   g_cooldownUntil = 0;
  }

double ClosedPLSince(const datetime t0)
  {
   if(t0 <= 0) return 0.0;
   if(!HistorySelect(t0 - 5, TimeCurrent() + 5)) return 0.0;
   double sum = 0.0;
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
     {
      ulong dt = HistoryDealGetTicket(i);
      if(dt == 0) continue;
      if(HistoryDealGetString(dt, DEAL_SYMBOL) != _Symbol) continue;
      if(HistoryDealGetInteger(dt, DEAL_MAGIC) != InpMagic) continue;
      long en = HistoryDealGetInteger(dt, DEAL_ENTRY);
      if(en == DEAL_ENTRY_OUT || en == DEAL_ENTRY_OUT_BY)
         sum += HistoryDealGetDouble(dt, DEAL_PROFIT) + HistoryDealGetDouble(dt, DEAL_SWAP) + HistoryDealGetDouble(dt, DEAL_COMMISSION);
     }
   return sum;
  }

void RegisterBasketResult(const double pl, const string side)
  {
   int barSec = MathMax(1, PeriodSeconds(PERIOD_CURRENT));
   if(pl < 0.0)
     {
      g_consecLoss++;
      g_cooldownUntil = TimeCurrent() + (datetime)(InpCooldownLossBars * barSec);
      if(InpMaxConsecLosses > 0 && g_consecLoss >= InpMaxConsecLosses)
        {
         g_pauseUntil = TimeCurrent() + (datetime)(InpPauseMinAfterLoss * 60);
         LedLog(StringFormat("DISCIPLINA: %d perdas seguidas - pausa %d min", g_consecLoss, InpPauseMinAfterLoss));
         g_consecLoss = 0;
        }
     }
   else if(pl > 0.0)
     {
      g_consecLoss = 0;
      g_cooldownUntil = TimeCurrent() + (datetime)(InpCooldownBars * barSec);
     }
   LedLog(StringFormat("CESTA %s fechada: $%+.2f", side, pl));
  }

void TrackBasketLifecycle(const BasketInfo &bu, const BasketInfo &se)
  {
   datetime now = TimeCurrent();
   if(bu.count > 0 && g_prevBuyCnt == 0)  g_buyOpenTime = now;
   if(se.count > 0 && g_prevSellCnt == 0) g_sellOpenTime = now;
   if(bu.count == 0 && g_prevBuyCnt > 0)  RegisterBasketResult(ClosedPLSince(g_buyOpenTime), "BUY");
   if(se.count == 0 && g_prevSellCnt > 0) RegisterBasketResult(ClosedPLSince(g_sellOpenTime), "SELL");
   g_prevBuyCnt = bu.count;
   g_prevSellCnt = se.count;
  }

bool DisciplineOk(string &why)
  {
   datetime now = TimeCurrent();
   if(g_pauseUntil > now)
     { why = StringFormat("DISCIPLINA: pausa apos perdas (%d min)", (int)((g_pauseUntil - now) / 60) + 1); return false; }
   if(g_cooldownUntil > now)
     { why = StringFormat("DISCIPLINA: esfriando %d s", (int)(g_cooldownUntil - now)); return false; }
   if(InpMaxEntriesPerDay > 0 && g_entriesToday >= InpMaxEntriesPerDay)
     { why = StringFormat("DISCIPLINA: %d entradas no dia (limite)", g_entriesToday); return false; }
   return true;
  }

bool DayVaultTripped(const BasketInfo &bu, const BasketInfo &se, string &why)
  {
   if(!InpUseDayVault) return false;
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   if(bal <= 0.0) return false;
   double dayNet = g_dailyClosedPL + bu.floatingProfit + se.floatingProfit;
   if(dayNet > g_dayPeak) g_dayPeak = dayNet;
   if(g_dayPeak < bal * InpVaultStartPct / 100.0) return false;
   double floorV = g_dayPeak * (1.0 - InpVaultGivebackPct / 100.0);
   if(dayNet <= floorV)
     {
      why = StringFormat("COFRE DO DIA: pico $%.2f, piso $%.2f, agora $%.2f - dia travado", g_dayPeak, floorV, dayNet);
      return true;
     }
   return false;
  }

//====================================================================
// 9. PRIMITIVAS DO PAINEL, IDIOMAS (PT/EN/ES/AR), TEMAS & RELOGIOS
//====================================================================
bool IsLightTheme()
  {
   return (g_theme >= 3);
  }

string UiFont(const bool mono = false)
  {
   if(g_lang == 3) return "Tahoma";
   return (mono ? "Consolas" : "Segoe UI Semibold");
  }

string ArU(const string hexCodes)
  {
   string res = "";
   int n = StringLen(hexCodes);
   for(int i = 0; i + 3 < n; i += 4)
     {
      ushort code = 0;
      for(int k = 0; k < 4; k++)
        {
         ushort c = StringGetCharacter(hexCodes, i + k);
         ushort v = (c >= '0' && c <= '9') ? (ushort)(c - '0')
                  : (c >= 'A' && c <= 'F') ? (ushort)(c - 'A' + 10)
                  : (ushort)(c - 'a' + 10);
         code = (ushort)((code << 4) | v);
        }
      res += ShortToString(code);
     }
   return res;
  }

string Tr(const int id)
  {
   switch(id)
     {
      case 0: return (g_lang==1 ? "FLIGHT" : (g_lang==2 ? "VUELO" : (g_lang==3 ? ArU("0637064A063106270646") : "VOO")));
      case 1: return (g_lang==1 ? "ENGINES" : (g_lang==2 ? "MOTORES" : (g_lang==3 ? ArU("0645062D063106430627062A") : "MOTORES")));
      case 2: return (g_lang==1 ? "BASKET" : (g_lang==2 ? "CESTA" : (g_lang==3 ? ArU("06270644063306440629") : "CESTA")));
      case 3: return (g_lang==1 ? "CONTROLS" : (g_lang==2 ? "CONTROLES" : (g_lang==3 ? ArU("062A062D06430645") : "CONTROLES")));
      case 4: return (g_lang==1 ? "FLIGHT" : (g_lang==2 ? "VUELO" : (g_lang==3 ? ArU("06340631064A0637") : "FITA VOO")));
      case 5: return (g_lang==1 ? "4-ENGINE DECISION" : (g_lang==2 ? "DECISION 4 MOTORES" : (g_lang==3 ? ArU("06420631062706310020066400200645062D063106430627062A") : "DECISAO DOS 4 MOTORES")));
      case 6: return (g_lang==1 ? "4-LAYER SCOREBOARD" : (g_lang==2 ? "MARCADOR 4 CAPAS" : (g_lang==3 ? ArU("06440648062D06290020066400200637062806420627062A") : "PLACAR DAS 4 CAMADAS")));
      case 7: return (g_lang==1 ? "LED TELEMETRY LOG" : (g_lang==2 ? "MONITOR LED VUELO" : (g_lang==3 ? ArU("0633062C06440020062706440637064A063106270646") : "MONITOR LED TELEMETRIA")));
      case 8: return (g_lang==1 ? "1.EMA 5/12" : (g_lang==2 ? "1.EMA 5/12" : (g_lang==3 ? ArU("0031002E0045004D0041") : "1.EMA 5/12")));
      case 9: return (g_lang==1 ? "2.ATR ARROWS" : (g_lang==2 ? "2.FLECHAS ATR" : (g_lang==3 ? ArU("0032002E004100540052") : "2.SETAS ATR")));
      case 10: return (g_lang==1 ? "3.ADAPT.S/R" : (g_lang==2 ? "3.ADAPT.S/R" : (g_lang==3 ? ArU("0033002E0053002F0052") : "3.ADAPT.S/R")));
      case 11: return (g_lang==1 ? "4.WICK+VOL" : (g_lang==2 ? "4.MECHA+VOL" : (g_lang==3 ? ArU("0034002E062D062C0645") : "4.PAVIO+VOL")));
      case 12: return (g_lang==1 ? "1 ENGINE" : (g_lang==2 ? "1 MOTOR" : (g_lang==3 ? ArU("066100200645062D06310643") : "1 MOTOR")));
      case 13: return (g_lang==1 ? "2 ENGINES" : (g_lang==2 ? "2 MOTORES" : (g_lang==3 ? ArU("066200200645062D06310643") : "2 MOTORES")));
      case 14: return (g_lang==1 ? "3 ENGINES" : (g_lang==2 ? "3 MOTORES" : (g_lang==3 ? ArU("066300200645062D06310643") : "3 MOTORES")));
      case 15: return (g_lang==1 ? "4 ENGINES" : (g_lang==2 ? "4 MOTORES" : (g_lang==3 ? ArU("066400200645062D06310643") : "4 MOTORES")));
      case 16: return (g_lang==1 ? "BUY BASKET" : (g_lang==2 ? "CESTA COMPRA" : (g_lang==3 ? ArU("0633064406290020062706440634063106270621") : "CESTA COMPRA")));
      case 17: return (g_lang==1 ? "SELL BASKET" : (g_lang==2 ? "CESTA VENTA" : (g_lang==3 ? ArU("0633064406290020062706440628064A0639") : "CESTA VENDA")));
      case 18: return (g_lang==1 ? "GRID & PROTECTION PARAMS" : (g_lang==2 ? "PARAMETROS REJILLA Y PROT." : (g_lang==3 ? ArU("06250639062F0627062F0627062A00200627064406340628064306290020064806270644062D06450627064A0629") : "PARAMETROS GRADE & PROTECAO")));
      case 19: return (g_lang==1 ? "TEST BUY" : (g_lang==2 ? "COMPRAR TEST" : (g_lang==3 ? ArU("06340631062706210020062A062C0631064A0628064A") : "COMPRAR TESTE")));
      case 20: return (g_lang==1 ? "TEST SELL" : (g_lang==2 ? "VENDER TEST" : (g_lang==3 ? ArU("0628064A06390020062A062C0631064A0628064A") : "VENDER TESTE")));
      case 21: return (g_lang==1 ? "CLOSE BUYS" : (g_lang==2 ? "CERRAR COMPRAS" : (g_lang==3 ? ArU("0625063A0644062706420020062706440634063106270621") : "FECHAR COMPRAS")));
      case 22: return (g_lang==1 ? "CLOSE SELLS" : (g_lang==2 ? "CERRAR VENTAS" : (g_lang==3 ? ArU("0625063A0644062706420020062706440628064A0639") : "FECHAR VENDAS")));
      case 23: return (g_lang==1 ? "PAUSE EA" : (g_lang==2 ? "PAUSAR EA" : (g_lang==3 ? ArU("0625064A0642062706410020062706440631064806280648062A") : "PAUSAR ROBO")));
      case 24: return (g_lang==1 ? "RESUME EA" : (g_lang==2 ? "REANUDAR EA" : (g_lang==3 ? ArU("062A0634063A064A06440020062706440631064806280648062A") : "RETOMAR ROBO")));
      case 25: return (g_lang==1 ? "CLOSE ALL (PANIC)" : (g_lang==2 ? "CERRAR TODO (PANICO)" : (g_lang==3 ? ArU("0625063A06440627064200200627064406430644") : "FECHAR TUDO (PANICO)")));
      case 26: return (g_lang==1 ? "SWITCHES, COLORS & TPL" : (g_lang==2 ? "LLAVES, COLORES & TPL" : (g_lang==3 ? ArU("064506410627062A064A062D0020064806230644064806270646002006480642062706440628") : "CHAVES, CORES & TEMPLATE")));
      case 27: return (g_lang==1 ? "AUTO ENGINE" : (g_lang==2 ? "MOTOR AUTOMATICO" : (g_lang==3 ? ArU("06270644062A0634063A064A0644002006270644062A0644064206270626064A") : "MOTOR AUTOMATICO")));
      case 28: return (g_lang==1 ? "EXECUTION STATE" : (g_lang==2 ? "ESTADO EJECUCION" : (g_lang==3 ? ArU("062D062706440629002006270644062A06460641064A0630") : "ESTADO EXECUCAO")));
      case 29: return (g_lang==1 ? "ATR INERTIA FILTER" : (g_lang==2 ? "FILTRO INERCIA ATR" : (g_lang==3 ? ArU("06410644062A06310020062E0645064806440020004100540052") : "FILTRO INERCIA ATR (SETAS)")));
      case 30: return (g_lang==1 ? "ADAPTIVE S/R FILTER" : (g_lang==2 ? "FILTRO ADAPTIVE S/R" : (g_lang==3 ? ArU("06410644062A0631002006270644062F06390645002F06270644064506420627064806450629") : "FILTRO ADAPTIVE S/R")));
      case 31: return (g_lang==1 ? "WICK + VOLUME FILTER" : (g_lang==2 ? "FILTRO MECHA + VOLUMEN" : (g_lang==3 ? ArU("06410644062A06310020062706440641062A064A06440020064806270644062D062C0645") : "FILTRO PAVIO + VOLUME")));
      case 32: return (g_lang==1 ? "CLIMAX GRID GUARD" : (g_lang==2 ? "FRENO REJILLA CLIMAX" : (g_lang==3 ? ArU("062D06450627064A06290020062706440634062806430629") : "TRAVA GRADE EM CLIMAX")));
      case 33: return (g_lang==1 ? "BREAKEVEN LOCK (60%)" : (g_lang==2 ? "BREAKEVEN LOCK (60%)" : (g_lang==3 ? ArU("064206410644002006270644062A06390627062F06440020003600300025") : "BREAKEVEN LOCK (60% ALVO)")));
      case 34: return (g_lang==1 ? "LOT MODE" : (g_lang==2 ? "MODO LOTE" : (g_lang==3 ? ArU("064606380627064500200627064406440648062A") : "MODO LOTE")));
      case 35: return (g_lang==1 ? "CHART LAYER - EMA 5/12" : (g_lang==2 ? "CAPA GRAFICO - EMA 5/12" : (g_lang==3 ? ArU("063706280642062900200045004D004100200035002F00310032") : "VISUAL GRAFICO - EMA 5/12")));
      case 36: return (g_lang==1 ? "CHART LAYER - ATR ARROWS" : (g_lang==2 ? "CAPA GRAFICO - FLECHAS ATR" : (g_lang==3 ? ArU("0637062806420629002006230633064706450020004100540052") : "VISUAL GRAFICO - SETAS ATR")));
      case 37: return (g_lang==1 ? "CHART LAYER - S/R ZONES" : (g_lang==2 ? "CAPA GRAFICO - ZONAS S/R" : (g_lang==3 ? ArU("063706280642062900200645064606270637064200200053002F0052") : "VISUAL GRAFICO - ZONAS S/R")));
      case 38: return (g_lang==1 ? "CHART LAYER - VOL TAGS" : (g_lang==2 ? "CAPA GRAFICO - TAGS VOL" : (g_lang==3 ? ArU("0637062806420629002006270644062D062C0645") : "VISUAL GRAFICO - TAGS VOL")));
      case 39: return (g_lang==1 ? "APPLY THEME TO CHART" : (g_lang==2 ? "APLICAR TEMA AL GRAFICO" : (g_lang==3 ? ArU("062A06370628064A064200200627064406230644064806270646") : "APLICAR TEMA NO GRAFICO")));
      case 40: return (g_lang==1 ? "SAVE MT5 TEMPLATE (.TPL)" : (g_lang==2 ? "GUARDAR PLANTILLA (.TPL)" : (g_lang==3 ? ArU("062D06410638002006270644064206270644062800200028002E00540050004C0029") : "SALVAR TEMPLATE MT5 (.TPL)")));
      case 41: return (g_lang==1 ? "FORCE" : (g_lang==2 ? "FUERZA" : (g_lang==3 ? ArU("06270644064206480629") : "FORCA")));
      case 42: return (g_lang==1 ? "VOL %" : (g_lang==2 ? "VOL %" : (g_lang==3 ? ArU("06270644062D062C06450025") : "VOL %")));
      case 43: return (g_lang==1 ? "WICK" : (g_lang==2 ? "MECHA" : (g_lang==3 ? ArU("062706440641062A064A0644") : "PAVIO")));
      case 44: return (g_lang==1 ? "S/R DIST" : (g_lang==2 ? "DIST S/R" : (g_lang==3 ? ArU("06450633062706410629") : "DIST S/R")));
      case 45: return (g_lang==1 ? "TARGET %" : (g_lang==2 ? "META %" : (g_lang==3 ? ArU("062706440647062F06410025") : "ALVO %")));
      case 46: return (g_lang==1 ? "BAR" : (g_lang==2 ? "VELA" : (g_lang==3 ? ArU("062706440634064506390629") : "CANDLE")));
      case 47: return (g_lang==1 ? "ON" : (g_lang==2 ? "ON" : (g_lang==3 ? ArU("064606340637") : "LIGADO")));
      case 48: return (g_lang==1 ? "OFF" : (g_lang==2 ? "OFF" : (g_lang==3 ? ArU("0645062A064806420641") : "DESLIGADO")));
      case 49: return (g_lang==1 ? "RUNNING" : (g_lang==2 ? "OPERANDO" : (g_lang==3 ? ArU("064A063906450644") : "OPERANDO")));
      case 50: return (g_lang==1 ? "PAUSED" : (g_lang==2 ? "PAUSADO" : (g_lang==3 ? ArU("06450648064206480641") : "PAUSADO")));
      case 51: return (g_lang==1 ? "COLORS" : (g_lang==2 ? "COLORES" : (g_lang==3 ? ArU("0627064406230644064806270646") : "CORES")));
      case 52: return (g_lang==1 ? "LANG" : (g_lang==2 ? "IDIOMA" : (g_lang==3 ? ArU("062706440644063A0629") : "IDIOMA")));
     }
   return "";
  }

void ApplyThemePreset(const int thm)
  {
   g_theme = (int)ClampVal((double)thm, 0.0, 4.0);
   if(g_theme == 0) // Escuro 1: Cockpit Abismo
     {
      g_cBg=C'12,16,22'; g_cHdr=C'26,34,46'; g_cCard=C'20,26,36'; g_cBrd=C'48,60,76';
      g_cTit=C'160,176,192'; g_cTxt=C'232,238,244'; g_cBuy=C'0,200,130'; g_cSell=C'226,70,82';
      g_cNeu=C'104,116,128'; g_cWarn=C'224,180,70'; g_cAcc=C'0,200,180';
      g_cBtn=C'36,46,60'; g_cOnb=C'0,115,195'; g_cBtns=C'158,48,56'; g_cBtnTxt=clrWhite;
      g_cChartBg=C'9,14,26'; g_cChartFg=C'148,163,184'; g_cGrid=C'22,32,50';
      g_cBidLine=C'245,158,11'; g_cAskLine=C'56,189,248';
      g_cGaugeBg=C'8,12,18'; g_cLedBg=C'5,8,12'; g_cLedHdr=C'12,20,28';
      g_cSupZone=C'14,62,46'; g_cResZone=C'74,22,30';
     }
   else if(g_theme == 1) // Escuro 2: Radar Carbono
     {
      g_cBg=C'6,14,11'; g_cHdr=C'14,32,25'; g_cCard=C'11,22,18'; g_cBrd=C'30,68,52';
      g_cTit=C'134,239,172'; g_cTxt=C'236,253,245'; g_cBuy=C'34,197,94'; g_cSell=C'244,63,94';
      g_cNeu=C'100,116,139'; g_cWarn=C'250,204,21'; g_cAcc=C'16,185,129';
      g_cBtn=C'20,44,35'; g_cOnb=C'5,150,105'; g_cBtns=C'190,18,60'; g_cBtnTxt=clrWhite;
      g_cChartBg=C'6,11,9'; g_cChartFg=C'167,243,208'; g_cGrid=C'18,38,30';
      g_cBidLine=C'250,204,21'; g_cAskLine=C'52,211,153';
      g_cGaugeBg=C'5,10,8'; g_cLedBg=C'4,9,7'; g_cLedHdr=C'10,24,18';
      g_cSupZone=C'16,66,44'; g_cResZone=C'82,20,34';
     }
   else if(g_theme == 2) // Escuro 3: Cabine Ambar
     {
      g_cBg=C'17,14,10'; g_cHdr=C'36,28,18'; g_cCard=C'26,21,16'; g_cBrd=C'78,60,36';
      g_cTit=C'214,211,209'; g_cTxt=C'254,243,199'; g_cBuy=C'16,185,129'; g_cSell=C'239,68,68';
      g_cNeu=C'120,113,108'; g_cWarn=C'245,158,11'; g_cAcc=C'245,158,11';
      g_cBtn=C'46,36,24'; g_cOnb=C'180,83,9'; g_cBtns=C'185,28,28'; g_cBtnTxt=clrWhite;
      g_cChartBg=C'17,14,10'; g_cChartFg=C'214,211,209'; g_cGrid=C'42,34,24';
      g_cBidLine=C'251,191,36'; g_cAskLine=C'56,189,248';
      g_cGaugeBg=C'13,10,7'; g_cLedBg=C'10,8,5'; g_cLedHdr=C'28,22,14';
      g_cSupZone=C'18,60,42'; g_cResZone=C'80,24,24';
     }
   else if(g_theme == 3) // Claro 1: Dia Institucional
     {
      g_cBg=C'248,250,252'; g_cHdr=C'226,232,240'; g_cCard=C'255,255,255'; g_cBrd=C'148,163,184';
      g_cTit=C'71,85,105'; g_cTxt=C'15,23,42'; g_cBuy=C'5,150,105'; g_cSell=C'220,38,38';
      g_cNeu=C'100,116,139'; g_cWarn=C'180,83,9'; g_cAcc=C'2,132,199';
      g_cBtn=C'226,232,240'; g_cOnb=C'2,132,199'; g_cBtns=C'220,38,38'; g_cBtnTxt=C'15,23,42';
      g_cChartBg=C'244,247,250'; g_cChartFg=C'30,41,59'; g_cGrid=C'218,226,236';
      g_cBidLine=C'217,119,6'; g_cAskLine=C'2,132,199';
      g_cGaugeBg=C'226,232,240'; g_cLedBg=C'15,23,42'; g_cLedHdr=C'30,41,59';
      g_cSupZone=C'187,247,208'; g_cResZone=C'254,205,211';
     }
   else // Claro 2: Papel Tecnico
     {
      g_cBg=C'250,247,240'; g_cHdr=C'235,230,218'; g_cCard=C'253,252,248'; g_cBrd=C'168,162,158';
      g_cTit=C'87,83,78'; g_cTxt=C'28,25,23'; g_cBuy=C'22,163,74'; g_cSell=C'220,38,38';
      g_cNeu=C'120,113,108'; g_cWarn=C'180,83,9'; g_cAcc=C'13,148,136';
      g_cBtn=C'231,226,216'; g_cOnb=C'13,148,136'; g_cBtns=C'220,38,38'; g_cBtnTxt=C'28,25,23';
      g_cChartBg=C'250,247,240'; g_cChartFg=C'41,37,36'; g_cGrid=C'226,220,208';
      g_cBidLine=C'194,65,12'; g_cAskLine=C'13,148,136';
      g_cGaugeBg=C'235,230,218'; g_cLedBg=C'28,25,23'; g_cLedHdr=C'41,37,36';
      g_cSupZone=C'187,247,208'; g_cResZone=C'254,202,202';
     }
  }

void Rect(const string n, const int x, const int y, const int w, const int h, const color bg, const color br)
  {
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, MathMax(1, w)); ObjectSetInteger(0, n, OBJPROP_YSIZE, MathMax(1, h));
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg); ObjectSetInteger(0, n, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, n, OBJPROP_COLOR, br); ObjectSetInteger(0, n, OBJPROP_BACK, false);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false); ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
  }

void Lbl(const string n, const int x, const int y, const string txt, const color c, const int fs, const string font = "Segoe UI")
  {
   string fnt = (g_lang == 3 ? "Tahoma" : font);
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, n, OBJPROP_TEXT, (txt == "" ? " " : txt));
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, fs); ObjectSetString(0, n, OBJPROP_FONT, fnt);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false); ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
  }

void Btn(const string n, const int x, const int y, const int w, const int h, const string txt, const color bg, const color fg, const int sz = 8)
  {
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w); ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetString(0, n, OBJPROP_TEXT, txt); ObjectSetString(0, n, OBJPROP_FONT, UiFont(false));
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg); ObjectSetInteger(0, n, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, n, OBJPROP_BORDER_COLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, sz);
   ObjectSetInteger(0, n, OBJPROP_STATE, false); ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
  }

color DimCol(const color c, const double f)
  {
   int r = (int)((c & 0xFF) * f), g = (int)(((c >> 8) & 0xFF) * f), b = (int)(((c >> 16) & 0xFF) * f);
   return (color)((b << 16) | (g << 8) | r);
  }

color BlendCol(const color a, const color b, const double t)
  {
   int r1 = (int)(a & 0xFF), g1 = (int)((a >> 8) & 0xFF), b1 = (int)((a >> 16) & 0xFF);
   int r2 = (int)(b & 0xFF), g2 = (int)((b >> 8) & 0xFF), b2 = (int)((b >> 16) & 0xFF);
   int r = (int)(r1 + (r2 - r1) * t);
   int g = (int)(g1 + (g2 - g1) * t);
   int bl= (int)(b1 + (b2 - b1) * t);
   return (color)((bl << 16) | (g << 8) | r);
  }

color GateColor(const int st)
  {
   if(st == 1)  return C_BUY;
   if(st == -1) return C_SELL;
   if(st == 2)  return C_NEU;
   return C_WARN;
  }

void Lamp(const string n, const int x, const int y, const int w, const int h, const string txt, const color c)
  {
   color bg = IsLightTheme() ? BlendCol(clrWhite, c, 0.22) : DimCol(c, 0.28);
   color fg = IsLightTheme() ? C_TXT : clrWhite;
   Rect(n + "_B", x, y, w, h, bg, c);
   Lbl(n + "_T", x + 5, y + 4, txt, fg, 7, UiFont(false));
  }

uint ARGBc(const color c, const uchar a)
  {
   return ((uint)a << 24) | ((uint)(c & 0xFF) << 16) | ((uint)((c >> 8) & 0xFF) << 8) | (uint)((c >> 16) & 0xFF);
  }

void PrecomputeGaugeBase(const int gi, const double z1, const double z2, const color c0, const color c1, const color c2)
  {
   const int S = GS;
   double cx = (S - 1) / 2.0, cy = (S - 1) / 2.0, R = S / 2.0 - 1.0;
   color tickC = IsLightTheme() ? C'71,85,105' : C'190,200,210';
   for(int py = 0; py < S; py++)
      for(int px = 0; px < S; px++)
        {
         double dx = px - cx, dy = cy - py, r = MathSqrt(dx * dx + dy * dy);
         uint o = 0;
         if(r <= R)
           {
            o = ARGBc(g_cGaugeBg, 255);
            if(r > R - 1.6) o = ARGBc(C_ACC, 255);
            else
              {
               double a = MathArctan2(dy, dx) * 180.0 / M_PI;
               if(a < 0) a += 360.0;
               double t = 210.0 - a;
               if(t < 0) t += 360.0;
               if(t <= 240.0)
                 {
                  double vv = t / 240.0;
                  if(r >= R * 0.70 && r <= R * 0.90)
                    {
                     color zc = (vv < z1 ? c0 : (vv < z2 ? c1 : c2));
                     o = ARGBc(zc, 75);
                    }
                  else if(r >= R * 0.60 && r < R * 0.70)
                    {
                     double tk = MathMod(t, 24.0);
                     if(tk < 2.5 || tk > 21.5) o = ARGBc(tickC, 255);
                    }
                 }
              }
           }
         g_gaugeBase[gi * S * S + py * S + px] = o;
        }
  }

void RenderGauge(const int gi, const double v01, const double z1, const double z2, const color c0, const color c1, const color c2)
  {
   if(g_gaugeLastTheme != g_theme)
     {
      for(int k = 0; k < 6; k++) g_gaugeLastVal[k] = -1;
     }

   const int S = GS;
   double v = ClampVal(v01, 0.0, 1.0);
   int qVal = (int)MathRound(v * 200.0);
   string obj = PG + "IMG" + IntegerToString(gi);
   if(g_gaugeLastTheme == g_theme && g_gaugeLastVal[gi] == qVal && ObjectFind(0, obj) >= 0)
      return;

   // V4.12: precomputa base se tema mudou OU se este gauge nunca foi inicializado
   if(g_gaugeLastTheme != g_theme || g_gaugeLastVal[gi] < 0)
     {
      PrecomputeGaugeBase(gi, z1, z2, c0, c1, c2);
     }
   g_gaugeLastVal[gi] = qVal;

   uint buf[];
   ArrayResize(buf, S * S);
   ArrayCopy(buf, g_gaugeBase, 0, gi * S * S, S * S);

   double cx = (S - 1) / 2.0, cy = (S - 1) / 2.0, R = S / 2.0 - 1.0;
   color ndlC = IsLightTheme() ? C'15,23,42' : clrWhite;

   // Ilumina apenas o arco ativo ate o valor v (sem trigonometria pesada no resto)
   int yMin = (int)MathMax(0.0, cy - R * 0.92), yMax = (int)MathMin((double)(S - 1), cy + R * 0.92);
   int xMin = (int)MathMax(0.0, cx - R * 0.92), xMax = (int)MathMin((double)(S - 1), cx + R * 0.92);
   for(int py = yMin; py <= yMax; py++)
      for(int px = xMin; px <= xMax; px++)
        {
         double dx = px - cx, dy = cy - py, rr = dx * dx + dy * dy;
         if(rr >= (R * 0.70) * (R * 0.70) && rr <= (R * 0.90) * (R * 0.90))
           {
            double a = MathArctan2(dy, dx) * 180.0 / M_PI;
            if(a < 0) a += 360.0;
            double t = 210.0 - a;
            if(t < 0) t += 360.0;
            if(t <= 240.0)
              {
               double vv = t / 240.0;
               if(vv <= v)
                 {
                  color zc = (vv < z1 ? c0 : (vv < z2 ? c1 : c2));
                  buf[py * S + px] = ARGBc(zc, 255);
                 }
              }
           }
        }

   double ang = (210.0 - 240.0 * v) * M_PI / 180.0;
   int L = (int)(R * 0.80);
   for(int s = 0; s <= L; s++)
     {
      int nx = (int)MathRound(cx + MathCos(ang) * s), ny = (int)MathRound(cy - MathSin(ang) * s);
      for(int ox = 0; ox < 2; ox++)
         for(int oy = 0; oy < 2; oy++)
           {
            int xx = nx + ox, yy = ny + oy;
            if(xx >= 0 && yy >= 0 && xx < S && yy < S) buf[yy * S + xx] = ARGBc(ndlC, 255);
           }
     }
   int ic = (int)MathRound(cx), jc = (int)MathRound(cy);
   for(int yy = jc - 4; yy <= jc + 4; yy++)
      for(int xx = ic - 4; xx <= ic + 4; xx++)
         if(xx >= 0 && yy >= 0 && xx < S && yy < S && (xx - ic)*(xx - ic) + (yy - jc)*(yy - jc) <= 16)
            buf[yy * S + xx] = ARGBc(C'120,130,145', 255);

   string res = "ttxf_g" + IntegerToString(gi);
   ResourceCreate(res, buf, S, S, 0, 0, S, COLOR_FORMAT_ARGB_NORMALIZE);
   if(ObjectFind(0, obj) < 0)
     {
      ObjectCreate(0, obj, OBJ_BITMAP_LABEL, 0, 0, 0);
      ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, obj, OBJPROP_XSIZE, S);
      ObjectSetInteger(0, obj, OBJPROP_YSIZE, S);
      ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
     }
   ObjectSetString(0, obj, OBJPROP_BMPFILE, "::" + res);
  }

//====================================================================
// 10. DESENHO DO PAINEL MULTIPAGINAS CLICAVEL + RODAPE DE AVIAO
//====================================================================
void DrawCockpitPanel(const BasketInfo &bu, const BasketInfo &se)
  {
   if(!InpShowPanel) return;
   const int X = InpPanelX, Y = InpPanelY, W = 388;
   const int PH = g_collapsed ? 30 : 586;

   Rect(PF + "BG", X, Y, W, PH, C_BG, C_BRD);
   Rect(PF + "HDR", X, Y, W, 30, C_HDR, C_BRD);
   Rect(PF + "TOPLINE", X, Y, W, 3, C_ACC, C_ACC);
   Lbl(PF + "TITLE", X + 10, Y + 8, "TINGA FUSION COCKPIT - " + _Symbol, C_ACC, 9, UiFont(false));
   Btn(PF + "B_COLL", X + W - 28, Y + 5, 22, 20, g_collapsed ? "+" : "-", C_BTN, g_cBtnTxt, 9);

   if(g_collapsed) return;

   // Barra de 4 abas clicaveis (paginas)
   string tabNames[4];
   tabNames[0] = Tr(0); tabNames[1] = Tr(1); tabNames[2] = Tr(2); tabNames[3] = Tr(3);
   int tw = (W - 22) / 4;
   for(int t = 0; t < 4; t++)
     {
      bool active = (g_page == t);
      Btn(PF + "TAB_" + IntegerToString(t), X + 8 + t * (tw + 2), Y + 35, tw, 22,
          tabNames[t], active ? C_ONB : C_BTN, active ? clrWhite : C_TIT, 8);
     }

   // MINI-DASHBOARD: 4 Idiomas (PT/EN/ES/AR) + 5 Temas (E1/E2/E3 Escuros + C1/C2 Claros)
   Rect(PF + "MINI_BG", X + 8, Y + 60, W - 16, 24, C_CARD, C_BRD);
   string lngLabels[4] = {"PT", "EN", "ES", "AR"};
   for(int l = 0; l < 4; l++)
     {
      bool lOn = (g_lang == l);
      Btn(PF + "LNG_" + IntegerToString(l), X + 11 + l * 34, Y + 62, 32, 20,
          lngLabels[l], lOn ? C_ONB : C_BTN, lOn ? clrWhite : g_cBtnTxt, 7);
     }

   string thmLabels[5] = {"E1", "E2", "E3", "C1", "C2"};
   color thmSw[5]  = {C'12,18,30', C'8,32,22', C'44,32,16', C'235,242,250', C'248,242,228'};
   color thmFg[5]  = {C'0,200,180', C'34,197,94', C'245,158,11', C'2,132,199', C'13,148,136'};
   for(int th = 0; th < 5; th++)
     {
      bool tOn = (g_theme == th);
      Btn(PF + "THM_" + IntegerToString(th), X + 158 + th * 44, Y + 62, 42, 20,
          (tOn ? "*" : "") + thmLabels[th], tOn ? C_ACC : thmSw[th], tOn ? clrWhite : thmFg[th], 7);
     }

   int cy = Y + 88;

   // -------------------- PAGINA 0: VOO (PRINCIPAL + LED) --------------------
   if(g_page == 0)
     {
      color vcol = (StringFind(g_tel.lastGateStatus, "COMPRA") >= 0 ? C_BUY :
                   (StringFind(g_tel.lastGateStatus, "VENDA") >= 0 ? C_SELL :
                   (StringFind(g_tel.lastGateStatus, "BLOQUEADO") >= 0 || StringFind(g_tel.lastGateStatus, "PROTECAO") >= 0 ? C_SELL : C_WARN)));
      Rect(PF + "P0_VB", X + 8, cy, W - 16, 52, C_CARD, C_BRD);
      Lbl(PF + "P0_VT", X + 16, cy + 5, Tr(5), C_TIT, 7);
      Lbl(PF + "P0_VV", X + 16, cy + 19, g_tel.lastGateStatus, vcol, 11, UiFont(false));
      Lbl(PF + "P0_VR", X + 16, cy + 36, StringSubstr(g_tel.lastDecisionReason, 0, 48), C_TXT, 7, "Consolas");

      Lbl(PF + "P0_LH", X + 10, cy + 60, Tr(6), C_ACC, 8, UiFont(false));
      string gNam[4];
      gNam[0] = Tr(8); gNam[1] = Tr(9); gNam[2] = Tr(10); gNam[3] = Tr(11);
      int gSt[4];
      gSt[0] = g_tel.gateEma;
      gSt[1] = g_tel.gateSetas;
      gSt[2] = g_tel.gateSR;
      gSt[3] = g_tel.gatePavio;
      string gTx[4];
      gTx[0] = StringFormat("%+.1fp", g_tel.emaSpreadPips);
      gTx[1] = g_tel.isInertia ? "INERCIA" : StringFormat("%.0f%% C", g_tel.buyerForce);
      gTx[2] = StringFormat("R%.0f S%.0f", MathMin(99.0, g_tel.resDistPips), MathMin(99.0, g_tel.supDistPips));
      gTx[3] = StringFormat("%.0f%% Vol", g_tel.volIntensity);

      int cw = (W - 28) / 4;
      for(int i = 0; i < 4; i++)
        {
         int bx = X + 8 + i * (cw + 4);
         color gc = GateColor(gSt[i]);
         Rect(PF + "P0_GB" + IntegerToString(i), bx, cy + 78, cw, 44, C_CARD, gc);
         Lbl(PF + "P0_GN" + IntegerToString(i), bx + 5, cy + 82, gNam[i], C_TIT, 7);
         Lbl(PF + "P0_GV" + IntegerToString(i), bx + 5, cy + 98, gTx[i], gc, 8, "Consolas");
        }

      double bal = AccountInfoDouble(ACCOUNT_BALANCE);
      double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
      double flt = bu.floatingProfit + se.floatingProfit;
      double wr  = (g_closedCnt > 0 ? 100.0 * g_winsCnt / g_closedCnt : 0.0);
      double ddPct = (bal > 0.0 ? MathMax(0.0, 100.0 * (bal - eq) / bal) : 0.0);
      int spNow = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
      Rect(PF + "P0_SB", X + 8, cy + 130, W - 16, 108, C_CARD, C_BRD);
      Lbl(PF + "P0_S0", X + 16, cy + 136, StringFormat("Conta: $%.2f | Eq: $%.2f | DD: %.1f%%", bal, eq, ddPct), C_TXT, 8, "Consolas");
      Lbl(PF + "P0_S1", X + 16, cy + 154, StringFormat("Dia: $%+.2f | Spread: %d/%dp | %s", g_dailyClosedPL, spNow, InpMaxSpreadPoints, g_paused ? "PAUSA" : "ATIVO"), (g_spreadBlocked || g_dailyLimitHit) ? C_SELL : (g_paused ? C_WARN : C_BUY), 8, "Consolas");
      Lbl(PF + "P0_S2", X + 16, cy + 172, StringFormat("Cestas: BUY %dx ($%+.2f) | SELL %dx ($%+.2f)", bu.count, bu.floatingProfit, se.count, se.floatingProfit), flt >= 0 ? C_BUY : C_SELL, 8, "Consolas");
      Lbl(PF + "P0_S3", X + 16, cy + 190, StringFormat("Aprovados: %d | Vetados: %d | Acerto: %.0f%%", g_approvedCnt, g_blockedCnt, wr), C_ACC, 8, "Consolas");
      Lbl(PF + "P0_S4", X + 16, cy + 208, StringFormat("Regime: %s | %.1f t/s", g_tel.regimeLabel, g_tel.velocityTps), C_WARN, 8, "Consolas");

      // Monitor LED de Telemetria
      int ly = cy + 246;
      Rect(PF + "LED_BG", X + 8, ly, W - 16, 174, g_cLedBg, C_ACC);
      Rect(PF + "LED_TP", X + 8, ly, W - 16, 20, g_cLedHdr, g_cLedHdr);
      Lbl(PF + "LED_TT", X + 14, ly + 4, Tr(7), C_ACC, 8, UiFont(true));
      color lc[5] = {clrLime, clrAqua, clrGold, clrSilver, clrDarkGray};
      for(int i = 0; i < 5; i++)
        {
         string tx = (g_ledLog[i] != "" ? g_ledLog[i] : "> ...");
         Lbl(PF + "LED_L" + IntegerToString(i), X + 14, ly + 28 + i * 26, StringSubstr(tx, 0, 52), lc[i], 8, "Consolas");
        }
     }

   // -------------------- PAGINA 1: MOTORES (ESCOLHA 1..4 + RAIO-X) --------------------
   else if(g_page == 1)
     {
      int actM = 1 + (g_useSetas ? 1 : 0) + (g_useSR ? 1 : 0) + (g_usePavio ? 1 : 0);
      int mw = (W - 28) / 4;
      string mLbl[4];
      mLbl[0] = Tr(12); mLbl[1] = Tr(13); mLbl[2] = Tr(14); mLbl[3] = Tr(15);
      for(int m = 0; m < 4; m++)
        {
         bool sel = (actM == (m + 1));
         Btn(PF + "ENG_" + IntegerToString(m + 1), X + 8 + m * (mw + 4), cy, mw, 24,
             mLbl[m], sel ? C_BUY : C_BTN, sel ? clrWhite : g_cBtnTxt, 7);
        }

      string blocks[4] = {
         "1. TINGA EMA 5/12 & ATR",
         "2. GRAFICO SETAS PRO V3",
         "3. ADAPTIVE S/R ZONES",
         "4. PAVIO & VOLUME INTENSIDADE"
      };
      string l1[4], l2[4];
      l1[0] = StringFormat("EMA%d: %s | EMA%d: %s", InpEmaFast, DoubleToString(g_tel.emaFastVal, m_digits), InpEmaSlow, DoubleToString(g_tel.emaSlowVal, m_digits));
      l2[0] = StringFormat("Spread EMA: %+.1f pips | ATR14: %.1f pips", g_tel.emaSpreadPips, g_tel.atrVal / m_pip);

      l1[1] = StringFormat("Regime: %s | Desloc: %+.2f ATR", g_tel.regimeLabel, g_tel.atrDisp);
      l2[1] = StringFormat("Forca Compra: %.0f%% | Forca Venda: %.0f%%", g_tel.buyerForce, g_tel.sellerForce);

      l1[2] = StringFormat("Resist: %s (Score %.0f%% | Dist %.0fp)", g_tel.nearestRes > 0 ? DoubleToString(g_tel.nearestRes, m_digits) : "--", g_tel.resScore, g_tel.resDistPips);
      l2[2] = StringFormat("Suporte: %s (Score %.0f%% | Dist %.0fp)", g_tel.nearestSup > 0 ? DoubleToString(g_tel.nearestSup, m_digits) : "--", g_tel.supScore, g_tel.supDistPips);

      l1[3] = StringFormat("Volume: %.0f%% da media | Veloc: %.1f t/s", g_tel.volIntensity, g_tel.velocityTps);
      l2[3] = StringFormat("Pavio Dom: %+.0f | Pressao T/F: %+.0f", g_tel.dominantWick, g_tel.pressureTopBot);

      int sts[4];
      sts[0] = g_tel.gateEma;
      sts[1] = g_tel.gateSetas;
      sts[2] = g_tel.gateSR;
      sts[3] = g_tel.gatePavio;
      for(int i = 0; i < 4; i++)
        {
         int by = cy + 32 + i * 98;
         color gc = GateColor(sts[i]);
         Rect(PF + "P1_B" + IntegerToString(i), X + 8, by, W - 16, 90, C_CARD, gc);
         Lbl(PF + "P1_H" + IntegerToString(i), X + 16, by + 6, blocks[i], C_ACC, 8, UiFont(false));
         Lbl(PF + "P1_L1_" + IntegerToString(i), X + 16, by + 28, l1[i], C_TXT, 8, "Consolas");
         Lbl(PF + "P1_L2_" + IntegerToString(i), X + 16, by + 52, l2[i], gc, 8, "Consolas");
        }
     }

   // -------------------- PAGINA 2: CESTA & RISCO --------------------
   else if(g_page == 2)
     {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double bPips = (bu.count > 0 ? (bid - bu.avgPrice) / m_pip : 0.0);
      double sPips = (se.count > 0 ? (se.avgPrice - ask) / m_pip : 0.0);

      Rect(PF + "P2_BU", X + 8, cy, W - 16, 98, C_CARD, bu.count > 0 ? C_BUY : C_BRD);
      Lbl(PF + "P2_BUH", X + 16, cy + 8, StringFormat("%s (%d/%d)", Tr(16), bu.count, InpMaxOrders), C_BUY, 9, UiFont(false));
      Lbl(PF + "P2_BU1", X + 16, cy + 32, StringFormat("Lote Total: %.2f | Preco Medio: %s", bu.volume, bu.count > 0 ? DoubleToString(bu.avgPrice, m_digits) : "--"), C_TXT, 8, "Consolas");
      Lbl(PF + "P2_BU2", X + 16, cy + 52, StringFormat("Flutuante: %+.1f / %d pips ($%+.2f)", bPips, InpClosePips, bu.floatingProfit), bPips >= 0 ? C_BUY : C_SELL, 8, "Consolas");
      Lbl(PF + "P2_BU3", X + 16, cy + 72, StringFormat("BE Lock 60%%: %s | Climax Guard: %s", g_beBuyLocked ? "ARMADO" : "AGUARDANDO", g_climaxHit ? "ATIVO" : "LIVRE"), C_WARN, 8, "Consolas");

      Rect(PF + "P2_SE", X + 8, cy + 108, W - 16, 98, C_CARD, se.count > 0 ? C_SELL : C_BRD);
      Lbl(PF + "P2_SEH", X + 16, cy + 116, StringFormat("%s (%d/%d)", Tr(17), se.count, InpMaxOrders), C_SELL, 9, UiFont(false));
      Lbl(PF + "P2_SE1", X + 16, cy + 140, StringFormat("Lote Total: %.2f | Preco Medio: %s", se.volume, se.count > 0 ? DoubleToString(se.avgPrice, m_digits) : "--"), C_TXT, 8, "Consolas");
      Lbl(PF + "P2_SE2", X + 16, cy + 160, StringFormat("Flutuante: %+.1f / %d pips ($%+.2f)", sPips, InpClosePips, se.floatingProfit), sPips >= 0 ? C_BUY : C_SELL, 8, "Consolas");
      Lbl(PF + "P2_SE3", X + 16, cy + 180, StringFormat("BE Lock 60%%: %s | Stop Cesta: %.1f%%", g_beSellLocked ? "ARMADO" : "AGUARDANDO", InpBasketStopPct), C_WARN, 8, "Consolas");

      Rect(PF + "P2_RS", X + 8, cy + 214, W - 16, 78, C_CARD, C_BRD);
      Lbl(PF + "P2_RSH", X + 16, cy + 220, Tr(18), C_ACC, 8, UiFont(false));
      Lbl(PF + "P2_RS1", X + 16, cy + 238, StringFormat("Grade: %dp | Alvo: %dp", InpDistancePips, InpClosePips), C_TXT, 8, "Consolas");
      Lbl(PF + "P2_RS2", X + 16, cy + 254, StringFormat("Dia: $%+.2f | Sessao: $%+.2f (%d)", g_dailyClosedPL, g_closedPL, g_closedCnt), (g_dailyClosedPL + g_closedPL) >= 0 ? C_BUY : C_SELL, 8, "Consolas");

      // V4.11: botoes de Trailing Stop + Step (runtime)
      Btn(PF + "SW_TRAIL", X + 8,   cy + 276, 120, 26, g_trailOn ? "TRAIL ON" : "TRAIL OFF", g_trailOn ? C_ONB : C_BTN, clrWhite, 7);
      Btn(PF + "TR_ST_M",  X + 132, cy + 276, 40, 26, "S-", C_BTN, g_cBtnTxt, 8);
      Lbl(PF + "TR_ST_V",  X + 174, cy + 280, StringFormat("%dp", g_trailStart), C_TXT, 8, "Consolas");
      Btn(PF + "TR_ST_P",  X + 210, cy + 276, 40, 26, "S+", C_BTN, g_cBtnTxt, 8);
      Btn(PF + "TR_SP_M",  X + 254, cy + 276, 40, 26, "T-", C_BTN, g_cBtnTxt, 8);
      Lbl(PF + "TR_SP_V",  X + 296, cy + 280, StringFormat("%dp", g_trailStep), C_TXT, 8, "Consolas");
      Btn(PF + "TR_SP_P",  X + 332, cy + 276, 40, 26, "T+", C_BTN, g_cBtnTxt, 8);

      // V4.14: Trava financeira em dolares - degrau e respiro visiveis no painel
      Btn(PF + "SW_MLOCK", X + 8, cy + 308, 120, 26, g_moneyLockOn ? "LOCK $ ON" : "LOCK $ OFF", g_moneyLockOn ? C_ONB : C_BTN, clrWhite, 7);
      Btn(PF + "ML_ST_M", X + 132, cy + 308, 32, 26, "$-", C_BTN, g_cBtnTxt, 7);
      Lbl(PF + "ML_ST_V", X + 166, cy + 312, StringFormat("$%.0f", g_moneyLockStep), C_TXT, 8, "Consolas");
      Btn(PF + "ML_ST_P", X + 208, cy + 308, 32, 26, "$+", C_BTN, g_cBtnTxt, 7);
      Btn(PF + "ML_BR_M", X + 244, cy + 308, 32, 26, "R-", C_BTN, g_cBtnTxt, 7);
      Lbl(PF + "ML_BR_V", X + 278, cy + 312, StringFormat("$%.0f", g_moneyLockBreath), C_TXT, 8, "Consolas");
      Btn(PF + "ML_BR_P", X + 320, cy + 308, 32, 26, "R+", C_BTN, g_cBtnTxt, 7);
      Lbl(PF + "ML_STAT", X + 16, cy + 338, StringFormat("Pico BUY $%.2f piso $%.2f | Pico SELL $%.2f piso $%.2f", g_buyMoneyPeak, g_buyMoneyFloor, g_sellMoneyPeak, g_sellMoneyFloor), C_ACC, 7, "Consolas");

      // Botoes clicaveis de acao e teste instantaneo na cesta
      Btn(PF + "ACT_BUY_TEST",  X + 8,   cy + 360, 182, 32, Tr(19), C_BUY, clrWhite, 8);
      Btn(PF + "ACT_SELL_TEST", X + 198, cy + 360, 182, 32, Tr(20), C_SELL, clrWhite, 8);
      Btn(PF + "ACT_CBUY",      X + 8,   cy + 396, 182, 30, Tr(21), C_BTN, g_cBtnTxt, 8);
      Btn(PF + "ACT_CSELL",     X + 198, cy + 396, 182, 30, Tr(22), C_BTN, g_cBtnTxt, 8);
      Btn(PF + "ACT_PAUSE",     X + 8,   cy + 430, 182, 32, g_paused ? Tr(24) : Tr(23), g_paused ? C_WARN : C_ONB, clrWhite, 8);
      Btn(PF + "ACT_CALL",      X + 198, cy + 430, 182, 32, Tr(25), C_BTNS, clrWhite, 8);
     }

   // -------------------- PAGINA 3: CONTROLES (CHAVES & INDICADORES) --------------------
   else if(g_page == 3)
     {
      Lbl(PF + "P3_H", X + 10, cy + 2, Tr(26), C_ACC, 8, UiFont(false));
      string bIds[14];
      bIds[0]="SW_AUTO"; bIds[1]="SW_PAUSE"; bIds[2]="SW_SETAS"; bIds[3]="SW_SR";
      bIds[4]="SW_PAVIO"; bIds[5]="SW_CLIMAX"; bIds[6]="SW_BE"; bIds[7]="SW_LOT";
      bIds[8]="VIS_EMA"; bIds[9]="VIS_SETAS"; bIds[10]="VIS_SR"; bIds[11]="VIS_PAVIO";
      bIds[12]="VIS_THEME"; bIds[13]="ACT_SAVE_TPL";

      string bTxt[14]; color bCol[14]; color bFg[14];
      bTxt[0] = Tr(27) + ": " + (g_autoOn ? Tr(47) : Tr(48)); bCol[0] = g_autoOn ? C_BUY : C_BTNS; bFg[0] = clrWhite;
      bTxt[1] = Tr(28) + ": " + (g_paused ? Tr(50) : Tr(49)); bCol[1] = g_paused ? C_WARN : C_ONB; bFg[1] = clrWhite;
      bTxt[2] = Tr(29) + ": " + (g_useSetas ? "ON" : "OFF");  bCol[2] = g_useSetas ? C_ONB : C_BTN; bFg[2] = g_useSetas ? clrWhite : g_cBtnTxt;
      bTxt[3] = Tr(30) + ": " + (g_useSR ? "ON" : "OFF");     bCol[3] = g_useSR ? C_ONB : C_BTN;    bFg[3] = g_useSR ? clrWhite : g_cBtnTxt;
      bTxt[4] = Tr(31) + ": " + (g_usePavio ? "ON" : "OFF");  bCol[4] = g_usePavio ? C_ONB : C_BTN; bFg[4] = g_usePavio ? clrWhite : g_cBtnTxt;
      bTxt[5] = Tr(32) + ": " + (g_useSmartGrd ? "ON" : "OFF"); bCol[5] = g_useSmartGrd ? C_ONB : C_BTN; bFg[5] = g_useSmartGrd ? clrWhite : g_cBtnTxt;
      bTxt[6] = Tr(33) + ": " + (g_useBELock ? "ON" : "OFF"); bCol[6] = g_useBELock ? C_ONB : C_BTN; bFg[6] = g_useBELock ? clrWhite : g_cBtnTxt;
      bTxt[7] = Tr(34) + ": " + (g_useFixedLot ? "FIXO" : "DIVIDIDO"); bCol[7] = g_useFixedLot ? C_ONB : C_WARN; bFg[7] = clrWhite;
      bTxt[8] = Tr(35) + ": " + (g_visEMA ? "ON" : "OFF");    bCol[8] = g_visEMA ? C_ONB : C_BTN;   bFg[8] = g_visEMA ? clrWhite : g_cBtnTxt;
      bTxt[9] = Tr(36) + ": " + (g_visSetas ? "ON" : "OFF");  bCol[9] = g_visSetas ? C_ONB : C_BTN; bFg[9] = g_visSetas ? clrWhite : g_cBtnTxt;
      bTxt[10] = Tr(37) + ": " + (g_visSR ? "ON" : "OFF");    bCol[10] = g_visSR ? C_ONB : C_BTN;   bFg[10] = g_visSR ? clrWhite : g_cBtnTxt;
      bTxt[11] = Tr(38) + ": " + (g_visPavio ? "ON" : "OFF"); bCol[11] = g_visPavio ? C_ONB : C_BTN; bFg[11] = g_visPavio ? clrWhite : g_cBtnTxt;
      bTxt[12] = Tr(39);                                      bCol[12] = C_HDR;                    bFg[12] = g_cBtnTxt;
      bTxt[13] = Tr(40);                                      bCol[13] = C_ACC;                    bFg[13] = clrWhite;

      for(int i = 0; i < 14; i++)
         Btn(PF + bIds[i], X + 8, cy + 20 + i * 33, W - 16, 29, bTxt[i], bCol[i], bFg[i], 7);
     }
  }

void ApplyCockpitChartTheme()
  {
   ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
   ChartSetInteger(0, CHART_SHOW_GRID, true);
   ChartSetInteger(0, CHART_SHIFT, true);
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, g_cChartBg);
   ChartSetInteger(0, CHART_COLOR_FOREGROUND, g_cChartFg);
   ChartSetInteger(0, CHART_COLOR_GRID, g_cGrid);
   ChartSetInteger(0, CHART_COLOR_CANDLE_BULL, C_BUY);
   ChartSetInteger(0, CHART_COLOR_CHART_UP, C_BUY);
   ChartSetInteger(0, CHART_COLOR_CANDLE_BEAR, C_SELL);
   ChartSetInteger(0, CHART_COLOR_CHART_DOWN, C_SELL);
   ChartSetInteger(0, CHART_COLOR_BID, g_cBidLine);
   ChartSetInteger(0, CHART_COLOR_ASK, g_cAskLine);
   ChartSetInteger(0, CHART_COLOR_CHART_LINE, g_cAskLine);
  }

void DrawChartOverlays(const BasketInfo &bu, const BasketInfo &se)
  {
   datetime tLeft = iTime(_Symbol, PERIOD_CURRENT, 42);
   datetime tRight = iTime(_Symbol, PERIOD_CURRENT, 0) + PeriodSeconds(PERIOD_CURRENT) * 14;
   if(tLeft == 0) return;

   ObjectsDeleteAll(0, "TTXF_ZR_");
   ObjectsDeleteAll(0, "TTXF_ZL_");
   ObjectDelete(0, "TTXF_Z_SUP");
   ObjectDelete(0, "TTXF_Z_RES");

   // Multiplas zonas Adaptive S/R (ate 4 suportes + 4 resistencias com score e toques)
   if(g_visSR)
     {
      double curPx = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      int supIdx[4]; double supDist[4];
      int resIdx[4]; double resDist[4];
      for(int k = 0; k < 4; k++) { supIdx[k] = -1; supDist[k] = DBL_MAX; resIdx[k] = -1; resDist[k] = DBL_MAX; }

      for(int i = 0; i < ArraySize(g_zones); i++)
        {
         if(g_zones[i].touches < 2 || g_zones[i].score < 35.0) continue;
         double d = MathAbs(curPx - g_zones[i].center);
         if(g_zones[i].center <= curPx)
           {
            for(int k = 0; k < 4; k++)
              {
               if(d < supDist[k])
                 {
                  for(int s = 3; s > k; s--) { supDist[s] = supDist[s-1]; supIdx[s] = supIdx[s-1]; }
                  supDist[k] = d; supIdx[k] = i; break;
                 }
              }
           }
         else
           {
            for(int k = 0; k < 4; k++)
              {
               if(d < resDist[k])
                 {
                  for(int s = 3; s > k; s--) { resDist[s] = resDist[s-1]; resIdx[s] = resIdx[s-1]; }
                  resDist[k] = d; resIdx[k] = i; break;
                 }
              }
           }
        }

      for(int k = 0; k < 4; k++)
        {
         if(supIdx[k] >= 0)
           {
            int zi = supIdx[k];
            double hw = MathMax(m_pip * 3.0, g_zones[zi].half_width);
            string zn = "TTXF_ZR_S" + IntegerToString(k);
            ObjectCreate(0, zn, OBJ_RECTANGLE, 0, tLeft, g_zones[zi].center + hw, tRight, g_zones[zi].center - hw);
            ObjectSetInteger(0, zn, OBJPROP_COLOR, g_cSupZone);
            ObjectSetInteger(0, zn, OBJPROP_FILL, true);
            ObjectSetInteger(0, zn, OBJPROP_BACK, true);
            ObjectSetInteger(0, zn, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, zn, OBJPROP_HIDDEN, true);

            string ln = "TTXF_ZL_S" + IntegerToString(k);
            ObjectCreate(0, ln, OBJ_TEXT, 0, tRight - PeriodSeconds(PERIOD_CURRENT) * 2, g_zones[zi].center);
            ObjectSetString(0, ln, OBJPROP_TEXT, StringFormat("SUP %.0f%% | %dt", g_zones[zi].score, g_zones[zi].touches));
            ObjectSetInteger(0, ln, OBJPROP_COLOR, C_BUY);
            ObjectSetInteger(0, ln, OBJPROP_FONTSIZE, 7);
            ObjectSetString(0, ln, OBJPROP_FONT, "Consolas");
            ObjectSetInteger(0, ln, OBJPROP_ANCHOR, ANCHOR_RIGHT);
            ObjectSetInteger(0, ln, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, ln, OBJPROP_HIDDEN, true);
           }
         if(resIdx[k] >= 0)
           {
            int zi = resIdx[k];
            double hw = MathMax(m_pip * 3.0, g_zones[zi].half_width);
            string zn = "TTXF_ZR_R" + IntegerToString(k);
            ObjectCreate(0, zn, OBJ_RECTANGLE, 0, tLeft, g_zones[zi].center + hw, tRight, g_zones[zi].center - hw);
            ObjectSetInteger(0, zn, OBJPROP_COLOR, g_cResZone);
            ObjectSetInteger(0, zn, OBJPROP_FILL, true);
            ObjectSetInteger(0, zn, OBJPROP_BACK, true);
            ObjectSetInteger(0, zn, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, zn, OBJPROP_HIDDEN, true);

            string ln = "TTXF_ZL_R" + IntegerToString(k);
            ObjectCreate(0, ln, OBJ_TEXT, 0, tRight - PeriodSeconds(PERIOD_CURRENT) * 2, g_zones[zi].center);
            ObjectSetString(0, ln, OBJPROP_TEXT, StringFormat("RES %.0f%% | %dt", g_zones[zi].score, g_zones[zi].touches));
            ObjectSetInteger(0, ln, OBJPROP_COLOR, C_SELL);
            ObjectSetInteger(0, ln, OBJPROP_FONTSIZE, 7);
            ObjectSetString(0, ln, OBJPROP_FONT, "Consolas");
            ObjectSetInteger(0, ln, OBJPROP_ANCHOR, ANCHOR_RIGHT);
            ObjectSetInteger(0, ln, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, ln, OBJPROP_HIDDEN, true);
           }
        }
     }

   // Linhas de preco medio & alvo da cesta ativa
   if(g_visBasket && bu.count > 0)
     {
      if(ObjectFind(0, "TTXF_Z_AVG_B") < 0) ObjectCreate(0, "TTXF_Z_AVG_B", OBJ_HLINE, 0, 0, bu.avgPrice);
      ObjectSetDouble(0, "TTXF_Z_AVG_B", OBJPROP_PRICE, bu.avgPrice);
      ObjectSetInteger(0, "TTXF_Z_AVG_B", OBJPROP_COLOR, C_ACC);
      ObjectSetInteger(0, "TTXF_Z_AVG_B", OBJPROP_STYLE, STYLE_DASH);

      double tpB = bu.avgPrice + InpClosePips * m_pip;
      if(ObjectFind(0, "TTXF_Z_TP_B") < 0) ObjectCreate(0, "TTXF_Z_TP_B", OBJ_HLINE, 0, 0, tpB);
      ObjectSetDouble(0, "TTXF_Z_TP_B", OBJPROP_PRICE, tpB);
      ObjectSetInteger(0, "TTXF_Z_TP_B", OBJPROP_COLOR, C_BUY);
      ObjectSetInteger(0, "TTXF_Z_TP_B", OBJPROP_STYLE, STYLE_DOT);
     }
   else { ObjectDelete(0, "TTXF_Z_AVG_B"); ObjectDelete(0, "TTXF_Z_TP_B"); }

   if(g_visBasket && se.count > 0)
     {
      if(ObjectFind(0, "TTXF_Z_AVG_S") < 0) ObjectCreate(0, "TTXF_Z_AVG_S", OBJ_HLINE, 0, 0, se.avgPrice);
      ObjectSetDouble(0, "TTXF_Z_AVG_S", OBJPROP_PRICE, se.avgPrice);
      ObjectSetInteger(0, "TTXF_Z_AVG_S", OBJPROP_COLOR, C_ACC);
      ObjectSetInteger(0, "TTXF_Z_AVG_S", OBJPROP_STYLE, STYLE_DASH);

      double tpS = se.avgPrice - InpClosePips * m_pip;
      if(ObjectFind(0, "TTXF_Z_TP_S") < 0) ObjectCreate(0, "TTXF_Z_TP_S", OBJ_HLINE, 0, 0, tpS);
      ObjectSetDouble(0, "TTXF_Z_TP_S", OBJPROP_PRICE, tpS);
      ObjectSetInteger(0, "TTXF_Z_TP_S", OBJPROP_COLOR, C_SELL);
      ObjectSetInteger(0, "TTXF_Z_TP_S", OBJPROP_STYLE, STYLE_DOT);
     }
   else { ObjectDelete(0, "TTXF_Z_AVG_S"); ObjectDelete(0, "TTXF_Z_TP_S"); }
  }

void DrawVisualSetasAndEMA()
  {
   if(!g_visEMA && !g_visSetas && !g_visPavio && !g_visSR)
     {
      ObjectsDeleteAll(0, "TTXF_V_");
      return;
     }

   datetime curBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   bool needHistRebuild = (g_visForceRedraw || curBarTime != g_lastVisBarTime);
   if(needHistRebuild)
     {
      ObjectsDeleteAll(0, "TTXF_V_");
      g_lastVisBarTime = curBarTime;
      g_visForceRedraw = false;
     }
   else
     {
      // Em cada tick, atualiza apenas objetos da vela [0] sem destruir o historico!
      ObjectDelete(0, "TTXF_V_E5_0");
      ObjectDelete(0, "TTXF_V_E12_0");
      ObjectDelete(0, "TTXF_V_IN_0");
      ObjectDelete(0, "TTXF_V_AR_0");
      ObjectDelete(0, "TTXF_V_VT_0");
      ObjectDelete(0, "TTXF_V_DM_0");
     }

   const int visBars = 42;
   int limMax = needHistRebuild ? visBars : 1;
   int volNeed = (needHistRebuild ? visBars : 2) + InpVolNormPeriod + 2;
   MqlRates r[];
   double f[], s[], a[];
   ArraySetAsSeries(r, true); ArraySetAsSeries(f, true); ArraySetAsSeries(s, true); ArraySetAsSeries(a, true);

   int cr = CopyRates(_Symbol, PERIOD_CURRENT, 0, volNeed, r);
   int cf = CopyBuffer(m_hFast, 0, 0, limMax + 2, f);
   int cs = CopyBuffer(m_hSlow, 0, 0, limMax + 2, s);
   int ca = CopyBuffer(m_hATR,  0, 0, limMax + 2, a);
   int lim = MathMin(limMax, MathMin(cr - 3, MathMin(cf - 2, MathMin(cs - 2, ca - 2))));
   if(lim < 1) return;

   int psec = MathMax(60, PeriodSeconds(PERIOD_CURRENT));

   for(int i = 0; i < lim; i++)
     {
      if(g_visEMA)
        {
         string e5 = "TTXF_V_E5_" + IntegerToString(i);
         ObjectCreate(0, e5, OBJ_TREND, 0, r[i+1].time, f[i+1], r[i].time, f[i]);
         ObjectSetInteger(0, e5, OBJPROP_COLOR, C'56,189,248');
         ObjectSetInteger(0, e5, OBJPROP_WIDTH, 2);
         ObjectSetInteger(0, e5, OBJPROP_RAY_RIGHT, false);
         ObjectSetInteger(0, e5, OBJPROP_BACK, false);
         ObjectSetInteger(0, e5, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, e5, OBJPROP_HIDDEN, true);

         string e12 = "TTXF_V_E12_" + IntegerToString(i);
         ObjectCreate(0, e12, OBJ_TREND, 0, r[i+1].time, s[i+1], r[i].time, s[i]);
         ObjectSetInteger(0, e12, OBJPROP_COLOR, C'245,158,11');
         ObjectSetInteger(0, e12, OBJPROP_WIDTH, 2);
         ObjectSetInteger(0, e12, OBJPROP_RAY_RIGHT, false);
         ObjectSetInteger(0, e12, OBJPROP_BACK, false);
         ObjectSetInteger(0, e12, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, e12, OBJPROP_HIDDEN, true);
        }

      double atrV = MathMax(m_point * 10.0, a[i]);
      double rng  = MathMax(m_point, r[i].high - r[i].low);
      double body = r[i].close - r[i].open;
      double clv  = ((r[i].close - r[i].low) - (r[i].high - r[i].close)) / rng;
      double disp = (r[i].close - r[i+1].close) / atrV;
      bool isIner = (i == 0) ? g_tel.isInertia : (rng <= InpInerciaATR * atrV || MathAbs(body) / rng < 0.12);

      if(g_visSetas)
        {
         if(isIner)
           {
            string bx = "TTXF_V_IN_" + IntegerToString(i);
            double padY = MathMax(m_point * 3.0, atrV * 0.08);
            ObjectCreate(0, bx, OBJ_RECTANGLE, 0, r[i].time, r[i].high + padY, r[i].time + psec / 2, r[i].low - padY);
            ObjectSetInteger(0, bx, OBJPROP_COLOR, C'234,179,8');
            ObjectSetInteger(0, bx, OBJPROP_WIDTH, 2);
            ObjectSetInteger(0, bx, OBJPROP_FILL, false);
            ObjectSetInteger(0, bx, OBJPROP_BACK, false);
            ObjectSetInteger(0, bx, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, bx, OBJPROP_HIDDEN, true);
           }
         else
           {
            int arrowCode = 232;
            color arrowCol = C_BUY;
            double arrowPx = r[i].high + atrV * 0.18;
            int anch = ANCHOR_BOTTOM;
            bool isUp = true;

            if(disp >= InpDeslocamentoATR || (body > 0 && clv > 0.20))
              { arrowCode = 233; arrowCol = C_BUY; arrowPx = r[i].high + atrV * 0.14; anch = ANCHOR_BOTTOM; isUp = true; }
            else if(disp <= -InpDeslocamentoATR || (body < 0 && clv < -0.20))
              { arrowCode = 234; arrowCol = C_SELL; arrowPx = r[i].low - atrV * 0.14; anch = ANCHOR_TOP; isUp = false; }
            else if(body >= 0)
              { arrowCode = 232; arrowCol = C_BUY; arrowPx = r[i].high + atrV * 0.12; anch = ANCHOR_BOTTOM; isUp = true; }
            else
              { arrowCode = 231; arrowCol = C_SELL; arrowPx = r[i].low - atrV * 0.12; anch = ANCHOR_TOP; isUp = false; }

            // forca estimada desta barra (mesmo criterio do cockpit)
            double propCorpo = body / rng;
            double forceBar = 50.0 + (propCorpo * 30.0) + (clv * 20.0);
            if(forceBar < 5.0) forceBar = 5.0;
            if(forceBar > 95.0) forceBar = 95.0;
            double showForce = isUp ? forceBar : (100.0 - forceBar);

            // cor do gominho pela intensidade da forca
            color gemCol = C_NEU;
            if(showForce >= 75.0) gemCol = isUp ? C_BUY : C_SELL;
            else if(showForce >= 60.0) gemCol = isUp ? C'0,160,110' : C'200,70,80';
            else gemCol = C_WARN;

            string ar = "TTXF_V_AR_" + IntegerToString(i);
            ObjectCreate(0, ar, OBJ_TEXT, 0, r[i].time, arrowPx);
            ObjectSetString(0, ar, OBJPROP_TEXT, CharToString((uchar)arrowCode));
            ObjectSetString(0, ar, OBJPROP_FONT, "Wingdings");
            ObjectSetInteger(0, ar, OBJPROP_FONTSIZE, (arrowCode == 233 || arrowCode == 234) ? 11 : 9);
            ObjectSetInteger(0, ar, OBJPROP_COLOR, arrowCol);
            ObjectSetInteger(0, ar, OBJPROP_ANCHOR, anch);
            ObjectSetInteger(0, ar, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, ar, OBJPROP_HIDDEN, true);

            // V4.11: gominho (losango) + percentual de forca
            double gemPx = isUp ? (arrowPx + atrV * 0.22) : (arrowPx - atrV * 0.22);
            string gm = "TTXF_V_GM_" + IntegerToString(i);
            ObjectCreate(0, gm, OBJ_TEXT, 0, r[i].time, gemPx);
            ObjectSetString(0, gm, OBJPROP_TEXT, CharToString((uchar)117)); // losango Wingdings
            ObjectSetString(0, gm, OBJPROP_FONT, "Wingdings");
            ObjectSetInteger(0, gm, OBJPROP_FONTSIZE, 8);
            ObjectSetInteger(0, gm, OBJPROP_COLOR, gemCol);
            ObjectSetInteger(0, gm, OBJPROP_ANCHOR, isUp ? ANCHOR_BOTTOM : ANCHOR_TOP);
            ObjectSetInteger(0, gm, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, gm, OBJPROP_HIDDEN, true);

            // so mostra % nas barras fortes ou na barra atual (evita poluir)
            if(i == 0 || showForce >= 65.0)
              {
               double pctPx = isUp ? (gemPx + atrV * 0.16) : (gemPx - atrV * 0.16);
               string pc = "TTXF_V_PC_" + IntegerToString(i);
               ObjectCreate(0, pc, OBJ_TEXT, 0, r[i].time, pctPx);
               ObjectSetString(0, pc, OBJPROP_TEXT, StringFormat("%.0f", showForce));
               ObjectSetString(0, pc, OBJPROP_FONT, "Consolas");
               ObjectSetInteger(0, pc, OBJPROP_FONTSIZE, 7);
               ObjectSetInteger(0, pc, OBJPROP_COLOR, gemCol);
               ObjectSetInteger(0, pc, OBJPROP_ANCHOR, isUp ? ANCHOR_BOTTOM : ANCHOR_TOP);
               ObjectSetInteger(0, pc, OBJPROP_SELECTABLE, false);
               ObjectSetInteger(0, pc, OBJPROP_HIDDEN, true);
              }
           }
        }

      if(g_visPavio && i + InpVolNormPeriod < cr)
        {
         double sumV = 0.0;
         int cntV = 0;
         for(int k = i + 1; k <= i + InpVolNormPeriod && k < cr; k++)
           { sumV += (double)r[k].tick_volume; cntV++; }
         double avgV = (cntV > 0 ? sumV / cntV : 0.0);
         double vRatio = (i == 0) ? (g_tel.volIntensity / 100.0) : (avgV > 0.0 ? (double)r[i].tick_volume / avgV : 1.0);
         if(vRatio >= 1.25 || (i % 3 == 0 && vRatio >= 0.70))
           {
            string vt = "TTXF_V_VT_" + IntegerToString(i);
            double tagPx = (body >= 0 ? r[i].high + atrV * 0.42 : r[i].low - atrV * 0.42);
            ObjectCreate(0, vt, OBJ_TEXT, 0, r[i].time, tagPx);
            ObjectSetString(0, vt, OBJPROP_TEXT, StringFormat("%.1fx", vRatio));
            ObjectSetString(0, vt, OBJPROP_FONT, "Consolas");
            ObjectSetInteger(0, vt, OBJPROP_FONTSIZE, 7);
            ObjectSetInteger(0, vt, OBJPROP_COLOR, vRatio >= 1.7 ? C'250,204,21' : C'148,163,184');
            ObjectSetInteger(0, vt, OBJPROP_ANCHOR, (body >= 0 ? ANCHOR_BOTTOM : ANCHOR_TOP));
            ObjectSetInteger(0, vt, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, vt, OBJPROP_HIDDEN, true);
           }
        }

      // Losangos de Regiao S/R & Climax (Wingdings 117 = Losango)
      if(g_visSR)
        {
         bool dmSup = false, dmRes = false;
         for(int z = 0; z < ArraySize(g_zones); z++)
           {
            if(g_zones[z].touches < 2 || g_zones[z].score < 38.0) continue;
            double band = MathMax(m_pip * 3.0, g_zones[z].half_width * 1.4);
            if(r[i].low <= g_zones[z].center + band && r[i].high >= g_zones[z].center - band)
              {
               if(g_zones[z].is_support) dmSup = true;
               else dmRes = true;
              }
           }
         if(dmSup || dmRes)
           {
            string dm = "TTXF_V_DM_" + IntegerToString(i);
            double dpx = dmSup ? (r[i].low - atrV * 0.28) : (r[i].high + atrV * 0.28);
            ObjectCreate(0, dm, OBJ_TEXT, 0, r[i].time, dpx);
            ObjectSetString(0, dm, OBJPROP_TEXT, CharToString((uchar)117));
            ObjectSetString(0, dm, OBJPROP_FONT, "Wingdings");
            ObjectSetInteger(0, dm, OBJPROP_FONTSIZE, 9);
            ObjectSetInteger(0, dm, OBJPROP_COLOR, dmSup ? C_BUY : C_SELL);
            ObjectSetInteger(0, dm, OBJPROP_ANCHOR, dmSup ? ANCHOR_TOP : ANCHOR_BOTTOM);
            ObjectSetInteger(0, dm, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, dm, OBJPROP_HIDDEN, true);
           }
        }
     }
  }

void DrawFlightTicker(const BasketInfo &bu, const BasketInfo &se)
  {
   if(!InpShowFlightTicker) return;
   m_cw = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   if(m_cw < 420) return;

   // V4.12: fita mais a DIREITA do centro — nao tapa simbolo/EA a esquerda
   int marginL = 280;   // espaco generoso p/ simbolo + periodo + nome EA
   int marginR = 120;   // margem direita
   int w = MathMax(260, m_cw - marginL - marginR);
   // desloca 12% para a direita do centro geometrico
   int x0 = marginL + (m_cw - marginL - marginR - w) / 2;
   if(x0 < marginL) x0 = marginL;
   if(x0 + w > m_cw - marginR) x0 = MathMax(marginL, m_cw - marginR - w);

   int actM = 1 + (g_useSetas ? 1 : 0) + (g_useSR ? 1 : 0) + (g_usePavio ? 1 : 0);
   int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double ddPct = (bal > 0.0 ? MathMax(0.0, 100.0 * (bal - eq) / bal) : 0.0);

   string stream = StringFormat(
      "  FITA >> MOTORES %d/4 | SPREAD %dp (%s) | %s | FORCA %.0f/%.0f%% | VOL %.0f%% | DIA $%+.2f | DD %.1f%% | TRAIL %s | B:%d S:%d | %s   *   ",
      actM, spread, (g_spreadBlocked ? "ALTO!" : "OK"),
      g_tel.regimeLabel, g_tel.buyerForce, g_tel.sellerForce,
      g_tel.volIntensity,
      g_dailyClosedPL, ddPct, (g_trailOn ? "ON" : "OFF"),
      bu.count, se.count, g_tel.lastGateStatus
   );

   int slen = StringLen(stream);
   int maxCh = MathMax(32, (w - 88) / 7);
   if(slen > 0)
     {
      g_tickerPos = (g_tickerPos + 2) % slen;
      string doubled = stream + stream;
      string view = StringSubstr(doubled, g_tickerPos, MathMin(maxCh, slen));
      Rect(PF + "TK_BG", x0, 2, w, 18, C_CARD, C_ACC);
      Rect(PF + "TK_TG", x0, 2, 58, 18, C_HDR, C_ACC);
      Lbl(PF + "TK_NM", x0 + 4, 4, "VOO", C_ACC, 7, UiFont(false));
      Lbl(PF + "TK_TX", x0 + 62, 4, view, C_TXT, 7, "Consolas");
     }
  }

void DrawAviationStrip(const BasketInfo &bu, const BasketInfo &se)
  {
   if(!InpShowGauges) return;
   m_cw = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   m_ch = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(m_cw < 320 || m_ch < 220) return;

   int sideX = (InpShowPanel && !g_collapsed ? InpPanelX + 398 : 16);
   int x0 = (m_cw - sideX >= 560 ? sideX : 12);
   int W = MathMax(320, m_cw - x0 - 14);
   int y0 = m_ch - 156;

   // 8 Luzes de Aviso (Annunciator Lamps)
   string lt[8]; color lc[8];
   lt[0] = g_autoOn ? "AUTO ON" : "AUTO OFF";          lc[0] = g_autoOn ? C_BUY : C_NEU;
   if(g_dailyLimitHit)      { lt[1] = "LIM.DIA!"; lc[1] = C_SELL; }
   else if(g_spreadBlocked) { lt[1] = "SPREAD!";  lc[1] = C_SELL; }
   else if(g_timeBlocked)   { lt[1] = "HORARIO";  lc[1] = C_WARN; }
   else                     { lt[1] = g_paused ? Tr(50) : Tr(49); lc[1] = g_paused ? C_WARN : C_BUY; }
   lt[2] = g_tel.isInertia ? "INERCIA!" : "ATR LIVRE"; lc[2] = g_tel.isInertia ? C_WARN : C_BUY;
   lt[3] = g_tel.gateSR == -1 ? "MURO S/R" : "S/R OK"; lc[3] = g_tel.gateSR == -1 ? C_SELL : C_BUY;
   lt[4] = g_tel.volIntensity >= InpMinVolIntensity ? "VOL OK" : "VOL BAIXO"; lc[4] = g_tel.volIntensity >= InpMinVolIntensity ? C_BUY : C_WARN;
   lt[5] = g_climaxHit ? "CLIMAX!" : "FLUXO OK";       lc[5] = g_climaxHit ? C_SELL : C_BUY;
   lt[6] = (g_beBuyLocked || g_beSellLocked) ? "BE LOCK!" : (g_trailOn ? "TRAIL ON" : "TRAIL OFF"); lc[6] = (g_beBuyLocked || g_beSellLocked) ? C_ACC : (g_trailOn ? C_BUY : C_NEU);
   lt[7] = (bu.count + se.count > 0) ? StringFormat("CESTA %d", bu.count + se.count) : "SEM POS"; lc[7] = (bu.count + se.count > 0) ? C_ACC : C_NEU;

   int lw = MathMax(40, (W - 7 * 4) / 8);
   for(int i = 0; i < 8; i++)
      Lamp(PG + "LP" + IntegerToString(i), x0 + i * (lw + 4), y0, lw, 22, lt[i], lc[i]);

   // 6 Relogios Analogicos em Bitmap
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bPips = (bu.count > 0 && m_pip > 0.0 ? (bid - bu.avgPrice) / m_pip : 0.0);
   double sPips = (se.count > 0 && m_pip > 0.0 ? (se.avgPrice - ask) / m_pip : 0.0);
   // V4.12: progresso do ALVO pela cesta ativa (nao MathMax que zera no negativo)
   double activePips = 0.0;
   if(bu.count > 0 && se.count > 0) activePips = MathMax(bPips, sPips);
   else if(bu.count > 0) activePips = bPips;
   else if(se.count > 0) activePips = sPips;
   double targetPct = 0.0;
   if(InpClosePips > 0 && (bu.count + se.count > 0))
      targetPct = ClampVal(activePips / (double)InpClosePips, 0.0, 1.2); // permite >100% visual
   if(targetPct > 1.0) targetPct = 1.0;
   double minSRDist = MathMin(g_tel.supDistPips, g_tel.resDistPips);
   if(minSRDist <= 0.0) minSRDist = MathMax(g_tel.supDistPips, g_tel.resDistPips);

   int psec = MathMax(1, PeriodSeconds(PERIOD_CURRENT));
   int el = (int)(TimeCurrent() - iTime(_Symbol, PERIOD_CURRENT, 0));
   el = (int)ClampVal((double)el, 0.0, (double)psec);
   int left = psec - el;

   RenderGauge(0, g_tel.buyerForce / 100.0, 0.40, 0.60, C_SELL, C_NEU, C_BUY);
   RenderGauge(1, ClampVal(g_tel.volIntensity, 0.0, 250.0) / 250.0, 0.30, 0.70, C_NEU, C_ACC, C_WARN);
   RenderGauge(2, (g_tel.dominantWick + 100.0) / 200.0, 0.35, 0.65, C_BUY, C_NEU, C_SELL);
   RenderGauge(3, ClampVal(minSRDist, 0.0, 60.0) / 60.0, 0.25, 0.55, C_SELL, C_WARN, C_BUY);
   // V4.13: ALVO com agulha no centro = zero a zero; esquerda = cesta no prejuizo; direita = caminho do alvo
   double alvoNeedle = (bu.count + se.count > 0 && InpClosePips > 0)
                       ? ClampVal(0.5 + 0.5 * activePips / (double)InpClosePips, 0.0, 1.0) : 0.5;
   RenderGauge(4, alvoNeedle, 0.47, 0.53, C_SELL, C_NEU, C_BUY);
   RenderGauge(5, (double)el / psec, 0.75, 0.90, C_BUY, C_WARN, C_SELL);
   g_gaugeLastTheme = g_theme;

   string tt[6];
   tt[0] = Tr(41); tt[1] = Tr(42); tt[2] = Tr(43); tt[3] = Tr(44); tt[4] = Tr(45); tt[5] = Tr(46);
   string vt[6];
   vt[0] = StringFormat("%.0f/%.0f", g_tel.buyerForce, g_tel.sellerForce);
   vt[1] = StringFormat("%.0f%%", g_tel.volIntensity);
   vt[2] = StringFormat("%+.0f", g_tel.dominantWick);
   vt[3] = StringFormat("%.0fp", MathMin(999.0, minSRDist));
   vt[4] = (bu.count + se.count > 0)
            ? StringFormat("%+.0f%% %+.0fp%s", 100.0 * activePips / (double)MathMax(1, InpClosePips), activePips,
                           ((g_buyTrailLine > 0.0 || g_sellTrailLine > 0.0) ? " TRAVA" : ""))
            : "--";
   vt[5] = StringFormat("%02d:%02d", left / 60, left % 60);

   int sp = MathMax(GS + 10, W / 6), gy = y0 + 26;
   for(int i = 0; i < 6; i++)
     {
      int gx = x0 + i * sp;
      ObjectSetInteger(0, PG + "IMG" + IntegerToString(i), OBJPROP_XDISTANCE, gx);
      ObjectSetInteger(0, PG + "IMG" + IntegerToString(i), OBJPROP_YDISTANCE, gy);
      Lbl(PG + "TT" + IntegerToString(i), gx + 4, gy + GS + 3,  tt[i], C_TIT, 7, UiFont(false));
      Lbl(PG + "VT" + IntegerToString(i), gx + 4, gy + GS + 17, vt[i], C_ACC, 8, "Consolas");
     }
  }

void DrawFastCockpit()
  {
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return;
   ulong nowMs = (ulong)GetTickCount();
   if(g_lastFastDrawMs > 0 && nowMs >= g_lastFastDrawMs && nowMs - g_lastFastDrawMs < 80) return;
   g_lastFastDrawMs = nowMs;

   BasketInfo bu, se;
   GetBasket(POSITION_TYPE_BUY, bu);
   GetBasket(POSITION_TYPE_SELL, se);

   if(g_visForceRedraw || nowMs < g_lastSlowDrawMs || nowMs - g_lastSlowDrawMs >= 900)
     {
      g_lastSlowDrawMs = nowMs;
      DrawChartOverlays(bu, se);
     }
   DrawVisualSetasAndEMA();
   DrawFlightTicker(bu, se);
   DrawCockpitPanel(bu, se);
   DrawAviationStrip(bu, se);
   ChartRedraw();
  }

void DrawAllCockpit()
  {
   g_lastFastDrawMs = 0;
   g_lastSlowDrawMs = 0;
   DrawFastCockpit();
  }

//====================================================================
// 10B. TRANSMISSAO AO VIVO PARA SITE / INSTAGRAM / FACEBOOK (WebRequest)
//====================================================================
string EscapeJson(string s)
  {
   StringReplace(s, "\\", "\\\\");
   StringReplace(s, "\"", "\\\"");
   StringReplace(s, "\r", " ");
   StringReplace(s, "\n", " ");
   return s;
  }

string TfLabel(const ENUM_TIMEFRAMES tf)
  {
   string str = EnumToString(tf);
   StringReplace(str, "PERIOD_", "");
   return str;
  }

void PushLiveTelemetry(const BasketInfo &bu, const BasketInfo &se)
  {
   if(!InpLiveStreamOn || InpLiveServerURL == "" || MQLInfoInteger(MQL_TESTER)) return;
   ulong nowMs = (ulong)GetTickCount();
   if(g_pushBackoffUntil > 0 && nowMs < g_pushBackoffUntil) return;
   if(g_lastPushMs > 0 && nowMs >= g_lastPushMs && nowMs - g_lastPushMs < (ulong)MathMax(1000, InpLiveIntervalMs)) return;
   g_lastPushMs = nowMs;

   MqlRates cur[];
   ArraySetAsSeries(cur, true);
   if(CopyRates(_Symbol, PERIOD_CURRENT, 0, 1, cur) < 1) return;

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   int psec = MathMax(1, PeriodSeconds(PERIOD_CURRENT));
   int leftSec = MathMax(0, psec - (int)(TimeCurrent() - cur[0].time));
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double flt = bu.floatingProfit + se.floatingProfit;
   double buPips = (bu.count > 0 ? (bid - bu.avgPrice) / m_pip : 0.0);
   double sePips = (se.count > 0 ? (se.avgPrice - ask) / m_pip : 0.0);

   string curJson = StringFormat(
      "{\"time\":%I64d,\"open\":%.5f,\"high\":%.5f,\"low\":%.5f,\"close\":%.5f,\"tickVolume\":%I64d,"
      "\"emaFast\":%.5f,\"emaSlow\":%.5f,\"atr\":%.5f,\"buyerForce\":%.1f,\"sellerForce\":%.1f,"
      "\"volIntensity\":%.1f,\"velocityTps\":%.2f,\"dominantWick\":%.1f,\"pressureTopBot\":%.1f,"
      "\"isInertia\":%s,\"regimeLabel\":\"%s\",\"atrDisp\":%.2f}",
      (long)cur[0].time, cur[0].open, cur[0].high, cur[0].low, cur[0].close, (long)cur[0].tick_volume,
      g_tel.emaFastVal, g_tel.emaSlowVal, g_tel.atrVal, g_tel.buyerForce, g_tel.sellerForce,
      g_tel.volIntensity, g_tel.velocityTps, g_tel.dominantWick, g_tel.pressureTopBot,
      (g_tel.isInertia ? "true" : "false"), EscapeJson(g_tel.regimeLabel), g_tel.atrDisp
   );

   string histJson = "";
   if(!g_liveHistorySent)
     {
      MqlRates hr[];
      ArraySetAsSeries(hr, false);
      int hc = CopyRates(_Symbol, PERIOD_CURRENT, 1, 40, hr);
      if(hc > 0)
        {
         histJson = ",\"historyBars\":[";
         for(int i = 0; i < hc; i++)
           {
            if(i > 0) histJson += ",";
            histJson += StringFormat(
               "{\"time\":%I64d,\"open\":%.5f,\"high\":%.5f,\"low\":%.5f,\"close\":%.5f,\"tickVolume\":%I64d}",
               (long)hr[i].time, hr[i].open, hr[i].high, hr[i].low, hr[i].close, (long)hr[i].tick_volume
            );
           }
         histJson += "]";
        }
     }

   string evJson = "";
   if(g_lastEvId != "")
     {
      evJson = StringFormat(
         ",\"latestEvent\":{\"id\":\"%s\",\"time\":%I64d,\"barIndex\":0,\"category\":\"%s\","
         "\"title\":\"%s\",\"explanation\":\"%s\",\"ruleTag\":\"%s\",\"price\":%.5f}",
         EscapeJson(g_lastEvId), (long)TimeCurrent(), EscapeJson(g_lastEvCat),
         EscapeJson(g_lastEvTitle), EscapeJson(g_tel.lastDecisionReason), EscapeJson(g_lastEvTag), bid
      );
     }

   string payload = StringFormat(
      "{\"channelId\":\"%s\",\"secretKey\":\"%s\",\"symbol\":\"%s\",\"timeframe\":\"%s\","
      "\"bid\":%.5f,\"ask\":%.5f,\"spreadPoints\":%d,\"countdownSeconds\":%d,\"barDurationSec\":%d,"
      "\"balance\":%.2f,\"equity\":%.2f,\"floatingProfit\":%.2f,\"halted\":%s,"
      "\"activeSupport\":%.5f,\"supScore\":%.1f,\"supDistPips\":%.1f,\"activeResistance\":%.5f,\"resScore\":%.1f,\"resDistPips\":%.1f,"
      "\"gates\":{\"ema\":%d,\"setas\":%d,\"sr\":%d,\"pavio\":%d,\"status\":\"%s\",\"reason\":\"%s\"},"
      "\"buyBasket\":{\"count\":%d,\"volume\":%.2f,\"avgPrice\":%.5f,\"floatingProfit\":%.2f,\"profitPips\":%.1f},"
      "\"sellBasket\":{\"count\":%d,\"volume\":%.2f,\"avgPrice\":%.5f,\"floatingProfit\":%.2f,\"profitPips\":%.1f},"
      "\"stats\":{\"approvedSignals\":%d,\"blockedSignals\":%d,\"closed\":%d,\"wins\":%d,\"profit\":%.2f},"
      "\"currentBar\":%s%s%s}",
      EscapeJson(InpLiveChannelId), EscapeJson(InpLiveSecretKey), EscapeJson(_Symbol), EscapeJson(TfLabel(PERIOD_CURRENT)),
      bid, ask, spread, leftSec, psec, bal, eq, flt, (g_paused ? "true" : "false"),
      g_tel.nearestSup, g_tel.supScore, g_tel.supDistPips, g_tel.nearestRes, g_tel.resScore, g_tel.resDistPips,
      g_tel.gateEma, g_tel.gateSetas, g_tel.gateSR, g_tel.gatePavio,
      EscapeJson(g_tel.lastGateStatus), EscapeJson(g_tel.lastDecisionReason),
      bu.count, bu.volume, bu.avgPrice, bu.floatingProfit, buPips,
      se.count, se.volume, se.avgPrice, se.floatingProfit, sePips,
      g_approvedCnt, g_blockedCnt, g_closedCnt, g_winsCnt, g_closedPL,
      curJson, histJson, evJson
   );

   char data[];
   int len = StringToCharArray(payload, data, 0, WHOLE_ARRAY, CP_UTF8);
   if(len > 0) ArrayResize(data, len - 1);
   char result[];
   string resHeaders = "";
   ResetLastError();
   int code = WebRequest("POST", InpLiveServerURL, "Content-Type: application/json\r\n", 500, data, result, resHeaders);
   if(code != 200 && code != 201) g_pushBackoffUntil = (ulong)GetTickCount() + 8000;   // V4.13: falhou -> nao tenta de novo por 8 s
   if(code == 200 || code == 201)
     {
      if(!g_liveHistorySent) LedLog("LIVE: Conectado ao Link Web (OK)");
      g_liveHistorySent = true;
      g_webReqWarned = false;
     }
   else if(!g_webReqWarned)
     {
      g_webReqWarned = true;
      if(MQLInfoInteger(MQL_TESTER))
         LedLog("AVISO: WebRequest desativado no Testador do MT5 (use conta Live/Demo)");
      else if(GetLastError() == 4014)
         LedLog("ERRO 4014: Libere a URL nas Opcoes -> Expert Advisors do MT5!");
      else
         LedLog(StringFormat("LIVE HTTP %d (err %d) - verifique URL", code, GetLastError()));
     }
  }

//====================================================================
// 11. CICLO PRINCIPAL: OnInit / OnDeinit / OnTimer / OnTick / OnChartEvent
//====================================================================
int OnInit()
  {
   m_point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(m_point <= 0.0) m_point = _Point;
   m_digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   int pipPts = (InpPipPoints > 0) ? InpPipPoints : ((m_digits == 3 || m_digits == 5) ? 10 : 1);
   m_pip = m_point * pipPts;
   m_hFast = iMA(_Symbol, PERIOD_CURRENT, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
   m_hSlow = iMA(_Symbol, PERIOD_CURRENT, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);
   m_hATR  = iATR(_Symbol, PERIOD_CURRENT, InpATRPeriod);
   if(m_hFast == INVALID_HANDLE || m_hSlow == INVALID_HANDLE || m_hATR == INVALID_HANDLE) return INIT_FAILED;

   g_lang        = (int)InpLanguage;
   g_theme       = (int)InpThemePreset;
   ApplyThemePreset(g_theme);

   g_autoOn      = InpAutoTradeOnInit;
   g_useSetas    = InpUseSetasFilter;
   g_useSR       = InpUseAdaptiveSR;
   g_usePavio    = InpUsePavioFilter;
   g_useSmartGrd = InpSmartGridClimax;
   g_useBELock   = InpUseBasketLock;
   g_useFixedLot = InpUseFixedLotOnly;
   g_trailOn     = InpUseBasketTrailing;
   g_moneyLockOn = InpUseMoneyLock;
   g_moneyLockStep = InpMoneyLockStep;
   g_moneyLockBreath = InpMoneyLockBreath;
   g_trailStart  = InpTrailStartPips;
   g_trailStep   = InpTrailStepPips;
   g_visTheme    = InpApplyCockpitTheme;
   g_visEMA      = InpShowEMAOnChart;
   g_visSetas    = InpShowSetasOnChart;
   g_visSR       = InpShowZonesOnChart;
   g_visPavio    = InpShowPavioOnChart;
   g_visBasket   = InpShowBasketLines;
   if(g_visTheme && (!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE)))
      ApplyCockpitChartTheme();

   for(int i = 0; i < 5; i++) g_ledLog[i] = "";
   g_tel.lastGateStatus = "AGUARDANDO";
   g_tel.lastDecisionReason = "Monitorando EMA 5/12 + 3 indicadores";
   LedLog("Cockpit Tinga Fusion V3.1 iniciado");

   string envWarn = "";
   if(!TradeEnvAllowed(envWarn))
     {
      g_tel.lastGateStatus = "ALGO OFF!";
      g_tel.lastDecisionReason = envWarn;
      LedLog("AVISO: " + envWarn);
      Print("[TINGA_FUSION] AVISO: ", envWarn);
     }

   g_gaugeLastTheme = -1;
   g_visForceRedraw = true;
   g_lastVisBarTime = 0;
   g_tickPrevBid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   g_tickMomentum = 0.0;

   UpdateAdaptiveSR();
   UpdateCandleAndFlowTelemetry();
   DrawAllCockpit();
   EventSetMillisecondTimer(MathMax(150, InpTimerMs));
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(m_hFast != INVALID_HANDLE) IndicatorRelease(m_hFast);
   if(m_hSlow != INVALID_HANDLE) IndicatorRelease(m_hSlow);
   if(m_hATR  != INVALID_HANDLE) IndicatorRelease(m_hATR);
   for(int i = 0; i < 6; i++) ResourceFree("::ttxf_g" + IntegerToString(i));
   ObjectsDeleteAll(0, "TTXF_");
   ChartRedraw();
  }

void OnTimer()
  {
   g_tickMomentum *= 0.85;
   g_dailyClosedPL = GetDailyClosedProfit();
   UpdateAdaptiveSR();
   UpdateCandleAndFlowTelemetry();
   BasketInfo bu, se;
   GetBasket(POSITION_TYPE_BUY, bu);
   GetBasket(POSITION_TYPE_SELL, se);
   string tmpWhy = "";
   ProtectionEnvOk(bu, se, tmpWhy);
   DrawFastCockpit();
   PushLiveTelemetry(bu, se);
  }

void OnTick()
  {
   double liveBid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(g_tickPrevBid > 0.0 && liveBid > 0.0 && liveBid != g_tickPrevBid)
     {
      double tickDelta = (liveBid > g_tickPrevBid ? 1.0 : -1.0) * MathMin(6.0, MathAbs(liveBid - g_tickPrevBid) / MathMax(m_point, m_pip));
      g_tickMomentum = ClampVal(g_tickMomentum * 0.72 + tickDelta * 3.5, -18.0, 18.0);
     }
   if(liveBid > 0.0) g_tickPrevBid = liveBid;

   NewDayCheck();
   UpdateAdaptiveSR();
   UpdateCandleAndFlowTelemetry();

   BasketInfo bu, se;
   GetBasket(POSITION_TYPE_BUY, bu);
   GetBasket(POSITION_TYPE_SELL, se);

   // V4.13: o "pip" em ATR (antes UpdateDynamicPip nunca era chamada) so recalibra com a cesta zerada,
   // assim alvo, grade e trailing ficam na mesma escala durante a vida da cesta
   if(InpAutoPipATR && bu.count + se.count == 0) UpdateDynamicPip();
   // mudou a quantidade de posicoes -> relê o historico (cofre e perda diaria exatos)
   if(bu.count + se.count != g_prevBuyCnt + g_prevSellCnt) g_dailyCacheMs = 0;
   g_dailyClosedPL = GetDailyClosedProfit();
   TrackBasketLifecycle(bu, se);

   if(bu.count == 0) { g_buyPeakPips = 0.0; g_buyPeakPrice = 0.0; g_buyTrailLine = 0.0; g_buyMoneyPeak = 0.0; g_buyMoneyFloor = 0.0; }
   if(se.count == 0) { g_sellPeakPips = 0.0; g_sellPeakPrice = 0.0; g_sellTrailLine = 0.0; g_sellMoneyPeak = 0.0; g_sellMoneyFloor = 0.0; }

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);

   // Stop Global da Cesta (%)
   if(InpUseBasketStop && balance > 0.0)
     {
      double totalFlt = bu.floatingProfit + se.floatingProfit;
      if(totalFlt <= -balance * (InpBasketStopPct / 100.0))
        {
         if(bu.count > 0) CloseBasket(POSITION_TYPE_BUY, "BASKET STOP");
         if(se.count > 0) CloseBasket(POSITION_TYPE_SELL, "BASKET STOP");
         g_paused = true;
         g_tel.lastGateStatus = "PAUSADO (STOP)";
         g_tel.lastDecisionReason = "Basket Stop atingido - robo pausado";
         DrawAllCockpit();
         return;
        }
     }

   // Verificacao de Protecoes de Ambiente (Perda/Meta Diaria, Spread Maximo, Horario)
   string protWhy = "";
   bool protOk = ProtectionEnvOk(bu, se, protWhy);
   if(!protOk && g_dailyLimitHit && InpMaxDailyLossPct > 0.0 && balance > 0.0)
     {
      double dayNet = g_dailyClosedPL + bu.floatingProfit + se.floatingProfit;
      if(dayNet <= -balance * (InpMaxDailyLossPct / 100.0))
        {
         if(bu.count > 0) CloseBasket(POSITION_TYPE_BUY, "LIMITE DIARIO");
         if(se.count > 0) CloseBasket(POSITION_TYPE_SELL, "LIMITE DIARIO");
         g_paused = true;
         g_tel.lastGateStatus = "LIMITE DIARIO";
         g_tel.lastDecisionReason = protWhy;
         DrawAllCockpit();
         return;
        }
     }

   // V4.13: COFRE DO DIA - se o dia devolveu demais do pico, fecha tudo e para ate amanha
   string vaultWhy = "";
   if(!g_vaultHalt && DayVaultTripped(bu, se, vaultWhy))
     {
      g_vaultHalt = true;
      if(bu.count > 0) CloseBasket(POSITION_TYPE_BUY, "COFRE DIA");
      if(se.count > 0) CloseBasket(POSITION_TYPE_SELL, "COFRE DIA");
      g_tel.lastGateStatus = "COFRE DO DIA";
      g_tel.lastDecisionReason = vaultWhy;
      SetLiveEvent("blocked", "COFRE", vaultWhy);
      LedLog(vaultWhy);
      DrawAllCockpit();
      return;
     }

   // V4.14: META FINANCEIRA DO CICLO. Ex.: modo rapido ate $100 e para.
   double cycleProfitNow = g_dailyClosedPL + bu.floatingProfit + se.floatingProfit;
   if(!g_cycleTargetHit && InpCycleProfitTarget > 0.0 && cycleProfitNow >= InpCycleProfitTarget)
     {
      if(bu.count > 0) CloseBasket(POSITION_TYPE_BUY, "META CICLO $");
      if(se.count > 0) CloseBasket(POSITION_TYPE_SELL, "META CICLO $");
      g_cycleTargetHit = true;
      g_paused = true;
      g_tel.lastGateStatus = "META DO CICLO ATINGIDA";
      g_tel.lastDecisionReason = StringFormat("Lucro $%.2f >= meta $%.2f - novas entradas pausadas", cycleProfitNow, InpCycleProfitTarget);
      LedLog(g_tel.lastDecisionReason);
      DrawAllCockpit();
      return;
     }

   // Nova Entrada apenas se Auto ON, nao Pausado e Protecoes OK
   datetime barTime = (datetime)SeriesInfoInteger(_Symbol, PERIOD_CURRENT, SERIES_LASTBAR_DATE);
   int sig = EntrySignal();
   if(sig != 0 && barTime != m_lastSignalBar) { m_lastSignal = sig; m_lastSignalBar = barTime; }
   // V4 CRIPTO: sinal antigo nao pode disparar entrada/reversao fora da barra de origem
   if(m_lastSignal != 0 && InpMaxSignalAgeBars > 0 &&
      (long)(barTime - m_lastSignalBar) > (long)InpMaxSignalAgeBars * (long)PeriodSeconds(PERIOD_CURRENT))
      m_lastSignal = 0;

   if(g_autoOn && !g_paused && !g_vaultHalt && bu.count == 0 && se.count == 0 && m_lastSignal != 0)
     {
      if(!protOk)
        {
         g_blockedCnt++;
         g_tel.lastGateStatus = "PROTECAO ATIVA";
         g_tel.lastDecisionReason = protWhy;
         if(TimeCurrent() - g_lastProtLog >= 10) { g_lastProtLog = TimeCurrent(); LedLog(protWhy); }
         m_lastSignal = 0;
        }
      else
        {
         string why = "";
         string dWhy = "";
         if(!DisciplineOk(dWhy))
           {
            g_blockedCnt++;
            g_tel.lastGateStatus = "DISCIPLINA";
            g_tel.lastDecisionReason = dWhy;
            if(TimeCurrent() - g_lastProtLog >= 10) { g_lastProtLog = TimeCurrent(); LedLog(dWhy); }
           }
         else if(ApproveFusionEntry(m_lastSignal, why))
           {
            g_approvedCnt++;
            g_tel.lastGateStatus = (m_lastSignal > 0 ? "COMPRA EXECUTADA" : "VENDA EXECUTADA");
            g_tel.lastDecisionReason = why;
            SetLiveEvent("entry", "APROVADO", g_tel.lastGateStatus);
            if(OpenOrder(m_lastSignal, NormalizeVolume(InpLotFix), "ENTRADA")) g_entriesToday++;
           }
         else
           {
            g_blockedCnt++;
            g_tel.lastGateStatus = "SINAL BLOQUEADO";
            g_tel.lastDecisionReason = why;
            SetLiveEvent("blocked", "VETO FUSAO", why);
            LedLog(why);
           }
         m_lastSignal = 0;
        }
     }

   // Gestao da Cesta BUY (Alvo + Trailing + Breakeven Lock + Reversao + Smart Grid Climax)
   g_climaxHit = false;
   if(bu.count > 0)
     {
      double profPips = (m_pip > 0.0 ? (bid - bu.avgPrice) / m_pip : 0.0);
      if(profPips > g_buyPeakPips) g_buyPeakPips = profPips;
      if(bid > g_buyPeakPrice) g_buyPeakPrice = bid;
      // V4.12: move SL de verdade a cada tick
      ApplyTrailingSL(POSITION_TYPE_BUY, bu.avgPrice, g_buyPeakPips);
      if(g_useBELock && profPips >= InpClosePips * (InpBasketLockAtPct / 100.0)) g_beBuyLocked = true;
      if(profPips >= InpClosePips && !InpTargetTightens) CloseBasket(POSITION_TYPE_BUY, "ALVO CESTA");
      else if(MoneyLockHit(POSITION_TYPE_BUY, bu.floatingProfit)) CloseBasket(POSITION_TYPE_BUY, "TRAVA $ CESTA");
      else if(TrailHit(POSITION_TYPE_BUY, bu.avgPrice)) CloseBasket(POSITION_TYPE_BUY, "TRAIL CESTA");
      else if(g_beBuyLocked && profPips <= 1.5) CloseBasket(POSITION_TYPE_BUY, "BE LOCK 60%");
      else if(InpUseReversal && g_autoOn && !g_paused && protOk && m_lastSignal == -1)
        {
         string whyR = "";
         // V4.10: reversao so com forca claramente superior
         if(g_tel.sellerForce >= MathMax(InpMinForcePct + 6.0, 72.0) && ApproveFusionEntry(-1, whyR))
           {
            g_approvedCnt++;
            g_tel.lastGateStatus = "REVERSAO P/ VENDA";
            g_tel.lastDecisionReason = whyR;
            SetLiveEvent("reversal", "REVERSAO", "Reversao BUY -> SELL aprovada");
            CloseBasket(POSITION_TYPE_BUY, "REVERSAO");
            OpenOrder(-1, NormalizeVolume(InpLotFix), "REVERSAO");
           }
         else
           {
            g_blockedCnt++;
            g_tel.lastGateStatus = "REVERSAO VETADA";
            g_tel.lastDecisionReason = whyR;
            LedLog("Reversao p/ SELL vetada: " + whyR);
           }
         m_lastSignal = 0;
        }
      else if(!g_paused && !g_spreadBlocked && !g_dailyLimitHit && bu.count < InpMaxOrders && (bu.lastPrice - bid) / m_pip >= InpDistancePips)
        {
         bool climax = g_useSmartGrd && g_tel.volIntensity >= 175.0 && g_tel.sellerForce >= 70.0;
         if(climax) { g_climaxHit = true; LedLog("GRADE BUY travada: Climax vendedor"); }
         else OpenOrder(1, GridLot(), "GRADE");
        }
     }

   // Gestao da Cesta SELL (Alvo + Trailing + Breakeven Lock + Reversao + Smart Grid Climax)
   if(se.count > 0)
     {
      double profPips = (m_pip > 0.0 ? (se.avgPrice - ask) / m_pip : 0.0);
      if(profPips > g_sellPeakPips) g_sellPeakPips = profPips;
      if(g_sellPeakPrice <= 0.0 || ask < g_sellPeakPrice) g_sellPeakPrice = ask;
      // V4.12: move SL de verdade a cada tick
      ApplyTrailingSL(POSITION_TYPE_SELL, se.avgPrice, g_sellPeakPips);
      if(g_useBELock && profPips >= InpClosePips * (InpBasketLockAtPct / 100.0)) g_beSellLocked = true;
      if(profPips >= InpClosePips && !InpTargetTightens) CloseBasket(POSITION_TYPE_SELL, "ALVO CESTA");
      else if(MoneyLockHit(POSITION_TYPE_SELL, se.floatingProfit)) CloseBasket(POSITION_TYPE_SELL, "TRAVA $ CESTA");
      else if(TrailHit(POSITION_TYPE_SELL, se.avgPrice)) CloseBasket(POSITION_TYPE_SELL, "TRAIL CESTA");
      else if(g_beSellLocked && profPips <= 1.5) CloseBasket(POSITION_TYPE_SELL, "BE LOCK 60%");
      else if(InpUseReversal && g_autoOn && !g_paused && protOk && m_lastSignal == 1)
        {
         string whyR = "";
         // V4.10: reversao so com forca claramente superior
         if(g_tel.buyerForce >= MathMax(InpMinForcePct + 6.0, 72.0) && ApproveFusionEntry(1, whyR))
           {
            g_approvedCnt++;
            g_tel.lastGateStatus = "REVERSAO P/ COMPRA";
            g_tel.lastDecisionReason = whyR;
            SetLiveEvent("reversal", "REVERSAO", "Reversao SELL -> BUY aprovada");
            CloseBasket(POSITION_TYPE_SELL, "REVERSAO");
            OpenOrder(1, NormalizeVolume(InpLotFix), "REVERSAO");
           }
         else
           {
            g_blockedCnt++;
            g_tel.lastGateStatus = "REVERSAO VETADA";
            g_tel.lastDecisionReason = whyR;
            LedLog("Reversao p/ BUY vetada: " + whyR);
           }
         m_lastSignal = 0;
        }
      else if(!g_paused && !g_spreadBlocked && !g_dailyLimitHit && se.count < InpMaxOrders && (ask - se.lastPrice) / m_pip >= InpDistancePips)
        {
         bool climax = g_useSmartGrd && g_tel.volIntensity >= 175.0 && g_tel.buyerForce >= 70.0;
         if(climax) { g_climaxHit = true; LedLog("GRADE SELL travada: Climax comprador"); }
         else OpenOrder(-1, GridLot(), "GRADE");
        }
     }

   DrawFastCockpit();   // V4.13: transmissao ao vivo so no OnTimer (WebRequest e bloqueante)
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE) { g_visForceRedraw = true; DrawAllCockpit(); return; }
   if(id != CHARTEVENT_OBJECT_CLICK) return;

   if(StringFind(sparam, PF) == 0)
     {
      if(ObjectGetInteger(0, sparam, OBJPROP_TYPE) == OBJ_BUTTON)
         ObjectSetInteger(0, sparam, OBJPROP_STATE, false);

      string btn = StringSubstr(sparam, StringLen(PF));
      if(btn == "B_COLL")
        {
         g_collapsed = !g_collapsed;
         ObjectsDeleteAll(0, PF);
        }
      else if(StringFind(btn, "TAB_") == 0)
        {
         int nextP = (int)StringToInteger(StringSubstr(btn, 4));
         if(nextP != g_page)
           {
            g_page = nextP;
            ObjectsDeleteAll(0, PF);
           }
        }
      else if(btn == "ACT_BUY_TEST")  OpenOrder(1, NormalizeVolume(InpLotFix), "MANUAL");
      else if(btn == "ACT_SELL_TEST") OpenOrder(-1, NormalizeVolume(InpLotFix), "MANUAL");
      else if(btn == "ACT_CBUY")  CloseBasket(POSITION_TYPE_BUY, "MANUAL");
      else if(btn == "ACT_CSELL") CloseBasket(POSITION_TYPE_SELL, "MANUAL");
      else if(btn == "ACT_CALL")  { CloseBasket(POSITION_TYPE_BUY, "PANICO"); CloseBasket(POSITION_TYPE_SELL, "PANICO"); }
      else if(btn == "ACT_PAUSE" || btn == "SW_PAUSE") { g_paused = !g_paused; LedLog(g_paused ? "Robo PAUSADO no painel" : "Robo RETOMADO"); }
      else if(btn == "SW_AUTO")   { g_autoOn = !g_autoOn; LedLog(g_autoOn ? "Motor Auto LIGADO" : "Motor Auto DESLIGADO"); }
      else if(btn == "SW_SETAS")  { g_useSetas = !g_useSetas; LedLog(g_useSetas ? "Filtro Inercia ATR: ON" : "Filtro Inercia ATR: OFF"); }
      else if(btn == "SW_SR")     { g_useSR = !g_useSR; LedLog(g_useSR ? "Filtro Adaptive S/R: ON" : "Filtro Adaptive S/R: OFF"); }
      else if(btn == "SW_PAVIO")  { g_usePavio = !g_usePavio; LedLog(g_usePavio ? "Filtro Pavio+Volume: ON" : "Filtro Pavio+Volume: OFF"); }
      else if(btn == "SW_CLIMAX") { g_useSmartGrd = !g_useSmartGrd; LedLog(g_useSmartGrd ? "Trava Climax Grade: ON" : "Trava Climax Grade: OFF"); }
      else if(btn == "SW_BE")     { g_useBELock = !g_useBELock; LedLog(g_useBELock ? "Breakeven Lock 60%: ON" : "Breakeven Lock 60%: OFF"); }
      else if(btn == "SW_LOT")    { g_useFixedLot = !g_useFixedLot; LedLog(g_useFixedLot ? "Modo Lote: FIXO" : "Modo Lote: DIVIDIDO"); }
      else if(btn == "SW_TRAIL")  { g_trailOn = !g_trailOn; LedLog(g_trailOn ? "Trailing Stop: ON" : "Trailing Stop: OFF"); }
      else if(btn == "SW_MLOCK")  { g_moneyLockOn = !g_moneyLockOn; LedLog(g_moneyLockOn ? "Trava em $: ON" : "Trava em $: OFF"); }
      else if(btn == "ML_ST_P")   { g_moneyLockStep = MathMin(100.0, g_moneyLockStep + 1.0); LedLog(StringFormat("Degrau financeiro: $%.0f", g_moneyLockStep)); }
      else if(btn == "ML_ST_M")   { g_moneyLockStep = MathMax(1.0, g_moneyLockStep - 1.0); LedLog(StringFormat("Degrau financeiro: $%.0f", g_moneyLockStep)); }
      else if(btn == "ML_BR_P")   { g_moneyLockBreath = MathMin(50.0, g_moneyLockBreath + 0.5); LedLog(StringFormat("Respiro financeiro: $%.1f", g_moneyLockBreath)); }
      else if(btn == "ML_BR_M")   { g_moneyLockBreath = MathMax(0.0, g_moneyLockBreath - 0.5); LedLog(StringFormat("Respiro financeiro: $%.1f", g_moneyLockBreath)); }
      else if(btn == "TR_ST_P")   { g_trailStart = MathMin(200, g_trailStart + 1); LedLog(StringFormat("Trail Start: %d pips", g_trailStart)); }
      else if(btn == "TR_ST_M")   { g_trailStart = MathMax(1, g_trailStart - 1); LedLog(StringFormat("Trail Start: %d pips", g_trailStart)); }
      else if(btn == "TR_SP_P")   { g_trailStep  = MathMin(80, g_trailStep + 1); LedLog(StringFormat("Trail Step: %d pips", g_trailStep)); }
      else if(btn == "TR_SP_M")   { g_trailStep  = MathMax(1, g_trailStep - 1); LedLog(StringFormat("Trail Step: %d pips", g_trailStep)); }
      else if(btn == "ENG_1")     { g_useSetas = false; g_useSR = false; g_usePavio = false; g_useSmartGrd = false; LedLog("Modo 1 Motor: Apenas EMA 5/12"); }
      else if(btn == "ENG_2")     { g_useSetas = true;  g_useSR = false; g_usePavio = false; g_useSmartGrd = false; LedLog("Modo 2 Motores: EMA + Setas ATR"); }
      else if(btn == "ENG_3")     { g_useSetas = true;  g_useSR = true;  g_usePavio = false; g_useSmartGrd = false; LedLog("Modo 3 Motores: EMA + Setas + S/R"); }
      else if(btn == "ENG_4")     { g_useSetas = true;  g_useSR = true;  g_usePavio = true;  g_useSmartGrd = true;  LedLog("Modo 4 Motores: Fusao Completa"); }
      else if(StringFind(btn, "LNG_") == 0)
        {
         int nl = (int)StringToInteger(StringSubstr(btn, 4));
         g_lang = (int)ClampVal((double)nl, 0.0, 3.0);
         ObjectsDeleteAll(0, PF);
         ObjectsDeleteAll(0, PG);
         g_gaugeLastTheme = -1;
         LedLog("Idioma alterado no painel");
        }
      else if(StringFind(btn, "THM_") == 0)
        {
         int nt = (int)StringToInteger(StringSubstr(btn, 4));
         ApplyThemePreset(nt);
         if(g_visTheme) ApplyCockpitChartTheme();
         ObjectsDeleteAll(0, PF);
         ObjectsDeleteAll(0, PG);
         g_gaugeLastTheme = -1;
         g_visForceRedraw = true;
         LedLog(StringFormat("Tema visual %d aplicado", nt + 1));
        }
      else if(btn == "VIS_EMA")   { g_visEMA = !g_visEMA; g_visForceRedraw = true; LedLog(g_visEMA ? "Grafico EMA 5/12: ON" : "Grafico EMA 5/12: OFF"); }
      else if(btn == "VIS_SETAS") { g_visSetas = !g_visSetas; g_visForceRedraw = true; LedLog(g_visSetas ? "Grafico Setas ATR: ON" : "Grafico Setas ATR: OFF"); }
      else if(btn == "VIS_SR")    { g_visSR = !g_visSR; g_visForceRedraw = true; LedLog(g_visSR ? "Grafico Zonas S/R: ON" : "Grafico Zonas S/R: OFF"); }
      else if(btn == "VIS_PAVIO") { g_visPavio = !g_visPavio; g_visForceRedraw = true; LedLog(g_visPavio ? "Grafico Tags Volume: ON" : "Grafico Tags Volume: OFF"); }
      else if(btn == "VIS_THEME") { g_visTheme = true; ApplyCockpitChartTheme(); g_gaugeLastTheme = -1; g_visForceRedraw = true; LedLog("Tema Cockpit aplicado no grafico"); }
      else if(btn == "ACT_SAVE_TPL")
        {
         ObjectsDeleteAll(0, "TTXF_");
         bool saved = ChartSaveTemplate(0, "TINGA_COCKPIT_PRO");
         DrawAllCockpit();
         if(saved)
           {
            LedLog("TEMPLATE SALVO: TINGA_COCKPIT_PRO.tpl");
            Print("[TINGA_FUSION] Template TINGA_COCKPIT_PRO.tpl salvo em MQL5\\Profiles\\Templates\\");
           }
         else
            LedLog(StringFormat("ERRO salvar template (%d)", GetLastError()));
         return;
        }

      DrawAllCockpit();
     }
  }
//+------------------------------------------------------------------+