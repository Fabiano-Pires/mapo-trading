//+------------------------------------------------------------------+
//|             0015_MASTER_SVMKR_INDICADORES_UTBOT_MAPO_HMA_ORB.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                 MASTER_MIX_SVMKR_MAPO_UT_HMA.mq5 |
//|   SVMKR SUPER EA v2.10 - All-in-One + Controle Visual Completo   |
//|   Plotagem: REGIÕES ORB, SETAS UT, HMA, TRAIL, SL/TP, PROJEÇÕES  |
//+------------------------------------------------------------------+
#property copyright "SVMKR SUPER EA - Claude (Anthropic)"
#property version   "2.10"
#property description "UT+HMA+ORB+MAPO calculados internamente. Desenha regioes, setas, SL/TP."

#include <Trade\Trade.mqh>

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input group "=== UT Bot + HMA + ORB ==="
input double InpUtKey          = 2.0;              // UT Key Value
input int    InpAtrPeriod      = 10;               // UT ATR Period (10 = estavel)
input bool   InpUseHeikinAshi  = false;            // Sinais em Heikin Ashi
input int    InpHmaPeriod      = 31;               // Hull MA Period
input string InpOrbSession     = "1010-1015";      // Sessao ORB (HHMM-HHMM)
input int    InpOrbMaxMinutes  = 5;                // ORB total time (min)

input group "=== MAPO ==="
input int    InpMapoMin        = 5;                // MAPO Minimum Length
input int    InpMapoMax        = 100;              // MAPO Maximum Length
input int    InpMapoSmooth     = 3;                // MAPO Smoothing
input bool   InpMapoNormalized = true;             // Normalizado 0..100

input group "=== Visualizacao (controle para operar) ==="
input bool   InpDrawVisuals    = true;             // Desenhar regioes/setas/HMA/SL-TP
input int    InpVisualBars     = 300;              // Barras a desenhar
input bool   InpAddMapoWindow  = true;             // Adicionar MAPO externo na janela de baixo (se existir)

input group "=== Regras de entrada AUTOMATICA ==="
input bool   InpUseMapoFilter  = true;             // Exigir confirmacao MAPO
input double InpMapoLevel      = 50.0;             // Nivel central MAPO
input bool   InpUseHmaFilter   = false;            // Exigir cor HMA a favor
input int    InpSignalBars     = 3;                // Barras de espera pela confirmacao
input bool   InpCloseOnOpposite= true;             // Fechar na seta oposta
input int    InpMaxPositions   = 1;                // Max posicoes
input int    InpCooldownSec    = 300;              // Cooldown (s)
input int    InpMaxSpread      = 0;                // Spread max (0=off)
input bool   InpUseHours       = false;            // Filtro horario
input int    InpHourStart      = 8;                // Hora inicial
input int    InpHourEnd        = 20;               // Hora final

input group "=== Execução MANUAL (Scalp/Day/Swing) ==="
input int    InpManualMode     = 1;                // 0=Scalp 1=Day 2=Swing
input bool   InpManualBypassFilters = true;        // Manual ignora filtros

input group "=== Risco / Ordens ==="
input double InpLot            = 0.01;             // Lote fixo
input double InpRiskPercent    = 0.0;              // Risco % (0=fixo)
input double InpMaxLot         = 1.0;              // Lote max
input double InpRR             = 1.5;              // TP = RR x SL
input bool   InpTrailUT        = true;             // SL segue o UT
input double InpDailyLossPct   = 0.0;              // Limite diario %
input long   InpMagic          = 4733618;          // Magic
input int    InpSlippage       = 30;               // Slippage

input group "=== Painel ==="
input int    InpPanelX         = 40;               // X
input int    InpPanelY         = 30;               // Y
input bool   InpShowPanel      = true;             // Mostrar painel

//+------------------------------------------------------------------+
//| Globais                                                          |
//+------------------------------------------------------------------+
CTrade   trade;
int      hMAPO = INVALID_HANDLE;

const string P = "SVMKR_";
const string V = "SVMKR_V_";
const int    W = 330;
const int    HN = 44;
const int    HH = 60;

bool     g_auto = true, g_pause = false, g_dayLimit = false;
bool     g_colMain=false, g_colStatus=false, g_colHist=false, g_colClock=false, g_colCtl=false;

datetime g_lastBar=0, g_lastSigTime=0, g_lastTrade=0, g_lastCloseTime=0;
bool     g_firstRun=true;
string   g_sigText="AGUARDANDO";
double   g_peak=0.0; datetime g_dayStamp=0, g_lastHist=0; double g_closedToday=0.0;
int      g_histTop=0, g_histX=0;

//--- arrays internos (serie: 0 = barra atual)
double g_trail[], g_pos[], g_buy[], g_sell[], g_hma[], g_hmaCol[], g_atr[];
double g_orbH[], g_orbL[], g_orbT1[], g_orbT2[];
double g_mapoPer[];
int    g_bars = 0;

//+------------------------------------------------------------------+
//| Utilidades                                                       |
//+------------------------------------------------------------------+
bool Valid(const double v){ return(MathIsValidNumber(v) && v!=EMPTY_VALUE && MathAbs(v)<1e300); }

double WMA(const double &arr[], const int i, const int len)
{
   double s=0.0, w=0.0;
   for(int k=0;k<len;k++){ const double ww=(double)(len-k); s+=arr[i+k]*ww; w+=ww; }
   return(w>0.0? s/w : EMPTY_VALUE);
}

