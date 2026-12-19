//+------------------------------------------------------------------+
//|                                PURE_STRUCTURE_PRO_V1_13DEZ26.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                       PureStructure_Pro_V1.mq5   |
//|                        Arquitetura Modular - Prioridade Real     |
//+------------------------------------------------------------------+
#property copyright "Fabiano Pires - Trading Systems"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//====================================================================
// 1. CONTROLE DE LICENÇA COMERCIAL (EDITE AQUI ANTES DE COMPILAR .EX5)
//====================================================================
const bool     LICENCA_LIBERAR_DEMO = true;               // True = Roda livre em contas Demo
const datetime LICENCA_VALIDADE     = D'2027.01.31 23:59'; // Data de expiração para clientes
const long     CONTAS_AUTORIZADAS[] = {
   12345678, // Conta Cliente 1 (Substitua pelo Login MT5 do cliente)
   87654321, // Conta Cliente 2 (Substitua pelo Login MT5 do cliente)
   0         // Espaço extra
};

//====================================================================
// 2. ENUMS E MODOS MODULARES (1 METODOLOGIA POR VEZ)
//====================================================================
enum ENUM_MODO_SETUP
{
   MODO_1_FELIPE_AMORIM   = 1, // 1: Estrutura Pura + Zona O/D (RR >= 250%)
   MODO_2_SMC_BREAKER     = 2, // 2: [Em breve] Varredura + CHoCH + Breaker
   MODO_3_PDH_PDL_SWEEP   = 3, // 3: [Em breve] Varredura Max/Min Dia Anterior
   MODO_4_FVG_SNIPER      = 4, // 4: [Em breve] Fair Value Gap (50%)
   MODO_5_CUNHA_FIBO      = 5, // 5: [Em breve] Exaustão + Retração Fibo
   MODO_6_MANUAL_ASSIST   = 6  // 6: 100% Manual Assistido (Gestão + Plotagem)
};

enum ENUM_TIPO_RISCO
{
   RISCO_EM_DOLAR      = 0, // Valor Fixo em Dólar ($) por Operação
   RISCO_EM_PERCENTUAL = 1  // Percentual (%) do Saldo da Conta por Operação
};

//====================================================================
// 3. PARÂMETROS DE ENTRADA (100% EM % E DÓLAR - ZERO PONTOS/PIPS)
//====================================================================
input group "=== 1. SELEÇÃO DE METODOLOGIA (AGNÓSTICA DE TIMEFRAME) ==="
input ENUM_MODO_SETUP InpModoSetup         = MODO_1_FELIPE_AMORIM; // Metodologia Ativa
input bool            InpAutoTradingAtivo  = true;                 // Iniciar com Robô Automático Ligado?
input int             InpForcaFractal      = 3;                    // Candles de cada lado para validar Topo/Fundo
input double          InpImpulsoMinPct     = 150.0;                // Impulso mínimo (% do tamanho do candle base)

input group "=== 2. GESTÃO DE RISCO EM DÓLAR ($) E PERCENTUAL (%) ==="
input ENUM_TIPO_RISCO InpTipoRisco         = RISCO_EM_DOLAR;       // Modo de Cálculo de Risco
input double          InpValorRisco        = 5.0;                  // Risco por Ordem ($ Dólar OU % da Banca)
input double          InpRetornoMinimoPct  = 250.0;                // Retorno Mínimo Exigido (% do Risco - Ex: 250% = 2.5:1)
input double          InpFolgaStopPct      = 15.0;                 // Folga extra no Stop (% do tamanho da zona)
input double          InpStopPadraoManual  = 1.0;                  // Stop padrão para clique Manual (% do preço)

input group "=== 3. PROTEÇÃO DE LUCRO (BREAKEVEN E TRAILING EM %) ==="
input bool            InpUsarBreakeven     = true;                 // Ativar Breakeven Automático?
input double          InpGatilhoBEPct      = 40.0;                 // Gatilho Breakeven (% do caminho até o Alvo)
input double          InpLucroTravaBEPct   = 10.0;                 // Lucro garantido no BE (% do Risco inicial)
input bool            InpUsarTrailing      = true;                 // Ativar Trailing Stop Protetor?
input double          InpGatilhoTrailPct   = 60.0;                 // Gatilho Trailing (% do caminho até o Alvo)
input double          InpDistanciaTrailPct = 35.0;                 // Distância do Trailing (% do tamanho do Alvo)

input group "=== 4. BLINDAGEM DIÁRIA E EXECUÇÃO REAL (SLIPPAGE/SPREAD) ==="
input double          InpMetaDiariaPct     = 6.0;                  // Meta de Ganho Diário (% da Banca - 0=Desliga)
input double          InpPerdaMaximaDiaPct = 4.0;                  // Limite de Perda Diária (% da Banca - 0=Desliga)
input double          InpMaxSpreadPctStop  = 15.0;                 // Spread Máximo Aceito (% do tamanho do Stop)
input double          InpMaxDesvioPctStop  = 10.0;                 // Tolerância de Slippage/Desvio (% do tamanho do Stop)
input long            InpMagicNumber       = 202612;               // Número Mágico Único do Robô

