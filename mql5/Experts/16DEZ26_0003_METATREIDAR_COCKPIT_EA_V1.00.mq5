//+------------------------------------------------------------------+
//|                                   METATREIDAR_COCKPIT_EA_V11.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//| MetaTreidar_Cockpit_EA_v1.mq5                                   |
//| EA base: contexto H4/H1, execução M15/M5, painel e gestão        |
//| Versão 1: equity, margem, DD, wins/losses, BE e trailing step   |
//+------------------------------------------------------------------+
#property strict
#property version "1.00"
#property description "MetaTreidar Cockpit EA - versao inicial testavel"

#include <Trade/Trade.mqh>
CTrade trade;

enum ENUM_EXEC_MODE { EXEC_ANALISE=0, EXEC_ALERTA=1, EXEC_AUTO=2 };
enum ENUM_THEME { THEME_CINZA_AMARELO=0, THEME_MONOCROMATICO=1, THEME_DARK=2 };
enum ENUM_ENTRY_MODE { ENTRY_MARKET=0, ENTRY_LIMIT=1, ENTRY_STOP=2 };

input group "=== EXECUCAO E RISCO ==="
input ENUM_EXEC_MODE InpModo = EXEC_ANALISE;
input ENUM_ENTRY_MODE InpTipoEntrada = ENTRY_MARKET; // modo fixo; AUTO escolhe pelo sinal
input bool InpEntradaInteligente = true;
input double InpLote = 0.01;
input bool InpRiscoPercentual = false;
input double InpRiscoPct = 0.50;
input ulong InpMagic = 20261216;
input int InpMaxSpreadPts = 40;
input int InpMaxOperacoesDia = 3;
input int InpCooldownMin = 30;
input double InpMaxDDPct = 10.0;
input bool InpGerenciarTodas = false;
input int InpPendingOffsetPoints = 100;
input int InpMaxPendentes = 3;

input group "=== CONTEXTO E SINAL ==="
input int InpEMArapida = 21;
input int InpEMAlenta = 50;
input ENUM_TIMEFRAMES InpTFContexto = PERIOD_H1;
input ENUM_TIMEFRAMES InpTFExecucao = PERIOD_M15;
input bool InpUsarH4 = true;
input bool InpUsarH1 = true;
input bool InpUsarNivelDiaAnterior = true;
input bool InpUsarOpeningRange = true;
input int InpInicioSessaoUTC = 13;
input int InpMinutosRange = 60;
input int InpGMTServidor = 3;
input double InpMinRR = 2.0;

input group "=== STOP, ALVO, BE E TRAILING ==="
input int InpSLPoints = 300;
input int InpTPPoints = 600;
input bool InpUsarATR = true;
input int InpATRPeriodo = 14;
input double InpSL_ATR = 1.5;
input double InpTP_ATR = 3.0;
input bool InpUsarBE = true;
input int InpBEStartPoints = 300;
input int InpBEOffsetPoints = 10;
input bool InpUsarTrailing = true;
input int InpTrailStartPoints = 400;
input int InpTrailDistancePoints = 200;
input int InpTrailStepPoints = 50;

input group "=== PAINEL ==="
input bool InpMostrarPainel = true;
input ENUM_THEME InpTema = THEME_CINZA_AMARELO;
input ENUM_BASE_CORNER InpCanto = CORNER_LEFT_UPPER;
input int InpX = 12;
input int InpY = 18;
input int InpLargura = 370;
input int InpAltura = 330;

string P="MT_COCKPIT_"+IntegerToString(ChartID())+"_";
int hH4Fast=INVALID_HANDLE,hH4Slow=INVALID_HANDLE,hH1Fast=INVALID_HANDLE,hH1Slow=INVALID_HANDLE,hATR=INVALID_HANDLE;
datetime gLastBar=0,gLastTrade=0,gDay=0;
bool gAuto=false,gPanel=true;
ENUM_THEME gTema;

color BG(){return gTema==THEME_MONOCROMATICO?C'18,18,18':C'14,17,23';}
color FG(){return gTema==THEME_DARK?C'220,230,235':C'215,215,215';}
color ACC(){return gTema==THEME_MONOCROMATICO?clrWhite:clrGold;}
color OKC(){return gTema==THEME_DARK?C'70,190,120':C'145,205,150';}
color ERRC(){return gTema==THEME_MONOCROMATICO?C'190,190,190':C'220,100,100';}

