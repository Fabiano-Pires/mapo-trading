//+------------------------------------------------------------------+
//|                                  BRV6_QUADRANTE_INTRA.mq5        |
//|                                                                  |
//|  Teste refinado do "quadrante": o menor antecipa o fechamento    |
//|  do maior DENTRO da propria barra do maior?                      |
//|                                                                  |
//|  Como mede: para cada barra do TF maior, olha o preco no         |
//|  fracao f da barra (via candle do TF menor) e compara com o      |
//|  fechamento real dessa barra.                                    |
//|                                                                  |
//|  Se o movimento inicial continuasse, a taxa seria bem acima da   |
//|  taxa base. Se for igual, o menor nao antecipa.                  |
//|  Somente leitura: nao desenha e nao opera.                       |
//+------------------------------------------------------------------+
#property script_show_inputs
#property strict

input string InpPares     = "M1:M5;M5:M15;M5:H1;M15:H1;M15:H4;H1:H4;H4:D1";
input int    InpBarrasMaior = 1500;   // Barras do TF maior
input double InpFrac1     = 0.25;     // Fracao 1 da barra (0.25 = 1/4)
input double InpFrac2     = 0.50;     // Fracao 2 da barra (0.50 = metade)
input double InpLimiarATR = 0.10;     // Movimento minimo no inicio (x ATR) para contar

//+------------------------------------------------------------------+
ENUM_TIMEFRAMES TfDe(const string t)
  {
   if(t == "M1")  return PERIOD_M1;
   if(t == "M5")  return PERIOD_M5;
   if(t == "M15") return PERIOD_M15;
   if(t == "M30") return PERIOD_M30;
   if(t == "H1")  return PERIOD_H1;
   if(t == "H4")  return PERIOD_H4;
   if(t == "D1")  return PERIOD_D1;
   if(t == "W1")  return PERIOD_W1;
   if(t == "MN1") return PERIOD_MN1;
   return PERIOD_CURRENT;
  }

