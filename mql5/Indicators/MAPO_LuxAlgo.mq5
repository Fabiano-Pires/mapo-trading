//+------------------------------------------------------------------+
//|                                                 MAPO_LuxAlgo.mq5 |
//|   Conversao MQL5 do Pine Script v5:                              |
//|   "Moving Averages Proximity Oscillator [LuxAlgo]" (MAPO)        |
//|   Original: (c) LuxAlgo - CC BY-NC-SA 4.0                        |
//|   Esta conversao NAO e oficial e reproduz a mesma matematica.    |
//+------------------------------------------------------------------+
//  FUNCIONA EM QUALQUER SIMBOLO E EM QUALQUER TIMEFRAME.
//  Nao ha nada fixo no codigo: o indicador le o simbolo/periodo do
//  grafico onde for anexado, e o preco de origem e um input.
//
//  BUFFERS EXPOSTOS (para o EA ler via iCustom / CopyBuffer):
//     buffer 0 = base do histograma (nivel de referencia, constante)
//     buffer 1 = "Price Above MA's"  (histograma normalizado/absoluto)
//     buffer 2 = indice de cor do histograma
//     buffer 3 = "Proximity Index"   (linha)
//  O EA deve usar os buffers 1 e 3.
//
//  ORDEM DOS INPUTS (para iCustom):
//     1 InpMinLength
//     2 InpMaxLength
//     3 InpSmooth
//     4 InpNormalized
//     5 InpSource
//     6 InpColorUp
//     7 InpColorDown
//     8 InpColorLen
//+------------------------------------------------------------------+
#property copyright "Conversao MQL5 nao oficial - original (c) LuxAlgo, CC BY-NC-SA 4.0"
#property version   "1.00"
#property description "MAPO [LuxAlgo] - oscilador de proximidade de medias moveis"
#property description "Funciona em qualquer simbolo e qualquer timeframe."
#property description "EA: buffer 1 = Price Above MA's | buffer 3 = Proximity Index"
#property indicator_separate_window
#property indicator_buffers 6
#property indicator_plots   2

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input int                InpMinLength  = 5;            // (5)Minimum Length
input int                InpMaxLength  = 100;           //(100) Maximum Length
input int                InpSmooth     = 3;             //(3) Smoothing (SMA)
input bool               InpNormalized = true;          // Normalized (0..100)
input ENUM_APPLIED_PRICE InpSource     = PRICE_CLOSE;   // Applied Price
input color              InpColorUp    = clrTeal;       // Cor: histograma acima do nivel
input color              InpColorDown  = clrRed;        // Cor: histograma abaixo do nivel
input color              InpColorLen   = clrDodgerBlue; // Cor: Proximity Index

//+------------------------------------------------------------------+
//| Buffers                                                          |
//+------------------------------------------------------------------+
double BufBase[];      // base do histograma (nivel)
double BufPer[];       // histograma "Price Above MA's"
double BufPerColor[];  // indice de cor do histograma
double BufLen[];       // linha "Proximity Index"
double BufRawPer[];    // calculo: per antes da suavizacao
double BufRawLen[];    // calculo: len antes da suavizacao

//+------------------------------------------------------------------+
//| Cache do preco de origem (indice 0 = barra mais antiga)          |
//+------------------------------------------------------------------+
double   g_src[];
int      g_srcBars      = 0;
datetime g_srcFirstTime = 0;

//+------------------------------------------------------------------+
//| Niveis do Pine: lvl (centro), ob (sobrecompra), os (sobrevenda)  |
//+------------------------------------------------------------------+
void CalcLevels(double &lvl, double &ob, double &os)
{
   if(InpNormalized)
   {
      lvl = 50.0;
      ob  = 80.0;
      os  = 20.0;
   }
   else
   {
      lvl = (InpMaxLength + InpMinLength + 1) / 2.0;
      ob  = 0.8 * InpMaxLength + 0.2 * InpMinLength;
      os  = 0.8 * InpMinLength + 0.2 * InpMaxLength;
   }
}

//+------------------------------------------------------------------+
//| Nivel central (histbase do Pine)                                 |
//+------------------------------------------------------------------+
double BaseLevel()
{
   if(InpNormalized)
      return(50.0);
   return((InpMaxLength + InpMinLength + 1) / 2.0);
}

