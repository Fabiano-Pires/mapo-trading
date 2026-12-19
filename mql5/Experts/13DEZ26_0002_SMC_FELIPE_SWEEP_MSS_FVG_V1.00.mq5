//+------------------------------------------------------------------+
//| SMC_Felipe_Sweep_MSS_FVG.mq5                                    |
//| EA independente: Liquidity Sweep -> MSS/BOS -> FVG -> Reteste   |
//| Filtro opcional de estrutura Felipe: tendencia + oferta/demanda  |
//+------------------------------------------------------------------+
#property strict
#property version   "1.00"
#property description "Sweep + MSS/BOS + FVG + estrutura Felipe"

#include <Trade/Trade.mqh>
CTrade trade;

input group "=== IDENTIDADE E LICENCA ==="
input ulong    InpMagic          = 26122026;
input bool     InpLicencaAtiva   = true;
input datetime InpLicencaExpira  = D'2027.01.01 00:00';

input group "=== MODULOS DA ESTRATEGIA ==="
input bool     InpUsarSMC        = true;
input bool     InpUsarFelipe     = true;
input bool     InpExigirConfluencia = false; // true = SMC e Felipe precisam concordar
input ENUM_TIMEFRAMES InpTFAnalise = PERIOD_CURRENT;
input int      InpLookback        = 400;
input int      InpSwing           = 3;
input double   InpMinRR           = 2.50;
input double   InpFVGMinPoints    = 2.0;
input int      InpMaxIdadeFVG     = 12;
input double   InpSweepBufferATR  = 0.10;
input double   InpZonaFelipeATR   = 0.60;

input group "=== GESTAO DE RISCO ==="
input double   InpLote            = 0.01;
input bool     InpRiscoPercentual = false;
input double   InpRiscoPorTrade   = 0.50;
input int      InpMaxPosicoes     = 1;
input int      InpMaxSpread       = 0;
input int      InpDesvio          = 20;
input bool     InpBreakEven       = true;
input double   InpBE_R            = 1.00;
input bool     InpTrailing        = false;
input double   InpTrail_R         = 1.50;

input group "=== AGENDA ==="
input bool     InpAgendaAtiva     = true;
input string   InpHoraInicio      = "09:00";
input string   InpHoraFim         = "17:00";
input bool     InpSegunda         = true;
input bool     InpTerca           = true;
input bool     InpQuarta          = true;
input bool     InpQuinta          = true;
input bool     InpSexta           = true;

input group "=== VISUAL ==="
input bool     InpDesenharFVG     = true;
input bool     InpDesenharSweep   = true;
input color    InpCorFVGCompra    = clrDeepSkyBlue;
input color    InpCorFVGVenda     = clrTomato;
input color    InpCorSweep        = clrGold;

struct Setup
  {
   bool valid; int dir; datetime key, sweepTime, mssTime;
   double fvgLow, fvgHigh, sl, tp, rr;
  };

string P="SMC_FELIPE_"+IntegerToString(ChartID())+"_";
ENUM_TIMEFRAMES g_tf=PERIOD_CURRENT;
Setup g_smc, g_felipe;
int g_trend=0; datetime g_lastBar=0, g_lastTradeKey=0;
string g_status="INICIANDO";
int g_wins=0,g_losses=0; double g_maxEq=0,g_dd=0;

ENUM_TIMEFRAMES TF(){ return (InpTFAnalise==PERIOD_CURRENT ? (ENUM_TIMEFRAMES)_Period : InpTFAnalise); }
string TN(){ string s=EnumToString(TF()); StringReplace(s,"PERIOD_",""); return s; }
int PS(){ return MathMax(60,PeriodSeconds(TF())); }

double ATR(const MqlRates &r[],int n,int i,int p=14)
  { int a=MathMax(0,i-p+1),c=0; double s=0; for(int k=a;k<=i;k++){s+=r[k].high-r[k].low;c++;} return MathMax(_Point*5,s/MathMax(1,c)); }
