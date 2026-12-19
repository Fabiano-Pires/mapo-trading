//+------------------------------------------------------------------+
//|                                            SPREAD_FREQUENCIA.mq5 |
//|        Boneca Russa Matrioshka PRO - Fabiano Correia Monteiro    |
//|  Mede a FREQUENCIA do spread: distribuicao, percentis e % do     |
//|  tempo abaixo dos limites. Usa historico de ticks + ticks ao vivo|
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka PRO - Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "1.00"
#property description "Frequencia de spread: min/mediana/p90/p95/max e % do tempo abaixo dos limites."
#property description "Serve para escolher InpMaxSpread do robo com base em dado, nao em palpite."
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  " "

//--- INPUTS ---------------------------------------------------------
input group "=== AMOSTRAGEM ==="
input int          InpAmostras    = 3000;              // Amostras na janela (ring)
input int          InpMsAmostra   = 100;               // Intervalo minimo entre amostras ao vivo (ms)
input bool         InpUsarHistorico = true;            // Carregar o historico de ticks ao iniciar
input int          InpHistTicks   = 50000;             // Ticks do historico a analisar
input int          InpLimitePts   = 150;               // Limite "aceitavel" (pts) - igual ao InpMaxSpread do robo
input int          InpLimitePts2  = 100;               // Limite "otimo" (pts)

input group "=== PAINEL ==="
input int          InpX           = 12;                // Posicao X
input int          InpY           = 24;                // Posicao Y
input int          InpFonte       = 9;                 // Fonte
input bool         InpFundo       = true;              // Desenhar fundo
input bool         InpHistograma  = true;              // Mostrar histograma
input int          InpHistMax     = 200;               // Histograma detalha ate (pts)
input int          InpHistBuckets = 10;                // Faixas do histograma

input group "=== EXPORTACAO ==="
input bool         InpCsv         = false;             // Exportar CSV ao remover o indicador
input string       InpCsvNome     = "SPREAD_FREQ.csv"; // Arquivo em MQL5\Files

//--- GLOBAIS --------------------------------------------------------
double   g_dummy[];                  // buffer obrigatorio (nao desenhado)
double   g_sp[];                     // ring de amostras (pontos)
datetime g_tm[];                     // horario de cada amostra
double   g_tmp[];                    // copia ordenavel para os percentis
int      g_size = 0, g_cnt = 0, g_head = 0;
ulong    g_lastSample = 0, g_lastDraw = 0;
double   g_cur = 0, g_min = 0, g_max = 0, g_med = 0, g_p90 = 0, g_p95 = 0, g_avg = 0;
double   g_f1 = 0, g_f2 = 0, g_vpp = 0;
int      g_winMin = 0;
string   P = "SPF_" + IntegerToString(ChartID()) + "_";

//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0, g_dummy, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetInteger(0, PLOT_DRAW_TYPE, DRAW_NONE);
   IndicatorSetString(INDICATOR_SHORTNAME, "SPREAD FREQ");

   g_size = MathMax(100, MathMin(20000, InpAmostras));
   if(ArrayResize(g_sp, g_size) < 0 || ArrayResize(g_tm, g_size) < 0)
     { Print("SPREAD FREQ: sem memoria para o ring"); return INIT_FAILED; }
   g_cnt = 0; g_head = 0;

   // valor de 1 ponto por 0.01 lote (para traduzir spread em dolar)
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   g_vpp = (ts > 0.0 && tv > 0.0 && _Point > 0.0) ? tv * (ts / _Point) * 0.01 : 0.0;

   if(InpUsarHistorico) CarregarHistorico();
   EventSetMillisecondTimer(500);
   Draw();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(InpCsv) ExportCsv();
   ObjectsDeleteAll(0, P);
   ChartRedraw();
  }

void OnTimer() { Draw(); }

int OnCalculate(const int rates_total, const int prev_calculated,
                const datetime &time[], const double &open[], const double &high[],
                const double &low[], const double &close[], const long &tick_volume[],
                const long &volume[], const int &spread[])
  {
   Sample();
   if(GetTickCount() - g_lastDraw > 500) { g_lastDraw = GetTickCount(); Draw(); }
   return rates_total;
  }

//--- CARGA DO HISTORICO ---------------------------------------------
void Push(const double pts, const datetime t)
  {
   if(pts <= 0.0) return;
   g_sp[g_head] = pts;
   g_tm[g_head] = t;
   g_head = (g_head + 1) % g_size;
   if(g_cnt < g_size) g_cnt++;
  }

