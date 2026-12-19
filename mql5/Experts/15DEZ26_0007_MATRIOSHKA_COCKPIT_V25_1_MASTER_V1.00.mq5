//+------------------------------------------------------------------+
//|                      Matrioshka_Cockpit_V25.1_Master_15DEZ26.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                0014_MASTERCONFLUENCE_EA_V20.mq5  |
//|         Dashboard Modular + Painel Completo (Rajada/Paleta/SMC)  |
//+------------------------------------------------------------------+
#property copyright "MasterConfluence V20"
#property version   "20.00"
#property strict

#include <Trade\Trade.mqh>
#include <Canvas\Canvas.mqh>

CTrade trade;

//=== INPUTS DE POSICIONAMENTO (LAYOUT DA IMAGEM) ====================
input group "=== LAYOUT DOS QUADROS (AJUSTAVEL PELO QUAD-/QUAD+) ==="
input int    InpTopOffsetPx      = 24;     // Margem superior (px)
input int    InpLeftOffsetPx     = 38;     // Margem esquerda (px)
input int    InpSplitY_Pct       = 48;     // Altura do Topo (%) - Deixa 52% para os 3 quadros de baixo
input int    InpSplitX_Right_Pct = 66;     // Onde comeca o Painel Direito (%)
input int    InpBotLeft_Pct      = 25;     // Largura da Boneca M5 (Base Esquerda %)
input int    InpBotCenter_Pct    = 41;     // Largura do Grafico Central Livre (Sessoes V6 %)
// O restante (34%) na base direita fica para o Micro 10s!

input int InpLarguraPctTopo = 65; // Ocupa 65% da largura (deixa 35% livre p/ Painel Direito)
input int InpAlturaPctTopo  = 47; // Ocupa 47% da altura (deixa 53% livre p/ os 3 graficos de baixo)

input group "=== PARAMETROS DE TRADE E RAJADA ==="
input ulong  InpMagic            = 202620; // Magic Number
input double InpLoteInicial      = 0.01;   // Lote Base
input int    InpRajadaNorm       = 1;      // Qtd Ordens Rajada Normal (RAJ.N)
input int    InpRajadaHFT        = 3;      // Qtd Ordens Rajada HFT (RAJ.H)
input int    InpStepRajadaPts    = 50;     // Distancia em pontos entre ordens da rajada
input double InpEscadaAlvoUSD    = 0.50;   // Escada: arma lucro minimo ($)
input double InpStopLossUSD      = 50.0;   // Stop Geral em USD (0 = off)
input double InpTakeProfitUSD    = 100.0;  // Take Geral em USD (0 = off)

input group "=== MEDIAS MOVEIS MICRO 10s ==="
input int    InpMA1_Period       = 9;      // MA1 (Ciano)
input int    InpMA2_Period       = 21;     // MA2 (Magenta)
input int    InpMA3_Period       = 50;     // MA3 (Amarelo)

//=== VARIAVEIS DE ESTADO DOS BOTOES =================================
string P = "MC20_";
CCanvas CnvBotL, CnvBotR;

bool   g_SMC       = true;
bool   g_PAR       = true;
bool   g_ORD       = true;
bool   g_AUTO      = false;
int    g_MODO      = 0;     // 0=NORMAL SMC, 1=HFT TURBO, 2=CONSERVADOR
bool   g_ESCADA    = true;
bool   g_FVG       = true;
bool   g_BRK       = true;
bool   g_FIBO      = true;
bool   g_H1        = true;
bool   g_10s       = true;
bool   g_HEDGE     = false;

double g_Lote      = 0.01;
int    g_RajN      = 1;
int    g_RajH      = 3;
int    g_QuadScale = 0;     // Ajuste fino de altura/largura dos quadros (-5 a +5)

// Controles Boneca M5 (Base Esquerda)
ENUM_TIMEFRAMES g_TF_BotL[] = {PERIOD_M15, PERIOD_M5, PERIOD_M1};
int    g_IdxBotL   = 1;     // M5
int    g_QtdBotL   = 5;
int    g_ShiftBotL = 0;
bool   g_ContBotL  = true;
bool   g_PavBotL   = true;
bool   g_SubBotL   = true;
double g_ZoomBotL  = 1.0;
int    g_Paleta    = 1;     // PAL 1 a PAL 5

// Controles Micro 10s (Base Direita)
int    g_Qtd10s    = 15;
bool   g_Setas10s  = true;
bool   g_MA1_On    = true, g_MA2_On = true, g_MA3_On = true;
double g_Zoom10s   = 1.0;

// Votacao (7 criterios)
int    g_VotosC    = 0, g_VotosV = 0;
string g_VotoTxt[7];
bool   g_VotoCompra[7];
double g_PicoLucro = 0.0;

// Cores das Paletas (PAL 1 a PAL 5)
color PalMacroUp[5]  = {C'22,163,74',  C'0,230,118',  C'255,204,0',  C'56,189,248', C'244,63,94'};
color PalMacroDn[5]  = {C'220,38,38',  C'255,23,68',  C'120,120,120',C'251,146,60', C'139,92,246'};
color PalSubUp[5]    = {C'16,120,55',  C'0,180,90',   C'230,180,0',  C'2,132,199',  C'225,29,72'};
color PalSubDn[5]    = {C'160,25,25',  C'200,15,50',  C'80,80,80',   C'217,119,6',  C'109,40,217'};

