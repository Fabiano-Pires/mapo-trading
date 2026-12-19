//+------------------------------------------------------------------+
//|                                      BONECA_RUSSA_VISUAL_PRO.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                                      BONECA_RUSSA_VISUAL_PRO.mq5 |
//|           Boneca Russa Matrioshka PRO - Fabiano Correia Monteiro |
//|     Indicador Visual Fractal Puro (100% Tela para Janelas Macro) |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka PRO - Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "7.11"
#property description "Visualizador Fractal Puro (Macro + Subcamadas + S10) sem paineis de votacao ou ordens."
#property indicator_chart_window
#property indicator_plots 0

#include <Canvas\Canvas.mqh>

enum ENUM_BG_MODE { BG_CHART = 0, BG_CUSTOM = 1, BG_TRANSP = 2 };

//--- INPUTS VISUAIS -------------------------------------------------
input group "=== TIMEFRAMES (MATRIOSHKA) ==="
input bool            InpAutoTF            = true;       // Automatico (segue o TF do grafico)
input bool            InpIncluirTFGrafico  = false;      // Auto: incluir TF do grafico como camada
input ENUM_TIMEFRAMES InpManualMacro       = PERIOD_H1;  // Manual: TF macro

input group "=== VISUAL FRACTAL ==="
input int             InpQtdPrincipal      = 5;          // Candles macro (1 a 12)
input bool            InpMacroPreenchido   = true;       // Macro preenchido
input bool            InpMostrarPavios     = true;       // Mostrar pavios
input uchar           InpOpacidadeCheio    = 255;        // Opacidade dos corpos cheios
input bool            InpMostrarS10        = true;       // Camada de 10 segundos (macro <= M15)
input int             InpFonteLegenda      = 13;         // Fonte da legenda
input int             InpFonteData         = 10;         // Fonte da data/hora
input double          InpPassoZoomY        = 1.25;       // Passo do zoom vertical
input int             InpAlturaPct         = 100;        // Altura do painel (% do grafico)
input int             InpLarguraPct        = 100;        // Largura do painel (% do grafico)

input group "=== FUNDO ==="
input ENUM_BG_MODE    InpBgMode            = BG_CHART;   // Modo do fundo (BG_CHART = fundo solido limpo)
input color           InpCorFundo          = clrBlack;   // Cor do fundo (personalizada)
input uchar           InpFundoOpacidade    = 255;        // Opacidade do fundo personalizado
input color           InpCorTexto          = clrNONE;    // Cor do texto (clrNONE = automatica)
input color           InpCorBordaCheio     = clrBlack;   // Borda dos candles cheios

input group "=== CORES DAS CAMADAS ==="
input color           InpMacroAlta         = C'22,163,74';
input color           InpMacroBaixa        = C'220,38,38';
input color           InpSub1Alta          = C'16,120,55';
input color           InpSub1Baixa         = C'185,28,28';
input color           InpSub2Alta          = C'2,132,199';
input color           InpSub2Baixa         = C'217,119,6';
input color           InpMicroAlta         = C'14,165,233';
input color           InpMicroBaixa        = C'234,179,8';

//--- ESTADO ---------------------------------------------------------
CCanvas  ExtCanvas;
string   P = "BRV_" + IntegerToString(ChartID()) + "_";
bool     g_CanvasOk = false;

ENUM_TIMEFRAMES g_Base[] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_M30,
                              PERIOD_H1, PERIOD_H2, PERIOD_H4, PERIOD_H8,
                              PERIOD_D1, PERIOD_W1, PERIOD_MN1};

bool            g_Auto = true;
ENUM_TIMEFRAMES g_ManualTF = PERIOD_H1;
ENUM_TIMEFRAMES g_LTF[4];
int             g_LN = 0;
bool            g_ShowL[4];
color           g_ColUp[4], g_ColDn[4];

int      g_QtdCandles = 5, g_ShiftInicio = 0;
bool     g_MacroCheio = true, g_ShowPavios = true, g_ShowS10 = true;
ENUM_BG_MODE g_BgMode = BG_CHART;
double   g_ZoomY = 1.0;
int      g_TopY = 38, g_BotMargin = 42;
int      g_FontAdj = 0;
int      g_W = 0, g_H = 0, g_CvX = 0, g_CvY = 0, g_CvW = 0, g_CvH = 0;
int      g_WPct = 100, g_HPct = 100;
int      g_CandleX1[], g_CandleX2[];