//====================================================================
// 4. VARIÁVEIS GLOBAIS E ESTRUTURAS DE MERCADO
//====================================================================
CTrade         trade;
CPositionInfo  posInfo;
CSymbolInfo    symInfo;

ENUM_MODO_SETUP g_modoAtual;
bool            g_autoAtivo;
datetime        g_ultimaBarra = 0;
double          g_saldoInicioDia = 0.0;
int             g_diaAtual = -1;
bool            g_bloqueioDiario = false;
string          g_motivoBloqueio = "";

// Estrutura de Mercado (Felipe Amorim Pure Structure)
int    g_tendencia = 0;           // 1 = Alta, -1 = Baixa, 0 = Indefinida
double g_topoValido = 0.0;
double g_fundoValido = 0.0;
double g_ultimoTopoSwing = 0.0;
double g_ultimoFundoSwing = 0.0;
datetime g_tempoTopoSwing = 0;
datetime g_tempoFundoSwing = 0;

// Zona de Oferta / Demanda Ativa
struct ZonaOD
{
   bool     ativa;
   bool     mitigada;
   int      direcao;      // 1 = Demanda (Compra), -1 = Oferta (Venda)
   double   precoSup;
   double   precoInf;
   datetime tempoInicio;
   string   nomeObj;
};
ZonaOD g_zonaAtual;

// Nomes dos Objetos Visuais
const string PFX = "PSP_V1_";

//====================================================================
// 5. INICIALIZAÇÃO E VERIFICAÇÃO DE LICENÇA
//====================================================================
int OnInit()
{
   if(!VerificarLicenca())
   {
      Alert("LICENÇA INVÁLIDA OU EXPIRADA! Contate o suporte para ativar a conta: ", AccountInfoInteger(ACCOUNT_LOGIN));
      return(INIT_FAILED);
   }

   if(!symInfo.Name(_Symbol))
      return(INIT_FAILED);
   symInfo.RefreshRates();

   // Configura CTrade para máxima compatibilidade em conta real
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetTypeFilling(DetectarFillingMode());
   trade.SetAsyncMode(false);

   g_modoAtual = InpModoSetup;
   g_autoAtivo = InpAutoTradingAtivo;
   g_zonaAtual.ativa = false;

   AtualizarControleDiario();
   CriarPainel();
   AnalisarEstruturaCompleta();
   AtualizarVisuais();

   // Timer de 250ms para atualizar gráficos sem atrasar o OnTick
   EventSetMillisecondTimer(250);

   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   LimparObjetos();
}

//====================================================================
// 6. LOOP DE EXECUÇÃO REAL (ON-TICK ULTRA-LEVE)
//====================================================================
void OnTick()
{
   if(!symInfo.RefreshRates()) return;

   AtualizarControleDiario();
   if(g_bloqueioDiario) return;

   // 1. Gestão ativa das posições abertas no servidor real
   GerenciarPosicoesAbertas();

   // 2. Atualização estrutural a cada nova vela fechada (qualquer timeframe)
   datetime tempoBarra0 = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(tempoBarra0 != g_ultimaBarra)
   {
      g_ultimaBarra = tempoBarra0;
      AnalisarEstruturaCompleta();
   }

   // 3. Execução de gatilhos automáticos se o modo Auto estiver ligado
   if(g_autoAtivo && ContarPosicoesAbertas() == 0)
   {
      switch(g_modoAtual)
      {
         case MODO_1_FELIPE_AMORIM:
            ExecutarGatilhoModo1();
            break;
         case MODO_6_MANUAL_ASSIST:
            // Apenas aguarda clique manual nos botões
            break;
         default:
            // Modos 2 a 5 serão plugados aqui na próxima etapa
            break;
      }
   }
}

//====================================================================
// 7. LOOP VISUAL PARALELO (ON-TIMER)
//====================================================================
void OnTimer()
{
   AtualizarPainel();
   DesenharCaixasPosicaoAtiva();
   ChartRedraw(0);
}

