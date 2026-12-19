//+------------------------------------------------------------------+
//|                                      TreeEA_AcrossMA_Protect.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                             ThreeMA_Cross_EA.mq5  |
//|  Estratégia: cruzamento/alinhamento das médias 20, 50 e 200      |
//|  Entrada confirmada em candle fechado + filtro opcional HTF       |
//+------------------------------------------------------------------+
#property strict
#property version   "1.00"
#property description "EA de cruzamento das médias 20/50/200 com ATR e filtro D1/H4/H1"

#include <Trade/Trade.mqh>

CTrade trade;

enum ENUM_LOT_MODE
  {
   LOT_FIXED = 0,
   LOT_RISK_PERCENT = 1
  };

input group "=== MÉDIAS ==="
input int             InpFastPeriod          = 20;
input int             InpMediumPeriod        = 50;
input int             InpSlowPeriod          = 200;
input ENUM_MA_METHOD  InpMAMethod            = MODE_EMA;
input ENUM_APPLIED_PRICE InpMAPrice          = PRICE_CLOSE;
input ENUM_TIMEFRAMES InpSignalTF            = PERIOD_CURRENT;
input bool            InpRequireCandleCross   = true;
input bool            InpCloseOpposite       = true;

input group "=== CONFIRMAÇÃO D1/H4/H1 ==="
input bool            InpUseHTFConfirmation   = true;
input ENUM_TIMEFRAMES InpHTF1                = PERIOD_D1;
input ENUM_TIMEFRAMES InpHTF2                = PERIOD_H4;
input ENUM_TIMEFRAMES InpHTF3                = PERIOD_H1;
input int             InpMinHTFConfirm       = 2;
input bool            InpRequireAllHTF       = false;

input group "=== RISCO E ORDENS ==="
input ulong           InpMagic               = 20261210;
input ENUM_LOT_MODE   InpLotMode             = LOT_FIXED;
input double          InpFixedLot            = 0.01;
input double          InpRiskPercent         = 1.0;
input int             InpMaxSpreadPoints     = 30;
input int             InpDeviationPoints     = 20;
input bool            InpOnePositionOnly    = true;

input group "=== ATR / STOP / ALVO ==="
input int             InpATRPeriod           = 14;
input double          InpSL_ATR              = 1.5;
input double          InpTP_ATR              = 3.0;
input bool            InpUseBreakEven        = true;
input double          InpBreakEvenR          = 1.0;
input int             InpBreakEvenOffsetPts  = 2;
input bool            InpUseTrailing         = true;
input double          InpTrailStartR         = 0.5;
input double          InpTrailATR            = 1.0;

input group "=== PROTEÇÃO: COOLDOWN / DD / MARGEM ==="
input int             InpCooldownMinutes     = 15;
input double          InpMaxDailyLossUSD     = 100.0;
input double          InpMaxDailyDDPercent   = 3.0;
input double          InpMinMarginLevel      = 200.0;
input int             InpMaxDailyTrades      = 20;
input int             InpMaxDailyLosses      = 3;
input bool            InpBlockAfterRiskHit   = true;

input group "=== HORÁRIO ==="
input bool            InpUseSessionFilter    = false;
input int             InpSessionStartHour    = 8;
input int             InpSessionEndHour      = 18;

input group "=== VISUAL ==="
input bool            InpDrawSignals         = true;
input color           InpBuyColor            = clrLimeGreen;
input color           InpSellColor           = clrTomato;

int g_fast_signal = INVALID_HANDLE;
int g_med_signal  = INVALID_HANDLE;
int g_slow_signal = INVALID_HANDLE;
int g_atr_signal  = INVALID_HANDLE;

int g_fast_htf[3] = {INVALID_HANDLE, INVALID_HANDLE, INVALID_HANDLE};
int g_med_htf[3]  = {INVALID_HANDLE, INVALID_HANDLE, INVALID_HANDLE};
int g_slow_htf[3] = {INVALID_HANDLE, INVALID_HANDLE, INVALID_HANDLE};
ENUM_TIMEFRAMES g_htf[3];

datetime g_last_bar = 0;
datetime g_last_exit = 0;
datetime g_day_start = 0;
double   g_day_start_equity = 0.0;
double   g_day_pnl = 0.0;
int      g_day_trades = 0;
int      g_day_losses = 0;
bool     g_risk_blocked = false;
string   g_prefix = "3MA_";