//+------------------------------------------------------------------+
void TestaPar(const string par)
  {
   string lados[];
   if(StringSplit(par, ':', lados) != 2)
     { PrintFormat("QINT: par invalido '%s'", par); return; }

   string ts = lados[0], tb = lados[1];
   StringTrimLeft(ts); StringTrimRight(ts);
   StringTrimLeft(tb); StringTrimRight(tb);

   ENUM_TIMEFRAMES tfS = TfDe(ts);
   ENUM_TIMEFRAMES tfB = TfDe(tb);
   if(tfS == PERIOD_CURRENT || tfB == PERIOD_CURRENT)
     { PrintFormat("QINT: timeframe invalido em '%s'", par); return; }

   int segS = PeriodSeconds(tfS), segB = PeriodSeconds(tfB);
   if(segS <= 0 || segB <= 0 || segS >= segB)
     { PrintFormat("QINT: '%s' nao e menor:maior", par); return; }

   int k = segB / segS;

   MqlRates rb[];
   int nb = CopyRates(_Symbol, tfB, 0, InpBarrasMaior, rb);
   if(nb < 60) { PrintFormat("QINT %s: barras do maior insuficientes (%d)", par, nb); return; }
   ArraySetAsSeries(rb, false);

   int precisa = MathMin(200000, (nb + 5) * k + 20);
   MqlRates rs[];
   int ns = CopyRates(_Symbol, tfS, 0, precisa, rs);
   if(ns < 20) { PrintFormat("QINT %s: barras do menor insuficientes (%d)", par, ns); return; }
   ArraySetAsSeries(rs, false);

   //---- contadores: [0] fracao 1, [1] fracao 2
   int nAll[2], baseUp[2];
   int nUp[2], hUp[2], nDn[2], hDn[2];
   double somaUp[2], somaDn[2];
   ArrayInitialize(nAll, 0); ArrayInitialize(baseUp, 0);
   ArrayInitialize(nUp, 0);  ArrayInitialize(hUp, 0);
   ArrayInitialize(nDn, 0);  ArrayInitialize(hDn, 0);
   ArrayInitialize(somaUp, 0.0); ArrayInitialize(somaDn, 0.0);

   int    j1 = 0, j2 = 0;
   double atrPrev = 0.0;

   for(int i = 2; i < nb - 1; i++)
     {
      // ATR do TF maior usando somente barras anteriores (sem olhar o futuro)
      double tr = MathMax(rb[i - 1].high - rb[i - 1].low,
                          MathMax(MathAbs(rb[i - 1].high - rb[i - 2].close),
                                  MathAbs(rb[i - 1].low  - rb[i - 2].close)));
      atrPrev = (atrPrev == 0.0) ? tr : (atrPrev * 13.0 + tr) / 14.0;
      if(atrPrev <= 0.0) continue;

      datetime t1 = rb[i].time + (datetime)(segB * InpFrac1);
      datetime t2 = rb[i].time + (datetime)(segB * InpFrac2);

      while(j1 + 1 < ns && rs[j1 + 1].time <= t1) j1++;
      while(j2 + 1 < ns && rs[j2 + 1].time <= t2) j2++;

      bool   up   = (rb[i].close > rb[i].open);
      double fim  = rb[i].close;

      for(int f = 0; f < 2; f++)
        {
         int j = (f == 0 ? j1 : j2);
         if(rs[j].time < rb[i].time) continue;          // sem candle do menor nessa janela

         double em = (rs[j].close - rb[i].open) / atrPrev;
         nAll[f]++;
         if(up) baseUp[f]++;

         if(MathAbs(em) < InpLimiarATR) continue;

         if(em > 0.0)
           {
            nUp[f]++;
            if(up) hUp[f]++;
            somaUp[f] += (fim - rs[j].close);
           }
         else
           {
            nDn[f]++;
            if(!up) hDn[f]++;
            somaDn[f] += (rs[j].close - fim);
           }
        }
     }

   for(int f = 0; f < 2; f++)
     {
      if(nAll[f] < 50) continue;
      double frac  = (f == 0 ? InpFrac1 : InpFrac2);
      double base  = 100.0 * baseUp[f] / nAll[f];
      double pUp   = (nUp[f] > 0 ? 100.0 * hUp[f] / nUp[f] : 0.0);
      double pDn   = (nDn[f] > 0 ? 100.0 * hDn[f] / nDn[f] : 0.0);
      double eUp   = pUp - base;
      double eDn   = pDn - (100.0 - base);
      double mUp   = (nUp[f] > 0 ? somaUp[f] / nUp[f] / _Point : 0.0);
      double mDn   = (nDn[f] > 0 ? somaDn[f] / nDn[f] / _Point : 0.0);

      PrintFormat("QINT %-9s f=%.2f | n=%5d base %4.1f%% | cedo ALTA n=%4d acerto %4.1f%% (%+5.1f) resta %+5.0f pts | cedo BAIXA n=%4d acerto %4.1f%% (%+5.1f) resta %+5.0f pts",
                  par, frac, nAll[f], base,
                  nUp[f], pUp, eUp, mUp,
                  nDn[f], pDn, eDn, mDn);
     }
  }

//+------------------------------------------------------------------+
void OnStart()
  {
   string pares[];
   int nP = StringSplit(InpPares, ';', pares);
   if(nP <= 0) { Print("QINT: informe os pares."); return; }

   PrintFormat("QINT %s | barras do maior=%d | limiar %.2f ATR | 'resta' = media de pontos que ainda percorre depois do inicio",
               _Symbol, InpBarrasMaior, InpLimiarATR);

   for(int i = 0; i < nP; i++)
     {
      string p = pares[i];
      StringTrimLeft(p); StringTrimRight(p);
      if(p != "") TestaPar(p);
     }

   Print("QINT leitura: edge perto de 0 = o menor nao antecipa o fechamento do maior. 'resta' mostra se ainda ha espaco depois do movimento inicial.");
  }
//+------------------------------------------------------------------+