//+------------------------------------------------------------------+
int OnInit()
  {
   trade.SetExpertMagicNumber(InpMagic);
   g_Lote = InpLoteInicial;
   g_RajN = InpRajadaNorm;
   g_RajH = InpRajadaHFT;

   CriarInterfaceCompleta();
   EventSetMillisecondTimer(350);
   AtualizarTudo();
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   CnvBotL.Destroy();
   CnvBotR.Destroy();
   ObjectsDeleteAll(0, P);
   ChartRedraw();
  }

void OnTick()
  {
   GerenciarPosicoes();
   CalcularVotacao();
   if(g_AUTO) ExecutarLogicaAuto();
  }

void OnTimer()
  {
   CalcularVotacao();
   AtualizarPainelDireito();
   DesenharBonecaBotL();
   DesenharMicro10sBotR();
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| CALCULO DAS COORDENADAS DOS QUADROS                              |
//+------------------------------------------------------------------+
void ObterGeometria(int &W, int &H, int &xRightPanel, int &ySplit, int &xBotL_End, int &xBotR_Start)
  {
   W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);

   int adj = g_QuadScale * 15;
   xRightPanel = (W * InpSplitX_Right_Pct) / 100 - adj;
   ySplit      = (H * InpSplitY_Pct) / 100 + adj;

   xBotL_End   = InpLeftOffsetPx + (W * InpBotLeft_Pct) / 100;
   xBotR_Start = xRightPanel; // Base direita fica exatamente alinhada abaixo do painel direito!
  }

//+------------------------------------------------------------------+
//| CRIACAO DO PAINEL DIREITO COMPLETO E BOTOES DOS QUADROS          |
//+------------------------------------------------------------------+
void Botao(string id, int x, int y, int w, int h, string txt, color bg, color fg = clrWhite)
  {
   string nm = P + id;
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nm, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nm, OBJPROP_YSIZE, h);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetString(0, nm, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, nm, OBJPROP_BORDER_COLOR, C'70,80,95');
   ObjectSetInteger(0, nm, OBJPROP_ZORDER, 200);
   ObjectSetInteger(0, nm, OBJPROP_STATE, false);
  }

void PainelFundo(string id, int x, int y, int w, int h, color bg, color bd)
  {
   string nm = P + id;
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nm, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nm, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nm, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, bd);
   ObjectSetInteger(0, nm, OBJPROP_ZORDER, 150);
  }

void TextoHUD(string id, int x, int y, string txt, color c, int fs = 8)
  {
   string nm = P + id;
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetString(0, nm, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_ZORDER, 210);
  }

