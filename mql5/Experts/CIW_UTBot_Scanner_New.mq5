//+------------------------------------------------------------------+
//|                                        CIW_UTBot_Scanner_New.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                            CIW_UTBot_Scanner.mq5 |
//|     Scanner multi-simbolo integrando UT Bot + AI_MA + Zonas S/R  |
//|     Alvo em dinheiro (ex.: $5) com lote fixo e trailing fractal  |
//+------------------------------------------------------------------+
#property copyright "CIW UT Bot Scanner"
#property link      "https://www.mql5.com"
#property version   "1.00"
#property description "Scanner semi-HFT: detecta o sinal do UT Bot (trailing ATR + Heikin Ashi),"
#property description "usa o AI_MA como stop, filtra por zonas de suporte/resistencia adaptativas"
#property description "e busca um alvo em dinheiro com lote fixo (mercado/limit/stop/stop-limit/OCO)."
#property description "Educacional: teste sempre em conta demo antes de qualquer uso real."

#include <Trade\Trade.mqh>

//+------------------------------------------------------------------+
//| Tipos                                                            |
//+------------------------------------------------------------------+
enum ENUM_ENTRY_TYPE
{
   ENTRY_MARKET = 0,          // Mercado na abertura do candle (semi-HFT / entrada seca)
   ENTRY_LIMIT = 1,           // Limit no extremo do candle sinal
   ENTRY_STOP = 2,            // Stop no rompimento do candle sinal
   ENTRY_STOP_LIMIT = 3,      // Stop-Limit no rompimento
   ENTRY_OCO_LIMIT_STOP = 4   // OCO: Limit + Stop no mesmo lado (o que tocar, cancela o outro)
};

enum ENUM_TRAIL_MODE
{
   TRAIL_FIXED = 0,     // Valor fixo (pontos)
   TRAIL_FRACTAL = 1,   // Media do movimento fractal
   TRAIL_ATR = 2        // ATR x multiplicador
};

enum ENUM_TARGET_MODE
{
   TARGET_CLOSE_AT_MONEY = 0,   // Fecha seco quando atingir o alvo
   TARGET_TRAIL_AFTER_MONEY = 1 // Arma o trailing no alvo e deixa correr (pode passar dos $5)
};

//+------------------------------------------------------------------+
//| Entradas                                                         |
//+------------------------------------------------------------------+
input group "=== Scanner ==="
input string          InpSymbols             = "";       // Simbolos (separados por virgula; vazio = grafico atual)
input ENUM_TIMEFRAMES InpTimeframe           = PERIOD_CURRENT; // Timeframe de analise
input int             InpTimerMs             = 250;      // Ciclo do scanner (ms)
input int             InpWarmupBars          = 400;      // Barras de aquecimento por simbolo
input long            InpMagic               = 861001;   // Magic number
input double          InpLots                = 0.01;     // Lote fixo
input int             InpSlippagePoints      = 20;       // Desvio maximo (pontos)
input int             InpMaxSpreadPoints     = 40;       // Spread maximo (pontos; 0 = sem filtro)

input group "=== UT Bot ==="
input int             InpATRPeriod           = 10;       // Periodo ATR
input double          InpATRMultiplier       = 1.5;      // Multiplicador ATR
input bool            InpUseHeikinAshi       = true;     // Usar Heikin Ashi

input group "=== Entrada ==="
input ENUM_ENTRY_TYPE InpEntryType           = ENTRY_MARKET; // Tipo de entrada
input int             InpBreakoutOffsetPoints  = 20;     // Stop/OCO: folga alem do candle sinal (pontos)
input int             InpStopLimitOffsetPoints = 10;     // Stop-Limit: preco limite apos gatilho (pontos)
input int             InpPendingExpiryBars   = 3;        // Expiracao de pendentes (barras fechadas)
input bool            InpFallbackToMarket    = true;     // Pendente sem espaco valido? entra a mercado

input group "=== Alvo e saida ==="
input double          InpTargetMoney         = 5.0;      // Alvo por operacao (moeda da conta)
input ENUM_TARGET_MODE InpTargetMode         = TARGET_TRAIL_AFTER_MONEY; // Modo de saida
input double          InpLockMoney           = 0.50;     // Lucro travado ao armar o trailing
input int             InpStopsFallbackPoints = 300;      // SL fallback se AI_MA invalido (pontos)
input bool            InpTrailAlways         = false;    // Trailing desde a entrada (antes do alvo)

input group "=== Trailing (step 3x) ==="
input ENUM_TRAIL_MODE InpTrailMode           = TRAIL_FRACTAL; // Base do trailing
input int             InpTrailFixedPoints    = 60;       // Base fixa (pontos)
input int             InpFractalSwings       = 6;        // Swings fractais na media
input double          InpTrailAtrMult        = 1.0;      // Multiplicador ATR (base ATR / fallback fractal)
input double          InpTrailStepFactor     = 3.0;      // Step = fator x base

input group "=== Stop pelo AI_MA ==="
input bool            InpUseAiMaStop         = true;     // Usar indicador AI_MA externo
input string          InpAlMaPath            = "Indicadores Novos\\AI_MA"; // Caminho (em MQL5\Indicators, sem .ex5)
input int             InpAlMaLength          = 12;       // Periodo do calculo interno (SMMA)
input double          InpAlMaGapAtr          = 0.10;     // Folga do stop em ATR

input group "=== Zonas S/R ==="
input bool            InpUseZoneFilter       = true;     // Filtrar entradas por zonas
input int             InpZoneLookback        = 600;      // Barras analisadas
input int             InpPivotDepth          = 3;        // Profundidade do pivo
input double          InpZoneWidthATR        = 0.18;     // Meia largura da zona (ATR)
input double          InpMergeDistanceATR    = 0.35;     // Distancia de fusao (ATR)
input int             InpReactionBars        = 8;        // Barras para medir rejeicao
input int             InpMinimumTouches      = 2;        // Toques minimos
input double          InpZoneMinScore        = 50.0;     // Score minimo para bloquear alvo
input bool            InpBlockInsideZone     = false;    // Bloquear entrada dentro de zona

input group "=== Alertas ==="
input bool            InpAlertPrint          = true;     // Print no journal
input bool            InpAlertPopup          = false;    // Janela de alerta
input bool            InpAlertPush           = false;    // Notificacao push

//+------------------------------------------------------------------+
//| Estruturas e variaveis globais                                   |
//+------------------------------------------------------------------+
#define MAX_ZONES_SIDE 8
#define MAX_SYMBOLS   16

struct SZone
{
   double   center;        // centro da zona
   double   half;          // meia largura
   double   rejectionSum;  // soma das rejeicoes
   int      touches;       // interacoes fundidas
   datetime newestTouch;
   datetime oldestTouch;
   double   score;         // 0..100
};

