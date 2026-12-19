//+------------------------------------------------------------------+
//|                                                   COPYBRIDGE.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//| CockpitBridge.mqh - ponte MT5 -> ROBO COCKPIT (web)              |
//| Uso no seu EA (Matrioshka / PulseStrike / LEGO):                 |
//|   #include "CockpitBridge.mqh"                                   |
//|   OnInit():   CB_Init();                                         |
//|   OnTimer():  CB_OnTimer();      (EventSetTimer(1) ja esta no CB)|
//|   OnDeinit(): CB_Deinit();                                       |
//|   Para mostrar dados do seu motor no cockpit, preencha           |
//|   g_cb_extra com um JSON, ex.:                                   |
//|   g_cb_extra="{\"forca\":{\"M1\":0.42,\"M5\":-0.1},\"modo\":\"HFT\"}";
//|   Se g_cb_paused==true o SEU EA deve parar de abrir ordens.      |
//| MT5: Ferramentas > Opcoes > Expert Advisors > "Permitir          |
//| WebRequest" e adicione a URL do relay.                           |
//+------------------------------------------------------------------+
#property strict
#include <Trade\Trade.mqh>

input string CB_Url           = "http://127.0.0.1:8787/";   // URL do relay (com / no final)
input string CB_Token         = "troque-este-token";        // o mesmo do relay
input bool   CB_AllowCommands = false;                      // true = cockpit pode enviar ordens
input double CB_MaxLot        = 0.05;                       // trava de seguranca por comando
input int    CB_Bars          = 160;                        // candles M1 enviados
input int    CB_Magic         = 20261213;                   // magic das ordens do cockpit

CTrade   cb_trade;
bool     g_cb_paused = false;
string   g_cb_extra  = "{}";
string   cb_lastCmdId = "";
double   cb_peak = 0;

string CB_Num(double v,int d=_Digits){ return DoubleToString(v,d); }

string CB_Candles()
{
   MqlRates r[];
   ArraySetAsSeries(r,false);
   int n=CopyRates(_Symbol,PERIOD_M1,0,CB_Bars,r);
   if(n<=0) return "[]";
   string s="[";
   for(int i=0;i<n;i++)
   {
      if(i>0) s+=",";
      s+="["+(string)(long)r[i].time+","+CB_Num(r[i].open)+","+CB_Num(r[i].high)+","+
         CB_Num(r[i].low)+","+CB_Num(r[i].close)+","+(string)(long)r[i].tick_volume+"]";
   }
   return s+"]";
}

string CB_Positions()
{
   string s="[";
   bool first=true;
   for(int i=0;i<PositionsTotal();i++)
   {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(!first) s+=","; first=false;
      s+="{\"tk\":"+(string)tk+",\"side\":"+((PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)?"1":"-1")+
         ",\"vol\":"+CB_Num(PositionGetDouble(POSITION_VOLUME),2)+
         ",\"open\":"+CB_Num(PositionGetDouble(POSITION_PRICE_OPEN))+
         ",\"sl\":"+CB_Num(PositionGetDouble(POSITION_SL))+
         ",\"tp\":"+CB_Num(PositionGetDouble(POSITION_TP))+
         ",\"pl\":"+CB_Num(PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP),2)+"}";
   }
   return s+"]";
}

string CB_Orders()
{
   string s="[";
   bool first=true;
   for(int i=0;i<OrdersTotal();i++)
   {
      ulong tk=OrderGetTicket(i);
      if(tk==0 || OrderGetString(ORDER_SYMBOL)!=_Symbol) continue;
      if(!first) s+=","; first=false;
      s+="{\"tk\":"+(string)tk+",\"type\":"+(string)OrderGetInteger(ORDER_TYPE)+
         ",\"price\":"+CB_Num(OrderGetDouble(ORDER_PRICE_OPEN))+
         ",\"vol\":"+CB_Num(OrderGetDouble(ORDER_VOLUME_CURRENT),2)+"}";
   }
   return s+"]";
}

