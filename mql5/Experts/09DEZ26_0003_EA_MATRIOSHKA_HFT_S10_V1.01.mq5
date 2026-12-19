//+------------------------------------------------------------------+
//|                                          EA_Matrioshka_HFT_S10.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa HFT - Fabiano Correia Pires Monteiro"
#property version   "1.01"
#property strict

#include <Trade\Trade.mqh>

//--- Inputs
input group "=== CONFIGURAÇÃO HFT ==="
input double InpLoteFixo         = 0.01;      // Lote fixo (0 = usar percentual)
input double InpPercentualRisco  = 1.0;       // % do saldo por operação (se lote = 0)
input int    InpStopLoss         = 15;        // Stop Loss em pontos
input int    InpTakeProfit       = 45;        // Take Profit em pontos (ratio 1:3)
input int    InpTrailingStop     = 10;        // Trailing Stop (0 = desligado)
input int    InpTrailingStep     = 5;         // Passo do Trailing Stop

input group "=== ESTRATÉGIA S10 ==="
input int    InpCandlesS10       = 3;         // Candles S10 consecutivos para sinal
input double InpMinimoVolatilidade = 0.0005;  // Volatilidade mínima (range médio S10)
input int    InpMaxOperacoesDia  = 20;        // Máximo de operações por dia
input int    InpHorarioInicio    = 800;       // Horário início (HHMM)
input int    InpHorarioFim       = 2200;      // Horário fim (HHMM)

input group "=== PROTEÇÃO DE BANCA (CONCURSO) ==="
input double InpMaxDrawdownDiario = 5.0;      // % Max de perda no dia (para o EA se não perder a banca)
input int    InpMaxSpread        = 15;        // Spread máximo em pontos para operar

input group "=== FILTROS ==="
input bool   InpUsarFiltroTendencia = true;   // Filtrar contra tendência M15
input int    InpPeriodoTendencia = 14;        // Período da média de tendência

input group "=== GERENCIAMENTO ==="
input int    InpMagicNumber      = 202610;    // Magic Number
input string InpComentario       = "Matrioshka HFT S10"; 

//--- Variáveis globais
CTrade         trade;
int            g_handleMA;
datetime       g_lastBarTime = 0;
int            g_operacoesHoje = 0;
datetime       g_ultimoDia = 0;
double         g_saldoInicial = 0;
int            g_current_block = -1;

// Estrutura para candles de 10 segundos
struct CandleS10
{
   datetime time;
   double   open;
   double   high;
   double   low;
   double   close;
   long     volume;
};

CandleS10    g_candlesS10[];
int          g_totalCandlesS10 = 0;

