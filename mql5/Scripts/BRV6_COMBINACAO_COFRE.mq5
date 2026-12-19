//+------------------------------------------------------------------+
//|                                       BRV6_COMBINACAO_COFRE.mq5  |
//|   Le a "combinacao de cofre": preco x medias 20/50/200 em        |
//|   M1, M5, M15, H1, H4 e D1 (18 posicoes) e mede no passado       |
//|   o que aconteceu depois quando a combinacao era igual.          |
//|   NAO opera. Script de medicao.                                  |
//+------------------------------------------------------------------+
#property copyright "BRV6"
#property version   "1.00"
#property script_show_inputs

input string InpSymbols    = "XAUUSD,XAGUSD,XNGUSD,XBRUSD,XTIUSD,EURUSD,AUDJPY"; // ativos
input int    InpBarsM15    = 4000;   // barras M15 de historico
input int    InpMinAmostra = 20;     // amostra minima para levar a serio
input double InpAlvoPts    = 300.0;  // alvo em pontos (0 = sem corrida)
input int    InpHorizonte  = 8;      // barras M15 a frente (~2h)
input string InpComb18     = "";     // combinacao alvo de 18 posicoes (vazio = a atual)
input string InpComb200    = "";     // combinacao alvo so da MA200 (6 posicoes)

//+------------------------------------------------------------------+
//| Timeframe com suas medias                                        |
//+------------------------------------------------------------------+
class CTF
{
public:
   string          nome;
   ENUM_TIMEFRAMES tf;
   int             seg;
   int             n;
   int             ptr;
   MqlRates        r[];
   double          ma20[];
   double          ma50[];
   double          ma200[];

   bool Carrega(const string sym, const ENUM_TIMEFRAMES t, const string nm, const int barras)
   {
      nome = nm;
      tf   = t;
      seg  = PeriodSeconds(t);
      ptr  = 0;
      n    = CopyRates(sym, t, 0, barras, r);
      if(n <= 0)
         return false;
      CalcMedia(ma20,  20);
      CalcMedia(ma50,  50);
      CalcMedia(ma200, 200);
      return true;
   }

   void CalcMedia(double &dst[], const int per)
   {
      ArrayResize(dst, n);
      double soma = 0.0;
      for(int i = 0; i < n; i++)
      {
         soma += r[i].close;
         if(i >= per)
            soma -= r[i - per].close;
         dst[i] = (i + 1 >= per) ? soma / (double)per : EMPTY_VALUE;
      }
   }

   // ultima barra FECHADA com fechamento <= T (busca binaria, sem estado)
   int UltimoFechado(const datetime T)
   {
      int lo = 0, hi = n - 1, res = -1;
      while(lo <= hi)
      {
         int mid = (lo + hi) / 2;
         if(r[mid].time + seg <= T)
         {
            res = mid;
            lo  = mid + 1;
         }
         else
            hi = mid - 1;
      }
      return res;
   }
};

//+------------------------------------------------------------------+
//| Resultado agregado de um grupo de amostras                       |
//+------------------------------------------------------------------+
struct Res
{
   int    n;
   int    subiu;
   int    desceu;
   int    duplo;
   int    nada;
   double barSub;
   double barDes;
   double mfe;
   double mae;
   double ch15;
   int    ch15pos;
};

void Limpa(Res &r)
{
   r.n = 0; r.subiu = 0; r.desceu = 0; r.duplo = 0; r.nada = 0;
   r.barSub = 0.0; r.barDes = 0.0; r.mfe = 0.0; r.mae = 0.0;
   r.ch15 = 0.0; r.ch15pos = 0;
}

//+------------------------------------------------------------------+
string Rel(const double px, const double ma)
{
   if(ma == EMPTY_VALUE)
      return "?";
   if(px > ma)
      return "+";
   if(px < ma)
      return "-";
   return "=";
}

string Pct(const int a, const int n)
{
   if(n <= 0)
      return "--";
   return StringFormat("%.1f%%", 100.0 * (double)a / (double)n);
}

//+------------------------------------------------------------------+
//| Mapeia o ultimo candle fechado de cada TF ate o instante T       |
//+------------------------------------------------------------------+
bool Mapeia(CTF &tfs[], const datetime T, int &idx[])
{
   for(int k = 0; k < 6; k++)
   {
      if(k == 2)
         continue;
      idx[k] = tfs[k].UltimoFechado(T);
      if(idx[k] < 0)
         return false;
      if(tfs[k].ma200[idx[k]] == EMPTY_VALUE)
         return false;
   }
   return true;
}

