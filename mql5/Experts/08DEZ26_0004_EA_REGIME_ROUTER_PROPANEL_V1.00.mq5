//+------------------------------------------------------------------+
//|                                    EA_REGIME_ROUTER_PROPANEL.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
CTrade trade;

#define REGIME_NEUTRAL 0
#define REGIME_TREND   1
#define REGIME_RANGE   2
#define REGIME_COUNT   3

enum ENUM_ROUTER_MODE
{
   ROUTER_AUTO,          // Auto - Classificar e Operar
   ROUTER_ALWAYS_TREND,  // Forcar Modulo Tendencia
   ROUTER_ALWAYS_RANGE,  // Forcar Modulo Reversao
   ROUTER_MANUAL_ONLY    // Apenas Painel Manual (Desliga Auto)
};

input group "=== 1. CLASSIFICADOR DE REGIME ==="
input ENUM_ROUTER_MODE InpForceRegime   = ROUTER_AUTO; // Modo de Operacao
input int    InpMinVotes                = 2;           // Votos necessarios (de 3)
input int    InpADXPeriod               = 14;          // Periodo ADX
input double InpADXTrendLevel           = 25.0;        // ADX >= este valor vota TREND
input double InpADXRangeLevel           = 20.0;        // ADX <= este valor vota RANGE
input int    InpHurstBars               = 128;         // Velas para calculo Hurst (128 = rapido)
input double InpHurstTrendLevel         = 0.55;        // Hurst >= este valor vota TREND
input double InpHurstRangeLevel         = 0.45;        // Hurst <= este valor vota RANGE
input int    InpAutoCorrBars            = 100;         // Velas para Autocorrelacao
input double InpAutoCorrThreshold       = 0.05;        // Limiar Autocorrelacao

input bool   InpUseFixedAutoLot         = false;       // Usar Lote Fixo no Automatico? (false = Risco %)
input double InpMaxAllowedLot           = 0.01;        // TRAVA: Lote Maximo Permitido
input double InpMaxRiskMoney            = 2.00;        // TRAVA: dinheiro maximo por entrada (0=off)

input group "=== 2. MODULO TENDENCIA (TREND) ==="
input int    InpBreakoutBars            = 20;          // Rompimento de N velas
input int    InpTrendFastMA             = 12;          // Media Rapida
input int    InpTrendSlowMA             = 34;          // Media Lenta
input double InpTrendSLATRMult          = 1.5;         // SL em x ATR
input double InpTrendTPATRMult          = 3.5;         // TP em x ATR

input group "=== 3. MODULO REVERSAO (RANGE) ==="
input int    InpRangeMAPeriod           = 20;          // Periodo Media Z-Score
input double InpRangeZEntry             = 2.0;         // Gatilho Z-Score
input double InpRangeSLATRMult          = 1.5;         // SL em x ATR
input double InpRangeTPATRMult          = 1.2;         // TP em x ATR

input group "=== 4. PADROES DO PAINEL MANUAL E TRAILING ==="
input double InpDefaultManualLot        = 0.05;        // Lote inicial no Painel
input int    InpDefaultPendingDistPts   = 500;         // Distancia Ordem Pendente (pontos)
input int    InpDefaultStopLimitOffPts  = 150;         // Offset Stop-Limit (pontos)
input int    InpDefaultSLPoints         = 1500;        // SL Padrao Ordens Manuais (pontos)
input int    InpDefaultTPPoints         = 3000;        // TP Padrao Ordens Manuais (pontos)
input bool   InpEnablePanelTrailing     = true;        // Ativar Trailing Stop & Step?
input int    InpDefaultTrailStopPts     = 150;         // Trailing Stop inicial (pontos)
input int    InpDefaultTrailStepPts     = 200;         // Trailing Step inicial (pontos)

input group "=== 5. RISCO E SEGURANCA (HEADWAY) ==="
input double InpAutoRiskPercent         = 1.5;         // Risco % por trade automatico
input int    InpMaxSpreadPoints         = 5000;        // Spread Maximo (5000 = libera VOL_75/Ouro)
input int    InpSlippagePoints          = 100;         // Desvio maximo (pontos)
input int    InpMaxTradesPerDay         = 15;          // Limite de entradas/dia
input double InpDailyLossLimitPercent   = 5.0;         // Trava de Perda Diaria (%)
input ulong  InpMagicBase               = 772000;      // Magic Base

input group "=== 6. VISUAL E MARCACAO DE REGIOES ==="
input bool   InpDrawRegimeLines         = true;        // Marcar mudanca de regime no grafico?
input int    InpPanelX                  = 15;          // Posicao X do Painel
input int    InpPanelY                  = 25;          // Posicao Y do Painel

//--- Handles
int g_adxHandle  = INVALID_HANDLE;
int g_atrHandle  = INVALID_HANDLE;
int g_fastHandle = INVALID_HANDLE;
int g_slowHandle = INVALID_HANDLE;

//--- Controle de Estado
datetime g_lastBarTime     = 0;
string   g_dayKey          = "";
double   g_dayStartBalance = 0.0;
int      g_tradesToday     = 0;