bool PH(const MqlRates &r[],int i,int d){if(i<d||i+d>=ArraySize(r))return false;for(int k=1;k<=d;k++)if(r[i].high<=r[i-k].high||r[i].high<r[i+k].high)return false;return true;}
bool PL(const MqlRates &r[],int i,int d){if(i<d||i+d>=ArraySize(r))return false;for(int k=1;k<=d;k++)if(r[i].low>=r[i-k].low||r[i].low>r[i+k].low)return false;return true;}

int ParseHM(string s){ int p=StringFind(s,":"); if(p<1)return -1; int h=(int)StringToInteger(StringSubstr(s,0,p)),m=(int)StringToInteger(StringSubstr(s,p+1)); return(h>=0&&h<24&&m>=0&&m<60)?h*60+m:-1; }
bool AgendaOK(){
 if(!InpAgendaAtiva)return true; MqlDateTime d;TimeToStruct(TimeCurrent(),d);
 bool day=(d.day_of_week==1&&InpSegunda)||(d.day_of_week==2&&InpTerca)||(d.day_of_week==3&&InpQuarta)||(d.day_of_week==4&&InpQuinta)||(d.day_of_week==5&&InpSexta); if(!day)return false;
 int a=ParseHM(InpHoraInicio),b=ParseHM(InpHoraFim),x=d.hour*60+d.min; if(a<0||b<0)return false; return(a<=b)?(x>=a&&x<b):(x>=a||x<b);
 }
bool LicenseOK(){return !InpLicencaAtiva||TimeCurrent()<InpLicencaExpira;}

int LastHigh(const MqlRates &r[],int from,int to,int d){for(int i=to;i>=from;i--)if(PH(r,i,d))return i;return -1;}
int LastLow(const MqlRates &r[],int from,int to,int d){for(int i=to;i>=from;i--)if(PL(r,i,d))return i;return -1;}

void Reset(Setup &s){s.valid=false;s.dir=0;s.key=0;s.sweepTime=0;s.mssTime=0;s.fvgLow=0;s.fvgHigh=0;s.sl=0;s.tp=0;s.rr=0;}

// SMC: procura o setup mais recente já formado. A entrada só é válida no reteste do FVG.
void DetectSMC(const MqlRates &r[],int n,Setup &s)
  {
   Reset(s); if(!InpUsarSMC)return; int d=MathMax(1,InpSwing), end=n-2;
   for(int i=end-8;i>=d+2;i--)
     {
      int oldL=LastLow(r,d,i-1,d); int oldH=LastHigh(r,d,i-1,d); if(oldL<0&&oldH<0)continue;
      double at=ATR(r,n,i), px=r[i].close;
      // Sweep de fundo e confirmação de alta
      if(oldL>=0 && r[i].low<r[oldL].low-at*InpSweepBufferATR && r[i].close>r[oldL].low)
        {
         for(int j=i+1;j<=MathMin(end,i+InpMaxIdadeFVG+8);j++) if(oldH>=0&&r[j].close>r[oldH].high)
           for(int k=j;k<=MathMin(end,j+InpMaxIdadeFVG);k++) if(r[k].low-r[k-2].high>=_Point*InpFVGMinPoints)
             {
              s.dir=1;s.sweepTime=r[i].time;s.mssTime=r[j].time;s.fvgLow=r[k-2].high;s.fvgHigh=r[k].low;s.sl=r[i].low-at*.10;s.key=r[k].time;
              double entry=SymbolInfoDouble(_Symbol,SYMBOL_ASK), target=(oldH>=0?r[oldH].high:0.0); if(target<=entry) target=entry+(entry-s.sl)*InpMinRR; s.tp=target;s.rr=(target-entry)/MathMax(_Point,entry-s.sl);s.valid=s.rr>=InpMinRR;return;
             }
        }
      // Sweep de topo e confirmação de baixa
      if(oldH>=0 && r[i].high>r[oldH].high+at*InpSweepBufferATR && r[i].close<r[oldH].high)
        {
         for(int j=i+1;j<=MathMin(end,i+InpMaxIdadeFVG+8);j++) if(oldL>=0&&r[j].close<r[oldL].low)
           for(int k=j;k<=MathMin(end,j+InpMaxIdadeFVG);k++) if(r[k-2].low-r[k].high>=_Point*InpFVGMinPoints)
             {
              s.dir=-1;s.sweepTime=r[i].time;s.mssTime=r[j].time;s.fvgLow=r[k].high;s.fvgHigh=r[k-2].low;s.sl=r[i].high+at*.10;s.key=r[k].time;
              double entry=SymbolInfoDouble(_Symbol,SYMBOL_BID), target=(oldL>=0?r[oldL].low:0.0); if(target>=entry||target<=0.0) target=entry-(s.sl-entry)*InpMinRR; s.tp=target;s.rr=(entry-target)/MathMax(_Point,s.sl-entry);s.valid=s.rr>=InpMinRR;return;
             }
        }
     }
  }

