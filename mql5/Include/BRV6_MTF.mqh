//+------------------------------------------------------------------+
//|                                                   BRV6_MTF.mqh   |
//|  Mede o comportamento HISTORICO do sinal UT Bot + filtro HMA      |
//|  em cada timeframe: alcance mediano (MFE) ate o sinal contrario    |
//|  e taxa de acerto de limiares em ATR.                             |
//|  NAO e previsao: sao estatisticas de amostras passadas.           |
//+------------------------------------------------------------------+
#ifndef BRV6_MTF_MQH
#define BRV6_MTF_MQH

struct BRV6MtfRes
  {
   bool     ok;          // calculo concluido (historico suficiente)
   int      dir;         // +1 ultimo sinal compra, -1 venda, 0 nenhum
   int      barsSince;   // barras desde o ultimo sinal
   double   medPts;      // alcance mediano (pontos) ate sinal contrario
   double   maePts;      // puxada adversa mediana (pontos) no caminho
   double   durBars;     // duracao mediana do trade (barras) ate o sinal contrario
   double   p1;          // % de amostras que alcancaram T1
   double   p2;          // % de amostras que alcancaram T2
   double   t1Pts;       // limiar T1 em pontos
   double   t2Pts;       // limiar T2 em pontos
   double   atrPts;      // ATR atual do TF em pontos
   int      samples;     // numero de sinais medidos
   double   barsToMfe;   // barras medianas do sinal ate o extremo favoravel
   double   pCorre3;     // % de sinais com 3 velas seguidas na direcao
   string   tfName;
  };

//--- WMA sobre array nao-serie (indice 0 = mais antigo)
double BRV6Wma(const double &a[], const int t, const int len)
  {
   int sz = ArraySize(a);
   if(len <= 0 || t < len - 1 || t >= sz) return (t >= 0 && t < sz) ? a[t] : 0.0;
   double s = 0.0, w = 0.0;
   for(int i = 0; i < len; i++)
     {
      double ww = (double)(len - i);
      s += a[t - i] * ww;
      w += ww;
     }
   return (w > 0.0) ? s / w : a[t];
  }

string BRV6TfName(const ENUM_TIMEFRAMES tf)
  {
   string s = EnumToString(tf);
   if(StringFind(s, "PERIOD_") == 0) s = StringSubstr(s, 7);
   return s;
  }

