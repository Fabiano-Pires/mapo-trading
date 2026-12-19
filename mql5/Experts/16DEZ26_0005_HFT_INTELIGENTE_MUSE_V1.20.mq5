//+------------------------------------------------------------------+
//| HFT_INTELIGENTE_MUSE.mq5                                         |
//| EA adaptativo: escolhe entrada Market, Limit ou Stop.            |
//| IMPORTANTE: meta de lucro nao e garantia. Teste em demo.         |
//|                                                                  |
//| REV 1.10 (16/12/2026) - correcoes:                               |
//|  * Filtros "em pontos" e gatilhos "em USD" agora sao adaptativos |
//|    ao simbolo (spread, ATR e valor do ponto por lote).           |
//|  * Stop ajustado ao risco quando o lote minimo estoura o         |
//|    orcamento de risco por operacao.                              |
//|  * Normalizacao de lote pelo volume_step do simbolo.             |
//|  * Avaliacao de sinal em barra fechada (barra 1), 1 vez por barra.|
//|  * Ciclo: meta proporcional ao tempo decorrido e nunca inferior   |
//|    ao custo de spread da posicao aberta.                         |
//|  * Corrigido controle de haviaPosicao (falso "posicao fechada").  |
//|                                                                  |
//| REV 1.11 (16/12/2026) - meta e custo:                            |
//|  * Meta do ciclo agora e ALCANCAVEL: limitada ao lucro potencial |
//|    das posicoes abertas (TP). Antes o piso de 1R tornava o       |
//|    "fechar ao bater meta" inatingivel com 1 posicao.             |
//|  * Piso de 1R virou opcao (InpPiso1RNaMeta).                     |
//|  * Filtro de spread passou a usar o MAIS RESTRITIVO entre pontos |
//|    e fracao do ATR (antes usava o mais permissivo).              |
//|  * Novo filtro de custo: rejeita entrada quando o spread         |
//|    consome mais de InpMaxCustoSpreadNoTPPct do alvo (TP).        |
//|                                                                  |
//| REV 1.20 (16/12/2026) - selecao de entrada:                      |
//|  * MARKET agora exige ROMPIMENTO CONFIRMADO na barra fechada.    |
//|    Antes bastava corpo de candle e a MARKET disparava sempre,     |
//|    deixando LIMIT e STOP inalcancaveis.                          |
//|  * LIMIT e STOP passaram a ser mutuamente exclusivos com guarda  |
//|    de distancia minima (stops level/spread).                     |
//|  * STOP nao dispara mais junto com LIMIT (exige preco afastado   |
//|    da EMA rapida).                                               |
//|  * Log explicito do modo de entrada escolhido.                    |
//+------------------------------------------------------------------+
#property strict
#property version   "1.20"
#property description "HFT adaptativo: Market/Limit/Stop, BE, trailing, cooldown e reset de ciclo."

#include <Trade/Trade.mqh>
CTrade trade;

//--- Identificacao
input long   InpMagic              = 20261216;
input string InpComment            = "RoboHFT_Inteligente";

//--- Meta e ciclo
input double InpMetaPorMinutoUSD   = 1.00;   // Meta por minuto (referencia, nao garantia)
input int    InpMinutosPorCiclo    = 1;      // Fecha e reseta ao atingir a meta do ciclo
input bool   InpFecharAoBaterMeta  = true;
input bool   InpPiso1RNaMeta       = false;  // Nao fecha ciclo por menos que 1R (conservador)
input double InpMetaMinR           = 1.00;   // Meta minima do ciclo em R (risco aberto)
input int    InpCooldownSegundos   = 15;     // Pausa apos fechar ciclo/operacao
input int    InpCooldownAposLoss   = 60;

//--- Risco
input double InpRiscoPorTradePct   = 0.25;   // % do saldo por operacao
input double InpLoteMinimo         = 0.01;
input double InpLoteMaximo         = 0.10;
input double InpPerdaMaximaDiaUSD  = 20.00;
input int    InpMaxPosicoes        = 1;
input int    InpMaxSpreadPontos    = 0;      // 0 = automatico (usa InpSpreadMaxATR)
input double InpSpreadMaxATR       = 0.25;   // Spread maximo como fracao do ATR
input double InpMinStopSpreadMult  = 3.0;    // Distancia minima de SL/TP em multiplos do spread
input bool   InpAjustarStopAoRisco = true;   // Aperta o stop quando o lote minimo estoura o risco
input double InpToleranciaRisco    = 2.5;    // Teto do risco efetivo (x risco configurado)
input int    InpIntervaloMinSegundos = 30;   // Intervalo minimo entre tentativas de entrada
input int    InpSlippagePontos     = 10;