// Felipe: estrutura de topos/fundos + zona do candle contrario antes do impulso.
void DetectFelipe(const MqlRates &r[],int n,Setup &s)
  {
   Reset(s);if(!InpUsarFelipe)return;int d=MathMax(1,InpSwing),a=LastHigh(r,d,n-3,d),b=LastHigh(r,d,MathMax(d,a-d-1),d),c=LastLow(r,d,n-3,d),e=LastLow(r,d,MathMax(d,c-d-1),d);if(a<0||b<0||c<0||e<0)return;
   bool up=r[a].high>r[b].high&&r[c].low>r[e].low, dn=r[a].high<r[b].high&&r[c].low<r[e].low;if(!up&&!dn)return;g_trend=up?1:-1;double at=ATR(r,n,n-2),px=SymbolInfoDouble(_Symbol,SYMBOL_BID);int z=-1;
   for(int i=n-2;i>=MathMax(d,n-35);i--){if(up&&r[i].close<r[i].open){z=i;break;}if(dn&&r[i].close>r[i].open){z=i;break;}}if(z<0)return;
   double lo=r[z].low,hi=r[z].high,mg=at*MathMax(.1,InpZonaFelipeATR);if(px<lo-mg||px>hi+mg)return;double en=up?SymbolInfoDouble(_Symbol,SYMBOL_ASK):px;double sl=up?lo-at*.1:hi+at*.1,target=up?r[a].high:r[c].low, risk=MathAbs(en-sl),gain=MathAbs(target-en);if(risk<=_Point||gain/risk<InpMinRR)return;
   s.valid=true;s.dir=up?1:-1;s.sweepTime=r[z].time;s.mssTime=r[n-2].time;s.fvgLow=lo;s.fvgHigh=hi;s.sl=sl;s.tp=target;s.rr=gain/risk;s.key=r[z].time;
  }

bool InZone(const Setup &s,double price){return s.valid&&price>=s.fvgLow&&price<=s.fvgHigh;}
bool ConfluenceOK(int dir){if(!InpExigirConfluencia)return true;return g_smc.valid&&g_felipe.valid&&g_smc.dir==dir&&g_felipe.dir==dir;}

int CountPos(){int c=0;for(int i=0;i<PositionsTotal();i++){ulong t=PositionGetTicket(i);if(t&&PositionGetString(POSITION_SYMBOL)==_Symbol&&(ulong)PositionGetInteger(POSITION_MAGIC)==InpMagic)c++;}return c;}
double LotFor(double entry,double sl){if(!InpRiscoPercentual)return InpLote;double risk=AccountInfoDouble(ACCOUNT_BALANCE)*InpRiscoPorTrade/100.0,dist=MathAbs(entry-sl),tv=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE),ts=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);if(dist<=0||tv<=0||ts<=0)return InpLote;double l=risk/(dist/ts*tv),step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);if(step<=0)step=.01;return NormalizeDouble(MathMax(SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN),MathFloor(l/step)*step),2);}

