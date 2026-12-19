//+------------------------------------------------------------------+
//|                              HFT_GRID_SAFE_V2.mq5                |
//|                   Grid Scalper com Proteção de Memória           |
//+------------------------------------------------------------------+
#property copyright "HFT Grid Safe V2"
#property version   "2.00"
#property strict

#include <Trade\Trade.mqh>

//--- INPUTS
input group "=== GRID CONFIG ==="
input int      InpGridOrders      = 5;         // Reduzi para 5 para segurança inicial
input double   InpGridDistanceATR = 1.0;       // Distância maior para evitar ruído
input int      InpATRPeriod       = 14;        
input double   InpTakeProfitATR   = 0.5;       
input double   InpStopLossATR     = 2.0;       // SL obrigatório

input group "=== FILTRO DE TENDÊNCIA ==="
input bool     InpUseTrendFilter  = true;      
input int      InpTrendEMA        = 50;        
input ENUM_TIMEFRAMES InpTrendTF  = PERIOD_M15; // Corrigido para ENUM

input group "=== SEGURANÇA ==="
input double   InpMaxSpreadPts    = 10;        // Não opera se spread > 10 pontos
input int      InpMaxPositions    = 3;         // Limite rígido de posições
input double   InpLotSize         = 0.01;      
input ulong    InpMagicNumber     = 20260101;

//--- GLOBAIS
CTrade         trade;
int            g_atrHandle = INVALID_HANDLE;
int            g_emaHandle = INVALID_HANDLE;
double         g_atr[], g_ema[];
int            g_stopLevelPts = 0;

//+------------------------------------------------------------------+
int OnInit()
  {
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(10);
   trade.SetTypeFillingBySymbol(_Symbol);
   
   // 1. Criar handles APENAS UMA VEZ (Segurança de Memória)
   g_atrHandle = iATR(_Symbol, PERIOD_CURRENT, InpATRPeriod);
   g_emaHandle = iMA(_Symbol, InpTrendTF, InpTrendEMA, 0, MODE_EMA, PRICE_CLOSE);
   
   if(g_atrHandle == INVALID_HANDLE || g_emaHandle == INVALID_HANDLE)
     {
      Print("Erro ao criar indicadores!");
      return(INIT_FAILED);
     }
   
   // 2. Verificar Stop Level da corretora
   g_stopLevelPts = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   if(g_stopLevelPts == 0) g_stopLevelPts = 10; // Fallback de segurança
   
   ArrayResize(g_atr, 10);
   ArrayResize(g_ema, 10);
   
   Print("Robô Iniciado com Segurança. StopLevel mínimo: ", g_stopLevelPts, " pontos.");
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   if(g_atrHandle != INVALID_HANDLE) IndicatorRelease(g_atrHandle);
   if(g_emaHandle != INVALID_HANDLE) IndicatorRelease(g_emaHandle);
  }

void OnTick()
  {
   // 1. Atualizar dados dos indicadores (Copiar, não criar)
   if(CopyBuffer(g_atrHandle, 0, 0, 2, g_atr) <= 0) return;
   if(CopyBuffer(g_emaHandle, 0, 0, 2, g_ema) <= 0) return;
   
   double atr = g_atr[1]; // Usar o candle fechado (índice 1)
   if(atr <= 0) return;

   // 2. Filtro de Spread (Segurança)
   long spread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spread > InpMaxSpreadPts) return;

   // 3. Contar posições
   if(CountPositions() >= InpMaxPositions) return;

   // 4. Lógica do Grid
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   
   // Distância mínima segura
   double minDistance = (g_stopLevelPts + 5) * _Point; 
   double gridDist = MathMax(atr * InpGridDistanceATR, minDistance);
   double tpDist = atr * InpTakeProfitATR;
   double slDist = atr * InpStopLossATR;

   int trend = 0;
   if(InpUseTrendFilter)
     {
      double close = iClose(_Symbol, InpTrendTF, 1);
      if(close > g_ema[1]) trend = 1;
      else if(close < g_ema[1]) trend = -1;
     }

   // Colocar Ordens (Exemplo simplificado e seguro)
   // BUY STOP
   double buyPrice = ask + gridDist;
   if(trend >= 0 && !OrderExists(buyPrice, ORDER_TYPE_BUY_STOP))
     {
      trade.BuyStop(InpLotSize, buyPrice, _Symbol, buyPrice - slDist, buyPrice + tpDist, ORDER_TIME_GTC, 0, "HFT_BUY");
     }

   // SELL STOP
   double sellPrice = bid - gridDist;
   if(trend <= 0 && !OrderExists(sellPrice, ORDER_TYPE_SELL_STOP))
     {
      trade.SellStop(InpLotSize, sellPrice, _Symbol, sellPrice + slDist, sellPrice - tpDist, ORDER_TIME_GTC, 0, "HFT_SELL");
     }
  }

bool OrderExists(double price, ENUM_ORDER_TYPE type)
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0) continue;
      if(OrderGetInteger(ORDER_MAGIC) != InpMagicNumber) continue;
      if(OrderGetInteger(ORDER_TYPE) != type) continue;
      
      double op = OrderGetDouble(ORDER_PRICE_OPEN);
      if(MathAbs(op - price) < _Point * 2) return true;
     }
   return false;
  }

int CountPositions()
  {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket > 0 && PositionGetInteger(POSITION_MAGIC) == InpMagicNumber) count++;
     }
   return count;
  }