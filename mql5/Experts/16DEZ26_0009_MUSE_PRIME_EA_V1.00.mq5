//+------------------------------------------------------------------+
//| MUSE_PRIME_EA_V1.mq5                                             |
//| EA de tendencia com risco fixo, custo controlado e trava diaria. |
//|                                                                  |
//| Principios (aprendidos nos testes de 16/12/2026):                |
//|  * Risco CONSTANTE por operacao (nao varia com a distancia da MA)|
//|  * Stop nunca menor que 3x o spread (evita stop de ruido)        |
//|  * Alvo sempre >= 2R (o teste com RR 1,2 nao tinha margem p/     |
//|    pagar o spread do VOL_75)                                     |
//|  * Break-even SO quando o preco percorreu 1R E com folga real    |
//|    (BE no preco de entrada fecha no prejuizo por causa do spread)|
//|  * Trava diaria por EQUITY (conta realizado + flutuante)         |
//|  * Sem grid, sem martingale, sem rajada de ordens                |
//|  * Filtro de spread obrigatorio (custo maximo no alvo)           |
//|                                                                  |
//| AVISO: nao existe garantia de lucro. Valide no Strategy Tester   |
//| com dados por tick antes de qualquer conta real.                 |
//+------------------------------------------------------------------+
#property strict
#property version   "1.00"
#property description "Trend EA: risco fixo, RR>=2, trava diaria por equity e filtro de custo."

#include <Trade/Trade.mqh>
CTrade trade;

//+------------------------------------------------------------------+
//| INPUTS                                                           |
//+------------------------------------------------------------------+
input group "=== 1. RISCO ==="
input double InpRiscoPorTradePct   = 0.50;   // Risco por operacao (% do equity)
input double InpToleranciaRisco    = 1.50;   // Teto do risco efetivo (x risco alvo)
input double InpPerdaMaxDiaPct     = 2.00;   // Trava diaria (% do equity); 0 = desliga
input int    InpMaxPosicoes        = 1;      // Maximo de posicoes simultaneas
input double InpLoteMaximo         = 1.00;   // Teto de lote
input long   InpMagic              = 20261217;

input group "=== 2. ESTRATEGIA ==="
input ENUM_TIMEFRAMES InpTF        = PERIOD_M5;  // Timeframe de sinal
input int    InpBarrasRompimento   = 20;     // Barras do canal de rompimento
input int    InpEMA_Rapida         = 20;
input int    InpEMA_Lenta          = 50;
input int    InpRSI_Periodo        = 14;
input int    InpATR_Periodo        = 14;
input double InpSL_MultATR         = 2.00;   // Stop = ATR x este fator
input double InpTP_MultR           = 2.00;   // Alvo = R x este fator
input bool   InpFiltroHTF          = true;   // So opera a favor do TF maior
input ENUM_TIMEFRAMES InpHTF       = PERIOD_H1;
input int    InpHTF_EMA_Periodo    = 100;
input double InpRSI_MaxCompra      = 75.0;   // Nao compra acima disso
input double InpRSI_MinVenda       = 25.0;   // Nao vende abaixo disso

input group "=== 3. CUSTOS E EXECUCAO ==="
input double InpSpreadMaxATR       = 0.20;   // Spread maximo como fracao do ATR
input int    InpSpreadMaxPontos    = 0;      // Spread maximo em pontos (0 = usa so ATR)
input int    InpSlippagePontos     = 20;     // Desvio maximo
input int    InpCooldownBarras     = 2;      // Barras de pausa apos fechar posicao

input group "=== 4. GESTAO DA POSICAO ==="
input double InpBreakEven_R        = 1.00;   // Move o stop para +custo em 1R
input double InpTrailingInicio_R   = 1.50;   // Inicia trailing em 1,5R
input double InpTrailingDistATR    = 1.20;   // Distancia do trailing (ATR)
input double InpTrailingPassoATR   = 0.30;   // Passo minimo do trailing (ATR)

input group "=== 5. HORARIO (hora do servidor) ==="
input bool   InpUsarHorario        = false;
input int    InpHoraInicio         = 0;
input int    InpHoraFim            = 24;

input group "=== 6. DIAGNOSTICO ==="
input bool   InpLog                = true;

//+------------------------------------------------------------------+
//| ESTADO                                                           |
//+------------------------------------------------------------------+
int      hEMA_F = INVALID_HANDLE;
int      hEMA_S = INVALID_HANDLE;
int      hRSI   = INVALID_HANDLE;
int      hATR   = INVALID_HANDLE;
int      hHTF   = INVALID_HANDLE;

