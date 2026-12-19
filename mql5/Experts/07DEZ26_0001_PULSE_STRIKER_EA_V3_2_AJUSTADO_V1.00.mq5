//+------------------------------------------------------------------+
//|                               PULSE_STRIKER_EA_V3.2_AJUSTADO.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                PULSE_STRIKER_EA_v3_20.mq5        |
//|               PulseStrike v3.20 — build de concurso              |
//|                                                                  |
//|  Motor: janela de ticks + z-score contra base propria do simbolo.|
//|                                                                  |
//|  PROTECOES ATIVAS (nao desligar sem saber o que esta fazendo):   |
//|   1. Movimento minimo da rajada em x ATR                         |
//|   2. Filtro de pico de spread (vs media dos ultimos 300 ticks)   |
//|   3. Break-even + trailing por ATR                               |
//|   4. Saida por tempo (SL apertado pelo servidor, sem ordem extra)|
//|   5. Circuit breaker por perdas seguidas                         |
//|   6. Trava de lucro do dia + backstop de DD flutuante            |
//|   7. Lote por risco OU lote fixo, com teto de risco e margem     |
//|   8. Bloqueio de posicao de outro sistema (netting)              |
//|   9. ATR em timeframe FIXO (o grafico nao altera o motor)        |
//|                                                                  |
//|  AVISO HONESTO: backtest antigo de 669 milhoes usou 0% de ticks  |
//|  reais — mediu o gerador de ticks do testador, nao o mercado.    |
//|  Este EA implementa a logica pedida. Nao ha garantia de lucro.   |
//+------------------------------------------------------------------+
#property copyright   "PulseStrike"
#property link        "https://www.mql5.com"
#property version     "3.20"
#property description "Scalper de rajada estatistica com camadas de protecao."
#property description "Sempre com Stop Loss. Testar com 'Every tick based on real ticks'."

#include <Trade/Trade.mqh>
CTrade trade;

//--- classe do ativo para os presets
enum ENUM_PRESET
  {
   PRESET_AUTO    = 0,  // AUTO (detecta pelo simbolo)
   PRESET_FOREX   = 1,  // Forex
   PRESET_METALS  = 2,  // Metais (XAU, XAG...)
   PRESET_INDICES = 3,  // Indices (US30, NAS100, GER40...)
   PRESET_STOCKS  = 4,  // Acoes
   PRESET_ENERGY  = 5,  // Commodities / Energia
   PRESET_CRYPTO  = 6,  // Criptomoedas
   PRESET_SYNTH   = 7,  // Sinteticos (Volatility, Boom, Crash...)
   PRESET_MANUAL  = 8   // MANUAL (usa os inputs InpM_*)
  };

//--- perfil de ativo: aplica valores recomendados de uma vez
enum ENUM_ASSET_PROFILE
  {
   PROF_VOL75  = 0,   // VOL_75 / sinteticos (Deriv, Headway)
   PROF_XAUUSD = 1,   // Ouro (XAUUSD)
   PROF_EURUSD = 2,   // Euro (EURUSD)
   PROF_BTCUSD = 3,   // Bitcoin (BTCUSD)
   PROF_CUSTOM = 4    // CUSTOM (usa os inputs deste dialogo)
  };

//--- como o lote e definido
enum ENUM_LOT_MODE
  {
   LOT_RISK  = 0,   // Risco % do saldo (lote automatico)
   LOT_FIXED = 1    // LOTE FIXO (escolhido por voce / pelo painel)
  };

input group "=== 1. PERFIL DE ATIVO (troca tudo de uma vez) ==="
input ENUM_ASSET_PROFILE InpAssetProfile = PROF_CUSTOM; // Perfil | CUSTOM usa os inputs abaixo

input group "=== 2. Classe do ativo (so no perfil CUSTOM) ==="
input ENUM_PRESET InpPreset            = PRESET_MANUAL; // Classe | MANUAL usa os InpM_*
input bool   InpModeIsMomentum         = true;         // true = a favor da rajada | false = contra

input group "=== 3. Parametros do motor (CUSTOM + MANUAL) ==="
input int    InpM_WindowSeconds        = 4;      // Janela (s) | VOL75/EURUSD/BTC: 4 | XAU: 5
input double InpM_ZScore               = 2.7;    // Z-score minimo | 2.7 concurso | 3.0 conservador
input double InpM_TPATR                = 1.20;   // TP (x ATR) | RR 2:1 com SL 0.60
input double InpM_SLATR                = 0.60;   // SL (x ATR) | VOL75/EURUSD: 0.55
input double InpM_MaxSpreadATR         = 0.20;   // Spread max. (x ATR) | XAU: 0.12 | EURUSD: 0.10
input double InpM_MinTPSpreadRatio     = 3.0;    // TP >= spread x este valor | acoes: 4.0
input int    InpM_CooldownSeconds      = 4;      // Cooldown entre entradas (s)
input double InpM_RiskPercent          = 0.75;   // Risco % por trade (modo RISCO)

input group "=== 4. Motor estatistico ==="
input ENUM_TIMEFRAMES InpATRTimeframe  = PERIOD_M1; // Timeframe do ATR (FIXO, ignora o grafico)
input int    InpStatsSampleCount       = 120;    // Amostras historicas p/ z-score
input int    InpMinZSamples            = 20;     // Minimo de amostras antes de operar
input double InpMinMoveATRMult         = 0.10;   // Movimento minimo da rajada (x ATR); 0 = desliga
input double InpMinSLSpreadMult        = 3.0;    // [LIVE] SL minimo = spread real x este valor
input int    InpVolATRPeriod           = 14;     // Periodo do ATR

input group "=== 5. Filtros de spread (em cadeia) ==="
input double InpMaxSpreadPointsAbs     = 0;      // Spread max ABSOLUTO (pontos) | 0 = desliga
input double InpSpreadSpikeMult        = 3.0;    // Bloqueia se spread > media recente x isto; 0 = desliga
input int    InpSlippagePoints         = 30;     // Desvio maximo (pontos) | concurso: 30
input ulong  InpMagicNumber            = 771001; // Magic number

input group "=== 6. Protecao da posicao (ATR-based) ==="
input bool   InpUseBreakEven           = true;   // Break-even automatico
input double InpBEStartATR             = 0.80;   // Lucro (x ATR) que ativa o break-even
input double InpBEOffsetATR            = 0.05;   // Offset guardado alem do zero (x ATR)
input bool   InpUseTrailingStop        = true;   // Trailing por ATR
input double InpTrailStartATR          = 0.90;   // Lucro (x ATR) que ativa o trailing
input double InpTrailDistanceATR       = 0.45;   // Distancia do trailing (x ATR)
input double InpTrailStepATR           = 0.10;   // Melhoria minima do SL para modificar (x ATR)
input double InpRetreatATR             = 0.0;    // Recuo do pico (x ATR) que ENCERRA; 0 = desliga
input bool   InpTrailOnlyProfit        = true;   // Trailing so com a posicao no lucro
input bool   InpTrailNoTP              = false;  // true = nao coloca TP
input int    InpMaxHoldSeconds         = 600;    // Tempo max. de posicao (s); 0 = desliga
input double InpHoldExitATR            = 0.10;   // Ao estourar o tempo, SL fica a esta distancia (x ATR)
input double InpEmergencyDDPercent     = 5.0;    // Fecha se prejuizo flutuante passar % do equity