void Label(string id,string text,int y,color c,int fs=9){
 string n=P+id; if(ObjectFind(0,n)<0) ObjectCreate(0,n,OBJ_LABEL,0,0,0);
 ObjectSetInteger(0,n,OBJPROP_CORNER,InpCanto); ObjectSetInteger(0,n,OBJPROP_XDISTANCE,InpX+10);
 ObjectSetInteger(0,n,OBJPROP_YDISTANCE,InpY+y); ObjectSetString(0,n,OBJPROP_TEXT,text);
 ObjectSetString(0,n,OBJPROP_FONT,"Consolas"); ObjectSetInteger(0,n,OBJPROP_FONTSIZE,fs);
 ObjectSetInteger(0,n,OBJPROP_COLOR,c); ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
}
void Button(string id,string text,int x,int y,int w,color bg){
 string n=P+id; if(ObjectFind(0,n)<0) ObjectCreate(0,n,OBJ_BUTTON,0,0,0);
 ObjectSetInteger(0,n,OBJPROP_CORNER,InpCanto); ObjectSetInteger(0,n,OBJPROP_XDISTANCE,InpX+x);
 ObjectSetInteger(0,n,OBJPROP_YDISTANCE,InpY+y); ObjectSetInteger(0,n,OBJPROP_XSIZE,w); ObjectSetInteger(0,n,OBJPROP_YSIZE,22);
 ObjectSetString(0,n,OBJPROP_TEXT,text); ObjectSetInteger(0,n,OBJPROP_BGCOLOR,bg); ObjectSetInteger(0,n,OBJPROP_COLOR,clrWhite);
 ObjectSetString(0,n,OBJPROP_FONT,"Segoe UI"); ObjectSetInteger(0,n,OBJPROP_FONTSIZE,8);
}
void PanelBG(){
 string n=P+"BG"; if(ObjectFind(0,n)<0) ObjectCreate(0,n,OBJ_RECTANGLE_LABEL,0,0,0);
 ObjectSetInteger(0,n,OBJPROP_CORNER,InpCanto); ObjectSetInteger(0,n,OBJPROP_XDISTANCE,InpX);
 ObjectSetInteger(0,n,OBJPROP_YDISTANCE,InpY); ObjectSetInteger(0,n,OBJPROP_XSIZE,InpLargura); ObjectSetInteger(0,n,OBJPROP_YSIZE,InpAltura);
 ObjectSetInteger(0,n,OBJPROP_BGCOLOR,BG()); ObjectSetInteger(0,n,OBJPROP_COLOR,ACC()); ObjectSetInteger(0,n,OBJPROP_BORDER_TYPE,BORDER_FLAT);
 ObjectSetInteger(0,n,OBJPROP_BACK,false);
}

double Val(int h,int shift=1){ double a[1]; if(h==INVALID_HANDLE || CopyBuffer(h,0,shift,1,a)!=1) return 0; return a[0]; }
double ATR(){return MathMax(_Point*10,Val(hATR,1));}
bool NewDay(){datetime d=iTime(_Symbol,PERIOD_D1,0); if(d!=gDay){gDay=d;return true;}return false;}
int DigitsSymbol(){return (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);}

bool HasPosition(){
 for(int i=PositionsTotal()-1;i>=0;i--){ulong t=PositionGetTicket(i);if(!PositionSelectByTicket(t))continue;if(PositionGetString(POSITION_SYMBOL)!=_Symbol)continue;if(!InpGerenciarTodas && PositionGetInteger(POSITION_MAGIC)!=(long)InpMagic)continue;return true;}return false;
}
int CountPending(){
 int n=0;
 for(int i=OrdersTotal()-1;i>=0;i--){ulong t=OrderGetTicket(i);if(t==0)continue;if(OrderGetString(ORDER_SYMBOL)!=_Symbol)continue;if(OrderGetInteger(ORDER_MAGIC)!=(long)InpMagic)continue;n++;}
 return n;
}
int CountToday(){
 datetime from=iTime(_Symbol,PERIOD_D1,0);HistorySelect(from,TimeCurrent());int n=0;
 for(int i=HistoryDealsTotal()-1;i>=0;i--){ulong t=HistoryDealGetTicket(i);if(HistoryDealGetString(t,DEAL_SYMBOL)!=_Symbol)continue;if(HistoryDealGetInteger(t,DEAL_ENTRY)==DEAL_ENTRY_IN && HistoryDealGetInteger(t,DEAL_MAGIC)==(long)InpMagic)n++;}return n;
}
void Stats(int &wins,int &losses,double &pl){
 wins=0;losses=0;pl=0;datetime from=(datetime)0;HistorySelect(from,TimeCurrent());
 for(int i=0;i<HistoryDealsTotal();i++){ulong t=HistoryDealGetTicket(i);if(HistoryDealGetString(t,DEAL_SYMBOL)!=_Symbol)continue;if(HistoryDealGetInteger(t,DEAL_ENTRY)!=DEAL_ENTRY_OUT)continue;double p=HistoryDealGetDouble(t,DEAL_PROFIT)+HistoryDealGetDouble(t,DEAL_SWAP)+HistoryDealGetDouble(t,DEAL_COMMISSION);pl+=p;if(p>0)wins++;if(p<0)losses++;}
}
double PeakEquity(){static double peak=0;double e=AccountInfoDouble(ACCOUNT_EQUITY);if(peak<=0||e>peak)peak=e;return peak;}
double DDpct(){double p=PeakEquity();return p>0?MathMax(0,(p-AccountInfoDouble(ACCOUNT_EQUITY))/p*100):0;}
int Spread(){return (int)MathRound((SymbolInfoDouble(_Symbol,SYMBOL_ASK)-SymbolInfoDouble(_Symbol,SYMBOL_BID))/_Point);}

