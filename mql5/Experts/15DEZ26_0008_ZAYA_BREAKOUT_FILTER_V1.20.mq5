//+------------------------------------------------------------------+
//|                                      Zaya_Breakout_Filter.mq5    |
//|                     Filtro exato das 4 regras do @0xZayaaa       |
//|                                                                  |
//|  v1.20 - Correcoes (mantidos os nomes originais dos inputs):      |
//|   1) Rompimento: compara o CLOSE do candle fechado com o          |
//|      HIGH/LOW da caixa ANTERIOR. A v1.0 comparava o close com o   |
//|      high/low do MESMO candle (condicao impossivel -> 0 trades).  |
//|   2) Volume medio zero nao gera mais divisao por zero.            |
//|   3) SymbolSelect() em todos os simbolos usados.                  |
//|   4) Filtro BTC nao reprova quando nao ha dado do BTC.            |
//|   5) Gestao percorre todas as posicoes do simbolo/magic.          |
//|   6) Diagnostico com contadores de sinal/bloqueio/entrada.        |
//+------------------------------------------------------------------+
#property copyright "Zaya Filter - Replicado para MT5"
#property version   "1.20"
#property strict

#include <Trade\Trade.mqh>
CTrade trade;

//------------------- INPUTS -------------------
input group "=== Configuracoes Gerais ==="
input double   RiskPercent          = 5.0;       // % do equity por trade (cuidado com 20x)
input double   MaxLot               = 50.0;      // Lote maximo
input int      MagicNumber          = 20261215;
input string   TradeComment         = "ZayaFilter";

input group "=== Regras do Filtro ==="
input int      RangeBars            = 1;         // Barras da caixa (high/low) a ser rompida
input double   VolumeMultiplier     = 2.5;       // Volume minimo (x media 30min)
input double   StopPercent          = 1.5;       // Stop em % da entrada
input double   BreakEvenTrigger     = 0.75;      // Move stop para entrada em +X%
input int      Slippage             = 30;

input group "=== Filtro BTC ==="
input string   BTCSymbol            = "BTCUSD";  // Simbolo do BTC (ajuste conforme sua corretora)
input int      BTC_Bars_Lookback    = 2;         // Quantos candles BTC olhar
input double   BTC_MaxAdversePct    = 0.3;       // % maxima de movimento contrario no BTC

input group "=== Simbolos (deixe vazio para o grafico atual) ==="
input string   SymbolsList          = "";        // Ex: AVAXUSDT,LINKUSDT,SUIUSDT (separado por virgula)

input group "=== Diagnostico ==="
input bool     PrintDiag            = true;      // Loga cada sinal/bloqueio (util no backtest)

//------------------- VARIAVEIS GLOBAIS -------------------
string   symbols[];
datetime lastBarTime[];

int      g_sinais  = 0;   // candles que romperam a caixa
int      g_volBloq = 0;   // bloqueados pelo filtro de volume
int      g_btcBloq = 0;   // bloqueados pelo filtro BTC
int      g_entradas = 0;  // ordens aceitas
int      g_recusas  = 0;  // ordens recusadas pela corretora

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(Slippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   // Processa lista de simbolos
   if(SymbolsList == "")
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

   // Sem SymbolSelect o simbolo pode nao ter historico (e o teste fica mudo)
   for(int i = 0; i < ArraySize(symbols); i++)
     {
      if(!SymbolSelect(symbols[i], true))
         PrintFormat("AVISO: simbolo '%s' nao encontrado. Corrija o input SymbolsList.", symbols[i]);
     }
   if(BTCSymbol != "" && !SymbolSelect(BTCSymbol, true))
      PrintFormat("AVISO: BTCSymbol '%s' nao encontrado. O filtro BTC sera ignorado.", BTCSymbol);

   Print("Zaya Breakout Filter v1.20 iniciado | Simbolos: ", ArraySize(symbols),
         " | Filtro BTC: ", (BTCSymbol == "") ? "OFF" : BTCSymbol);
   if(MQLInfoInteger(MQL_TESTER))
      Print("BACKTEST: use o modelo 'Cada tick com ticks reais'. Sem volume real o filtro de volume bloqueia tudo.");

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(PrintDiag)
      PrintFormat("ZAYA v1.20 RESUMO | Rompimentos:%d | Bloqueio volume:%d | Bloqueio BTC:%d | Entradas:%d | Recusas:%d",
                  g_sinais, g_volBloq, g_btcBloq, g_entradas, g_recusas);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   for(int i = 0; i < ArraySize(symbols); i++)
     {
      string sym = symbols[i];

      // So processa em novo candle de 15 minutos
      datetime currentBar = iTime(sym, PERIOD_M15, 0);
      if(currentBar == 0) continue;               // simbolo sem historico
      if(currentBar == lastBarTime[i]) continue;
      lastBarTime[i] = currentBar;

      // Se ja tem posicao aberta neste simbolo -> so gerencia
      if(CountPositions(sym) > 0)
        {
         ManagePosition(sym);
         continue;
        }

      CheckEntry(sym);
     }
}