struct SSymbol
{
   string          name;
   ENUM_TIMEFRAMES tf;
   int             hATR;
   int             hAlma;      // INVALID_HANDLE = calculo interno
   int             hFract;
   datetime        lastBarTime;
   datetime        sigBarTime;
   int             sigDir;     // +1 compra / -1 venda / 0 nada
   double          sigLow;
   double          sigHigh;
   bool            sigTaken;
   int             trend;      // tendencia da ultima barra fechada
   double          trailBase;  // distancia base do trailing (preco)
   int             pendDir;
   datetime        pendingTime;
   ulong           pendTicket1; // limit (OCO) ou ordem unica
   ulong           pendTicket2; // stop (OCO)
   bool            trailArmed;
   int             nSup;
   int             nRes;
   SZone           sup[MAX_ZONES_SIDE];
   SZone           res[MAX_ZONES_SIDE];
   string          note;
};

SSymbol g_symbols[MAX_SYMBOLS];
int     g_count = 0;
CTrade  trade;

//+------------------------------------------------------------------+
//| Inicializacao                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   string list = InpSymbols;
   StringTrimLeft(list);
   StringTrimRight(list);

   string parts[];
   int n = 0;
   if(StringLen(list) > 0)
      n = StringSplit(list, ',', parts);
   else
   {
      ArrayResize(parts, 1);
      parts[0] = _Symbol;
      n = 1;
   }

   g_count = 0;
   for(int i = 0; i < n && g_count < MAX_SYMBOLS; i++)
   {
      string s = parts[i];
      StringTrimLeft(s);
      StringTrimRight(s);
      if(StringLen(s) == 0)
         continue;
      if(!SymbolSelect(s, true))
      {
         Print("Scanner: simbolo indisponivel no Market Watch: ", s);
         continue;
      }
      InitSymbol(g_symbols[g_count], s);
      g_count++;
   }

   if(g_count == 0)
   {
      Print("Scanner: nenhum simbolo valido encontrado.");
      return(INIT_FAILED);
   }

   trade.SetExpertMagicNumber((ulong)InpMagic);
   trade.SetDeviationInPoints((ulong)MathMax(0, InpSlippagePoints));
   trade.LogLevel(LOG_LEVEL_ERRORS);

   EventSetMillisecondTimer(MathMax(100, InpTimerMs));

   string msg = "Scanner iniciado | " + IntegerToString(g_count) + " simbolo(s) | "
              + "alvo " + DoubleToString(InpTargetMoney, 2) + " " + AccountInfoString(ACCOUNT_CURRENCY)
              + " | lote " + DoubleToString(InpLots, 2)
              + " | entrada " + EntryTypeText(InpEntryType);
   Notify(msg);
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Configura um simbolo do scanner                                  |
//+------------------------------------------------------------------+
void InitSymbol(SSymbol &s, const string name)
{
   s.name  = name;
   s.tf    = (InpTimeframe == PERIOD_CURRENT) ? (ENUM_TIMEFRAMES)Period() : InpTimeframe;
   s.hATR  = INVALID_HANDLE;
   s.hAlma = INVALID_HANDLE;
   s.hFract = INVALID_HANDLE;

   s.hATR = iATR(name, s.tf, InpATRPeriod);
   if(s.hATR == INVALID_HANDLE)
      Print("Scanner: falha ao criar ATR para ", name, " err=", GetLastError());

   s.hFract = iFractals(name, s.tf);
   if(s.hFract == INVALID_HANDLE)
      Print("Scanner: falha ao criar Fractals para ", name, " err=", GetLastError());

   if(InpUseAiMaStop && StringLen(InpAlMaPath) > 0)
   {
      s.hAlma = iCustom(name, s.tf, InpAlMaPath);
      if(s.hAlma == INVALID_HANDLE)
         Print("Scanner: AI_MA externo nao carregado (", InpAlMaPath, ") para ", name,
               " | usando SMMA(", InpAlMaLength, ") interno err=", GetLastError());
   }

   s.lastBarTime  = 0;
   s.sigBarTime   = 0;
   s.sigDir       = 0;
   s.sigLow       = 0;
   s.sigHigh      = 0;
   s.sigTaken     = true;
   s.trend        = 0;
   s.trailBase    = 0;
   s.pendDir      = 0;
   s.pendingTime  = 0;
   s.pendTicket1  = 0;
   s.pendTicket2  = 0;
   s.trailArmed   = false;
   s.nSup         = 0;
   s.nRes         = 0;
   s.note         = "aguardando dados";
}

//+------------------------------------------------------------------+
//| Deinicializacao                                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   Comment("");
   for(int i = 0; i < g_count; i++)
   {
      if(g_symbols[i].hATR != INVALID_HANDLE)   IndicatorRelease(g_symbols[i].hATR);
      if(g_symbols[i].hAlma != INVALID_HANDLE)  IndicatorRelease(g_symbols[i].hAlma);
      if(g_symbols[i].hFract != INVALID_HANDLE) IndicatorRelease(g_symbols[i].hFract);
   }
}

//+------------------------------------------------------------------+
//| Eventos                                                          |
//+------------------------------------------------------------------+
void OnTimer()
{
   ProcessAll();
}

void OnTick()
{
   ProcessAll();
}

void ProcessAll()
{
   for(int i = 0; i < g_count; i++)
      ProcessSymbol(g_symbols[i]);
   UpdateDashboard();
}

//+------------------------------------------------------------------+
//| Processa um simbolo: nova barra -> analisa; sempre -> gerencia    |
//+------------------------------------------------------------------+
void ProcessSymbol(SSymbol &st)
{
   datetime bt = iTime(st.name, st.tf, 0);
   if(bt <= 0)
   {
      st.note = "sem dados";
      return;
   }

   bool newBar = (bt != st.lastBarTime);
   if(newBar)
   {
      if(Analyze(st))
      {
         st.lastBarTime = bt;
         TryEntry(st);
      }
      else
         st.note = "dados insuficientes (tentando de novo)";
   }

   ManagePendings(st);
   ManagePosition(st);
}