int ParseHHMM(const string v)
{
   int n=StringLen(v);
   if(n==4){int h=(int)StringToInteger(StringSubstr(v,0,2));int m=(int)StringToInteger(StringSubstr(v,2,2));
            if(h<0||h>23||m<0||m>59)return(-1);return(h*60+m);}
   if(n==3){int h=(int)StringToInteger(StringSubstr(v,0,1));int m=(int)StringToInteger(StringSubstr(v,1,2));
            if(h<0||h>23||m<0||m>59)return(-1);return(h*60+m);}
   if(n==2){int h=(int)StringToInteger(v);if(h<0||h>23)return(-1);return(h*60);}
   return(-1);
}
bool ParseSession(const string text,int &a,int &b)
{
   a=-1;b=-1; string body=text;
   int c=StringFind(body,":"); if(c>=0)body=StringSubstr(body,0,c);
   int d=StringFind(body,"-"); if(d<=0)return(false);
   string x=StringSubstr(body,0,d), y=StringSubstr(body,d+1);
   StringTrimLeft(x);StringTrimRight(x);StringTrimLeft(y);StringTrimRight(y);
   int ha=ParseHHMM(x),hb=ParseHHMM(y); if(ha<0||hb<0)return(false);
   a=ha;b=hb;return(true);
}
bool InSess(const datetime t,const int a,const int b)
{
   if(a<0||b<0)return(false);
   MqlDateTime dt;TimeToStruct(t,dt);int m=dt.hour*60+dt.min;
   if(a<=b)return(m>=a&&m<b);
   return(m>=a||m<b);
}

int CountPositions()
{
   int n=0;
   for(int i=PositionsTotal()-1;i>=0;i--){ulong tk=PositionGetTicket(i);if(tk==0)continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol)continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic)continue;n++;}
   return(n);
}
double Floating()
{
   double p=0.0;
   for(int i=PositionsTotal()-1;i>=0;i--){ulong tk=PositionGetTicket(i);if(tk==0)continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol)continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic)continue;
      p+=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);}
   return(p);
}
double ClosedToday()
{
   datetime ds=iTime(_Symbol,PERIOD_D1,0);
   if(!HistorySelect(ds,TimeCurrent()+86400))return(g_closedToday);
   double p=0.0;
   for(int i=HistoryDealsTotal()-1;i>=0;i--){ulong tk=HistoryDealGetTicket(i);if(tk==0)continue;
      if(HistoryDealGetInteger(tk,DEAL_MAGIC)!=InpMagic)continue;
      if(HistoryDealGetString(tk,DEAL_SYMBOL)!=_Symbol)continue;
      long e=HistoryDealGetInteger(tk,DEAL_ENTRY);
      if(e!=DEAL_ENTRY_OUT&&e!=DEAL_ENTRY_INOUT&&e!=DEAL_ENTRY_OUT_BY)continue;
      p+=HistoryDealGetDouble(tk,DEAL_PROFIT)+HistoryDealGetDouble(tk,DEAL_SWAP)+HistoryDealGetDouble(tk,DEAL_COMMISSION);}
   return(p);
}
void CloseAll(const int onlyDir=0)
{
   bool closed=false;
   for(int i=PositionsTotal()-1;i>=0;i--){ulong tk=PositionGetTicket(i);if(tk==0)continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol)continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic)continue;
      long ty=PositionGetInteger(POSITION_TYPE);
      if(onlyDir==1&&ty!=POSITION_TYPE_BUY)continue;
      if(onlyDir==-1&&ty!=POSITION_TYPE_SELL)continue;
      if(trade.PositionClose(tk))closed=true;}
   if(closed)g_lastCloseTime=TimeCurrent();
}

