//+------------------------------------------------------------------+
//|                                  EA_Matrioshka_HFT_S10_MICRO.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//+------------------------------------------------------------------+
// Variante MICRO do EA_Matrioshka_HFT_S10.
// Mesma logica de sinal (rajada de candles de 10s + filtro M15),
// calibrada para simbolo sintetico de 6 digitos com spread grande
// em pontos (VOL_75: spread real ~125 pontos, _Point = 0.000001).
//
// Diferencas em relacao ao original (que segue intacto em
// Experts\EA_Matrioshka_HFT_S10.mq5):
//   1. Spread medido de verdade em (Ask-Bid)/_Point, nao por SYMBOL_SPREAD.
//   2. SL/TP com piso dinamico max(stops_level, spread) + folga,
//      evitando o erro 10016 invalid stops.
//   3. Ordem a mercado com price = 0 (preco pedido pelo servidor).
//   4. CalcularLote usa a DISTANCIA do stop, nao o preco absoluto.
//   5. Sinal avaliado nos candles S10 JA FECHADOS (indice 1..N), nunca
//      no candle recem-aberto (o vies antigo so permitia venda).
//   6. Analise disparada na abertura de cada bloco de 10s, nao em
//      tick com segundo multiplo de 10 (que quase nunca ocorre).
//   7. Trailing normalizado pelo tick size e protegido pelo piso de stops.
//
// AVISO: garante que a ordem seja ACEITA pelo servidor. Nao garante lucro.
// Requer teste em conta demo antes de qualquer uso com dinheiro real.
#property copyright "Boneca Russa HFT - Fabiano Correia Pires Monteiro"
#property version   "1.02"
#property strict

#include <Trade\Trade.mqh>

//--- Inputs
input group "=== CONFIGURAÇÃO HFT ==="
input double InpLoteFixo         = 0.01;      // Lote fixo (0 = usar percentual)
input double InpPercentualRisco  = 1.0;       // % do saldo por operação (se lote = 0)
input int    InpStopLoss         = 375;       // Stop Loss em pontos (piso = 3x spread do VOL_75)
input int    InpTakeProfit       = 1125;      // Take Profit em pontos (ratio 1:3)
input int    InpTrailingStop     = 150;       // Trailing Stop (0 = desligado)
input int    InpTrailingStep     = 50;        // Passo do Trailing Stop

input group "=== ESTRATÉGIA S10 ==="
input int    InpCandlesS10       = 3;         // Candles S10 consecutivos para sinal
input double InpMinimoVolatilidade = 0.00008; // Volatilidade mínima (range médio S10)
input int    InpMaxOperacoesDia  = 20;        // Máximo de operações por dia
input int    InpHorarioInicio    = 800;       // Horário início (HHMM)
input int    InpHorarioFim       = 2200;      // Horário fim (HHMM)

input group "=== PROTEÇÃO DE BANCA (CONCURSO) ==="
input double InpMaxDrawdownDiario = 5.0;      // % Max de perda no dia (para o EA se não perder a banca)
input int    InpMaxSpread        = 250;       // Spread máximo em pontos (VOL_75 opera ~125)

input group "=== FILTROS ==="
input bool   InpUsarFiltroTendencia = true;   // Filtrar contra tendência M15
input int    InpPeriodoTendencia = 14;        // Período da média de tendência

input group "=== GERENCIAMENTO ==="
input int    InpMagicNumber      = 202611;    // Magic Number (distinto do EA original)
input string InpComentario       = "Matrioshka HFT S10 MICRO";
input bool   InpLogDetalhado     = true;      // Logar bloqueios de spread/volatilidade (1x por minuto)

