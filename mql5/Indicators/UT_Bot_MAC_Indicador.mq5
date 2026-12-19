//+------------------------------------------------------------------+
//|                                         UT_Bot_MAC_Indicador.mq5|
//|  Indicador convertido do Pine Script:                            |
//|   - "UT Bot Alerts - Time Filtered with Exits"                   |
//|   - "Moving Average Converging [LuxAlgo]"                        |
//|                                                                  |
//|  Plota: setas Buy/Sell (entradas), setas Exit Long/Short,        |
//|  ATR Trailing Stop, FMA/CMA (MAC) e niveis de saida LinReg.      |
//+------------------------------------------------------------------+
#property copyright "Conversao Pine Script -> MQL5"
#property version   "1.00"
#property description "UT Bot Alerts + Moving Average Converging (LuxAlgo) em um so indicador."
#property indicator_chart_window
#property indicator_buffers 11
#property indicator_plots   9

//--- plot 0: ATR Trailing Stop (linha colorida)
#property indicator_label1  "ATR Trailing Stop"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrLime,clrTomato,clrDodgerBlue
#property indicator_width1  2
//--- plot 1: FMA (LuxAlgo)
#property indicator_label2  "MAC Fast MA"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrOrange
#property indicator_width2  1
//--- plot 2: CMA (LuxAlgo, colorida)
#property indicator_label3  "MAC Converging MA"
#property indicator_type3   DRAW_COLOR_LINE
#property indicator_color3  clrTeal,clrRed
#property indicator_width3  2
//--- plot 3/4: niveis de saida
#property indicator_label4  "Exit Short Level"
#property indicator_type4   DRAW_LINE
#property indicator_color4  clrAqua
#property indicator_label5  "Exit Long Level"
#property indicator_type5   DRAW_LINE
#property indicator_color5  clrYellow
//--- plots 5..8: setas
#property indicator_label6  "Buy"
#property indicator_type6   DRAW_ARROW
#property indicator_color6  clrLime
#property indicator_width6  2
#property indicator_label7  "Sell"
#property indicator_type7   DRAW_ARROW
#property indicator_color7  clrRed
#property indicator_width7  2
#property indicator_label8  "Exit Long"
#property indicator_type8   DRAW_ARROW
#property indicator_color8  clrYellow
#property indicator_label9  "Exit Short"
#property indicator_type9   DRAW_ARROW
#property indicator_color9  clrMagenta

//====================== ENTRADAS ===================================
input int    InpKeyValue    = 2;           // Key Value (sensibilidade)
input int    InpATRPeriod   = 7;           // Periodo do ATR
input bool   InpUseHA       = false;       // Sinais de velas Heikin Ashi
input double InpBufferATR   = 0.2;         // Zona extra de confirmacao (x ATR)

input bool   InpUseMAC      = true;        // Filtrar entradas pela tendencia MAC
input int    InpMACLength   = 100;         // MAC: length
input int    InpMACIncr     = 10;          // MAC: increment
input int    InpMACFast     = 10;          // MAC: fast

input bool   InpUseExits    = true;        // Habilitar sinais de saida
input int    InpLRPeriod    = 20;          // Periodo da regressao linear
input double InpExitPct     = 0.6;         // Desvio de saida (%)
input int    InpExitDelay   = 1;           // Atraso da saida (velas)

input bool   InpUseSession  = false;       // Bloquear sinais na sessao abaixo
input string InpSession     = "2200-0500"; // Sessao bloqueada (HHMM-HHMM)
input bool   InpUseCooldown = false;       // Usar cooldown (minutos)
input int    InpCooldownMin = 5;           // Cooldown (minutos)

input bool   InpAlerts      = true;        // Alertas pop-up nos sinais

//====================== BUFFERS ====================================
double BufTrail[], BufTrailClr[];
double BufFMA[], BufCMA[], BufCMAClr[];
double BufLRU[], BufLRL[];
double BufBuy[], BufSell[], BufExL[], BufExS[];

int g_atr = INVALID_HANDLE;
int g_sessStart = -1, g_sessEnd = -1;
datetime g_lastAlertBar = 0;

//====================== CALCULOS ===================================
double SmaSrcAt(const double &src[], int endIdx, int len, bool &valid)
{
   valid = (endIdx >= len - 1);
   if (!valid) return 0.0;
   double s = 0.0;
   for (int j = endIdx - len + 1; j <= endIdx; j++) s += src[j];
   return s / (double)len;
}

double HighestHighAt(const double &hi[], int endIdx, int len, bool &valid)
{
   valid = (endIdx >= len - 1);
   if (!valid) return 0.0;
   double mx = hi[endIdx - len + 1];
   for (int j = endIdx - len + 2; j <= endIdx; j++)
      if (hi[j] > mx) mx = hi[j];
   return mx;
}

