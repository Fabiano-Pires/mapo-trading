//+------------------------------------------------------------------+
//|                              PULSE_STRIKE_EA_PROTECTED_MANUS.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                 PULSE_STRIKER_EA_PROTECTED.mq5                   |
//| Burst statistical scalper with BE, ATR trailing and dashboard    |
//+------------------------------------------------------------------+
#property strict
#property version   "2.00"
#property description "PulseStrike with adaptive protection. Test on real ticks and demo first."

#include <Trade/Trade.mqh>
CTrade trade;

input group "=== Burst Detection ==="
input int    InpBurstWindowSeconds = 4;
input int    InpStatsSampleCount   = 120;
input double InpZScoreThreshold    = 3.0;
input bool   InpModeIsMomentum     = true;

input group "=== Trade Management ==="
input int    InpVolATRPeriod       = 14;
input double InpRiskPercent        = 0.5;
input double InpTakeProfitATRMult  = 0.35;
input double InpStopLossATRMult    = 0.55;
input double InpMinTPToSpreadRatio = 3.0;
input int    InpMaxSpreadPoints    = 20;
input int    InpCooldownSeconds    = 5;
input int    InpSlippagePoints     = 5;
input ulong  InpMagicNumber        = 771001;

input group "=== Break-Even and Trailing ==="
input bool   InpUseBreakEven       = true;
input double InpBEStartATR         = 0.20;
input double InpBEOffsetATR        = 0.03;
input bool   InpUseTrailingStop    = true;
input double InpTrailingStartATR   = 0.25;
input double InpTrailingDistanceATR= 0.15;
input double InpTrailingStepATR    = 0.05;
input bool   InpTrailOnlyProfit    = true;

input group "=== Daily Safety ==="
input int    InpMaxTradesPerDay       = 100;
input double InpDailyLossLimitPercent = 3.0;

input group "=== Session Filter ==="
input bool   InpUseSessionFilter = false;
input int    InpSessionStartHour = 7;
input int    InpSessionEndHour   = 20;

input group "=== Dashboard ==="
input bool   InpDrawOnChart = true;
input int    InpPanelX      = 40;
input int    InpPanelY      = 30;
input string InpPanelPrefix = "PSP_";

ulong    g_activeTicket=0;
datetime g_lastEntryTime=0;
string   g_currentDayKey="";
double   g_dayStartBalance=0.0;
int      g_tradesToday=0;
int      g_totalTrades=0, g_totalWins=0;
datetime g_tickTime[];
double   g_tickPrice[];
double   g_burstReturns[];
datetime g_lastStatsSampleTime=0;
int      g_atrHandle=INVALID_HANDLE;
string   g_status="INICIALIZANDO";
string   g_lastAction="-";

double PointValue(const string symbol)
  {
   double point=SymbolInfoDouble(symbol,SYMBOL_POINT);
   double tickSize=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE);
   double tickValue=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_VALUE);
   if(tickValue<=0) tickValue=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_VALUE_PROFIT);
   if(point<=0 || tickSize<=0 || tickValue<=0) return 0.0;
   return tickValue*(point/tickSize);
  }

double NormalizePrice(const double price)
  {
   double ts=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   int digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   if(ts<=0) return NormalizeDouble(price,digits);
   return NormalizeDouble(MathRound(price/ts)*ts,digits);
  }

double NormalizeVolume(double volume)
  {
   double mn=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double mx=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(mn<=0 || mx<=0 || step<=0) return 0.0;
   volume=MathFloor(volume/step+1e-9)*step;
   if(volume>mx) volume=mx;
   if(volume<mn) return 0.0;
   int digits=0; double s=step;
   while(digits<8 && MathAbs(s-MathRound(s))>1e-9) { s*=10.0; digits++; }
   return NormalizeDouble(volume,digits);
  }

double MinStopDistance()
  {
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   long stops=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   long freeze=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL);
   return (double)MathMax(stops,freeze)*point;
  }

bool InSession()
  {
   if(!InpUseSessionFilter) return true;
   MqlDateTime dt; TimeToStruct(TimeCurrent(),dt);
   if(InpSessionStartHour<=InpSessionEndHour)
      return dt.hour>=InpSessionStartHour && dt.hour<InpSessionEndHour;
   return dt.hour>=InpSessionStartHour || dt.hour<InpSessionEndHour;
  }

double GetATR()
  {
   double b[]; ArraySetAsSeries(b,true);
   if(CopyBuffer(g_atrHandle,0,1,1,b)<1) return 0.0;
   return b[0];
  }