//--- Variáveis globais
CTrade         trade;
int            g_handleMA;
datetime       g_lastBarTime = 0;
int            g_operacoesHoje = 0;
datetime       g_ultimoDia = 0;
double         g_saldoInicial = 0;
long           g_current_block = -1;
datetime       g_logSpreadTime = 0;
datetime       g_logVolTime = 0;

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

   g_handleMA = iMA(_Symbol, PERIOD_M15, InpPeriodoTendencia, 0, MODE_EMA, PRICE_CLOSE);
   if(g_handleMA == INVALID_HANDLE)
     {
      Print("Erro ao criar handle iMA: ", GetLastError());
      return(INIT_FAILED);
     }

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
   g_current_block = -1;

   Print("=== EA Matrioshka HFT S10 MICRO iniciado | ", _Symbol,
         " | pontos=", DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_POINT), 8),
         " | spread atual=", DoubleToString(SpreadPontos(), 0), " pts",
         " | limite=", InpMaxSpread, " pts",
         " | lote=", DoubleToString(InpLoteFixo, 2), " ===");
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   if(g_handleMA != INVALID_HANDLE) IndicatorRelease(g_handleMA);
   Print("=== EA Finalizado. Operações hoje: ", g_operacoesHoje, " ===");
}

//+------------------------------------------------------------------+
//| Helpers de símbolo                                                |
//+------------------------------------------------------------------+
double SpreadPontos()
{
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(point <= 0.0) return 0.0;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0) return 0.0;
   return MathMax(ask - bid, 0.0) / point;
}

double NormalizarPreco(const double preco)
{
   double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0.0) tick = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(tick <= 0.0) return NormalizeDouble(preco, _Digits);
   return NormalizeDouble(MathRound(preco / tick) * tick, _Digits);
}

// Piso minimo de distancia para SL/TP. Em sinteticos o STOPS_LEVEL pode vir 0,
// entao o spread real entra como piso, mais uma folga de 2 pontos.
double DistanciaMinima()
{
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(point <= 0.0) return 0.0;
   double stopsLevel = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * point;
   double spread = MathMax(SymbolInfoDouble(_Symbol, SYMBOL_ASK) -
                           SymbolInfoDouble(_Symbol, SYMBOL_BID), 0.0);
   return MathMax(stopsLevel, spread) + 2.0 * point;
}

bool NegociacaoPermitida()
{
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
     {
      static datetime aviso = 0;
      if(TimeCurrent() - aviso >= 60)
        {
         aviso = TimeCurrent();
         Print("AutoTrading desabilitado no terminal - EA nao envia ordens.");
        }
      return false;
     }
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) || !AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
      return false;
   if((ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) != SYMBOL_TRADE_MODE_FULL)
      return false;
   return true;
}

//+------------------------------------------------------------------+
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
   if(g_saldoInicial > 0.0)
     {
      double drawdownPct = ((g_saldoInicial - saldoAtual) / g_saldoInicial) * 100.0;
      if(drawdownPct >= InpMaxDrawdownDiario) {
         // Se perdeu o limite do dia, fecha tudo e para.
         if(PositionsTotal() > 0) trade.PositionClose(_Symbol);
         return;
      }
     }

   // 2. Filtros de Horário e Limite
   int horaAtual = dt.hour * 100 + dt.min;
   if(horaAtual < InpHorarioInicio || horaAtual >= InpHorarioFim) return;
   if(g_operacoesHoje >= InpMaxOperacoesDia) return;

   // 3. Filtro de Spread (medido em Ask-Bid, nao em SYMBOL_SPREAD)
   double spreadAtual = SpreadPontos();
   if(spreadAtual > (double)InpMaxSpread)
     {
      if(InpLogDetalhado && TimeCurrent() - g_logSpreadTime >= 60)
        {
         g_logSpreadTime = TimeCurrent();
         PrintFormat("Spread %.0f pts acima do limite (%d) - aguardando",
                     spreadAtual, InpMaxSpread);
        }
      return;
     }

   // 4. Construção dos Candles S10 em Tempo Real (Sem CopyTicks pesado)
   MqlTick last_tick;
   if(!SymbolInfoTick(_Symbol, last_tick)) return;

   long current_time_sec = last_tick.time;
   long current_block = current_time_sec / 10;

   bool novaBarraS10 = false;

   if(current_block != g_current_block) {
      // Novo bloco de 10s. Desloca o array; [1] passa a ser o candle fechado.
      g_current_block = current_block;
      for(int i = ArraySize(g_candlesS10) - 1; i > 0; i--) {
         g_candlesS10[i] = g_candlesS10[i-1];
      }
      g_candlesS10[0].time = (datetime)current_time_sec;
      g_candlesS10[0].open = last_tick.bid;
      g_candlesS10[0].high = last_tick.bid;
      g_candlesS10[0].low = last_tick.bid;
      g_candlesS10[0].close = last_tick.bid;
      g_candlesS10[0].volume = 1;
      g_totalCandlesS10 = MathMin(g_totalCandlesS10 + 1, ArraySize(g_candlesS10));
      novaBarraS10 = true;
   } else {
      // Atualiza o candle atual
      g_candlesS10[0].high = MathMax(g_candlesS10[0].high, last_tick.bid);
      g_candlesS10[0].low = MathMin(g_candlesS10[0].low, last_tick.bid);
      g_candlesS10[0].close = last_tick.bid;
      g_candlesS10[0].volume++;
   }

   // 5. Trailing Stop
   if(InpTrailingStop > 0) GerenciarTrailingStop();

   // 6. Análise a cada candle S10 fechado
   if(novaBarraS10) AnalisarOportunidade();
}

