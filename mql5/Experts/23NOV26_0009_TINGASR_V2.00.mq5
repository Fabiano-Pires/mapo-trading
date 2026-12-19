//+------------------------------------------------------------------+
//|                                                     TingaSR.mq5  |
//|  Fusao: TingaHonesto (EMA5/12, filtros, protecoes)               |
//|       + GRID PRO AUTO (tendencia H4, stop estrutural, parciais)  |
//|       + MAPA DE SUPORTES/RESISTENCIAS (H4/D1/W1) plotado        |
//|                                                                  |
//|  Ideia: nada de metralhadora. Cada entrada precisa de:           |
//|    1) tendencia a favor (H4)                                     |
//|    2) rejeicao numa zona de S/R                                  |
//|    3) alvo na proxima zona oposta com R:R minimo                 |
//|    4) risco total da cesta dentro do teto                        |
//+------------------------------------------------------------------+
#property copyright "MetaTrader Assistant"
#property version   "2.00"
#property description "Entradas em zonas de S/R multi-timeframe, alvo na proxima zona, risco distribuido."
#property description "RISCO: opere em DEMO primeiro. Backtest nao garante resultado futuro."
#property strict

#include <Trade\Trade.mqh>

#define PFX "TSR_"

enum ENUM_DIR_MODE { DIRM_BOTH = 0, DIRM_BUY = 1, DIRM_SELL = 2 };

//--- 01
input group "=== 01. IDENTIDADE ==="
input long   InpMagic            = 20261106;
input string InpComment          = "TingaSR";
input ENUM_DIR_MODE InpDirMode   = DIRM_BOTH;     // Filtro de direcao

//--- 02
input group "=== 02. MAPA S/R ==="
input ENUM_TIMEFRAMES InpSR_TF1  = PERIOD_H4;     // TF1 (peso 1)
input int    InpSR_Bars1         = 400;           // barras analisadas TF1
input ENUM_TIMEFRAMES InpSR_TF2  = PERIOD_D1;     // TF2 (peso 2)
input int    InpSR_Bars2         = 250;
input bool   InpUseTF3           = true;          // usa TF3
input ENUM_TIMEFRAMES InpSR_TF3  = PERIOD_W1;     // TF3 (peso 3)
input int    InpSR_Bars3         = 120;
input int    InpPivotStrength    = 3;             // barras de cada lado do pivo
input double InpClusterATR       = 0.35;          // tolerancia de agrupamento (x ATR do TF1)
input double InpZoneHalfATR      = 0.15;          // meia-largura minima da zona (x ATR TF1)
input int    InpMinScore         = 3;             // pontuacao minima da zona
input bool   InpDrawSR           = true;          // plotar zonas
input int    InpDrawBars         = 300;           // barras para tras no desenho
input double InpDrawRangeATR     = 12.0;          // so plota zonas ate X ATR do preco

//--- 03
input group "=== 03. TENDENCIA E ENTRADA ==="
input ENUM_TIMEFRAMES InpTrendTF = PERIOD_H4;     // TF da tendencia (EMA50/200)
input bool   InpAllowCounter     = false;         // permite operar contra a tendencia
input int    InpEmaFast          = 5;             // EMA rapida (Tinga)
input int    InpEmaSlow          = 12;            // EMA lenta (Tinga)
input bool   InpUseEmaConfirm    = true;          // fecha acima/abaixo da EMA rapida
input double InpWickMin          = 0.30;          // pavio de rejeicao minimo (fracao do candle)
input double InpRsiMaxLong       = 68.0;
input double InpRsiMinShort      = 32.0;

//--- 04
input group "=== 04. STOP E ALVO ==="
input double InpSLBufferATR      = 0.25;          // folga do stop alem da zona (x ATR)
input double InpSLMaxATR         = 3.0;           // stop maximo (x ATR) - acima disso nao entra
input double InpTPBufferATR      = 0.20;          // alvo para antes da zona oposta (x ATR)
input double InpMinRR            = 1.5;           // R:R minimo
input double InpMaxTargetATR     = 12.0;          // alvo maximo (x ATR)

//--- 05
input group "=== 05. RISCO E DISTRIBUICAO ==="
input double InpRiskPct          = 0.7;           // risco por operacao (% saldo)
input double InpMaxTotalRiskPct  = 2.0;           // risco total aberto (% saldo)
input double InpMaxRiskHardPct   = 3.0;           // se lote minimo arrisca mais, nao opera
input int    InpMaxPositions     = 3;             // pernas simultaneas
input double InpSpacingATR       = 1.5;           // distancia minima entre pernas (x ATR)
input int    InpMinBarsBetween   = 3;             // barras entre entradas
input int    InpMaxTradesDay     = 4;             // entradas por dia
input double InpMinMarginLevel   = 300.0;

