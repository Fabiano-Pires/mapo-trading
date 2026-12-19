//+------------------------------------------------------------------+
//|                                      EA_PEIXE_ESPADA_HEADWAY.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                       EA_PeixeEspada_Headway.mq5 |
//|                                    Copyright 2026, Fabiano Pires |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Fabiano Pires"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
CTrade trade;

//--- Enums para a Média de Stop (baseado no seu All_MA)
enum ENUM_STOP_MA_TYPE
{
   STOP_SMA  = MODE_SMA,
   STOP_EMA  = MODE_EMA,
   STOP_SMMA = MODE_SMMA,
   STOP_LWMA = MODE_LWMA
};

//+------------------------------------------------------------------+
//| Parâmetros de Entrada                                            |
//+------------------------------------------------------------------+
input group "=== 1. FILTRO MACRO (BUSSOLA) ==="
input bool            InpUseMacroFilter   = true;        // Usar Filtro de Tendencia Macro?
input ENUM_TIMEFRAMES InpMacroTimeframe   = PERIOD_H1;   // Timeframe Macro (ex: H1 ou H4)

input group "=== 2. MOTOR UT BOT (DIRECAO E GATILHO) ==="
input int             InpATRPeriod        = 10;          // Periodo ATR do UT Bot
input double          InpATRMultiplier    = 1.5;         // Multiplicador ATR (Sensibilidade)
input bool            InpUseHeikinAshi    = true;        // Calcular sobre Heikin Ashi (igual ao seu indicador)

input group "=== 3. FILTRO DE FORCA DO MOVIMENTO ==="
input bool            InpUseForceFilter   = true;        // Exigir forca no candle de sinal?
input double          InpMinBodyATR       = 0.35;        // Corpo minimo do candle (em x ATR)

input group "=== 4. STOP TECNICO E GESTAO DE LUCRO ==="
input ENUM_STOP_MA_TYPE InpStopMAType     = STOP_SMMA;   // Tipo da Media de Stop (All_MA)
input int             InpStopMAPeriod     = 12;          // Periodo da Media de Stop
input double          InpStopBufferATR    = 0.50;        // Folga extra de ATR alem da Media de Stop
input double          InpTakeProfitATR    = 4.00;        // Alvo Longo (Peixe-Espada: 4x ATR ou 0 = sem limite)
input bool            InpExitOnFlip       = true;        // Fechar trade se o UT Bot virar contra?
input bool            InpMoveToBE         = true;        // Proteger no Zero a Zero apos 1 candle a favor?

input group "=== 5. GESTAO DE RISCO (TORNEIO HEADWAY) ==="
input double          InpRiskPercent      = 2.0;         // Risco por operacao (% do Saldo)
input double          InpDailyLossLimit   = 5.0;         // Trava de Perda Maxima Diaria (% do Saldo)
input ulong           InpMagicNumber      = 202675;      // Numero Magico

//+------------------------------------------------------------------+
//| Variáveis Globais                                                |
//+------------------------------------------------------------------+
datetime lastBarTime = 0;
double   dailyStartBalance = 0;
int      lastDay = -1;

// Handles para o Timeframe Operacional
int hATR_Current = INVALID_HANDLE;
int hMA_Stop     = INVALID_HANDLE;

// Handles para o Timeframe Macro
int hATR_Macro   = INVALID_HANDLE;

//+------------------------------------------------------------------+
//| Inicialização                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(30);

   hATR_Current = iATR(_Symbol, PERIOD_CURRENT, InpATRPeriod);
   hMA_Stop = iMA(_Symbol, PERIOD_CURRENT, InpStopMAPeriod, 0, (ENUM_MA_METHOD)InpStopMAType, PRICE_CLOSE);   
   if(InpUseMacroFilter)
      hATR_Macro = iATR(_Symbol, InpMacroTimeframe, InpATRPeriod);

   if(hATR_Current == INVALID_HANDLE || hMA_Stop == INVALID_HANDLE || (InpUseMacroFilter && hATR_Macro == INVALID_HANDLE))
   {
      Print("Erro ao inicializar indicadores internos.");
      return(INIT_FAILED);
   }

   MqlDateTime dt;
   TimeCurrent(dt);
   lastDay = dt.day_of_year;
   dailyStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Deinicialização                                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(hATR_Current != INVALID_HANDLE) IndicatorRelease(hATR_Current);
   if(hMA_Stop != INVALID_HANDLE)     IndicatorRelease(hMA_Stop);
   if(hATR_Macro != INVALID_HANDLE)   IndicatorRelease(hATR_Macro);
   Comment("");
}