double LowestLowAt(const double &lo[], int endIdx, int len, bool &valid)
{
   valid = (endIdx >= len - 1);
   if (!valid) return 0.0;
   double mn = lo[endIdx - len + 1];
   for (int j = endIdx - len + 2; j <= endIdx; j++)
      if (lo[j] < mn) mn = lo[j];
   return mn;
}

double LinRegAt(const double &src[], int endIdx, int len, bool &valid)
{
   valid = (endIdx >= len - 1 && len >= 2);
   if (!valid) return 0.0;
   int    n = len;
   double sumX = 0, sumY = 0, sumXY = 0, sumX2 = 0;
   for (int x = 0; x < n; x++)
   {
      double y = src[endIdx - n + 1 + x];
      sumX  += x;
      sumY  += y;
      sumXY += x * y;
      sumX2 += x * x;
   }
   double denom = n * sumX2 - sumX * sumX;
   if (denom == 0.0) { valid = false; return 0.0; }
   double b = (n * sumXY - sumX * sumY) / denom;
   double a = (sumY - b * sumX) / n;
   return a + b * (n - 1);
}

bool InSession(datetime t)
{
   if (g_sessStart < 0) return false;
   MqlDateTime dt;
   TimeToStruct(t, dt);
   int m = dt.hour * 60 + dt.min;
   if (g_sessStart <= g_sessEnd) return (m >= g_sessStart && m < g_sessEnd);
   return (m >= g_sessStart || m < g_sessEnd);
}

void ParseSession()
{
   g_sessStart = -1; g_sessEnd = -1;
   string s = InpSession;
   StringReplace(s, ":", "");
   StringReplace(s, " ", "");
   int dash = StringFind(s, "-");
   if (dash < 0) return;
   string a = StringSubstr(s, 0, dash);
   string b = StringSubstr(s, dash + 1);
   if (StringLen(a) != 4 || StringLen(b) != 4) return;
   int ha = (int)StringToInteger(StringSubstr(a, 0, 2));
   int ma = (int)StringToInteger(StringSubstr(a, 2, 2));
   int hb = (int)StringToInteger(StringSubstr(b, 0, 2));
   int mb = (int)StringToInteger(StringSubstr(b, 2, 2));
   if (ha < 0 || ha > 23 || ma < 0 || ma > 59) return;
   if (hb < 0 || hb > 23 || mb < 0 || mb > 59) return;
   g_sessStart = ha * 60 + ma;
   g_sessEnd   = hb * 60 + mb;
}