//--- 06
input group "=== 06. SAIDA (colher) ==="
input double InpTP1_R            = 1.0;           // parcial em X R
input double InpPart1Pct         = 50.0;          // % fechado na parcial
input double InpBEOffsetPts      = 20;            // zero a zero + folga (pontos)
input double InpTrailATR         = 1.5;           // trailing (x ATR)
input double InpTrailStepATR     = 0.3;           // passo do trailing (x ATR)

//--- 07
input group "=== 07. COFRE DIARIO ==="
input double InpDayLossPct       = 3.0;           // para o dia com -%
input double InpDayTargetPct     = 3.0;           // para NOVAS entradas com +%
input int    InpMaxSpreadPts     = 40;
input bool   InpUseHours         = true;
input int    InpHourStart        = 1;
input int    InpHourEnd          = 22;
input bool   InpCloseFriday      = true;
input int    InpFridayNoNewHour  = 18;
input int    InpFridayCloseHour  = 21;
input int    InpSlippage         = 30;

//--- 08
input group "=== 08. PAINEL ==="
input bool   InpShowPanel        = true;

//+------------------------------------------------------------------+
struct SRLevel { double price; double lo; double hi; int score; int touches; };
struct PosSt   { ulong tk; double R; bool p1; double ext; };

CTrade   trade;
SRLevel  g_lv[];
PosSt    g_ps[];
double   g_pp[];   // pivos (preco)
int      g_pw[];   // pivos (peso)
int      g_pn = 0;

int hEmaF=INVALID_HANDLE, hEmaS=INVALID_HANDLE, hAtrB=INVALID_HANDLE, hAtrS=INVALID_HANDLE;
int hRsi=INVALID_HANDLE, hE21=INVALID_HANDLE, hE55=INVALID_HANDLE, hT50=INVALID_HANDLE, hT200=INVALID_HANDLE;

double   g_point=0, g_tick=0, g_atrB=0, g_atrS=0;
int      g_digits=2;
long     g_stopsLvl=0;
bool     g_hedging=true;
int      g_bias=0, g_score=0;
datetime g_srBarTime=0;
datetime g_dayKey=0, g_lastEntry=0, g_closeBlock=0;
double   g_dayStartEq=0;
bool     g_dayHalt=false, g_dayTargetHit=false;
int      g_tradesToday=0;
string   g_status="iniciando", g_lastWhy="";
datetime g_lastPanel=0;

//+------------------------------------------------------------------+
double NP(double p)
  {
   if(g_tick>0) p=MathRound(p/g_tick)*g_tick;
   return NormalizeDouble(p,g_digits);
  }

double Get(int h,int b,int s)
  {
   double a[];
   if(CopyBuffer(h,b,s,1,a)!=1) return 0.0;
   return a[0];
  }

bool IsMine()
  {
   return (PositionGetString(POSITION_SYMBOL)==_Symbol && PositionGetInteger(POSITION_MAGIC)==InpMagic);
  }

int CountMine()
  {
   int c=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0) continue;
      if(IsMine()) c++;
     }
   return c;
  }

bool TradingAllowed(string &why)
  {
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) { why="AutoTrading desligado"; return false; }
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))           { why="EA sem permissao"; return false; }
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))   { why="conta sem negociacao"; return false; }
   if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))    { why="conta proibe EA"; return false; }
   if(SymbolInfoInteger(_Symbol,SYMBOL_TRADE_MODE)!=SYMBOL_TRADE_MODE_FULL) { why="simbolo restrito"; return false; }
   why="ok";
   return true;
  }

//+------------------------------------------------------------------+
//| Mapa de S/R                                                      |
//+------------------------------------------------------------------+
void CollectPivots(ENUM_TIMEFRAMES tf,int bars,int weight)
  {
   int k=MathMax(1,InpPivotStrength);
   MqlRates r[];
   ArraySetAsSeries(r,true);
   int n=CopyRates(_Symbol,tf,0,bars,r);
   if(n<2*k+3) return;
   for(int i=k+1;i<n-k;i++)
     {
      bool isH=true,isL=true;
      for(int j=1;j<=k;j++)
        {
         if(r[i].high<=r[i-j].high || r[i].high<r[i+j].high) isH=false;
         if(r[i].low>=r[i-j].low   || r[i].low>r[i+j].low)   isL=false;
         if(!isH && !isL) break;
        }
      if(isH) { int m=ArraySize(g_pp); ArrayResize(g_pp,m+1); ArrayResize(g_pw,m+1); g_pp[m]=r[i].high; g_pw[m]=weight; }
      if(isL) { int m=ArraySize(g_pp); ArrayResize(g_pp,m+1); ArrayResize(g_pw,m+1); g_pp[m]=r[i].low;  g_pw[m]=weight; }
     }
  }

