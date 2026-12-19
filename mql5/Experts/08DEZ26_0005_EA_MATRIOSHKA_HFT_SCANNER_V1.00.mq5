//+------------------------------------------------------------------+
//|                                    EA_Matrioshka_HFT_Scanner.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                   EA_Matrioshka_HFT_Scanner.mq5  |
//|                                    Copyright 2026, Fabiano Pires |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Fabiano Pires"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
CTrade trade;

//+------------------------------------------------------------------+
//| Parâmetros de Entrada                                            |
//+------------------------------------------------------------------+
input group "=== 1. SCANNER MULTI-ATIVOS ==="
input string InpScannerSymbols    = "VOL_75,VOL_100,XAUUSD,BTCUSD,EURUSD"; // Lista de Ativos (separados por virgula)
input bool   InpAutoTradeScanner  = true;         // Operar automaticamente os sinais do Scanner?
input int    InpMaxConcurrentPos  = 2;            // Maximo de posicoes abertas simultaneas
input int    InpMaxSpreadPoints   = 5000;         // Spread maximo permitido (pontos)

input group "=== 2. MOTOR FRACTAL (M5 + M1 + 10S) & UT BOT ==="
input ENUM_TIMEFRAMES InpMacroTF  = PERIOD_M5;    // Camada Macro (Bussola)
input ENUM_TIMEFRAMES InpMicroTF  = PERIOD_M1;    // Camada Operacional (Gatilho)
input bool   InpUse10SecImpulse   = true;         // Exigir confirmacao dos ultimos 10 segundos (Ticks)?
input int    InpUT_ATRPeriod      = 10;           // UT Bot: Periodo ATR
input double InpUT_ATRMultiplier  = 1.5;          // UT Bot: Multiplicador ATR
input bool   InpUT_HeikinAshi     = true;         // UT Bot: Usar Heikin Ashi

input group "=== 3. FILTRO SUPORTE/RESISTENCIA & STOP AI_MA ==="
input bool   InpUseSRFilter       = true;         // Evitar compra perto de Resistencia / venda perto de Suporte?
input int    InpSR_Lookback       = 200;          // Velas para mapear Suporte/Resistencia
input int    InpAI_MAPeriod       = 12;           // Periodo AI_MA (SMMA) para Stop Loss
input double InpAI_MAGapATR       = 0.25;         // Folga extra do Stop alem da AI_MA (em x ATR)

input group "=== 4. META FINANCEIRA ($5) & TRAILING FRACTAL ==="
input double InpDefaultLot        = 0.01;         // Lote Padrao
input double InpTargetProfitUSD   = 5.00;         // Meta de Lucro por Operacao ($)
input bool   InpUseAutoFractalTS  = true;         // Calcular Trailing (1x) e Step (3x) pela media fractal?
input double InpFractalBaseMult   = 0.40;         // Base do movimento fractal (em x ATR M1)
input int    InpManualTrailPts    = 150;          // Trailing manual se AutoFractalTS = false (pontos)
input int    InpManualStepPts     = 450;          // Step manual (3x) se AutoFractalTS = false (pontos)

input group "=== 5. PAINEL E ORDENS MANUAIS ==="
input int    InpPendingDistPts    = 200;          // Distancia Ordem Pendente Manual (pontos)
input int    InpStopLimitOffPts   = 50;           // Offset Stop-Limit Manual (pontos)
input double InpDailyLossLimitUSD = 25.00;        // Trava de Perda Maxima no Dia ($)
input ulong  InpMagicNumber       = 202610;       // Numero Magico

//--- Estruturas
struct SymbolScanData
{
   string symbol;
   bool   valid;
   int    macroDir;      // +1 Alta M5, -1 Baixa M5
   int    utDir;         // +1 Compra UT, -1 Venda UT
   bool   utFlip;        // Virou agora
   int    sec10Dir;      // +1 Impulso 10s Alta, -1 Baixa
   bool   srClearBuy;    // Livre de resistencia proxima
   bool   srClearSell;   // Livre de suporte proximo
   double aiMaStop;      // Nivel SMMA 12
   double atrM1;         // ATR M1 (media fractal)
   string statusText;
};

SymbolScanData g_scanList[];
string   g_dayKey = "";
double   g_dayStartBalance = 0.0;

