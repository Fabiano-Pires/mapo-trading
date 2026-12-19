//+------------------------------------------------------------------+
//|                                                    UT_HMA_ORB.mq5 |
//|   Conversao MQL5 do Pine v4 "SVMKR_UT_HMA_ORB"                    |
//|   UT Bot (ATR trailing stop) + Hull MA + Open Range Breakout      |
//|   Setas de entrada, candles coloridos e HMA colorida.             |
//+------------------------------------------------------------------+
//  FUNCIONA EM QUALQUER SIMBOLO E QUALQUER TIMEFRAME.
//  Nao ha simbolo/timeframe fixo no codigo: tudo vem do grafico.
//
//  BUFFERS EXPOSTOS PARA O EA (via iCustom + CopyBuffer):
//     0 = UT Open          (candle colorido)
//     1 = UT High
//     2 = UT Low
//     3 = UT Close
//     4 = UT cor (0=compra, 1=venda)
//     5 = HullMA valor
//     6 = HullMA cor (0=subindo, 1=descendo)
//     7 = SETA COMPRA  (preco = low da barra, EMPTY_VALUE = sem seta)
//     8 = SETA VENDA   (preco = high da barra, EMPTY_VALUE = sem seta)
//     9 = ORB High
//    10 = ORB Low
//    11 = xATRTrailingStop (stop do UT Bot)
//    12 = pos  (1 = alta, -1 = baixa, 0 = neutro)
//    13 = ATR
//    14 = src  (close ou Heikin Ashi close)
//
//  SINAIS: buffer 7 / 8 != EMPTY_VALUE na barra = sinal naquela barra.
//  Para o EA trabalhar em barra fechada, leia o buffer com shift 1.
//+------------------------------------------------------------------+
#property copyright "Conversao MQL5 do script SVMKR_UT_HMA_ORB"
#property version   "1.00"
#property description "UT Bot + Hull MA + ORB: setas de entrada, candles coloridos e HMA colorida"
#property description "Qualquer simbolo, qualquer timeframe. Buffers 7/8 = setas de compra/venda."
#property indicator_chart_window
#property indicator_buffers 20
#property indicator_plots   6

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input double InpUtKey         = 3.0;        // UT Key Value (sensibilidade)
input int    InpAtrPeriod     = 1;          // UT ATR Period
input bool   InpUseHeikinAshi = false;      // Sinais a partir de Heikin Ashi
input int    InpHmaPeriod     = 31;         // Hull MA Period
input bool   InpColorBars     = true;       // Colorir candles (barbuy/barsell)
input bool   InpShowArrows    = true;       // Mostrar setas Buy/Sell
input string InpOrbSession    = "1010-1015";// ORB Session (HHMM-HHMM)
input int    InpOrbMaxMinutes = 5;          // ORB total time (minutes)
input color  InpColorBuy      = clrLime;    // Cor compra
input color  InpColorSell     = clrRed;     // Cor venda
input color  InpColorHmaUp    = clrGreen;   // Cor HMA subindo
input color  InpColorHmaDown  = clrRed;     // Cor HMA descendo
input color  InpColorOrbHigh  = clrGreen;   // Cor ORB High
input color  InpColorOrbLow   = clrRed;     // Cor ORB Low

//+------------------------------------------------------------------+
//| Buffers                                                          |
//+------------------------------------------------------------------+
double CandleOpen[];
double CandleHigh[];
double CandleLow[];
double CandleClose[];
double CandleColor[];
double HmaValue[];
double HmaColor[];
double BuyArrow[];
double SellArrow[];
double OrbHigh[];
double OrbLow[];
double Trail[];
double Pos[];
double Atr[];
double Src[];
double HaOpen[];
double HaClose[];
double Diff[];
double OrbHighRaw[];
double OrbLowRaw[];