input group "=== 7. Limites de seguranca ==="
input int    InpMaxTradesPerDay        = 120;    // Max. entradas por dia
input double InpDailyLossLimitPercent  = 5.0;    // Para entradas se perda do dia >= % do equity inicial
input double InpDailyProfitLockPercent = 0.0;    // Trava o lucro do dia neste %; 0 = desliga
input double InpMaxEquityDDPercent     = 15.0;   // Para entradas se DD do equity (do pico) >= %
input int    InpMaxConsecLosses        = 6;      // Perdas seguidas que disparam pausa; 0 = desliga
input int    InpPauseAfterLossesMin    = 10;     // Minutos de pausa apos perdas seguidas

input group "=== 8. Lote e margem ==="
input ENUM_LOT_MODE InpLotMode         = LOT_RISK; // Modo de lote | RISCO % ou LOTE FIXO
input double InpFixedLot               = 0.01;     // Lote FIXO (so no modo LOTE FIXO)
input double InpFixedLotMaxRiskPercent = 2.0;      // Teto de risco do lote fixo (% do saldo); 0 = desliga
input double InpMaxLot                 = 0.01;     // [TRAVA] Teto ABSOLUTO de lote (0 = desliga)
input double InpMaxRiskMoney           = 2.00;     // [TRAVA] Teto ABSOLUTO de dinheiro por entrada (0 = desliga)
input bool   InpAllowMinLotFallback    = true;     // Se o lote calculado < minimo, usar o minimo...
input double InpMinLotMaxRiskPercent   = 2.0;      // ...desde que o risco no lote minimo nao passe este %
input double InpMaxMarginUsePercent    = 50.0;     // Margem da nova posicao <= % da margem livre

input group "=== 9. Filtro de sessao (hora do servidor) ==="
input bool   InpUseSessionFilter       = false;  // Restringir horario
input int    InpSessionStartHour       = 7;      // Hora inicio
input int    InpSessionEndHour         = 20;     // Hora fim

input group "=== 10. Painel ==="
input bool   InpShowPanel              = true;   // Mostrar painel
input int    InpPanelX                 = 40;     // Distancia X
input int    InpPanelY                 = 30;     // Distancia Y

//--- configuracao EFETIVA (perfil substitui os inputs; CUSTOM = usa os inputs)
struct ProfileCfg
  {
   double maxSpreadPts;
   int    slippagePts;
   int    maxHoldSec;
   int    maxTradesDay;
   int    pauseMin;
   bool   useSession;
   int    sessStart;
   int    sessEnd;
  };
ProfileCfg cfg;
ENUM_PRESET g_class_profile = PRESET_SYNTH;

void LoadCfg()
  {
   cfg.maxSpreadPts = InpMaxSpreadPointsAbs;
   cfg.slippagePts  = InpSlippagePoints;
   cfg.maxHoldSec   = InpMaxHoldSeconds;
   cfg.maxTradesDay = InpMaxTradesPerDay;
   cfg.pauseMin     = InpPauseAfterLossesMin;
   cfg.useSession   = InpUseSessionFilter;
   cfg.sessStart    = InpSessionStartHour;
   cfg.sessEnd      = InpSessionEndHour;
  }

string ProfileName(ENUM_ASSET_PROFILE p)
  {
   switch(p)
     {
      case PROF_VOL75:  return "VOL_75";
      case PROF_XAUUSD: return "XAUUSD";
      case PROF_EURUSD: return "EURUSD";
      case PROF_BTCUSD: return "BTCUSD";
     }
   return "CUSTOM";
  }

//--- aplica de uma vez os valores recomendados do ativo escolhido
void ApplyAssetProfile()
  {
   if(InpAssetProfile == PROF_CUSTOM) return;
   switch(InpAssetProfile)
     {
      case PROF_VOL75:
         cfg.maxSpreadPts = 0;      cfg.slippagePts  = 30;
         cfg.maxHoldSec   = 600;    cfg.maxTradesDay = 120;
         cfg.pauseMin     = 10;
         cfg.useSession   = false;  cfg.sessStart = 7;   cfg.sessEnd = 20;
         g_class_profile  = PRESET_SYNTH;
         break;
      case PROF_XAUUSD:
         cfg.maxSpreadPts = 60;     cfg.slippagePts  = 15;
         cfg.maxHoldSec   = 240;    cfg.maxTradesDay = 60;
         cfg.pauseMin     = 30;
         cfg.useSession   = true;   cfg.sessStart = 7;   cfg.sessEnd = 20;
         g_class_profile  = PRESET_METALS;
         break;
      case PROF_EURUSD:
         cfg.maxSpreadPts = 15;     cfg.slippagePts  = 8;
         cfg.maxHoldSec   = 240;    cfg.maxTradesDay = 80;
         cfg.pauseMin     = 30;
         cfg.useSession   = true;   cfg.sessStart = 8;   cfg.sessEnd = 18;
         g_class_profile  = PRESET_FOREX;
         break;
      case PROF_BTCUSD:
         cfg.maxSpreadPts = 5000;   cfg.slippagePts  = 30;
         cfg.maxHoldSec   = 300;    cfg.maxTradesDay = 30;
         cfg.pauseMin     = 60;
         cfg.useSession   = false;  cfg.sessStart = 7;   cfg.sessEnd = 20;
         g_class_profile  = PRESET_CRYPTO;
         break;
     }
  }

//--- parametros ativos (preenchidos pelo preset)
struct Params
  {
   int    window;
   double z;
   double tp;
   double sl;
   double maxSpreadATR;
   double ratio;
   int    cooldown;
   double risk;
  };
Params g_p;
ENUM_PRESET g_class = PRESET_FOREX;

//--- estado
ulong    g_activeTicket   = 0;
datetime g_lastEntryTime  = 0;
string   g_dayKey         = "";
double   g_dayStartEquity = 0.0;
double   g_peakEquity     = 0.0;
double   g_maxDDPercent   = 0.0;
int      g_tradesToday    = 0;
int      g_totalTrades = 0, g_totalWins = 0;
double   g_totalProfit    = 0.0;
int      g_consecLosses   = 0;
datetime g_pauseUntil     = 0;
double   g_lastZ          = 0.0;
bool     g_zValid         = false;
bool     g_paused         = false;
double   g_peakPrice      = 0.0;
datetime g_lastCloseTry   = 0;
string   g_status         = "INICIALIZANDO";
ulong    g_lastDashMs     = 0;
double   g_lotFixed       = 0.0;   // lote fixo em uso (ajustavel no painel)
double   g_lastLot        = 0.0;   // ultimo lote realmente enviado

datetime g_tickTime[];
double   g_tickPrice[];
double   g_burstReturns[];
double   g_spreadHist[];
datetime g_lastStatsSampleTime = 0;
int      g_atrHandle = INVALID_HANDLE;

#define PFX "PSF_"

//+------------------------------------------------------------------+
//| Deteccao da classe do ativo                                       |
//+------------------------------------------------------------------+
bool Has(const string s, const string key) { return StringFind(s, key) >= 0; }