void BuildLevels()
  {
   ArrayResize(g_pp,0); ArrayResize(g_pw,0); ArrayResize(g_lv,0);
   if(g_atrS<=0) return;

   CollectPivots(InpSR_TF1,InpSR_Bars1,1);
   CollectPivots(InpSR_TF2,InpSR_Bars2,2);
   if(InpUseTF3) CollectPivots(InpSR_TF3,InpSR_Bars3,3);

   int n=ArraySize(g_pp);
   if(n==0) return;

   //--- ordena por preco (insercao)
   for(int i=1;i<n;i++)
     {
      double p=g_pp[i]; int w=g_pw[i]; int j=i-1;
      while(j>=0 && g_pp[j]>p) { g_pp[j+1]=g_pp[j]; g_pw[j+1]=g_pw[j]; j--; }
      g_pp[j+1]=p; g_pw[j+1]=w;
     }

   double tol=InpClusterATR*g_atrS;
   double zh =InpZoneHalfATR*g_atrS;
   int i=0;
   while(i<n)
     {
      double sum=g_pp[i]*g_pw[i], mn=g_pp[i], mx=g_pp[i];
      int sw=g_pw[i], cnt=1, j=i+1;
      while(j<n && (g_pp[j]-mn)<=tol*1.5)
        {
         sum+=g_pp[j]*g_pw[j]; sw+=g_pw[j]; mx=g_pp[j]; cnt++; j++;
        }
      if(sw>=InpMinScore)
        {
         int m=ArraySize(g_lv);
         ArrayResize(g_lv,m+1);
         double pr=sum/sw;
         g_lv[m].price=pr;
         g_lv[m].lo=MathMin(mn,pr-zh);
         g_lv[m].hi=MathMax(mx,pr+zh);
         g_lv[m].score=sw;
         g_lv[m].touches=cnt;
        }
      i=j;
     }
  }

//--- zona mais proxima abaixo / acima do preco
int NearestBelow(double px)
  {
   int b=-1; double bd=DBL_MAX;
   for(int i=0;i<ArraySize(g_lv);i++)
      if(g_lv[i].hi<=px) { double d=px-g_lv[i].hi; if(d<bd){bd=d;b=i;} }
   return b;
  }
int NearestAbove(double px)
  {
   int b=-1; double bd=DBL_MAX;
   for(int i=0;i<ArraySize(g_lv);i++)
      if(g_lv[i].lo>=px) { double d=g_lv[i].lo-px; if(d<bd){bd=d;b=i;} }
   return b;
  }

void DrawSR()
  {
   if(!InpDrawSR) return;
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return;
   ObjectsDeleteAll(0,PFX+"Z_");
   double px=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   int nb=NearestBelow(px), na=NearestAbove(px);
   datetime t1=iTime(_Symbol,PERIOD_CURRENT,MathMin(InpDrawBars,Bars(_Symbol,PERIOD_CURRENT)-1));
   datetime t2=iTime(_Symbol,PERIOD_CURRENT,0)+PeriodSeconds()*40;
   double rng=InpDrawRangeATR*g_atrS;
   for(int i=0;i<ArraySize(g_lv);i++)
     {
      if(MathAbs(g_lv[i].price-px)>rng) continue;
      color c; string tag;
      if(px>=g_lv[i].lo && px<=g_lv[i].hi)      { c=clrGold;        tag="ZONA"; }
      else if(g_lv[i].hi<px)                    { c=clrSeaGreen;    tag="S"; }
      else                                      { c=clrFireBrick;   tag="R"; }
      string nm=PFX+"Z_"+IntegerToString(i);
      ObjectCreate(0,nm,OBJ_RECTANGLE,0,t1,g_lv[i].hi,t2,g_lv[i].lo);
      ObjectSetInteger(0,nm,OBJPROP_COLOR,c);
      ObjectSetInteger(0,nm,OBJPROP_FILL,true);
      ObjectSetInteger(0,nm,OBJPROP_BACK,true);
      ObjectSetInteger(0,nm,OBJPROP_WIDTH,(i==nb||i==na)?2:1);
      ObjectSetInteger(0,nm,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,nm,OBJPROP_HIDDEN,true);
      string tx=StringFormat("%s%s  %s  (pts %d)",(i==nb||i==na)?">> ":"",tag,DoubleToString(g_lv[i].price,g_digits),g_lv[i].score);
      string nt=PFX+"Z_T"+IntegerToString(i);
      ObjectCreate(0,nt,OBJ_TEXT,0,t2,g_lv[i].price);
      ObjectSetString(0,nt,OBJPROP_TEXT,tx);
      ObjectSetString(0,nt,OBJPROP_FONT,"Consolas");
      ObjectSetInteger(0,nt,OBJPROP_FONTSIZE,8);
      ObjectSetInteger(0,nt,OBJPROP_COLOR,c);
      ObjectSetInteger(0,nt,OBJPROP_ANCHOR,ANCHOR_LEFT);
      ObjectSetInteger(0,nt,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,nt,OBJPROP_HIDDEN,true);
     }
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| Tendencia                                                        |
//+------------------------------------------------------------------+
void UpdateBias(const datetime bar1time)
  {
   int ts=iBarShift(_Symbol,InpTrendTF,bar1time,false)+1;
   double t50=Get(hT50,0,ts), t200=Get(hT200,0,ts);
   double ct=iClose(_Symbol,InpTrendTF,ts);
   double e21=Get(hE21,0,1), e55=Get(hE55,0,1);
   if(t200<=0||ct<=0||e21<=0||e55<=0) return;
   int sc=0;
   sc+=(ct>t200)?1:-1;
   sc+=(t50>t200)?1:-1;
   sc+=(e21>e55)?1:-1;
   g_score=sc;
   g_bias=(sc>=2)?1:((sc<=-2)?-1:0);
  }

//+------------------------------------------------------------------+
//| Risco aberto e lote                                              |
//+------------------------------------------------------------------+
double TickValue()
  {
   double tv=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tv<=0) tv=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE);
   return tv;
  }

