//+------------------------------------------------------------------+
//|                             Matrioshka_Mamuska_V19.1_15DEZ26.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                         Matrioshka_SuperCockpit_Pro_V19_1_HW100.mq5 |
//|                                  SuperCockpit Engine - HW_100 Edition |
//+------------------------------------------------------------------+
#property copyright "Matrioshka Pro V19.1"
#property version   "19.10"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//--- INPUTS SIMPLIFICADOS (GESTÃO EM DÓLAR E CONFLUÊNCIA)
input group "=== 1. GESTÃO DE RISCO & LOTE ==="
input double   InpLoteInicial       = 0.01;     // Lote Inicial
input double   InpTakeProfitUSD     = 15.00;    // Take Profit em Dólar ($)
input double   InpStopLossUSD       = 10.00;    // Stop Loss em Dólar ($)
input double   InpMaxDrawdownPct    = 20.0;     // Proteção de Banca: Drawdown Máx (%)
input int      InpMaxOrdens         = 1;        // Máximo de Ordens Simultâneas

input group "=== 2. TRAILING STOP & BREAK-EVEN ($) ==="
input bool     InpUsarTrailing      = true;     // Ativar Trailing Stop em Dólar
input double   InpGatilhoBE_USD     = 4.00;     // Gatilho Break-Even ($)
input double   InpDistanciaTrailUSD = 3.00;     // Distância Trailing Stop ($)

input group "=== 3. MOTOR DE CONFLUÊNCIA & FILTROS ==="
input int      InpScoreMinimo       = 70;       // Score Mínimo para Entrada (0 a 100%)
input bool     InpFiltroTendenciaH1 = true;     // Exigir Alinhamento Macro em H1
input bool     InpBloqueioLateral   = true;     // Bloquear Mercado Lateral (ADX/Bandas)
input double   InpADX_Minimo        = 20.0;     // ADX Mínimo para validar tendência

input group "=== 4. CONFIGURAÇÕES DO ROBÔ & PAINEL ==="
input ulong    InpMagicNumber       = 19100;    // Número Mágico (ID do Robô)
input bool     InpAutoTradingInit   = true;     // Iniciar com Modo Automático Ligado

//--- OBJETOS GLOBAIS
CTrade         trade;
CPositionInfo  posInfo;
CSymbolInfo    symInfo;

//--- HANDLES DOS 10 INDICADORES
int hEMA_Fast, hEMA_Slow, hEMA_H1_Fast, hEMA_H1_Slow;
int hRSI, hStoch, hMACD, hBands, hATR, hADX, hMom, hCCI;

//--- VARIÁVEIS DE DNA DO ATIVO E ESTADO
double g_TickValue = 0.0;
double g_TickSize  = 0.0;
double g_Point     = 0.0;
double g_MinLot    = 0.01;
double g_MaxLot    = 100.0;
double g_LotStep   = 0.01;
bool   g_AutoMode  = true;
int    g_ScoreCompra = 0;
int    g_ScoreVenda  = 0;
string g_StatusMercado = "ANALISANDO...";