//--- Variáveis Dinâmicas do Painel
bool     g_autoEnabled   = true;
double   g_panelLot      = 0.01;
double   g_panelTarget   = 5.00;
int      g_panelTrailPts = 150;
int      g_panelStepPts  = 450;
int      g_panelPendDist = 200;

string   PFX = "MTR_HFT_";

//+------------------------------------------------------------------+
//| Inicialização                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   g_autoEnabled   = InpAutoTradeScanner;
   g_panelLot      = InpDefaultLot;
   g_panelTarget   = InpTargetProfitUSD;
   g_panelTrailPts = InpManualTrailPts;
   g_panelStepPts  = InpManualStepPts;
   g_panelPendDist = InpPendingDistPts;

   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(50);

   InicializarListaScanner();
   CriarPainel();

   // Timer rápido de 500ms para leitura Semi-HFT (candles de 10s e Trailing)
   EventSetMillisecondTimer(500);
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Deinicialização                                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, PFX);
}

//+------------------------------------------------------------------+
//| Timer Semi-HFT (Executa a cada 0.5 segundo)                      |
//+------------------------------------------------------------------+
void OnTimer()
{
   CheckDailyReset();

   // 1. Gerencia lucro de $5 e Trailing Fractal (1x / Step 3x) em tempo real
   GerenciarPosicoesAbertas();

   // 2. Verifica trava diária
   double dayPL = AccountInfoDouble(ACCOUNT_EQUITY) - g_dayStartBalance;
   if(g_dayStartBalance > 0 && dayPL <= -InpDailyLossLimitUSD)
   {
      AtualizarPainel("TRAVA DIARIA ATINGIDA ($" + DoubleToString(dayPL, 2) + ")");
      return;
   }

   // 3. Varre todos os ativos do Scanner
   ExecutarScannerMultiAtivos();

   // 4. Dispara entradas se Modo Auto estiver ligado
   if(g_autoEnabled && ContarPosicoesTotais() < InpMaxConcurrentPos)
   {
      AvaliarEntradasScanner();
   }

   AtualizarPainel(g_autoEnabled ? "SCANNER HFT ATIVO" : "MODO MANUAL (AUTO OFF)");
}

void OnTick()
{
   // O OnTimer já roda a cada 500ms em todos os ativos simultaneamente;
   // aqui garantimos resposta instantânea também no ativo do gráfico atual.
   GerenciarPosicoesAbertas();
}

//+------------------------------------------------------------------+
//| Inicializa Lista de Símbolos do Scanner                          |
//+------------------------------------------------------------------+
void InicializarListaScanner()
{
   string raw[];
   int count = StringSplit(InpScannerSymbols, ',', raw);
   ArrayResize(g_scanList, 0);

   for(int i = 0; i < count; i++)
   {
      string sym = raw[i];
      StringTrimLeft(sym);
      StringTrimRight(sym);
      if(sym == "") continue;

      if(SymbolSelect(sym, true))
      {
         int idx = ArraySize(g_scanList);
         ArrayResize(g_scanList, idx + 1);
         g_scanList[idx].symbol = sym;
         g_scanList[idx].valid  = true;
         g_scanList[idx].statusText = "Aguardando dados...";
      }
      else
      {
         Print("Ativo nao encontrado na corretora: ", sym);
      }
   }

   // Garante que o ativo do gráfico atual sempre esteja na lista
   bool foundCurrent = false;
   for(int i = 0; i < ArraySize(g_scanList); i++)
      if(g_scanList[i].symbol == _Symbol) foundCurrent = true;

   if(!foundCurrent)
   {
      int idx = ArraySize(g_scanList);
      ArrayResize(g_scanList, idx + 1);
      g_scanList[idx].symbol = _Symbol;
      g_scanList[idx].valid  = true;
   }
}

