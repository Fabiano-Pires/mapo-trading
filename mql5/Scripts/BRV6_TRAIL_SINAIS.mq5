//+------------------------------------------------------------------+
//|                                          BRV6_TRAIL_SINAIS.mq5   |
//|  Calibrador de trailing v3 - usa os SINAIS REAIS do indicador.    |
//|                                                                  |
//|  Diferenca das versoes anteriores:                               |
//|   - v1/v2 usavam pernas de ZigZag. Perna de ZigZag e, por         |
//|     construcao, um trecho favoravel: toda "entrada" e perfeita.   |
//|     Com entrada perfeita, qualquer trailing perde para segurar    |
//|     ate o topo, e a grade sempre escolhe o maior dist. Resultado  |
//|     degenerado, sem utilidade pratica.                            |
//|   - v3 usa a MESMA regra de sinal do indicador (Heiken Ashi +     |
//|     HMA + UT Bot), entra na abertura da barra seguinte ao sinal,  |
//|     e sai SOMENTE por stop/trailing (ou sinal oposto, opcional).  |
//|     Aqui aparecem as entradas ruins, e o trailing tem o que       |
//|     realmente faz: cortar prejuizo e segurar o que anda.          |
//|                                                                  |
//|  Metrica: pontos por operacao (nao total), com walk-forward.      |
//|  AVISO: historico. Nao e previsao, nao e promessa de lucro.       |
//+------------------------------------------------------------------+
#property script_show_inputs
#property strict

input int    InpBars       = 20000; // Barras analisadas
input double InpUtKey      = 3.0;   // UT Bot: multiplicador do ATR (igual ao indicador)
input int    InpHmaPeriodo = 31;    // HMA (igual ao indicador)
input int    InpAtrPeriodo = 14;    // ATR (igual ao indicador)
input bool   InpSinalHA    = true;  // Sinal pelo Heiken Ashi (igual ao indicador)

input double InpCustoOper  = 30;    // Custo por operacao (spread+comissao, pontos)
input bool   InpSairOposto = true;  // Fecha tambem no sinal contrario
input double InpSplitPct   = 0.60;  // Fracao usada para CALIBRAR

input int    InpStartMin   = 20;    // Grade START: minimo (pontos)
input int    InpStartMax   = 300;   // Grade START: maximo
input int    InpStartInc   = 20;    // Grade START: incremento
input int    InpDistMin    = 20;    // Grade DIST: minimo
input int    InpDistMax    = 400;   // Grade DIST: maximo
input int    InpDistInc    = 20;    // Grade DIST: incremento
input int    InpStepMin    = 10;    // Grade STEP: minimo
input int    InpStepMax    = 100;   // Grade STEP: maximo
input int    InpStepInc    = 10;    // Grade STEP: incremento

input int    InpTopN       = 12;    // Quantas combinacoes listar

//+------------------------------------------------------------------+
struct SimRes
  {
   double tot;        // pontos liquidos somados
   int    n;          // operacoes fechadas
   int    wins;
   double somaWin;
   double somaLoss;
   double pior;
   double melhor;
   double mdd;        // maior queda da curva acumulada (pontos)
   int    fimDados;   // operacoes encerradas so porque os dados acabaram
  };

//+------------------------------------------------------------------+
double WmaArr(const double &src[], const int i, const int len)
  {
   if(len <= 0 || i < len - 1) return (i >= 0 ? src[i] : 0.0);
   double s = 0.0, w = 0.0;
   for(int k = 0; k < len; k++)
     {
      double ww = (double)(len - k);
      s += src[i - k] * ww;
      w += ww;
     }
   if(w <= 0.0) return src[i];
   return s / w;
  }

