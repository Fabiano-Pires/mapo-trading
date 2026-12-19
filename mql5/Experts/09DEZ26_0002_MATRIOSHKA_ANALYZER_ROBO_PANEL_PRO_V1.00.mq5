//+------------------------------------------------------------------+
//|                           Matrioshka_Analyzer_Robo_Panel_Pro.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                          MATRIOSHKA_ANALYZER.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
//|                                     BonecaRussa_Fractal_V4_1.mq5 |
//|        Anatomia Fractal Intercalada (Preenchido <-> Contorno)    |
//|                                                                  |
//|  NOVIDADES DA V4.14                                              |
//|   - ZOOM X: Botões X+ e X- para escalar largura dos candles.    |
//|   - COR POR TF: Inputs para cor de contorno de cada camada.     |
//|   - MODO CÍCLICO: Progressivo/Regressivo com timer (15s padrão).|
//|   - AUTO-AJUSTE: Botão RESET que volta zoom e posição ao padrão.|
//|   - INDICADOR EXTERNO: Campo para nome do indicador a carregar. |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Fractal V4 - Fabiano Correia Pires Monteiro"
#property version   "4.14"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0
 
#include <Canvas\Canvas.mqh>
 
enum ENUM_BG_MODE
  {
   BG_CHART  = 0,
   BG_CUSTOM = 1,
   BG_TRANSP = 2
  };

enum ENUM_STOP_TYPE
  {
   STOP_UTBOT = 0,
   STOP_AI_MA = 1
  };

enum ENUM_CYCLE_MODE
  {
   CYCLE_OFF = 0,         // Desligado
   CYCLE_PROGRESSIVE = 1, // M1 -> M5 -> M15 -> H1 -> H4 -> D1 -> M1...
   CYCLE_REGRESSIVE = 2   // D1 -> H4 -> H1 -> M15 -> M5 -> M1 -> D1...
  };
 
//--- Entradas
input group "=== TIMEFRAMES ==="
input bool            InpAutoTF            = true;
input bool            InpIncluirTFGrafico  = false;
input ENUM_TIMEFRAMES InpManualMacro       = PERIOD_H1;
 
input group "=== VISUAL ==="
input int             InpQtdPrincipal      = 5;
input bool            InpMacroPreenchido   = false;
input bool            InpMostrarPavios     = true;
input uchar           InpOpacidadeCheio    = 255;
input bool            InpMostrarS10        = false;
input int             InpFonteLegenda      = 14;
input int             InpFonteData         = 11;
input double          InpPassoZoomY        = 1.25;
input double          InpPassoZoomX        = 1.15;  // NOVO: passo do zoom horizontal
 
input group "=== CORES POR CAMADA (contorno) ==="
input color           InpCorMacro          = clrYellow;     // Cor contorno Macro
input color           InpCorSub1           = clrCyan;       // Cor contorno Sub1
input color           InpCorSub2           = clrMagenta;    // Cor contorno Sub2
input color           InpCorMicro          = clrOrange;     // Cor contorno Micro
 
input group "=== FUNDO ==="
input ENUM_BG_MODE    InpBgMode            = BG_CHART;
input color           InpCorFundo          = clrWhite;
input uchar           InpFundoOpacidade    = 255;
input color           InpCorTexto          = clrNONE;
input color           InpCorBordaCheio     = clrBlack;
input bool            InpDesenharAtras     = false;
input bool            InpOcultarCandlesMT  = false;
 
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

input group "=== INDICADORES EXTERNOS ==="
input bool            InpUsarStopExterno       = false;
input ENUM_STOP_TYPE  InpTipoStop              = STOP_UTBOT;
input int             InpStopATRPeriod         = 10;
input double          InpStopATRMult           = 1.5;
input int             InpStopMAPeriod          = 14;
input double          InpStopMAGap             = 0.85;

input bool            InpUsarZonasSR           = false;
input int             InpSRPivotDepth          = 3;
input int             InpSRMaxZones            = 3;
input uchar           InpSROpacidade           = 40;