ENUM_PRESET DetectClass()
  {
   string n    = _Symbol;
   StringToUpper(n);
   string path = SymbolInfoString(_Symbol, SYMBOL_PATH);
   StringToUpper(path);

   if(Has(n,"VOL") || Has(n,"BOOM") || Has(n,"CRASH") || Has(n,"STEP") || Has(n,"JUMP") ||
      Has(path,"SYNTH") || Has(path,"VOLATILITY") || Has(path,"DERIVED"))
      return PRESET_SYNTH;

   string cr[] = {"BTC","ETH","LTC","XRP","SOL","DOGE","ADA","BNB","DOT","LINK","AVAX","MATIC","TRX","XLM","BCH"};
   for(int i = 0; i < ArraySize(cr); i++) if(Has(n, cr[i])) return PRESET_CRYPTO;
   if(Has(path,"CRYPTO")) return PRESET_CRYPTO;

   string me[] = {"XAU","XAG","XPT","XPD","GOLD","SILVER","PLATINUM","PALLADIUM"};
   for(int i = 0; i < ArraySize(me); i++) if(Has(n, me[i])) return PRESET_METALS;
   if(Has(path,"METAL")) return PRESET_METALS;

   string en[] = {"OIL","WTI","BRENT","UKO","USO","XTI","XBR","XNG","NGAS","NATGAS","COCOA","COFFEE","SUGAR","WHEAT","CORN","SOYB","COTTON"};
   for(int i = 0; i < ArraySize(en); i++) if(Has(n, en[i])) return PRESET_ENERGY;
   if(Has(path,"COMMOD") || Has(path,"ENERGY")) return PRESET_ENERGY;

   string ix[] = {"US30","US500","US100","NAS","USTEC","SPX","NDX","DJI","DAX","GER","DE40","DE30","UK100","FTSE","JP225","NIK","HK50","HSI","AUS200","FRA40","CAC","EU50","STOXX","ES35","IT40","VIX","DXY","USDX"};
   for(int i = 0; i < ArraySize(ix); i++) if(Has(n, ix[i])) return PRESET_INDICES;
   if(Has(path,"INDIC") || Has(path,"INDEX")) return PRESET_INDICES;

   ENUM_SYMBOL_CALC_MODE cm = (ENUM_SYMBOL_CALC_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_CALC_MODE);
   if(cm == SYMBOL_CALC_MODE_EXCH_STOCKS || cm == SYMBOL_CALC_MODE_EXCH_STOCKS_MOEX ||
      Has(path,"STOCK") || Has(path,"SHARE") || Has(path,"EQUIT"))
      return PRESET_STOCKS;

   return PRESET_FOREX;
  }

string ClassName(ENUM_PRESET c)
  {
   switch(c)
     {
      case PRESET_FOREX:   return "FOREX";
      case PRESET_METALS:  return "METAIS";
      case PRESET_INDICES: return "INDICES";
      case PRESET_STOCKS:  return "ACOES";
      case PRESET_ENERGY:  return "COMMODITIES";
      case PRESET_CRYPTO:  return "CRIPTO";
      case PRESET_SYNTH:   return "SINTETICO";
      case PRESET_MANUAL:  return "MANUAL";
     }
   return "?";
  }

void SetP(int w, double z, double tp, double sl, double ms, double ratio, int cd, double risk)
  {
   g_p.window = w;       g_p.z = z;
   g_p.tp = tp;          g_p.sl = sl;
   g_p.maxSpreadATR = ms; g_p.ratio = ratio;
   g_p.cooldown = cd;    g_p.risk = risk;
  }

//                   window  z    tp    sl   maxSprATR ratio cooldown risk
void ApplyPreset(ENUM_PRESET c)
  {
   switch(c)
     {
      case PRESET_FOREX:   SetP(4, 3.0, 0.60, 0.55, 0.10, 3.0,  5, 0.40); break;
      case PRESET_METALS:  SetP(5, 3.0, 0.70, 0.60, 0.12, 3.0,  8, 0.35); break;
      case PRESET_INDICES: SetP(5, 3.2, 0.70, 0.60, 0.10, 3.0,  8, 0.35); break;
      case PRESET_STOCKS:  SetP(8, 3.5, 0.80, 0.65, 0.08, 4.0, 15, 0.25); break;
      case PRESET_ENERGY:  SetP(6, 3.2, 0.70, 0.60, 0.12, 3.0, 10, 0.30); break;
      case PRESET_CRYPTO:  SetP(4, 3.0, 0.70, 0.60, 0.15, 3.0,  6, 0.30); break;
      case PRESET_SYNTH:   SetP(4, 2.7, 1.20, 0.60, 0.20, 3.0,  4, 0.75); break;
      default:
         g_p.window       = InpM_WindowSeconds;
         g_p.z            = InpM_ZScore;
         g_p.tp           = InpM_TPATR;
         g_p.sl           = InpM_SLATR;
         g_p.maxSpreadATR = InpM_MaxSpreadATR;
         g_p.ratio        = InpM_MinTPSpreadRatio;
         g_p.cooldown     = InpM_CooldownSeconds;
         g_p.risk         = InpM_RiskPercent;
     }
  }

//+------------------------------------------------------------------+
//| Utilidades                                                        |
//+------------------------------------------------------------------+
double GetMinStopDistance()
  {
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   long   a = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long   b = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   return MathMax(a, b) * point;
  }

double ValuePerPoint()
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(tv <= 0.0) tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_PROFIT);
   if(ts <= 0.0 || pt <= 0.0) return 0.0;
   return tv * (pt / ts);
  }

double NormalizeLot(double lot)
  {
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) return 0.0;

   int dec = 0;
   double s = step;
   while(dec < 8 && MathAbs(s - MathRound(s)) > 1e-9) { s *= 10.0; dec++; }

   lot = MathFloor(lot / step + 1e-9) * step;
   if(lot > maxLot) lot = maxLot;
   if(lot < minLot) return 0.0;
   return NormalizeDouble(lot, dec);
  }

double NormalizePrice(const double price)
  {
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   int    dg = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   if(ts <= 0.0) return NormalizeDouble(price, dg);
   return NormalizeDouble(MathRound(price / ts) * ts, dg);
  }

bool InSession()
  {
   if(!cfg.useSession) return true;
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(cfg.sessStart <= cfg.sessEnd)
      return (dt.hour >= cfg.sessStart && dt.hour < cfg.sessEnd);
   return (dt.hour >= cfg.sessStart || dt.hour < cfg.sessEnd);
  }

double GetATR()
  {
   double buf[];
   ArraySetAsSeries(buf, true);
   if(CopyBuffer(g_atrHandle, 0, 1, 1, buf) < 1) return 0.0;
   return buf[0];
  }

//--- acha posicao propria por magic (funciona em NETTING e HEDGING)
ulong FindMyPosition()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == (long)InpMagicNumber)
         return t;
     }
   return 0;
  }

//--- existe posicao de OUTRO sistema neste simbolo?
bool HaveForeignPosition()
  {
   if(!PositionSelect(_Symbol)) return false;
   return (PositionGetInteger(POSITION_MAGIC) != (long)InpMagicNumber);
  }

