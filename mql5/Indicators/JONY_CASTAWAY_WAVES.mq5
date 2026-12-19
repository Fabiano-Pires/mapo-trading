//+------------------------------------------------------------------+
//|                                          JONY_CASTAWAY_WAVES.mq5 |
//|  Desenho do mercado: maré, ondas, bote e tubarao.                 |
//|  SO VISUAL - este indicador NAO envia ordem nenhuma.              |
//|                                                                  |
//|  Mare      = media longa (linha d'agua)                          |
//|  Ondas     = pernas do fractal (ZigZag por fragmento)            |
//|  Espuma    = faixa da mare +/- N x ATR                            |
//|  Jony      = o preco de agora (o bote)                           |
//|  Tubarao   = a distancia de risco abaixo/acima do bote            |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026"
#property link      "https://www.mql5.com"
#property version   "1.00"
#property description "Mare, ondas, bote e tubarao. Apenas visual: nao opera."
#property indicator_chart_window
#property indicator_buffers 6
#property indicator_plots   3

//--- 1) mare (linha d'agua) com cor
#property indicator_label1  "Mare"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrDodgerBlue, clrTomato
#property indicator_width1  2
//--- 2) ondas (fractal)
#property indicator_label2  "Ondas"
#property indicator_type2   DRAW_ZIGZAG
#property indicator_color2  clrAqua
#property indicator_width2  1
//--- 3) espuma (faixa da mare +/- ATR)
#property indicator_label3  "Espuma"
#property indicator_type3   DRAW_FILLING
#property indicator_color3  C'20,60,90', C'60,25,25'

//======================= ENTRADAS =========================
input group           "=== MAR E ONDAS ==="
input int             InpMarePeriodo   = 200;    // Periodo da mare (media longa)
input double          InpEspumaATR     = 1.5;    // Espuma = mare +/- N x ATR
input int             InpATRPeriodo    = 14;     // Periodo do ATR
input int             InpOndaFragmento = 5;      // Fragmento do fractal (barras de cada lado)

input group           "=== BOTE E TUBARAO ==="
input double          InpTubaraoATR    = 1.0;    // Tubarao = N x ATR abaixo do bote
input bool            InpMostrarBote   = true;   // Desenhar o bote
input bool            InpMostrarTubarao= true;   // Desenhar o tubarao

input group           "=== CORES ==="
input color           InpCorMareAlta   = clrDodgerBlue;  // Mare subindo
input color           InpCorMareBaixa  = clrTomato;      // Mare descendo
input color           InpCorBote       = clrGold;        // Bote seguro
input color           InpCorBoteAfunda = clrRed;         // Bote afundando (preco no tubarao)
input color           InpCorTubarao    = clrRed;         // Tubarao

//======================= BUFFERS =========================
double BufMare[];
double BufMareCor[];
double BufOndaAlta[];
double BufOndaBaixa[];
double BufEspumaAlta[];
double BufEspumaBaixa[];

//--- estado
double   gAtr[];
datetime gUltimaBarra = 0;
double   gTideVolt = 0.0;
string   gPref = "JONY_";

//======================= UTIL =========================
void CriaRetangulo(const string nome, const color cor, const int largura)
  {
   if(ObjectFind(0, nome) < 0)
     {
      if(!ObjectCreate(0, nome, OBJ_TREND, 0, 0, 0, 0, 0)) return;
      ObjectSetInteger(0, nome, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nome, OBJPROP_WIDTH, largura);
      ObjectSetInteger(0, nome, OBJPROP_STYLE, STYLE_DOT);
     }
   ObjectSetInteger(0, nome, OBJPROP_COLOR, cor);
  }

void CriaTexto(const string nome, const color cor, const int tamanho, const string fonte)
  {
   if(ObjectFind(0, nome) < 0)
     {
      if(!ObjectCreate(0, nome, OBJ_TEXT, 0, 0, 0)) return;
      ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nome, OBJPROP_ANCHOR, ANCHOR_LEFT);
     }
   ObjectSetInteger(0, nome, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nome, OBJPROP_FONTSIZE, tamanho);
   ObjectSetString (0, nome, OBJPROP_FONT, fonte);
  }

//--- desenha bote e tubarao nas ultimas barras
void DesenhaCena(const datetime &time[], const double &high[], const double &low[],
                 const double &close[], const int total)
  {
   if(total < 10) return;
   int ult = total - 1;

   double mare  = BufMare[ult];
   double atr   = (gAtr[ult] > 0.0) ? gAtr[ult] : (high[ult] - low[ult]);
   double preco = close[ult];

   //--- tubarao = distancia de risco
   if(InpMostrarTubarao)
     {
      double tub = preco - InpTubaraoATR * atr;
      CriaRetangulo(gPref + "TUBARAO", InpCorTubarao, 2);
      ObjectMove(0, gPref + "TUBARAO", 0, time[MathMax(0, ult - 30)], tub);
      ObjectMove(0, gPref + "TUBARAO", 1, time[ult], tub);

      CriaTexto(gPref + "TUBARAO_TXT", InpCorTubarao, 8, "Consolas");
      ObjectSetString(0, gPref + "TUBARAO_TXT", OBJPROP_TEXT,
                      StringFormat("TUBARAO %.5f (%.0f pts)", tub, InpTubaraoATR * atr / _Point));
      ObjectMove(0, gPref + "TUBARAO_TXT", 0, time[ult], tub);
     }

   //--- bote: afunda se o preco chegou no tubarao ou caiu da mare
   if(InpMostrarBote)
     {
      bool afundando = (preco < mare) || (preco <= preco - InpTubaraoATR * atr + _Point);
      color cor = afundando ? InpCorBoteAfunda : InpCorBote;
      CriaTexto(gPref + "BOTE", cor, 10, "Segoe UI");
      ObjectSetString(0, gPref + "BOTE", OBJPROP_TEXT,
                      afundando ? "BOTE  ~~ afundando ~~" : "BOTE  ~~ navegando ~~");
      ObjectMove(0, gPref + "BOTE", 0, time[ult], high[ult] + atr * 0.35);
     }
  }