datetime g_dia            = 0;
double   g_equityDia      = 0.0;
bool     g_travadoDia     = false;
datetime g_barraAvaliada  = 0;
datetime g_cooldownAte    = 0;
bool     g_haviaPosicao   = false;
double   g_riscoReferencia = 0.0;

//+------------------------------------------------------------------+
//| HELPERS                                                          |
//+------------------------------------------------------------------+
void Log(string s)
{
   if(InpLog) Print(s);
}

double SpreadPreco()
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double s = ask - bid;
   if(s <= 0.0) s = _Point;
   return s;
}

// USD por 1.0 de variacao de preco, para 1 lote.
double UnidadePorLote()
{
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0.0 || ts <= 0.0) return 0.0;
   return tv / ts;
}

int DecimaisStep(double step)
{
   for(int d = 0; d <= 8; d++)
   {
      double f = MathPow(10.0, (double)d);
      if(MathAbs(step * f - MathRound(step * f)) < 1e-9) return d;
   }
   return 8;
}

double NormalizarLote(double lote)
{
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) step = 0.01;
   if(maxLot <= 0.0) maxLot = InpLoteMaximo;
   maxLot = MathMin(maxLot, InpLoteMaximo);

   lote = MathFloor(lote / step + 1e-8) * step;
   lote = MathMin(lote, maxLot);
   if(lote < minLot) lote = 0.0;   // nao arredonda para cima: estouraria o risco
   return NormalizeDouble(lote, DecimaisStep(step));
}

double BufferValor(int handle, int shift)
{
   if(handle == INVALID_HANDLE) return 0.0;
   double b[];
   if(CopyBuffer(handle, 0, shift, 1, b) < 1) return 0.0;
   return b[0];
}

datetime DiaAtual()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   return StructToTime(dt);
}

bool HorarioPermitido()
{
   if(!InpUsarHorario) return true;
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(InpHoraInicio == InpHoraFim) return true;
   if(InpHoraInicio < InpHoraFim)
      return (dt.hour >= InpHoraInicio && dt.hour < InpHoraFim);
   return (dt.hour >= InpHoraInicio || dt.hour < InpHoraFim);
}

int ContarPosicoes()
{
   int total = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == InpMagic) total++;
   }
   return total;
}

void FecharTudo(string motivo)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(!trade.PositionClose(tk))
         Log(StringFormat("Falha ao fechar #%I64u (%s) retcode=%d %s", tk, motivo,
                          trade.ResultRetcode(), trade.ResultRetcodeDescription()));
   }
}

//+------------------------------------------------------------------+
//| INIT                                                             |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippagePontos);
   trade.SetTypeFillingBySymbol(_Symbol);

   if(InpBarrasRompimento < 5)
   { Print("ERRO: InpBarrasRompimento deve ser >= 5"); return INIT_PARAMETERS_INCORRECT; }
   if(InpSL_MultATR <= 0.0 || InpTP_MultR <= 0.0)
   { Print("ERRO: InpSL_MultATR e InpTP_MultR devem ser > 0"); return INIT_PARAMETERS_INCORRECT; }

   hEMA_F = iMA(_Symbol, InpTF, InpEMA_Rapida, 0, MODE_EMA, PRICE_CLOSE);
   hEMA_S = iMA(_Symbol, InpTF, InpEMA_Lenta,  0, MODE_EMA, PRICE_CLOSE);
   hRSI   = iRSI(_Symbol, InpTF, InpRSI_Periodo, PRICE_CLOSE);
   hATR   = iATR(_Symbol, InpTF, InpATR_Periodo);

   if(hEMA_F == INVALID_HANDLE || hEMA_S == INVALID_HANDLE ||
      hRSI == INVALID_HANDLE || hATR == INVALID_HANDLE)
   {
      Print("ERRO: falha ao criar indicadores. Ultimo erro=", GetLastError());
      return INIT_FAILED;
   }

   if(InpFiltroHTF)
   {
      hHTF = iMA(_Symbol, InpHTF, InpHTF_EMA_Periodo, 0, MODE_EMA, PRICE_CLOSE);
      if(hHTF == INVALID_HANDLE)
      {
         Print("ERRO: falha ao criar EMA do TF maior. Ultimo erro=", GetLastError());
         return INIT_FAILED;
      }
   }

   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      Print("AVISO: negociacao automatica desabilitada no terminal/EA.");

   g_dia = DiaAtual();
   g_equityDia = AccountInfoDouble(ACCOUNT_EQUITY);
   g_travadoDia = false;
   g_cooldownAte = 0;
   g_haviaPosicao = false;

   double unidade = UnidadePorLote();
   Print("MUSE_PRIME_EA_V1 iniciado em ", _Symbol, " TF=", EnumToString(InpTF),
         " | digits=", _Digits,
         " ponto=", DoubleToString(_Point, 8),
         " spread=", DoubleToString(SpreadPreco() / _Point, 0), " pts",
         " unidade/lote=", DoubleToString(unidade, 2),
         " vol_min=", DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), 2),
         " stops_level=", SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL));

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(hEMA_F != INVALID_HANDLE) IndicatorRelease(hEMA_F);
   if(hEMA_S != INVALID_HANDLE) IndicatorRelease(hEMA_S);
   if(hRSI   != INVALID_HANDLE) IndicatorRelease(hRSI);
   if(hATR   != INVALID_HANDLE) IndicatorRelease(hATR);
   if(hHTF   != INVALID_HANDLE) IndicatorRelease(hHTF);
}

