//+------------------------------------------------------------------+
//|                                        BRV6_ENTRADA_ESTUDO.mq5   |
//|                                                                  |
//|  Estuda ONDE entrar e QUANDO entrar, com o mesmo trailing:        |
//|   modo 0: entra na abertura da barra seguinte ao sinal           |
//|   modo 1: espera recuo de X pts (ordem limite) dentro de N barras |
//|   modo 2: entra 1 barra depois (confirma a direcao)              |
//|  E separa o resultado por faixa de horario do servidor.           |
//|                                                                  |
//|  Somente leitura: nao desenha e nao opera.                       |
//+------------------------------------------------------------------+
#property script_show_inputs
#property strict

input int    InpBars      = 20000;
input double InpUtKey     = 3.0;
input int    InpHma       = 31;
input int    InpAtr       = 14;
input double InpCusto     = 45;    // custo por operacao (pontos)
input int    InpStart     = 40;    // trailing: ativa
input int    InpDist      = 60;    // trailing: distancia
input int    InpStep      = 20;    // trailing: passo
input int    InpPullPts   = 100;   // recuo para o modo 1
input int    InpWaitBars  = 3;     // barras esperando o recuo
input bool   InpSairOposto = true; // fecha no sinal contrario

//+------------------------------------------------------------------+
double Wma(const double &a[], const int t, const int len)
  {
   if(t < len - 1 || t >= ArraySize(a)) return (t >= 0 && t < ArraySize(a)) ? a[t] : 0.0;
   double s = 0.0, w = 0.0;
   for(int i = 0; i < len; i++) { double ww = (double)(len - i); s += a[t - i] * ww; w += ww; }
   return (w > 0.0) ? s / w : a[t];
  }

//+------------------------------------------------------------------+
//| Simula uma entrada ja definida (barra e preco)                    |
//+------------------------------------------------------------------+
double SimulaTrade(const double &op[], const double &hi[], const double &lo[], const double &cl[],
                   const bool &sb[], const bool &ss[],
                   const int iEnt, const double entrada, const int dir,
                   const double sP, const double dP, const double tP,
                   const bool sairOposto)
  {
   double sl  = (dir > 0 ? entrada - dP : entrada + dP);
   double ext = entrada;
   double saida = 0.0;
   bool   fechou = false;
   int    n = ArraySize(op);

   for(int i = iEnt; i < n; i++)
     {
      if(i > iEnt)
        {
         if(dir > 0)
           {
            if(lo[i] <= sl) { saida = sl; fechou = true; }
            if(!fechou)
              {
               if(hi[i] > ext) ext = hi[i];
               if((ext - entrada) >= sP)
                 {
                  double cand = ext - dP;
                  if(cand > sl + tP) sl = cand;
                 }
              }
           }
         else
           {
            if(hi[i] >= sl) { saida = sl; fechou = true; }
            if(!fechou)
              {
               if(lo[i] < ext) ext = lo[i];
               if((entrada - ext) >= sP)
                 {
                  double cand = ext + dP;
                  if(cand < sl - tP) sl = cand;
                 }
              }
           }
        }

      if(!fechou && sairOposto && i > iEnt)
        {
         if((dir > 0 && ss[i - 1]) || (dir < 0 && sb[i - 1])) { saida = op[i]; fechou = true; }
        }

      if(fechou) break;
     }

   if(!fechou) saida = cl[n - 1];

   double pts = (dir > 0 ? (saida - entrada) : (entrada - saida)) / _Point - InpCusto;
   return pts;
  }

//+------------------------------------------------------------------+
int Faixa(const int hora)
  {
   if(hora < 8)  return 0;   // 00-07 servidor (Asia)
   if(hora < 14) return 1;   // 08-13 servidor (Londres)
   if(hora < 21) return 2;   // 14-20 servidor (NY)
   return 3;                 // 21-23 servidor (fecho/rolagem)
  }

string NomeFaixa(const int f)
  {
   if(f == 0) return "00-07";
   if(f == 1) return "08-13";
   if(f == 2) return "14-20";
   return "21-23";
  }

