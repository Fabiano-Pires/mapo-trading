//+------------------------------------------------------------------+
//|                                            BRV6_TESTE_10S.mq5    |
//|  Verificacao: monta os candles de 10 segundos a partir dos ticks  |
//|  reais (Impulso10s.mqh) e imprime na aba Experts.                 |
//|  Nao desenha nada e nao manda ordem.                              |
//+------------------------------------------------------------------+
#property script_show_inputs
#property strict

#include <Impulso10s.mqh>

input int InpSegundos = 10;  // Tamanho do candle em segundos
input int InpQtd      = 8;   // Quantos candles mostrar

void OnStart()
  {
   Impulso10sData d;
   bool ok = Imp10_Read(_Symbol, InpSegundos, d);
   PrintFormat("TESTE10S %s | janela %ds | ok=%s | dir=%d | ticks=%d (alta %d / baixa %d) | delta=%+.0f pts",
               _Symbol, InpSegundos, (ok ? "sim" : "nao"), d.dir, d.ticks, d.up, d.down,
               (d.ticks > 0 ? d.delta / _Point : 0.0));

   MqlRates b[];
   int n = Imp10_BuildBars(_Symbol, InpSegundos, InpQtd, b);
   PrintFormat("TESTE10S candles de %ds montados: %d", InpSegundos, n);
   if(n <= 0) { Print("TESTE10S: sem ticks suficientes (mercado fechado?)."); return; }

   int ini = MathMax(0, n - InpQtd);
   for(int i = ini; i < n; i++)
     {
      double corpo = (b[i].close - b[i].open) / _Point;
      PrintFormat("TESTE10S %s  O %.2f  H %.2f  L %.2f  C %.2f  | corpo %+.0f pts | ticks %d",
                  TimeToString(b[i].time, TIME_DATE | TIME_MINUTES | TIME_SECONDS),
                  b[i].open, b[i].high, b[i].low, b[i].close, corpo, (int)b[i].tick_volume);
     }

   // confere se os blocos estao realmente alinhados de 10 em 10 segundos
   int gaps = 0;
   for(int i = ini + 1; i < n; i++)
      if((long)b[i].time - (long)b[i - 1].time != InpSegundos) gaps++;
   PrintFormat("TESTE10S buracos de sequencia: %d (normal quando nao ha tick no bloco)", gaps);
  }
//+------------------------------------------------------------------+