#define NBTN_V 30
string   g_bn[NBTN_V];
int      g_bw[NBTN_V];
int      g_nb = 0;

string TFName(const ENUM_TIMEFRAMES tf)
  {
   string s = EnumToString(tf);
   StringReplace(s, "PERIOD_", "");
   return s;
  }

int IndiceBase(const ENUM_TIMEFRAMES tf)
  {
   for(int i = 0; i < ArraySize(g_Base); i++)
      if(g_Base[i] == tf) return i;
   return -1;
  }

color CorTextoAtual()
  {
   if(InpCorTexto != clrNONE) return InpCorTexto;
   color bg = (g_BgMode == BG_CUSTOM) ? InpCorFundo : (color)ChartGetInteger(0, CHART_COLOR_BACKGROUND);
   int r = (int)(bg & 0xFF), g = (int)((bg >> 8) & 0xFF), b = (int)((bg >> 16) & 0xFF);
   double lum = 0.299 * r + 0.587 * g + 0.114 * b;
   return (lum > 140.0) ? clrBlack : clrWhite;
  }

void ConstruirCamadas()
  {
   int nb = ArraySize(g_Base);
   g_LN = 0;
   if(g_Auto)
     {
      int s = PeriodSeconds(_Period);
      int im = nb - 1;
      for(int i = 0; i < nb; i++)
         if(PeriodSeconds(g_Base[i]) > s) { im = i; break; }
      g_LTF[g_LN++] = g_Base[im];
      if(InpIncluirTFGrafico && s < PeriodSeconds(g_Base[im]) && g_LN < 4)
         g_LTF[g_LN++] = _Period;
      int cnt = 0;
      for(int i = nb - 1; i >= 0 && cnt < 2 && g_LN < 4; i--)
         if(PeriodSeconds(g_Base[i]) < s) { g_LTF[g_LN++] = g_Base[i]; cnt++; }
     }
   else
     {
      int im = IndiceBase(g_ManualTF);
      if(im < 0) im = 3;
      g_LTF[g_LN++] = g_Base[im];
      for(int i = im - 1; i >= 0 && g_LN < 4; i--)
         g_LTF[g_LN++] = g_Base[i];
     }
  }

void CalcGeom()
  {
   g_W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   g_H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(g_W <= 0 || g_H <= 0) return;
   g_CvW = MathMax(200, g_W * g_WPct / 100);
   g_CvH = MathMax(120, g_H * g_HPct / 100);
   g_CvX = 0;
   g_CvY = g_H - g_CvH;
  }

void CriarCanvas()
  {
   CalcGeom();
   if(g_W <= 0 || g_H <= 0) return;
   string nm = P + "Canvas";
   if(!g_CanvasOk)
     {
      if(!ExtCanvas.CreateBitmapLabel(nm, g_CvX, g_CvY, g_CvW, g_CvH, COLOR_FORMAT_ARGB_NORMALIZE)) return;
      g_CanvasOk = true;
      ObjectSetInteger(0, nm, OBJPROP_ZORDER, 0);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
     }
   else
      ExtCanvas.Resize(g_CvW, g_CvH);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, g_CvX);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, g_CvY);
  }

void AddBtn(const string nome, const int w, const string texto)
  {
   if(g_nb >= NBTN_V) return;
   string obj = P + nome;
   ObjectCreate(0, obj, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, obj, OBJPROP_YSIZE, 22);
   ObjectSetString(0, obj, OBJPROP_TEXT, texto);
   ObjectSetString(0, obj, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, obj, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, C'35,39,46');
   ObjectSetInteger(0, obj, OBJPROP_BORDER_COLOR, C'70,75,85');
   ObjectSetInteger(0, obj, OBJPROP_ZORDER, 100);
   g_bn[g_nb] = nome; g_bw[g_nb] = w; g_nb++;
  }

void OrganizarBotoes()
  {
   int x0 = g_CvX + 8, x = x0, y = g_CvY + 6, maxX = g_CvX + g_CvW - 8;
   for(int i = 0; i < g_nb; i++)
     {
      string o = P + g_bn[i];
      if((g_bn[i] == "C2" && g_LN <= 1) || (g_bn[i] == "C3" && g_LN <= 2) || (g_bn[i] == "C4" && g_LN <= 3))
        { ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_NO_PERIODS); continue; }
      ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);
      if(x + g_bw[i] > maxX && x > x0) { x = x0; y += 25; }
      ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
      x += g_bw[i] + 3;
     }
   g_TopY = (y - g_CvY) + 28;
  }

