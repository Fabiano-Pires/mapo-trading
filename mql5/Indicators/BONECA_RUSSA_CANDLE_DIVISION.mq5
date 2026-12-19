//+------------------------------------------------------------------+
//|                                   BonecaRussa_Fractal_V2.mq5     |
//|              Anatomia Fractal de Candles com Quadrante Exato     |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Fractal V2"
#property version   "2.00"
#property indicator_chart_window
#property indicator_plots 0

#include <Canvas\Canvas.mqh>

//--- Parâmetros de Entrada (Inputs)
input group "=== CONFIGURAÇÃO VISUAL ==="
input int      InpQtdPrincipal     = 5;          // Quantidade de candles principais (1 a 10)
input bool     InpMostrarCaixaMaxMin = true;     // Mostrar moldura da Máxima/Mínima (contém os internos)?
input bool     InpMostrarPavios    = false;      // Mostrar pavios internos?
input bool     InpOcultarCandlesMT = true;       // Ocultar candles padrão do gráfico?
input color    InpCorFundo         = clrWhite;   // Cor de fundo da tela

input group "=== CORES MACRO (CAMADA PRINCIPAL) ==="
input color    InpMacroAlta        = C'34,177,76';   // Verde Alta
input color    InpMacroBaixa       = C'237,28,36';   // Vermelho Baixa
input color    InpBordaMacro       = clrBlack;       // Borda Corpo Principal

input group "=== CORES SUBDIVISÃO 1 (CAMADA INTERMEDIÁRIA) ==="
input color    InpSubAlta          = C'20,160,65';   // Verde Subdivisão
input color    InpSubBaixa         = C'220,20,30';   // Vermelho Subdivisão
input color    InpBordaSub         = clrWhite;       // Borda Subdivisão

input group "=== CORES SUBDIVISÃO 2 (CAMADA MICRO) ==="
input color    InpMicroAlta        = C'0,162,232';   // Azul Alta
input color    InpMicroBaixa       = C'255,242,0';   // Amarelo Baixa
input color    InpBordaMicro       = clrBlack;       // Borda Micro

//--- Variáveis Globais de Controle
CCanvas  ExtCanvas;
string   Prefixo = "BR2_UI_";

// Lista de Timeframes suportados em ordem hierárquica
ENUM_TIMEFRAMES g_TFList[] = {PERIOD_D1, PERIOD_H12, PERIOD_H8, PERIOD_H6, PERIOD_H4, PERIOD_H1, PERIOD_M30, PERIOD_M15, PERIOD_M5, PERIOD_M1};
string          g_TFNames[] = {"D1", "H12", "H8", "H6", "H4", "H1", "M30", "M15", "M5", "M1"};

int      g_IdxMacro       = 0;      // 0 = D1, 4 = H4, 5 = H1, 7 = M15, 8 = M5, 9 = M1
int      g_QtdCandles     = 5;      // 1, 2, 3, 5... até 12
int      g_ShiftInicio    = 0;      // Deslocamento para navegar no passado (0 = atual)

int      g_ModoSub1       = 1;      // 0=Off, 1=Auto (ex: H4 dentro D1), 2=Próximo TF
int      g_ModoSub2       = 1;      // 0=Off, 1=H1/M15, 2=M5/M1
bool     g_ShowS10        = true;   // Camada de 10 segundos (quando no M1 ou D1 com zoom)
bool     g_ShowCaixa      = true;   // Moldura exata Máx/Mín
bool     g_ShowPavios     = false;

int      g_Width = 0, g_Height = 0;

// Guarda as coordenadas X de cada candle principal para permitir clique direto
int      g_CandleX1[];
int      g_CandleX2[];
datetime g_CandleTime[];

