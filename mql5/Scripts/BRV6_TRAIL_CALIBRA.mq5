//+------------------------------------------------------------------+
//|                                        BRV6_TRAIL_CALIBRA.mq5    |
//|  Calibrador de trailing por MEDICAO (v2).                        |
//|                                                                  |
//|  Por que a v1 estava errada:                                     |
//|   (a) grade em pontos fixos -> o "melhor" era sempre o maior      |
//|       start/dist, porque com start grande o trailing nunca ativa  |
//|       e a perna era "segurada" ate o fim (ponto do futuro);       |
//|   (b) comparava trailing com "sair no fim da perna", que e       |
//|       look-ahead: nenhum trailing ganha de um alvo perfeito.      |
//|                                                                  |
//|  O que a v2 faz:                                                 |
//|   - grade em FRACAO DO ATR de cada perna (adaptativo, vale para   |
//|     qualquer ativo/timeframe);                                   |
//|   - mede por perna: pontos capturados, se o trailing ativou,      |
//|     e se venceu o "hold" daquela perna;                           |
//|   - WALK-FORWARD: calibra na 1a parte e testa na 2a parte;         |
//|   - so aceita combinacao que ATIVA o trailing em >= X% das pernas; |
//|   - relata mediana/pior/melhor por perna, nao so o total.          |
//|                                                                  |
//|  AVISO: resultado historico e dentro da amostra. Nao e previsao   |
//|  e nao e promessa de lucro. Um bom numero aqui NAO garante nada   |
//|  no futuro; serve apenas para descartar valores absurdos.         |
//+------------------------------------------------------------------+
#property script_show_inputs
#property strict

input int    InpBars        = 20000; // Barras analisadas
input double InpDevAtr      = 3.0;   // Tamanho minimo da perna (x ATR)
input int    InpAtrPer      = 14;    // Periodo do ATR

input double InpStartMin    = 0.15;  // Grade START: minimo (x ATR da perna)
input double InpStartMax    = 1.20;  // Grade START: maximo
input double InpStartInc    = 0.15;  // Grade START: incremento
input double InpDistMin     = 0.20;  // Grade DIST: minimo (x ATR da perna)
input double InpDistMax     = 2.00;  // Grade DIST: maximo
input double InpDistInc     = 0.20;  // Grade DIST: incremento
input double InpStepMin     = 0.05;  // Grade STEP: minimo (x ATR da perna)
input double InpStepMax     = 1.00;  // Grade STEP: maximo
input double InpStepInc     = 0.05;  // Grade STEP: incremento

input double InpCustoPerna  = 30;    // Custo por perna (spread+comissao, pontos)
input double InpSplitPct    = 0.60;  // Fracao das pernas usada para CALIBRAR
input double InpMinAtivacao = 0.50;  // Minimo de pernas com trailing ativado
input int    InpTopN        = 10;    // Quantas combinacoes listar

//+------------------------------------------------------------------+
//| Resultado da simulacao de UMA perna                              |
//+------------------------------------------------------------------+
struct LegSim
  {
   double cap;     // pontos capturados
   double fav;     // maxima excursao favoravel (pontos)
   bool   fired;   // o trailing chegou a ativar
   bool   ended;   // saiu no fim da perna (stop nunca foi tocado)
  };