void SetBtn(const string nome, const string txt, const color bg)
  {
   ObjectSetString(0, P + nome, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, P + nome, OBJPROP_BGCOLOR, bg);
  }

void AtualizarBotoes()
  {
   color on = C'25,115,60', off = C'70,70,75';
   SetBtn("TF", g_Auto ? "TF: AUTO" : "TF: " + TFName(g_ManualTF), g_Auto ? on : C'0,105,180');
   SetBtn("QTD", IntegerToString(g_QtdCandles), C'35,39,46');
   SetBtn("ATUAL", "ATUAL", g_ShiftInicio == 0 ? on : C'160,90,0');
   SetBtn("INV", g_MacroCheio ? "MACRO: CHEIO" : "MACRO: CONTORNO", g_MacroCheio ? C'130,60,160' : C'50,110,140');
   SetBtn("PAV", g_ShowPavios ? "PAVIO: ON" : "PAVIO: OFF", g_ShowPavios ? on : off);
   if(g_LN > 1) SetBtn("C2", TFName(g_LTF[1]) + (g_ShowL[1] ? ": ON" : ": OFF"), g_ShowL[1] ? on : off);
   if(g_LN > 2) SetBtn("C3", TFName(g_LTF[2]) + (g_ShowL[2] ? ": ON" : ": OFF"), g_ShowL[2] ? C'0,110,170' : off);
   if(g_LN > 3) SetBtn("C4", TFName(g_LTF[3]) + (g_ShowL[3] ? ": ON" : ": OFF"), g_ShowL[3] ? C'180,110,0' : off);
   SetBtn("S10", g_ShowS10 ? "S10: ON" : "S10: OFF", g_ShowS10 ? C'180,120,0' : off);
   SetBtn("BG", (g_BgMode == BG_CHART) ? "FUNDO: GRAF" : (g_BgMode == BG_CUSTOM ? "FUNDO: COR" : "FUNDO: TRANSP"), C'60,60,100');
   SetBtn("YR", StringFormat("Y:%.1fx", g_ZoomY), MathAbs(g_ZoomY - 1.0) < 0.001 ? C'35,39,46' : C'160,90,0');
   OrganizarBotoes();
  }

int PrecoParaY(const double preco, const double pMax, const double pMin, const int topY, const int botY)
  {
   if(pMax <= pMin) return (topY + botY) / 2;
   int y = topY + (int)MathRound(((pMax - preco) / (pMax - pMin)) * (botY - topY));
   return MathMax(topY, MathMin(botY, y));
  }

void DesenharCandle(int x1, int x2, double open, double high, double low, double close,
                    double pMax, double pMin, int topY, int botY,
                    color corAlta, color corBaixa, bool preenchido, int espLinha)
  {
   if(x2 < x1) return;
   bool alta = (close >= open);
   color cor = alta ? corAlta : corBaixa;
   uint colLinha = ColorToARGB(cor, 255);
   uint colCorpo = ColorToARGB(cor, InpOpacidadeCheio);
   int yOpen = PrecoParaY(open, pMax, pMin, topY, botY);
   int yClose = PrecoParaY(close, pMax, pMin, topY, botY);
   int yHigh = PrecoParaY(high, pMax, pMin, topY, botY);
   int yLow = PrecoParaY(low, pMax, pMin, topY, botY);
   int yTop = MathMin(yOpen, yClose), yBot = MathMax(yOpen, yClose);
   if(yBot - yTop < 2) yBot = yTop + 2;
   if(x2 - x1 < 2) { ExtCanvas.LineVertical(x1, yHigh, yLow, colLinha); return; }
   if(g_ShowPavios)
     {
      int xMid = (x1 + x2) / 2;
      if(preenchido) ExtCanvas.LineVertical(xMid, yHigh, yLow, colLinha);
      else
        {
         if(yHigh < yTop) ExtCanvas.LineVertical(xMid, yHigh, yTop, colLinha);
         if(yLow > yBot)  ExtCanvas.LineVertical(xMid, yBot, yLow, colLinha);
        }
     }
   if(preenchido)
     {
      ExtCanvas.FillRectangle(x1, yTop, x2, yBot, colCorpo);
      ExtCanvas.Rectangle(x1, yTop, x2, yBot, ColorToARGB(InpCorBordaCheio, 160));
     }
   else
      for(int b = 0; b < espLinha; b++)
         if(x1 + b < x2 - b && yTop + b < yBot - b)
            ExtCanvas.Rectangle(x1 + b, yTop + b, x2 - b, yBot - b, colLinha);
  }