string Sig18(CTF &tfs[], int &idx[])
{
   string s = "";
   for(int k = 0; k < 6; k++)
   {
      int j = idx[k];
      s += Rel(tfs[k].r[j].close, tfs[k].ma20[j]);
      s += Rel(tfs[k].r[j].close, tfs[k].ma50[j]);
      s += Rel(tfs[k].r[j].close, tfs[k].ma200[j]);
   }
   return s;
}

string Sig200(CTF &tfs[], int &idx[])
{
   string s = "";
   for(int k = 0; k < 6; k++)
      s += Rel(tfs[k].r[idx[k]].close, tfs[k].ma200[idx[k]]);
   return s;
}

//+------------------------------------------------------------------+
//| Corrida: chegou primeiro em +alvo ou em -alvo?                   |
//+------------------------------------------------------------------+
void Mede(CTF &t, const int i, const int H, const double alvoPts, const double ponto, Res &res)
{
   double entrada = t.r[i].close;
   double alvo    = alvoPts * ponto;
   double mfe = 0.0, mae = 0.0;
   int    ev = 0, barEv = 0;

   for(int j = 1; j <= H && (i + j) < t.n; j++)
   {
      double hi = t.r[i + j].high - entrada;
      double lo = entrada - t.r[i + j].low;
      if(hi > mfe) mfe = hi;
      if(lo > mae) mae = lo;
      if(ev == 0 && alvo > 0.0)
      {
         bool up = (hi >= alvo);
         bool dn = (lo >= alvo);
         if(up && dn)    { ev = 3; barEv = j; }
         else if(up)     { ev = 1; barEv = j; }
         else if(dn)     { ev = 2; barEv = j; }
      }
   }

   res.n++;
   res.mfe += (ponto > 0.0 ? mfe / ponto : 0.0);
   res.mae += (ponto > 0.0 ? mae / ponto : 0.0);
   if(ev == 1)      { res.subiu++;  res.barSub += barEv; }
   else if(ev == 2) { res.desceu++; res.barDes += barEv; }
   else if(ev == 3) { res.duplo++; }
   else             { res.nada++; }

   double c15 = (ponto > 0.0 ? (t.r[i + 1].close - entrada) / ponto : 0.0);
   res.ch15 += c15;
   if(c15 > 0.0)
      res.ch15pos++;
}

//+------------------------------------------------------------------+
void Relatorio(const string titulo, const Res &res, const string comb, const double alvoPts)
{
   if(res.n <= 0)
   {
      PrintFormat("  %-18s %-20s  n=0  -> nenhum caso no historico", titulo, comb);
      return;
   }
   PrintFormat("  %-18s %-20s  n=%d", titulo, comb, res.n);
   PrintFormat("     +%.0f pts primeiro : %d (%s)   media %.1f barras M15",
               alvoPts, res.subiu, Pct(res.subiu, res.n),
               (res.subiu > 0 ? res.barSub / res.subiu : 0.0));
   PrintFormat("     -%.0f pts primeiro : %d (%s)   media %.1f barras M15",
               alvoPts, res.desceu, Pct(res.desceu, res.n),
               (res.desceu > 0 ? res.barDes / res.desceu : 0.0));
   PrintFormat("     tocou os dois no mesmo candle: %d (%s)   nao tocou nenhum: %d (%s)",
               res.duplo, Pct(res.duplo, res.n), res.nada, Pct(res.nada, res.n));
   PrintFormat("     MFE medio %.0f pts   MAE medio %.0f pts   MFE/MAE %.2f",
               res.mfe / res.n, res.mae / res.n,
               (res.mae > 0.0 ? res.mfe / res.mae : 0.0));
   PrintFormat("     15 min depois: %+.0f pts em media, %s das vezes para cima",
               res.ch15 / res.n, Pct(res.ch15pos, res.n));
}