//+------------------------------------------------------------------+
//| Simula as entradas reais de 'i0' a 'i1' (indices de barra).       |
//| Entrada = abertura da barra seguinte ao sinal.                    |
//+------------------------------------------------------------------+
void SimulaSinais(const double &op[], const double &hi[], const double &lo[], const double &cl[],
                  const bool &sigBuy[], const bool &sigSell[],
                  const int i0, const int i1,
                  const double startPts, const double distPts, const double stepPts,
                  const bool sairOposto, const double custo, SimRes &R)
  {
   R.tot = 0.0; R.n = 0; R.wins = 0;
   R.somaWin = 0.0; R.somaLoss = 0.0;
   R.pior = 0.0; R.melhor = 0.0; R.mdd = 0.0; R.fimDados = 0;

   double sPts = startPts * _Point;
   double dPts = distPts  * _Point;
   double tPts = stepPts  * _Point;

   int    pos = 0;          // 0 = fora, +1 comprado, -1 vendido
   double entrada = 0.0, sl = 0.0, ext = 0.0;

   double eq = 0.0, pico = 0.0;

   for(int i = i0; i < i1; i++)
     {
      // ---- 1) gerencia posicao aberta (dentro da barra i) ----------
      if(pos != 0)
        {
         double saidaPrc = 0.0;
         bool   fechou   = false;

          if(pos > 0)
            {
             // 1) primeiro o stop que JA existia (nao enxerga a maxima desta barra)
             if(lo[i] <= sl) { saidaPrc = sl; fechou = true; }
             // 2) so depois o trailing sobe com a maxima desta barra
             if(!fechou)
               {
                if(hi[i] > ext) ext = hi[i];
                if((ext - entrada) >= sPts)
                  {
                   double cand = ext - dPts;
                   if(cand > sl + tPts) sl = cand;
                  }
               }
            }
          else
            {
             if(hi[i] >= sl) { saidaPrc = sl; fechou = true; }
             if(!fechou)
               {
                if(lo[i] < ext) ext = lo[i];
                if((entrada - ext) >= sPts)
                  {
                   double cand = ext + dPts;
                   if(cand < sl - tPts) sl = cand;
                  }
               }
            }

         // sinal contrario fecha na abertura desta barra
         if(!fechou && sairOposto && i > i0)
           {
            if((pos > 0 && sigSell[i - 1]) || (pos < 0 && sigBuy[i - 1]))
              { saidaPrc = op[i]; fechou = true; }
           }

         if(fechou)
           {
            double pts = (pos > 0 ? (saidaPrc - entrada) : (entrada - saidaPrc)) / _Point - custo;
            R.tot += pts;
            R.n++;
            if(pts > 0.0) { R.wins++; R.somaWin += pts; }
            else          {          R.somaLoss += pts; }
            if(pts < R.pior)   R.pior   = pts;
            if(pts > R.melhor) R.melhor = pts;
            eq += pts;
            if(eq > pico) pico = eq;
            double dd = pico - eq;
            if(dd > R.mdd) R.mdd = dd;
            pos = 0;
           }
        }

      // ---- 2) abre se estiver fora e houver sinal na barra anterior -
      if(pos == 0 && i > i0)
        {
         if(sigBuy[i - 1])
           {
            pos = 1; entrada = op[i];
            sl = entrada - dPts; ext = entrada;
           }
         else if(sigSell[i - 1])
           {
            pos = -1; entrada = op[i];
            sl = entrada + dPts; ext = entrada;
           }
        }
     }

   // ---- 3) posicao ainda aberta: fecha no ultimo preco disponivel ----
   if(pos != 0)
     {
      double saidaPrc = cl[i1 - 1];
      double pts = (pos > 0 ? (saidaPrc - entrada) : (entrada - saidaPrc)) / _Point - custo;
      R.tot += pts;
      R.n++;
      R.fimDados++;
      if(pts > 0.0) { R.wins++; R.somaWin += pts; }
      else          {          R.somaLoss += pts; }
      if(pts < R.pior)   R.pior   = pts;
      if(pts > R.melhor) R.melhor = pts;
      eq += pts;
      if(eq > pico) pico = eq;
      double dd = pico - eq;
      if(dd > R.mdd) R.mdd = dd;
     }
  }

