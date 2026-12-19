//+------------------------------------------------------------------+
//|                                      BONECA_RUSSA_FRACTAL_V4.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                                       BonecaRussa_Fractal_V4.mq5 |
//|        Anatomia Fractal Intercalada (Preenchido <-> Contorno)    |
//|                                                                  |
//|  NOVIDADES DA V4                                                 |
//|   - TF AUTOMATICO: macro = TF acima do grafico; subcamadas = os  |
//|     dois TFs abaixo do grafico.                                  |
//|       M15 -> H1 + M5 + M1   |   H4 -> D1 + H1 + M15              |
//|       H1  -> H4 + M15 + M5  |   M5 -> M15 + M1                   |
//|     (opcional: incluir tambem o TF do grafico como camada)       |
//|   - FUNDO: cor do grafico / cor personalizada / TRANSPARENTE.    |
//|   - Legenda no canto mostrando quais TFs estao plotados.         |
//|   - CORRECAO: as cores dos candles do MT sao SALVAS e RESTAURADAS|
//|     ao remover o indicador (antes ficavam invisiveis).           |
//|   - Candles menores posicionados por HORARIO (sem desalinhar).   |
//|   - Redesenha so quando chega tick/clique (sem travar o MT).     |
//|   - S10 so em macro <= M15 e desligado por padrao.               |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Fractal V4"
#property version   "4.00"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0
 
#include <Canvas\Canvas.mqh>
 
enum ENUM_BG_MODE
  {
   BG_CHART  = 0,   // Cor do proprio grafico
   BG_CUSTOM = 1,   // Cor personalizada
   BG_TRANSP = 2    // Transparente (mostra o grafico por baixo)
  };
 
//--- Entradas
input group "=== TIMEFRAMES ==="
input bool            InpAutoTF            = true;       // Automatico (segue o TF do grafico)
input bool            InpIncluirTFGrafico  = false;      // Auto: incluir tambem o TF do grafico como camada
input ENUM_TIMEFRAMES InpManualMacro       = PERIOD_H1;  // Manual: TF macro (subcamadas = os TFs abaixo)
 
input group "=== VISUAL ==="
input int             InpQtdPrincipal      = 5;          // Quantidade de candles macro (1 a 12)
input bool            InpMacroPreenchido   = false;      // true: macro preenchido | false: macro so contorno
input bool            InpMostrarPavios     = true;       // Mostrar pavios
input uchar           InpOpacidadeCheio    = 255;        // Opacidade dos corpos preenchidos (0-255)
input bool            InpMostrarS10        = false;      // Camada de 10 segundos (so macro <= M15)
 
input group "=== FUNDO ==="
input ENUM_BG_MODE    InpBgMode            = BG_CHART;   // Modo do fundo
input color           InpCorFundo          = clrWhite;   // Cor do fundo (modo personalizada)
input uchar           InpFundoOpacidade    = 255;        // Opacidade do fundo personalizado (0-255)
input color           InpCorTexto          = clrNONE;    // Cor do texto (clrNONE = automatica)
input color           InpCorBordaCheio     = clrBlack;   // Borda dos candles preenchidos
input bool            InpDesenharAtras     = false;      // Desenhar ATRAS dos candles/indicadores do grafico
input bool            InpOcultarCandlesMT  = false;      // Ocultar candles do MT (restaura ao remover)
 
input group "=== CORES MACRO (camada 1) ==="
input color           InpMacroAlta         = C'22,163,74';
input color           InpMacroBaixa        = C'220,38,38';
 
input group "=== CORES SUBCAMADA 1 ==="
input color           InpSub1Alta          = C'16,120,55';
input color           InpSub1Baixa         = C'185,28,28';
 
input group "=== CORES SUBCAMADA 2 ==="
input color           InpSub2Alta          = C'2,132,199';
input color           InpSub2Baixa         = C'217,119,6';
 
