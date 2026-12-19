//+------------------------------------------------------------------+
//|                                            MICRO_10S_PRO_3MA.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                                            MICRO_10S_PRO_3MA.mq5 |
//|           Boneca Russa Matrioshka PRO - Fabiano Correia Monteiro |
//|   Grafico Exclusivo de Candles de 10s (no M1) + 3 Medias Moveis  |
//|   + Heiken Ashi + Setas UT Bot + Timer + Forca % + ATR + Volume  |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka PRO - Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "1.00"
#property description "Indicador exclusivo para candles de 10 segundos no M1 com 3 Medias Moveis, Heiken Ashi, Setas UT Bot, Timer e Forca %."
#property indicator_chart_window
#property indicator_plots 0

#include <Canvas\Canvas.mqh>

enum ENUM_MA_TIPO { MA_SMA = 0, MA_EMA = 1, MA_RMA = 2, MA_WMA = 3 };

//--- INPUTS PRINCIPAIS ----------------------------------------------
input group "=== CANDLES DE 10 SEGUNDOS ==="
input int          InpSegundosCandle   = 10;          // Duracao de cada candle (segundos)
input int          InpQtdCandles10s    = 65;          // Quantidade de candles de 10s na tela
input bool         InpUsarHeikenAshi   = true;        // Mostrar candles em Heiken Ashi
input bool         InpMostrarContorno  = true;        // Borda/contorno nos candles
input color        InpCorFundo         = C'10,12,18'; // Cor do fundo do grafico 10s
input color        InpCorAlta          = C'22,163,74';
input color        InpCorBaixa         = C'220,38,38';

input group "=== 3 MEDIAS MOVEIS (EXCLUSIVAS DO 10S) ==="
input bool         InpMA1_Ativa        = true;
input ENUM_MA_TIPO InpMA1_Tipo         = MA_EMA;
input int          InpMA1_Periodo      = 9;
input color        InpMA1_Cor          = clrCyan;
input int          InpMA1_Largura      = 2;

input bool         InpMA2_Ativa        = true;
input ENUM_MA_TIPO InpMA2_Tipo         = MA_EMA;
input int          InpMA2_Periodo      = 21;
input color        InpMA2_Cor          = clrGold;
input int          InpMA2_Largura      = 2;

input bool         InpMA3_Ativa        = true;
input ENUM_MA_TIPO InpMA3_Tipo         = MA_RMA;
input int          InpMA3_Periodo      = 50;
input color        InpMA3_Cor          = clrMagenta;
input int          InpMA3_Largura      = 2;

input group "=== UT BOT SETAS + ATR + FORCA % + TIMER ==="
input bool         InpMostrarSetasUT   = true;
input double       InpUtKey            = 2.5;
input int          InpUtAtr            = 10;
input bool         InpMostrarSR        = true;
input bool         InpTextoForcaCandle = true;
input int          InpQtdTextoForca    = 6;
input int          InpTamanhoFonteHUD  = 11;          // Tamanho inicial da fonte do HUD

//--- ESTADO ---------------------------------------------------------
CCanvas  Cv10;
string   P = "M10S_" + IntegerToString(ChartID()) + "_";
bool     g_CvOk = false;
int      g_W = 0, g_H = 0;
int      g_FontHUD = 11;
bool     g_HA = true, g_Contorno = true, g_Setas = true;
double   g_ZoomY = 1.0;

struct Bar10
  {
   datetime time;
   double   open, high, low, close;
   long     vol;
  };

void CalcMA_Array(const double &src[], const int n, const int periodo, const ENUM_MA_TIPO tipo, double &out[])
  {
   ArrayResize(out, n);
   if(n <= 0 || periodo <= 0) return;
   double alpha = (tipo == MA_RMA) ? (1.0 / periodo) : (2.0 / (periodo + 1.0));
   for(int i = 0; i < n; i++)
     {
      if(tipo == MA_SMA)
        {
         int ini = MathMax(0, i - periodo + 1);
         double s = 0;
         for(int k = ini; k <= i; k++) s += src[k];
         out[i] = s / (i - ini + 1);
        }
      else if(tipo == MA_WMA)
        {
         int ini = MathMax(0, i - periodo + 1);
         double s = 0, w = 0;
         for(int k = ini; k <= i; k++) { double ww = (k - ini + 1); s += src[k] * ww; w += ww; }
         out[i] = (w > 0) ? s / w : src[i];
        }
      else
        {
         out[i] = (i == 0) ? src[0] : (src[i] * alpha + out[i - 1] * (1.0 - alpha));
        }
     }
  }