//--- Progressao controlada (sem martingale apos loss)
input bool   InpProgressaoAtiva    = true;
input double InpFatorProgressao    = 1.20;   // Aumenta lote apos ciclo positivo
input double InpProgressaoMaxima   = 2.00;   // Teto do multiplicador
input bool   InpResetAposLoss      = true;

//--- Estrategia / indicadores
input ENUM_TIMEFRAMES InpTF        = PERIOD_M1;
input int    InpEMARapida          = 9;
input int    InpEMALenta           = 21;
input int    InpRSIPeriodo         = 14;
input int    InpATRPeriodo         = 14;
input double InpATRStop            = 1.50;
input double InpATRAlvo            = 1.20;
input int    InpBarrasRompimento   = 10;
input double InpForcaCandleATR     = 0.55;   // Corpo minimo p/ Market
input double InpDistanciaLimitATR  = 0.25;   // Distancia da EMA p/ Limit
input double InpDistanciaStopATR   = 0.10;   // Folga alem do rompimento p/ Stop
input int    InpExpiracaoPendenteMin = 3;

//--- Filtro de tendencia no timeframe superior
input bool   InpFiltroHTF          = true;   // So opera a favor da tendencia do TF maior
input ENUM_TIMEFRAMES InpHTF       = PERIOD_H4;
input int    InpHTFEMA             = 100;

//--- Relacao risco/retorno minima
input double InpMinRR              = 1.20;   // TP minimo em multiplos do SL
input double InpMaxCustoSpreadNoTPPct = 25.0; // Custo maximo do spread no TP (% do alvo); 0=off

//--- Break-even e trailing
input bool   InpBreakEvenAtivo     = true;
input double InpBreakEvenGatilhoUSD= 0.50;
input double InpBreakEvenFolgaUSD  = 0.10;   // Aproximacao convertida em pontos
input double InpBEAtivadoPorATR    = 0.30;   // Gatilho minimo do BE em ATR
input double InpBEFracaoTP         = 0.75;   // BE so ativa apos X% do caminho ate o TP
input double InpBETravaFracaoTP    = 0.40;   // Quanto do TP e travado no BE
input bool   InpTrailingAtivo      = true;
input double InpTrailingInicioUSD  = 0.70;
input int    InpTrailingDistPontos = 120;
input int    InpTrailingStepPontos = 20;
input double InpTrailDistATR       = 0.35;   // Distancia minima do trailing em ATR
input double InpTrailStepATR       = 0.10;   // Passo minimo do trailing em ATR

//--- Horario (hora do servidor)
input bool   InpUsarHorario        = false;
input int    InpHoraInicio         = 9;
input int    InpHoraFim            = 17;

int handleEMAfast = INVALID_HANDLE;
int handleEMAslow = INVALID_HANDLE;
int handleRSI     = INVALID_HANDLE;
int handleATR     = INVALID_HANDLE;
int handleHTF     = INVALID_HANDLE;

datetime cicloInicio = 0;
double   cicloEquityInicial = 0.0;
double   multiplicadorProgressao = 1.0;
datetime cooldownAte = 0;
datetime ultimoDia = 0;
double   equityInicioDia = 0.0;
bool     haviaPosicao = false;
datetime barraAvaliada = 0;
datetime ultimaTentativa = 0;

//+------------------------------------------------------------------+
//| Helpers de simbolo                                               |
//+------------------------------------------------------------------+
double SpreadPreco()
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double s = ask - bid;
   if(s <= 0.0) s = _Point;
   return s;
}

// USD por 1.0 de preco, para 1 lote.
double ValorUnidadePorLote()
{
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0.0 || ts <= 0.0) return 0.0;
   return tv / ts;
}

int DecimaisDoStep(double step)
{
   for(int d = 0; d <= 8; d++)
   {
      double f = MathPow(10.0, (double)d);
      if(MathAbs(step * f - MathRound(step * f)) < 1e-9) return d;
   }
   return 8;
}

double PontosParaPreco(int pontos)
{
   return pontos * _Point;
}

// Converte um valor aproximado em USD para distancia de preco para o volume informado.
double USDParaDistancia(double usd, double volume)
{
   double unidade = ValorUnidadePorLote();
   if(unidade <= 0.0 || volume <= 0.0) return 0.0;
   return usd / (unidade * volume);
}

// Distancia minima em preco exigida para ordens pendentes (stops level ou spread).
double stopsLevelPendente()
{
   int lvl = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   return MathMax(lvl * _Point, SpreadPreco());
}