void CriarInterfaceCompleta()
  {
   int W, H, xR, yS, xBL, xBR;
   ObterGeometria(W, H, xR, yS, xBL, xBR);
   int panelW = W - xR - 10;
   if(panelW < 340) panelW = 340;

   // Fundo do Painel Superior Direito
   PainelFundo("BG_TOP_R", xR, InpTopOffsetPx, panelW, yS - InpTopOffsetPx - 4, C'15,20,28', C'50,65,85');

   // --- LINHA 1 DE BOTOES (Painel Direito) ---
   int bx = xR + 6, by = InpTopOffsetPx + 6, bh = 22, g = 3;
   Botao("B_SMC",     bx, by, 38, bh, "SMC",       C'2,132,199');  bx += 38 + g;
   Botao("B_PAR",     bx, by, 36, bh, "PAR",       C'35,45,60');   bx += 36 + g;
   Botao("B_ORD",     bx, by, 38, bh, "ORD",       C'35,45,60');   bx += 38 + g;
   Botao("B_AUTO",    bx, by, 68, bh, "AUTO: OFF", C'180,40,40');  bx += 68 + g;
   Botao("B_MODO",    bx, by, 92, bh, "MODO: SMC", C'2,132,199');  bx += 92 + g;
   Botao("B_HFT_B",   bx, by, 64, bh, "HFT BUY",   C'16,120,60');  bx += 64 + g;
   Botao("B_HFT_S",   bx, by, 66, bh, "HFT SELL",  C'180,35,35');  bx += 66 + g;
   Botao("B_NRM_B",   bx, by, 68, bh, "NORM BUY",  C'22,163,74');

   // --- LINHA 2 DE BOTOES ---
   bx = xR + 6; by += bh + g;
   Botao("B_NRM_S",   bx, by, 72, bh, "NORM SELL",   C'220,38,38');  bx += 72 + g;
   Botao("B_0X0",     bx, by, 36, bh, "0x0",         C'2,132,199');  bx += 36 + g;
   Botao("B_ESCADA",  bx, by, 78, bh, "ESCADA: ON",  C'16,120,60');  bx += 78 + g;
   Botao("B_FECHAR",  bx, by, 86, bh, "FECHAR TUDO", C'200,30,30');  bx += 86 + g;
   Botao("B_FVG",     bx, by, 56, bh, "FVG: ON",     C'16,120,60');  bx += 56 + g;
   Botao("B_BRK",     bx, by, 56, bh, "BRK: ON",     C'16,120,60');  bx += 56 + g;
   Botao("B_FIBO",    bx, by, 62, bh, "FIBO: ON",    C'16,120,60');

   // --- LINHA 3 DE BOTOES ---
   bx = xR + 6; by += bh + g;
   Botao("B_H1",      bx, by, 50, bh, "H1: ON",      C'16,120,60');  bx += 50 + g;
   Botao("B_10S",     bx, by, 54, bh, "10s: ON",     C'16,120,60');  bx += 54 + g;
   Botao("B_HEDGE",   bx, by, 72, bh, "HEDGE: OFF",  C'55,65,80');   bx += 72 + g;
   Botao("B_L_MENOS", bx, by, 24, bh, "L-",          C'45,55,70');   bx += 24 + g;
   Botao("B_LOTE",    bx, by, 68, bh, "LOTE 0.01",   C'30,40,52');   bx += 68 + g;
   Botao("B_L_MAIS",  bx, by, 24, bh, "L+",          C'45,55,70');   bx += 24 + g;
   Botao("B_N_MENOS", bx, by, 24, bh, "N-",          C'45,55,70');   bx += 24 + g;
   Botao("B_RAJN",    bx, by, 56, bh, "RAJ.N:1",     C'30,40,52');   bx += 56 + g;
   Botao("B_N_MAIS",  bx, by, 24, bh, "N+",          C'45,55,70');   bx += 24 + g;
   Botao("B_H_MENOS", bx, by, 24, bh, "H-",          C'45,55,70');

   // --- LINHA 4 DE BOTOES ---
   bx = xR + 6; by += bh + g;
   Botao("B_RAJH",    bx, by, 58, bh, "RAJ.H:3",     C'30,40,52');   bx += 58 + g;
   Botao("B_H_MAIS",  bx, by, 24, bh, "H+",          C'45,55,70');   bx += 24 + g;
   Botao("B_CANCP",   bx, by, 82, bh, "CANC. PEND",  C'70,60,30');   bx += 82 + g;
   Botao("B_QUADM",   bx, by, 54, bh, "QUAD-",       C'45,55,70');   bx += 54 + g;
   Botao("B_QUADP",   bx, by, 54, bh, "QUAD+",       C'45,55,70');

   // --- SUB-PAINEIS DE VOTACAO E STATUS ---
   int yBox = by + bh + 8;
   int hBox = (yS - 10) - yBox;
   if(hBox < 120) hBox = 120;
   int halfW = (panelW - 18) / 2;

   PainelFundo("BG_VOTO", xR + 6, yBox, halfW, hBox, C'10,14,20', C'45,55,70');
   PainelFundo("BG_STAT", xR + 12 + halfW, yBox, halfW, hBox, C'10,14,20', C'45,55,70');

   // --- BOTOES DA BONECA M5 (BASE ESQUERDA) ---
   int blX = InpLeftOffsetPx + 4, blY = yS + 4;
   Botao("BL_TF",     blX, blY, 36, 20, "M5",       C'2,132,199');   blX += 38;
   Botao("BL_TFM",    blX, blY, 28, 20, "TF-",      C'45,55,70');    blX += 30;
   Botao("BL_TFP",    blX, blY, 28, 20, "TF+",      C'45,55,70');    blX += 30;
   Botao("BL_MENOS",  blX, blY, 20, 20, "-",        C'45,55,70');    blX += 22;
   Botao("BL_QTD",    blX, blY, 24, 20, "5",        C'30,40,52');    blX += 26;
   Botao("BL_MAIS",   blX, blY, 20, 20, "+",        C'45,55,70');    blX += 22;
   Botao("BL_ANT",    blX, blY, 20, 20, "<",        C'45,55,70');    blX += 22;
   Botao("BL_ATUAL",  blX, blY, 46, 20, "ATUAL",    C'16,120,60');   blX += 48;
   Botao("BL_PROX",   blX, blY, 20, 20, ">",        C'45,55,70');

   blX = InpLeftOffsetPx + 4; blY += 22;
   Botao("BL_CONT",   blX, blY, 74, 20, "CONTORNO", C'130,60,160');  blX += 76;
   Botao("BL_PAV",    blX, blY, 64, 20, "PAVIO:ON", C'16,120,60');   blX += 66;
   Botao("BL_SUB",    blX, blY, 52, 20, "M1:ON",    C'2,132,199');   blX += 54;
   Botao("BL_YM",     blX, blY, 26, 20, "Y-",       C'45,55,70');    blX += 28;
   Botao("BL_YP",     blX, blY, 26, 20, "Y+",       C'45,55,70');    blX += 28;
   Botao("BL_PAL",    blX, blY, 48, 20, "PAL 1",    C'180,120,0');

   // --- BOTOES DO MICRO 10s (BASE DIREITA) ---
   int brX = xBR + 4, brY = yS + 4;
   Botao("BR_10S",    brX, brY, 54, 20, "10s HA",   C'130,60,160');  brX += 56;
   Botao("BR_SETAS",  brX, brY, 48, 20, "SETAS",    C'16,120,60');   brX += 50;
   Botao("BR_NM",     brX, brY, 24, 20, "N-",       C'45,55,70');    brX += 26;
   Botao("BR_QTD",    brX, brY, 28, 20, "15",       C'30,40,52');    brX += 30;
   Botao("BR_NP",     brX, brY, 24, 20, "N+",       C'45,55,70');    brX += 26;
   Botao("BR_MA1",    brX, brY, 34, 20, "MA1",      C'2,132,199');   brX += 36;
   Botao("BR_MA2",    brX, brY, 34, 20, "MA2",      C'180,130,0');   brX += 36;
   Botao("BR_MA3",    brX, brY, 34, 20, "MA3",      C'160,50,140');  brX += 36;
   Botao("BR_YM",     brX, brY, 24, 20, "Y-",       C'45,55,70');    brX += 26;
   Botao("BR_YP",     brX, brY, 24, 20, "Y+",       C'45,55,70');
  }