//====================================================================
// 8. MODO 1: ESTRUTURA PURA + ZONA DE OFERTA/DEMANDA (FELIPE AMORIM)
//====================================================================
void AnalisarEstruturaCompleta()
{
   int totalBarras = iBars(_Symbol, PERIOD_CURRENT);
   if(totalBarras < 100) return;

   int f = MathMax(2, InpForcaFractal);
   int lookback = MathMin(250, totalBarras - f - 2);

   g_tendencia = 0;
   g_topoValido = 0.0;
   g_fundoValido = 0.0;
   g_ultimoTopoSwing = 0.0;
   g_ultimoFundoSwing = 0.0;

   // Varre do passado para o presente (candles fechados: i >= f)
   for(int i = lookback; i >= f; i--)
   {
      double highI = iHigh(_Symbol, PERIOD_CURRENT, i);
      double lowI  = iLow(_Symbol, PERIOD_CURRENT, i);
      double closeI = iClose(_Symbol, PERIOD_CURRENT, i);

      // Verifica se é Swing High local
      bool isSwingHigh = true;
      for(int k = 1; k <= f; k++)
      {
         if(iHigh(_Symbol, PERIOD_CURRENT, i + k) >= highI || iHigh(_Symbol, PERIOD_CURRENT, i - k) > highI)
         {
            isSwingHigh = false;
            break;
         }
      }
      if(isSwingHigh)
      {
         g_ultimoTopoSwing = highI;
         g_tempoTopoSwing  = iTime(_Symbol, PERIOD_CURRENT, i);
         if(g_topoValido == 0.0) g_topoValido = highI;
      }

      // Verifica se é Swing Low local
      bool isSwingLow = true;
      for(int k = 1; k <= f; k++)
      {
         if(iLow(_Symbol, PERIOD_CURRENT, i + k) <= lowI || iLow(_Symbol, PERIOD_CURRENT, i - k) < lowI)
         {
            isSwingLow = false;
            break;
         }
      }
      if(isSwingLow)
      {
         g_ultimoFundoSwing = lowI;
         g_tempoFundoSwing  = iTime(_Symbol, PERIOD_CURRENT, i);
         if(g_fundoValido == 0.0) g_fundoValido = lowI;
      }

      // REGRA DE OURO DA ESTRUTURA VÁLIDA:
      // Rompeu Topo Válido para cima -> Confirma Tendência de Alta e valida o Fundo que gerou o rompimento
      if(g_topoValido > 0.0 && closeI > g_topoValido)
      {
         g_tendencia = 1;
         if(g_ultimoFundoSwing > 0.0)
            g_fundoValido = g_ultimoFundoSwing;
         g_topoValido = highI; // Atualiza próximo topo a ser batido
         IdentificarZonaDemanda(i);
      }
      // Rompeu Fundo Válido para baixo -> Confirma Tendência de Baixa e valida o Topo que gerou o rompimento
      else if(g_fundoValido > 0.0 && closeI < g_fundoValido)
      {
         g_tendencia = -1;
         if(g_ultimoTopoSwing > 0.0)
            g_topoValido = g_ultimoTopoSwing;
         g_fundoValido = lowI; // Atualiza próximo fundo a ser batido
         IdentificarZonaOferta(i);
      }
   }

   // Atualiza maior topo/fundo atual da pernada vigente
   int barraMaisAlta = iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, 30, 1);
   int barraMaisBaixa = iLowest(_Symbol, PERIOD_CURRENT, MODE_LOW, 30, 1);
   if(g_tendencia == 1 && barraMaisAlta >= 1)
      g_topoValido = MathMax(g_topoValido, iHigh(_Symbol, PERIOD_CURRENT, barraMaisAlta));
   if(g_tendencia == -1 && barraMaisBaixa >= 1)
      g_fundoValido = MathMin(g_fundoValido, iLow(_Symbol, PERIOD_CURRENT, barraMaisBaixa));

   DesenharEstruturaEZona();
}

void IdentificarZonaDemanda(int idxRompimento)
{
   // Procura o último candle de baixa (base) antes do movimento de impulso
   for(int j = idxRompimento; j < idxRompimento + 15; j++)
   {
      double openJ  = iOpen(_Symbol, PERIOD_CURRENT, j);
      double closeJ = iClose(_Symbol, PERIOD_CURRENT, j);
      double highJ  = iHigh(_Symbol, PERIOD_CURRENT, j);
      double lowJ   = iLow(_Symbol, PERIOD_CURRENT, j);
      double tamBase = highJ - lowJ;

      if(closeJ < openJ && tamBase > 0)
      {
         // Verifica se houve impulso forte saindo dessa base
         double highImpulso = iHigh(_Symbol, PERIOD_CURRENT, idxRompimento);
         double impulsoPct = ((highImpulso - highJ) / tamBase) * 100.0;

         if(impulsoPct >= InpImpulsoMinPct)
         {
            g_zonaAtual.ativa       = true;
            g_zonaAtual.mitigada    = false;
            g_zonaAtual.direcao     = 1;
            g_zonaAtual.precoSup    = highJ;
            g_zonaAtual.precoInf    = lowJ;
            g_zonaAtual.tempoInicio = iTime(_Symbol, PERIOD_CURRENT, j);
            return;
         }
      }
   }
}

