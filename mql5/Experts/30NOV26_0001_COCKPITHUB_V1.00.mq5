//+------------------------------------------------------------------+
//| CockpitHub.mq5                                                   |
//| Hub visual e operacional - primeira versão de testes             |
//|                                                                  |
//| Esta versão centraliza o painel e a execução manual protegida.   |
//| Os motores SVMKR/SMC continuam disponíveis nos EAs separados.   |
//+------------------------------------------------------------------+
#property strict
#property version   "1.00"
#property description "CockpitHub: painel visual operacional para testes no MT5"

#include <Trade/Trade.mqh>

CTrade g_trade;

input group "Execução e segurança"
input bool   InpEnableTrading      = false;       // Deve ser true para enviar ordens
input bool   InpDemoConfirmation   = true;        // Exige habilitação explícita no gráfico
input double InpLots               = 0.01;        // Volume inicial
input int    InpStopLossPoints     = 300;         // Stop Loss em pontos
input int    InpTakeProfitPoints   = 600;         // Take Profit em pontos
input ulong  InpMagic              = 99001;        // Magic number do Hub
input int    InpMaxSpreadPoints    = 50;          // Spread máximo permitido
input bool   InpOnePositionOnly   = true;        // Uma posição do Hub por símbolo

input group "Painel"
input int    InpPanelX             = 20;
input int    InpPanelY             = 30;
input int    InpPanelWidth         = 360;
input int    InpPanelHeight        = 300;
input color  InpPanelColor         = C'20,26,38';
input color  InpHeaderColor        = C'31,41,58';
input color  InpAccentColor        = C'59,130,246';
input color  InpTextColor          = clrWhite;
input int    InpTimerMs            = 250;

#define PFX "RC_HUB_"
#define OBJ_PANEL       PFX "PANEL"
#define OBJ_HEADER      PFX "HEADER"
#define OBJ_TITLE       PFX "TITLE"
#define OBJ_STATUS      PFX "STATUS"
#define OBJ_SYMBOL      PFX "SYMBOL"
#define OBJ_PRICE       PFX "PRICE"
#define OBJ_SPREAD      PFX "SPREAD"
#define OBJ_POSITION    PFX "POSITION"
#define OBJ_RESULT      PFX "RESULT"
#define OBJ_HINT        PFX "HINT"
#define BTN_BUY         PFX "BTN_BUY"
#define BTN_SELL        PFX "BTN_SELL"
#define BTN_CLOSE       PFX "BTN_CLOSE"
#define BTN_PAUSE       PFX "BTN_PAUSE"
#define BTN_KILL        PFX "BTN_KILL"
#define BTN_COLLAPSE    PFX "BTN_COLLAPSE"
#define OBJ_MODULES     PFX "MODULES"
#define OBJ_FOOTER      PFX "FOOTER"

int  g_x, g_y, g_w, g_h;
bool g_collapsed = false;
bool g_paused = false;
bool g_killSwitch = false;
bool g_dragging = false;
int  g_dragOffsetX = 0;
int  g_dragOffsetY = 0;
string g_result = "Aguardando teste";
datetime g_lastAction = 0;

string S(const double v, const int digits=2) { return DoubleToString(v, digits); }

void SetCommon(const string name, const int x, const int y, const int w, const int h,
               const color bg, const color border=clrNONE)
  {
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,name,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,bg);
   ObjectSetInteger(0,name,OBJPROP_BORDER_COLOR,(border==clrNONE ? bg : border));
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
  }

void MakeRect(const string name,const int x,const int y,const int w,const int h,const color bg)
  {
   if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_RECTANGLE_LABEL,0,0,0);
   SetCommon(name,x,y,w,h,bg,InpHeaderColor);
  }

void MakeLabel(const string name,const string text,const int x,const int y,
               const int size,const color col,const bool selectable=false)
  {
   if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,size);
   ObjectSetInteger(0,name,OBJPROP_COLOR,col);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,selectable);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
   ObjectSetString(0,name,OBJPROP_FONT,"Arial");
   ObjectSetString(0,name,OBJPROP_TEXT,text);
  }

void MakeButton(const string name,const string text,const int x,const int y,
                const int w,const int h,const color bg)
  {
   if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_BUTTON,0,0,0);
   SetCommon(name,x,y,w,h,bg,InpHeaderColor);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,9);
   ObjectSetInteger(0,name,OBJPROP_COLOR,InpTextColor);
   ObjectSetInteger(0,name,OBJPROP_STATE,false);
   ObjectSetString(0,name,OBJPROP_TEXT,text);
  }

