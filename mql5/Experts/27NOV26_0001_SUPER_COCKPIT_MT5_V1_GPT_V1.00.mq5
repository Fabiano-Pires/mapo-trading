//+------------------------------------------------------------------+
//|                                     SUPER_COCKPIT_MT5_V1_GPT.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"


//+------------------------------------------------------------------+
//|                                      SUPER_COCKPIT_MT5_V1.mq5    |
//|  Cockpit operacional inicial - PC + acesso remoto pelo celular  |
//|  V1.00: painel, monitor, ordens manuais e gestao por Magic       |
//+------------------------------------------------------------------+
#property copyright "SUPER COCKPIT MT5 - 2026"
#property version   "1.00"
#property strict
#property description "Painel operacional inicial para MetaTrader 5."

#include <Trade/Trade.mqh>

CTrade trade;

//------------------------------ CONFIGURACAO ------------------------
input ulong  InpMagicNumber       = 27112026;
input int    InpDeviationPoints   = 20;
input int    InpMaxSpreadPoints   = 50;
input int    InpPanelX            = 15;
input int    InpPanelY            = 25;
input int    InpPanelWidth        = 390;
input bool   InpAllowTrading      = true;  // Ainda exige clique BUY/SELL
input bool   InpManageOnlyMagic   = true;  // Nao mexe em ordens de outros EAs

//------------------------------ ESTADO ------------------------------
string PREFIX = "SCMT5_";
string g_mode = "MANUAL";
string g_order_type = "MARKET";
bool   g_paused = false;
bool   g_ready = false;

//------------------------------ CORES --------------------------------
color C_BG       = C'15,20,31';
color C_PANEL    = C'25,33,48';
color C_PANEL2   = C'32,43,61';
color C_TEXT     = clrWhite;
color C_MUTED    = C'165,178,198';
color C_GREEN    = C'25,185,120';
color C_RED      = C'220,70,75';
color C_BLUE     = C'55,130,220';
color C_YELLOW   = C'235,180,45';
color C_BORDER   = C'65,82,108';

//+------------------------------------------------------------------+
//| Utilitarios de interface                                         |
//+------------------------------------------------------------------+
void DeleteByPrefix()
{
   for(int i=ObjectsTotal(0,0,-1)-1; i>=0; i--)
   {
      string name=ObjectName(0,i,0,-1);
      if(StringFind(name,PREFIX)==0)
         ObjectDelete(0,name);
   }
}

bool MakeRect(string name,int x,int y,int w,int h,color bg,color border)
{
   name=PREFIX+name;
   if(!ObjectCreate(0,name,OBJ_RECTANGLE_LABEL,0,0,0)) return false;
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,name,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,bg);
   ObjectSetInteger(0,name,OBJPROP_COLOR,border);
   ObjectSetInteger(0,name,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   ObjectSetInteger(0,name,OBJPROP_BACK,false);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
   return true;
}

bool MakeLabel(string name,string text,int x,int y,int size,color clr,
               bool bold=false)
{
   name=PREFIX+name;
   if(!ObjectCreate(0,name,OBJ_LABEL,0,0,0)) return false;
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,size);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetString(0,name,OBJPROP_FONT,bold ? "Arial Bold" : "Arial");
   ObjectSetString(0,name,OBJPROP_TEXT,text);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
   return true;
}

bool MakeButton(string name,string text,int x,int y,int w,int h,color bg,
                color fg=clrWhite,int size=10)
{
   name=PREFIX+name;
   if(!ObjectCreate(0,name,OBJ_BUTTON,0,0,0)) return false;
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,name,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,bg);
   ObjectSetInteger(0,name,OBJPROP_COLOR,fg);
   ObjectSetInteger(0,name,OBJPROP_BORDER_COLOR,C_BORDER);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,size);
   ObjectSetString(0,name,OBJPROP_FONT,"Arial Bold");
   ObjectSetString(0,name,OBJPROP_TEXT,text);
   ObjectSetInteger(0,name,OBJPROP_STATE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
   return true;
}