input string          InpNomeIndicadorExt      = "";  // NOVO: nome do indicador a carregar

input group "=== MODO CÍCLICO (Randomico) ==="
input ENUM_CYCLE_MODE InpModoCiclico         = CYCLE_OFF;  // OFF / Progressivo / Regressivo
input int             InpIntervaloCiclo      = 15;         // Segundos entre trocas
 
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
ENUM_TIMEFRAMES g_LTF[4];            
int             g_LN          = 0;   
bool            g_ShowL[4];          
color           g_ColUp[4], g_ColDn[4];
color           g_ColBorda[4];  // NOVO: cores de contorno por camada
 
int      g_QtdCandles  = 5;
int      g_ShiftInicio = 0;
bool     g_MacroCheio  = false;
bool     g_ShowPavios  = true;
bool     g_ShowS10     = false;
ENUM_BG_MODE g_BgMode  = BG_CHART;
bool     g_dirty       = true;
double   g_ZoomY       = 1.0;    
double   g_ZoomX       = 1.0;    // NOVO: zoom horizontal
int      g_TopY        = 44;     
int      g_BotMargin   = 36;     
string   g_bn[];                 
int      g_bw[];                 
 
int      g_Width = 0, g_Height = 0;
int      g_CandleX1[], g_CandleX2[];

double   g_CurrentStopLevel = 0.0;
int      g_StopDirection    = 0; 

int      g_FooterFontSize = 9;
bool     g_ShowFooter = true;

// NOVO: controle do modo cíclico
int      g_CycleIndex = 0;
datetime g_LastCycleTime = 0;
 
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

// NOVO: avança o ciclo de timeframe
void AvancarCiclo()
  {
   if(InpModoCiclico == CYCLE_OFF) return;
   
   int im = IndiceBase(g_ManualTF);
   if(im < 0) im = 3; // H1 como padrão
   
   int total = ArraySize(g_Base);
   
   if(InpModoCiclico == CYCLE_PROGRESSIVE)
     {
      im = (im + 1) % total;  // M1->M5->M15->H1->H4->D1->W1->MN1->M1
     }
   else if(InpModoCiclico == CYCLE_REGRESSIVE)
     {
      im = (im - 1 + total) % total;  // D1->H4->H1->M15->M5->M1->D1
     }
   
   g_Auto = false;
   g_ManualTF = g_Base[im];
   g_ShiftInicio = 0;
   g_ZoomX = 1.0;  // reseta zoom ao mudar TF
   g_ZoomY = 1.0;
   g_QtdCandles = 5;
   ConstruirCamadas();
   g_dirty = true;
  }

double CalcularATR(const MqlRates &rates[], int period, int index)
  {
   if(index < period) return 0.0;
   double atr = 0.0;
   for(int i = 0; i < period; i++)
     {
      int idx = index - i;
      double tr = rates[idx].high - rates[idx].low;
      if(idx > 0)
        {
         double gap1 = MathAbs(rates[idx].high - rates[idx-1].close);
         double gap2 = MathAbs(rates[idx].low - rates[idx-1].close);
         tr = MathMax(tr, MathMax(gap1, gap2));
        }
      atr += tr;
     }
   return atr / period;
  }

