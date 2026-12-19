//+------------------------------------------------------------------+
//|                                                 ENIGMA_RAIOX.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|  Enigma_RaioX.mq5 - SCRIPT (nao opera)                           |
//|  Perna no H1 + rompimento de 61.8 no fechamento do M5.           |
//|  Para cada caso: o futuro (alvo, pior flutuante, stops) e o que  |
//|  se sabia na hora da entrada. Grava CSV em MQL5/Files.           |
//+------------------------------------------------------------------+
#property version "1.00"
#property script_show_inputs

input datetime InpDe        = D'2023.01.01';
input datetime InpAte       = D'2026.12.01';
input double   InpNivel     = 0.618;
input double   InpLote      = 0.01;
input double   InpAlvoUSD   = 5.0;
input int      InpForca     = 2;      // candles de cada lado do topo/fundo H1
input int      InpMaxBarras = 8640;   // limite de espera em candles M5 (~30 dias)

#define NS 5

void OnStart()
  {
   MqlRates m[], h[];
   int nm = CopyRates(_Symbol, PERIOD_M5, InpDe, InpAte, m);
   int nh = CopyRates(_Symbol, PERIOD_H1, InpDe - 30 * 86400, InpAte, h);
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(nm < 500 || nh < 100 || tv <= 0 || ts <= 0) { Print("Historico insuficiente: abra os graficos M5 e H1 e role para tras."); return; }

   double usdPorPreco = tv / ts * InpLote;          // valor atual do tick
   double alvo = InpAlvoUSD / usdPorPreco;
   double stopK[NS] = {0.382, 0.618, 1.0, 1.618, 0}; // x tamanho da perna; 0 = sem stop
   double liq[NS] = {0, 0, 0, 0, 0};
   int ganhos[NS] = {0, 0, 0, 0, 0}, perdas[NS] = {0, 0, 0, 0, 0};

   int f = FileOpen("Enigma_" + _Symbol + ".csv", FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(f == INVALID_HANDLE) { Print("Nao consegui criar o CSV."); return; }
   FileWrite(f, "Data", "Lado", "Hora", "Perna_ATR", "Corpo_ATR", "Alem_Nivel_ATR", "Bateu_Alvo", "Candles", "PiorUSD", "Pior_xPerna");

   double topo = 0, fundo = 0;
   bool usadoC = false, usadoV = false;
   int j = 0, casos = 0, semAlvo = 0;
   double piorGeral = 0;

   for(int i = 15; i < nm - 1 && !IsStopped(); i++)
     {
      // so usa candles H1 ja fechados neste momento (sem olhar o futuro)
      while(j < nh && h[j].time + 3600 <= m[i].time + 300)
        {
         int p = j - InpForca;
         if(p >= InpForca)
           {
            bool eTopo = true, eFundo = true;
            for(int k = 1; k <= InpForca; k++)
              {
               if(h[p].high <= h[p-k].high || h[p].high <= h[p+k].high) eTopo = false;
               if(h[p].low  >= h[p-k].low  || h[p].low  >= h[p+k].low)  eFundo = false;
              }
            if(eTopo)  { topo = h[p].high; usadoC = usadoV = false; }
            if(eFundo) { fundo = h[p].low; usadoC = usadoV = false; }
           }
         j++;
        }
      double perna = topo - fundo;
      if(topo <= 0 || fundo <= 0 || perna <= 0 || j < 20) continue;

      double nivelC = fundo + InpNivel * perna, nivelV = topo - InpNivel * perna;
      int d = 0;
      if(!usadoC && m[i-1].close <= nivelC && m[i].close > nivelC)      { d = 1;  usadoC = true; }
      else if(!usadoV && m[i-1].close >= nivelV && m[i].close < nivelV) { d = -1; usadoV = true; }
      if(d == 0) continue;

      // ---- o que se sabia na entrada
      double atrH = 0, atrM = 0;
      for(int k = 1; k <= 14; k++) { atrH += h[j-k].high - h[j-k].low; atrM += m[i-k].high - m[i-k].low; }
      atrH /= 14; atrM /= 14;
      if(atrH <= 0 || atrM <= 0) continue;

      // ---- o que aconteceu depois (entrada na abertura do proximo candle)
      double spread = m[i+1].spread * _Point;
      double ent = m[i+1].open + (d > 0 ? spread : 0);
      double pior = 0, ult = 0;
      int bateu = -1, hitStop[NS];
      ArrayInitialize(hitStop, -1);
      for(int k = i + 1; k < nm && k <= i + InpMaxBarras; k++)
        {
         double sp = (d < 0) ? m[k].spread * _Point : 0;       // venda sai no ASK
         double contra = (d > 0) ? ent - m[k].low : m[k].high + sp - ent;
         double favor  = (d > 0) ? m[k].high - ent : ent - (m[k].low + sp);
         ult = (d > 0) ? m[k].close - ent : ent - (m[k].close + sp);
         pior = MathMax(pior, contra);
         for(int s = 0; s < NS; s++)
            if(stopK[s] > 0 && hitStop[s] < 0 && contra >= stopK[s] * perna) hitStop[s] = k;
         if(favor >= alvo) { bateu = k; break; }
        }

      casos++;
      if(bateu < 0) semAlvo++;
      piorGeral = MathMax(piorGeral, pior * usdPorPreco);
      for(int s = 0; s < NS; s++)
        {
         // mesmo candle com stop e alvo: conta o stop (conservador)
         if(hitStop[s] >= 0) { perdas[s]++; liq[s] -= stopK[s] * perna * usdPorPreco; }
         else if(bateu >= 0) { ganhos[s]++; liq[s] += InpAlvoUSD; }
         else                  liq[s] += ult * usdPorPreco;   // ficou aberta
        }

      MqlDateTime t; TimeToStruct(m[i].time, t);
      FileWrite(f, TimeToString(m[i].time), d > 0 ? "C" : "V", t.hour,
                DoubleToString(perna / atrH, 2),
                DoubleToString(MathAbs(m[i].close - m[i].open) / atrM, 2),
                DoubleToString(MathAbs(m[i].close - (d > 0 ? nivelC : nivelV)) / atrM, 2),
                bateu >= 0 ? 1 : 0, bateu >= 0 ? bateu - i : -1,
                DoubleToString(pior * usdPorPreco, 2), DoubleToString(pior / perna, 2));
     }
   FileClose(f);

   PrintFormat("RAIO-X %s: %d rompimentos | %d sem alvo | pior flutuante %.2f USD", _Symbol, casos, semAlvo, piorGeral);
   for(int s = 0; s < NS; s++)
      PrintFormat("Stop %s: ganhos %d | perdas %d | liquido %.2f USD",
                  stopK[s] > 0 ? DoubleToString(stopK[s], 3) + " x perna" : "NENHUM (abertas pelo valor final)",
                  ganhos[s], perdas[s], liq[s]);
  }
//+------------------------------------------------------------------+