double OpenRiskMoney()
  {
   double tv=TickValue(), tsz=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(tv<=0||tsz<=0) return 0;
   double risk=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0||!IsMine()) continue;
      double sl=PositionGetDouble(POSITION_SL), en=PositionGetDouble(POSITION_PRICE_OPEN);
      double vol=PositionGetDouble(POSITION_VOLUME);
      bool buy=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY);
      double d=(sl<=0)?0:(buy?en-sl:sl-en);
      if(sl<=0) d=InpSLMaxATR*g_atrB;   // sem stop: assume pior caso
      if(d>0) risk+=d/tsz*tv*vol;
     }
   return risk;
  }

//+------------------------------------------------------------------+
//| Abertura                                                         |
//+------------------------------------------------------------------+
bool OpenTrade(int dir,double sl,double tp,string tag)
  {
   double entry=(dir>0)?SymbolInfoDouble(_Symbol,SYMBOL_ASK):SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double dist=MathAbs(entry-sl);
   double minD=(g_stopsLvl+5)*g_point;
   if(dist<minD || MathAbs(tp-entry)<minD) { g_lastWhy="stop/alvo abaixo do stops_level"; return false; }

   double tv=TickValue(), tsz=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(tv<=0||tsz<=0) return false;
   double lossPerLot=dist/tsz*tv;
   double bal=AccountInfoDouble(ACCOUNT_BALANCE);
   if(bal<=0||lossPerLot<=0) return false;

   double mn=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double mx=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double st=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(st<=0) st=0.01;

   double lot=(bal*InpRiskPct/100.0)/lossPerLot;
   lot=MathMin(mx,lot);
   lot=MathFloor(lot/st+1e-9)*st;
   if(lot<mn)
     {
      double rmin=mn*lossPerLot/bal*100.0;
      if(rmin>InpMaxRiskHardPct)
        { g_lastWhy=StringFormat("lote minimo arrisca %.1f%%",rmin); return false; }
      lot=mn;
     }
   lot=NormalizeDouble(lot,3);

   //--- teto de risco total da cesta
   double newRisk=lot*lossPerLot;
   double cap=bal*InpMaxTotalRiskPct/100.0;
   if(OpenRiskMoney()+newRisk>cap)
     { g_lastWhy="risco total da cesta no teto"; return false; }

   //--- margem
   double m=0;
   if(!OrderCalcMargin(dir>0?ORDER_TYPE_BUY:ORDER_TYPE_SELL,_Symbol,lot,entry,m)) return false;
   double used=AccountInfoDouble(ACCOUNT_MARGIN), eq=AccountInfoDouble(ACCOUNT_EQUITY);
   if(used+m>0 && eq/(used+m)*100.0<InpMinMarginLevel) { g_lastWhy="margem insuficiente"; return false; }

   bool ok=(dir>0)?trade.Buy(lot,_Symbol,0.0,sl,tp,InpComment+"|"+tag)
                  :trade.Sell(lot,_Symbol,0.0,sl,tp,InpComment+"|"+tag);
   uint rc=trade.ResultRetcode();
   if(ok && (rc==TRADE_RETCODE_DONE||rc==TRADE_RETCODE_PLACED||rc==TRADE_RETCODE_DONE_PARTIAL))
     {
      g_lastEntry=TimeCurrent();
      g_tradesToday++;
      PrintFormat("[ENTRADA] %s %.2f @ %s SL %s TP %s R:R %.2f (%s)",dir>0?"BUY":"SELL",lot,
                  DoubleToString(entry,g_digits),DoubleToString(sl,g_digits),DoubleToString(tp,g_digits),
                  MathAbs(tp-entry)/dist,tag);
      return true;
     }
   PrintFormat("[ENTRADA-FALHA] ret=%d %s",(int)rc,trade.ResultComment());
   return false;
  }

