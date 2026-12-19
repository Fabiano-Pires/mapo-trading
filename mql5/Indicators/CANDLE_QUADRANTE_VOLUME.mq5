//+------------------------------------------------------------------+
//|                                      CANDLE_QUADRANTE_VOLUME.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                                        KENDALL_CANDLE_ECHO_2.mq5 |
//|              Fabiano & AI Architect - Leitura pura de Candle     |
//|  Kendall (caminho) + Pavio (absorcao/rejeicao) + ECO + ALMA +    |
//|  VWAP com bandas + Quadrantes com volume e ATR + Painel.         |
//|  100% interno: nao depende de nenhum .ex5 externo.               |
//|                                                                  |
//|  BUFFERS PARA O ROBO ler via iCustom + CopyBuffer:               |
//|     0 = SETA COMPRA   (preco = low, EMPTY_VALUE = sem sinal)     |
//|     1 = SETA VENDA    (preco = high)                              |
//|     2 = ALMA (stop seguro)                                       |
//|     3 = VWAP                                                     |
//|     4 = VWAP banda superior                                      |
//|     5 = VWAP banda inferior                                      |
//|     6 = FORCA COMPRADORA 0-100                                   |
//|     7 = FORCA VENDEDORA 0-100                                    |
//|     8 = CONTAGEM DE ECO (velas fortes seguidas na direcao)       |
//+------------------------------------------------------------------+
#property copyright   "Fabiano & AI Architect"
#property version     "1.01"
#property description "Kendall Candle Echo: caminho do candle, pavio, eco, ALMA, VWAP e quadrantes com volume."
#property indicator_chart_window
#property indicator_buffers 9
#property indicator_plots   6

//--- buffers
double BuyArrow[], SellArrow[], AlmaBuf[], VwapBuf[], VwapUpBuf[], VwapDnBuf[];
double StrBuyBuf[], StrSellBuf[], EchoBuf[];

//--- enums
enum ENUM_WICK_MODE { WICK_OFF=0, WICK_ABSORCAO=1, WICK_ECO_MAIS_ABSORCAO=2 };

//+------------------------------------------------------------------+
//| INPUTS                                                           |
//+------------------------------------------------------------------+
input group "=== 1. KENDALL (leitura do caminho) ==="
input double InpBodyAtrStrong = 0.55;   // Corpo minimo (x ATR) p/ candle forte
input double InpClosePosBuy   = 0.70;   // Fechamento na maxima: acima disso = comprador
input double InpClosePosSell  = 0.30;   // Fechamento na minima: abaixo disso = vendedor
input double InpWickRange     = 0.34;   // Pavio minimo (fracao do range) p/ absorcao/rejeicao
input double InpWickAtr       = 0.60;   // Pavio minimo (x ATR)
input int    InpAtrPeriod     = 14;     // Periodo do ATR

input group "=== 2. ECO (a mensagem repetida) ==="
input int    InpEchoMin       = 2;      // Velas fortes seguidas p/ 1o eco (sinal)
input int    InpEchoMax       = 4;      // teto de contagem exibida
input int    InpDownRunRev    = 3;      // sequencia de queda antes de ABSORCAO valer
input ENUM_WICK_MODE InpWickMode = WICK_ECO_MAIS_ABSORCAO; // usar pavio como gatilho?

input group "=== 3. QUADRANTES (com volume e ATR) ==="
input bool   InpShowQuad      = true;   // desenhar quadrantes
input int    InpQuadSize      = 7;      // velas por quadrante
input int    InpQuadMax       = 6;      // quadrantes visiveis
input bool   InpQuadShowVol   = true;   // etiqueta de volume no quadrante

input group "=== 4. ALMA (stop seguro / trailing) ==="
input int    InpAlmaPeriod    = 21;     // periodo ALMA
input double InpAlmaOffset    = 0.85;   // offset ALMA
input double InpAlmaSigma     = 6.0;    // sigma ALMA

input group "=== 5. VWAP (zona de valor) ==="
input bool   InpShowVwap      = true;   // desenhar VWAP + bandas
input double InpVwapBandMult  = 1.0;    // largura da banda (x desvio)

input group "=== 6. PAINEL ==="
input bool   InpShowPanel     = true;
input int    InpPanelX        = 12;
input int    InpPanelY        = 26;
input int    InpPctBars       = 21;     // barras p/ "% que fecha na maxima"