int      g_regime          = REGIME_NEUTRAL;
int      g_lastRegime      = -1;
double   g_lastADX         = 0.0;
double   g_lastHurst       = 0.0;
double   g_lastAC          = 0.0;
int      g_lastScore       = 0;
int      g_minBars         = 0;

//--- Variáveis Dinâmicas do Painel
double   g_panelLot        = 0.05;
int      g_panelPendDist   = 500;
int      g_panelTrailStop  = 800;
int      g_panelTrailStep  = 200;
bool     g_trailActive     = true;

//--- Ledger
int      g_ledTrades[REGIME_COUNT];
int      g_ledWins[REGIME_COUNT];
double   g_ledNet[REGIME_COUNT];

string   PFX = "RRP_";

//+------------------------------------------------------------------+
//| Inicialização                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   g_panelLot       = InpDefaultManualLot;
   g_panelPendDist  = InpDefaultPendingDistPts;
   g_panelTrailStop = InpDefaultTrailStopPts;
   g_panelTrailStep = InpDefaultTrailStepPts;
   g_trailActive    = InpEnablePanelTrailing;

   trade.SetDeviationInPoints(InpSlippagePoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetExpertMagicNumber(InpMagicBase);

   g_adxHandle  = iADX(_Symbol, _Period, InpADXPeriod);
   g_atrHandle  = iATR(_Symbol, _Period, 14);
   g_fastHandle = iMA(_Symbol, _Period, InpTrendFastMA, 0, MODE_EMA, PRICE_CLOSE);
   g_slowHandle = iMA(_Symbol, _Period, InpTrendSlowMA, 0, MODE_EMA, PRICE_CLOSE);

   if(g_adxHandle == INVALID_HANDLE || g_atrHandle == INVALID_HANDLE ||
      g_fastHandle == INVALID_HANDLE || g_slowHandle == INVALID_HANDLE)
   {
      Print("Erro ao criar handles dos indicadores.");
      return(INIT_FAILED);
   }

   g_minBars = MathMax(InpHurstBars + 2, InpAutoCorrBars + 2);
   g_minBars = MathMax(g_minBars, InpTrendSlowMA + 5);

   RebuildLedgerFromHistory();
   CriarPainelCompleto();
   AtualizarPainel();

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Deinicialização                                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_adxHandle  != INVALID_HANDLE) IndicatorRelease(g_adxHandle);
   if(g_atrHandle  != INVALID_HANDLE) IndicatorRelease(g_atrHandle);
   if(g_fastHandle != INVALID_HANDLE) IndicatorRelease(g_fastHandle);
   if(g_slowHandle != INVALID_HANDLE) IndicatorRelease(g_slowHandle);
   ObjectsDeleteAll(0, PFX);
}

//+------------------------------------------------------------------+
//| Tick Principal                                                   |
//+------------------------------------------------------------------+
void OnTick()
{
   CheckDailyReset();
   
   // Executa Trailing Stop & Step em tempo real para TODAS as posições do robô/painel
   if(g_trailActive && g_panelTrailStop > 0)
      ExecutarTrailingStopEStep();

   datetime barTime = iTime(_Symbol, _Period, 0);
   if(barTime != g_lastBarTime)
   {
      g_lastBarTime = barTime;
      if(Bars(_Symbol, _Period) >= g_minBars)
      {
         g_regime = ClassifyRegime();

         // Marcação visual no gráfico quando muda o regime
         if(g_regime != g_lastRegime)
         {
            if(InpDrawRegimeLines)
               MarcarRegiaoNoGrafico(barTime, g_regime);
            g_lastRegime = g_regime;
         }

         // Modo Automático (se não estiver em MANUAL_ONLY e não tiver posição aberta)
         if(InpForceRegime != ROUTER_MANUAL_ONLY && ContarPosicoes() == 0)
         {
            TryAutoEnter(g_regime);
         }
      }
      RebuildLedgerFromHistory();
   }

   AtualizarPainel();
}