//+------------------------------------------------------------------+
//| Sinal: rejeicao em zona S/R com alvo na proxima zona             |
//+------------------------------------------------------------------+
bool EvalEntry()
  {
   MqlRates r[];
   ArraySetAsSeries(r,true);
   if(CopyRates(_Symbol,PERIOD_CURRENT,0,5,r)<4) return false;
   double atr=g_atrB;
   if(atr<=0||ArraySize(g_lv)==0) { g_lastWhy="sem mapa/ATR"; return false; }

   double emaF=Get(hEmaF,0,1);
   double rsi=Get(hRsi,0,1);
   double op=r[1].open, cl=r[1].close, hi=r[1].high, lo=r[1].low;
   double rng=hi-lo;
   if(rng<=0) return false;

   bool allowBuy =(InpDirMode!=DIRM_SELL) && (g_bias>=0 || InpAllowCounter);
   bool allowSell=(InpDirMode!=DIRM_BUY)  && (g_bias<=0 || InpAllowCounter);

   int myBuys=0,mySells=0; double minDist=DBL_MAX;
   double entryNow=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0||!IsMine()) continue;
      if(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY) myBuys++; else mySells++;
      minDist=MathMin(minDist,MathAbs(entryNow-PositionGetDouble(POSITION_PRICE_OPEN)));
     }
   if(myBuys>0) allowSell=false;
   if(mySells>0) allowBuy=false;
   if(minDist<DBL_MAX && minDist<InpSpacingATR*atr) { g_lastWhy="perna muito perto da anterior"; return false; }

   //--- COMPRA: rejeicao em suporte
   if(allowBuy && cl>op && rsi<=InpRsiMaxLong && (!InpUseEmaConfirm||cl>emaF))
     {
      double wick=(MathMin(op,cl)-lo)/rng;
      int best=-1;
      for(int i=0;i<ArraySize(g_lv);i++)
        {
         if(lo<=g_lv[i].hi && cl>g_lv[i].hi && lo>=g_lv[i].lo-0.5*atr)
            if(best<0||g_lv[i].score>g_lv[best].score) best=i;
        }
      if(best>=0 && wick>=InpWickMin)
        {
         double entry=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
         double sl=NP(MathMin(g_lv[best].lo,lo)-InpSLBufferATR*atr);
         double dist=entry-sl;
         if(dist>InpSLMaxATR*atr) { g_lastWhy="stop estrutural longo demais"; return false; }
         int up=NearestAbove(entry);
         if(up<0) { g_lastWhy="sem resistencia como alvo"; return false; }
         double tp=NP(g_lv[up].lo-InpTPBufferATR*atr);
         double rew=tp-entry;
         if(rew>InpMaxTargetATR*atr)
           {
            tp=NP(entry+InpMaxTargetATR*atr);
            rew=tp-entry;
           }
         if(rew<InpMinRR*dist) { g_lastWhy=StringFormat("R:R %.2f < %.2f",rew/dist,InpMinRR); return false; }
         return OpenTrade(1,sl,tp,StringFormat("S%d",g_lv[best].score));
        }
     }
   //--- VENDA: rejeicao em resistencia
   if(allowSell && cl<op && rsi>=InpRsiMinShort && (!InpUseEmaConfirm||cl<emaF))
     {
      double wick=(hi-MathMax(op,cl))/rng;
      int best=-1;
      for(int i=0;i<ArraySize(g_lv);i++)
        {
         if(hi>=g_lv[i].lo && cl<g_lv[i].lo && hi<=g_lv[i].hi+0.5*atr)
            if(best<0||g_lv[i].score>g_lv[best].score) best=i;
        }
      if(best>=0 && wick>=InpWickMin)
        {
         double entry=SymbolInfoDouble(_Symbol,SYMBOL_BID);
         double sl=NP(MathMax(g_lv[best].hi,hi)+InpSLBufferATR*atr);
         double dist=sl-entry;
         if(dist>InpSLMaxATR*atr) { g_lastWhy="stop estrutural longo demais"; return false; }
         int dn=NearestBelow(entry);
         if(dn<0) { g_lastWhy="sem suporte como alvo"; return false; }
         double tp=NP(g_lv[dn].hi+InpTPBufferATR*atr);
         double rew=entry-tp;
         if(rew>InpMaxTargetATR*atr)
           {
            tp=NP(entry-InpMaxTargetATR*atr);
            rew=entry-tp;
           }
         if(rew<InpMinRR*dist) { g_lastWhy=StringFormat("R:R %.2f < %.2f",rew/dist,InpMinRR); return false; }
         return OpenTrade(-1,sl,tp,StringFormat("R%d",g_lv[best].score));
        }
     }
   g_lastWhy="sem rejeicao em zona";
   return false;
  }

