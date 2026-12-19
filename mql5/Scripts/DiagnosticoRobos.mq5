//+------------------------------------------------------------------+
//| DiagnosticoRobos.mq5 (Script)                                    |
//+------------------------------------------------------------------+
#property script_show_inputs
#property version   "1.00"

input int InpDiasHistorico = 7;

void OnStart()
  {
   PrintFormat("=== DIAGNOSTICO %s ===", TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS));
   PrintFormat("Conta %I64d | %s | %s | Alavancagem 1:%I64d",
               AccountInfoInteger(ACCOUNT_LOGIN),
               AccountInfoString(ACCOUNT_SERVER),
               AccountInfoString(ACCOUNT_COMPANY),
               AccountInfoInteger(ACCOUNT_LEVERAGE));
   PrintFormat("Trade permitido -> conta:%s terminal:%s EA:%s",
               (AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) ? "SIM" : "NAO"),
               (TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ? "SIM" : "NAO"),
               (MQLInfoInteger(MQL_TRADE_ALLOWED) ? "SIM" : "NAO"));
   PrintFormat("Saldo %.2f | Equity %.2f | Margem livre %.2f | Nivel %.1f%%",
               AccountInfoDouble(ACCOUNT_BALANCE), AccountInfoDouble(ACCOUNT_EQUITY),
               AccountInfoDouble(ACCOUNT_MARGIN_FREE), AccountInfoDouble(ACCOUNT_MARGIN_LEVEL));

   //--- posicoes abertas agrupadas por magic number
   Print("--- POSICOES ABERTAS ---");
   long   magics[];
   int    pos_count[];
   double pos_lots[];
   double pos_profit[];
   int total = PositionsTotal();
   for(int i = 0; i < total; i++)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      long   magic = PositionGetInteger(POSITION_MAGIC);
      double vol   = PositionGetDouble(POSITION_VOLUME);
      double prf   = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      int idx = -1;
      for(int k = 0; k < ArraySize(magics); k++)
         if(magics[k] == magic)
           { idx = k; break; }
      if(idx < 0)
        {
         idx = ArraySize(magics);
         ArrayResize(magics, idx+1);
         ArrayResize(pos_count, idx+1);
         ArrayResize(pos_lots, idx+1);
         ArrayResize(pos_profit, idx+1);
         magics[idx] = magic; pos_count[idx] = 0; pos_lots[idx] = 0.0; pos_profit[idx] = 0.0;
        }
      pos_count[idx]++;
      pos_lots[idx]   += vol;
      pos_profit[idx] += prf;
     }
   if(ArraySize(magics) == 0)
      Print("Nenhuma posicao aberta.");
   for(int k = 0; k < ArraySize(magics); k++)
      PrintFormat("Magic %I64d -> %d pos | %.2f lotes | P/L %.2f",
                  magics[k], pos_count[k], pos_lots[k], pos_profit[k]);

   PrintFormat("--- ORDENS PENDENTES: %d ---", OrdersTotal());

   //--- resultado fechado por magic number no periodo
   Print("--- RESULTADO FECHADO POR MAGIC ---");
   datetime de = TimeCurrent() - (datetime)(InpDiasHistorico * 86400);
   if(!HistorySelect(de, TimeCurrent()))
     {
      Print("HistorySelect falhou");
      return;
     }
   long   hmagic[];
   int    hdeal[];
   double hnet[];
   int    hwin[];
   int htotal = HistoryDealsTotal();
   for(int i = 0; i < htotal; i++)
     {
      ulong dticket = HistoryDealGetTicket(i);
      if(dticket == 0)
         continue;
      long entry = HistoryDealGetInteger(dticket, DEAL_ENTRY);
      if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY)
         continue;
      long   magic = HistoryDealGetInteger(dticket, DEAL_MAGIC);
      double net   = HistoryDealGetDouble(dticket, DEAL_PROFIT)
                   + HistoryDealGetDouble(dticket, DEAL_SWAP)
                   + HistoryDealGetDouble(dticket, DEAL_COMMISSION);
      int idx = -1;
      for(int k = 0; k < ArraySize(hmagic); k++)
         if(hmagic[k] == magic)
           { idx = k; break; }
      if(idx < 0)
        {
         idx = ArraySize(hmagic);
         ArrayResize(hmagic, idx+1);
         ArrayResize(hdeal, idx+1);
         ArrayResize(hnet, idx+1);
         ArrayResize(hwin, idx+1);
         hmagic[idx] = magic; hdeal[idx] = 0; hnet[idx] = 0.0; hwin[idx] = 0;
        }
      hdeal[idx]++;
      hnet[idx] += net;
      if(net > 0.0)
         hwin[idx]++;
     }
   if(ArraySize(hmagic) == 0)
      PrintFormat("Nenhum deal fechado nos ultimos %d dias.", InpDiasHistorico);
   for(int k = 0; k < ArraySize(hmagic); k++)
      PrintFormat("Magic %I64d -> %d fechamentos | liquido %.2f | acerto %.0f%%",
                  hmagic[k], hdeal[k], hnet[k],
                  (hdeal[k] > 0 ? 100.0 * hwin[k] / hdeal[k] : 0.0));
   Print("=== FIM DIAGNOSTICO ===");
  }
//+------------------------------------------------------------------+