//+------------------------------------------------------------------+
//| SINAL (avaliado na barra FECHADA, sem repintagem)                |
//+------------------------------------------------------------------+
int Sinal()
{
   int precisa = InpBarrasRompimento + 3;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, InpTF, 0, precisa, r) < precisa) return 0;

   double emaF = BufferValor(hEMA_F, 1);
   double emaS = BufferValor(hEMA_S, 1);
   double rsi  = BufferValor(hRSI,   1);
   double atr  = BufferValor(hATR,   1);
   if(emaF <= 0.0 || emaS <= 0.0 || atr <= 0.0 || rsi <= 0.0) return 0;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   // Canal das barras anteriores (exclui a barra 1 que e a avaliada)
   double hh = r[2].high;
   double ll = r[2].low;
   for(int i = 3; i <= InpBarrasRompimento + 1; i++)
   {
      if(r[i].high > hh) hh = r[i].high;
      if(r[i].low  < ll) ll = r[i].low;
   }

   bool rompeuAlta  = (r[1].close > hh);
   bool rompeuBaixa = (r[1].close < ll);

   bool tendAlta  = (emaF > emaS && bid > emaS);
   bool tendBaixa = (emaF < emaS && ask < emaS);

   if(InpFiltroHTF)
   {
      double htf = BufferValor(hHTF, 1);
      if(htf <= 0.0) return 0;
      tendAlta  = tendAlta  && (bid > htf);
      tendBaixa = tendBaixa && (ask < htf);
   }

   if(tendAlta  && rompeuAlta  && rsi < InpRSI_MaxCompra) return 1;
   if(tendBaixa && rompeuBaixa && rsi > InpRSI_MinVenda)  return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| ENTRADA                                                          |