void IdentificarZonaOferta(int idxRompimento)
{
   // Procura o último candle de alta (base) antes do movimento de queda forte
   for(int j = idxRompimento; j < idxRompimento + 15; j++)
   {
      double openJ  = iOpen(_Symbol, PERIOD_CURRENT, j);
      double closeJ = iClose(_Symbol, PERIOD_CURRENT, j);
      double highJ  = iHigh(_Symbol, PERIOD_CURRENT, j);
      double lowJ   = iLow(_Symbol, PERIOD_CURRENT, j);
      double tamBase = highJ - lowJ;

      if(closeJ > openJ && tamBase > 0)
      {
         double lowImpulso = iLow(_Symbol, PERIOD_CURRENT, idxRompimento);
         double impulsoPct = ((lowJ - lowImpulso) / tamBase) * 100.0;

         if(impulsoPct >= InpImpulsoMinPct)
         {
            g_zonaAtual.ativa       = true;
            g_zonaAtual.mitigada    = false;
            g_zonaAtual.direcao     = -1;
            g_zonaAtual.precoSup    = highJ;
            g_zonaAtual.precoInf    = lowJ;
            g_zonaAtual.tempoInicio = iTime(_Symbol, PERIOD_CURRENT, j);
            return;
         }
      }
   }
}

void ExecutarGatilhoModo1()
{
   if(!g_zonaAtual.ativa || g_zonaAtual.mitigada) return;

   double ask = symInfo.Ask();
   double bid = symInfo.Bid();
   double spread = ask - bid;
   double tamZona = g_zonaAtual.precoSup - g_zonaAtual.precoInf;
   if(tamZona <= 0) return;

   // 1. GATILHO DE COMPRA (Tendência Alta + Preço retornou na Zona de Demanda)
   if(g_tendencia == 1 && g_zonaAtual.direcao == 1)
   {
      if(ask <= g_zonaAtual.precoSup && ask >= g_zonaAtual.precoInf)
      {
         double stopLoss   = g_zonaAtual.precoInf - (tamZona * (InpFolgaStopPct / 100.0));
         double takeProfit = g_topoValido;
         double distStop   = ask - stopLoss;
         double distAlvo   = takeProfit - ask;

         if(distStop <= 0 || distAlvo <= 0) return;

         // Filtro Matemático R:R Percentual (Ex: >= 250%)
         double rrPct = (distAlvo / distStop) * 100.0;
         if(rrPct < InpRetornoMinimoPct) return;

         // Filtro Real de Spread em % do Stop
         if(((spread / distStop) * 100.0) > InpMaxSpreadPctStop) return;

         if(EnviarOrdemReal(ORDER_TYPE_BUY, ask, stopLoss, takeProfit, "M1_Demanda_RR" + DoubleToString(rrPct, 0) + "%"))
            g_zonaAtual.mitigada = true;
      }
   }
   // 2. GATILHO DE VENDA (Tendência Baixa + Preço retornou na Zona de Oferta)
   else if(g_tendencia == -1 && g_zonaAtual.direcao == -1)
   {
      if(bid >= g_zonaAtual.precoInf && bid <= g_zonaAtual.precoSup)
      {
         double stopLoss   = g_zonaAtual.precoSup + (tamZona * (InpFolgaStopPct / 100.0));
         double takeProfit = g_fundoValido;
         double distStop   = stopLoss - bid;
         double distAlvo   = bid - takeProfit;

         if(distStop <= 0 || distAlvo <= 0) return;

         // Filtro Matemático R:R Percentual (Ex: >= 250%)
         double rrPct = (distAlvo / distStop) * 100.0;
         if(rrPct < InpRetornoMinimoPct) return;

         // Filtro Real de Spread em % do Stop
         if(((spread / distStop) * 100.0) > InpMaxSpreadPctStop) return;

         if(EnviarOrdemReal(ORDER_TYPE_SELL, bid, stopLoss, takeProfit, "M1_Oferta_RR" + DoubleToString(rrPct, 0) + "%"))
            g_zonaAtual.mitigada = true;
      }
   }
}