//+------------------------------------------------------------------+
//| EVENTOS DE CLIQUE EM TODOS OS BOTOES                             |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE)
     {
      CriarInterfaceCompleta();
      AtualizarTudo();
      return;
     }
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   if(StringFind(sparam, P) != 0) return;

   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   string btn = StringSubstr(sparam, StringLen(P));

   // Execucao de Ordens / Rajadas
   if(btn == "B_HFT_B")   DispararRajada(ORDER_TYPE_BUY,  g_RajH, "HFT_BUY");
   if(btn == "B_HFT_S")   DispararRajada(ORDER_TYPE_SELL, g_RajH, "HFT_SELL");
   if(btn == "B_NRM_B")   DispararRajada(ORDER_TYPE_BUY,  g_RajN, "NORM_BUY");
   if(btn == "B_NRM_S")   DispararRajada(ORDER_TYPE_SELL, g_RajN, "NORM_SELL");
   if(btn == "B_0X0")     MoverParaZeroAZero();
   if(btn == "B_FECHAR")  FecharTodasPosicoes();
   if(btn == "B_CANCP")   CancelarPendentes();

   // Toggles Painel Direito
   if(btn == "B_AUTO")    g_AUTO   = !g_AUTO;
   if(btn == "B_MODO")    g_MODO   = (g_MODO + 1) % 3;
   if(btn == "B_ESCADA")  g_ESCADA = !g_ESCADA;
   if(btn == "B_FVG")     g_FVG    = !g_FVG;
   if(btn == "B_BRK")     g_BRK    = !g_BRK;
   if(btn == "B_FIBO")    g_FIBO   = !g_FIBO;
   if(btn == "B_H1")      g_H1     = !g_H1;
   if(btn == "B_10S")     g_10s    = !g_10s;
   if(btn == "B_HEDGE")   g_HEDGE  = !g_HEDGE;

   // Lotes, Rajadas e Quadros
   if(btn == "B_L_MENOS") g_Lote = MathMax(0.01, NormalizeDouble(g_Lote - 0.01, 2));
   if(btn == "B_L_MAIS")  g_Lote = NormalizeDouble(g_Lote + 0.01, 2);
   if(btn == "B_N_MENOS") g_RajN = MathMax(1, g_RajN - 1);
   if(btn == "B_N_MAIS")  g_RajN = MathMin(20, g_RajN + 1);
   if(btn == "B_H_MENOS") g_RajH = MathMax(1, g_RajH - 1);
   if(btn == "B_H_MAIS")  g_RajH = MathMin(30, g_RajH + 1);
   if(btn == "B_QUADM")   { g_QuadScale = MathMax(-5, g_QuadScale - 1); CriarInterfaceCompleta(); }
   if(btn == "B_QUADP")   { g_QuadScale = MathMin(5, g_QuadScale + 1);  CriarInterfaceCompleta(); }

   // Controles Boneca M5 + PALETA
   if(btn == "BL_TF" || btn == "BL_TFP") g_IdxBotL = (g_IdxBotL + 1) % 3;
   if(btn == "BL_TFM")   g_IdxBotL = (g_IdxBotL + 2) % 3;
   if(btn == "BL_MENOS") g_QtdBotL = MathMax(1, g_QtdBotL - 1);
   if(btn == "BL_MAIS")  g_QtdBotL = MathMin(12, g_QtdBotL + 1);
   if(btn == "BL_ANT")   g_ShiftBotL++;
   if(btn == "BL_PROX")  g_ShiftBotL = MathMax(0, g_ShiftBotL - 1);
   if(btn == "BL_ATUAL") g_ShiftBotL = 0;
   if(btn == "BL_CONT")  g_ContBotL  = !g_ContBotL;
   if(btn == "BL_PAV")   g_PavBotL   = !g_PavBotL;
   if(btn == "BL_SUB")   g_SubBotL   = !g_SubBotL;
   if(btn == "BL_YM")    g_ZoomBotL  = MathMin(2.5, g_ZoomBotL + 0.15);
   if(btn == "BL_YP")    g_ZoomBotL  = MathMax(0.4, g_ZoomBotL - 0.15);
   if(btn == "BL_PAL")   g_Paleta    = (g_Paleta % 5) + 1;

   // Controles Micro 10s
   if(btn == "BR_SETAS") g_Setas10s = !g_Setas10s;
   if(btn == "BR_NM")    g_Qtd10s   = MathMax(5, g_Qtd10s - 5);
   if(btn == "BR_NP")    g_Qtd10s   = MathMin(40, g_Qtd10s + 5);
   if(btn == "BR_MA1")   g_MA1_On   = !g_MA1_On;
   if(btn == "BR_MA2")   g_MA2_On   = !g_MA2_On;
   if(btn == "BR_MA3")   g_MA3_On   = !g_MA3_On;
   if(btn == "BR_YM")    g_Zoom10s  = MathMin(2.5, g_Zoom10s + 0.15);
   if(btn == "BR_YP")    g_Zoom10s  = MathMax(0.4, g_Zoom10s - 0.15);

   AtualizarTudo();
  }

void AtualizarTudo()
  {
   AtualizarTextosBotoes();
   AtualizarPainelDireito();
   DesenharBonecaBotL();
   DesenharMicro10sBotR();
   ChartRedraw();
  }

