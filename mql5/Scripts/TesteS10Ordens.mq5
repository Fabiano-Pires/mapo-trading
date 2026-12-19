//+------------------------------------------------------------------+
//|                                               TesteS10Ordens.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                              TesteS10_Ordens.mq5 |
//|  Simula com TICKS REAIS do broker, minuto a minuto:              |
//|   - sinal: direcao do 1o candle de 10 s do M1                    |
//|   - entrada: MARKET, LIMIT ou STOP (apos o fechamento do 1o)     |
//|   - saida: TP em US$, SL em US$ ou tempo maximo                  |
//|   - compra no ASK, vende no BID (spread entra na conta)          |
//|   - controle: o mesmo teste na direcao CONTRARIA                 |
//|                                                                  |
//|  Uso: arraste para o grafico do VOL_75 (Script). Resultado na    |
//|  aba ESPECIALISTAS. Nao opera nada.                              |
//|                                                                  |
//|  IMPORTANTE: nao fique mexendo nos parametros ate dar positivo.  |
//|  Isso e ajustar o teste ao passado e nao prova nada.             |
//+------------------------------------------------------------------+
#property copyright "PulseStrike"
#property version   "1.00"
#property script_show_inputs

input int    InpDias        = 14;     // Dias de ticks analisados
input double InpLote        = 0.01;   // Lote
input double InpTP_USD      = 5.0;    // Alvo (US$)
input double InpSL_USD      = 4.0;    // Stop (US$)
input double InpEntrada_USD = 1.0;    // Distancia da ordem LIMIT/STOP em relacao ao preco do sinal (US$)
input int    InpValidadeSeg = 50;     // Validade da ordem pendente (s)
input int    InpHoldSeg     = 120;    // Tempo maximo da posicao depois de aberta (s)

struct Stat
  {
   long   sig;
   long   fill;
   long   win;
   long   tp;
   long   sl;
   long   tmo;
   double net;
  };

Stat   g_st[6];            // [0..2] a favor: market/limit/stop | [3..5] contrario
long   g_minutos = 0;
double g_dTP = 0.0, g_dSL = 0.0, g_dEnt = 0.0, g_vppLot = 0.0;

//+------------------------------------------------------------------+
//| Simula uma ordem a partir do tick iSig (primeiro tick apos o 1o  |
//| candle de 10 s). tipo: 0=market 1=limit 2=stop                   |
//+------------------------------------------------------------------+
void Simular(const MqlTick &t[], const int cnt, const int iSig, const int dir, const int tipo, Stat &s)
  {
   s.sig++;
   ulong  T0    = t[iSig].time_msc;
   double entry = 0.0;
   int    k     = -1;

   if(tipo == 0)
     {
      entry = (dir > 0) ? t[iSig].ask : t[iSig].bid;
      k = iSig;
     }
   else
     {
      double ref = (dir > 0) ? t[iSig].ask : t[iSig].bid;
      double level;
      if(tipo == 1) level = ref - dir * g_dEnt;   // LIMIT: entra mais barato (compra) / mais caro (venda)
      else          level = ref + dir * g_dEnt;   // STOP: entra so se o preco confirmar a direcao
      ulong lim = T0 + (ulong)InpValidadeSeg * 1000;
      for(int j = iSig + 1; j < cnt && t[j].time_msc <= lim; j++)
        {
         bool hit;
         if(dir > 0) hit = (tipo == 1) ? (t[j].ask <= level) : (t[j].ask >= level);
         else        hit = (tipo == 1) ? (t[j].bid >= level) : (t[j].bid <= level);
         if(hit)
           {
            entry = (dir > 0) ? t[j].ask : t[j].bid;
            k = j;
            break;
           }
        }
      if(k < 0) return;                           // ordem expirou sem preencher
     }
   if(entry <= 0.0) return;

   s.fill++;
   ulong  lim2  = t[k].time_msc + (ulong)InpHoldSeg * 1000;
   double exitP = entry;
   double lastP = entry;
   int    motivo = 2;                              // 0=TP 1=SL 2=tempo
   for(int j = k + 1; j < cnt && t[j].time_msc <= lim2; j++)
     {
      double px = (dir > 0) ? t[j].bid : t[j].ask;
      if(px <= 0.0) continue;
      lastP = px;
      double mv = (px - entry) * dir;
      if(mv >= g_dTP)  { exitP = px; motivo = 0; break; }
      if(mv <= -g_dSL) { exitP = px; motivo = 1; break; }
     }
   if(motivo == 2) exitP = lastP;

   double pnl = (exitP - entry) * dir * g_vppLot;
   s.net += pnl;
   if(pnl > 0.0) s.win++;
   if(motivo == 0)      s.tp++;
   else if(motivo == 1) s.sl++;
   else                 s.tmo++;
  }

//+------------------------------------------------------------------+
void AnalisarMinuto(const MqlTick &t[], const int cnt, const int i0, const int i1)
  {
   double o1 = t[i0].bid;
   if(o1 <= 0.0) return;

   ulong  minIni = (t[i0].time_msc / 60000) * 60000;
   ulong  lim    = minIni + 10000;
   double c0     = o1;
   bool   has0   = false;
   int    idx    = i0;
   while(idx < i1 && t[idx].time_msc < lim)
     {
      if(t[idx].bid > 0.0) c0 = t[idx].bid;
      has0 = true;
      idx++;
     }
   if(!has0 || idx >= i1) return;                  // idx = 1o tick depois do 1o candle de 10 s

   double s1 = c0 - o1;
   if(s1 == 0.0) return;
   int dir = (s1 > 0.0) ? 1 : -1;

   g_minutos++;
   for(int tp = 0; tp < 3; tp++)
     {
      Simular(t, cnt, idx,  dir, tp, g_st[tp]);      // a favor do 1o candle
      Simular(t, cnt, idx, -dir, tp, g_st[3 + tp]);  // controle: contra
     }
  }

