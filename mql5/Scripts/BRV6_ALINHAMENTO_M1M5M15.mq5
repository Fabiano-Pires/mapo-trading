//+------------------------------------------------------------------+
//|                                        BRV6_ALINHAMENTO_M1M5M15.mq5|
//|  Mede: alinhar M1 + M5 + M15 melhora o resultado e a velocidade?  |
//|  SO MEDE. Nao envia ordem.                                       |
//|                                                                  |
//|  Base: M15 (barra fechada). Direcao de cada TF = preco x EMA.     |
//|  Classes: 2 = M1 e M5 concordam com M15 (tudo igual)              |
//|           1 = so um dos dois concorda                             |
//|           0 = M1 e M5 contra o M15                                |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026"
#property link      "https://www.mql5.com"
#property version   "1.00"
#property script_show_inputs
#property description "Mede se o alinhamento M1/M5/M15 melhora alcance, puxada e velocidade. Apenas mede."

input string InpSymbols          = "XAUUSD,XAGUSD,XNGUSD,XBRUSD,XTIUSD,EURUSD"; // Ativos (virgula)
input int    InpBarsM15          = 3000;   // Barras de M15 a analisar
input int    InpEma              = 21;     // EMA de direcao em cada TF
input int    InpHorizonte        = 16;     // Barras de M15 a frente (16 = 4 horas)
input double InpAlvoUSD          = 5.0;    // Alvo em dolares (para medir % que atinge)
input int    InpMinAmostra       = 25;     // Amostra minima por classe

//======================= UTIL =========================
int Dig(const string s)
{
   int d = (int)SymbolInfoInteger(s, SYMBOL_DIGITS);
   if(d <= 0) d = 2;
   return d;
}

double Pt(const string s)
{
   double p = SymbolInfoDouble(s, SYMBOL_POINT);
   if(p <= 0.0) p = MathPow(10.0, -Dig(s));
   return p;
}

//--- valor de 1 ponto para 0.01 lote (neste ativo)
double ValorPonto001(const string sym)
{
   double pt = Pt(sym);
   if(pt <= 0.0) return 0.0;
   double px = SymbolInfoDouble(sym, SYMBOL_ASK);
   double vmin = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
   if(vmin <= 0.0) vmin = 0.01;
   if(px <= 0.0) return 0.0;
   double lucro = 0.0;
   if(!OrderCalcProfit(ORDER_TYPE_BUY, sym, vmin, px, px + 100.0 * pt, lucro)) return 0.0;
   if(lucro <= 0.0) return 0.0;
   return lucro / 100.0;      // USD por ponto no lote minimo
}

void BuildEma(const double &src[], double &dst[], const int n, const int per)
{
   ArrayResize(dst, n);
   if(n <= 0) return;
   double alfa = 2.0 / (per + 1.0);
   dst[0] = src[0];
   for(int i = 1; i < n; i++) dst[i] = dst[i - 1] + alfa * (src[i] - dst[i - 1]);
}

void Zera(double &a[], double &b[], int &c[], double &d[])
{
   ArrayInitialize(a, 0.0);
   ArrayInitialize(b, 0.0);
   ArrayInitialize(c, 0);
   ArrayInitialize(d, 0.0);
}

