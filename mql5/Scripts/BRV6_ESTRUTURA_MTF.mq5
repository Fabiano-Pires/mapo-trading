//+------------------------------------------------------------------+
//|                                      BRV6_ESTRUTURA_MTF.mq5      |
//|                                                                  |
//|  Mede, em cada timeframe, QUANTO e POR QUANTAS VELAS o sinal      |
//|  (UT Bot + HMA + Heiken Ashi) corre na direcao plotada.          |
//|                                                                  |
//|  Substitui o "acho que corre 3 velas" por numero medido:          |
//|   - alcance mediano em pontos e em ATR                            |
//|   - puxada adversa mediana                                        |
//|   - quantas velas ate o extremo favoravel                         |
//|   - % de sinais com 3 velas seguidas a favor                      |
//|   - % que atinge 1x e 2x ATR                                      |
//|                                                                  |
//|  Somente leitura. Nao desenha nada e nao opera.                   |
//+------------------------------------------------------------------+
#property script_show_inputs
#property strict

#include <BRV6_MTF.mqh>

input int    InpBarras   = 3000;   // Barras por timeframe
input int    InpMaxBar   = 200;    // Maximo de barras acompanhando cada sinal
input double InpUtKey    = 3.0;    // UT Bot (igual ao indicador)
input int    InpHma      = 31;     // HMA
input int    InpAtr      = 14;     // ATR
input double InpT1       = 1.0;    // Limiar 1 (x ATR)
input double InpT2       = 2.0;    // Limiar 2 (x ATR)
input string InpTFs      = "M1;M5;M15;M30;H1;H4;D1";   // Timeframes

//+------------------------------------------------------------------+
void OnStart()
  {
   string lista[];
   int nTf = StringSplit(InpTFs, ';', lista);
   if(nTf <= 0) { Print("ESTRUTURA: informe os timeframes."); return; }

   PrintFormat("ESTRUTURA %s | barras por TF=%d | UT %0.1f | HMA %d | ATR %d",
               _Symbol, InpBarras, InpUtKey, InpHma, InpAtr);
   Print("ESTRUTURA  TF    sinais  ATRpts | alcance med | em ATR | puxada | velas ate topo | 3 velas a favor | >=1ATR | >=2ATR");
   Print("ESTRUTURA  ----  ------  ------ | ----------- | ------ | ------ | -------------- | --------------- | ------ | ------");

   for(int i = 0; i < nTf; i++)
     {
      string t = lista[i];
      StringTrimLeft(t); StringTrimRight(t);
      if(t == "") continue;

      ENUM_TIMEFRAMES tf = PERIOD_CURRENT;
      if(t == "M1")  tf = PERIOD_M1;
      else if(t == "M5")  tf = PERIOD_M5;
      else if(t == "M15") tf = PERIOD_M15;
      else if(t == "M30") tf = PERIOD_M30;
      else if(t == "H1")  tf = PERIOD_H1;
      else if(t == "H4")  tf = PERIOD_H4;
      else if(t == "D1")  tf = PERIOD_D1;
      else if(t == "W1")  tf = PERIOD_W1;
      else if(t == "MN1") tf = PERIOD_MN1;
      else { PrintFormat("ESTRUTURA: timeframe '%s' desconhecido.", t); continue; }

      BRV6MtfRes r;
      BRV6Compute(tf, InpBarras, InpMaxBar, InpUtKey, InpHma, InpAtr, InpT1, InpT2, r);

      if(!r.ok || r.samples < 5)
        {
         PrintFormat("ESTRUTURA  %-4s  sem amostra suficiente (samples=%d)", t, r.samples);
         continue;
        }

      double emAtr = (r.atrPts > 0.0 ? r.medPts / r.atrPts : 0.0);
      PrintFormat("ESTRUTURA  %-4s  %6d  %6.0f | %11.0f | %6.2f | %6.0f | %14.1f | %14.0f%% | %5.0f%% | %5.0f%%",
                  t, r.samples, r.atrPts, r.medPts, emAtr, r.maePts,
                  r.barsToMfe, r.pCorre3, r.p1, r.p2);
     }

   Print("ESTRUTURA: 'alcance med' = maxima excursao favoravel mediana, em pontos.");
   Print("ESTRUTURA: 'velas ate topo' = barras medianas do sinal ate o extremo favoravel.");
   Print("ESTRUTURA: '3 velas a favor' = % dos sinais com 3 velas seguidas na direcao.");
   Print("ESTRUTURA: numeros sao de amostra passada; nao sao previsao.");
  }
//+------------------------------------------------------------------+