//+------------------------------------------------------------------+
//| Analise completa do simbolo: sinal UT Bot, tendencia, trailing,  |
//| zonas S/R. Retorna false quando os dados ainda nao estao prontos |
//+------------------------------------------------------------------+
bool Analyze(SSymbol &st)
{
   string sym = st.name;

   int barsAvail = Bars(sym, st.tf);
   if(barsAvail < 100)
      return(false);
   int want = MathMin(InpWarmupBars, barsAvail);
   if(want < 100)
      return(false);

   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   int copied = CopyRates(sym, st.tf, 0, want, rates);
   if(copied < 100)
      return(false);

   double atr[];
   ArraySetAsSeries(atr, true);
   if(CopyBuffer(st.hATR, 0, 0, copied, atr) < copied)
      return(false);

   //--- fonte de preco do UT Bot (Heikin Ashi ou close normal)
   double src[];
   ArrayResize(src, copied);
   if(InpUseHeikinAshi)
   {
      //--- recursao do HA em ordem cronologica (do mais antigo ao mais novo)
      double haO = 0, haC = 0;
      for(int k = copied - 1; k >= 0; k--)
      {
         double hc = (rates[k].open + rates[k].high + rates[k].low + rates[k].close) / 4.0;
         double ho = (k == copied - 1) ? (rates[k].open + rates[k].close) / 2.0
                                       : (haO + haC) / 2.0;
         src[k] = hc;
         haO = ho;
         haC = hc;
      }
   }
   else
   {
      for(int k = 0; k < copied; k++)
         src[k] = rates[k].close;
   }

   //--- UT Bot: trailing stop recorrente sobre as barras FECHADAS
   //--- (mesma recursao do indicador: continuacao morosa, virada na cruz)
   int    trendCur = 0;
   int    sigDir   = 0;
   double stop1    = 0;
   double prevStop = src[copied - 1];   // semente: barra fechada mais antiga

   for(int sIdx = copied - 2; sIdx >= 1; sIdx--)
   {
      double loss = atr[sIdx] * InpATRMultiplier;
      double stopCur = prevStop;
      if(loss > 0)
      {
         bool bullCont = (src[sIdx] > prevStop && src[sIdx + 1] > prevStop);
         bool bearCont = (src[sIdx] < prevStop && src[sIdx + 1] < prevStop);
         if(bullCont)
         {
            stopCur = MathMax(prevStop, src[sIdx] - loss);
            trendCur = 1;
         }
         else if(bearCont)
         {
            stopCur = MathMin(prevStop, src[sIdx] + loss);
            trendCur = -1;
         }
         else if(src[sIdx] > prevStop)
         {
            stopCur = src[sIdx] - loss;
            trendCur = 1;
         }
         else
         {
            stopCur = src[sIdx] + loss;
            trendCur = -1;
         }
      }

      if(sIdx == 1)
      {
         stop1 = stopCur;
         //--- cruzamento do preco com a linha na ultima barra fechada
         bool crossUp   = (src[sIdx + 1] < prevStop && src[sIdx] > stopCur);
         bool crossDown = (src[sIdx + 1] > prevStop && src[sIdx] < stopCur);
         sigDir = crossUp ? 1 : (crossDown ? -1 : 0);
      }
      prevStop = stopCur;
   }

   st.trend = trendCur;

   //--- registro do sinal (somente barra recem-fechada)
   if(st.sigBarTime != rates[1].time)
   {
      st.sigBarTime = rates[1].time;
      st.sigDir     = sigDir;
      st.sigLow     = rates[1].low;
      st.sigHigh    = rates[1].high;
      st.sigTaken   = (sigDir == 0);
      if(sigDir != 0)
      {
         int dg = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
         st.note = (sigDir > 0) ? "Sinal COMPRA" : "Sinal VENDA";
         Notify(sym + " " + (sigDir > 0 ? "SINAL COMPRA" : "SINAL VENDA")
                + " @ " + DoubleToString(rates[1].close, dg)
                + " | UT stop " + DoubleToString(stop1, dg)
                + " | " + TimeToString(rates[1].time, TIME_DATE | TIME_MINUTES));
      }
      else
         st.note = "sem sinal (ultima fechada)";
   }

   //--- base do trailing (fixa / fractal / ATR)
   UpdateTrailBase(st, atr[1]);

   //--- zonas de suporte e resistencia adaptativas
   if(InpUseZoneFilter)
      BuildZones(st);

   return(true);
}

//+------------------------------------------------------------------+
//| Base do trailing: valor fixo, media fractal ou ATR               |
//+------------------------------------------------------------------+
void UpdateTrailBase(SSymbol &st, const double atrCur)
{
   double point = SymbolInfoDouble(st.name, SYMBOL_POINT);
   double base  = 0;

   if(InpTrailMode == TRAIL_FIXED)
      base = InpTrailFixedPoints * point;
   else if(InpTrailMode == TRAIL_ATR)
      base = atrCur * InpTrailAtrMult;
   else
   {
      base = FractalAverage(st);
      if(base <= 0)
         base = atrCur * InpTrailAtrMult;
   }
   st.trailBase = base;
}

//+------------------------------------------------------------------+
//| Media do movimento fractal (pivos consecutivos do iFractals)     |
//+------------------------------------------------------------------+
double FractalAverage(SSymbol &st)
{
   int W = 150;
   double up[], dn[];
   ArraySetAsSeries(up, true);
   ArraySetAsSeries(dn, true);
   int cu = CopyBuffer(st.hFract, 0, 0, W, up);
   int cd = CopyBuffer(st.hFract, 1, 0, W, dn);
   if(cu <= 0 || cd <= 0)
      return(0);

   //--- lista cronologica de pivos (mais antigo -> mais novo)
   double piv[];
   int np = 0;
   ArrayResize(piv, 0);
   for(int i = W - 1; i >= 0; i--)
   {
      double v = EMPTY_VALUE;
      if(i < cu && up[i] != EMPTY_VALUE && up[i] != 0)
         v = up[i];
      else if(i < cd && dn[i] != EMPTY_VALUE && dn[i] != 0)
         v = dn[i];
      if(v != EMPTY_VALUE)
      {
         ArrayResize(piv, np + 1);
         piv[np] = v;
         np++;
      }
   }
   if(np < 3)
      return(0);

   int swings = MathMin(InpFractalSwings, np - 1);
   double sum = 0;
   int used = 0;
   for(int k = np - 1; k >= np - swings; k--)
   {
      double d = MathAbs(piv[k] - piv[k - 1]);
      if(d > 0)
      {
         sum += d;
         used++;
      }
   }
   return (used > 0) ? sum / used : 0;
}

//+------------------------------------------------------------------+
//| Valor do AI_MA (buffer 0, barra fechada) ou SMMA interno         |
//+------------------------------------------------------------------+
double GetMaValue(SSymbol &st)
{
   if(st.hAlma != INVALID_HANDLE)
   {
      double b[];
      ArraySetAsSeries(b, true);
      if(CopyBuffer(st.hAlma, 0, 1, 1, b) == 1 && b[0] != EMPTY_VALUE && b[0] > 0)
         return(b[0]);
      return(0);
   }

   //--- fallback: SMMA/RMA sobre closes fechadas (padrao do AI_MA: SMMA 12)
   int W = MathMax(InpAlMaLength * 10, 120);
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int copied = CopyRates(st.name, st.tf, 1, W, r);
   if(copied < InpAlMaLength + 2)
      return(0);

   double v = r[copied - 1].close;   // mais antiga
   double a = 1.0 / MathMax(1, InpAlMaLength);
   for(int i = copied - 2; i >= 0; i--)
      v = v * (1.0 - a) + r[i].close * a;
   return(v);
}