//======================= CALCULO =========================
int OnInit()
  {
   SetIndexBuffer(0, BufMare,        INDICATOR_DATA);
   SetIndexBuffer(1, BufMareCor,     INDICATOR_COLOR_INDEX);
   SetIndexBuffer(2, BufOndaAlta,    INDICATOR_DATA);
   SetIndexBuffer(3, BufOndaBaixa,   INDICATOR_DATA);
   SetIndexBuffer(4, BufEspumaAlta,  INDICATOR_DATA);
   SetIndexBuffer(5, BufEspumaBaixa, INDICATOR_DATA);

   PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 2);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, InpCorMareAlta);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpCorMareBaixa);

   PlotIndexSetInteger(2, PLOT_LINE_COLOR, 0, C'20,60,90');
   PlotIndexSetInteger(2, PLOT_LINE_COLOR, 1, C'60,25,25');

   for(int p = 0; p < 3; p++)
     {
      PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, 0.0);
      PlotIndexSetString(p, PLOT_LABEL, "Jony " + IntegerToString(p));
     }

   IndicatorSetString(INDICATOR_SHORTNAME, "JONY CASTAWAY WAVES");
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
   ArraySetAsSeries(gAtr, false);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, gPref);
   ChartRedraw(0);
  }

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
   if(rates_total < InpMarePeriodo + 10) return(0);

   //--- recalcula tudo so na primeira vez ou em barra nova (nunca trava o grafico)
   bool novaBarra = (gUltimaBarra != time[rates_total - 1]);
   if(prev_calculated > 0 && !novaBarra)
     {
      DesenhaCena(time, high, low, close, rates_total);
      return(rates_total);
     }
   gUltimaBarra = time[rates_total - 1];

   int n = rates_total;

   //--- ATR de Wilder
   ArrayResize(gAtr, n);
   double somaTr = 0.0;
   for(int i = 0; i < n; i++)
     {
      double tr;
      if(i == 0) tr = high[i] - low[i];
      else
        {
         double h1 = close[i - 1];
         tr = MathMax(high[i] - low[i], MathMax(MathAbs(high[i] - h1), MathAbs(low[i] - h1)));
        }
      if(i < InpATRPeriodo) { somaTr += tr; gAtr[i] = somaTr / (double)(i + 1); }
      else                  { gAtr[i] = (gAtr[i - 1] * (InpATRPeriodo - 1) + tr) / (double)InpATRPeriodo; }
     }

   //--- mare (EMA) + espuma
   double alfa = 2.0 / (InpMarePeriodo + 1.0);
   for(int i = 0; i < n; i++)
     {
      if(i == 0) BufMare[i] = close[i];
      else       BufMare[i] = BufMare[i - 1] + alfa * (close[i] - BufMare[i - 1]);

      double esp = InpEspumaATR * gAtr[i];
      BufEspumaAlta[i]  = BufMare[i] + esp;
      BufEspumaBaixa[i] = BufMare[i] - esp;

      BufMareCor[i] = (i > 0 && BufMare[i] >= BufMare[i - 1]) ? 0.0 : 1.0;

      BufOndaAlta[i]  = 0.0;
      BufOndaBaixa[i] = 0.0;
     }
   gTideVolt = BufMare[n - 1];

   //--- ondas: fractais confirmados (sem repintar - so ate n-1-frag)
   int frag = InpOndaFragmento;
   if(frag < 1) frag = 1;
   int tipoAnterior = 0;      // +1 topo, -1 fundo
   int idxAnterior  = -1;
   double prcAnterior = 0.0;

   for(int i = frag; i < n - frag; i++)
     {
      bool ehTopo  = true;
      bool ehFundo = true;
      for(int k = 1; k <= frag; k++)
        {
         if(high[i] < high[i - k] || high[i] < high[i + k]) ehTopo  = false;
         if(low[i]  > low[i - k]  || low[i]  > low[i + k])  ehFundo = false;
        }

      int tipo = 0;
      double prc = 0.0;
      if(ehTopo && ehFundo)  { continue; }
      if(ehTopo)             { tipo = 1;  prc = high[i]; }
      else if(ehFundo)       { tipo = -1; prc = low[i];  }
      if(tipo == 0) continue;
      if(tipo == tipoAnterior) continue;   // exige alternancia topo/fundo

      if(tipo == 1) BufOndaAlta[i]  = prc;
      else          BufOndaBaixa[i] = prc;

      if(idxAnterior >= 0)
        {
         if(tipoAnterior == 1) BufOndaAlta[idxAnterior]  = prcAnterior;
         else                  BufOndaBaixa[idxAnterior] = prcAnterior;
        }
      idxAnterior  = i;
      prcAnterior  = prc;
      tipoAnterior = tipo;
     }

   DesenhaCena(time, high, low, close, rates_total);
   return(rates_total);
  }
//+------------------------------------------------------------------+
