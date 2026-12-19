//+------------------------------------------------------------------+
//|                                          0012_SVMKR_SUPER_EA.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//from pathlib import Path

//+------------------------------------------------------------------+
//|                                           SVMKR_SUPER_EA.mq5     |
//| Single-file Expert Advisor: UT Bot + HMA + ORB + MAPO            |
//| MAPO concept based on LuxAlgo, CC BY-NC-SA 4.0 (non-commercial).  |
//| All calculations and chart drawings are embedded in this EA.     |
//+------------------------------------------------------------------+
#property strict
#property version   "1.10"
#property description "SVMKR single-file EA: UT Bot + HMA + ORB + MAPO"

#include <Trade/Trade.mqh>
CTrade trade;

//============================== INPUTS ==============================
input group "========== UT BOT =========="
input double InpUTKeyValue       = 3.0;
input int    InpUTATRPeriod      = 1;
input bool   InpHeikinAshi       = false;

input group "========== HULL MOVING AVERAGE =========="
input int    InpHMAPeriod        = 31;
input bool   InpUseHMAFilter     = true;
input bool   InpPlotHMA          = true;
input int    InpHMABarsToPlot    = 80;

input group "========== OPENING RANGE BREAKOUT =========="
input int    InpORBMinutes       = 5;
input string InpORBSessionStart  = "10:10";
input string InpORBSessionEnd    = "10:15";
input bool   InpUseORBFilter     = false;
input bool   InpPlotORB          = true;

input group "========== MAPO =========="
input int    InpMAPOMinimum      = 5;
input int    InpMAPOMaximum      = 100;
input int    InpMAPOSmooth       = 3;
input bool   InpMAPONormalized   = true;
input bool   InpUseMAPOFilter    = true;
input bool   InpPlotMAPOInPanel  = true;

enum SVMKR_ENTRY_MODE
{
   SVMKR_MARKET=0,
   SVMKR_LIMIT=1,
   SVMKR_STOP=2,
   SVMKR_STOP_LIMIT=3
};

input group "========== EXECUTION =========="
input bool             InpAutoTrading          = true;
input bool             InpAllowBuy             = true;
input bool             InpAllowSell            = true;
input bool             InpOnePositionPerSymbol = true;
input bool             InpCloseOnReverse       = true;
input SVMKR_ENTRY_MODE InpEntryMode            = SVMKR_MARKET;
input int              InpPendingDistancePoints= 100;
input int              InpStopLimitOffsetPoints= 20;
input double           InpLots                 = 0.01;
input ulong            InpMagic                = 4733618;
input int              InpDeviationPoints      = 20;
input int              InpMaxSpreadPoints      = 0;       // 0 = disabled
input int              InpCooldownSeconds      = 300;

input group "========== STOPS / TARGETS =========="
input bool   InpUseStopLoss             = true;
input int    InpStopLossPoints          = 500;
input bool   InpUseTakeProfit           = true;
input int    InpTakeProfitPoints        = 500;
input bool   InpUseTrailing              = true;
input int    InpTrailingStartPoints     = 300;
input int    InpTrailingDistancePoints  = 200;
input int    InpTrailingStepPoints      = 50;
input double InpDailyLossLimitPercent   = 3.5;
input double InpDailyProfitTargetPercent= 5.0;
input bool   InpCloseAtDailyLimit       = true;

input group "========== PANEL =========="
input bool InpShowPanel = true;
input int  InpPanelX    = 15;
input int  InpPanelY    = 25;

//============================== GLOBALS =============================
string   PFX="SVMKR_ONE_";
int      g_atrHandle=INVALID_HANDLE;
datetime g_lastBar=0;
datetime g_lastTrade=0;
int      g_dayKey=-1;
double   g_dayStartEquity=0.0;
double   g_dayStartBalance=0.0;
double   g_orbHigh=0.0, g_orbLow=0.0;
bool     g_orbReady=false;
datetime g_orbDate=0;
bool     g_paused=false;
bool     g_stopped=false;
bool     g_auto=true;
double   g_mapo=50.0, g_mapoLen=0.0;
double   g_utTrail=0.0;
bool     g_lastBuySignal=false, g_lastSellSignal=false;

//============================== BASICS ==============================
double Pt(){ return SymbolInfoDouble(_Symbol,SYMBOL_POINT); }
int Dg(){ return (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS); }
double NP(double v){ return NormalizeDouble(v,Dg()); }

int DayKey(datetime t)
{
   MqlDateTime d; TimeToStruct(t,d);
   return d.year*10000+d.mon*100+d.day;
}