//+------------------------------------------------------------------+
//| Gestao das posicoes                                              |
//+------------------------------------------------------------------+
int StIdx(ulong tk,int dir,double entry,double sl,double tp)
  {
   int n=ArraySize(g_ps);
   for(int i=0;i<n;i++) if(g_ps[i].tk==tk) return i;
   ArrayResize(g_ps,n+1);
   g_ps[n].tk=tk;
   double R=(sl>0)?MathAbs(entry-sl):0;
   bool already=(sl>0)&&((dir>0)?(sl>=entry-g_point):(sl<=entry+g_point));
   if(already||R<=0) R=(tp>0)?MathAbs(tp-entry)/InpMinRR:g_atrB;
   g_ps[n].R=R;
   g_ps[n].p1=already;
   g_ps[n].ext=entry;
   return n;
  }

void PartialClose(ulong tk,double vol,double pct)
  {
   double st=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double mn=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   if(st<=0) st=0.01;
   double pv=NormalizeDouble(MathFloor(vol*pct/100.0/st+1e-9)*st,3);
   if(pv<mn||vol-pv<mn) return;
   if(g_hedging) trade.PositionClosePartial(tk,pv); else trade.PositionClosePartial(_Symbol,pv);
  }

void ManagePositions()
  {
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID), ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double minD=(g_stopsLvl+5)*g_point;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0||!IsMine()) continue;
      int dir=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)?1:-1;
      double entry=PositionGetDouble(POSITION_PRICE_OPEN);
      double sl=PositionGetDouble(POSITION_SL), tp=PositionGetDouble(POSITION_TP);
      double vol=PositionGetDouble(POSITION_VOLUME);
      int ix=StIdx(tk,dir,entry,sl,tp);
      double px=(dir>0)?bid:ask;
      if(dir>0) g_ps[ix].ext=MathMax(g_ps[ix].ext,bid); else g_ps[ix].ext=MathMin(g_ps[ix].ext,ask);

      double tp1=entry+dir*InpTP1_R*g_ps[ix].R;
      if(!g_ps[ix].p1 && (dir>0?px>=tp1:px<=tp1))
        {
         PartialClose(tk,vol,InpPart1Pct);
         g_ps[ix].p1=true;
         PrintFormat("[PARCIAL] #%I64u em %.1fR: SL vai ao zero a zero",tk,InpTP1_R);
         if(!PositionSelectByTicket(tk)) continue;
        }
      if(!g_ps[ix].p1) continue;

      double nsl=sl;
      double off=InpBEOffsetPts*g_point;
      nsl=(dir>0)?MathMax(nsl,entry+off):((nsl>0)?MathMin(nsl,entry-off):entry-off);
      if(g_atrB>0)
        {
         double tr=(dir>0)?g_ps[ix].ext-InpTrailATR*g_atrB:g_ps[ix].ext+InpTrailATR*g_atrB;
         double stp=InpTrailStepATR*g_atrB;
         if(dir>0?(tr>=nsl+stp):(tr<=nsl-stp)) nsl=tr;
        }
      nsl=NP(nsl);
      bool better=(dir>0)?(nsl>sl+g_tick*0.5):(sl<=0||nsl<sl-g_tick*0.5);
      bool valid =(dir>0)?(nsl<=bid-minD):(nsl>=ask+minD);
      if(better&&valid) trade.PositionModify(tk,nsl,tp);
     }
   for(int j=ArraySize(g_ps)-1;j>=0;j--)
      if(!PositionSelectByTicket(g_ps[j].tk))
        { int n=ArraySize(g_ps); g_ps[j]=g_ps[n-1]; ArrayResize(g_ps,n-1); }
  }