void AtualizarNivelStop(const MqlRates &rates[], int total)
  {
   if(!InpUsarStopExterno || total < InpStopATRPeriod + 2) 
     {
      g_CurrentStopLevel = 0.0;
      g_StopDirection = 0;
      return;
     }

   int idx = total - 2; 
   double src = rates[idx].close;
   double atr = CalcularATR(rates, InpStopATRPeriod, idx);
   double step = atr * InpStopATRMult;

   if(g_StopDirection == 0) 
     {
      g_CurrentStopLevel = src - step;
      g_StopDirection = 1;
     }
   else
     {
      double prevStop = g_CurrentStopLevel;
      double prevSrc = rates[idx-1].close;

      if(InpTipoStop == STOP_UTBOT)
        {
         if(src > prevStop && prevSrc > prevStop)
            g_CurrentStopLevel = MathMax(prevStop, src - step);
         else if(src < prevStop && prevSrc < prevStop)
            g_CurrentStopLevel = MathMin(prevStop, src + step);
         else if(src > prevStop)
           { g_CurrentStopLevel = src - step; g_StopDirection = 1; }
         else
           { g_CurrentStopLevel = src + step; g_StopDirection = -1; }
        }
      else 
        {
         double media = CalcularATR(rates, InpStopMAPeriod, idx); 
         if(src > media)
           { g_CurrentStopLevel = media - (step * InpStopMAGap); g_StopDirection = 1; }
         else
           { g_CurrentStopLevel = media + (step * InpStopMAGap); g_StopDirection = -1; }
        }
     }
  }
 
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
int OnInit()
  {
   g_QtdCandles = MathMax(1, MathMin(12, InpQtdPrincipal));
   g_MacroCheio = InpMacroPreenchido;
   g_ShowPavios = InpMostrarPavios;
   g_ShowS10    = InpMostrarS10;
   g_BgMode     = InpBgMode;
   g_BotMargin  = MathMax(28, MathMin(18, MathMax(8, InpFonteLegenda)) * 2 + 8);
   g_Auto       = InpAutoTF;
   g_ManualTF   = (IndiceBase(InpManualMacro) >= 0) ? InpManualMacro : PERIOD_H1;
 
   for(int k = 0; k < 4; k++) { g_ShowL[k] = true; g_LTF[k] = PERIOD_CURRENT; }
   g_ColUp[0] = InpMacroAlta;  g_ColDn[0] = InpMacroBaixa;
   g_ColUp[1] = InpSub1Alta;   g_ColDn[1] = InpSub1Baixa;
   g_ColUp[2] = InpSub2Alta;   g_ColDn[2] = InpSub2Baixa;
   g_ColUp[3] = InpMicroAlta;  g_ColDn[3] = InpMicroBaixa;
   
   // NOVO: cores de contorno por camada
   g_ColBorda[0] = InpCorMacro;
   g_ColBorda[1] = InpCorSub1;
   g_ColBorda[2] = InpCorSub2;
   g_ColBorda[3] = InpCorMicro;
 
   if(InpOcultarCandlesMT) OcultarCandlesMT();
   else                    RestaurarCandlesMT();
 
   ConstruirCamadas();
   CriarCanvas();
   CriarPainel();
   EventSetMillisecondTimer(400);
   g_dirty = true;
   g_LastCycleTime = TimeCurrent();
   DesenharTudo();
   return(INIT_SUCCEEDED);
  }
 
void OnDeinit(const int reason)
  {
   EventKillTimer();
   ExtCanvas.Destroy();
   ObjectsDeleteAll(0, Prefixo);
   if(reason != REASON_CHARTCHANGE)
      RestaurarCandlesMT();
   ChartRedraw();
  }
 
int OnCalculate(const int rates_total, const int prev_calculated,
                const datetime &time[], const double &open[], const double &high[],
                const double &low[], const double &close[], const long &tick_volume[],
                const long &volume[], const int &spread[])
  {
   g_dirty = true;
   return(rates_total);
  }
 