int ColetarBars10s(const int maxBars, Bar10 &bars[])
  {
   ArrayResize(bars, 0);
   int sec = MathMax(2, InpSegundosCandle);
   datetime now = TimeCurrent();
   datetime from = now - (datetime)(sec * (maxBars + 25));
   MqlTick ticks[];
   int total = CopyTicksRange(_Symbol, ticks, COPY_TICKS_INFO, (ulong)from * 1000, (ulong)(now + 2) * 1000);
   if(total <= 0 || ArraySize(ticks) < total) return 0;

   int idx = 0;
   while(idx < total)
     {
      long bucket = ((long)ticks[idx].time / sec) * sec;
      double o = ticks[idx].bid; if(o <= 0) o = ticks[idx].last;
      double h = o, l = o, c = o;
      long tv = 0;
      while(idx < total && ((long)ticks[idx].time / sec) * sec == bucket)
        {
         double pr = ticks[idx].bid; if(pr <= 0) pr = ticks[idx].last;
         if(pr > 0)
           {
            if(o <= 0) { o = h = l = c = pr; }
            if(pr > h) h = pr;
            if(pr < l) l = pr;
            c = pr; tv++;
           }
         idx++;
        }
      if(o > 0)
        {
         int k = ArraySize(bars);
         ArrayResize(bars, k + 1);
         bars[k].time = (datetime)bucket; bars[k].open = o; bars[k].high = h;
         bars[k].low = l; bars[k].close = c; bars[k].vol = tv;
        }
     }
   int n = ArraySize(bars);
   if(n > maxBars)
     {
      Bar10 trim[]; ArrayResize(trim, maxBars);
      for(int i = 0; i < maxBars; i++) trim[i] = bars[n - maxBars + i];
      ArrayCopy(bars, trim);
      return maxBars;
     }
   return n;
  }

int PrecoY(double p, double pMax, double pMin, int topY, int botY)
  {
   if(pMax <= pMin) return (topY + botY) / 2;
   int y = topY + (int)MathRound(((pMax - p) / (pMax - pMin)) * (botY - topY));
   return MathMax(topY, MathMin(botY, y));
  }

void AddBtn(string nm, int x, int y, int w, string txt, color bg)
  {
   string o = P + nm;
   if(ObjectFind(0, o) < 0) ObjectCreate(0, o, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, o, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, o, OBJPROP_YSIZE, 20);
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetString(0, o, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, o, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, o, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, o, OBJPROP_ZORDER, 100);
  }

void CriarBotoes()
  {
   int x = 8, y = 6;
   AddBtn("HA",   x, y, 62, g_HA ? "HA: ON" : "HA: OFF", g_HA ? C'130,60,160' : C'60,65,75'); x += 65;
   AddBtn("CONT", x, y, 76, g_Contorno ? "BORDA: ON" : "BORDA: OFF", g_Contorno ? C'25,115,60' : C'60,65,75'); x += 79;
   AddBtn("SET",  x, y, 68, g_Setas ? "SETAS: ON" : "SETAS: OFF", g_Setas ? C'25,115,60' : C'60,65,75'); x += 71;
   AddBtn("FM",   x, y, 28, "F-", C'45,50,60'); x += 31;
   AddBtn("FP",   x, y, 28, "F+", C'45,50,60'); x += 31;
   AddBtn("YM",   x, y, 28, "Y-", C'45,50,60'); x += 31;
   AddBtn("YP",   x, y, 28, "Y+", C'45,50,60');
  }