//--- protecao contra recarga de historico
datetime g_firstTime = 0;

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
int ParseHHMM(const string v)
{
   const int n = StringLen(v);
   if(n == 4)
   {
      const int h = (int)StringToInteger(StringSubstr(v, 0, 2));
      const int m = (int)StringToInteger(StringSubstr(v, 2, 2));
      if(h < 0 || h > 23 || m < 0 || m > 59)
         return(-1);
      return(h * 60 + m);
   }
   if(n == 3)
   {
      const int h = (int)StringToInteger(StringSubstr(v, 0, 1));
      const int m = (int)StringToInteger(StringSubstr(v, 1, 2));
      if(h < 0 || h > 23 || m < 0 || m > 59)
         return(-1);
      return(h * 60 + m);
   }
   if(n == 2)
   {
      const int h = (int)StringToInteger(v);
      if(h < 0 || h > 23)
         return(-1);
      return(h * 60);
   }
   return(-1);
}

//+------------------------------------------------------------------+
bool ParseSession(const string text, int &startMin, int &endMin)
{
   startMin = -1;
   endMin   = -1;

   string body = text;
   const int colon = StringFind(body, ":");
   if(colon >= 0)
      body = StringSubstr(body, 0, colon);

   const int dash = StringFind(body, "-");
   if(dash <= 0)
      return(false);

   string a = StringSubstr(body, 0, dash);
   string b = StringSubstr(body, dash + 1);
   StringTrimLeft(a);
   StringTrimRight(a);
   StringTrimLeft(b);
   StringTrimRight(b);

   const int ha = ParseHHMM(a);
   const int hb = ParseHHMM(b);
   if(ha < 0 || hb < 0)
      return(false);

   startMin = ha;
   endMin   = hb;
   return(true);
}

//+------------------------------------------------------------------+
bool InSessionAt(const datetime when, const int startMin, const int endMin)
{
   if(startMin < 0 || endMin < 0)
      return(false);

   MqlDateTime dt;
   TimeToStruct(when, dt);
   const int m = dt.hour * 60 + dt.min;

   if(startMin <= endMin)
      return(m >= startMin && m < endMin);
   return(m >= startMin || m < endMin);   // sessao que cruza a meia-noite
}