//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippagePontos);
   trade.SetTypeFillingBySymbol(_Symbol);

   handleEMAfast = iMA(_Symbol, InpTF, InpEMARapida, 0, MODE_EMA, PRICE_CLOSE);
   handleEMAslow = iMA(_Symbol, InpTF, InpEMALenta, 0, MODE_EMA, PRICE_CLOSE);
   handleRSI     = iRSI(_Symbol, InpTF, InpRSIPeriodo, PRICE_CLOSE);
   handleATR     = iATR(_Symbol, InpTF, InpATRPeriodo);

   if(handleEMAfast == INVALID_HANDLE || handleEMAslow == INVALID_HANDLE ||
      handleRSI == INVALID_HANDLE || handleATR == INVALID_HANDLE)
   {
      Print("Erro ao criar indicadores: ", GetLastError());
      return INIT_FAILED;
   }

   if(InpFiltroHTF)
   {
      handleHTF = iMA(_Symbol, InpHTF, InpHTFEMA, 0, MODE_EMA, PRICE_CLOSE);
      if(handleHTF == INVALID_HANDLE)
      {
         Print("Erro ao criar EMA do TF superior: ", GetLastError());
         return INIT_FAILED;
      }
   }

   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      Print("AVISO: negociacao automatica desabilitada no terminal/EA.");

   ResetarCiclo("inicio");
   equityInicioDia = AccountInfoDouble(ACCOUNT_EQUITY);
   ultimoDia = DiaAtual();

   double spread = SpreadPreco();
   Print("RoboHFT_Inteligente iniciado em ", _Symbol, " TF=", EnumToString(InpTF));
   Print("Diagnostico simbolo: digits=", _Digits,
         " ponto=", DoubleToString(_Point, 8),
         " spread=", DoubleToString(spread, _Digits),
         " (", DoubleToString(spread / _Point, 0), " pontos)",
         " tick_value=", DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE), 2),
         " USD/1.0 preco/lote=", DoubleToString(ValorUnidadePorLote(), 2),
         " volume_min=", DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), 2),
         " volume_step=", DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), 2));
   Print("Risco por operacao: ", DoubleToString(InpRiscoPorTradePct, 2), "% = ",
         DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE) * InpRiscoPorTradePct / 100.0, 2), " USD");

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(handleEMAfast != INVALID_HANDLE) IndicatorRelease(handleEMAfast);
   if(handleEMAslow != INVALID_HANDLE) IndicatorRelease(handleEMAslow);
   if(handleRSI     != INVALID_HANDLE) IndicatorRelease(handleRSI);
   if(handleATR     != INVALID_HANDLE) IndicatorRelease(handleATR);
   if(handleHTF     != INVALID_HANDLE) IndicatorRelease(handleHTF);
}

//+------------------------------------------------------------------+
datetime DiaAtual()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   return StructToTime(dt);
}

void ResetarCiclo(string motivo)
{
   cicloInicio = TimeCurrent();
   cicloEquityInicial = AccountInfoDouble(ACCOUNT_EQUITY);
   Print("Ciclo resetado (", motivo, ") equity=", DoubleToString(cicloEquityInicial, 2),
         " multiplicador=", DoubleToString(multiplicadorProgressao, 2));
}

bool HorarioPermitido()
{
   if(!InpUsarHorario) return true;
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(InpHoraInicio <= InpHoraFim)
      return (dt.hour >= InpHoraInicio && dt.hour < InpHoraFim);
   return (dt.hour >= InpHoraInicio || dt.hour < InpHoraFim);
}

double ValorBuffer(int handle, int shift)
{
   double buf[];
   ArraySetAsSeries(buf, true);
   if(CopyBuffer(handle, 0, shift, 1, buf) < 1) return 0.0;
   return buf[0];
}

int ContarPosicoes()
{
   int total = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == InpMagic)
         total++;
   }
   return total;
}

int ContarPendentes()
{
   int total = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) == _Symbol &&
         OrderGetInteger(ORDER_MAGIC) == InpMagic)
         total++;
   }
   return total;
}

double VolumeAberto()
{
   double volume = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == InpMagic)
         volume += PositionGetDouble(POSITION_VOLUME);
   }
   return volume;
}

double LucroAberto()
{
   double lucro = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == InpMagic)
         lucro += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
   return lucro;
}

bool FecharTudo(string motivo)
{
   bool ok = true;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == InpMagic)
      {
         if(!trade.PositionClose(ticket))
         {
            Print("Falha ao fechar ", ticket, " motivo=", motivo,
                  " retcode=", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
            ok = false;
         }
      }
   }
   return ok;
}

void ApagarPendentes()
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) == _Symbol &&
         OrderGetInteger(ORDER_MAGIC) == InpMagic)
         trade.OrderDelete(ticket);
   }
}

