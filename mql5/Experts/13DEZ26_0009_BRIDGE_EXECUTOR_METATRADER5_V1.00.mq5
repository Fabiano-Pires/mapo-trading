//+------------------------------------------------------------------+
//|                                  BRIDGE_EXECUTOR_METATRADER5.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                         BRIDGE_EXECUTOR_MT5.mq5  |
//|        Ponte Oficial Website ROBO COCKPIT PRO <-> MetaTrader 5    |
//+------------------------------------------------------------------+
#property copyright "Fabiano Correia Pires Monteiro"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>

input string InpBridgeURL     = "http://127.0.0.1:8787/api/cockpit"; // URL da Plataforma Online
input string InpToken         = "COCKPIT-PRO-2026";                  // Token de Segurança
input int    InpPollMs        = 250;                                 // Intervalo de leitura (ms)
input long   InpMagicNumber   = 202699;                              // Magic Number da Ponte

CTrade        trade;
CPositionInfo posInfo;
CSymbolInfo   symInfo;
string        g_ultimoCmdId = "";

int OnInit()
{
   if(!symInfo.Name(_Symbol)) return(INIT_FAILED);
   trade.SetExpertMagicNumber(InpMagicNumber);
   EventSetMillisecondTimer(InpPollMs);
   Print("BRIDGE_EXECUTOR_MT5 iniciado e pronto para receber comandos do Cockpit LEGO!");
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   EventKillTimer();
}

void OnTimer()
{
   SincronizarComWebsite();
}

void SincronizarComWebsite()
{
   symInfo.RefreshRates();
   double smma = CalcularAIMA();

   // Monta telemetria real do MT5 para enviar ao Website
   string jsonOut = StringFormat(
      "{\"token\":\"%s\",\"symbol\":\"%s\",\"bid\":%.5f,\"ask\":%.5f,\"balance\":%.2f,\"equity\":%.2f,\"aima\":%.5f,\"positions\":%d}",
      InpToken, _Symbol, symInfo.Bid(), symInfo.Ask(),
      AccountInfoDouble(ACCOUNT_BALANCE), AccountInfoDouble(ACCOUNT_EQUITY),
      smma, ContarPosicoes()
   );

   char post[], result[];
   string headers = "Content-Type: application/json\r\n";
   string resHeaders;
   StringToCharArray(jsonOut, post, 0, StringLen(jsonOut));

   int res = WebRequest("POST", InpBridgeURL, headers, 300, post, result, resHeaders);
   if(res == 200)
   {
      string resposta = CharArrayToString(result);
      ProcessarComandoJSON(resposta, smma);
   }
}

void ProcessarComandoJSON(string json, double aima)
{
   string cmdId = ExtrairCampo(json, "timestamp");
   if(cmdId == "" || cmdId == g_ultimoCmdId) return;

   string action = ExtrairCampo(json, "action");
   double riskUsd = StringToDouble(ExtrairCampo(json, "riskUsd"));
   double targetPct = StringToDouble(ExtrairCampo(json, "targetPct"));
   if(riskUsd <= 0) riskUsd = 10.0;
   if(targetPct <= 0) targetPct = 200.0;

   g_ultimoCmdId = cmdId;

   if(action == "BUY_MARKET")
      AbrirOrdem(ORDER_TYPE_BUY, riskUsd, targetPct, aima);
   else if(action == "SELL_MARKET")
      AbrirOrdem(ORDER_TYPE_SELL, riskUsd, targetPct, aima);
   else if(action == "BREAKEVEN")
      MoverBreakeven();
   else if(action == "CLOSE_ALL")
      FecharTodas(0);
   else if(action == "CLOSE_BUY")
      FecharTodas(1);
   else if(action == "CLOSE_SELL")
      FecharTodas(-1);
}

void AbrirOrdem(ENUM_ORDER_TYPE tipo, double riskUsd, double targetPct, double aima)
{
   int digits = (int)symInfo.Digits();
   double preco = (tipo == ORDER_TYPE_BUY) ? symInfo.Ask() : symInfo.Bid();
   double dist = MathAbs(preco - aima);
   if(dist < symInfo.Point() * 50) dist = symInfo.Point() * 150;

   double sl = (tipo == ORDER_TYPE_BUY) ? NormalizeDouble(preco - dist, digits)
                                        : NormalizeDouble(preco + dist, digits);
   double tp = (tipo == ORDER_TYPE_BUY) ? NormalizeDouble(preco + dist * (targetPct / 100.0), digits)
                                        : NormalizeDouble(preco - dist * (targetPct / 100.0), digits);

   double perdaLote = (dist / symInfo.TickSize()) * symInfo.TickValue();
   if(perdaLote <= 0) return;

   double lote = MathFloor((riskUsd / perdaLote) / symInfo.LotsStep()) * symInfo.LotsStep();
   lote = MathMax(symInfo.LotsMin(), MathMin(symInfo.LotsMax(), NormalizeDouble(lote, 2)));

   if(tipo == ORDER_TYPE_BUY) trade.Buy(lote, _Symbol, 0.0, sl, tp, "Cockpit_LEGO_Buy");
   else                       trade.Sell(lote, _Symbol, 0.0, sl, tp, "Cockpit_LEGO_Sell");
}

void MoverBreakeven()
{
   int d = (int)symInfo.Digits();
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(posInfo.SelectByIndex(i) && posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber)
         trade.PositionModify(posInfo.Ticket(), NormalizeDouble(posInfo.PriceOpen(), d), posInfo.TakeProfit());
}

void FecharTodas(int dirFilter)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!posInfo.SelectByIndex(i) || posInfo.Symbol() != _Symbol || posInfo.Magic() != InpMagicNumber) continue;
      if(dirFilter == 0 || (dirFilter == 1 && posInfo.PositionType() == POSITION_TYPE_BUY) || (dirFilter == -1 && posInfo.PositionType() == POSITION_TYPE_SELL))
         trade.PositionClose(posInfo.Ticket());
   }
}

double CalcularAIMA()
{
   double c[]; ArraySetAsSeries(c, true);
   if(CopyClose(_Symbol, PERIOD_CURRENT, 0, 40, c) < 40) return symInfo.Bid();
   double s = c[39];
   for(int i = 38; i >= 0; i--) s = (s * 17.0 + c[i]) / 18.0;
   return s;
}

int ContarPosicoes()
{
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(posInfo.SelectByIndex(i) && posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber) n++;
   return n;
}

string ExtrairCampo(string json, string chave)
{
   string busca = "\"" + chave + "\":";
   int p = StringFind(json, busca);
   if(p < 0) return "";
   p += StringLen(busca);
   if(StringSubstr(json, p, 1) == "\"")
   {
      int fim = StringFind(json, "\"", p + 1);
      return (fim > p) ? StringSubstr(json, p + 1, fim - p - 1) : "";
   }
   int fim1 = StringFind(json, ",", p);
   int fim2 = StringFind(json, "}", p);
   int fim = (fim1 > 0 && (fim2 < 0 || fim1 < fim2)) ? fim1 : fim2;
   return (fim > p) ? StringSubstr(json, p, fim - p) : "";
}