//+------------------------------------------------------------------+
//| Logica principal de entrada                                      |
//+------------------------------------------------------------------+
void CheckEntry(string sym)
{
   // --- 1. Candle fecha fora da high/low da caixa ANTERIOR ---
   //     (na v1.0 o close era comparado com o high/low do proprio candle,
   //      o que nunca acontece e por isso nenhuma ordem era aberta)
   int    firstBar = 2;                        // barra anterior ao candle de sinal
   int    lastBar  = 1 + MathMax(1, RangeBars);
   double highBox  = 0.0, lowBox = DBL_MAX;

   for(int k = firstBar; k <= lastBar; k++)
     {
      double h = iHigh(sym, PERIOD_M15, k);
      double l = iLow(sym, PERIOD_M15, k);
      if(h <= 0.0 || l <= 0.0) return;          // historico insuficiente
      if(h > highBox) highBox = h;
      if(l < lowBox)  lowBox  = l;
     }

   double close = iClose(sym, PERIOD_M15, 1);
   if(close <= 0.0) return;

   bool longSignal  = (close > highBox);
   bool shortSignal = (close < lowBox);

   if(!longSignal && !shortSignal) return;

   g_sinais++;
   int dg = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   if(PrintDiag)
      PrintFormat("SINAL %s | close=%.*f | caixa[%.*f .. %.*f]",
                  (longSignal ? "LONG" : "SHORT"), dg, close, dg, lowBox, dg, highBox);

   // --- 2. Volume >= 2.5x a media de 30 minutos ---
   // Em M15: media dos ultimos 2 candles = 30 minutos
   double volCurrent = (double)iVolume(sym, PERIOD_M15, 1);
   double volPrev1   = (double)iVolume(sym, PERIOD_M15, 2);
   double volPrev2   = (double)iVolume(sym, PERIOD_M15, 3);
   double avgVolume30min = (volPrev1 + volPrev2) / 2.0;

   if(avgVolume30min <= 0.0)
     {
      if(PrintDiag) PrintFormat("BLOQ %s | volume medio = 0 (modelo de teste sem volume real?)", sym);
      g_volBloq++;
      return;
     }
   if(volCurrent < avgVolume30min * VolumeMultiplier)
     {
      if(PrintDiag)
         PrintFormat("BLOQ %s | volume %.0f < %.1fx de %.0f", sym, volCurrent, VolumeMultiplier, avgVolume30min);
      g_volBloq++;
      return;
     }

   // --- 3. BTC nao esta andando contra o trade ---
   if(!CheckBTCFilter(longSignal))
     {
      if(PrintDiag) PrintFormat("BLOQ %s | filtro BTC contra o trade", sym);
      g_btcBloq++;
      return;
     }

   // --- Tudo ok -> Calcula lote e abre ---
   double entryPrice = longSignal ? SymbolInfoDouble(sym, SYMBOL_ASK) : SymbolInfoDouble(sym, SYMBOL_BID);
   if(entryPrice <= 0.0) return;

   double stopDistance = entryPrice * (StopPercent / 100.0);
   double minStop = (double)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL) * SymbolInfoDouble(sym, SYMBOL_POINT);
   if(stopDistance < minStop) stopDistance = minStop;

   double sl = longSignal ? entryPrice - stopDistance : entryPrice + stopDistance;
   sl = NormalizeDouble(sl, dg);

   double lots = CalculateLots(sym, entryPrice, sl);
   if(lots <= 0.0) return;

   bool ok = longSignal ? trade.Buy(lots, sym, 0.0, sl, 0.0, TradeComment)
                        : trade.Sell(lots, sym, 0.0, sl, 0.0, TradeComment);

   if(ok && trade.ResultRetcode() == TRADE_RETCODE_DONE)
     {
      g_entradas++;
      Print("LONG/SHORT aberto | ", sym, " | lote ", DoubleToString(lots, 2),
            " | Vol x", DoubleToString(volCurrent / avgVolume30min, 1));
     }
   else
     {
      g_recusas++;
      if(PrintDiag)
         PrintFormat("RECUSA %s | retcode=%d (%s)", sym, trade.ResultRetcode(), trade.ResultRetcodeDescription());
     }
}