input group "=== CORES SUBCAMADA 3 / S10 ==="
input color           InpMicroAlta         = C'14,165,233';
input color           InpMicroBaixa        = C'234,179,8';
 
//--- Estado
CCanvas  ExtCanvas;
string   Prefixo = "BR4_UI_";
bool     g_CanvasOk = false;
 
ENUM_TIMEFRAMES g_Base[] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_H1,
                            PERIOD_H4, PERIOD_D1, PERIOD_W1, PERIOD_MN1};
 
ENUM_CHART_PROPERTY_INTEGER g_hideProps[] = {CHART_COLOR_CHART_UP, CHART_COLOR_CHART_DOWN,
                                             CHART_COLOR_CANDLE_BULL, CHART_COLOR_CANDLE_BEAR,
                                             CHART_COLOR_CHART_LINE};
 
bool            g_Auto        = true;
ENUM_TIMEFRAMES g_ManualTF    = PERIOD_H1;
ENUM_TIMEFRAMES g_LTF[4];            // camadas: [0]=macro, [1..3]=sub
int             g_LN          = 0;   // quantidade de camadas ativas
bool            g_ShowL[4];          // visibilidade das camadas
color           g_ColUp[4], g_ColDn[4];
 
int      g_QtdCandles  = 5;
int      g_ShiftInicio = 0;
bool     g_MacroCheio  = false;
bool     g_ShowPavios  = true;
bool     g_ShowS10     = false;
ENUM_BG_MODE g_BgMode  = BG_CHART;
bool     g_dirty       = true;
 
int      g_Width = 0, g_Height = 0;
int      g_CandleX1[], g_CandleX2[];
 
//+------------------------------------------------------------------+
//| Utilidades                                                        |
//+------------------------------------------------------------------+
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
 
color CorFundoAtual()
  {
   if(g_BgMode == BG_CUSTOM) return InpCorFundo;
   return (color)ChartGetInteger(0, CHART_COLOR_BACKGROUND);
  }
 
color CorTextoAtual()
  {
   if(InpCorTexto != clrNONE) return InpCorTexto;
   color bg = CorFundoAtual();
   int r = (int)(bg & 0xFF);
   int g = (int)((bg >> 8) & 0xFF);
   int b = (int)((bg >> 16) & 0xFF);
   double lum = 0.299 * r + 0.587 * g + 0.114 * b;
   return (lum > 140.0) ? clrBlack : clrWhite;
  }
 
//--- salva/restaura as cores dos candles do MT (sobrevive a troca de TF)
string GvKey(const int i)
  {
   return "BR4_" + IntegerToString((long)ChartID()) + "_" + IntegerToString(i);
  }
 
void OcultarCandlesMT()
  {
   int n = ArraySize(g_hideProps);
   if(!GlobalVariableCheck(GvKey(99)))
     {
      for(int i = 0; i < n; i++)
         GlobalVariableSet(GvKey(i), (double)ChartGetInteger(0, g_hideProps[i]));
      GlobalVariableSet(GvKey(99), 1.0);
     }
   long bg = ChartGetInteger(0, CHART_COLOR_BACKGROUND);
   for(int i = 0; i < n; i++)
      ChartSetInteger(0, g_hideProps[i], bg);
  }
 
void RestaurarCandlesMT()
  {
   if(!GlobalVariableCheck(GvKey(99))) return;
   int n = ArraySize(g_hideProps);
   for(int i = 0; i < n; i++)
     {
      if(GlobalVariableCheck(GvKey(i)))
        {
         ChartSetInteger(0, g_hideProps[i], (long)GlobalVariableGet(GvKey(i)));
         GlobalVariableDel(GvKey(i));
        }
     }
   GlobalVariableDel(GvKey(99));
  }
 
