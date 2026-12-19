//+------------------------------------------------------------------+
//|                              BONECA_RUSSA_CANDLE_DIVISION_V3.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                                   BonecaRussa_Fractal_V3.mq5     |
//|         Anatomia Fractal Intercalada (Preenchido <-> Contorno)   |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Fractal V3"
#property version   "3.00"
#property indicator_chart_window
#property indicator_plots 0

#include <Canvas\Canvas.mqh>

//--- Parâmetros de Entrada (Inputs)
input group "=== CONFIGURAÇÃO VISUAL ==="
input int      InpQtdPrincipal     = 5;          // Quantidade de candles principais (1 a 12)
input bool     InpMacroPreenchido  = false;      // True: Macro Preenchido / False: Macro Só Contorno
input bool     InpMostrarPavios    = true;       // Mostrar pavios (Máx/Mín) em todas as camadas?
input bool     InpOcultarCandlesMT = true;       // Ocultar candles padrão do gráfico?
input color    InpCorFundo         = clrWhite;   // Cor de fundo da tela

input group "=== CORES MACRO (CAMADA 1 - EX: D1) ==="
input color    InpMacroAlta        = C'22,163,74';   // Verde Macro
input color    InpMacroBaixa       = C'220,38,38';   // Vermelho Macro

input group "=== CORES SUBDIVISÃO 1 (CAMADA 2 - EX: H4) ==="
input color    InpSub1Alta         = C'16,120,55';   // Verde Escuro Sub 1
input color    InpSub1Baixa        = C'185,28,28';   // Vermelho Escuro Sub 1

input group "=== CORES SUBDIVISÃO 2 (CAMADA 3 - EX: H1 / M15) ==="
input color    InpSub2Alta         = C'2,132,199';   // Azul Sub 2
input color    InpSub2Baixa        = C'217,119,6';   // Laranja/Ouro Sub 2

input group "=== CORES MICRO (CAMADA 4 - EX: M5 / M1 / S10) ==="
input color    InpMicroAlta        = C'14,165,233';  // Azul Claro Micro
input color    InpMicroBaixa       = C'234,179,8';   // Amarelo Micro

//--- Variáveis Globais
CCanvas  ExtCanvas;
string   Prefixo = "BR3_UI_";

ENUM_TIMEFRAMES g_TFList[] = {PERIOD_D1, PERIOD_H12, PERIOD_H8, PERIOD_H6, PERIOD_H4, PERIOD_H1, PERIOD_M30, PERIOD_M15, PERIOD_M5, PERIOD_M1};
string          g_TFNames[] = {"D1", "H12", "H8", "H6", "H4", "H1", "M30", "M15", "M5", "M1"};

int      g_IdxMacro       = 0;      // 0=D1, 4=H4, 5=H1, 7=M15, 8=M5, 9=M1
int      g_QtdCandles     = 5;
int      g_ShiftInicio    = 0;

bool     g_MacroCheio     = false;  // Intercalação: false = Macro Contorno -> Sub1 Cheio -> Sub2 Contorno -> Micro Cheio
bool     g_ShowPavios     = true;
bool     g_ShowSub1       = true;   // Ex: H4 dentro de D1
bool     g_ShowSub2       = true;   // Ex: H1 ou M15
bool     g_ShowSub3       = true;   // Ex: M5 ou M1
bool     g_ShowS10        = true;   // 10 Segundos

int      g_Width = 0, g_Height = 0;
int      g_CandleX1[], g_CandleX2[];