//====================================================================
// 9. EXECUÇÃO REAL BLINDADA (CÁLCULO DE LOTE POR $/% E SLIPPAGE %)
//====================================================================
bool EnviarOrdemReal(ENUM_ORDER_TYPE tipo, double precoEntrada, double sl, double tp, string comentario)
{
   int digits = (int)symInfo.Digits();
   sl = NormalizeDouble(sl, digits);
   tp = NormalizeDouble(tp, digits);

   // Respeita StopsLevel mínimo da corretora na conta real
   double minStopDist = symInfo.StopsLevel() * symInfo.Point();
   if(tipo == ORDER_TYPE_BUY)
   {
      if(precoEntrada - sl < minStopDist) sl = NormalizeDouble(precoEntrada - minStopDist, digits);
      if(tp - precoEntrada < minStopDist) tp = NormalizeDouble(precoEntrada + minStopDist, digits);
   }
   else
   {
      if(sl - precoEntrada < minStopDist) sl = NormalizeDouble(precoEntrada + minStopDist, digits);
      if(precoEntrada - tp < minStopDist) tp = NormalizeDouble(precoEntrada - minStopDist, digits);
   }

   double distStop = MathAbs(precoEntrada - sl);
   if(distStop <= 0) return false;

   // Calcula Risco Alvo em Dólar ($)
   double riscoDolar = InpValorRisco;
   if(InpTipoRisco == RISCO_EM_PERCENTUAL)
      riscoDolar = AccountInfoDouble(ACCOUNT_BALANCE) * (InpValorRisco / 100.0);

   // Calcula Lote Exato pelo Valor do Tick Real do Ativo
   double tickSize  = symInfo.TickSize();
   double tickValue = symInfo.TickValue();
   if(tickSize <= 0 || tickValue <= 0) return false;

   double perdaPorLote = (distStop / tickSize) * tickValue;
   if(perdaPorLote <= 0) return false;

   double loteBruto = riscoDolar / perdaPorLote;
   double loteStep  = symInfo.LotsStep();
   double loteMin   = symInfo.LotsMin();
   double loteMax   = symInfo.LotsMax();

   double loteFinal = MathFloor(loteBruto / loteStep) * loteStep;
   loteFinal = MathMax(loteMin, MathMin(loteMax, NormalizeDouble(loteFinal, 2)));

   // Calcula Desvio / Slippage permitido em pontos a partir do % do Stop
   double desvioPreco = distStop * (InpMaxDesvioPctStop / 100.0);
   ulong deviationPts = (ulong)MathMax(5, MathRound(desvioPreco / symInfo.Point()));
   trade.SetDeviationInPoints(deviationPts);

   bool ok = false;
   if(tipo == ORDER_TYPE_BUY)
      ok = trade.Buy(loteFinal, _Symbol, 0.0, sl, tp, comentario);
   else
      ok = trade.Sell(loteFinal, _Symbol, 0.0, sl, tp, comentario);

   if(!ok)
      Print("Falha execução real (", trade.ResultRetcode(), "): ", trade.ResultRetcodeDescription());

   return ok;
}

//====================================================================
// 10. GESTÃO DE POSIÇÕES (BREAKEVEN % E TRAILING % EM TEMPO REAL)
//====================================================================
void GerenciarPosicoesAbertas()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!posInfo.SelectByIndex(i)) continue;
      if(posInfo.Symbol() != _Symbol || posInfo.Magic() != InpMagicNumber) continue;

      double openPrice = posInfo.PriceOpen();
      double slAtual   = posInfo.StopLoss();
      double tpAtual   = posInfo.TakeProfit();
      if(tpAtual <= 0 || slAtual <= 0) continue;

      int digits = (int)symInfo.Digits();
      double minStopDist = symInfo.StopsLevel() * symInfo.Point();

      if(posInfo.PositionType() == POSITION_TYPE_BUY)
      {
         double bid = symInfo.Bid();
         double distAlvoTotal = tpAtual - openPrice;
         double distRiscoInit = MathAbs(openPrice - slAtual);
         if(distAlvoTotal <= 0) continue;

         double progressoPct = ((bid - openPrice) / distAlvoTotal) * 100.0;

         // 1. Breakeven em % do caminho até o alvo
         if(InpUsarBreakeven && progressoPct >= InpGatilhoBEPct)
         {
            double novoSL = NormalizeDouble(openPrice + (distRiscoInit * (InpLucroTravaBEPct / 100.0)), digits);
            if(novoSL > slAtual && (bid - novoSL) >= minStopDist)
               trade.PositionModify(posInfo.Ticket(), novoSL, tpAtual);
         }

         // 2. Trailing Stop em % do tamanho do alvo
         if(InpUsarTrailing && progressoPct >= InpGatilhoTrailPct)
         {
            double recuoTrail = distAlvoTotal * (InpDistanciaTrailPct / 100.0);
            double novoSL = NormalizeDouble(bid - recuoTrail, digits);
            if(novoSL > slAtual && (bid - novoSL) >= minStopDist)
               trade.PositionModify(posInfo.Ticket(), novoSL, tpAtual);
         }
      }
      else if(posInfo.PositionType() == POSITION_TYPE_SELL)
      {
         double ask = symInfo.Ask();
         double distAlvoTotal = openPrice - tpAtual;
         double distRiscoInit = MathAbs(slAtual - openPrice);
         if(distAlvoTotal <= 0) continue;

         double progressoPct = ((openPrice - ask) / distAlvoTotal) * 100.0;

         // 1. Breakeven em %
         if(InpUsarBreakeven && progressoPct >= InpGatilhoBEPct)
         {
            double novoSL = NormalizeDouble(openPrice - (distRiscoInit * (InpLucroTravaBEPct / 100.0)), digits);
            if((slAtual == 0 || novoSL < slAtual) && (novoSL - ask) >= minStopDist)
               trade.PositionModify(posInfo.Ticket(), novoSL, tpAtual);
         }

         // 2. Trailing Stop em %
         if(InpUsarTrailing && progressoPct >= InpGatilhoTrailPct)
         {
            double recuoTrail = distAlvoTotal * (InpDistanciaTrailPct / 100.0);
            double novoSL = NormalizeDouble(ask + recuoTrail, digits);
            if((slAtual == 0 || novoSL < slAtual) && (novoSL - ask) >= minStopDist)
               trade.PositionModify(posInfo.Ticket(), novoSL, tpAtual);
         }
      }
   }
}