void OnTimer()
  {
   // NOVO: lógica do modo cíclico
   if(InpModoCiclico != CYCLE_OFF)
     {
      datetime agora = TimeCurrent();
      if(agora - g_LastCycleTime >= InpIntervaloCiclo)
        {
         AvancarCiclo();
         g_LastCycleTime = agora;
        }
     }
   
   if(!g_dirty) return;
   g_dirty = false;
   DesenharTudo();
  }
 
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE)
     {
      CriarCanvas();
      if(g_Auto) ConstruirCamadas();
      OrganizarBotoes();
      g_dirty = true;
     }
   else if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(StringFind(sparam, Prefixo) != 0) return;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
 
      if(sparam == Prefixo + "BTN_TF")
        {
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
      else if(sparam == Prefixo + "BTN_NUP")   { MudarNivel(+1); }
      else if(sparam == Prefixo + "BTN_NDN")   { MudarNivel(-1); }
      else if(sparam == Prefixo + "BTN_YP")    { g_ZoomY = MathMin(20.0, g_ZoomY * MathMax(1.05, InpPassoZoomY)); }
      else if(sparam == Prefixo + "BTN_YM")    { g_ZoomY = MathMax(0.4,  g_ZoomY / MathMax(1.05, InpPassoZoomY)); }
      else if(sparam == Prefixo + "BTN_YR")    { g_ZoomY = 1.0; }
      // NOVO: zoom horizontal
      else if(sparam == Prefixo + "BTN_XP")    { g_ZoomX = MathMin(5.0, g_ZoomX * InpPassoZoomX); }
      else if(sparam == Prefixo + "BTN_XM")    { g_ZoomX = MathMax(0.3, g_ZoomX / InpPassoZoomX); }
      else if(sparam == Prefixo + "BTN_XR")    { g_ZoomX = 1.0; }
      // NOVO: auto-ajuste (reset geral)
      else if(sparam == Prefixo + "BTN_RESET") { 
         g_ZoomX = 1.0; g_ZoomY = 1.0; g_QtdCandles = 5; 
         g_ShiftInicio = 0; g_MacroCheio = false;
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
      else if(sparam == Prefixo + "BTN_TXT_MAIS")  { g_FooterFontSize = MathMin(20, g_FooterFontSize + 1); }
      else if(sparam == Prefixo + "BTN_TXT_MENOS") { g_FooterFontSize = MathMax(6, g_FooterFontSize - 1); }
      else if(sparam == Prefixo + "BTN_TXT_VIS")   { g_ShowFooter = !g_ShowFooter; }
 
      AtualizarTextosPainel();
      DesenharTudo();
     }
   else if(id == CHARTEVENT_CLICK)
     {
      int clickX = (int)lparam;
      int clickY = (int)dparam;
      if(clickY > g_TopY + 1 && clickY < g_Height - g_BotMargin)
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
      ExtCanvas.Resize(w, h);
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
 
void AddBtn(const string nome, const int w, const string texto, const string dica)
  {
   CriarBotao(nome, 10, 8, w, 24, texto);
   ObjectSetString(0, Prefixo + nome, OBJPROP_TOOLTIP, dica);
   int n = ArraySize(g_bn);
   ArrayResize(g_bn, n + 1);
   ArrayResize(g_bw, n + 1);
   g_bn[n] = nome;
   g_bw[n] = w;
  }
 
bool BotaoVisivel(const string nome)
  {
   if(nome == "BTN_C2") return (g_LN > 1);
   if(nome == "BTN_C3") return (g_LN > 2);
   if(nome == "BTN_C4") return (g_LN > 3);
   return true;
  }
 
void OrganizarBotoes()
  {
   int h = 24, x = 10, y = 8, rows = 1;
   int maxX = (g_Width > 300) ? g_Width - 10 : 1200;
   for(int i = 0; i < ArraySize(g_bn); i++)
     {
      string o = Prefixo + g_bn[i];
      if(!BotaoVisivel(g_bn[i]))
        {
         ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_NO_PERIODS);
         continue;
        }
      ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);
      if(x + g_bw[i] > maxX && x > 10) { x = 10; y += h + 4; rows++; }
      ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
      x += g_bw[i] + 3;
     }
   int novoTop = 44 + (rows - 1) * (h + 4);
   if(novoTop != g_TopY) { g_TopY = novoTop; g_dirty = true; }
  }
 
void MudarNivel(const int dir)
  {
   int im = IndiceBase(g_LTF[0]);
   if(im < 0) im = 3;
   int ni = im + dir;
   if(ni < 0 || ni >= ArraySize(g_Base)) return;
   g_Auto = false;
   g_ManualTF = g_Base[ni];
   g_ShiftInicio = 0;
   ConstruirCamadas();
  }
 