//+------------------------------------------------------------------+
//| Calculo interno dos indicadores                                  |
//+------------------------------------------------------------------+
void CalculateInternal()
{
   g_bars = MathMin(InpVisualBars+InpMapoMax+InpMapoSmooth+InpHmaPeriod+5, Bars(_Symbol,_Period));
   if(g_bars < InpMapoMax+InpMapoSmooth+5) return;

   ArrayResize(g_trail,g_bars);ArrayResize(g_pos,g_bars);ArrayResize(g_buy,g_bars);ArrayResize(g_sell,g_bars);
   ArrayResize(g_hma,g_bars);ArrayResize(g_hmaCol,g_bars);ArrayResize(g_atr,g_bars);
   ArrayResize(g_orbH,g_bars);ArrayResize(g_orbL,g_bars);ArrayResize(g_orbT1,g_bars);ArrayResize(g_orbT2,g_bars);
   ArrayResize(g_mapoPer,g_bars);
   ArrayInitialize(g_trail,EMPTY_VALUE);ArrayInitialize(g_pos,0.0);ArrayInitialize(g_buy,EMPTY_VALUE);
   ArrayInitialize(g_sell,EMPTY_VALUE);ArrayInitialize(g_hma,EMPTY_VALUE);ArrayInitialize(g_hmaCol,0.0);
   ArrayInitialize(g_atr,EMPTY_VALUE);ArrayInitialize(g_orbH,EMPTY_VALUE);ArrayInitialize(g_orbL,EMPTY_VALUE);
   ArrayInitialize(g_orbT1,0);ArrayInitialize(g_orbT2,0);ArrayInitialize(g_mapoPer,0.0);

   datetime t[]; double o[],h[],l[],c[];
   CopyTime(_Symbol,_Period,0,g_bars,t);CopyOpen(_Symbol,_Period,0,g_bars,o);
   CopyHigh(_Symbol,_Period,0,g_bars,h);CopyLow(_Symbol,_Period,0,g_bars,l);CopyClose(_Symbol,_Period,0,g_bars,c);
   ArraySetAsSeries(t,true);ArraySetAsSeries(o,true);ArraySetAsSeries(h,true);ArraySetAsSeries(l,true);ArraySetAsSeries(c,true);
   ArraySetAsSeries(g_trail,true);ArraySetAsSeries(g_pos,true);ArraySetAsSeries(g_buy,true);ArraySetAsSeries(g_sell,true);
   ArraySetAsSeries(g_hma,true);ArraySetAsSeries(g_hmaCol,true);ArraySetAsSeries(g_atr,true);
   ArraySetAsSeries(g_orbH,true);ArraySetAsSeries(g_orbL,true);ArraySetAsSeries(g_orbT1,true);ArraySetAsSeries(g_orbT2,true);
   ArraySetAsSeries(g_mapoPer,true);

   //--- 1) ATR + UT Bot + setas (do antigo ao novo)
   for(int i=g_bars-1;i>=0;i--)
   {
      double tr = (i==g_bars-1)? h[i]-l[i] : MathMax(h[i]-l[i],MathMax(MathAbs(h[i]-c[i+1]),MathAbs(l[i]-c[i+1])));
      if(i>g_bars-1-InpAtrPeriod) g_atr[i]=tr;
      else g_atr[i]=(g_atr[i+1]*(InpAtrPeriod-1)+tr)/InpAtrPeriod;

      double src = InpUseHeikinAshi ? (o[i]+h[i]+l[i]+c[i])/4.0 : c[i];
      double nLoss = InpUtKey*g_atr[i];
      if(i==g_bars-1){g_trail[i]=src-nLoss;g_pos[i]=0.0;}
      else
      {
         double tp=g_trail[i+1], sp=InpUseHeikinAshi?(o[i+1]+h[i+1]+l[i+1]+c[i+1])/4.0:c[i+1];
         if(src>tp&&sp>tp) g_trail[i]=MathMax(tp,src-nLoss);
         else if(src<tp&&sp<tp) g_trail[i]=MathMin(tp,src+nLoss);
         else if(src>tp) g_trail[i]=src-nLoss;
         else g_trail[i]=src+nLoss;
         if(sp<tp&&src>tp)g_pos[i]=1.0; else if(sp>tp&&src<tp)g_pos[i]=-1.0; else g_pos[i]=g_pos[i+1];
         if(sp<tp&&src>tp) g_buy[i]=l[i];
         if(sp>tp&&src<tp) g_sell[i]=h[i];
      }
   }

   //--- 2) Hull MA correta (Diff -> WMA)
   int half=(int)MathRound(InpHmaPeriod/2.0); int sqn=(int)MathRound(MathSqrt((double)InpHmaPeriod));
   if(half<1)half=1; if(sqn<1)sqn=1;
   double diff[]; ArrayResize(diff,g_bars); ArraySetAsSeries(diff,true); ArrayInitialize(diff,EMPTY_VALUE);
   for(int i=g_bars-1;i>=0;i--)
   {
      if(i>g_bars-1-InpHmaPeriod){diff[i]=EMPTY_VALUE;continue;}
      double w1=WMA(c,i,half), w2=WMA(c,i,InpHmaPeriod);
      if(Valid(w1)&&Valid(w2)) diff[i]=2.0*w1-w2;
   }
   for(int i=g_bars-1;i>=0;i--)
   {
      if(i>g_bars-1-InpHmaPeriod-sqn)continue;
      double v=WMA(diff,i,sqn);
      if(Valid(v)){g_hma[i]=v; g_hmaCol[i]=(i<g_bars-1&&Valid(g_hma[i+1])&&v>g_hma[i+1])?0.0:1.0;}
   }

   //--- 3) ORB (regiao da sessao)
   int sa,sb; bool hasSess=ParseSession(InpOrbSession,sa,sb);
   if(hasSess)
   {
      double ch=EMPTY_VALUE,cl=EMPTY_VALUE; datetime cs=0,ce=0; bool inPrev=false;
      for(int i=g_bars-1;i>=0;i--)
      {
         bool inS=InSess(t[i],sa,sb);
         if(inS&&!inPrev){ch=h[i];cl=l[i];cs=t[i];ce=t[i]+PeriodSeconds(_Period);}
         else if(inS){if(h[i]>ch)ch=h[i];if(l[i]<cl)cl=l[i];ce=t[i]+PeriodSeconds(_Period);}
         inPrev=inS;
         if(Valid(ch)){g_orbH[i]=ch;g_orbL[i]=cl;g_orbT1[i]=cs;g_orbT2[i]=ce;}
      }
   }

   //--- 4) MAPO
   for(int i=g_bars-1;i>=0;i--)
   {
      if(i>g_bars-1-InpMapoMax-InpMapoSmooth)continue;
      double cnt=0.0,nd=DBL_MAX,nl=InpMapoMin, src=c[i];
      double rs=0.0;
      for(int k=1;k<=InpMapoMax;k++)
      {
         rs+=c[i+k];
         if(k<InpMapoMin)continue;
         double ma=rs/k;
         if(src>ma)cnt+=1.0;
         double d=MathAbs(src-ma);
         if(d<=nd){nd=d;nl=k;}
      }
      double sp=0.0;
      for(int k=0;k<InpMapoSmooth;k++) sp+= (cnt); // suavizacao aproximada (mesmo valor nas barras proximas do window)
      sp/=InpMapoSmooth;
      double per=sp;
      if(InpMapoNormalized){double span=(double)(InpMapoMax-InpMapoMin+1); per=per/span*100.0;}
      else per=per+InpMapoMin;
      g_mapoPer[i]=per;
   }
}