//+------------------------------------------------------------------+
void Analisa(const string sym)
{
   if(!SymbolSelect(sym, true))
   {
      PrintFormat("COFRE %s: simbolo indisponivel no terminal", sym);
      return;
   }
   double ponto = SymbolInfoDouble(sym, SYMBOL_POINT);
   int    dig   = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   if(ponto <= 0.0)
   {
      PrintFormat("COFRE %s: ponto invalido", sym);
      return;
   }

   CTF tfs[6];
   string          nm[6] = {"M1", "M5", "M15", "H1", "H4", "D1"};
   ENUM_TIMEFRAMES tt[6] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_H1, PERIOD_H4, PERIOD_D1};

   for(int k = 0; k < 6; k++)
   {
      int seg  = PeriodSeconds(tt[k]);
      int need = (int)MathCeil((double)InpBarsM15 * 900.0 / (double)seg) + 320;
      if(!tfs[k].Carrega(sym, tt[k], nm[k], need))
      {
         PrintFormat("COFRE %-8s: sem historico em %s -> ativo ignorado", sym, nm[k]);
         return;
      }
   }

   int n15  = tfs[2].n;
   int icur = n15 - 2;
   if(icur < 300)
   {
      PrintFormat("COFRE %-8s: historico M15 curto (%d barras) -> ignorado", sym, n15);
      return;
   }

   int H = MathMax(1, InpHorizonte);

   // ---------- combinacao atual (ultima M15 fechada) ----------
   int ic[6];
   for(int k = 0; k < 6; k++)
      ic[k] = (k == 2 ? icur : -1);
   datetime Tcur = tfs[2].r[icur].time + 900;
   if(!Mapeia(tfs, Tcur, ic) || tfs[2].ma200[icur] == EMPTY_VALUE)
   {
      PrintFormat("COFRE %-8s: sem medias completas na ultima M15 -> ignorado", sym);
      return;
   }

   string s18cur  = Sig18(tfs, ic);
   string s200cur = Sig200(tfs, ic);

   PrintFormat("=== COFRE %s   (M15 fechada em %s) ===",
               sym, TimeToString(tfs[2].r[icur].time, TIME_DATE | TIME_MINUTES));
   PrintFormat("TF    %*s        MA20       MA50      MA200   20 50 200   rompimento",
               dig + 4, "preco");
   for(int k = 0; k < 6; k++)
   {
      int j = ic[k];
      double px = tfs[k].r[j].close;
      string romp = "";
      if(j > 0)
      {
         double p0 = tfs[k].r[j - 1].close;
         double p1 = px;
         double m0[3] = {tfs[k].ma20[j - 1], tfs[k].ma50[j - 1], tfs[k].ma200[j - 1]};
         double m1[3] = {tfs[k].ma20[j],     tfs[k].ma50[j],     tfs[k].ma200[j]};
         string tag[3] = {"20", "50", "200"};
         for(int q = 0; q < 3; q++)
         {
            if(m0[q] == EMPTY_VALUE || m1[q] == EMPTY_VALUE)
               continue;
            if(p0 <= m0[q] && p1 > m1[q])
               romp += "rompe " + tag[q] + " p/cima  ";
            if(p0 >= m0[q] && p1 < m1[q])
               romp += "rompe " + tag[q] + " p/baixo  ";
         }
      }
      if(romp == "")
         romp = "sem rompimento nesta barra";

      PrintFormat("%-4s %12.*f %10.*f %10.*f %10.*f   %s %s %s   %s",
                  nm[k], dig, px,
                  dig, tfs[k].ma20[j], dig, tfs[k].ma50[j], dig, tfs[k].ma200[j],
                  Rel(px, tfs[k].ma20[j]), Rel(px, tfs[k].ma50[j]), Rel(px, tfs[k].ma200[j]),
                  romp);
   }
   PrintFormat("COFRE 18  : %s", s18cur);
   PrintFormat("COFRE MA200: %s", s200cur);
   int cima = 0;
   for(int k = 0; k < 6; k++)
      if(StringSubstr(s200cur, k, 1) == "+")
         cima++;
   PrintFormat("CONSENSO MA200: %d de 6 para cima  (%d para baixo)", cima, 6 - cima);
   PrintFormat("Alvo de %.0f pts = %.5f de preco", InpAlvoPts, InpAlvoPts * ponto);

   // ---------- historico ----------
   int primeiro = MathMax(260, n15 - 1 - InpBarsM15);
   int ultimo   = n15 - 2 - H;
   if(ultimo - primeiro < InpMinAmostra)
   {
      PrintFormat("COFRE %-8s: historico insuficiente para medir", sym);
      return;
   }

   int nsamp = ultimo - primeiro + 1;
   string s18[], s200[];
   int    ib[];
   ArrayResize(s18, nsamp);
   ArrayResize(s200, nsamp);
   ArrayResize(ib, nsamp);
   int cnt = 0;
   int idx[6];

   for(int i = primeiro; i <= ultimo; i++)
   {
      datetime T = tfs[2].r[i].time + 900;
      idx[2] = i;
      if(!Mapeia(tfs, T, idx))
         continue;
      if(tfs[2].ma200[i] == EMPTY_VALUE)
         continue;
      s18[cnt]  = Sig18(tfs, idx);
      s200[cnt] = Sig200(tfs, idx);
      ib[cnt]   = i;
      cnt++;
   }
   if(cnt <= 0)
   {
      PrintFormat("COFRE %-8s: nenhuma amostra valida", sym);
      return;
   }

   // ---------- qual combinacao procurar ----------
   string alvo18 = "", alvo200 = "";
   if(StringLen(InpComb18) >= 18)
   {
      alvo18 = StringSubstr(InpComb18, 0, 18);
      for(int k = 0; k < 6; k++)
         alvo200 += StringSubstr(InpComb18, k * 3 + 2, 1);
   }
   else if(StringLen(InpComb200) >= 6)
      alvo200 = StringSubstr(InpComb200, 0, 6);
   else
   {
      alvo18  = s18cur;
      alvo200 = s200cur;
   }

   PrintFormat("--- O QUE ACONTECEU DEPOIS (%d barras M15 de %s a %s) ---",
               cnt,
               TimeToString(tfs[2].r[ib[0]].time, TIME_DATE | TIME_MINUTES),
               TimeToString(tfs[2].r[ib[cnt - 1]].time, TIME_DATE | TIME_MINUTES));

   // grupo 1: combinacao completa de 18 posicoes
   if(alvo18 != "")
   {
      Res r1;
      Limpa(r1);
      for(int m = 0; m < cnt; m++)
         if(s18[m] == alvo18)
            Mede(tfs[2], ib[m], H, InpAlvoPts, ponto, r1);
      Relatorio("COFRE 18 IGUAL", r1, alvo18, InpAlvoPts);
      if(r1.n < InpMinAmostra)
         PrintFormat("     AVISO: n=%d abaixo do minimo (%d) -> nao serve como estatistica",
                     r1.n, InpMinAmostra);
   }

   // grupo 2: combinacao das MA200 (6 posicoes)
   {
      Res r2;
      Limpa(r2);
      for(int m = 0; m < cnt; m++)
         if(s200[m] == alvo200)
            Mede(tfs[2], ib[m], H, InpAlvoPts, ponto, r2);
      Relatorio("SO MA200 IGUAL", r2, alvo200, InpAlvoPts);
      if(r2.n < InpMinAmostra)
         PrintFormat("     AVISO: n=%d abaixo do minimo (%d)", r2.n, InpMinAmostra);
   }

   // grupo 3: consenso (quantos dos 6 TFs estao acima da MA200)
   {
      int alvoCima = 0;
      for(int k = 0; k < 6; k++)
         if(StringSubstr(alvo200, k, 1) == "+")
            alvoCima++;
      Res r3;
      Limpa(r3);
      int hist[7];
      ArrayInitialize(hist, 0);
      for(int m = 0; m < cnt; m++)
      {
         int cima2 = 0;
         for(int k = 0; k < 6; k++)
            if(StringSubstr(s200[m], k, 1) == "+")
               cima2++;
         hist[cima2]++;
         if(cima2 == alvoCima)
            Mede(tfs[2], ib[m], H, InpAlvoPts, ponto, r3);
      }
      PrintFormat("     distribuicao do consenso 0..6: %d %d %d %d %d %d %d",
                  hist[0], hist[1], hist[2], hist[3], hist[4], hist[5], hist[6]);
      Relatorio("MESMO CONSENSO", r3, StringFormat("%d de 6 acima", alvoCima), InpAlvoPts);
   }
   Print("");
}

//+------------------------------------------------------------------+
void OnStart()
{
   string lista[];
   int ns = StringSplit(InpSymbols, ',', lista);
   PrintFormat("=== COMBINACAO DE COFRE: M1/M5/M15/H1/H4/D1 x medias 20/50/200 ===");
   PrintFormat("Leitura: '+' preco acima da media, '-' abaixo. Ordem dentro de cada TF: 20 50 200.");
   for(int s = 0; s < ns; s++)
   {
      string sym = lista[s];
      StringTrimLeft(sym);
      StringTrimRight(sym);
      if(sym == "")
         continue;
      Analisa(sym);
   }
   PrintFormat("=== FIM. '+' = acima, '-' = abaixo. Ordem por TF: 20/50/200. ===");
}
//+------------------------------------------------------------------+