//+------------------------------------------------------------------+
//| Normaliza o lote conforme min/max/step do simbolo.               |
//+------------------------------------------------------------------+
double NormalizarLote(double lote)
{
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   if(step <= 0.0) step = 0.01;

   double minPermitido = MathMax(minLot, InpLoteMinimo);
   double maxPermitido = MathMin(maxLot, InpLoteMaximo);
   if(maxPermitido < minPermitido) maxPermitido = minPermitido;

   lote = MathMax(lote, minPermitido);
   lote = MathMin(lote, maxPermitido);
   lote = MathFloor(lote / step + 1e-8) * step;
   if(lote < minPermitido) lote = minPermitido;

   return NormalizeDouble(lote, DecimaisDoStep(step));
}

// Lote bruto sugerido pelo risco configurado, sem normalizacao.
double LotePorRisco(double distanciaStop)
{
   double saldo = AccountInfoDouble(ACCOUNT_BALANCE);
   double riscoUSD = saldo * InpRiscoPorTradePct / 100.0;
   double unidade = ValorUnidadePorLote();
   if(distanciaStop <= 0.0 || unidade <= 0.0 || riscoUSD <= 0.0) return 0.0;

   double perdaPorLote = distanciaStop * unidade;
   if(perdaPorLote <= 0.0) return 0.0;

   return (riscoUSD / perdaPorLote) * multiplicadorProgressao;
}

//+------------------------------------------------------------------+
void GerenciarPosicoes()
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double spread = SpreadPreco();
   double atr = ValorBuffer(handleATR, 1);
   int stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minDist = MathMax(stopsLevel * _Point, spread * InpMinStopSpreadMult);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      long tipo = PositionGetInteger(POSITION_TYPE);
      double abertura = PositionGetDouble(POSITION_PRICE_OPEN);
      double slAtual  = PositionGetDouble(POSITION_SL);
      double tpAtual  = PositionGetDouble(POSITION_TP);
      double volume   = PositionGetDouble(POSITION_VOLUME);
      double lucro    = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      double novoSL = slAtual;

      //--- Break-even tardio: so protege quando o preco ja percorreu a maior
      //--- parte do caminho ate o TP, e trava uma fracao real do alvo.
      //--- (BE cedo demais transformava ganhadores em +0,60 USD)
      if(InpBreakEvenAtivo && atr > 0.0 && lucro >= InpBreakEvenGatilhoUSD && tpAtual > 0.0)
      {
         double distTP = MathAbs(tpAtual - abertura);
         if(distTP > 0.0)
         {
            double gatilho = MathMax(MathMax(distTP * InpBEFracaoTP, atr * InpBEAtivadoPorATR), minDist);
            double trava   = MathMax(distTP * InpBETravaFracaoTP,
                                     MathMax(USDParaDistancia(InpBreakEvenFolgaUSD, volume), spread));
            if(trava >= distTP) trava = distTP * 0.5;
            if(trava >= gatilho) trava = gatilho * 0.5;

            double distanciaAtual = (tipo == POSITION_TYPE_BUY) ? (bid - abertura) : (abertura - ask);
            if(distanciaAtual >= gatilho)
            {
               if(tipo == POSITION_TYPE_BUY)
                  novoSL = MathMax(novoSL, abertura + trava);
               else if(tipo == POSITION_TYPE_SELL)
                  novoSL = (novoSL == 0.0 ? abertura - trava : MathMin(novoSL, abertura - trava));
            }
         }
      }

      //--- Trailing adaptativo: so atua depois de o preco percorrer metade do
      //--- caminho ate o TP e NUNCA posiciona o stop abaixo do preco de entrada.
      if(InpTrailingAtivo && atr > 0.0 && tpAtual > 0.0)
      {
         double distTP = MathAbs(tpAtual - abertura);
         double unidade = ValorUnidadePorLote();
         double gatilhoUSD = MathMax(InpTrailingInicioUSD, distTP * unidade * volume * 0.50);
         if(distTP > 0.0 && lucro >= gatilhoUSD)
         {
            double dist = MathMax(MathMax(InpTrailingDistPontos * _Point, atr * InpTrailDistATR), minDist);
            double step = MathMax(MathMax(InpTrailingStepPontos * _Point, atr * InpTrailStepATR), dist * 0.10);
            if(tipo == POSITION_TYPE_BUY)
            {
               double candidato = bid - dist;
               if(candidato > novoSL + step && candidato >= abertura + spread)
                  novoSL = candidato;
            }
            else if(tipo == POSITION_TYPE_SELL)
            {
               double candidato = ask + dist;
               if(candidato < novoSL - step && candidato <= abertura - spread)
                  novoSL = candidato;
            }
         }
      }

      if(novoSL <= 0.0 || MathAbs(novoSL - slAtual) < _Point * 0.5) continue;

      // Respeita distancia minima da corretora / spread
      if(tipo == POSITION_TYPE_BUY && novoSL > bid - minDist) continue;
      if(tipo == POSITION_TYPE_SELL && novoSL < ask + minDist) continue;

      novoSL = NormalizeDouble(novoSL, _Digits);
      if(!trade.PositionModify(ticket, novoSL, tpAtual))
         Print("Falha ao mover SL ticket=", ticket, " retcode=", trade.ResultRetcode(),
               " ", trade.ResultRetcodeDescription());
   }
}