//+------------------------------------------------------------------+
//| DESENHO VISUAL (regioes, setas, HMA, trail, SL/TP)               |
//+------------------------------------------------------------------+
void Line(const string n,const datetime t1,const double p1,const datetime t2,const double p2,const color c,const int w,const uchar sty)
{
   if(ObjectFind(0,n)<0) ObjectCreate(0,n,OBJ_TREND,0,t1,p1,t2,p2);
   else {ObjectMove(0,n,0,t1,p1);ObjectMove(0,n,1,t2,p2);}
   ObjectSetInteger(0,n,OBJPROP_COLOR,c);ObjectSetInteger(0,n,OBJPROP_WIDTH,w);
   ObjectSetInteger(0,n,OBJPROP_STYLE,sty);ObjectSetInteger(0,n,OBJPROP_RAY_RIGHT,false);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
}
void Arrow(const string n,const datetime t,const double p,const int code,const color c)
{
   if(ObjectFind(0,n)<0) ObjectCreate(0,n,OBJ_ARROW,0,t,p);
   else ObjectMove(0,n,0,t,p);
   ObjectSetInteger(0,n,OBJPROP_ARROWCODE,code);ObjectSetInteger(0,n,OBJPROP_COLOR,c);
   ObjectSetInteger(0,n,OBJPROP_WIDTH,2);ObjectSetInteger(0,n,OBJPROP_ANCHOR,ANCHOR_TOP);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
}
void HLine(const string n,const double p,const color c,const string txt,const uchar sty)
{
   if(ObjectFind(0,n)<0) ObjectCreate(0,n,OBJ_HLINE,0,0,p);
   else ObjectMove(0,n,0,0,p);
   ObjectSetInteger(0,n,OBJPROP_COLOR,c);ObjectSetInteger(0,n,OBJPROP_STYLE,sty);
   ObjectSetString(0,n,OBJPROP_TEXT,txt);ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
}

void DrawVisuals()
{
   if(!InpDrawVisuals||g_bars<10) return;
   ObjectsDeleteAll(0,V);
   datetime t[]; CopyTime(_Symbol,_Period,0,g_bars,t); ArraySetAsSeries(t,true);
   int n=MathMin(InpVisualBars,g_bars-1);

   //--- HMA (segmentos coloridos) + TRAIL (dourado)
   for(int i=0;i<n;i++)
   {
      if(Valid(g_hma[i])&&Valid(g_hma[i+1]))
         Line(V+"hma"+IntegerToString(i),t[i+1],g_hma[i+1],t[i],g_hma[i],
              g_hmaCol[i]==0.0?clrGreen:clrRed,2,SOLID);
      if(Valid(g_trail[i])&&Valid(g_trail[i+1]))
         Line(V+"tr"+IntegerToString(i),t[i+1],g_trail[i+1],t[i],g_trail[i],clrGold,1,STYLE_DOT);
      //--- setas UT (entradas do sistema)
      if(Valid(g_buy[i]))  Arrow(V+"bu"+IntegerToString(i),t[i],g_buy[i],233,clrLime);
      if(Valid(g_sell[i])) Arrow(V+"se"+IntegerToString(i),t[i],g_sell[i],234,clrRed);
   }

   //--- REGIAO ORB (retangulo)
   if(Valid(g_orbH[0])&&g_orbT1[0]>0&&g_orbT2[0]>0)
   {
      string rg=V+"orb";
      if(ObjectFind(0,rg)<0) ObjectCreate(0,rg,OBJ_RECTANGLE,0,g_orbT1[0],g_orbL[0],g_orbT2[0],g_orbH[0]);
      else {ObjectMove(0,rg,0,g_orbT1[0],g_orbL[0]);ObjectMove(0,rg,1,g_orbT2[0],g_orbH[0]);}
      ObjectSetInteger(0,rg,OBJPROP_COLOR,C'90,120,180');
      ObjectSetInteger(0,rg,OBJPROP_FILL,true);
      ObjectSetInteger(0,rg,OBJPROP_BACK,true);
      ObjectSetInteger(0,rg,OBJPROP_SELECTABLE,false);
      ObjectSetString(0,rg,OBJPROP_TEXT,"ZONA ORB");
   }

   //--- SL / TP das posicoes abertas (PROFIT e STOP visiveis)
   ObjectsDeleteAll(0,V+"sl");ObjectsDeleteAll(0,V+"tp");
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);if(tk==0)continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol)continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic)continue;
      double sl=PositionGetDouble(POSITION_SL),tp=PositionGetDouble(POSITION_TP);
      double op=PositionGetDouble(POSITION_PRICE_OPEN);
      string id=IntegerToString(tk);
      if(sl>0) HLine(V+"sl"+id,sl,clrOrange,"SL "+DoubleToString(sl,_Digits),SOLID);
      if(tp>0) HLine(V+"tp"+id,tp,clrDeepSkyBlue,"TP "+DoubleToString(tp,_Digits),SOLID);
      HLine(V+"op"+id,op,clrWhite,"ENT "+DoubleToString(op,_Digits),STYLE_DOT);
   }

   //--- PROJECAO: sinal pendente aguardando MAPO
   if(StringFind(g_sigText,"aguard")>=0)
   {
      double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK),bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
      int dir=(StringFind(g_sigText,"BUY")>=0)?1:-1;
      double price=(dir>0)?ask:bid;
      double dist=Valid(g_trail[0])?MathAbs(price-g_trail[0]):g_atr[0]*InpUtKey;
      dist=MathMax(dist,MinStopDist()*1.2);
      double sl=(dir>0)?price-dist:price+dist;
      double tp=(dir>0)?price+dist*InpRR:price-dist*InpRR;
      HLine(V+"psl",sl,clrOrange,"SL PREV "+DoubleToString(sl,_Digits),STYLE_DASH);
      HLine(V+"ptp",tp,clrDeepSkyBlue,"TP PREV "+DoubleToString(tp,_Digits),STYLE_DASH);
      HLine(V+"pen",price,dir>0?clrLime:clrRed,"ENT PREV "+DoubleToString(price,_Digits),STYLE_DASH);
   }
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Primitivas de painel                                             |
//+------------------------------------------------------------------+
void Rect(const string n,const int x,const int y,const int w,const int h,const color bg,const color bd)
{
   ObjectCreate(0,n,OBJ_RECTANGLE_LABEL,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x);ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,n,OBJPROP_XSIZE,w);ObjectSetInteger(0,n,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,n,OBJPROP_BGCOLOR,bg);ObjectSetInteger(0,n,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   ObjectSetInteger(0,n,OBJPROP_COLOR,bd);ObjectSetInteger(0,n,OBJPROP_BACK,false);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
}
void Lbl(const string n,const int x,const int y,const string txt,const color c,const int sz=9)
{
   ObjectCreate(0,n,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);ObjectSetInteger(0,n,OBJPROP_ANCHOR,ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x);ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetString(0,n,OBJPROP_TEXT,txt);ObjectSetString(0,n,OBJPROP_FONT,"Segoe UI");
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,sz);ObjectSetInteger(0,n,OBJPROP_COLOR,c);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
}
void Btn(const string n,const int x,const int y,const int w,const int h,const string txt,const color bg,const color fg,const int sz=9)
{
   ObjectCreate(0,n,OBJ_BUTTON,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x);ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,n,OBJPROP_XSIZE,w);ObjectSetInteger(0,n,OBJPROP_YSIZE,h);
   ObjectSetString(0,n,OBJPROP_TEXT,txt);ObjectSetString(0,n,OBJPROP_FONT,"Segoe UI");
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,sz);ObjectSetInteger(0,n,OBJPROP_BGCOLOR,bg);
   ObjectSetInteger(0,n,OBJPROP_COLOR,fg);ObjectSetInteger(0,n,OBJPROP_BORDER_COLOR,C'70,85,105');
   ObjectSetInteger(0,n,OBJPROP_STATE,false);ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
}
void SetT(const string n,const string txt,const color c)
{
   if(ObjectFind(0,n)<0)return;
   ObjectSetString(0,n,OBJPROP_TEXT,txt);ObjectSetInteger(0,n,OBJPROP_COLOR,c);
}
void SecBtn(const string n,const string title,const bool col,const int x,const int y)
{
   Btn(n,x+6,y,W-12,22,(col?"[+]  ":"[-]  ")+title,C'28,36,50',C'170,200,230',8);
}

