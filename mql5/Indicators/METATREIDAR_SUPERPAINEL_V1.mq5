//+------------------------------------------------------------------+
//|                                  METATREIDAR_SUPER_PAINEL_V1.mq5 |
//|          MetaTreidar.com.br // Centro de Comando & Projecao 5-15m|
//|   Confluencia SMC/FVG + Matrioshka + AL_MA + MACD + Radar 5/10/15|
//+------------------------------------------------------------------+
#property copyright "MetaTreidar.com.br - Fabiano Correia Pires Monteiro"
#property link      "https://www.metatreidar.com.br"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   2

//--- Plota a linha guia AL_MA (EMA 21) e a EMA 50 no grafico ativo
#property indicator_label1  "AL_MA (Guia 21)"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDeepSkyBlue
#property indicator_width1  2

#property indicator_label2  "EMA 50 (Estrutural)"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrGold
#property indicator_width2  1

//--- Inputs
input group "=== 01. POSICAO DO SUPER PAINEL ==="
input ENUM_BASE_CORNER InpCanto     = CORNER_LEFT_LOWER; // Canto inferior direito (livre do FIBO369)
input int              InpX         = 350;                // Distancia X da borda direita
input int              InpY         = 18;                 // Distancia Y da borda inferior
input color            InpBgColor   = C'11,16,28';        // Fundo Cockpit

input group "=== 02. CALIBRACAO DOS MOTORES ==="
input int              InpSwingBars = 45;                 // Barras para Estrutura SMC
input double           InpMinRR     = 2.5;                // Risco/Retorno minimo SMC
input int              InpJanelaVel = 15;                 // Segundos para medir aceleracao (5/10/15m)

//--- Buffers
double BufAlma[], BufEma50[];

//--- Estados dos Botoes Interativos
bool g_showSMC  = true;
bool g_showFVG  = true;
bool g_showProj = true;

//--- Handles MTF
int hEma20_M1, hEma50_M1, hEma20_M5, hEma50_M5, hEma20_M15, hEma50_M15, hEma20_H1, hEma50_H1;
int hATR, hMACD;

//--- Memoria de Velocidade (Derivada de Espaco-Tempo)
double g_spreadM1_ant = 0, g_spreadM5_ant = 0, g_spreadM15_ant = 0;
double g_velM1 = 0, g_velM5 = 0, g_velM15 = 0;
ulong  g_lastVelMs = 0;

string PFX = "MT_SUPER_" + IntegerToString(ChartID()) + "_";

//+------------------------------------------------------------------+
//| Leitura segura de handle                                         |
//+------------------------------------------------------------------+
double GetVal(int handle, int bufIdx=0, int shift=0)
  {
   if(handle == INVALID_HANDLE) return 0.0;
   double b[2];
   int c = CopyBuffer(handle, bufIdx, shift, 2, b);
   if(c <= 0) return 0.0;
   return (c == 2 && b[1] > 0.0 && b[1] != EMPTY_VALUE) ? b[1] : b[0];
  }

string TimerCandle(ENUM_TIMEFRAMES tf)
  {
   datetime t0 = iTime(_Symbol, tf, 0);
   int rest = (int)((t0 + PeriodSeconds(tf)) - TimeCurrent());
   if(rest < 0) rest = 0;
   return StringFormat("%02d:%02d", rest / 60, rest % 60);
  }

//+------------------------------------------------------------------+
//| Calculo da Forca Interna do Candle (Estilo Matrioshka V4)        |
//+------------------------------------------------------------------+
double CalcForcaCompraPct()
  {
   double o = iOpen(_Symbol, _Period, 0);
   double h = iHigh(_Symbol, _Period, 0);
   double l = iLow(_Symbol, _Period, 0);
   double c = iClose(_Symbol, _Period, 0);
   double rng = MathMax(_Point, h - l);
   double pc  = (c - o) / rng;
   double clv = ((c - l) - (h - c)) / rng;
   double fc  = 50.0 + pc * 30.0 + clv * 20.0;
   return MathMax(5.0, MathMin(95.0, fc));
  }

//+------------------------------------------------------------------+
//| Desenho de Objetos Visuais no Grafico                            |
//+------------------------------------------------------------------+
void SetRect(string id, datetime t1, double p1, datetime t2, double p2, color cor, bool fill)
  {
   string nm = PFX + id;
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t1);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p1);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, cor);
   ObjectSetInteger(0, nm, OBJPROP_FILL, fill);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
  }