//+------------------------------------------------------------------+
bool Abrir(int dir)
{
   double atr = BufferValor(hATR, 1);
   if(atr <= 0.0) return false;

   double spread = SpreadPreco();
   int stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double distMinBroker = stopsLevel * _Point;
   double distMinSpread = spread * 3.0;     // stop de ruido: minimo 3 spreads
   double distMin = MathMax(distMinBroker, distMinSpread);

   //--- Filtro de custo: spread maximo (o mais restritivo entre pontos e ATR)
   double lim = 0.0;
   if(InpSpreadMaxPontos > 0) lim = InpSpreadMaxPontos * _Point;
   if(InpSpreadMaxATR > 0.0)
   {
      double limATR = atr * InpSpreadMaxATR;
      lim = (lim > 0.0) ? MathMin(lim, limATR) : limATR;
   }
   if(lim > 0.0 && spread > lim)
   {
      Log(StringFormat("Entrada bloqueada: spread %.0f pts acima do limite %.0f pts",
                       spread / _Point, lim / _Point));
      return false;
   }

   //--- Distancias
   double distSL = MathMax(atr * InpSL_MultATR, distMin);
   double distTP = distSL * InpTP_MultR;

   //--- Custo do spread no alvo
   if(distTP > 0.0 && spread > distTP * 0.25)
   {
      Log(StringFormat("Entrada bloqueada: spread e %.1f%% do alvo",
                       spread / distTP * 100.0));
      return false;
   }

   //--- Lote por risco
   double unidade = UnidadePorLote();
   double equity  = AccountInfoDouble(ACCOUNT_EQUITY);
   double riscoUSD = equity * InpRiscoPorTradePct / 100.0;
   if(unidade <= 0.0 || riscoUSD <= 0.0 || distSL <= 0.0) return false;

   double loteBruto = riscoUSD / (distSL * unidade);
   double lote = NormalizarLote(loteBruto);
   if(lote <= 0.0)
   {
      //--- Lote minimo do simbolo nao cabe no risco alvo.
      //--- 1) tenta apertar o stop para caber no lote minimo (respeitando o minimo de ruido)
      double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
      double distAjuste = (minLot > 0.0) ? riscoUSD / (minLot * unidade) : 0.0;
      if(minLot > 0.0 && distAjuste >= distMin && distAjuste < distSL)
      {
         Log(StringFormat("Stop ajustado ao lote minimo: %.0f pts -> %.0f pts (risco alvo %.2f USD)",
                          distSL / _Point, distAjuste / _Point, riscoUSD));
         distSL = distAjuste;
         distTP = distSL * InpTP_MultR;
         lote = minLot;
      }
      //--- 2) se o risco do lote minimo cabe na tolerancia, aceita
      else if(minLot > 0.0 && (minLot * unidade * distSL) <= riscoUSD * InpToleranciaRisco)
      {
         Log(StringFormat("Lote minimo aceito: risco efetivo %.2f USD (alvo %.2f, tolerancia %.2f)",
                          minLot * unidade * distSL, riscoUSD, riscoUSD * InpToleranciaRisco));
         lote = minLot;
      }
      else
      {
         Log(StringFormat("Entrada ignorada: lote calculado (%.4f) abaixo do minimo e risco do lote minimo "
                          "(%.2f USD) acima da tolerancia (%.2f USD).",
                          loteBruto, minLot * unidade * distSL, riscoUSD * InpToleranciaRisco));
         return false;
      }
   }

   double riscoEfetivo = distSL * unidade * lote;
   if(riscoEfetivo > riscoUSD * InpToleranciaRisco)
   {
      Log(StringFormat("Entrada ignorada: risco efetivo %.2f USD acima da tolerancia %.2f USD",
                       riscoEfetivo, riscoUSD * InpToleranciaRisco));
      return false;
   }

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double preco = (dir > 0) ? ask : bid;
   double sl = NormalizeDouble((dir > 0) ? preco - distSL : preco + distSL, _Digits);
   double tp = NormalizeDouble((dir > 0) ? preco + distTP : preco - distTP, _Digits);

   //--- Margem
   double margem = 0.0;
   ENUM_ORDER_TYPE tipo = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!OrderCalcMargin(tipo, _Symbol, lote, preco, margem))
   { Log("Entrada ignorada: OrderCalcMargin falhou"); return false; }
   double margemLivre = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(margem > margemLivre * 0.80)
   {
      Log(StringFormat("Entrada ignorada: margem %.2f > 80%% da livre %.2f", margem, margemLivre));
      return false;
   }

   bool ok = (dir > 0) ? trade.Buy(lote, _Symbol, 0.0, sl, tp, "MUSE_PRIME")
                       : trade.Sell(lote, _Symbol, 0.0, sl, tp, "MUSE_PRIME");

   if(!ok || trade.ResultRetcode() != TRADE_RETCODE_DONE)
   {
      Log(StringFormat("ORDEM REJEITADA %s lote=%.2f preco=%s retcode=%d (%s) comentario=%s",
                       (dir > 0 ? "BUY" : "SELL"), lote,
                       DoubleToString(preco, _Digits), trade.ResultRetcode(),
                       trade.ResultRetcodeDescription(), trade.ResultComment()));
      return false;
   }

   g_riscoReferencia = riscoEfetivo;
   Print(StringFormat("ENTRADA %s lote=%.2f preco=%s SL=%s TP=%s risco=%.2f USD (%.2f%%)",
                      (dir > 0 ? "BUY" : "SELL"), lote,
                      DoubleToString(preco, _Digits), DoubleToString(sl, _Digits),
                      DoubleToString(tp, _Digits), riscoEfetivo,
                      riscoEfetivo / equity * 100.0));
   return true;
}

