//+------------------------------------------------------------------+
//|                                            PRIMEIRO_CANDLE_EA.mq5 |
//|   MetaTreidar - Fabiano Correia Pires Monteiro                   |
//|   Opera o sinal do 1o CANDLE: espera o 1o candle (M15) da        |
//|   abertura fechar e entra no FECHAMENTO do M5 fora da faixa.     |
//|   1 operacao por abertura, SL no outro lado da faixa.            |
//|   Teste SEMPRE no demo / Strategy Tester antes de conta real.    |
//+------------------------------------------------------------------+
#property copyright "MetaTreidar - Fabiano Correia Pires Monteiro"
#property link      "https://www.metatreidar.com.br"
#property version   "1.00"
#property description "EA do 1o candle: 1 operacao por abertura, SL na faixa, alvo em R."
#property tester_indicator "PRIMEIRO_CANDLE_PRO.ex5"

#include <Trade\Trade.mqh>
#include "MT_PrimeiroCandle.mqh"

enum ENUM_LOTE  { LOTE_FIXO = 0,   // Lote fixo
                  LOTE_RISCO = 1 }; // % de risco da conta
enum ENUM_ALVO  { ALVO_TP1 = 1,    // Alvo no TP1
                  ALVO_TP2 = 2 };   // Alvo no TP2

//=== INPUTS ==========================================================
input group "=== 01. ABERTURA ==="
input ENUM_FC_MODO    InpModo      = FC_HORA;            // Modo: cada H1 ou sessoes
input int             InpGMT       = 3;                  // Fuso do servidor (GMT+X)
input string          InpSessoes   = "00:00,08:00,13:30"; // Aberturas de sessao (UTC)
input ENUM_TIMEFRAMES InpTfMacro   = PERIOD_H1;          // TF macro (a abertura)
input ENUM_TIMEFRAMES InpTfRef     = PERIOD_M15;         // 1o candle de referencia (faixa)
input ENUM_TIMEFRAMES InpTfGat     = PERIOD_M5;          // Gatilho (fechamento fora da faixa)
input int             InpJanelaMin = 240;                // Validade da abertura (min), modo sessao

input group "=== 02. REGRAS DE ENTRADA ==="
input double InpCorpoMin  = 40.0;   // Corpo minimo do 1o candle (%)
input int    InpScoreMin  = 4;      // Score minimo (0 a 6) para entrar
input int    InpMaxSpread = 0;      // Spread maximo em pontos (0 = sem filtro)

input group "=== 03. SAIDA ==="
input double    InpTP1R         = 1.0;       // TP1 (x R)
input double    InpTP2R         = 2.0;       // TP2 (x R)
input ENUM_ALVO InpAlvo         = ALVO_TP2;  // Alvo da ordem
input bool      InpBreakEven    = true;      // Mover SL p/ entrada ao bater TP1
input bool      InpFecharNaProx = true;      // Fechar a posicao na proxima abertura

input group "=== 04. LOTE ==="
input ENUM_LOTE InpLoteModo  = LOTE_FIXO;   // Modo de lote
input double    InpLote      = 0.01;        // Lote fixo
input double    InpRiscoPct  = 1.0;         // % de risco por operacao (modo risco)

input group "=== 05. GERAL ==="
input long   InpMagic       = 20261216;     // Magic number
input string InpComentario  = "1oCandle";   // Comentario das ordens
input bool   InpMostrarInd  = true;         // Mostrar o indicador PRIMEIRO_CANDLE_PRO no grafico

//=== GLOBAIS =========================================================
CTrade   trade;
FCConfig g_cfg;
datetime g_ultT0Operado = 0;
datetime g_t0Posicao    = 0;
datetime g_ultBarra     = 0;
double   g_tp1Pos       = 0.0;
bool     g_beFeito      = false;
int      g_hInd         = INVALID_HANDLE;

//+------------------------------------------------------------------+
bool BuscaPosicao(ulong &ticket, long &tipo)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;
      ticket = tk;
      tipo   = PositionGetInteger(POSITION_TYPE);
      return true;
     }
   return false;
  }

double CalcLote(const double distPreco)
  {
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double lote = InpLote;
   if(InpLoteModo == LOTE_RISCO)
     {
      double tickV = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickS = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      if(tickV > 0.0 && tickS > 0.0 && distPreco > 0.0)
        {
         double riscoMoeda = AccountInfoDouble(ACCOUNT_EQUITY) * InpRiscoPct / 100.0;
         double perdaPorLote = distPreco / tickS * tickV;
         if(perdaPorLote > 0.0)
            lote = riscoMoeda / perdaPorLote;
        }
     }
   if(step > 0.0)
      lote = MathFloor(lote / step) * step;
   return MathMax(minL, MathMin(maxL, lote));
  }