void SetTrend(string id, datetime t1, double p1, datetime t2, double p2, color cor, ENUM_LINE_STYLE st, int w)
  {
   string nm = PFX + id;
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_TREND, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t1);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p1);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, st);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, w);
   ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
  }

void SetText(string id, datetime t, double p, string txt, color cor)
  {
   string nm = PFX + id;
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_TEXT, 0, t, p);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, cor);
   ObjectSetString(0, nm, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_LEFT);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
  }

void DesenharBotao(string id, int xDist, int yDist, int w, string txt, bool on)
  {
   string nm = PFX + id;
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, InpCanto);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, xDist);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, yDist);
   ObjectSetInteger(0, nm, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nm, OBJPROP_YSIZE, 20);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt + (on ? " [ON]" : " [OFF]"));
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, on ? C'16,120,65' : C'120,30,30');
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clrWhite);
   ObjectSetString(0, nm, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, nm, OBJPROP_STATE, false);
  }

//+------------------------------------------------------------------+
//| OnInit / OnDeinit                                                |
//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0, BufAlma,  INDICATOR_DATA);
   SetIndexBuffer(1, BufEma50, INDICATOR_DATA);

   hEma20_M1  = iMA(_Symbol, PERIOD_M1,  20, 0, MODE_EMA, PRICE_CLOSE);
   hEma50_M1  = iMA(_Symbol, PERIOD_M1,  50, 0, MODE_EMA, PRICE_CLOSE);
   hEma20_M5  = iMA(_Symbol, PERIOD_M5,  20, 0, MODE_EMA, PRICE_CLOSE);
   hEma50_M5  = iMA(_Symbol, PERIOD_M5,  50, 0, MODE_EMA, PRICE_CLOSE);
   hEma20_M15 = iMA(_Symbol, PERIOD_M15, 20, 0, MODE_EMA, PRICE_CLOSE);
   hEma50_M15 = iMA(_Symbol, PERIOD_M15, 50, 0, MODE_EMA, PRICE_CLOSE);
   hEma20_H1  = iMA(_Symbol, PERIOD_H1,  20, 0, MODE_EMA, PRICE_CLOSE);
   hEma50_H1  = iMA(_Symbol, PERIOD_H1,  50, 0, MODE_EMA, PRICE_CLOSE);
   hATR       = iATR(_Symbol, _Period, 14);
   hMACD      = iMACD(_Symbol, _Period, 12, 26, 9, PRICE_CLOSE);

   EventSetMillisecondTimer(500);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   IndicatorRelease(hEma20_M1); IndicatorRelease(hEma50_M1);
   IndicatorRelease(hEma20_M5); IndicatorRelease(hEma50_M5);
   IndicatorRelease(hEma20_M15);IndicatorRelease(hEma50_M15);
   IndicatorRelease(hEma20_H1); IndicatorRelease(hEma50_H1);
   IndicatorRelease(hATR);      IndicatorRelease(hMACD);
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| Atualiza Velocidade de Espaco-Tempo (5m, 10m, 15m)               |
//+------------------------------------------------------------------+
void AtualizarVelocidade()
  {
   ulong agora = GetTickCount64();
   ulong janMs = (ulong)MathMax(5, InpJanelaVel) * 1000;
   if(g_lastVelMs != 0 && (agora - g_lastVelMs) < janMs) return;

   double dtMin = (g_lastVelMs > 0) ? MathMax(0.08, (double)(agora - g_lastVelMs) / 60000.0) : 0.25;

   double spM1  = (GetVal(hEma20_M1)  - GetVal(hEma50_M1))  / _Point;
   double spM5  = (GetVal(hEma20_M5)  - GetVal(hEma50_M5))  / _Point;
   double spM15 = (GetVal(hEma20_M15) - GetVal(hEma50_M15)) / _Point;

   if(g_spreadM1_ant  != 0) g_velM1  = (spM1  - g_spreadM1_ant)  / dtMin;
   if(g_spreadM5_ant  != 0) g_velM5  = (spM5  - g_spreadM5_ant)  / dtMin;
   if(g_spreadM15_ant != 0) g_velM15 = (spM15 - g_spreadM15_ant) / dtMin;

   g_spreadM1_ant  = spM1;
   g_spreadM5_ant  = spM5;
   g_spreadM15_ant = spM15;
   g_lastVelMs     = agora;
  }