void CheckDailyReset()
  {
   MqlDateTime dt; TimeToStruct(TimeCurrent(),dt);
   string key=StringFormat("%04d.%02d.%02d",dt.year,dt.mon,dt.day);
   if(key!=g_currentDayKey)
     {
      g_currentDayKey=key;
      g_dayStartBalance=AccountInfoDouble(ACCOUNT_BALANCE);
      g_tradesToday=0;
     }
  }

void RecordTick()
  {
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   if(bid<=0 || ask<=0) return;
   int n=ArraySize(g_tickTime); ArrayResize(g_tickTime,n+1); ArrayResize(g_tickPrice,n+1);
   g_tickTime[n]=TimeCurrent(); g_tickPrice[n]=(bid+ask)/2.0;
   datetime cutoff=TimeCurrent()-InpBurstWindowSeconds;
   while(ArraySize(g_tickTime)>0 && g_tickTime[0]<cutoff)
     { ArrayRemove(g_tickTime,0,1); ArrayRemove(g_tickPrice,0,1); }
  }

void UpdateBurstStats()
  {
   if(ArraySize(g_tickPrice)<2 || TimeCurrent()-g_lastStatsSampleTime<InpBurstWindowSeconds) return;
   double p0=g_tickPrice[0], p1=g_tickPrice[ArraySize(g_tickPrice)-1];
   if(p0<=0) return;
   int n=ArraySize(g_burstReturns); ArrayResize(g_burstReturns,n+1);
   g_burstReturns[n]=(p1-p0)/p0;
   if(ArraySize(g_burstReturns)>InpStatsSampleCount)
      ArrayRemove(g_burstReturns,0,ArraySize(g_burstReturns)-InpStatsSampleCount);
   g_lastStatsSampleTime=TimeCurrent();
  }

bool GetBurstZScore(const double currentMove,double &z)
  {
   int n=ArraySize(g_burstReturns); if(n<20) return false;
   double mean=0;
   for(int i=0;i<n;i++) mean+=g_burstReturns[i]; mean/=n;
   double var=0;
   for(int i=0;i<n;i++) var+=(g_burstReturns[i]-mean)*(g_burstReturns[i]-mean);
   double sd=MathSqrt(var/n); if(sd<=0) return false;
   z=(currentMove-mean)/sd; return true;
  }

bool SelectOwnPosition()
  {
   if(!PositionSelect(_Symbol)) return false;
   if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) return false;
   g_activeTicket=(ulong)PositionGetInteger(POSITION_TICKET); return true;
  }

void ManageProtection()
  {
   if(!SelectOwnPosition()) { g_activeTicket=0; return; }
   double atr=GetATR(); if(atr<=0) return;
   long type=PositionGetInteger(POSITION_TYPE);
   double open=PositionGetDouble(POSITION_PRICE_OPEN);
   double oldSL=PositionGetDouble(POSITION_SL);
   double tp=PositionGetDouble(POSITION_TP);
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   double spread=MathMax(0.0,ask-bid);
   double current=(type==POSITION_TYPE_BUY)?bid:ask;
   double move=(type==POSITION_TYPE_BUY)?current-open:open-current;
   double candidate=oldSL;
   bool protection=false;

   if(InpUseBreakEven && move>=InpBEStartATR*atr)
     {
      double offset=MathMax(InpBEOffsetATR*atr,spread*1.10);
      double be=(type==POSITION_TYPE_BUY)?open+offset:open-offset;
      candidate=(oldSL==0.0)?be:((type==POSITION_TYPE_BUY)?MathMax(oldSL,be):MathMin(oldSL,be));
      protection=true;
     }
   if(InpUseTrailingStop && move>=InpTrailingStartATR*atr)
     {
      double trail=InpTrailingDistanceATR*atr;
      double tr=(type==POSITION_TYPE_BUY)?bid-trail:ask+trail;
      candidate=(oldSL==0.0)?tr:((type==POSITION_TYPE_BUY)?MathMax(candidate,tr):MathMin(candidate,tr));
      protection=true;
     }
   if(!protection) { g_status="OPERANDO"; return; }

   double minDist=MinStopDistance();
   if(type==POSITION_TYPE_BUY) candidate=MathMin(candidate,bid-minDist);
   else candidate=MathMax(candidate,ask+minDist);
   candidate=NormalizePrice(candidate);
   if(candidate<=0) return;

   bool improves=(oldSL==0.0) || (type==POSITION_TYPE_BUY && candidate>oldSL+point) ||
                 (type==POSITION_TYPE_SELL && candidate<oldSL-point);
   if(!improves) return;
   if(InpTrailOnlyProfit && ((type==POSITION_TYPE_BUY && candidate<=open) || (type==POSITION_TYPE_SELL && candidate>=open))) return;
   if(trade.PositionModify(_Symbol,candidate,tp))
     { g_status=(move>=InpTrailingStartATR*atr)?"TRAILING":"BREAK-EVEN"; g_lastAction=StringFormat("SL protegido %.5f",candidate); }
   else g_lastAction="Falha ao modificar SL: "+trade.ResultRetcodeDescription();
  }