//+------------------------------------------------------------------+
//| ATR da ultima barra fechada                                      |
//+------------------------------------------------------------------+
double GetAtrValue(SSymbol &st)
{
   double b[];
   ArraySetAsSeries(b, true);
   if(CopyBuffer(st.hATR, 0, 1, 1, b) == 1)
      return(b[0]);
   return(0);
}

//+------------------------------------------------------------------+
//| Zonas S/R adaptativas (porta do Adaptive Support Resistance)     |
//+------------------------------------------------------------------+
void BuildZones(SSymbol &st)
{
   int want = MathMax(100, InpZoneLookback);
   MqlRates rates[];
   int copied = CopyRates(st.name, st.tf, 1, want, rates);
   int minNeed = InpATRPeriod + InpPivotDepth * 2 + 10;
   if(copied < minNeed)
      return;

   ArraySetAsSeries(rates, false);   // cronologico: rates[0] = mais antiga
   double zpoint = SymbolInfoDouble(st.name, SYMBOL_POINT);

   double atr[];
   BuildLocalATR(rates, copied, atr);

   SZone zones[];
   int nz = 0;
   ArrayResize(zones, 0);

   int first = MathMax(InpATRPeriod, InpPivotDepth);
   int last  = copied - InpPivotDepth - 1;
   for(int i = first; i <= last; i++)
   {
      if(atr[i] <= 0)
         continue;
      if(IsPivotHigh(rates, i, InpPivotDepth))
         AddCandidate(zones, nz, rates[i].high, atr[i],
                      MeasureRejection(rates, copied, i, atr[i], true), rates[i].time, zpoint);
      if(IsPivotLow(rates, i, InpPivotDepth))
         AddCandidate(zones, nz, rates[i].low, atr[i],
                      MeasureRejection(rates, copied, i, atr[i], false), rates[i].time, zpoint);
   }
   if(nz == 0)
   {
      st.nSup = 0;
      st.nRes = 0;
      return;
   }

   //--- score (toques + rejeicao + recencia), igual ao indicador
   datetime newest = rates[copied - 1].time;
   double periodSec = MathMax(60, PeriodSeconds(st.tf));
   double lookback  = MathMax(1.0, (double)InpZoneLookback);
   for(int i = 0; i < nz; i++)
   {
      double ageBars = (double)(newest - zones[i].newestTouch) / periodSec;
      double recency = MathMax(0.0, 1.0 - ageBars / lookback);
      double avgRej  = zones[i].rejectionSum / MathMax(1, zones[i].touches);
      double ts = MathMin(1.0, zones[i].touches / 5.0);
      double rs = MathMin(1.0, avgRej / 3.0);
      zones[i].score = 100.0 * (0.45 * ts + 0.35 * rs + 0.20 * recency);
   }

   //--- separa por lado em relacao ao ultimo preco fechado e pega os melhores
   double cur = rates[copied - 1].close;
   int idxSup[], idxRes[];
   int nS = 0, nR = 0;
   ArrayResize(idxSup, 0);
   ArrayResize(idxRes, 0);
   for(int i = 0; i < nz; i++)
   {
      if(zones[i].touches < MathMax(1, InpMinimumTouches))
         continue;
      if(zones[i].center <= cur)
      {
         ArrayResize(idxSup, nS + 1);
         idxSup[nS] = i;
         nS++;
      }
      else
      {
         ArrayResize(idxRes, nR + 1);
         idxRes[nR] = i;
         nR++;
      }
   }
   SortIdxByScore(zones, idxSup);
   SortIdxByScore(zones, idxRes);

   st.nSup = 0;
   for(int k = 0; k < nS && st.nSup < MAX_ZONES_SIDE; k++)
   {
      st.sup[st.nSup] = zones[idxSup[k]];
      st.nSup++;
   }
   st.nRes = 0;
   for(int k = 0; k < nR && st.nRes < MAX_ZONES_SIDE; k++)
   {
      st.res[st.nRes] = zones[idxRes[k]];
      st.nRes++;
   }
}

//+------------------------------------------------------------------+
//| ATR local das zonas (media verdadeira suavizada)                 |
//+------------------------------------------------------------------+
void BuildLocalATR(const MqlRates &rates[], const int count, double &atr[])
{
   ArrayResize(atr, count);
   ArrayInitialize(atr, 0.0);

   double running = 0.0;
   for(int i = 1; i < count; i++)
   {
      double tr = MathMax(rates[i].high - rates[i].low,
                          MathMax(MathAbs(rates[i].high - rates[i - 1].close),
                                  MathAbs(rates[i].low - rates[i - 1].close)));
      if(i <= InpATRPeriod)
      {
         running += tr;
         if(i == InpATRPeriod)
            atr[i] = running / InpATRPeriod;
      }
      else
         atr[i] = (atr[i - 1] * (InpATRPeriod - 1) + tr) / InpATRPeriod;
   }
}

//+------------------------------------------------------------------+
//| Pivos confirmados                                                |
//+------------------------------------------------------------------+
bool IsPivotHigh(const MqlRates &rates[], const int index, const int depth)
{
   for(int off = 1; off <= depth; off++)
      if(rates[index].high <= rates[index - off].high ||
         rates[index].high <  rates[index + off].high)
         return(false);
   return(true);
}

bool IsPivotLow(const MqlRates &rates[], const int index, const int depth)
{
   for(int off = 1; off <= depth; off++)
      if(rates[index].low >= rates[index - off].low ||
         rates[index].low >  rates[index + off].low)
         return(false);
   return(true);
}

//+------------------------------------------------------------------+
//| Rejeicao medida apos o pivo (em ATR)                             |
//+------------------------------------------------------------------+
double MeasureRejection(const MqlRates &rates[], const int count,
                        const int index, const double atr, const bool atHigh)
{
   double extreme = atHigh ? rates[index].low : rates[index].high;
   int finish = MathMin(count - 1, index + MathMax(1, InpReactionBars));
   for(int i = index + 1; i <= finish; i++)
   {
      if(atHigh) extreme = MathMin(extreme, rates[i].low);
      else       extreme = MathMax(extreme, rates[i].high);
   }
   double move = atHigh ? (rates[index].high - extreme) : (extreme - rates[index].low);
   return MathMax(0.0, move / atr);
}

