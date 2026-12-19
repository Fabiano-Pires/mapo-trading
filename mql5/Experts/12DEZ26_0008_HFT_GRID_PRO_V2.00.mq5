//+------------------------------------------------------------------+
//|                              HFT_GRID_PRO_V2.mq5                 |
//|      Grid de breakout com freio de frequencia e custo real         |
//|      Reparado por MetaTrader Assistant a partir do V1              |
//+------------------------------------------------------------------+
#property copyright "HFT Grid Pro V2 - MetaTrader Assistant"
#property version   "2.00"
#property strict

#include <Trade\Trade.mqh>

//--- INPUTS
input group "=== GRID CONFIG ==="
input int      InpGridOrders      = 10;        // Teto de ordens pendentes simultaneas (agora USADO)
input double   InpGridDistanceATR = 0.5;       // Distancia entre niveis (x ATR)
input int      InpATRPeriod      = 14;
input double   InpTakeProfitATR   = 1.5;       // TP (x ATR) - payoff 1.5:1 sobre o SL
input double   InpStopLossATR     = 1.0;       // SL (x ATR) - obrigatorio

input group "=== FILTRO DE TENDENCIA ==="
input bool     InpUseTrendFilter = true;
input int      InpTrendEMA       = 50;
input ENUM_TIMEFRAMES InpTrendTF = PERIOD_M15;

input group "=== SEGURANCA ==="
input double   InpMaxSpreadPts   = 150.0;      // Spread REAL (ask-bid) maximo em pontos
input int      InpMaxPositions   = 3;          // Teto de posicoes abertas
input double   InpLotSize        = 0.01;
input int      InpSlippage       = 150;        // Desvio maximo em pontos
input double   InpTPvsSpreadMin  = 4.0;        // TP minimo em multiplos do spread real
input double   InpPerdaMaxDiaPct = 3.0;       // Trava de perda diaria (% do saldo)
input ulong    InpMagicNumber   = 20260101;
input bool     InpLog           = true;        // Imprime diagnostico no journal

//--- GLOBAIS
CTrade         trade;
int            g_atrHandle = INVALID_HANDLE;
int            g_emaHandle = INVALID_HANDLE;
double         g_atr[], g_ema[];
datetime       g_ultimaBarra = 0;
string         g_motivo = "INICIO";

//+------------------------------------------------------------------+
//| Spread real em pontos. SYMBOL_SPREAD retorna 0 em sintetico e     |
//| por isso nao serve como gate: ask-bid e a unica medida valida.    |
//+------------------------------------------------------------------+
double SpreadPts()
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0 || ask <= bid) return 0.0;
   return (ask - bid) / _Point;
  }

double DistanciaMinima()
  {
   double stops = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minimo = MathMax(stops, SpreadPts()) + 20.0;
   return minimo * _Point;
  }

int CountPositions()
  {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagicNumber) continue;
      count++;
     }
   return count;
  }

int CountPendentes()
  {
   int count = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if(OrderGetInteger(ORDER_MAGIC) != (long)InpMagicNumber) continue;
      count++;
     }
   return count;
  }

// Resultado fechado do dia para este magic (trava de perda diaria).
double ResultadoHoje()
  {
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   datetime ini = StructToTime(dt);
   if(!HistorySelect(ini, TimeCurrent())) return 0.0;
   double total = 0.0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong tk = HistoryDealGetTicket(i);
      if(tk == 0) continue;
      if(HistoryDealGetInteger(tk, DEAL_MAGIC) != (long)InpMagicNumber) continue;
      if(HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
      if((ENUM_DEAL_ENTRY)HistoryDealGetInteger(tk, DEAL_ENTRY) != DEAL_ENTRY_OUT) continue;
      total += HistoryDealGetDouble(tk, DEAL_PROFIT) + HistoryDealGetDouble(tk, DEAL_SWAP) + HistoryDealGetDouble(tk, DEAL_COMMISSION);
     }
   return total;
  }

void CancelarPendentes()
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if(OrderGetInteger(ORDER_MAGIC) != (long)InpMagicNumber) continue;
      trade.OrderDelete(ticket);
     }
  }

bool NivelExiste(const double preco, const ENUM_ORDER_TYPE tipo, const double tol)
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if(OrderGetInteger(ORDER_MAGIC) != (long)InpMagicNumber) continue;
      if((ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE) != tipo) continue;
      if(MathAbs(OrderGetDouble(ORDER_PRICE_OPEN) - preco) < tol) return true;
     }
   return false;
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   if(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) != SYMBOL_TRADE_MODE_FULL)
     {
      Print("Symbol ", _Symbol, " nao permite negociacao total. EA encerrado.");
      return(INIT_FAILED);
     }

   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_atrHandle = iATR(_Symbol, PERIOD_CURRENT, InpATRPeriod);
   g_emaHandle = iMA(_Symbol, InpTrendTF, InpTrendEMA, 0, MODE_EMA, PRICE_CLOSE);
   if(g_atrHandle == INVALID_HANDLE || g_emaHandle == INVALID_HANDLE)
     {
      if(g_atrHandle != INVALID_HANDLE) IndicatorRelease(g_atrHandle);
      if(g_emaHandle != INVALID_HANDLE) IndicatorRelease(g_emaHandle);
      Print("Erro ao criar indicadores.");
      return(INIT_FAILED);
     }

   ArraySetAsSeries(g_atr, true);
   ArraySetAsSeries(g_ema, true);

   PrintFormat("HFT_GRID_PRO_V2 | spread real %.0f pts | teto pendentes %d | teto posicoes %d | TP %.2f ATR / SL %.2f ATR | desvio %d pts",
               SpreadPts(), InpGridOrders, InpMaxPositions, InpTakeProfitATR, InpStopLossATR, InpSlippage);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   if(g_atrHandle != INVALID_HANDLE) IndicatorRelease(g_atrHandle);
   if(g_emaHandle != INVALID_HANDLE) IndicatorRelease(g_emaHandle);
  }