//+------------------------------------------------------------------+
void OnStart()
  {
   int n = MathMin(Bars(_Symbol, _Period), InpBars);
   if(n < 1000) { Print("ENTRADA: historico insuficiente."); return; }

   MqlRates r[];
   if(CopyRates(_Symbol, _Period, 0, n, r) <= 0) { Print("ENTRADA: CopyRates falhou."); return; }
   ArraySetAsSeries(r, false);

   double op[], hi[], lo[], cl[], haO[], haC[], atr[], dif[], hma[], trl[];
   ArrayResize(op, n); ArrayResize(hi, n); ArrayResize(lo, n); ArrayResize(cl, n);
   ArrayResize(haO, n); ArrayResize(haC, n); ArrayResize(atr, n);
   ArrayResize(dif, n); ArrayResize(hma, n); ArrayResize(trl, n);
   for(int i = 0; i < n; i++) { op[i] = r[i].open; hi[i] = r[i].high; lo[i] = r[i].low; cl[i] = r[i].close; }

   int half = MathMax(1, InpHma / 2);
   int sqn  = MathMax(1, (int)MathRound(MathSqrt((double)InpHma)));
   int ap   = MathMax(1, InpAtr);

   for(int i = 0; i < n; i++)
     {
      haO[i] = (i == 0) ? (op[i] + cl[i]) / 2.0 : (haO[i - 1] + haC[i - 1]) / 2.0;
      haC[i] = (op[i] + hi[i] + lo[i] + cl[i]) / 4.0;
      double t = (i == 0) ? (hi[i] - lo[i])
                 : MathMax(hi[i] - lo[i], MathMax(MathAbs(hi[i] - cl[i - 1]), MathAbs(lo[i] - cl[i - 1])));
      atr[i] = (i == 0) ? t : (atr[i - 1] * (ap - 1) + t) / ap;
      dif[i] = (i < InpHma) ? cl[i] : 2.0 * Wma(cl, i, half) - Wma(cl, i, InpHma);
     }
   for(int i = 0; i < n; i++) hma[i] = (i < InpHma + sqn) ? dif[i] : Wma(dif, i, sqn);

   bool sb[], ss[];
   ArrayResize(sb, n); ArrayResize(ss, n);
   ArrayInitialize(sb, false); ArrayInitialize(ss, false);

   int nSinal = 0;
   for(int i = 0; i < n; i++)
     {
      if(i == 0) trl[i] = haC[i] - InpUtKey * atr[i];
      else
        {
         if(haC[i] > trl[i - 1]) trl[i] = MathMax(trl[i - 1], haC[i] - InpUtKey * atr[i]);
         else                    trl[i] = MathMin(trl[i - 1], haC[i] + InpUtKey * atr[i]);
        }
      if(i <= InpHma + sqn + 2) continue;
      bool up = (hma[i] > hma[i - 1]);
      if(haC[i - 1] < trl[i - 1] && haC[i] > trl[i] && up)        { sb[i] = true; nSinal++; }
      else if(haC[i - 1] > trl[i - 1] && haC[i] < trl[i] && !up)  { ss[i] = true; nSinal++; }
     }

   PrintFormat("ENTRADA %s %s | barras=%d | sinais=%d | trail %d/%d/%d | custo %.0f pts | ATR=%.0f pts",
               _Symbol, EnumToString(_Period), n, nSinal, InpStart, InpDist, InpStep, InpCusto,
               atr[n - 1] / _Point);

   //---- acumuladores: [modo][faixa]
   double soma[3][4]; int cont[3][4]; int venc[3][4];
   ArrayInitialize(soma, 0.0); ArrayInitialize(cont, 0); ArrayInitialize(venc, 0);

   double sP = InpStart * _Point, dP = InpDist * _Point, tP = InpStep * _Point;

   for(int s = 0; s < n - 1; s++)
     {
      bool compra = sb[s];
      if(!compra && !ss[s]) continue;
      int  dir = compra ? 1 : -1;
      double sinalPreco = cl[s];

      //--- modo 0: abertura da barra seguinte
      int e0 = s + 1;
      if(e0 < n - 1)
        {
         double pts = SimulaTrade(op, hi, lo, cl, sb, ss, e0, op[e0], dir, sP, dP, tP, InpSairOposto);
         int f = Faixa((int)((r[e0].time / 3600) % 24));
         soma[0][f] += pts; cont[0][f]++; if(pts > 0.0) venc[0][f]++;
        }

      //--- modo 1: recuo de InpPullPts (ordem limite) em ate InpWaitBars
      double alvo = (dir > 0 ? sinalPreco - InpPullPts * _Point : sinalPreco + InpPullPts * _Point);
      for(int w = s + 1; w <= s + InpWaitBars && w < n - 1; w++)
        {
         bool tocou = (dir > 0 ? (lo[w] <= alvo) : (hi[w] >= alvo));
         if(!tocou) continue;
         double pts = SimulaTrade(op, hi, lo, cl, sb, ss, w, alvo, dir, sP, dP, tP, InpSairOposto);
         int f = Faixa((int)((r[w].time / 3600) % 24));
         soma[1][f] += pts; cont[1][f]++; if(pts > 0.0) venc[1][f]++;
         break;
        }

      //--- modo 2: entra uma barra depois (confirma)
      int e2 = s + 2;
      if(e2 < n - 1)
        {
         double pts = SimulaTrade(op, hi, lo, cl, sb, ss, e2, op[e2], dir, sP, dP, tP, InpSairOposto);
         int f = Faixa((int)((r[e2].time / 3600) % 24));
         soma[2][f] += pts; cont[2][f]++; if(pts > 0.0) venc[2][f]++;
        }
     }

   string nomes[3] = {"0 sinal   ", "1 recuo   ", "2 1 barra "};
   for(int m = 0; m < 3; m++)
     {
      double tot = 0.0; int cnt = 0, win = 0;
      for(int f = 0; f < 4; f++) { tot += soma[m][f]; cnt += cont[m][f]; win += venc[m][f]; }
      if(cnt <= 0) { PrintFormat("ENTRADA modo %s sem amostra", nomes[m]); continue; }
      PrintFormat("ENTRADA modo %s | n=%4d | %7.1f pts/op | acerto %4.1f%%", nomes[m], cnt, tot / cnt, 100.0 * win / cnt);
     }

   Print("ENTRADA ---- por faixa de horario do SERVIDOR (local = servidor - 5h) ----");
   for(int m = 0; m < 3; m++)
      for(int f = 0; f < 4; f++)
        {
         if(cont[m][f] < 10) continue;
         PrintFormat("ENTRADA %s faixa %s | n=%4d | %7.1f pts/op | acerto %4.1f%%",
                     nomes[m], NomeFaixa(f), cont[m][f], soma[m][f] / cont[m][f],
                     100.0 * venc[m][f] / cont[m][f]);
        }
   Print("ENTRADA: pts/op ja desconta o custo. Amostra passada; nao e previsao.");
  }
//+------------------------------------------------------------------+