void DrawSetup(const Setup &s,string tag){if(!s.valid)return;string n=P+tag+IntegerToString((long)s.key);if(InpDesenharFVG&&ObjectFind(0,n)<0){ObjectCreate(0,n,OBJ_RECTANGLE,0,s.key,s.fvgLow,TimeCurrent()+PS()*InpMaxIdadeFVG,s.fvgHigh);ObjectSetInteger(0,n,OBJPROP_COLOR,s.dir>0?InpCorFVGCompra:InpCorFVGVenda);ObjectSetInteger(0,n,OBJPROP_BACK,true);ObjectSetInteger(0,n,OBJPROP_FILL,true);}if(InpDesenharSweep){string a=P+"SW"+IntegerToString((long)s.sweepTime);if(ObjectFind(0,a)<0){ObjectCreate(0,a,OBJ_ARROW,0,s.sweepTime,s.dir>0?s.sl:s.sl);ObjectSetInteger(0,a,OBJPROP_COLOR,InpCorSweep);ObjectSetInteger(0,a,OBJPROP_ARROWCODE,s.dir>0?233:234);}}}

void Manage(){for(int i=PositionsTotal()-1;i>=0;i--){ulong t=PositionGetTicket(i);if(!t||PositionGetString(POSITION_SYMBOL)!=_Symbol||(ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagic)continue;bool buy=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY;double op=PositionGetDouble(POSITION_PRICE_OPEN),sl=PositionGetDouble(POSITION_SL),tp=PositionGetDouble(POSITION_TP),bid=SymbolInfoDouble(_Symbol,SYMBOL_BID),ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK),r=MathAbs(op-sl);if(InpBreakEven&&r>0&&((buy&&bid-op>=r*InpBE_R)||(!buy&&op-ask>=r*InpBE_R))){double ns=NormalizeDouble(op,_Digits);if((buy&& (sl==0||ns>sl))||(!buy&&(sl==0||ns<sl)))trade.PositionModify(t,ns,tp);}if(InpTrailing&&r>0&&((buy&&bid-op>=r*InpTrail_R)||(!buy&&op-ask>=r*InpTrail_R))){double ns=NormalizeDouble(buy?bid-r:ask+r,_Digits);if((buy&&(sl==0||ns>sl))||(!buy&&(sl==0||ns<sl)))trade.PositionModify(t,ns,tp);}}}

void Stats(){g_wins=0;g_losses=0;g_maxEq=MathMax(g_maxEq,AccountInfoDouble(ACCOUNT_EQUITY));g_dd=MathMax(0,g_maxEq-AccountInfoDouble(ACCOUNT_EQUITY));if(!HistorySelect(0,TimeCurrent()))return;for(int i=0;i<HistoryDealsTotal();i++){ulong t=HistoryDealGetTicket(i);if(t&&HistoryDealGetString(t,DEAL_SYMBOL)==_Symbol&&(ulong)HistoryDealGetInteger(t,DEAL_MAGIC)==InpMagic&&(ENUM_DEAL_ENTRY)HistoryDealGetInteger(t,DEAL_ENTRY)==DEAL_ENTRY_OUT){double x=HistoryDealGetDouble(t,DEAL_PROFIT)+HistoryDealGetDouble(t,DEAL_SWAP)+HistoryDealGetDouble(t,DEAL_COMMISSION);if(x>0)g_wins++;else if(x<0)g_losses++;}}}