void CarregarHistorico()
  {
   MqlTick tk[];
   int quer = MathMax(1000, MathMin(500000, InpHistTicks));
   int got = CopyTicks(_Symbol, tk, COPY_TICKS_INFO, 0, quer);
   if(got <= 0) { PrintFormat("SPREAD FREQ: sem historico de ticks (%d)", GetLastError()); return; }

   int usados = 0;
   for(int i = 0; i < got; i++)
     {
      if(tk[i].ask <= 0.0 || tk[i].bid <= 0.0) continue;
      double pts = (tk[i].ask - tk[i].bid) / _Point;
      if(pts <= 0.0) continue;
      Push(pts, tk[i].time);
      usados++;
     }
   PrintFormat("SPREAD FREQ: %d ticks lidos, %d amostras validas carregadas", got, usados);
  }

//--- AMOSTRAGEM AO VIVO ---------------------------------------------
void Sample()
  {
   ulong now = GetTickCount();
   int ms = MathMax(10, InpMsAmostra);
   if(g_lastSample > 0 && (now - g_lastSample) < (ulong)ms) return;
   g_lastSample = now;

   MqlTick t;
   if(!SymbolInfoTick(_Symbol, t)) return;
   if(t.ask <= 0.0 || t.bid <= 0.0 || _Point <= 0.0) return;
   double pts = (t.ask - t.bid) / _Point;
   if(pts <= 0.0) return;
   g_cur = pts;
   Push(pts, TimeCurrent());
  }

//--- ESTATISTICA ----------------------------------------------------
double Pct(const double q)
  {
   if(g_cnt <= 0) return 0.0;
   int i = (int)MathRound(q * (double)(g_cnt - 1));
   if(i < 0) i = 0;
   if(i > g_cnt - 1) i = g_cnt - 1;
   return g_tmp[i];
  }

bool Stats()
  {
   if(g_cnt <= 0) return false;

   if(ArrayResize(g_tmp, g_cnt) < 0) return false;
   for(int i = 0; i < g_cnt; i++)
     {
      int idx = ((g_head - 1 - i) % g_size + g_size) % g_size;
      g_tmp[i] = g_sp[idx];
     }
   ArraySort(g_tmp);

   g_min = g_tmp[0];
   g_max = g_tmp[g_cnt - 1];
   double soma = 0.0;
   for(int i = 0; i < g_cnt; i++) soma += g_tmp[i];
   g_avg = soma / (double)g_cnt;
   g_med = Pct(0.50);
   g_p90 = Pct(0.90);
   g_p95 = Pct(0.95);

   int c1 = 0, c2 = 0;
   for(int i = 0; i < g_cnt; i++)
     {
      if(g_tmp[i] <= (double)InpLimitePts)  c1++;
      if(g_tmp[i] <= (double)InpLimitePts2) c2++;
     }
   g_f1 = 100.0 * (double)c1 / (double)g_cnt;
   g_f2 = 100.0 * (double)c2 / (double)g_cnt;

   int iNovo  = (g_head - 1 + g_size) % g_size;
   int iVelho = (g_cnt < g_size) ? 0 : g_head;
   if(g_tm[iNovo] > 0 && g_tm[iVelho] > 0) g_winMin = (int)((g_tm[iNovo] - g_tm[iVelho]) / 60);
   return true;
  }

//--- DESENHO --------------------------------------------------------
string Pad(const string s, const int n)
  {
   string r = s;
   while(StringLen(r) < n) r += " ";
   return r;
  }

void Rotulo(const string nm, const int x, const int y, const string txt, const color c, const int fs)
  {
   if(ObjectFind(0, nm) < 0)
     {
      ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, nm, OBJPROP_ZORDER, 10);
      ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, fs);
     }
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
  }

