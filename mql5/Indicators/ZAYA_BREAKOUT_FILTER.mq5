//+------------------------------------------------------------------+
//|                                      Zaya_Breakout_Filter.mq5    |
//|                     Filtro exato das 4 regras do @0xZayaaa       |
//+------------------------------------------------------------------+
#property copyright "Zaya Filter - Replicado para MT5"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
CTrade trade;

//------------------- INPUTS -------------------
input group "=== Configurações Gerais ==="
input double   RiskPercent          = 5.0;       // % do equity por trade (cuidado com 20x)
input double   MaxLot               = 50.0;      // Lote máximo
input int      MagicNumber          = 20261215;
input string   TradeComment         = "ZayaFilter";

input group "=== Regras do Filtro ==="
input double   VolumeMultiplier     = 2.5;       // Volume mínimo (x média 30min)
input double   StopPercent          = 1.5;       // Stop em % da entrada
input double   BreakEvenTrigger     = 0.75;      // Move stop para entrada em +X%
input int      Slippage             = 30;

input group "=== Filtro BTC ==="
input string   BTCSymbol            = "BTCUSD"; // Símbolo do BTC (ajuste conforme sua corretora)
input int      BTC_Bars_Lookback    = 2;         // Quantos candles BTC olhar

input group "=== Símbolos (deixe vazio para o gráfico atual) ==="
input string   SymbolsList          = "";        // Ex: AVAXUSDT,LINKUSDT,SUIUSDT (separado por vírgula)

//------------------- VARIÁVEIS GLOBAIS -------------------
string   symbols[];
datetime lastBarTime[];

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(Slippage);
   trade.SetTypeFillingBySymbol(_Symbol);
   
   // Processa lista de símbolos
   if(SymbolsList == "" || SymbolsList == NULL)
   {
      ArrayResize(symbols, 1);
      symbols[0] = _Symbol;
   }
   else
   {
      StringSplit(SymbolsList, ',', symbols);
      for(int i = 0; i < ArraySize(symbols); i++)
         symbols[i] = StringTrim(symbols[i]);
   }
   
   ArrayResize(lastBarTime, ArraySize(symbols));
   ArrayInitialize(lastBarTime, 0);
   
   Print("Zaya Breakout Filter iniciado | Símbolos: ", ArraySize(symbols));
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   for(int i = 0; i < ArraySize(symbols); i++)
   {
      string sym = symbols[i];
      
      // Só processa em novo candle de 15 minutos
      datetime currentBar = iTime(sym, PERIOD_M15, 0);
      if(currentBar == lastBarTime[i]) continue;
      lastBarTime[i] = currentBar;
      
      // Se já tem posição aberta neste símbolo → só gerencia
      if(PositionSelect(sym))
      {
         ManagePosition(sym);
         continue;
      }
      
      // Verifica se tem espaço (só 1 posição por símbolo)
      if(CountPositions(sym) > 0) continue;
      
      CheckEntry(sym);
   }
}

//+------------------------------------------------------------------+
//| Lógica principal de entrada                                      |
//+------------------------------------------------------------------+
void CheckEntry(string sym)
{
   // --- 1. Candle fecha fora da high/low de 15min ---
   double high15 = iHigh(sym, PERIOD_M15, 1);   // High do candle anterior
   double low15  = iLow(sym, PERIOD_M15, 1);    // Low do candle anterior
   double close  = iClose(sym, PERIOD_M15, 1);  // Close do candle que acabou de fechar
   
   bool longSignal  = (close > high15);
   bool shortSignal = (close < low15);
   
   if(!longSignal && !shortSignal) return;
   
   // --- 2. Volume ≥ 2.5x a média de 30 minutos ---
   // Em M15: média dos últimos 2 candles = 30 minutos
   double volCurrent = (double)iVolume(sym, PERIOD_M15, 1);
   double volPrev1   = (double)iVolume(sym, PERIOD_M15, 2);
   double volPrev2   = (double)iVolume(sym, PERIOD_M15, 3);
   
   double avgVolume30min = (volPrev1 + volPrev2) / 2.0;
   
   if(volCurrent < avgVolume30min * VolumeMultiplier) return;
   
   // --- 3. BTC não está andando contra o trade ---
   if(!CheckBTCFilter(longSignal)) return;
   
   // --- Tudo ok → Calcula lote e abre ---
   double entryPrice = longSignal ? SymbolInfoDouble(sym, SYMBOL_ASK) : SymbolInfoDouble(sym, SYMBOL_BID);
   double stopDistance = entryPrice * (StopPercent / 100.0);
   
   double sl, tp = 0; // Sem TP fixo (ele saía no movimento)
   
   if(longSignal)
   {
      sl = entryPrice - stopDistance;
      double lots = CalculateLots(sym, entryPrice, sl);
      if(lots > 0)
      {
         if(trade.Buy(lots, sym, entryPrice, sl, tp, TradeComment))
            Print("LONG aberto | ", sym, " | Vol x", DoubleToString(volCurrent/avgVolume30min, 1));
      }
   }
   else
   {
      sl = entryPrice + stopDistance;
      double lots = CalculateLots(sym, entryPrice, sl);
      if(lots > 0)
      {
         if(trade.Sell(lots, sym, entryPrice, sl, tp, TradeComment))
            Print("SHORT aberto | ", sym, " | Vol x", DoubleToString(volCurrent/avgVolume30min, 1));
      }
   }
}