//======================= MEDICAO =========================
void MedeAtivo(const string sym)
{
   SymbolSelect(sym, true);

   MqlRates r15[], r5[], r1[];
   int n15 = CopyRates(sym, PERIOD_M15, 0, InpBarsM15, r15);
   int n5  = CopyRates(sym, PERIOD_M5,  0, InpBarsM15 * 6, r5);
   int n1  = CopyRates(sym, PERIOD_M1,  0, InpBarsM15 * 20, r1);
   if(n15 < 200 || n5 < 200 || n1 < 200)
     {
      PrintFormat("ALINH %s: historico insuficiente (M15=%d M5=%d M1=%d)", sym, n15, n5, n1);
      return;
     }

   double c15[], c5[], c1[];
   ArrayResize(c15, n15); ArrayResize(c5, n5); ArrayResize(c1, n1);
   for(int i = 0; i < n15; i++) c15[i] = r15[i].close;
   for(int i = 0; i < n5;  i++) c5[i]  = r5[i].close;
   for(int i = 0; i < n1;  i++) c1[i]  = r1[i].close;

   double e15[], e5[], e1[];
   BuildEma(c15, e15, n15, InpEma);
   BuildEma(c5,  e5,  n5,  InpEma);
   BuildEma(c1,  e1,  n1,  InpEma);

   double vp = ValorPonto001(sym);
   if(vp <= 0.0) { PrintFormat("ALINH %s: nao consegui o valor do ponto.", sym); return; }
   double alvoPts = InpAlvoUSD / vp;
   double pt = Pt(sym);

   //--- acumuladores por classe (0,1,2)
   double somaMfe[3], somaMae[3], somaBarras[3];
   int    conta[3], atingiu[3];
   for(int k = 0; k < 3; k++) { somaMfe[k] = 0.0; somaMae[k] = 0.0; somaBarras[k] = 0.0; conta[k] = 0; atingiu[k] = 0; }

   int p5 = 0, p1 = 0;

   for(int i = 100; i < n15 - InpHorizonte - 1; i++)
     {
      datetime T = r15[i].time;

      //--- ponteiros avancam ate a ultima barra <= T
      while(p5 + 1 < n5 && r5[p5 + 1].time <= T) p5++;
      while(p1 + 1 < n1 && r1[p1 + 1].time <= T) p1++;
      if(r5[p5].time > T || r1[p1].time > T) continue;

      int d15 = (c15[i] > e15[i]) ? 1 : -1;
      int d5  = (c5[p5]  > e5[p5]) ? 1 : -1;
      int d1  = (c1[p1]  > e1[p1]) ? 1 : -1;

      int acordo = 0;
      if(d1 == d15) acordo++;
      if(d5 == d15) acordo++;

      //--- mede o futuro
      double preco = c15[i];
      double mfe = 0.0, mae = 0.0;
      int barraTopo = 0;
      for(int j = 1; j <= InpHorizonte; j++)
        {
         int k = i + j;
         double fav, adv;
         if(d15 > 0) { fav = r15[k].high - preco; adv = preco - r15[k].low; }
         else        { fav = preco - r15[k].low;  adv = r15[k].high - preco; }
         if(fav > mfe) { mfe = fav; barraTopo = j; }
         if(adv > mae) mae = adv;
        }

      double mfePts = mfe / pt;
      double maePts = mae / pt;

      conta[acordo]++;
      somaMfe[acordo]    += mfePts;
      somaMae[acordo]    += maePts;
      somaBarras[acordo] += (double)barraTopo;
      if(mfePts >= alvoPts) atingiu[acordo]++;
     }

   PrintFormat("ALINH %s | M15 barras=%d | EMA%d | horizonte=%d barras M15 | alvo %.2f USD = %.0f pts (lote min %.2f, %.4f USD/pt)",
               sym, n15, InpEma, InpHorizonte, InpAlvoUSD, alvoPts,
               SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN), vp);
   PrintFormat("ALINH %-8s %-22s %6s %8s %8s %8s %10s %8s",
               "ATIVO", "CLASSE", "n", "MFE", "MAE", "MFE/MAE", "barras", "atingiu");

   string nome[3];
   nome[0] = "0  M1 e M5 CONTRA";
   nome[1] = "1  so um concorda";
   nome[2] = "2  os tres IGUAIS";

   for(int k = 0; k < 3; k++)
     {
      if(conta[k] < InpMinAmostra)
        {
         PrintFormat("ALINH %-8s %-22s %6d  (amostra pequena)", sym, nome[k], conta[k]);
         continue;
        }
      double mfeM = somaMfe[k] / conta[k];
      double maeM = somaMae[k] / conta[k];
      double rat  = (maeM > 0.0) ? mfeM / maeM : 0.0;
      double bar  = somaBarras[k] / conta[k];
      double perc = 100.0 * atingiu[k] / conta[k];
      PrintFormat("ALINH %-8s %-22s %6d %8.0f %8.0f %8.2f %10.1f %7.1f%%",
                  sym, nome[k], conta[k], mfeM, maeM, rat, bar, perc);
     }
   Print("");
  }

//======================= MAIN =========================
void OnStart()
  {
   Print("=== ALINHAMENTO M1/M5/M15 === base M15, direcao = preco x EMA, sem look-ahead");
   string partes[];
   int n = StringSplit(InpSymbols, ',', partes);
   for(int i = 0; i < n; i++)
     {
      string s = partes[i];
      StringTrimLeft(s);
      StringTrimRight(s);
      if(s == "") continue;
      MedeAtivo(s);
     }
   Print("=== FIM. MFE = alcance medio a favor (pts). MAE = puxada media contra (pts). 'atingiu' = % que chegou ao alvo. ===");
  }
//+------------------------------------------------------------------+