//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
//| Risco (em USD) realmente aberto ate o SL das posicoes.            |
//+------------------------------------------------------------------+
double RiscoAberto()
{
   double unidade = ValorUnidadePorLote();
   if(unidade <= 0.0) return 0.0;

   double total = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      double sl = PositionGetDouble(POSITION_SL);
      if(sl <= 0.0) continue;

      long tipo       = PositionGetInteger(POSITION_TYPE);
      double abertura = PositionGetDouble(POSITION_PRICE_OPEN);
      double volume   = PositionGetDouble(POSITION_VOLUME);
      double dist     = (tipo == POSITION_TYPE_BUY) ? (abertura - sl) : (sl - abertura);
      if(dist > 0.0) total += dist * unidade * volume;
   }
   return total;
}

//+------------------------------------------------------------------+
//| Lucro potencial (em USD) das posicoes abertas ate o TP.          |
//| Usado para garantir que a meta do ciclo seja alcancavel.         |
//+------------------------------------------------------------------+
double LucroPotencial()
{
   double unidade = ValorUnidadePorLote();
   if(unidade <= 0.0) return 0.0;

   double total = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      double tp = PositionGetDouble(POSITION_TP);
      if(tp <= 0.0) continue;

      long tipo       = PositionGetInteger(POSITION_TYPE);
      double abertura = PositionGetDouble(POSITION_PRICE_OPEN);
      double volume   = PositionGetDouble(POSITION_VOLUME);
      double dist     = (tipo == POSITION_TYPE_BUY) ? (tp - abertura) : (abertura - tp);
      if(dist > 0.0) total += dist * unidade * volume;
   }
   return total;
}

bool VerificarMetaEReset()
{
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double lucroCiclo = equity - cicloEquityInicial;

   // Meta proporcional ao tempo decorrido do ciclo.
   double minutos = MathMax((double)(TimeCurrent() - cicloInicio) / 60.0, 1.0);
   double metaCiclo = InpMetaPorMinutoUSD * MathMax((double)InpMinutosPorCiclo, minutos);

   // Nunca fecha um ciclo por valor inferior ao custo de spread da posicao aberta.
   double custoSpread = SpreadPreco() * ValorUnidadePorLote() * VolumeAberto() * 2.0;
   // Piso de 1R opcional: usa o risco configurado sobre o saldo.
   double riscoReferencia = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiscoPorTradePct / 100.0;
   double riscoAberto = RiscoAberto();
   double alvo = MathMax(metaCiclo, custoSpread);
   // Nunca encerra o ciclo por menos que o risco realmente em jogo (evita
   // fechar ganhador em +0,3R e manter perdedor em -1R).
   if(riscoAberto > 0.0)
      alvo = MathMax(alvo, riscoAberto * MathMax(InpMetaMinR, 0.0));
   if(InpPiso1RNaMeta)
      alvo = MathMax(alvo, riscoReferencia);

   // A meta precisa ser alcancavel: limita ao lucro potencial das posicoes ate o TP.
   double potencial = LucroPotencial();
   if(potencial > 0.0)
      alvo = MathMin(alvo, potencial * 0.90);
   if(alvo < custoSpread)
      alvo = custoSpread;

   if(InpFecharAoBaterMeta && ContarPosicoes() > 0 && lucroCiclo >= alvo)
   {
      Print("Meta do ciclo atingida: ", DoubleToString(lucroCiclo, 2), " USD (alvo ",
            DoubleToString(alvo, 2), "). Fechando e resetando.");
      FecharTudo("meta");
      ApagarPendentes();
      haviaPosicao = false;

      if(InpProgressaoAtiva)
         multiplicadorProgressao = MathMin(InpProgressaoMaxima,
                                           multiplicadorProgressao * InpFatorProgressao);
      cooldownAte = TimeCurrent() + InpCooldownSegundos;
      ResetarCiclo("meta atingida");
      return true;
   }

   // Se o ciclo passou do tempo sem posicao, apenas reinicia a referencia.
   if(TimeCurrent() - cicloInicio >= InpMinutosPorCiclo * 60 &&
      ContarPosicoes() == 0 && ContarPendentes() == 0)
      ResetarCiclo("tempo do ciclo");

   return false;
}