void CriarPainel()
  {
   ArrayResize(g_bn, 0);
   ArrayResize(g_bw, 0);
   AddBtn("BTN_TF",    78, "TF: AUTO", "Modo do timeframe");
   AddBtn("BTN_NDN",   34, "TF-",      "Desce um nivel");
   AddBtn("BTN_NUP",   34, "TF+",      "Sobe um nivel");
   AddBtn("BTN_Q1",    24, "1",        "1 candle macro");
   AddBtn("BTN_Q2",    24, "2",        "2 candles macro");
   AddBtn("BTN_Q3",    24, "3",        "3 candles macro");
   AddBtn("BTN_Q5",    24, "5",        "5 candles macro");
   AddBtn("BTN_MENOS", 22, "-",        "Um candle a menos");
   AddBtn("BTN_QTD",   36, "5",        "Qtd candles macro");
   AddBtn("BTN_MAIS",  22, "+",        "Um candle a mais");
   AddBtn("BTN_ANT",   26, "<",        "Voltar no tempo");
   AddBtn("BTN_ATUAL", 48, "ATUAL",    "Candle mais recente");
   AddBtn("BTN_PROX",  26, ">",        "Avancar no tempo");
   AddBtn("BTN_INV",  118, "MACRO: CONTORNO", "Preenchido ou contorno");
   AddBtn("BTN_PAVIO", 74, "PAVIO: ON", "Liga/desliga pavios");
   AddBtn("BTN_C2",    60, "-",        "Liga/desliga subcamada 1");
   AddBtn("BTN_C3",    60, "-",        "Liga/desliga subcamada 2");
   AddBtn("BTN_C4",    60, "-",        "Liga/desliga subcamada 3");
   AddBtn("BTN_S10",   60, "S10: OFF", "Candles de 10 segundos");
   AddBtn("BTN_BG",   110, "FUNDO: GRAFICO", "Modo do fundo");
   AddBtn("BTN_YM",    28, "Y-",       "Zoom vertical -");
   AddBtn("BTN_YR",    58, "Y:1.0x",   "Zoom vertical reset");
   AddBtn("BTN_YP",    28, "Y+",       "Zoom vertical +");
   // NOVO: zoom horizontal
   AddBtn("BTN_XM",    28, "X-",       "Zoom horizontal - (afasta)");
   AddBtn("BTN_XR",    58, "X:1.0x",   "Zoom horizontal reset");
   AddBtn("BTN_XP",    28, "X+",       "Zoom horizontal + (aproxima)");
   // NOVO: auto-ajuste
   AddBtn("BTN_RESET", 58, "RESET",    "Auto-ajuste: reseta zoom e posição");
   // Rodapé
   AddBtn("BTN_TXT_MENOS", 24, "TXT-", "Diminui fonte do rodapé");
   AddBtn("BTN_TXT_VIS",   48, "TXT: ON", "Mostra/Oculta rodapé");
   AddBtn("BTN_TXT_MAIS",  24, "TXT+", "Aumenta fonte do rodapé");
 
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
 
   ObjectSetString(0, Prefixo + "BTN_YR", OBJPROP_TEXT, StringFormat("Y:%.1fx", g_ZoomY));
   ObjectSetInteger(0, Prefixo + "BTN_YR", OBJPROP_BGCOLOR, MathAbs(g_ZoomY - 1.0) < 0.001 ? C'35,39,46' : C'160,90,0');
   
   // NOVO: botões X e RESET
   ObjectSetString(0, Prefixo + "BTN_XR", OBJPROP_TEXT, StringFormat("X:%.1fx", g_ZoomX));
   ObjectSetInteger(0, Prefixo + "BTN_XR", OBJPROP_BGCOLOR, MathAbs(g_ZoomX - 1.0) < 0.001 ? C'35,39,46' : C'160,90,0');
   
   string cicloTxt = "CICLO: OFF";
   if(InpModoCiclico == CYCLE_PROGRESSIVE) cicloTxt = "CICLO: PROG";
   else if(InpModoCiclico == CYCLE_REGRESSIVE) cicloTxt = "CICLO: REG";
   
   ObjectSetString(0, Prefixo + "BTN_RESET", OBJPROP_TEXT, cicloTxt == "CICLO: OFF" ? "RESET" : cicloTxt);
   color cicloCor = C'35,39,46';
   if(InpModoCiclico == CYCLE_PROGRESSIVE) cicloCor = C'25,115,60';
   else if(InpModoCiclico == CYCLE_REGRESSIVE) cicloCor = C'180,90,0';
   ObjectSetInteger(0, Prefixo + "BTN_RESET", OBJPROP_BGCOLOR, cicloCor);

   ObjectSetString(0, Prefixo + "BTN_TXT_VIS", OBJPROP_TEXT, g_ShowFooter ? "TXT: ON" : "TXT: OFF");
   ObjectSetInteger(0, Prefixo + "BTN_TXT_VIS", OBJPROP_BGCOLOR, g_ShowFooter ? C'25,115,60' : C'70,70,75');

   OrganizarBotoes();
  }
 