//--- gerencia a posicao aberta (BE e saida na proxima abertura)
void Gerencia(const ulong ticket, const long tipo, const datetime T0atual)
  {
   if(!PositionSelectByTicket(ticket))
      return;
   if(InpFecharNaProx && g_t0Posicao > 0 && T0atual != g_t0Posicao)
     {
      trade.PositionClose(ticket);
      return;
     }
   if(InpBreakEven && !g_beFeito && g_tp1Pos > 0.0)
     {
      bool buy = (tipo == POSITION_TYPE_BUY);
      double px = buy ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      if((buy && px >= g_tp1Pos) || (!buy && px <= g_tp1Pos))
        {
         double abre = PositionGetDouble(POSITION_PRICE_OPEN);
         double tp   = PositionGetDouble(POSITION_TP);
         if(trade.PositionModify(ticket, NormalizeDouble(abre, _Digits), tp))
            g_beFeito = true;
        }
     }
  }

void Painel(const FCResultado &R)
  {
   string s = "1o CANDLE EA  |  " + _Symbol + "\n";
   s += "Estado: " + FC_TxtEstado(R.estado);
   if(R.estado == FC_COMPRA || R.estado == FC_VENDA)
      s += StringFormat("  [score %d/6]", R.score);
   s += "\n";
   if(R.ref.ok && R.ref.fechado)
      s += StringFormat("Faixa: %s - %s\n", DoubleToString(R.faixaL, _Digits), DoubleToString(R.faixaH, _Digits));
   ulong tk; long tp;
   s += BuscaPosicao(tk, tp) ? "Posicao: ABERTA\n" : "Posicao: nenhuma\n";
   Comment(s);
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   g_cfg.modo      = InpModo;
   g_cfg.gmt       = InpGMT;
   g_cfg.sessoes   = InpSessoes;
   g_cfg.tfMacro   = InpTfMacro;
   g_cfg.tfRef     = InpTfRef;
   g_cfg.tfGat     = InpTfGat;
   g_cfg.corpoMin  = InpCorpoMin;
   g_cfg.tp1R      = InpTP1R;
   g_cfg.tp2R      = InpTP2R;
   g_cfg.janelaMin = InpJanelaMin;

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetDeviationInPoints(30);

   if(InpMostrarInd)
     {
      g_hInd = iCustom(_Symbol, _Period, "PRIMEIRO_CANDLE_PRO", (int)InpModo, InpGMT, InpSessoes, (int)InpTfMacro,
                       (int)InpTfRef, (int)InpTfGat, InpJanelaMin, InpCorpoMin, InpTP1R, InpTP2R);
      if(g_hInd != INVALID_HANDLE)
         ChartIndicatorAdd(0, 0, g_hInd);
     }
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   Comment("");
   if(g_hInd != INVALID_HANDLE)
      IndicatorRelease(g_hInd);
  }

void OnTick()
  {
   datetime ab[];
   if(FC_Aberturas(_Symbol, g_cfg, 1, ab) < 1)
      return;

   ulong tk = 0;
   long tipo = 0;
   if(BuscaPosicao(tk, tipo))
     {
      Gerencia(tk, tipo, ab[0]);
      return;
     }

   //--- so avalia a cada novo candle do gatilho (o rompimento e por FECHAMENTO)
   datetime barra = iTime(_Symbol, g_cfg.tfGat, 0);
   if(barra == g_ultBarra)
      return;
   g_ultBarra = barra;

   FCResultado R;
   FC_Analisar(_Symbol, g_cfg, ab[0], 0, true, R);
   Painel(R);

   if(ab[0] == g_ultT0Operado)
      return;                                   // 1 operacao por abertura
   if(R.estado != FC_COMPRA && R.estado != FC_VENDA)
      return;
   if(R.score < InpScoreMin)
      return;
   if(R.tBreak != iTime(_Symbol, g_cfg.tfGat, 1))
      return;                                   // so entra no candle que acabou de confirmar
   if(InpMaxSpread > 0 && SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > InpMaxSpread)
      return;

   bool buy = (R.estado == FC_COMPRA);
   int dir  = buy ? 1 : -1;
   double px = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl = R.stop;
   double dist = MathAbs(px - sl);
   if(dist <= 0.0 || (buy && sl >= px) || (!buy && sl <= px))
      return;

   double rAlvo = (InpAlvo == ALVO_TP1) ? InpTP1R : InpTP2R;
   double tp = NormalizeDouble(px + dir * dist * rAlvo, _Digits);
   sl = NormalizeDouble(sl, _Digits);
   double lote = CalcLote(dist);

   bool ok = buy ? trade.Buy(lote, _Symbol, 0.0, sl, tp, InpComentario)
                 : trade.Sell(lote, _Symbol, 0.0, sl, tp, InpComentario);
   if(ok)
     {
      g_ultT0Operado = ab[0];
      g_t0Posicao    = ab[0];
      g_beFeito      = false;
      g_tp1Pos       = px + dir * dist * InpTP1R;
      PrintFormat("1o CANDLE: %s %s lote %.2f entrada %s SL %s TP %s score %d/6", _Symbol, buy ? "COMPRA" : "VENDA",
                  lote, DoubleToString(px, _Digits), DoubleToString(sl, _Digits), DoubleToString(tp, _Digits), R.score);
     }
   else
      PrintFormat("1o CANDLE: falha ao enviar ordem (%d) %s", trade.ResultRetcode(), trade.ResultRetcodeDescription());
  }
//+------------------------------------------------------------------+