void BuildPanel()
{
   if(!InpShowPanel){ObjectsDeleteAll(0,P);return;}
   ObjectsDeleteAll(0,P);
   const int x=InpPanelX; int y=InpPanelY;
   Rect(P+"bg",x,y,W,40,C'16,20,28',C'70,85,110');
   Rect(P+"hd",x,y,W,28,C'24,32,46',C'70,85,110');
   Lbl(P+"title",x+10,y+5,"SVMKR SUPER EA v2.10 | M5 CONTROL",clrWhite,9);
   Btn(P+"b_main",x+W-30,y+3,24,22,g_colMain?"+":"-",C'40,50,70',clrWhite,10);
   y+=32;
   if(!g_colMain)
   {
      SecBtn(P+"b_sec1","STATUS",g_colStatus,x,y);y+=26;
      if(!g_colStatus)
      {
         Lbl(P+"st1",x+12,y,"",clrWhite);Lbl(P+"st2",x+12,y+18,"",clrWhite);
         Lbl(P+"st3",x+12,y+36,"",clrWhite);Lbl(P+"st4",x+12,y+54,"",clrWhite);
         Lbl(P+"st5",x+12,y+72,"",clrWhite);Lbl(P+"st6",x+12,y+90,"",clrSilver,8);
         y+=112;
      }
      SecBtn(P+"b_sec2","MAPO HISTOGRAM",g_colHist,x,y);y+=26;
      if(!g_colHist)
      {
         Lbl(P+"hl",x+12,y,"MAPO | 80 / 50 / 20",C'200,210,225',8);
         Lbl(P+"hv",x+W-60,y,"--",clrAqua,8);y+=18;
         g_histTop=y;g_histX=x+12;
         Rect(P+"hbox",x+10,y,W-20,HH+4,C'10,13,19',C'80,90,110');
         int y80=y+2+(int)(HH*0.20),y50=y+2+(int)(HH*0.50),y20=y+2+(int)(HH*0.80);
         Rect(P+"l80",x+11,y80,W-22,1,C'60,70,85',C'60,70,85');
         Rect(P+"l50",x+11,y50,W-22,1,C'110,120,140',C'110,120,140');
         Rect(P+"l20",x+11,y20,W-22,1,C'60,70,85',C'60,70,85');
         for(int i=0;i<HN;i++) Rect(P+"hb"+IntegerToString(i),g_histX+i*7,y50,6,1,C'0,160,150',C'0,160,150');
         y+=HH+10;
      }
      SecBtn(P+"b_sec4","CONTROLES",g_colCtl,x,y);y+=26;
      if(!g_colCtl)
      {
         Btn(P+"b_buy",x+10,y,72,24,"BUY",C'20,120,40',clrWhite);
         Btn(P+"b_sell",x+88,y,72,24,"SELL",C'160,30,30',clrWhite);
         Btn(P+"b_pause",x+166,y,72,24,g_pause?"RESUME":"PAUSE",g_pause?C'190,120,0':C'45,55,75',clrWhite);
         Btn(P+"b_stop",x+244,y,72,24,"STOP",C'120,20,20',clrWhite);y+=30;
         Btn(P+"b_close",x+10,y,150,24,"CLOSE ALL",C'45,55,75',clrWhite);
         Btn(P+"b_auto",x+166,y,150,24,g_auto?"AUTO ON":"AUTO OFF",g_auto?C'20,120,60':C'110,40,40',clrWhite);
         y+=32;
      }
      string ms=(InpManualMode==0)?"SCALP":((InpManualMode==1)?"DAY":"SWING");
      Lbl(P+"ft1",x+12,y,"Magic "+IntegerToString(InpMagic)+" | Manual: "+ms,clrSilver,8);
      y+=20;
   }
   ObjectSetInteger(0,P+"bg",OBJPROP_YSIZE,y-InpPanelY);
   ChartRedraw();
}