//--- NOMES DOS OBJETOS DO PAINEL
string PFX = "MTRK_V19_";

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(30);
   trade.SetTypeFilling(ORDER_FILLING_FOK);

   g_AutoMode = InpAutoTradingInit;

   // 1. Detecção Automática de DNA do Ativo (HW_100 / Índices)
   if(!DetectarDNA_Ativo())
   {
      Print("ERRO CRÍTICO: Falha ao detectar DNA do ativo ", _Symbol);
      return(INIT_FAILED);
   }

   // 2. Inicialização dos 10 Indicadores (M5 Atual + Macro H1)
   hEMA_Fast    = iMA(_Symbol, PERIOD_CURRENT, 9, 0, MODE_EMA, PRICE_CLOSE);
   hEMA_Slow    = iMA(_Symbol, PERIOD_CURRENT, 21, 0, MODE_EMA, PRICE_CLOSE);
   hEMA_H1_Fast = iMA(_Symbol, PERIOD_H1, 20, 0, MODE_EMA, PRICE_CLOSE);
   hEMA_H1_Slow = iMA(_Symbol, PERIOD_H1, 50, 0, MODE_EMA, PRICE_CLOSE);

   hRSI   = iRSI(_Symbol, PERIOD_CURRENT, 14, PRICE_CLOSE);
   hStoch = iStochastic(_Symbol, PERIOD_CURRENT, 5, 3, 3, MODE_SMA, STO_LOWHIGH);
   hMACD  = iMACD(_Symbol, PERIOD_CURRENT, 12, 26, 9, PRICE_CLOSE);
   hBands = iBands(_Symbol, PERIOD_CURRENT, 20, 0, 2.0, PRICE_CLOSE);
   hATR   = iATR(_Symbol, PERIOD_CURRENT, 14);
   hADX   = iADX(_Symbol, PERIOD_CURRENT, 14);
   hMom   = iMomentum(_Symbol, PERIOD_CURRENT, 14, PRICE_CLOSE);
   hCCI   = iCCI(_Symbol, PERIOD_CURRENT, 14, PRICE_TYPICAL);

   if(hEMA_Fast == INVALID_HANDLE || hEMA_Slow == INVALID_HANDLE || hRSI == INVALID_HANDLE ||
      hStoch == INVALID_HANDLE || hMACD == INVALID_HANDLE || hBands == INVALID_HANDLE ||
      hATR == INVALID_HANDLE || hADX == INVALID_HANDLE || hMom == INVALID_HANDLE || hCCI == INVALID_HANDLE)
   {
      Print("Erro ao carregar handles dos indicadores.");
      return(INIT_FAILED);
   }

   // 3. Criar SuperCockpit Visual
   CriarPainel();
   AtualizarPainel();

   Print("Matrioshka SuperCockpit Pro V19.1 iniciado com sucesso em ", _Symbol);
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, PFX);
   IndicatorRelease(hEMA_Fast);
   IndicatorRelease(hEMA_Slow);
   IndicatorRelease(hEMA_H1_Fast);
   IndicatorRelease(hEMA_H1_Slow);
   IndicatorRelease(hRSI);
   IndicatorRelease(hStoch);
   IndicatorRelease(hMACD);
   IndicatorRelease(hBands);
   IndicatorRelease(hATR);
   IndicatorRelease(hADX);
   IndicatorRelease(hMom);
   IndicatorRelease(hCCI);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   if(!symInfo.Name(_Symbol)) return;
   symInfo.RefreshRates();

   // Proteção de Margem e Drawdown
   if(VerificarProtecaoBanca())
   {
      g_StatusMercado = "TRAVA DE SEGURANÇA (DD)";
      AtualizarPainel();
      return;
   }

   // Gestão de Trailing Stop e Break-Even em Dólar
   if(InpUsarTrailing)
      GerenciarTrailingUSD();

   // Calcular Motor de Confluência (10 Indicadores)
   CalcularConfluencia();

   // Execução Automática
   if(g_AutoMode && ContarOrdensAbertas() < InpMaxOrdens)
   {
      if(g_ScoreCompra >= InpScoreMinimo && g_StatusMercado == "TENDÊNCIA ALTA")
      {
         AbrirOrdem(ORDER_TYPE_BUY);
      }
      else if(g_ScoreVenda >= InpScoreMinimo && g_StatusMercado == "TENDÊNCIA BAIXA")
      {
         AbrirOrdem(ORDER_TYPE_SELL);
      }
   }

   AtualizarPainel();
}

//+------------------------------------------------------------------+
//| Detecção Automática de DNA do Ativo                              |
//+------------------------------------------------------------------+
bool DetectarDNA_Ativo()
{
   if(!symInfo.Name(_Symbol)) return false;
   symInfo.Refresh();

   g_Point     = symInfo.Point();
   g_TickSize  = symInfo.TickSize();
   g_TickValue = symInfo.TickValue();
   g_MinLot    = symInfo.LotsMin();
   g_MaxLot    = symInfo.LotsMax();
   g_LotStep   = symInfo.LotsStep();

   if(g_TickValue <= 0) g_TickValue = 1.0; // Fallback seguro para índices sintéticos/CFD
   if(g_TickSize <= 0)  g_TickSize  = g_Point;

   return true;
}

//+------------------------------------------------------------------+
//| Converte Valor em Dólar ($) para Distância em Preço             |
//+------------------------------------------------------------------+
double DolarParaPreco(double usd, double lote)
{
   if(lote <= 0 || g_TickValue <= 0) return 0.0;
   double ticks = usd / (g_TickValue * lote);
   return NormalizeDouble(ticks * g_TickSize, _Digits);
}

//+------------------------------------------------------------------+
//| Normaliza Lote dentro dos limites do DNA                         |
//+------------------------------------------------------------------+
double NormalizarLote(double lote)
{
   double l = MathMax(g_MinLot, MathMin(g_MaxLot, lote));
   l = MathRound(l / g_LotStep) * g_LotStep;
   return NormalizeDouble(l, 2);
}