//+------------------------------------------------------------------+
//| Utilidades                                                       |
//+------------------------------------------------------------------+
ENUM_TIMEFRAMES SignalTF()
  {
   return (InpSignalTF == PERIOD_CURRENT ? (ENUM_TIMEFRAMES)_Period : InpSignalTF);
  }

string TFName(const ENUM_TIMEFRAMES tf)
  {
   string s = EnumToString(tf);
   StringReplace(s,"PERIOD_","");
   return s;
  }

bool ReadHandle(const int handle,const int shift,double &value)
  {
   if(handle == INVALID_HANDLE) return false;
   double data[1];
   if(CopyBuffer(handle,0,shift,1,data) != 1) return false;
   value = data[0];
   return (value != EMPTY_VALUE && MathIsValidNumber(value));
  }

bool IsNewBar()
  {
   datetime t = iTime(_Symbol,SignalTF(),0);
   if(t <= 0) return false;
   if(t == g_last_bar) return false;
   g_last_bar = t;
   return true;
  }

bool InSession()
  {
   if(!InpUseSessionFilter) return true;
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(),dt);
   if(InpSessionStartHour == InpSessionEndHour) return true;
   if(InpSessionStartHour < InpSessionEndHour)
      return (dt.hour >= InpSessionStartHour && dt.hour < InpSessionEndHour);
   return (dt.hour >= InpSessionStartHour || dt.hour < InpSessionEndHour);
  }

bool SpreadOK()
  {
   double ask = SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol,SYMBOL_BID);
   if(ask <= 0 || bid <= 0) return false;
   double spread_points = (ask - bid) / _Point;
   return (spread_points <= InpMaxSpreadPoints);
  }

int VolumeDigits()
  {
   double step = SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   int d = 0;
   while(d < 8 && NormalizeDouble(step,d) != step) d++;
   return d;
  }

double NormalizeLot(double lot)
  {
   double min_lot = SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double max_lot = SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double step    = SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(step <= 0) step = min_lot;
   if(step <= 0) step = 0.01;
   lot = MathFloor(lot / step) * step;
   lot = MathMax(min_lot,MathMin(max_lot,lot));
   return NormalizeDouble(lot,VolumeDigits());
  }

double StopsDistance()
  {
   long stops  = SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   long freeze = SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL);
   return (double)MathMax(stops,freeze) * _Point;
  }

double LotByRisk(const double sl_distance)
  {
   if(InpLotMode == LOT_FIXED) return NormalizeLot(InpFixedLot);
   if(sl_distance <= 0) return NormalizeLot(InpFixedLot);

   double tick_value = SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE);
   double tick_size  = SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   double equity     = AccountInfoDouble(ACCOUNT_EQUITY);
   double risk_money = equity * InpRiskPercent / 100.0;
   if(tick_value <= 0 || tick_size <= 0 || risk_money <= 0)
      return NormalizeLot(InpFixedLot);

   double loss_per_lot = sl_distance / tick_size * tick_value;
   if(loss_per_lot <= 0) return NormalizeLot(InpFixedLot);
   return NormalizeLot(risk_money / loss_per_lot);
  }

bool GetPositionForEA(ulong &ticket)
  {
   ticket = 0;
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      ticket = t;
      return true;
     }
   return false;
  }

int PositionDirection()
  {
   ulong ticket;
   if(!GetPositionForEA(ticket)) return 0;
   long type = PositionGetInteger(POSITION_TYPE);
   return (type == POSITION_TYPE_BUY ? 1 : -1);
  }

//+------------------------------------------------------------------+
//| Direção das médias                                               |
//+------------------------------------------------------------------+
int Alignment(const int fast_handle,const int med_handle,const int slow_handle,const int shift)
  {
   double fast,med,slow;
   if(!ReadHandle(fast_handle,shift,fast)) return 0;
   if(!ReadHandle(med_handle,shift,med)) return 0;
   if(!ReadHandle(slow_handle,shift,slow)) return 0;
   if(fast > med && med > slow) return 1;
   if(fast < med && med < slow) return -1;
   return 0;
  }