//+------------------------------------------------------------------+
//| Inicialização                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   g_QtdCandles = MathMax(1, MathMin(12, InpQtdPrincipal));
   g_ShowCaixa  = InpMostrarCaixaMaxMin;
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
//| Eventos: Cliques nos Botões e Cliques Diretos nos Candles        |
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

      // Botões de Timeframe Principal
      if(sparam == Prefixo + "BTN_TF")
      {
         // Cicla entre os principais: D1 -> H4 -> H1 -> M15 -> M5 -> M1
         if(g_IdxMacro == 0) g_IdxMacro = 4;      // D1 -> H4
         else if(g_IdxMacro == 4) g_IdxMacro = 5; // H4 -> H1
         else if(g_IdxMacro == 5) g_IdxMacro = 7; // H1 -> M15
         else if(g_IdxMacro == 7) g_IdxMacro = 8; // M15 -> M5
         else if(g_IdxMacro == 8) g_IdxMacro = 9; // M5 -> M1
         else g_IdxMacro = 0;                     // M1 -> D1
         g_ShiftInicio = 0;
      }
      // Atalhos rápidos de quantidade: 1, 2, 3, 5, 10
      else if(sparam == Prefixo + "BTN_Q1")  { g_QtdCandles = 1; }
      else if(sparam == Prefixo + "BTN_Q2")  { g_QtdCandles = 2; }
      else if(sparam == Prefixo + "BTN_Q3")  { g_QtdCandles = 3; }
      else if(sparam == Prefixo + "BTN_Q5")  { g_QtdCandles = 5; }
      else if(sparam == Prefixo + "BTN_MENOS") { g_QtdCandles = MathMax(1, g_QtdCandles - 1); }
      else if(sparam == Prefixo + "BTN_MAIS")  { g_QtdCandles = MathMin(12, g_QtdCandles + 1); }
      // Navegação Esquerda / Direita (Passado / Atual)
      else if(sparam == Prefixo + "BTN_ANT")   { g_ShiftInicio++; }
      else if(sparam == Prefixo + "BTN_PROX")  { g_ShiftInicio = MathMax(0, g_ShiftInicio - 1); }
      else if(sparam == Prefixo + "BTN_ATUAL") { g_ShiftInicio = 0; }
      // Camadas internas
      else if(sparam == Prefixo + "BTN_SUB1")  { g_ModoSub1 = (g_ModoSub1 + 1) % 3; }
      else if(sparam == Prefixo + "BTN_SUB2")  { g_ModoSub2 = (g_ModoSub2 + 1) % 3; }
      else if(sparam == Prefixo + "BTN_S10")   { g_ShowS10 = !g_ShowS10; }
      else if(sparam == Prefixo + "BTN_CAIXA") { g_ShowCaixa = !g_ShowCaixa; }

      AtualizarTextosPainel();
      DesenharTudo();
   }
   else if(id == CHARTEVENT_CLICK)
   {
      // Clique direto no gráfico: se clicar em cima de um candle, foca nele (zoom 1 candle)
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
                  // Foca exatamente no candle clicado
                  g_ShiftInicio = g_ShiftInicio + (total - 1 - i);
                  g_QtdCandles = 1;
               }
               else
               {
                  // Se já estava em 1 candle, desce um nível de Timeframe (ex: D1 -> H4 -> H1 -> M15 -> M5 -> M1)
                  if(g_IdxMacro < ArraySize(g_TFList) - 1)
                  {
                     int nextIdx = g_IdxMacro + 1;
                     if(g_IdxMacro == 0) nextIdx = 4; // D1 desce direto para H4
                     g_IdxMacro = nextIdx;
                     g_QtdCandles = 6;
                     g_ShiftInicio = 0;
                  }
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
      ObjectSetString(0, Prefixo + "Canvas", OBJPROP_TOOLTIP, "\n"); // Remove tooltip "BR_UI_Canvas"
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
   CriarBotao("BTN_TF",    x, y, 78, h, "TF: D1");      x += 82;
   CriarBotao("BTN_Q1",    x, y, 26, h, "1");           x += 28;
   CriarBotao("BTN_Q2",    x, y, 26, h, "2");           x += 28;
   CriarBotao("BTN_Q3",    x, y, 26, h, "3");           x += 28;
   CriarBotao("BTN_Q5",    x, y, 26, h, "5");           x += 30;
   CriarBotao("BTN_MENOS", x, y, 24, h, "-");           x += 26;
   CriarBotao("BTN_QTD",   x, y, 42, h, "5");           x += 44;
   CriarBotao("BTN_MAIS",  x, y, 24, h, "+");           x += 30;

   CriarBotao("BTN_ANT",   x, y, 28, h, "<");           x += 30;
   CriarBotao("BTN_ATUAL", x, y, 52, h, "ATUAL");       x += 54;
   CriarBotao("BTN_PROX",  x, y, 28, h, ">");           x += 34;

   CriarBotao("BTN_SUB1",  x, y, 86, h, "CAMADA 2: ON");x += 89;
   CriarBotao("BTN_SUB2",  x, y, 86, h, "CAMADA 3: ON");x += 89;
   CriarBotao("BTN_S10",   x, y, 65, h, "S10: ON");     x += 68;
   CriarBotao("BTN_CAIXA", x, y, 88, h, "MOLDURA: ON");

   AtualizarTextosPainel();
}