//+------------------------------------------------------------------+
//| Fusao de candidatos de zona                                      |
//+------------------------------------------------------------------+
void AddCandidate(SZone &zones[], int &nz, const double price, const double atr,
                  const double rejection, const datetime t, const double point)
{
   double cw = MathMax(point * 2.0, atr * InpZoneWidthATR);
   double md = MathMax(cw, atr * InpMergeDistanceATR);

   int nearest = -1;
   double nd = DBL_MAX;
   for(int i = 0; i < nz; i++)
   {
      double d = MathAbs(price - zones[i].center);
      if(d <= MathMax(md, zones[i].half) && d < nd)
      {
         nearest = i;
         nd = d;
      }
   }

   if(nearest < 0)
   {
      ArrayResize(zones, nz + 1);
      zones[nz].center       = price;
      zones[nz].half         = cw;
      zones[nz].rejectionSum = rejection;
      zones[nz].touches      = 1;
      zones[nz].newestTouch  = t;
      zones[nz].oldestTouch  = t;
      zones[nz].score        = 0.0;
      nz++;
      return;
   }

   double w = (double)zones[nearest].touches;
   zones[nearest].center       = (zones[nearest].center * w + price) / (w + 1.0);
   zones[nearest].half         = MathMax(zones[nearest].half, cw);
   zones[nearest].rejectionSum += rejection;
   zones[nearest].touches++;
   if(t > zones[nearest].newestTouch) zones[nearest].newestTouch = t;
   if(t < zones[nearest].oldestTouch) zones[nearest].oldestTouch = t;
}

//+------------------------------------------------------------------+
//| Ordena indices por score (descendente)                           |
//+------------------------------------------------------------------+
void SortIdxByScore(const SZone &zones[], int &idx[])
{
   int n = ArraySize(idx);
   for(int i = 0; i < n - 1; i++)
      for(int j = i + 1; j < n; j++)
         if(zones[idx[j]].score > zones[idx[i]].score)
         {
            int tmp = idx[i];
            idx[i] = idx[j];
            idx[j] = tmp;
         }
}

//+------------------------------------------------------------------+
//| Filtro por zonas: entrada dentro de zona ou alvo bloqueado       |
//+------------------------------------------------------------------+
bool ZoneBlocks(SSymbol &st, const int dir, const double entryPrice,
                const double distTarget, string &reason)
{
   if(!InpUseZoneFilter)
      return(false);

   //--- 1) preco de entrada dentro de zona forte (opcional)
   if(InpBlockInsideZone)
   {
      for(int i = 0; i < st.nSup; i++)
         if(MathAbs(entryPrice - st.sup[i].center) <= st.sup[i].half &&
            st.sup[i].score >= InpZoneMinScore)
         {
            reason = "preco dentro de suporte forte";
            return(true);
         }
      for(int i = 0; i < st.nRes; i++)
         if(MathAbs(entryPrice - st.res[i].center) <= st.res[i].half &&
            st.res[i].score >= InpZoneMinScore)
         {
            reason = "preco dentro de resistencia forte";
            return(true);
         }
   }

   //--- 2) alvo inalcancavel antes de zona oposta forte
   if(dir > 0)
   {
      for(int i = 0; i < st.nRes; i++)
      {
         double z = st.res[i].center;
         if(z > entryPrice && (z - entryPrice) < distTarget &&
            st.res[i].score >= InpZoneMinScore)
         {
            reason = "resistencia forte antes do alvo";
            return(true);
         }
      }
   }
   else
   {
      for(int i = 0; i < st.nSup; i++)
      {
         double z = st.sup[i].center;
         if(z < entryPrice && (entryPrice - z) < distTarget &&
            st.sup[i].score >= InpZoneMinScore)
         {
            reason = "suporte forte antes do alvo";
            return(true);
         }
      }
   }
   return(false);
}

//+------------------------------------------------------------------+
//| Tenta entrada no sinal da barra recem-fechada (uma vez por sinal)|
//+------------------------------------------------------------------+
void TryEntry(SSymbol &st)
{
   if(st.sigTaken || st.sigDir == 0)
      return;
   st.sigTaken = true;

   if(!TradingAllowed())
   {
      st.note = "algo trading desativado";
      return;
   }

   string sym = st.name;
   double point = SymbolInfoDouble(sym, SYMBOL_POINT);
   double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
   double bid = SymbolInfoDouble(sym, SYMBOL_BID);
   if(ask <= 0 || bid <= 0)
   {
      st.note = "sem cotacao";
      return;
   }

   if(InpMaxSpreadPoints > 0 && (ask - bid) / point > InpMaxSpreadPoints)
   {
      st.note = "spread acima do limite";
      return;
   }
   if(HasPosition(sym))
   {
      st.note = "ja existe posicao";
      return;
   }
   if(HasPending(sym))
   {
      st.note = "pendente ativa";
      return;
   }

   double lots = NormalizeLots(sym, InpLots);
   if(lots <= 0)
   {
      st.note = "lote invalido";
      return;
   }

   double distTarget = MoneyToDistance(sym, InpTargetMoney, lots);
   if(distTarget <= 0)
   {
      st.note = "alvo invalido (tick value)";
      return;
   }

   double refPrice = (st.sigDir > 0) ? ask : bid;
   string reason = "";
   if(ZoneBlocks(st, st.sigDir, refPrice, distTarget, reason))
   {
      st.note = "bloqueado por zona: " + reason;
      return;
   }

   bool sent = false;
   if(InpEntryType == ENTRY_MARKET)
      sent = SendMarket(st, lots, distTarget);
   else if(InpEntryType == ENTRY_LIMIT)
      sent = SendLimitSide(st, lots, distTarget);
   else if(InpEntryType == ENTRY_STOP)
      sent = SendStopSide(st, lots, distTarget);
   else if(InpEntryType == ENTRY_STOP_LIMIT)
      sent = SendStopLimitSide(st, lots, distTarget);
   else // OCO: limit + stop no mesmo lado
   {
      bool okL = SendLimitSide(st, lots, distTarget);
      bool okS = SendStopSide(st, lots, distTarget);
      sent = okL || okS;
      if(!sent && InpFallbackToMarket)
         sent = SendMarket(st, lots, distTarget);
   }

   if(!sent && InpFallbackToMarket &&
      InpEntryType != ENTRY_MARKET && InpEntryType != ENTRY_OCO_LIMIT_STOP)
      sent = SendMarket(st, lots, distTarget);
}