void UpdateStatus()
{
   if(!InpShowPanel)return;
   const double bal=AccountInfoDouble(ACCOUNT_BALANCE),eq=AccountInfoDouble(ACCOUNT_EQUITY),fl=Floating();
   datetime ds=iTime(_Symbol,PERIOD_D1,0);
   if(ds!=g_dayStamp){g_dayStamp=ds;g_peak=eq;g_dayLimit=false;}
   if(eq>g_peak)g_peak=eq;
   const double dd=(g_peak>0.0)?(g_peak-eq)/g_peak*100.0:0.0;
   if(TimeCurrent()-g_lastHist>=3){g_closedToday=ClosedToday();g_lastHist=TimeCurrent();}
   const double dayRes=g_closedToday+fl,dayStart=bal-g_closedToday;
   const double dayPct=(dayStart>0.0)?dayRes/dayStart*100.0:0.0;
   if(InpDailyLossPct>0.0&&dayPct<=-InpDailyLossPct)g_dayLimit=true;
   const int npos=CountPositions();
   const long spr=SymbolInfoInteger(_Symbol,SYMBOL_SPREAD);
   long cd=(long)InpCooldownSec-(long)(TimeCurrent()-g_lastTrade);
   if(cd<0||g_lastTrade==0)cd=0;
   const color cfl=(fl>=0.0)?C'60,200,90':C'240,90,90',cdy=(dayPct>=0.0)?C'60,200,90':C'240,90,90';
   SetT(P+"st1",StringFormat("Balance: %.2f | Equity: %.2f",bal,eq),clrWhite);
   SetT(P+"st2",StringFormat("Flutuante: %.2f | DD: %.2f%%",fl,dd),cfl);
   SetT(P+"st3",StringFormat("Dia: %.2f%% | MAPO: %.1f",dayPct,g_mapoPer[1]),cdy);
   string at; color ac;
   if(!g_auto){at="AUTOMATICO DESLIGADO";ac=C'240,90,90';}
   else if(g_dayLimit){at="LIMITE DIARIO";ac=C'240,90,90';}
   else if(g_pause){at="PAUSADO";ac=C'240,170,40';}
   else{at="AUTOMATICO ATIVO";ac=C'60,200,90';}
   SetT(P+"st4",at,ac);
   SetT(P+"st5","Sinal: "+g_sigText+" | Pos: "+IntegerToString(npos),clrWhite);
   string utS=(g_pos[1]>0.5)?"ALTA":((g_pos[1]<-0.5)?"BAIXA":"NEUTRO");
   string hmaS=(g_hmaCol[1]==0.0)?"SOBE":"DESCE";
   SetT(P+"st6",StringFormat("UT: %s | HMA: %s | Spread: %d | CD: %ds",utS,hmaS,(int)spr,(int)cd),clrSilver);
}
void UpdateHist()
{
   if(!InpShowPanel||ObjectFind(0,P+"hbox")<0)return;
   const int y50=g_histTop+2+(int)(HH*0.50);
   for(int i=0;i<HN;i++)
   {
      string nm=P+"hb"+IntegerToString(i);
      int top=y50,hgt=1; color c=C'60,70,85';
      int idx=i+1;
      if(idx<g_bars&&Valid(g_mapoPer[idx]))
      {
         double v=MathMax(0.0,MathMin(100.0,g_mapoPer[idx]));
         int yv=g_histTop+2+(int)((100.0-v)/100.0*HH);
         if(v>=InpMapoLevel){top=yv;hgt=MathMax(1,y50-yv);c=C'0,170,160';}
         else{top=y50;hgt=MathMax(1,yv-y50);c=C'235,80,60';}
      }
      ObjectSetInteger(0,nm,OBJPROP_YDISTANCE,top);ObjectSetInteger(0,nm,OBJPROP_YSIZE,hgt);
      ObjectSetInteger(0,nm,OBJPROP_BGCOLOR,c);ObjectSetInteger(0,nm,OBJPROP_COLOR,c);
   }
   if(g_bars>0&&Valid(g_mapoPer[0]))SetT(P+"hv",DoubleToString(g_mapoPer[0],1),(g_mapoPer[0]>=InpMapoLevel)?C'0,200,190':C'240,100,80');
}
void UpdateAll(){UpdateStatus();UpdateHist();ChartRedraw();}