bool CanTradeNow()
  {
   if(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) == 0) return false;
   if(MQLInfoInteger(MQL_TRADE_ALLOWED) == 0) return false;
   if(AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) == 0) return false;
   if(AccountInfoInteger(ACCOUNT_TRADE_EXPERT) == 0) return false;
   if(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) != SYMBOL_TRADE_MODE_FULL) return false;
   return true;
  }

void CheckDailyReset()
  {
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   string key = StringFormat("%04d.%02d.%02d", dt.year, dt.mon, dt.day);
   if(key != g_dayKey)
     {
      g_dayKey         = key;
      g_dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      g_tradesToday    = 0;
     }
  }

void UpdateDrawdown()
  {
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq > g_peakEquity) g_peakEquity = eq;
   if(g_peakEquity > 0.0)
     {
      double dd = (g_peakEquity - eq) / g_peakEquity * 100.0;
      if(dd > g_maxDDPercent) g_maxDDPercent = dd;
     }
  }

double CurrentDDPercent()
  {
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(g_peakEquity <= 0.0) return 0.0;
   return MathMax(0.0, (g_peakEquity - eq) / g_peakEquity * 100.0);
  }

//+------------------------------------------------------------------+
//| Deteccao de rajada                                                 |
//+------------------------------------------------------------------+
void RecordTick()
  {
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid <= 0.0 || ask <= 0.0) return;

   int n = ArraySize(g_tickTime);
   ArrayResize(g_tickTime, n + 1);
   ArrayResize(g_tickPrice, n + 1);
   g_tickTime[n]  = TimeCurrent();
   g_tickPrice[n] = (bid + ask) / 2.0;

   int m = ArraySize(g_spreadHist);
   ArrayResize(g_spreadHist, m + 1);
   g_spreadHist[m] = ask - bid;
   if(m + 1 > 300) ArrayRemove(g_spreadHist, 0, m + 1 - 300);

   datetime limit = TimeCurrent() - g_p.window;
   int cut = 0;
   while(cut < ArraySize(g_tickTime) - 1 && g_tickTime[cut] < limit) cut++;
   if(cut > 0)
     {
      ArrayRemove(g_tickTime, 0, cut);
      ArrayRemove(g_tickPrice, 0, cut);
     }
  }

double AvgSpread()
  {
   int n = ArraySize(g_spreadHist);
   if(n <= 0) return 0.0;
   double s = 0.0;
   for(int i = 0; i < n; i++) s += g_spreadHist[i];
   return s / n;
  }

void UpdateBurstStats()
  {
   if(ArraySize(g_tickPrice) < 2) return;
   if(TimeCurrent() - g_lastStatsSampleTime < g_p.window) return;

   double r = g_tickPrice[ArraySize(g_tickPrice) - 1] - g_tickPrice[0];
   int n = ArraySize(g_burstReturns);
   ArrayResize(g_burstReturns, n + 1);
   g_burstReturns[n] = r;
   if(ArraySize(g_burstReturns) > InpStatsSampleCount)
      ArrayRemove(g_burstReturns, 0, ArraySize(g_burstReturns) - InpStatsSampleCount);
   g_lastStatsSampleTime = TimeCurrent();
  }

bool GetBurstZScore(double move, double &z)
  {
   int n = ArraySize(g_burstReturns);
   if(n < InpMinZSamples) return false;
   double mean = 0.0;
   for(int i = 0; i < n; i++) mean += g_burstReturns[i];
   mean /= n;
   double var = 0.0;
   for(int i = 0; i < n; i++) var += (g_burstReturns[i] - mean) * (g_burstReturns[i] - mean);
   var /= n;
   double sd = MathSqrt(var);
   if(sd <= 0.0) return false;
   z = (move - mean) / sd;
   return true;
  }

//+------------------------------------------------------------------+
//| Fechamento / estatisticas / circuit breaker                       |
//+------------------------------------------------------------------+
void ManageOpenPosition()
  {
   if(g_activeTicket == 0) return;
   if(PositionSelectByTicket(g_activeTicket)) return;

   double net = 0.0;
   if(HistorySelectByPosition(g_activeTicket))
     {
      int deals = HistoryDealsTotal();
      for(int i = 0; i < deals; i++)
        {
         ulong d = HistoryDealGetTicket(i);
         net += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP) +
                HistoryDealGetDouble(d, DEAL_COMMISSION);
        }
     }
   g_totalTrades++;
   bool win = (net > 0.0);
   if(win)
     {
      g_totalWins++;
      g_consecLosses = 0;
     }
   else
     {
      g_consecLosses++;
      if(InpMaxConsecLosses > 0 && g_consecLosses >= InpMaxConsecLosses)
        {
         g_pauseUntil   = TimeCurrent() + (datetime)cfg.pauseMin * 60;
         g_consecLosses = 0;
         PrintFormat("CIRCUIT BREAKER: %d perdas seguidas. Pausa ate %s.",
                     InpMaxConsecLosses, TimeToString(g_pauseUntil, TIME_DATE | TIME_MINUTES));
        }
     }
   g_totalProfit += net;
   g_activeTicket = 0;
   g_peakPrice    = 0.0;
   double rate = (g_totalTrades > 0) ? 100.0 * g_totalWins / g_totalTrades : 0.0;
   PrintFormat("Fechada %s %.2f | total: %d ops, %.1f%% acerto, %+.2f acumulado",
               win ? "LUCRO" : "PERDA", net, g_totalTrades, rate, g_totalProfit);
  }

void CloseAll()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == (long)InpMagicNumber)
         trade.PositionClose(t);
     }
  }