//+------------------------------------------------------------------+
//| Eventos do Painel (Cliques e Edição de Campos)                   |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   // Atualiza valores digitados nos campos EDIT
   if(id == CHARTEVENT_OBJECT_ENDEDIT)
   {
      if(sparam == PFX + "EdtLot")
      {
         double val = StringToDouble(ObjectGetString(0, sparam, OBJPROP_TEXT));
         if(val > 0) g_panelLot = NormalizeLot(val);
         ObjectSetString(0, sparam, OBJPROP_TEXT, DoubleToString(g_panelLot, 2));
      }
      else if(sparam == PFX + "EdtDist")
      {
         int val = (int)StringToInteger(ObjectGetString(0, sparam, OBJPROP_TEXT));
         if(val >= 0) g_panelPendDist = val;
         ObjectSetString(0, sparam, OBJPROP_TEXT, IntegerToString(g_panelPendDist));
      }
      else if(sparam == PFX + "EdtTS")
      {
         int val = (int)StringToInteger(ObjectGetString(0, sparam, OBJPROP_TEXT));
         if(val >= 0) g_panelTrailStop = val;
         ObjectSetString(0, sparam, OBJPROP_TEXT, IntegerToString(g_panelTrailStop));
      }
      else if(sparam == PFX + "EdtStep")
      {
         int val = (int)StringToInteger(ObjectGetString(0, sparam, OBJPROP_TEXT));
         if(val >= 0) g_panelTrailStep = val;
         ObjectSetString(0, sparam, OBJPROP_TEXT, IntegerToString(g_panelTrailStep));
      }
      ChartRedraw(0);
   }

   // Cliques nos Botões
   if(id == CHARTEVENT_OBJECT_CLICK)
   {
      if(StringFind(sparam, PFX + "Btn") == 0)
      {
         // Efeito visual de clique
         ObjectSetInteger(0, sparam, OBJPROP_STATE, false);

         if(sparam == PFX + "BtnBuyMkt")        EnviarOrdemManual("BUY_MKT");
         else if(sparam == PFX + "BtnSellMkt")  EnviarOrdemManual("SELL_MKT");
         else if(sparam == PFX + "BtnBuyLim")   EnviarOrdemManual("BUY_LIM");
         else if(sparam == PFX + "BtnSellLim")  EnviarOrdemManual("SELL_LIM");
         else if(sparam == PFX + "BtnBuyStp")   EnviarOrdemManual("BUY_STP");
         else if(sparam == PFX + "BtnSellStp")  EnviarOrdemManual("SELL_STP");
         else if(sparam == PFX + "BtnBuySLim")  EnviarOrdemManual("BUY_SLIM");
         else if(sparam == PFX + "BtnSellSLim") EnviarOrdemManual("SELL_SLIM");
         else if(sparam == PFX + "BtnTrailTog")
         {
            g_trailActive = !g_trailActive;
            AtualizarPainel();
         }
         else if(sparam == PFX + "BtnCloseAll")
         {
            FecharTudoECancelarPendentes();
         }
         ChartRedraw(0);
      }
   }
}

//+------------------------------------------------------------------+
//| Execução das Ordens Manuais do Painel                            |
//+------------------------------------------------------------------+
void EnviarOrdemManual(string tipo)
{
   double ask    = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid    = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double point  = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int    digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double lot    = NormalizeLot(g_panelLot);

   if(lot <= 0) { Print("Lote invalido no painel."); return; }

   trade.SetExpertMagicNumber(InpMagicBase + 99); // Magic exclusivo manual
   double dist   = g_panelPendDist * point;
   double slDist = InpDefaultSLPoints * point;
   double tpDist = InpDefaultTPPoints * point;
   double offLim = InpDefaultStopLimitOffPts * point;

   //--- [LIVE-PARITY] No testador o stops level do simbolo e 0 e o spread e o
   //    do historico. No ao vivo o servidor REJEITA SL/TP mais curtos que o
   //    stops level/freeze e o spread real costuma ser maior. Sem este piso o
   //    painel "nao faz nada" no ao vivo e funciona no backtest.
   long   lvlStops  = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long   lvlFreeze = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   double pisoNivel  = (double)MathMax(lvlStops, lvlFreeze) * point * 1.2;
   double pisoSpread = (ask - bid) * 3.0;
   double pisoSL     = MathMax(pisoNivel, pisoSpread);
   if(slDist < pisoSL) slDist = pisoSL;
   if(tpDist < pisoSL) tpDist = pisoSL;
   if(dist   < pisoNivel) dist = pisoNivel;

   if(tipo == "BUY_MKT")
   {
      double sl = (InpDefaultSLPoints > 0) ? NormalizeDouble(ask - slDist, digits) : 0;
      double tp = (InpDefaultTPPoints > 0) ? NormalizeDouble(ask + tpDist, digits) : 0;
      trade.Buy(lot, _Symbol, ask, sl, tp, "Manual BUY MKT");
   }
   else if(tipo == "SELL_MKT")
   {
      double sl = (InpDefaultSLPoints > 0) ? NormalizeDouble(bid + slDist, digits) : 0;
      double tp = (InpDefaultTPPoints > 0) ? NormalizeDouble(bid - tpDist, digits) : 0;
      trade.Sell(lot, _Symbol, bid, sl, tp, "Manual SELL MKT");
   }
   else if(tipo == "BUY_LIM")
   {
      double price = NormalizeDouble(ask - dist, digits);
      double sl    = (InpDefaultSLPoints > 0) ? NormalizeDouble(price - slDist, digits) : 0;
      double tp    = (InpDefaultTPPoints > 0) ? NormalizeDouble(price + tpDist, digits) : 0;
      trade.BuyLimit(lot, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "Manual BUY LIMIT");
   }
   else if(tipo == "SELL_LIM")
   {
      double price = NormalizeDouble(bid + dist, digits);
      double sl    = (InpDefaultSLPoints > 0) ? NormalizeDouble(price + slDist, digits) : 0;
      double tp    = (InpDefaultTPPoints > 0) ? NormalizeDouble(price - tpDist, digits) : 0;
      trade.SellLimit(lot, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "Manual SELL LIMIT");
   }
   else if(tipo == "BUY_STP")
   {
      double price = NormalizeDouble(ask + dist, digits);
      double sl    = (InpDefaultSLPoints > 0) ? NormalizeDouble(price - slDist, digits) : 0;
      double tp    = (InpDefaultTPPoints > 0) ? NormalizeDouble(price + tpDist, digits) : 0;
      trade.BuyStop(lot, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "Manual BUY STOP");
   }
   else if(tipo == "SELL_STP")
   {
      double price = NormalizeDouble(bid - dist, digits);
      double sl    = (InpDefaultSLPoints > 0) ? NormalizeDouble(price + slDist, digits) : 0;
      double tp    = (InpDefaultTPPoints > 0) ? NormalizeDouble(price - tpDist, digits) : 0;
      trade.SellStop(lot, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "Manual SELL STOP");
   }
   else if(tipo == "BUY_SLIM")
   {
      double stopPrice  = NormalizeDouble(ask + dist, digits);
      double limitPrice = NormalizeDouble(stopPrice + offLim, digits);
      double sl         = (InpDefaultSLPoints > 0) ? NormalizeDouble(limitPrice - slDist, digits) : 0;
      double tp         = (InpDefaultTPPoints > 0) ? NormalizeDouble(limitPrice + tpDist, digits) : 0;
      trade.OrderOpen(_Symbol, ORDER_TYPE_BUY_STOP_LIMIT, lot, limitPrice, stopPrice, sl, tp, ORDER_TIME_GTC, 0, "Manual BUY STOP-LIMIT");
   }
   else if(tipo == "SELL_SLIM")
   {
      double stopPrice  = NormalizeDouble(bid - dist, digits);
      double limitPrice = NormalizeDouble(stopPrice - offLim, digits);
      double sl         = (InpDefaultSLPoints > 0) ? NormalizeDouble(limitPrice + slDist, digits) : 0;
      double tp         = (InpDefaultTPPoints > 0) ? NormalizeDouble(limitPrice - tpDist, digits) : 0;
      trade.OrderOpen(_Symbol, ORDER_TYPE_SELL_STOP_LIMIT, lot, limitPrice, stopPrice, sl, tp, ORDER_TIME_GTC, 0, "Manual SELL STOP-LIMIT");
   }
}