//+------------------------------------------------------------------+
//| GESTAO: break-even com folga real + trailing por R               |
//+------------------------------------------------------------------+
void GerenciarPosicoes()
{
   double atr = BufferValor(hATR, 1);
   if(atr <= 0.0) return;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double spread = SpreadPreco();
   int stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double distMin = MathMax(stopsLevel * _Point, spread * 1.2);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      long   tipo    = PositionGetInteger(POSITION_TYPE);
      double abertura = PositionGetDouble(POSITION_PRICE_OPEN);
      double slAtual = PositionGetDouble(POSITION_SL);
      double tpAtual = PositionGetDouble(POSITION_TP);
      if(tpAtual <= 0.0) continue;

      // R derivado do TP: alvo = R * InpTP_MultR
      double R = MathAbs(tpAtual - abertura) / MathMax(InpTP_MultR, 0.01);
      if(R <= 0.0) continue;

      bool   compra = (tipo == POSITION_TYPE_BUY);
      double desloc = compra ? (bid - abertura) : (abertura - ask);
      double rAtual = desloc / R;
      double novoSL = slAtual;

      //--- Break-even: so apos 1R, e com folga que cubra o spread
      if(InpBreakEven_R > 0.0 && rAtual >= InpBreakEven_R)
      {
         double trava = MathMax(spread + atr * 0.20, R * 0.25);
         if(compra)
         {
            double alvo = abertura + trava;
            if(novoSL < alvo) novoSL = alvo;
         }
         else
         {
            double alvo = abertura - trava;
            if(novoSL == 0.0 || novoSL > alvo) novoSL = alvo;
         }
      }

      //--- Trailing: so apos 1,5R, sempre melhorando
      if(InpTrailingInicio_R > 0.0 && rAtual >= InpTrailingInicio_R)
      {
         double dist = MathMax(atr * InpTrailingDistATR, distMin);
         double passo = MathMax(atr * InpTrailingPassoATR, _Point * 10);
         if(compra)
         {
            double cand = bid - dist;
            if(cand > novoSL + passo && cand > abertura) novoSL = cand;
         }
         else
         {
            double cand = ask + dist;
            if(novoSL == 0.0 || (cand < novoSL - passo && cand < abertura)) novoSL = cand;
         }
      }

      if(novoSL <= 0.0) continue;
      if(MathAbs(novoSL - slAtual) < _Point * 0.5) continue;

      //--- Validacao antes de enviar
      if(compra && novoSL > bid - distMin) continue;
      if(!compra && novoSL < ask + distMin) continue;
      if(compra && novoSL >= tpAtual) continue;
      if(!compra && novoSL <= tpAtual) continue;

      novoSL = NormalizeDouble(novoSL, _Digits);
      if(!trade.PositionModify(tk, novoSL, tpAtual))
         Log(StringFormat("Falha ao mover SL #%I64u retcode=%d (%s)",
                          tk, trade.ResultRetcode(), trade.ResultRetcodeDescription()));
      else
         Log(StringFormat("SL ajustado #%I64u -> %s (%.2fR)", tk,
                          DoubleToString(novoSL, _Digits), rAtual));
   }
}

//+------------------------------------------------------------------+
//| TRAVA DIARIA POR EQUITY (realizado + flutuante)                  |
//+------------------------------------------------------------------+
bool TravaDiaria()
{
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);

   if(g_travadoDia)
   {
      if(ContarPosicoes() > 0) FecharTudo("travado dia");
      return true;
   }

   if(InpPerdaMaxDiaPct <= 0.0) return false;

   double limite = g_equityDia * InpPerdaMaxDiaPct / 100.0;
   if((g_equityDia - equity) >= limite)
   {
      Print(StringFormat("TRAVA DIARIA: equity %.2f caiu %.2f USD (%.2f%%) desde %.2f. Encerrando o dia.",
                         equity, g_equityDia - equity,
                         (g_equityDia - equity) / g_equityDia * 100.0, g_equityDia));
      FecharTudo("trava diaria");
      g_travadoDia = true;
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| ONTICK                                                           |
//+------------------------------------------------------------------+
void OnTick()
{
   //--- Virada de dia: reseta trava e referencia
   datetime hoje = DiaAtual();
   if(hoje != g_dia)
   {
      g_dia = hoje;
      g_equityDia = AccountInfoDouble(ACCOUNT_EQUITY);
      g_travadoDia = false;
      Log(StringFormat("Novo dia. Equity de referencia: %.2f", g_equityDia));
   }

   if(TravaDiaria()) return;

   GerenciarPosicoes();

   int pos = ContarPosicoes();

   //--- Detecta fechamento para aplicar cooldown
   if(g_haviaPosicao && pos == 0)
   {
      g_cooldownAte = iTime(_Symbol, InpTF, 0) + (datetime)(InpCooldownBarras * PeriodSeconds(InpTF));
      Log(StringFormat("Posicao encerrada. Cooldown ate %s", TimeToString(g_cooldownAte, TIME_DATE|TIME_MINUTES)));
   }
   g_haviaPosicao = (pos > 0);

   if(pos >= InpMaxPosicoes) return;
   if(!HorarioPermitido()) return;
   if(TimeCurrent() < g_cooldownAte) return;

   //--- Uma avaliacao por barra fechada
   datetime barra = iTime(_Symbol, InpTF, 0);
   if(barra == 0 || barra == g_barraAvaliada) return;
   g_barraAvaliada = barra;

   int s = Sinal();
   if(s == 0) return;

   Abrir(s);
}
//+------------------------------------------------------------------+
