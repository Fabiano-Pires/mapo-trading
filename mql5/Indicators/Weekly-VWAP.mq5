//+------------------------------------------------------------------+
//|                                                  Weekly-VWAP.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                                                      Weekly VWAP |
//|                            https://www.mql5.com/en/users/syllyon |
//+------------------------------------------------------------------+
#property copyright "Guillermo Pineda"
#property link      "www.mql5.com/en/users/syllyon"
#property version   "1.00"
#property strict

//--- Plotting properties
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots 1

//--- Plot 1: Daily VWAP
#property indicator_label1 "Weekly VWAP"
#property indicator_type1 DRAW_LINE
#property indicator_color1 clrDodgerBlue
#property indicator_width1 1

//--- Indicator Data Buffer
double VWAPBuffer[];
//--- Price Data Buffer
double nPriceArr[];
double nTotalTPV[];
double nTotalVol[];

//--- Global Variables
double nSumWeeklyTPV = 0.0;
double nSumWeeklyVol = 0.0;
int nIdx = 0;
int nIdxWeekly = 0;
bool bIsFirstRun = true;
ENUM_TIMEFRAMES LastTimePeriod = PERIOD_MN1;

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
datetime CreateDateTime(const datetime dtDay=D'2000.01.01 00:00:00',
                        const int pHour=0,
                        const int pMinute=0,
                        const int pSecond=0) {
   datetime    dtReturnDate;
   MqlDateTime timeStruct;
  
   TimeToStruct(dtDay, timeStruct);
   timeStruct.hour = pHour;
   timeStruct.min = pMinute;
   timeStruct.sec = pSecond;
   dtReturnDate = (StructToTime(timeStruct));

   while(timeStruct.day_of_week!=0) {
      dtReturnDate = (dtReturnDate-86400);
      TimeToStruct(dtReturnDate, timeStruct);
   }
   return dtReturnDate;
}

datetime dtLastWeek = CreateDateTime();

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
int OnInit() {
   //--- Indicator buffer mapping
   SetIndexBuffer(0, VWAPBuffer, INDICATOR_DATA);

   //--- Setup for Plot 0 (Daily VWAP)
   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, 1);

   //--- Set indicator short name
   IndicatorSetString(INDICATOR_SHORTNAME, "Weekly VWAP");

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
int OnCalculate(const int       rates_total,
                const int       prev_calculated,
                const datetime &time[],
                const double   &open[],
                const double   &high[],
                const double   &low[],
                const double   &close[],
                const long     &tick_volume[],
                const long     &volume[],
                const int      &spread[]) {
   // Check if timeframe has changed
   if (PERIOD_CURRENT!=LastTimePeriod) {
      bIsFirstRun = true;
      LastTimePeriod = PERIOD_CURRENT;
   }
   //
   if (rates_total>prev_calculated || bIsFirstRun) {
      ArrayResize(nPriceArr, rates_total);
      ArrayResize(nTotalTPV, rates_total);
      ArrayResize(nTotalVol, rates_total);

      nIdx = nIdxWeekly;
      nSumWeeklyTPV = 0;
      nSumWeeklyVol = 0;

      for ( ; nIdx<rates_total ; nIdx++) {
         if(CreateDateTime(time[nIdx])!=dtLastWeek) {
            nIdxWeekly = nIdx;
            nSumWeeklyTPV = 0;
            nSumWeeklyVol = 0;
         }
         // Get Smoothed Price
         nPriceArr[nIdx] = (close[nIdx]+high[nIdx]+low[nIdx])/3;
         // Get Volume
         if (tick_volume[nIdx]) {
            nTotalTPV[nIdx] = (nPriceArr[nIdx] * tick_volume[nIdx]);
            nTotalVol[nIdx] = (double)tick_volume[nIdx];
         } else if (volume[nIdx]) {
            nTotalTPV[nIdx] = (nPriceArr[nIdx] * volume[nIdx]);
            nTotalVol[nIdx] = (double)volume[nIdx];
         }
         if (nIdx>=nIdxWeekly) {
            nSumWeeklyTPV += nTotalTPV[nIdx];
            nSumWeeklyVol += nTotalVol[nIdx];
            // Set Buffer
            VWAPBuffer[nIdx] = (nSumWeeklyTPV/nSumWeeklyVol);
         }
         dtLastWeek = CreateDateTime(time[nIdx]);
      }
      bIsFirstRun = false;
   }
   return(rates_total);
}
//+------------------------------------------------------------------+
  