int Bias(ENUM_TIMEFRAMES tf){
 int f=iMA(_Symbol,tf,InpEMArapida,0,MODE_EMA,PRICE_CLOSE),s=iMA(_Symbol,tf,InpEMAlenta,0,MODE_EMA,PRICE_CLOSE);if(f==INVALID_HANDLE||s==INVALID_HANDLE)return 0;double a=Val(f,1),b=Val(s,1);IndicatorRelease(f);IndicatorRelease(s);return a>b?1:(a<b?-1:0);
}
int ContextBias(){int b4=InpUsarH4?Bias(PERIOD_H4):0,b1=InpUsarH1?Bias(PERIOD_H1):0;if(InpUsarH4&&InpUsarH1&&b4!=b1)return 0;return b1!=0?b1:b4;}

bool OpeningRange(double &hi,double &lo){
 datetime d=iTime(_Symbol,PERIOD_D1,0);datetime st=d+(InpInicioSessaoUTC+InpGMTServidor)*3600;datetime en=st+InpMinutosRange*60;if(TimeCurrent()<en)return false;
 int a=iBarShift(_Symbol,InpTFExecucao,st,false),b=iBarShift(_Symbol,InpTFExecucao,en,false);if(a<0||b<0||a<b)return false;int count=a-b+1;int ih=iHighest(_Symbol,InpTFExecucao,MODE_HIGH,count,b),il=iLowest(_Symbol,InpTFExecucao,MODE_LOW,count,b);if(ih<0||il<0)return false;hi=iHigh(_Symbol,InpTFExecucao,ih);lo=iLow(_Symbol,InpTFExecucao,il);return true;
}
bool Signal(int &dir,double &sl,double &tp){
 dir=0;sl=0;tp=0;int bias=ContextBias();if(bias==0)return false;datetime bt=iTime(_Symbol,InpTFExecucao,1);if(bt==0||bt==gLastBar)return false;gLastBar=bt;
 double c=iClose(_Symbol,InpTFExecucao,1),o=iOpen(_Symbol,InpTFExecucao,1),h=iHigh(_Symbol,InpTFExecucao,1),l=iLow(_Symbol,InpTFExecucao,1);double risk=InpUsarATR?ATR()*InpSL_ATR:InpSLPoints*_Point;double reward=InpUsarATR?ATR()*InpTP_ATR:InpTPPoints*_Point;
 double hi=0,lo=0;bool hasOR=!InpUsarOpeningRange||OpeningRange(hi,lo);if(!hasOR)return false;
 double yhi=iHigh(_Symbol,PERIOD_D1,1),ylo=iLow(_Symbol,PERIOD_D1,1);
 if(bias>0 && c>o && (!InpUsarOpeningRange||c>hi) && (!InpUsarNivelDiaAnterior||c<yhi)){dir=1;sl=l-risk*0.15;tp=InpUsarNivelDiaAnterior&&yhi>c?yhi:c+reward;}
 if(bias<0 && c<o && (!InpUsarOpeningRange||c<lo) && (!InpUsarNivelDiaAnterior||c>ylo)){dir=-1;sl=h+risk*0.15;tp=InpUsarNivelDiaAnterior&&ylo<c?ylo:c-reward;}
 double entry=dir>0?SymbolInfoDouble(_Symbol,SYMBOL_ASK):SymbolInfoDouble(_Symbol,SYMBOL_BID);if(dir==0)return false;if(dir>0&&(tp-entry)<=InpMinRR*(entry-sl))return false;if(dir<0&&(entry-tp)<=InpMinRR*(sl-entry))return false;return true;
}
double LotsByRisk(double entry,double sl){if(!InpRiscoPercentual)return InpLote;double riskMoney=AccountInfoDouble(ACCOUNT_EQUITY)*InpRiscoPct/100.0;double tv=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE),ts=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);if(tv<=0||ts<=0)return InpLote;double lossPerLot=MathAbs(entry-sl)/ts*tv;double v=lossPerLot>0?riskMoney/lossPerLot:InpLote;double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP),minv=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN),maxv=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);v=MathFloor(v/step)*step;return NormalizeDouble(MathMax(minv,MathMin(maxv,v)),2);}
string EntryName(ENUM_ENTRY_MODE m){if(m==ENTRY_LIMIT)return "LIMIT";if(m==ENTRY_STOP)return "STOP";return "MARKET";}
void OpenTrade(int dir,double sl,double tp){
 if(InpModo!=EXEC_AUTO||!gAuto)return;if(HasPosition()||CountToday()>=InpMaxOperacoesDia||Spread()>InpMaxSpreadPts||DDpct()>=InpMaxDDPct)return;if(gLastTrade>0&&(TimeCurrent()-gLastTrade)<InpCooldownMin*60)return;
 if(InpTipoEntrada!=ENTRY_MARKET&&CountPending()>=InpMaxPendentes)return;
 double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK),bid=SymbolInfoDouble(_Symbol,SYMBOL_BID),p=dir>0?ask:bid;
 double offset=MathMax((double)InpPendingOffsetPoints*_Point,(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point+Spread()*_Point);
 ENUM_ENTRY_MODE mode=InpTipoEntrada;
 if(InpEntradaInteligente){
   double o=iOpen(_Symbol,InpTFExecucao,1),c=iClose(_Symbol,InpTFExecucao,1),h=iHigh(_Symbol,InpTFExecucao,1),l=iLow(_Symbol,InpTFExecucao,1);
   double body=MathMax(_Point,MathAbs(c-o));
   bool rompAlta=(c>iHigh(_Symbol,InpTFExecucao,2));
   bool rompBaixa=(c<iLow(_Symbol,InpTFExecucao,2));
   bool fechamentoForteAlta=(c>o && (h-c)<=body*0.20);
   bool fechamentoForteBaixa=(c<o && (c-l)<=body*0.20);
   if(dir>0) mode=fechamentoForteAlta?ENTRY_MARKET:(rompAlta?ENTRY_STOP:ENTRY_LIMIT);
   else mode=fechamentoForteBaixa?ENTRY_MARKET:(rompBaixa?ENTRY_STOP:ENTRY_LIMIT);
 }
 double entry=p;if(mode==ENTRY_LIMIT)entry=dir>0?bid-offset:ask+offset;if(mode==ENTRY_STOP)entry=dir>0?ask+offset:bid-offset;
 double riskDist=MathAbs(p-sl);if(mode!=ENTRY_MARKET){sl=dir>0?entry-riskDist:entry+riskDist;tp=dir>0?entry+MathAbs(tp-p):entry-MathAbs(tp-p);}
 double lot=LotsByRisk(entry,sl);int d=DigitsSymbol();entry=NormalizeDouble(entry,d);sl=NormalizeDouble(sl,d);tp=NormalizeDouble(tp,d);trade.SetExpertMagicNumber(InpMagic);trade.SetDeviationInPoints(20);trade.SetTypeFillingBySymbol(_Symbol);bool ok=false;
 if(mode==ENTRY_MARKET)ok=dir>0?trade.Buy(lot,_Symbol,ask,sl,tp,"MetaTreidar MARKET"):trade.Sell(lot,_Symbol,bid,sl,tp,"MetaTreidar MARKET");
 if(mode==ENTRY_LIMIT)ok=dir>0?trade.BuyLimit(lot,entry,_Symbol,sl,tp,ORDER_TIME_GTC,0,"MetaTreidar LIMIT"):trade.SellLimit(lot,entry,_Symbol,sl,tp,ORDER_TIME_GTC,0,"MetaTreidar LIMIT");
 if(mode==ENTRY_STOP)ok=dir>0?trade.BuyStop(lot,entry,_Symbol,sl,tp,ORDER_TIME_GTC,0,"MetaTreidar STOP"):trade.SellStop(lot,entry,_Symbol,sl,tp,ORDER_TIME_GTC,0,"MetaTreidar STOP");
 if(ok){gLastTrade=TimeCurrent();PrintFormat("Entrada %s %s lote %.2f preco %.*f",dir>0?"BUY":"SELL",EntryName(mode),lot,d,entry);}
 else PrintFormat("Falha entrada %s retcode %d",EntryName(mode),trade.ResultRetcode());
}
void Manage(){
 int d=DigitsSymbol();for(int i=PositionsTotal()-1;i>=0;i--){ulong t=PositionGetTicket(i);if(!PositionSelectByTicket(t)||PositionGetString(POSITION_SYMBOL)!=_Symbol)continue;if(!InpGerenciarTodas&&PositionGetInteger(POSITION_MAGIC)!=(long)InpMagic)continue;long type=PositionGetInteger(POSITION_TYPE);double open=PositionGetDouble(POSITION_PRICE_OPEN),sl=PositionGetDouble(POSITION_SL),tp=PositionGetDouble(POSITION_TP);double cur=type==POSITION_TYPE_BUY?SymbolInfoDouble(_Symbol,SYMBOL_BID):SymbolInfoDouble(_Symbol,SYMBOL_ASK);double prof=type==POSITION_TYPE_BUY?(cur-open)/_Point:(open-cur)/_Point;double ns=sl;
  if(InpUsarBE&&prof>=InpBEStartPoints){ns=type==POSITION_TYPE_BUY?open+InpBEOffsetPoints*_Point:open-InpBEOffsetPoints*_Point;}
  if(InpUsarTrailing&&prof>=InpTrailStartPoints){double trail=type==POSITION_TYPE_BUY?cur-InpTrailDistancePoints*_Point:cur+InpTrailDistancePoints*_Point;if(type==POSITION_TYPE_BUY&&trail>ns+InpTrailStepPoints*_Point)ns=trail;if(type==POSITION_TYPE_SELL&&(ns==0||trail<ns-InpTrailStepPoints*_Point))ns=trail;}
  ns=NormalizeDouble(ns,d);if(type==POSITION_TYPE_BUY&&(sl==0||ns>sl+_Point)&&ns<cur)trade.PositionModify(t,ns,tp);if(type==POSITION_TYPE_SELL&&(sl==0||ns<sl-_Point)&&ns>cur)trade.PositionModify(t,ns,tp);
 }
}
void Draw(){
 if(!gPanel||!InpMostrarPainel){ObjectsDeleteAll(0,P);return;}PanelBG();int w,l;double pl;Stats(w,l,pl);double eq=AccountInfoDouble(ACCOUNT_EQUITY),bal=AccountInfoDouble(ACCOUNT_BALANCE),mar=AccountInfoDouble(ACCOUNT_MARGIN),free=AccountInfoDouble(ACCOUNT_MARGIN_FREE);int dir;double sl,tp;bool sig=Signal(dir,sl,tp);int bias=ContextBias();
 string mode=InpModo==EXEC_AUTO?(gAuto?"AUTO ON":"AUTO OFF"):(InpModo==EXEC_ALERTA?"ALERTAS":"ANALISE");
 Label("H0","METATREIDAR COCKPIT EA v1.00",8,ACC(),10);Label("H1",_Symbol+" | Contexto "+(bias>0?"ALTA":bias<0?"BAIXA":"NEUTRO")+" | "+mode,28,FG());
 Label("H2",StringFormat("Balance %+.2f | Equity %+.2f",bal,eq),48,FG());Label("H3",StringFormat("Margem %.2f | Livre %.2f",mar,free),66,FG());Label("H4",StringFormat("DD %.2f%% | Spread %d pts",DDpct(),Spread()),84,DDpct()>=InpMaxDDPct?ERRC():FG());
 Label("H5",StringFormat("Wins %d | Loss %d | P/L %+.2f",w,l,pl),102,pl>=0?OKC():ERRC());Label("H6",StringFormat("Hoje %d/%d | Cooldown %s",CountToday(),InpMaxOperacoesDia,gLastTrade==0?"OK":TimeToString((datetime)MathMax(0,InpCooldownMin*60-(TimeCurrent()-gLastTrade)),TIME_MINUTES)),120,FG());
 Label("H7",sig?(dir>0?"SINAL: COMPRA VALIDADA":"SINAL: VENDA VALIDADA"):"SINAL: aguardando confluencia",144,sig?ACC():FG(),9);Label("H8",StringFormat("BE %s | Trail %s | Step %d pts | Entrada %s",InpUsarBE?"ON":"OFF",InpUsarTrailing?"ON":"OFF",InpTrailStepPoints,InpEntradaInteligente?"AUTO":EntryName(InpTipoEntrada)),164,FG());
 Button("AUTO",gAuto?"AUTO [ON]":"AUTO [OFF]",10,190,105,gAuto?C'45,120,70':C'65,65,70');Button("ANALISE","ANALISE",120,190,105,C'70,70,75');Button("CORES","CORES",230,190,105,ACC());Button("FECHAR","FECHAR LUCRO",10,218,105,C'50,105,65');Button("BE","APLICAR BE",120,218,105,C'130,100,20');Button("ZERAR","ZERAR",230,218,105,C'125,45,45');
 Label("H9","H4/H1 contexto | M15/M5 execucao | OR primeira hora",260,FG(),8);Label("H10","Teste em demo antes de usar capital real",278,ERRC(),8);ChartRedraw();
}
void CloseAll(bool onlyProfit){for(int i=PositionsTotal()-1;i>=0;i--){ulong t=PositionGetTicket(i);if(!PositionSelectByTicket(t)||PositionGetString(POSITION_SYMBOL)!=_Symbol)continue;if(!InpGerenciarTodas&&PositionGetInteger(POSITION_MAGIC)!=(long)InpMagic)continue;if(!onlyProfit||PositionGetDouble(POSITION_PROFIT)>0)trade.PositionClose(t);}}
void ForceBE(){for(int i=PositionsTotal()-1;i>=0;i--){ulong t=PositionGetTicket(i);if(!PositionSelectByTicket(t)||PositionGetString(POSITION_SYMBOL)!=_Symbol)continue;double op=PositionGetDouble(POSITION_PRICE_OPEN),tp=PositionGetDouble(POSITION_TP);long ty=PositionGetInteger(POSITION_TYPE);double ns=NormalizeDouble(ty==POSITION_TYPE_BUY?op+InpBEOffsetPoints*_Point:op-InpBEOffsetPoints*_Point,DigitsSymbol());trade.PositionModify(t,ns,tp);}}