void ManageClosedPosition()
  {
   if(g_activeTicket==0 || PositionSelectByTicket(g_activeTicket)) return;
   double profit=0;
   if(HistorySelectByPosition(g_activeTicket))
     {
      for(int i=0;i<HistoryDealsTotal();i++)
        { ulong d=HistoryDealGetTicket(i); profit+=HistoryDealGetDouble(d,DEAL_PROFIT)+HistoryDealGetDouble(d,DEAL_SWAP)+HistoryDealGetDouble(d,DEAL_COMMISSION); }
     }
   g_totalTrades++; if(profit>0) g_totalWins++;
   g_lastAction=StringFormat("Fechada %.2f",profit); g_activeTicket=0;
  }

bool RiskAllows(const double slDist,double &lot)
  {
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT); if(point<=0) return false;
   double balance=AccountInfoDouble(ACCOUNT_BALANCE);
   double risk=balance*InpRiskPercent/100.0;
   double vpp=PointValue(_Symbol); if(vpp<=0) return false;
   lot=NormalizeVolume(risk/((slDist/point)*vpp));
   if(lot<=0) return false;
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK), bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double price=(ask+bid)/2.0;
   double loss=0.0;
   ENUM_ORDER_TYPE ot=(g_lastAction=="BUY")?ORDER_TYPE_BUY:ORDER_TYPE_SELL;
   if(!OrderCalcProfit(ot,_Symbol,lot,price,(ot==ORDER_TYPE_BUY)?price-slDist:price+slDist,loss)) return false;
   if(MathAbs(loss)>risk*1.20) return false;
   return true;
  }

void TryEnter()
  {
   g_status="AGUARDANDO";
   if(SelectOwnPosition()) { g_status="OPERANDO"; return; }
   if(!InSession()) { g_status="FORA DA SESSAO"; return; }
   if(g_tradesToday>=InpMaxTradesPerDay) { g_status="LIMITE DE OPERACOES"; return; }
   if(AccountInfoDouble(ACCOUNT_BALANCE)-g_dayStartBalance<=-InpDailyLossLimitPercent/100.0*g_dayStartBalance) { g_status="LIMITE DE PERDA"; return; }
   if(TimeCurrent()-g_lastEntryTime<InpCooldownSeconds) { g_status="COOLDOWN"; return; }
   if(ArraySize(g_tickPrice)<2) return;
   double p0=g_tickPrice[0], p1=g_tickPrice[ArraySize(g_tickPrice)-1]; if(p0<=0) return;
   double z=0; if(!GetBurstZScore((p1-p0)/p0,z)) { g_status="FORMANDO BASE"; return; }
   if(MathAbs(z)<InpZScoreThreshold) return;
   int spread=(int)SymbolInfoInteger(_Symbol,SYMBOL_SPREAD);
   if(spread>InpMaxSpreadPoints) { g_status="SPREAD ALTO"; return; }
   double atr=GetATR(); if(atr<=0) return;
   bool buy=InpModeIsMomentum?(z>0):(z<0);
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   double tpDist=MathMax(InpTakeProfitATRMult*atr,MinStopDistance()*1.5);
   double slDist=MathMax(InpStopLossATRMult*atr,MinStopDistance()*1.5);
   if(tpDist<(double)spread*point*InpMinTPToSpreadRatio) { g_status="TP MENOR QUE CUSTO"; return; }
   g_lastAction=buy?"BUY":"SELL";
   double lot=0; if(!RiskAllows(slDist,lot)) { g_status="RISCO/LOTE INVALIDO"; return; }
   bool sent=buy?trade.Buy(lot,_Symbol,0,0,0,"PulseStrike"):trade.Sell(lot,_Symbol,0,0,0,"PulseStrike");
   if(!sent) { g_status="ERRO DE ENTRADA"; g_lastAction=trade.ResultRetcodeDescription(); return; }
   if(!PositionSelect(_Symbol)) { g_status="POSICAO NAO ENCONTRADA"; return; }
   double open=PositionGetDouble(POSITION_PRICE_OPEN);
   double sl=buy?open-slDist:open+slDist, tp=buy?open+tpDist:open-tpDist;
   sl=NormalizePrice(sl); tp=NormalizePrice(tp);
   if(!trade.PositionModify(_Symbol,sl,tp))
     { g_status="SEM PROTECAO"; trade.PositionClose(_Symbol); return; }
   g_activeTicket=(ulong)PositionGetInteger(POSITION_TICKET); g_lastEntryTime=TimeCurrent(); g_tradesToday++; g_status="OPERANDO";
  }