//+------------------------------------------------------------------+
//| Entrada a mercado na abertura do candle                          |
//+------------------------------------------------------------------+
bool SendMarket(SSymbol &st, const double lots, const double distTarget)
{
   string sym = st.name;
   double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
   double bid = SymbolInfoDouble(sym, SYMBOL_BID);
   double refPrice = (st.sigDir > 0) ? ask : bid;

   if(!MarginOK(sym, st.sigDir, lots, refPrice))
   {
      st.note = "margem insuficiente";
      return(false);
   }

   double sl = ComputeSL(st, st.sigDir, refPrice);
   if(sl <= 0)
   {
      st.note = "SL invalido";
      return(false);
   }
   double tp = (InpTargetMode == TARGET_CLOSE_AT_MONEY)
               ? ((st.sigDir > 0) ? refPrice + distTarget : refPrice - distTarget)
               : 0.0;

   SetFillingFor(sym);
   bool ok = (st.sigDir > 0)
      ? trade.Buy(lots, sym, 0.0, sl, NormalizePrice(sym, tp), "UTB-SCAN")
      : trade.Sell(lots, sym, 0.0, sl, NormalizePrice(sym, tp), "UTB-SCAN");
   if(!ok)
   {
      st.note = "falha market ret=" + IntegerToString((int)trade.ResultRetcode());
      return(false);
   }

   st.trailArmed = false;
   st.note = (st.sigDir > 0) ? "COMPRA a mercado" : "VENDA a mercado";
   Notify(sym + " " + (st.sigDir > 0 ? "BUY" : "SELL") + " a mercado lote "
          + DoubleToString(lots, 2)
          + " @ " + Px(sym, refPrice)
          + " SL " + Px(sym, sl)
          + (tp > 0 ? " TP " + Px(sym, tp) : " (trailing apos alvo)"));
   return(true);
}

//+------------------------------------------------------------------+
//| Ordem LIMIT no extremo do candle sinal                           |
//+------------------------------------------------------------------+
bool SendLimitSide(SSymbol &st, const double lots, const double distTarget)
{
   string sym = st.name;
   double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
   double bid = SymbolInfoDouble(sym, SYMBOL_BID);
   double minDist = (double)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL)
                    * SymbolInfoDouble(sym, SYMBOL_POINT);

   double px = (st.sigDir > 0) ? st.sigLow : st.sigHigh;
   px = NormalizePrice(sym, px);
   bool can = (st.sigDir > 0) ? (ask - px >= minDist) : (px - bid >= minDist);
   if(!can)
   {
      st.note = "limit fora da distancia minima";
      return(false);
   }

   double sl = ComputeSL(st, st.sigDir, px);
   double tp = (InpTargetMode == TARGET_CLOSE_AT_MONEY)
               ? ((st.sigDir > 0) ? px + distTarget : px - distTarget)
               : 0.0;

   SetFillingFor(sym);
   bool ok = (st.sigDir > 0)
      ? trade.BuyLimit(lots, px, sym, sl, NormalizePrice(sym, tp), ORDER_TIME_GTC, 0, "UTB-SCAN")
      : trade.SellLimit(lots, px, sym, sl, NormalizePrice(sym, tp), ORDER_TIME_GTC, 0, "UTB-SCAN");
   if(!ok)
   {
      st.note = "falha limit ret=" + IntegerToString((int)trade.ResultRetcode());
      return(false);
   }

   st.pendTicket1 = trade.ResultOrder();
   st.pendDir = st.sigDir;
   st.pendingTime = TimeCurrent();
   st.note = "limit enviado @ " + Px(sym, px);
   Notify(sym + " " + (st.sigDir > 0 ? "BUY LIMIT" : "SELL LIMIT") + " @ " + Px(sym, px)
          + " SL " + Px(sym, sl) + (tp > 0 ? " TP " + Px(sym, tp) : ""));
   return(true);
}

//+------------------------------------------------------------------+
//| Ordem STOP no rompimento do candle sinal                         |
//+------------------------------------------------------------------+
bool SendStopSide(SSymbol &st, const double lots, const double distTarget)
{
   string sym = st.name;
   double point = SymbolInfoDouble(sym, SYMBOL_POINT);
   double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
   double bid = SymbolInfoDouble(sym, SYMBOL_BID);
   double minDist = (double)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL) * point;

   double off = InpBreakoutOffsetPoints * point;
   double px = (st.sigDir > 0) ? st.sigHigh + off : st.sigLow - off;
   px = NormalizePrice(sym, px);
   bool can = (st.sigDir > 0) ? (px - ask >= minDist) : (bid - px >= minDist);
   if(!can)
   {
      st.note = "stop fora da distancia minima";
      return(false);
   }

   double sl = ComputeSL(st, st.sigDir, px);
   double tp = (InpTargetMode == TARGET_CLOSE_AT_MONEY)
               ? ((st.sigDir > 0) ? px + distTarget : px - distTarget)
               : 0.0;

   SetFillingFor(sym);
   bool ok = (st.sigDir > 0)
      ? trade.BuyStop(lots, px, sym, sl, NormalizePrice(sym, tp), ORDER_TIME_GTC, 0, "UTB-SCAN")
      : trade.SellStop(lots, px, sym, sl, NormalizePrice(sym, tp), ORDER_TIME_GTC, 0, "UTB-SCAN");
   if(!ok)
   {
      st.note = "falha stop ret=" + IntegerToString((int)trade.ResultRetcode());
      return(false);
   }

   st.pendTicket2 = trade.ResultOrder();
   st.pendDir = st.sigDir;
   st.pendingTime = TimeCurrent();
   st.note = "stop enviado @ " + Px(sym, px);
   Notify(sym + " " + (st.sigDir > 0 ? "BUY STOP" : "SELL STOP") + " @ " + Px(sym, px)
          + " SL " + Px(sym, sl) + (tp > 0 ? " TP " + Px(sym, tp) : ""));
   return(true);
}

//+------------------------------------------------------------------+
//| Ordem STOP-LIMIT no rompimento do candle sinal                   |
//+------------------------------------------------------------------+
bool SendStopLimitSide(SSymbol &st, const double lots, const double distTarget)
{
   string sym = st.name;
   double point = SymbolInfoDouble(sym, SYMBOL_POINT);
   double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
   double bid = SymbolInfoDouble(sym, SYMBOL_BID);
   double minDist = (double)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL) * point;

   double off = InpBreakoutOffsetPoints * point;
   double trig = (st.sigDir > 0) ? st.sigHigh + off : st.sigLow - off;
   trig = NormalizePrice(sym, trig);
   double limPx = (st.sigDir > 0) ? trig + InpStopLimitOffsetPoints * point
                                  : trig - InpStopLimitOffsetPoints * point;
   limPx = NormalizePrice(sym, limPx);
   bool can = (st.sigDir > 0) ? (trig - ask >= minDist) : (bid - trig >= minDist);
   if(!can)
   {
      st.note = "stop-limit fora da distancia minima";
      return(false);
   }

   double sl = ComputeSL(st, st.sigDir, trig);
   double tp = (InpTargetMode == TARGET_CLOSE_AT_MONEY)
               ? ((st.sigDir > 0) ? trig + distTarget : trig - distTarget)
               : 0.0;

   // STOP-LIMIT via OrderSend direto: os metodos CTrade::BuyStopLimit/SellStopLimit
   // nao existem em builds antigos do Trade.mqh — envio manual e compativel com todos
   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);
   req.action       = TRADE_ACTION_PENDING;
   req.symbol       = sym;
   req.volume       = lots;
   req.type         = (st.sigDir > 0) ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT;
   req.price        = trig;    // gatilho do stop
   req.stoplimit    = limPx;   // preco limite apos o gatilho
   req.sl           = sl;
   req.tp           = NormalizePrice(sym, tp);
   req.magic        = (ulong)InpMagic;
   req.type_time    = ORDER_TIME_GTC;
   req.type_filling = FillingTypeFor(sym);
   req.deviation    = (ulong)MathMax(0, InpSlippagePoints);
   req.comment      = "UTB-SCAN";

   bool ok = OrderSend(req, res)
             && (res.retcode == TRADE_RETCODE_PLACED || res.retcode == TRADE_RETCODE_DONE);
   if(!ok)
   {
      st.note = "falha stop-limit ret=" + IntegerToString((int)res.retcode);
      return(false);
   }

   st.pendTicket1 = res.order;
   st.pendDir = st.sigDir;
   st.pendingTime = TimeCurrent();
   st.note = "stop-limit enviado @ " + Px(sym, trig);
   Notify(sym + " " + (st.sigDir > 0 ? "BUY STOP-LIMIT" : "SELL STOP-LIMIT")
          + " gatilho " + Px(sym, trig) + " limite " + Px(sym, limPx));
   return(true);
}