//+------------------------------------------------------------------+
//| Motor de Confluência (10 Indicadores + Filtro H1 + Lateralidade) |
//+------------------------------------------------------------------+
void CalcularConfluencia()
{
   double emaF[2], emaS[2], emaH1F[1], emaH1S[1];
   double rsi[1], stochK[1], stochD[1], macdM[1], macdS[1];
   double bbUp[1], bbLo[1], bbMid[1], atr[2], adx[1], mom[1], cci[1];

   if(CopyBuffer(hEMA_Fast, 0, 0, 2, emaF) < 2) return;
   if(CopyBuffer(hEMA_Slow, 0, 0, 2, emaS) < 2) return;
   if(CopyBuffer(hEMA_H1_Fast, 0, 0, 1, emaH1F) < 1) return;
   if(CopyBuffer(hEMA_H1_Slow, 0, 0, 1, emaH1S) < 1) return;
   if(CopyBuffer(hRSI, 0, 0, 1, rsi) < 1) return;
   if(CopyBuffer(hStoch, 0, 0, 1, stochK) < 1) return;
   if(CopyBuffer(hStoch, 1, 0, 1, stochD) < 1) return;
   if(CopyBuffer(hMACD, 0, 0, 1, macdM) < 1) return;
   if(CopyBuffer(hMACD, 1, 0, 1, macdS) < 1) return;
   if(CopyBuffer(hBands, 1, 0, 1, bbUp) < 1) return;
   if(CopyBuffer(hBands, 2, 0, 1, bbLo) < 1) return;
   if(CopyBuffer(hBands, 0, 0, 1, bbMid) < 1) return;
   if(CopyBuffer(hATR, 0, 0, 2, atr) < 2) return;
   if(CopyBuffer(hADX, 0, 0, 1, adx) < 1) return;
   if(CopyBuffer(hMom, 0, 0, 1, mom) < 1) return;
   if(CopyBuffer(hCCI, 0, 0, 1, cci) < 1) return;

   double close = iClose(_Symbol, PERIOD_CURRENT, 0);

   // 1. Verificação Anti-Lateralização
   if(InpBloqueioLateral && adx[0] < InpADX_Minimo)
   {
      g_ScoreCompra = 0;
      g_ScoreVenda  = 0;
      g_StatusMercado = "LATERAL (BLOQUEADO)";
      return;
   }

   // 2. Verificação Tendência Macro H1
   bool h1Alta  = (emaH1F[0] > emaH1S[0]);
   bool h1Baixa = (emaH1F[0] < emaH1S[0]);

   int ptsCompra = 0;
   int ptsVenda  = 0;

   // Pontuação dos Indicadores (Total = 100 pontos)
   if(emaF[0] > emaS[0]) ptsCompra += 15; else ptsVenda += 15;               // 1. EMA Cross
   if(close > emaF[0])   ptsCompra += 10; else ptsVenda += 10;               // 2. Preço vs EMA
   if(rsi[0] > 52 && rsi[0] < 75) ptsCompra += 10;                           // 3. RSI
   if(rsi[0] < 48 && rsi[0] > 25) ptsVenda  += 10;
   if(stochK[0] > stochD[0] && stochK[0] < 80) ptsCompra += 10;              // 4. Estocástico
   if(stochK[0] < stochD[0] && stochK[0] > 20) ptsVenda  += 10;
   if(macdM[0] > macdS[0]) ptsCompra += 15; else ptsVenda += 15;             // 5. MACD
   if(close > bbMid[0] && close < bbUp[0]) ptsCompra += 10;                  // 6. Bollinger
   if(close < bbMid[0] && close > bbLo[0]) ptsVenda  += 10;
   if(atr[0] >= atr[1]) { ptsCompra += 5; ptsVenda += 5; }                   // 7. Volatilidade ATR
   if(adx[0] >= InpADX_Minimo) { ptsCompra += 10; ptsVenda += 10; }          // 8. Força ADX
   if(mom[0] > 100.0) ptsCompra += 5; else ptsVenda += 5;                    // 9. Momentum
   if(cci[0] > 0 && cci[0] < 150) ptsCompra += 10;                           // 10. CCI
   if(cci[0] < 0 && cci[0] > -150) ptsVenda += 10;

   // Aplicar Filtro H1
   if(InpFiltroTendenciaH1)
   {
      if(!h1Alta)  ptsCompra = 0;
      if(!h1Baixa) ptsVenda  = 0;
   }

   g_ScoreCompra = ptsCompra;
   g_ScoreVenda  = ptsVenda;

   if(InpFiltroTendenciaH1 && !h1Alta && !h1Baixa)
      g_StatusMercado = "H1 INDEFINIDO";
   else if(g_ScoreCompra >= g_ScoreVenda && (!InpFiltroTendenciaH1 || h1Alta))
      g_StatusMercado = "TENDÊNCIA ALTA";
   else if(g_ScoreVenda > g_ScoreCompra && (!InpFiltroTendenciaH1 || h1Baixa))
      g_StatusMercado = "TENDÊNCIA BAIXA";
   else
      g_StatusMercado = "AGUARDANDO H1";
}

