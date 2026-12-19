//+------------------------------------------------------------------+
//|                                          CIW_UTBOT_INDICADOR.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                                                 CIW_UTBOT_EA.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                              ciw_uTBot_Alerts.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                                              ciw_uTBotAlerts.mq5 |
//|                                    Copyright 2026, Chacha Ian    |
//|                                   https://www.mql5.com/en/users/chachaian |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Chacha Ian"
#property link      "https://www.mql5.com/en/users/chachaian"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 15
#property indicator_plots   6
#property indicator_color3  clrSeaGreen, clrBlack

//--- Recursos
#resource "\\Indicators\\heikinAshiIndicator.ex5"

//+------------------------------------------------------------------+
//| Parâmetros de entrada                                            |
//+------------------------------------------------------------------+
input group "Configurações do UT Bot"
input int      InpATRPeriod     = 10;     // Período ATR
input double   InpATRMultiplier = 1.5;    // Multiplicador ATR
input bool     InpUseHeikinAshi = true;   // Usar Heikin Ashi

input group "Configurações de Scalper"
input int      InpStopLoss      = 500;    // Stop Loss (pontos)
input int      InpTakeProfit    = 500;    // Take Profit (pontos)
input int      InpTrailingStop  = 50;     // Trailing Stop (pontos)
input int      InpTrailingStep  = 120;    // Trailing Step (pontos)
input int      InpMemoryCandles = 150;    // Memória de candles (15M)

//+------------------------------------------------------------------+
//| Variáveis globais                                                |
//+------------------------------------------------------------------+
ENUM_TIMEFRAMES timeframe = PERIOD_CURRENT;

int    atrHandle;
double atrValues[];

int    heikinAshiHandle;
double heikinAshiClose[];

//--- Buffers do indicador
double SellSignalArrowBuffer[];
double BuySignalArrowBuffer[];
double CandleOpenBuffer[];
double CandleHighBuffer[];
double CandleLowBuffer[];
double CandleCloseBuffer[];
double CandleColorIndexBuffer[];
double emaValues[];
double utBotTrendState[];
double lossDistance[];
double TrailingStop[];

//--- Buffers para memória de entradas
double BuyLimitLevels[];
double SellLimitLevels[];
double BuyStopLevels[];
double SellStopLevels[];

//--- Arrays de memória
struct LimitLevel
{
   double price;
   datetime time;
   int barIndex;
   bool active;
};
LimitLevel buyLimits[];
LimitLevel sellLimits[];
LimitLevel buyStops[];
LimitLevel sellStops[];

double pointSize;
int memoryCandlesCount;