//+------------------------------------------------------------------+
int PrecoParaY(double preco, double pMax, double pMin, int topY, int botY)
  {
   if(pMax <= pMin) return (topY + botY) / 2;
   double ratio = (pMax - preco) / (pMax - pMin);
   int y = topY + (int)MathRound(ratio * (botY - topY));
   if(y < topY) y = topY;
   if(y > botY) y = botY;
   return y;
  }
 
void DesenharCandle(int x1, int x2, double open, double high, double low, double close,
                    double pMax, double pMin, int topY, int botY,
                    color corAlta, color corBaixa, bool preenchido, int espLinha, int camada)
  {
   if(x2 < x1) return;
 
   bool  alta     = (close >= open);
   color cor      = alta ? corAlta : corBaixa;
   uint  colLinha = ColorToARGB(cor, 255);
   uint  colCorpo = ColorToARGB(cor, InpOpacidadeCheio);
   
   // NOVO: usa cor de contorno da camada se não estiver preenchido
   color corBorda = g_ColBorda[camada];
 
   int yOpen  = PrecoParaY(open,  pMax, pMin, topY, botY);
   int yClose = PrecoParaY(close, pMax, pMin, topY, botY);
   int yHigh  = PrecoParaY(high,  pMax, pMin, topY, botY);
   int yLow   = PrecoParaY(low,   pMax, pMin, topY, botY);
   int yTop   = MathMin(yOpen, yClose);
   int yBot   = MathMax(yOpen, yClose);
   if(yBot - yTop < 2) yBot = yTop + 2;
 
   if(x2 - x1 < 2)
     {
      ExtCanvas.LineVertical(x1, yHigh, yLow, colLinha);
      return;
     }
 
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
            ExtCanvas.Rectangle(x1 + b, yTop + b, x2 - b, yBot - b, ColorToARGB(corBorda, 255));
        }
     }
  }
 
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
                           g_ColUp[3], g_ColDn[3], preenchido, 1, 3);
        }
     }
  }
 