//+------------------------------------------------------------------+
//| Execução de Ordem (Manual ou Automática)                         |
//+------------------------------------------------------------------+
void AbrirOrdem(ENUM_ORDER_TYPE tipo)
{
   double lote = NormalizarLote(InpLoteInicial);
   double ask  = symInfo.Ask();
   double bid  = symInfo.Bid();

   double distSL = DolarParaPreco(InpStopLossUSD, lote);
   double distTP = DolarParaPreco(InpTakeProfitUSD, lote);

   if(tipo == ORDER_TYPE_BUY)
   {
      double sl = (InpStopLossUSD > 0)   ? NormalizeDouble(ask - distSL, _Digits) : 0.0;
      double tp = (InpTakeProfitUSD > 0) ? NormalizeDouble(ask + distTP, _Digits) : 0.0;
      trade.Buy(lote, _Symbol, ask, sl, tp, "Matrioshka V19 BUY");
   }
   else if(tipo == ORDER_TYPE_SELL)
   {
      double sl = (InpStopLossUSD > 0)   ? NormalizeDouble(bid + distSL, _Digits) : 0.0;
      double tp = (InpTakeProfitUSD > 0) ? NormalizeDouble(bid - distTP, _Digits) : 0.0;
      trade.Sell(lote, _Symbol, bid, sl, tp, "Matrioshka V19 SELL");
   }
}

//+------------------------------------------------------------------+
//| Trailing Stop e Break-Even em Dólar ($)                          |
//+------------------------------------------------------------------+
void GerenciarTrailingUSD()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(posInfo.SelectByIndex(i))
      {
         if(posInfo.Symbol() != _Symbol || posInfo.Magic() != InpMagicNumber) continue;

         double lucroUSD = posInfo.Profit() + posInfo.Swap();
         if(lucroUSD < InpGatilhoBE_USD) continue;

         double lote    = posInfo.Volume();
         double precoAb = posInfo.PriceOpen();
         double slAtual = posInfo.StopLoss();
         double tpAtual = posInfo.TakeProfit();
         double distTrail = DolarParaPreco(InpDistanciaTrailUSD, lote);

         if(posInfo.PositionType() == POSITION_TYPE_BUY)
         {
            double novoSL = NormalizeDouble(symInfo.Bid() - distTrail, _Digits);
            if(novoSL > precoAb && (slAtual == 0.0 || novoSL > slAtual + g_Point))
               trade.PositionModify(posInfo.Ticket(), novoSL, tpAtual);
         }
         else if(posInfo.PositionType() == POSITION_TYPE_SELL)
         {
            double novoSL = NormalizeDouble(symInfo.Ask() + distTrail, _Digits);
            if(novoSL < precoAb && (slAtual == 0.0 || novoSL < slAtual - g_Point))
               trade.PositionModify(posInfo.Ticket(), novoSL, tpAtual);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Fechar Todas as Posições do Robô no Ativo                        |
//+------------------------------------------------------------------+
void FecharTudo()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(posInfo.SelectByIndex(i))
      {
         if(posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber)
            trade.PositionClose(posInfo.Ticket());
      }
   }
}

//+------------------------------------------------------------------+
//| Contar Ordens Abertas                                            |
//+------------------------------------------------------------------+
int ContarOrdensAbertas()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(posInfo.SelectByIndex(i))
      {
         if(posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber)
            count++;
      }
   }
   return count;
}

