//+------------------------------------------------------------------+
//|                                                   SVMKR_MAPO.mq5 |
//| Moving Averages Proximity Oscillator - MT5 implementation        |
//| Original concept: LuxAlgo. CC BY-NC-SA 4.0; non-commercial.      |
//+------------------------------------------------------------------+
#property copyright "LuxAlgo concept - MT5 port"
#property link      "https://creativecommons.org/licenses/by-nc-sa/4.0/"
#property version   "1.01"
#property strict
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

double GetSource(const int i,const double &open[],const double &high[],
                 const double &low[],const double &close[])
{
   switch(InpSource)
   {
      case PRICE_OPEN:     return open[i];
      case PRICE_HIGH:     return high[i];
      case PRICE_LOW:      return low[i];
      case PRICE_MEDIAN:   return (high[i]+low[i])*0.5;
      case PRICE_TYPICAL:  return (high[i]+low[i]+close[i])/3.0;
      case PRICE_WEIGHTED: return (high[i]+low[i]+2.0*close[i])*0.25;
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
   PlotIndexSetDouble(0,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   PlotIndexSetDouble(1,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME,"MAPO [LuxAlgo] ("+
                      IntegerToString(InpMinimumLength)+","+
                      IntegerToString(InpMaximumLength)+","+
                      IntegerToString(InpSmooth)+")");
   if(InpNormalized)
   {
      IndicatorSetDouble(INDICATOR_MINIMUM,0.0);
      IndicatorSetDouble(INDICATOR_MAXIMUM,100.0);
   }
   return INIT_SUCCEEDED;
}

int OnCalculate(const int rates_total,const int prev_calculated,
                const datetime &time[],const double &open[],
                const double &high[],const double &low[],
                const double &close[],const long &tick_volume[],
                const long &volume[],const int &spread[])
{
   const int oldest=rates_total-InpMaximumLength-InpSmooth-1;
   if(oldest<0) return 0;

   ArraySetAsSeries(open,true);
   ArraySetAsSeries(high,true);
   ArraySetAsSeries(low,true);
   ArraySetAsSeries(close,true);
   ArraySetAsSeries(PerBuffer,true);
   ArraySetAsSeries(ColorBuffer,true);
   ArraySetAsSeries(LenBuffer,true);

   static double rawPer[];
   static double rawLen[];
   ArrayResize(rawPer,rates_total);
   ArrayResize(rawLen,rates_total);
   ArraySetAsSeries(rawPer,true);
   ArraySetAsSeries(rawLen,true);
   ArrayInitialize(rawPer,0.0);
   ArrayInitialize(rawLen,0.0);

   // The Pine source uses averages of the preceding length bars (i+1..i+len).
   const int rawOldest=rates_total-InpMaximumLength-1;
   for(int i=rawOldest;i>=0;i--)
   {
      const double src=GetSource(i,open,high,low,close);
      double countAbove=0.0;
      double nearestDistance=DBL_MAX;
      double nearestLength=(double)InpMinimumLength;
      double rollingSum=0.0;

      // Build the first MA, then extend the sum by one bar per length.
      for(int length=1;length<=InpMaximumLength;length++)
      {
         rollingSum+=GetSource(i+length,open,high,low,close);
         if(length<InpMinimumLength) continue;
         const double ma=rollingSum/(double)length;
         if(src>ma) countAbove+=1.0;
         const double distance=MathAbs(src-ma);
         if(distance<=nearestDistance)
         {
            nearestDistance=distance;
            nearestLength=(double)length;
         }
      }
      rawPer[i]=countAbove;
      rawLen[i]=nearestLength;
   }

   for(int i=oldest;i>=0;i--)
   {
      double p=0.0;
      double l=0.0;
      for(int k=0;k<InpSmooth;k++)
      {
         p+=rawPer[i+k];
         l+=rawLen[i+k];
      }
      p/=(double)InpSmooth;
      l/=(double)InpSmooth;
      if(InpNormalized)
      {
         const double divisor=(double)(InpMaximumLength-InpMinimumLength+1);
         l=(l-(double)InpMinimumLength)/divisor*100.0;
         p=p/divisor*100.0;
      }
      else
      {
         p+=(double)InpMinimumLength;
      }
      PerBuffer[i]=p;
      LenBuffer[i]=l;
      ColorBuffer[i]=(p>=50.0 ? 1.0 : 0.0);
   }
   return rates_total;
}