//====================== EVENTOS ====================================
int OnInit()
{
   ParseSession();
   g_atr = iATR(_Symbol, _Period, InpATRPeriod);
   if (g_atr == INVALID_HANDLE) return INIT_FAILED;

   SetIndexBuffer(0, BufTrail,    INDICATOR_DATA);
   SetIndexBuffer(1, BufTrailClr, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(2, BufFMA,      INDICATOR_DATA);
   SetIndexBuffer(3, BufCMA,      INDICATOR_DATA);
   SetIndexBuffer(4, BufCMAClr,   INDICATOR_COLOR_INDEX);
   SetIndexBuffer(5, BufLRU,      INDICATOR_DATA);
   SetIndexBuffer(6, BufLRL,      INDICATOR_DATA);
   SetIndexBuffer(7, BufBuy,      INDICATOR_DATA);
   SetIndexBuffer(8, BufSell,     INDICATOR_DATA);
   SetIndexBuffer(9, BufExL,      INDICATOR_DATA);
   SetIndexBuffer(10, BufExS,     INDICATOR_DATA);

   for (int p = 0; p < 9; p++)
      PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   PlotIndexSetInteger(5, PLOT_ARROW, 233);   // buy: seta para cima
   PlotIndexSetInteger(6, PLOT_ARROW, 234);   // sell: seta para baixo
   PlotIndexSetInteger(7, PLOT_ARROW, 242);   // exit long (acima da vela)
   PlotIndexSetInteger(8, PLOT_ARROW, 241);   // exit short (abaixo da vela)

   int begin = MathMax(InpMACLength, MathMax(InpLRPeriod, InpATRPeriod)) + 5;
   for (int p = 0; p < 9; p++)
      PlotIndexSetInteger(p, PLOT_DRAW_BEGIN, begin);

   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if (g_atr != INVALID_HANDLE) IndicatorRelease(g_atr);
}

//====================== ONCALCULATE ================================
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
   if (rates_total < MathMax(InpMACLength, MathMax(InpLRPeriod, InpATRPeriod)) + 10)
      return 0;

   double atr[];
   ArraySetAsSeries(atr, false);
   if (CopyBuffer(g_atr, 0, 0, rates_total, atr) < rates_total)
      return prev_calculated;

   //--- arrays de trabalho (cronologicos)
   static double src[], stop[], lr[], fma[], ma[];
   static int    ut[];
   static bool   macUp[];
   ArrayResize(src, rates_total);  ArrayResize(stop, rates_total);
   ArrayResize(lr, rates_total);   ArrayResize(fma, rates_total);
   ArrayResize(ma, rates_total);   ArrayResize(ut, rates_total);
   ArrayResize(macUp, rates_total);

   //--- fonte (fechamento ou Heikin Ashi close)
   double haPrevOpen = 0.0, haPrevClose = 0.0;
   bool haInit = false;
   for (int i = 0; i < rates_total; i++)
   {
      double haClose = (open[i] + high[i] + low[i] + close[i]) / 4.0;
      double haOpen  = haInit ? (haPrevOpen + haPrevClose) / 2.0 : (open[i] + close[i]) / 2.0;
      haPrevOpen = haOpen; haPrevClose = haClose; haInit = true;
      src[i] = InpUseHA ? haClose : close[i];
   }

   //--- Passada 1: ATR trailing stop
   for (int i = 0; i < rates_total; i++)
   {
      double nLoss = InpKeyValue * atr[i];
      double prev  = (i == 0) ? 0.0 : stop[i - 1];
      double srcP  = (i == 0) ? 0.0 : src[i - 1];
      double s;
      if (src[i] > prev && srcP > prev)      s = MathMax(prev, src[i] - nLoss);
      else if (src[i] < prev && srcP < prev) s = MathMin(prev, src[i] + nLoss);
      else                                   s = (src[i] > prev) ? src[i] - nLoss : src[i] + nLoss;
      stop[i] = s;
   }

   //--- Passada 2: MAC + sinais + saidas + filtros
   double k = 1.0 / (double)InpMACIncr;
   double macAlpha = 0.0, macMA = 0.0, macMA2 = 0.0, macFMA = 0.0;
   bool   maValid = false, ma2Valid = false, fmaValid = false, upPrevValid = false;
   double prevUpper = 0.0, prevLower = 0.0;
   int    shortCnt = 0, longCnt = 0;
   bool   prevExL = false, prevExS = false, firedL = false, firedS = false;
   datetime lastSigT = 0;

   for (int i = 0; i < rates_total; i++)
   {
      bool upValid = false, loValid = false, smValid = false;
      double upper = HighestHighAt(high, i, InpMACLength, upValid);
      double lower = LowestLowAt(low, i, InpMACLength, loValid);

      bool crossNow = false;
      if (i >= 1 && maValid && ma2Valid)
         crossNow = (src[i] > macMA && src[i-1] <= macMA2) ||
                    (src[i] < macMA && src[i-1] >= macMA2);

      double aNew = macAlpha;
      if (crossNow)                                              aNew = 2.0 / (InpMACLength + 1);
      else if (maValid && upPrevValid && upValid &&
               src[i] > macMA && upper > prevUpper)              aNew = macAlpha + k;
      else if (maValid && upPrevValid && loValid &&
               src[i] < macMA && lower < prevLower)              aNew = macAlpha + k;

      double initMA = SmaSrcAt(src, i, InpMACLength, smValid);
      bool   maNewValid = false;
      double maNew = 0.0;
      if (smValid)
      {
         if (!maValid) { maNew = initMA; maNewValid = true; }
         else          { maNew = macMA + macAlpha * (src[i] - macMA); maNewValid = true; }
      }

      double fmaNew = 0.0;
      if (!fmaValid)                                 fmaNew = src[i];
      else if (crossNow)                             fmaNew = (src[i] + macFMA) / 2.0;
      else if (maNewValid && src[i] > maNew)         fmaNew = MathMax(src[i], macFMA) + (src[i] - macFMA) / InpMACFast;
      else                                           fmaNew = MathMin(src[i], macFMA) + (src[i] - macFMA) / InpMACFast;

      fma[i]   = fmaNew;
      ma[i]    = maNew;
      macUp[i] = (maNewValid && fmaNew > maNew);

      macMA2 = macMA;    ma2Valid = maValid;
      macMA  = maNew;    maValid  = maNewValid;
      macFMA = fmaNew;   fmaValid = true;
      prevUpper = upper; prevLower = lower; upPrevValid = true;
      macAlpha = aNew;

      //----- UT Bot
      bool strongBuy = false, strongSell = false, buyBuf = false, sellBuf = false;
      if (i >= 1)
      {
         strongBuy  = (src[i] > stop[i]) && (src[i-1] <= stop[i-1]) && (src[i] > src[i-1]);
         strongSell = (stop[i] > src[i]) && (stop[i-1] <= src[i-1]) && (src[i] < src[i-1]);
         buyBuf  = strongBuy  && (src[i] > stop[i] + InpBufferATR * atr[i]);
         sellBuf = strongSell && (src[i] < stop[i] - InpBufferATR * atr[i]);
      }
      ut[i] = buyBuf ? 1 : (sellBuf ? -1 : (i > 0 ? ut[i-1] : 0));

      //----- Saidas LinReg
      bool lrValid = false;
      double lrV = LinRegAt(src, i, InpLRPeriod, lrValid);
      lr[i] = lrV;
      double lru = lrV * (1.0 + InpExitPct / 100.0);
      double lrl = lrV * (1.0 - InpExitPct / 100.0);
      bool exitShortCond = (ut[i] == -1) && lrValid && (src[i] > lru);
      bool exitLongCond  = (ut[i] ==  1) && lrValid && (src[i] < lrl);

      shortCnt = exitShortCond ? shortCnt + 1 : 0;
      longCnt  = exitLongCond  ? longCnt  + 1 : 0;
      bool exitLong  = InpUseExits && (longCnt  >= InpExitDelay);
      bool exitShort = InpUseExits && (shortCnt >= InpExitDelay);
      bool exlOnce = exitLong  && !prevExL;
      bool exsOnce = exitShort && !prevExS;
      if (i >= 1 && ut[i] != ut[i-1]) { firedL = false; firedS = false; }
      bool exlFinal = exlOnce && !firedL;
      bool exsFinal = exsOnce && !firedS;
      if (exlFinal) firedL = true;
      if (exsFinal) firedS = true;
      prevExL = exitLong;
      prevExS = exitShort;

      //----- Filtros de tempo
      bool inSess = InpUseSession && (g_sessStart >= 0) && InSession(time[i]);
      bool cool   = InpUseCooldown && (i > 0) &&
                    ((long)(time[i] - lastSigT) < (long)InpCooldownMin * 60);
      bool disable = inSess || cool;

      bool fBuy  = buyBuf  && !disable && (!InpUseMAC || macUp[i]);
      bool fSell = sellBuf && !disable && (!InpUseMAC || !macUp[i]);
      bool fExl  = exlFinal && !disable;
      bool fExs  = exsFinal && !disable;
      if (fBuy || fSell || fExl || fExs) lastSigT = time[i];

      //----- Buffers
      int cIdx = (ut[i] == 1) ? 0 : (ut[i] == -1) ? 1 : 2;
      BufTrail[i]    = stop[i];
      BufTrailClr[i] = cIdx;
      BufFMA[i]      = fmaNew;
      BufCMA[i]      = maNewValid ? maNew : EMPTY_VALUE;
      BufCMAClr[i]   = fmaNew > maNew ? 0 : 1;
      BufLRU[i]      = lrValid ? lru : EMPTY_VALUE;
      BufLRL[i]      = lrValid ? lrl : EMPTY_VALUE;

      double off = 0.4 * atr[i];
      BufBuy[i]  = fBuy ? src[i] - off           : EMPTY_VALUE;
      BufSell[i] = fSell ? src[i] + off          : EMPTY_VALUE;
      BufExL[i]  = fExl ? src[i] + 0.8 * off     : EMPTY_VALUE;
      BufExS[i]  = fExs ? src[i] - 0.8 * off     : EMPTY_VALUE;
   }

   //--- Alerta na ultima vela FECHADA
   if (InpAlerts && rates_total >= 2)
   {
      int last = rates_total - 2;
      if (time[last] != g_lastAlertBar)
      {
         string sym = _Symbol + " " + StringSubstr(EnumToString(_Period), 7);
         if (BufBuy[last]  != EMPTY_VALUE) { g_lastAlertBar = time[last]; Alert("UT Bot BUY (", sym, ")"); }
         else if (BufSell[last] != EMPTY_VALUE) { g_lastAlertBar = time[last]; Alert("UT Bot SELL (", sym, ")"); }
         else if (BufExL[last] != EMPTY_VALUE)  { g_lastAlertBar = time[last]; Alert("UT Bot EXIT LONG (", sym, ")"); }
         else if (BufExS[last] != EMPTY_VALUE)  { g_lastAlertBar = time[last]; Alert("UT Bot EXIT SHORT (", sym, ")"); }
      }
   }

   return rates_total;
}
//+------------------------------------------------------------------+
