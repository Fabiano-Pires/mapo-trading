//+------------------------------------------------------------------+
//|                                              Microscopio_10s.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                                             Microscopio_10s.mq5  |
//|                                    Copyright 2026, Fabiano Pires |
//|  Painel de micro-candles construidos por ticks (mesma fonte do EA)|
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Fabiano Pires"
#property version   "1.10"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

#include <Canvas\Canvas.mqh>
#include <Impulso10s.mqh>

input string InpSymbol      = "";              // Simbolo (vazio = simbolo do grafico)
input int    InpSeconds     = 10;              // Tamanho do candle (segundos)
input int    InpBars        = 40;              // Quantidade de candles no painel
input int    InpBarWidth    = 8;               // Largura de cada candle (pixels)
input int    InpPanelHeight = 200;             // Altura do painel (pixels)
input int    InpPanelX      = 370;             // Posicao X do painel
input int    InpPanelY      = 25;              // Posicao Y do painel
input bool   InpShowVolume  = true;            // Mostrar volume de ticks
input int    InpRefreshMs   = 250;             // Atualizacao (ms)
input color  InpBgColor     = C'18,22,29';     // Fundo
input color  InpUpColor     = C'40,200,120';   // Alta
input color  InpDownColor   = C'220,80,80';    // Baixa

CCanvas  canvas;
string   PFX      = "MSC10S_";
string   g_sym    = "";
int      g_width  = 0;
int      g_height = 0;

MqlRates        g_bars[];
int             g_count = 0;
Impulso10sData  g_imp;
uint            g_lastRefresh = 0;
bool            g_warnedTicks = false;

//+------------------------------------------------------------------+
int OnInit()
{
   if(InpSeconds < 1 || InpBars < 5 || InpBarWidth < 2) return(INIT_PARAMETERS_INCORRECT);

   g_sym = InpSymbol;
   if(g_sym == "") g_sym = _Symbol;

   if(!SymbolSelect(g_sym, true))
   {
      PrintFormat("Simbolo indisponivel: %s", g_sym);
      return(INIT_PARAMETERS_INCORRECT);
   }

   g_width  = 16 + InpBars * InpBarWidth;
   g_height = MathMax(140, InpPanelHeight);

   if(!canvas.CreateBitmapLabel(0, PFX + "Canvas", InpPanelX, InpPanelY,
                                g_width, g_height, COLOR_FORMAT_ARGB_NORMALIZE))
   {
      Print("ERRO: nao foi possivel criar o canvas do painel.");
      return(INIT_FAILED);
   }

   Refresh(true);

   if(!EventSetMillisecondTimer(InpRefreshMs))
      Print("Aviso: timer indisponivel; o painel so atualiza quando chega tick.");

   PrintFormat("MICROSCOPIO OK | %s | %ds x %d candles | min ticks=%d",
               g_sym, InpSeconds, InpBars, Imp10_MinTicks(InpSeconds));
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   canvas.Destroy();
}

//+------------------------------------------------------------------+
void OnTimer()
{
   Refresh(false);
}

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
   Refresh(false);
   return(rates_total);
}

//+------------------------------------------------------------------+
void Refresh(const bool force)
{
   uint now = GetTickCount();
   if(!force && now - g_lastRefresh < (uint)InpRefreshMs) return;
   g_lastRefresh = now;

   g_count = Imp10_BuildBars(g_sym, InpSeconds, InpBars, g_bars);

   if(!Imp10_Read(g_sym, InpSeconds, g_imp) && !g_warnedTicks)
   {
      PrintFormat("Sem ticks para %s (erro %d). Verifique o historico de ticks do simbolo.",
                  g_sym, GetLastError());
      g_warnedTicks = true;
   }

   Draw();
}

//+------------------------------------------------------------------+
int PriceToY(double price, double lo, double range, int bottom, int h)
{
   if(range <= 0.0 || h <= 0) return(bottom);
   int y = bottom - (int)MathRound((price - lo) / range * (double)h);
   if(y < bottom - h) y = bottom - h;
   if(y > bottom)     y = bottom;
   return(y);
}