//+------------------------------------------------------------------+
//| Simula uma posicao aberta em 'entrada', saindo SO por stop.       |
//| Stop inicial = dist; trailing ativa em start e segue a dist,      |
//| movendo em passos de step. Se o stop nunca for tocado, a posicao  |
//| sai no fim da perna (fimPreco) e isso e marcado em 'ended'.       |
//+------------------------------------------------------------------+
void Simula(const double &hi[], const double &lo[], const int a, const int b,
            const bool longa, const double entrada,
            const double startPts, const double distPts, const double stepPts,
            LegSim &o)
  {
   double s = startPts * _Point;
   double d = distPts  * _Point;
   double t = stepPts  * _Point;

   double sl  = longa ? entrada - d : entrada + d;
   double ext = entrada;
   double saidaPrc = 0.0;

   o.fired = false;
   o.ended = false;

   for(int j = a + 1; j <= b; j++)
     {
      if(longa)
        {
         if(hi[j] > ext) ext = hi[j];
         if(!o.fired && (ext - entrada) >= s) o.fired = true;
         if(o.fired)
           {
            double cand = ext - d;
            if(cand > sl + t) sl = cand;
           }
         if(lo[j] <= sl) { saidaPrc = sl; break; }
        }
      else
        {
         if(lo[j] < ext) ext = lo[j];
         if(!o.fired && (entrada - ext) >= s) o.fired = true;
         if(o.fired)
           {
            double cand = ext + d;
            if(cand < sl - t) sl = cand;
           }
         if(hi[j] >= sl) { saidaPrc = sl; break; }
        }
     }

   o.fav = longa ? (ext - entrada) / _Point : (entrada - ext) / _Point;

   if(saidaPrc == 0.0)
     {
      o.ended = true;
      saidaPrc = sl;  // saida real: nivel do trailing, nao o topo da perna
     }

   o.cap = longa ? (saidaPrc - entrada) / _Point : (entrada - saidaPrc) / _Point;
  }

//+------------------------------------------------------------------+
//| Avalia uma faixa de pernas para uma combinacao (start,dist,step)  |
//| em multiplos de ATR do inicio de cada perna.                      |
//+------------------------------------------------------------------+
void Avalia(const double &hi[], const double &lo[],
            const int &pivIdx[], const double &pivPrc[], const double &atr[],
            const int k0, const int k1,
            const double sA, const double dA, const double tA,
            double &totCap, double &totHold, double &fracAtiv, int &nEnd,
            int &nLegs, double &medCap, double &piorCap, double &melhorCap,
            double &fracVenceHold)
  {
   totCap = 0.0;
   totHold = 0.0;
   nEnd = 0;
   nLegs = 0;
   fracAtiv = 0.0;
   medCap = 0.0;
   piorCap = 0.0;
   melhorCap = 0.0;
   fracVenceHold = 0.0;

   if(k1 <= k0) return;

   double caps[];
   ArrayResize(caps, k1 - k0);

   int    ativou = 0;
   int    venceu = 0;
   int    m      = 0;

   for(int k = k0; k < k1; k++)
     {
      int    a     = pivIdx[k], b = pivIdx[k + 1];
      bool   longa = (pivPrc[k + 1] > pivPrc[k]);
      double avPts = atr[a] / _Point;          // ATR da perna, em pontos
      if(avPts <= 0.0) continue;

      LegSim L;
      Simula(hi, lo, a, b, longa, pivPrc[k],
             sA * avPts, dA * avPts, tA * avPts, L);

      L.cap   -= InpCustoPerna;
      totCap  += L.cap;
      caps[m++] = L.cap;
      if(L.fired) ativou++;
      if(L.ended) nEnd++;

      double hold = MathAbs(pivPrc[k + 1] - pivPrc[k]) / _Point;
      totHold += hold;
      if(L.cap > hold) venceu++;
     }

   if(m <= 0) return;
   nLegs = m;
   fracAtiv      = (double)ativou / (double)m;
   fracVenceHold = (double)venceu / (double)m;

   ArrayResize(caps, m);
   ArraySort(caps);
   piorCap   = caps[0];
   melhorCap = caps[m - 1];
   medCap    = caps[m / 2];
  }