bool MakeEdit(string name,string value,int x,int y,int w,int h)
{
   name=PREFIX+name;
   if(!ObjectCreate(0,name,OBJ_EDIT,0,0,0)) return false;
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,name,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,C'10,15,24');
   ObjectSetInteger(0,name,OBJPROP_COLOR,C_TEXT);
   ObjectSetInteger(0,name,OBJPROP_BORDER_COLOR,C_BORDER);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,10);
   ObjectSetString(0,name,OBJPROP_FONT,"Arial");
   ObjectSetString(0,name,OBJPROP_TEXT,value);
   ObjectSetInteger(0,name,OBJPROP_ALIGN,ALIGN_CENTER);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
   return true;
}

string Obj(string short_name) { return PREFIX+short_name; }

void SetLabel(string short_name,string value,color clr=C_TEXT)
{
   ObjectSetString(0,Obj(short_name),OBJPROP_TEXT,value);
   ObjectSetInteger(0,Obj(short_name),OBJPROP_COLOR,clr);
}

double EditNumber(string short_name,double fallback)
{
   string s=ObjectGetString(0,Obj(short_name),OBJPROP_TEXT);
   StringReplace(s,",",".");
   double v=StringToDouble(s);
   if(v<=0.0) return fallback;
   return v;
}

double PointValue()
{
   double p=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   if(p<=0.0) p=_Point;
   return p;
}

int SpreadPoints()
{
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol,tick)) return 999999;
   return (int)MathRound((tick.ask-tick.bid)/PointValue());
}

//+------------------------------------------------------------------+
//| Construcao do painel                                             |
//+------------------------------------------------------------------+
void BuildPanel()
{
   int x=InpPanelX, y=InpPanelY, w=InpPanelWidth;
   MakeRect("BG",x,y,w,485,C_BG,C_BORDER);
   MakeRect("HEAD",x+1,y+1,w-2,48,C_PANEL2,C_PANEL2);
   MakeLabel("TITLE","SUPER COCKPIT  |  MT5",x+14,y+9,15,C_TEXT,true);
   MakeLabel("VERSION","V1.00  •  OPERACIONAL",x+15,y+30,8,C_MUTED,false);

   MakeLabel("ACCOUNT","CONTA",x+14,y+60,9,C_MUTED,true);
   MakeLabel("BALANCE","Saldo: --",x+14,y+80,10,C_TEXT);
   MakeLabel("EQUITY","Equity: --",x+205,y+80,10,C_TEXT);
   MakeLabel("FLOAT","Flutuante: --",x+14,y+101,10,C_TEXT);
   MakeLabel("SPREAD","Spread: --",x+205,y+101,10,C_TEXT);

   MakeRect("SEP1",x+12,y+126,w-24,1,C_BORDER,C_BORDER);
   MakeLabel("MODETXT","MODO: MANUAL",x+14,y+137,10,C_YELLOW,true);
   MakeButton("MODE","ALTERAR MODO",x+w-145,y+132,130,28,C_PANEL2,C_TEXT,9);
   MakeLabel("STATUS","STATUS: PRONTO",x+14,y+172,10,C_GREEN,true);
   MakeButton("PAUSE","PAUSAR ENTRADAS",x+205,y+164,170,31,C_YELLOW,C_BG,9);

   MakeRect("SEP2",x+12,y+205,w-24,1,C_BORDER,C_BORDER);
   MakeLabel("ORDERHDR","EXECUCAO MANUAL",x+14,y+215,10,C_MUTED,true);
   MakeLabel("LOT_L","LOTE",x+14,y+242,8,C_MUTED,true);
   MakeEdit("LOT","0.01",x+14,y+258,78,27);
   MakeLabel("SL_L","SL (PONTOS)",x+105,y+242,8,C_MUTED,true);
   MakeEdit("SL","300",x+105,y+258,78,27);
   MakeLabel("TP_L","TP (PONTOS)",x+196,y+242,8,C_MUTED,true);
   MakeEdit("TP","450",x+196,y+258,78,27);
   MakeLabel("DIST_L","DIST. PEND.",x+287,y+242,8,C_MUTED,true);
   MakeEdit("DIST","150",x+287,y+258,88,27);

   MakeButton("TYPE","TIPO: MARKET",x+14,y+296,170,30,C_PANEL2,C_TEXT,9);
   MakeButton("BUY","BUY",x+196,y+296,86,42,C_GREEN,C_BG,12);
   MakeButton("SELL","SELL",x+289,y+296,86,42,C_RED,C_TEXT,12);

   MakeRect("SEP3",x+12,y+349,w-24,1,C_BORDER,C_BORDER);
   MakeLabel("POSITIONS","POSICOES DO EA: 0",x+14,y+359,10,C_TEXT,true);
   MakeButton("CLOSE_SYMBOL","FECHAR EA / SIMBOLO",x+14,y+383,174,34,C_BLUE,C_TEXT,9);
   MakeButton("CLOSE_ALL","FECHAR EA / CONTA",x+196,y+383,179,34,C_RED,C_TEXT,9);
   MakeLabel("FOOT","Magic: "+(string)InpMagicNumber+"  |  "+_Symbol,
             x+14,y+452,8,C_MUTED,false);
   MakeLabel("NOTICE","Ordens reais dependem da permissao do MT5.",x+14,y+466,8,C_MUTED,false);
}