void PlaceAll()
  {
   g_x=MathMax(0,g_x); g_y=MathMax(0,g_y);
   MakeRect(OBJ_PANEL,g_x,g_y,g_w,g_collapsed ? 34 : g_h,InpPanelColor);
   MakeRect(OBJ_HEADER,g_x,g_y,g_w,34,InpHeaderColor);
   ObjectSetInteger(0,OBJ_HEADER,OBJPROP_SELECTABLE,true);
   ObjectSetInteger(0,OBJ_HEADER,OBJPROP_SELECTED,false);
   MakeLabel(OBJ_TITLE,"COCKPIT HUB  |  MT5",g_x+12,g_y+9,10,InpTextColor,true);
   MakeButton(BTN_COLLAPSE,g_collapsed ? ">" : "_",g_x+g_w-30,g_y+5,24,23,InpAccentColor);

   if(g_collapsed)
     {
      string hidden[]={OBJ_STATUS,OBJ_SYMBOL,OBJ_PRICE,OBJ_SPREAD,OBJ_POSITION,OBJ_RESULT,OBJ_HINT,
                       BTN_BUY,BTN_SELL,BTN_CLOSE,BTN_PAUSE,BTN_KILL,OBJ_MODULES,OBJ_FOOTER};
      for(int i=0;i<ArraySize(hidden);i++) ObjectSetInteger(0,hidden[i],OBJPROP_HIDDEN,true);
      ChartRedraw();
      return;
     }

   MakeLabel(OBJ_STATUS,"STATUS: aguardando",g_x+12,g_y+48,10,clrDeepSkyBlue);
   MakeLabel(OBJ_SYMBOL,"Ativo: --",g_x+12,g_y+70,9,InpTextColor);
   MakeLabel(OBJ_PRICE,"Bid/Ask: --",g_x+12,g_y+89,9,InpTextColor);
   MakeLabel(OBJ_SPREAD,"Spread: --",g_x+190,g_y+89,9,InpTextColor);
   MakeLabel(OBJ_POSITION,"Posição: nenhuma",g_x+12,g_y+108,9,InpTextColor);
   MakeLabel(OBJ_RESULT,g_result,g_x+12,g_y+127,9,clrGold);
   MakeLabel(OBJ_MODULES,"MÓDULOS VISUAIS",g_x+12,g_y+153,9,clrSilver);
   MakeLabel(OBJ_HINT,"Mestre | SVMKR | SMC/Felipe | Total",g_x+12,g_y+171,8,clrSilver);

   MakeButton(BTN_BUY,"BUY",g_x+12,g_y+202,76,30,clrSeaGreen);
   MakeButton(BTN_SELL,"SELL",g_x+94,g_y+202,76,30,clrIndianRed);
   MakeButton(BTN_CLOSE,"CLOSE",g_x+176,g_y+202,76,30,clrDimGray);
   MakeButton(BTN_PAUSE,g_paused ? "CONTINUAR" : "PAUSAR",g_x+12,g_y+239,112,27,g_paused ? clrDarkGreen : clrSlateGray);
   MakeButton(BTN_KILL,g_killSwitch ? "KILL: ON" : "KILL-SWITCH",g_x+132,g_y+239,120,27,g_killSwitch ? clrMaroon : clrDarkRed);
   MakeLabel(OBJ_FOOTER,InpEnableTrading ? "OPERAÇÃO HABILITADA: confirme no demo" : "MODO SEGURO: operações bloqueadas",g_x+12,g_y+279,8,InpEnableTrading ? clrOrange : clrLightGreen);
   ChartRedraw();
  }

void UpdatePanel()
  {
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   long spread=(point>0 ? (long)MathRound((ask-bid)/point) : 0);
   ObjectSetString(0,OBJ_SYMBOL,OBJPROP_TEXT,"Ativo: "+_Symbol+" | TF: "+EnumToString((ENUM_TIMEFRAMES)_Period));
   ObjectSetString(0,OBJ_PRICE,OBJPROP_TEXT,"Bid/Ask: "+S(bid,_Digits)+" / "+S(ask,_Digits));
   ObjectSetString(0,OBJ_SPREAD,OBJPROP_TEXT,"Spread: "+IntegerToString((int)spread)+" pts");
   string status=g_killSwitch ? "STATUS: KILL-SWITCH ATIVO" : (g_paused ? "STATUS: PAUSADO" : (InpEnableTrading ? "STATUS: operacional" : "STATUS: somente análise"));
   color statusColor=g_killSwitch ? clrRed : (g_paused ? clrOrange : (InpEnableTrading ? clrYellow : clrDeepSkyBlue));
   ObjectSetString(0,OBJ_STATUS,OBJPROP_TEXT,status);
   ObjectSetInteger(0,OBJ_STATUS,OBJPROP_COLOR,statusColor);
   ObjectSetString(0,OBJ_RESULT,OBJPROP_TEXT,g_result);
   if(g_collapsed) return;
   ObjectSetString(0,OBJ_POSITION,OBJPROP_TEXT,PositionSummary());
  }

string PositionSummary()
  {
   string text="Posição: nenhuma";
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0 || !PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      ENUM_POSITION_TYPE type=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      text="Posição: "+(type==POSITION_TYPE_BUY ? "BUY " : "SELL ")+
           S(PositionGetDouble(POSITION_VOLUME),2)+" | P/L "+S(PositionGetDouble(POSITION_PROFIT),2);
      break;
     }
   return text;
  }