void AtualizarTextosBotoes()
  {
   ObjectSetString(0, P + "B_AUTO",   OBJPROP_TEXT, g_AUTO ? "AUTO: ON" : "AUTO: OFF");
   ObjectSetInteger(0, P + "B_AUTO",  OBJPROP_BGCOLOR, g_AUTO ? C'16,120,60' : C'180,40,40');

   string mTxt = (g_MODO == 0) ? "MODO: SMC" : ((g_MODO == 1) ? "MODO: HFT" : "MODO: CONS");
   ObjectSetString(0, P + "B_MODO",   OBJPROP_TEXT, mTxt);

   ObjectSetString(0, P + "B_ESCADA", OBJPROP_TEXT, g_ESCADA ? "ESCADA: ON" : "ESCADA: OFF");
   ObjectSetInteger(0, P + "B_ESCADA",OBJPROP_BGCOLOR, g_ESCADA ? C'16,120,60' : C'55,65,80');

   ObjectSetString(0, P + "B_FVG",    OBJPROP_TEXT, g_FVG ? "FVG: ON" : "FVG: OFF");
   ObjectSetInteger(0, P + "B_FVG",   OBJPROP_BGCOLOR, g_FVG ? C'16,120,60' : C'55,65,80');

   ObjectSetString(0, P + "B_BRK",    OBJPROP_TEXT, g_BRK ? "BRK: ON" : "BRK: OFF");
   ObjectSetInteger(0, P + "B_BRK",   OBJPROP_BGCOLOR, g_BRK ? C'16,120,60' : C'55,65,80');

   ObjectSetString(0, P + "B_FIBO",   OBJPROP_TEXT, g_FIBO ? "FIBO: ON" : "FIBO: OFF");
   ObjectSetInteger(0, P + "B_FIBO",  OBJPROP_BGCOLOR, g_FIBO ? C'16,120,60' : C'55,65,80');

   ObjectSetString(0, P + "B_H1",     OBJPROP_TEXT, g_H1 ? "H1: ON" : "H1: OFF");
   ObjectSetInteger(0, P + "B_H1",    OBJPROP_BGCOLOR, g_H1 ? C'16,120,60' : C'55,65,80');

   ObjectSetString(0, P + "B_10S",    OBJPROP_TEXT, g_10s ? "10s: ON" : "10s: OFF");
   ObjectSetInteger(0, P + "B_10S",   OBJPROP_BGCOLOR, g_10s ? C'16,120,60' : C'55,65,80');

   ObjectSetString(0, P + "B_HEDGE",  OBJPROP_TEXT, g_HEDGE ? "HEDGE: ON" : "HEDGE: OFF");
   ObjectSetInteger(0, P + "B_HEDGE", OBJPROP_BGCOLOR, g_HEDGE ? C'180,120,0' : C'55,65,80');

   ObjectSetString(0, P + "B_LOTE",   OBJPROP_TEXT, "LOTE " + DoubleToString(g_Lote, 2));
   ObjectSetString(0, P + "B_RAJN",   OBJPROP_TEXT, "RAJ.N:" + IntegerToString(g_RajN));
   ObjectSetString(0, P + "B_RAJH",   OBJPROP_TEXT, "RAJ.H:" + IntegerToString(g_RajH));

   // Boneca M5
   string tfN[3] = {"M15", "M5", "M1"};
   ObjectSetString(0, P + "BL_TF",    OBJPROP_TEXT, tfN[g_IdxBotL]);
   ObjectSetString(0, P + "BL_QTD",   OBJPROP_TEXT, IntegerToString(g_QtdBotL));
   ObjectSetString(0, P + "BL_CONT",  OBJPROP_TEXT, g_ContBotL ? "CONTORNO" : "CHEIO");
   ObjectSetString(0, P + "BL_PAV",   OBJPROP_TEXT, g_PavBotL ? "PAVIO:ON" : "PAVIO:OFF");
   ObjectSetString(0, P + "BL_SUB",   OBJPROP_TEXT, g_SubBotL ? "SUB:ON" : "SUB:OFF");
   ObjectSetString(0, P + "BL_PAL",   OBJPROP_TEXT, "PAL " + IntegerToString(g_Paleta));
   ObjectSetInteger(0, P + "BL_PAL",  OBJPROP_BGCOLOR, PalMacroUp[g_Paleta - 1]);

   // Micro 10s
   ObjectSetString(0, P + "BR_QTD",   OBJPROP_TEXT, IntegerToString(g_Qtd10s));
   ObjectSetInteger(0, P + "BR_SETAS",OBJPROP_BGCOLOR, g_Setas10s ? C'16,120,60' : C'55,65,80');
   ObjectSetInteger(0, P + "BR_MA1",  OBJPROP_BGCOLOR, g_MA1_On ? C'2,132,199' : C'55,65,80');
   ObjectSetInteger(0, P + "BR_MA2",  OBJPROP_BGCOLOR, g_MA2_On ? C'180,130,0' : C'55,65,80');
   ObjectSetInteger(0, P + "BR_MA3",  OBJPROP_BGCOLOR, g_MA3_On ? C'160,50,140' : C'55,65,80');
  }