//+------------------------------------------------------------------+
//| Monitoramento                                                    |
//+------------------------------------------------------------------+
int CountOurPositions(string symbol_filter="")
{
   int count=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0 || !PositionSelectByTicket(ticket)) continue;
      if(InpManageOnlyMagic && (ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber)
         continue;
      if(symbol_filter!="" && PositionGetString(POSITION_SYMBOL)!=symbol_filter)
         continue;
      count++;
   }
   return count;
}

double OurFloatingProfit()
{
   double total=0.0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0 || !PositionSelectByTicket(ticket)) continue;
      if(InpManageOnlyMagic && (ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber)
         continue;
      total+=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);
   }
   return total;
}

void UpdatePanel()
{
   double balance=AccountInfoDouble(ACCOUNT_BALANCE);
   double equity=AccountInfoDouble(ACCOUNT_EQUITY);
   double floating=OurFloatingProfit();
   SetLabel("BALANCE","Saldo: "+DoubleToString(balance,2));
   SetLabel("EQUITY","Equity: "+DoubleToString(equity,2));
   SetLabel("FLOAT","Flutuante EA: "+DoubleToString(floating,2),
            floating>=0 ? C_GREEN : C_RED);
   SetLabel("SPREAD","Spread: "+(string)SpreadPoints()+" pts");
   SetLabel("POSITIONS","POSICOES DO EA: "+(string)CountOurPositions());
   SetLabel("MODETXT","MODO: "+g_mode,C_YELLOW);
   if(g_paused) SetLabel("STATUS","STATUS: PAUSADO",C_RED);
   else SetLabel("STATUS","STATUS: PRONTO",C_GREEN);
   ObjectSetString(0,Obj("PAUSE"),OBJPROP_TEXT,
                   g_paused ? "RETOMAR ENTRADAS" : "PAUSAR ENTRADAS");
   ObjectSetInteger(0,Obj("PAUSE"),OBJPROP_BGCOLOR,
                    g_paused ? C_GREEN : C_YELLOW);
   ObjectSetString(0,Obj("MODE"),OBJPROP_TEXT,"MODO: "+g_mode);
   ObjectSetString(0,Obj("TYPE"),OBJPROP_TEXT,"TIPO: "+g_order_type);
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Validacao e envio de ordens                                      |
//+------------------------------------------------------------------+
bool TradingEnvironmentOK()
{
   if(!InpAllowTrading)
   {
      Print("SUPER COCKPIT: negociacao desativada em InpAllowTrading.");
      return false;
   }
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ||
      !MQLInfoInteger(MQL_TRADE_ALLOWED) ||
      !AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))
   {
      Print("SUPER COCKPIT: habilite Algo Trading e permissao de negociacao.");
      return false;
   }
   if(g_paused)
   {
      Print("SUPER COCKPIT: entradas pausadas.");
      return false;
   }
   int spread=SpreadPoints();
   if(spread>InpMaxSpreadPoints)
   {
      Print("SUPER COCKPIT: spread acima do limite: ",spread,
            " pontos. Limite: ",InpMaxSpreadPoints);
      return false;
   }
   return true;
}