void DesenharCamadaS10(datetime tInicio, datetime tFim, int secMacro, int xStart, int xEnd,
                       double pMax, double pMin, int topY, int botY, bool preenchido)
  {
   if(secMacro <= 0 || xEnd <= xStart) return;
   double pxs = (double)(xEnd - xStart) / (double)secMacro;
   if(pxs * 10.0 < 2.0) return;
   MqlTick ticks[];
   int total = CopyTicksRange(_Symbol, ticks, COPY_TICKS_INFO, (ulong)tInicio * 1000, (ulong)tFim * 1000);
   if(total <= 0 || total > 300000 || ArraySize(ticks) < total) return;
   int idx = 0;
   while(idx < total)
     {
      long b10 = ((long)ticks[idx].time / 10) * 10;
      double o = ticks[idx].bid, h = o, l = o, c = o;
      while(idx < total && ((long)ticks[idx].time / 10) * 10 == b10)
        {
         double pr = ticks[idx].bid;
         if(pr > 0) { if(pr > h) h = pr; if(pr < l) l = pr; c = pr; }
         idx++;
        }
      int seg = (int)(b10 - (long)tInicio);
      if(seg >= 0 && seg < secMacro)
        {
         int bx1 = xStart + (int)MathRound(seg * pxs);
         int bx2 = xStart + (int)MathRound((seg + 10) * pxs) - 1;
         if(bx2 >= bx1)
            DesenharCandle(bx1, bx2, o, h, l, c, pMax, pMin, topY, botY, g_ColUp[3], g_ColDn[3], preenchido, 1);
        }
     }
  }