void Desenhar()
  {
   g_W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   g_H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(g_W <= 50 || g_H <= 50) return;

   string cnm = P + "Canvas";
   if(!g_CvOk)
     {
      if(!Cv10.CreateBitmapLabel(cnm, 0, 0, g_W, g_H, COLOR_FORMAT_ARGB_NORMALIZE)) return;
      g_CvOk = true;
      ObjectSetInteger(0, cnm, OBJPROP_ZORDER, 0);
      ObjectSetInteger(0, cnm, OBJPROP_SELECTABLE, false);
     }
   else Cv10.Resize(g_W, g_H);

   Cv10.Erase(ColorToARGB(InpCorFundo, 255));

   Bar10 bars[];
   int n = ColetarBars10s(InpQtdCandles10s + 60, bars);
   if(n < 10)
     {
      Cv10.FontSet("Segoe UI", g_FontHUD, FW_BOLD);
      Cv10.TextOut(14, 42, "Aguardando ticks para formar candles de " + IntegerToString(InpSegundosCandle) + "s...", ColorToARGB(clrGold, 255));
      Cv10.Update();
      return;
     }

   // Prepara series (Normal ou Heiken Ashi)
   double o[], h[], l[], c[], atr[], trail[];
   ArrayResize(o, n); ArrayResize(h, n); ArrayResize(l, n); ArrayResize(c, n);
   ArrayResize(atr, n); ArrayResize(trail, n);

   for(int i = 0; i < n; i++)
     {
      if(g_HA)
        {
         c[i] = (bars[i].open + bars[i].high + bars[i].low + bars[i].close) / 4.0;
         o[i] = (i == 0) ? (bars[0].open + bars[0].close) / 2.0 : (o[i - 1] + c[i - 1]) / 2.0;
         h[i] = MathMax(bars[i].high, MathMax(o[i], c[i]));
         l[i] = MathMin(bars[i].low,  MathMin(o[i], c[i]));
        }
      else { o[i] = bars[i].open; h[i] = bars[i].high; l[i] = bars[i].low; c[i] = bars[i].close; }

      double tr = (i == 0) ? (bars[0].high - bars[0].low)
                  : MathMax(bars[i].high - bars[i].low, MathMax(MathAbs(bars[i].high - bars[i - 1].close), MathAbs(bars[i].low - bars[i - 1].close)));
      atr[i] = (i == 0) ? tr : (atr[i - 1] * (InpUtAtr - 1) + tr) / InpUtAtr;

      double nLoss = InpUtKey * atr[i];
      if(i == 0) trail[i] = c[0] - nLoss;
      else
        {
         if(c[i] > trail[i - 1] && c[i - 1] > trail[i - 1]) trail[i] = MathMax(trail[i - 1], c[i] - nLoss);
         else if(c[i] < trail[i - 1] && c[i - 1] < trail[i - 1]) trail[i] = MathMin(trail[i - 1], c[i] + nLoss);
         else if(c[i] > trail[i - 1]) trail[i] = c[i] - nLoss;
         else trail[i] = c[i] + nLoss;
        }
     }

   // Calcula as 3 Medias Moveis EXCLUSIVAS dos candles de 10 segundos
   double ma1[], ma2[], ma3[];
   CalcMA_Array(c, n, InpMA1_Periodo, InpMA1_Tipo, ma1);
   CalcMA_Array(c, n, InpMA2_Periodo, InpMA2_Tipo, ma2);
   CalcMA_Array(c, n, InpMA3_Periodo, InpMA3_Tipo, ma3);

   int showN = MathMin(n, InpQtdCandles10s);
   int startIdx = n - showN;

   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = startIdx; i < n; i++)
     {
      if(h[i] > pMax) pMax = h[i];
      if(l[i] < pMin) pMin = l[i];
     }
   double mg = (pMax - pMin) * 0.12; if(mg <= 0) mg = _Point * 10;
   pMax += mg; pMin -= mg;
   if(MathAbs(g_ZoomY - 1.0) > 0.01)
     {
      double mid = c[n - 1], half = (pMax - pMin) / 2.0 / g_ZoomY;
      pMax = mid + half; pMin = mid - half;
     }

   int topY = 34 + g_FontHUD + 10;
   int botY = g_H - 24;
   int padL = 10, padR = 62;
   int plotW = MathMax(40, g_W - padL - padR);
   double stepX = (double)plotW / (double)showN;
   int cw = MathMax(3, (int)MathFloor(stepX * 0.72));

   // Suporte e Resistencia recente no 10s
   if(InpMostrarSR)
     {
      int yRes = PrecoY(pMax - mg, pMax, pMin, topY, botY);
      int ySup = PrecoY(pMin + mg, pMax, pMin, topY, botY);
      Cv10.LineHorizontal(padL, g_W - padR, yRes, ColorToARGB(clrIndianRed, 150));
      Cv10.LineHorizontal(padL, g_W - padR, ySup, ColorToARGB(clrMediumSeaGreen, 150));
     }

   // Desenha Candles de 10s + 3 Medias + Setas + Forca %
   int prevX = -1, py1 = -1, py2 = -1, py3 = -1;
   for(int k = 0; k < showN; k++)
     {
      int i = startIdx + k;
      int cx = padL + (int)MathRound((k + 0.5) * stepX);
      int x1 = cx - cw / 2, x2 = cx + cw / 2;

      bool alta = (c[i] >= o[i]);
      color col = alta ? InpCorAlta : InpCorBaixa;
      int yO = PrecoY(o[i], pMax, pMin, topY, botY), yC = PrecoY(c[i], pMax, pMin, topY, botY);
      int yH = PrecoY(h[i], pMax, pMin, topY, botY), yL = PrecoY(l[i], pMax, pMin, topY, botY);
      int yT = MathMin(yO, yC), yB = MathMax(yO, yC);
      if(yB - yT < 2) yB = yT + 2;

      Cv10.LineVertical(cx, yH, yL, ColorToARGB(col, 255));
      Cv10.FillRectangle(x1, yT, x2, yB, ColorToARGB(col, 240));
      if(g_Contorno)
         Cv10.Rectangle(x1, yT, x2, yB, ColorToARGB(clrWhite, 140));

      // 3 Medias Moveis
      int cy1 = PrecoY(ma1[i], pMax, pMin, topY, botY);
      int cy2 = PrecoY(ma2[i], pMax, pMin, topY, botY);
      int cy3 = PrecoY(ma3[i], pMax, pMin, topY, botY);
      if(prevX >= 0)
        {
         if(InpMA1_Ativa) for(int w = 0; w < InpMA1_Largura; w++) Cv10.Line(prevX, py1 + w, cx, cy1 + w, ColorToARGB(InpMA1_Cor, 245));
         if(InpMA2_Ativa) for(int w = 0; w < InpMA2_Largura; w++) Cv10.Line(prevX, py2 + w, cx, cy2 + w, ColorToARGB(InpMA2_Cor, 245));
         if(InpMA3_Ativa) for(int w = 0; w < InpMA3_Largura; w++) Cv10.Line(prevX, py3 + w, cx, cy3 + w, ColorToARGB(InpMA3_Cor, 245));
        }
      prevX = cx; py1 = cy1; py2 = cy2; py3 = cy3;

      // Setas UT Bot
      if(g_Setas && i > 0)
        {
         bool buy = (c[i - 1] < trail[i - 1] && c[i] > trail[i]);
         bool sell = (c[i - 1] > trail[i - 1] && c[i] < trail[i]);
         if(buy || sell)
           {
            Cv10.FontSet("Segoe UI", MathMax(10, g_FontHUD + 1), FW_BOLD);
            Cv10.TextOut(cx - 5, buy ? yL + 4 : yH - 18, buy ? "▲" : "▼", ColorToARGB(buy ? clrLime : clrRed, 255));
           }
        }

      // % Forca nos ultimos candles
      if(InpTextoForcaCandle && (n - 1 - i) < InpQtdTextoForca)
        {
         double rng = MathMax(_Point, bars[i].high - bars[i].low);
         double fc = MathMax(5.0, MathMin(95.0, 50.0 + ((bars[i].close - bars[i].open) / rng) * 45.0));
         double fv = 100.0 - fc;
         bool domC = (fc >= fv);
         Cv10.FontSet("Segoe UI", MathMax(8, g_FontHUD - 2), FW_BOLD);
         Cv10.TextOut(cx - 10, domC ? yT - 15 : yB + 3, domC ? StringFormat("C%.0f%%", fc) : StringFormat("V%.0f%%", fv),
                      ColorToARGB(domC ? clrLime : clrTomato, 255));
        }
     }

   // Calculo de Forca Atual, Volume e Timer Regressivo do Candle de 10s
   int last = n - 1;
   double rngL = MathMax(_Point, bars[last].high - bars[last].low);
   double fcNow = MathMax(5.0, MathMin(95.0, 50.0 + ((bars[last].close - bars[last].open) / rngL) * 45.0));
   double fvNow = 100.0 - fcNow;
   int sec = MathMax(2, InpSegundosCandle);
   int rest10 = sec - (int)(TimeCurrent() % sec);

   // HUD Superior (Fonte ajustavel por F- e F+)
   Cv10.FontSet("Segoe UI", g_FontHUD, FW_BOLD);
   string hud = StringFormat("10s MICRO | COMPRA: %.0f%% | VENDA: %.0f%% | VOL: %d | ATR: %.1f | FECHA: 00:%02d",
                             fcNow, fvNow, (int)bars[last].vol, atr[last] / _Point, rest10);
   Cv10.TextOut(10, 30, hud, ColorToARGB(fcNow >= fvNow ? clrLime : clrTomato, 255));

   // Legenda das 3 Medias no rodape
   Cv10.FontSet("Segoe UI", MathMax(8, g_FontHUD - 1), FW_BOLD);
   int lx = 10, ly = g_H - 18;
   if(InpMA1_Ativa) { string t1 = StringFormat("MA1(%d)  ", InpMA1_Periodo); Cv10.TextOut(lx, ly, t1, ColorToARGB(InpMA1_Cor, 255)); lx += Cv10.TextWidth(t1); }
   if(InpMA2_Ativa) { string t2 = StringFormat("MA2(%d)  ", InpMA2_Periodo); Cv10.TextOut(lx, ly, t2, ColorToARGB(InpMA2_Cor, 255)); lx += Cv10.TextWidth(t2); }
   if(InpMA3_Ativa) { string t3 = StringFormat("MA3(%d)  ", InpMA3_Periodo); Cv10.TextOut(lx, ly, t3, ColorToARGB(InpMA3_Cor, 255)); }

   // Preco Atual na regua direita
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   int yBid = PrecoY(bid, pMax, pMin, topY, botY);
   Cv10.LineHorizontal(padL, g_W - padR, yBid, ColorToARGB(clrWhite, 140));
   Cv10.FillRectangle(g_W - padR, yBid - 9, g_W - 2, yBid + 9, ColorToARGB(C'0,120,200', 255));
   Cv10.FontSet("Segoe UI", 8, FW_BOLD);
   Cv10.TextOut(g_W - padR + 3, yBid - 6, DoubleToString(bid, _Digits), ColorToARGB(clrWhite, 255));

   Cv10.Update();
  }