double NormalizeVolumeSafe(double volume)
{
   double vmin=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double vmax=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(step<=0.0) step=0.01;
   volume=MathMax(vmin,MathMin(vmax,volume));
   volume=MathFloor(volume/step+1e-8)*step;
   int digits=2;
   if(step>=1.0) digits=0;
   else if(step>=0.1) digits=1;
   else if(step>=0.01) digits=2;
   else digits=3;
   return NormalizeDouble(volume,digits);
}

bool BuildStops(bool is_buy,double entry,double sl_points,double tp_points,
                double &sl,double &tp)
{
   double point=PointValue();
   long stops_level=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   double min_dist=(double)stops_level*point;
   sl=0.0; tp=0.0;
   if(sl_points>0.0)
   {
      double dist=sl_points*point;
      if(dist<min_dist) dist=min_dist;
      sl=is_buy ? entry-dist : entry+dist;
   }
   if(tp_points>0.0)
   {
      double dist=tp_points*point;
      if(dist<min_dist) dist=min_dist;
      tp=is_buy ? entry+dist : entry-dist;
   }
   int digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   if(sl>0.0) sl=NormalizeDouble(sl,digits);
   if(tp>0.0) tp=NormalizeDouble(tp,digits);
   return true;
}

void PlaceOrder(bool is_buy)
{
   if(!TradingEnvironmentOK()) return;

   double lot=NormalizeVolumeSafe(EditNumber("LOT",0.01));
   double sl_points=EditNumber("SL",300);
   double tp_points=EditNumber("TP",450);
   double distance=EditNumber("DIST",150);
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol,tick)) { Print("SUPER COCKPIT: sem cotacao."); return; }

   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpDeviationPoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetAsyncMode(false);

   bool ok=false;
   double point=PointValue();
   int digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   double entry=0.0,sl=0.0,tp=0.0;

   if(g_order_type=="MARKET")
   {
      entry=is_buy ? tick.ask : tick.bid;
      BuildStops(is_buy,entry,sl_points,tp_points,sl,tp);
      if(is_buy) ok=trade.Buy(lot,_Symbol,0.0,sl,tp,"SUPER COCKPIT BUY");
      else       ok=trade.Sell(lot,_Symbol,0.0,sl,tp,"SUPER COCKPIT SELL");
   }
   else
   {
      long stops_level=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
      double min_distance=MathMax(distance,(double)stops_level+1.0)*point;
      if(g_order_type=="LIMIT")
      {
         entry=is_buy ? tick.ask-min_distance : tick.bid+min_distance;
         BuildStops(is_buy,entry,sl_points,tp_points,sl,tp);
         if(is_buy) ok=trade.BuyLimit(lot,NormalizeDouble(entry,digits),_Symbol,sl,tp,
                                      ORDER_TIME_GTC,0,"SUPER COCKPIT BUY LIMIT");
         else       ok=trade.SellLimit(lot,NormalizeDouble(entry,digits),_Symbol,sl,tp,
                                       ORDER_TIME_GTC,0,"SUPER COCKPIT SELL LIMIT");
      }
      else if(g_order_type=="STOP")
      {
         entry=is_buy ? tick.ask+min_distance : tick.bid-min_distance;
         BuildStops(is_buy,entry,sl_points,tp_points,sl,tp);
         if(is_buy) ok=trade.BuyStop(lot,NormalizeDouble(entry,digits),_Symbol,sl,tp,
                                     ORDER_TIME_GTC,0,"SUPER COCKPIT BUY STOP");
         else       ok=trade.SellStop(lot,NormalizeDouble(entry,digits),_Symbol,sl,tp,
                                      ORDER_TIME_GTC,0,"SUPER COCKPIT SELL STOP");
      }
   }

   if(ok)
      Print("SUPER COCKPIT: ordem enviada. Retcode=",trade.ResultRetcode(),
            " - ",trade.ResultRetcodeDescription());
   else
      Print("SUPER COCKPIT: falha na ordem. Retcode=",trade.ResultRetcode(),
            " - ",trade.ResultRetcodeDescription());
}