//+------------------------------------------------------------------+
//| Função Principal (Tick a Tick)                                   |
//+------------------------------------------------------------------+
void OnTick()
{
   // Atualiza controle diario
   MqlDateTime dt;
   TimeCurrent(dt);
   if(dt.day_of_year != lastDay)
   {
      lastDay = dt.day_of_year;
      dailyStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   }

   double currentBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   double currentEquity  = AccountInfoDouble(ACCOUNT_EQUITY);
   double dailyPLPercent = ((currentEquity - dailyStartBalance) / dailyStartBalance) * 100.0;

   // Trava de segurança diária
   if(dailyPLPercent <= -InpDailyLossLimit)
   {
      CloseAllPositions();
      UpdatePanel("TRAVA DIARIA ATINGIDA (" + DoubleToString(dailyPLPercent, 2) + "%)", 0, 0);
      return;
   }

   // Só processa sinais no fechamento de cada candle (evita entradas falsas no meio da vela)
   datetime currentBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(currentBarTime == lastBarTime)
      return;
   lastBarTime = currentBarTime;

   // 1. Calcula estado atual e anterior do UT Bot no gráfico atual (fechamento da vela 1)
   int trendCurr = 0, trendPrev = 0;
   double utStopCurr = 0;
   if(!CalculateUTBotState(PERIOD_CURRENT, hATR_Current, trendCurr, trendPrev, utStopCurr))
      return;

   // 2. Calcula estado do UT Bot no gráfico Macro (se ativado)
   int macroTrend = trendCurr;
   int macroPrev  = 0;
   double macroStop = 0;
   if(InpUseMacroFilter)
   {
      if(!CalculateUTBotState(InpMacroTimeframe, hATR_Macro, macroTrend, macroPrev, macroStop))
         return;
   }

   // Atualiza painel na tela
   UpdatePanel("ATIVO - CAÇANDO PEIXE-ESPADA", trendCurr, macroTrend);

   // 3. Gerencia posições abertas (Break-Even e Saída na virada)
   ManageOpenPositions(trendCurr);

   // Se já tem posição aberta neste ativo, aguarda ela desenrolar
   if(CountPositions() > 0)
      return;

   // 4. Verifica Gatilho de Entrada (Virada da seta no candle 1)
   bool buySignal  = (trendCurr == 1 && trendPrev == -1);
   bool sellSignal = (trendCurr == -1 && trendPrev == 1);

   if(!buySignal && !sellSignal)
      return;

   // 5. Valida Filtro Macro (Bússola)
   if(InpUseMacroFilter)
   {
      if(buySignal && macroTrend != 1)   return; // Macro não está comprado
      if(sellSignal && macroTrend != -1) return; // Macro não está vendido
   }

   // 6. Valida Força do Movimento no candle de sinal (vela 1)
   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(hATR_Current, 0, 1, 1, atrBuf) <= 0) return;
   double atr1 = atrBuf[0];

   if(InpUseForceFilter)
   {
      double open1  = iOpen(_Symbol, PERIOD_CURRENT, 1);
      double close1 = iClose(_Symbol, PERIOD_CURRENT, 1);
      double body   = MathAbs(close1 - open1);
      if(body < (atr1 * InpMinBodyATR))
         return; // Vela sem força (mercado lateral/fraco)
   }

   // 7. Calcula Stop Técnico baseado na sua Média de Stop (All_MA)
   double maBuf[];
   ArraySetAsSeries(maBuf, true);
   if(CopyBuffer(hMA_Stop, 0, 1, 1, maBuf) <= 0) return;
   double stopMA = maBuf[0];

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   if(buySignal)
   {
      // Stop fica abaixo da Media de Stop (ou abaixo do UT Bot, o que der mais proteção)
      double rawSL = MathMin(stopMA, utStopCurr) - (atr1 * InpStopBufferATR);
      double minStopDist = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point + (atr1 * 0.5);
      if(ask - rawSL < minStopDist) rawSL = ask - minStopDist;

      double sl = NormalizeDouble(rawSL, digits);
      double tp = (InpTakeProfitATR > 0) ? NormalizeDouble(ask + (atr1 * InpTakeProfitATR), digits) : 0;
      double lot = CalculateLotSize(ask - sl);

      if(lot > 0)
         trade.Buy(lot, _Symbol, ask, sl, tp, "PeixeEspada BUY");
   }
   else if(sellSignal)
   {
      // Stop fica acima da Media de Stop (ou acima do UT Bot)
      double rawSL = MathMax(stopMA, utStopCurr) + (atr1 * InpStopBufferATR);
      double minStopDist = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point + (atr1 * 0.5);
      if(rawSL - bid < minStopDist) rawSL = bid + minStopDist;

      double sl = NormalizeDouble(rawSL, digits);
      double tp = (InpTakeProfitATR > 0) ? NormalizeDouble(bid - (atr1 * InpTakeProfitATR), digits) : 0;
      double lot = CalculateLotSize(sl - bid);

      if(lot > 0)
         trade.Sell(lot, _Symbol, bid, sl, tp, "PeixeEspada SELL");
   }
}