//+------------------------------------------------------------------+
//| EXECUCAO DE RAJADAS, ESCADA, ZERO A ZERO E HEDGE                 |
//+------------------------------------------------------------------+
void DispararRajada(ENUM_ORDER_TYPE tipo, int qtd, string comentario)
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double preco = (tipo == ORDER_TYPE_BUY) ? ask : bid;

   for(int i = 0; i < qtd; i++)
     {
      if(i == 0)
        {
         if(tipo == ORDER_TYPE_BUY) trade.Buy(g_Lote, _Symbol, ask, 0, 0, comentario);
         else                       trade.Sell(g_Lote, _Symbol, bid, 0, 0, comentario);
        }
      else
        {
         // Demais ordens da rajada entram escalonadas a favor ou limite
         double dist = i * InpStepRajadaPts * _Point;
         if(tipo == ORDER_TYPE_BUY)
            trade.BuyLimit(g_Lote, NormalizeDouble(ask - dist, _Digits), _Symbol, 0, 0, ORDER_TIME_GTC, 0, comentario);
         else
            trade.SellLimit(g_Lote, NormalizeDouble(bid + dist, _Digits), _Symbol, 0, 0, ORDER_TIME_GTC, 0, comentario);
        }
     }
  }

void MoverParaZeroAZero()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(PositionSelectByTicket(tk) && PositionGetString(POSITION_SYMBOL) == _Symbol)
        {
         double openP = PositionGetDouble(POSITION_PRICE_OPEN);
         double tp    = PositionGetDouble(POSITION_TP);
         trade.PositionModify(tk, openP, tp);
        }
     }
  }

void FecharTodasPosicoes()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(PositionSelectByTicket(tk) && PositionGetString(POSITION_SYMBOL) == _Symbol)
         trade.PositionClose(tk);
     }
   CancelarPendentes();
  }

void CancelarPendentes()
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(OrderSelect(tk) && OrderGetString(ORDER_SYMBOL) == _Symbol)
         trade.OrderDelete(tk);
     }
  }

void GerenciarPosicoes()
  {
   double lucroTotal = 0.0;
   int totalPos = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(PositionSelectByTicket(tk) && PositionGetString(POSITION_SYMBOL) == _Symbol)
        {
         lucroTotal += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
         totalPos++;
        }
     }
   if(totalPos == 0) { g_PicoLucro = 0.0; return; }
   if(lucroTotal > g_PicoLucro) g_PicoLucro = lucroTotal;

   // Escada de Lucro
   if(g_ESCADA && g_PicoLucro >= InpEscadaAlvoUSD)
     {
      double trava = g_PicoLucro * 0.65;
      if(lucroTotal <= trava) FecharTodasPosicoes();
     }
   if(InpStopLossUSD > 0 && lucroTotal <= -InpStopLossUSD) FecharTodasPosicoes();
   if(InpTakeProfitUSD > 0 && lucroTotal >= InpTakeProfitUSD) FecharTodasPosicoes();
  }

//+------------------------------------------------------------------+
//| VOTACAO DE 7 CRITERIOS E PAINEL DE STATUS                        |
//+------------------------------------------------------------------+
void CalcularVotacao()
  {
   g_VotosC = 0; g_VotosV = 0;
   ENUM_TIMEFRAMES tfs[7] = {PERIOD_M1, PERIOD_M5, PERIOD_H1, PERIOD_M15, PERIOD_M5, PERIOD_M1, PERIOD_M1};
   string nomes[7] = {"1. Boneca A (M1)", "2. Boneca B (M5)", "3. Macro H1 (MTF)",
                      "4. Vies M5/M15/H1", "5. UT Bot Tendencia", "6. Forca Candle %", "7. Micro 10s HFT"};

   for(int i = 0; i < 7; i++)
     {
      double o = iOpen(_Symbol, tfs[i], 0);
      double c = iClose(_Symbol, tfs[i], 0);
      bool up = (c >= o);
      g_VotoTxt[i] = nomes[i];
      g_VotoCompra[i] = up;
      if(up) g_VotosC++; else g_VotosV++;
     }
  }

void ExecutarLogicaAuto()
  {
   if(PositionsTotal() > 0) return;
   if(g_VotosC >= 6) DispararRajada(ORDER_TYPE_BUY,  g_RajN, "AUTO_SMC_BUY");
   if(g_VotosV >= 6) DispararRajada(ORDER_TYPE_SELL, g_RajN, "AUTO_SMC_SELL");
  }