//+------------------------------------------------------------------+
//| Motor do Scanner: Analisa M5 + M1 + 10s + AI_MA + S/R            |
//+------------------------------------------------------------------+
void ExecutarScannerMultiAtivos()
{
   for(int i = 0; i < ArraySize(g_scanList); i++)
   {
      string sym = g_scanList[i].symbol;

      // A. Camada Macro (M5): Direção do candle atual/anterior
      double mOpen  = iOpen(sym, InpMacroTF, 0);
      double mClose = iClose(sym, InpMacroTF, 0);
      g_scanList[i].macroDir = (mClose >= mOpen) ? 1 : -1;

      // B. Camada Operacional (M1): UT Bot (Heikin Ashi + ATR)
      int utCurr = 0, utPrev = 0;
      double atrVal = 0;
      if(!CalcularUTBotSimbolo(sym, InpMicroTF, utCurr, utPrev, atrVal))
      {
         g_scanList[i].statusText = "Carregando historico...";
         continue;
      }
      g_scanList[i].utDir  = utCurr;
      g_scanList[i].utFlip = (utCurr != utPrev);
      g_scanList[i].atrM1  = atrVal;

      // C. Micro-Camada de 10 Segundos (Ticks recentes)
      g_scanList[i].sec10Dir = CalcularImpulso10Segundos(sym);

      // D. Stop Técnico na AI_MA (SMMA 12)
      g_scanList[i].aiMaStop = CalcularSMMA(sym, InpMicroTF, InpAI_MAPeriod, 1);

      // E. Filtro de Suporte e Resistência Adaptativa
      VerificarZonasSR(sym, atrVal, g_scanList[i].srClearBuy, g_scanList[i].srClearSell);

      // Monta status visual do ativo no Scanner
      string sMacro = (g_scanList[i].macroDir == 1) ? "M5:ALTA" : "M5:BAIXA";
      string sUT    = (g_scanList[i].utDir == 1)    ? "UT:COMPRA" : "UT:VENDA";
      string s10    = (g_scanList[i].sec10Dir == 1) ? "10s:+" : (g_scanList[i].sec10Dir == -1 ? "10s:-" : "10s:=");

      if(g_scanList[i].macroDir == 1 && g_scanList[i].utDir == 1 && (!InpUse10SecImpulse || g_scanList[i].sec10Dir == 1))
         g_scanList[i].statusText = ">>> GATILHO COMPRA (" + sMacro + " | " + sUT + " | " + s10 + ")";
      else if(g_scanList[i].macroDir == -1 && g_scanList[i].utDir == -1 && (!InpUse10SecImpulse || g_scanList[i].sec10Dir == -1))
         g_scanList[i].statusText = ">>> GATILHO VENDA (" + sMacro + " | " + sUT + " | " + s10 + ")";
      else
         g_scanList[i].statusText = sMacro + " | " + sUT + " | " + s10;
   }
}

//+------------------------------------------------------------------+
//| Avalia e Dispara Entradas do Scanner (Meta $5 + Stop AI_MA)      |
//+------------------------------------------------------------------+
void AvaliarEntradasScanner()
{
   for(int i = 0; i < ArraySize(g_scanList); i++)
   {
      if(ContarPosicoesTotais() >= InpMaxConcurrentPos) break;

      string sym = g_scanList[i].symbol;
      if(ContarPosicoesSimbolo(sym) > 0) continue; // Já tem ordem aberta neste ativo

      long spread = SymbolInfoInteger(sym, SYMBOL_SPREAD);
      if(spread > InpMaxSpreadPoints) continue;

      double atr = g_scanList[i].atrM1;
      double maStop = g_scanList[i].aiMaStop;
      if(atr <= 0 || maStop <= 0) continue;

      bool buyAlign  = (g_scanList[i].macroDir == 1 && g_scanList[i].utDir == 1);
      bool sellAlign = (g_scanList[i].macroDir == -1 && g_scanList[i].utDir == -1);

      if(InpUse10SecImpulse)
      {
         buyAlign  = buyAlign  && (g_scanList[i].sec10Dir == 1);
         sellAlign = sellAlign && (g_scanList[i].sec10Dir == -1);
      }

      if(InpUseSRFilter)
      {
         buyAlign  = buyAlign  && g_scanList[i].srClearBuy;
         sellAlign = sellAlign && g_scanList[i].srClearSell;
      }

      double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
      double bid = SymbolInfoDouble(sym, SYMBOL_BID);
      int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      double point = SymbolInfoDouble(sym, SYMBOL_POINT);
      double minStop = SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL) * point + (atr * 0.2);

      // Calcula distância exata para $5,00 (ou usa Trailing como alvo livre se Trailing ativo)
      double tpDistPrice = CalcularDistanciaParaMetaUSD(sym, g_panelLot, g_panelTarget);
      if(tpDistPrice < minStop) tpDistPrice = minStop * 1.5;

      if(buyAlign)
      {
         double sl = maStop - (atr * InpAI_MAGapATR);
         if(ask - sl < minStop) sl = ask - minStop;
         sl = NormalizeDouble(sl, digits);
         // Coloca TP um pouco acima da meta para permitir que o Trailing surfe além dos $5
         double tp = NormalizeDouble(ask + (tpDistPrice * 1.5), digits);

         if(trade.Buy(g_panelLot, sym, ask, sl, tp, "Matrioshka HFT BUY"))
            Print("SCANNER DISPAROU COMPRA em ", sym, " | Alvo: $", g_panelTarget);
      }
      else if(sellAlign)
      {
         double sl = maStop + (atr * InpAI_MAGapATR);
         if(sl - bid < minStop) sl = bid + minStop;
         sl = NormalizeDouble(sl, digits);
         double tp = NormalizeDouble(bid - (tpDistPrice * 1.5), digits);

         if(trade.Sell(g_panelLot, sym, bid, sl, tp, "Matrioshka HFT SELL"))
            Print("SCANNER DISPAROU VENDA em ", sym, " | Alvo: $", g_panelTarget);
      }
   }
}