//+------------------------------------------------------------------+
//| Protecao da posicao: emergencia, recuo, BE, trailing, tempo       |
//+------------------------------------------------------------------+
void ManageProtection()
  {
   if(g_activeTicket == 0) return;
   if(!PositionSelectByTicket(g_activeTicket)) return;

   double atr = GetATR();
   if(atr <= 0.0) return;

   bool   buy   = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
   double open  = PositionGetDouble(POSITION_PRICE_OPEN);
   double curSL = PositionGetDouble(POSITION_SL);
   double curTP = PositionGetDouble(POSITION_TP);
   double bid   = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask   = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double cur   = buy ? bid : ask;
   double move  = buy ? (cur - open) : (open - cur);
   datetime now    = TimeCurrent();
   datetime opened = (datetime)PositionGetInteger(POSITION_TIME);

   //--- 1) backstop de emergencia
   double equity  = AccountInfoDouble(ACCOUNT_EQUITY);
   double floatPL = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   if(InpEmergencyDDPercent > 0.0 && equity > 0.0 && floatPL <= -InpEmergencyDDPercent / 100.0 * equity)
     {
      if(now != g_lastCloseTry)
        {
         g_lastCloseTry = now;
         if(trade.PositionClose(g_activeTicket))
           {
            g_status = "EMERGENCIA - FECHADA";
            PrintFormat("EMERGENCIA: P/L flutuante %.2f passou do teto de %.1f%% do equity. Fechando.",
                        floatPL, InpEmergencyDDPercent);
           }
        }
      return;
     }

   //--- 2) pico de movimento favoravel
   if(g_peakPrice == 0.0) g_peakPrice = cur;
   if(buy  && cur > g_peakPrice) g_peakPrice = cur;
   if(!buy && cur < g_peakPrice) g_peakPrice = cur;
   double peakMove = buy ? (g_peakPrice - open) : (open - g_peakPrice);

   //--- 3) recuo do pico
   if(InpRetreatATR > 0.0 && peakMove >= InpTrailStartATR * atr &&
      (peakMove - move) >= InpRetreatATR * atr)
     {
      if(now != g_lastCloseTry)
        {
         g_lastCloseTry = now;
         if(trade.PositionClose(g_activeTicket))
            g_status = "RECUO - FECHADA";
        }
      return;
     }

   //--- 4) candidatos a SL: break-even, trailing e saida por tempo
   double candidate = curSL;
   bool   protect   = false;
   if(InpUseBreakEven && move >= InpBEStartATR * atr)
     {
      double off = MathMax(InpBEOffsetATR * atr, 1.1 * (ask - bid));
      double be  = buy ? open + off : open - off;
      candidate  = (candidate == 0.0) ? be : (buy ? MathMax(candidate, be) : MathMin(candidate, be));
      protect    = true;
     }
   if(InpUseTrailingStop && move >= InpTrailStartATR * atr)
     {
      double tr = buy ? cur - InpTrailDistanceATR * atr : cur + InpTrailDistanceATR * atr;
      candidate = (candidate == 0.0) ? tr : (buy ? MathMax(candidate, tr) : MathMin(candidate, tr));
      protect   = true;
     }
   bool holdExit = (cfg.maxHoldSec > 0 && now - opened >= cfg.maxHoldSec);
   if(holdExit)
     {
      double he = buy ? cur - InpHoldExitATR * atr : cur + InpHoldExitATR * atr;
      candidate = (candidate == 0.0) ? he : (buy ? MathMax(candidate, he) : MathMin(candidate, he));
      protect   = true;
     }
   if(!protect) { g_status = "EM POSICAO"; return; }

   double minD  = GetMinStopDistance();
   candidate    = buy ? MathMin(candidate, cur - minD) : MathMax(candidate, cur + minD);
   candidate    = NormalizePrice(candidate);
   if(candidate <= 0.0) return;

   double step   = MathMax(InpTrailStepATR * atr, SymbolInfoDouble(_Symbol, SYMBOL_POINT));
   bool improves = (curSL == 0.0) || (buy ? candidate > curSL + step : candidate < curSL - step);
   if(!improves) { g_status = holdExit ? "TEMPO ESGOTADO" : "EM POSICAO"; return; }

   if(InpTrailOnlyProfit && !holdExit && (buy ? candidate <= open : candidate >= open))
     { g_status = holdExit ? "TEMPO ESGOTADO" : "EM POSICAO"; return; }

   if(trade.PositionModify(g_activeTicket, candidate, curTP))
     {
      g_status = holdExit ? "TEMPO ESGOTADO (SL apertado)" :
                 (move >= InpTrailStartATR * atr ? "TRAILING" : "BREAK-EVEN");
     }
  }