void AtualizarTextosPainel()
{
   ObjectSetString(0, Prefixo + "BTN_TF", OBJPROP_TEXT, "TF: " + g_TFNames[g_IdxMacro]);
   ObjectSetInteger(0, Prefixo + "BTN_TF", OBJPROP_BGCOLOR, C'0,105,180');

   ObjectSetString(0, Prefixo + "BTN_QTD", OBJPROP_TEXT, IntegerToString(g_QtdCandles));

   ObjectSetInteger(0, Prefixo + "BTN_ATUAL", OBJPROP_BGCOLOR, g_ShiftInicio == 0 ? C'25,115,60' : C'160,90,0');

   string s1Txt = (g_ModoSub1 == 0) ? "CAM 2: OFF" : (g_ModoSub1 == 1 ? "CAM 2: AUTO" : "CAM 2: H1/M5");
   ObjectSetString(0, Prefixo + "BTN_SUB1", OBJPROP_TEXT, s1Txt);
   ObjectSetInteger(0, Prefixo + "BTN_SUB1", OBJPROP_BGCOLOR, g_ModoSub1 > 0 ? C'25,115,60' : C'70,70,75');

   string s2Txt = (g_ModoSub2 == 0) ? "CAM 3: OFF" : (g_ModoSub2 == 1 ? "CAM 3: M15" : "CAM 3: M1");
   ObjectSetString(0, Prefixo + "BTN_SUB2", OBJPROP_TEXT, s2Txt);
   ObjectSetInteger(0, Prefixo + "BTN_SUB2", OBJPROP_BGCOLOR, g_ModoSub2 > 0 ? C'0,110,170' : C'70,70,75');

   ObjectSetString(0, Prefixo + "BTN_S10", OBJPROP_TEXT, g_ShowS10 ? "S10: ON" : "S10: OFF");
   ObjectSetInteger(0, Prefixo + "BTN_S10", OBJPROP_BGCOLOR, g_ShowS10 ? C'180,120,0' : C'70,70,75');

   ObjectSetString(0, Prefixo + "BTN_CAIXA", OBJPROP_TEXT, g_ShowCaixa ? "MOLDURA: ON" : "MOLDURA: OFF");
   ObjectSetInteger(0, Prefixo + "BTN_CAIXA", OBJPROP_BGCOLOR, g_ShowCaixa ? C'60,65,75' : C'40,40,45');
}

//+------------------------------------------------------------------+
//| Auxiliares de Desenho                                            |
//+------------------------------------------------------------------+
int PrecoParaY(double preco, double pMax, double pMin, int topY, int botY)
{
   if(pMax <= pMin) return (topY + botY) / 2;
   double ratio = (pMax - preco) / (pMax - pMin);
   return topY + (int)MathRound(ratio * (botY - topY));
}

void DesenharMolduraExata(int x1, int x2, double high, double low, double pMax, double pMin, int topY, int botY, bool alta)
{
   int yHigh = PrecoParaY(high, pMax, pMin, topY, botY);
   int yLow  = PrecoParaY(low,  pMax, pMin, topY, botY);

   // Fundo super suave para delimitar o quadrante total (Máxima até Mínima)
   uint bgSoft = alta ? ColorToARGB(C'235,250,240', 255) : ColorToARGB(C'253,238,238', 255);
   uint border = alta ? ColorToARGB(C'150,200,165', 255) : ColorToARGB(C'220,160,160', 255);

   ExtCanvas.FillRectangle(x1, yHigh, x2, yLow, bgSoft);
   ExtCanvas.Rectangle(x1, yHigh, x2, yLow, border);
}