void DetectarFechamento()
{
   bool temPosicao = (ContarPosicoes() > 0);
   if(haviaPosicao && !temPosicao)
   {
      double lucroCiclo = AccountInfoDouble(ACCOUNT_EQUITY) - cicloEquityInicial;
      if(lucroCiclo < 0)
      {
         cooldownAte = TimeCurrent() + InpCooldownAposLoss;
         if(InpResetAposLoss) multiplicadorProgressao = 1.0;
         Print("Posicao fechada com resultado negativo no ciclo (",
               DoubleToString(lucroCiclo, 2), " USD). Cooldown e reset de progressao.");
      }
      else
      {
         cooldownAte = TimeCurrent() + InpCooldownSegundos;
      }
      ResetarCiclo("posicao fechada");
   }
   haviaPosicao = temPosicao;
}

//+------------------------------------------------------------------+
bool EnviarOrdem(int direcao, ENUM_ORDER_TYPE tipoOrdem, double preco, double atr)
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double spread = SpreadPreco();
   int stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double distMin = MathMax(stopsLevel * _Point, spread * InpMinStopSpreadMult);

   double referencia = (tipoOrdem == ORDER_TYPE_BUY || tipoOrdem == ORDER_TYPE_SELL)
                       ? (direcao > 0 ? ask : bid)
                       : NormalizeDouble(preco, _Digits);

   double distStop = atr * InpATRStop;
   double distAlvo = atr * InpATRAlvo;
   // R:R minimo: alvo nunca menor que o stop vezes InpMinRR
   if(InpMinRR > 0.0) distAlvo = MathMax(distAlvo, distStop * InpMinRR);

   //--- Risco: se o lote minimo estoura o orcamento, aperta o stop.
   double unidade = ValorUnidadePorLote();
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double riscoUSD = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiscoPorTradePct / 100.0;

   if(InpAjustarStopAoRisco && unidade > 0.0 && minLot > 0.0 && riscoUSD > 0.0 && distStop > 0.0)
   {
      if(LotePorRisco(distStop) < minLot)
      {
         double distRisco = riscoUSD / (minLot * unidade);
         if(distRisco >= distMin && distRisco < distStop)
         {
            Print("Stop ajustado ao risco: ATR*", DoubleToString(InpATRStop, 2), "=",
                  DoubleToString(distStop, _Digits), " -> ",
                  DoubleToString(distRisco, _Digits),
                  " (lote minimo ", DoubleToString(minLot, 2), ")");
            distStop = distRisco;
            distAlvo = MathMax(distStop * (InpATRAlvo / MathMax(InpATRStop, 1e-8)),
                               distStop * InpMinRR);
         }
      }
   }

   if(distStop < distMin) distStop = distMin;
   if(distAlvo < distMin) distAlvo = distMin;

   //--- Custo do spread no alvo: evita entradas em que o spread come o TP
   if(InpMaxCustoSpreadNoTPPct > 0.0 && distAlvo > 0.0)
   {
      double custoMax = distAlvo * InpMaxCustoSpreadNoTPPct / 100.0;
      if(spread > custoMax)
      {
         Print("Entrada ignorada: spread ", DoubleToString(spread / _Point, 0),
               " pontos = ", DoubleToString(spread / distAlvo * 100.0, 1),
               "% do alvo (limite ", DoubleToString(InpMaxCustoSpreadNoTPPct, 1), "%).");
         ultimaTentativa = TimeCurrent();
         return false;
      }
   }

   double sl = (direcao > 0) ? referencia - distStop : referencia + distStop;
   double tp = (direcao > 0) ? referencia + distAlvo : referencia - distAlvo;

   double lote = NormalizarLote(LotePorRisco(distStop));

   if(unidade > 0.0 && riscoUSD > 0.0 && lote > 0.0)
   {
      double riscoEfetivo = distStop * unidade * lote;
      if(riscoEfetivo > riscoUSD * InpToleranciaRisco)
      {
         Print("Ordem ignorada: risco efetivo ", DoubleToString(riscoEfetivo, 2),
               " USD acima da tolerancia (", DoubleToString(riscoUSD * InpToleranciaRisco, 2),
               " USD). Reduza lote minimo ou aumente capital.");
         return false;
      }
   }

   sl = NormalizeDouble(sl, _Digits);
   tp = NormalizeDouble(tp, _Digits);
   preco = NormalizeDouble(preco, _Digits);

   bool ok = false;
   datetime expiracao = TimeCurrent() + InpExpiracaoPendenteMin * 60;

   if(tipoOrdem == ORDER_TYPE_BUY)
      ok = trade.Buy(lote, _Symbol, 0.0, sl, tp, InpComment);
   else if(tipoOrdem == ORDER_TYPE_SELL)
      ok = trade.Sell(lote, _Symbol, 0.0, sl, tp, InpComment);
   else if(tipoOrdem == ORDER_TYPE_BUY_LIMIT)
      ok = trade.BuyLimit(lote, preco, _Symbol, sl, tp, ORDER_TIME_SPECIFIED, expiracao, InpComment);
   else if(tipoOrdem == ORDER_TYPE_SELL_LIMIT)
      ok = trade.SellLimit(lote, preco, _Symbol, sl, tp, ORDER_TIME_SPECIFIED, expiracao, InpComment);
   else if(tipoOrdem == ORDER_TYPE_BUY_STOP)
      ok = trade.BuyStop(lote, preco, _Symbol, sl, tp, ORDER_TIME_SPECIFIED, expiracao, InpComment);
   else if(tipoOrdem == ORDER_TYPE_SELL_STOP)
      ok = trade.SellStop(lote, preco, _Symbol, sl, tp, ORDER_TIME_SPECIFIED, expiracao, InpComment);

   ultimaTentativa = TimeCurrent();

   Print("Ordem ", EnumToString(tipoOrdem), " lote=", DoubleToString(lote, 2),
         " preco=", DoubleToString(referencia, _Digits),
         " SL=", DoubleToString(sl, _Digits), " TP=", DoubleToString(tp, _Digits),
         " risco=", DoubleToString(distStop * unidade * lote, 2), " USD",
         " ok=", (ok ? "sim" : "nao"), " retcode=", trade.ResultRetcode(),
         " ", trade.ResultRetcodeDescription());
   return ok;
}

