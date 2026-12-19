//+------------------------------------------------------------------+
//|                              INDICADOR_GRAFICO_DE_SETAS_PRO_V4.mq5 |
//|           Boneca Russa Matrioshka PRO - Fabiano Correia Monteiro |
//|   Setas de Entrada + Heiken Ashi + ATR + Forca Compra/Venda %    |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka PRO - Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "4.01"
#property description "Setas PRO V4 com Heiken Ashi, Suporte/Resistencia, ATR, Relogio Regressivo e Forca C%/V% por Candle"
#property indicator_chart_window
#property indicator_buffers 7
#property indicator_plots   3

//--- PLOT 1: CANDLES HEIKEN ASHI ------------------------------------
#property indicator_label1  "HA Open;HA High;HA Low;HA Close"
#property indicator_type1   DRAW_COLOR_CANDLES
#property indicator_color1  C'22,163,74', C'220,38,38'
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- PLOT 2: SETA COMPRA --------------------------------------------
#property indicator_label2  "Sinal Compra"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrLime
#property indicator_width2  3

//--- PLOT 3: SETA VENDA ---------------------------------------------
#property indicator_label3  "Sinal Venda"
#property indicator_type3   DRAW_ARROW
#property indicator_color3  clrRed
#property indicator_width3  3

//--- INPUTS ---------------------------------------------------------
input group "=== SINAL E HEIKEN ASHI ==="
input bool   InpMostrarHA        = true;       // Desenhar Candles Heiken Ashi
input double InpUtKey            = 3.0;        // Sensibilidade UT Bot (Key)
input int    InpUtAtr            = 1;          // Periodo ATR UT Bot
input int    InpHmaPeriodo       = 31;         // Filtro Hull MA

input group "=== FORCA COMPRA/VENDA % E ATR ==="
input bool   InpMostrarPainel    = true;       // Painel HUD no canto superior direito
input bool   InpTextoNosCandles  = true;       // Mostrar C%/V% nos ultimos candles
input int    InpQtdCandlesTexto  = 8;          // Quantidade de candles com texto %
input int    InpPeriodoATR       = 14;         // Periodo ATR para amplitude
input int    InpMediaVol         = 25;         // Media de tick volume

input group "=== SUPORTE E RESISTENCIA RAPIDO ==="
input bool   InpMostrarSR        = true;       // Linhas de Topo/Fundo recente
input int    InpSRLookback       = 120;        // Candles para buscar S/R

//--- BUFFERS --------------------------------------------------------
double BufHA_O[], BufHA_H[], BufHA_L[], BufHA_C[], BufHA_Col[];
double BufBuy[], BufSell[];

string P = "SPRO4_" + IntegerToString(ChartID()) + "_";

double WmaArr(const double &a[], const int t, const int len)
  {
   int sz = ArraySize(a);
   if(t < len - 1 || t >= sz || len <= 0) return (t >= 0 && t < sz) ? a[t] : 0.0;
   double s = 0.0, w = 0.0;
   for(int i = 0; i < len; i++)
     {
      double ww = (double)(len - i);
      s += a[t - i] * ww;
      w += ww;
     }
   return (w > 0.0) ? s / w : a[t];
  }

string TempoRestanteCandle()
  {
   datetime t0 = iTime(_Symbol, _Period, 0);
   int rest = (int)((t0 + PeriodSeconds(_Period)) - TimeCurrent());
   if(rest < 0) rest = 0;
   int h = rest / 3600, m = (rest % 3600) / 60, s = rest % 60;
   if(h > 0) return StringFormat("%02d:%02d:%02d", h, m, s);
   return StringFormat("%02d:%02d", m, s);
  }

void CalcForcaCandle(const int idx, const double &open[], const double &high[], const double &low[], const double &close[],
                     const long &vol[], double &fc, double &fv, double &relVol)
  {
   int sz = ArraySize(close);
   if(idx < 0 || idx >= sz) { fc = 50.0; fv = 50.0; relVol = 1.0; return; }

   double soma = 0.0;
   int cnt = 0;
   for(int k = idx - 1; k >= MathMax(0, idx - InpMediaVol); k--)
     {
      soma += (double)vol[k];
      cnt++;
     }
   double med = (cnt > 0) ? soma / cnt : 1.0;
   relVol = (med > 0.0) ? (double)vol[idx] / med : 1.0;

   double rng = MathMax(_Point, high[idx] - low[idx]);
   double corpo = close[idx] - open[idx];
   double pc = corpo / rng;
   double clv = ((close[idx] - low[idx]) - (high[idx] - close[idx])) / rng;

   double base = 50.0 + pc * 30.0 + clv * 20.0;
   if(relVol > 1.2)
     {
      if(pc > 0) base += MathMin(15.0, (relVol - 1.0) * 10.0);
      else if(pc < 0) base -= MathMin(15.0, (relVol - 1.0) * 10.0);
     }
   fc = MathMax(5.0, MathMin(95.0, base));
   fv = 100.0 - fc;
  }