bool TradingAllowed()
  {
   if(!InpEnableTrading) { g_result="Bloqueado: InpEnableTrading=false"; return false; }
   if(g_paused) { g_result="Bloqueado: painel pausado"; return false; }
   if(g_killSwitch) { g_result="Bloqueado: kill-switch ativo"; return false; }
   if(InpDemoConfirmation && AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO)
     { g_result="Bloqueado: confirmação exige conta DEMO"; return false; }
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID), ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   long spread=(point>0 ? (long)MathRound((ask-bid)/point) : 0);
   if(spread>InpMaxSpreadPoints) { g_result="Bloqueado: spread acima do limite"; return false; }
   if(InpOnePositionOnly && PositionSelect(_Symbol))
     {
      if((ulong)PositionGetInteger(POSITION_MAGIC)==InpMagic)
        { g_result="Bloqueado: já existe posição do Hub"; return false; }
     }
   return true;
  }

double NormalizeVolume(double lots)
  {
   double minv=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double maxv=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   lots=MathMax(minv,MathMin(maxv,lots));
   if(step>0) lots=MathFloor(lots/step)*step;
   return NormalizeDouble(lots,2);
  }

void SendOrder(const bool isBuy)
  {
   if(!TradingAllowed()) { UpdatePanel(); return; }
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   int digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   double price=isBuy ? SymbolInfoDouble(_Symbol,SYMBOL_ASK) : SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double sl=isBuy ? price-InpStopLossPoints*point : price+InpStopLossPoints*point;
   double tp=isBuy ? price+InpTakeProfitPoints*point : price-InpTakeProfitPoints*point;
   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetDeviationInPoints(20);
   bool ok=isBuy ? g_trade.Buy(NormalizeVolume(InpLots),_Symbol,0,NormalizeDouble(sl,digits),NormalizeDouble(tp,digits),"CockpitHub BUY")
                 : g_trade.Sell(NormalizeVolume(InpLots),_Symbol,0,NormalizeDouble(sl,digits),NormalizeDouble(tp,digits),"CockpitHub SELL");
   if(ok) g_result=(isBuy ? "BUY enviada" : "SELL enviada")+" | ticket "+IntegerToString((int)g_trade.ResultOrder());
   else g_result="Falha: "+g_trade.ResultRetcodeDescription();
   g_lastAction=TimeCurrent();
   UpdatePanel();
  }

void CloseHubPositions()
  {
   int closed=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0 || !PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      g_trade.SetExpertMagicNumber(InpMagic);
      if(g_trade.PositionClose(ticket)) closed++;
     }
   g_result="Posições fechadas: "+IntegerToString(closed);
   UpdatePanel();
  }

void DeleteObjects()
  {
   ObjectsDeleteAll(0,PFX);
  }

int OnInit()
  {
   g_x=InpPanelX; g_y=InpPanelY; g_w=InpPanelWidth; g_h=InpPanelHeight;
   g_trade.SetExpertMagicNumber(InpMagic);
   PlaceAll();
   EventSetMillisecondTimer(MathMax(100,InpTimerMs));
   Print("CockpitHub iniciado. Trading habilitado: ",InpEnableTrading);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   DeleteObjects();
  }

void OnTick()
  {
   UpdatePanel();
  }

void OnTimer()
  {
   UpdatePanel();
  }

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
  {
   if(id==CHARTEVENT_OBJECT_CLICK)
     {
      if(sparam==BTN_COLLAPSE) { g_collapsed=!g_collapsed; PlaceAll(); return; }
      if(sparam==BTN_BUY)  { SendOrder(true); return; }
      if(sparam==BTN_SELL) { SendOrder(false); return; }
      if(sparam==BTN_CLOSE) { CloseHubPositions(); return; }
      if(sparam==BTN_PAUSE) { g_paused=!g_paused; g_result=g_paused ? "Painel pausado" : "Painel retomado"; PlaceAll(); return; }
      if(sparam==BTN_KILL) { g_killSwitch=!g_killSwitch; g_result=g_killSwitch ? "KILL-SWITCH ativado" : "KILL-SWITCH desativado"; PlaceAll(); return; }
     }
   if(id==CHARTEVENT_OBJECT_DRAG && sparam==OBJ_HEADER)
     {
      g_x=(int)ObjectGetInteger(0,OBJ_HEADER,OBJPROP_XDISTANCE);
      g_y=(int)ObjectGetInteger(0,OBJ_HEADER,OBJPROP_YDISTANCE);
      PlaceAll();
     }
   if(id==CHARTEVENT_MOUSE_MOVE && g_dragging)
     {
      if((uint)dparam & 1)
        {
         g_x=(int)lparam-g_dragOffsetX;
         g_y=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS,0)-(int)dparam-g_dragOffsetY;
         PlaceAll();
        }
      else g_dragging=false;
     }
  }
//+------------------------------------------------------------------+