//+------------------------------------------------------------------+
void AnalisarOportunidade()
{
   // Precisa do candle em formacao [0] + N candles fechados
   if(g_totalCandlesS10 < InpCandlesS10 + 1) return;

   // Volatilidade medida apenas em candles fechados
   double volatilidade = CalcularVolatilidadeS10();
   if(volatilidade < InpMinimoVolatilidade)
     {
      if(InpLogDetalhado && TimeCurrent() - g_logVolTime >= 60)
        {
         g_logVolTime = TimeCurrent();
         PrintFormat("Volatilidade S10 %.8f abaixo do minimo %.8f - sem sinal",
                     volatilidade, InpMinimoVolatilidade);
        }
      return;
     }

   // Padrão de N candles consecutivos - somente candles FECHADOS (1..N).
   // Candle neutro (close == open) invalida as duas direcoes.
   bool tendenciaAlta = true;
   bool tendenciaBaixa = true;

   for(int i = 1; i <= InpCandlesS10; i++) {
      if(g_candlesS10[i].close <= g_candlesS10[i].open) tendenciaAlta = false;
      if(g_candlesS10[i].close >= g_candlesS10[i].open) tendenciaBaixa = false;
   }

   // Filtro M15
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
   int count = MathMin(g_totalCandlesS10 - 1, 10);
   if(count <= 0) return 0.0;
   for(int i = 1; i <= count; i++) soma += (g_candlesS10[i].high - g_candlesS10[i].low);
   return soma / count;
}