bool ParseClock(const string value,int &minutes)
{
   string parts[];
   if(StringSplit(value,':',parts)!=2) return false;
   int hh=(int)StringToInteger(parts[0]);
   int mm=(int)StringToInteger(parts[1]);
   if(hh<0 || hh>23 || mm<0 || mm>59) return false;
   minutes=hh*60+mm;
   return true;
}

int SessionStartMinute()
{
   int v=0;
   if(!ParseClock(InpORBSessionStart,v)) return 10*60+10;
   return v;
}
int SessionEndMinute()
{
   int v=0;
   if(ParseClock(InpORBSessionEnd,v)) return v;
   return (SessionStartMinute()+InpORBMinutes)%1440;
}

bool IsInORBSession(datetime t)
{
   MqlDateTime d; TimeToStruct(t,d);
   int now=d.hour*60+d.min;
   int st=SessionStartMinute(), en=SessionEndMinute();
   if(en>=st) return (now>=st && now<en);
   return (now>=st || now<en);
}

bool IsAfterORBSession(datetime t)
{
   MqlDateTime d; TimeToStruct(t,d);
   int now=d.hour*60+d.min;
   int st=SessionStartMinute(), en=SessionEndMinute();
   if(en>=st) return now>=en;
   return (now>=en && now<st);
}

double AppliedSource(const MqlRates &rates[],int shift)
{
   if(!InpHeikinAshi) return rates[shift].close;
   return (rates[shift].open+rates[shift].high+
           rates[shift].low+rates[shift].close)/4.0;
}

//============================== HMA =================================
double WMA(const MqlRates &rates[],int shift,int period)
{
   if(period<1) return 0.0;
   double sum=0.0,den=0.0;
   for(int k=0;k<period;k++)
   {
      double weight=(double)(period-k);
      sum+=rates[shift+k].close*weight;
      den+=weight;
   }
   if(den<=0.0) return 0.0;
   return sum/den;
}

double HMAAt(const MqlRates &rates[],int shift,int period)
{
   int half=MathMax(1,(int)MathRound(period/2.0));
   int root=MathMax(1,(int)MathRound(MathSqrt((double)period)));
   double sum=0.0,den=0.0;
   for(int k=0;k<root;k++)
   {
      double raw=2.0*WMA(rates,shift+k,half)-WMA(rates,shift+k,period);
      double weight=(double)(root-k);
      sum+=raw*weight;
      den+=weight;
   }
   if(den<=0.0) return 0.0;
   return sum/den;
}

void DrawHMA(const MqlRates &rates[],int count)
{
   if(!InpPlotHMA) return;
   int bars=MathMin(InpHMABarsToPlot,count-InpHMAPeriod-10);
   if(bars<3) return;
   for(int i=bars;i>=1;i--)
   {
      double p1=HMAAt(rates,i,InpHMAPeriod);
      double p2=HMAAt(rates,i-1,InpHMAPeriod);
      string name=PFX+"HMA_"+IntegerToString(i);
      if(ObjectFind(0,name)<0)
         ObjectCreate(0,name,OBJ_TREND,0,rates[i].time,p1,rates[i-1].time,p2);
      else
      {
         ObjectMove(0,name,0,rates[i].time,p1);
         ObjectMove(0,name,1,rates[i-1].time,p2);
      }
      ObjectSetInteger(0,name,OBJPROP_RAY_RIGHT,false);
      ObjectSetInteger(0,name,OBJPROP_COLOR,(p2>=p1?clrLimeGreen:clrTomato));
      ObjectSetInteger(0,name,OBJPROP_WIDTH,2);
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   }
}

//============================== MAPO ================================
bool CalculateMAPO(const MqlRates &rates[],int count,int shift,
                   double &perOut,double &lenOut)
{
   perOut=50.0; lenOut=0.0;
   int required=shift+InpMAPOMaximum+InpMAPOSmooth+2;
   if(count<required) return false;

   double perSum=0.0,lenSum=0.0;
   for(int sm=0;sm<InpMAPOSmooth;sm++)
   {
      int s=shift+sm;
      double src=rates[s].close;
      double per=0.0;
      double bestDistance=MathAbs(src-WMA(rates,s+1,InpMAPOMinimum));
      double bestLength=InpMAPOMinimum;

      for(int length=InpMAPOMinimum;length<=InpMAPOMaximum;length++)
      {
         double ma=0.0;
         for(int k=1;k<=length;k++) ma+=rates[s+k].close;
         ma/=length;
         if(src>ma) per+=1.0;

         double distance=MathAbs(src-ma);
         if(distance<=bestDistance)
         {
            bestDistance=distance;
            bestLength=length;
         }
      }
      perSum+=per;
      lenSum+=bestLength;
   }

   double p=perSum/InpMAPOSmooth;
   double l=lenSum/InpMAPOSmooth;
   if(InpMAPONormalized)
   {
      double divisor=(double)(InpMAPOMaximum-InpMAPOMinimum+1);
      l=(l-InpMAPOMinimum)/divisor*100.0;
      p=p/divisor*100.0;
   }
   else
      p+=InpMAPOMinimum;

   perOut=p;
   lenOut=l;
   return true;
}