//+------------------------------------------------------------------+
//| Entrada: tudo precisa passar por TODOS os portoes                 |
//+------------------------------------------------------------------+
void TryEnter()
  {
   g_status = "AGUARDANDO";
   if(g_paused)                                         { g_status = "PAUSADO"; return; }
   if(!CanTradeNow())                                   { g_status = "SEM PERMISSAO"; return; }
   if(TimeCurrent() < g_pauseUntil)                     { g_status = "PAUSA PERDAS ATE " + TimeToString(g_pauseUntil, TIME_MINUTES); return; }
   if(!InSession())                                     { g_status = "FORA DA SESSAO"; return; }
   if(g_tradesToday >= cfg.maxTradesDay)                { g_status = "MAX TRADES/DIA"; return; }
   if(CurrentDDPercent() >= InpMaxEquityDDPercent)      { g_status = "DD MAXIMO"; return; }

   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(InpDailyLossLimitPercent > 0.0 && g_dayStartEquity > 0.0 &&
      eq <= g_dayStartEquity * (1.0 - InpDailyLossLimitPercent / 100.0))
      { g_status = "LIMITE DIARIO"; return; }
   if(InpDailyProfitLockPercent > 0.0 && g_dayStartEquity > 0.0 &&
      eq >= g_dayStartEquity * (1.0 + InpDailyProfitLockPercent / 100.0))
      { g_status = "LUCRO DO DIA TRAVADO"; return; }

   if(TimeCurrent() - g_lastEntryTime < g_p.cooldown)   { g_status = "COOLDOWN"; return; }
   if(ArraySize(g_tickPrice) < 2) return;

   //--- posicao de outro sistema no mesmo simbolo? (no netting mesclaria)
   if(FindMyPosition() == 0 && HaveForeignPosition())
      { g_status = "POSICAO DE OUTRO SISTEMA"; return; }

   double move = g_tickPrice[ArraySize(g_tickPrice) - 1] - g_tickPrice[0];
   double z = 0.0;
   g_zValid = GetBurstZScore(move, z);
   if(!g_zValid)
     {
      g_status = StringFormat("AQUECENDO %d/%d", ArraySize(g_burstReturns), InpMinZSamples);
      return;
     }
   g_lastZ = z;
   if(MathAbs(z) < g_p.z) return;

   double atr = GetATR();
   if(atr <= 0.0) return;

   //--- rajada precisa ter corpo
   if(InpMinMoveATRMult > 0.0 && MathAbs(move) < InpMinMoveATRMult * atr)
      { g_status = "MOVIMENTO FRACO"; return; }

   //--- filtros de spread em cadeia
   double spread = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double point  = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(spread <= 0.0 || point <= 0.0)                    { g_status = "SPREAD INVALIDO"; return; }
   if(cfg.maxSpreadPts > 0.0 && spread / point > cfg.maxSpreadPts)
      { g_status = "SPREAD ALTO (ABS)"; return; }
   if(InpSpreadSpikeMult > 0.0 && AvgSpread() > 0.0 && spread > AvgSpread() * InpSpreadSpikeMult)
      { g_status = "SPREAD EM PICO"; return; }
   if(spread > g_p.maxSpreadATR * atr)                  { g_status = "SPREAD > ATR"; return; }

   bool up      = z > 0.0;
   bool wantBuy = InpModeIsMomentum ? up : !up;

   //--- [LIVE-PARITY] No testador o stops level e 0 e o spread e o do
   //    historico. No ao vivo o SL curto e engolido pelo spread real
   //    (ouro M1: ATR 0.2 x 0.60 = 12 pts contra spread de 30-60 pts) e a
   //    posicao morre no tick seguinte. Piso: SL >= spread x InpMinSLSpreadMult.
   double minStop = GetMinStopDistance() * 1.5;
   double slPad   = MathMax(spread * InpMinSLSpreadMult, minStop);
   double tpDist  = MathMax(MathMax(g_p.tp * atr, minStop), spread * g_p.ratio);
   double slDist  = MathMax(g_p.sl * atr, slPad);
   if(tpDist < spread * g_p.ratio)                      { g_status = "TP MENOR QUE CUSTO"; return; }
   if(tpDist <= slDist)                                 { g_status = "RR INVERTIDO PELO SPREAD"; return; }

   double vpp   = ValuePerPoint();
   double slPts = slDist / point;
   if(vpp <= 0.0 || slPts <= 0.0) return;

   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double lot     = 0.0;

   if(InpLotMode == LOT_FIXED)
     {
      //--- lote escolhido a mao: respeita minimo/maximo/step do simbolo
      lot = NormalizeLot(g_lotFixed > 0.0 ? g_lotFixed : InpFixedLot);
      if(lot <= 0.0)
        {
         double ml = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
         if(!InpAllowMinLotFallback || ml <= 0.0)     { g_status = "LOTE FIXO INVALIDO"; return; }
         PrintFormat("Lote fixo %.2f abaixo do minimo do simbolo (%.2f) - usando o minimo.",
                     g_lotFixed, ml);
         lot = ml;
        }
      //--- trava: o lote fixo tambem tem teto de risco no SL
      if(InpFixedLotMaxRiskPercent > 0.0 && balance > 0.0)
        {
         double fixedRisk = lot * slPts * vpp;
         if(fixedRisk > balance * InpFixedLotMaxRiskPercent / 100.0)
           {
            g_status = "LOTE FIXO ARRISCA DEMAIS";
            PrintFormat("Lote fixo %.2f arrisca %.2f (%.2f%% do saldo) > teto %.2f%%.",
                        lot, fixedRisk, fixedRisk / balance * 100.0, InpFixedLotMaxRiskPercent);
            return;
           }
        }
     }
   else
     {
      //--- lote pelo risco % do saldo
      double riskAmount = balance * g_p.risk / 100.0;
      lot = NormalizeLot(riskAmount / (slPts * vpp));
      if(lot <= 0.0)
        {
         //--- conta pequena: usa o lote minimo desde que o risco caiba no teto
         double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
         if(!InpAllowMinLotFallback || minLot <= 0.0) { g_status = "LOTE INVALIDO"; return; }
         if(minLot * slPts * vpp > balance * InpMinLotMaxRiskPercent / 100.0)
            { g_status = "LOTE MINIMO ARRISCA DEMAIS"; return; }
         lot = minLot;
        }
     }

   //--- [TRAVA] teto absoluto de lote: vale para RISCO e para LOTE FIXO
   if(InpMaxLot > 0.0 && lot > InpMaxLot) lot = NormalizeLot(InpMaxLot);

   //--- [TRAVA] o lote final nunca arrisca mais que o teto em dinheiro
   if(lot > 0.0 && balance > 0.0)
     {
      double realRisk = lot * slPts * vpp;
      double allowed  = balance * g_p.risk / 100.0;
      if(InpMaxRiskMoney > 0.0 && InpMaxRiskMoney < allowed) allowed = InpMaxRiskMoney;
      if(realRisk > allowed * 1.02)
        {
         g_status = "LOTE ARRISCA DEMAIS";
         PrintFormat("Lote %.2f arrisca %.2f > teto %.2f - entrada bloqueada.", lot, realRisk, allowed);
         return;
        }
     }
   g_lastLot = lot;

   //--- margem: a nova posicao nao pode passar de % da margem livre
   double margin = 0.0;
   double refPrice = wantBuy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(OrderCalcMargin(wantBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, lot, refPrice, margin))
      if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE) * InpMaxMarginUsePercent / 100.0)
         { g_status = "MARGEM INSUFICIENTE"; return; }

   bool sent = wantBuy ? trade.Buy(lot, _Symbol, 0.0, 0.0, 0.0, "PulseStrike")
                       : trade.Sell(lot, _Symbol, 0.0, 0.0, 0.0, "PulseStrike");
   if(!sent)
     {
      PrintFormat("Ordem falhou: %d %s", trade.ResultRetcode(), trade.ResultRetcodeDescription());
      g_status = "ERRO DE ENTRADA";
      return;
     }

   ulong tk = FindMyPosition();
   if(tk == 0 || !PositionSelectByTicket(tk))
     {
      Print("Ordem enviada, posicao nao encontrada.");
      g_status = "POSICAO NAO ENCONTRADA";
      return;
     }

   double open = PositionGetDouble(POSITION_PRICE_OPEN);
   double sl   = NormalizePrice(wantBuy ? open - slDist : open + slDist);
   double tp   = InpTrailNoTP ? 0.0 : NormalizePrice(wantBuy ? open + tpDist : open - tpDist);

   bool protOk = trade.PositionModify(tk, sl, tp);
   //--- [LIVE-PARITY] No testador PositionModify praticamente nunca falha; no
   //    ao vivo falha por stops level, freeze level e spread em movimento, e a
   //    versao antiga FECHAVA a posicao na hora (prejuizo garantido). Agora
   //    tenta 3 vezes recalculando com o preco e o spread ATUAIS.
   for(int tent = 1; tent < 3 && !protOk; tent++)
     {
      PrintFormat("SL/TP recusado (%d %s) - tentativa %d.",
                  trade.ResultRetcode(), trade.ResultRetcodeDescription(), tent + 1);
      Sleep(200);
      if(!PositionSelectByTicket(tk)) break;
      double openNow   = PositionGetDouble(POSITION_PRICE_OPEN);
      double spreadNow = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double needDist  = MathMax(GetMinStopDistance() * 1.2, spreadNow * InpMinSLSpreadMult);
      sl = NormalizePrice(wantBuy ? openNow - needDist : openNow + needDist);
      tp = InpTrailNoTP ? 0.0 : NormalizePrice(wantBuy ? openNow + tpDist : openNow - tpDist);
      protOk = trade.PositionModify(tk, sl, tp);
     }
   if(!protOk)
     {
      PrintFormat("Falha ao anexar SL/TP (%d %s) - fechando por seguranca.",
                  trade.ResultRetcode(), trade.ResultRetcodeDescription());
      if(!trade.PositionClose(tk)) Print("ALERTA: nao consegui fechar a posicao desprotegida!");
      g_status = "FALHA DE PROTECAO";
      return;
     }

   g_activeTicket  = tk;
   g_peakPrice     = open;
   g_lastEntryTime = TimeCurrent();
   g_tradesToday++;
   g_status = "EM POSICAO";
   PrintFormat("Entrada %s (%s) lote %.2f SL %s TP %s z=%.2f",
               wantBuy ? "BUY" : "SELL", InpModeIsMomentum ? "momentum" : "reversao",
               lot, DoubleToString(sl, _Digits), DoubleToString(tp, _Digits), z);
  }

//+------------------------------------------------------------------+
//| PAINEL                                                            |
//+------------------------------------------------------------------+
#define ROWS 17
string g_captions[ROWS] =
  {"Ativo","Classe / Preset","Status","Saldo","Equity","P/L flutuante","P/L do dia",
   "DD atual / maximo","DD do dia","Trades hoje","Perdas seguidas / pausa",
   "Winrate","Spread pts | ATR-rel | media","Z-score (alvo)","Resultado acum.","Protecoes",
   "Lote (modo / ultimo)"};

void MakeRect(string n, int x, int y, int w, int h, color bg, color br)
  {
   string o = PFX + n;
   if(ObjectFind(0, o) < 0) ObjectCreate(0, o, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, o, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, o, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, o, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, o, OBJPROP_COLOR, br);
   ObjectSetInteger(0, o, OBJPROP_BACK, false);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, o, OBJPROP_HIDDEN, true);
  }