//+------------------------------------------------------------------+
//| Trailing Stop e Step Configuráveis pelo Painel                   |
//+------------------------------------------------------------------+
void ExecutarTrailingStopEStep()
{
   double point  = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int    digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double spread = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double tsDist = g_panelTrailStop * point;
   // [TRAVA] trailing nunca mais perto que o ruido real do simbolo
   if(spread > 0.0 && tsDist < spread * 6.0) tsDist = spread * 6.0;
   double atrTrail[];
   if(CopyBuffer(g_atrHandle, 0, 1, 1, atrTrail) > 0 && atrTrail[0] > 0.0)
   {
      if(tsDist < atrTrail[0]) tsDist = atrTrail[0];
   }
   double step   = g_panelTrailStep * point;
   if(spread > 0.0 && step < spread * 2.0) step = spread * 2.0;
   double minStop = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * point;
   if(tsDist < minStop * 1.5) tsDist = minStop * 1.5;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;

      long   magic = PositionGetInteger(POSITION_MAGIC);
      if(magic < (long)InpMagicBase || magic > (long)InpMagicBase + 100) continue;

      long   type      = PositionGetInteger(POSITION_TYPE);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL     = PositionGetDouble(POSITION_SL);
      double curTP     = PositionGetDouble(POSITION_TP);

      if(type == POSITION_TYPE_BUY)
      {
         double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         if(bid - openPrice >= tsDist)
         {
            double newSL = NormalizeDouble(bid - tsDist, digits);
            if(newSL > curSL + step)
               trade.PositionModify(ticket, newSL, curTP);
         }
      }
      else if(type == POSITION_TYPE_SELL)
      {
         double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         if(openPrice - ask >= tsDist)
         {
            double newSL = NormalizeDouble(ask + tsDist, digits);
            if(curSL == 0 || newSL < curSL - step)
               trade.PositionModify(ticket, newSL, curTP);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Marcação Visual das Regiões de Regime no Gráfico                 |
//+------------------------------------------------------------------+
void MarcarRegiaoNoGrafico(datetime tempo, int regime)
{
   string nome = PFX + "Reg_" + IntegerToString((long)tempo);
   if(ObjectFind(0, nome) >= 0) return;

   color cor = clrGray;
   string desc = "NEUTRAL";
   if(regime == REGIME_TREND) { cor = clrSeaGreen;   desc = "TREND (Tendencia)"; }
   if(regime == REGIME_RANGE) { cor = clrDarkOrange; desc = "RANGE (Lateral)"; }

   ObjectCreate(0, nome, OBJ_VLINE, 0, tempo, 0);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nome, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, nome, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, nome, OBJPROP_BACK, true);
   ObjectSetString(0, nome, OBJPROP_TOOLTIP, "RegimeRouter: " + desc);
}

//+------------------------------------------------------------------+
//| Construção do Painel Gráfico Completo                            |
//+------------------------------------------------------------------+
void CriarPainelCompleto()
{
   int x = InpPanelX;
   int y = InpPanelY;
   int w = 310;
   int h = 395;

   // Fundo Principal
   CriarRetangulo("BgMain", x, y, w, h, C'22,26,33', C'60,70,85');
   // Barra Superior
   CriarRetangulo("BgHeader", x, y, w, 28, C'34,42,54', C'60,70,85');
   CriarLabel("LblTitle", "REGIME ROUTER PRO + PAINEL", x + 10, y + 6, clrWhite, 9, true);

   // Bloco Classificador
   CriarLabel("LblRegime", "REGIME: CALCULANDO...", x + 10, y + 36, clrSilver, 10, true);
   CriarLabel("LblMetrics", "ADX: 0.0 | Hurst: 0.00 | AC: 0.00", x + 10, y + 56, clrLightGray, 8, false);
   CriarLabel("LblLedTrend", "TREND: 0 tr | 0% | $0.00", x + 10, y + 74, clrMediumSeaGreen, 8, false);
   CriarLabel("LblLedRange", "RANGE: 0 tr | 0% | $0.00", x + 10, y + 90, clrOrange, 8, false);

   // Linha Divisória
   CriarRetangulo("Div1", x + 8, y + 110, w - 16, 1, C'55,65,80', C'55,65,80');

   // Campos Editáveis: Lote e Distância Pendente
   CriarLabel("LblLot", "Lote Manual:", x + 10, y + 120, clrWhite, 8, false);
   CriarEdit("EdtLot", DoubleToString(g_panelLot, 2), x + 85, y + 117, 55, 20);

   CriarLabel("LblDist", "Dist. Pend:", x + 152, y + 120, clrWhite, 8, false);
   CriarEdit("EdtDist", IntegerToString(g_panelPendDist), x + 215, y + 117, 65, 20);

   // Campos Editáveis: Trailing Stop e Step
   CriarLabel("LblTS", "Trail Stop:", x + 10, y + 146, clrWhite, 8, false);
   CriarEdit("EdtTS", IntegerToString(g_panelTrailStop), x + 85, y + 143, 55, 20);

   CriarLabel("LblStep", "Trail Step:", x + 152, y + 146, clrWhite, 8, false);
   CriarEdit("EdtStep", IntegerToString(g_panelTrailStep), x + 215, y + 143, 65, 20);

   // Botão Liga/Desliga Trailing
   CriarBotao("BtnTrailTog", "TRAILING: ON", x + 10, y + 170, w - 20, 22, clrDarkGreen, clrWhite);

   // Botões de Ordem (Grid 2 Colunas)
   int bw = 140;
   int bh = 26;
   int bx1 = x + 10;
   int bx2 = x + 160;
   int by  = y + 200;

   CriarBotao("BtnBuyMkt",   "BUY MARKET",     bx1, by,      bw, bh, C'22,130,75',  clrWhite);
   CriarBotao("BtnSellMkt",  "SELL MARKET",    bx2, by,      bw, bh, C'185,45,45',  clrWhite);

   CriarBotao("BtnBuyLim",   "BUY LIMIT",      bx1, by + 32, bw, bh, C'30,105,95',  clrWhite);
   CriarBotao("BtnSellLim",  "SELL LIMIT",     bx2, by + 32, bw, bh, C'165,65,45',  clrWhite);

   CriarBotao("BtnBuyStp",   "BUY STOP",       bx1, by + 64, bw, bh, C'35,95,145',  clrWhite);
   CriarBotao("BtnSellStp",  "SELL STOP",      bx2, by + 64, bw, bh, C'155,55,95',  clrWhite);

   CriarBotao("BtnBuySLim",  "BUY STOP-LIMIT", bx1, by + 96, bw, bh, C'55,85,135',  clrWhite);
   CriarBotao("BtnSellSLim", "SELL STOP-LIMIT",bx2, by + 96, bw, bh, C'140,60,110', clrWhite);

   // Botão de Emergência
   CriarBotao("BtnCloseAll", "FECHAR TUDO / CANCELAR ORDENS", x + 10, by + 134, w - 20, 28, C'130,20,20', clrWhite);
}

void AtualizarPainel()
{
   string regTxt = "NEUTRAL (AGUARDANDO)";
   color  regCol = clrSilver;
   if(g_regime == REGIME_TREND) { regTxt = "TREND (TENDENCIA)"; regCol = clrLimeGreen; }
   if(g_regime == REGIME_RANGE) { regTxt = "RANGE (REVERSAO)";  regCol = clrOrange; }

   ObjectSetString(0, PFX + "LblRegime", OBJPROP_TEXT, "REGIME: " + regTxt);
   ObjectSetInteger(0, PFX + "LblRegime", OBJPROP_COLOR, regCol);

   string met = StringFormat("ADX: %.1f | Hurst: %.3f | AC: %+.3f (Votos: %+d)", g_lastADX, g_lastHurst, g_lastAC, g_lastScore);
   ObjectSetString(0, PFX + "LblMetrics", OBJPROP_TEXT, met);

   double winT = (g_ledTrades[REGIME_TREND] > 0) ? (100.0 * g_ledWins[REGIME_TREND] / g_ledTrades[REGIME_TREND]) : 0.0;
   double winR = (g_ledTrades[REGIME_RANGE] > 0) ? (100.0 * g_ledWins[REGIME_RANGE] / g_ledTrades[REGIME_RANGE]) : 0.0;

   ObjectSetString(0, PFX + "LblLedTrend", OBJPROP_TEXT, StringFormat("TREND: %d tr | Win %.0f%% | $%+.2f", g_ledTrades[REGIME_TREND], winT, g_ledNet[REGIME_TREND]));
   ObjectSetString(0, PFX + "LblLedRange", OBJPROP_TEXT, StringFormat("RANGE: %d tr | Win %.0f%% | $%+.2f", g_ledTrades[REGIME_RANGE], winR, g_ledNet[REGIME_RANGE]));

   ObjectSetString(0, PFX + "BtnTrailTog", OBJPROP_TEXT, g_trailActive ? "TRAILING STOP & STEP: ATIVO" : "TRAILING STOP & STEP: DESLIGADO");
   ObjectSetInteger(0, PFX + "BtnTrailTog", OBJPROP_BGCOLOR, g_trailActive ? C'25,115,65' : C'80,85,95');
}

//+------------------------------------------------------------------+
//| Motor Matemático do Classificador & Entradas Automáticas         |
//+------------------------------------------------------------------+
int ClassifyRegime()
{
   int score = 0, voters = 0;

   double adxBuf[];
   ArraySetAsSeries(adxBuf, true);
   if(CopyBuffer(g_adxHandle, 0, 1, 1, adxBuf) > 0)
   {
      g_lastADX = adxBuf[0];
      voters++;
      if(g_lastADX >= InpADXTrendLevel)      score += 1;
      else if(g_lastADX <= InpADXRangeLevel) score -= 1;
   }

   double rets[];
   if(GetLogReturns(InpHurstBars, rets))
   {
      double h = 0;
      if(HurstRS(rets, h))
      {
         g_lastHurst = h;
         voters++;
         if(h >= InpHurstTrendLevel)      score += 1;
         else if(h <= InpHurstRangeLevel) score -= 1;
      }
   }

   double acRets[];
   if(GetLogReturns(InpAutoCorrBars, acRets))
   {
      double rho = 0;
      if(Lag1AutoCorr(acRets, rho))
      {
         g_lastAC = rho;
         voters++;
         if(rho >= InpAutoCorrThreshold)       score += 1;
         else if(rho <= -InpAutoCorrThreshold) score -= 1;
      }
   }

   g_lastScore = score;
   if(InpForceRegime == ROUTER_ALWAYS_TREND) return REGIME_TREND;
   if(InpForceRegime == ROUTER_ALWAYS_RANGE) return REGIME_RANGE;
   if(voters < 3) return REGIME_NEUTRAL;

   if(score >= InpMinVotes)  return REGIME_TREND;
   if(score <= -InpMinVotes) return REGIME_RANGE;
   return REGIME_NEUTRAL;
}

void TryAutoEnter(int regime)
{
   if(regime <= REGIME_NEUTRAL || g_tradesToday >= InpMaxTradesPerDay) return;

   double spread = (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spread > InpMaxSpreadPoints) return;

   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(g_atrHandle, 0, 1, 1, atrBuf) <= 0) return;
   double atr = atrBuf[0];
   if(atr <= 0) return;

   int dir = 0;
   if(regime == REGIME_TREND)
   {
      double fBuf[], sBuf[];
      ArraySetAsSeries(fBuf, true); ArraySetAsSeries(sBuf, true);
      if(CopyBuffer(g_fastHandle, 0, 1, 1, fBuf) <= 0 || CopyBuffer(g_slowHandle, 0, 1, 1, sBuf) <= 0) return;

      int hiIdx = iHighest(_Symbol, _Period, MODE_HIGH, InpBreakoutBars, 2);
      int loIdx = iLowest(_Symbol, _Period, MODE_LOW,  InpBreakoutBars, 2);
      double close1 = iClose(_Symbol, _Period, 1);

      if(fBuf[0] > sBuf[0] && close1 > iHigh(_Symbol, _Period, hiIdx)) dir = 1;
      if(fBuf[0] < sBuf[0] && close1 < iLow(_Symbol, _Period, loIdx))  dir = -1;
   }
   else if(regime == REGIME_RANGE)
   {
      double closes[];
      ArraySetAsSeries(closes, false);
      if(CopyClose(_Symbol, _Period, 1, InpRangeMAPeriod, closes) < InpRangeMAPeriod) return;
      double mean = 0;
      for(int i = 0; i < InpRangeMAPeriod; i++) mean += closes[i];
      mean /= InpRangeMAPeriod;
      double var = 0;
      for(int i = 0; i < InpRangeMAPeriod; i++) var += MathPow(closes[i] - mean, 2);
      double sd = MathSqrt(var / InpRangeMAPeriod);
      if(sd > 0)
      {
         double z = (closes[InpRangeMAPeriod - 1] - mean) / sd;
         if(z <= -InpRangeZEntry) dir = 1;
         if(z >=  InpRangeZEntry) dir = -1;
      }
   }

   if(dir == 0) return;

   double slDist = atr * ((regime == REGIME_TREND) ? InpTrendSLATRMult : InpRangeSLATRMult);
   double tpDist = atr * ((regime == REGIME_TREND) ? InpTrendTPATRMult : InpRangeTPATRMult);
   double lot    = CalcRiskLot(slDist);
   if(lot <= 0) return;

   trade.SetExpertMagicNumber(InpMagicBase + (ulong)regime);
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   if(dir > 0)
   {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      trade.Buy(lot, _Symbol, ask, NormalizeDouble(ask - slDist, digits), NormalizeDouble(ask + tpDist, digits), "Auto TREND/RANGE");
   }
   else
   {
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      trade.Sell(lot, _Symbol, bid, NormalizeDouble(bid + slDist, digits), NormalizeDouble(bid - tpDist, digits), "Auto TREND/RANGE");
   }
   g_tradesToday++;
   GlobalVariableSet(PFX + _Symbol + "_TRADES", (double)g_tradesToday);
}

//+------------------------------------------------------------------+
//| Funções Matemáticas e Auxiliares                                 |
//+------------------------------------------------------------------+
bool GetLogReturns(int count, double &rets[])
{
   double closes[];
   ArraySetAsSeries(closes, false);
   if(CopyClose(_Symbol, _Period, 1, count + 1, closes) < count + 1) return false;
   ArrayResize(rets, count);
   for(int i = 0; i < count; i++)
   {
      if(closes[i] <= 0 || closes[i+1] <= 0) return false;
      rets[i] = MathLog(closes[i+1] / closes[i]);
   }
   return true;
}

bool HurstRS(const double &rets[], double &hurst)
{
   int n = ArraySize(rets);
   if(n < 32) return false;
   double logN[], logRS[];
   for(int blockLen = 8; blockLen <= n / 4; blockLen *= 2)
   {
      int blocks = n / blockLen;
      double sumRS = 0; int used = 0;
      for(int b = 0; b < blocks; b++)
      {
         int off = b * blockLen;
         double mean = 0;
         for(int i = 0; i < blockLen; i++) mean += rets[off + i];
         mean /= blockLen;
         double var = 0, cum = 0, minC = 0, maxC = 0;
         for(int i = 0; i < blockLen; i++)
         {
            double d = rets[off + i] - mean;
            var += d * d; cum += d;
            if(cum < minC) minC = cum;
            if(cum > maxC) maxC = cum;
         }
         double sd = MathSqrt(var / blockLen);
         if(sd > 0 && (maxC - minC) > 0) { sumRS += (maxC - minC) / sd; used++; }
      }
      if(used > 0)
      {
         int k = ArraySize(logN);
         ArrayResize(logN, k + 1); ArrayResize(logRS, k + 1);
         logN[k] = MathLog((double)blockLen);
         logRS[k] = MathLog(sumRS / used);
      }
   }
   int pts = ArraySize(logN);
   if(pts < 3) return false;
   double sx = 0, sy = 0, sxy = 0, sxx = 0;
   for(int i = 0; i < pts; i++) { sx += logN[i]; sy += logRS[i]; sxy += logN[i]*logRS[i]; sxx += logN[i]*logN[i]; }
   double den = pts * sxx - sx * sx;
   if(MathAbs(den) < 1e-12) return false;
   hurst = (pts * sxy - sx * sy) / den;
   return true;
}

bool Lag1AutoCorr(const double &rets[], double &rho)
{
   int n = ArraySize(rets);
   if(n < 20) return false;
   double mean = 0;
   for(int i = 0; i < n; i++) mean += rets[i];
   mean /= n;
   double num = 0, den = 0;
   for(int i = 0; i < n; i++)
   {
      double d = rets[i] - mean;
      den += d * d;
      if(i < n - 1) num += d * (rets[i+1] - mean);
   }
   if(den <= 0) return false;
   rho = num / den;
   return true;
}

double CalcRiskLot(double slDistPrice)
{
   // Se escolher Lote Fixo, usa direto o lote que está digitado no Painel
   if(InpUseFixedAutoLot)
      return NormalizeLot(MathMin(g_panelLot, InpMaxAllowedLot));

   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskMoney = bal * (InpAutoRiskPercent / 100.0);
   if(InpMaxRiskMoney > 0.0 && InpMaxRiskMoney < riskMoney) riskMoney = InpMaxRiskMoney;
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickVal  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   
   if(tickSize <= 0 || tickVal <= 0 || slDistPrice <= 0) 
      return NormalizeLot(g_panelLot);

   double lossPerLot = (slDistPrice / tickSize) * tickVal;
   if(lossPerLot <= 0) 
      return NormalizeLot(g_panelLot);

   double calculatedLot = riskMoney / lossPerLot;

   // Aplica o teto máximo de segurança (nunca passa de InpMaxAllowedLot)
   if(calculatedLot > InpMaxAllowedLot)
      calculatedLot = InpMaxAllowedLot;

   double lotFinal = NormalizeLot(calculatedLot);
   // TRAVA: o lote minimo do broker pode arriscar mais que o teto autorizado
   if(lotFinal > 0.0 && lotFinal * lossPerLot > riskMoney * 1.02)
     {
      PrintFormat("LOTE %.2f arrisca %.2f > teto %.2f - entrada automatica bloqueada.",
                  lotFinal, lotFinal * lossPerLot, riskMoney);
      return 0.0;
     }
   return lotFinal;
}

double NormalizeLot(double lot)
{
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stpL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   lot = MathFloor(lot / stpL) * stpL;
   if(lot < minL) lot = minL;
   if(lot > maxL) lot = maxL;
   return NormalizeDouble(lot, 2);
}

//--- [LIVE-PARITY] Conta apenas posicoes DESTE EA (auto + manual).
//    A versao anterior contava QUALQUER posicao no simbolo: se outro robo
//    (Orbital, Matrioshka, painel manual...) estivesse aberto, o modulo
//    automatico NUNCA entrava no ao vivo. O backtest nao reproduz isso,
//    porque no testador so existe este EA no simbolo.
bool PosicaoEhDoEA()
{
   long magic = PositionGetInteger(POSITION_MAGIC);
   return (magic >= (long)InpMagicBase && magic <= (long)InpMagicBase + 100);
}

int ContarPosicoes()
{
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PositionGetTicket(i) > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && PosicaoEhDoEA()) c++;
   return c;
}