void CloseOurPositions(string symbol_filter="")
{
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ||
      !MQLInfoInteger(MQL_TRADE_ALLOWED) ||
      !AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))
   {
      Print("SUPER COCKPIT: negociacao desabilitada; fechamento nao enviado.");
      return;
   }

   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpDeviationPoints);
   trade.SetAsyncMode(false);

   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0 || !PositionSelectByTicket(ticket)) continue;
      string sym=PositionGetString(POSITION_SYMBOL);
      ulong magic=(ulong)PositionGetInteger(POSITION_MAGIC);
      if(InpManageOnlyMagic && magic!=InpMagicNumber) continue;
      if(symbol_filter!="" && sym!=symbol_filter) continue;

      if(!trade.PositionClose(ticket))
         Print("SUPER COCKPIT: falha ao fechar ticket ",ticket,
               ". ",trade.ResultRetcodeDescription());
      else
         Print("SUPER COCKPIT: fechamento solicitado para ticket ",ticket);
   }
}

//+------------------------------------------------------------------+
//| Eventos do Expert Advisor                                        |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpDeviationPoints);
   DeleteByPrefix();
   BuildPanel();
   EventSetTimer(1);
   g_ready=true;
   UpdatePanel();
   Print("SUPER COCKPIT MT5 V1.00 iniciado em ",_Symbol,
         ". Modo inicial MANUAL. Magic=",InpMagicNumber);
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   DeleteByPrefix();
   ChartRedraw(0);
}

void OnTimer()
{
   if(g_ready) UpdatePanel();
}

void OnTick()
{
   // V1: painel e execucao manual. Nenhuma estrategia automatica de entrada.
}

void OnChartEvent(const int id,const long &lparam,const double &dparam,
                  const string &sparam)
{
   if(id!=CHARTEVENT_OBJECT_CLICK) return;

   if(sparam==Obj("MODE"))
   {
      if(g_mode=="MANUAL") g_mode="SEMI";
      else if(g_mode=="SEMI") g_mode="AUTO";
      else g_mode="MANUAL";
   }
   else if(sparam==Obj("PAUSE"))
   {
      g_paused=!g_paused;
   }
   else if(sparam==Obj("TYPE"))
   {
      if(g_order_type=="MARKET") g_order_type="LIMIT";
      else if(g_order_type=="LIMIT") g_order_type="STOP";
      else g_order_type="MARKET";
   }
   else if(sparam==Obj("BUY"))
   {
      PlaceOrder(true);
   }
   else if(sparam==Obj("SELL"))
   {
      PlaceOrder(false);
   }
   else if(sparam==Obj("CLOSE_SYMBOL"))
   {
      CloseOurPositions(_Symbol);
   }
   else if(sparam==Obj("CLOSE_ALL"))
   {
      CloseOurPositions("");
   }

   if(StringFind(sparam,PREFIX)==0)
      ObjectSetInteger(0,sparam,OBJPROP_STATE,false);

   UpdatePanel();
}
