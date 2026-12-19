//+------------------------------------------------------------------+
//|                                        BRV6_RELATORIO_MAGIC.mq5  |
//|  Le o historico da conta e agrupa o resultado por NUMERO MAGICO. |
//|  Serve para saber qual robo realmente ganhou dinheiro no real,   |
//|  em vez de confiar na curva bonita do backtest.                  |
//|  Somente leitura: nao opera nada.                                |
//+------------------------------------------------------------------+
#property script_show_inputs
#property strict

input int InpDias   = 30;   // Quantos dias de historico
input int InpTopN   = 20;   // Quantos magics listar na tela

//+------------------------------------------------------------------+
int AchaMagic(const long m, const long &arr[], const int n)
  {
   for(int i = 0; i < n; i++)
      if(arr[i] == m) return i;
   return -1;
  }

//+------------------------------------------------------------------+
void OnStart()
  {
   datetime ate = TimeCurrent();
   datetime de  = (datetime)((long)ate - (long)InpDias * 86400);

   if(!HistorySelect(de, ate + 60))
     { Print("REL: HistorySelect falhou."); return; }

   int total = HistoryDealsTotal();
   if(total <= 0)
     { PrintFormat("REL: nenhum negocio nos ultimos %d dias.", InpDias); return; }

   long   mArr[];
   int    nOp[], nWin[];
   double net[], somaWin[], somaLoss[], pior[], melhor[];
   long   nSym[];          // simbolo dominante por contagem
   string simDom[];

   int n = 0;
   int ignorados = 0;

   for(int i = 0; i < total; i++)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;

      long tipo = HistoryDealGetInteger(d, DEAL_TYPE);
      if(tipo != DEAL_TYPE_BUY && tipo != DEAL_TYPE_SELL) continue;   // ignora saldo/credito

      long   m   = HistoryDealGetInteger(d, DEAL_MAGIC);
      double luc = HistoryDealGetDouble(d, DEAL_PROFIT)
                 + HistoryDealGetDouble(d, DEAL_SWAP)
                 + HistoryDealGetDouble(d, DEAL_COMMISSION);

      int k = AchaMagic(m, mArr, n);
      if(k < 0)
        {
         k = n;
         ArrayResize(mArr, k + 1); ArrayResize(nOp, k + 1); ArrayResize(nWin, k + 1);
         ArrayResize(net, k + 1); ArrayResize(somaWin, k + 1); ArrayResize(somaLoss, k + 1);
         ArrayResize(pior, k + 1); ArrayResize(melhor, k + 1);
         ArrayResize(nSym, k + 1); ArrayResize(simDom, k + 1);

         mArr[k] = m; nOp[k] = 0; nWin[k] = 0; net[k] = 0.0;
         somaWin[k] = 0.0; somaLoss[k] = 0.0;
         pior[k] = 0.0; melhor[k] = 0.0;
         nSym[k] = 0; simDom[k] = HistoryDealGetString(d, DEAL_SYMBOL);
         n++;
        }

      nOp[k]++;
      net[k] += luc;

      if(luc > 0.0) { nWin[k]++; somaWin[k] += luc; if(luc > melhor[k]) melhor[k] = luc; }
      else          {            somaLoss[k] += luc; if(luc < pior[k])   pior[k]   = luc; }

      // simbolo dominante: conta quantas vezes aparece
      if(HistoryDealGetString(d, DEAL_SYMBOL) != simDom[k])
        {
         nSym[k]++;
         if(nSym[k] > nOp[k] / 2) { simDom[k] = HistoryDealGetString(d, DEAL_SYMBOL); nSym[k] = 0; }
        }
     }

   if(n <= 0) { Print("REL: nenhum negocio com compra/venda."); return; }

   PrintFormat("REL: %s | %d dias (%s a %s) | %d magics | %d deals",
               _Symbol, InpDias, TimeToString(de, TIME_DATE), TimeToString(ate, TIME_DATE), n, total);

   //---- ordena por resultado liquido (selecao simples)
   bool usada[];
   ArrayResize(usada, n);
   ArrayInitialize(usada, false);

   int top = MathMin(InpTopN, n);

   string fn = "RELATORIO_MAGIC.csv";
   int h = FileOpen(fn, FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(h != INVALID_HANDLE)
      FileWrite(h, "magic", "simbolo", "operacoes", "ganhos", "acerto_pct",
                "liquido", "media_por_op", "soma_ganhos", "soma_perdas",
                "profit_factor", "melhor", "pior");

   for(int t = 0; t < top; t++)
     {
      int    best = -1;
      double val  = -1e18;
      for(int i = 0; i < n; i++)
        {
         if(usada[i]) continue;
         if(net[i] > val) { val = net[i]; best = i; }
        }
      if(best < 0) break;
      usada[best] = true;

      double acerto = (nOp[best] > 0 ? 100.0 * nWin[best] / nOp[best] : 0.0);
      double pf     = (somaLoss[best] != 0.0 ? MathAbs(somaWin[best] / somaLoss[best]) : 0.0);
      double media  = (nOp[best] > 0 ? net[best] / nOp[best] : 0.0);

      PrintFormat("REL: magic %-10I64d %-8s %3d op %3dW %5.1f%% | liquido %+7.2f | media %+6.2f | PF %4.2f | melhor %+6.2f | pior %+6.2f",
                  mArr[best], simDom[best], nOp[best], nWin[best], acerto,
                  net[best], media, pf, melhor[best], pior[best]);

      if(h != INVALID_HANDLE)
         FileWrite(h, IntegerToString(mArr[best]), simDom[best],
                   IntegerToString(nOp[best]), IntegerToString(nWin[best]),
                   DoubleToString(acerto, 1), DoubleToString(net[best], 2),
                   DoubleToString(media, 2), DoubleToString(somaWin[best], 2),
                   DoubleToString(somaLoss[best], 2), DoubleToString(pf, 2),
                   DoubleToString(melhor[best], 2), DoubleToString(pior[best], 2));
     }

   if(h != INVALID_HANDLE)
     {
      FileClose(h);
      PrintFormat("REL: CSV salvo em MQL5\\Files\\%s", fn);
     }
   else
      Print("REL: nao consegui criar o CSV.");
  }
//+------------------------------------------------------------------+
