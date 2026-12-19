//+------------------------------------------------------------------+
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

input int                InpMinimumLength = 10;
input int                InpMaximumLength = 90;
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