void DesenharHUD(const int last, const datetime &time[], const double &open[], const double &high[],
                 const double &low[], const double &close[], const long &vol[], const double atrAtual)
  {
   if(last < 0 || last >= ArraySize(close)) return;
   ObjectsDeleteAll(0, P + "TXT_");

   if(InpTextoNosCandles)
     {
      int ini = MathMax(0, last - InpQtdCandlesTexto + 1);
      for(int i = ini; i <= last; i++)
        {
         double fc, fv, rv;
         CalcForcaCandle(i, open, high, low, close, vol, fc, fv, rv);
         bool domC = (fc >= fv);
         string nm = P + "TXT_" + IntegerToString(i);
         string txt = domC ? StringFormat("C%.0f%%", fc) : StringFormat("V%.0f%%", fv);
         double py = domC ? high[i] + atrAtual * 0.15 : low[i] - atrAtual * 0.15;

         ObjectCreate(0, nm, OBJ_TEXT, 0, time[i], py);
         ObjectSetString(0, nm, OBJPROP_TEXT, txt);
         ObjectSetString(0, nm, OBJPROP_FONT, "Segoe UI Bold");
         ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
         ObjectSetInteger(0, nm, OBJPROP_COLOR, domC ? clrLime : clrTomato);
         ObjectSetInteger(0, nm, OBJPROP_ANCHOR, domC ? ANCHOR_LOWER : ANCHOR_UPPER);
        }
     }

   if(InpMostrarSR && last > InpSRLookback)
     {
      double maxH = high[last], minL = low[last];
      int startSR = MathMax(0, last - InpSRLookback);
      for(int k = startSR; k <= last; k++)
        {
         if(high[k] > maxH) maxH = high[k];
         if(low[k] < minL)  minL = low[k];
        }
      string rObj = P + "RES", sObj = P + "SUP";
      if(ObjectFind(0, rObj) < 0) ObjectCreate(0, rObj, OBJ_HLINE, 0, 0, maxH);
      ObjectSetDouble(0, rObj, OBJPROP_PRICE, maxH);
      ObjectSetInteger(0, rObj, OBJPROP_COLOR, clrIndianRed);
      ObjectSetInteger(0, rObj, OBJPROP_STYLE, STYLE_DOT);

      if(ObjectFind(0, sObj) < 0) ObjectCreate(0, sObj, OBJ_HLINE, 0, 0, minL);
      ObjectSetDouble(0, sObj, OBJPROP_PRICE, minL);
      ObjectSetInteger(0, sObj, OBJPROP_COLOR, clrMediumSeaGreen);
      ObjectSetInteger(0, sObj, OBJPROP_STYLE, STYLE_DOT);
     }

   if(InpMostrarPainel)
     {
      double fc, fv, rv;
      CalcForcaCandle(last, open, high, low, close, vol, fc, fv, rv);
      string lbl = P + "HUD_INFO";
      if(ObjectFind(0, lbl) < 0) ObjectCreate(0, lbl, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, lbl, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
      ObjectSetInteger(0, lbl, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
      ObjectSetInteger(0, lbl, OBJPROP_XDISTANCE, 14);
      ObjectSetInteger(0, lbl, OBJPROP_YDISTANCE, 18);
      ObjectSetString(0, lbl, OBJPROP_FONT, "Segoe UI Bold");
      ObjectSetInteger(0, lbl, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, lbl, OBJPROP_COLOR, fc >= fv ? clrLime : clrOrangeRed);
      ObjectSetString(0, lbl, OBJPROP_TEXT,
                      StringFormat("COMPRA: %.0f%% | VENDA: %.0f%% | VOL: %.1fx | ATR: %.1f pts | FECHA: %s",
                                   fc, fv, rv, atrAtual / _Point, TempoRestanteCandle()));
     }
  }

int OnInit()
  {
   SetIndexBuffer(0, BufHA_O, INDICATOR_DATA);
   SetIndexBuffer(1, BufHA_H, INDICATOR_DATA);
   SetIndexBuffer(2, BufHA_L, INDICATOR_DATA);
   SetIndexBuffer(3, BufHA_C, INDICATOR_DATA);
   SetIndexBuffer(4, BufHA_Col, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(5, BufBuy, INDICATOR_DATA);
   SetIndexBuffer(6, BufSell, INDICATOR_DATA);

   PlotIndexSetInteger(1, PLOT_ARROW, 233); // Seta para cima
   PlotIndexSetInteger(2, PLOT_ARROW, 234); // Seta para baixo
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   if(!InpMostrarHA)
      PlotIndexSetInteger(0, PLOT_DRAW_TYPE, DRAW_NONE);

   EventSetMillisecondTimer(500);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectsDeleteAll(0, P);
   ChartRedraw();
  }

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
  {
   if(rates_total < InpHmaPeriodo + 20) return 0;

   double trail[], diff[], hma[], atr14[];
   ArrayResize(trail, rates_total);
   ArrayResize(diff, rates_total);
   ArrayResize(hma, rates_total);
   ArrayResize(atr14, rates_total);

   int half = MathMax(1, (int)MathRound(InpHmaPeriodo / 2.0));
   int sqn  = MathMax(1, (int)MathRound(MathSqrt((double)InpHmaPeriodo)));
   int atrP = MathMax(1, InpPeriodoATR);

   for(int i = 0; i < rates_total; i++)
     {
      // Heiken Ashi
      if(i == 0)
        {
         BufHA_O[i] = (open[i] + close[i]) / 2.0;
         BufHA_C[i] = (open[i] + high[i] + low[i] + close[i]) / 4.0;
        }
      else
        {
         BufHA_O[i] = (BufHA_O[i - 1] + BufHA_C[i - 1]) / 2.0;
         BufHA_C[i] = (open[i] + high[i] + low[i] + close[i]) / 4.0;
        }
      BufHA_H[i]   = MathMax(high[i], MathMax(BufHA_O[i], BufHA_C[i]));
      BufHA_L[i]   = MathMin(low[i],  MathMin(BufHA_O[i], BufHA_C[i]));
      BufHA_Col[i] = (BufHA_C[i] >= BufHA_O[i]) ? 0 : 1;

      // ATR
      double tr = (i == 0) ? (high[i] - low[i])
                  : MathMax(high[i] - low[i], MathMax(MathAbs(high[i] - close[i - 1]), MathAbs(low[i] - close[i - 1])));
      atr14[i] = (i == 0) ? tr : (atr14[i - 1] * (atrP - 1) + tr) / atrP;

      // UT Bot Trail
      double src = InpMostrarHA ? BufHA_C[i] : close[i];
      double nLoss = InpUtKey * atr14[i];
      if(i == 0) trail[i] = src - nLoss;
      else
        {
         double tp = trail[i - 1], sp = InpMostrarHA ? BufHA_C[i - 1] : close[i - 1];
         if(src > tp && sp > tp) trail[i] = MathMax(tp, src - nLoss);
         else if(src < tp && sp < tp) trail[i] = MathMin(tp, src + nLoss);
         else if(src > tp) trail[i] = src - nLoss;
         else trail[i] = src + nLoss;
        }

      diff[i] = 2.0 * WmaArr(close, i, half) - WmaArr(close, i, InpHmaPeriodo);
     }

   for(int i = 0; i < rates_total; i++)
     {
      hma[i] = WmaArr(diff, i, sqn);
      BufBuy[i]  = EMPTY_VALUE;
      BufSell[i] = EMPTY_VALUE;

      if(i > 1)
        {
         double s0 = InpMostrarHA ? BufHA_C[i] : close[i];
         double s1 = InpMostrarHA ? BufHA_C[i - 1] : close[i - 1];
         bool hmaUp = (hma[i] > hma[i - 1]);

         if(s1 < trail[i - 1] && s0 > trail[i] && hmaUp)
            BufBuy[i] = low[i] - atr14[i] * 0.35;
         else if(s1 > trail[i - 1] && s0 < trail[i] && !hmaUp)
            BufSell[i] = high[i] + atr14[i] * 0.35;
        }
     }

   int last = rates_total - 1;
   DesenharHUD(last, time, open, high, low, close, tick_volume, atr14[last]);
   return rates_total;
  }

void OnTimer()
  {
   ChartRedraw();
  }
//+------------------------------------------------------------------+