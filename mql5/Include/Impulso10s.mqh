//+------------------------------------------------------------------+
//|                                                   Impulso10s.mqh |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
//+------------------------------------------------------------------+
//|                                                   Impulso10s.mqh |
//|                                    Copyright 2026, Fabiano Pires |
//|  Fonte unica de verdade para micro-estrutura por ticks.           |
//|  Usado por EA_Matrioshka_HFT_Scanner e Microscopio_10s.           |
//+------------------------------------------------------------------+
#ifndef __IMPULSO10S_MQH__
#define __IMPULSO10S_MQH__

//--- Resultado da leitura de uma janela de N segundos
struct Impulso10sData
{
   int    dir;      // +1 alta, -1 baixa, 0 neutro
   int    ticks;    // ticks validos na janela
   int    up;       // ticks de alta
   int    down;     // ticks de baixa
   double first;    // primeiro preco da janela
   double last;     // ultimo preco da janela
   double delta;    // last - first
   bool   valid;
};

//--- Preco de referencia: last, senao mid(bid,ask), senao o que existir
double Imp10_Price(const MqlTick &t)
{
   if(t.last > 0.0) return(t.last);
   if(t.bid > 0.0 && t.ask > 0.0) return((t.bid + t.ask) / 2.0);
   if(t.bid > 0.0) return(t.bid);
   if(t.ask > 0.0) return(t.ask);
   return(0.0);
}

//--- Piso de ticks para o impulso deixar de ser ruido (2 por segundo, minimo 8)
int Imp10_MinTicks(const int seconds)
{
   int m = seconds * 2;
   if(m < 8) m = 8;
   return(m);
}

//--- Le a janela dos ultimos 'seconds' segundos
bool Imp10_Read(const string symbol, const int seconds, Impulso10sData &out)
{
   out.dir   = 0;
   out.ticks = 0;
   out.up    = 0;
   out.down  = 0;
   out.first = 0.0;
   out.last  = 0.0;
   out.delta = 0.0;
   out.valid = false;

   if(seconds < 1) return(false);

   ulong nowMs  = (ulong)TimeCurrent() * 1000;
   ulong fromMs = nowMs - (ulong)seconds * 1000;

   MqlTick ticks[];
   int copied = CopyTicksRange(symbol, ticks, COPY_TICKS_ALL, fromMs, nowMs);
   if(copied < 2) return(false);

   double prev = 0.0;
   for(int i = 0; i < copied; i++)
   {
      double p = Imp10_Price(ticks[i]);
      if(p <= 0.0) continue;

      if(out.ticks == 0) out.first = p;
      if(prev > 0.0)
      {
         if(p > prev)      out.up++;
         else if(p < prev) out.down++;
      }
      prev      = p;
      out.last  = p;
      out.ticks++;
   }

   if(out.ticks < 2 || out.first <= 0.0) return(false);

   out.delta = out.last - out.first;
   if(out.last > out.first)      out.dir = 1;
   else if(out.last < out.first) out.dir = -1;
   else                          out.dir = 0;

   out.valid = true;
   return(true);
}

//--- Monta candles de N segundos a partir dos ticks reais
//    Retorna a quantidade de candles gerada e preenche 'bars'
int Imp10_BuildBars(const string symbol, const int seconds, const int maxBars, MqlRates &bars[])
{
   ArrayResize(bars, 0);
   if(seconds < 1 || maxBars < 1) return(0);

   int   bucketMs = seconds * 1000;
   ulong nowMs    = (ulong)TimeCurrent() * 1000;
   ulong fromMs   = nowMs - (ulong)(seconds * (maxBars + 3)) * 1000;

   MqlTick ticks[];
   int copied = CopyTicksRange(symbol, ticks, COPY_TICKS_ALL, fromMs, nowMs);
   if(copied < 2) return(0);

   int cap = maxBars + 3;
   ArrayResize(bars, cap);

   int  n         = 0;
   long curBucket = -1;

   for(int i = 0; i < copied; i++)
   {
      double p = Imp10_Price(ticks[i]);
      if(p <= 0.0) continue;

      long b = (long)(ticks[i].time_msc / (ulong)bucketMs);

      if(b != curBucket)
      {
         if(n >= cap) continue;
         bars[n].time        = (datetime)(b * seconds);
         bars[n].open        = p;
         bars[n].high        = p;
         bars[n].low         = p;
         bars[n].close       = p;
         bars[n].tick_volume = 1;
         bars[n].real_volume = 0;
         bars[n].spread      = 0;
         n++;
         curBucket = b;
      }
      else if(n > 0)
      {
         int k = n - 1;
         if(p > bars[k].high) bars[k].high = p;
         if(p < bars[k].low)  bars[k].low  = p;
         bars[k].close        = p;
         bars[k].tick_volume += 1;
      }
   }

   ArrayResize(bars, n);
   return(n);
}

#endif // __IMPULSO10S_MQH__