//+------------------------------------------------------------------+
void Draw()
{
   canvas.Erase(ColorToARGB(InpBgColor, 255));

   int digits = (int)SymbolInfoInteger(g_sym, SYMBOL_DIGITS);

   canvas.FontSet("Arial", 8, FW_BOLD);
   canvas.TextOut(6, 3, StringFormat("MICROSCOPIO %ds | %s", InpSeconds, g_sym),
                  ColorToARGB(clrWhite, 255));

   int top        = 20;
   int footerY1   = g_height - 26;
   int footerY2   = g_height - 13;
   int volBottom  = footerY1 - 5;
   int volTop     = volBottom - 12;
   int plotBottom = (InpShowVolume ? volTop - 4 : volBottom + 2);
   int plotH      = plotBottom - top;

   if(plotH < 20) { canvas.Update(true); return; }

   if(g_count <= 0)
   {
      canvas.FontSet("Arial", 8, FW_NORMAL);
      canvas.TextOut(6, top + 30, "aguardando ticks...", ColorToARGB(clrSilver, 255));
      canvas.Update(true);
      return;
   }

   int show = g_count;
   if(show > InpBars) show = InpBars;
   int first = g_count - show;

   double hi = -DBL_MAX, lo = DBL_MAX;
   for(int i = first; i < g_count; i++)
   {
      if(g_bars[i].high > hi) hi = g_bars[i].high;
      if(g_bars[i].low  < lo) lo = g_bars[i].low;
   }
   if(!MathIsValidNumber(hi) || !MathIsValidNumber(lo) || hi <= lo)
   {
      double point = SymbolInfoDouble(g_sym, SYMBOL_POINT);
      if(point <= 0.0) point = 0.00001;
      hi = lo + point * 10.0;
   }
   double range = hi - lo;

   long volMax = 1;
   if(InpShowVolume)
      for(int i = first; i < g_count; i++)
         if(g_bars[i].tick_volume > volMax) volMax = g_bars[i].tick_volume;

   int barW = InpBarWidth;

   for(int i = first; i < g_count; i++)
   {
      int idx = i - first;
      int xc  = 8 + idx * barW + barW / 2;

      bool upBar = (g_bars[i].close >= g_bars[i].open);
      uint clr   = upBar ? ColorToARGB(InpUpColor, 255) : ColorToARGB(InpDownColor, 255);

      int yHigh = PriceToY(g_bars[i].high,  lo, range, plotBottom, plotH);
      int yLow  = PriceToY(g_bars[i].low,   lo, range, plotBottom, plotH);
      int yOpen = PriceToY(g_bars[i].open,  lo, range, plotBottom, plotH);
      int yCls  = PriceToY(g_bars[i].close, lo, range, plotBottom, plotH);

      canvas.LineVertical(xc, yHigh, yLow, clr);

      int yTop = MathMin(yOpen, yCls);
      int yBot = MathMax(yOpen, yCls);
      if(yBot - yTop < 1) yBot = yTop + 1;
      canvas.FillRectangle(xc - barW / 2 + 1, yTop, xc + barW / 2 - 1, yBot, clr);

      if(InpShowVolume)
      {
         int vh = (int)MathRound((double)g_bars[i].tick_volume / (double)volMax * 12.0);
         if(vh < 1) vh = 1;
         canvas.FillRectangle(xc - barW / 2 + 1, volBottom - vh, xc + barW / 2 - 1, volBottom,
                              upBar ? ColorToARGB(InpUpColor, 140) : ColorToARGB(InpDownColor, 140));
      }
   }

   double lastBid = SymbolInfoDouble(g_sym, SYMBOL_BID);
   int    spread  = (int)SymbolInfoInteger(g_sym, SYMBOL_SPREAD);

   canvas.FontSet("Arial", 8, FW_NORMAL);
   canvas.TextOut(6, footerY1,
      StringFormat("ult %s | H %s | L %s | spread %d pts",
                   DoubleToString(lastBid, digits),
                   DoubleToString(hi, digits),
                   DoubleToString(lo, digits),
                   spread),
      ColorToARGB(clrSilver, 255));

   int minTicks = Imp10_MinTicks(InpSeconds);
   bool quality = (g_imp.valid && g_imp.ticks >= minTicks);

   color  dirClr = clrGray;
   string dirTxt = "NEUTRO";
   if(quality && g_imp.dir > 0) { dirClr = InpUpColor;   dirTxt = "IMPULSO +"; }
   if(quality && g_imp.dir < 0) { dirClr = InpDownColor; dirTxt = "IMPULSO -"; }
   if(!quality)                 { dirClr = clrSilver;    dirTxt = "RUIDO (nao operar)"; }

   canvas.TextOut(6, footerY2,
      StringFormat("ticks %ds: %d (min %d) | alta %d | baixa %d | %s",
                   InpSeconds, g_imp.ticks, minTicks, g_imp.up, g_imp.down, dirTxt),
      ColorToARGB(dirClr, 255));

   canvas.Update(true);
}
