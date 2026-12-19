//+------------------------------------------------------------------+
//|                                                  S10_VISOR.mq5   |
//|  VISOR DOS CANDLES DE 10 SEGUNDOS                                 |
//|  Monta os candles de 10s a partir dos TICKS REAIS e desenha em    |
//|  um painel no grafico. Mostra tambem a rajada que o robo S10      |
//|  consideraria valida (mesma regra do S10_XAU_EA).                  |
//+------------------------------------------------------------------+
#property copyright "S10 Burst"
#property version   "1.00"
#property description "Visor dos candles de 10 segundos montados de ticks reais."
#property description "Marca a rajada candidata do motor S10. Nao envia ordens."

#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

#include <Canvas\Canvas.mqh>

//+------------------------------------------------------------------+
//| Entradas                                                          |
//+------------------------------------------------------------------+
input group "=== JANELA DO VISOR ==="
input int    InpCandles    = 60;    // Quantidade de candles de 10s
input int    InpLargura    = 780;   // Largura do painel (px)
input int    InpAltura     = 300;   // Altura do painel (px)
input int    InpX          = 10;    // Distancia X do canto
input int    InpY          = 10;    // Distancia Y do canto
input bool   InpCantoSup   = true;  // Canto superior (false = inferior)
input int    InpFonte      = 8;     // Fonte base

input group "=== DETECCAO DA RAJADA (mesma regra do robo) ==="
input int    InpImpulseCandles   = 2;   // Candles alinhados = rajada
input double InpBodyMult         = 1.8; // Corpo minimo (x media)
input int    InpBreakBars        = 6;   // Romper range de N candles
input double InpMinMoveSpreadMult= 8.0; // Rajada minima = spread x este valor

input group "=== VISUAL ==="
input color  InpCorAlta    = C'16,185,129'; // Cor de alta
input color  InpCorBaixa   = C'239,68,68';  // Cor de baixa
input color  InpCorRajada  = C'250,204,21'; // Cor da marcacao de rajada
input bool   InpMostrarGrade   = true;  // Grade de preco
input bool   InpMarcarRajadas  = true;  // Marcar rajadas detectadas
input bool   InpMostrarTicks   = true;  // Marcas de tick dentro do candle
input bool   InpMostrarFormando= true;  // Destacar candle em formacao

//+------------------------------------------------------------------+
//| Estado                                                            |
//+------------------------------------------------------------------+
#define VPX "S10V_"

struct S10Bar
  {
   long     bucket;
   double   o, h, l, c;
   int      ticks;
  };

S10Bar   g_b[];
int      g_n        = 0;
bool     g_burst[];
double   g_pMax = 0.0, g_pMin = 0.0;
double   g_meanBody = 0.0, g_spread = 0.0, g_lastPrice = 0.0;
int      g_totalTicks = 0;
datetime g_t0 = 0, g_t1 = 0;

CCanvas  g_cv;
bool     g_cvOk = false;
int      g_px = 0, g_py = 0, g_pw = 0, g_ph = 0;
ulong    g_lastBuild = 0;

//+------------------------------------------------------------------+
//| Preco -> pixel                                                    |
//+------------------------------------------------------------------+
int PrecoY(const double preco, const int topY, const int botY)
  {
   if(g_pMax <= g_pMin) return (topY + botY) / 2;
   double ratio = (g_pMax - preco) / (g_pMax - g_pMin);
   int y = topY + (int)MathRound(ratio * (double)(botY - topY));
   if(y < topY) y = topY;
   if(y > botY) y = botY;
   return y;
  }