//+------------------------------------------------------------------+
void AbrirOrdem(ENUM_ORDER_TYPE tipo)
{
   if(!NegociacaoPermitida()) return;

   // Evita abrir se já tem posição aberta no mesmo sentido
   for(int i=PositionsTotal()-1; i>=0; i--) {
      ulong ticket = PositionGetTicket(i);
      if(ticket>0 && PositionGetInteger(POSITION_MAGIC)==InpMagicNumber && 
         PositionGetString(POSITION_SYMBOL)==_Symbol && 
         PositionGetInteger(POSITION_TYPE)==(long)tipo) return;
   }

   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double ask   = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid   = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(point <= 0.0 || ask <= 0.0 || bid <= 0.0) return;

   // Distâncias com piso dinâmico (evita 10016 invalid stops)
   double minimo = DistanciaMinima();
   double slDist = MathMax(InpStopLoss * point, minimo);
   double ratio  = (InpStopLoss > 0) ? ((double)InpTakeProfit / (double)InpStopLoss) : 3.0;
   double tpDist = MathMax(InpTakeProfit * point, slDist * ratio);

   double sl = NormalizarPreco((tipo == ORDER_TYPE_BUY) ? bid - slDist : ask + slDist);
   double tp = NormalizarPreco((tipo == ORDER_TYPE_BUY) ? ask + tpDist : bid - tpDist);

   // Validação de lado e distância antes de enviar
   if(tipo == ORDER_TYPE_BUY && (sl >= bid || tp <= ask)) {
      PrintFormat("Ordem BUY descartada: SL %.6f / bid %.6f / TP %.6f / ask %.6f",
                  sl, bid, tp, ask);
      return;
   }
   if(tipo == ORDER_TYPE_SELL && (sl <= ask || tp >= bid)) {
      PrintFormat("Ordem SELL descartada: SL %.6f / ask %.6f / TP %.6f / bid %.6f",
                  sl, ask, tp, bid);
      return;
   }

   double lote = CalcularLote(slDist);
   if(lote <= 0) return;

   // price = 0.0 -> o servidor usa o preço atual do mercado
   bool res = (tipo == ORDER_TYPE_BUY) ? trade.Buy(lote, _Symbol, 0.0, sl, tp, InpComentario) :
                                         trade.Sell(lote, _Symbol, 0.0, sl, tp, InpComentario);

   uint retcode = trade.ResultRetcode();
   bool aceita = (retcode == TRADE_RETCODE_DONE ||
                  retcode == TRADE_RETCODE_PLACED ||
                  retcode == TRADE_RETCODE_DONE_PARTIAL);

   if(res && aceita) {
      g_operacoesHoje++;
      PrintFormat("OK %s | lote %.2f | bid %.6f ask %.6f | SL %.6f (%.0f pts) | TP %.6f (%.0f pts) | spread %.0f pts | ops hoje %d",
                  EnumToString(tipo), lote, bid, ask,
                  sl, slDist / point, tp, tpDist / point,
                  (ask - bid) / point, g_operacoesHoje);
   } else {
      PrintFormat("FALHA %s | retcode %u (%s) | last error %d | SL %.6f / TP %.6f | spread %.0f pts",
                  EnumToString(tipo), retcode, trade.ResultComment(), GetLastError(),
                  sl, tp, (ask - bid) / point);
   }
}

// slDist: distância do stop em preço (não o preço absoluto do stop)
double CalcularLote(const double slDist)
{
   double lote = InpLoteFixo;
   if(lote <= 0) {
      double saldo = AccountInfoDouble(ACCOUNT_BALANCE);
      double risco = saldo * InpPercentualRisco / 100.0;
      double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      if(tickValue > 0 && tickSize > 0 && slDist > 0) {
         double lossPorLote = (slDist / tickSize) * tickValue;   // perda por 1 lote
         if(lossPorLote > 0) lote = risco / lossPorLote;
      }
   }

   double loteMin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double loteMax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double passoLote = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(passoLote <= 0.0) passoLote = 0.01;

   lote = MathFloor(lote / passoLote) * passoLote;
   return NormalizeDouble(MathMax(loteMin, MathMin(loteMax, lote)), 2);
}

//+------------------------------------------------------------------+
void GerenciarTrailingStop()
{
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(point <= 0.0) return;

   double minimo = DistanciaMinima();
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0) return;

   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(!PositionSelectByTicket(ticket)) continue;

      double slAtual = PositionGetDouble(POSITION_SL);
      double tpAtual = PositionGetDouble(POSITION_TP);
      double precoAbertura = PositionGetDouble(POSITION_PRICE_OPEN);
      long tipo = PositionGetInteger(POSITION_TYPE);

      if(tipo == POSITION_TYPE_BUY) {
         double novoSL = NormalizarPreco(bid - InpTrailingStop * point);
         if(novoSL > precoAbertura &&
            novoSL > slAtual + InpTrailingStep * point &&
            (bid - novoSL) >= minimo)
            trade.PositionModify(ticket, novoSL, tpAtual);
      } else {
         double novoSL = NormalizarPreco(ask + InpTrailingStop * point);
         if(novoSL < precoAbertura &&
            (slAtual == 0.0 || novoSL < slAtual - InpTrailingStep * point) &&
            (novoSL - ask) >= minimo)
            trade.PositionModify(ticket, novoSL, tpAtual);
      }
   }
}
//+------------------------------------------------------------------+