//+------------------------------------------------------------------+
//| Inicialização                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   g_QtdCandles = MathMax(1, MathMin(12, InpQtdPrincipal));
   g_MacroCheio = InpMacroPreenchido;
   g_ShowPavios = InpMostrarPavios;

   if(InpOcultarCandlesMT)
   {
      ChartSetInteger(0, CHART_SHOW_GRID, false);
      ChartSetInteger(0, CHART_SHOW_OHLC, false);
      ChartSetInteger(0, CHART_COLOR_BACKGROUND, InpCorFundo);
      ChartSetInteger(0, CHART_COLOR_FOREGROUND, clrBlack);
      ChartSetInteger(0, CHART_COLOR_CHART_UP, InpCorFundo);
      ChartSetInteger(0, CHART_COLOR_CHART_DOWN, InpCorFundo);
      ChartSetInteger(0, CHART_COLOR_CANDLE_BULL, InpCorFundo);
      ChartSetInteger(0, CHART_COLOR_CANDLE_BEAR, InpCorFundo);
      ChartSetInteger(0, CHART_COLOR_CHART_LINE, InpCorFundo);
   }

   CriarCanvas();
   CriarPainel();
   EventSetMillisecondTimer(400);
   DesenharTudo();
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ExtCanvas.Destroy();
   ObjectsDeleteAll(0, Prefixo);
   ChartRedraw();
}

int OnCalculate(const int rates_total, const int prev_calculated,
                const datetime &time[], const double &open[], const double &high[],
                const double &low[], const double &close[], const long &tick_volume[],
                const long &volume[], const int &spread[])
{
   return(rates_total);
}

void OnTimer()
{
   DesenharTudo();
}