void FecharTudoECancelarPendentes()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol)
         trade.PositionClose(tk);
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol)
         trade.OrderDelete(tk);
   }
}

void CheckDailyReset()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   string k = StringFormat("%04d.%02d.%02d", dt.year, dt.mon, dt.day);
   if(k == g_dayKey) return;
   //--- [LIVE-PARITY] O backtest nunca reinicia o EA; o ao vivo reinicia a cada
   //    recompilacao / troca de periodo e zerava o limite de entradas do dia
   //    (o real fazia muito mais trades que o teste). Dia e contador agora
   //    ficam persistidos em GlobalVariable.
   long   diaHoje = (long)dt.year * 10000 + (long)dt.mon * 100 + (long)dt.day;
   double gvDia   = GlobalVariableGet(PFX + _Symbol + "_DIA");
   double gvCnt   = GlobalVariableGet(PFX + _Symbol + "_TRADES");
   g_dayKey          = k;
   g_dayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   if((long)gvDia == diaHoje)
      g_tradesToday = (int)gvCnt;
   else
     {
      GlobalVariableSet(PFX + _Symbol + "_DIA", (double)diaHoje);
      GlobalVariableSet(PFX + _Symbol + "_TRADES", 0.0);
      g_tradesToday = 0;
     }
}