//+------------------------------------------------------------------+
//| Calcula o Estado Exato do seu UT Bot (Nativo sem Boneca Russa)   |
//+------------------------------------------------------------------+
bool CalculateUTBotState(ENUM_TIMEFRAMES tf, int atrHandle, int &outTrendCurr, int &outTrendPrev, double &outStopCurr)
{
   int bars = 150;
   MqlRates rates[];
   ArraySetAsSeries(rates, false); // Ordem cronológica (0 = mais antigo, bars-1 = vela atual aberta)
   if(CopyRates(_Symbol, tf, 0, bars, rates) < bars) return false;

   double atr[];
   ArraySetAsSeries(atr, false);
   if(CopyBuffer(atrHandle, 0, 0, bars, atr) < bars) return false;

   double src[];
   ArrayResize(src, bars);

   if(InpUseHeikinAshi)
   {
      double haOpen[], haClose[];
      ArrayResize(haOpen, bars);
      ArrayResize(haClose, bars);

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
      for(int i = 0; i < bars; i++)
         src[i] = rates[i].close;
   }

   double trailingStop[];
   int    trendState[];
   ArrayResize(trailingStop, bars);
   ArrayResize(trendState, bars);

   trailingStop[0] = src[0];
   trendState[0]   = 1;

   // Calcula até bars - 2 (última vela fechada = índice 1 no formato padrão)
   for(int i = 1; i <= bars - 2; i++)
   {
      double lossDist = atr[i] * InpATRMultiplier;
      double prevStop = trailingStop[i-1];

      bool bullishCont = (src[i] > prevStop && src[i-1] > prevStop);
      bool bearishCont = (src[i] < prevStop && src[i-1] < prevStop);

      if(bullishCont)
      {
         trailingStop[i] = MathMax(prevStop, src[i] - lossDist);
         trendState[i]   = 1;
      }
      else if(bearishCont)
      {
         trailingStop[i] = MathMin(prevStop, src[i] + lossDist);
         trendState[i]   = -1;
      }
      else
      {
         if(src[i] > prevStop)
         {
            trailingStop[i] = src[i] - lossDist;
            trendState[i]   = 1;
         }
         else
         {
            trailingStop[i] = src[i] + lossDist;
            trendState[i]   = -1;
         }
      }
   }

   int lastClosed = bars - 2;
   outTrendCurr = trendState[lastClosed];
   outTrendPrev = trendState[lastClosed - 1];
   outStopCurr  = trailingStop[lastClosed];

   return true;
}

