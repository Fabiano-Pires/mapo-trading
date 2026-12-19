//+------------------------------------------------------------------+
//|                                     BRV6_QUADRANTE_TESTE.mq5     |
//|                                                                  |
//|  Testa a hipotese: o timeframe MENOR antecipa o MAIOR?           |
//|                                                                  |
//|  Para cada par (menor:maior), e para cada barra do maior, mede:   |
//|   - direcao do menor nas ultimas N barras (antes da barra abrir)  |
//|   - direcao que a barra do maior efetivamente fez                 |
//|   - taxa de acerto do menor contra a taxa base (moeda jogada)     |
//|                                                                  |
//|  Se a taxa de acerto for igual a base, o quadrante nao antecipa. |
//|  Somente leitura: nao desenha e nao opera.                       |
//+------------------------------------------------------------------+
#property script_show_inputs
#property strict

input string InpPares    = "M1:M5;M5:M15;M5:H1;M15:H1;M15:H4;H1:H4;H4:D1"; // Pares menor:maior
input int    InpBarrasMaior = 1500;  // Barras do timeframe maior
input int    InpLookback    = 0;     // Barras do menor para medir direcao (0 = usa a proporcao)

//+------------------------------------------------------------------+
ENUM_TIMEFRAMES TfDe(const string t)
  {
   if(t == "M1")  return PERIOD_M1;
   if(t == "M2")  return PERIOD_M2;
   if(t == "M3")  return PERIOD_M3;
   if(t == "M4")  return PERIOD_M4;
   if(t == "M5")  return PERIOD_M5;
   if(t == "M6")  return PERIOD_M6;
   if(t == "M10") return PERIOD_M10;
   if(t == "M12") return PERIOD_M12;
   if(t == "M15") return PERIOD_M15;
   if(t == "M20") return PERIOD_M20;
   if(t == "M30") return PERIOD_M30;
   if(t == "H1")  return PERIOD_H1;
   if(t == "H2")  return PERIOD_H2;
   if(t == "H3")  return PERIOD_H3;
   if(t == "H4")  return PERIOD_H4;
   if(t == "H6")  return PERIOD_H6;
   if(t == "H8")  return PERIOD_H8;
   if(t == "H12") return PERIOD_H12;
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
     { PrintFormat("QUAD: par invalido '%s'", par); return; }

   string ts = lados[0], tb = lados[1];
   StringTrimLeft(ts); StringTrimRight(ts);
   StringTrimLeft(tb); StringTrimRight(tb);

   ENUM_TIMEFRAMES tfS = TfDe(ts);
   ENUM_TIMEFRAMES tfB = TfDe(tb);
   if(tfS == PERIOD_CURRENT || tfB == PERIOD_CURRENT)
     { PrintFormat("QUAD: timeframe invalido em '%s'", par); return; }

   int segS = PeriodSeconds(tfS);
   int segB = PeriodSeconds(tfB);
   if(segS <= 0 || segB <= 0 || segS >= segB)
     { PrintFormat("QUAD: '%s' nao e menor:maior", par); return; }

   int k = segB / segS;                       // quantas barras menores cabem em uma maior
   int L = (InpLookback > 1 ? InpLookback : k);
   if(L < 2) L = 2;

   //---- barras do maior
   MqlRates rb[];
   int nb = CopyRates(_Symbol, tfB, 0, InpBarrasMaior, rb);
   if(nb < 50) { PrintFormat("QUAD %s: barras do maior insuficientes (%d)", par, nb); return; }
   ArraySetAsSeries(rb, false);

   //---- barras do menor: precisa cobrir as barras do maior + lookback
   int precisa = MathMin(200000, (nb + 5) * k + L + 10);
   MqlRates rs[];
   int ns = CopyRates(_Symbol, tfS, 0, precisa, rs);
   if(ns < L + 10) { PrintFormat("QUAD %s: barras do menor insuficientes (%d)", par, ns); return; }
   ArraySetAsSeries(rs, false);

   int n = 0, baseAlta = 0;
   int nMenorAlta = 0, acertoAlta = 0;
   int nMenorBaixa = 0, acertoBaixa = 0;

   int j = 0;
   for(int i = 0; i < nb; i++)
     {
      // ultima barra do menor que fechou antes desta barra do maior abrir
      while(j + 1 < ns && rs[j + 1].time < rb[i].time) j++;
      if(rs[j].time >= rb[i].time) continue;
      if(j - L < 0) continue;

      double dirMenor = rs[j].close - rs[j - L].close;
      if(dirMenor == 0.0) continue;

      double corpoMaior = rb[i].close - rb[i].open;
      if(corpoMaior == 0.0) continue;

      n++;
      bool maiorAlta = (corpoMaior > 0.0);
      if(maiorAlta) baseAlta++;

      if(dirMenor > 0.0)
        {
         nMenorAlta++;
         if(maiorAlta) acertoAlta++;
        }
      else
        {
         nMenorBaixa++;
         if(!maiorAlta) acertoBaixa++;
        }
     }

   if(n < 30) { PrintFormat("QUAD %s: amostra pequena (%d)", par, n); return; }

   double base    = 100.0 * baseAlta / n;
   double pAlta   = (nMenorAlta > 0 ? 100.0 * acertoAlta  / nMenorAlta : 0.0);
   double pBaixa  = (nMenorBaixa > 0 ? 100.0 * acertoBaixa / nMenorBaixa : 0.0);
   double edgeA   = pAlta - base;
   double edgeB   = pBaixa - (100.0 - base);

   PrintFormat("QUAD %-9s | k=%2d L=%2d | n=%5d | base alta %4.1f%% | menor ALTA -> maior sobe %4.1f%% (%+5.1f) | menor BAIXA -> maior cai %4.1f%% (%+5.1f)",
               par, k, L, n, base, pAlta, edgeA, pBaixa, edgeB);
  }

//+------------------------------------------------------------------+
void OnStart()
  {
   string pares[];
   int nP = StringSplit(InpPares, ';', pares);
   if(nP <= 0) { Print("QUAD: informe os pares."); return; }

   PrintFormat("QUAD %s | barras do maior=%d | teste: o menor antecipa o maior?", _Symbol, InpBarrasMaior);

   for(int i = 0; i < nP; i++)
     {
      string p = pares[i];
      StringTrimLeft(p); StringTrimRight(p);
      if(p != "") TestaPar(p);
     }

   Print("QUAD leitura: 'edge' perto de 0 = o menor NAO antecipa o maior; so e sinal se passar de uns 5 pontos e com n grande.");
  }
//+------------------------------------------------------------------+