void RebuildLedgerFromHistory()
{
   ArrayInitialize(g_ledTrades, 0); ArrayInitialize(g_ledWins, 0); ArrayInitialize(g_ledNet, 0);
   if(!HistorySelect(0, TimeCurrent())) return;
   for(int i = 0; i < HistoryDealsTotal(); i++)
   {
      ulong tk = HistoryDealGetTicket(i);
      if(tk == 0 || HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
      if(HistoryDealGetInteger(tk, DEAL_ENTRY) != DEAL_ENTRY_OUT) continue;
      long reg = HistoryDealGetInteger(tk, DEAL_MAGIC) - (long)InpMagicBase;
      if(reg == REGIME_TREND || reg == REGIME_RANGE)
      {
         double net = HistoryDealGetDouble(tk, DEAL_PROFIT) + HistoryDealGetDouble(tk, DEAL_SWAP) + HistoryDealGetDouble(tk, DEAL_COMMISSION);
         g_ledTrades[reg]++; g_ledNet[reg] += net;
         if(net > 0) g_ledWins[reg]++;
      }
   }
}

//+------------------------------------------------------------------+
//| Helpers de Interface Gráfica                                     |
//+------------------------------------------------------------------+
void CriarRetangulo(string id, int x, int y, int w, int h, color bg, color border)
{
   string n = PFX + id;
   ObjectCreate(0, n, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);     ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);  ObjectSetInteger(0, n, OBJPROP_COLOR, border);
   ObjectSetInteger(0, n, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
}

void CriarLabel(string id, string txt, int x, int y, color col, int sz, bool bold)
{
   string n = PFX + id;
   ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);     ObjectSetInteger(0, n, OBJPROP_COLOR, col);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, sz); ObjectSetString(0, n, OBJPROP_FONT, bold ? "Arial Bold" : "Arial");
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
}

void CriarEdit(string id, string txt, int x, int y, int w, int h)
{
   string n = PFX + id;
   ObjectCreate(0, n, OBJ_EDIT, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);     ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);     ObjectSetInteger(0, n, OBJPROP_BGCOLOR, C'38,44,54');
   ObjectSetInteger(0, n, OBJPROP_COLOR, clrWhite); ObjectSetInteger(0, n, OBJPROP_BORDER_COLOR, C'80,95,115');
   ObjectSetInteger(0, n, OBJPROP_ALIGN, ALIGN_CENTER); ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 8);
}

void CriarBotao(string id, string txt, int x, int y, int w, int h, color bg, color fg)
{
   string n = PFX + id;
   ObjectCreate(0, n, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);     ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);     ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_COLOR, fg);    ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 8);
   ObjectSetString(0, n, OBJPROP_FONT, "Arial Bold");
}