//+------------------------------------------------------------------+
void OnStart()
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_PROFIT);
   if(tv <= 0.0) tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0.0 || ts <= 0.0 || InpLote <= 0.0)
     {
      Print("TesteS10_Ordens: nao consegui obter o valor do tick deste simbolo.");
      return;
     }
   g_vppLot = InpLote * (tv / ts);                 // US$ por 1.0 de preco, no lote escolhido
   g_dTP    = InpTP_USD      / g_vppLot;
   g_dSL    = InpSL_USD      / g_vppLot;
   g_dEnt   = InpEntrada_USD / g_vppLot;

   double stopsLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * SymbolInfoDouble(_Symbol, SYMBOL_POINT);

   ulong endMs   = (ulong)(TimeCurrent() / 60 * 60) * 1000;
   ulong startMs = endMs - (ulong)InpDias * 86400 * 1000;

   long   ticksTot = 0;
   double sumSpr   = 0.0;

   PrintFormat("TesteS10_Ordens: %s | %d dias | lendo ticks reais...", _Symbol, InpDias);

   for(ulong a = startMs; a < endMs; a += 86400000)
     {
      ulong b = a + 86400000;
      if(b > endMs) b = endMs;
      b -= 1;

      MqlTick t[];
      int cnt = CopyTicksRange(_Symbol, t, COPY_TICKS_INFO, a, b);
      if(cnt <= 0) continue;
      ticksTot += cnt;

      for(int q = 0; q < cnt; q++) sumSpr += (t[q].ask - t[q].bid);

      int i = 0;
      while(i < cnt)
        {
         ulong mk = t[i].time_msc / 60000;
         int j = i;
         while(j < cnt && t[j].time_msc / 60000 == mk) j++;
         AnalisarMinuto(t, cnt, i, j);
         i = j;
        }
     }

   if(g_minutos < 100)
     {
      PrintFormat("TesteS10_Ordens: poucos dados (%I64d minutos). Abra o M1, role o grafico para tras para baixar ticks, ou aumente os dias.", g_minutos);
      return;
     }

   double avgSpr = sumSpr / (double)ticksTot;
   string nomes[3];
   nomes[0] = "MARKET no fechamento do 1o candle";
   nomes[1] = "LIMIT (entra em preco melhor)    ";
   nomes[2] = "STOP  (entra na confirmacao)     ";

   Print("==================== RESULTADO ====================");
   PrintFormat("Ativo %s | minutos com sinal: %I64d | ticks: %I64d", _Symbol, g_minutos, ticksTot);
   PrintFormat("Lote %.2f | TP US$ %.2f (=%s de preco) | SL US$ %.2f (=%s) | entrada pendente a US$ %.2f (=%s)",
               InpLote, InpTP_USD, DoubleToString(g_dTP, _Digits + 2),
               InpSL_USD, DoubleToString(g_dSL, _Digits + 2),
               InpEntrada_USD, DoubleToString(g_dEnt, _Digits + 2));
   PrintFormat("Spread medio: %s (= US$ %.2f no lote) | distancia minima do broker p/ pendentes: %s (= US$ %.2f)",
               DoubleToString(avgSpr, _Digits + 2), avgSpr * g_vppLot,
               DoubleToString(stopsLvl, _Digits + 2), stopsLvl * g_vppLot);
   if(stopsLvl > g_dEnt)
      Print("ATENCAO: a distancia da ordem pendente testada e MENOR que o minimo do broker. Na pratica ela seria recusada.");

   for(int r = 0; r < 2; r++)
     {
      Print(r == 0 ? "--- A FAVOR da direcao do 1o candle de 10 s ---"
                   : "--- CONTRA a direcao do 1o candle (controle) ---");
      for(int k = 0; k < 3; k++)
        {
         Stat s = g_st[r * 3 + k];
         double fillPct = (s.sig > 0) ? 100.0 * (double)s.fill / (double)s.sig : 0.0;
         double winPct  = (s.fill > 0) ? 100.0 * (double)s.win  / (double)s.fill : 0.0;
         double perFill = (s.fill > 0) ? s.net / (double)s.fill : 0.0;
         double perSig  = (s.sig  > 0) ? s.net / (double)s.sig  : 0.0;
         PrintFormat("%s sinais=%I64d preenchidas=%I64d (%.0f%%) acerto=%.1f%% | TP=%I64d SL=%I64d tempo=%I64d | por ordem US$ %.3f | por sinal US$ %.3f | total US$ %.2f",
                     nomes[k], s.sig, s.fill, fillPct, winPct, s.tp, s.sl, s.tmo, perFill, perSig, s.net);
        }
     }
   Print("Como ler: se 'a favor' e 'contra' dao resultado parecido e negativo, o sinal nao tem vantagem e o spread e quem manda.");
   Print("So vale evoluir se 'a favor' for claramente positivo e o 'contra' claramente pior, de forma consistente.");
   Print("Depois, valide em demo (forward test) antes de qualquer ajuste. Nao otimize em cima deste resultado.");
   Print("===================================================");
  }
//+------------------------------------------------------------------+