//============================== UT BOT ==============================
bool CalculateUT(const MqlRates &rates[],int count,bool &buy,bool &sell,
                 double &trailAtClosed)
{
   buy=false; sell=false; trailAtClosed=0.0;
   if(count<MathMax(100,InpUTATRPeriod+10)) return false;

   double atr[];
   ArraySetAsSeries(atr,true);
   if(CopyBuffer(g_atrHandle,0,0,count,atr)<count) return false;

   double previousTrail=0.0;
   double previousSource=0.0;
   double trailShift2=0.0,trailShift1=0.0;
   double sourceShift2=0.0,sourceShift1=0.0;
   bool initialized=false;

   for(int i=count-1;i>=0;i--)
   {
      double src=AppliedSource(rates,i);
      double loss=InpUTKeyValue*atr[i];
      double trail=0.0;

      if(!initialized)
      {
         trail=src-loss;
         initialized=true;
      }
      else if(src>previousTrail && previousSource>previousTrail)
         trail=MathMax(previousTrail,src-loss);
      else if(src<previousTrail && previousSource<previousTrail)
         trail=MathMin(previousTrail,src+loss);
      else if(src>previousTrail)
         trail=src-loss;
      else
         trail=src+loss;

      if(i==2){trailShift2=trail;sourceShift2=src;}
      if(i==1){trailShift1=trail;sourceShift1=src;}

      previousTrail=trail;
      previousSource=src;
   }

   trailAtClosed=trailShift1;
   buy=(sourceShift2<=trailShift2 && sourceShift1>trailShift1);
   sell=(sourceShift2>=trailShift2 && sourceShift1<trailShift1);
   return true;
}

//============================== ORB =================================
void UpdateORB()
{
   datetime now=TimeCurrent();
   int today=DayKey(now);
   if(g_orbDate==0 || DayKey(g_orbDate)!=today)
   {
      g_orbHigh=0.0;
      g_orbLow=0.0;
      g_orbReady=false;
      g_orbDate=now;
   }

   MqlRates rates[];
   ArraySetAsSeries(rates,true);
   int copied=CopyRates(_Symbol,_Period,0,1500,rates);
   if(copied<2) return;

   for(int i=copied-1;i>=0;i--)
   {
      if(DayKey(rates[i].time)!=today) continue;
      if(IsInORBSession(rates[i].time))
      {
         if(g_orbHigh==0.0 || rates[i].high>g_orbHigh) g_orbHigh=rates[i].high;
         if(g_orbLow==0.0 || rates[i].low<g_orbLow) g_orbLow=rates[i].low;
      }
   }
   if(IsAfterORBSession(now) && g_orbHigh>0.0 && g_orbLow>0.0)
      g_orbReady=true;

   if(InpPlotORB && g_orbHigh>0.0)
   {
      string hi=PFX+"ORB_HIGH",lo=PFX+"ORB_LOW";
      if(ObjectFind(0,hi)<0) ObjectCreate(0,hi,OBJ_HLINE,0,0,g_orbHigh);
      if(ObjectFind(0,lo)<0) ObjectCreate(0,lo,OBJ_HLINE,0,0,g_orbLow);
      ObjectSetDouble(0,hi,OBJPROP_PRICE,g_orbHigh);
      ObjectSetDouble(0,lo,OBJPROP_PRICE,g_orbLow);
      ObjectSetInteger(0,hi,OBJPROP_COLOR,clrLimeGreen);
      ObjectSetInteger(0,lo,OBJPROP_COLOR,clrTomato);
      ObjectSetInteger(0,hi,OBJPROP_STYLE,STYLE_DASH);
      ObjectSetInteger(0,lo,OBJPROP_STYLE,STYLE_DASH);
      ObjectSetInteger(0,hi,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,lo,OBJPROP_SELECTABLE,false);
   }
}