string CB_State()
{
   double eq=AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq>cb_peak) cb_peak=eq;
   double dd=(cb_peak>0)?(cb_peak-eq)/cb_peak*100.0:0;
   MqlTick t; SymbolInfoTick(_Symbol,t);
   string s="{\"sym\":\""+_Symbol+"\",\"t\":"+(string)(long)TimeCurrent()+
      ",\"bid\":"+CB_Num(t.bid)+",\"ask\":"+CB_Num(t.ask)+
      ",\"spread\":"+(string)SymbolInfoInteger(_Symbol,SYMBOL_SPREAD)+
      ",\"equity\":"+CB_Num(eq,2)+",\"balance\":"+CB_Num(AccountInfoDouble(ACCOUNT_BALANCE),2)+
      ",\"margin_free\":"+CB_Num(AccountInfoDouble(ACCOUNT_MARGIN_FREE),2)+
      ",\"dd\":"+CB_Num(dd,2)+",\"paused\":"+(g_cb_paused?"true":"false")+
      ",\"pos\":"+CB_Positions()+",\"ord\":"+CB_Orders()+
      ",\"extra\":"+g_cb_extra+",\"bars\":"+CB_Candles()+"}";
   return s;
}

int CB_Http(string method,string path,string body,string &answer)
{
   char data[],res[]; string rh;
   if(body!="")
   {
      StringToCharArray(body,data,0,StringLen(body),CP_UTF8);
   }
   string hdr="Content-Type: application/json\r\nX-Token: "+CB_Token+"\r\n";
   ResetLastError();
   int code=WebRequest(method,CB_Url+path,hdr,800,data,res,rh);
   answer=(code>0)?CharArrayToString(res,0,-1,CP_UTF8):"";
   return code;
}

// --- mini parser de JSON plano
string CB_JStr(string j,string key)
{
   string k="\""+key+"\":\"";
   int p=StringFind(j,k); if(p<0) return "";
   p+=StringLen(k);
   int q=StringFind(j,"\"",p); if(q<0) return "";
   return StringSubstr(j,p,q-p);
}
double CB_JNum(string j,string key)
{
   string k="\""+key+"\":";
   int p=StringFind(j,k); if(p<0) return 0;
   p+=StringLen(k);
   int q=p;
   while(q<StringLen(j))
   {
      ushort c=StringGetCharacter(j,q);
      if((c>='0'&&c<='9')||c=='.'||c=='-') q++; else break;
   }
   return StringToDouble(StringSubstr(j,p,q-p));
}

void CB_CloseAll(int sideFilter)
{
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      int side=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)?1:-1;
      if(sideFilter!=0 && side!=sideFilter) continue;
      cb_trade.PositionClose(tk);
   }
}

void CB_Execute(string j)
{
   string id=CB_JStr(j,"id");
   if(id=="" || id==cb_lastCmdId) return;
   cb_lastCmdId=id;
   string cmd=CB_JStr(j,"cmd");
   if(!CB_AllowCommands){ Print("CockpitBridge: comando '",cmd,"' ignorado (CB_AllowCommands=false)"); return; }

   cb_trade.SetExpertMagicNumber(CB_Magic);
   double lot=MathMin(CB_JNum(j,"lot"),CB_MaxLot);
   double slp=CB_JNum(j,"sl_pts"), tpp=CB_JNum(j,"tp_pts");
   MqlTick t; SymbolInfoTick(_Symbol,t);

   if(cmd=="buy" && lot>0)
      cb_trade.Buy(lot,_Symbol,0,slp>0?t.ask-slp*_Point:0,tpp>0?t.ask+tpp*_Point:0,"Cockpit");
   else if(cmd=="sell" && lot>0)
      cb_trade.Sell(lot,_Symbol,0,slp>0?t.bid+slp*_Point:0,tpp>0?t.bid-tpp*_Point:0,"Cockpit");
   else if(cmd=="closeall")  CB_CloseAll(0);
   else if(cmd=="closebuy")  CB_CloseAll(1);
   else if(cmd=="closesell") CB_CloseAll(-1);
   else if(cmd=="pause")     g_cb_paused=true;
   else if(cmd=="resume")    g_cb_paused=false;
   Print("CockpitBridge: executado ",cmd," lote ",DoubleToString(lot,2));
}

void CB_Init(){ EventSetTimer(1); }
void CB_Deinit(){ EventKillTimer(); }

void CB_OnTimer()
{
   string ans;
   int code=CB_Http("POST","push",CB_State(),ans);
   if(code<=0) Print("CockpitBridge: falha no push, erro ",GetLastError()," (URL liberada em Opcoes > EA?)");
   if(CB_AllowCommands)
   {
      if(CB_Http("GET","cmd","",ans)==200 && StringLen(ans)>2) CB_Execute(ans);
   }
}