//+------------------------------------------------------------------+
//| Stop pelo AI_MA (linha + folga ATR) com fallback em pontos       |
//+------------------------------------------------------------------+
double ComputeSL(SSymbol &st, const int dir, const double refPrice)
{
   string sym = st.name;
   double point = SymbolInfoDouble(sym, SYMBOL_POINT);

   double ma = 0;
   if(InpUseAiMaStop)
      ma = GetMaValue(st);
   double atrCur = GetAtrValue(st);

   double sl = 0;
   bool ok = false;
   if(ma > 0 && atrCur > 0)
   {
      double gap = InpAlMaGapAtr * atrCur;
      sl = (dir > 0) ? ma - gap : ma + gap;
      ok = (dir > 0) ? (sl < refPrice) : (sl > refPrice);
   }
   if(!ok)
   {
      //--- fallback: distancia fixa em pontos
      sl = (dir > 0) ? refPrice - InpStopsFallbackPoints * point
                     : refPrice + InpStopsFallbackPoints * point;
   }

   double minDist = (double)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL) * point;
   if(dir > 0 && refPrice - sl < minDist + point) sl = refPrice - minDist - point;
   if(dir < 0 && sl - refPrice < minDist + point) sl = refPrice + minDist + point;
   return NormalizePrice(sym, sl);
}

//+------------------------------------------------------------------+
//| Gerencia posicao: fecha no alvo ou arma trailing e acompanha     |
//+------------------------------------------------------------------+
void ManagePosition(SSymbol &st)
{
   string sym = st.name;
   bool found = false;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != sym) continue;
      if((long)PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;
      found = true;

      long   ptype  = PositionGetInteger(POSITION_TYPE);
      double open   = PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL  = PositionGetDouble(POSITION_SL);
      double curTP  = PositionGetDouble(POSITION_TP);
      double vol    = PositionGetDouble(POSITION_VOLUME);
      double profit = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);

      //--- modo seco: fecha quando atingir o alvo em dinheiro
      if(InpTargetMode == TARGET_CLOSE_AT_MONEY)
      {
         if(profit >= InpTargetMoney)
         {
            SetFillingFor(sym);
            if(trade.PositionClose(ticket))
            {
               Notify(sym + " alvo atingido: " + DoubleToString(profit, 2)
                      + " (posicao fechada)");
               st.note = "alvo atingido";
            }
         }
         continue;
      }

      //--- modo runner: no alvo arma o trailing com lucro travado
      if(!st.trailArmed && profit >= InpTargetMoney)
      {
         double point = SymbolInfoDouble(sym, SYMBOL_POINT);
         double bid = SymbolInfoDouble(sym, SYMBOL_BID);
         double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
         double minDist = (double)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL) * point;
         double lockDist = MoneyToDistance(sym, InpLockMoney, vol);
         double newSL = (ptype == POSITION_TYPE_BUY) ? open + lockDist : open - lockDist;
         bool can = false;
         if(ptype == POSITION_TYPE_BUY)
         {
            newSL = MathMin(newSL, bid - minDist - point);
            can = (curSL == 0 || newSL > curSL);
         }
         else
         {
            newSL = MathMax(newSL, ask + minDist + point);
            can = (curSL == 0 || newSL < curSL);
         }
         if(can && trade.PositionModify(ticket, NormalizePrice(sym, newSL), curTP))
         {
            st.trailArmed = true;
            Notify(sym + " alvo atingido: trailing armado (lucro travado "
                   + DoubleToString(InpLockMoney, 2) + ")");
            st.note = "trailing armado";
         }
      }

      //--- trailing continuo: base = media fractal/ATR/fixo, step = 3x base
      if((st.trailArmed || InpTrailAlways) && st.trailBase > 0)
      {
         double point = SymbolInfoDouble(sym, SYMBOL_POINT);
         double bid = SymbolInfoDouble(sym, SYMBOL_BID);
         double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
         double minDist = (double)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL) * point;
         double freeze  = (double)SymbolInfoInteger(sym, SYMBOL_TRADE_FREEZE_LEVEL) * point;
         double base = st.trailBase;
         double step = base * InpTrailStepFactor;

         if(ptype == POSITION_TYPE_BUY)
         {
            double cand = bid - base;
            bool okDist = (bid - cand > minDist + point) && (bid - cand > freeze);
            bool okStep = (curSL == 0 || cand >= curSL + step - point * 0.01);
            if(okDist && okStep)
               trade.PositionModify(ticket, NormalizePrice(sym, cand), curTP);
         }
         else
         {
            double cand = ask + base;
            bool okDist = (cand - ask > minDist + point) && (cand - ask > freeze);
            bool okStep = (curSL == 0 || cand <= curSL - step + point * 0.01);
            if(okDist && okStep)
               trade.PositionModify(ticket, NormalizePrice(sym, cand), curTP);
         }
      }
   }

   if(!found && st.trailArmed)
      st.trailArmed = false;
}