//============================== TRADING =============================
bool IsOurPosition(ulong ticket)
{
   if(ticket==0 || !PositionSelectByTicket(ticket)) return false;
   return (PositionGetString(POSITION_SYMBOL)==_Symbol &&
           (ulong)PositionGetInteger(POSITION_MAGIC)==InpMagic);
}

int CountOurPositions()
{
   int total=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(IsOurPosition(ticket)) total++;
   }
   return total;
}

void CloseOurPositions()
{
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(!IsOurPosition(ticket)) continue;
      if(!trade.PositionClose(ticket))
         Print("Falha ao fechar posição #",ticket,": ",
               trade.ResultRetcodeDescription());
   }
}

void DeleteOurPendingOrders()
{
   for(int i=OrdersTotal()-1;i>=0;i--)
   {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0 || !OrderSelect(ticket)) continue;
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol ||
         (ulong)OrderGetInteger(ORDER_MAGIC)!=InpMagic) continue;
      ENUM_ORDER_TYPE type=(ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      if(type==ORDER_TYPE_BUY_LIMIT || type==ORDER_TYPE_SELL_LIMIT ||
         type==ORDER_TYPE_BUY_STOP || type==ORDER_TYPE_SELL_STOP ||
         type==ORDER_TYPE_BUY_STOP_LIMIT || type==ORDER_TYPE_SELL_STOP_LIMIT)
      {
         if(!trade.OrderDelete(ticket))
            Print("Falha ao excluir ordem #",ticket,": ",
                  trade.ResultRetcodeDescription());
      }
   }
}

void CloseEverythingEA()
{
   CloseOurPositions();
   DeleteOurPendingOrders();
}

bool SpreadIsOK()
{
   if(InpMaxSpreadPoints<=0) return true;
   double spread=(SymbolInfoDouble(_Symbol,SYMBOL_ASK)-
                  SymbolInfoDouble(_Symbol,SYMBOL_BID))/Pt();
   return spread<=(double)InpMaxSpreadPoints;
}

double ValidVolume(double volume)
{
   double minVol=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double maxVol=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   volume=MathMax(minVol,MathMin(maxVol,volume));
   if(step>0.0) volume=MathFloor(volume/step+1e-8)*step;
   int vd=2;
   if(step>=1.0) vd=0;
   else if(step>=0.1) vd=1;
   else if(step>=0.01) vd=2;
   else if(step>=0.001) vd=3;
   return NormalizeDouble(volume,vd);
}

ENUM_ORDER_TYPE_FILLING GetFillingMode()
{
   long filling=0;
   if(SymbolInfoInteger(_Symbol,SYMBOL_FILLING_MODE,filling))
   {
      if((filling & SYMBOL_FILLING_FOK)==SYMBOL_FILLING_FOK)
         return ORDER_FILLING_FOK;
      if((filling & SYMBOL_FILLING_IOC)==SYMBOL_FILLING_IOC)
         return ORDER_FILLING_IOC;
   }
   return ORDER_FILLING_RETURN;
}

bool SendPendingStopLimit(bool isBuy,double volume,double stopPrice,
                          double limitPrice,double sl,double tp)
{
   MqlTradeRequest request;
   MqlTradeResult result;
   ZeroMemory(request);
   ZeroMemory(result);
   request.action=TRADE_ACTION_PENDING;
   request.symbol=_Symbol;
   request.magic=InpMagic;
   request.volume=volume;
   request.type=(isBuy?ORDER_TYPE_BUY_STOP_LIMIT:ORDER_TYPE_SELL_STOP_LIMIT);
   request.price=stopPrice;
   request.stoplimit=limitPrice;
   request.sl=sl;
   request.tp=tp;
   request.deviation=InpDeviationPoints;
   request.type_time=ORDER_TIME_GTC;
   request.type_filling=ORDER_FILLING_RETURN;
   request.comment="SVMKR UT HMA ORB MAPO";
   bool sent=OrderSend(request,result);
   if(!sent || (result.retcode!=TRADE_RETCODE_PLACED &&
                result.retcode!=TRADE_RETCODE_DONE))
   {
      Print("Stop Limit recusada. Retcode=",result.retcode,
            " / ",result.comment);
      return false;
   }
   Print("Stop Limit enviada. Ticket=",result.order);
   return true;
}