//+------------------------------------------------------------------+
//| WMA (mesma formula do Pine: peso = len - i)                       |
//+------------------------------------------------------------------+
double WmaOf(const double &arr[], const int t, const int len)
{
   double sum  = 0.0;
   double wsum = 0.0;
   for(int i = 0; i < len; i++)
   {
      const double w = (double)(len - i);
      sum  += arr[t - i] * w;
      wsum += w;
   }
   if(wsum == 0.0)
      return(0.0);
   return(sum / wsum);
}

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpAtrPeriod < 1 || InpHmaPeriod < 2 || InpUtKey <= 0.0)
   {
      Print("UT_HMA_ORB: parametros invalidos. Requer ATR Period >= 1, HMA Period >= 2 e UT Key > 0.");
      return(INIT_PARAMETERS_INCORRECT);
   }

   SetIndexBuffer(0,  CandleOpen,  INDICATOR_DATA);
   SetIndexBuffer(1,  CandleHigh,  INDICATOR_DATA);
   SetIndexBuffer(2,  CandleLow,   INDICATOR_DATA);
   SetIndexBuffer(3,  CandleClose, INDICATOR_DATA);
   SetIndexBuffer(4,  CandleColor, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(5,  HmaValue,    INDICATOR_DATA);
   SetIndexBuffer(6,  HmaColor,    INDICATOR_COLOR_INDEX);
   SetIndexBuffer(7,  BuyArrow,    INDICATOR_DATA);
   SetIndexBuffer(8,  SellArrow,   INDICATOR_DATA);
   SetIndexBuffer(9,  OrbHigh,     INDICATOR_DATA);
   SetIndexBuffer(10, OrbLow,      INDICATOR_DATA);
   SetIndexBuffer(11, Trail,       INDICATOR_DATA);
   SetIndexBuffer(12, Pos,         INDICATOR_DATA);
   SetIndexBuffer(13, Atr,         INDICATOR_DATA);
   SetIndexBuffer(14, Src,         INDICATOR_DATA);
   SetIndexBuffer(15, HaOpen,      INDICATOR_CALCULATIONS);
   SetIndexBuffer(16, HaClose,     INDICATOR_CALCULATIONS);
   SetIndexBuffer(17, Diff,        INDICATOR_CALCULATIONS);
   SetIndexBuffer(18, OrbHighRaw,  INDICATOR_CALCULATIONS);
   SetIndexBuffer(19, OrbLowRaw,   INDICATOR_CALCULATIONS);

   //--- plot 0: candles coloridos
   PlotIndexSetInteger(0, PLOT_DRAW_TYPE, DRAW_COLOR_CANDLES);
   PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 2);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, InpColorBuy);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpColorSell);
   PlotIndexSetString(0, PLOT_LABEL, "UT Open;UT High;UT Low;UT Close");
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   //--- plot 1: Hull MA colorida
   PlotIndexSetInteger(1, PLOT_DRAW_TYPE, DRAW_COLOR_LINE);
   PlotIndexSetInteger(1, PLOT_COLOR_INDEXES, 2);
   PlotIndexSetInteger(1, PLOT_LINE_COLOR, 0, InpColorHmaUp);
   PlotIndexSetInteger(1, PLOT_LINE_COLOR, 1, InpColorHmaDown);
   PlotIndexSetInteger(1, PLOT_LINE_WIDTH, 2);
   PlotIndexSetString(1, PLOT_LABEL, "HullMA");
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   //--- plot 2: seta de compra
   PlotIndexSetInteger(2, PLOT_DRAW_TYPE, DRAW_ARROW);
   PlotIndexSetInteger(2, PLOT_ARROW, 233);
   PlotIndexSetInteger(2, PLOT_ARROW_SHIFT, 12);
   PlotIndexSetInteger(2, PLOT_LINE_COLOR, InpColorBuy);
   PlotIndexSetInteger(2, PLOT_LINE_WIDTH, 1);
   PlotIndexSetString(2, PLOT_LABEL, "Buy");
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   //--- plot 3: seta de venda
   PlotIndexSetInteger(3, PLOT_DRAW_TYPE, DRAW_ARROW);
   PlotIndexSetInteger(3, PLOT_ARROW, 234);
   PlotIndexSetInteger(3, PLOT_ARROW_SHIFT, -12);
   PlotIndexSetInteger(3, PLOT_LINE_COLOR, InpColorSell);
   PlotIndexSetInteger(3, PLOT_LINE_WIDTH, 1);
   PlotIndexSetString(3, PLOT_LABEL, "Sell");
   PlotIndexSetDouble(3, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   //--- plot 4: ORB High
   PlotIndexSetInteger(4, PLOT_DRAW_TYPE, DRAW_LINE);
   PlotIndexSetInteger(4, PLOT_LINE_COLOR, InpColorOrbHigh);
   PlotIndexSetInteger(4, PLOT_LINE_WIDTH, 1);
   PlotIndexSetString(4, PLOT_LABEL, "ORB High");
   PlotIndexSetDouble(4, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   //--- plot 5: ORB Low
   PlotIndexSetInteger(5, PLOT_DRAW_TYPE, DRAW_LINE);
   PlotIndexSetInteger(5, PLOT_LINE_COLOR, InpColorOrbLow);
   PlotIndexSetInteger(5, PLOT_LINE_WIDTH, 1);
   PlotIndexSetString(5, PLOT_LABEL, "ORB Low");
   PlotIndexSetDouble(5, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   IndicatorSetString(INDICATOR_SHORTNAME, "UT Bot HMA ORB");
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

   g_firstTime = 0;
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| OnCalculate                                                      |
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
   if(rates_total < 2)
      return(0);

   //--- recarga de historico desloca os indices: refazer tudo
   const bool full = (prev_calculated <= 0) || (g_firstTime != 0 && time[0] != g_firstTime);
   const int  start = full ? 0 : (prev_calculated - 1);
   g_firstTime = time[0];

   //--- parametros derivados
   const int    half     = (int)MathRound(InpHmaPeriod / 2.0);
   const int    sqn      = (int)MathRound(MathSqrt((double)InpHmaPeriod));
   const int    atrP     = InpAtrPeriod;
   const int    sessPS   = PeriodSeconds(_Period);
   const bool   hideOrb  = (sessPS < 86400) && ((sessPS / 60) <= InpOrbMaxMinutes);

   int sessStart = -1;
   int sessEnd   = -1;
   const bool hasSession = ParseSession(InpOrbSession, sessStart, sessEnd);

   for(int t = start; t < rates_total && !IsStopped(); t++)
   {
      //--- 1) preco de origem (close ou Heikin Ashi close)
      if(InpUseHeikinAshi)
      {
         if(t == 0)
         {
            HaOpen[0]  = (open[0] + close[0]) / 2.0;
            HaClose[0] = (open[0] + high[0] + low[0] + close[0]) / 4.0;
         }
         else
         {
            HaOpen[t]  = (HaOpen[t - 1] + HaClose[t - 1]) / 2.0;
            HaClose[t] = (open[t] + high[t] + low[t] + close[t]) / 4.0;
         }
         Src[t] = HaClose[t];
      }
      else
         Src[t] = close[t];

      //--- 2) ATR = RMA do True Range (mesmo do Pine)
      double tr;
      if(t == 0)
         tr = high[0] - low[0];
      else
      {
         const double pc = close[t - 1];
         tr = MathMax(high[t] - low[t], MathMax(MathAbs(high[t] - pc), MathAbs(low[t] - pc)));
      }

      if(t < atrP - 1)
         Atr[t] = EMPTY_VALUE;
      else if(t == atrP - 1)
      {
         double sum = 0.0;
         for(int k = 0; k < atrP; k++)
         {
            const int idx = t - k;
            if(idx == 0)
               sum += high[0] - low[0];
            else
            {
               const double pc = close[idx - 1];
               sum += MathMax(high[idx] - low[idx],
                              MathMax(MathAbs(high[idx] - pc), MathAbs(low[idx] - pc)));
            }
         }
         Atr[t] = sum / atrP;
      }
      else
         Atr[t] = (Atr[t - 1] * (atrP - 1) + tr) / atrP;

      //--- 3) UT Bot: trailing stop + posicao
      const bool atrValid = (Atr[t] != EMPTY_VALUE);
      if(!atrValid)
      {
         Trail[t] = EMPTY_VALUE;
         Pos[t]   = 0.0;
      }
      else
      {
         const double nLoss = InpUtKey * Atr[t];
         const double s     = Src[t];

         if(t == 0 || Trail[t - 1] == EMPTY_VALUE)
         {
            Trail[t] = s - nLoss;
            Pos[t]   = 0.0;
         }
         else
         {
            const double tp = Trail[t - 1];
            const double sp = Src[t - 1];

            double trail;
            if(s > tp && sp > tp)
               trail = MathMax(tp, s - nLoss);
            else if(s < tp && sp < tp)
               trail = MathMin(tp, s + nLoss);
            else if(s > tp)
               trail = s - nLoss;
            else
               trail = s + nLoss;
            Trail[t] = trail;

            if(sp < tp && s > tp)
               Pos[t] = 1.0;
            else if(sp > tp && s < tp)
               Pos[t] = -1.0;
            else
               Pos[t] = Pos[t - 1];
         }
      }

      //--- 4) setas de entrada (crossover estrito como no Pine)
      bool buy  = false;
      bool sell = false;
      if(t > 0 && Trail[t] != EMPTY_VALUE && Trail[t - 1] != EMPTY_VALUE)
      {
         const bool above = (Src[t - 1] < Trail[t - 1]) && (Src[t] > Trail[t]);
         const bool below = (Trail[t - 1] < Src[t - 1]) && (Trail[t] > Src[t]);
         buy  = above && (Src[t] > Trail[t]);
         sell = below && (Src[t] < Trail[t]);
      }

      BuyArrow[t]  = (InpShowArrows && buy)  ? low[t]  : EMPTY_VALUE;
      SellArrow[t] = (InpShowArrows && sell) ? high[t] : EMPTY_VALUE;

      //--- 5) candles coloridos (barbuy / barsell)
      const bool barbuy  = (Trail[t] != EMPTY_VALUE) && (Src[t] > Trail[t]);
      const bool barsell = (Trail[t] != EMPTY_VALUE) && (Src[t] < Trail[t]);

      if(InpColorBars && (barbuy || barsell))
      {
         CandleOpen[t]  = open[t];
         CandleHigh[t]  = high[t];
         CandleLow[t]   = low[t];
         CandleClose[t] = close[t];
         CandleColor[t] = barbuy ? 0.0 : 1.0;
      }
      else
      {
         CandleOpen[t]  = EMPTY_VALUE;
         CandleHigh[t]  = EMPTY_VALUE;
         CandleLow[t]   = EMPTY_VALUE;
         CandleClose[t] = EMPTY_VALUE;
         CandleColor[t] = 0.0;
      }

      //--- 6) Hull MA
      if(t < InpHmaPeriod - 1)
         Diff[t] = EMPTY_VALUE;
      else
         Diff[t] = 2.0 * WmaOf(close, t, half) - WmaOf(close, t, InpHmaPeriod);

      if(t < InpHmaPeriod - 1 + sqn - 1 || Diff[t] == EMPTY_VALUE)
      {
         HmaValue[t] = EMPTY_VALUE;
         HmaColor[t] = 0.0;
      }
      else
      {
         const double n1 = WmaOf(Diff, t, sqn);
         HmaValue[t] = n1;
         const bool up = (t > 0) && (HmaValue[t - 1] != EMPTY_VALUE) && (n1 > HmaValue[t - 1]);
         HmaColor[t] = up ? 0.0 : 1.0;
      }

      //--- 7) Open Range Breakout
      if(!hasSession || hideOrb)
      {
         OrbHighRaw[t] = EMPTY_VALUE;
         OrbLowRaw[t]  = EMPTY_VALUE;
         OrbHigh[t]    = EMPTY_VALUE;
         OrbLow[t]     = EMPTY_VALUE;
      }
      else
      {
         const bool inS     = InSessionAt(time[t], sessStart, sessEnd);
         const bool prevS   = (t > 0) ? InSessionAt(time[t - 1], sessStart, sessEnd) : false;
         const bool isFirst = inS && !prevS;

         double h = EMPTY_VALUE;
         double l = EMPTY_VALUE;

         if(t > 0)
         {
            h = OrbHighRaw[t - 1];
            l = OrbLowRaw[t - 1];
         }

         if(isFirst)
         {
            h = high[t];
            l = low[t];
         }

         if(inS)
         {
            if(h == EMPTY_VALUE || high[t] > h)
               h = high[t];
            if(l == EMPTY_VALUE || low[t] < l)
               l = low[t];
         }

         OrbHighRaw[t] = h;
         OrbLowRaw[t]  = l;

         // efeito degrau do Pine: esconder a barra onde o valor mudou
         const bool changedH = (t > 0) && (h != OrbHighRaw[t - 1]);
         const bool changedL = (t > 0) && (l != OrbLowRaw[t - 1]);

         OrbHigh[t] = changedH ? EMPTY_VALUE : h;
         OrbLow[t]  = changedL ? EMPTY_VALUE : l;
      }
   }

   return(rates_total);
}
//+------------------------------------------------------------------+