void SetLabel(const string name,const string text,const int row,const color col,const int size=10)
  {
   if(ObjectFind(0,name)<0)
     {
      ObjectCreate(0,name,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
      ObjectSetString(0,name,OBJPROP_FONT,"Consolas");
     }
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,InpPanelX);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,InpPanelY+row*18);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,size);
   ObjectSetInteger(0,name,OBJPROP_COLOR,col);
   ObjectSetString(0,name,OBJPROP_TEXT,text);
  }

void Dashboard()
  {
   if(!InpDrawOnChart) return;
   string cur=AccountInfoString(ACCOUNT_CURRENCY);
   double bal=AccountInfoDouble(ACCOUNT_BALANCE), eq=AccountInfoDouble(ACCOUNT_EQUITY);
   double margin=AccountInfoDouble(ACCOUNT_MARGIN), free=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double ml=AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   int spread=(int)SymbolInfoInteger(_Symbol,SYMBOL_SPREAD);
   double atr=GetATR();
   string pos="SEM POSICAO";
   if(SelectOwnPosition())
     pos=StringFormat("%s %.2f | P/L %.2f | SL %.5f | TP %.5f",PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY?"BUY":"SELL",PositionGetDouble(POSITION_VOLUME),PositionGetDouble(POSITION_PROFIT),PositionGetDouble(POSITION_SL),PositionGetDouble(POSITION_TP));
   color statusColor=(StringFind(g_status,"LIMITE")>=0||StringFind(g_status,"ERRO")>=0||g_status=="SPREAD ALTO")?clrTomato:(g_status=="OPERANDO"||g_status=="TRAILING"||g_status=="BREAK-EVEN"?clrLime:clrGold);
   SetLabel(InpPanelPrefix+"0","PULSE STRIKER PROTECTED | "+_Symbol,0,clrWhite,11);
   SetLabel(InpPanelPrefix+"1",StringFormat("Status: %s | Acao: %s",g_status,g_lastAction),1,statusColor);
   SetLabel(InpPanelPrefix+"2",StringFormat("Saldo: %.2f %s | Equity: %.2f",bal,cur,eq),2,clrSilver);
   SetLabel(InpPanelPrefix+"3",StringFormat("Margem: %.2f | Livre: %.2f | Nivel: %.0f%%",margin,free,ml),3,clrSilver);
   SetLabel(InpPanelPrefix+"4",StringFormat("Spread: %d pts | ATR: %.6f | Z-base: %d/%d",spread,atr,ArraySize(g_burstReturns),InpStatsSampleCount),4,clrSilver);
   SetLabel(InpPanelPrefix+"5",pos,5,clrAqua);
   SetLabel(InpPanelPrefix+"6",StringFormat("Operacoes hoje: %d/%d | Risco: %.2f%%",g_tradesToday,InpMaxTradesPerDay,InpRiskPercent),6,clrSilver);
   SetLabel(InpPanelPrefix+"7",StringFormat("BE %.2f ATR | Trail %.2f/%.2f ATR",InpBEStartATR,InpTrailingStartATR,InpTrailingDistanceATR),7,clrSilver);
   SetLabel(InpPanelPrefix+"8",StringFormat("Conta: %s | Magic: %I64u | Cooldown: %d s",cur,InpMagicNumber,InpCooldownSeconds),8,clrSilver);
   SetLabel(InpPanelPrefix+"9","Protecao: " + (InpUseBreakEven?"BE ON":"BE OFF") + " / " + (InpUseTrailingStop?"TRAIL ON":"TRAIL OFF"),9,clrWhite);
   ChartRedraw();
  }

int OnInit()
  {
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpSlippagePoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   g_atrHandle=iATR(_Symbol,_Period,InpVolATRPeriod);
   if(g_atrHandle==INVALID_HANDLE) return INIT_FAILED;
   CheckDailyReset();
   if(PositionSelect(_Symbol) && (ulong)PositionGetInteger(POSITION_MAGIC)==InpMagicNumber) g_activeTicket=(ulong)PositionGetInteger(POSITION_TICKET);
   EventSetTimer(1);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(g_atrHandle!=INVALID_HANDLE) IndicatorRelease(g_atrHandle);
   ObjectsDeleteAll(0,InpPanelPrefix,0,-1);
   Comment("");
  }

void OnTimer() { Dashboard(); }

void OnTick()
  {
   CheckDailyReset();
   RecordTick();
   UpdateBurstStats();
   ManageClosedPosition();
   ManageProtection();
   if(g_activeTicket==0) TryEnter();
   Dashboard();
  }
//+------------------------------------------------------------------+