//====================================================================
// 11. PLOTAGEM VISUAL (ESTRUTURA, ZONAS E CAIXAS DE STOP/ALVO EM $)
//====================================================================
void DesenharEstruturaEZona()
{
   datetime tAgora = TimeCurrent();
   datetime tIni   = iTime(_Symbol, PERIOD_CURRENT, 40);

   // Linhas de Topo Válido e Fundo Válido
   CriarOuMoverLinha(PFX + "TopoVal", tIni, g_topoValido, tAgora, clrCrimson, STYLE_DOT, "TOPO VÁLIDO");
   CriarOuMoverLinha(PFX + "FundoVal", tIni, g_fundoValido, tAgora, clrDodgerBlue, STYLE_DOT, "FUNDO VÁLIDO");

   // Retângulo da Zona de Oferta ou Demanda Ativa
   string nomeZona = PFX + "ZonaOD";
   if(g_zonaAtual.ativa)
   {
      color corZona = (g_zonaAtual.direcao == 1) ? C'20,90,180' : C'180,40,40';
      if(ObjectFind(0, nomeZona) < 0)
         ObjectCreate(0, nomeZona, OBJ_RECTANGLE, 0, g_zonaAtual.tempoInicio, g_zonaAtual.precoSup, tAgora + PeriodSeconds()*10, g_zonaAtual.precoInf);
      else
      {
         ObjectMove(0, nomeZona, 0, g_zonaAtual.tempoInicio, g_zonaAtual.precoSup);
         ObjectMove(0, nomeZona, 1, tAgora + PeriodSeconds()*10, g_zonaAtual.precoInf);
      }
      ObjectSetInteger(0, nomeZona, OBJPROP_COLOR, corZona);
      ObjectSetInteger(0, nomeZona, OBJPROP_FILL, true);
      ObjectSetInteger(0, nomeZona, OBJPROP_BACK, true);
   }
   else
   {
      ObjectDelete(0, nomeZona);
   }
}

void DesenharCaixasPosicaoAtiva()
{
   string boxSL = PFX + "BoxSL";
   string boxTP = PFX + "BoxTP";
   string txtSL = PFX + "TxtSL";
   string txtTP = PFX + "TxtTP";

   bool temPos = false;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!posInfo.SelectByIndex(i)) continue;
      if(posInfo.Symbol() != _Symbol || posInfo.Magic() != InpMagicNumber) continue;

      temPos = true;
      double openP = posInfo.PriceOpen();
      double slP   = posInfo.StopLoss();
      double tpP   = posInfo.TakeProfit();
      double lots  = posInfo.Volume();
      datetime t1  = (datetime)posInfo.Time();
      datetime t2  = TimeCurrent() + PeriodSeconds() * 8;

      double tickSize  = symInfo.TickSize();
      double tickValue = symInfo.TickValue();
      double riscoUsd  = (tickSize > 0) ? (MathAbs(openP - slP) / tickSize) * tickValue * lots : 0;
      double alvoUsd   = (tickSize > 0) ? (MathAbs(tpP - openP) / tickSize) * tickValue * lots : 0;
      double rrRatio   = (riscoUsd > 0) ? (alvoUsd / riscoUsd) : 0;

      // Caixa Vermelha do Stop
      DesenharRetangulo(boxSL, t1, openP, t2, slP, C'140,30,30');
      DesenharTexto(txtSL, t2, slP, StringFormat(" STOP: -$%.2f", riscoUsd), clrTomato);

      // Caixa Verde do Alvo
      DesenharRetangulo(boxTP, t1, openP, t2, tpP, C'25,120,60');
      DesenharTexto(txtTP, t2, tpP, StringFormat(" ALVO: +$%.2f (RR 1:%.1f)", alvoUsd, rrRatio), clrLimeGreen);
      break;
   }

   if(!temPos)
   {
      ObjectDelete(0, boxSL);
      ObjectDelete(0, boxTP);
      ObjectDelete(0, txtSL);
      ObjectDelete(0, txtTP);
   }
}