void Evaluate(){MqlRates r[];ArraySetAsSeries(r,false);int n=CopyRates(_Symbol,TF(),1,MathMax(100,InpLookback),r);if(n<50){g_status="POUCOS DADOS";return;}g_tf=TF();DetectSMC(r,n,g_smc);DetectFelipe(r,n,g_felipe);DrawSetup(g_smc,"FVG");DrawSetup(g_felipe,"FELIPE");double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID),ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);bool buy=InZone(g_smc,ask),sell=InZone(g_smc,bid);if(!InpUsarSMC){buy=false;sell=false;}if(InpUsarFelipe&&!InpExigirConfluencia){buy=buy||(g_felipe.valid&&g_felipe.dir>0&&InZone(g_felipe,ask));sell=sell||(g_felipe.valid&&g_felipe.dir<0&&InZone(g_felipe,bid));}if(buy&&!ConfluenceOK(1))buy=false;if(sell&&!ConfluenceOK(-1))sell=false;g_status=buy?"ENTRADA BUY NO FVG":(sell?"ENTRADA SELL NO FVG":"AGUARDANDO SWEEP > MSS > FVG");if(!LicenseOK()||!AgendaOK()||CountPos()>=InpMaxPosicoes||g_lastTradeKey==g_smc.key)return; if(InpMaxSpread>0&&SymbolInfoInteger(_Symbol,SYMBOL_SPREAD)>InpMaxSpread)return;Setup s=buy?g_smc:g_felipe;if(!buy&&!sell)return;if(InpExigirConfluencia)s=g_smc;double en=buy?ask:bid,sl=s.sl,tp=s.tp; if((buy&&(sl>=en||tp<=en))||(!buy&&(sl<=en||tp>=en)))return;double lot=LotFor(en,sl);trade.SetExpertMagicNumber(InpMagic);trade.SetDeviationInPoints(InpDesvio);bool ok=buy?trade.Buy(lot,_Symbol,0,NormalizeDouble(sl,_Digits),NormalizeDouble(tp,_Digits),"SMC/FELIPE BUY"):trade.Sell(lot,_Symbol,0,NormalizeDouble(sl,_Digits),NormalizeDouble(tp,_Digits),"SMC/FELIPE SELL");if(ok){g_lastTradeKey=s.key;g_status=buy?"BUY EXECUTADO":"SELL EXECUTADO";}}

void Panel(){Stats();string l=LicenseOK()?"LIBERADA":"BLOQUEADA";Comment("SMC + FELIPE | ",_Symbol," ",TN(),"\n","STATUS: ",g_status,"\n","SMC: ",InpUsarSMC?"ON":"OFF"," | FELIPE: ",InpUsarFelipe?"ON":"OFF"," | CONFLUENCIA: ",InpExigirConfluencia?"ON":"OFF","\n","SWEEP: ",g_smc.valid?"OK":"--"," | MSS/BOS: ",g_smc.mssTime>0?"OK":"--"," | FVG: ",g_smc.valid?"OK":"--"," | RR: ",DoubleToString(g_smc.rr,2),"\n","LICENCA: ",l," | AGENDA: ",AgendaOK()?"LIBERADA":"BLOQUEADA","\n","EQUITY: ",DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY),2)," | MARGEM: ",DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN),2)," | SPREAD: ",(string)SymbolInfoInteger(_Symbol,SYMBOL_SPREAD),"\n","WINS: ",g_wins," | LOSS: ",g_losses," | DD: ",DoubleToString(g_dd,2));}

int OnInit(){g_tf=TF();trade.SetExpertMagicNumber(InpMagic);g_lastBar=iTime(_Symbol,TF(),0);Evaluate();Panel();EventSetTimer(1);return INIT_SUCCEEDED;}
void OnDeinit(const int reason){EventKillTimer();ObjectsDeleteAll(0,P);Comment("");}
void OnTick(){datetime b=iTime(_Symbol,TF(),0);if(b!=g_lastBar){g_lastBar=b;Evaluate();}Manage();Panel();}
void OnTimer(){Evaluate();Manage();Panel();}
//+------------------------------------------------------------------+
