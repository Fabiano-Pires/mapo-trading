//+------------------------------------------------------------------+
//|                                   PRIMEIRO_CANDLE_PROJETO001.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                                          PRIMEIRO_CANDLE_PRO.mq5 |
//|   MetaTreidar - Fabiano Correia Pires Monteiro                   |
//|   Abriu H1/sessao -> espera o 1o candle (M15) fechar -> confirma |
//|   no fechamento do M5 -> desenha o plano (entrada, SL, TP1, TP2) |
//+------------------------------------------------------------------+
#property copyright "MetaTreidar - Fabiano Correia Pires Monteiro"
#property link      "https://www.metatreidar.com.br"
#property version   "1.00"
#property description "1o CANDLE PRO: nao opera a brecada da abertura; opera o rompimento confirmado."
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   0

#include <MT_Aquario.mqh>
#include <MT_PrimeiroCandle.mqh>

//=== INPUTS (a ordem dos 10 primeiros e usada pelo Grid Hub) =========
input group "=== 01. ABERTURA ==="
input ENUM_FC_MODO    InpModo      = FC_HORA;         // Modo: cada H1 ou horarios de sessao
input int             InpGMT       = 3;               // Fuso do servidor da corretora (GMT+X)
input string          InpSessoes   = "00:00,08:00,13:30"; // Aberturas de sessao (UTC), modo sessao
input ENUM_TIMEFRAMES InpTfMacro   = PERIOD_H1;       // TF macro (a abertura)
input ENUM_TIMEFRAMES InpTfRef     = PERIOD_M15;      // TF do 1o candle de referencia (faixa)
input ENUM_TIMEFRAMES InpTfGat     = PERIOD_M5;       // TF do gatilho (fechamento fora da faixa)
input int             InpJanelaMin = 240;             // Validade da abertura (min), modo sessao

input group "=== 02. REGRAS ==="
input double InpCorpoMin  = 40.0;    // Corpo minimo do 1o candle (% do range)
input double InpTP1R      = 1.0;     // TP1 em multiplos de R
input double InpTP2R      = 2.0;     // TP2 em multiplos de R

input group "=== 03. VISUAL ==="
input int  InpQtdAberturas = 4;      // Quantas aberturas desenhar
input int  InpAlcance      = 12;     // Largura do plano (candles do gatilho)
input bool InpPainel       = true;   // Painel
input int  InpPX           = 14;     // Painel X
input int  InpPY           = 26;     // Painel Y

input group "=== 04. ALERTAS ==="
input bool InpAlertas   = true;      // Alerta (popup)
input bool InpPush      = false;     // Push no celular
input int  InpScoreMin  = 4;         // Score minimo p/ alertar compra/venda

//=== GLOBAIS =========================================================
double   BufSinal[], BufScore[];
string   P = "FCP_" + IntegerToString(ChartID()) + "_";
FCConfig g_cfg;
string   g_alertKey  = "";
bool     g_primeira  = true;

//+------------------------------------------------------------------+
color CorEstado(const ENUM_FC_ESTADO e)
  {
   switch(e)
     {
      case FC_FORMANDO: return AQ_GOLD;
      case FC_ARMADO:   return AQ_CYAN;
      case FC_COMPRA:   return AQ_UP;
      case FC_VENDA:    return AQ_DN;
      case FC_FALSO:    return AQ_ORANGE;
      default:          break;
     }
   return AQ_MUT;
  }