//====================================================================
// 12. PAINEL INTERATIVO HÍBRIDO (AUTOMÁTICO + BOTÕES MANUAIS)
//====================================================================
void CriarPainel()
{
   int x = 15, y = 25, w = 250, h = 235;
   CriarRetanguloPainel(PFX + "BG", x, y, w, h, C'18,22,30', C'60,70,90');
   CriarLabelPainel(PFX + "Titulo", x + 10, y + 8, "PURE STRUCTURE PRO V1", clrGold, 10, true);
   CriarLabelPainel(PFX + "Info1",  x + 10, y + 30, "Status: ...", clrWhite, 8, false);
   CriarLabelPainel(PFX + "Info2",  x + 10, y + 48, "Tendência: ...", clrSilver, 8, false);
   CriarLabelPainel(PFX + "Info3",  x + 10, y + 66, "Dia ($ / %): ...", clrSilver, 8, false);

   // Botões de Controle
   CriarBotao(PFX + "BtnAuto",  x + 10,  y + 92,  110, 26, "AUTO: ON", clrForestGreen);
   CriarBotao(PFX + "BtnModo",  x + 130, y + 92,  110, 26, "MODO: 1", C'45,65,95');

   CriarBotao(PFX + "BtnBuy",   x + 10,  y + 126, 110, 30, "COMPRAR", C'20,110,180');
   CriarBotao(PFX + "BtnSell",  x + 130, y + 126, 110, 30, "VENDER", C'180,45,45');

   CriarBotao(PFX + "BtnBE",    x + 10,  y + 164, 110, 26, "BREAKEVEN", C'70,70,80');
   CriarBotao(PFX + "BtnClose", x + 130, y + 164, 110, 26, "ZERAR TUDO", C'130,30,30');

   CriarLabelPainel(PFX + "Rodape", x + 10, y + 200, "Risco/Ordem: ...", clrAquamarine, 8, false);
}

void AtualizarPainel()
{
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double lucroDia = bal - g_saldoInicioDia + CalcularLucroFlutuante();
   double lucroDiaPct = (g_saldoInicioDia > 0) ? (lucroDia / g_saldoInicioDia) * 100.0 : 0.0;

   string strTend = (g_tendencia == 1) ? "ALTA (Só Compra)" : (g_tendencia == -1 ? "BAIXA (Só Venda)" : "AGUARDANDO");
   string strStatus = g_bloqueioDiario ? g_motivoBloqueio : ("TF: " + EnumToString(_Period) + " | Real OK");

   ObjectSetString(0, PFX + "Info1", OBJPROP_TEXT, strStatus);
   ObjectSetString(0, PFX + "Info2", OBJPROP_TEXT, "Estrutura: " + strTend);
   ObjectSetString(0, PFX + "Info3", OBJPROP_TEXT, StringFormat("Dia: $%.2f (%.2f%%)", lucroDia, lucroDiaPct));
   ObjectSetInteger(0, PFX + "Info3", OBJPROP_COLOR, (lucroDia >= 0) ? clrLimeGreen : clrTomato);

   ObjectSetString(0, PFX + "BtnAuto", OBJPROP_TEXT, g_autoAtivo ? "AUTO: LIGADO" : "AUTO: PAUSADO");
   ObjectSetInteger(0, PFX + "BtnAuto", OBJPROP_BGCOLOR, g_autoAtivo ? clrForestGreen : C'90,60,30');
   ObjectSetString(0, PFX + "BtnModo", OBJPROP_TEXT, "MODO: " + IntegerToString((int)g_modoAtual));

   double riscoUsd = (InpTipoRisco == RISCO_EM_DOLAR) ? InpValorRisco : (bal * InpValorRisco / 100.0);
   ObjectSetString(0, PFX + "Rodape", OBJPROP_TEXT, StringFormat("Risco: $%.2f | RR Min: %.0f%%", riscoUsd, InpRetornoMinimoPct));
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK) return;

   if(sparam == PFX + "BtnAuto")
   {
      g_autoAtivo = !g_autoAtivo;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      AtualizarPainel();
   }
   else if(sparam == PFX + "BtnModo")
   {
      int m = (int)g_modoAtual + 1;
      if(m > 6) m = 1;
      g_modoAtual = (ENUM_MODO_SETUP)m;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      AtualizarPainel();
   }
   else if(sparam == PFX + "BtnBuy")
   {
      double ask = symInfo.Ask();
      double dist = ask * (InpStopPadraoManual / 100.0);
      double sl = (g_fundoValido > 0 && g_fundoValido < ask) ? g_fundoValido : (ask - dist);
      double tp = ask + (MathAbs(ask - sl) * (InpRetornoMinimoPct / 100.0));
      EnviarOrdemReal(ORDER_TYPE_BUY, ask, sl, tp, "Manual_Buy");
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   }
   else if(sparam == PFX + "BtnSell")
   {
      double bid = symInfo.Bid();
      double dist = bid * (InpStopPadraoManual / 100.0);
      double sl = (g_topoValido > 0 && g_topoValido > bid) ? g_topoValido : (bid + dist);
      double tp = bid - (MathAbs(sl - bid) * (InpRetornoMinimoPct / 100.0));
      EnviarOrdemReal(ORDER_TYPE_SELL, bid, sl, tp, "Manual_Sell");
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   }
   else if(sparam == PFX + "BtnBE")
   {
      ForcarBreakevenAgora();
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   }
   else if(sparam == PFX + "BtnClose")
   {
      FecharTodasPosicoes();
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   }
}

//====================================================================
// 13. FUNÇÕES AUXILIARES DE SEGURANÇA, LICENÇA E DESENHO
//====================================================================
bool VerificarLicenca()
{
   if(LICENCA_LIBERAR_DEMO && AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_DEMO)
      return true;

   if(TimeCurrent() > LICENCA_VALIDADE)
      return false;

   long loginAtual = AccountInfoInteger(ACCOUNT_LOGIN);
   for(int i = 0; i < ArraySize(CONTAS_AUTORIZADAS); i++)
   {
      if(CONTAS_AUTORIZADAS[i] == loginAtual && loginAtual != 0)
         return true;
   }
   return false;
}

