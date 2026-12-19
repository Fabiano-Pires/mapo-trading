//+------------------------------------------------------------------+
//|                        METATREIDER_SENTINELA_AUTO_V1_14DEZ26.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                METATREIDAR_SENTINELA_AUTO_V1.mq5 |
//|           MetaTreidar.com.br // Robo Autonomo Blindado (Sem Susto|
//|   Tendencia 20/50/200 + Pullback + MACD + Breakeven + Disjuntor  |
//+------------------------------------------------------------------+
#property copyright "MetaTreidar.com.br - Fabiano Correia Pires Monteiro"
#property link      "https://www.metatreidar.com.br"
#property version   "1.00"

#include <Trade\Trade.mqh>
CTrade trade;

//--- Inputs de Seguranca e Gestao
input group "=== 01. BLINDAGEM E RISCO (SEM SUSTO) ==="
input double InpLote            = 0.01;      // Lote fixo conservador
input int    InpMaxOrdensAtivo  = 1;         // Trava Anti-Rajada (1 ordem por vez)
input double InpMaxPerdaDiaUSD  = 15.0;      // Disjuntor: para o robo se perder X USD no dia
input int    InpMaxSpreadPts    = 150;       // Bloqueia entrada se spread passar disso
input int    InpHoraInicio      = 2;         // Hora inicial (evita virada/rollover 00h-01h)
input int    InpHoraFim         = 22;        // Hora final de novas entradas
input ulong  InpMagic           = 20260999;  // Magic Number exclusivo Sentinela

input group "=== 02. ALVOS E PROTECAO AUTOMATICA ==="
input double InpMultSL_ATR      = 1.8;       // Stop Loss inicial (x ATR)
input double InpMultTP_ATR      = 3.6;       // Take Profit (Risco/Retorno 2:1)
input double InpGatilhoBE_ATR   = 1.0;       // Puxa para 0x0 apos andar X ATR a favor
input double InpTrailDist_ATR   = 1.2;       // Distancia do Trailing Stop apos Breakeven

input group "=== 03. FILTROS DE ENTRADA (TENDENCIA + MACD) ==="
input int    InpEmaRapida       = 20;        // Media Rapida (Pullback)
input int    InpEmaMedia        = 50;        // Media Intermediaria
input int    InpEmaLenta        = 200;       // Media Macro

//--- Handles e Controle
int hEma20, hEma50, hEma200, hATR, hMACD;
datetime g_ultimaBarraOperada = 0;

//+------------------------------------------------------------------+
//| Inicializacao                                                    |
//+------------------------------------------------------------------+
int OnInit()
  {
   hEma20  = iMA(_Symbol, _Period, InpEmaRapida, 0, MODE_EMA, PRICE_CLOSE);
   hEma50  = iMA(_Symbol, _Period, InpEmaMedia,  0, MODE_EMA, PRICE_CLOSE);
   hEma200 = iMA(_Symbol, _Period, InpEmaLenta,  0, MODE_EMA, PRICE_CLOSE);
   hATR    = iATR(_Symbol, _Period, 14);
   hMACD   = iMACD(_Symbol, _Period, 12, 26, 9, PRICE_CLOSE);

   if(hEma20 == INVALID_HANDLE || hEma50 == INVALID_HANDLE || hEma200 == INVALID_HANDLE ||
      hATR == INVALID_HANDLE || hMACD == INVALID_HANDLE)
     {
      Print("Erro ao iniciar indicadores do Sentinela.");
      return INIT_FAILED;
     }

   trade.SetExpertMagicNumber(InpMagic);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   IndicatorRelease(hEma20);
   IndicatorRelease(hEma50);
   IndicatorRelease(hEma200);
   IndicatorRelease(hATR);
   IndicatorRelease(hMACD);
   Comment("");
  }