void DesenhaAbertura(const int k, const FCResultado &R, const datetime fim)
  {
   if(!R.ref.ok)
      return;
   string b  = P + "K" + IntegerToString(k) + "_";
   int psC   = PeriodSeconds();
   int psR   = PeriodSeconds(g_cfg.tfRef);
   int psG   = PeriodSeconds(g_cfg.tfGat);
   datetime tRef = R.T0 + psR;
   datetime tFim = (fim > 0) ? fim : TimeCurrent() + psC * 8;
   if(tFim <= tRef)
      tFim = tRef + psC * 4;

   color cRef = (R.ref.dir > 0) ? AQ_UP : ((R.ref.dir < 0) ? AQ_DN : AQ_MUT);
   color tint = (R.ref.dir > 0) ? AQ_UP_T : ((R.ref.dir < 0) ? AQ_DN_T : AQ_PANEL2);

   //--- 1o candle de referencia (a faixa)
   AQ_Ret(b + "REF",  R.T0, R.faixaH, tRef, R.faixaL, tint, true);
   AQ_Ret(b + "REFB", R.T0, R.faixaH, tRef, R.faixaL, cRef, false, STYLE_SOLID, 1);
   AQ_Lin(b + "H", tRef, R.faixaH, tFim, R.faixaH, AQ_GOLD, STYLE_DOT, 1);
   AQ_Lin(b + "L", tRef, R.faixaL, tFim, R.faixaL, AQ_GOLD, STYLE_DOT, 1);
   AQ_Lin(b + "M", tRef, (R.faixaH + R.faixaL) / 2.0, tFim, (R.faixaH + R.faixaL) / 2.0, AQ_BORDER, STYLE_DOT, 1);
   AQ_Txt(b + "TH", tFim, R.faixaH, "1o " + FC_TF(g_cfg.tfRef) + "  H " + DoubleToString(R.faixaH, _Digits), AQ_GOLD, ANCHOR_LEFT_LOWER, 8);
   AQ_Txt(b + "TL", tFim, R.faixaL, "1o " + FC_TF(g_cfg.tfRef) + "  L " + DoubleToString(R.faixaL, _Digits), AQ_GOLD, ANCHOR_LEFT_UPPER, 8);

   //--- 1o candle do gatilho (contorno ciano)
   if(R.gat.ok)
      AQ_Ret(b + "G", R.gat.t, R.gat.h, R.gat.t + psG, R.gat.l, AQ_CYAN, false, STYLE_SOLID, 1);

   //--- abertura
   AQ_Txt(b + "AB", R.T0, R.faixaH, " ABERTURA " + TimeToString(R.T0, TIME_MINUTES), AQ_MUT, ANCHOR_LEFT_LOWER, 7);

   //--- rompimento + plano
   if(R.tBreak > 0 && R.dir != 0)
     {
      bool buy = (R.dir > 0);
      if(R.estado == FC_FALSO)
        {
         AQ_Seta(b + "S", buy ? OBJ_ARROW_BUY : OBJ_ARROW_SELL, R.tBreak, R.entrada, AQ_MUT);
         return;
        }
      color cs = buy ? AQ_UP : AQ_DN;
      AQ_Seta(b + "S", buy ? OBJ_ARROW_BUY : OBJ_ARROW_SELL, R.tBreak, R.entrada, cs);

      datetime t1 = R.tBreak + psG;
      datetime t2 = t1 + psG * InpAlcance;
      AQ_Ret(b + "RW", t1, R.entrada, t2, R.tp2,  AQ_UP_T, true);
      AQ_Ret(b + "RK", t1, R.entrada, t2, R.stop, AQ_DN_T, true);
      AQ_Lin(b + "E",   t1, R.entrada, t2, R.entrada, AQ_TXT, STYLE_SOLID, 2);
      AQ_Lin(b + "SL",  t1, R.stop,    t2, R.stop,    AQ_DN,  STYLE_DASH, 1);
      AQ_Lin(b + "TP1", t1, R.tp1,     t2, R.tp1,     AQ_UP,  STYLE_DOT,  1);
      AQ_Lin(b + "TP2", t1, R.tp2,     t2, R.tp2,     AQ_UP,  STYLE_SOLID, 1);
      AQ_Txt(b + "TE",   t2, R.entrada, "  ENTRADA " + DoubleToString(R.entrada, _Digits) + "   " + IntegerToString(R.score) + "/6", AQ_TXT, ANCHOR_LEFT, 8);
      AQ_Txt(b + "TSL",  t2, R.stop,    "  SL "  + DoubleToString(R.stop, _Digits), AQ_DN, ANCHOR_LEFT, 8);
      AQ_Txt(b + "TTP1", t2, R.tp1,     "  TP1 " + DoubleToString(R.tp1, _Digits), AQ_UP, ANCHOR_LEFT, 8);
      AQ_Txt(b + "TTP2", t2, R.tp2,     "  TP2 " + DoubleToString(R.tp2, _Digits), AQ_UP, ANCHOR_LEFT, 8);
     }
  }

string TxtCandle(const FCCandle &c)
  {
   if(!c.ok)
      return "--";
   if(!c.fechado)
      return "formando...";
   return StringFormat("%s corpo %.0f%%", (c.dir > 0 ? "ALTA" : (c.dir < 0 ? "BAIXA" : "DOJI")), c.corpo);
  }