int SignalDirection()
  {
   int now = Alignment(g_fast_signal,g_med_signal,g_slow_signal,1);
   if(now == 0) return 0;

   double close1 = iClose(_Symbol,SignalTF(),1);
   double close2 = iClose(_Symbol,SignalTF(),2);
   double fast1,fast2;
   if(!ReadHandle(g_fast_signal,1,fast1) || !ReadHandle(g_fast_signal,2,fast2)) return 0;

   bool crossed_up   = (close2 <= fast2 && close1 > fast1);
   bool crossed_down = (close2 >= fast2 && close1 < fast1);

   if(InpRequireCandleCross)
     {
      if(now == 1 && !crossed_up) return 0;
      if(now == -1 && !crossed_down) return 0;
     }
   return now;
  }

int HTFDirection()
  {
   if(!InpUseHTFConfirmation) return 0;
   int buy=0,sell=0,valid=0;
   for(int i=0;i<3;i++)
     {
      if(g_htf[i] == PERIOD_CURRENT) continue;
      int d = Alignment(g_fast_htf[i],g_med_htf[i],g_slow_htf[i],1);
      if(d == 1) buy++;
      if(d == -1) sell++;
      if(d != 0) valid++;
     }
   if(InpRequireAllHTF)
     {
      if(valid < 3) return 0;
      if(buy == 3) return 1;
      if(sell == 3) return -1;
      return 0;
     }
   if(buy >= InpMinHTFConfirm && buy > sell) return 1;
   if(sell >= InpMinHTFConfirm && sell > buy) return -1;
   return 0;
  }

//+------------------------------------------------------------------+
//| Proteções de conta e sessão                                      |
//+------------------------------------------------------------------+
datetime StartOfDay()
  {
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(),dt);
   dt.hour=0; dt.min=0; dt.sec=0;
   return StructToTime(dt);
  }