//+------------------------------------------------------------------+
//| Calcula Lote Automático Baseado no Risco %                       |
//+------------------------------------------------------------------+
double CalculateLotSize(double slDistancePrice)
{
   if(slDistancePrice <= 0) return 0;

   double balance    = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskMoney  = balance * (InpRiskPercent / 100.0);
   double tickSize   = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickValue  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);

   if(tickSize <= 0 || tickValue <= 0) return 0;

   double ticksInSL  = slDistancePrice / tickSize;
   double lossPerLot = ticksInSL * tickValue;

   if(lossPerLot <= 0) return 0;

   double rawLot  = riskMoney / lossPerLot;
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   double lot = MathFloor(rawLot / stepLot) * stepLot;
   if(lot < minLot) lot = minLot;
   if(lot > maxLot) lot = maxLot;

   return NormalizeDouble(lot, 2);
}

//+------------------------------------------------------------------+
//| Gerencia Posições Abertas (Break-Even e Saída na Virada)         |
//+------------------------------------------------------------------+
void ManageOpenPositions(int currentTrend)
{
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;

      long   type      = PositionGetInteger(POSITION_TYPE);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentSL = PositionGetDouble(POSITION_SL);
      double currentTP = PositionGetDouble(POSITION_TP);
      double profit    = PositionGetDouble(POSITION_PROFIT);

      // 1. Fecha se o UT Bot virou contra
      if(InpExitOnFlip)
      {
         if(type == POSITION_TYPE_BUY && currentTrend == -1)
         {
            trade.PositionClose(ticket);
            continue;
         }
         if(type == POSITION_TYPE_SELL && currentTrend == 1)
         {
            trade.PositionClose(ticket);
            continue;
         }
      }

      // 2. Proteção Break-Even (se já fechou candle a favor e está no lucro)
      if(InpMoveToBE && profit > 0)
      {
         double close1 = iClose(_Symbol, PERIOD_CURRENT, 1);
         if(type == POSITION_TYPE_BUY && close1 > openPrice)
         {
            double bePrice = NormalizeDouble(openPrice + (10 * _Point), digits);
            if(currentSL < bePrice)
               trade.PositionModify(ticket, bePrice, currentTP);
         }
         else if(type == POSITION_TYPE_SELL && close1 < openPrice)
         {
            double bePrice = NormalizeDouble(openPrice - (10 * _Point), digits);
            if(currentSL > bePrice || currentSL == 0)
               trade.PositionModify(ticket, bePrice, currentTP);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Funções Auxiliares                                               |
//+------------------------------------------------------------------+
int CountPositions()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PositionGetTicket(i) > 0)
      {
         if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
            count++;
      }
   }
   return count;
}

void CloseAllPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
         trade.PositionClose(ticket);
   }
}

void UpdatePanel(string status, int currTrend, int macroTrend)
{
   string sCurr  = (currTrend == 1)  ? "COMPRA (VERDE)" : (currTrend == -1  ? "VENDA (PRETO)" : "AGUARDANDO");
   string sMacro = (macroTrend == 1) ? "ALTA (VERDE)"   : (macroTrend == -1 ? "BAIXA (PRETO)" : "NEUTRO");

   string text = "=== PEIXE-ESPADA HEADWAY ===\n" +
                 "Status: " + status + "\n" +
                 "Bussola Macro (" + EnumToString(InpMacroTimeframe) + "): " + sMacro + "\n" +
                 "Sinal Atual: " + sCurr + "\n" +
                 "Risco por Tiro: " + DoubleToString(InpRiskPercent, 1) + "% | Trava Dia: -" + DoubleToString(InpDailyLossLimit, 1) + "%";
   Comment(text);
}