void DesenharTudo()
  {
   if(!g_CanvasOk || g_CvW <= 0 || g_CvH <= 0) return;
   uint bgArgb = (g_BgMode == BG_TRANSP) ? 0 : (g_BgMode == BG_CUSTOM ? ColorToARGB(InpCorFundo, InpFundoOpacidade)
                 : ColorToARGB((color)ChartGetInteger(0, CHART_COLOR_BACKGROUND), 255));
   ExtCanvas.Erase(bgArgb);
   color corTxt = CorTextoAtual();
   if(g_LN <= 0) { ExtCanvas.Update(); return; }

   ENUM_TIMEFRAMES tfMacro = g_LTF[0];
   int secMacro = PeriodSeconds(tfMacro);
   if(secMacro <= 0) { ExtCanvas.Update(); return; }

   MqlRates macroRates[];
   ArraySetAsSeries(macroRates, true);
   int copied = CopyRates(_Symbol, tfMacro, g_ShiftInicio, g_QtdCandles, macroRates);
   if(copied <= 0 || ArraySize(macroRates) < copied) { ExtCanvas.Update(); return; }

   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = 0; i < copied; i++)
     {
      if(macroRates[i].high > pMax) pMax = macroRates[i].high;
      if(macroRates[i].low < pMin) pMin = macroRates[i].low;
     }
   double margem = (pMax - pMin) * 0.05;
   if(margem <= 0) margem = _Point * 10;
   pMax += margem; pMin -= margem;
   if(MathAbs(g_ZoomY - 1.0) > 0.001)
     {
      double centro = macroRates[0].close;
      double meia = (pMax - pMin) / 2.0 / g_ZoomY;
      pMax = centro + meia; pMin = centro - meia;
     }

   int topY = g_TopY, botY = g_CvH - g_BotMargin;
   if(botY - topY < 40) { ExtCanvas.Update(); return; }
   int margemX = 18;
   int areaLargura = MathMax(1, g_CvW - margemX * 2);
   int gap = (copied > 1) ? 10 : 0;
   int larguraMacro = (areaLargura - gap * (copied - 1)) / copied;
   if(larguraMacro < 6) { ExtCanvas.Update(); return; }
   ArrayResize(g_CandleX1, copied);
   ArrayResize(g_CandleX2, copied);

   bool cheio[4];
   cheio[0] = g_MacroCheio;
   for(int k = 1; k < 4; k++) cheio[k] = !cheio[k - 1];

   for(int idx = 0; idx < copied; idx++)
     {
      int mIdx = copied - 1 - idx;
      if(mIdx < 0 || mIdx >= copied) continue;
      datetime tInicio = macroRates[mIdx].time;
      datetime tFim = tInicio + secMacro;
      int x1 = margemX + idx * (larguraMacro + gap);
      int x2 = x1 + larguraMacro;
      g_CandleX1[idx] = x1; g_CandleX2[idx] = x2;

      string lbl = (secMacro >= 86400) ? TimeToString(tInicio, TIME_DATE) : TimeToString(tInicio, TIME_DATE | TIME_MINUTES);
      ExtCanvas.FontSet("Segoe UI", MathMax(7, InpFonteData + g_FontAdj), FW_BOLD);
      ExtCanvas.TextOut(x1 + 4, botY + 5, lbl, ColorToARGB(corTxt, 220));

      if(cheio[0])
         DesenharCandle(x1, x2, macroRates[mIdx].open, macroRates[mIdx].high, macroRates[mIdx].low,
                        macroRates[mIdx].close, pMax, pMin, topY, botY, g_ColUp[0], g_ColDn[0], true, 3);

      int xs = x1 + 4, xe = x2 - 4;
      double pxs = (double)(xe - xs) / (double)secMacro;
      int ultimaAtiva = 0;
      for(int k = 1; k < g_LN && k < 4; k++)
        {
         if(!g_ShowL[k]) continue;
         int ts = PeriodSeconds(g_LTF[k]);
         if(ts <= 0 || ts >= secMacro || pxs * ts < 1.0) continue;
         MqlRates r[];
         int n = CopyRates(_Symbol, g_LTF[k], tInicio, tFim - 1, r);
         if(n <= 0 || ArraySize(r) < n) continue;
         ultimaAtiva = k;
         for(int i = 0; i < n; i++)
           {
            int sx1 = xs + (int)MathRound((double)(r[i].time - tInicio) * pxs);
            int sx2 = xs + (int)MathRound((double)(r[i].time + ts - tInicio) * pxs) - 1;
            DesenharCandle(sx1, sx2, r[i].open, r[i].high, r[i].low, r[i].close, pMax, pMin, topY, botY,
                           g_ColUp[k], g_ColDn[k], cheio[k], (k == 1 ? 2 : 1));
           }
        }
      if(g_ShowS10 && secMacro <= 900 && ultimaAtiva >= 0 && ultimaAtiva < 4)
         DesenharCamadaS10(tInicio, tFim, secMacro, xs, xe, pMax, pMin, topY, botY, !cheio[ultimaAtiva]);
      if(!cheio[0])
         DesenharCandle(x1, x2, macroRates[mIdx].open, macroRates[mIdx].high, macroRates[mIdx].low,
                        macroRates[mIdx].close, pMax, pMin, topY, botY, g_ColUp[0], g_ColDn[0], false, 3);
     }

   // Legenda
   int lx = margemX, ly = botY + 20;
   ExtCanvas.FontSet("Segoe UI", MathMax(9, InpFonteLegenda + g_FontAdj), FW_BOLD);
   for(int k = 0; k < g_LN && k < 4; k++)
     {
      if(k > 0 && !g_ShowL[k]) continue;
      string nm = TFName(g_LTF[k]);
      ExtCanvas.TextOut(lx, ly, nm, ColorToARGB(g_ColUp[k], 255));
      lx += ExtCanvas.TextWidth(nm) + 12;
     }
   ExtCanvas.Update();
  }