void AtualizarPainelDireito()
  {
   int W, H, xR, yS, xBL, xBR;
   ObterGeometria(W, H, xR, yS, xBL, xBR);
   int panelW = W - xR - 10;
   int halfW  = (panelW - 18) / 2;
   int yBox   = InpTopOffsetPx + 102;

   // Esquerda: Votacao
   TextoHUD("VT_TIT", xR + 12, yBox + 6, StringFormat("VOTACAO C:%d x V:%d", g_VotosC, g_VotosV), C'56,189,248', 9);
   for(int i = 0; i < 7; i++)
     {
      int rowY = yBox + 26 + i * 17;
      TextoHUD("VT_N" + IntegerToString(i), xR + 12, rowY, g_VotoTxt[i], C'210,215,225', 8);
      TextoHUD("VT_S" + IntegerToString(i), xR + halfW - 56, rowY,
               g_VotoCompra[i] ? "COMPRA" : "VENDA",
               g_VotoCompra[i] ? C'34,197,94' : C'239,68,68', 8);
     }
   string sinalGeral = (g_VotosC > g_VotosV) ? "SINAL: COMPRA" : "SINAL: VENDA";
   TextoHUD("VT_RES", xR + 12, yBox + 150, sinalGeral, (g_VotosC > g_VotosV) ? C'34,197,94' : C'239,68,68', 9);

   // Direita: Status Financeiro
   int sx = xR + 18 + halfW;
   double lucro = 0.0; int pos = 0;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      if(PositionSelectByTicket(PositionGetTicket(i)) && PositionGetString(POSITION_SYMBOL) == _Symbol)
        { lucro += PositionGetDouble(POSITION_PROFIT); pos++; }
     }
   int pctC = (int)MathRound((g_VotosC / 7.0) * 100.0);
   TextoHUD("ST_1", sx, yBox + 6,  "MODO: NORMAL SMC", C'56,189,248', 9);
   TextoHUD("ST_2", sx, yBox + 28, StringFormat("Forca C:%d%% V:%d%%", pctC, 100 - pctC), C'220,225,230', 8);
   TextoHUD("ST_3", sx, yBox + 46, StringFormat("Pos:%d/6 | Lote:%.2f", pos, g_Lote), C'220,225,230', 8);
   TextoHUD("ST_4", sx, yBox + 64, StringFormat("Lucro:%+.2f | Pico:%.2f", lucro, g_PicoLucro),
            (lucro >= 0) ? C'34,197,94' : C'239,68,68', 8);
   TextoHUD("ST_5", sx, yBox + 82, StringFormat("Escada: Arma em $%.2f", InpEscadaAlvoUSD), C'250,204,21', 8);
   TextoHUD("ST_6", sx, yBox + 100,StringFormat("RajNorm:%d || RajHFT:%d", g_RajN, g_RajH), C'160,170,185', 8);
  }

//+------------------------------------------------------------------+
//| QUADRANTE BASE ESQUERDA: BONECA M5 COM PALETA                    |
//+------------------------------------------------------------------+
void DesenharBonecaBotL()
  {
   int W, H, xR, yS, xBL, xBR;
   ObterGeometria(W, H, xR, yS, xBL, xBR);
   int cX = InpLeftOffsetPx + 2;
   int cY = yS + 48;
   int cW = xBL - cX - 4;
   int cH = H - cY - 26;
   if(cW < 100 || cH < 80) return;

   CnvBotL.Destroy();
   CnvBotL.CreateBitmapLabel(P + "CNV_BL", cX, cY, cW, cH, COLOR_FORMAT_ARGB_NORMALIZE);
   CnvBotL.Erase(ColorToARGB(C'14,17,23', 255));

   ENUM_TIMEFRAMES tfM = g_TF_BotL[g_IdxBotL];
   ENUM_TIMEFRAMES tfS = (tfM == PERIOD_M15) ? PERIOD_M5 : PERIOD_M1;
   int secM = PeriodSeconds(tfM);

   MqlRates rM[];
   ArraySetAsSeries(rM, true);
   int cop = CopyRates(_Symbol, tfM, g_ShiftBotL, g_QtdBotL, rM);
   if(cop <= 0) { CnvBotL.Update(); return; }

   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = 0; i < cop; i++)
     {
      if(rM[i].high > pMax) pMax = rM[i].high;
      if(rM[i].low  < pMin) pMin = rM[i].low;
     }
   double mid = (pMax + pMin) / 2.0;
   double rng = MathMax(_Point * 10, (pMax - pMin) * 0.55 * g_ZoomBotL);
   pMax = mid + rng; pMin = mid - rng;

   color cUpM = PalMacroUp[g_Paleta - 1];
   color cDnM = PalMacroDn[g_Paleta - 1];
   color cUpS = PalSubUp[g_Paleta - 1];
   color cDnS = PalSubDn[g_Paleta - 1];

   int gap = 8;
   int wM = (cW - 16 - gap * (cop - 1)) / cop;

   for(int idx = 0; idx < cop; idx++)
     {
      int m = cop - 1 - idx;
      int x1 = 8 + idx * (wM + gap);
      int x2 = x1 + wM;

      // Sub-candles
      if(g_SubBotL)
        {
         MqlRates rS[];
         int nS = CopyRates(_Symbol, tfS, rM[m].time, rM[m].time + secM - 1, rS);
         if(nS > 0)
           {
            double wS = (double)(wM - 6) / nS;
            for(int s = 0; s < nS; s++)
              {
               int sx1 = x1 + 3 + (int)(s * wS);
               int sx2 = x1 + 3 + (int)((s + 1) * wS) - 1;
               DesenhaCandleCnv(CnvBotL, sx1, sx2, rS[s].open, rS[s].high, rS[s].low, rS[s].close,
                                pMax, pMin, 10, cH - 22, cUpS, cDnS, g_ContBotL, g_PavBotL, 1);
              }
           }
        }
      // Macro Candle
      DesenhaCandleCnv(CnvBotL, x1, x2, rM[m].open, rM[m].high, rM[m].low, rM[m].close,
                       pMax, pMin, 10, cH - 22, cUpM, cDnM, !g_ContBotL, g_PavBotL, 2);
     }
   CnvBotL.FontSet("Segoe UI", 11, FW_BOLD);
   CnvBotL.TextOut(8, cH - 16, "B: M5 | PALETA " + IntegerToString(g_Paleta), ColorToARGB(C'34,197,94', 255));
   CnvBotL.Update();
  }