bool SendEntry(bool isBuy,bool manual=false)
{
   if(!SpreadIsOK()) { Print("Entrada bloqueada: spread acima do limite."); return false; }
   if(!manual && (!g_auto || g_paused || g_stopped)) return false;
   if(!manual && (isBuy && !InpAllowBuy)) return false;
   if(!manual && (!isBuy && !InpAllowSell)) return false;
   if(!manual && InpCooldownSeconds>0 &&
      TimeCurrent()-g_lastTrade<InpCooldownSeconds) return false;
   if(InpOnePositionPerSymbol && CountOurPositions()>0) return false;

   double volume=ValidVolume(InpLots);
   double point=Pt();
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double market=(isBuy?ask:bid);
   double sl=0.0,tp=0.0;
   if(InpUseStopLoss && InpStopLossPoints>0)
      sl=NP(market+(isBuy?-1.0:1.0)*InpStopLossPoints*point);
   if(InpUseTakeProfit && InpTakeProfitPoints>0)
      tp=NP(market+(isBuy?1.0:-1.0)*InpTakeProfitPoints*point);

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpDeviationPoints);
   bool ok=false;

   if(InpEntryMode==SVMKR_MARKET)
   {
      if(isBuy) ok=trade.Buy(volume,_Symbol,0.0,sl,tp,"SVMKR UT/HMA/MAPO");
      else      ok=trade.Sell(volume,_Symbol,0.0,sl,tp,"SVMKR UT/HMA/MAPO");
   }
   else
   {
      double distance=MathMax(1,InpPendingDistancePoints)*point;
      double entry=market+(isBuy?1.0:-1.0)*distance;
      if(InpEntryMode==SVMKR_LIMIT)
      {
         entry=market+(isBuy?-1.0:1.0)*distance;
         if(isBuy) ok=trade.BuyLimit(volume,NP(entry),_Symbol,sl,tp,ORDER_TIME_GTC,0,"SVMKR LIMIT");
         else      ok=trade.SellLimit(volume,NP(entry),_Symbol,sl,tp,ORDER_TIME_GTC,0,"SVMKR LIMIT");
      }
      else if(InpEntryMode==SVMKR_STOP)
      {
         if(isBuy) ok=trade.BuyStop(volume,NP(entry),_Symbol,sl,tp,ORDER_TIME_GTC,0,"SVMKR STOP");
         else      ok=trade.SellStop(volume,NP(entry),_Symbol,sl,tp,ORDER_TIME_GTC,0,"SVMKR STOP");
      }
      else
      {
         double limitPrice=entry+(isBuy?-1.0:1.0)*
                           MathMax(1,InpStopLimitOffsetPoints)*point;
         ok=SendPendingStopLimit(isBuy,volume,NP(entry),NP(limitPrice),sl,tp);
      }
   }

   if(ok)
   {
      g_lastTrade=TimeCurrent();
      Print(manual?"Entrada manual enviada.":"Entrada automática enviada.",
            isBuy?" BUY":" SELL");
      return true;
   }
   Print("Ordem recusada. Retcode=",trade.ResultRetcode(),
         " / ",trade.ResultRetcodeDescription());
   return false;
}

void ManageTrailing()
{
   if(!InpUseTrailing || InpTrailingDistancePoints<=0) return;
   double point=Pt();
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);

   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(!IsOurPosition(ticket)) continue;
      long type=PositionGetInteger(POSITION_TYPE);
      double open=PositionGetDouble(POSITION_PRICE_OPEN);
      double oldSL=PositionGetDouble(POSITION_SL);
      double tp=PositionGetDouble(POSITION_TP);
      long stopsLevel=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
      double minDist=(double)stopsLevel*point;

      if(type==POSITION_TYPE_BUY)
      {
         double gain=(bid-open)/point;
         if(gain<InpTrailingStartPoints) continue;
         double sl=NP(bid-InpTrailingDistancePoints*point);
         if(bid-sl<minDist) sl=NP(bid-minDist);
         if(oldSL==0.0 || sl>oldSL+InpTrailingStepPoints*point)
         {
            if(!trade.PositionModify(ticket,sl,tp))
               Print("Trailing BUY não modificado: ",trade.ResultRetcodeDescription());
         }
      }
      else if(type==POSITION_TYPE_SELL)
      {
         double gain=(open-ask)/point;
         if(gain<InpTrailingStartPoints) continue;
         double sl=NP(ask+InpTrailingDistancePoints*point);
         if(sl-ask<minDist) sl=NP(ask+minDist);
         if(oldSL==0.0 || sl<oldSL-InpTrailingStepPoints*point)
         {
            if(!trade.PositionModify(ticket,sl,tp))
               Print("Trailing SELL não modificado: ",trade.ResultRetcodeDescription());
         }
      }
   }
}

