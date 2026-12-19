//+------------------------------------------------------------------+
//|                                          0011_SVMKR_MAPO_GPT.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
from pathlib import Path

mapo = r'''//+------------------------------------------------------------------+
//|                                                   SVMKR_MAPO.mq5 |
//| MAPO - Moving Averages Proximity Oscillator (MT5 port)           |
//| Original concept: LuxAlgo, CC BY-NC-SA 4.0                       |
//| Non-commercial use; retain attribution and share alike.          |
//+------------------------------------------------------------------+
#property copyright "LuxAlgo concept - MT5 port"
#property version   "1.00"
#property indicator_separate_window
#property indicator_buffers 3
#property indicator_plots   2
#property indicator_label1  "Price Above MAs"
#property indicator_type1   DRAW_COLOR_HISTOGRAM
#property indicator_color1  clrTomato,clrTurquoise
#property indicator_width1  3
#property indicator_label2  "Proximity Index"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrCornflowerBlue
#property indicator_width2  2
#property indicator_level1  80
#property indicator_level2  50
#property indicator_level3  20
#property indicator_levelcolor clrDimGray
#property indicator_levelstyle STYLE_DOT

input int                InpMinimumLength = 5;
input int                InpMaximumLength = 100;
input int                InpSmooth        = 3;
input bool               InpNormalized    = true;
input ENUM_APPLIED_PRICE InpSource        = PRICE_CLOSE;

double PerBuffer[];
double ColorBuffer[];
double LenBuffer[];

double Applied(const int i,const double &open[],const double &high[],
               const double &low[],const double &close[])
{
   switch(InpSource)
   {
      case PRICE_OPEN:     return open[i];
      case PRICE_HIGH:     return high[i];
      case PRICE_LOW:      return low[i];
      case PRICE_MEDIAN:   return (high[i]+low[i])*0.5;
      case PRICE_TYPICAL:  return (high[i]+low[i]+close[i])/3.0;
      case PRICE_WEIGHTED: return (high[i]+low[i]+2.0*close[i])/4.0;
      default:             return close[i];
   }
}

int OnInit()
{
   if(InpMinimumLength<1 || InpMaximumLength<InpMinimumLength || InpSmooth<1)
      return INIT_PARAMETERS_INCORRECT;
   SetIndexBuffer(0,PerBuffer,INDICATOR_DATA);
   SetIndexBuffer(1,ColorBuffer,INDICATOR_COLOR_INDEX);
   SetIndexBuffer(2,LenBuffer,INDICATOR_DATA);
   ArraySetAsSeries(PerBuffer,true);
   ArraySetAsSeries(ColorBuffer,true);
   ArraySetAsSeries(LenBuffer,true);
   IndicatorSetString(INDICATOR_SHORTNAME,"MAPO ["+
                      IntegerToString(InpMinimumLength)+","+
                      IntegerToString(InpMaximumLength)+"]");
   IndicatorSetDouble(INDICATOR_MINIMUM,0.0);
   IndicatorSetDouble(INDICATOR_MAXIMUM,100.0);
   return INIT_SUCCEEDED;
}

int OnCalculate(const int rates_total,const int prev_calculated,
                const datetime &time[],const double &open[],
                const double &high[],const double &low[],
                const double &close[],const long &tick_volume[],
                const long &volume[],const int &spread[])
{
   int need=InpMaximumLength+InpSmooth+3;
   if(rates_total<need) return 0;

   ArraySetAsSeries(time,true);
   ArraySetAsSeries(open,true);
   ArraySetAsSeries(high,true);
   ArraySetAsSeries(low,true);
   ArraySetAsSeries(close,true);

   static double rawPer[],rawLen[];
   ArrayResize(rawPer,rates_total);
   ArrayResize(rawLen,rates_total);
   ArraySetAsSeries(rawPer,true);
   ArraySetAsSeries(rawLen,true);

   // Calculate from older bars toward the current bar.
   for(int i=rates_total-InpMaximumLength-2;i>=0;i--)
   {
      double per=0.0;
      double best=DBL_MAX;
      double bestLen=InpMinimumLength;
      for(int length=InpMinimumLength;length<=InpMaximumLength;length++)
      {
         double sum=0.0;
         for(int k=1;k<=length;k++)
            sum+=Applied(i+k,open,high,low,close);
         double ma=sum/length;
         if(Applied(i,open,high,low,close)>ma) per+=1.0;
         double distance=MathAbs(Applied(i,open,high,low,close)-ma);
         if(distance<=best)
         {
            best=distance;
            bestLen=length;
         }
      }
      rawPer[i]=per;
      rawLen[i]=bestLen;
   }

   for(int i=rates_total-InpMaximumLength-InpSmooth-2;i>=0;i--)
   {
      double p=0.0,l=0.0;
      for(int k=0;k<InpSmooth;k++)
      {
         p+=rawPer[i+k];
         l+=rawLen[i+k];
      }
      p/=InpSmooth;
      l/=InpSmooth;
      if(InpNormalized)
      {
         l=(l-InpMinimumLength)/
           (InpMaximumLength-InpMinimumLength+1.0)*100.0;
         p=p/(InpMaximumLength-InpMinimumLength+1.0)*100.0;
      }
      else
         p+=InpMinimumLength;
      PerBuffer[i]=p;
      LenBuffer[i]=l;
      ColorBuffer[i]=(p>=50.0 ? 1.0 : 0.0);
   }
   return rates_total;
}
'''
ea = r'''//+------------------------------------------------------------------+
//|                                           SVMKR_UT_HMA_ORB_EA.mq5|
//| Integrated UT Bot + Hull MA + ORB + MAPO trading robot           |
//| MAPO visual indicator: compile SVMKR_MAPO.mq5 first.              |
//+------------------------------------------------------------------+
#property copyright "SVMKR integrated MT5 EA"
#property version   "1.00"
#property strict

#include <Trade/Trade.mqh>
CTrade trade;

//--------------------------- SIGNALS --------------------------------
input group "=== UT BOT ==="
input double InpUTKeyValue=3.0;
input int    InpUTATRPeriod=1;
input bool   InpHeikinAshi=false;

input group "=== HULL MOVING AVERAGE ==="
input int    InpHMAPeriod=31;
input bool   InpUseHMAFilter=true;

input group "=== ORB ==="
input int    InpORBMinutes=5;
input string InpORBSessionStart="10:10";
input string InpORBSessionEnd="10:15";
input bool   InpUseORBFilter=false;
input bool   InpPlotORB=true;

input group "=== MAPO ==="
input int    InpMAPOMinimum=5;
input int    InpMAPOMaximum=100;
input int    InpMAPOSmooth=3;
input bool   InpMAPONormalized=true;
input bool   InpUseMAPOFilter=true;
input bool   InpAttachMAPO=true;

input group "=== EXECUCAO ==="
input bool   InpAutoTrading=true;
input bool   InpAllowBuy=true;
input bool   InpAllowSell=true;
input bool   InpOnePositionPerSymbol=true;
input bool   InpCloseOnReverse=true;
input ENUM_ORDER_TYPE InpEntryType=ORDER_TYPE_BUY; // Market is used by default; pending mode below controls pending orders.
input bool   InpUsePendingEntry=false;
input int    InpPendingDistancePoints=100;
input double InpLots=0.01;
input ulong  InpMagic=4733618;
input int    InpDeviationPoints=20;
input int    InpMaxSpreadPoints=0; // 0 = disabled
input int    InpCooldownSeconds=300;

input group "=== STOP / ALVOS ==="
input bool   InpUseStopLoss=true;
input int    InpStopLossPoints=500;
input bool   InpUseTakeProfit=true;
input int    InpTakeProfitPoints=500;
input bool   InpUseTrailing=true;
input int    InpTrailingStartPoints=300;
input int    InpTrailingDistancePoints=200;
input int    InpTrailingStepPoints=50;
input double InpDailyLossLimitPercent=3.5;
input double InpDailyProfitTargetPercent=5.0;
input bool   InpCloseAtDailyLimit=true;

input group "=== PAINEL ==="
input bool   InpShowPanel=true;
input int    InpPanelX=15;
input int    InpPanelY=25;

int atrHandle=INVALID_HANDLE;
int mapoHandle=INVALID_HANDLE;
datetime lastBarTime=0;
datetime lastTradeTime=0;
double dayStartEquity=0.0;
int dayKey=-1;
bool paused=false;
bool stopped=false;
double orbHigh=0.0,orbLow=0.0;
bool orbReady=false;
datetime orbDate=0;
string PREFIX="SVMKR_EA_";

double PointValue(){ return SymbolInfoDouble(_Symbol,SYMBOL_POINT); }
int DigitsValue(){ return (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS); }
double NormalizePrice(double p){ return NormalizeDouble(p,DigitsValue()); }

int DateKey(datetime t)
{
   MqlDateTime d; TimeToStruct(t,d);
   return d.year*10000+d.mon*100+d.day;
}

bool ParseTime(const string s,int &minutes)
{
   string a[];
   if(StringSplit(s,':',a)!=2) return false;
   int h=(int)StringToInteger(a[0]),m=(int)StringToInteger(a[1]);
   if(h<0||h>23||m<0||m>59) return false;
   minutes=h*60+m; return true;
}

bool InORBWindow(datetime t)
{
   int st,en;
   if(!ParseTime(InpORBSessionStart,st)||!ParseTime(InpORBSessionEnd,en)) return false;
   MqlDateTime d; TimeToStruct(t,d);
   int now=d.hour*60+d.min;
   return (now>=st && now<en);
}

void UpdateORB()
{
   datetime now=TimeCurrent();
   int key=DateKey(now);
   if(key!=DateKey(orbDate))
   {
      orbHigh=0; orbLow=0; orbReady=false; orbDate=now;
   }
   MqlRates r[];
   ArraySetAsSeries(r,true);
   int copied=CopyRates(_Symbol,_Period,0,300,r);
   if(copied<2) return;
   for(int i=copied-1;i>=0;i--)
   {
      if(DateKey(r[i].time)!=key) continue;
      if(InORBWindow(r[i].time))
      {
         if(orbHigh==0 || r[i].high>orbHigh) orbHigh=r[i].high;
         if(orbLow==0 || r[i].low<orbLow) orbLow=r[i].low;
      }
   }
   int st,en;
   if(ParseTime(InpORBSessionStart,st)&&ParseTime(InpORBSessionEnd,en))
   {
      MqlDateTime d; TimeToStruct(now,d);
      if(d.hour*60+d.min>=en && orbHigh>0 && orbLow>0) orbReady=true;
   }
   if(InpPlotORB && orbHigh>0)
   {
      ObjectCreate(0,PREFIX+"ORB_H",OBJ_HLINE,0,0,orbHigh);
      ObjectSetDouble(0,PREFIX+"ORB_H",OBJPROP_PRICE,orbHigh);
      ObjectSetInteger(0,PREFIX+"ORB_H",OBJPROP_COLOR,clrLimeGreen);
      ObjectSetInteger(0,PREFIX+"ORB_H",OBJPROP_STYLE,STYLE_DASH);
      ObjectCreate(0,PREFIX+"ORB_L",OBJ_HLINE,0,0,orbLow);
      ObjectSetDouble(0,PREFIX+"ORB_L",OBJPROP_PRICE,orbLow);
      ObjectSetInteger(0,PREFIX+"ORB_L",OBJPROP_COLOR,clrTomato);
      ObjectSetInteger(0,PREFIX+"ORB_L",OBJPROP_STYLE,STYLE_DASH);
   }
}

double WMA(const MqlRates &r[],int shift,int period)
{
   if(period<1) return 0;
   double sum=0,weights=0;
   for(int k=0;k<period;k++)
   {
      double w=period-k;
      sum+=r[shift+k].close*w; weights+=w;
   }
   return (weights>0 ? sum/weights : 0);
}

double HMAAt(const MqlRates &r[],int shift,int period)
{
   int half=MathMax(1,(int)MathRound(period/2.0));
   int root=MathMax(1,(int)MathRound(MathSqrt(period)));
   double sum=0,weights=0;
   for(int k=0;k<root;k++)
   {
      double diff=2.0*WMA(r,shift+k,half)-WMA(r,shift+k,period);
      double w=root-k;
      sum+=diff*w; weights+=w;
   }
   return (weights>0 ? sum/weights : 0);
}

double SourceAt(const MqlRates &r[],int shift)
{
   if(!InpHeikinAshi) return r[shift].close;
   double haOpen=(r[shift].open+r[shift].close)*0.5;
   if(shift+1<ArraySize(r))
      haOpen=(r[shift+1].open+r[shift+1].close)*0.5;
   return (r[shift].open+r[shift].high+r[shift].low+r[shift].close)*0.25;
}

bool GetUTSignal(bool &buy,bool &sell)
{
   buy=false; sell=false;
   MqlRates rates[];
   double atr[];
   ArraySetAsSeries(rates,true); ArraySetAsSeries(atr,true);
   int n=CopyRates(_Symbol,_Period,0,500,rates);
   if(n<100) return false;
   if(CopyBuffer(atrHandle,0,0,n,atr)<n) return false;

   double trailPrev=0.0,srcPrev=0.0;
   int pos=0;
   double trailAt1=0,trailAt2=0;
   double srcAt1=0,srcAt2=0;
   for(int i=n-1;i>=0;i--)
   {
      double src=SourceAt(rates,i);
      double loss=InpUTKeyValue*atr[i];
      double trail;
      if(i==n-1) trail=src-loss;
      else if(src>trailPrev && srcPrev>trailPrev)
         trail=MathMax(trailPrev,src-loss);
      else if(src<trailPrev && srcPrev<trailPrev)
         trail=MathMin(trailPrev,src+loss);
      else if(src>trailPrev) trail=src-loss;
      else trail=src+loss;

      int newPos=pos;
      if(i<n-1 && srcPrev<=trailPrev && src>trailPrev) newPos=1;
      else if(i<n-1 && srcPrev>=trailPrev && src<trailPrev) newPos=-1;

      if(i==2){trailAt2=trail;srcAt2=src;}
      if(i==1){trailAt1=trail;srcAt1=src;}
      trailPrev=trail; srcPrev=src; pos=newPos;
   }
   // Confirmed candle (shift 1) crosses the trailing stop versus shift 2.
   buy=(srcAt2<=trailAt2 && srcAt1>trailAt1);
   sell=(srcAt2>=trailAt2 && srcAt1<trailAt1);
   return true;
}

bool GetMAPO(double &per,double &len)
{
   per=50; len=0;
   if(mapoHandle==INVALID_HANDLE) return !InpUseMAPOFilter;
   double p[],l[];
   ArraySetAsSeries(p,true); ArraySetAsSeries(l,true);
   if(CopyBuffer(mapoHandle,0,1,1,p)!=1) return false;
   if(CopyBuffer(mapoHandle,2,1,1,l)!=1) return false;
   per=p[0]; len=l[0]; return true;
}

bool HasOurPosition()
{
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0 || !PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL)==_Symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC)==InpMagic) return true;
   }
   return false;
}

void CloseOurPositions()
{
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0 || !PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL)==_Symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC)==InpMagic)
         trade.PositionClose(ticket);
   }
}

void ApplyTrailing()
{
   if(!InpUseTrailing) return;
   double point=PointValue(),bid=SymbolInfoDouble(_Symbol,SYMBOL_BID),
          ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0 || !PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      long type=PositionGetInteger(POSITION_TYPE);
      double open=PositionGetDouble(POSITION_PRICE_OPEN);
      double oldSL=PositionGetDouble(POSITION_SL);
      double tp=PositionGetDouble(POSITION_TP);
      if(type==POSITION_TYPE_BUY)
      {
         double gain=(bid-open)/point;
         double sl=NormalizePrice(bid-InpTrailingDistancePoints*point);
         if(gain>=InpTrailingStartPoints &&
            (oldSL==0 || sl>oldSL+InpTrailingStepPoints*point))
            trade.PositionModify(ticket,sl,tp);
      }
      else
      {
         double gain=(open-ask)/point;
         double sl=NormalizePrice(ask+InpTrailingDistancePoints*point);
         if(gain>=InpTrailingStartPoints &&
            (oldSL==0 || sl<oldSL-InpTrailingStepPoints*point))
            trade.PositionModify(ticket,sl,tp);
      }
   }
}

bool DailyGuard()
{
   MqlDateTime d; TimeToStruct(TimeCurrent(),d);
   int key=DateKey(TimeCurrent());
   if(key!=dayKey){dayKey=key;dayStartEquity=AccountInfoDouble(ACCOUNT_EQUITY);}
   if(dayStartEquity<=0) return true;
   double change=(AccountInfoDouble(ACCOUNT_EQUITY)-dayStartEquity)/dayStartEquity*100.0;
   if((InpDailyLossLimitPercent>0 && change<=-InpDailyLossLimitPercent) ||
      (InpDailyProfitTargetPercent>0 && change>=InpDailyProfitTargetPercent))
   {
      if(InpCloseAtDailyLimit) CloseOurPositions();
      paused=true;
      return false;
   }
   return true;
}

bool SpreadOK()
{
   if(InpMaxSpreadPoints<=0) return true;
   double spread=(SymbolInfoDouble(_Symbol,SYMBOL_ASK)-SymbolInfoDouble(_Symbol,SYMBOL_BID))/PointValue();
   return spread<=InpMaxSpreadPoints;
}

void DrawArrow(bool isBuy,datetime t,double price)
{
   string name=PREFIX+(isBuy?"BUY_":"SELL_")+IntegerToString((long)t);
   if(ObjectFind(0,name)>=0) return;
   ObjectCreate(0,name,OBJ_ARROW,0,t,price);
   ObjectSetInteger(0,name,OBJPROP_ARROWCODE,isBuy?233:234);
   ObjectSetInteger(0,name,OBJPROP_COLOR,isBuy?clrLimeGreen:clrTomato);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,2);
}

bool SendEntry(bool isBuy,bool manual=false)
{
   if(!SpreadOK()) return false;
   if(!manual && (paused||stopped||!InpAutoTrading)) return false;
   if(!isBuy && !InpAllowSell && !manual) return false;
   if(isBuy && !InpAllowBuy && !manual) return false;
   if(TimeCurrent()-lastTradeTime<InpCooldownSeconds && !manual) return false;

   if(InpOnePositionPerSymbol && HasOurPosition()) return false;
   double point=PointValue(),ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK),
          bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double sl=0,tp=0,price=isBuy?ask:bid;
   if(InpUseStopLoss) sl=NormalizePrice(price+(isBuy?-1:1)*InpStopLossPoints*point);
   if(InpUseTakeProfit) tp=NormalizePrice(price+(isBuy?1:-1)*InpTakeProfitPoints*point);

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpDeviationPoints);
   bool ok=false;
   if(InpUsePendingEntry)
   {
      double p=NormalizePrice(price+(isBuy?1:-1)*InpPendingDistancePoints*point);
      if(isBuy) ok=trade.BuyStop(InpLots,p,_Symbol,sl,tp,ORDER_TIME_GTC,0,"SVMKR UT/MAPO");
      else      ok=trade.SellStop(InpLots,p,_Symbol,sl,tp,ORDER_TIME_GTC,0,"SVMKR UT/MAPO");
   }
   else
   {
      if(isBuy) ok=trade.Buy(InpLots,_Symbol,0,sl,tp,"SVMKR UT/MAPO");
      else      ok=trade.Sell(InpLots,_Symbol,0,sl,tp,"SVMKR UT/MAPO");
   }
   if(ok) lastTradeTime=TimeCurrent();
   else Print("SVMKR: ordem recusada. Retcode=",trade.ResultRetcode(),
              " - ",trade.ResultRetcodeDescription());
   return ok;
}

void MakeLabel(string name,string text,int x,int y,color clr,int size=9)
{
   if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,size);
   ObjectSetString(0,name,OBJPROP_FONT,"Arial");
   ObjectSetString(0,name,OBJPROP_TEXT,text);
}

void MakeButton(string name,string text,int x,int y,int w,color bg)
{
   if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_BUTTON,0,0,0);
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,name,OBJPROP_YSIZE,23);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,bg);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clrWhite);
   ObjectSetInteger(0,name,OBJPROP_BORDER_COLOR,clrDimGray);
   ObjectSetString(0,name,OBJPROP_TEXT,text);
}

void DrawPanel(double mapoValue)
{
   if(!InpShowPanel) return;
   int x=InpPanelX,y=InpPanelY;
   string bg=PREFIX+"BG";
   if(ObjectFind(0,bg)<0) ObjectCreate(0,bg,OBJ_RECTANGLE_LABEL,0,0,0);
   ObjectSetInteger(0,bg,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,bg,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,bg,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,bg,OBJPROP_XSIZE,300);
   ObjectSetInteger(0,bg,OBJPROP_YSIZE,190);
   ObjectSetInteger(0,bg,OBJPROP_BGCOLOR,C'22,25,31');
   ObjectSetInteger(0,bg,OBJPROP_BORDER_COLOR,clrSlateGray);
   ObjectSetInteger(0,bg,OBJPROP_BACK,false);

   double bal=AccountInfoDouble(ACCOUNT_BALANCE),eq=AccountInfoDouble(ACCOUNT_EQUITY);
   double dd=(bal>0?(bal-eq)/bal*100.0:0);
   MakeLabel(PREFIX+"TITLE","SVMKR | UT + HMA + ORB + MAPO",x+10,y+7,clrWhite,10);
   MakeLabel(PREFIX+"ACCOUNT","Balance: "+DoubleToString(bal,2)+
             "   Equity: "+DoubleToString(eq,2),x+10,y+31,clrWhite);
   MakeLabel(PREFIX+"DD","DD flutuante: "+DoubleToString(dd,2)+"%   MAPO: "+
             DoubleToString(mapoValue,1),x+10,y+51,dd>2?clrTomato:clrLightGreen);
   MakeLabel(PREFIX+"MODE",stopped?"STOP TOTAL":(paused?"PAUSADO":"OPERACIONAL"),
             x+10,y+72,stopped?clrTomato:(paused?clrOrange:clrLimeGreen),10);
   MakeButton(PREFIX+"BUY","BUY",x+10,y+100,65,clrForestGreen);
   MakeButton(PREFIX+"SELL","SELL",x+80,y+100,65,clrFireBrick);
   MakeButton(PREFIX+"PAUSE",paused?"RESUME":"PAUSE",x+150,y+100,65,clrDarkSlateGray);
   MakeButton(PREFIX+"STOP","STOP",x+220,y+100,65,clrMaroon);
   MakeButton(PREFIX+"CLOSE","CLOSE EA",x+10,y+130,135,clrDarkSlateGray);
   MakeButton(PREFIX+"AUTO",InpAutoTrading?"AUTO ON":"AUTO OFF",x+150,y+130,135,clrDarkSlateGray);
   MakeLabel(PREFIX+"INFO","Sinais confirmados no candle fechado | Magic "+(string)InpMagic,
             x+10,y+163,clrSilver,8);
}

void ProcessSignal()
{
   bool utBuy=false,utSell=false;
   if(!GetUTSignal(utBuy,utSell)) return;
   double mapo=50,mapoLen=0;
   if(!GetMAPO(mapo,mapoLen) && InpUseMAPOFilter) return;

   MqlRates r[];
   ArraySetAsSeries(r,true);
   if(CopyRates(_Symbol,_Period,0,MathMax(200,InpHMAPeriod+20),r)<InpHMAPeriod+10) return;
   double hma1=HMAAt(r,1,InpHMAPeriod);
   double hma2=HMAAt(r,2,InpHMAPeriod);
   bool hmaUp=(hma1>hma2),hmaDown=(hma1<hma2);

   bool mapoUp=(!InpUseMAPOFilter || mapo>50.0);
   bool mapoDown=(!InpUseMAPOFilter || mapo<50.0);
   bool orbBuy=true,orbSell=true;
   if(InpUseORBFilter)
   {
      orbBuy=orbReady && r[1].close>orbHigh;
      orbSell=orbReady && r[1].close<orbLow;
   }

   bool buy=utBuy && mapoUp && (!InpUseHMAFilter||hmaUp) && orbBuy;
   bool sell=utSell && mapoDown && (!InpUseHMAFilter||hmaDown) && orbSell;

   if(buy) DrawArrow(true,r[1].time,r[1].low-3*PointValue());
   if(sell) DrawArrow(false,r[1].time,r[1].high+3*PointValue());

   if(InpCloseOnReverse)
   {
      if(buy) CloseOurPositions();
      if(sell) CloseOurPositions();
   }
   if(buy) SendEntry(true);
   if(sell) SendEntry(false);
}

int OnInit()
{
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpDeviationPoints);
   atrHandle=iATR(_Symbol,_Period,InpUTATRPeriod);
   if(atrHandle==INVALID_HANDLE){Print("Falha ao criar ATR");return INIT_FAILED;}

   mapoHandle=iCustom(_Symbol,_Period,"SVMKR_MAPO",InpMAPOMinimum,
                      InpMAPOMaximum,InpMAPOSmooth,InpMAPONormalized,PRICE_CLOSE);
   if(mapoHandle==INVALID_HANDLE)
   {
      Print("Não foi possível carregar SVMKR_MAPO. Compile SVMKR_MAPO.mq5 antes do EA.");
      if(InpUseMAPOFilter) return INIT_FAILED;
   }
   else if(InpAttachMAPO)
   {
      if(ChartIndicatorAdd(0,1,mapoHandle)==false)
         Print("MAPO calculado, mas não foi possível anexar automaticamente ao gráfico.");
   }
   dayKey=DateKey(TimeCurrent());
   dayStartEquity=AccountInfoDouble(ACCOUNT_EQUITY);
   UpdateORB();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(atrHandle!=INVALID_HANDLE) IndicatorRelease(atrHandle);
   if(mapoHandle!=INVALID_HANDLE) IndicatorRelease(mapoHandle);
   ObjectsDeleteAll(0,PREFIX);
}

void OnTick()
{
   ApplyTrailing();
   UpdateORB();
   DailyGuard();

   double mapo=50,len=0;
   GetMAPO(mapo,len);
   DrawPanel(mapo);

   datetime bar=iTime(_Symbol,_Period,0);
   if(bar!=0 && bar!=lastBarTime)
   {
      lastBarTime=bar;
      if(!paused&&!stopped) ProcessSignal();
   }
}

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   if(id!=CHARTEVENT_OBJECT_CLICK) return;
   if(sparam==PREFIX+"BUY"){SendEntry(true,true);}
   else if(sparam==PREFIX+"SELL"){SendEntry(false,true);}
   else if(sparam==PREFIX+"PAUSE"){paused=!paused;}
   else if(sparam==PREFIX+"STOP"){stopped=true;paused=true;CloseOurPositions();}
   else if(sparam==PREFIX+"CLOSE"){CloseOurPositions();}
   else if(sparam==PREFIX+"AUTO"){Print("Para alterar AUTO, mude InpAutoTrading nas propriedades do EA.");}
   ObjectSetInteger(0,sparam,OBJPROP_STATE,false);
   ChartRedraw();
}
'''
out = Path("/mnt/data")
(out/"SVMKR_MAPO.mq5").write_text(mapo, encoding="utf-8")
(out/"SVMKR_UT_HMA_ORB_EA.mq5").write_text(ea, encoding="utf-8")
print("Arquivos criados:", (out/"SVMKR_MAPO.mq5").stat().st_size, (out/"SVMKR_UT_HMA_ORB_EA.mq5").stat().st_size)