//+------------------------------------------------------------------+
//| Gerencia Meta de $5 + Trailing Fractal (1x) com Step (3x)        |
//+------------------------------------------------------------------+
void GerenciarPosicoesAbertas()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;

      string sym       = PositionGetString(POSITION_SYMBOL);
      long   type      = PositionGetInteger(POSITION_TYPE);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL     = PositionGetDouble(POSITION_SL);
      double curTP     = PositionGetDouble(POSITION_TP);
      double profit    = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);

      double point   = SymbolInfoDouble(sym, SYMBOL_POINT);
      int    digits  = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      double minStop = SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL) * point;

      // Calcula Trailing (1x) e Step (3x) pela média fractal (ATR M1) ou manual
      double trailDist = g_panelTrailPts * point;
      double stepDist  = g_panelStepPts * point;

      if(InpUseAutoFractalTS)
      {
         double atr = ObterATRRapido(sym, InpMicroTF, InpUT_ATRPeriod);
         if(atr > 0)
         {
            trailDist = atr * InpFractalBaseMult;       // 1x movimento fractal
            stepDist  = trailDist * 3.0;                // Step 3x mais conforme sua regra!
         }
      }
      if(trailDist < minStop) trailDist = minStop + (5 * point);

      // Se atingiu a meta de $5,00: garante lucro ou deixa o Trailing surfar
      if(profit >= g_panelTarget)
      {
         // Se o Trailing automático estiver desligado, fecha seco nos $5,00!
         if(!InpUseAutoFractalTS && g_panelTrailPts <= 0)
         {
            trade.PositionClose(ticket);
            continue;
         }
      }

      // Aplica o Trailing Stop (1x) e Step (3x)
      if(type == POSITION_TYPE_BUY)
      {
         double bid = SymbolInfoDouble(sym, SYMBOL_BID);
         if(bid - openPrice >= trailDist)
         {
            double newSL = NormalizeDouble(bid - trailDist, digits);
            if(newSL > curSL + stepDist)
               trade.PositionModify(ticket, newSL, curTP);
         }
      }
      else if(type == POSITION_TYPE_SELL)
      {
         double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
         if(openPrice - ask >= trailDist)
         {
            double newSL = NormalizeDouble(ask + trailDist, digits);
            if(curSL == 0 || newSL < curSL - stepDist)
               trade.PositionModify(ticket, newSL, curTP);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Leitura dos Últimos 10 Segundos (Micro-Candles de Ticks)         |
//+------------------------------------------------------------------+
int CalcularImpulso10Segundos(string sym)
{
   MqlTick ticks[];
   ulong nowMs   = (ulong)TimeCurrent() * 1000;
   ulong startMs = nowMs - 10000; // Últimos 10 segundos exatos

   int copied = CopyTicksRange(sym, ticks, COPY_TICKS_INFO, startMs, nowMs);
   if(copied < 2)
   {
      // Fallback para o candle M1 atual se o corretor não tiver histórico de ticks recente
      double o = iOpen(sym, PERIOD_M1, 0);
      double c = iClose(sym, PERIOD_M1, 0);
      if(c > o) return 1;
      if(c < o) return -1;
      return 0;
   }

   double firstBid = ticks[0].bid;
   double lastBid  = ticks[copied - 1].bid;

   if(lastBid > firstBid) return 1;
   if(lastBid < firstBid) return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| Cálculo UT Bot (Heikin Ashi + ATR) para Qualquer Ativo           |
//+------------------------------------------------------------------+
bool CalcularUTBotSimbolo(string sym, ENUM_TIMEFRAMES tf, int &outCurr, int &outPrev, double &outATR)
{
   int bars = 60;
   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   if(CopyRates(sym, tf, 0, bars, rates) < bars) return false;

   double atr[];
   ArrayResize(atr, bars);
   atr[0] = rates[0].high - rates[0].low;
   for(int i = 1; i < bars; i++)
   {
      double tr = MathMax(rates[i].high - rates[i].low,
                  MathMax(MathAbs(rates[i].high - rates[i-1].close),
                          MathAbs(rates[i].low  - rates[i-1].close)));
      atr[i] = (atr[i-1] * (InpUT_ATRPeriod - 1) + tr) / InpUT_ATRPeriod;
   }
   outATR = atr[bars - 2];

   double src[];
   ArrayResize(src, bars);
   if(InpUT_HeikinAshi)
   {
      double haOpen[], haClose[];
      ArrayResize(haOpen, bars); ArrayResize(haClose, bars);
      haOpen[0]  = (rates[0].open + rates[0].close) / 2.0;
      haClose[0] = (rates[0].open + rates[0].high + rates[0].low + rates[0].close) / 4.0;
      src[0]     = haClose[0];
      for(int i = 1; i < bars; i++)
      {
         haClose[i] = (rates[i].open + rates[i].high + rates[i].low + rates[i].close) / 4.0;
         haOpen[i]  = (haOpen[i-1] + haClose[i-1]) / 2.0;
         src[i]     = haClose[i];
      }
   }
   else
   {
      for(int i = 0; i < bars; i++) src[i] = rates[i].close;
   }

   double tStop[];
   int    trend[];
   ArrayResize(tStop, bars); ArrayResize(trend, bars);
   tStop[0] = src[0]; trend[0] = 1;

   for(int i = 1; i <= bars - 2; i++)
   {
      double loss = atr[i] * InpUT_ATRMultiplier;
      double prev = tStop[i-1];
      if(src[i] > prev && src[i-1] > prev)      { tStop[i] = MathMax(prev, src[i] - loss); trend[i] = 1; }
      else if(src[i] < prev && src[i-1] < prev) { tStop[i] = MathMin(prev, src[i] + loss); trend[i] = -1; }
      else if(src[i] > prev)                    { tStop[i] = src[i] - loss; trend[i] = 1; }
      else                                      { tStop[i] = src[i] + loss; trend[i] = -1; }
   }

   outCurr = trend[bars - 2];
   outPrev = trend[bars - 3];
   return true;
}

//+------------------------------------------------------------------+
//| Cálculo AI_MA (SMMA) e Suporte/Resistência Adaptativo            |
//+------------------------------------------------------------------+
double CalcularSMMA(string sym, ENUM_TIMEFRAMES tf, int period, int shift)
{
   double closes[];
   ArraySetAsSeries(closes, false);
   int total = period * 3;
   if(CopyClose(sym, tf, shift, total, closes) < total) return 0;

   double smma = 0;
   for(int i = 0; i < period; i++) smma += closes[i];
   smma /= period;

   for(int i = period; i < total; i++)
      smma = (smma * (period - 1) + closes[i]) / period;

   return smma;
}

void VerificarZonasSR(string sym, double atr, bool &clearBuy, bool &clearSell)
{
   clearBuy  = true;
   clearSell = true;
   if(atr <= 0) return;

   int hiIdx = iHighest(sym, InpMicroTF, MODE_HIGH, 40, 2);
   int loIdx = iLowest(sym, InpMicroTF, MODE_LOW, 40, 2);
   if(hiIdx < 0 || loIdx < 0) return;

   double resLevel = iHigh(sym, InpMicroTF, hiIdx);
   double supLevel = iLow(sym, InpMicroTF, loIdx);
   double price    = iClose(sym, InpMicroTF, 0);

   // Bloqueia compra se estiver colado no topo (menos de 0.3 ATR de espaço)
   if(resLevel > price && (resLevel - price) < (atr * 0.3)) clearBuy = false;
   // Bloqueia venda se estiver colado no fundo
   if(supLevel < price && (price - supLevel) < (atr * 0.3)) clearSell = false;
}

double CalcularDistanciaParaMetaUSD(string sym, double lot, double targetUSD)
{
   double tickSize = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   double tickVal  = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
   if(tickSize <= 0 || tickVal <= 0 || lot <= 0) return 0;

   double ticksNeeded = targetUSD / (tickVal * lot);
   return ticksNeeded * tickSize;
}

double ObterATRRapido(string sym, ENUM_TIMEFRAMES tf, int period)
{
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(sym, tf, 1, period + 1, r) < period + 1) return 0;
   double sum = 0;
   for(int i = 0; i < period; i++)
   {
      double tr = MathMax(r[i].high - r[i].low, MathMax(MathAbs(r[i].high - r[i+1].close), MathAbs(r[i].low - r[i+1].close)));
      sum += tr;
   }
   return sum / period;
}

//+------------------------------------------------------------------+
//| Painel Completo e Eventos de Clique (Ordens Manuais + Config)    |
//+------------------------------------------------------------------+
void CriarPainel()
{
   int x = 45, y = 25, w = 340, h = 455;
   CriarRet("Bg", x, y, w, h, C'18,22,29', C'65,75,90');
   CriarRet("Hdr", x, y, w, 28, C'30,38,50', C'65,75,90');
   CriarLbl("Tit", "MATRIOSHKA SCANNER HFT ($5 TARGET)", x + 10, y + 6, clrGold, 9, true);

   CriarLbl("Sts", "Status: Inicializando...", x + 10, y + 34, clrLimeGreen, 8, true);

   // Linhas do Scanner Multi-Ativos (até 5 ativos visíveis)
   for(int i = 0; i < 5; i++)
      CriarLbl("Scn_" + IntegerToString(i), "", x + 10, y + 54 + (i * 16), clrLightGray, 8, false);

   CriarRet("Div1", x + 8, y + 140, w - 16, 1, C'55,65,80', C'55,65,80');

   // Campos Editáveis
   CriarLbl("L1", "Lote:", x + 10, y + 150, clrWhite, 8, false);
   CriarEdt("EdtLot", DoubleToString(g_panelLot, 2), x + 50, y + 147, 50, 20);

   CriarLbl("L2", "Meta ($):", x + 115, y + 150, clrWhite, 8, false);
   CriarEdt("EdtTgt", DoubleToString(g_panelTarget, 2), x + 170, y + 147, 50, 20);

   CriarLbl("L3", "Dist Pend:", x + 230, y + 150, clrWhite, 8, false);
   CriarEdt("EdtDist", IntegerToString(g_panelPendDist), x + 285, y + 147, 45, 20);

   CriarLbl("L4", "Trail (1x):", x + 10, y + 176, clrWhite, 8, false);
   CriarEdt("EdtTS", IntegerToString(g_panelTrailPts), x + 68, y + 173, 55, 20);

   CriarLbl("L5", "Step (3x):", x + 145, y + 176, clrWhite, 8, false);
   CriarEdt("EdtStep", IntegerToString(g_panelStepPts), x + 205, y + 173, 55, 20);

   // Botão Liga/Desliga Scanner Automático
   CriarBtn("BtnAuto", "SCANNER AUTO: LIGADO", x + 10, y + 202, w - 20, 24, C'22,120,65', clrWhite);

   // Grid de Botões Manuais
   int bw = 155, bh = 26, bx1 = x + 10, bx2 = x + 175, by = y + 234;
   CriarBtn("BtnBuyMkt",   "BUY MARKET",      bx1, by,      bw, bh, C'22,135,75',  clrWhite);
   CriarBtn("BtnSellMkt",  "SELL MARKET",     bx2, by,      bw, bh, C'185,45,45',  clrWhite);
   CriarBtn("BtnBuyLim",   "BUY LIMIT",       bx1, by + 32, bw, bh, C'30,105,95',  clrWhite);
   CriarBtn("BtnSellLim",  "SELL LIMIT",      bx2, by + 32, bw, bh, C'165,65,45',  clrWhite);
   CriarBtn("BtnBuyStp",   "BUY STOP",        bx1, by + 64, bw, bh, C'35,95,145',  clrWhite);
   CriarBtn("BtnSellStp",  "SELL STOP",       bx2, by + 64, bw, bh, C'155,55,95',  clrWhite);
   CriarBtn("BtnBuySLim",  "BUY STOP-LIMIT",  bx1, by + 96, bw, bh, C'55,85,135',  clrWhite);
   CriarBtn("BtnSellSLim", "SELL STOP-LIMIT", bx2, by + 96, bw, bh, C'140,60,110', clrWhite);

   CriarBtn("BtnCloseAll", "FECHAR TUDO / ZERAR AGORA", x + 10, by + 134, w - 20, 30, C'140,20,20', clrWhite);
}

void AtualizarPainel(string status)
{
   ObjectSetString(0, PFX + "Sts", OBJPROP_TEXT, "Status: " + status);
   int maxShow = MathMin(5, ArraySize(g_scanList));
   for(int i = 0; i < maxShow; i++)
   {
      string txt = g_scanList[i].symbol + " -> " + g_scanList[i].statusText;
      color col = clrLightGray;
      if(StringFind(txt, "GATILHO COMPRA") >= 0) col = clrLimeGreen;
      if(StringFind(txt, "GATILHO VENDA")  >= 0) col = clrTomato;
      ObjectSetString(0, PFX + "Scn_" + IntegerToString(i), OBJPROP_TEXT, txt);
      ObjectSetInteger(0, PFX + "Scn_" + IntegerToString(i), OBJPROP_COLOR, col);
   }
   ObjectSetString(0, PFX + "BtnAuto", OBJPROP_TEXT, g_autoEnabled ? "SCANNER AUTO: LIGADO" : "SCANNER AUTO: PAUSADO (SO MANUAL)");
   ObjectSetInteger(0, PFX + "BtnAuto", OBJPROP_BGCOLOR, g_autoEnabled ? C'22,120,65' : C'90,95,105');
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_OBJECT_ENDEDIT)
   {
      if(sparam == PFX + "EdtLot")  g_panelLot      = MathMax(0.01, StringToDouble(ObjectGetString(0, sparam, OBJPROP_TEXT)));
      if(sparam == PFX + "EdtTgt")  g_panelTarget   = MathMax(0.50, StringToDouble(ObjectGetString(0, sparam, OBJPROP_TEXT)));
      if(sparam == PFX + "EdtDist") g_panelPendDist = (int)MathMax(0, StringToInteger(ObjectGetString(0, sparam, OBJPROP_TEXT)));
      if(sparam == PFX + "EdtTS")   g_panelTrailPts = (int)MathMax(0, StringToInteger(ObjectGetString(0, sparam, OBJPROP_TEXT)));
      if(sparam == PFX + "EdtStep") g_panelStepPts  = (int)MathMax(0, StringToInteger(ObjectGetString(0, sparam, OBJPROP_TEXT)));
   }
   if(id == CHARTEVENT_OBJECT_CLICK && StringFind(sparam, PFX + "Btn") == 0)
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      if(sparam == PFX + "BtnAuto") { g_autoEnabled = !g_autoEnabled; AtualizarPainel(""); return; }
      if(sparam == PFX + "BtnCloseAll") { FecharTudo(); return; }

      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double pt  = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      int    dg  = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
      double dist = g_panelPendDist * pt;
      double off  = InpStopLimitOffPts * pt;
      double tpDist = CalcularDistanciaParaMetaUSD(_Symbol, g_panelLot, g_panelTarget);
      double slDist = tpDist * 1.5;

      if(sparam == PFX + "BtnBuyMkt")   trade.Buy(g_panelLot, _Symbol, ask, NormalizeDouble(ask - slDist, dg), NormalizeDouble(ask + tpDist, dg), "Manual HFT");
      if(sparam == PFX + "BtnSellMkt")  trade.Sell(g_panelLot, _Symbol, bid, NormalizeDouble(bid + slDist, dg), NormalizeDouble(bid - tpDist, dg), "Manual HFT");
      if(sparam == PFX + "BtnBuyLim")   trade.BuyLimit(g_panelLot, NormalizeDouble(ask - dist, dg), _Symbol, NormalizeDouble(ask - dist - slDist, dg), NormalizeDouble(ask - dist + tpDist, dg));
      if(sparam == PFX + "BtnSellLim")  trade.SellLimit(g_panelLot, NormalizeDouble(bid + dist, dg), _Symbol, NormalizeDouble(bid + dist + slDist, dg), NormalizeDouble(bid + dist - tpDist, dg));
      if(sparam == PFX + "BtnBuyStp")   trade.BuyStop(g_panelLot, NormalizeDouble(ask + dist, dg), _Symbol, NormalizeDouble(ask + dist - slDist, dg), NormalizeDouble(ask + dist + tpDist, dg));
      if(sparam == PFX + "BtnSellStp")  trade.SellStop(g_panelLot, NormalizeDouble(bid - dist, dg), _Symbol, NormalizeDouble(bid - dist + slDist, dg), NormalizeDouble(bid - dist - tpDist, dg));
      if(sparam == PFX + "BtnBuySLim")  { double sp = NormalizeDouble(ask + dist, dg); trade.OrderOpen(_Symbol, ORDER_TYPE_BUY_STOP_LIMIT, g_panelLot, NormalizeDouble(sp + off, dg), sp, NormalizeDouble(sp - slDist, dg), NormalizeDouble(sp + tpDist, dg), ORDER_TIME_GTC, 0); }
      if(sparam == PFX + "BtnSellSLim") { double sp = NormalizeDouble(bid - dist, dg); trade.OrderOpen(_Symbol, ORDER_TYPE_SELL_STOP_LIMIT, g_panelLot, NormalizeDouble(sp - off, dg), sp, NormalizeDouble(sp + slDist, dg), NormalizeDouble(sp - tpDist, dg), ORDER_TIME_GTC, 0); }
   }
}