void AtualizarControleDiario()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(dt.day_of_year != g_diaAtual)
   {
      g_diaAtual = dt.day_of_year;
      g_saldoInicioDia = AccountInfoDouble(ACCOUNT_BALANCE);
      g_bloqueioDiario = false;
      g_motivoBloqueio = "";
   }

   if(g_saldoInicioDia <= 0) return;
   double resDia = AccountInfoDouble(ACCOUNT_BALANCE) - g_saldoInicioDia + CalcularLucroFlutuante();
   double resPct = (resDia / g_saldoInicioDia) * 100.0;

   if(InpMetaDiariaPct > 0 && resPct >= InpMetaDiariaPct && !g_bloqueioDiario)
   {
      g_bloqueioDiario = true;
      g_motivoBloqueio = "META DIÁRIA BATIDA!";
      FecharTodasPosicoes();
   }
   else if(InpPerdaMaximaDiaPct > 0 && resPct <= -InpPerdaMaximaDiaPct && !g_bloqueioDiario)
   {
      g_bloqueioDiario = true;
      g_motivoBloqueio = "STOP DIÁRIO ATINGIDO!";
      FecharTodasPosicoes();
   }
}

int ContarPosicoesAbertas()
{
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(posInfo.SelectByIndex(i) && posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber)
         c++;
   return c;
}

double CalcularLucroFlutuante()
{
   double p = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(posInfo.SelectByIndex(i) && posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber)
         p += posInfo.Profit() + posInfo.Swap();
   return p;
}

void FecharTodasPosicoes()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(posInfo.SelectByIndex(i) && posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber)
         trade.PositionClose(posInfo.Ticket());
}

void ForcarBreakevenAgora()
{
   int digits = (int)symInfo.Digits();
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(posInfo.SelectByIndex(i) && posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber)
      {
         double openP = NormalizeDouble(posInfo.PriceOpen(), digits);
         trade.PositionModify(posInfo.Ticket(), openP, posInfo.TakeProfit());
      }
   }
}

ENUM_ORDER_TYPE_FILLING DetectarFillingMode()
{
   uint filling = (uint)SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((filling & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK) return ORDER_FILLING_FOK;
   if((filling & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC) return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
}

void AtualizarVisuais() { DesenharEstruturaEZona(); DesenharCaixasPosicaoAtiva(); }

void CriarOuMoverLinha(string nome, datetime t1, double p, datetime t2, color cor, ENUM_LINE_STYLE st, string desc)
{
   if(p <= 0) return;
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_TREND, 0, t1, p, t2, p);
   else
   {
      ObjectMove(0, nome, 0, t1, p);
      ObjectMove(0, nome, 1, t2, p);
   }
   ObjectSetInteger(0, nome, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nome, OBJPROP_STYLE, st);
   ObjectSetInteger(0, nome, OBJPROP_RAY_RIGHT, true);
   ObjectSetString(0, nome, OBJPROP_TOOLTIP, desc);
}

void DesenharRetangulo(string nome, datetime t1, double p1, datetime t2, double p2, color cor)
{
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
   else
   {
      ObjectMove(0, nome, 0, t1, p1);
      ObjectMove(0, nome, 1, t2, p2);
   }
   ObjectSetInteger(0, nome, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nome, OBJPROP_FILL, true);
   ObjectSetInteger(0, nome, OBJPROP_BACK, true);
}

void DesenharTexto(string nome, datetime t, double p, string txt, color cor)
{
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_TEXT, 0, t, p);
   else
      ObjectMove(0, nome, 0, t, p);
   ObjectSetString(0, nome, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nome, OBJPROP_FONTSIZE, 8);
}

void CriarRetanguloPainel(string nome, int x, int y, int w, int h, color bg, color bd)
{
   ObjectCreate(0, nome, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nome, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nome, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, nome, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nome, OBJPROP_BORDER_COLOR, bd);
   ObjectSetInteger(0, nome, OBJPROP_CORNER, CORNER_LEFT_UPPER);
}

void CriarLabelPainel(string nome, int x, int y, string txt, color cor, int sz, bool bold)
{
   ObjectCreate(0, nome, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, nome, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nome, OBJPROP_FONTSIZE, sz);
   ObjectSetString(0, nome, OBJPROP_FONT, bold ? "Segoe UI Bold" : "Segoe UI");
}

void CriarBotao(string nome, int x, int y, int w, int h, string txt, color bg)
{
   ObjectCreate(0, nome, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nome, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nome, OBJPROP_YSIZE, h);
   ObjectSetString(0, nome, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nome, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, nome, OBJPROP_FONTSIZE, 8);
}

void LimparObjetos()
{
   ObjectsDeleteAll(0, PFX);
}