//+------------------------------------------------------------------+
//|                                          BRV6_RUIDO_E_JANELA.mq5  |
//|  Mede RUIDO x TENDENCIA por hora do dia e por dia da semana.      |
//|  Indice de eficiencia (Kaufman): quanto do caminho andado virou   |
//|  deslocamento liquido. ER baixo = ruido puro, o preco anda e      |
//|  volta. ER alto = expansao com direcao.                           |
//|  NAO opera. Script de medicao.                                    |
//+------------------------------------------------------------------+
#property copyright "BRV6"
#property version   "1.00"
#property script_show_inputs

input string InpSymbols   = "XAUUSD,XAGUSD,XNGUSD,XBRUSD,XTIUSD,EURUSD,AUDJPY"; // ativos
input int    InpBarsM15   = 8000;   // barras M15 de historico
input int    InpHorizonte = 4;      // barras M15 a frente (4 = 1 hora)
input double InpAlvoPts   = 300.0;  // alvo em pontos para a corrida
input int    InpMinAmostra = 30;    // amostra minima por linha
input double InpERRuido   = 0.20;   // ER abaixo disso = ruido puro

//+------------------------------------------------------------------+
struct Est
{
   int    n;
   double er;      // soma do indice de eficiencia
   double rng;     // soma do range da janela (pontos)
   double mfe;     // soma do alcance a favor (pontos)
   double mae;     // soma da puxada contra (pontos)
   int    sub;     // chegou no +alvo primeiro
   int    des;     // chegou no -alvo primeiro
   int    nada;    // nao tocou nenhum
   int    ruido;   // ER abaixo do limite
};

void Zera(Est &e)
{
   e.n = 0; e.er = 0.0; e.rng = 0.0; e.mfe = 0.0; e.mae = 0.0;
   e.sub = 0; e.des = 0; e.nada = 0; e.ruido = 0;
}

void Conta(Est &e, const double er, const double rng, const double mfe, const double mae,
           const int ev, const double erLim)
{
   e.n++;
   e.er  += er;
   e.rng += rng;
   e.mfe += mfe;
   e.mae += mae;
   if(er < erLim)
      e.ruido++;
   if(ev == 1)       e.sub++;
   else if(ev == 2)  e.des++;
   else if(ev == 3) { e.sub++; e.des++; }
   else              e.nada++;
}

string Pct(const int a, const int n)
{
   if(n <= 0)
      return "  -- ";
   return StringFormat("%4.1f%%", 100.0 * (double)a / (double)n);
}

void Linha(const string rot, const Est &e)
{
   if(e.n <= 0)
   {
      PrintFormat("  %-6s  n=0", rot);
      return;
   }
   double erM  = e.er / e.n;
   double rngM = e.rng / e.n;
   double mfeM = e.mfe / e.n;
   double maeM = e.mae / e.n;
   double raz  = (maeM > 0.0 ? mfeM / maeM : 0.0);
   PrintFormat("  %-6s %5d  %5.2f %7.0f %6.0f %6.0f %7.2f   %s %s %s",
               rot, e.n, erM, rngM, mfeM, maeM, raz,
               Pct(e.sub, e.n), Pct(e.des, e.n), Pct(e.nada, e.n));
}