//+------------------------------------------------------------------+
//| Preco de origem por indice                                       |
//+------------------------------------------------------------------+
double SourcePrice(const int i,
                   const double &open[],
                   const double &high[],
                   const double &low[],
                   const double &close[])
{
   switch(InpSource)
   {
      case PRICE_OPEN:     return(open[i]);
      case PRICE_HIGH:     return(high[i]);
      case PRICE_LOW:      return(low[i]);
      case PRICE_MEDIAN:   return((high[i] + low[i]) / 2.0);
      case PRICE_TYPICAL:  return((high[i] + low[i] + close[i]) / 3.0);
      case PRICE_WEIGHTED: return((high[i] + low[i] + 2.0 * close[i]) / 4.0);
      case PRICE_CLOSE:
      default:             return(close[i]);
   }
}

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpMinLength < 1 || InpMaxLength < InpMinLength || InpSmooth < 1)
   {
      Print("MAPO: parametros invalidos. Requer MinLength >= 1, ",
            "MaxLength >= MinLength e Smooth >= 1.");
      return(INIT_PARAMETERS_INCORRECT);
   }

   //--- buffers
   SetIndexBuffer(0, BufBase,     INDICATOR_DATA);
   SetIndexBuffer(1, BufPer,      INDICATOR_DATA);
   SetIndexBuffer(2, BufPerColor, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(3, BufLen,      INDICATOR_DATA);
   SetIndexBuffer(4, BufRawPer,   INDICATOR_CALCULATIONS);
   SetIndexBuffer(5, BufRawLen,   INDICATOR_CALCULATIONS);

   //--- plot 0: histograma colorido entre dois buffers (base -> valor)
   PlotIndexSetInteger(0, PLOT_DRAW_TYPE, DRAW_COLOR_HISTOGRAM2);
   PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 2);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, InpColorDown);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpColorUp);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, 1);
   PlotIndexSetString(0, PLOT_LABEL, "Price Above MA's");
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   //--- plot 1: linha do Proximity Index
   PlotIndexSetInteger(1, PLOT_DRAW_TYPE, DRAW_LINE);
   PlotIndexSetInteger(1, PLOT_LINE_COLOR, InpColorLen);
   PlotIndexSetInteger(1, PLOT_LINE_WIDTH, 2);
   PlotIndexSetString(1, PLOT_LABEL, "Proximity Index");
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   //--- niveis horizontais (os / lvl / ob)
   double lvl, ob, os;
   CalcLevels(lvl, ob, os);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAPO [LuxAlgo]");
   IndicatorSetInteger(INDICATOR_DIGITS, 2);
   IndicatorSetInteger(INDICATOR_LEVELS, 3);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 0, os);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 1, lvl);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 2, ob);

   //--- estado
   g_srcBars      = 0;
   g_srcFirstTime = 0;

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| OnDeinit                                                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   ArrayFree(g_src);
   g_srcBars      = 0;
   g_srcFirstTime = 0;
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
   //--- historico insuficiente: o algoritmo precisa de "max" barras
   if(rates_total <= InpMaxLength)
      return(0);

   //--- 1) Cache do preco de origem, com deteccao de recarga de historico
   const bool full = (prev_calculated <= 0) ||
                     (rates_total < g_srcBars) ||
                     (g_srcBars > 0 && time[0] != g_srcFirstTime);

   if(ArraySize(g_src) != rates_total)
      ArrayResize(g_src, rates_total);

   const int srcStart = full ? 0 : ((g_srcBars - 1 > 0) ? g_srcBars - 1 : 0);
   for(int i = srcStart; i < rates_total; i++)
      g_src[i] = SourcePrice(i, open, high, low, close);

   g_srcBars      = rates_total;
   g_srcFirstTime = time[0];

   //--- 2) Barra inicial a recalcular
   const int start = full ? 0 : ((prev_calculated - 1 > 0) ? prev_calculated - 1 : 0);

   const double lvl    = BaseLevel();
   const double span   = (double)(InpMaxLength - InpMinLength + 1);
   const int    firstS = InpMaxLength + InpSmooth - 1;

   //--- 3) Laco principal
   for(int t = start; t < rates_total; t++)
   {
      //--- barras sem janela completa -> valor vazio (equivale ao "na" do Pine)
      if(t < InpMaxLength)
      {
         BufBase[t]     = EMPTY_VALUE;
         BufPer[t]      = EMPTY_VALUE;
         BufPerColor[t] = 0.0;
         BufLen[t]      = EMPTY_VALUE;
         BufRawPer[t]   = EMPTY_VALUE;
         BufRawLen[t]   = EMPTY_VALUE;
         continue;
      }

      const double src = g_src[t];

      //--- soma corrente das ultimas i barras (S_i)
      double sum = 0.0;
      for(int k = 1; k <= InpMinLength; k++)
         sum += g_src[t - k + 1];

      //--- Pine: max_min inicial = |src - SMA(min)|
      double maxMin = MathAbs(src - sum / InpMinLength);
      double lenVal = 0.0;
      double perVal = 0.0;

      for(int i = InpMinLength; i <= InpMaxLength; i++)
      {
         if(i > InpMinLength)
            sum += g_src[t - i + 1];   // S_i = S_(i-1) + src[t-i+1]

         const double ma = sum / i;

         if(src > ma)
            perVal += 1.0;

         const double ae = MathAbs(src - ma);
         if(ae <= maxMin)   // Pine: max_min := min(ae, max_min); len := ae == max_min ? i : len
         {
            maxMin = ae;
            lenVal = i;
         }
      }

      BufRawPer[t] = perVal;
      BufRawLen[t] = lenVal;

      //--- suavizacao SMA (ta.sma do Pine) ainda sem janela suficiente
      if(t < firstS)
      {
         BufBase[t]     = EMPTY_VALUE;
         BufPer[t]      = EMPTY_VALUE;
         BufPerColor[t] = 0.0;
         BufLen[t]      = EMPTY_VALUE;
         continue;
      }

      double smPer = 0.0;
      double smLen = 0.0;
      for(int k = 0; k < InpSmooth; k++)
      {
         smPer += BufRawPer[t - k];
         smLen += BufRawLen[t - k];
      }
      smPer /= InpSmooth;
      smLen /= InpSmooth;

      //--- normalizacao (feita depois da suavizacao, como no Pine)
      double per = smPer;
      double len = smLen;

      if(InpNormalized)
      {
         len = (len - InpMinLength) / span * 100.0;
         per = per / span * 100.0;
      }
      else
      {
         per = per + InpMinLength;
      }

      BufBase[t]     = lvl;
      BufPer[t]      = per;
      BufPerColor[t] = (per > lvl) ? 1.0 : 0.0;
      BufLen[t]      = len;
   }

   return(rates_total);
}
//+------------------------------------------------------------------+