void CloseAll(string why)
  {
   if(TimeCurrent()<g_closeBlock) return;
   int fails=0;
   for(int i=PositionsTotal()-1;i>=0&&fails<3;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0||!IsMine()) continue;
      if(!trade.PositionClose(tk)) fails++;
     }
   if(fails>0) g_closeBlock=TimeCurrent()+15;
   PrintFormat("[SAIDA] %s (falhas=%d)",why,fails);
  }

//+------------------------------------------------------------------+
//| Dia                                                              |
//+------------------------------------------------------------------+
void UpdateDay()
  {
   datetime now=TimeCurrent();
   datetime day=now-(now%86400);
   double eq=AccountInfoDouble(ACCOUNT_EQUITY);
   if(day!=g_dayKey)
     {
      g_dayKey=day; g_dayStartEq=eq; g_dayHalt=false; g_dayTargetHit=false; g_tradesToday=0;
      PrintFormat("[DIA] novo dia, equity base %.2f",eq);
     }
   if(g_dayStartEq<=0) return;
   double pct=(eq-g_dayStartEq)/g_dayStartEq*100.0;
   if(!g_dayHalt && pct<=-InpDayLossPct)
     { CloseAll(StringFormat("LIMITE DIARIO %.2f%%",pct)); g_dayHalt=true; }
   if(!g_dayTargetHit && pct>=InpDayTargetPct)
     { g_dayTargetHit=true; PrintFormat("[DIA] meta %.2f%% atingida: sem novas entradas",pct); }
  }

bool CanOpenNew(string &why)
  {
   if(g_dayHalt)       { why="parado: perda do dia"; return false; }
   if(g_dayTargetHit)  { why="meta do dia batida"; return false; }
   string pw;
   if(!TradingAllowed(pw)) { why=pw; return false; }
   long sp=SymbolInfoInteger(_Symbol,SYMBOL_SPREAD);
   if(InpMaxSpreadPts>0 && sp>InpMaxSpreadPts) { why="spread "+IntegerToString(sp); return false; }
   MqlDateTime d; TimeToStruct(TimeCurrent(),d);
   if(d.day_of_week==0||d.day_of_week==6) { why="fim de semana"; return false; }
   if(InpUseHours)
     {
      bool ok=(InpHourStart<=InpHourEnd)?(d.hour>=InpHourStart&&d.hour<InpHourEnd):(d.hour>=InpHourStart||d.hour<InpHourEnd);
      if(!ok) { why="fora do horario"; return false; }
     }
   if(InpCloseFriday && d.day_of_week==5 && d.hour>=InpFridayNoNewHour) { why="sexta (sem novas)"; return false; }
   if(CountMine()>=InpMaxPositions) { why="pernas no maximo"; return false; }
   if(g_tradesToday>=InpMaxTradesDay) { why="limite de trades do dia"; return false; }
   if(g_lastEntry>0 && (TimeCurrent()-g_lastEntry)<InpMinBarsBetween*PeriodSeconds()) { why="pausa entre entradas"; return false; }
   why="ok";
   return true;
  }

bool NewBar()
  {
   static datetime last=0;
   datetime t=iTime(_Symbol,PERIOD_CURRENT,0);
   if(t==0) return false;
   if(t!=last) { last=t; return true; }
   return false;
  }