int OnInit()
  {
   g_QtdCandles = MathMax(1, MathMin(12, InpQtdPrincipal));
   g_MacroCheio = InpMacroPreenchido;
   g_ShowPavios = InpMostrarPavios;
   g_ShowS10    = InpMostrarS10;
   g_BgMode     = InpBgMode;
   g_Auto       = InpAutoTF;
   g_ManualTF   = InpManualMacro;
   g_WPct       = InpLarguraPct;
   g_HPct       = InpAlturaPct;

   for(int k = 0; k < 4; k++) g_ShowL[k] = true;
   g_ColUp[0] = InpMacroAlta; g_ColDn[0] = InpMacroBaixa;
   g_ColUp[1] = InpSub1Alta;  g_ColDn[1] = InpSub1Baixa;
   g_ColUp[2] = InpSub2Alta;  g_ColDn[2] = InpSub2Baixa;
   g_ColUp[3] = InpMicroAlta; g_ColDn[3] = InpMicroBaixa;

   ConstruirCamadas();
   CriarCanvas();

   g_nb = 0;
   AddBtn("TF", 76, "TF: AUTO");
   AddBtn("NDN", 32, "TF-"); AddBtn("NUP", 32, "TF+");
   AddBtn("Q1", 24, "1"); AddBtn("Q2", 24, "2"); AddBtn("Q3", 24, "3"); AddBtn("Q5", 24, "5");
   AddBtn("MENOS", 22, "-"); AddBtn("QTD", 32, "5"); AddBtn("MAIS", 22, "+");
   AddBtn("ANT", 24, "<"); AddBtn("ATUAL", 46, "ATUAL"); AddBtn("PROX", 24, ">");
   AddBtn("INV", 112, "MACRO: CHEIO");
   AddBtn("PAV", 70, "PAVIO: ON");
   AddBtn("C2", 58, "-"); AddBtn("C3", 58, "-"); AddBtn("C4", 58, "-");
   AddBtn("S10", 58, "S10: ON");
   AddBtn("BG", 90, "FUNDO: GRAF");
   AddBtn("YM", 26, "Y-"); AddBtn("YR", 54, "Y:1.0x"); AddBtn("YP", 26, "Y+");

   AtualizarBotoes();
   DesenharTudo();
   EventSetMillisecondTimer(400);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ExtCanvas.Destroy();
   ObjectsDeleteAll(0, P);
   ChartRedraw();
  }

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
  {
   DesenharTudo();
   return rates_total;
  }

void OnTimer() { DesenharTudo(); }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE)
     {
      CriarCanvas();
      if(g_Auto) ConstruirCamadas();
      AtualizarBotoes();
      DesenharTudo();
     }
   else if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(StringFind(sparam, P) != 0) return;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      string b = StringSubstr(sparam, StringLen(P));
      if(b == "TF") { g_Auto = !g_Auto; ConstruirCamadas(); }
      else if(b == "NUP" || b == "NDN")
        {
         int im = IndiceBase(g_LTF[0]) + (b == "NUP" ? 1 : -1);
         if(im >= 0 && im < ArraySize(g_Base)) { g_Auto = false; g_ManualTF = g_Base[im]; ConstruirCamadas(); }
        }
      else if(b == "Q1") g_QtdCandles = 1;
      else if(b == "Q2") g_QtdCandles = 2;
      else if(b == "Q3") g_QtdCandles = 3;
      else if(b == "Q5") g_QtdCandles = 5;
      else if(b == "MENOS") g_QtdCandles = MathMax(1, g_QtdCandles - 1);
      else if(b == "MAIS")  g_QtdCandles = MathMin(12, g_QtdCandles + 1);
      else if(b == "ANT")   g_ShiftInicio++;
      else if(b == "PROX")  g_ShiftInicio = MathMax(0, g_ShiftInicio - 1);
      else if(b == "ATUAL") g_ShiftInicio = 0;
      else if(b == "INV")   g_MacroCheio = !g_MacroCheio;
      else if(b == "PAV")   g_ShowPavios = !g_ShowPavios;
      else if(b == "C2")    g_ShowL[1] = !g_ShowL[1];
      else if(b == "C3")    g_ShowL[2] = !g_ShowL[2];
      else if(b == "C4")    g_ShowL[3] = !g_ShowL[3];
      else if(b == "S10")   g_ShowS10 = !g_ShowS10;
      else if(b == "BG")    g_BgMode = (ENUM_BG_MODE)(((int)g_BgMode + 1) % 3);
      else if(b == "YP")    g_ZoomY = MathMin(20.0, g_ZoomY * InpPassoZoomY);
      else if(b == "YM")    g_ZoomY = MathMax(0.4, g_ZoomY / InpPassoZoomY);
      else if(b == "YR")    g_ZoomY = 1.0;
      AtualizarBotoes();
      DesenharTudo();
     }
  }
//+------------------------------------------------------------------+