void RefreshRiskState()
  {
   datetime today=StartOfDay();
   if(today!=g_day_start)
     {
      g_day_start=today;
      g_day_start_equity=AccountInfoDouble(ACCOUNT_EQUITY);
      g_risk_blocked=false;
     }
   if(!HistorySelect(g_day_start,TimeCurrent())) return;
   g_day_pnl=0.0; g_day_trades=0; g_day_losses=0; g_last_exit=0;
   int total=HistoryDealsTotal();
   for(int i=0;i<total;i++)
     {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      if(HistoryDealGetString(deal,DEAL_SYMBOL)!=_Symbol) continue;
      if((ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=InpMagic) continue;
      long entry=HistoryDealGetInteger(deal,DEAL_ENTRY);
      double result=HistoryDealGetDouble(deal,DEAL_PROFIT)+HistoryDealGetDouble(deal,DEAL_COMMISSION)+HistoryDealGetDouble(deal,DEAL_SWAP);
      if(entry==DEAL_ENTRY_OUT || entry==DEAL_ENTRY_OUT_BY)
        {
         g_day_pnl+=result;
         g_day_trades++;
         if(result<0) g_day_losses++;
         datetime dt=(datetime)HistoryDealGetInteger(deal,DEAL_TIME);
         if(dt>g_last_exit) g_last_exit=dt;
        }
     }
   double equity=AccountInfoDouble(ACCOUNT_EQUITY);
   double dd=0.0;
   if(g_day_start_equity>0) dd=(g_day_start_equity-equity)/g_day_start_equity*100.0;
   double margin_level=AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   bool loss_hit=(InpMaxDailyLossUSD>0 && g_day_pnl<=-InpMaxDailyLossUSD);
   bool dd_hit=(InpMaxDailyDDPercent>0 && dd>=InpMaxDailyDDPercent);
   bool margin_hit=(InpMinMarginLevel>0 && margin_level>0 && margin_level<InpMinMarginLevel);
   bool trades_hit=(InpMaxDailyTrades>0 && g_day_trades>=InpMaxDailyTrades);
   bool losses_hit=(InpMaxDailyLosses>0 && g_day_losses>=InpMaxDailyLosses);
   if(InpBlockAfterRiskHit && (loss_hit||dd_hit||margin_hit||trades_hit||losses_hit)) g_risk_blocked=true;
  }

bool RiskGuardsOK()
  {
   RefreshRiskState();
   if(g_risk_blocked) return false;
   if(InpCooldownMinutes>0 && g_last_exit>0 && (TimeCurrent()-g_last_exit)<InpCooldownMinutes*60) return false;
   double margin_level=AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   if(InpMinMarginLevel>0 && margin_level>0 && margin_level<InpMinMarginLevel) return false;
   return true;
  }

//+------------------------------------------------------------------+
//| Execução                                                         |
//+------------------------------------------------------------------+
bool BuildStops(const bool buy,const double entry,double &sl,double &tp,double &sl_distance)
  {
   double atr;
   if(!ReadHandle(g_atr_signal,1,atr) || atr <= 0) return false;
   sl_distance = MathMax(atr * InpSL_ATR,StopsDistance() + _Point);
   double tp_distance = MathMax(atr * InpTP_ATR,StopsDistance() + _Point);
   sl = NormalizeDouble(buy ? entry - sl_distance : entry + sl_distance,_Digits);
   tp = NormalizeDouble(buy ? entry + tp_distance : entry - tp_distance,_Digits);
   return true;
  }

bool OpenTrade(const int direction)
  {
   if(direction == 0 || !SpreadOK() || !InSession() || !RiskGuardsOK()) return false;
   ulong existing_ticket;
   if(InpOnePositionOnly && GetPositionForEA(existing_ticket)) return false;

   double entry = (direction > 0 ? SymbolInfoDouble(_Symbol,SYMBOL_ASK) : SymbolInfoDouble(_Symbol,SYMBOL_BID));
   double sl,tp,sl_distance;
   if(entry <= 0 || !BuildStops(direction > 0,entry,sl,tp,sl_distance)) return false;
   double lot = LotByRisk(sl_distance);
   if(lot <= 0) return false;

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpDeviationPoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   string comment = direction > 0 ? "3MA BUY" : "3MA SELL";
   bool ok = direction > 0 ? trade.Buy(lot,_Symbol,0,sl,tp,comment)
                           : trade.Sell(lot,_Symbol,0,sl,tp,comment);
   if(!ok)
      Print("Falha ao abrir ordem: ",trade.ResultRetcode()," ",trade.ResultRetcodeDescription());
   return ok;
  }

void CloseOpposite(const int direction)
  {
   ulong ticket;
   if(!GetPositionForEA(ticket)) return;
   int current = PositionDirection();
   if(current != 0 && current != direction)
      trade.PositionClose(ticket);
  }

//+------------------------------------------------------------------+
//| Gestão da posição                                                |
//+------------------------------------------------------------------+
void ManagePosition()
  {
   ulong ticket;
   if(!GetPositionForEA(ticket)) return;
   if(!PositionSelectByTicket(ticket)) return;

   int direction = PositionDirection();
   double open = PositionGetDouble(POSITION_PRICE_OPEN);
   double sl   = PositionGetDouble(POSITION_SL);
   double tp   = PositionGetDouble(POSITION_TP);
   double price = direction > 0 ? SymbolInfoDouble(_Symbol,SYMBOL_BID) : SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double risk = MathAbs(open - sl);
   if(risk <= 0 || price <= 0) return;
   double profit_distance = direction > 0 ? price-open : open-price;
   double r = profit_distance / risk;

   if(InpUseBreakEven && r >= InpBreakEvenR)
     {
      double be = NormalizeDouble(direction > 0 ? open + InpBreakEvenOffsetPts*_Point
                                                : open - InpBreakEvenOffsetPts*_Point,_Digits);
      bool improve = direction > 0 ? (sl == 0 || be > sl) : (sl == 0 || be < sl);
      if(improve) trade.PositionModify(ticket,be,tp);
     }

   if(InpUseTrailing && r >= InpTrailStartR)
     {
      double atr;
      if(!ReadHandle(g_atr_signal,1,atr)) return;
      double trail_dist = MathMax(atr*InpTrailATR,StopsDistance()+_Point);
      double new_sl = NormalizeDouble(direction > 0 ? price-trail_dist : price+trail_dist,_Digits);
      bool improve = direction > 0 ? (new_sl > sl) : (sl == 0 || new_sl < sl);
      if(improve) trade.PositionModify(ticket,new_sl,tp);
     }
  }

//+------------------------------------------------------------------+
//| Visual                                                           |
//+------------------------------------------------------------------+
void DrawSignal(const int direction)
  {
   if(!InpDrawSignals || direction == 0) return;
   datetime t = iTime(_Symbol,SignalTF(),1);
   double p = direction > 0 ? iLow(_Symbol,SignalTF(),1) : iHigh(_Symbol,SignalTF(),1);
   string name = g_prefix + (direction > 0 ? "BUY_" : "SELL_") + IntegerToString((long)t);
   if(ObjectFind(0,name) >= 0) return;
   if(!ObjectCreate(0,name,OBJ_ARROW,0,t,p)) return;
   ObjectSetInteger(0,name,OBJPROP_ARROWCODE,direction > 0 ? 233 : 234);
   ObjectSetInteger(0,name,OBJPROP_COLOR,direction > 0 ? InpBuyColor : InpSellColor);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,2);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
  }