//+------------------------------------------------------------------+
void Analisa(const string sym)
{
   if(!SymbolSelect(sym, true))
   {
      PrintFormat("RUIDO %s: simbolo indisponivel", sym);
      return;
   }
   int    dig   = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   double ponto = SymbolInfoDouble(sym, SYMBOL_POINT);
   if(ponto <= 0.0)
   {
      PrintFormat("RUIDO %s: ponto invalido", sym);
      return;
   }

   MqlRates r[];
   int n = CopyRates(sym, PERIOD_M15, 0, InpBarsM15, r);
   if(n < 400)
   {
      PrintFormat("RUIDO %-8s: historico M15 insuficiente (%d)", sym, n);
      return;
   }

   int H = MathMax(1, InpHorizonte);
   if(n - H - 2 <= 10)
   {
      PrintFormat("RUIDO %-8s: historico curto para horizonte %d", sym, H);
      return;
   }

   Est horas[24], dias[7], geral;
   for(int k = 0; k < 24; k++)
      Zera(horas[k]);
   for(int k = 0; k < 7; k++)
      Zera(dias[k]);
   Zera(geral);

   double alvoPreco = InpAlvoPts * ponto;

   for(int i = 0; i + H < n; i++)
   {
      double entrada = r[i].close;

      double caminho = 0.0;
      double maxH = -1e18, minL = 1e18;
      for(int j = 1; j <= H; j++)
      {
         caminho += MathAbs(r[i + j].close - r[i + j - 1].close);
         if(r[i + j].high > maxH) maxH = r[i + j].high;
         if(r[i + j].low  < minL) minL = r[i + j].low;
      }
      if(caminho <= 0.0)
         continue;

      double er = MathAbs(r[i + H].close - entrada) / caminho;
      if(er > 5.0)
         continue;

      double rangeP = (maxH - minL) / ponto;
      double mfe = 0.0, mae = 0.0;
      int    ev = 0;

      for(int j = 1; j <= H; j++)
      {
         double hi = r[i + j].high - entrada;
         double lo = entrada - r[i + j].low;
         if(hi > mfe) mfe = hi;
         if(lo > mae) mae = lo;
         if(ev == 0 && alvoPreco > 0.0)
         {
            bool up = (hi >= alvoPreco);
            bool dn = (lo >= alvoPreco);
            if(up && dn)   ev = 3;
            else if(up)    ev = 1;
            else if(dn)    ev = 2;
         }
      }

      double mfeP = mfe / ponto;
      double maeP = mae / ponto;

      MqlDateTime dt; TimeToStruct(r[i].time, dt); int ih = dt.hour;
      int id = dt.day_of_week;
      if(ih < 0 || ih > 23) ih = 0;
      if(id < 0 || id > 6)  id = 0;

      Conta(horas[ih], er, rangeP, mfeP, maeP, ev, InpERRuido);
      Conta(dias[id],  er, rangeP, mfeP, maeP, ev, InpERRuido);
      Conta(geral,     er, rangeP, mfeP, maeP, ev, InpERRuido);
   }

   if(geral.n <= 0)
   {
      PrintFormat("RUIDO %-8s: nenhuma amostra", sym);
      return;
   }

   PrintFormat("=== RUIDO E JANELA — %s   (%d barras M15, %s a %s, horizonte %d barra(s) = %d min, alvo %.0f pts = %.5f)",
               sym, geral.n,
               TimeToString(r[0].time, TIME_DATE | TIME_MINUTES),
               TimeToString(r[n - 1].time, TIME_DATE | TIME_MINUTES),
               H, H * 15, InpAlvoPts, InpAlvoPts * ponto);
   PrintFormat("  ER = eficiencia (0 = so ruido, 1 = caminho reto). Range/MFE/MAE em pontos.");
   PrintFormat("  hora      n     ER   range    MFE    MAE  MFE/MAE    +alvo  -alvo  nenhum");

   for(int h = 0; h < 24; h++)
      if(horas[h].n >= InpMinAmostra)
         Linha(StringFormat("%02dh", h), horas[h]);

   int melhor = -1, pior = -1;
   double erMel = -1.0, erPior = 1e18;
   for(int h = 0; h < 24; h++)
   {
      if(horas[h].n < InpMinAmostra)
         continue;
      double erM = horas[h].er / horas[h].n;
      if(erM > erMel)  { erMel  = erM;  melhor = h; }
      if(erM < erPior) { erPior = erM;  pior   = h; }
   }
   if(melhor >= 0)
   {
      double mfeM = horas[melhor].mfe / horas[melhor].n;
      double maeM = horas[melhor].mae / horas[melhor].n;
      PrintFormat("  >> MAIS TENDAO : %02dh  ER %.2f  MFE/MAE %.2f",
                  melhor, erMel, (maeM > 0.0 ? mfeM / maeM : 0.0));
   }
   if(pior >= 0)
   {
      double mfeM = horas[pior].mfe / horas[pior].n;
      double maeM = horas[pior].mae / horas[pior].n;
      PrintFormat("  >> MAIS RUIDO  : %02dh  ER %.2f  MFE/MAE %.2f",
                  pior, erPior, (maeM > 0.0 ? mfeM / maeM : 0.0));
   }

   PrintFormat("  dia       n     ER   range    MFE    MAE  MFE/MAE    +alvo  -alvo  nenhum");
   string nomeDia[7] = {"dom", "seg", "ter", "qua", "qui", "sex", "sab"};
   for(int k = 0; k < 7; k++)
      if(dias[k].n >= InpMinAmostra)
         Linha(nomeDia[k], dias[k]);

   PrintFormat("  RESUMO: ER medio %.2f | barras em ruido puro (ER<%.2f): %s | MFE/MAE geral %.2f",
               geral.er / geral.n, InpERRuido, Pct(geral.ruido, geral.n),
               (geral.mae > 0.0 ? geral.mfe / geral.mae : 0.0));
   Print("");
}

//+------------------------------------------------------------------+
void OnStart()
{
   string lista[];
   int ns = StringSplit(InpSymbols, ',', lista);
   PrintFormat("=== RUIDO x TENDENCIA por hora (horario do SERVIDOR) ===");
   PrintFormat("    ER baixo = preco anda e volta (ruido). ER alto = anda e fica (tendencia).");
   for(int s = 0; s < ns; s++)
   {
      string sym = lista[s];
      StringTrimLeft(sym);
      StringTrimRight(sym);
      if(sym == "")
         continue;
      Analisa(sym);
   }
   PrintFormat("=== FIM. Leitura: escolha horas de ER alto e MFE/MAE acima de 1.20. ===");
}
//+------------------------------------------------------------------+