//+------------------------------------------------------------------+
//| Filtro de BTC                                                    |
//+------------------------------------------------------------------+
bool CheckBTCFilter(bool isLong)
{
   if(BTCSymbol == "" || BTCSymbol == NULL) return true; // Desativado
   
   // Verifica se o BTC está se movendo contra
   double btcClose0 = iClose(BTCSymbol, PERIOD_M15, 1);
   double btcClose1 = iClose(BTCSymbol, PERIOD_M15, 1 + BTC_Bars_Lookback);
   
   double btcChange = (btcClose0 - btcClose1) / btcClose1 * 100.0;
   
   if(isLong)
   {
      // Long: BTC não pode estar caindo forte
      if(btcChange < -0.3) return false; // BTC caiu mais de 0.3% → bloqueia long
   }
   else
   {
      // Short: BTC não pode estar subindo forte
      if(btcChange > 0.3) return false; // BTC subiu mais de 0.3% → bloqueia short
   }
   
   return true;
}

//+------------------------------------------------------------------+
//| Gerenciamento de posição (Break Even)                            |
//+------------------------------------------------------------------+
void ManagePosition(string sym)
{
   if(!PositionSelect(sym)) return;
   
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   double currentSL = PositionGetDouble(POSITION_SL);
   long   type      = PositionGetInteger(POSITION_TYPE);
   double currentPrice = (type == POSITION_TYPE_BUY) ? 
                         SymbolInfoDouble(sym, SYMBOL_BID) : 
                         SymbolInfoDouble(sym, SYMBOL_ASK);
   
   double profitPercent = 0;
   
   if(type == POSITION_TYPE_BUY)
      profitPercent = (currentPrice - openPrice) / openPrice * 100.0;
   else
      profitPercent = (openPrice - currentPrice) / openPrice * 100.0;
   
   // Move para Break Even quando atingir +0.75%
   if(profitPercent >= BreakEvenTrigger)
   {
      double newSL = openPrice;
      
      // Só move se ainda não estiver em BE ou melhor
      bool needMove = false;
      if(type == POSITION_TYPE_BUY && currentSL < openPrice - (openPrice * 0.0005))
         needMove = true;
      if(type == POSITION_TYPE_SELL && currentSL > openPrice + (openPrice * 0.0005))
         needMove = true;
      
      if(needMove)
      {
         trade.PositionModify(sym, newSL, 0);
         Print("Break Even ativado em ", sym, " | Lucro: ", DoubleToString(profitPercent, 2), "%");
      }
   }
}

//+------------------------------------------------------------------+
//| Cálculo de lote baseado em risco                                 |
//+------------------------------------------------------------------+
double CalculateLots(string sym, double entry, double sl)
{
   double riskMoney = AccountInfoDouble(ACCOUNT_EQUITY) * (RiskPercent / 100.0);
   double tickSize  = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   double tickValue = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
   double point     = SymbolInfoDouble(sym, SYMBOL_POINT);
   
   if(tickSize == 0 || tickValue == 0) return 0;
   
   double slDistance = MathAbs(entry - sl);
   double ticks = slDistance / tickSize;
   double riskPerLot = ticks * tickValue;
   
   if(riskPerLot <= 0) return 0;
   
   double lots = riskMoney / riskPerLot;
   
   // Normaliza
   double minLot = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
   double maxLot = MathMin(SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX), MaxLot);
   double step   = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
   
   lots = MathFloor(lots / step) * step;
   lots = MathMax(minLot, MathMin(maxLot, lots));
   
   return NormalizeDouble(lots, 2);
}

//+------------------------------------------------------------------+
//| Conta posições do símbolo                                        |
//+------------------------------------------------------------------+
int CountPositions(string sym)
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PositionGetSymbol(i) == sym && PositionGetInteger(POSITION_MAGIC) == MagicNumber)
         count++;
   }
   return count;
}

//+------------------------------------------------------------------+
string StringTrim(string str)
{
   StringTrimLeft(str);
   StringTrimRight(str);
   return str;
}
//+------------------------------------------------------------------+