//+------------------------------------------------------------------+
//| Processa Estrutura SMC, FVG, Confluencia e Projecao 5/10/15m     |
//+------------------------------------------------------------------+
void ProcessarCentroComando()
  {
   AtualizarVelocidade();

   int look = InpSwingBars;
   double h[], l[], o[], c[];
   datetime t[];
   ArraySetAsSeries(h, true); ArraySetAsSeries(l, true);
   ArraySetAsSeries(o, true); ArraySetAsSeries(c, true);
   ArraySetAsSeries(t, true);

   if(CopyHigh(_Symbol, _Period, 0, look, h) <= 0) return;
   if(CopyLow(_Symbol, _Period, 0, look, l)  <= 0) return;
   if(CopyOpen(_Symbol, _Period, 0, look, o) <= 0) return;
   if(CopyClose(_Symbol, _Period, 0, look, c)<= 0) return;
   if(CopyTime(_Symbol, _Period, 0, look, t) <= 0) return;

   double atrAtual = MathMax(_Point, GetVal(hATR));
   double preco    = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   //--- 1. Estrutura SMC (Topo e Fundo Estrutural)
   int idxT = -1, idxF = -1;
   for(int i = 3; i < look - 3; i++)
     {
      if(idxT < 0 && h[i] > h[i-1] && h[i] > h[i-2] && h[i] >= h[i+1] && h[i] >= h[i+2]) idxT = i;
      if(idxF < 0 && l[i] < l[i-1] && l[i] < l[i-2] && l[i] <= l[i+1] && l[i] <= l[i+2]) idxF = i;
      if(idxT >= 0 && idxF >= 0) break;
     }
   if(idxT < 0) idxT = 3;
   if(idxF < 0) idxF = 3;

   double topoEst  = h[idxT];
   double fundoEst = l[idxF];
   bool smcAlta    = (preco > fundoEst && (idxF > idxT || preco > topoEst));
   if(preco < fundoEst) smcAlta = false;

   datetime tFim = t[0] + PeriodSeconds(_Period) * 15;

   //--- Desenha ou limpa Camada SMC
   ObjectsDeleteAll(0, PFX + "SMC_");
   double zTop = 0, zBot = 0, rr = 0;
   if(smcAlta)
     {
      zTop = MathMax(o[idxF], h[idxF]); zBot = l[idxF];
      double stop = zBot - atrAtual * 0.15;
      rr = (topoEst - zTop) / MathMax(_Point, zTop - stop);
      if(g_showSMC)
        {
         SetRect("SMC_ZONA", t[idxF], zTop, tFim, zBot, C'22,163,74', true);
         SetTrend("SMC_ALVO", t[idxT], topoEst, tFim, topoEst, clrDodgerBlue, STYLE_DASH, 1);
         SetText("SMC_TXT_A", tFim, topoEst, StringFormat(" ALVO SMC (RR %.1f:1)", rr), clrDodgerBlue);
         SetText("SMC_TXT_Z", t[idxF], zTop, " DEMANDA SMC", clrLime);
        }
     }
   else
     {
      zTop = h[idxT]; zBot = MathMin(o[idxT], l[idxT]);
      double stop = zTop + atrAtual * 0.15;
      rr = (zBot - fundoEst) / MathMax(_Point, stop - zBot);
      if(g_showSMC)
        {
         SetRect("SMC_ZONA", t[idxT], zTop, tFim, zBot, C'220,38,38', true);
         SetTrend("SMC_ALVO", t[idxF], fundoEst, tFim, fundoEst, clrTomato, STYLE_DASH, 1);
         SetText("SMC_TXT_A", tFim, fundoEst, StringFormat(" ALVO SMC (RR %.1f:1)", rr), clrTomato);
         SetText("SMC_TXT_Z", t[idxT], zTop, " OFERTA SMC", clrTomato);
        }
     }

   //--- 2. Camada FVG (Ineficiencia)
   ObjectsDeleteAll(0, PFX + "FVG_");
   bool temFVG = false;
   for(int i = 1; i < look - 3; i++)
     {
      if(smcAlta && l[i] > h[i+2] && (l[i] - h[i+2]) >= atrAtual * 0.25)
        {
         temFVG = true;
         if(g_showFVG)
           {
            SetRect("FVG_BOX", t[i+2], l[i], tFim, h[i+2], clrDeepSkyBlue, false);
            SetText("FVG_TXT", tFim, (l[i]+h[i+2])/2.0, " FVG COMPRA", clrDeepSkyBlue);
           }
         break;
        }
      if(!smcAlta && h[i] < l[i+2] && (l[i+2] - h[i]) >= atrAtual * 0.25)
        {
         temFVG = true;
         if(g_showFVG)
           {
            SetRect("FVG_BOX", t[i+2], l[i+2], tFim, h[i], clrDeepSkyBlue, false);
            SetText("FVG_TXT", tFim, (l[i+2]+h[i])/2.0, " FVG VENDA", clrDeepSkyBlue);
           }
         break;
        }
     }

   //--- 3. Votacao dos 5 Motores (Confluencia Agora)
   double alma = GetVal(iMA(_Symbol, _Period, 21, 0, MODE_EMA, PRICE_CLOSE));
   double fc   = CalcForcaCompraPct();
   double m0   = GetVal(hMACD, 0, 0) - GetVal(hMACD, 1, 0);
   double m1   = GetVal(hMACD, 0, 1) - GetVal(hMACD, 1, 1);
   bool h1Alta = (GetVal(hEma20_H1) > GetVal(hEma50_H1));

   int votosAlta = 0, votosBaixa = 0;
   if(smcAlta) votosAlta++; else votosBaixa++;
   if(preco > alma) votosAlta++; else votosBaixa++;
   if(fc >= 60.0) votosAlta++; else if(fc <= 40.0) votosBaixa++;
   if(m0 > m1) votosAlta++; else votosBaixa++;
   if(h1Alta) votosAlta++; else votosBaixa++;

   //--- 4. Projecao Matematica para +5, +10 e +15 Minutos
   // Combina ritmo do M1/M5 com a forca interna atual
   double ritmoBase = (g_velM1 * 0.4) + (g_velM5 * 0.6);
   if(MathAbs(ritmoBase) < 1.0)
      ritmoBase = ((fc - 50.0) / 50.0) * (atrAtual / _Point) * 0.08;

   double d5  = ritmoBase * 5.0;
   double d10 = ritmoBase * 10.0;
   double d15 = ritmoBase * 15.0;

   double p5  = preco + d5  * _Point;
   double p10 = preco + d10 * _Point;
   double p15 = preco + d15 * _Point;

   ObjectsDeleteAll(0, PFX + "PRJ_");
   if(g_showProj)
     {
      SetTrend("PRJ_L5",  t[0], p5,  t[0] + 300, p5,  clrAqua, STYLE_DOT, 1);
      SetText("PRJ_T5",   t[0] + 300, p5,  StringFormat(" +5m: %." + IntegerToString(_Digits) + "f (%+.0fpt)", p5, d5), clrAqua);

      SetTrend("PRJ_L15", t[0], p15, t[0] + 900, p15, clrGold, STYLE_DASH, 1);
      SetText("PRJ_T15",  t[0] + 900, p15, StringFormat(" +15m: %." + IntegerToString(_Digits) + "f (%+.0fpt)", p15, d15), clrGold);
     }

   //--- 5. Desenha o Super Painel Cockpit
   int alt = 150, larg = 450;
   bool isLower = (InpCanto == CORNER_LEFT_LOWER || InpCanto == CORNER_RIGHT_LOWER);

   string bg = PFX + "BG";
   if(ObjectFind(0, bg) < 0) ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, InpCanto);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, InpX);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, isLower ? (InpY + alt) : InpY);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, larg);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, alt);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, InpBgColor);
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, clrDeepSkyBlue);