//+------------------------------------------------------------------+
//| Filtro de BTC                                                    |
//+------------------------------------------------------------------+
bool CheckBTCFilter(bool isLong)
{
   if(BTCSymbol == "") return true; // Desativado

   double btcClose0 = iClose(BTCSymbol, PERIOD_M15, 1);
   double btcClose1 = iClose(BTCSymbol, PERIOD_M15, 1 + MathMax(1, BTC_Bars_Lookback));

   // Sem dado do BTC nao ha como filtrar: nao bloqueia (antes: divisao por zero)
   if(btcClose0 <= 0.0 || btcClose1 <= 0.0) return true;

   double btcChange = (btcClose0 - btcClose1) / btcClose1 * 100.0;

   if(isLong  && btcChange < -BTC_MaxAdversePct) return false; // BTC caiu forte -> bloqueia long
   if(!isLong && btcChange >  BTC_MaxAdversePct) return false; // BTC subiu forte -> bloqueia short

   return true;
}

//+------------------------------------------------------------------+
//| Gerenciamento de posicao (Break Even)                            |
//+------------------------------------------------------------------+
void ManagePosition(string sym)
{
   int dg = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != sym) continue;
      if((int)PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;

      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentSL = PositionGetDouble(POSITION_SL);
      double currentTP = PositionGetDouble(POSITION_TP);
      long   type      = PositionGetInteger(POSITION_TYPE);
      if(openPrice <= 0.0) continue;

      double currentPrice = (type == POSITION_TYPE_BUY) ? SymbolInfoDouble(sym, SYMBOL_BID)
                                                        : SymbolInfoDouble(sym, SYMBOL_ASK);
      if(currentPrice <= 0.0) continue;

      double profitPercent = (type == POSITION_TYPE_BUY) ? (currentPrice - openPrice) / openPrice * 100.0
                                                         : (openPrice - currentPrice) / openPrice * 100.0;

      // Move para Break Even quando atingir +X%
      if(profitPercent < BreakEvenTrigger) continue;

      double tol = openPrice * 0.0005;
      bool needMove = false;
      if(type == POSITION_TYPE_BUY  && (currentSL < openPrice - tol || currentSL == 0.0)) needMove = true;
      if(type == POSITION_TYPE_SELL && (currentSL > openPrice + tol || currentSL == 0.0)) needMove = true;
      if(!needMove) continue;

      double newSL = NormalizeDouble(openPrice, dg);
      if(trade.PositionModify(tk, newSL, currentTP))
         PrintFormat("Break Even em %s | lucro %.2f%%", sym, profitPercent);
     }
}

//+------------------------------------------------------------------+
//| Calculo de lote baseado em risco                                 |
//+------------------------------------------------------------------+
double CalculateLots(string sym, double entry, double sl)
{
   double riskMoney = AccountInfoDouble(ACCOUNT_EQUITY) * (RiskPercent / 100.0);
   double tickSize  = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   double tickValue = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);

   if(tickSize <= 0.0 || tickValue <= 0.0) return 0.0;

   double slDistance = MathAbs(entry - sl);
   double ticks = slDistance / tickSize;
   double riskPerLot = ticks * tickValue;

   if(riskPerLot <= 0.0) return 0.0;

   double lots = riskMoney / riskPerLot;

   // Normaliza
   double minLot = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
   double maxLot = MathMin(SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX), MaxLot);
   double step   = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) step = 0.01;

   lots = MathFloor(lots / step) * step;
   lots = MathMax(minLot, MathMin(maxLot, lots));

   int dgLot = 2;
   if(step >= 1.0)       dgLot = 0;
   else if(step >= 0.1)  dgLot = 1;
   else if(step >= 0.01) dgLot = 2;
   else                  dgLot = 3;

   return NormalizeDouble(lots, dgLot);
}

//+------------------------------------------------------------------+
//| Conta posicoes do simbolo                                        |
//+------------------------------------------------------------------+
int CountPositions(string sym)
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == sym && (int)PositionGetInteger(POSITION_MAGIC) == MagicNumber)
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