//============================== DAILY GUARD ==========================
bool CheckDailyLimits()
{
   datetime now=TimeCurrent();
   int key=DayKey(now);
   if(key!=g_dayKey)
   {
      g_dayKey=key;
      g_dayStartEquity=AccountInfoDouble(ACCOUNT_EQUITY);
      g_dayStartBalance=AccountInfoDouble(ACCOUNT_BALANCE);
   }
   if(g_dayStartEquity<=0.0) return true;

   double equity=AccountInfoDouble(ACCOUNT_EQUITY);
   double change=(equity-g_dayStartEquity)/g_dayStartEquity*100.0;
   bool lossHit=(InpDailyLossLimitPercent>0.0 &&
                 change<=-InpDailyLossLimitPercent);
   bool targetHit=(InpDailyProfitTargetPercent>0.0 &&
                   change>=InpDailyProfitTargetPercent);
   if(lossHit || targetHit)
   {
      if(InpCloseAtDailyLimit) CloseEverythingEA();
      g_paused=true;
      return false;
   }
   return true;
}

//============================== CHART DRAWING ========================
void DrawSignalArrow(bool isBuy,datetime when,double price)
{
   string name=PFX+(isBuy?"ARROW_BUY_":"ARROW_SELL_")+
               IntegerToString((long)when);
   if(ObjectFind(0,name)>=0) return;
   if(!ObjectCreate(0,name,OBJ_ARROW,0,when,price)) return;
   ObjectSetInteger(0,name,OBJPROP_ARROWCODE,isBuy?233:234);
   ObjectSetInteger(0,name,OBJPROP_COLOR,isBuy?clrLimeGreen:clrTomato);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,2);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
}

void CreateLabel(const string name,const string text,int x,int y,
                 color clr,int size=9)
{
   if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,size);
   ObjectSetString(0,name,OBJPROP_FONT,"Arial");
   ObjectSetString(0,name,OBJPROP_TEXT,text);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
}

void CreatePanelRect(const string name,int x,int y,int w,int h,color bg)
{
   if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_RECTANGLE_LABEL,0,0,0);
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,name,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,bg);
   ObjectSetInteger(0,name,OBJPROP_BORDER_COLOR,clrSlateGray);
   ObjectSetInteger(0,name,OBJPROP_BACK,false);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
}

void CreateButton(const string name,const string caption,int x,int y,
                  int w,color bg)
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
   ObjectSetString(0,name,OBJPROP_TEXT,caption);
}

void DrawMAPOHistogram(int x,int y,int width,int height)
{
   if(!InpPlotMAPOInPanel) return;
   string back=PFX+"MAPO_BG";
   CreatePanelRect(back,x,y,width,height,C'30,34,42');

   int zeroY=y+height/2;
   CreateLabel(PFX+"MAPO_TITLE","MAPO HISTOGRAM  |  80 / 50 / 20",
               x+5,y-15,clrSilver,8);
   string mid=PFX+"MAPO_MID";
   if(ObjectFind(0,mid)<0) ObjectCreate(0,mid,OBJ_RECTANGLE_LABEL,0,0,0);
   ObjectSetInteger(0,mid,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,mid,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,mid,OBJPROP_YDISTANCE,zeroY);
   ObjectSetInteger(0,mid,OBJPROP_XSIZE,width);
   ObjectSetInteger(0,mid,OBJPROP_YSIZE,1);
   ObjectSetInteger(0,mid,OBJPROP_BGCOLOR,clrGray);

   MqlRates rates[];
   ArraySetAsSeries(rates,true);
   int need=InpMAPOMaximum+InpMAPOSmooth+50;
   int copied=CopyRates(_Symbol,_Period,0,need,rates);
   if(copied<InpMAPOMaximum+InpMAPOSmooth+5) return;

   int bars=MathMin(40,width/5);
   for(int b=0;b<bars;b++)
   {
      double p=50.0,l=0.0;
      if(!CalculateMAPO(rates,copied,b+1,p,l)) continue;
      int barW=MathMax(2,width/bars-1);
      int barH=(int)MathRound(MathAbs(p-50.0)/50.0*(height/2-4));
      barH=MathMax(1,barH);
      int bx=x+b*(width/bars);
      int by=(p>=50.0?zeroY-barH:zeroY);
      string bar=PFX+"MAPO_BAR_"+IntegerToString(b);
      if(ObjectFind(0,bar)<0) ObjectCreate(0,bar,OBJ_RECTANGLE_LABEL,0,0,0);
      ObjectSetInteger(0,bar,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,bar,OBJPROP_XDISTANCE,bx);
      ObjectSetInteger(0,bar,OBJPROP_YDISTANCE,by);
      ObjectSetInteger(0,bar,OBJPROP_XSIZE,barW);
      ObjectSetInteger(0,bar,OBJPROP_YSIZE,barH);
      ObjectSetInteger(0,bar,OBJPROP_BGCOLOR,(p>=50.0?clrTurquoise:clrTomato));
      ObjectSetInteger(0,bar,OBJPROP_BORDER_COLOR,(p>=50.0?clrTurquoise:clrTomato));
      ObjectSetInteger(0,bar,OBJPROP_SELECTABLE,false);
   }
}