//--- monta as camadas conforme o modo (auto ou manual)
void ConstruirCamadas()
  {
   int nb = ArraySize(g_Base);
   g_LN = 0;
   if(g_Auto)
     {
      int s  = PeriodSeconds(_Period);
      int im = nb - 1;
      for(int i = 0; i < nb; i++)
         if(PeriodSeconds(g_Base[i]) > s) { im = i; break; }
      g_LTF[g_LN++] = g_Base[im];
 
      if(InpIncluirTFGrafico && s < PeriodSeconds(g_Base[im]))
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
 
//+------------------------------------------------------------------+
//| Inicializacao                                                     |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_QtdCandles = MathMax(1, MathMin(12, InpQtdPrincipal));
   g_MacroCheio = InpMacroPreenchido;
   g_ShowPavios = InpMostrarPavios;
   g_ShowS10    = InpMostrarS10;
   g_BgMode     = InpBgMode;
   g_Auto       = InpAutoTF;
   g_ManualTF   = (IndiceBase(InpManualMacro) >= 0) ? InpManualMacro : PERIOD_H1;
 
   for(int k = 0; k < 4; k++) { g_ShowL[k] = true; g_LTF[k] = PERIOD_CURRENT; }
   g_ColUp[0] = InpMacroAlta;  g_ColDn[0] = InpMacroBaixa;
   g_ColUp[1] = InpSub1Alta;   g_ColDn[1] = InpSub1Baixa;
   g_ColUp[2] = InpSub2Alta;   g_ColDn[2] = InpSub2Baixa;
   g_ColUp[3] = InpMicroAlta;  g_ColDn[3] = InpMicroBaixa;
 
   if(InpOcultarCandlesMT) OcultarCandlesMT();
   else                    RestaurarCandlesMT();
 
   ConstruirCamadas();
   CriarCanvas();
   CriarPainel();
   EventSetMillisecondTimer(400);
   g_dirty = true;
   DesenharTudo();
   return(INIT_SUCCEEDED);
  }
 
void OnDeinit(const int reason)
  {
   EventKillTimer();
   ExtCanvas.Destroy();
   ObjectsDeleteAll(0, Prefixo);
   if(reason != REASON_CHARTCHANGE)       // troca de TF recarrega o indicador: mantem
      RestaurarCandlesMT();
   ChartRedraw();
  }
 
int OnCalculate(const int rates_total, const int prev_calculated,
                const datetime &time[], const double &open[], const double &high[],
                const double &low[], const double &close[], const long &tick_volume[],
                const long &volume[], const int &spread[])
  {
   g_dirty = true;                         // chegou tick/barra: redesenhar no proximo timer
   return(rates_total);
  }
 
void OnTimer()
  {
   if(!g_dirty) return;
   g_dirty = false;
   DesenharTudo();
  }
 
//+------------------------------------------------------------------+
//| Eventos                                                           |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE)
     {
      CriarCanvas();
      if(g_Auto) ConstruirCamadas();
      g_dirty = true;
     }
   else if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(StringFind(sparam, Prefixo) != 0) return;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
 
      if(sparam == Prefixo + "BTN_TF")
        {
         // AUTO -> M1 -> M5 -> M15 -> H1 -> H4 -> D1 -> W1 -> MN1 -> AUTO
         if(g_Auto) { g_Auto = false; g_ManualTF = g_Base[0]; }
         else
           {
            int im = IndiceBase(g_ManualTF);
            if(im < 0 || im >= ArraySize(g_Base) - 1) g_Auto = true;
            else g_ManualTF = g_Base[im + 1];
           }
         g_ShiftInicio = 0;
         ConstruirCamadas();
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
      else if(sparam == Prefixo + "BTN_C2")    { g_ShowL[1] = !g_ShowL[1]; }
      else if(sparam == Prefixo + "BTN_C3")    { g_ShowL[2] = !g_ShowL[2]; }
      else if(sparam == Prefixo + "BTN_C4")    { g_ShowL[3] = !g_ShowL[3]; }
      else if(sparam == Prefixo + "BTN_S10")   { g_ShowS10 = !g_ShowS10; }
      else if(sparam == Prefixo + "BTN_BG")    { g_BgMode = (ENUM_BG_MODE)(((int)g_BgMode + 1) % 3); }
 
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
               else
                 {
                  // desce um nivel: o macro vira o TF imediatamente abaixo (modo manual)
                  int im = IndiceBase(g_LTF[0]);
                  if(im > 0)
                    {
                     g_Auto = false;
                     g_ManualTF = g_Base[im - 1];
                     g_QtdCandles = 6;
                     g_ShiftInicio = 0;
                     ConstruirCamadas();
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
//| Canvas e painel                                                   |
//+------------------------------------------------------------------+
void CriarCanvas()
  {
   int w = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int h = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(w <= 0 || h <= 0) return;
 
   if(!g_CanvasOk)
     {
      if(!ExtCanvas.CreateBitmapLabel(Prefixo + "Canvas", 0, 0, w, h, COLOR_FORMAT_ARGB_NORMALIZE))
        {
         Print("Falha ao criar o canvas: ", GetLastError());
         return;
        }
      g_CanvasOk = true;
      g_Width = w;
      g_Height = h;
      ObjectSetInteger(0, Prefixo + "Canvas", OBJPROP_ZORDER, 0);
      ObjectSetInteger(0, Prefixo + "Canvas", OBJPROP_SELECTABLE, false);
      ObjectSetString(0, Prefixo + "Canvas", OBJPROP_TOOLTIP, "\n");
     }
   else if(w != g_Width || h != g_Height)
     {
      ExtCanvas.Resize(w, h);               // Resize mantem a ordem (botoes continuam por cima)
      g_Width = w;
      g_Height = h;
     }
   ObjectSetInteger(0, Prefixo + "Canvas", OBJPROP_BACK, InpDesenharAtras);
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
   CriarBotao("BTN_TF",    x, y, 78, h, "TF: AUTO");    x += 81;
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
   CriarBotao("BTN_C2",    x, y, 60,  h, "-");               x += 63;
   CriarBotao("BTN_C3",    x, y, 60,  h, "-");               x += 63;
   CriarBotao("BTN_C4",    x, y, 60,  h, "-");               x += 63;
   CriarBotao("BTN_S10",   x, y, 60,  h, "S10: OFF");        x += 63;
   CriarBotao("BTN_BG",    x, y, 110, h, "FUNDO: GRAFICO");
 
   AtualizarTextosPainel();
  }
 
void AtualizarBotaoCamada(const string nome, const int k, const color corOn)
  {
   string obj = Prefixo + nome;
   if(k < g_LN)
     {
      ObjectSetString(0, obj, OBJPROP_TEXT, TFName(g_LTF[k]) + (g_ShowL[k] ? ": ON" : ": OFF"));
      ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, g_ShowL[k] ? corOn : C'70,70,75');
     }
   else
     {
      ObjectSetString(0, obj, OBJPROP_TEXT, "-");
      ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, C'45,45,50');
     }
  }
 
void AtualizarTextosPainel()
  {
   string tfTxt = g_Auto ? "TF: AUTO" : "TF: " + TFName(g_ManualTF);
   ObjectSetString(0, Prefixo + "BTN_TF", OBJPROP_TEXT, tfTxt);
   ObjectSetInteger(0, Prefixo + "BTN_TF", OBJPROP_BGCOLOR, g_Auto ? C'25,115,60' : C'0,105,180');
   ObjectSetString(0, Prefixo + "BTN_QTD", OBJPROP_TEXT, IntegerToString(g_QtdCandles));
   ObjectSetInteger(0, Prefixo + "BTN_ATUAL", OBJPROP_BGCOLOR, g_ShiftInicio == 0 ? C'25,115,60' : C'160,90,0');
 
   ObjectSetString(0, Prefixo + "BTN_INV", OBJPROP_TEXT, g_MacroCheio ? "MACRO: CHEIO" : "MACRO: CONTORNO");
   ObjectSetInteger(0, Prefixo + "BTN_INV", OBJPROP_BGCOLOR, g_MacroCheio ? C'130,60,160' : C'50,110,140');
 
   ObjectSetString(0, Prefixo + "BTN_PAVIO", OBJPROP_TEXT, g_ShowPavios ? "PAVIO: ON" : "PAVIO: OFF");
   ObjectSetInteger(0, Prefixo + "BTN_PAVIO", OBJPROP_BGCOLOR, g_ShowPavios ? C'25,115,60' : C'70,70,75');
 
   AtualizarBotaoCamada("BTN_C2", 1, C'25,115,60');
   AtualizarBotaoCamada("BTN_C3", 2, C'0,110,170');
   AtualizarBotaoCamada("BTN_C4", 3, C'180,110,0');
 
   ObjectSetString(0, Prefixo + "BTN_S10", OBJPROP_TEXT, g_ShowS10 ? "S10: ON" : "S10: OFF");
   ObjectSetInteger(0, Prefixo + "BTN_S10", OBJPROP_BGCOLOR, g_ShowS10 ? C'180,120,0' : C'70,70,75');
 
   string bgTxt = (g_BgMode == BG_CHART) ? "FUNDO: GRAFICO" :
                  (g_BgMode == BG_CUSTOM ? "FUNDO: COR" : "FUNDO: TRANSP.");
   ObjectSetString(0, Prefixo + "BTN_BG", OBJPROP_TEXT, bgTxt);
   ObjectSetInteger(0, Prefixo + "BTN_BG", OBJPROP_BGCOLOR, C'60,60,100');
  }
 
//+------------------------------------------------------------------+
//| Desenho de um candle (preenchido OU contorno) + pavios            |
//+------------------------------------------------------------------+
int PrecoParaY(double preco, double pMax, double pMin, int topY, int botY)
  {
   if(pMax <= pMin) return (topY + botY) / 2;
   double ratio = (pMax - preco) / (pMax - pMin);
   return topY + (int)MathRound(ratio * (botY - topY));
  }
 
void DesenharCandle(int x1, int x2, double open, double high, double low, double close,
                    double pMax, double pMin, int topY, int botY,
                    color corAlta, color corBaixa, bool preenchido, int espLinha)
  {
   if(x2 < x1) return;
 
   bool  alta     = (close >= open);
   color cor      = alta ? corAlta : corBaixa;
   uint  colLinha = ColorToARGB(cor, 255);
   uint  colCorpo = ColorToARGB(cor, InpOpacidadeCheio);
 
   int yOpen  = PrecoParaY(open,  pMax, pMin, topY, botY);
   int yClose = PrecoParaY(close, pMax, pMin, topY, botY);
   int yHigh  = PrecoParaY(high,  pMax, pMin, topY, botY);
   int yLow   = PrecoParaY(low,   pMax, pMin, topY, botY);
   int yTop   = MathMin(yOpen, yClose);
   int yBot   = MathMax(yOpen, yClose);
   if(yBot - yTop < 2) yBot = yTop + 2;
 
   // candle muito fino (< 2 px): vira uma barra vertical
   if(x2 - x1 < 2)
     {
      ExtCanvas.LineVertical(x1, yHigh, yLow, colLinha);
      return;
     }
 
   // 1. Pavios
   if(g_ShowPavios)
     {
      int xMid = (x1 + x2) / 2;
      for(int w = 0; w < MathMax(1, espLinha - 1); w++)
        {
         int offset = (w == 0) ? 0 : ((w % 2 == 1) ? 1 : -1);
         if(preenchido)
            ExtCanvas.LineVertical(xMid + offset, yHigh, yLow, colLinha);
         else
           {
            if(yHigh < yTop) ExtCanvas.LineVertical(xMid + offset, yHigh, yTop, colLinha);
            if(yLow  > yBot) ExtCanvas.LineVertical(xMid + offset, yBot, yLow, colLinha);
           }
        }
     }
 
   // 2. Corpo
   if(preenchido)
     {
      ExtCanvas.FillRectangle(x1, yTop, x2, yBot, colCorpo);
      ExtCanvas.Rectangle(x1, yTop, x2, yBot, ColorToARGB(InpCorBordaCheio, 160));
     }
   else
     {
      for(int b = 0; b < espLinha; b++)
        {
         if(x1 + b < x2 - b && yTop + b < yBot - b)
            ExtCanvas.Rectangle(x1 + b, yTop + b, x2 - b, yBot - b, colLinha);
        }
     }
  }
 
//+------------------------------------------------------------------+
//| Camada de 10 segundos (so macro <= M15)                           |
//+------------------------------------------------------------------+
void DesenharCamadaS10(datetime tInicio, datetime tFim, int secMacro, int xStart, int xEnd,
                       double pMax, double pMin, int topY, int botY, bool preenchido)
  {
   int larguraBloco = xEnd - xStart;
   double pxPorSegundo = (double)larguraBloco / (double)secMacro;
   if(pxPorSegundo * 10.0 < 2.0) return;
 
   MqlTick ticks[];
   int totalTicks = CopyTicksRange(_Symbol, ticks, COPY_TICKS_INFO,
                                   (ulong)tInicio * 1000, (ulong)tFim * 1000);
   if(totalTicks <= 0 || totalTicks > 300000) return;
 
   int idxTick = 0;
   while(idxTick < totalTicks)
     {
      long   bloco10s = ((long)ticks[idxTick].time / 10) * 10;
      double o = ticks[idxTick].bid;
      double h = o, l = o, c = o;
 
      while(idxTick < totalTicks && ((long)ticks[idxTick].time / 10) * 10 == bloco10s)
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
 
      int segNoBloco = (int)(bloco10s - (long)tInicio);
      if(segNoBloco >= 0 && segNoBloco < secMacro)
        {
         int bx1 = xStart + (int)MathRound(segNoBloco * pxPorSegundo);
         int bx2 = xStart + (int)MathRound((segNoBloco + 10) * pxPorSegundo) - 1;
         if(bx2 >= bx1)
            DesenharCandle(bx1, bx2, o, h, l, c, pMax, pMin, topY, botY,
                           g_ColUp[3], g_ColDn[3], preenchido, 1);
        }
     }
  }
 
//+------------------------------------------------------------------+
//| Renderizacao principal                                            |
//+------------------------------------------------------------------+
void DesenharTudo()
  {
   if(!g_CanvasOk || g_Width <= 0 || g_Height <= 0) return;
 
   // fundo
   uint bgArgb;
   if(g_BgMode == BG_TRANSP)       bgArgb = 0;
   else if(g_BgMode == BG_CUSTOM)  bgArgb = ColorToARGB(InpCorFundo, InpFundoOpacidade);
   else                            bgArgb = ColorToARGB((color)ChartGetInteger(0, CHART_COLOR_BACKGROUND), 255);
   ExtCanvas.Erase(bgArgb);
   color corTxt = CorTextoAtual();
 
   if(g_LN <= 0) { ExtCanvas.Update(); return; }
 
   ENUM_TIMEFRAMES tfMacro = g_LTF[0];
   int secMacro = PeriodSeconds(tfMacro);
   if(secMacro <= 0) { ExtCanvas.Update(); return; }
 
   MqlRates macroRates[];
   ArraySetAsSeries(macroRates, true);
   int copied = CopyRates(_Symbol, tfMacro, g_ShiftInicio, g_QtdCandles, macroRates);
   if(copied <= 0)
     {
      g_dirty = true;                       // historico ainda carregando: tenta de novo
      ExtCanvas.Update();
      return;
     }
 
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
   if(larguraMacro < 6) { ExtCanvas.Update(); return; }
 
   ArrayResize(g_CandleX1, copied);
   ArrayResize(g_CandleX2, copied);
 
   // intercalacao: cada camada inverte o estilo da anterior
   bool cheio[4];
   cheio[0] = g_MacroCheio;
   for(int k = 1; k < 4; k++) cheio[k] = !cheio[k - 1];
 
   for(int idx = 0; idx < copied; idx++)
     {
      int mIdx = copied - 1 - idx;
      datetime tInicio = macroRates[mIdx].time;
      datetime tFim    = tInicio + secMacro;
 
      int x1 = margemX + idx * (larguraMacro + gap);
      int x2 = x1 + larguraMacro;
      g_CandleX1[idx] = x1;
      g_CandleX2[idx] = x2;
 
      string lblTempo = (secMacro >= 86400) ? TimeToString(tInicio, TIME_DATE)
                                            : TimeToString(tInicio, TIME_DATE | TIME_MINUTES);
      ExtCanvas.FontSet("Segoe UI", 11, FW_BOLD);
      ExtCanvas.TextOut(x1 + 4, botY + 5, lblTempo, ColorToARGB(corTxt, 220));
 
      // macro preenchido vai por baixo
      if(cheio[0])
         DesenharCandle(x1, x2, macroRates[mIdx].open, macroRates[mIdx].high, macroRates[mIdx].low,
                        macroRates[mIdx].close, pMax, pMin, topY, botY, g_ColUp[0], g_ColDn[0], true, 3);
 
      // subcamadas posicionadas por HORARIO
      int xs = x1 + 4;
      int xe = x2 - 4;
      double pxs = (double)(xe - xs) / (double)secMacro;
      int ultimaAtiva = 0;
      for(int k = 1; k < g_LN; k++)
        {
         if(!g_ShowL[k]) continue;
         int ts = PeriodSeconds(g_LTF[k]);
         if(ts <= 0 || ts >= secMacro) continue;
         if(pxs * ts < 1.0) continue;       // menos de 1 pixel por candle: nao cabe
 
         MqlRates r[];
         int n = CopyRates(_Symbol, g_LTF[k], tInicio, tFim - 1, r);
         if(n <= 0) continue;
         ultimaAtiva = k;
         int esp = (k == 1) ? 2 : 1;
         for(int i = 0; i < n; i++)
           {
            int sx1 = xs + (int)MathRound((double)(r[i].time - tInicio) * pxs);
            int sx2 = xs + (int)MathRound((double)(r[i].time + ts - tInicio) * pxs) - 1;
            DesenharCandle(sx1, sx2, r[i].open, r[i].high, r[i].low, r[i].close,
                           pMax, pMin, topY, botY, g_ColUp[k], g_ColDn[k], cheio[k], esp);
           }
        }
 
      // S10
      if(g_ShowS10 && secMacro <= 900)
         DesenharCamadaS10(tInicio, tFim, secMacro, xs, xe, pMax, pMin, topY, botY, !cheio[ultimaAtiva]);
 
      // macro contorno vai por cima
      if(!cheio[0])
         DesenharCandle(x1, x2, macroRates[mIdx].open, macroRates[mIdx].high, macroRates[mIdx].low,
                        macroRates[mIdx].close, pMax, pMin, topY, botY, g_ColUp[0], g_ColDn[0], false, 3);
     }
 
   // legenda: quais TFs estao plotados
   string leg = "";
   for(int k = 0; k < g_LN; k++)
     {
      if(k > 0 && !g_ShowL[k]) continue;
      if(leg != "") leg += " | ";
      leg += TFName(g_LTF[k]);
     }
   leg += g_Auto ? "   (AUTO: grafico " + TFName(_Period) + ")" : "   (MANUAL)";
   ExtCanvas.FontSet("Segoe UI", 10, FW_NORMAL);
   ExtCanvas.TextOut(g_Width - 10, botY + 6, leg, ColorToARGB(corTxt, 230), TA_RIGHT);
 
   ExtCanvas.Update();
  }
//+------------------------------------------------------------------+
 