//+------------------------------------------------------------------+
void OnStart()
  {
   int n = MathMin(Bars(_Symbol, _Period), InpBars);
   if(n < 500) { Print("CALIBRA: historico insuficiente."); return; }

   MqlRates r[];
   if(CopyRates(_Symbol, _Period, 0, n, r) <= 0)
     { Print("CALIBRA: CopyRates falhou."); return; }
   ArraySetAsSeries(r, false);

   double hi[], lo[], cl[], atr[];
   ArrayResize(hi, n); ArrayResize(lo, n); ArrayResize(cl, n); ArrayResize(atr, n);
   for(int i = 0; i < n; i++) { hi[i] = r[i].high; lo[i] = r[i].low; cl[i] = r[i].close; }

   int ap = MathMax(1, InpAtrPer);
   for(int i = 0; i < n; i++)
     {
      double tr = (i == 0) ? (hi[i] - lo[i])
                  : MathMax(hi[i] - lo[i],
                            MathMax(MathAbs(hi[i] - cl[i - 1]), MathAbs(lo[i] - cl[i - 1])));
      atr[i] = (i == 0) ? tr : (atr[i - 1] * (ap - 1) + tr) / ap;
     }

   // ---------------- ZigZag por desvio em ATR ------------------------
   int    pivIdx[];
   double pivPrc[];
   int    np = 0;
   ArrayResize(pivIdx, 0, 512); ArrayResize(pivPrc, 0, 512);

   double extHi = hi[0], extLo = lo[0];
   int    idxHi = 0, idxLo = 0;
   int    dir   = 0;
   for(int i = 1; i < n; i++)
     {
      double dev = InpDevAtr * atr[i];
      if(dev <= 0.0) continue;

      if(dir >= 0)
        {
         if(hi[i] > extHi) { extHi = hi[i]; idxHi = i; }
         if(dir == 0)
           {
            if(hi[i] - extLo >= dev) { dir = 1; extHi = hi[i]; idxHi = i; }
            else if(lo[i] < extLo)   { extLo = lo[i]; idxLo = i; }
           }
         else if(extHi - lo[i] >= dev)
           {
            ArrayResize(pivIdx, np + 1, 512); ArrayResize(pivPrc, np + 1, 512);
            pivIdx[np] = idxHi; pivPrc[np] = extHi; np++;
            dir = -1; extLo = lo[i]; idxLo = i;
           }
        }
      if(dir <= 0)
        {
         if(lo[i] < extLo) { extLo = lo[i]; idxLo = i; }
         if(dir == 0)
           {
            if(extHi - lo[i] >= dev) { dir = -1; extLo = lo[i]; idxLo = i; }
            else if(hi[i] > extHi)   { extHi = hi[i]; idxHi = i; }
           }
         else if(hi[i] - extLo >= dev)
           {
            ArrayResize(pivIdx, np + 1, 512); ArrayResize(pivPrc, np + 1, 512);
            pivIdx[np] = idxLo; pivPrc[np] = extLo; np++;
            dir = 1; extHi = hi[i]; idxHi = i;
           }
        }
     }

   if(np < 20)
     { PrintFormat("CALIBRA: poucos pivos (%d). Aumente InpBars ou reduza InpDevAtr.", np); return; }
   int legN = np - 1;

   // ---------------- recuos e ATR tipico das pernas -----------------
   double recuoPts[], pernaPts[], atrLegPts[];
   ArrayResize(recuoPts, legN);
   ArrayResize(pernaPts, legN);
   ArrayResize(atrLegPts, legN);

   for(int k = 0; k < legN; k++)
     {
      int  a = pivIdx[k], b = pivIdx[k + 1];
      bool longa = (pivPrc[k + 1] > pivPrc[k]);
      double ext = pivPrc[k];
      double pior = 0.0;
      for(int j = a + 1; j <= b; j++)
        {
         if(longa)
           {
            if(hi[j] > ext) ext = hi[j];
            double rec = ext - lo[j];
            if(rec > pior) pior = rec;
           }
         else
           {
            if(lo[j] < ext) ext = lo[j];
            double rec = hi[j] - ext;
            if(rec > pior) pior = rec;
           }
        }
      recuoPts[k]  = pior / _Point;
      pernaPts[k]  = MathAbs(pivPrc[k + 1] - pivPrc[k]) / _Point;
      atrLegPts[k] = (atr[a] > 0.0) ? atr[a] / _Point : atr[n - 1] / _Point;
     }

   double atrTmp[];
   ArrayResize(atrTmp, legN);
   ArrayCopy(atrTmp, atrLegPts);
   ArraySort(atrTmp);
   double atrMedPts = atrTmp[legN / 2];

   ArraySort(recuoPts);
   double p50 = recuoPts[legN * 50 / 100];
   double p70 = recuoPts[legN * 70 / 100];
   double p90 = recuoPts[MathMin(legN - 1, legN * 90 / 100)];

   PrintFormat("CALIBRA v2 %s %s | barras=%d | pernas=%d | ATR atual=%.0f pts | ATR mediano das pernas=%.0f pts",
               _Symbol, EnumToString(_Period), n, legN, atr[n - 1] / _Point, atrMedPts);
   PrintFormat("CALIBRA recuo das pernas (pts): p50=%.0f | p70=%.0f | p90=%.0f", p50, p70, p90);

   // ---------------- split walk-forward -----------------------------
   int kSplit = (int)MathRound(legN * InpSplitPct);
   kSplit = (int)MathMax(10, MathMin(kSplit, legN - 10));
   PrintFormat("CALIBRA pernas de calibracao=%d | pernas de teste=%d", kSplit, legN - kSplit);

   // ---------------- grade em multiplos de ATR ----------------------
   double gS[], gD[], gT[], gIS[], gISat[];
   ArrayResize(gS, 0, 256); ArrayResize(gD, 0, 256);
   ArrayResize(gT, 0, 256); ArrayResize(gIS, 0, 256); ArrayResize(gISat, 0, 256);

   double sInc = MathMax(0.01, InpStartInc);
   double dInc = MathMax(0.01, InpDistInc);
   double tInc = MathMax(0.01, InpStepInc);

   for(double sA = InpStartMin; sA <= InpStartMax + 1e-9; sA += sInc)
      for(double dA = InpDistMin; dA <= InpDistMax + 1e-9; dA += dInc)
         for(double tA = InpStepMin; tA <= InpStepMax + 1e-9; tA += tInc)
           {
            double cIS, hIS, atIS, medIS, piorIS, melIS, vIS;
            int    endIS, nIS;
            Avalia(hi, lo, pivIdx, pivPrc, atr, 0, kSplit, sA, dA, tA,
                   cIS, hIS, atIS, endIS, nIS, medIS, piorIS, melIS, vIS);

            if(nIS <= 0) continue;
            if(atIS < InpMinAtivacao) continue;      // descarta "trailing que nunca ativa"

            int sz = ArraySize(gIS);
            ArrayResize(gS, sz + 1); ArrayResize(gD, sz + 1);
            ArrayResize(gT, sz + 1); ArrayResize(gIS, sz + 1); ArrayResize(gISat, sz + 1);
            gS[sz] = sA; gD[sz] = dA; gT[sz] = tA; gIS[sz] = cIS; gISat[sz] = atIS;
           }

   int nCand = ArraySize(gIS);
   if(nCand <= 0)
     {
      PrintFormat("CALIBRA: nenhuma combinacao ativou >= %.0f%% das pernas. Baixe InpMinAtivacao.",
                  InpMinAtivacao * 100.0);
      return;
     }
   PrintFormat("CALIBRA combinacoes validas na calibracao: %d", nCand);

   // ---------------- selecao dos N melhores na CALIBRACAO ----------
   bool   usada[];
   ArrayResize(usada, nCand);
   ArrayInitialize(usada, false);

   int topN = MathMin(InpTopN, nCand);
   int ordem[];
   ArrayResize(ordem, topN);
   ArrayInitialize(ordem, -1);

   for(int t = 0; t < topN; t++)
     {
      int    best = -1;
      double val  = -1e18;
      for(int i = 0; i < nCand; i++)
        {
         if(usada[i]) continue;
         if(gIS[i] > val) { val = gIS[i]; best = i; }
        }
      if(best < 0) break;
      usada[best] = true;
      ordem[t] = best;
     }

   Print("CALIBRA ---- resultado: 1a parte CALIBRA / 2a parte TESTA (fora da amostra) ----");
   for(int t = 0; t < topN; t++)
     {
      int i = ordem[t];
      if(i < 0) break;

      double cIS, hIS, atIS, medIS, piorIS, melIS, vIS;
      int    endIS, nIS;
      Avalia(hi, lo, pivIdx, pivPrc, atr, 0, kSplit, gS[i], gD[i], gT[i],
             cIS, hIS, atIS, endIS, nIS, medIS, piorIS, melIS, vIS);

      double cOS, hOS, atOS, medOS, piorOS, melOS, vOS;
      int    endOS, nOS;
      Avalia(hi, lo, pivIdx, pivPrc, atr, kSplit, legN, gS[i], gD[i], gT[i],
             cOS, hOS, atOS, endOS, nOS, medOS, piorOS, melOS, vOS);

      PrintFormat("CALIBRA %2d) start=%.2f ATR  dist=%.2f ATR  step=%.2f ATR   (=%.0f / %.0f / %.0f pts no ATR tipico)",
                  t + 1, gS[i], gD[i], gT[i],
                  gS[i] * atrMedPts, gD[i] * atrMedPts, gT[i] * atrMedPts);
      PrintFormat("        calibra: %8.0f pts | ativou %3.0f%% | venceu o hold em %3.0f%% | sem tocar stop %3.0f%% | mediana %.0f",
                  cIS, atIS * 100.0, vIS * 100.0,
                  nIS > 0 ? 100.0 * endIS / nIS : 0.0, medIS);
      PrintFormat("        teste  : %8.0f pts | ativou %3.0f%% | venceu o hold em %3.0f%% | saiu no fim %3.0f%% | mediana %.0f | pior %.0f",
                  cOS, atOS * 100.0, vOS * 100.0,
                  nOS > 0 ? 100.0 * endOS / nOS : 0.0, medOS, piorOS);
     }

   // ---------------- referencia: hold ate o fim da perna ------------
   double holdIS = 0.0, holdOS = 0.0;
   for(int k = 0; k < legN; k++)
     {
      if(k < kSplit) holdIS += pernaPts[k];
      else           holdOS += pernaPts[k];
     }
   PrintFormat("CALIBRA referencia (hold ate o fim da perna = LOOK-AHEAD, NAO executavel): calibra=%.0f  teste=%.0f",
               holdIS, holdOS);
   Print("CALIBRA leitura: 'trailing' bom e o que mantem o total no TESTE perto do total na CALIBRACAO,");
   Print("CALIBRA e que ativa quase sempre. Numero alto na calibracao e baixo no teste = overfitting.");

   // ---------------- CSV -------------------------------------------
   string fn = "CALIBRA_TRAIL_" + _Symbol + "_" + EnumToString(_Period) + ".csv";
   int h = FileOpen(fn, FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(h != INVALID_HANDLE)
     {
      FileWrite(h, "start_atr", "dist_atr", "step_atr", "start_pts", "dist_pts", "step_pts",
                "cap_calibra", "ativ_calibra_pct", "venceu_hold_calibra_pct",
                "cap_teste", "ativ_teste_pct", "venceu_hold_teste_pct",
                "mediana_teste", "pior_teste");
      for(int t = 0; t < topN; t++)
        {
         int i = ordem[t];
         if(i < 0) break;

         double cIS, hIS, atIS, medIS, piorIS, melIS, vIS;
         int    endIS, nIS;
         Avalia(hi, lo, pivIdx, pivPrc, atr, 0, kSplit, gS[i], gD[i], gT[i],
                cIS, hIS, atIS, endIS, nIS, medIS, piorIS, melIS, vIS);

         double cOS, hOS, atOS, medOS, piorOS, melOS, vOS;
         int    endOS, nOS;
         Avalia(hi, lo, pivIdx, pivPrc, atr, kSplit, legN, gS[i], gD[i], gT[i],
                cOS, hOS, atOS, endOS, nOS, medOS, piorOS, melOS, vOS);

         FileWrite(h,
                   DoubleToString(gS[i], 2), DoubleToString(gD[i], 2), DoubleToString(gT[i], 2),
                   DoubleToString(gS[i] * atrMedPts, 0),
                   DoubleToString(gD[i] * atrMedPts, 0),
                   DoubleToString(gT[i] * atrMedPts, 0),
                   DoubleToString(cIS, 0), DoubleToString(atIS * 100.0, 1), DoubleToString(vIS * 100.0, 1),
                   DoubleToString(cOS, 0), DoubleToString(atOS * 100.0, 1), DoubleToString(vOS * 100.0, 1),
                   DoubleToString(medOS, 0), DoubleToString(piorOS, 0));
        }
      FileClose(h);
      PrintFormat("CALIBRA CSV salvo em MQL5\\Files\\%s", fn);
     }
  }
//+------------------------------------------------------------------+