//+------------------------------------------------------------------+
//| Monta os candles de 10s a partir dos ticks reais                  |
//+------------------------------------------------------------------+
bool Montar()
  {
   g_n = 0;
   ArrayResize(g_b, 0);
   ArrayResize(g_burst, 0);
   g_totalTicks = 0;

   datetime fim = TimeCurrent();
   datetime ini = fim - (datetime)(InpCandles * 10 + 40);

   MqlTick t[];
   int tot = CopyTicksRange(_Symbol, t, COPY_TICKS_INFO, (ulong)ini * 1000, ((ulong)fim + 40) * 1000);
   if(tot <= 0) return false;
   if(tot > 300000) tot = 300000;

   bool asc = (t[0].time <= t[tot - 1].time);

   for(int k = 0; k < tot; k++)
     {
      int i = asc ? k : (tot - 1 - k);
      double pr = t[i].bid;
      if(pr <= 0.0) continue;

      long b = (long)(t[i].time / 10);
      int n = g_n;
      if(n == 0 || g_b[n - 1].bucket != b)
        {
         ArrayResize(g_b, n + 1);
         g_b[n].bucket = b;
         g_b[n].o = pr; g_b[n].h = pr; g_b[n].l = pr; g_b[n].c = pr;
         g_b[n].ticks = 1;
         g_n = n + 1;
        }
      else
        {
         if(pr > g_b[n - 1].h) g_b[n - 1].h = pr;
         if(pr < g_b[n - 1].l) g_b[n - 1].l = pr;
         g_b[n - 1].c = pr;
         g_b[n - 1].ticks++;
        }
      g_totalTicks++;
     }

   if(g_n <= 1) return false;

   //--- mantem apenas os ultimos InpCandles (o ultimo fica em formacao)
   int alvo = MathMax(5, InpCandles);
   if(g_n > alvo)
     {
      int off = g_n - alvo;
      for(int i = 0; i < alvo; i++) g_b[i] = g_b[i + off];
      ArrayResize(g_b, alvo);
      g_n = alvo;
     }

   //--- extremos, media de corpo e spread
   g_pMax = -DBL_MAX;
   g_pMin = DBL_MAX;
   double soma = 0.0;
   int cnt = 0;
   for(int i = 0; i < g_n; i++)
     {
      if(g_b[i].h > g_pMax) g_pMax = g_b[i].h;
      if(g_b[i].l < g_pMin) g_pMin = g_b[i].l;
      soma += MathAbs(g_b[i].c - g_b[i].o);
      cnt++;
     }
   g_meanBody = (cnt > 0) ? soma / cnt : 0.0;

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   g_spread = (ask > 0.0 && bid > 0.0) ? (ask - bid) : _Point;
   g_lastPrice = (bid > 0.0) ? bid : g_b[g_n - 1].c;

   g_t0 = (datetime)(g_b[0].bucket * 10);
   g_t1 = (datetime)(g_b[g_n - 1].bucket * 10 + 10);

   double margem = (g_pMax - g_pMin) * 0.08;
   if(margem <= 0.0) margem = _Point * 10.0;
   g_pMax += margem;
   g_pMin -= margem;

   //--- rajada candidata (igual ao motor do robo)
   ArrayResize(g_burst, g_n);
   ArrayInitialize(g_burst, false);
   if(!InpMarcarRajadas) return true;
   if(g_n < InpImpulseCandles + InpBreakBars + 3) return true;
   if(g_meanBody <= 0.0) return true;

   double minMove = g_spread * InpMinMoveSpreadMult;

   for(int i = g_n - 1; i >= InpImpulseCandles + InpBreakBars; i--)
     {
      bool up = true, dn = true;
      double somaMove = 0.0;
      for(int k = 0; k < InpImpulseCandles; k++)
        {
         int j = i - k;
         double corpo = g_b[j].c - g_b[j].o;
         if(corpo <= 0.0 || MathAbs(corpo) < g_meanBody * InpBodyMult) up = false;
         if(corpo >= 0.0 || MathAbs(corpo) < g_meanBody * InpBodyMult) dn = false;
         somaMove += MathAbs(corpo);
        }
      if(!up && !dn) continue;
      if(somaMove < minMove) continue;

      double hi = g_b[i - InpImpulseCandles].h;
      double lo = g_b[i - InpImpulseCandles].l;
      for(int k = InpImpulseCandles + 1; k <= InpBreakBars; k++)
        {
         int j = i - k;
         if(j < 0) break;
         hi = MathMax(hi, g_b[j].h);
         lo = MathMin(lo, g_b[j].l);
        }
      if(up && g_b[i].c < hi) continue;
      if(dn && g_b[i].c > lo) continue;

      g_burst[i] = true;
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Geometria do canvas                                               |
//+------------------------------------------------------------------+
void Geometria()
  {
   int cw = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int ch = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   g_pw = MathMax(240, MathMin(InpLargura, MathMax(240, cw - 20)));
   g_ph = MathMax(120, MathMin(InpAltura, MathMax(120, ch - 20)));
   g_px = InpX;
   g_py = InpCantoSup ? InpY : (ch - g_ph - InpY);
   if(g_px + g_pw > cw) g_px = MathMax(0, cw - g_pw);
   if(g_py + g_ph > ch) g_py = MathMax(0, ch - g_ph);
  }

bool CriarCanvas()
  {
   Geometria();
   string nm = VPX + "CANVAS";
   if(!g_cvOk)
     {
      if(!g_cv.CreateBitmapLabel(nm, g_px, g_py, g_pw, g_ph, COLOR_FORMAT_ARGB_NORMALIZE))
        { Print("S10 Visor: falha ao criar canvas ", GetLastError()); return false; }
      g_cvOk = true;
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, nm, OBJPROP_ZORDER, 10);
     }
   else
     {
      if(g_cv.Width() != g_pw || g_cv.Height() != g_ph) g_cv.Resize(g_pw, g_ph);
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, g_px);
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, g_py);
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Desenho                                                           |
//+------------------------------------------------------------------+
void Desenhar()
  {
   if(!g_cvOk) return;
   g_cv.Erase(ColorToARGB(C'12,16,24', 235));

   int fs = MathMax(7, InpFonte);
   int headerH = fs * 2 + 12;
   int footerH = fs + 10;
   int topY = headerH + 4;
   int botY = g_ph - footerH - 2;
   int rightW = 74;
   int xL = 8;
   int xR = g_pw - rightW - 6;

   g_cv.Rectangle(0, 0, g_pw - 1, g_ph - 1, ColorToARGB(C'45,55,75', 255));

   //--- cabecalho
   g_cv.FontSet("Segoe UI", fs + 1, FW_BOLD);
   g_cv.TextOut(8, 4, "S10 VISOR  " + _Symbol + "  -  " + IntegerToString(g_n)
                + " candles de 10s", ColorToARGB(clrAqua, 255));
   g_cv.FontSet("Segoe UI", fs, FW_NORMAL);
   string periodo = TimeToString(g_t0, TIME_MINUTES) + "  ->  " + TimeToString(g_t1, TIME_MINUTES);
   g_cv.TextOut(8, 4 + fs + 6, periodo + StringFormat("   spread %.0f pts   ticks %d",
                g_spread / _Point, g_totalTicks), ColorToARGB(clrSilver, 255));

   if(g_n < 2)
     {
      g_cv.FontSet("Segoe UI", fs + 2, FW_BOLD);
      g_cv.TextOut(20, g_ph / 2 - 10, "Sem ticks suficientes para montar os candles de 10s.",
                   ColorToARGB(clrOrangeRed, 255));
      g_cv.Update();
      return;
     }

   //--- grade de preco
   if(InpMostrarGrade)
     {
      for(int g = 0; g <= 4; g++)
        {
         double p = g_pMin + (g_pMax - g_pMin) * (double)g / 4.0;
         int y = PrecoY(p, topY, botY);
         for(int x = xL; x < xR; x += 12) g_cv.LineHorizontal(x, MathMin(x + 6, xR), y, ColorToARGB(C'40,50,66', 255));
         string lbl = DoubleToString(p, _Digits);
         g_cv.FontSet("Consolas", fs - 1, FW_NORMAL);
         g_cv.TextOut(xR + 4, y - (fs / 2 + 2), lbl, ColorToARGB(C'120,135,155', 255));
        }
     }

   //--- candles
   int areaW = MathMax(10, xR - xL);
   double passo = (double)areaW / (double)g_n;

   for(int i = 0; i < g_n; i++)
     {
      int x1 = xL + (int)MathRound(i * passo);
      int x2 = xL + (int)MathRound((i + 1) * passo) - 1;
      if(x2 <= x1) x2 = x1 + 1;

      bool alta = (g_b[i].c >= g_b[i].o);
      color cor = alta ? InpCorAlta : InpCorBaixa;
      uint col = ColorToARGB(cor, 255);

      int yH = PrecoY(g_b[i].h, topY, botY);
      int yL = PrecoY(g_b[i].l, topY, botY);
      int yO = PrecoY(g_b[i].o, topY, botY);
      int yC = PrecoY(g_b[i].c, topY, botY);
      int yTop = MathMin(yO, yC);
      int yBot = MathMax(yO, yC);
      if(yBot - yTop < 1) yBot = yTop + 1;

      int xMid = (x1 + x2) / 2;
      g_cv.LineVertical(xMid, yH, yL, col);

      if(x2 - x1 >= 2)
         g_cv.FillRectangle(x1 + 1, yTop, x2 - 1, yBot, col);
      else
         g_cv.LineVertical(xMid, yTop, yBot, col);

      //--- candle em formacao
      bool formando = (i == g_n - 1);
      if(formando && InpMostrarFormando)
         g_cv.Rectangle(x1, MathMax(topY, yTop - 1), x2, MathMin(botY, yBot + 1), ColorToARGB(clrWhite, 160));

      //--- marcas de tick (densidade)
      if(InpMostrarTicks && g_b[i].ticks > 1 && x2 - x1 >= 4)
        {
         int mk = MathMin(6, g_b[i].ticks / 20 + 1);
         for(int m = 0; m < mk; m++)
           {
            int ym = yL - 2 - m * 2;
            if(ym > topY) g_cv.LineHorizontal(x1 + 2, x2 - 2, ym, ColorToARGB(cor, 90));
           }
        }

      //--- rajada
      if(g_burst[i])
        {
         uint raj = ColorToARGB(InpCorRajada, 255);
         int ar = MathMax(3, MathMin(7, (int)(passo / 4.0)));
         if(alta)
            g_cv.FillTriangle(xMid, yH - 3, xMid - ar, yH - 3 - ar * 2, xMid + ar, yH - 3 - ar * 2, raj);
         else
            g_cv.FillTriangle(xMid, yL + 3, xMid - ar, yL + 3 + ar * 2, xMid + ar, yL + 3 + ar * 2, raj);
         g_cv.Rectangle(x1, yTop, x2, yBot, raj);
        }
     }

   //--- preco atual
   if(g_lastPrice > 0.0)
     {
      int yp = PrecoY(g_lastPrice, topY, botY);
      for(int x = xL; x < xR; x += 10) g_cv.LineHorizontal(x, MathMin(x + 5, xR), yp, ColorToARGB(clrDodgerBlue, 220));
      g_cv.FontSet("Consolas", fs, FW_BOLD);
      g_cv.TextOut(xR + 4, yp - (fs / 2 + 2), DoubleToString(g_lastPrice, _Digits),
                   ColorToARGB(clrDodgerBlue, 255));
     }

   //--- rodape
   int rajadas = 0;
   for(int i = 0; i < g_n; i++) if(g_burst[i]) rajadas++;
   g_cv.FontSet("Segoe UI", fs, FW_NORMAL);
   string ft = StringFormat("corpo medio %.0f pts   |   rajadas marcadas: %d   |   ultimo candle: %d ticks",
                            g_meanBody / _Point, rajadas, g_b[g_n-1].ticks);
   g_cv.TextOut(8, g_ph - footerH + 2, ft, ColorToARGB(C'150,165,185', 255));

   g_cv.Update();
  }

//+------------------------------------------------------------------+
//| Eventos                                                           |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpCandles < 5 || InpCandles > 400)
     { Print("InpCandles deve ficar entre 5 e 400."); return INIT_PARAMETERS_INCORRECT; }
   if(!CriarCanvas()) return INIT_FAILED;
   EventSetMillisecondTimer(250);
   Montar();
   Desenhar();
   ChartRedraw();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(g_cvOk)
     {
      g_cv.Destroy();
      g_cvOk = false;
     }
   ObjectsDeleteAll(0, VPX);
   ChartRedraw();
  }

int OnCalculate(const int rates_total, const int prev_calculated,
                const datetime &time[], const double &open[], const double &high[],
                const double &low[], const double &close[], const long &tick_volume[],
                const long &volume[], const int &spread[])
  {
   ulong now = GetTickCount();
   if(now - g_lastBuild >= 100)
     {
      g_lastBuild = now;
      if(Montar()) Desenhar();
     }
   return rates_total;
  }

void OnTimer()
  {
   ulong now = GetTickCount();
   if(now - g_lastBuild < 250) return;
   g_lastBuild = now;
   if(!g_cvOk && !CriarCanvas()) return;
   if(Montar()) Desenhar();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE)
     {
      if(!CriarCanvas()) return;
      if(Montar()) Desenhar();
      ChartRedraw();
     }
  }
//+------------------------------------------------------------------+