void DesenharBlocoCandle(int x1, int x2, double open, double high, double low, double close,
                         double pMax, double pMin, int topY, int botY,
                         color corAlta, color corBaixa, color corBorda, int espBorda)
{
   if(x2 <= x1 + 1) return;

   bool alta = (close >= open);
   uint fillCol   = ColorToARGB(alta ? corAlta : corBaixa, 255);
   uint borderCol = ColorToARGB(corBorda, 255);

   int yOpen  = PrecoParaY(open,  pMax, pMin, topY, botY);
   int yClose = PrecoParaY(close, pMax, pMin, topY, botY);
   int yTop   = MathMin(yOpen, yClose);
   int yBot   = MathMax(yOpen, yClose);
   if(yBot - yTop < 2) yBot = yTop + 2;

   if(g_ShowPavios)
   {
      int yHigh = PrecoParaY(high, pMax, pMin, topY, botY);
      int yLow  = PrecoParaY(low,  pMax, pMin, topY, botY);
      int xMid  = (x1 + x2) / 2;
      ExtCanvas.LineVertical(xMid, yHigh, yLow, borderCol);
   }

   ExtCanvas.FillRectangle(x1, yTop, x2, yBot, fillCol);

   for(int b = 0; b < espBorda; b++)
   {
      if(x1 + b < x2 - b && yTop + b < yBot - b)
         ExtCanvas.Rectangle(x1 + b, yTop + b, x2 - b, yBot - b, borderCol);
   }
}