int OnInit(){
 gTema=InpTema;
 hH4Fast=iMA(_Symbol,PERIOD_H4,InpEMArapida,0,MODE_EMA,PRICE_CLOSE);hH4Slow=iMA(_Symbol,PERIOD_H4,InpEMAlenta,0,MODE_EMA,PRICE_CLOSE);hH1Fast=iMA(_Symbol,PERIOD_H1,InpEMArapida,0,MODE_EMA,PRICE_CLOSE);hH1Slow=iMA(_Symbol,PERIOD_H1,InpEMAlenta,0,MODE_EMA,PRICE_CLOSE);hATR=iATR(_Symbol,InpTFExecucao,InpATRPeriodo);if(hATR==INVALID_HANDLE)return INIT_FAILED;gDay=iTime(_Symbol,PERIOD_D1,0);EventSetTimer(1);Draw();return INIT_SUCCEEDED;}
void OnDeinit(const int reason){EventKillTimer();if(hH4Fast!=INVALID_HANDLE)IndicatorRelease(hH4Fast);if(hH4Slow!=INVALID_HANDLE)IndicatorRelease(hH4Slow);if(hH1Fast!=INVALID_HANDLE)IndicatorRelease(hH1Fast);if(hH1Slow!=INVALID_HANDLE)IndicatorRelease(hH1Slow);if(hATR!=INVALID_HANDLE)IndicatorRelease(hATR);ObjectsDeleteAll(0,P);}
void OnTick(){Manage();if(NewDay())gLastBar=0;int dir;double sl,tp;if(Signal(dir,sl,tp))OpenTrade(dir,sl,tp);Draw();}
void OnTimer(){Manage();Draw();}
void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam){if(id!=CHARTEVENT_OBJECT_CLICK)return;if(sparam==P+"AUTO")gAuto=!gAuto;if(sparam==P+"ANALISE")gAuto=false;if(sparam==P+"CORES"){gTema=(ENUM_THEME)(((int)gTema+1)%3);}if(sparam==P+"FECHAR")CloseAll(true);if(sparam==P+"ZERAR")CloseAll(false);if(sparam==P+"BE")ForceBE();Draw();}
//+------------------------------------------------------------------+