//+------------------------------------------------------------------+
void ColocarEscada(const double atr, const double spPts)
  {
   double minDist  = DistanciaMinima();
   double gridDist = MathMax(atr * InpGridDistanceATR, minDist);
   double tpDist   = MathMax(atr * InpTakeProfitATR, InpTPvsSpreadMin * spPts * _Point);
   double slDist   = MathMax(atr * InpStopLossATR, 2.0 * spPts * _Point);

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0) return;

   int trend = 0;
   if(InpUseTrendFilter)
     {
      double fech = iClose(_Symbol, InpTrendTF, 1);
      if(fech > g_ema[1]) trend = 1;
      else if(fech < g_ema[1]) trend = -1;
     }

   // Recolhe niveis que sairam da escada atual: evita ordem velha encalhada
   // enchendo depois que o preco ja foi para outro lado.
   double tol = gridDist * 0.5;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if(OrderGetInteger(ORDER_MAGIC) != (long)InpMagicNumber) continue;
      ENUM_ORDER_TYPE ot = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      double op = OrderGetDouble(ORDER_PRICE_OPEN);
      bool manter = false;
      for(int k = 1; k <= InpGridOrders; k++)
        {
         if(ot == ORDER_TYPE_BUY_STOP && trend >= 0 && MathAbs(op - (ask + k * gridDist)) < tol) { manter = true; break; }
         if(ot == ORDER_TYPE_SELL_STOP && trend <= 0 && MathAbs(op - (bid - k * gridDist)) < tol) { manter = true; break; }
        }
      if(!manter) trade.OrderDelete(ticket);
     }

   int colocadas = 0;
   for(int k = 1; k <= InpGridOrders; k++)
     {
      if(CountPendentes() >= InpGridOrders) break;

      if(trend >= 0)
        {
         double preco = NormalizeDouble(ask + k * gridDist, _Digits);
         if(!NivelExiste(preco, ORDER_TYPE_BUY_STOP, tol))
           {
            double sl = NormalizeDouble(preco - slDist, _Digits);
            double tp = NormalizeDouble(preco + tpDist, _Digits);
            if(trade.BuyStop(InpLotSize, preco, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "HFT_BUY")) colocadas++;
           }
        }
      if(trend <= 0)
        {
         double preco = NormalizeDouble(bid - k * gridDist, _Digits);
         if(!NivelExiste(preco, ORDER_TYPE_SELL_STOP, tol))
           {
            double sl = NormalizeDouble(preco + slDist, _Digits);
            double tp = NormalizeDouble(preco - tpDist, _Digits);
            if(trade.SellStop(InpLotSize, preco, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "HFT_SELL")) colocadas++;
           }
        }
     }

   if(InpLog)
      PrintFormat("HFT_GRID_PRO_V2 | spread %.0f | grid %.0f | TP %.0f | SL %.0f | trend %+d | pendentes %d | pos %d | novas %d",
                  spPts, gridDist / _Point, tpDist / _Point, slDist / _Point, trend, CountPendentes(), CountPositions(), colocadas);
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED) || !AccountInfoInteger(ACCOUNT_TRADE_ALLOWED)) return;

   double sp = SpreadPts();
   if(sp <= 0.0) { g_motivo = "SPREAD ZERADO"; return; }
   if(sp > InpMaxSpreadPts) { g_motivo = StringFormat("SPREAD %.0f > %.0f", sp, InpMaxSpreadPts); return; }

   double hoje = ResultadoHoje();
   if(InpPerdaMaxDiaPct > 0.0)
     {
      double limite = -AccountInfoDouble(ACCOUNT_BALANCE) * InpPerdaMaxDiaPct / 100.0;
      if(hoje <= limite)
        {
         CancelarPendentes();
         g_motivo = StringFormat("PERDA DIA %.2f <= %.2f", hoje, limite);
         return;
        }
     }

   if(CopyBuffer(g_atrHandle, 0, 0, 2, g_atr) < 2) return;
   if(CopyBuffer(g_emaHandle, 0, 0, 2, g_ema) < 2) return;
   double atr = g_atr[1];
   if(atr <= 0.0) return;

   int pos = CountPositions();
   if(pos >= InpMaxPositions)
     {
      // Teto de posicoes atingido: recolhe a escada, senao os pendentes ja
      // colocados continuam enchendo depois do limite.
      CancelarPendentes();
      g_motivo = StringFormat("MAX POS %d/%d - pendentes recolhidas", pos, InpMaxPositions);
      return;
     }

   // Reprecifica a escada uma vez por barra. Sem isso o gridDist muda a cada
   // tick e vira uma ordem nova por tick.
   datetime barra = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(barra == g_ultimaBarra) return;
   g_ultimaBarra = barra;

   ColocarEscada(atr, sp);
   g_motivo = "ESCADA OK";
  }
//+------------------------------------------------------------------+