//+------------------------------------------------------------------+
//| Determina os Sub-Timeframes Ideais para o Macro Escolhido        |
//+------------------------------------------------------------------+
void ObterSubTimeframes(ENUM_TIMEFRAMES tfMacro, ENUM_TIMEFRAMES &tfSub1, int &slots1, ENUM_TIMEFRAMES &tfSub2, int &slots2)
{
   tfSub1 = PERIOD_CURRENT; slots1 = 0;
   tfSub2 = PERIOD_CURRENT; slots2 = 0;

   if(tfMacro == PERIOD_D1)
   {
      tfSub1 = (g_ModoSub1 == 1) ? PERIOD_H4 : PERIOD_H1;
      slots1 = (g_ModoSub1 == 1) ? 6 : 24;
      tfSub2 = (g_ModoSub2 == 1) ? PERIOD_M15 : PERIOD_M5;
      slots2 = (g_ModoSub2 == 1) ? 96 : 288;
   }
   else if(tfMacro == PERIOD_H4)
   {
      tfSub1 = PERIOD_H1;  slots1 = 4;
      tfSub2 = (g_ModoSub2 == 1) ? PERIOD_M15 : PERIOD_M5;
      slots2 = (g_ModoSub2 == 1) ? 16 : 48;
   }
   else if(tfMacro == PERIOD_H1)
   {
      tfSub1 = PERIOD_M15; slots1 = 4;
      tfSub2 = (g_ModoSub2 == 1) ? PERIOD_M5 : PERIOD_M1;
      slots2 = (g_ModoSub2 == 1) ? 12 : 60;
   }
   else if(tfMacro == PERIOD_M15)
   {
      tfSub1 = PERIOD_M5;  slots1 = 3;
      tfSub2 = PERIOD_M1;  slots2 = 15;
   }
   else if(tfMacro == PERIOD_M5)
   {
      tfSub1 = PERIOD_M1;  slots1 = 5;
      tfSub2 = PERIOD_CURRENT; slots2 = 0; // Aqui entra direto o S10!
   }
   else if(tfMacro == PERIOD_M1)
   {
      tfSub1 = PERIOD_CURRENT; slots1 = 0; // Aqui entra direto o S10 (6 candles de 10s)!
      tfSub2 = PERIOD_CURRENT; slots2 = 0;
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

   // Calcula Máxima e Mínima global exata (incluindo pavios!)
   double pMax = -DBL_MAX;
   double pMin = DBL_MAX;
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
   int gap = (copied > 1) ? 10 : 0;
   int larguraMacro = (areaLargura - (gap * (copied - 1))) / copied;

   ArrayResize(g_CandleX1, copied);
   ArrayResize(g_CandleX2, copied);
   ArrayResize(g_CandleTime, copied);

   ENUM_TIMEFRAMES tfSub1, tfSub2;
   int slots1, slots2;
   ObterSubTimeframes(tfMacro, tfSub1, slots1, tfSub2, slots2);

   for(int idx = 0; idx < copied; idx++)
   {
      int mIdx = copied - 1 - idx;
      datetime tInicio = macroRates[mIdx].time;
      datetime tFim    = tInicio + secMacro;

      int x1 = margemX + idx * (larguraMacro + gap);
      int x2 = x1 + larguraMacro;

      g_CandleX1[idx]   = x1;
      g_CandleX2[idx]   = x2;
      g_CandleTime[idx] = tInicio;

      bool isAlta = (macroRates[mIdx].close >= macroRates[mIdx].open);

      // 0. MOLDURA DO QUADRANTE EXATO (Máxima até Mínima) - Impede que os internos pareçam "sair" do candle
      if(g_ShowCaixa)
      {
         DesenharMolduraExata(x1, x2, macroRates[mIdx].high, macroRates[mIdx].low, pMax, pMin, topY, botY, isAlta);
      }

      // 1. CORPO DO CANDLE PRINCIPAL (MACRO)
      DesenharBlocoCandle(x1, x2,
                          macroRates[mIdx].open, macroRates[mIdx].high, macroRates[mIdx].low, macroRates[mIdx].close,
                          pMax, pMin, topY, botY,
                          InpMacroAlta, InpMacroBaixa, InpBordaMacro, 3);

      // Legenda Data/Hora na base
      string lblTempo = (tfMacro >= PERIOD_D1) ? TimeToString(tInicio, TIME_DATE) : TimeToString(tInicio, TIME_DATE|TIME_MINUTES);
      ExtCanvas.FontSet("Segoe UI", 12, FW_BOLD);
      ExtCanvas.TextOut(x1 + 4, botY + 5, lblTempo, ColorToARGB(clrBlack, 210));

      // 2. CAMADA INTERMEDIÁRIA (SUB 1)
      if(g_ModoSub1 > 0 && slots1 > 0 && larguraMacro >= slots1 * 4)
      {
         MqlRates sub1Rates[];
         int nSub1 = CopyRates(_Symbol, tfSub1, tInicio, tFim - 1, sub1Rates);
         double wSub1 = (double)(larguraMacro - 8) / MathMax(slots1, nSub1);

         for(int s = 0; s < nSub1; s++)
         {
            int sx1 = x1 + 4 + (int)MathRound(s * wSub1);
            int sx2 = x1 + 4 + (int)MathRound((s + 1) * wSub1) - 1;
            DesenharBlocoCandle(sx1, sx2,
                                sub1Rates[s].open, sub1Rates[s].high, sub1Rates[s].low, sub1Rates[s].close,
                                pMax, pMin, topY, botY,
                                InpSubAlta, InpSubBaixa, InpBordaSub, 2);
         }
      }

      // 3. CAMADA MICRO (SUB 2)
      if(g_ModoSub2 > 0 && slots2 > 0 && larguraMacro >= slots2 * 3)
      {
         MqlRates sub2Rates[];
         int nSub2 = CopyRates(_Symbol, tfSub2, tInicio, tFim - 1, sub2Rates);
         double wSub2 = (double)(larguraMacro - 10) / MathMax(slots2, nSub2);

         for(int m = 0; m < nSub2; m++)
         {
            int mx1 = x1 + 5 + (int)MathRound(m * wSub2);
            int mx2 = x1 + 5 + (int)MathRound((m + 1) * wSub2) - 1;
            if(mx2 > mx1)
            {
               DesenharBlocoCandle(mx1, mx2,
                                   sub2Rates[m].open, sub2Rates[m].high, sub2Rates[m].low, sub2Rates[m].close,
                                   pMax, pMin, topY, botY,
                                   InpMicroAlta, InpMicroBaixa, InpBordaMicro, 1);
            }
         }
      }

      // 4. CAMADA 10 SEGUNDOS (S10) - Sempre visível no M1/M5 ou quando houver espaço suficiente
      if(g_ShowS10 && (tfMacro <= PERIOD_M5 || larguraMacro >= 400))
      {
         DesenharCamadaS10(tInicio, tFim, secMacro, x1 + 5, x2 - 5, pMax, pMin, topY, botY);
      }
   }

   ExtCanvas.Update();
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Construtor de Candles de 10 Segundos                             |
//+------------------------------------------------------------------+
void DesenharCamadaS10(datetime tInicio, datetime tFim, int secMacro, int xStart, int xEnd,
                       double pMax, double pMin, int topY, int botY)
{
   int larguraBloco = xEnd - xStart;
   double pxPorSegundo = (double)larguraBloco / (double)secMacro;

   // Só desenha se cada barra de 10s tiver pelo menos 3 pixels para não poluir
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
            DesenharBlocoCandle(bx1, bx2, o, h, l, c, pMax, pMin, topY, botY,
                                InpMicroAlta, InpMicroBaixa, InpBordaMicro, 1);
         }
      }
   }
}