void DesenhaPainel(const FCResultado &R)
  {
   if(!InpPainel)
      return;
   color ce = CorEstado(R.estado);
   AQ_Card(P + "PB", InpPX, InpPY, 330, 112, AQ_BG, AQ_BORDER);
   AQ_Card(P + "PT", InpPX, InpPY, 330, 3, ce, ce);
   AQ_Label(P + "P0", InpPX + 10, InpPY + 9, "1o CANDLE PRO  |  " + _Symbol, AQ_GOLD, 9);
   string ab = (R.T0 > 0) ? "Abertura " + TimeToString(R.T0, TIME_MINUTES) : "Abertura --";
   AQ_Label(P + "P1", InpPX + 10, InpPY + 28, ab + "  (" + (g_cfg.modo == FC_HORA ? FC_TF(g_cfg.tfMacro) : "sessao") + ")", AQ_MUT, 8);
   AQ_Label(P + "P2", InpPX + 10, InpPY + 44, "1o " + FC_TF(g_cfg.tfRef) + ": " + TxtCandle(R.ref) + "   1o " + FC_TF(g_cfg.tfGat) + ": " + TxtCandle(R.gat), AQ_TXT, 8);
   AQ_Card(P + "PV", InpPX + 8, InpPY + 64, 314, 22, AQ_Mix(ce, 0.22), ce);
   AQ_Label(P + "P3", InpPX + 16, InpPY + 69, FC_TxtEstado(R.estado) + ((R.estado == FC_COMPRA || R.estado == FC_VENDA) ? StringFormat("  [%d/6]", R.score) : ""), ce, 8);
   string niv = "";
   if(R.estado == FC_COMPRA || R.estado == FC_VENDA)
      niv = StringFormat("E %s  SL %s  TP1 %s  TP2 %s", DoubleToString(R.entrada, _Digits), DoubleToString(R.stop, _Digits),
                         DoubleToString(R.tp1, _Digits), DoubleToString(R.tp2, _Digits));
   else if(R.ref.ok && R.ref.fechado)
      niv = StringFormat("Faixa H %s   L %s", DoubleToString(R.faixaH, _Digits), DoubleToString(R.faixaL, _Digits));
   AQ_Label(P + "P4", InpPX + 10, InpPY + 92, niv, AQ_MUT, 8);
  }

void Avisos(const FCResultado &R)
  {
   string key = IntegerToString((long)R.T0) + "_" + IntegerToString((int)R.estado);
   if(key == g_alertKey)
      return;
   g_alertKey = key;
   if(g_primeira)
     {
      g_primeira = false;
      return;
     }
   if(!InpAlertas)
      return;
   string m = "";
   if(R.estado == FC_ARMADO)
      m = StringFormat("%s: 1o candle %s fechou. Faixa %s - %s", _Symbol, FC_TF(g_cfg.tfRef), DoubleToString(R.faixaL, _Digits), DoubleToString(R.faixaH, _Digits));
   else if((R.estado == FC_COMPRA || R.estado == FC_VENDA) && R.score >= InpScoreMin)
      m = StringFormat("%s: %s confirmada (%d/6) entrada %s", _Symbol, (R.estado == FC_COMPRA ? "COMPRA" : "VENDA"), R.score, DoubleToString(R.entrada, _Digits));
   if(m == "")
      return;
   Alert(m);
   if(InpPush)
      SendNotification(m);
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0, BufSinal, INDICATOR_CALCULATIONS);
   SetIndexBuffer(1, BufScore, INDICATOR_CALCULATIONS);
   IndicatorSetString(INDICATOR_SHORTNAME, "PRIMEIRO_CANDLE_PRO");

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
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   AQ_Apaga(P);
   ChartRedraw();
  }

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
  {
   if(rates_total < 10)
      return 0;
   static datetime ult = 0;
   datetime agora = TimeCurrent();
   if(prev_calculated > 0 && agora == ult)
      return rates_total;
   ult = agora;

   if(prev_calculated == 0)
     {
      ArrayInitialize(BufSinal, 0.0);
      ArrayInitialize(BufScore, 0.0);
     }

   datetime ab[];
   int n = FC_Aberturas(_Symbol, g_cfg, MathMax(1, InpQtdAberturas), ab);
   if(n < 1)
      return rates_total;

   AQ_Apaga(P + "K");
   FCResultado R0;
   ZeroMemory(R0);
   for(int k = n - 1; k >= 0; k--)
     {
      FCResultado R;
      datetime fim = (k > 0) ? ab[k - 1] : 0;
      FC_Analisar(_Symbol, g_cfg, ab[k], fim, (k == 0), R);
      DesenhaAbertura(k, R, fim);
      if(k == 0)
         R0 = R;
     }

   DesenhaPainel(R0);
   Avisos(R0);

   BufSinal[rates_total - 1] = (R0.estado == FC_COMPRA) ? 1.0 : ((R0.estado == FC_VENDA) ? -1.0 : 0.0);
   BufScore[rates_total - 1] = (double)R0.score;

   ChartRedraw();
   return rates_total;
  }
//+------------------------------------------------------------------+