//+------------------------------------------------------------------+
//| Proteção de Saldo e Margem                                       |
//+------------------------------------------------------------------+
bool VerificarProtecaoBanca()
{
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double equity  = AccountInfoDouble(ACCOUNT_EQUITY);
   if(balance <= 0) return true;

   double ddPct = ((balance - equity) / balance) * 100.0;
   if(ddPct >= InpMaxDrawdownPct)
   {
      FecharTudo();
      g_AutoMode = false;
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Criação do Painel Visual (SuperCockpit)                          |
//+------------------------------------------------------------------+
void CriarPainel()
{
   int x = 15, y = 25, w = 260, h = 235;

   CriarRetangulo(PFX + "BG", x, y, w, h, C'20,24,32', C'70,80,100');
   CriarLabel(PFX + "TITULO", x + 12, y + 10, "MATRIOSHKA V19.1 | HW_100", clrGold, 10, true);
   CriarLabel(PFX + "STATUS", x + 12, y + 35, "MERCADO: ---", clrWhite, 9, false);
   CriarLabel(PFX + "SCORE",  x + 12, y + 55, "SCORE C: 0% | V: 0%", clrAqua, 9, true);
   CriarLabel(PFX + "LUCRO",  x + 12, y + 75, "LUCRO ABERTO: $ 0.00", clrLime, 9, true);

   // Botão AUTO ON/OFF
   CriarBotao(PFX + "BTN_AUTO", x + 12, y + 105, 236, 30, "MODO AUTO: LIGADO", clrWhite, C'34,139,34');

   // Botões COMPRA e VENDA Manual
   CriarBotao(PFX + "BTN_BUY",  x + 12, y + 145, 113, 32, "COMPRA", clrWhite, C'0,102,204');
   CriarBotao(PFX + "BTN_SELL", x + 135, y + 145, 113, 32, "VENDA", clrWhite, C'204,51,0');

   // Botão FECHAR TUDO
   CriarBotao(PFX + "BTN_CLOSE", x + 12, y + 185, 236, 32, "FECHAR TODAS AS ORDENS", clrWhite, C'90,90,90');

   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Atualiza Dados do Painel                                         |
//+------------------------------------------------------------------+
void AtualizarPainel()
{
   double lucroTotal = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(posInfo.SelectByIndex(i))
      {
         if(posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber)
            lucroTotal += (posInfo.Profit() + posInfo.Swap());
      }
   }

   ObjectSetString(0, PFX + "STATUS", OBJPROP_TEXT, "STATUS: " + g_StatusMercado);
   ObjectSetString(0, PFX + "SCORE",  OBJPROP_TEXT, StringFormat("CONFLUÊNCIA: C %d%% | V %d%%", g_ScoreCompra, g_ScoreVenda));
   ObjectSetString(0, PFX + "LUCRO",  OBJPROP_TEXT, StringFormat("FLUTUANTE: $ %.2f", lucroTotal));
   ObjectSetInteger(0, PFX + "LUCRO", OBJPROP_COLOR, lucroTotal >= 0 ? clrLime : clrTomato);

   if(g_AutoMode)
   {
      ObjectSetString(0, PFX + "BTN_AUTO", OBJPROP_TEXT, "AUTO TRADING: LIGADO");
      ObjectSetInteger(0, PFX + "BTN_AUTO", OBJPROP_BGCOLOR, C'34,139,34');
   }
   else
   {
      ObjectSetString(0, PFX + "BTN_AUTO", OBJPROP_TEXT, "AUTO TRADING: PAUSADO");
      ObjectSetInteger(0, PFX + "BTN_AUTO", OBJPROP_BGCOLOR, C'160,60,0');
   }
}

//+------------------------------------------------------------------+
//| Eventos de Clique nos Botões do Painel                           |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK) return;

   if(sparam == PFX + "BTN_AUTO")
   {
      g_AutoMode = !g_AutoMode;
      ObjectSetInteger(0, PFX + "BTN_AUTO", OBJPROP_STATE, false);
      AtualizarPainel();
   }
   else if(sparam == PFX + "BTN_BUY")
   {
      AbrirOrdem(ORDER_TYPE_BUY);
      ObjectSetInteger(0, PFX + "BTN_BUY", OBJPROP_STATE, false);
   }
   else if(sparam == PFX + "BTN_SELL")
   {
      AbrirOrdem(ORDER_TYPE_SELL);
      ObjectSetInteger(0, PFX + "BTN_SELL", OBJPROP_STATE, false);
   }
   else if(sparam == PFX + "BTN_CLOSE")
   {
      FecharTudo();
      ObjectSetInteger(0, PFX + "BTN_CLOSE", OBJPROP_STATE, false);
   }
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Helpers Gráficos                                                 |
//+------------------------------------------------------------------+
void CriarRetangulo(string name, int x, int y, int w, int h, color bg, color border)
{
   ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, border);
   ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
}

void CriarLabel(string name, int x, int y, string text, color clr, int fontSize, bool bold)
{
   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, bold ? "Arial Bold" : "Arial");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
}

void CriarBotao(string name, int x, int y, int w, int h, string text, color clr, color bg)
{
   ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
}