//+------------------------------------------------------------------+
//| Eventos de Clique                                                |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_CHART_CHANGE)
   {
      CriarCanvas();
      DesenharTudo();
   }
   else if(id == CHARTEVENT_OBJECT_CLICK)
   {
      if(StringFind(sparam, Prefixo) != 0) return;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);

      if(sparam == Prefixo + "BTN_TF")
      {
         if(g_IdxMacro == 0) g_IdxMacro = 4;      // D1 -> H4
         else if(g_IdxMacro == 4) g_IdxMacro = 5; // H4 -> H1
         else if(g_IdxMacro == 5) g_IdxMacro = 7; // H1 -> M15
         else if(g_IdxMacro == 7) g_IdxMacro = 8; // M15 -> M5
         else if(g_IdxMacro == 8) g_IdxMacro = 9; // M5 -> M1
         else g_IdxMacro = 0;                     // M1 -> D1
         g_ShiftInicio = 0;
      }
      else if(sparam == Prefixo + "BTN_Q1")    { g_QtdCandles = 1; }
      else if(sparam == Prefixo + "BTN_Q2")    { g_QtdCandles = 2; }
      else if(sparam == Prefixo + "BTN_Q3")    { g_QtdCandles = 3; }
      else if(sparam == Prefixo + "BTN_Q5")    { g_QtdCandles = 5; }
      else if(sparam == Prefixo + "BTN_MENOS") { g_QtdCandles = MathMax(1, g_QtdCandles - 1); }
      else if(sparam == Prefixo + "BTN_MAIS")  { g_QtdCandles = MathMin(12, g_QtdCandles + 1); }
      else if(sparam == Prefixo + "BTN_ANT")   { g_ShiftInicio++; }
      else if(sparam == Prefixo + "BTN_PROX")  { g_ShiftInicio = MathMax(0, g_ShiftInicio - 1); }
      else if(sparam == Prefixo + "BTN_ATUAL") { g_ShiftInicio = 0; }
      else if(sparam == Prefixo + "BTN_INV")   { g_MacroCheio = !g_MacroCheio; }
      else if(sparam == Prefixo + "BTN_PAVIO") { g_ShowPavios = !g_ShowPavios; }
      else if(sparam == Prefixo + "BTN_C2")    { g_ShowSub1 = !g_ShowSub1; }
      else if(sparam == Prefixo + "BTN_C3")    { g_ShowSub2 = !g_ShowSub2; }
      else if(sparam == Prefixo + "BTN_C4")    { g_ShowSub3 = !g_ShowSub3; }
      else if(sparam == Prefixo + "BTN_S10")   { g_ShowS10 = !g_ShowS10; }

      AtualizarTextosPainel();
      DesenharTudo();
   }
   else if(id == CHARTEVENT_CLICK)
   {
      int clickX = (int)lparam;
      int clickY = (int)dparam;
      if(clickY > 45 && clickY < g_Height - 30)
      {
         int total = ArraySize(g_CandleX1);
         for(int i = 0; i < total; i++)
         {
            if(clickX >= g_CandleX1[i] && clickX <= g_CandleX2[i])
            {
               if(g_QtdCandles > 1)
               {
                  g_ShiftInicio = g_ShiftInicio + (total - 1 - i);
                  g_QtdCandles = 1;
               }
               else if(g_IdxMacro < ArraySize(g_TFList) - 1)
               {
                  g_IdxMacro = (g_IdxMacro == 0) ? 4 : g_IdxMacro + 1;
                  g_QtdCandles = 6;
                  g_ShiftInicio = 0;
               }
               AtualizarTextosPainel();
               DesenharTudo();
               break;
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Canvas e Painel                                                  |
//+------------------------------------------------------------------+
void CriarCanvas()
{
   int w = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int h = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(w <= 0 || h <= 0) return;

   if(w != g_Width || h != g_Height)
   {
      g_Width = w;
      g_Height = h;
      ExtCanvas.Destroy();
      ExtCanvas.CreateBitmapLabel(Prefixo + "Canvas", 0, 0, g_Width, g_Height, COLOR_FORMAT_ARGB_NORMALIZE);
      ObjectSetInteger(0, Prefixo + "Canvas", OBJPROP_BACK, false);
      ObjectSetInteger(0, Prefixo + "Canvas", OBJPROP_ZORDER, 0);
      ObjectSetInteger(0, Prefixo + "Canvas", OBJPROP_SELECTABLE, false);
      ObjectSetString(0, Prefixo + "Canvas", OBJPROP_TOOLTIP, "\n");
   }
}

void CriarBotao(string nome, int x, int y, int w, int h, string texto)
{
   string obj = Prefixo + nome;
   ObjectCreate(0, obj, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, obj, OBJPROP_YSIZE, h);
   ObjectSetString(0, obj, OBJPROP_TEXT, texto);
   ObjectSetString(0, obj, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, obj, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, C'35,39,46');
   ObjectSetInteger(0, obj, OBJPROP_BORDER_COLOR, C'70,75,85');
   ObjectSetInteger(0, obj, OBJPROP_ZORDER, 100);
}

void CriarPainel()
{
   int y = 8, h = 24, x = 10;
   CriarBotao("BTN_TF",    x, y, 72, h, "TF: D1");      x += 75;
   CriarBotao("BTN_Q1",    x, y, 24, h, "1");           x += 26;
   CriarBotao("BTN_Q2",    x, y, 24, h, "2");           x += 26;
   CriarBotao("BTN_Q3",    x, y, 24, h, "3");           x += 26;
   CriarBotao("BTN_Q5",    x, y, 24, h, "5");           x += 28;
   CriarBotao("BTN_MENOS", x, y, 22, h, "-");           x += 24;
   CriarBotao("BTN_QTD",   x, y, 36, h, "5");           x += 38;
   CriarBotao("BTN_MAIS",  x, y, 22, h, "+");           x += 28;

   CriarBotao("BTN_ANT",   x, y, 26, h, "<");           x += 28;
   CriarBotao("BTN_ATUAL", x, y, 48, h, "ATUAL");       x += 50;
   CriarBotao("BTN_PROX",  x, y, 26, h, ">");           x += 32;

   CriarBotao("BTN_INV",   x, y, 118, h, "MACRO: CONTORNO"); x += 121;
   CriarBotao("BTN_PAVIO", x, y, 74,  h, "PAVIO: ON");       x += 77;
   CriarBotao("BTN_C2",    x, y, 56,  h, "H4: ON");          x += 59;
   CriarBotao("BTN_C3",    x, y, 56,  h, "H1: ON");          x += 59;
   CriarBotao("BTN_C4",    x, y, 64,  h, "M15: ON");         x += 67;
   CriarBotao("BTN_S10",   x, y, 60,  h, "S10: ON");

   AtualizarTextosPainel();
}

void AtualizarTextosPainel()
{
   ObjectSetString(0, Prefixo + "BTN_TF", OBJPROP_TEXT, "TF: " + g_TFNames[g_IdxMacro]);
   ObjectSetInteger(0, Prefixo + "BTN_TF", OBJPROP_BGCOLOR, C'0,105,180');
   ObjectSetString(0, Prefixo + "BTN_QTD", OBJPROP_TEXT, IntegerToString(g_QtdCandles));
   ObjectSetInteger(0, Prefixo + "BTN_ATUAL", OBJPROP_BGCOLOR, g_ShiftInicio == 0 ? C'25,115,60' : C'160,90,0');

   ObjectSetString(0, Prefixo + "BTN_INV", OBJPROP_TEXT, g_MacroCheio ? "MACRO: CHEIO" : "MACRO: CONTORNO");
   ObjectSetInteger(0, Prefixo + "BTN_INV", OBJPROP_BGCOLOR, g_MacroCheio ? C'130,60,160' : C'50,110,140');

   ObjectSetString(0, Prefixo + "BTN_PAVIO", OBJPROP_TEXT, g_ShowPavios ? "PAVIO: ON" : "PAVIO: OFF");
   ObjectSetInteger(0, Prefixo + "BTN_PAVIO", OBJPROP_BGCOLOR, g_ShowPavios ? C'25,115,60' : C'70,70,75');

   // Atualiza nomes dinâmicos das camadas conforme o TF Principal escolhido
   string n2 = "SUB1", n3 = "SUB2", n4 = "MICRO";
   ENUM_TIMEFRAMES tf = g_TFList[g_IdxMacro];
   if(tf == PERIOD_D1)       { n2 = "H4";  n3 = "H1";  n4 = "M15"; }
   else if(tf == PERIOD_H4)  { n2 = "H1";  n3 = "M15"; n4 = "M5";  }
   else if(tf == PERIOD_H1)  { n2 = "M15"; n3 = "M5";  n4 = "M1";  }
   else if(tf == PERIOD_M15) { n2 = "M5";  n3 = "M1";  n4 = "-";   }
   else if(tf == PERIOD_M5)  { n2 = "M1";  n3 = "-";   n4 = "-";   }
   else if(tf == PERIOD_M1)  { n2 = "-";   n3 = "-";   n4 = "-";   }

   ObjectSetString(0, Prefixo + "BTN_C2", OBJPROP_TEXT, n2 + (g_ShowSub1 ? ": ON" : ": OFF"));
   ObjectSetInteger(0, Prefixo + "BTN_C2", OBJPROP_BGCOLOR, g_ShowSub1 ? C'25,115,60' : C'70,70,75');

   ObjectSetString(0, Prefixo + "BTN_C3", OBJPROP_TEXT, n3 + (g_ShowSub2 ? ": ON" : ": OFF"));
   ObjectSetInteger(0, Prefixo + "BTN_C3", OBJPROP_BGCOLOR, g_ShowSub2 ? C'0,110,170' : C'70,70,75');

   ObjectSetString(0, Prefixo + "BTN_C4", OBJPROP_TEXT, n4 + (g_ShowSub3 ? ": ON" : ": OFF"));
   ObjectSetInteger(0, Prefixo + "BTN_C4", OBJPROP_BGCOLOR, g_ShowSub3 ? C'180,110,0' : C'70,70,75');

   ObjectSetString(0, Prefixo + "BTN_S10", OBJPROP_TEXT, g_ShowS10 ? "S10: ON" : "S10: OFF");
   ObjectSetInteger(0, Prefixo + "BTN_S10", OBJPROP_BGCOLOR, g_ShowS10 ? C'180,120,0' : C'70,70,75');
}

//+------------------------------------------------------------------+
//| Desenha Candle Intercalado (Preenchido OU Só Contorno) + Pavio   |
//+------------------------------------------------------------------+
int PrecoParaY(double preco, double pMax, double pMin, int topY, int botY)
{
   if(pMax <= pMin) return (topY + botY) / 2;
   double ratio = (pMax - preco) / (pMax - pMin);
   return topY + (int)MathRound(ratio * (botY - topY));
}

void DesenharCandleIntercalado(int x1, int x2, double open, double high, double low, double close,
                               double pMax, double pMin, int topY, int botY,
                               color corAlta, color corBaixa, bool preenchido, int espLinha)
{
   if(x2 <= x1 + 1) return;

   bool alta = (close >= open);
   color corAtiva = alta ? corAlta : corBaixa;
   uint colMain   = ColorToARGB(corAtiva, 255);

   int yOpen  = PrecoParaY(open,  pMax, pMin, topY, botY);
   int yClose = PrecoParaY(close, pMax, pMin, topY, botY);
   int yTop   = MathMin(yOpen, yClose);
   int yBot   = MathMax(yOpen, yClose);
   if(yBot - yTop < 2) yBot = yTop + 2;

   // 1. Pavios (Máxima e Mínima)
   if(g_ShowPavios)
   {
      int yHigh = PrecoParaY(high, pMax, pMin, topY, botY);
      int yLow  = PrecoParaY(low,  pMax, pMin, topY, botY);
      int xMid  = (x1 + x2) / 2;

      for(int w = 0; w < MathMax(1, espLinha - 1); w++)
      {
         int offset = (w == 0) ? 0 : ((w % 2 == 1) ? 1 : -1);
         if(preenchido)
         {
            // Se o corpo é preenchido, desenha o pavio completo por trás
            ExtCanvas.LineVertical(xMid + offset, yHigh, yLow, colMain);
         }
         else
         {
            // Se o corpo é só contorno (transparente por dentro), desenha o pavio só para fora do corpo
            // para não cruzar o meio dos candles menores
            if(yHigh < yTop) ExtCanvas.LineVertical(xMid + offset, yHigh, yTop, colMain);
            if(yLow  > yBot) ExtCanvas.LineVertical(xMid + offset, yBot, yLow, colMain);
         }
      }
   }

   // 2. Corpo: Preenchido com cor OU Só Contorno
   if(preenchido)
   {
      ExtCanvas.FillRectangle(x1, yTop, x2, yBot, colMain);
      // Borda sutil para separar candles vizinhos da mesma cor
      uint colBordaFina = ColorToARGB(clrBlack, 180);
      ExtCanvas.Rectangle(x1, yTop, x2, yBot, colBordaFina);
   }
   else
   {
      for(int b = 0; b < espLinha; b++)
      {
         if(x1 + b < x2 - b && yTop + b < yBot - b)
            ExtCanvas.Rectangle(x1 + b, yTop + b, x2 - b, yBot - b, colMain);
      }
   }
}

//+------------------------------------------------------------------+
//| Hierarquia Automática das Camadas Internas                       |
//+------------------------------------------------------------------+
void ObterHierarquia(ENUM_TIMEFRAMES tfMacro,
                     ENUM_TIMEFRAMES &tf2, int &slots2,
                     ENUM_TIMEFRAMES &tf3, int &slots3,
                     ENUM_TIMEFRAMES &tf4, int &slots4)
{
   tf2 = PERIOD_CURRENT; slots2 = 0;
   tf3 = PERIOD_CURRENT; slots3 = 0;
   tf4 = PERIOD_CURRENT; slots4 = 0;

   if(tfMacro == PERIOD_D1)
   {
      tf2 = PERIOD_H4;  slots2 = 6;
      tf3 = PERIOD_H1;  slots3 = 24;
      tf4 = PERIOD_M15; slots4 = 96;
   }
   else if(tfMacro == PERIOD_H4)
   {
      tf2 = PERIOD_H1;  slots2 = 4;
      tf3 = PERIOD_M15; slots3 = 16;
      tf4 = PERIOD_M5;  slots4 = 48;
   }
   else if(tfMacro == PERIOD_H1)
   {
      tf2 = PERIOD_M15; slots2 = 4;
      tf3 = PERIOD_M5;  slots3 = 12;
      tf4 = PERIOD_M1;  slots4 = 60;
   }
   else if(tfMacro == PERIOD_M15)
   {
      tf2 = PERIOD_M5;  slots2 = 3;
      tf3 = PERIOD_M1;  slots3 = 15;
   }
   else if(tfMacro == PERIOD_M5)
   {
      tf2 = PERIOD_M1;  slots2 = 5;
   }
}

//+------------------------------------------------------------------+
//| Renderização Principal                                           |
//+------------------------------------------------------------------+
void DesenharTudo()
{
   if(g_Width <= 0 || g_Height <= 0) return;
   ExtCanvas.Erase(ColorToARGB(InpCorFundo, 255));

   ENUM_TIMEFRAMES tfMacro = g_TFList[g_IdxMacro];
   int secMacro = PeriodSeconds(tfMacro);

   MqlRates macroRates[];
   ArraySetAsSeries(macroRates, true);
   int copied = CopyRates(_Symbol, tfMacro, g_ShiftInicio, g_QtdCandles, macroRates);
   if(copied <= 0) { ExtCanvas.Update(); return; }

   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = 0; i < copied; i++)
   {
      if(macroRates[i].high > pMax) pMax = macroRates[i].high;
      if(macroRates[i].low  < pMin) pMin = macroRates[i].low;
   }
   double margem = (pMax - pMin) * 0.05;
   if(margem <= 0) margem = _Point * 10;
   pMax += margem;
   pMin -= margem;

   int topY = 44;
   int botY = g_Height - 28;
   int margemX = 24;
   int areaLargura = g_Width - (margemX * 2);
   int gap = (copied > 1) ? 12 : 0;
   int larguraMacro = (areaLargura - (gap * (copied - 1))) / copied;

   ArrayResize(g_CandleX1, copied);
   ArrayResize(g_CandleX2, copied);

   ENUM_TIMEFRAMES tf2, tf3, tf4;
   int slots2, slots3, slots4;
   ObterHierarquia(tfMacro, tf2, slots2, tf3, slots3, tf4, slots4);

   // Lógica de Intercalação:
   // Se Camada 1 = Contorno (false), então Camada 2 = Cheio (true), Camada 3 = Contorno (false), Camada 4 = Cheio (true)
   bool cheioC1 = g_MacroCheio;
   bool cheioC2 = !cheioC1;
   bool cheioC3 = !cheioC2;
   bool cheioC4 = !cheioC3;

   for(int idx = 0; idx < copied; idx++)
   {
      int mIdx = copied - 1 - idx;
      datetime tInicio = macroRates[mIdx].time;
      datetime tFim    = tInicio + secMacro;

      int x1 = margemX + idx * (larguraMacro + gap);
      int x2 = x1 + larguraMacro;
      g_CandleX1[idx] = x1;
      g_CandleX2[idx] = x2;

      // Legenda Data/Hora na base
      string lblTempo = (tfMacro >= PERIOD_D1) ? TimeToString(tInicio, TIME_DATE) : TimeToString(tInicio, TIME_DATE|TIME_MINUTES);
      ExtCanvas.FontSet("Segoe UI", 12, FW_BOLD);
      ExtCanvas.TextOut(x1 + 4, botY + 5, lblTempo, ColorToARGB(clrBlack, 210));

      // Se a Camada 1 for PREENCHIDA, desenha primeiro no fundo. Se for CONTORNO, desenha por cima no final para a borda ficar nítida!
      if(cheioC1)
      {
         DesenharCandleIntercalado(x1, x2, macroRates[mIdx].open, macroRates[mIdx].high, macroRates[mIdx].low, macroRates[mIdx].close,
                                   pMax, pMin, topY, botY, InpMacroAlta, InpMacroBaixa, true, 3);
      }

      // CAMADA 2 (Ex: H4 dentro do D1)
      if(g_ShowSub1 && slots2 > 0 && larguraMacro >= slots2 * 4)
      {
         MqlRates r2[];
         int n2 = CopyRates(_Symbol, tf2, tInicio, tFim - 1, r2);
         double w2 = (double)(larguraMacro - 8) / MathMax(slots2, n2);
         for(int i = 0; i < n2; i++)
         {
            int sx1 = x1 + 4 + (int)MathRound(i * w2);
            int sx2 = x1 + 4 + (int)MathRound((i + 1) * w2) - 1;
            DesenharCandleIntercalado(sx1, sx2, r2[i].open, r2[i].high, r2[i].low, r2[i].close,
                                      pMax, pMin, topY, botY, InpSub1Alta, InpSub1Baixa, cheioC2, 2);
         }
      }

      // CAMADA 3 (Ex: H1 dentro do H4)
      if(g_ShowSub2 && slots3 > 0 && larguraMacro >= slots3 * 3)
      {
         MqlRates r3[];
         int n3 = CopyRates(_Symbol, tf3, tInicio, tFim - 1, r3);
         double w3 = (double)(larguraMacro - 10) / MathMax(slots3, n3);
         for(int i = 0; i < n3; i++)
         {
            int hx1 = x1 + 5 + (int)MathRound(i * w3);
            int hx2 = x1 + 5 + (int)MathRound((i + 1) * w3) - 1;
            DesenharCandleIntercalado(hx1, hx2, r3[i].open, r3[i].high, r3[i].low, r3[i].close,
                                      pMax, pMin, topY, botY, InpSub2Alta, InpSub2Baixa, cheioC3, 2);
         }
      }

      // CAMADA 4 (Ex: M15 dentro do H1)
      if(g_ShowSub3 && slots4 > 0 && larguraMacro >= slots4 * 2)
      {
         MqlRates r4[];
         int n4 = CopyRates(_Symbol, tf4, tInicio, tFim - 1, r4);
         double w4 = (double)(larguraMacro - 10) / MathMax(slots4, n4);
         for(int i = 0; i < n4; i++)
         {
            int mx1 = x1 + 5 + (int)MathRound(i * w4);
            int mx2 = x1 + 5 + (int)MathRound((i + 1) * w4) - 1;
            DesenharCandleIntercalado(mx1, mx2, r4[i].open, r4[i].high, r4[i].low, r4[i].close,
                                      pMax, pMin, topY, botY, InpMicroAlta, InpMicroBaixa, cheioC4, 1);
         }
      }

      // CAMADA S10 (10 Segundos)
      if(g_ShowS10 && (tfMacro <= PERIOD_M5 || larguraMacro >= 400))
      {
         DesenharCamadaS10(tInicio, tFim, secMacro, x1 + 5, x2 - 5, pMax, pMin, topY, botY, !cheioC2);
      }

      // Se a Camada 1 for CONTORNO, desenha por cima de tudo com borda grossa e pavios nítidos
      if(!cheioC1)
      {
         DesenharCandleIntercalado(x1, x2, macroRates[mIdx].open, macroRates[mIdx].high, macroRates[mIdx].low, macroRates[mIdx].close,
                                   pMax, pMin, topY, botY, InpMacroAlta, InpMacroBaixa, false, 3);
      }
   }

   ExtCanvas.Update();
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Construtor de Candles de 10 Segundos                             |
//+------------------------------------------------------------------+
void DesenharCamadaS10(datetime tInicio, datetime tFim, int secMacro, int xStart, int xEnd,
                       double pMax, double pMin, int topY, int botY, bool preenchido)
{
   int larguraBloco = xEnd - xStart;
   double pxPorSegundo = (double)larguraBloco / (double)secMacro;
   if(pxPorSegundo * 10.0 < 3.0) return;

   MqlTick ticks[];
   int totalTicks = CopyTicksRange(_Symbol, ticks, COPY_TICKS_INFO, tInicio * 1000, tFim * 1000);
   if(totalTicks <= 0) return;

   int idxTick = 0;
   while(idxTick < totalTicks)
   {
      long bloco10s = (ticks[idxTick].time / 10) * 10;
      double o = ticks[idxTick].bid;
      double h = o, l = o, c = o;

      while(idxTick < totalTicks && (ticks[idxTick].time / 10) * 10 == bloco10s)
      {
         double preco = ticks[idxTick].bid;
         if(preco > 0)
         {
            if(preco > h) h = preco;
            if(preco < l) l = preco;
            c = preco;
         }
         idxTick++;
      }

      int segNoBloco = (int)(bloco10s - tInicio);
      if(segNoBloco >= 0 && segNoBloco < secMacro)
      {
         int bx1 = xStart + (int)MathRound(segNoBloco * pxPorSegundo);
         int bx2 = xStart + (int)MathRound((segNoBloco + 10) * pxPorSegundo) - 1;
         if(bx2 > bx1)
         {
            DesenharCandleIntercalado(bx1, bx2, o, h, l, c, pMax, pMin, topY, botY,
                                      InpMicroAlta, InpMicroBaixa, preenchido, 1);
         }
      }
   }
}