int OnInit()
  {
   g_FontHUD  = InpTamanhoFonteHUD;
   g_HA       = InpUsarHeikenAshi;
   g_Contorno = InpMostrarContorno;
   g_Setas    = InpMostrarSetasUT;

   // Oculta os candles padrao de M1 para deixar APENAS os candles de 10 segundos na tela
   ChartSetInteger(0, CHART_MODE, CHART_LINE);
   ChartSetInteger(0, CHART_COLOR_CHART_LINE, clrNONE);
   ChartSetInteger(0, CHART_SHOW_GRID, false);

   CriarBotoes();
   Desenhar();
   EventSetMillisecondTimer(250);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   Cv10.Destroy();
   ObjectsDeleteAll(0, P);
   ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
   ChartRedraw();
  }

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
  {
   Desenhar();
   return rates_total;
  }

void OnTimer() { Desenhar(); }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE) { CriarBotoes(); Desenhar(); }
   else if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(StringFind(sparam, P) != 0) return;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      string b = StringSubstr(sparam, StringLen(P));
      if(b == "HA") g_HA = !g_HA;
      else if(b == "CONT") g_Contorno = !g_Contorno;
      else if(b == "SET") g_Setas = !g_Setas;
      else if(b == "FP") g_FontHUD = MathMin(22, g_FontHUD + 1);
      else if(b == "FM") g_FontHUD = MathMax(7, g_FontHUD - 1);
      else if(b == "YP") g_ZoomY = MathMin(15.0, g_ZoomY * 1.25);
      else if(b == "YM") g_ZoomY = MathMax(0.4, g_ZoomY / 1.25);
      CriarBotoes();
      Desenhar();
     }
  }
//+------------------------------------------------------------------+