void DrawPanel()
{
   if(!InpShowPanel) return;
   int x=InpPanelX,y=InpPanelY;
   CreatePanelRect(PFX+"PANEL",x,y,350,315,C'20,23,29');

   double balance=AccountInfoDouble(ACCOUNT_BALANCE);
   double equity=AccountInfoDouble(ACCOUNT_EQUITY);
   double floating=AccountInfoDouble(ACCOUNT_PROFIT);
   double dd=(balance>0.0?(balance-equity)/balance*100.0:0.0);
   double dailyPct=(g_dayStartEquity>0.0?
      (equity-g_dayStartEquity)/g_dayStartEquity*100.0:0.0);

   CreateLabel(PFX+"TITLE","SVMKR SUPER EA  |  UT + HMA + ORB + MAPO",
               x+10,y+7,clrWhite,10);
   CreateLabel(PFX+"BAL","Balance: "+DoubleToString(balance,2)+
               "    Equity: "+DoubleToString(equity,2),
               x+10,y+29,clrWhite,9);
   CreateLabel(PFX+"FLOAT","Flutuante: "+DoubleToString(floating,2)+
               "    DD: "+DoubleToString(dd,2)+"%",
               x+10,y+48,(floating>=0?clrLimeGreen:clrTomato),9);
   CreateLabel(PFX+"DAY","Resultado do dia: "+DoubleToString(dailyPct,2)+
               "%    MAPO: "+DoubleToString(g_mapo,1),
               x+10,y+67,(dailyPct>=0?clrLimeGreen:clrTomato),9);

   string mode=g_stopped?"STOP TOTAL":(g_paused?"PAUSADO":
               (g_auto?"AUTOMATICO ATIVO":"AUTOMATICO DESLIGADO"));
   CreateLabel(PFX+"MODE",mode,x+10,y+87,
               (g_stopped?clrTomato:(g_paused?clrOrange:clrLimeGreen)),9);
   CreateLabel(PFX+"SIG","Sinal: "+(g_lastBuySignal?"BUY":
               (g_lastSellSignal?"SELL":"AGUARDANDO"))+
               "   |   Posições EA: "+IntegerToString(CountOurPositions()),
               x+10,y+105,clrWhite,9);

   DrawMAPOHistogram(x+10,y+145,330,55);

   CreateButton(PFX+"BUY","BUY",x+10,y+225,70,clrForestGreen);
   CreateButton(PFX+"SELL","SELL",x+85,y+225,70,clrFireBrick);
   CreateButton(PFX+"PAUSE",(g_paused?"RESUME":"PAUSE"),
                x+160,y+225,75,clrDarkSlateGray);
   CreateButton(PFX+"STOP","STOP",x+240,y+225,70,clrMaroon);
   CreateButton(PFX+"CLOSE","CLOSE EA",x+10,y+253,140,clrDarkSlateGray);
   CreateButton(PFX+"AUTO",(g_auto?"AUTO ON":"AUTO OFF"),
                x+160,y+253,150,clrDarkSlateGray);
   CreateLabel(PFX+"FOOT","Magic: "+(string)InpMagic+
               " | Cooldown: "+IntegerToString(InpCooldownSeconds)+"s",
               x+10,y+286,clrSilver,8);
}