//--- calcula sinais do TF e estatistica de alcance
void BRV6Compute(const ENUM_TIMEFRAMES tf, const int bars, const int maxBars,
                 const double key, const int hmaPeriodo, const int atrPeriodo,
                 const double m1, const double m2,
                 BRV6MtfRes &res)
  {
   res.ok = false; res.dir = 0; res.barsSince = -1;
   res.medPts = 0.0; res.maePts = 0.0; res.durBars = 0.0; res.p1 = 0.0; res.p2 = 0.0;
   res.t1Pts = 0.0; res.t2Pts = 0.0; res.atrPts = 0.0;
   res.barsToMfe = 0.0; res.pCorre3 = 0.0;
   res.samples = 0; res.tfName = BRV6TfName(tf);

   int use = MathMax(160, bars);
   MqlRates r[];
   int n = CopyRates(_Symbol, tf, 0, use, r);
   if(n < 160) return;
   ArraySetAsSeries(r, false);

   double o[], h[], l[], c[], haO[], haC[], atr[], dif[], hma[], trl[];
   if(ArrayResize(o, n) < 0) return;
   ArrayResize(h, n);  ArrayResize(l, n);   ArrayResize(c, n);
   ArrayResize(haO, n); ArrayResize(haC, n); ArrayResize(atr, n);
   ArrayResize(dif, n); ArrayResize(hma, n); ArrayResize(trl, n);
   for(int i = 0; i < n; i++)
     {
      o[i] = r[i].open; h[i] = r[i].high; l[i] = r[i].low; c[i] = r[i].close;
     }

   int half = MathMax(1, (int)MathRound(hmaPeriodo / 2.0));
   int sqn  = MathMax(1, (int)MathRound(MathSqrt((double)hmaPeriodo)));
   int atrP = MathMax(1, atrPeriodo);

   //--- Heiken Ashi, ATR (Wilder), diferenca da Hull
   for(int i = 0; i < n; i++)
     {
      if(i == 0)
        {
         haO[i] = (o[i] + c[i]) / 2.0;
         haC[i] = (o[i] + h[i] + l[i] + c[i]) / 4.0;
        }
      else
        {
         haO[i] = (haO[i - 1] + haC[i - 1]) / 2.0;
         haC[i] = (o[i] + h[i] + l[i] + c[i]) / 4.0;
        }
      double trr = (i == 0) ? (h[i] - l[i])
                   : MathMax(h[i] - l[i], MathMax(MathAbs(h[i] - c[i - 1]), MathAbs(l[i] - c[i - 1])));
      atr[i] = (i == 0) ? trr : (atr[i - 1] * (atrP - 1) + trr) / atrP;
      dif[i] = 2.0 * BRV6Wma(c, i, half) - BRV6Wma(c, i, hmaPeriodo);
     }
   for(int i = 0; i < n; i++) hma[i] = BRV6Wma(dif, i, sqn);

   //--- sinais: UT Bot classico (catraca) + inclinacao da HMA
   int si[], sd[];
   int ns = 0;
   ArrayResize(si, 0); ArrayResize(sd, 0);
   for(int i = 0; i < n; i++)
     {
      double src   = haC[i];
      double nLoss = key * atr[i];
      if(i == 0) trl[i] = src - nLoss;
      else
        {
         if(src > trl[i - 1]) trl[i] = MathMax(trl[i - 1], src - nLoss);
         else                 trl[i] = MathMin(trl[i - 1], src + nLoss);
        }
      if(i <= 2) continue;
      bool hmaUp = (hma[i] > hma[i - 1]);
      int dir = 0;
      if(haC[i - 1] < trl[i - 1] && src > trl[i] && hmaUp)       dir = 1;
      else if(haC[i - 1] > trl[i - 1] && src < trl[i] && !hmaUp) dir = -1;
      if(dir != 0)
        {
         ArrayResize(si, ns + 1, 256);
         ArrayResize(sd, ns + 1, 256);
         si[ns] = i;
         sd[ns] = dir;
         ns++;
        }
     }

   res.atrPts = atr[n - 1] / _Point;
   res.t1Pts  = m1 * res.atrPts;
   res.t2Pts  = m2 * res.atrPts;
   res.ok     = true;

   if(ns < 1) return;
   res.dir       = sd[ns - 1];
   res.barsSince = (n - 1) - si[ns - 1];

   if(ns < 2) return;

   //--- MFE: maximo favoravel entre o sinal e o sinal contrario (ou o limite)
   double topo[], c3[];
   double mfe[], mae[], dur[];
   int cnt = 0;
   ArrayResize(mfe, 0); ArrayResize(mae, 0); ArrayResize(dur, 0);
   ArrayResize(topo, 0); ArrayResize(c3, 0);
   for(int k = 0; k < ns - 1; k++)                 // o ultimo sinal segue aberto
     {
      int idx = si[k];
      int dir = sd[k];
      int fim = MathMin(n - 1, idx + MathMax(5, maxBars));
      for(int t = k + 1; t < ns; t++)
         if(sd[t] != dir) { fim = MathMin(fim, si[t] - 1); break; }
      if(fim <= idx + 1) continue;
      int jTop = idx;
      double melhor = 0.0;
      double pior   = 0.0;
      for(int j = idx + 1; j <= fim; j++)
        {
         double ex  = (dir > 0) ? (h[j] - c[idx]) : (c[idx] - l[j]);
         double adv = (dir > 0) ? (c[idx] - l[j]) : (h[j] - c[idx]);
         if(ex > melhor) { melhor = ex; jTop = j; }
         if(adv > pior)  pior   = adv;
        }
      int ok3 = 0;
      if(fim >= idx + 3)
        {
         if(dir > 0) ok3 = (c[idx + 1] > c[idx] && c[idx + 2] > c[idx + 1] && c[idx + 3] > c[idx + 2]) ? 1 : 0;
         else        ok3 = (c[idx + 1] < c[idx] && c[idx + 2] < c[idx + 1] && c[idx + 3] < c[idx + 2]) ? 1 : 0;
        }
      ArrayResize(mfe, cnt + 1, 256);
      ArrayResize(mae, cnt + 1, 256);
      ArrayResize(dur, cnt + 1, 256);
      mfe[cnt] = melhor / _Point;
      mae[cnt] = pior / _Point;
      dur[cnt] = (double)(fim - idx);
      ArrayResize(topo, cnt + 1, 256);
      ArrayResize(c3, cnt + 1, 256);
      topo[cnt] = (double)(jTop - idx);
      c3[cnt]   = (double)ok3;
      cnt++;
     }

   res.samples = cnt;
   if(cnt < 1) return;

   int c1 = 0, c2 = 0;
   for(int k = 0; k < cnt; k++)
     {
      if(mfe[k] >= res.t1Pts) c1++;
      if(mfe[k] >= res.t2Pts) c2++;
     }
   ArraySort(mfe);                                  // ordem crescente
   res.medPts = mfe[cnt / 2];
   ArraySort(mae);
   res.maePts = mae[cnt / 2];
   ArraySort(dur);
   res.durBars = dur[cnt / 2];
   ArraySort(topo);
   res.barsToMfe = topo[cnt / 2];
   int n3 = 0;
   for(int k = 0; k < cnt; k++) if(c3[k] > 0.5) n3++;
   res.pCorre3 = 100.0 * (double)n3 / (double)cnt;
   res.p1 = 100.0 * (double)c1 / (double)cnt;
   res.p2 = 100.0 * (double)c2 / (double)cnt;
  }
#endif