//+------------------------------------------------------------------+
void ProcurarEntrada()
{
   if(TimeCurrent() < cooldownAte) return;
   if(!HorarioPermitido()) return;
   if(ContarPosicoes() >= InpMaxPosicoes) return;
   if(ContarPendentes() > 0) return;
   if(InpIntervaloMinSegundos > 0 && (TimeCurrent() - ultimaTentativa) < InpIntervaloMinSegundos) return;

   //--- Uma avaliacao de sinal por barra (evita spam de entradas por tick)
   datetime horaBarra = iTime(_Symbol, InpTF, 0);
   if(horaBarra == 0 || horaBarra == barraAvaliada) return;

   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   int copiadas = CopyRates(_Symbol, InpTF, 0, InpBarrasRompimento + 3, rates);
   if(copiadas < InpBarrasRompimento + 2) return;

   //--- Indicadores na barra fechada (barra 1) = sem repintagem
   double emaFast = ValorBuffer(handleEMAfast, 1);
   double emaSlow = ValorBuffer(handleEMAslow, 1);
   double rsi     = ValorBuffer(handleRSI, 1);
   double atr     = ValorBuffer(handleATR, 1);
   if(emaFast <= 0.0 || emaSlow <= 0.0 || atr <= 0.0) return;

   //--- Tendencia do timeframe superior (filtro de contexto)
   double htfEMA = 0.0;
   if(InpFiltroHTF)
   {
      htfEMA = ValorBuffer(handleHTF, 1);
      if(htfEMA <= 0.0) return;
   }

   barraAvaliada = horaBarra;

   //--- Filtro de spread adaptativo: usa o limite MAIS RESTRITIVO entre pontos e ATR
   double spread = SpreadPreco();
   double limiteSpread = 0.0;
   if(InpMaxSpreadPontos > 0)
      limiteSpread = InpMaxSpreadPontos * _Point;
   if(InpSpreadMaxATR > 0.0)
   {
      double limiteATR = atr * InpSpreadMaxATR;
      limiteSpread = (limiteSpread > 0.0) ? MathMin(limiteSpread, limiteATR) : limiteATR;
   }
   if(limiteSpread > 0.0 && spread > limiteSpread) return;

   // A barra so conta como avaliada depois dos filtros gerais; senao um
   // bloqueio de spread descartaria a barra inteira.
   barraAvaliada = horaBarra;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   double maxima = rates[2].high;
   double minima = rates[2].low;
   for(int i = 3; i <= InpBarrasRompimento + 1; i++)
   {
      maxima = MathMax(maxima, rates[i].high);
      minima = MathMin(minima, rates[i].low);
   }

   double corpo = MathAbs(rates[1].close - rates[1].open);
   bool candleForte = (corpo >= atr * InpForcaCandleATR);

   //--- Rompimento CONFIRMADO na barra fechada (pre-requisito da entrada MARKET)
   bool rompeuAlta  = (rates[1].close > maxima);
   bool rompeuBaixa = (rates[1].close < minima);

   bool tendenciaAlta = (emaFast > emaSlow && bid > emaSlow);
   bool tendenciaBaixa = (emaFast < emaSlow && ask < emaSlow);
   if(InpFiltroHTF)
   {
      tendenciaAlta  = tendenciaAlta  && (bid > htfEMA);
      tendenciaBaixa = tendenciaBaixa && (ask < htfEMA);
   }

   //------------------------------------------------------------------
   // Selecao do tipo de entrada (mutuamente exclusiva, nesta ordem):
   //  1) MARKET - rompimento ja confirmado na barra fechada
   //  2) LIMIT  - recuo ate a EMA rapida com tendencia intacta
   //  3) STOP   - preco se aproximando do nivel, ordem dispara no rompimento
   //------------------------------------------------------------------

   // 1) MARKET: exige rompimento confirmado + forca de candle + tendencia.
   if(tendenciaAlta && rompeuAlta && candleForte && rates[1].close > rates[1].open && rsi < 72)
   {
      Print("Entrada MARKET confirmada (rompeu maxima ", DoubleToString(maxima, _Digits),
            " fechando ", DoubleToString(rates[1].close, _Digits), ")");
      EnviarOrdem(1, ORDER_TYPE_BUY, ask, atr);
      return;
   }
   if(tendenciaBaixa && rompeuBaixa && candleForte && rates[1].close < rates[1].open && rsi > 28)
   {
      Print("Entrada MARKET confirmada (rompeu minima ", DoubleToString(minima, _Digits),
            " fechando ", DoubleToString(rates[1].close, _Digits), ")");
      EnviarOrdem(-1, ORDER_TYPE_SELL, bid, atr);
      return;
   }

   // 2) LIMIT: espera recuo ate a EMA rapida (sem rompimento ainda).
   double distEMA = MathAbs(bid - emaFast);
   double distMinOrdem = MathMax(stopsLevelPendente(), spread);
   if(tendenciaAlta && !rompeuAlta && bid > emaFast &&
      distEMA <= atr * InpDistanciaLimitATR && rsi >= 45 && rsi <= 62)
   {
      double preco = MathMin(bid - atr * 0.05, emaFast);
      if(preco <= ask - distMinOrdem)
      {
         Print("Entrada LIMIT no recuo: preco ", DoubleToString(preco, _Digits),
               " (EMA rapida ", DoubleToString(emaFast, _Digits), ")");
         EnviarOrdem(1, ORDER_TYPE_BUY_LIMIT, preco, atr);
         return;
      }
   }
   if(tendenciaBaixa && !rompeuBaixa && ask < emaFast &&
      distEMA <= atr * InpDistanciaLimitATR && rsi <= 55 && rsi >= 38)
   {
      double preco = MathMax(ask + atr * 0.05, emaFast);
      if(preco >= bid + distMinOrdem)
      {
         Print("Entrada LIMIT no recuo: preco ", DoubleToString(preco, _Digits),
               " (EMA rapida ", DoubleToString(emaFast, _Digits), ")");
         EnviarOrdem(-1, ORDER_TYPE_SELL_LIMIT, preco, atr);
         return;
      }
   }

   // 3) STOP: rompimento ainda nao confirmado, preco encostando no nivel.
   if(tendenciaAlta && !rompeuAlta && bid > emaFast + atr * InpDistanciaLimitATR &&
      bid >= maxima - atr * InpDistanciaStopATR && rsi < 75)
   {
      double preco = maxima + atr * InpDistanciaStopATR;
      if(preco > ask + distMinOrdem)
      {
         Print("Entrada STOP acima da maxima ", DoubleToString(maxima, _Digits),
               " em ", DoubleToString(preco, _Digits));
         EnviarOrdem(1, ORDER_TYPE_BUY_STOP, preco, atr);
         return;
      }
   }
   if(tendenciaBaixa && !rompeuBaixa && ask < emaFast - atr * InpDistanciaLimitATR &&
      ask <= minima + atr * InpDistanciaStopATR && rsi > 25)
   {
      double preco = minima - atr * InpDistanciaStopATR;
      if(preco < bid - distMinOrdem)
      {
         Print("Entrada STOP abaixo da minima ", DoubleToString(minima, _Digits),
               " em ", DoubleToString(preco, _Digits));
         EnviarOrdem(-1, ORDER_TYPE_SELL_STOP, preco, atr);
         return;
      }
   }
}

//+------------------------------------------------------------------+
void OnTick()
{
   if(DiaAtual() != ultimoDia)
   {
      ultimoDia = DiaAtual();
      equityInicioDia = AccountInfoDouble(ACCOUNT_EQUITY);
      multiplicadorProgressao = 1.0;
      ResetarCiclo("novo dia");
   }

   double perdaDia = equityInicioDia - AccountInfoDouble(ACCOUNT_EQUITY);
   if(perdaDia >= InpPerdaMaximaDiaUSD)
   {
      if(ContarPosicoes() > 0) FecharTudo("perda maxima diaria");
      ApagarPendentes();
      haviaPosicao = false;
      return;
   }

   GerenciarPosicoes();
   DetectarFechamento();
   if(VerificarMetaEReset()) return;
   ProcurarEntrada();
}