//+------------------------------------------------------------------+
//| Gerencia pendentes: OCO e expiracao por barras                   |
//+------------------------------------------------------------------+
void ManagePendings(SSymbol &st)
{
   if(st.pendTicket1 == 0 && st.pendTicket2 == 0)
   {
      st.pendingTime = 0;
      return;
   }

   string sym = st.name;

   //--- valida existencia (executada, cancelada ou expirada pela corretora)
   if(st.pendTicket1 != 0 && !OrderSelect(st.pendTicket1)) st.pendTicket1 = 0;
   if(st.pendTicket2 != 0 && !OrderSelect(st.pendTicket2)) st.pendTicket2 = 0;
   if(st.pendTicket1 == 0 && st.pendTicket2 == 0)
   {
      st.pendingTime = 0;
      return;
   }

   //--- OCO: posicao aberta => cancela o restante
   if(HasPosition(sym))
   {
      DeletePending(st.pendTicket1);
      DeletePending(st.pendTicket2);
      st.pendTicket1 = 0;
      st.pendTicket2 = 0;
      st.pendingTime = 0;
      st.note = "entrada executada; pendencia restante cancelada";
      return;
   }

   //--- expiracao: N barras fechadas sem preencher
   if(st.pendingTime > 0 && InpPendingExpiryBars > 0)
   {
      double secs = (double)(TimeCurrent() - st.pendingTime);
      if(secs >= InpPendingExpiryBars * (double)PeriodSeconds(st.tf))
      {
         DeletePending(st.pendTicket1);
         DeletePending(st.pendTicket2);
         st.pendTicket1 = 0;
         st.pendTicket2 = 0;
         st.pendingTime = 0;
         st.note = "pendencias expiradas";
      }
   }
}

//+------------------------------------------------------------------+
//| Utilitarios de trading                                           |
//+------------------------------------------------------------------+
void DeletePending(const ulong ticket)
{
   if(ticket == 0)
      return;
   if(OrderSelect(ticket))
      trade.OrderDelete(ticket);
}

bool HasPosition(const string sym)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != sym) continue;
      if((long)PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;
      return(true);
   }
   return(false);
}

bool HasPending(const string sym)
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != sym) continue;
      if((long)OrderGetInteger(ORDER_MAGIC) != (long)InpMagic) continue;
      return(true);
   }
   return(false);
}

double PositionMoneyFor(const string sym)
{
   double total = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != sym) continue;
      if((long)PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;
      total += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
   return(total);
}

bool MarginOK(const string sym, const int dir, const double lots, const double price)
{
   double margin = 0;
   ENUM_ORDER_TYPE ot = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!OrderCalcMargin(ot, sym, lots, price, margin))
      return(false);
   return (margin <= AccountInfoDouble(ACCOUNT_MARGIN_FREE));
}

bool TradingAllowed()
{
   if(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) == 0) return(false);
   if(MQLInfoInteger(MQL_TRADE_ALLOWED) == 0) return(false);
   return(true);
}

ENUM_ORDER_TYPE_FILLING FillingTypeFor(const string sym)
{
   long modes = SymbolInfoInteger(sym, SYMBOL_FILLING_MODE);
   if((modes & SYMBOL_FILLING_FOK) != 0)
      return(ORDER_FILLING_FOK);
   if((modes & SYMBOL_FILLING_IOC) != 0)
      return(ORDER_FILLING_IOC);
   return(ORDER_FILLING_RETURN);
}

void SetFillingFor(const string sym)
{
   trade.SetTypeFilling(FillingTypeFor(sym));
}

//+------------------------------------------------------------------+
//| Conversoes e normalizacoes                                       |
//+------------------------------------------------------------------+
double MoneyToDistance(const string sym, const double money, const double lots)
{
   double tickSize = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   double tickVal  = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
   if(tickSize <= 0 || tickVal <= 0 || lots <= 0)
      return(0);
   double perUnit = lots * tickVal / tickSize;   // dinheiro por 1.0 de preco
   if(perUnit <= 0)
      return(0);
   double dist = money / perUnit;
   return MathRound(dist / tickSize) * tickSize;
}

double NormalizeLots(const string sym, double lots)
{
   double minL = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
   if(step <= 0)
      step = (minL > 0) ? minL : 0.01;
   lots = MathMax(minL, MathMin(maxL, lots));
   lots = MathFloor(lots / step + 0.0000001) * step;
   return(lots);
}

double NormalizePrice(const string sym, double price)
{
   double tick = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   if(tick > 0)
      price = MathRound(price / tick) * tick;
   int d = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   return NormalizeDouble(price, d);
}

string Px(const string sym, const double price)
{
   return DoubleToString(price, (int)SymbolInfoInteger(sym, SYMBOL_DIGITS));
}

//+------------------------------------------------------------------+
//| Painel e alertas                                                 |
//+------------------------------------------------------------------+
void UpdateDashboard()
{
   string txt = "=== CIW UT BOT SCANNER ===\n";
   txt += "Alvo: " + DoubleToString(InpTargetMoney, 2) + " " + AccountInfoString(ACCOUNT_CURRENCY)
        + " | Lote: " + DoubleToString(InpLots, 2)
        + " | Entrada: " + EntryTypeText(InpEntryType)
        + " | Saida: " + (InpTargetMode == TARGET_CLOSE_AT_MONEY ? "fecha no alvo" : "trailing apos alvo")
        + "\n";

   for(int i = 0; i < g_count; i++)
   {
      string sym = g_symbols[i].name;
      double bid = SymbolInfoDouble(sym, SYMBOL_BID);
      double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
      double point = SymbolInfoDouble(sym, SYMBOL_POINT);
      double spread = (point > 0 && ask > 0 && bid > 0) ? (ask - bid) / point : 0;
      string trendTxt = (g_symbols[i].trend > 0) ? "ALTA" : ((g_symbols[i].trend < 0) ? "BAIXA" : "--");
      string posTxt = "-";
      if(HasPosition(sym))
         posTxt = DoubleToString(PositionMoneyFor(sym), 2);
      string pendTxt = HasPending(sym) ? "P" : "-";
      txt += StringFormat("%s %s | tend %s | pos %s %s | spr %.0f | %s\n",
                          sym, TFText(g_symbols[i].tf), trendTxt, posTxt, pendTxt,
                          spread, g_symbols[i].note);
   }
   Comment(txt);
}

string EntryTypeText(const ENUM_ENTRY_TYPE t)
{
   switch(t)
   {
      case ENTRY_MARKET:         return "Mercado na abertura";
      case ENTRY_LIMIT:          return "Limit";
      case ENTRY_STOP:           return "Stop";
      case ENTRY_STOP_LIMIT:     return "Stop-Limit";
      case ENTRY_OCO_LIMIT_STOP: return "OCO Limit+Stop";
   }
   return "?";
}

string TFText(const ENUM_TIMEFRAMES tf)
{
   string s = EnumToString(tf);
   StringReplace(s, "PERIOD_", "");
   return(s);
}

void Notify(const string msg)
{
   if(InpAlertPrint) Print(msg);
   if(InpAlertPopup) Alert(msg);
   if(InpAlertPush)  SendNotification(msg);
}
//+------------------------------------------------------------------+