void MakeLabel(string n, int x, int y, string txt, color c, int sz = 9, string font = "Consolas")
  {
   string o = PFX + n;
   if(ObjectFind(0, o) < 0) ObjectCreate(0, o, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetString(0, o, OBJPROP_FONT, font);
   ObjectSetInteger(0, o, OBJPROP_FONTSIZE, sz);
   ObjectSetInteger(0, o, OBJPROP_COLOR, c);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, o, OBJPROP_HIDDEN, true);
  }

void MakeButton(string n, int x, int y, int w, int h, string txt, color bg)
  {
   string o = PFX + n;
   if(ObjectFind(0, o) < 0) ObjectCreate(0, o, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, o, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, o, OBJPROP_YSIZE, h);
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetString(0, o, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, o, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, o, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, o, OBJPROP_BORDER_COLOR, C'60,70,90');
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, o, OBJPROP_HIDDEN, true);
  }

void SetVal(int i, string txt, color c)
  {
   string o = PFX + "v" + IntegerToString(i);
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, o, OBJPROP_COLOR, c);
  }

void BuildPanel()
  {
   if(!InpShowPanel) return;
   int x = InpPanelX, y = InpPanelY, w = 360, rh = 17;
   int h = 44 + ROWS * rh + 44 + 34;

   MakeRect("bg", x, y, w, h, C'12,16,26', C'0,200,220');
   MakeRect("hd", x, y, w, 30, C'0,60,80', C'0,200,220');
   MakeLabel("title", x + 10, y + 7, "PULSE STRIKER v3.20 // CONCURSO", clrAqua, 10, "Consolas");

   for(int i = 0; i < ROWS; i++)
     {
      int ry = y + 38 + i * rh;
      MakeLabel("c" + IntegerToString(i), x + 10, ry, g_captions[i], C'140,150,170', 8);
      MakeLabel("v" + IntegerToString(i), x + 165, ry, "-", clrWhite, 9);
     }
   int by = y + 44 + ROWS * rh;
   MakeButton("btnPause", x + 10,  by, 160, 26, "PAUSAR", C'90,60,0');
   MakeButton("btnClose", x + 180, by, 160, 26, "FECHAR TUDO", C'110,20,20');
   MakeButton("btnLotDn", x + 10,  by + 32, 105, 24, "LOTE -", C'20,60,90');
   MakeButton("btnLotUp", x + 125, by + 32, 105, 24, "LOTE +", C'20,90,60');
   MakeButton("btnLotOk", x + 240, by + 32, 100, 24, "LOTE FIXO", C'50,50,70');
  }

color StatusColor()
  {
   if(StringFind(g_status,"EMERGENCIA") >= 0 || StringFind(g_status,"FALHA") >= 0 ||
      StringFind(g_status,"ERRO") >= 0 || StringFind(g_status,"DD MAXIMO") >= 0 ||
      StringFind(g_status,"LIMITE DIARIO") >= 0 || StringFind(g_status,"ARRISCA") >= 0 ||
      StringFind(g_status,"LOTE") >= 0 || StringFind(g_status,"MARGEM") >= 0)
      return clrTomato;
   if(StringFind(g_status,"EM POSICAO") >= 0 || StringFind(g_status,"TRAILING") >= 0 ||
      StringFind(g_status,"BREAK-EVEN") >= 0)
      return clrAqua;
   if(StringFind(g_status,"PAUS") >= 0 || StringFind(g_status,"FORA") >= 0 ||
      StringFind(g_status,"COOLDOWN") >= 0 || StringFind(g_status,"AQUECENDO") >= 0 ||
      StringFind(g_status,"TRAVADO") >= 0 || StringFind(g_status,"MAX") >= 0 ||
      StringFind(g_status,"MODO") >= 0 || StringFind(g_status,"SPREAD") >= 0 ||
      StringFind(g_status,"PERMISSAO") >= 0 || StringFind(g_status,"OUTRO SISTEMA") >= 0)
      return clrGold;
   return clrSilver;
  }

void UpdatePanel()
  {
   if(!InpShowPanel) return;
   string cur = AccountInfoString(ACCOUNT_CURRENCY);
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double dd  = CurrentDDPercent();
   double dayPL = eq - g_dayStartEquity;
   double dayDD = (g_dayStartEquity > 0.0 && dayPL < 0.0) ? -dayPL / g_dayStartEquity * 100.0 : 0.0;

   double floating = 0.0;
   if(g_activeTicket != 0 && PositionSelectByTicket(g_activeTicket))
      floating = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);

   double atr       = GetATR();
   double bid       = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask       = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double spread    = ask - bid;
   double point     = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double spreadPts = (point > 0.0) ? spread / point : 0.0;
   double sprATR    = (atr > 0.0) ? spread / atr : 0.0;
   double avgPts    = (point > 0.0) ? AvgSpread() / point : 0.0;
   double wr        = (g_totalTrades > 0) ? 100.0 * g_totalWins / g_totalTrades : 0.0;

   SetVal(0,  _Symbol + "  " + EnumToString((ENUM_TIMEFRAMES)_Period) +
              "  (ATR " + EnumToString(InpATRTimeframe) + ")", clrWhite);
   SetVal(1,  ClassName(g_class) + (InpModeIsMomentum ? " | momentum" : " | reversao"), clrAqua);
   SetVal(2,  g_status, StatusColor());
   SetVal(3,  StringFormat("%.2f %s", bal, cur), clrWhite);
   SetVal(4,  StringFormat("%.2f %s", eq, cur), clrWhite);
   SetVal(5,  StringFormat("%+.2f", floating), floating >= 0 ? clrLime : clrTomato);
   SetVal(6,  StringFormat("%+.2f (%.2f%%)", dayPL, g_dayStartEquity > 0 ? dayPL / g_dayStartEquity * 100.0 : 0.0),
              dayPL >= 0 ? clrLime : clrTomato);
   SetVal(7,  StringFormat("%.2f%% / %.2f%%", dd, g_maxDDPercent), dd < 5 ? clrLime : (dd < 10 ? clrYellow : clrRed));
   SetVal(8,  StringFormat("%.2f%% (lim %.1f%%)", dayDD, InpDailyLossLimitPercent),
              dayDD < InpDailyLossLimitPercent ? clrWhite : clrRed);
   SetVal(9,  StringFormat("%d / %d", g_tradesToday, cfg.maxTradesDay), clrWhite);
   SetVal(10, StringFormat("%d/%d | %s", g_consecLosses, InpMaxConsecLosses,
              TimeCurrent() < g_pauseUntil ? TimeToString(g_pauseUntil, TIME_MINUTES) : "-"),
              g_consecLosses > 0 ? clrOrange : clrWhite);
   SetVal(11, StringFormat("%.1f%%  (%d/%d)", wr, g_totalWins, g_totalTrades),
              (g_totalTrades > 0 && wr < 33.0) ? clrTomato : clrWhite);
   SetVal(12, StringFormat("%.0f | %.3f (max %.2f) | %.0f", spreadPts, sprATR, g_p.maxSpreadATR, avgPts),
              sprATR <= g_p.maxSpreadATR ? clrLime : clrTomato);
   SetVal(13, g_zValid ? StringFormat("%+.2f  (%.1f)", g_lastZ, g_p.z) : StringFormat("--  (%.1f)", g_p.z),
              (g_zValid && MathAbs(g_lastZ) >= g_p.z) ? clrYellow : clrWhite);
   SetVal(14, StringFormat("%+.2f  (%d ops)", g_totalProfit, g_totalTrades), g_totalProfit >= 0 ? clrLime : clrTomato);
   SetVal(15, StringFormat("BE %s %.2f | Tr %.2f/%.2f | Tempo %ds | Emg %.1f%%",
              InpUseBreakEven ? "ON" : "OFF", InpBEStartATR, InpTrailStartATR, InpTrailDistanceATR,
              cfg.maxHoldSec, InpEmergencyDDPercent), clrSilver);
   SetVal(16, (InpLotMode == LOT_FIXED
               ? StringFormat("FIXO %.2f | ult %.2f", (g_lotFixed > 0.0 ? g_lotFixed : InpFixedLot), g_lastLot)
               : StringFormat("RISCO %.2f%% | ult %.2f", g_p.risk, g_lastLot)),
          InpLotMode == LOT_FIXED ? clrAqua : clrWhite);

   ObjectSetString(0, PFX + "btnPause", OBJPROP_TEXT, g_paused ? "RETOMAR" : "PAUSAR");
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
void AjustaLote(int dir)
  {
   if(InpLotMode != LOT_FIXED)
     {
      g_status = "MODO = RISCO (sem lote fixo)";
      return;
     }
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(step <= 0.0) step = 0.01;

   double base = (g_lotFixed > 0.0 ? g_lotFixed : InpFixedLot);
   double nl   = base + dir * step;
   nl = MathMin(maxL, MathMax(minL, nl));
   nl = NormalizeLot(nl);
   g_lotFixed = (nl > 0.0) ? nl : minL;
   g_status   = StringFormat("LOTE FIXO = %.2f", g_lotFixed);
  }