//+------------------------------------------------------------------+
//| Inicialização                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   pointSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   
   //--- Inicializa ATR
   atrHandle = iATR(_Symbol, timeframe, InpATRPeriod);
   if(atrHandle == INVALID_HANDLE)
   {
      Print("Erro ao criar ATR: ", GetLastError());
      return(INIT_FAILED);
   }

   //--- Inicializa Heikin Ashi
   // iCustom recebe o caminho relativo a MQL5\Indicators, SEM "::" e SEM ".ex5".
   // "::Indicators\\arquivo.ex5" e sintaxe de #resource e nao funciona aqui.
   heikinAshiHandle = iCustom(_Symbol, timeframe, "HeikinAshiIndicator");
   if(heikinAshiHandle == INVALID_HANDLE)
   {
      Print("Erro ao carregar Heikin Ashi: ", GetLastError());
      return(INIT_FAILED);
   }

   //--- Registra buffers
   SetIndexBuffer(0, SellSignalArrowBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, BuySignalArrowBuffer,  INDICATOR_DATA);
   SetIndexBuffer(2, CandleOpenBuffer,       INDICATOR_DATA);
   SetIndexBuffer(3, CandleHighBuffer,       INDICATOR_DATA);
   SetIndexBuffer(4, CandleLowBuffer,        INDICATOR_DATA);
   SetIndexBuffer(5, CandleCloseBuffer,      INDICATOR_DATA);
   SetIndexBuffer(6, CandleColorIndexBuffer, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(7, emaValues,              INDICATOR_DATA);
   SetIndexBuffer(8, utBotTrendState,        INDICATOR_CALCULATIONS);
   SetIndexBuffer(9, lossDistance,           INDICATOR_CALCULATIONS);
   SetIndexBuffer(10, TrailingStop,          INDICATOR_CALCULATIONS);
   SetIndexBuffer(11, BuyLimitLevels,        INDICATOR_DATA);
   SetIndexBuffer(12, SellLimitLevels,       INDICATOR_DATA);
   SetIndexBuffer(13, BuyStopLevels,         INDICATOR_DATA);
   SetIndexBuffer(14, SellStopLevels,        INDICATOR_DATA);

   //--- Configura indexação
   SetNonTimeSeries();

   //--- Configura aparência dos gráficos
   ConfigureChartAppearance();

   //--- Configura plots
   // Sell arrows (índice 0)
   PlotIndexSetInteger(0, PLOT_DRAW_TYPE, DRAW_ARROW);
   PlotIndexSetInteger(0, PLOT_ARROW, 234);          // seta para baixo
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, clrBlack);
   PlotIndexSetInteger(0, PLOT_ARROW_SHIFT, -20);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, 2);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetString(0, PLOT_LABEL, "Sell Signal");

   // Buy arrows (índice 1)
   PlotIndexSetInteger(1, PLOT_DRAW_TYPE, DRAW_ARROW);
   PlotIndexSetInteger(1, PLOT_ARROW, 233);          // seta para cima
   PlotIndexSetInteger(1, PLOT_LINE_COLOR, clrSeaGreen);
   PlotIndexSetInteger(1, PLOT_ARROW_SHIFT, +20);
   PlotIndexSetInteger(1, PLOT_LINE_WIDTH, 2);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetString(1, PLOT_LABEL, "Buy Signal");

   // Candles coloridos (índice 2)
   PlotIndexSetInteger(2, PLOT_DRAW_TYPE, DRAW_COLOR_CANDLES);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetString(2, PLOT_LABEL, "Trend Direction");

   // EMA (índice 3)
   PlotIndexSetInteger(3, PLOT_DRAW_TYPE, DRAW_LINE);
   PlotIndexSetInteger(3, PLOT_LINE_STYLE, STYLE_DOT);
   PlotIndexSetInteger(3, PLOT_LINE_COLOR, clrBurlyWood);
   PlotIndexSetInteger(3, PLOT_LINE_WIDTH, 1);
   PlotIndexSetDouble(3, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetString(3, PLOT_LABEL, "EMA (1)");

   // Buy Limit/Stop Levels (índice 4)
   PlotIndexSetInteger(4, PLOT_DRAW_TYPE, DRAW_LINE);
   PlotIndexSetInteger(4, PLOT_LINE_STYLE, STYLE_SOLID);
   PlotIndexSetInteger(4, PLOT_LINE_COLOR, clrLimeGreen);
   PlotIndexSetInteger(4, PLOT_LINE_WIDTH, 1);
   PlotIndexSetDouble(4, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetString(4, PLOT_LABEL, "Buy Levels");

   // Sell Limit/Stop Levels (índice 5)
   PlotIndexSetInteger(5, PLOT_DRAW_TYPE, DRAW_LINE);
   PlotIndexSetInteger(5, PLOT_LINE_STYLE, STYLE_SOLID);
   PlotIndexSetInteger(5, PLOT_LINE_COLOR, clrRed);
   PlotIndexSetInteger(5, PLOT_LINE_WIDTH, 1);
   PlotIndexSetDouble(5, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetString(5, PLOT_LABEL, "Sell Levels");

   //--- Informações gerais
   IndicatorSetString(INDICATOR_SHORTNAME, "UT Bot Alerts Scalper");
   IndicatorSetInteger(INDICATOR_DIGITS, Digits());

   //--- Inicializa arrays de memória
   memoryCandlesCount = InpMemoryCandles;
   ArrayResize(buyLimits, memoryCandlesCount);
   ArrayResize(sellLimits, memoryCandlesCount);
   ArrayResize(buyStops, memoryCandlesCount);
   ArrayResize(sellStops, memoryCandlesCount);

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Deinicialização                                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(atrHandle != INVALID_HANDLE)       IndicatorRelease(atrHandle);
   if(heikinAshiHandle != INVALID_HANDLE) IndicatorRelease(heikinAshiHandle);
}

//+------------------------------------------------------------------+
//| Função principal de cálculo                                      |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   //--- Arrays locais para preços (não-timeseries)
   double utOpen[], utHigh[], utLow[], utClose[];
   ArrayCopy(utOpen, open);   ArraySetAsSeries(utOpen, false);
   ArrayCopy(utHigh, high);   ArraySetAsSeries(utHigh, false);
   ArrayCopy(utLow,  low);    ArraySetAsSeries(utLow, false);
   ArrayCopy(utClose, close); ArraySetAsSeries(utClose, false);

   //--- Primeira execução: calcular todo histórico
   if(prev_calculated == 0)
   {
      // Inicializa buffers
      ArrayInitialize(SellSignalArrowBuffer, EMPTY_VALUE);
      ArrayInitialize(BuySignalArrowBuffer,  EMPTY_VALUE);
      ArrayInitialize(CandleOpenBuffer,      EMPTY_VALUE);
      ArrayInitialize(CandleHighBuffer,      EMPTY_VALUE);
      ArrayInitialize(CandleLowBuffer,       EMPTY_VALUE);
      ArrayInitialize(CandleCloseBuffer,     EMPTY_VALUE);
      ArrayInitialize(CandleColorIndexBuffer, EMPTY_VALUE);
      ArrayInitialize(emaValues,             EMPTY_VALUE);
      ArrayInitialize(utBotTrendState,       EMPTY_VALUE);
      ArrayInitialize(lossDistance,          EMPTY_VALUE);
      ArrayInitialize(TrailingStop,          EMPTY_VALUE);
      ArrayInitialize(BuyLimitLevels,        EMPTY_VALUE);
      ArrayInitialize(SellLimitLevels,       EMPTY_VALUE);
      ArrayInitialize(BuyStopLevels,         EMPTY_VALUE);
      ArrayInitialize(SellStopLevels,        EMPTY_VALUE);

      // Inicializa memória
      for(int i = 0; i < memoryCandlesCount; i++)
      {
         buyLimits[i].active = false;
         sellLimits[i].active = false;
         buyStops[i].active = false;
         sellStops[i].active = false;
      }

      // Busca dados de ATR e Heikin Ashi
      GetAllATRValues(rates_total);
      GetAllHeikinAshiCloseValues(rates_total);

      // Calcula Loss Distance histórico
      CalculateHistoricalLossDistance(rates_total);

      // Escolhe a fonte de preço
      if(InpUseHeikinAshi)
      {
         CalculateHistoricalEMA(heikinAshiClose, rates_total, 1);
         InitializeTrailingStop(heikinAshiClose);
         CalculateHistoricalTrailingStop(heikinAshiClose, rates_total);
         ColorHistoricalCandles(utOpen, utHigh, utLow, utClose, rates_total);
         GenerateHistoricalSignals(heikinAshiClose, rates_total);
         GenerateHistoricalLevels(heikinAshiClose, rates_total);
      }
      else
      {
         CalculateHistoricalEMA(utClose, rates_total, 1);
         InitializeTrailingStop(utClose);
         CalculateHistoricalTrailingStop(utClose, rates_total);
         ColorHistoricalCandles(utOpen, utHigh, utLow, utClose, rates_total);
         GenerateHistoricalSignals(utClose, rates_total);
         GenerateHistoricalLevels(utClose, rates_total);
      }
   }
   //--- Novo bar: atualiza apenas o último bar fechado
   else if(prev_calculated != rates_total && prev_calculated != 0)
   {
      GetAllATRValues(rates_total);
      GetAllHeikinAshiCloseValues(rates_total);
      UpdateLossDistanceOnNewBar(rates_total);

      if(InpUseHeikinAshi)
      {
         UpdateEMAOnNewBar(heikinAshiClose, rates_total, 1);
         UpdateTrailingStopOnNewBar(heikinAshiClose, rates_total);
         UpdateCandleOnNewBar(utOpen, utHigh, utLow, utClose, rates_total);
         UpdateSignalOnNewBar(heikinAshiClose, rates_total);
         UpdateLevelsOnNewBar(heikinAshiClose, rates_total);
      }
      else
      {
         UpdateEMAOnNewBar(utClose, rates_total, 1);
         UpdateTrailingStopOnNewBar(utClose, rates_total);
         UpdateCandleOnNewBar(utOpen, utHigh, utLow, utClose, rates_total);
         UpdateSignalOnNewBar(utClose, rates_total);
         UpdateLevelsOnNewBar(utClose, rates_total);
      }
   }

   return(rates_total);
}

//+------------------------------------------------------------------+
//| Funções auxiliares                                               |
//+------------------------------------------------------------------+

void SetNonTimeSeries()
{
   ArraySetAsSeries(atrValues, false);
   ArraySetAsSeries(heikinAshiClose, false);
   ArraySetAsSeries(SellSignalArrowBuffer, false);
   ArraySetAsSeries(BuySignalArrowBuffer, false);
   ArraySetAsSeries(CandleOpenBuffer, false);
   ArraySetAsSeries(CandleHighBuffer, false);
   ArraySetAsSeries(CandleLowBuffer, false);
   ArraySetAsSeries(CandleCloseBuffer, false);
   ArraySetAsSeries(CandleColorIndexBuffer, false);
   ArraySetAsSeries(emaValues, false);
   ArraySetAsSeries(utBotTrendState, false);
   ArraySetAsSeries(lossDistance, false);
   ArraySetAsSeries(TrailingStop, false);
   ArraySetAsSeries(BuyLimitLevels, false);
   ArraySetAsSeries(SellLimitLevels, false);
   ArraySetAsSeries(BuyStopLevels, false);
   ArraySetAsSeries(SellStopLevels, false);
}

//--- ATR
bool GetAllATRValues(int rates_total)
{
   int copied = CopyBuffer(atrHandle, 0, 0, rates_total, atrValues);
   if(copied <= 0) { Print("Falha ao copiar ATR: ", GetLastError()); return false; }
   ArraySetAsSeries(atrValues, false);
   return true;
}

//--- Heikin Ashi Close
bool GetAllHeikinAshiCloseValues(int rates_total)
{
   int copied = CopyBuffer(heikinAshiHandle, 3, 0, rates_total, heikinAshiClose);
   if(copied <= 0) { Print("Falha ao copiar Heikin Ashi: ", GetLastError()); return false; }
   ArraySetAsSeries(heikinAshiClose, false);
   return true;
}

//--- SMA
double CalculateSMA(const double &source[], const int startIndex, const int period)
{
   double sum = 0.0;
   for(int i = startIndex; i < startIndex + period; i++) sum += source[i];
   return sum / period;
}

//--- EMA individual
double CalculateEMAValue(const double price, const double prevEMA, const int period)
{
   double alpha = 2.0 / (period + 1.0);
   return price * alpha + prevEMA * (1.0 - alpha);
}

//--- EMA histórico
void CalculateHistoricalEMA(const double &source[], const int rates_total, const int period)
{
   if(rates_total < period) return;
   int firstEMAIndex = period - 1;
   emaValues[firstEMAIndex] = CalculateSMA(source, 0, period);
   for(int i = firstEMAIndex + 1; i <= rates_total - 2; i++)
      emaValues[i] = CalculateEMAValue(source[i], emaValues[i-1], period);
}

//--- Atualiza EMA no novo bar
void UpdateEMAOnNewBar(const double &source[], const int rates_total, const int period)
{
   int closedBar = rates_total - 2;
   int currentBar = rates_total - 1;
   emaValues[closedBar] = CalculateEMAValue(source[closedBar], emaValues[closedBar-1], period);
   emaValues[currentBar] = EMPTY_VALUE;
}

//--- Loss Distance histórico
void CalculateHistoricalLossDistance(const int rates_total)
{
   if(rates_total <= 1) return;
   int lastClosed = rates_total - 2;
   for(int i = 0; i <= lastClosed; i++)
      lossDistance[i] = atrValues[i] * InpATRMultiplier;
}

//--- Atualiza Loss Distance no novo bar
void UpdateLossDistanceOnNewBar(const int rates_total)
{
   if(rates_total <= 1) return;
   int closedBar = rates_total - 2;
   lossDistance[closedBar] = atrValues[closedBar] * InpATRMultiplier;
}

//--- Inicializa trailing stop
void InitializeTrailingStop(const double &src[])
{
   TrailingStop[0] = src[0];
   utBotTrendState[0] = 0;
}

//--- Trailing stop histórico
void CalculateHistoricalTrailingStop(const double &src[], const int rates_total)
{
   if(rates_total <= 2) return;
   for(int i = 1; i <= rates_total - 2; i++)
   {
      double prevStop = TrailingStop[i-1];
      bool bullishCont  = (src[i] > prevStop && src[i-1] > prevStop);
      bool bearishCont  = (src[i] < prevStop && src[i-1] < prevStop);

      if(bullishCont)
      {
         TrailingStop[i] = MathMax(prevStop, src[i] - lossDistance[i]);
         utBotTrendState[i] = +1;
      }
      else if(bearishCont)
      {
         TrailingStop[i] = MathMin(prevStop, src[i] + lossDistance[i]);
         utBotTrendState[i] = -1;
      }
      else // flip
      {
         if(src[i] > prevStop)
         {
            TrailingStop[i] = src[i] - lossDistance[i];
            utBotTrendState[i] = +1;
         }
         else
         {
            TrailingStop[i] = src[i] + lossDistance[i];
            utBotTrendState[i] = -1;
         }
      }
   }
}

//--- Atualiza trailing stop no novo bar
void UpdateTrailingStopOnNewBar(const double &src[], const int rates_total)
{
   int i = rates_total - 2;
   double prevStop = TrailingStop[i-1];
   bool bullishCont = (src[i] > prevStop && src[i-1] > prevStop);
   bool bearishCont = (src[i] < prevStop && src[i-1] < prevStop);

   if(bullishCont)
   {
      TrailingStop[i] = MathMax(prevStop, src[i] - lossDistance[i]);
      utBotTrendState[i] = +1;
   }
   else if(bearishCont)
   {
      TrailingStop[i] = MathMin(prevStop, src[i] + lossDistance[i]);
      utBotTrendState[i] = -1;
   }
   else
   {
      if(src[i] > prevStop)
      {
         TrailingStop[i] = src[i] - lossDistance[i];
         utBotTrendState[i] = +1;
      }
      else
      {
         TrailingStop[i] = src[i] + lossDistance[i];
         utBotTrendState[i] = -1;
      }
   }
}

//--- Colore velas históricas
void ColorHistoricalCandles(const double &open[], const double &high[], const double &low[], const double &close[], const int rates_total)
{
   for(int i = 0; i <= rates_total - 2; i++)
   {
      CandleOpenBuffer[i]  = open[i];
      CandleHighBuffer[i]  = high[i];
      CandleLowBuffer[i]   = low[i];
      CandleCloseBuffer[i] = close[i];
      CandleColorIndexBuffer[i] = (utBotTrendState[i] == +1) ? 0 : 1;
   }
}

//--- Atualiza cor da vela no novo bar
void UpdateCandleOnNewBar(const double &open[], const double &high[], const double &low[], const double &close[], const int rates_total)
{
   int i = rates_total - 2;
   CandleOpenBuffer[i]  = open[i];
   CandleHighBuffer[i]  = high[i];
   CandleLowBuffer[i]   = low[i];
   CandleCloseBuffer[i] = close[i];
   CandleColorIndexBuffer[i] = (utBotTrendState[i] == +1) ? 0 : 1;
}

//--- Gera sinais históricos
void GenerateHistoricalSignals(const double &src[], const int rates_total)
{
   for(int i = 1; i <= rates_total - 2; i++)
   {
      bool crossAbove = (emaValues[i-1] < TrailingStop[i-1] && emaValues[i] > TrailingStop[i]);
      bool crossBelow = (emaValues[i-1] > TrailingStop[i-1] && emaValues[i] < TrailingStop[i]);

      if(src[i] > TrailingStop[i] && crossAbove)
         BuySignalArrowBuffer[i] = CandleLowBuffer[i];
      if(src[i] < TrailingStop[i] && crossBelow)
         SellSignalArrowBuffer[i] = CandleHighBuffer[i];
   }
}

//--- Atualiza sinal no novo bar
void UpdateSignalOnNewBar(const double &src[], const int rates_total)
{
   int i = rates_total - 2;
   bool crossAbove = (emaValues[i-1] < TrailingStop[i-1] && emaValues[i] > TrailingStop[i]);
   bool crossBelow = (emaValues[i-1] > TrailingStop[i-1] && emaValues[i] < TrailingStop[i]);

   BuySignalArrowBuffer[i]  = EMPTY_VALUE;
   SellSignalArrowBuffer[i] = EMPTY_VALUE;

   if(src[i] > TrailingStop[i] && crossAbove)
      BuySignalArrowBuffer[i] = CandleLowBuffer[i];
   if(src[i] < TrailingStop[i] && crossBelow)
      SellSignalArrowBuffer[i] = CandleHighBuffer[i];
}

//--- Gera níveis de entrada (Limit e Stop) históricos
void GenerateHistoricalLevels(const double &src[], const int rates_total)
{
   int levelIndex = 0;
   
   for(int i = 1; i <= rates_total - 2; i++)
   {
      if(BuySignalArrowBuffer[i] != EMPTY_VALUE)
      {
         // Cria entrada LIMIT (compra na baixa)
         double buyLimitPrice = CandleLowBuffer[i];
         double buyStopPrice = buyLimitPrice + (InpStopLoss * pointSize);
         
         // Armazena na memória
         if(levelIndex < memoryCandlesCount)
         {
            buyLimits[levelIndex].price = buyLimitPrice;
            buyLimits[levelIndex].barIndex = i;
            buyLimits[levelIndex].time = 0; // Será atualizado depois
            buyLimits[levelIndex].active = true;
            BuyLimitLevels[i] = buyLimitPrice;
            
            // Cria STOP para compra (rompimento da alta)
            buyStops[levelIndex].price = buyStopPrice;
            buyStops[levelIndex].barIndex = i;
            buyStops[levelIndex].active = true;
            BuyStopLevels[i] = buyStopPrice;
            
            levelIndex++;
         }
      }
      
      if(SellSignalArrowBuffer[i] != EMPTY_VALUE)
      {
         // Cria entrada LIMIT (venda na alta)
         double sellLimitPrice = CandleHighBuffer[i];
         double sellStopPrice = sellLimitPrice - (InpStopLoss * pointSize);
         
         // Armazena na memória
         if(levelIndex < memoryCandlesCount)
         {
            sellLimits[levelIndex].price = sellLimitPrice;
            sellLimits[levelIndex].barIndex = i;
            sellLimits[levelIndex].time = 0;
            sellLimits[levelIndex].active = true;
            SellLimitLevels[i] = sellLimitPrice;
            
            // Cria STOP para venda (rompimento da baixa)
            sellStops[levelIndex].price = sellStopPrice;
            sellStops[levelIndex].barIndex = i;
            sellStops[levelIndex].active = true;
            SellStopLevels[i] = sellStopPrice;
            
            levelIndex++;
         }
      }
   }
   
   // Redimensiona arrays para o número real de níveis
   ArrayResize(buyLimits, levelIndex);
   ArrayResize(sellLimits, levelIndex);
   ArrayResize(buyStops, levelIndex);
   ArrayResize(sellStops, levelIndex);
}

//--- Atualiza níveis no novo bar
void UpdateLevelsOnNewBar(const double &src[], const int rates_total)
{
   int currentBar = rates_total - 2;
   double currentPrice = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double currentAsk = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   
   // Verifica entradas LIMIT
   for(int i = 0; i < ArraySize(buyLimits); i++)
   {
      if(buyLimits[i].active)
      {
         double sl = buyLimits[i].price - (InpStopLoss * pointSize);
         double tp = buyLimits[i].price + (InpTakeProfit * pointSize);
         double ts = buyLimits[i].price + (InpTrailingStop * pointSize);
         double step = buyLimits[i].price + (InpTrailingStep * pointSize);
         
         // Verifica se o preço atual está próximo do LIMIT
         if(MathAbs(currentPrice - buyLimits[i].price) <= (5 * pointSize))
         {
            Print("ENTRADA LIMIT COMPRA: Preço=", buyLimits[i].price, 
                  " SL=", sl, " TP=", tp, " TS=", ts, " STEP=", step);
            
            // Desativa após entrada
            buyLimits[i].active = false;
            BuyLimitLevels[buyLimits[i].barIndex] = EMPTY_VALUE;
         }
      }
   }
   
   // Verifica entradas STOP (rompimento)
   for(int i = 0; i < ArraySize(buyStops); i++)
   {
      if(buyStops[i].active && currentAsk >= buyStops[i].price)
      {
         double sl = buyStops[i].price - (InpStopLoss * pointSize);
         double tp = buyStops[i].price + (InpTakeProfit * pointSize);
         double ts = buyStops[i].price + (InpTrailingStop * pointSize);
         double step = buyStops[i].price + (InpTrailingStep * pointSize);
         
         Print("ENTRADA STOP COMPRA: Preço=", buyStops[i].price, 
               " SL=", sl, " TP=", tp, " TS=", ts, " STEP=", step);
         
         buyStops[i].active = false;
         BuyStopLevels[buyStops[i].barIndex] = EMPTY_VALUE;
      }
   }
   
   // Verifica entradas LIMIT VENDA
   for(int i = 0; i < ArraySize(sellLimits); i++)
   {
      if(sellLimits[i].active)
      {
         double sl = sellLimits[i].price + (InpStopLoss * pointSize);
         double tp = sellLimits[i].price - (InpTakeProfit * pointSize);
         double ts = sellLimits[i].price - (InpTrailingStop * pointSize);
         double step = sellLimits[i].price - (InpTrailingStep * pointSize);
         
         if(MathAbs(currentPrice - sellLimits[i].price) <= (5 * pointSize))
         {
            Print("ENTRADA LIMIT VENDA: Preço=", sellLimits[i].price, 
                  " SL=", sl, " TP=", tp, " TS=", ts, " STEP=", step);
            
            sellLimits[i].active = false;
            SellLimitLevels[sellLimits[i].barIndex] = EMPTY_VALUE;
         }
      }
   }
   
   // Verifica entradas STOP VENDA
   for(int i = 0; i < ArraySize(sellStops); i++)
   {
      if(sellStops[i].active && currentPrice <= sellStops[i].price)
      {
         double sl = sellStops[i].price + (InpStopLoss * pointSize);
         double tp = sellStops[i].price - (InpTakeProfit * pointSize);
         double ts = sellStops[i].price - (InpTrailingStop * pointSize);
         double step = sellStops[i].price - (InpTrailingStep * pointSize);
         
         Print("ENTRADA STOP VENDA: Preço=", sellStops[i].price, 
               " SL=", sl, " TP=", tp, " TS=", ts, " STEP=", step);
         
         sellStops[i].active = false;
         SellStopLevels[sellStops[i].barIndex] = EMPTY_VALUE;
      }
   }
}

//--- Configura aparência do gráfico
bool ConfigureChartAppearance()
{
   if(!ChartSetInteger(0, CHART_COLOR_BACKGROUND, clrWhite)) return false;
   if(!ChartSetInteger(0, CHART_SHOW_GRID, false)) return false;
   if(!ChartSetInteger(0, CHART_MODE, CHART_CANDLES)) return false;
   if(!ChartSetInteger(0, CHART_COLOR_FOREGROUND, clrBlack)) return false;
   if(!ChartSetInteger(0, CHART_COLOR_CANDLE_BULL, clrWhite)) return false;
   if(!ChartSetInteger(0, CHART_COLOR_CANDLE_BEAR, clrWhite)) return false;
   if(!ChartSetInteger(0, CHART_COLOR_CHART_UP, clrSeaGreen)) return false;
   if(!ChartSetInteger(0, CHART_COLOR_CHART_DOWN, clrBlack)) return false;
   return true;
}
//+------------------------------------------------------------------+