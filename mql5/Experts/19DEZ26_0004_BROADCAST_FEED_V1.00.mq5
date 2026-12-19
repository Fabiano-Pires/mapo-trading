//+------------------------------------------------------------------+
//| 19DEZ26_0004_BROADCAST_FEED_V1.00.mq5                            |
//| Exporta candles reais + dados da conta para o dashboard HTML      |
//| BROADCAST_MATRIOSHKA_V2.html (MQL5\Files\BROADCAST_FEED.json).    |
//| NAO opera. Nao envia, modifica ou cancela ordens.                |
//+------------------------------------------------------------------+
#property copyright "MetaTrader Assistant"
#property version   "1.00"
#property description "Exporta feed JSON (candles multi-timeframe + conta) para o dashboard broadcast. Nao opera."

#property strict

//====================================================================
// INPUTS
//====================================================================
input group "=== EXPORTACAO ==="
input string InpArquivo   = "BROADCAST_FEED.json";  // arquivo em MQL5\Files
input string InpTFs       = "M1,M5,M15,M30,H1,H4,D1";
input int    InpBars      = 180;                    // candles por timeframe
input int    InpMs        = 1000;                   // intervalo de atualizacao (ms)

//====================================================================
// HELPERS
//====================================================================
string TFName(const ENUM_TIMEFRAMES tf)
  {
   string s = EnumToString(tf);
   StringReplace(s, "PERIOD_", "");
   return s;
  }

ENUM_TIMEFRAMES TextoTF(const string t)
  {
   string s = t;
   StringTrimLeft(s);
   StringTrimRight(s);
   StringToUpper(s);
   if(s == "M1")  return PERIOD_M1;
   if(s == "M2")  return PERIOD_M2;
   if(s == "M3")  return PERIOD_M3;
   if(s == "M4")  return PERIOD_M4;
   if(s == "M5")  return PERIOD_M5;
   if(s == "M6")  return PERIOD_M6;
   if(s == "M10") return PERIOD_M10;
   if(s == "M12") return PERIOD_M12;
   if(s == "M15") return PERIOD_M15;
   if(s == "M20") return PERIOD_M20;
   if(s == "M30") return PERIOD_M30;
   if(s == "H1")  return PERIOD_H1;
   if(s == "H2")  return PERIOD_H2;
   if(s == "H3")  return PERIOD_H3;
   if(s == "H4")  return PERIOD_H4;
   if(s == "H6")  return PERIOD_H6;
   if(s == "H8")  return PERIOD_H8;
   if(s == "H12") return PERIOD_H12;
   if(s == "D1")  return PERIOD_D1;
   if(s == "W1")  return PERIOD_W1;
   if(s == "MN1") return PERIOD_MN1;
   return PERIOD_CURRENT;
  }

//====================================================================
// ESCRITA DO FEED
//====================================================================
bool EscreverFeed()
  {
   int h = FileOpen(InpArquivo, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_SHARE_READ);
   if(h == INVALID_HANDLE)
     {
      Print("BROADCAST FEED: falha ao abrir ", InpArquivo, " erro=", GetLastError());
      return false;
     }

   string s = "";
   s += "{\"updated_at\":\"" + TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS) + "\",";
   s += "\"symbol\":\"" + _Symbol + "\",";
   s += "\"tf\":\"" + TFName(_Period) + "\",";
   s += StringFormat("\"balance\":%.2f,\"equity\":%.2f,\"floating_pl\":%.2f,",
                     AccountInfoDouble(ACCOUNT_BALANCE),
                     AccountInfoDouble(ACCOUNT_EQUITY),
                     AccountInfoDouble(ACCOUNT_EQUITY) - AccountInfoDouble(ACCOUNT_BALANCE));

   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   s += StringFormat("\"margin_free\":%.2f,", freeMargin);

   s += "\"layers\":[";

   string tfs[];
   int qtd = StringSplit(InpTFs, ',', tfs);
   bool primeiro = true;

   for(int k = 0; k < qtd; k++)
     {
      ENUM_TIMEFRAMES tf = TextoTF(tfs[k]);
      if(tf == PERIOD_CURRENT)
         continue;

      MqlRates r[];
      ArraySetAsSeries(r, false);
      int n = CopyRates(_Symbol, tf, 0, MathMax(20, InpBars), r);
      if(n <= 0)
         continue;

      if(!primeiro)
         s += ",";
      primeiro = false;

      s += "{\"tf\":\"" + TFName(tf) + "\",\"c\":[";
      for(int i = 0; i < n; i++)
        {
         if(i > 0)
            s += ",";
         s += StringFormat("[%I64d,%s,%s,%s,%s,%I64d]",
                           (long)r[i].time,
                           DoubleToString(r[i].open,  _Digits),
                           DoubleToString(r[i].high,  _Digits),
                           DoubleToString(r[i].low,   _Digits),
                           DoubleToString(r[i].close, _Digits),
                           (long)r[i].tick_volume);
        }
      s += "]}";
     }

   s += "]}";

   FileWriteString(h, s);
   FileClose(h);
   return true;
  }

//====================================================================
// EVENTOS
//====================================================================
int OnInit()
  {
   EscreverFeed();
   EventSetMillisecondTimer(MathMax(200, InpMs));
   PrintFormat("BROADCAST FEED iniciado | %s | TFs=%s | %s",
               _Symbol, InpTFs, InpArquivo);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
  }

void OnTimer()
  {
   EscreverFeed();
  }

void OnTick()
  {
   // nada: este EA nao opera
  }
//+------------------------------------------------------------------+
