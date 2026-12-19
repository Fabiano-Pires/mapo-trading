//+------------------------------------------------------------------+
//|                                          BRV6_BUSCA_ATIVOS.mq5   |
//|  Despeja o catalogo de simbolos do broker em CSV para analise.   |
//|  Somente leitura: nao opera nada.                                |
//+------------------------------------------------------------------+
#property script_show_inputs
#property strict

input string InpArquivo = "ATIVOS_BROKER.csv";   // Nome do CSV em MQL5\Files

void OnStart()
  {
   int total = SymbolsTotal(false);
   PrintFormat("BUSCA: catalogo do broker tem %d simbolos.", total);

   int h = FileOpen(InpArquivo, FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(h == INVALID_HANDLE) { Print("BUSCA: nao consegui criar o CSV."); return; }

   FileWrite(h, "nome", "no_marketwatch", "modo", "stops_level", "lote_min", "lote_passo",
             "tick_value", "point", "digits", "contrato", "margem_inicial", "spread_atual");

   int gravados = 0;
   for(int i = 0; i < total; i++)
     {
      string s = SymbolName(i, false);
      if(s == "") continue;

      bool   noMW  = (SymbolInfoInteger(s, SYMBOL_SELECT) != 0);
      long   modo  = SymbolInfoInteger(s, SYMBOL_TRADE_MODE);
      long   stops = SymbolInfoInteger(s, SYMBOL_TRADE_STOPS_LEVEL);
      double vmin  = SymbolInfoDouble(s, SYMBOL_VOLUME_MIN);
      double vstp  = SymbolInfoDouble(s, SYMBOL_VOLUME_STEP);
      double tickv = SymbolInfoDouble(s, SYMBOL_TRADE_TICK_VALUE);
      double pt    = SymbolInfoDouble(s, SYMBOL_POINT);
      int    dg    = (int)SymbolInfoInteger(s, SYMBOL_DIGITS);
      double contr = SymbolInfoDouble(s, SYMBOL_TRADE_CONTRACT_SIZE);
      double marg  = SymbolInfoDouble(s, SYMBOL_MARGIN_INITIAL);
      long   spr   = SymbolInfoInteger(s, SYMBOL_SPREAD);

      FileWrite(h, s,
                (noMW ? "SIM" : "nao"),
                IntegerToString(modo),
                IntegerToString(stops),
                DoubleToString(vmin, 2),
                DoubleToString(vstp, 2),
                DoubleToString(tickv, 5),
                DoubleToString(pt, 6),
                IntegerToString(dg),
                DoubleToString(contr, 2),
                DoubleToString(marg, 2),
                IntegerToString(spr));
      gravados++;
     }

   FileClose(h);
   PrintFormat("BUSCA: %d simbolos gravados em MQL5\\Files\\%s", gravados, InpArquivo);
  }
//+------------------------------------------------------------------+