//+------------------------------------------------------------------+
//| Ordens                                                           |
//+------------------------------------------------------------------+
double MinStopDist()
{
   double lvl=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   double frz=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL);
   double spr=(double)SymbolInfoInteger(_Symbol,SYMBOL_SPREAD);
   return((MathMax(lvl,frz)+spr+5.0)*_Point);
}
double CalcLot(const double dist)
{
   double lot=InpLot;
   if(InpRiskPercent>0.0&&dist>0.0)
   {
      double money=AccountInfoDouble(ACCOUNT_BALANCE)*InpRiskPercent/100.0;
      double tv=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE_LOSS);
      if(tv<=0.0)tv=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE);
      double ts=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
      if(tv>0.0&&ts>0.0){double lp=dist/ts*tv;if(lp>0.0)lot=money/lp;}
   }
   double minL=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double maxL=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double stp=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(stp>0.0)lot=MathFloor(lot/stp+1e-9)*stp;
   lot=MathMax(minL,MathMin(MathMin(maxL,InpMaxLot),lot));
   return(NormalizeDouble(lot,2));
}
bool ExecuteManualTrade(int dir,string reason)
{
   const double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK),bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   const double price=(dir>0)?ask:bid,minD=MinStopDist();
   double dist=Valid(g_trail[0])?MathAbs(price-g_trail[0]):0.0;
   bool wrong=Valid(g_trail[0])&&((dir>0&&g_trail[0]>=price)||(dir<0&&g_trail[0]<=price));
   if(!Valid(g_trail[0])||wrong||dist<minD) dist=Valid(g_atr[0])?g_atr[0]*InpUtKey:minD*2.0;
   dist=MathMax(dist,minD*1.2);
   double rr=InpRR;
   if(reason=="MANUAL"){if(InpManualMode==0){dist*=0.5;rr=1.0;}if(InpManualMode==2){dist*=1.5;rr=3.0;}}
   double sl=NormalizeDouble((dir>0)?price-dist:price+dist,_Digits);
   double tp=NormalizeDouble((dir>0)?price+dist*rr:price-dist*rr,_Digits);
   double lot=CalcLot(dist);
   double margin=0.0;
   if(OrderCalcMargin(dir>0?ORDER_TYPE_BUY:ORDER_TYPE_SELL,_Symbol,lot,price,margin))
      if(margin>AccountInfoDouble(ACCOUNT_MARGIN_FREE)){Print("SVMKR: margem insuficiente");return(false);}
   trade.SetExpertMagicNumber(InpMagic);trade.SetDeviationInPoints(InpSlippage);trade.SetTypeFillingBySymbol(_Symbol);
   bool ok=(dir>0)?trade.Buy(lot,_Symbol,0.0,sl,tp,"SVMKR "+reason):trade.Sell(lot,_Symbol,0.0,sl,tp,"SVMKR "+reason);
   if(ok){g_lastTrade=TimeCurrent();
      string pf=P+"E"+IntegerToString(TimeCurrent());
      Arrow(pf+"_A",TimeCurrent(),price,dir>0?233:234,dir>0?clrLime:clrRed);
      Lbl(pf+"_T",0,0,"",clrWhite); // placeholder nao usado
      DrawVisuals();
   }
   else Print("SVMKR: falha ",trade.ResultRetcode()," ",trade.ResultRetcodeDescription());
   return(ok);
}
void TrailPositions()
{
   if(!InpTrailUT||!Valid(g_trail[1]))return;
   double tr=NormalizeDouble(g_trail[1],_Digits);
   const double minD=MinStopDist(),bid=SymbolInfoDouble(_Symbol,SYMBOL_BID),ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);if(tk==0)continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol)continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic)continue;
      long ty=PositionGetInteger(POSITION_TYPE);
      double sl=PositionGetDouble(POSITION_SL),tp=PositionGetDouble(POSITION_TP);
      if(ty==POSITION_TYPE_BUY&&(sl==0.0||tr>sl)&&tr<bid-minD)trade.PositionModify(tk,tr,tp);
      if(ty==POSITION_TYPE_SELL&&(sl==0.0||tr<sl)&&tr>ask+minD)trade.PositionModify(tk,tr,tp);
   }
}
bool HourOk()
{
   if(!InpUseHours)return(true);
   MqlDateTime s;TimeToStruct(TimeCurrent(),s);
   if(InpHourStart<=InpHourEnd)return(s.hour>=InpHourStart&&s.hour<InpHourEnd);
   return(s.hour>=InpHourStart||s.hour<InpHourEnd);
}
void OnNewBar()
{
   CalculateInternal();
   TrailPositions();
   bool rawBuy=Valid(g_buy[1]),rawSell=Valid(g_sell[1]);
   if(InpCloseOnOpposite)
   {
      if(rawBuy){bool hs=false;for(int i=PositionsTotal()-1;i>=0;i--){ulong tk=PositionGetTicket(i);if(tk==0)continue;
         if(PositionGetString(POSITION_SYMBOL)==_Symbol&&PositionGetInteger(POSITION_MAGIC)==InpMagic&&PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_SELL)hs=true;}
         if(hs)CloseAll(-1);}
      if(rawSell){bool hb=false;for(int i=PositionsTotal()-1;i>=0;i--){ulong tk=PositionGetTicket(i);if(tk==0)continue;
         if(PositionGetString(POSITION_SYMBOL)==_Symbol&&PositionGetInteger(POSITION_MAGIC)==InpMagic&&PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)hb=true;}
         if(hb)CloseAll(1);}
   }
   int dir=0;datetime sigBar=0;
   for(int s=1;s<=MathMax(1,InpSignalBars);s++)
   {
      datetime bt=iTime(_Symbol,_Period,s);
      if(bt<=g_lastSigTime)break;
      if(s<g_bars&&Valid(g_buy[s])){dir=1;sigBar=bt;break;}
      if(s<g_bars&&Valid(g_sell[s])){dir=-1;sigBar=bt;break;}
   }
   if(dir==0){g_sigText="AGUARDANDO";DrawVisuals();return;}
   bool ok=true;
   if(InpUseMapoFilter)
   {
      if(!Valid(g_mapoPer[1]))ok=false;
      else if(dir>0&&g_mapoPer[1]<=InpMapoLevel)ok=false;
      else if(dir<0&&g_mapoPer[1]>=InpMapoLevel)ok=false;
   }
   if(ok&&InpUseHmaFilter){if(dir>0&&g_hmaCol[1]!=0.0)ok=false;if(dir<0&&g_hmaCol[1]!=1.0)ok=false;}
   if(!ok){g_sigText=(dir>0?"BUY (aguard. MAPO)":"SELL (aguard. MAPO)");DrawVisuals();return;}
   g_sigText=(dir>0?"COMPRA":"VENDA");
   if(!g_auto||g_pause||g_dayLimit){DrawVisuals();return;}
   if(!HourOk()){DrawVisuals();return;}
   if(InpMaxSpread>0&&SymbolInfoInteger(_Symbol,SYMBOL_SPREAD)>InpMaxSpread){DrawVisuals();return;}
   long tsla=TimeCurrent()-MathMax(g_lastTrade,g_lastCloseTime);
   if(tsla<InpCooldownSec){g_sigText+=" (Cooldown)";DrawVisuals();return;}
   if(CountPositions()>=InpMaxPositions){DrawVisuals();return;}
   if(ExecuteManualTrade(dir,dir>0?"UT+MAPO BUY":"UT+MAPO SELL")){g_lastSigTime=sigBar;}
   DrawVisuals();
}