//+------------------------------------------------------------------+
//| Auxiliares                                                       |
//+------------------------------------------------------------------+
int ContarPosicoesTotais()
{
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PositionGetTicket(i) > 0 && PositionGetInteger(POSITION_MAGIC) == InpMagicNumber) c++;
   return c;
}

int ContarPosicoesSimbolo(string sym)
{
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PositionGetTicket(i) > 0 && PositionGetString(POSITION_SYMBOL) == sym && PositionGetInteger(POSITION_MAGIC) == InpMagicNumber) c++;
   return c;
}

void FecharTudo()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PositionGetTicket(i) > 0 && PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
         trade.PositionClose(PositionGetTicket(i));
   for(int i = OrdersTotal() - 1; i >= 0; i--)
      if(OrderGetTicket(i) > 0 && OrderGetInteger(ORDER_MAGIC) == InpMagicNumber)
         trade.OrderDelete(OrderGetTicket(i));
}

void CheckDailyReset()
{
   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   string k = StringFormat("%04d.%02d.%02d", dt.year, dt.mon, dt.day);
   if(k != g_dayKey) { g_dayKey = k; g_dayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE); }
}

void CriarRet(string id, int x, int y, int w, int h, color bg, color bd)
{
   string n = PFX + id; ObjectCreate(0, n, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);     ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);  ObjectSetInteger(0, n, OBJPROP_COLOR, bd);
   ObjectSetInteger(0, n, OBJPROP_BORDER_TYPE, BORDER_FLAT); ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
}
void CriarLbl(string id, string t, int x, int y, color c, int s, bool b)
{
   string n = PFX + id; ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, n, OBJPROP_TEXT, t);       ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, s);  ObjectSetString(0, n, OBJPROP_FONT, b ? "Arial Bold" : "Arial");
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
}
void CriarEdt(string id, string t, int x, int y, int w, int h)
{
   string n = PFX + id; ObjectCreate(0, n, OBJ_EDIT, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);     ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetString(0, n, OBJPROP_TEXT, t);       ObjectSetInteger(0, n, OBJPROP_BGCOLOR, C'38,44,54');
   ObjectSetInteger(0, n, OBJPROP_COLOR, clrWhite); ObjectSetInteger(0, n, OBJPROP_ALIGN, ALIGN_CENTER);
}
void CriarBtn(string id, string t, int x, int y, int w, int h, color bg, color fg)
{
   string n = PFX + id; ObjectCreate(0, n, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);     ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetString(0, n, OBJPROP_TEXT, t);       ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_COLOR, fg);    ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 8);
   ObjectSetString(0, n, OBJPROP_FONT, "Arial Bold");
}