//+------------------------------------------------------------------+
int OnInit()
{
   // Configura o objeto de trade (Auto-detecta modo de preenchimento da Headway)
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(10);
   
   long fill_mode = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((fill_mode & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK) 
      trade.SetTypeFilling(ORDER_FILLING_FOK);
   else if((fill_mode & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC) 
      trade.SetTypeFilling(ORDER_FILLING_IOC);
   else 
      trade.SetTypeFilling(ORDER_FILLING_RETURN);
      
   trade.SetAsyncMode(false);
   
   // CORREÇÃO 3: iMA retorna HANDLE, não valor. Criamos o handle aqui.
   g_handleMA = iMA(_Symbol, PERIOD_M15, InpPeriodoTendencia, 0, MODE_EMA, PRICE_CLOSE);
   if(g_handleMA == INVALID_HANDLE)
     {
      Print("Erro ao criar handle iMA: ", GetLastError());
      return(INIT_FAILED);
     }
   
   // CORREÇÃO 1: ArrayInitialize não funciona com structs. Usamos loop ou deixamos zerar.
   ArrayResize(g_candlesS10, 10);
   for(int i=0; i<10; i++) {
      g_candlesS10[i].time = 0;
      g_candlesS10[i].open = 0;
      g_candlesS10[i].high = 0;
      g_candlesS10[i].low = 0;
      g_candlesS10[i].close = 0;
      g_candlesS10[i].volume = 0;
   }
   
   g_saldoInicial = AccountInfoDouble(ACCOUNT_BALANCE);
   g_ultimoDia = 0;
   g_operacoesHoje = 0;
   
   Print("=== EA Matrioshka HFT S10 Iniciado (Headway Ready) ===");
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   if(g_handleMA != INVALID_HANDLE) IndicatorRelease(g_handleMA);
   Print("=== EA Finalizado. Operações hoje: ", g_operacoesHoje, " ===");
}

void OnTick()
{
   // 1. Controle de Dia e Drawdown Diário (Proteção de Banca)
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   datetime hoje = StringToTime(IntegerToString(dt.year) + "." + IntegerToString(dt.mon) + "." + IntegerToString(dt.day));
   
   if(hoje != g_ultimoDia) {
      g_ultimoDia = hoje;
      g_operacoesHoje = 0;
      g_saldoInicial = AccountInfoDouble(ACCOUNT_BALANCE);
   }
   
   double saldoAtual = AccountInfoDouble(ACCOUNT_BALANCE);
   double drawdownPct = ((g_saldoInicial - saldoAtual) / g_saldoInicial) * 100.0;
   
   if(drawdownPct >= InpMaxDrawdownDiario) {
      // Se perdeu o limite do dia, fecha tudo e para.
      if(PositionsTotal() > 0) trade.PositionClose(_Symbol);
      return; 
   }

   // 2. Filtros de Horário e Limite
   int horaAtual = dt.hour * 100 + dt.min;
   if(horaAtual < InpHorarioInicio || horaAtual >= InpHorarioFim) return;
   if(g_operacoesHoje >= InpMaxOperacoesDia) return;

   // 3. Filtro de Spread (Crítico para Headway/HFT)
   long spread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spread > InpMaxSpread) return;

   // 4. Construção dos Candles S10 em Tempo Real (Sem CopyTicks pesado)
   MqlTick last_tick;
   if(!SymbolInfoTick(_Symbol, last_tick)) return;

   long current_time_sec = last_tick.time; 
   int current_block = (int)(current_time_sec / 10);

   if(current_block != g_current_block) {
      // Novo bloco de 10s. Desloca o array.
      g_current_block = current_block;
      for(int i = ArraySize(g_candlesS10) - 1; i > 0; i--) {
         g_candlesS10[i] = g_candlesS10[i-1];
      }
      g_candlesS10[0].time = (datetime)current_time_sec; // CORREÇÃO 2: Cast explícito
      g_candlesS10[0].open = last_tick.bid;
      g_candlesS10[0].high = last_tick.bid;
      g_candlesS10[0].low = last_tick.bid;
      g_candlesS10[0].close = last_tick.bid;
      g_candlesS10[0].volume = 1;
      g_totalCandlesS10 = MathMin(g_totalCandlesS10 + 1, ArraySize(g_candlesS10));
   } else {
      // Atualiza o candle atual
      g_candlesS10[0].high = MathMax(g_candlesS10[0].high, last_tick.bid);
      g_candlesS10[0].low = MathMin(g_candlesS10[0].low, last_tick.bid);
      g_candlesS10[0].close = last_tick.bid;
      g_candlesS10[0].volume++;
   }

   // 5. Trailing Stop
   if(InpTrailingStop > 0) GerenciarTrailingStop();

   // 6. Análise (Só analisa quando fecha um bloco de 10s)
   if(current_time_sec % 10 != 0) return; 
   
   AnalisarOportunidade();
}

void AnalisarOportunidade()
{
   if(g_totalCandlesS10 < InpCandlesS10) return;
   
   // Volatilidade
   double volatilidade = CalcularVolatilidadeS10();
   if(volatilidade < InpMinimoVolatilidade) return;
   
   // Padrão de 3 candles consecutivos
   bool tendenciaAlta = true;
   bool tendenciaBaixa = true;
   
   for(int i = 0; i < InpCandlesS10; i++) {
      if(g_candlesS10[i].close <= g_candlesS10[i].open) tendenciaAlta = false;
      if(g_candlesS10[i].close >= g_candlesS10[i].open) tendenciaBaixa = false;
   }
   
   // Filtro M15 (CORREÇÃO 3: Usando CopyBuffer no handle)
   if(InpUsarFiltroTendencia) {
      double ma_buffer[];
      ArraySetAsSeries(ma_buffer, true);
      if(CopyBuffer(g_handleMA, 0, 0, 1, ma_buffer) <= 0) return;
      double mediaM15 = ma_buffer[0];
      double precoAtual = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      
      if(tendenciaAlta && precoAtual < mediaM15) tendenciaAlta = false;
      if(tendenciaBaixa && precoAtual > mediaM15) tendenciaBaixa = false;
   }
   
   if(tendenciaAlta) AbrirOrdem(ORDER_TYPE_BUY);
   else if(tendenciaBaixa) AbrirOrdem(ORDER_TYPE_SELL);
}

double CalcularVolatilidadeS10()
{
   double soma = 0;
   int count = MathMin(g_totalCandlesS10, 10);
   for(int i = 0; i < count; i++) soma += (g_candlesS10[i].high - g_candlesS10[i].low);
   return soma / count;
}

void AbrirOrdem(ENUM_ORDER_TYPE tipo)
{
   // Evita abrir se já tem posição aberta no mesmo sentido
   for(int i=PositionsTotal()-1; i>=0; i--) {
      ulong ticket = PositionGetTicket(i);
      if(ticket>0 && PositionGetInteger(POSITION_MAGIC)==InpMagicNumber && 
         PositionGetString(POSITION_SYMBOL)==_Symbol && 
         PositionGetInteger(POSITION_TYPE)==(long)tipo) return;
   }

   double preco = (tipo == ORDER_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double sl = (tipo == ORDER_TYPE_BUY) ? preco - InpStopLoss * point : preco + InpStopLoss * point;
   double tp = (tipo == ORDER_TYPE_BUY) ? preco + InpTakeProfit * point : preco - InpTakeProfit * point;
   
   double lote = CalcularLote(sl);
   if(lote <= 0) return;
   
   bool res = (tipo == ORDER_TYPE_BUY) ? trade.Buy(lote, _Symbol, preco, sl, tp, InpComentario) : 
                                         trade.Sell(lote, _Symbol, preco, sl, tp, InpComentario);
   
   if(res) {
      g_operacoesHoje++;
      Print("✅ ", EnumToString(tipo), " | Lote: ", lote, " | Preço: ", preco);
   } else {
      Print("❌ Erro: ", GetLastError(), " | Retcode: ", trade.ResultRetcode());
   }
}

double CalcularLote(double sl)
{
   double lote = InpLoteFixo;
   if(lote <= 0) {
      double saldo = AccountInfoDouble(ACCOUNT_BALANCE);
      double risco = saldo * InpPercentualRisco / 100.0;
      double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      if(tickValue > 0 && tickSize > 0 && sl > 0) {
         double lossPorLote = (MathAbs(sl) / tickSize) * tickValue;
         lote = risco / lossPorLote;
      }
   }
   
   double loteMin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double loteMax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double passoLote = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   
   lote = MathFloor(lote / passoLote) * passoLote;
   return NormalizeDouble(MathMax(loteMin, MathMin(loteMax, lote)), 2);
}

void GerenciarTrailingStop()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      
      double slAtual = PositionGetDouble(POSITION_SL);
      double precoAbertura = PositionGetDouble(POSITION_PRICE_OPEN);
      long tipo = PositionGetInteger(POSITION_TYPE);
      double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      
      if(tipo == POSITION_TYPE_BUY) {
         double precoAtual = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         double novoSL = precoAtual - InpTrailingStop * point;
         if(novoSL > slAtual + InpTrailingStep * point && novoSL > precoAbertura)
            trade.PositionModify(ticket, novoSL, PositionGetDouble(POSITION_TP));
      } else {
         double precoAtual = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         double novoSL = precoAtual + InpTrailingStop * point;
         if((slAtual == 0 || novoSL < slAtual - InpTrailingStep * point) && novoSL < precoAbertura)
            trade.PositionModify(ticket, novoSL, PositionGetDouble(POSITION_TP));
      }
   }
}