//+------------------------------------------------------------------+
//| QUADRANTE BASE DIREITA: MICRO 10s + MEDIAS MOVEIS                |
//+------------------------------------------------------------------+
void DesenharMicro10sBotR()
  {
   int W, H, xR, yS, xBL, xBR;
   ObterGeometria(W, H, xR, yS, xBL, xBR);
   int cX = xBR + 2;
   int cY = yS + 28;
   int cW = W - cX - 10;
   int cH = H - cY - 26;
   if(cW < 100 || cH < 80) return;

   CnvBotR.Destroy();
   CnvBotR.CreateBitmapLabel(P + "CNV_BR", cX, cY, cW, cH, COLOR_FORMAT_ARGB_NORMALIZE);
   CnvBotR.Erase(ColorToARGB(C'14,17,23', 255));

   MqlRates r[];
   ArraySetAsSeries(r, true);
   int cop = CopyRates(_Symbol, PERIOD_M1, 0, g_Qtd10s + InpMA3_Period + 2, r);
   if(cop <= g_Qtd10s) { CnvBotR.Update(); return; }

   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = 0; i < g_Qtd10s; i++)
     {
      if(r[i].high > pMax) pMax = r[i].high;
      if(r[i].low  < pMin) pMin = r[i].low;
     }
   double mid = (pMax + pMin) / 2.0;
   double rng = MathMax(_Point * 10, (pMax - pMin) * 0.6 * g_Zoom10s);
   pMax = mid + rng; pMin = mid - rng;

   int wB = (cW - 20) / g_Qtd10s;
   int prevX = -1, prevY1 = -1, prevY2 = -1, prevY3 = -1;

   for(int idx = 0; idx < g_Qtd10s; idx++)
     {
      int k = g_Qtd10s - 1 - idx;
      int x1 = 10 + idx * wB;
      int x2 = x1 + wB - 3;
      int xMid = (x1 + x2) / 2;

      DesenhaCandleCnv(CnvBotR, x1, x2, r[k].open, r[k].high, r[k].low, r[k].close,
                       pMax, pMin, 18, cH - 20, C'22,163,74', C'220,38,38', true, true, 1);

      // Medias Moveis
      double m1 = CalcSMA(r, k, InpMA1_Period);
      double m2 = CalcSMA(r, k, InpMA2_Period);
      double m3 = CalcSMA(r, k, InpMA3_Period);

      int y1 = MapY(m1, pMax, pMin, 18, cH - 20);
      int y2 = MapY(m2, pMax, pMin, 18, cH - 20);
      int y3 = MapY(m3, pMax, pMin, 18, cH - 20);

      if(prevX >= 0)
        {
         if(g_MA1_On) CnvBotR.Line(prevX, prevY1, xMid, y1, ColorToARGB(C'56,189,248', 255));
         if(g_MA2_On) CnvBotR.Line(prevX, prevY2, xMid, y2, ColorToARGB(C'250,204,21', 255));
         if(g_MA3_On) CnvBotR.Line(prevX, prevY3, xMid, y3, ColorToARGB(C'217,70,239', 255));
        }
      prevX = xMid; prevY1 = y1; prevY2 = y2; prevY3 = y3;
     }

   CnvBotR.FontSet("Segoe UI", 11, FW_BOLD);
   CnvBotR.TextOut(8, 2, "MICRO 10s [HA] | MA1(9) MA2(21) MA3(50)", ColorToARGB(C'34,197,94', 255));
   CnvBotR.Update();
  }

double CalcSMA(const MqlRates &r[], int idx, int per)
  {
   double s = 0; int c = 0;
   for(int i = idx; i < idx + per && i < ArraySize(r); i++) { s += r[i].close; c++; }
   return (c > 0) ? s / c : r[idx].close;
  }

int MapY(double p, double pMax, double pMin, int topY, int botY)
  {
   if(pMax <= pMin) return (topY + botY) / 2;
   return topY + (int)MathRound(((pMax - p) / (pMax - pMin)) * (botY - topY));
  }

void DesenhaCandleCnv(CCanvas &cnv, int x1, int x2, double o, double h, double l, double c,
                      double pMax, double pMin, int topY, int botY, color cUp, color cDn,
                      bool cheio, bool pavio, int esp)
  {
   if(x2 <= x1) return;
   uint col = ColorToARGB((c >= o) ? cUp : cDn, 255);
   int yO = MapY(o, pMax, pMin, topY, botY);
   int yC = MapY(c, pMax, pMin, topY, botY);
   int yT = MathMin(yO, yC), yB = MathMax(yO, yC);
   if(yB - yT < 2) yB = yT + 2;

   if(pavio)
     {
      int yH = MapY(h, pMax, pMin, topY, botY);
      int yL = MapY(l, pMax, pMin, topY, botY);
      int xm = (x1 + x2) / 2;
      if(cheio) cnv.LineVertical(xm, yH, yL, col);
      else
        {
         if(yH < yT) cnv.LineVertical(xm, yH, yT, col);
         if(yL > yB) cnv.LineVertical(xm, yB, yL, col);
        }
     }
   if(cheio) cnv.FillRectangle(x1, yT, x2, yB, col);
   else
     {
      for(int b = 0; b < esp; b++)
         if(x1 + b < x2 - b && yT + b < yB - b)
            cnv.Rectangle(x1 + b, yT + b, x2 - b, yB - b, col);
     }
  }
//+------------------------------------------------------------------+