//+------------------------------------------------------------------+
//| Calcula Resultado Realizado + Flutuante do Dia                   |
//+------------------------------------------------------------------+
double ResultadoDoDiaUSD()
  {
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   datetime inicioDia = StructToTime(dt);

   double total = 0.0;
   if(HistorySelect(inicioDia, TimeCurrent()))
     {
      for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
        {
         ulong tk = HistoryDealGetTicket(i);
         if(HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
         if(HistoryDealGetInteger(tk, DEAL_MAGIC) != (long)InpMagic) continue;
         long entry = HistoryDealGetInteger(tk, DEAL_ENTRY);
         if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_INOUT)
            total += HistoryDealGetDouble(tk, DEAL_PROFIT) + HistoryDealGetDouble(tk, DEAL_SWAP) + HistoryDealGetDouble(tk, DEAL_COMMISSION);
        }
     }

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;
      total += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
   return total;
  }

int ContarPosicoesAbertas()
  {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == (long)InpMagic)
         count++;
     }
   return count;
  }

//+------------------------------------------------------------------+
//| Protecao Automatica: Breakeven + Trailing Stop                   |
//+------------------------------------------------------------------+
void GerenciarPosicoes(double atr)
  {
   if(atr <= 0.0) return;
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double spread = ask - bid;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;

      double openP = PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL = PositionGetDouble(POSITION_SL);
      double curTP = PositionGetDouble(POSITION_TP);
      long   tipo  = PositionGetInteger(POSITION_TYPE);

      if(tipo == POSITION_TYPE_BUY)
        {
         double lucroPts = bid - openP;
         // 1. Puxa para 0x0 (Breakeven)
         if(lucroPts >= atr * InpGatilhoBE_ATR)
           {
            double beSL = NormalizeDouble(openP + spread * 0.5, digits);
            if(curSL < beSL) trade.PositionModify(tk, beSL, curTP);
           }
         // 2. Trailing Stop apos passar o Breakeven
         if(lucroPts > atr * (InpGatilhoBE_ATR + 0.5))
           {
            double trailSL = NormalizeDouble(bid - atr * InpTrailDist_ATR, digits);
            if(trailSL > curSL) trade.PositionModify(tk, trailSL, curTP);
           }
        }
      else if(tipo == POSITION_TYPE_SELL)
        {
         double lucroPts = openP - ask;
         if(lucroPts >= atr * InpGatilhoBE_ATR)
           {
            double beSL = NormalizeDouble(openP - spread * 0.5, digits);
            if(curSL == 0.0 || curSL > beSL) trade.PositionModify(tk, beSL, curTP);
           }
         if(lucroPts > atr * (InpGatilhoBE_ATR + 0.5))
           {
            double trailSL = NormalizeDouble(ask + atr * InpTrailDist_ATR, digits);
            if(curSL == 0.0 || trailSL < curSL) trade.PositionModify(tk, trailSL, curTP);
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| OnTick                                                           |
//+------------------------------------------------------------------+
void OnTick()
  {
   double ema20[3], ema50[3], ema200[3], atr[2], macdM[3], macdS[3];
   ArraySetAsSeries(ema20, true); ArraySetAsSeries(ema50, true); ArraySetAsSeries(ema200, true);
   ArraySetAsSeries(atr, true);   ArraySetAsSeries(macdM, true); ArraySetAsSeries(macdS, true);

   if(CopyBuffer(hEma20,  0, 0, 3, ema20)  < 3) return;
   if(CopyBuffer(hEma50,  0, 0, 3, ema50)  < 3) return;
   if(CopyBuffer(hEma200, 0, 0, 3, ema200) < 3) return;
   if(CopyBuffer(hATR,    0, 0, 2, atr)    < 2) return;
   if(CopyBuffer(hMACD,   0, 0, 3, macdM)  < 3) return;
   if(CopyBuffer(hMACD,   1, 0, 3, macdS)  < 3) return;

   double atrAtual = atr[1];
   GerenciarPosicoes(atrAtual);

   //--- Monitoramento discreto no canto superior esquerdo
   double pnlDia = ResultadoDoDiaUSD();
   int abertas   = ContarPosicoesAbertas();
   long spreadAtual = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);

   MqlDateTime dtAgora;
   TimeToStruct(TimeCurrent(), dtAgora);
   bool horarioOk = (dtAgora.hour >= InpHoraInicio && dtAgora.hour < InpHoraFim);
   bool disjuntorOk = (pnlDia > -MathAbs(InpMaxPerdaDiaUSD));

   string status = "AGUARDANDO GATILHO";
   if(!disjuntorOk) status = "TRAVADO (LIMITE PERDA DIARIA ATINGIDO)";
   else if(!horarioOk) status = "FORA DE HORARIO (PROTECAO ROLLOVER)";
   else if(spreadAtual > InpMaxSpreadPts) status = "SPREAD ALTO (AGUARDANDO)";
   else if(abertas >= InpMaxOrdensAtivo) status = "POSICIONADO E PROTEGIDO";

   Comment(StringFormat("METATREIDAR SENTINELA AUTO V1 | %s\nStatus: %s | Ordens: %d/%d | P/L Dia: %+.2f USD | Spread: %d pts",
                        _Symbol, status, abertas, InpMaxOrdensAtivo, pnlDia, spreadAtual));

   //--- Travas de Seguranca antes de abrir qualquer ordem
   if(!disjuntorOk || !horarioOk) return;
   if(spreadAtual > InpMaxSpreadPts) return;
   if(abertas >= InpMaxOrdensAtivo) return;

   //--- Opera apenas no fechamento da vela (evita sinais falsos no meio do tick)
   datetime barraAtual = iTime(_Symbol, _Period, 0);
   if(barraAtual == g_ultimaBarraOperada) return;

   double o1 = iOpen(_Symbol, _Period, 1);
   double h1 = iHigh(_Symbol, _Period, 1);
   double l1 = iLow(_Symbol, _Period, 1);
   double c1 = iClose(_Symbol, _Period, 1);

   double hist1 = macdM[1] - macdS[1];
   double hist2 = macdM[2] - macdS[2];

   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   //--- GATILHO DE COMPRA (Tendencia Alta + Pullback na EMA20 + Vela Verde + MACD Acelerando)
   bool tendAlta   = (ema20[1] > ema50[1] && ema50[1] > ema200[1]);
   bool pullbackC  = (l1 <= ema20[1] && c1 > ema20[1] && c1 > o1);
   bool macdAlta   = (hist1 > hist2 && macdM[1] > macdS[1]);

   if(tendAlta && pullbackC && macdAlta)
     {
      double sl = NormalizeDouble(ask - atrAtual * InpMultSL_ATR, digits);
      double tp = NormalizeDouble(ask + atrAtual * InpMultTP_ATR, digits);
      if(trade.Buy(InpLote, _Symbol, ask, sl, tp, "Sentinela Auto Buy"))
         g_ultimaBarraOperada = barraAtual;
      return;
     }

   //--- GATILHO DE VENDA (Tendencia Baixa + Pullback na EMA20 + Vela Vermelha + MACD Acelerando)
   bool tendBaixa  = (ema20[1] < ema50[1] && ema50[1] < ema200[1]);
   bool pullbackV  = (h1 >= ema20[1] && c1 < ema20[1] && c1 < o1);
   bool macdBaixa  = (hist1 < hist2 && macdM[1] < macdS[1]);

   if(tendBaixa && pullbackV && macdBaixa)
     {
      double sl = NormalizeDouble(bid + atrAtual * InpMultSL_ATR, digits);
      double tp = NormalizeDouble(bid - atrAtual * InpMultTP_ATR, digits);
      if(trade.Sell(InpLote, _Symbol, bid, sl, tp, "Sentinela Auto Sell"))
         g_ultimaBarraOperada = barraAtual;
      return;
     }
  }
//+------------------------------------------------------------------+