//+------------------------------------------------------------------+
//| Ciclo de vida                                                     |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpFastPeriod <= 0 || InpMediumPeriod <= InpFastPeriod || InpSlowPeriod <= InpMediumPeriod)
     {
      Print("Períodos inválidos: use Fast < Medium < Slow.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpMinHTFConfirm < 1 || InpMinHTFConfirm > 3) return INIT_PARAMETERS_INCORRECT;

   ENUM_TIMEFRAMES tf = SignalTF();
   g_fast_signal = iMA(_Symbol,tf,InpFastPeriod,0,InpMAMethod,InpMAPrice);
   g_med_signal  = iMA(_Symbol,tf,InpMediumPeriod,0,InpMAMethod,InpMAPrice);
   g_slow_signal = iMA(_Symbol,tf,InpSlowPeriod,0,InpMAMethod,InpMAPrice);
   g_atr_signal  = iATR(_Symbol,tf,InpATRPeriod);
   if(g_fast_signal == INVALID_HANDLE || g_med_signal == INVALID_HANDLE ||
      g_slow_signal == INVALID_HANDLE || g_atr_signal == INVALID_HANDLE)
      return INIT_FAILED;

   g_htf[0]=InpHTF1; g_htf[1]=InpHTF2; g_htf[2]=InpHTF3;
   for(int i=0;i<3;i++)
     {
      g_fast_htf[i] = iMA(_Symbol,g_htf[i],InpFastPeriod,0,InpMAMethod,InpMAPrice);
      g_med_htf[i]  = iMA(_Symbol,g_htf[i],InpMediumPeriod,0,InpMAMethod,InpMAPrice);
      g_slow_htf[i] = iMA(_Symbol,g_htf[i],InpSlowPeriod,0,InpMAMethod,InpMAPrice);
      if(g_fast_htf[i] == INVALID_HANDLE || g_med_htf[i] == INVALID_HANDLE || g_slow_htf[i] == INVALID_HANDLE)
         return INIT_FAILED;
     }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpDeviationPoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   g_last_bar = iTime(_Symbol,tf,0);
   g_day_start = StartOfDay();
   g_day_start_equity = AccountInfoDouble(ACCOUNT_EQUITY);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   if(g_fast_signal != INVALID_HANDLE) IndicatorRelease(g_fast_signal);
   if(g_med_signal  != INVALID_HANDLE) IndicatorRelease(g_med_signal);
   if(g_slow_signal != INVALID_HANDLE) IndicatorRelease(g_slow_signal);
   if(g_atr_signal  != INVALID_HANDLE) IndicatorRelease(g_atr_signal);
   for(int i=0;i<3;i++)
     {
      if(g_fast_htf[i] != INVALID_HANDLE) IndicatorRelease(g_fast_htf[i]);
      if(g_med_htf[i]  != INVALID_HANDLE) IndicatorRelease(g_med_htf[i]);
      if(g_slow_htf[i] != INVALID_HANDLE) IndicatorRelease(g_slow_htf[i]);
     }
   ObjectsDeleteAll(0,g_prefix);
  }

void OnTick()
  {
   RefreshRiskState();
   ManagePosition();
   if(!IsNewBar()) return;

   int signal = SignalDirection();
   int htf = HTFDirection();
   if(signal == 0) return;
   if(InpUseHTFConfirmation && htf != signal) return;

   DrawSignal(signal);
   if(InpCloseOpposite) CloseOpposite(signal);
   if(InpOnePositionOnly)
     {
      ulong ticket;
      if(GetPositionForEA(ticket)) return;
     }
   OpenTrade(signal);
  }
//+------------------------------------------------------------------+