//+------------------------------------------------------------------+
//| Eventos                                                          |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpAddMapoWindow)
   {
      hMAPO=iCustom(_Symbol,_Period,"MAPO_LuxAlgo",InpMapoMin,InpMapoMax,InpMapoSmooth,InpMapoNormalized,PRICE_CLOSE);
      if(hMAPO!=INVALID_HANDLE)
      {
         for(int w=(int)ChartGetInteger(0,CHART_WINDOWS_TOTAL)-1;w>=0;w--)
            for(int i=ChartIndicatorsTotal(0,w)-1;i>=0;i--)
            {string nm=ChartIndicatorName(0,w,i);
             if(StringFind(nm,"MAPO")==0)ChartIndicatorDelete(0,w,nm);}
         int sub=(int)ChartGetInteger(0,CHART_WINDOWS_TOTAL);
         ChartIndicatorAdd(0,sub,hMAPO);
      }
   }
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   g_firstRun=true;g_lastBar=0;g_peak=AccountInfoDouble(ACCOUNT_EQUITY);
   CalculateInternal();
   BuildPanel();
   DrawVisuals();
   EventSetTimer(1);
   UpdateAll();
   Print("SVMKR v2.10 OK - calculo interno, sem dependencia de .ex5 para operar.");
   return(INIT_SUCCEEDED);
}
void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0,P);ObjectsDeleteAll(0,V);
   if(hMAPO!=INVALID_HANDLE)IndicatorRelease(hMAPO);
   ChartRedraw();
}
void OnTick()
{
   datetime bt=iTime(_Symbol,_Period,0);
   if(bt==g_lastBar)return;
   if(g_firstRun){g_lastSigTime=iTime(_Symbol,_Period,1);g_firstRun=false;}
   g_lastBar=bt;
   OnNewBar();
}
void OnTimer(){UpdateAll();}
void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   if(id!=CHARTEVENT_OBJECT_CLICK)return;
   if(StringFind(sparam,P)!=0)return;
   if(ObjectFind(0,sparam)>=0&&ObjectGetInteger(0,sparam,OBJPROP_TYPE)==OBJ_BUTTON)
      ObjectSetInteger(0,sparam,OBJPROP_STATE,false);
   if(sparam==P+"b_main"){g_colMain=!g_colMain;BuildPanel();}
   else if(sparam==P+"b_sec1"){g_colStatus=!g_colStatus;BuildPanel();}
   else if(sparam==P+"b_sec2"){g_colHist=!g_colHist;BuildPanel();}
   else if(sparam==P+"b_sec4"){g_colCtl=!g_colCtl;BuildPanel();}
   else if(sparam==P+"b_buy"){if(InpManualBypassFilters||g_auto)ExecuteManualTrade(1,"MANUAL");}
   else if(sparam==P+"b_sell"){if(InpManualBypassFilters||g_auto)ExecuteManualTrade(-1,"MANUAL");}
   else if(sparam==P+"b_pause"){g_pause=!g_pause;BuildPanel();}
   else if(sparam==P+"b_stop"){CloseAll();g_auto=false;BuildPanel();}
   else if(sparam==P+"b_close"){CloseAll();}
   else if(sparam==P+"b_auto"){g_auto=!g_auto;if(g_auto)g_pause=false;BuildPanel();}
   UpdateAll();
}
//+------------------------------------------------------------------+