void Draw()
  {
   Stats();

   string L[32];
   int n = 0;
   int fs = MathMax(7, MathMin(14, InpFonte));
   int lh = fs + 6;

   bool acima = (InpLimitePts > 0 && (int)MathRound(g_cur) > InpLimitePts);
   L[n++] = StringFormat("SPREAD %s  agora %d pts  %s", _Symbol, (int)MathRound(g_cur), acima ? "ACIMA DO LIMITE" : "OK");

   if(g_cnt <= 0)
      L[n++] = "sem amostras (historico de ticks vazio)";
   else
     {
      L[n++] = StringFormat("amostras %d  janela %d min  1 amostra / %d ms", g_cnt, g_winMin, MathMax(10, InpMsAmostra));
      L[n++] = StringFormat("min %d  mediana %d  p90 %d  p95 %d  media %.1f  max %d",
                            (int)g_min, (int)g_med, (int)g_p90, (int)g_p95, g_avg, (int)g_max);
      L[n++] = StringFormat("<= %d pts: %5.1f%%      <= %d pts: %5.1f%%", InpLimitePts2, g_f2, InpLimitePts, g_f1);
      if(g_vpp > 0.0)
         L[n++] = StringFormat("custo por 0.01 lote: medio $%.2f  agora $%.2f  p95 $%.2f",
                               g_avg * g_vpp, g_cur * g_vpp, g_p95 * g_vpp);

      if(InpHistograma && n < 26)
        {
         int nb = MathMax(2, MathMin(20, InpHistBuckets));
         double step = (double)MathMax(10, InpHistMax) / (double)nb;
         int cnts[];
         if(ArrayResize(cnts, nb + 1) >= 0)
           {
            for(int b = 0; b <= nb; b++) cnts[b] = 0;
            for(int i = 0; i < g_cnt; i++)
              {
               int b = (int)(g_tmp[i] / step);
               if(b < 0) b = 0;
               if(b > nb) b = nb;
               cnts[b]++;
              }
            int maxc = 1;
            for(int b = 0; b <= nb; b++) if(cnts[b] > maxc) maxc = cnts[b];

            for(int b = 0; b <= nb; b++)
              {
               if(n >= 30) break;
               int w = (int)MathRound((double)cnts[b] * 20.0 / (double)maxc);
               string bar = "";
               for(int k = 0; k < w; k++) bar += "#";
               int lo = (int)MathRound(b * step);
               int hi = (int)MathRound((b + 1) * step);
               string rot = (b == nb) ? StringFormat("%4d+", lo) : StringFormat("%4d-%d", lo, hi);
               L[n++] = StringFormat("%s|%s %5.1f%%", rot, Pad(bar, 20), 100.0 * (double)cnts[b] / (double)g_cnt);
              }
           }
        }
     }

   int x = MathMax(0, InpX);
   int y = MathMax(0, InpY);
   if(InpFundo)
     {
      string bg = P + "BG";
      if(ObjectFind(0, bg) < 0)
        {
         ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
         ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
         ObjectSetInteger(0, bg, OBJPROP_BACK, false);
         ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);
         ObjectSetInteger(0, bg, OBJPROP_ZORDER, 0);
        }
      ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, MathMax(0, x - 6));
      ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, MathMax(0, y - 6));
      ObjectSetInteger(0, bg, OBJPROP_XSIZE, 640);
      ObjectSetInteger(0, bg, OBJPROP_YSIZE, lh * n + 12);
      ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, C'20,24,32');
      ObjectSetInteger(0, bg, OBJPROP_COLOR, C'75,90,115');
     }

   for(int i = 0; i < n; i++)
     {
      color c = clrSilver;
      if(i == 0) c = acima ? clrTomato : clrLime;
      if(i == 4 && g_vpp > 0.0) c = clrKhaki;
      Rotulo(P + "L" + IntegerToString(i), x, y + i * lh, L[i], c, fs);
     }
   for(int i = n; i < 32; i++)
     {
      string nm = P + "L" + IntegerToString(i);
      if(ObjectFind(0, nm) >= 0) ObjectDelete(0, nm);
     }
   ChartRedraw();
  }

//--- CSV ------------------------------------------------------------
void ExportCsv()
  {
   if(g_cnt <= 0) return;
   int h = FileOpen(InpCsvNome, FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(h == INVALID_HANDLE) { PrintFormat("SPREAD FREQ: falha ao abrir %s (erro %d)", InpCsvNome, GetLastError()); return; }
   FileWrite(h, "hora", "spread_pts");
   for(int i = 0; i < g_cnt; i++)
     {
      int idx = ((g_head - g_cnt + i) % g_size + g_size) % g_size;
      FileWrite(h, TimeToString(g_tm[idx], TIME_DATE | TIME_SECONDS), DoubleToString(g_sp[idx], 1));
     }
   FileClose(h);
   PrintFormat("SPREAD FREQ: %d amostras gravadas em MQL5\\Files\\%s", g_cnt, InpCsvNome);
  }
//+------------------------------------------------------------------+