int OnInit()
  {
   //--- 1) cfg e preset ANTES de configurar o CTrade (slippage correto)
   LoadCfg();
   ApplyAssetProfile();
   if(InpAssetProfile == PROF_CUSTOM)
      g_class = (InpPreset == PRESET_AUTO) ? DetectClass() : InpPreset;
   else
      g_class = g_class_profile;
   ApplyPreset(g_class);

   //--- 2) CTrade com o cfg ja preenchido
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints((ulong)cfg.slippagePts);
   trade.SetTypeFillingBySymbol(_Symbol);

   //--- 3) lote
   g_lotFixed = InpFixedLot;
   if(InpLotMode == LOT_FIXED && InpFixedLot <= 0.0)
     {
      Print("LOTE FIXO invalido: InpFixedLot deve ser > 0.");
      return INIT_PARAMETERS_INCORRECT;
     }

   //--- 4) validacao de parametros
   if(g_p.window < 1 || g_p.z <= 1.0 || g_p.tp <= 0.0 || g_p.sl <= 0.0 ||
      g_p.maxSpreadATR <= 0.0 || g_p.ratio < 1.0 || g_p.cooldown < 0 ||
      g_p.risk <= 0.0 || g_p.risk > 10.0)
     {
      Print("Parametros invalidos: verifique o preset ou os valores MANUAL.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpStatsSampleCount < InpMinZSamples || InpMinZSamples < 10)
     {
      Print("Parametros invalidos: InpStatsSampleCount deve ser >= InpMinZSamples (>=10).");
      return INIT_PARAMETERS_INCORRECT;
     }

   g_atrHandle = iATR(_Symbol, InpATRTimeframe, InpVolATRPeriod);
   if(g_atrHandle == INVALID_HANDLE)
     {
      Print("Falha ao criar ATR.");
      return INIT_FAILED;
     }

   g_activeTicket   = FindMyPosition();
   g_peakEquity     = AccountInfoDouble(ACCOUNT_EQUITY);
   g_dayStartEquity = g_peakEquity;

   PrintFormat("PulseStrike v3.20 | %s | perfil=%s | classe=%s | janela=%ds z=%.2f TP=%.2fATR SL=%.2fATR risco=%.2f%%",
               _Symbol, ProfileName(InpAssetProfile), ClassName(g_class),
               g_p.window, g_p.z, g_p.tp, g_p.sl, g_p.risk);
   PrintFormat("Execucao: desvio=%d pts | magic=%s", cfg.slippagePts,
               IntegerToString((long)InpMagicNumber));
   PrintFormat("Lote: modo=%s | fixo=%.2f | simbolo min=%.2f step=%.2f max=%.2f | teto risco=%.2f%%",
               (InpLotMode == LOT_FIXED ? "FIXO" : "RISCO"), g_lotFixed,
               SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN),
               SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP),
               SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX),
               InpFixedLotMaxRiskPercent);
   PrintFormat("ATR: %s periodo %d | grafico atual %s (ignorado pelo motor)",
               EnumToString(InpATRTimeframe), InpVolATRPeriod,
               EnumToString((ENUM_TIMEFRAMES)_Period));
   if(HaveForeignPosition())
      Print("AVISO: existe posicao de OUTRO sistema neste simbolo. Entradas ficam bloqueadas.");

   BuildPanel();
   EventSetTimer(1);
   UpdatePanel();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(g_atrHandle != INVALID_HANDLE) IndicatorRelease(g_atrHandle);
   ObjectsDeleteAll(0, PFX);
   Comment("");
  }

void OnTimer()
  {
   UpdateDrawdown();
   UpdatePanel();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK) return;

   if(sparam == PFX + "btnPause")
     {
      g_paused = !g_paused;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      g_status = g_paused ? "PAUSADO" : "AGUARDANDO";
      UpdatePanel();
     }
   else if(sparam == PFX + "btnClose")
     {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      CloseAll();
      g_paused = true;
      g_status = "PAUSADO (tudo fechado)";
      UpdatePanel();
     }
   else if(sparam == PFX + "btnLotDn" || sparam == PFX + "btnLotUp")
     {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      AjustaLote((sparam == PFX + "btnLotUp") ? 1 : -1);
      UpdatePanel();
     }
   else if(sparam == PFX + "btnLotOk")
     {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      g_status = (InpLotMode == LOT_FIXED)
                 ? StringFormat("LOTE FIXO ATIVO = %.2f", (g_lotFixed > 0.0 ? g_lotFixed : InpFixedLot))
                 : "MODO = RISCO (mude InpLotMode p/ FIXO)";
      UpdatePanel();
     }
  }

void OnTick()
  {
   CheckDailyReset();
   UpdateDrawdown();
   RecordTick();
   UpdateBurstStats();

   ManageOpenPosition();
   ManageProtection();
   if(g_activeTicket == 0)
     {
      g_activeTicket = FindMyPosition();
      if(g_activeTicket == 0) TryEnter();
     }

   ulong ms = GetTickCount64();
   if(InpShowPanel && ms - g_lastDashMs >= 500)
     {
      UpdatePanel();
      g_lastDashMs = ms;
     }
  }
//+------------------------------------------------------------------+