//+------------------------------------------------------------------+
void DesenharTudo()
  {
   if(!g_CanvasOk || g_Width <= 0 || g_Height <= 0) return;
 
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
      g_dirty = true;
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
   if(MathAbs(g_ZoomY - 1.0) > 0.001)
     {
      double centro = macroRates[0].close;
      double meia   = (pMax - pMin) / 2.0 / g_ZoomY;
      pMax = centro + meia;
      pMin = centro - meia;
     }
 
   int topY = g_TopY;
   int botY = g_Height - g_BotMargin;
   int margemX = 24;
   int areaLargura = g_Width - (margemX * 2);
   
   // NOVO: aplica zoom horizontal na largura
   int gap = (int)(12 * g_ZoomX);
   int larguraBase = (areaLargura - (gap * (copied - 1))) / copied;
   int larguraMacro = (int)(larguraBase * g_ZoomX);
   
   // Centraliza se o zoom X deixar espaço sobrando
   int totalLargura = copied * larguraMacro + (copied - 1) * gap;
   int offsetCentral = (areaLargura - totalLargura) / 2;
   if(offsetCentral < 0) offsetCentral = 0;
   
   if(larguraMacro < 4) { ExtCanvas.Update(); return; }
 
   ArrayResize(g_CandleX1, copied);
   ArrayResize(g_CandleX2, copied);
 
   bool cheio[4];
   cheio[0] = g_MacroCheio;
   for(int k = 1; k < 4; k++) cheio[k] = !cheio[k - 1];

   if(InpUsarStopExterno || InpUsarZonasSR)
     {
      AtualizarNivelStop(macroRates, copied);
      
      if(InpUsarStopExterno && g_CurrentStopLevel > 0.0)
        {
         int yStop = PrecoParaY(g_CurrentStopLevel, pMax, pMin, topY, botY);
         uint corStop = (g_StopDirection == 1) ? ColorToARGB(clrLime, 120) : ColorToARGB(clrRed, 120);
         
         for(int x = margemX; x < g_Width - margemX; x += 8)
           {
            ExtCanvas.LineHorizontal(x, x + 4, yStop, corStop);
           }
         
         ExtCanvas.FontSet("Segoe UI", 9, FW_BOLD);
         ExtCanvas.TextOut(margemX + 5, yStop - 12, "STOP: " + DoubleToString(g_CurrentStopLevel, _Digits), corStop);
        }

      if(InpUsarZonasSR)
        {
         for(int i = 1; i < copied - 1; i++)
           {
            if(i < InpSRPivotDepth || i >= copied - 1 - InpSRPivotDepth) continue;
            
            bool isHigh = true;
            bool isLow = true;
            for(int d = 1; d <= InpSRPivotDepth; d++)
              {
               if(macroRates[i].high <= macroRates[i-d].high || macroRates[i].high <= macroRates[i+d].high) isHigh = false;
               if(macroRates[i].low >= macroRates[i-d].low || macroRates[i].low >= macroRates[i+d].low) isLow = false;
              }
            
            if(isHigh || isLow)
              {
               double center = isHigh ? macroRates[i].high : macroRates[i].low;
               color zonaCor = isHigh ? InpMacroBaixa : InpMacroAlta;
               int yCenter = PrecoParaY(center, pMax, pMin, topY, botY);
               int yHalf = PrecoParaY(center + (_Point * 10), pMax, pMin, topY, botY);
               int hZone = MathAbs(yCenter - yHalf) * 3; 
               
               uint corZona = ColorToARGB(zonaCor, InpSROpacidade); 
               ExtCanvas.FillRectangle(margemX, yCenter - hZone/2, g_Width - margemX, yCenter + hZone/2, corZona);
              }
           }
        }
     }
 
   for(int idx = 0; idx < copied; idx++)
     {
      int mIdx = copied - 1 - idx;
      datetime tInicio = macroRates[mIdx].time;
      datetime tFim    = tInicio + secMacro;
 
      int x1 = margemX + offsetCentral + idx * (larguraMacro + gap);
      int x2 = x1 + larguraMacro;
      g_CandleX1[idx] = x1;
      g_CandleX2[idx] = x2;
 
      string lblTempo = (secMacro >= 86400) ? TimeToString(tInicio, TIME_DATE)
                                            : TimeToString(tInicio, TIME_DATE | TIME_MINUTES);
      ExtCanvas.FontSet("Segoe UI", MathMax(7, InpFonteData), FW_BOLD);
      ExtCanvas.TextOut(x1 + 4, botY + 5, lblTempo, ColorToARGB(corTxt, 220));
 
      if(cheio[0])
         DesenharCandle(x1, x2, macroRates[mIdx].open, macroRates[mIdx].high, macroRates[mIdx].low,
                        macroRates[mIdx].close, pMax, pMin, topY, botY, g_ColUp[0], g_ColDn[0], true, 3, 0);
 
      int xs = x1 + 4;
      int xe = x2 - 4;
      double pxs = (double)(xe - xs) / (double)secMacro;
      int ultimaAtiva = 0;
      for(int k = 1; k < g_LN; k++)
        {
         if(!g_ShowL[k]) continue;
         int ts = PeriodSeconds(g_LTF[k]);
         if(ts <= 0 || ts >= secMacro) continue;
         if(pxs * ts < 1.0) continue;
 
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
                           pMax, pMin, topY, botY, g_ColUp[k], g_ColDn[k], cheio[k], esp, k);
           }
        }
 
      if(g_ShowS10 && secMacro <= 900)
         DesenharCamadaS10(tInicio, tFim, secMacro, xs, xe, pMax, pMin, topY, botY, !cheio[ultimaAtiva]);
 
      if(!cheio[0])
         DesenharCandle(x1, x2, macroRates[mIdx].open, macroRates[mIdx].high, macroRates[mIdx].low,
                        macroRates[mIdx].close, pMax, pMin, topY, botY, g_ColUp[0], g_ColDn[0], false, 3, 0);
     }
 
   string nomes[];
   color  cores[];
   int    cnt = 0;
   for(int k = 0; k < g_LN; k++)
     {
      if(k > 0 && !g_ShowL[k]) continue;
      ArrayResize(nomes, cnt + 1);
      ArrayResize(cores, cnt + 1);
      nomes[cnt] = TFName(g_LTF[k]);
      cores[cnt] = g_ColUp[k];
      cnt++;
     }
   int fLeg = MathMax(8, MathMin(18, InpFonteLegenda));
   string sep  = "  |  ";
   string modo = g_Auto ? "   AUTO (grafico " + TFName(_Period) + ")" : "   MANUAL";
   ExtCanvas.FontSet("Segoe UI", fLeg, FW_BOLD);
   int total = 0;
   for(int i = 0; i < cnt; i++)
      total += ExtCanvas.TextWidth(nomes[i]) + ((i < cnt - 1) ? ExtCanvas.TextWidth(sep) : 0);
   ExtCanvas.FontSet("Segoe UI", MathMax(8, fLeg - 4), FW_NORMAL);
   int wModo = ExtCanvas.TextWidth(modo);
   int lx = g_Width - 10 - total - wModo;
   if(lx < 10) lx = 10;
   int ly = botY + 3;
   ExtCanvas.FontSet("Segoe UI", fLeg, FW_BOLD);
   for(int i = 0; i < cnt; i++)
     {
      ExtCanvas.TextOut(lx, ly, nomes[i], ColorToARGB(cores[i], 255));
      lx += ExtCanvas.TextWidth(nomes[i]);
      if(i < cnt - 1)
        {
         ExtCanvas.TextOut(lx, ly, sep, ColorToARGB(corTxt, 200));
         lx += ExtCanvas.TextWidth(sep);
        }
     }
   ExtCanvas.FontSet("Segoe UI", MathMax(8, fLeg - 4), FW_NORMAL);
   ExtCanvas.TextOut(lx, ly + 4, modo, ColorToARGB(corTxt, 200));
 
   if(g_ShowFooter)
     {
      int lineH = g_FooterFontSize + 6;
      int yAuth1 = g_Height - (lineH * 3) - 10;
      int yAuth2 = yAuth1 + lineH;
      int yAuth3 = yAuth2 + lineH;
      
      uint bgAuth = ColorToARGB(C'20,20,20', 210);
      
      ExtCanvas.FillRectangle(5, yAuth1 - 5, 420, yAuth3 + 10, bgAuth);
      
      ExtCanvas.FontSet("Segoe UI", g_FooterFontSize, FW_NORMAL);
      ExtCanvas.TextOut(10, yAuth1, "Autor Intelectual: Fabiano Correia Pires Monteiro", ColorToARGB(clrWhite, 255));
      ExtCanvas.TextOut(10, yAuth2, "Contato por Email: cpm.fabiano@gmail.com", ColorToARGB(clrWhite, 255));
      ExtCanvas.TextOut(10, yAuth3, "Expiracao da Licenca: 01/01/2027", ColorToARGB(clrYellow, 255));
     }
 
   ExtCanvas.Update();
  }
//+------------------------------------------------------------------+