//============================== SIGNAL ENGINE =======================
void EvaluateNewBar()
{
   MqlRates rates[];
   ArraySetAsSeries(rates,true);
   int need=MathMax(600,InpMAPOMaximum+InpMAPOSmooth+InpHMAPeriod+50);
   int copied=CopyRates(_Symbol,_Period,0,need,rates);
   if(copied<InpMAPOMaximum+InpMAPOSmooth+InpHMAPeriod+10) return;

   bool utBuy=false,utSell=false;
   double trail=0.0;
   if(!CalculateUT(rates,copied,utBuy,utSell,trail)) return;
   g_utTrail=trail;

   double mapo=50.0,mapoLen=0.0;
   if(!CalculateMAPO(rates,copied,1,mapo,mapoLen)) return;
   g_mapo=mapo;
   g_mapoLen=mapoLen;

   double hma1=HMAAt(rates,1,InpHMAPeriod);
   double hma2=HMAAt(rates,2,InpHMAPeriod);
   bool hmaUp=(hma1>hma2);
   bool hmaDown=(hma1<hma2);
   bool mapoBull=(!InpUseMAPOFilter || mapo>50.0);
   bool mapoBear=(!InpUseMAPOFilter || mapo<50.0);

   bool orbBull=true,orbBear=true;
   if(InpUseORBFilter)
   {
      orbBull=(g_orbReady && rates[1].close>g_orbHigh);
      orbBear=(g_orbReady && rates[1].close<g_orbLow);
   }

   // Plot only the fully synchronized signal: UT cross + MAPO side + HMA slope + optional ORB.
   bool buy=utBuy && mapoBull && (!InpUseHMAFilter || hmaUp) && orbBull;
   bool sell=utSell && mapoBear && (!InpUseHMAFilter || hmaDown) && orbBear;
   g_lastBuySignal=buy;
   g_lastSellSignal=sell;

   if(buy) DrawSignalArrow(true,rates[1].time,rates[1].low-3*Pt());
   if(sell) DrawSignalArrow(false,rates[1].time,rates[1].high+3*Pt());

   if(InpCloseOnReverse)
   {
      if(buy) CloseOurPositions();
      if(sell) CloseOurPositions();
   }

   if(buy) SendEntry(true,false);
   else if(sell) SendEntry(false,false);

   if(InpPlotHMA) DrawHMA(rates,copied);
}

//============================== EVENTS ==============================
int OnInit()
{
   if(InpUTATRPeriod<1 || InpHMAPeriod<2 ||
      InpMAPOMinimum<1 || InpMAPOMaximum<InpMAPOMinimum ||
      InpMAPOSmooth<1 || InpLots<=0.0)
   {
      Print("Parâmetros inválidos. Confira períodos, lote e MAPO.");
      return INIT_PARAMETERS_INCORRECT;
   }

   g_atrHandle=iATR(_Symbol,_Period,InpUTATRPeriod);
   if(g_atrHandle==INVALID_HANDLE)
   {
      Print("Não foi possível criar o ATR. Erro=",GetLastError());
      return INIT_FAILED;
   }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpDeviationPoints);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_auto=InpAutoTrading;
   g_dayKey=DayKey(TimeCurrent());
   g_dayStartEquity=AccountInfoDouble(ACCOUNT_EQUITY);
   g_dayStartBalance=AccountInfoDouble(ACCOUNT_BALANCE);
   g_orbDate=TimeCurrent();

   UpdateORB();
   Print("SVMKR SUPER EA iniciado. Indicadores internos: UT, HMA, ORB e MAPO.");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(g_atrHandle!=INVALID_HANDLE) IndicatorRelease(g_atrHandle);
   ObjectsDeleteAll(0,PFX);
   ChartRedraw();
}

void OnTick()
{
   ManageTrailing();
   UpdateORB();
   CheckDailyLimits();

   datetime currentBar=iTime(_Symbol,_Period,0);
   if(currentBar!=0 && currentBar!=g_lastBar)
   {
      g_lastBar=currentBar;
      if(!g_paused && !g_stopped) EvaluateNewBar();
   }
   if(InpShowPanel) DrawPanel();
}

void OnChartEvent(const int id,const long &lparam,
                  const double &dparam,const string &sparam)
{
   if(id!=CHARTEVENT_OBJECT_CLICK) return;

   if(sparam==PFX+"BUY")
      SendEntry(true,true);
   else if(sparam==PFX+"SELL")
      SendEntry(false,true);
   else if(sparam==PFX+"PAUSE")
      g_paused=!g_paused;
   else if(sparam==PFX+"STOP")
   {
      g_stopped=true;
      g_paused=true;
      g_auto=false;
      CloseEverythingEA();
   }
   else if(sparam==PFX+"CLOSE")
      CloseEverythingEA();
   else if(sparam==PFX+"AUTO")
   {
      if(!g_stopped) g_auto=!g_auto;
   }

   ObjectSetInteger(0,sparam,OBJPROP_STATE,false);
   DrawPanel();
   ChartRedraw();
}