//+------------------------------------------------------------------+
//| Painel                                                           |
//+------------------------------------------------------------------+
void UpdatePanel()
  {
   if(!InpShowPanel) return;
   if(TimeCurrent()==g_lastPanel) return;
   g_lastPanel=TimeCurrent();
   double px=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   int nb=NearestBelow(px), na=NearestAbove(px);
   string sup="--", res="--";
   if(nb>=0) sup=StringFormat("%s (pts %d, %.0f pts abaixo)",DoubleToString(g_lv[nb].hi,g_digits),g_lv[nb].score,(px-g_lv[nb].hi)/g_point);
   if(na>=0) res=StringFormat("%s (pts %d, %.0f pts acima)",DoubleToString(g_lv[na].lo,g_digits),g_lv[na].score,(g_lv[na].lo-px)/g_point);
   double bal=AccountInfoDouble(ACCOUNT_BALANCE), eq=AccountInfoDouble(ACCOUNT_EQUITY);
   double riskPct=(bal>0)?OpenRiskMoney()/bal*100.0:0;
   string tend=(g_bias>0)?"ALTA":((g_bias<0)?"BAIXA":"LATERAL");
   Comment(StringFormat(
      "TINGA S/R  |  %s %s\n"
      "Status: %s\n"
      "Tendencia %s (placar %+d)   ATR %s\n"
      "Suporte mais proximo:    %s\n"
      "Resistencia mais proxima: %s\n"
      "Zonas no mapa: %d\n"
      "Pernas: %d/%d   Risco aberto: %.2f%% (teto %.1f%%)   Trades hoje: %d/%d\n"
      "Saldo %.2f   Equity %.2f   Dia: %s\n"
      "Ultimo motivo de nao-entrada: %s",
      _Symbol,EnumToString(Period()),g_status,tend,g_score,DoubleToString(g_atrB,g_digits),
      sup,res,ArraySize(g_lv),CountMine(),InpMaxPositions,riskPct,InpMaxTotalRiskPct,
      g_tradesToday,InpMaxTradesDay,bal,eq,g_dayHalt?"PARADO":(g_dayTargetHit?"META":"ativo"),g_lastWhy));
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpEmaFast>=InpEmaSlow||InpEmaFast<=0) { Print("EMA rapida deve ser menor que a lenta."); return INIT_PARAMETERS_INCORRECT; }
   if(InpRiskPct<=0||InpMaxTotalRiskPct<InpRiskPct) { Print("Risco invalido."); return INIT_PARAMETERS_INCORRECT; }

   g_point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   g_tick=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(g_tick<=0) g_tick=g_point;
   g_digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   g_stopsLvl=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   g_hedging=((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE)==ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);

   trade.SetExpertMagicNumber((ulong)InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   hEmaF=iMA(_Symbol,PERIOD_CURRENT,InpEmaFast,0,MODE_EMA,PRICE_CLOSE);
   hEmaS=iMA(_Symbol,PERIOD_CURRENT,InpEmaSlow,0,MODE_EMA,PRICE_CLOSE);
   hE21 =iMA(_Symbol,PERIOD_CURRENT,21,0,MODE_EMA,PRICE_CLOSE);
   hE55 =iMA(_Symbol,PERIOD_CURRENT,55,0,MODE_EMA,PRICE_CLOSE);
   hAtrB=iATR(_Symbol,PERIOD_CURRENT,14);
   hAtrS=iATR(_Symbol,InpSR_TF1,14);
   hRsi =iRSI(_Symbol,PERIOD_CURRENT,14,PRICE_CLOSE);
   hT50 =iMA(_Symbol,InpTrendTF,50,0,MODE_EMA,PRICE_CLOSE);
   hT200=iMA(_Symbol,InpTrendTF,200,0,MODE_EMA,PRICE_CLOSE);
   if(hEmaF==INVALID_HANDLE||hEmaS==INVALID_HANDLE||hE21==INVALID_HANDLE||hE55==INVALID_HANDLE||
      hAtrB==INVALID_HANDLE||hAtrS==INVALID_HANDLE||hRsi==INVALID_HANDLE||hT50==INVALID_HANDLE||hT200==INVALID_HANDLE)
     { Print("Erro ao criar indicadores."); return INIT_FAILED; }

   g_dayStartEq=AccountInfoDouble(ACCOUNT_EQUITY);
   datetime now=TimeCurrent(); g_dayKey=now-(now%86400);
   PrintFormat("[INIT] TingaSR v2.00 %s %s  stops_level=%d",_Symbol,EnumToString(Period()),(int)g_stopsLvl);
   EventSetTimer(5);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectsDeleteAll(0,PFX);
   int h[]={hEmaF,hEmaS,hE21,hE55,hAtrB,hAtrS,hRsi,hT50,hT200};
   for(int i=0;i<ArraySize(h);i++) if(h[i]!=INVALID_HANDLE) IndicatorRelease(h[i]);
   Comment("");
  }

void OnTimer()
  {
   UpdatePanel();
  }

void OnTick()
  {
   UpdateDay();

   MqlDateTime d; TimeToStruct(TimeCurrent(),d);
   if(InpCloseFriday && d.day_of_week==5 && d.hour>=InpFridayCloseHour && CountMine()>0)
      CloseAll("sexta-feira: zerando antes do fim de semana");

   ManagePositions();

   if(NewBar())
     {
      g_atrB=Get(hAtrB,0,1);
      g_atrS=Get(hAtrS,0,1);
      datetime t1=iTime(_Symbol,InpSR_TF1,0);
      if(t1!=g_srBarTime || ArraySize(g_lv)==0)
        { g_srBarTime=t1; BuildLevels(); }
      datetime bar1=iTime(_Symbol,PERIOD_CURRENT,1);
      UpdateBias(bar1);
      DrawSR();

      string why;
      if(g_dayHalt) g_status="PARADO pelo limite diario";
      else if(CanOpenNew(why)) { g_status="cacando rejeicao em zona S/R"; EvalEntry(); }
      else { g_status="aguardando: "+why; g_lastWhy=why; }
     }
   UpdatePanel();
  }
//+------------------------------------------------------------------+