//+------------------------------------------------------------------+
//| GLOBAIS                                                          |
//+------------------------------------------------------------------+
#define KCE "KCE_"
double  g_pt;
string  g_msgSinal = "NENHUM";

//+------------------------------------------------------------------+
//| INIT                                                             |
//+------------------------------------------------------------------+
int OnInit()
{
   g_pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);

   SetIndexBuffer(0, BuyArrow,   INDICATOR_DATA);
   SetIndexBuffer(1, SellArrow,  INDICATOR_DATA);
   SetIndexBuffer(2, AlmaBuf,    INDICATOR_DATA);
   SetIndexBuffer(3, VwapBuf,    INDICATOR_DATA);
   SetIndexBuffer(4, VwapUpBuf,  INDICATOR_DATA);
   SetIndexBuffer(5, VwapDnBuf,  INDICATOR_DATA);
   SetIndexBuffer(6, StrBuyBuf,  INDICATOR_CALCULATIONS);
   SetIndexBuffer(7, StrSellBuf, INDICATOR_CALCULATIONS);
   SetIndexBuffer(8, EchoBuf,    INDICATOR_CALCULATIONS);

   PlotIndexSetInteger(0, PLOT_DRAW_TYPE, DRAW_ARROW);
   PlotIndexSetInteger(0, PLOT_ARROW, 233);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, clrLime);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, 2);
   PlotIndexSetDouble (0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetString (0, PLOT_LABEL, "Eco/Compra");

   PlotIndexSetInteger(1, PLOT_DRAW_TYPE, DRAW_ARROW);
   PlotIndexSetInteger(1, PLOT_ARROW, 234);
   PlotIndexSetInteger(1, PLOT_LINE_COLOR, clrRed);
   PlotIndexSetInteger(1, PLOT_LINE_WIDTH, 2);
   PlotIndexSetDouble (1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetString (1, PLOT_LABEL, "Eco/Venda");

   PlotIndexSetInteger(2, PLOT_DRAW_TYPE, DRAW_LINE);
   PlotIndexSetInteger(2, PLOT_LINE_COLOR, clrAqua);
   PlotIndexSetInteger(2, PLOT_LINE_WIDTH, 2);
   PlotIndexSetDouble (2, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetString (2, PLOT_LABEL, "ALMA (stop seguro)");

   PlotIndexSetInteger(3, PLOT_DRAW_TYPE, DRAW_LINE);
   PlotIndexSetInteger(3, PLOT_LINE_COLOR, clrYellow);
   PlotIndexSetInteger(3, PLOT_LINE_WIDTH, 1);
   PlotIndexSetDouble (3, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetString (3, PLOT_LABEL, "VWAP");

   PlotIndexSetInteger(4, PLOT_DRAW_TYPE, DRAW_LINE);
   PlotIndexSetInteger(4, PLOT_LINE_COLOR, C'255,150,0');
   PlotIndexSetInteger(4, PLOT_LINE_STYLE, STYLE_DOT);
   PlotIndexSetDouble (4, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetString (4, PLOT_LABEL, "VWAP +banda");

   PlotIndexSetInteger(5, PLOT_DRAW_TYPE, DRAW_LINE);
   PlotIndexSetInteger(5, PLOT_LINE_COLOR, C'255,150,0');
   PlotIndexSetInteger(5, PLOT_LINE_STYLE, STYLE_DOT);
   PlotIndexSetDouble (5, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetString (5, PLOT_LABEL, "VWAP -banda");

   IndicatorSetString(INDICATOR_SHORTNAME, "Kendall Candle Echo");
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| UTILS                                                            |
//+------------------------------------------------------------------+
string FmtVol(double v)
{
   if(v >= 1000000.0) return StringFormat("%.1fM", v/1000000.0);
   if(v >= 1000.0)    return StringFormat("%.1fK", v/1000.0);
   return StringFormat("%.0f", v);
}

void Lbl(string n, int x, int y, string t, color c, int fs)
{
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetString (0, n, OBJPROP_TEXT, t);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, fs);
   ObjectSetString (0, n, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
}

//+------------------------------------------------------------------+
//| CALCULO PRINCIPAL                                                |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   if(rates_total < 60) return(0);

   int i, n = rates_total;
   int atrP = MathMax(2, InpAtrPeriod);

   //--- ATR (RMA) em array nao-serie
   double atrArr[]; ArrayResize(atrArr, n);
   double sumTr = 0.0;
   atrArr[0] = high[0] - low[0];
   for(i = 1; i < n; i++)
   {
      double tr = MathMax(high[i]-low[i],
                 MathMax(MathAbs(high[i]-close[i-1]), MathAbs(low[i]-close[i-1])));
      if(i < atrP)
      {
         sumTr += tr;
         atrArr[i] = (i == atrP-1) ? sumTr/atrP : atrArr[i-1];
      }
      else
         atrArr[i] = (atrArr[i-1]*(atrP-1) + tr)/atrP;
      if(atrArr[i] <= 0.0) atrArr[i] = g_pt;
   }

   //--- ALMA
   int an = MathMax(2, InpAlmaPeriod);
   double m = MathFloor(InpAlmaOffset*(an-1));
   double s = (InpAlmaSigma > 0.0) ? an/InpAlmaSigma : an/6.0;
   for(i = 0; i < n; i++)
   {
      AlmaBuf[i] = EMPTY_VALUE;
      if(i < an-1) continue;
      double num = 0.0, den = 0.0;
      for(int j = 0; j < an; j++)
      {
         double w = MathExp(-MathPow(j - m, 2)/(2.0*s*s));
         num += w * close[i-an+1+j];
         den += w;
      }
      if(den > 0.0) AlmaBuf[i] = num/den;
   }

   //--- VWAP com bandas (sessao = dia)
   double cumPV = 0.0, cumV = 0.0, cumTP = 0.0, cumTP2 = 0.0;
   int    cnt = 0;
   MqlDateTime dPrev; dPrev.day_of_year = -1;
   for(i = 0; i < n; i++)
   {
      VwapBuf[i] = VwapUpBuf[i] = VwapDnBuf[i] = EMPTY_VALUE;
      if(!InpShowVwap) continue;
      MqlDateTime d; TimeToStruct(time[i], d);
      if(d.day_of_year != dPrev.day_of_year || d.year != dPrev.year)
      { cumPV=0; cumV=0; cumTP=0; cumTP2=0; cnt=0; dPrev = d; }
      double tp = (high[i]+low[i]+close[i])/3.0;
      double v  = (tick_volume[i] > 0 ? (double)tick_volume[i] : 1.0);
      cumPV += tp*v; cumV += v; cumTP += tp; cumTP2 += tp*tp; cnt++;
      if(cumV <= 0.0 || cnt < 2) continue;
      double vw = cumPV/cumV;
      double mean = cumTP/cnt;
      double var = cumTP2/cnt - mean*mean;
      double sd = (var > 0.0 ? MathSqrt(var) : 0.0);
      VwapBuf[i] = vw;
      VwapUpBuf[i] = vw + InpVwapBandMult*sd;
      VwapDnBuf[i] = vw - InpVwapBandMult*sd;
   }

   //--- KENDALL + ECO (velas fechadas: 1 .. n-2)
   for(i = 1; i < n; i++)
   {
      BuyArrow[i] = EMPTY_VALUE; SellArrow[i] = EMPTY_VALUE;
      StrBuyBuf[i] = 50.0; StrSellBuf[i] = 50.0; EchoBuf[i] = 0.0;

      double rng = high[i]-low[i];
      if(rng <= 0.0) rng = g_pt;
      double body = MathAbs(close[i]-open[i]);
      double cp   = (close[i]-low[i])/rng;
      double propCorpo = (close[i]-open[i])/rng;
      double clv = ((close[i]-low[i])-(high[i]-close[i]))/rng;
      double uw = high[i]-MathMax(open[i],close[i]);
      double lw = MathMin(open[i],close[i])-low[i];
      double bodyAtr = body/atrArr[i];

      // forca 0-100 (cabo de guerra + amplitude do Lorenz)
      double base = 50.0 + propCorpo*30.0 + clv*20.0;
      if(bodyAtr >= 1.0) base += (propCorpo > 0 ? 8.0 : -8.0);
      base = MathMax(5.0, MathMin(95.0, base));
      StrBuyBuf[i]  = base;
      StrSellBuf[i] = 100.0 - base;

      // candle forte na direcao
      bool strongB = (close[i] > open[i] && body >= InpBodyAtrStrong*atrArr[i] && cp >= InpClosePosBuy);
      bool strongS = (close[i] < open[i] && body >= InpBodyAtrStrong*atrArr[i] && cp <= InpClosePosSell);

      // contagem de ECO (sequencia forte)
      if(strongB) EchoBuf[i] = (i>1 && EchoBuf[i-1] > 0) ? EchoBuf[i-1]+1 : 1;
      else if(strongS) EchoBuf[i] = (i>1 && EchoBuf[i-1] < 0) ? EchoBuf[i-1]-1 : -1;
      else EchoBuf[i] = 0;

      if(i < n-1) // so sinal em barra FECHADA
      {
         //--- ECO de continuacao
         if(InpWickMode != WICK_ABSORCAO)
         {
            if(EchoBuf[i] >= InpEchoMin) { BuyArrow[i] = low[i] - 0.3*atrArr[i]; g_msgSinal = "ECO COMPRA"; }
            if(EchoBuf[i] <= -InpEchoMin){ SellArrow[i] = high[i] + 0.3*atrArr[i]; g_msgSinal = "ECO VENDA"; }
         }
         //--- ECO de ABSORCAO (pavio inferior apos sequencia de queda)
         if(InpWickMode != WICK_OFF)
         {
            double wickMin = MathMax(rng*InpWickRange, atrArr[i]*InpWickAtr);
            int run = MathMax(1, InpDownRunRev);
            bool prevDown = (i-run >= 0 && close[i-1] < close[i-run]);
            bool prevUp   = (i-run >= 0 && close[i-1] > close[i-run]);
            if(lw >= wickMin && cp >= 0.55 && prevDown && BuyArrow[i]==EMPTY_VALUE)
            { BuyArrow[i] = low[i] - 0.3*atrArr[i]; g_msgSinal = "ABSORCAO"; }
            if(uw >= wickMin && cp <= 0.45 && prevUp && SellArrow[i]==EMPTY_VALUE)
            { SellArrow[i] = high[i] + 0.3*atrArr[i]; g_msgSinal = "REJEICAO"; }
         }
      }
   }

   //--- % que fecha na maxima (stoch do Lorenz)
   double pctMax = 0.0, pctMin = 0.0;
   int pb = MathMax(2, InpPctBars);
   int lastClosed = n-2;
   if(lastClosed >= pb)
   {
      double sMax=0, sMin=0;
      for(i = lastClosed-pb+1; i <= lastClosed; i++)
      {
         double rg = high[i]-low[i]; if(rg<=0) rg=g_pt;
         sMax += (close[i]-low[i])/rg;
         sMin += (high[i]-close[i])/rg;
      }
      pctMax = 100.0*sMax/pb;
      pctMin = 100.0*sMin/pb;
   }

   //--- quadrantes com volume + ATR
   if(InpShowQuad)
   {
      ObjectsDeleteAll(0, KCE+"Q");
      int pSec = PeriodSeconds(_Period);
      double vols[]; ArrayResize(vols, MathMax(1,InpQuadMax));
      for(int g = 0; g < InpQuadMax; g++)
      {
         int newest = lastClosed - g*InpQuadSize;
         int oldest = newest - InpQuadSize + 1;
         if(oldest < 1) break;
         double hi=0, lo=DBL_MAX, vol=0, atrSum=0;
         for(i = oldest; i <= newest; i++)
         {
            hi = MathMax(hi, high[i]); lo = MathMin(lo, low[i]);
            vol += (double)tick_volume[i]; atrSum += atrArr[i];
         }
         vols[g] = vol;
         bool bull = (close[newest] >= open[oldest]);
         string nm = KCE+"Q"+IntegerToString(g);
         if(ObjectFind(0, nm) < 0)
            ObjectCreate(0, nm, OBJ_RECTANGLE, 0, time[oldest], hi, time[newest]+pSec, lo);
         else
         { ObjectMove(0, nm, 0, time[oldest], hi); ObjectMove(0, nm, 1, time[newest]+pSec, lo); }
         ObjectSetInteger(0, nm, OBJPROP_COLOR, bull ? C'0,200,130' : C'235,60,70');
         ObjectSetInteger(0, nm, OBJPROP_WIDTH, 2);
         ObjectSetInteger(0, nm, OBJPROP_FILL, false);
         ObjectSetInteger(0, nm, OBJPROP_BACK, true);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
         if(InpQuadShowVol && g == 0)
         {
            double avgPrev = 0; int cPrev = 0;
            for(int k = 1; k < InpQuadMax; k++) if(vols[k] > 0) { avgPrev += vols[k]; cPrev++; }
            double ratio = (cPrev > 0 && avgPrev > 0) ? vol/(avgPrev/cPrev) : 1.0;
            string txt = StringFormat("Q%d | V %s (%.1fx) | ATR gr %.0f pts",
                         InpQuadSize, FmtVol(vol), ratio, (atrSum/InpQuadSize)/g_pt);
            Lbl(KCE+"Q0L", 0, 0, "", clrWhite, 7); // garante objeto
            string nm2 = KCE+"Q0TXT";
            if(ObjectFind(0, nm2) < 0) ObjectCreate(0, nm2, OBJ_TEXT, 0, time[oldest], hi);
            ObjectSetString(0, nm2, OBJPROP_TEXT, txt);
            ObjectSetInteger(0, nm2, OBJPROP_COLOR, bull ? C'0,200,130' : C'235,60,70');
            ObjectSetInteger(0, nm2, OBJPROP_FONTSIZE, 7);
            ObjectSetInteger(0, nm2, OBJPROP_SELECTABLE, false);
         }
      }
   }

   //--- PAINEL
   if(InpShowPanel)
   {
      int x = InpPanelX, y = InpPanelY, dy = 13;
      Lbl(KCE+"P0", x, y, "KENDALL CANDLE ECHO  |  "+_Symbol+" "+EnumToString((ENUM_TIMEFRAMES)_Period), clrGold, 8);
      string classe = "TITUBEANTE";
      if(StrBuyBuf[lastClosed] >= 75) classe = "COMPRADOR FORTE";
      else if(StrSellBuf[lastClosed] >= 75) classe = "VENDEDOR FORTE";
      else if(BuyArrow[lastClosed] != EMPTY_VALUE) classe = "ABSORCAO/ECO C";
      else if(SellArrow[lastClosed] != EMPTY_VALUE) classe = "REJEICAO/ECO V";
      Lbl(KCE+"P1", x, y+dy,   StringFormat("KENDALL: %s | forca C %.0f%% V %.0f%%", classe, StrBuyBuf[lastClosed], StrSellBuf[lastClosed]), C'230,240,255', 7);
      int e = (int)EchoBuf[lastClosed];
      Lbl(KCE+"P2", x, y+2*dy, StringFormat("ECO: %s (x%d) | ultimo sinal: %s", (e>0?"COMPRA":(e<0?"VENDA":"nenhum")), MathAbs(e), g_msgSinal), (e>0?C'0,255,136':(e<0?C'255,60,60':C'150,160,175')), 7);
      Lbl(KCE+"P3", x, y+3*dy, StringFormat("FECHAM NA MAXIMA %d barras: %.0f%% | NA MINIMA: %.0f%%", pb, pctMax, pctMin), (pctMax>55?C'0,255,136':(pctMax<45?C'255,60,60':C'150,160,175')), 7);
      double alma = AlmaBuf[lastClosed];
      double distAlma = (alma>0 ? (close[lastClosed]-alma)/g_pt : 0);
      Lbl(KCE+"P4", x, y+4*dy, StringFormat("ALMA(stop seguro): %s | preco a %.0f pts", (alma>0?DoubleToString(alma,_Digits):"--"), MathAbs(distAlma)), C'0,255,255', 7);
      double vw = VwapBuf[lastClosed];
      Lbl(KCE+"P5", x, y+5*dy, StringFormat("VWAP: %s | preco %s | banda %.0f pts", (vw>0?DoubleToString(vw,_Digits):"--"), (vw>0?(close[lastClosed]>vw?"ACIMA":"ABAIXO"):"--"), (VwapUpBuf[lastClosed]-vw)/g_pt), C'255,200,0', 7);
      double vr = (tick_volume[lastClosed] > 0 ? (double)tick_volume[lastClosed] : 0);
      double vm = 0; int vc = 0;
      for(i = lastClosed-20; i < lastClosed; i++) if(i>=1){ vm += (double)tick_volume[i]; vc++; }
      vm = (vc>0 ? vm/vc : 1);
      //--- CORREÇÃO AQUI: removido o parêntese extra antes do 7
      Lbl(KCE+"P6", x, y+6*dy, StringFormat("VOLUME barra: %s (%.1fx media)", FmtVol(vr), vr/MathMax(1,vm)), (vr/MathMax(1,vm)>=1.8?C'255,200,0':C'150,160,175'), 7);
   }
   return(rates_total);
}

void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, KCE);
}
//+------------------------------------------------------------------+