string linhas[10];
   color  cL[10];

   linhas[0]  = "METATREIDAR // SUPER PAINEL & PROJECAO 5-10-15 MIN";
   cL[0]      = clrDeepSkyBlue;

   linhas[1]  = StringFormat("PLACAR GERAL: ALTA %d x %d BAIXA | Candle: C%.0f%% / V%.0f%%",
                             votosAlta, votosBaixa, fc, 100.0 - fc);
   cL[1]      = (votosAlta >= 4) ? clrLime : ((votosBaixa >= 4) ? clrTomato : clrGold);

   linhas[2]  = StringFormat("1. SMC Felipe: %s | RR Alvo: %.1f:1 (%s) %s",
                             smcAlta ? "ALTA" : "BAIXA", rr, (rr >= InpMinRR ? "OK" : "<2.5"),
                             temFVG ? "+ FVG" : "");
   cL[2]      = smcAlta ? clrLimeGreen : clrTomato;

   linhas[3]  = StringFormat("2. Guia AL_MA: Preco %s (Dist: %.0f pts) | H1: %s",
                             (preco > alma ? "ACIMA" : "ABAIXO"), MathAbs(preco - alma)/_Point,
                             h1Alta ? "ALTA" : "BAIXA");
   cL[3]      = (preco > alma) ? clrLimeGreen : clrTomato;

   linhas[4]  = StringFormat("3. MACD Impulso: %s | Fecha M15: %s | H1: %s",
                             (m0 > m1 ? "GANHANDO FORCA ALTA" : "PRESSAO VENDEDORA"),
                             TimerCandle(PERIOD_M15), TimerCandle(PERIOD_H1));
   cL[4]      = (m0 > m1) ? clrAqua : clrOrange;

   linhas[5]  = "--------------------------------------------------------";
   cL[5]      = clrSlateGray;

   linhas[6]  = StringFormat("PROJECAO +05 MIN: %." + IntegerToString(_Digits) + "f  (%+.0f pts)", p5, d5);
   cL[6]      = (d5 >= 0) ? clrLime : clrTomato;

   linhas[7]  = StringFormat("PROJECAO +10 MIN: %." + IntegerToString(_Digits) + "f  (%+.0f pts)", p10, d10);
   cL[7]      = (d10 >= 0) ? clrLime : clrTomato;

   linhas[8]  = StringFormat("PROJECAO +15 MIN: %." + IntegerToString(_Digits) + "f  (%+.0f pts)", p15, d15);
   cL[8]      = (d15 >= 0) ? clrLime : clrTomato;

   if(votosAlta >= 4 && preco > alma)
      { linhas[9] = "VEREDITO: COMPRA ALINHADA - Proteger SL abaixo da AL_MA."; cL[9] = clrLime; }
   else if(votosBaixa >= 4 && preco < alma)
      { linhas[9] = "VEREDITO: QUEDA DOMINANTE - Nao comprar contra o fluxo."; cL[9] = clrTomato; }
   else
      { linhas[9] = "VEREDITO: TRANSICAO / BRIGA - Aguardar confirmacao."; cL[9] = clrGold; }

   for(int i = 0; i < 10; i++)
     {
      string nm = PFX + "TXT_" + IntegerToString(i);
      if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, nm, OBJPROP_CORNER, InpCanto);
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, isLower ? ANCHOR_LEFT_LOWER : ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, InpX - 12);
      int yPos = isLower ? (InpY + alt - 22 - (i * 20)) : (InpY + 10 + (i * 20));
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, yPos);
      ObjectSetString(0, nm, OBJPROP_TEXT, linhas[i]);
      ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, cL[i]);
     }

   // Botoes Interativos na base do Super Painel
   int yBtn = isLower ? (InpY + 26) : (InpY + alt - 26);
   DesenharBotao("BTN_SMC",  InpX - 12,       yBtn, 145, "Zonas SMC",    g_showSMC);
   DesenharBotao("BTN_FVG",  InpX - 12 - 152, yBtn, 145, "FVG",          g_showFVG);
   DesenharBotao("BTN_PROJ", InpX - 12 - 304, yBtn, 150, "Linhas 5/15m", g_showProj);
  }

//+------------------------------------------------------------------+
//| OnCalculate / OnTimer / OnChartEvent                             |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
  {
   int h21 = iMA(_Symbol, _Period, 21, 0, MODE_EMA, PRICE_CLOSE);
   int h50 = iMA(_Symbol, _Period, 50, 0, MODE_EMA, PRICE_CLOSE);
   if(h21 != INVALID_HANDLE) { CopyBuffer(h21, 0, 0, rates_total, BufAlma);  IndicatorRelease(h21); }
   if(h50 != INVALID_HANDLE) { CopyBuffer(h50, 0, 0, rates_total, BufEma50); IndicatorRelease(h50); }

   ProcessarCentroComando();
   ChartRedraw();
   return rates_total;
  }

void OnTimer()
  {
   ProcessarCentroComando();
   ChartRedraw();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(sparam == PFX + "BTN_SMC")  g_showSMC  = !g_showSMC;
      if(sparam == PFX + "BTN_FVG")  g_showFVG  = !g_showFVG;
      if(sparam == PFX + "BTN_PROJ") g_showProj = !g_showProj;
      ProcessarCentroComando();
      ChartRedraw();
     }
  }
//+------------------------------------------------------------------+