//+------------------------------------------------------------------+
void OnStart()
  {
   int n = MathMin(Bars(_Symbol, _Period), InpBars);
   if(n < 1000) { Print("CALIBRA3: historico insuficiente."); return; }

   MqlRates r[];
   if(CopyRates(_Symbol, _Period, 0, n, r) <= 0)
     { Print("CALIBRA3: CopyRates falhou."); return; }
   ArraySetAsSeries(r, false);

   double op[], hi[], lo[], cl[], haO[], haC[], atr[], tr[], diff[], hma[];
   ArrayResize(op, n); ArrayResize(hi, n); ArrayResize(lo, n); ArrayResize(cl, n);
   ArrayResize(haO, n); ArrayResize(haC, n); ArrayResize(atr, n); ArrayResize(tr, n);
   ArrayResize(diff, n); ArrayResize(hma, n);

   for(int i = 0; i < n; i++)
     {
      op[i] = r[i].open; hi[i] = r[i].high; lo[i] = r[i].low; cl[i] = r[i].close;
     }

   int ap = MathMax(1, InpAtrPeriodo);
   for(int i = 0; i < n; i++)
     {
      haO[i] = (i == 0) ? (op[i] + cl[i]) / 2.0 : (haO[i - 1] + haC[i - 1]) / 2.0;
      haC[i] = (op[i] + hi[i] + lo[i] + cl[i]) / 4.0;

      double t = (i == 0) ? (hi[i] - lo[i])
                 : MathMax(hi[i] - lo[i],
                           MathMax(MathAbs(hi[i] - cl[i - 1]), MathAbs(lo[i] - cl[i - 1])));
      atr[i] = (i == 0) ? t : (atr[i - 1] * (ap - 1) + t) / ap;

      int half = MathMax(1, InpHmaPeriodo / 2);
      diff[i] = (i < InpHmaPeriodo) ? cl[i]
                : 2.0 * WmaArr(cl, i, half) - WmaArr(cl, i, InpHmaPeriodo);
     }

   int sqn = (int)MathMax(1, MathRound(MathSqrt((double)InpHmaPeriodo)));
   int ini = InpHmaPeriodo + sqn + 2;
   for(int i = 0; i < n; i++)
      hma[i] = (i < ini) ? diff[i] : WmaArr(diff, i, sqn);

   // ---------------- UT Bot (identico ao indicador) -----------------
   double trail[];
   ArrayResize(trail, n);
   for(int i = 0; i < n; i++)
     {
      double src   = InpSinalHA ? haC[i] : cl[i];
      double nLoss = InpUtKey * atr[i];
      if(i == 0) trail[i] = src - nLoss;
      else
        {
         double tp = trail[i - 1];
         if(src > tp) trail[i] = MathMax(tp, src - nLoss);
         else         trail[i] = MathMin(tp, src + nLoss);
        }
     }

   bool sigBuy[], sigSell[];
   ArrayResize(sigBuy, n); ArrayResize(sigSell, n);
   ArrayInitialize(sigBuy, false); ArrayInitialize(sigSell, false);

   int nSinais = 0;
   for(int i = ini; i < n; i++)
     {
      double s0 = InpSinalHA ? haC[i] : cl[i];
      double s1 = InpSinalHA ? haC[i - 1] : cl[i - 1];
      bool hmaUp = (hma[i] > hma[i - 1]);
      if(s1 < trail[i - 1] && s0 > trail[i] && hmaUp)          { sigBuy[i]  = true; nSinais++; }
      else if(s1 > trail[i - 1] && s0 < trail[i] && !hmaUp)    { sigSell[i] = true; nSinais++; }
     }

   if(nSinais < 20)
     { PrintFormat("CALIBRA3: poucos sinais (%d). Aumente InpBars.", nSinais); return; }

   int iSplit = (int)MathRound(n * InpSplitPct);
   iSplit = (int)MathMax(ini + 50, MathMin(iSplit, n - 50));

   PrintFormat("CALIBRA3 %s %s | barras=%d | sinais=%d | ATR atual=%.0f pts",
               _Symbol, EnumToString(_Period), n, nSinais, atr[n - 1] / _Point);
   PrintFormat("CALIBRA3 calibra: barras %d..%d | testa: barras %d..%d | custo por operacao=%.0f pts",
               ini, iSplit - 1, iSplit, n - 1, InpCustoOper);

   // ---------------- referencia: sem trailing (so stop fixo grande) --
   SimRes base;
   SimulaSinais(op, hi, lo, cl, sigBuy, sigSell, ini, iSplit,
                100000.0, 100000.0, 100000.0, true, InpCustoOper, base);
   SimRes baseOS;
   SimulaSinais(op, hi, lo, cl, sigBuy, sigSell, iSplit, n,
                100000.0, 100000.0, 100000.0, true, InpCustoOper, baseOS);
   PrintFormat("CALIBRA3 base (sem trailing, so sinal oposto): calibra %d op = %.0f pts (%.1f/op) | teste %d op = %.0f pts (%.1f/op)",
               base.n, base.tot, base.n > 0 ? base.tot / base.n : 0.0,
               baseOS.n, baseOS.tot, baseOS.n > 0 ? baseOS.tot / baseOS.n : 0.0);

   // ---------------- grade ------------------------------------------
   double gS[], gD[], gT[], gMed[];
   ArrayResize(gS, 0, 256); ArrayResize(gD, 0, 256);
   ArrayResize(gT, 0, 256); ArrayResize(gMed, 0, 256);

   int sInc = MathMax(1, InpStartInc);
   int dInc = MathMax(1, InpDistInc);
   int tInc = MathMax(1, InpStepInc);

   for(int st = InpStartMin; st <= InpStartMax; st += sInc)
      for(int di = InpDistMin; di <= InpDistMax; di += dInc)
         for(int sp = InpStepMin; sp <= InpStepMax; sp += tInc)
           {
            SimRes R;
            SimulaSinais(op, hi, lo, cl, sigBuy, sigSell, ini, iSplit,
                         st, di, sp, InpSairOposto, InpCustoOper, R);
            if(R.n < 10) continue;                       // amostra pequena: descarta
            double med = R.tot / (double)R.n;

            int sz = ArraySize(gS);
            ArrayResize(gS, sz + 1); ArrayResize(gD, sz + 1);
            ArrayResize(gT, sz + 1); ArrayResize(gMed, sz + 1);
            gS[sz] = (double)st; gD[sz] = (double)di; gT[sz] = (double)sp; gMed[sz] = med;
           }

   int nCand = ArraySize(gS);
   if(nCand <= 0) { Print("CALIBRA3: nenhuma combinacao com amostra minima."); return; }
   PrintFormat("CALIBRA3 combinacoes validas: %d", nCand);

   bool usada[];
   ArrayResize(usada, nCand);
   ArrayInitialize(usada, false);

   int topN = MathMin(InpTopN, nCand);

   Print("CALIBRA3 ---- ranking por pontos/operacao na CALIBRACAO (teste = fora da amostra) ----");
   Print("CALIBRA3   #  start  dist  step |  op  pts/op |  op  pts/op | pior   mdd | vence%");
   for(int t = 0; t < topN; t++)
     {
      int    best = -1;
      double val  = -1e18;
      for(int i = 0; i < nCand; i++)
        {
         if(usada[i]) continue;
         if(gMed[i] > val) { val = gMed[i]; best = i; }
        }
      if(best < 0) break;
      usada[best] = true;

      SimRes RIS;
      SimulaSinais(op, hi, lo, cl, sigBuy, sigSell, ini, iSplit,
                   gS[best], gD[best], gT[best], InpSairOposto, InpCustoOper, RIS);
      SimRes ROS;
      SimulaSinais(op, hi, lo, cl, sigBuy, sigSell, iSplit, n,
                   gS[best], gD[best], gT[best], InpSairOposto, InpCustoOper, ROS);

      PrintFormat("CALIBRA3 %3d %6.0f %5.0f %5.0f | %3d %7.1f | %3d %7.1f | %6.0f %6.0f | %3.0f%%",
                  t + 1, gS[best], gD[best], gT[best],
                  RIS.n, RIS.n > 0 ? RIS.tot / RIS.n : 0.0,
                  ROS.n, ROS.n > 0 ? ROS.tot / ROS.n : 0.0,
                  ROS.pior, ROS.mdd,
                  ROS.n > 0 ? 100.0 * ROS.wins / ROS.n : 0.0);
     }

   Print("CALIBRA3 leitura honesta:");
   Print("CALIBRA3  - vermelho aqui e 'pts/op' NEGATIVO: com esse custo, nesse periodo, o sinal nao paga o spread.");
   Print("CALIBRA3  - se o melhor da calibracao cair muito no teste, e sorte da amostra, nao qualidade.");
   Print("CALIBRA3  - dist/step maiores = deixa respirar (menos saida por ruido), mas devolve mais do topo.");
   Print("CALIBRA3  - nenhum numero destes autoriza operar sem teste no Strategy Tester.");

   // ---------------- CSV -------------------------------------------
   string fn = "CALIBRA3_TRAIL_" + _Symbol + "_" + EnumToString(_Period) + ".csv";
   int h = FileOpen(fn, FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(h != INVALID_HANDLE)
     {
      FileWrite(h, "start", "dist", "step",
                "op_calibra", "tot_calibra", "pts_op_calibra",
                "op_teste", "tot_teste", "pts_op_teste",
                "vence_teste_pct", "pior_teste", "mdd_teste");
      bool usada2[];
      ArrayResize(usada2, nCand);
      ArrayInitialize(usada2, false);
      for(int t = 0; t < topN; t++)
        {
         int best = -1; double val = -1e18;
         for(int i = 0; i < nCand; i++)
           {
            if(usada2[i]) continue;
            if(gMed[i] > val) { val = gMed[i]; best = i; }
           }
         if(best < 0) break;
         usada2[best] = true;

         SimRes RIS; SimulaSinais(op, hi, lo, cl, sigBuy, sigSell, ini, iSplit,
                                  gS[best], gD[best], gT[best], InpSairOposto, InpCustoOper, RIS);
         SimRes ROS; SimulaSinais(op, hi, lo, cl, sigBuy, sigSell, iSplit, n,
                                  gS[best], gD[best], gT[best], InpSairOposto, InpCustoOper, ROS);

         FileWrite(h,
                   DoubleToString(gS[best], 0), DoubleToString(gD[best], 0), DoubleToString(gT[best], 0),
                   IntegerToString(RIS.n), DoubleToString(RIS.tot, 0),
                   DoubleToString(RIS.n > 0 ? RIS.tot / RIS.n : 0.0, 1),
                   IntegerToString(ROS.n), DoubleToString(ROS.tot, 0),
                   DoubleToString(ROS.n > 0 ? ROS.tot / ROS.n : 0.0, 1),
                   DoubleToString(ROS.n > 0 ? 100.0 * ROS.wins / ROS.n : 0.0, 1),
                   DoubleToString(ROS.pior, 0), DoubleToString(ROS.mdd, 0));
        }
      FileClose(h);
      PrintFormat("CALIBRA3 CSV salvo em MQL5\\Files\\%s", fn);
     }
  }
//+------------------------------------------------------------------+
