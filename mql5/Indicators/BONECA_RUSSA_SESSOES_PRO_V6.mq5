//+------------------------------------------------------------------+
//|                           BonecaRussa_Sessoes_Trade_PRO_V6.mq5   |
//|  Setas UT Bot + HA + Sessoes + Abertura/Fechamento + Plano Trade |
//|  Tema cinza/amarelo, botoes no grafico, estilos Excel (montanha, |
//|  pizza, bolinhas), tudo personalizavel por input                 |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka PRO"
#property version   "6.00"
#property description "V6: botoes no grafico, tema cinza/amarelo, estilos de sessao, preco abertura/fechamento"
#property indicator_chart_window
#property indicator_buffers 7
#property indicator_plots   3

#property indicator_label1  "HA Open;HA High;HA Low;HA Close"
#property indicator_type1   DRAW_COLOR_CANDLES
#property indicator_color1  C'215,215,215', C'85,85,85'
#property indicator_style1  STYLE_SOLID
#property indicator_width1  1

#property indicator_label2  "Sinal Compra"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  C'255,204,0'
#property indicator_width2  3

#property indicator_label3  "Sinal Venda"
#property indicator_type3   DRAW_ARROW
#property indicator_color3  clrWhite
#property indicator_width3  3

//=== ENUMS ==========================================================
enum ENUM_TEMA { TEMA_CINZA = 0,      // Cinza e amarelo (limpo)
                 TEMA_PERSONAL = 1 }; // Sempre colorido (usa as cores dos inputs)

enum ENUM_EST  { EST_CAIXA = 0,       // Caixa
                 EST_MONTANHA = 1,    // Montanha
                 EST_PIZZA = 2,       // Pizza
                 EST_BOLINHAS = 3,    // Bolinhas
                 EST_LINHAS = 4 };    // So linhas

//=== INPUTS =========================================================
input group "=== VISUAL GERAL ==="
input ENUM_TEMA InpTema        = TEMA_CINZA;  // Tema base
input bool   InpBotoes         = true;        // Mostrar botoes no grafico
input ENUM_EST InpEstilo       = EST_CAIXA;   // Estilo inicial das sessoes (botao ESTILO troca)

input group "=== SINAL / HEIKEN ASHI ==="
input bool   InpMostrarHA     = true;    // Desenhar candles Heiken Ashi
input bool   InpSinalHA       = true;    // Sinal calculado sobre HA (false = candle normal)
input double InpUtKey         = 3.0;     // Sensibilidade UT Bot (Key)
input int    InpHmaPeriodo    = 31;      // Filtro Hull MA
input int    InpPeriodoATR    = 14;      // Periodo ATR
input bool   InpAlertas       = true;    // Alerta (popup) em sinal confirmado
input bool   InpPush          = false;   // Alerta push no celular

input group "=== PLANO DE TRADE (SL / TP / TRAILING) ==="
input bool   InpMostrarPlano  = true;    // Desenhar plano do ultimo sinal
input double InpSLAtr         = 1.5;     // Stop = ATR x
input double InpTP1R          = 1.0;     // TP1 em multiplos de R
input double InpTP2R          = 2.0;     // TP2 em multiplos de R
input bool   InpBreakEven     = true;    // Mover stop p/ entrada ao bater TP1
input bool   InpUsarTrail     = true;    // Usar trailing stop
input double InpTrailStartR   = 1.0;     // Trailing comeca apos lucro de R x
input double InpTrailAtr      = 1.2;     // Distancia do trailing = ATR x
input double InpTrailStep     = 0.3;     // Step minimo p/ mover trailing = ATR x
input bool   InpSairOposto    = true;    // Sair no sinal oposto

input group "=== SESSOES: GERAL (horarios em UTC/GMT) ==="
input bool   InpMostrarSes    = true;    // Mostrar sessoes
input int    InpGMTServidor   = 3;       // Fuso do servidor da corretora (GMT+X)
input bool   InpGMTAuto       = true;    // REPARO: detectar fuso do servidor sozinho
input int    InpDiasSessao    = 3;       // Dias de sessoes exibidos (1 a 30)
input int    InpExtensaoH     = 6;       // Horas de extensao das linhas
input bool   InpPreencher     = false;   // Preencher caixa (tom escuro, fica atras dos candles)
input bool   InpVLines        = true;    // Linhas verticais de abertura/fechamento
input bool   InpTextoSessao   = true;    // Textos ABRE/FECHA
input bool   InpMostrarPrecos = true;    // Gravar no grafico preco de ABERTURA e FECHAMENTO
input bool   InpPrecoNoHL     = true;    // Incluir preco nos rotulos de maxima/minima
input int    InpBolStep       = 5;       // Bolinhas: a cada quantos candles
input bool   InpGravarCSV     = false;   // Gravar resumo de cada sessao em CSV (pasta Common/Files)

input group "=== SESSAO 1: TOQUIO ==="
input bool   InpTokOn         = true;           // Ativa
input string InpTokIni        = "00:00";        // Abre (UTC)
input string InpTokFim        = "09:00";        // Fecha (UTC)
input string InpTokNome       = "TOQUIO";       // Nome no grafico
input color  InpTokCor        = clrDeepSkyBlue; // Cor quando destacada/personalizada
input ENUM_LINE_STYLE InpTokLs = STYLE_DOT;     // Estilo da linha
input int    InpTokW          = 1;              // Largura da linha
input bool   InpTokHigh       = true;           // Linha+rotulo de MAXIMA
input bool   InpTokLow        = true;           // Linha+rotulo de MINIMA
input int    InpTokTS         = 8;              // Tamanho do texto

input group "=== SESSAO 2: LONDRES ==="
input bool   InpLonOn         = true;
input string InpLonIni        = "08:00";
input string InpLonFim        = "16:30";
input string InpLonNome       = "LONDRES";
input color  InpLonCor        = clrOrange;
input ENUM_LINE_STYLE InpLonLs = STYLE_SOLID;
input int    InpLonW          = 2;
input bool   InpLonHigh       = true;
input bool   InpLonLow        = true;
input int    InpLonTS         = 8;

input group "=== SESSAO 3: NOVA YORK ==="
input bool   InpNyOn          = true;
input string InpNyIni         = "13:30";
input string InpNyFim         = "20:00";
input string InpNyNome        = "NOVA YORK";
input color  InpNyCor         = clrMagenta;
input ENUM_LINE_STYLE InpNyLs = STYLE_DASH;
input int    InpNyW           = 1;
input bool   InpNyHigh        = true;
input bool   InpNyLow         = true;
input int    InpNyTS          = 8;

input group "=== PERFIL POR CANDLE (POC / VAH / VAL) ==="
input bool   InpMostrarCVP    = false;   // Mostrar POC/VAH/VAL
input int    InpCVPCandles    = 10;      // Qtd de candles
input int    InpVAPct         = 70;      // Value Area %
input int    InpCVPComp       = 3;       // Comprimento (candles)
input color  InpPOCCor        = clrYellow; // Cor POC (destacada/personalizada)
input color  InpVAHCor        = clrLime;   // Cor VAH (destacada/personalizada)
input color  InpVALCor        = clrTomato; // Cor VAL (destacada/personalizada)

input group "=== CORES DO PLANO / CANDLES (quando destacados) ==="
input color  InpCorEntrada    = clrWhite;       // Entrada
input color  InpCorStop       = clrTomato;      // Stop
input color  InpCorTP1        = clrAquamarine;  // TP1
input color  InpCorTP2        = clrLime;        // TP2
input color  InpCorTrail      = clrDodgerBlue;  // Trailing
input color  InpCorAlta       = C'22,163,74';   // Candle HA de alta
input color  InpCorBaixa      = C'220,38,38';   // Candle HA de baixa
input color  InpCorSetaC      = clrLime;        // Seta de compra
input color  InpCorSetaV      = clrRed;         // Seta de venda

input group "=== PAINEL / SUPORTE E RESISTENCIA ==="
input bool   InpMostrarPainel = true;    // Painel HUD (canto superior esquerdo)
input bool   InpMostrarSR     = true;    // Topo/Fundo recente
input int    InpSRLookback    = 120;     // Candles para S/R
input int    InpMediaVol      = 25;      // Media de tick volume
input bool   InpTextoCandles  = true;    // C%/V% nos ultimos candles
input int    InpQtdTexto      = 8;       // Qtd candles com texto

//=== PAINEL MULTI-TIMEFRAME (MEDIDO) ================================
input group "=== PAINEL MULTI-TF (MEDIDO, NAO E PREVISAO) ==="
input bool   InpMtfOn        = true;   // Mostrar painel multi-timeframe
input int    InpMtfBars      = 400;    // Barras do historico por TF
input int    InpMtfMaxBar    = 100;    // Maximo de barras por sinal medido
input double InpMtfT1        = 2.0;    // Limiar 1 (x ATR do TF)
input double InpMtfT2        = 4.0;    // Limiar 2 (x ATR do TF)
input int    InpMtfMinAmostras = 12;   // Amostras minimas p/ exibir estatistica

#include <BRV6_MTF.mqh>

//=== BOTOES =========================================================
#define NB 16
#define B_HA 0
#define B_SES 1
#define B_TOQ 2
#define B_LON 3
#define B_NY 4
#define B_PLN 5
#define B_CVP 6
#define B_SR 7
#define B_PCT 8
#define B_FOCO 9
#define B_PRECO 10
#define B_CORS 11
#define B_CORP 12
#define B_CORC 13
#define B_CORH 14
#define B_ESTILO 15

string BT[NB] = {"HA", "SESS", "TOQ", "LON", "NY", "PLANO", "CVP", "S/R", "%TXT",
                 "FOCO", "PRECOS", "COR SES", "COR PLN", "COR CVP", "COR HA", "ESTILO"};
bool   gB[NB];
int    gEst = 0;
string ESTNOME[5] = {"CAIXA", "MONTANHA", "PIZZA", "BOLINHAS", "LINHAS"};

//=== BUFFERS / GLOBAIS ==============================================
double BufHA_O[], BufHA_H[], BufHA_L[], BufHA_C[], BufHA_Col[];
double BufBuy[], BufSell[];
double gTrail[], gDiff[], gHma[], gAtr[];

string P = "BRV6_" + IntegerToString(ChartID()) + "_";
bool     gSesOn[3];
string   gSesNome[3];
int      gSesS[3], gSesE[3], gSesW[3], gSesTS[3];
bool     gSesH[3], gSesL[3];
color    gSesCust[3];
ENUM_LINE_STYLE gSesLs[3];
color    gSesC[3];
datetime gLastAlert = 0;
bool     gFullSes = true;
string   gLogged = "";

// cores ativas (dependem do tema e dos botoes de cor)
color gEnt, gSL, gTP1, gTP2, gTRL, gZPb, gZPs, gZR, gPOC, gVAH, gVAL, gTxt, gAcc;
bool  gPcol = false, gCcol = false, gHcol = false;

//+------------------------------------------------------------------+
color Mix(color c, double f)
  {
   uint u = (uint)c;
   int r = (int)((u & 0xFF) * f);
   int g = (int)(((u >> 8) & 0xFF) * f);
   int b = (int)(((u >> 16) & 0xFF) * f);
   return (color)(r | (g << 8) | (b << 16));
  }

int MinDia(const string s)
  {
   int h = (int)StringToInteger(StringSubstr(s, 0, 2));
   int m = (int)StringToInteger(StringSubstr(s, 3, 2));
   return h * 60 + m;
  }

double WmaArr(const double &a[], const int t, const int len)
  {
   int sz = ArraySize(a);
   if(t < len - 1 || t >= sz || len <= 0) return (t >= 0 && t < sz) ? a[t] : 0.0;
   double s = 0.0, w = 0.0;
   for(int i = 0; i < len; i++)
     {
      double ww = (double)(len - i);
      s += a[t - i] * ww;
      w += ww;
     }
   return (w > 0.0) ? s / w : a[t];
  }

string Hms(int sec)
  {
   if(sec < 0) sec = 0;
   return StringFormat("%02d:%02d:%02d", sec / 3600, (sec % 3600) / 60, sec % 60);
  }

//--- tema -------------------------------------------------------------
void ApplyTheme()
  {
   bool pers = (InpTema == TEMA_PERSONAL);
   color base[3] = {C'140,140,140', C'255,204,0', C'205,205,205'};
   for(int s = 0; s < 3; s++)
      gSesC[s] = (gB[B_CORS] || pers) ? gSesCust[s] : base[s];

   gPcol = (gB[B_CORP] || pers);
   gCcol = (gB[B_CORC] || pers);
   gHcol = (gB[B_CORH] || pers);

   gEnt = gPcol ? InpCorEntrada : clrWhite;
   gSL  = gPcol ? InpCorStop    : C'150,150,150';
   gTP1 = gPcol ? InpCorTP1     : C'255,235,130';
   gTP2 = gPcol ? InpCorTP2     : C'255,204,0';
   gTRL = gPcol ? InpCorTrail   : clrWhite;
   gZPb = gPcol ? C'20,70,40'   : C'60,52,0';
   gZPs = gPcol ? C'70,25,25'   : C'60,52,0';
   gZR  = gPcol ? C'60,60,60'   : C'40,40,40';

   gPOC = gCcol ? InpPOCCor : C'255,204,0';
   gVAH = gCcol ? InpVAHCor : C'200,200,200';
   gVAL = gCcol ? InpVALCor : C'110,110,110';

   gTxt = C'200,200,200';
   gAcc = C'255,204,0';

   color up = gHcol ? InpCorAlta  : C'215,215,215';
   color dn = gHcol ? InpCorBaixa : C'85,85,85';
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, up);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, dn);
   PlotIndexSetInteger(1, PLOT_LINE_COLOR, gHcol ? InpCorSetaC : C'255,204,0');
   PlotIndexSetInteger(2, PLOT_LINE_COLOR, gHcol ? InpCorSetaV : clrWhite);
   PlotIndexSetInteger(0, PLOT_DRAW_TYPE, gB[B_HA] ? DRAW_COLOR_CANDLES : DRAW_NONE);
  }

//--- helpers de objetos ---------------------------------------------
void Ln(const string nm, datetime t1, double p1, datetime t2, double p2, color c, ENUM_LINE_STYLE st = STYLE_SOLID, int w = 1)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_TREND, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p1);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, st);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, w);
   ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void Seg(const string nm, datetime t1, datetime t2, double pr, color c, ENUM_LINE_STYLE st = STYLE_SOLID, int w = 1)
  {
   Ln(nm, t1, pr, t2, pr, c, st, w);
  }

void Txt(const string nm, datetime t, double pr, const string txt, color c, ENUM_ANCHOR_POINT an = ANCHOR_LEFT_LOWER, int fs = 8)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_TEXT, 0, t, pr);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, pr);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetString(0, nm, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, an);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void Rect(const string nm, datetime t1, double p1, datetime t2, double p2, color c, bool fill)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p1);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_FILL, fill);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void Tri(const string nm, datetime t1, double p1, datetime t2, double p2, datetime t3, double p3, color c, bool fill)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_TRIANGLE, 0, t1, p1, t2, p2, t3, p3);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p1);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 2, t3);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 2, p3);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_FILL, fill);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void VLine(const string nm, datetime t, color c, ENUM_LINE_STYLE st)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_VLINE, 0, t, 0);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, st);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void Lbl(const string nm, const string txt, int y, color c)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void LblR(const string nm, const string txt, int y, color c, int fs = 9)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, 12);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

//--- painel multi-timeframe -------------------------------------------
#define BRMTF_N 7
ENUM_TIMEFRAMES gMtfList[BRMTF_N] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_M30,
                                     PERIOD_H1, PERIOD_H4, PERIOD_D1};
BRV6MtfRes gMtfRes[BRMTF_N];
datetime   gMtfTime[BRMTF_N];

void DesenharMTF()
  {
   if(!InpMtfOn) { ObjectsDeleteAll(0, P + "MTF_"); return; }

   string pre = P + "MTF_";
   int y = 18;
   int nb = 0, nv = 0;
   LblR(pre + "H0", "MULTI-TF " + _Symbol + "  |  estatistica do passado, nao garantia", y, gAcc, 9);
   y += 15;
   LblR(pre + "H1", "med = alcance mediano ate sinal contrario | T1/T2 = " +
        DoubleToString(InpMtfT1, 1) + "/" + DoubleToString(InpMtfT2, 1) + " x ATR do TF", y, gTxt, 8);
   y += 15;

   // 1) calcula/cache e pontua cada TF
   //    TRAVA ANTI-TRAVAMENTO: no maximo 1 TF recalculado a cada 2 s
   static datetime brvUltCalc = 0;
   bool brvPodeCalc = (TimeCurrent() - brvUltCalc >= 2);
   double sc[BRMTF_N];
   int    bestK  = -1;
   double bestSc = -1.0;
   for(int k = 0; k < BRMTF_N; k++)
     {
      sc[k] = 0.0;
      datetime t0 = iTime(_Symbol, gMtfList[k], 0);
      if(gMtfTime[k] != t0 && brvPodeCalc)
        {
         BRV6Compute(gMtfList[k], InpMtfBars, InpMtfMaxBar, InpUtKey, InpHmaPeriodo,
                     InpPeriodoATR, InpMtfT1, InpMtfT2, gMtfRes[k]);
         gMtfTime[k] = t0;
         brvUltCalc   = TimeCurrent();
        }
      if(!gMtfRes[k].ok || gMtfRes[k].dir == 0) continue;
      if(gMtfRes[k].samples < InpMtfMinAmostras) continue;

      double prob = gMtfRes[k].p1;
      double edge = 0.0;
      if(gMtfRes[k].maePts > 0.0)
         edge = MathMin(100.0, 100.0 * (gMtfRes[k].medPts / gMtfRes[k].maePts) / 3.0);
      double fresh = 0.0;
      if(gMtfRes[k].durBars > 0.0)
         fresh = MathMax(0.0, MathMin(100.0,
                 100.0 * (1.0 - (double)gMtfRes[k].barsSince / gMtfRes[k].durBars)));
      sc[k] = 0.40 * prob + 0.35 * edge + 0.25 * fresh;
      if(sc[k] > bestSc) { bestSc = sc[k]; bestK = k; }
     }

   // 2) desenha as linhas
   for(int k = 0; k < BRMTF_N; k++)
     {
      color c = gTxt;
      string linha;
      bool top = (k == bestK);
      if(!gMtfRes[k].ok)
         linha = StringFormat("%-4s  carregando...", gMtfRes[k].tfName);
      else
        {
         string d = "-----";
         if(gMtfRes[k].dir > 0)      { d = "COMPRA"; c = gPcol ? clrLime   : C'120,220,120'; nb++; }
         else if(gMtfRes[k].dir < 0) { d = "VENDA "; c = gPcol ? clrTomato : C'235,120,120'; nv++; }
         if(top) c = gAcc;
         if(gMtfRes[k].samples < InpMtfMinAmostras)
            linha = StringFormat("%-4s %s  amostra insuficiente (n=%d)",
                                 gMtfRes[k].tfName, d, gMtfRes[k].samples);
         else
            linha = StringFormat("%s%-4s %s %s%3db | alvo %5.0f | volta %4.0f | %3.0f%%/%3.0f%% | n=%d",
                                 (top ? "*" : " "),
                                 gMtfRes[k].tfName, d,
                                 (gMtfRes[k].barsSince <= 2 ? "NOVO " : ""),
                                 gMtfRes[k].barsSince,
                                 gMtfRes[k].medPts, gMtfRes[k].maePts,
                                 gMtfRes[k].p1, gMtfRes[k].p2,
                                 gMtfRes[k].samples);
        }
      LblR(pre + "R" + IntegerToString(k), linha, y, c, 9);
      y += 14;
     }

   y += 12;
   if(bestK >= 0)
     {
      string dtxt = (gMtfRes[bestK].dir > 0) ? "COMPRA" : "VENDA";
      LblR(pre + "TOP", StringFormat("MELHOR: %s %s | score %.0f | %.0f%% >= %sxATR",
           gMtfRes[bestK].tfName, dtxt, bestSc,
           gMtfRes[bestK].p1, DoubleToString(InpMtfT1, 1)), y, gAcc, 9);
      y += 13;
      LblR(pre + "TOP2", StringFormat("  alvo %.0f pts | risco %.0f pts | %db de %.0fb tipicos",
           gMtfRes[bestK].medPts, gMtfRes[bestK].maePts,
           gMtfRes[bestK].barsSince, gMtfRes[bestK].durBars), y, gAcc, 8);
     }
   else
      LblR(pre + "TOP", "MELHOR: nenhum TF elegivel (amostra pequena ou sem direcao)", y, gTxt, 9);
   y += 14;
   LblR(pre + "LEG", "score = 40% prob + 35% alvo/risco + 25% quao cedo o sinal esta | nao e recomendacao",
        y, gTxt, 8);
   y += 14;

   int sz = ArraySize(gAtr);
   double atrPts = (sz > 0) ? gAtr[sz - 1] / _Point : 0.0;
   {
      int om = SrvOffMin();
      int am = (int)MathAbs(om);
      LblR(pre + "SUM", StringFormat("Alinhamento: %d compra x %d venda | ATR %s %.0f pts | fuso GMT%s%d:%02d",
           nb, nv, EnumToString(_Period), atrPts,
           (om < 0 ? "-" : "+"), am / 60, am % 60), y, gAcc, 8);
   }
  }

void ApagaSes(int s = -1)
  {
   if(s < 0) ObjectsDeleteAll(0, P + "SES_");
   else      ObjectsDeleteAll(0, P + "SES_" + IntegerToString(s) + "_");
  }

//--- botoes -----------------------------------------------------------
void CriaBotoes()
  {
   if(!InpBotoes) return;
   for(int i = 0; i < NB; i++)
     {
      string nm = P + "BTN_" + IntegerToString(i);
      if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_BUTTON, 0, 0, 0);
      int col = (i < 9) ? i : i - 9;
      int row = (i < 9) ? 0 : 1;
      ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_LOWER);
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, 6 + col * 62);
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, 26 + (1 - row) * 22);
      ObjectSetInteger(0, nm, OBJPROP_XSIZE, 60);
      ObjectSetInteger(0, nm, OBJPROP_YSIZE, 20);
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
      ObjectSetString(0, nm, OBJPROP_FONT, "Segoe UI");
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
     }
   AtualizaBotoes();
  }

void AtualizaBotoes()
  {
   if(!InpBotoes) return;
   for(int i = 0; i < NB; i++)
     {
      string nm = P + "BTN_" + IntegerToString(i);
      if(ObjectFind(0, nm) < 0) continue;
      bool on = (i == B_ESTILO) ? true : gB[i];
      string t = BT[i];
      if(i == B_ESTILO) t = ESTNOME[gEst];
      ObjectSetString(0, nm, OBJPROP_TEXT, t);
      ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, on ? C'255,204,0' : C'45,45,45');
      ObjectSetInteger(0, nm, OBJPROP_COLOR, on ? clrBlack : C'160,160,160');
      ObjectSetInteger(0, nm, OBJPROP_BORDER_COLOR, C'90,90,90');
      ObjectSetInteger(0, nm, OBJPROP_STATE, false);
     }
  }

//--- forca compra/venda --------------------------------------------
void CalcForca(const int idx, const double &open[], const double &high[], const double &low[],
               const double &close[], const long &vol[], double &fc, double &fv, double &relVol)
  {
   double soma = 0.0;
   int cnt = 0;
   for(int k = idx - 1; k >= MathMax(0, idx - InpMediaVol); k--) { soma += (double)vol[k]; cnt++; }
   double med = (cnt > 0) ? soma / cnt : 1.0;
   relVol = (med > 0.0) ? (double)vol[idx] / med : 1.0;
   double rng = MathMax(_Point, high[idx] - low[idx]);
   double pc  = (close[idx] - open[idx]) / rng;
   double clv = ((close[idx] - low[idx]) - (high[idx] - close[idx])) / rng;
   double b = 50.0 + pc * 30.0 + clv * 20.0;
   if(relVol > 1.2)
     {
      if(pc > 0) b += MathMin(15.0, (relVol - 1.0) * 10.0);
      else if(pc < 0) b -= MathMin(15.0, (relVol - 1.0) * 10.0);
     }
   fc = MathMax(5.0, MathMin(95.0, b));
   fv = 100.0 - fc;
  }

//--- POC / VA ---------------------------------------------------------
void CalcPOC(double h, double l, double c, double &poc, double &vah, double &val)
  {
   double r = h - l;
   if(r <= 0) { poc = c; vah = c; val = c; return; }
   double cp = (c - l) / r;
   if(c > (h + l) / 2) poc = l + r * (0.5 + cp * 0.25);
   else                poc = l + r * (0.25 + cp * 0.25);
   double va = r * InpVAPct / 100.0;
   vah = MathMin(poc + va / 2, h);
   val = MathMax(poc - va / 2, l);
  }

void DesenharCVP(const int last, const datetime &time[], const double &high[], const double &low[], const double &close[])
  {
   int ps = PeriodSeconds();
   for(int i = 0; i < InpCVPCandles; i++)
     {
      int k = last - i;
      if(k < 0) break;
      double poc, vah, val;
      CalcPOC(high[k], low[k], close[k], poc, vah, val);
      datetime t2 = time[k] + ps * InpCVPComp;
      string b = P + "CVP_" + IntegerToString(i);
      Seg(b + "_P", time[k], t2, poc, gPOC, STYLE_SOLID, 1);
      Seg(b + "_H", time[k], t2, vah, gVAH, STYLE_DOT, 1);
      Seg(b + "_L", time[k], t2, val, gVAL, STYLE_DOT, 1);
     }
  }

//--- sessoes ----------------------------------------------------------
// REPARO: fuso do servidor em MINUTOS, lido do proprio terminal.
// TimeTradeServer() = hora do servidor; TimeGMT() = UTC real.
// Assim as sessoes acompanham sozinhas a troca de horario de verao.
int SrvOffMin()
  {
   if(!InpGMTAuto) return InpGMTServidor * 60;
   int off = (int)MathRound((double)(TimeTradeServer() - TimeGMT()) / 60.0);
   if(off < -720 || off > 840) return InpGMTServidor * 60;   // leitura absurda: cai no manual
   return off;
  }

void SesTimes(int s, datetime base, datetime &st, datetime &en)
  {
   st = base + (gSesS[s] + SrvOffMin()) * 60;
   int dur = gSesE[s] - gSesS[s];
   if(dur <= 0) dur += 1440;
   en = st + dur * 60;
  }

bool CsvJaGravado(const int h, const string dk, const string nome)
  {
   FileSeek(h, 0, SEEK_SET);
   while(!FileIsEnding(h))
     {
      string d = FileReadString(h);
      string n = FileReadString(h);
      if(d == dk && n == nome) return true;
      while(!FileIsLineEnding(h) && !FileIsEnding(h)) FileReadString(h);
     }
   return false;
  }

void GravaCSV(int s, datetime st, double op, double cl, double hi, double lo)
  {
   string dk = TimeToString(st, TIME_DATE);
   string key = dk + "|" + gSesNome[s] + "|" + _Symbol + "|";
   if(StringFind(gLogged, key) >= 0) return;
   gLogged += key;
   string fn = "BR_Sessoes_" + _Symbol + ".csv";
   int h = FileOpen(fn, FILE_READ | FILE_WRITE | FILE_CSV | FILE_COMMON | FILE_ANSI, ';');
   if(h == INVALID_HANDLE) return;
   if(!CsvJaGravado(h, dk, gSesNome[s]))
     {
      FileSeek(h, 0, SEEK_END);
      if(FileTell(h) == 0) FileWrite(h, "Data", "Sessao", "Abertura", "Fechamento", "Maxima", "Minima", "Pontos");
      FileWrite(h, dk, gSesNome[s], DoubleToString(op, _Digits), DoubleToString(cl, _Digits),
                DoubleToString(hi, _Digits), DoubleToString(lo, _Digits), DoubleToString((cl - op) / _Point, 0));
     }
   FileClose(h);
  }

void DesenharSessoes()
  {
   datetime now = TimeCurrent();
   int ps = PeriodSeconds();
   int dias = gB[B_FOCO] ? 1 : MathMax(1, MathMin(30, InpDiasSessao));
   for(int s = 0; s < 3; s++)
     {
      if(!gSesOn[s] || !gB[B_TOQ + s]) continue;
      color c = gSesC[s];
      color tint = Mix(c, 0.25);
      for(int d = 0; d < dias; d++)
        {
         if(d > 0 && !gFullSes) continue;
         datetime base = iTime(_Symbol, PERIOD_D1, d);
         if(base == 0) continue;
         MqlDateTime mt;
         TimeToStruct(base, mt);
         if(mt.day_of_week == 0 || mt.day_of_week == 6) continue;
         datetime st, en;
         SesTimes(s, base, st, en);
         if(st > now) continue;
         datetime efEnd = (en > now) ? now : en;
         int sIdx = iBarShift(_Symbol, _Period, st, false);
         int eIdx = iBarShift(_Symbol, _Period, efEnd, false);
         if(sIdx < 0 || eIdx < 0 || sIdx < eIdx) continue;
         int cnt = sIdx - eIdx + 1;
         int ih = iHighest(_Symbol, _Period, MODE_HIGH, cnt, eIdx);
         int il = iLowest(_Symbol, _Period, MODE_LOW, cnt, eIdx);
         if(ih < 0 || il < 0) continue;
         double hi = iHigh(_Symbol, _Period, ih);
         double lo = iLow(_Symbol, _Period, il);
         datetime th = iTime(_Symbol, _Period, ih);
         double opPx = iOpen(_Symbol, _Period, sIdx);
         double clPx = iClose(_Symbol, _Period, eIdx);
         bool fechada = (en <= now);
         string k = P + "SES_" + IntegerToString(s) + "_" + IntegerToString(d) + "_";
         datetime ext = en + InpExtensaoH * 3600;
         if(d == 0 && ext < now + ps * 10) ext = now + ps * 10;
         string nome = gSesNome[s];
         int ts = gSesTS[s];

         // ---- estilo visual
         if(gEst == EST_CAIXA)
            Rect(k + "R", st, hi, efEnd, lo, InpPreencher ? tint : c, InpPreencher);
         else if(gEst == EST_MONTANHA)
           {
            if(th < st) th = st;
            if(th > efEnd) th = efEnd;
            Tri(k + "M", st, lo, th, hi, efEnd, lo, tint, true);
            Ln(k + "M1", st, lo, th, hi, c, STYLE_SOLID, 1);
            Ln(k + "M2", th, hi, efEnd, lo, c, STYLE_SOLID, 1);
           }
         else if(gEst == EST_PIZZA)
           {
            double tc = (double)st + ((double)efEnd - (double)st) / 2.0;
            double rt = ((double)efEnd - (double)st) / 2.0;
            double pcn = (hi + lo) / 2.0;
            double rp = (hi - lo) / 2.0;
            for(int w = 0; w < 12; w++)
              {
               double a1 = 2.0 * M_PI * w / 12.0;
               double a2 = 2.0 * M_PI * (w + 1) / 12.0;
               datetime t1 = (datetime)(long)(tc + rt * MathCos(a1));
               datetime t2 = (datetime)(long)(tc + rt * MathCos(a2));
               double p1 = pcn + rp * MathSin(a1);
               double p2 = pcn + rp * MathSin(a2);
               Tri(k + "P" + IntegerToString(w), (datetime)(long)tc, pcn, t1, p1, t2, p2,
                   (w % 2 == 0) ? tint : Mix(c, 0.55), true);
              }
           }
         else if(gEst == EST_BOLINHAS)
           {
            int step = MathMax(MathMax(1, InpBolStep), cnt / 60 + 1);
            int n = 0;
            for(int b = sIdx; b >= eIdx; b -= step)
              {
               datetime tb = iTime(_Symbol, _Period, b);
               if(gSesH[s]) Txt(k + "DH" + IntegerToString(n), tb, hi, "●", c, ANCHOR_CENTER, ts);
               if(gSesL[s]) Txt(k + "DL" + IntegerToString(n), tb, lo, "●", c, ANCHOR_CENTER, ts);
               n++;
              }
           }

         // ---- linhas de maxima/minima
         bool linhas = (gEst != EST_BOLINHAS);
         if(gSesH[s])
           {
            if(linhas) Seg(k + "H", st, ext, hi, c, gSesLs[s], gSesW[s]);
            Txt(k + "TH", ext, hi, nome + " MAX" + (InpPrecoNoHL ? " " + DoubleToString(hi, _Digits) : ""), c, ANCHOR_LEFT_LOWER, ts);
           }
         if(gSesL[s])
           {
            if(linhas) Seg(k + "L", st, ext, lo, c, gSesLs[s], gSesW[s]);
            Txt(k + "TL", ext, lo, nome + " MIN" + (InpPrecoNoHL ? " " + DoubleToString(lo, _Digits) : ""), c, ANCHOR_LEFT_UPPER, ts);
           }

         // ---- verticais abre/fecha
         if(InpVLines)
           {
            VLine(k + "VO", st, c, STYLE_DOT);
            VLine(k + "VC", en, c, STYLE_DASH);
           }
         if(InpTextoSessao)
           {
            Txt(k + "TO", st, hi, "▲ ABRE " + nome, c, ANCHOR_LEFT_LOWER, ts);
            Txt(k + "TC", en, lo, "▼ FECHA " + nome, c, ANCHOR_LEFT_UPPER, ts);
           }

         // ---- preco de abertura e fechamento gravados no grafico
         if(gB[B_PRECO] && InpMostrarPrecos)
           {
            Seg(k + "PO", st, ext, opPx, c, STYLE_DOT, 1);
            Seg(k + "PC", efEnd, ext, clPx, c, STYLE_DASHDOT, 1);
            Txt(k + "MO", st, opPx, "●", c, ANCHOR_CENTER, ts + 1);
            Txt(k + "MC", efEnd, clPx, "■", c, ANCHOR_CENTER, ts + 1);
            Txt(k + "TPO", ext, opPx, "ABERT " + nome + " " + DoubleToString(opPx, _Digits), c, ANCHOR_LEFT, ts);
            long pts = (long)MathRound((clPx - opPx) / _Point);
            Txt(k + "TPC", ext, clPx,
                (fechada ? "FECH " : "ATUAL ") + nome + " " + DoubleToString(clPx, _Digits) + " (" + (pts >= 0 ? "+" : "") + IntegerToString(pts) + " pts)",
                c, ANCHOR_LEFT, ts);
           }

         if(InpGravarCSV && fechada) GravaCSV(s, st, opPx, clPx, hi, lo);
        }
     }
  }

// sessao ativa e proximo evento
void StatusSessoes(string &ativas, string &proximo)
  {
   datetime now = TimeCurrent();
   ativas = "";
   datetime best = 0;
   string bestTxt = "";
   datetime d0 = iTime(_Symbol, PERIOD_D1, 0);
   for(int s = 0; s < 3; s++)
     {
      if(!gSesOn[s]) continue;
      for(int d = -1; d <= 1; d++)
        {
         datetime st, en;
         SesTimes(s, d0 + d * 86400, st, en);
         MqlDateTime mt;
         TimeToStruct(st, mt);
         if(mt.day_of_week == 0 || mt.day_of_week == 6) continue;
         if(now >= st && now < en) ativas += (ativas == "" ? "" : " + ") + gSesNome[s];
         if(st > now && (best == 0 || st < best)) { best = st; bestTxt = "ABRE " + gSesNome[s]; }
         if(en > now && (best == 0 || en < best)) { best = en; bestTxt = "FECHA " + gSesNome[s]; }
        }
     }
   if(ativas == "") ativas = "NENHUMA";
   proximo = (best > 0) ? bestTxt + " em " + Hms((int)(best - now)) : "-";
  }

//--- plano de trade ---------------------------------------------------
void PlanoTrade(const int rates_total, const datetime &time[], const double &open[], const double &high[],
                const double &low[], const double &close[], string &stPos, string &stEnt, string &stSL,
                string &stTP, string &stTrl)
  {
   ObjectsDeleteAll(0, P + "TRD_");
   stPos = "SEM SINAL"; stEnt = ""; stSL = ""; stTP = ""; stTrl = "";
   int last = rates_total - 1;
   int idx = -1;
   for(int k = last; k > 1 && k > last - 3000; k--)
      if(BufBuy[k] != EMPTY_VALUE || BufSell[k] != EMPTY_VALUE) { idx = k; break; }
   if(idx < 0) return;

   int dir = (BufBuy[idx] != EMPTY_VALUE) ? 1 : -1;
   int ps = PeriodSeconds();
   double entry = close[idx];
   double risk = MathMax(gAtr[idx] * InpSLAtr, _Point * 10);
   double sl = entry - dir * risk;
   double tp1 = entry + dir * risk * InpTP1R;
   double tp2 = entry + dir * risk * InpTP2R;
   double curSL = sl;
   bool tp1hit = false;
   int exitIdx = -1;
   double exitPx = 0;
   string reason = "";
   int segStart = idx;
   int nSeg = 0;

   for(int j = idx + 1; j < rates_total; j++)
     {
      bool hitSL = (dir > 0) ? (low[j] <= curSL) : (high[j] >= curSL);
      if(hitSL)
        {
         exitIdx = j; exitPx = curSL;
         reason = (curSL != sl) ? "TRAILING/BE" : "STOP";
         break;
        }
      bool hitTP2 = (dir > 0) ? (high[j] >= tp2) : (low[j] <= tp2);
      if(hitTP2) { exitIdx = j; exitPx = tp2; reason = "TP2"; break; }
      bool hitTP1 = (dir > 0) ? (high[j] >= tp1) : (low[j] <= tp1);
      if(hitTP1) tp1hit = true;

      double newSL = curSL;
      if(InpBreakEven && tp1hit && ((dir > 0 && entry > newSL) || (dir < 0 && entry < newSL))) newSL = entry;
      if(InpUsarTrail)
        {
         double fav = (dir > 0) ? high[j] - entry : entry - low[j];
         if(fav >= risk * InpTrailStartR)
           {
            double cand = close[j] - dir * gAtr[j] * InpTrailAtr;
            double step = gAtr[j] * InpTrailStep;
            if(dir > 0 && cand >= newSL + step) newSL = cand;
            if(dir < 0 && cand <= newSL - step) newSL = cand;
           }
        }
      if(newSL != curSL)
        {
         if(nSeg < 200)
           {
            Seg(P + "TRD_TRL_" + IntegerToString(nSeg), time[segStart], time[j], curSL, gTRL, STYLE_SOLID, 2);
            nSeg++;
           }
         curSL = newSL;
         segStart = j;
        }
      if(InpSairOposto)
        {
         bool opp = (dir > 0) ? (BufSell[j] != EMPTY_VALUE) : (BufBuy[j] != EMPTY_VALUE);
         if(opp) { exitIdx = j; exitPx = close[j]; reason = "SINAL OPOSTO"; break; }
        }
     }

   datetime tEnd = (exitIdx >= 0) ? time[exitIdx] : time[last] + ps * 8;
   Rect(P + "TRD_ZP", time[idx], entry, tEnd, tp2, (dir > 0 ? gZPb : gZPs), true);
   Rect(P + "TRD_ZR", time[idx], entry, tEnd, sl, gZR, true);
   Seg(P + "TRD_ENT", time[idx], tEnd, entry, gEnt, STYLE_SOLID, 2);
   Seg(P + "TRD_SL", time[idx], tEnd, sl, gSL, STYLE_DASH, 1);
   Seg(P + "TRD_TP1", time[idx], tEnd, tp1, gTP1, STYLE_DASH, 1);
   Seg(P + "TRD_TP2", time[idx], tEnd, tp2, gTP2, STYLE_DASH, 2);
   Seg(P + "TRD_TRL_F", time[segStart], tEnd, curSL, gTRL, STYLE_SOLID, 2);
   Txt(P + "TRD_TENT", tEnd, entry, (dir > 0 ? "ENTRADA COMPRA " : "ENTRADA VENDA ") + DoubleToString(entry, _Digits), gEnt, ANCHOR_LEFT, 8);
   Txt(P + "TRD_TSL", tEnd, sl, "STOP " + DoubleToString(sl, _Digits), gSL, ANCHOR_LEFT, 8);
   Txt(P + "TRD_TTP1", tEnd, tp1, "TP1 " + DoubleToString(tp1, _Digits), gTP1, ANCHOR_LEFT, 8);
   Txt(P + "TRD_TTP2", tEnd, tp2, "TP2 " + DoubleToString(tp2, _Digits), gTP2, ANCHOR_LEFT, 8);
   if(curSL != sl)
      Txt(P + "TRD_TTRL", tEnd, curSL, "TRAIL " + DoubleToString(curSL, _Digits), gTRL, ANCHOR_LEFT, 8);

   stEnt = StringFormat("Entrada: %s", DoubleToString(entry, _Digits));
   stSL  = StringFormat("Stop   : %s (R=%s pts)", DoubleToString(sl, _Digits), DoubleToString(risk / _Point, 0));
   stTP  = StringFormat("TP1/TP2: %s / %s", DoubleToString(tp1, _Digits), DoubleToString(tp2, _Digits));
   stTrl = StringFormat("Trail  : %s%s", DoubleToString(curSL, _Digits), tp1hit ? " (TP1 batido)" : "");

   if(exitIdx >= 0)
     {
      double rr = (exitPx - entry) * dir / risk;
      Txt(P + "TRD_TEX", time[exitIdx], exitPx,
          StringFormat("✖ SAIDA %s [%s] %+.2fR", (dir > 0 ? "COMPRA" : "VENDA"), reason, rr),
          gAcc, (dir > 0 ? ANCHOR_RIGHT_UPPER : ANCHOR_RIGHT_LOWER), 9);
      stPos = StringFormat("FECHADO (%s %s %+.2fR)", (dir > 0 ? "compra" : "venda"), reason, rr);
     }
   else
      stPos = (dir > 0) ? "COMPRADO" : "VENDIDO";
  }

//--- HUD --------------------------------------------------------------
void DesenharHUD(const int last, const datetime &time[], const double &open[], const double &high[],
                 const double &low[], const double &close[], const long &vol[])
  {
   if(gB[B_PCT] && InpTextoCandles)
     {
      ObjectsDeleteAll(0, P + "TXT_");
      int ini = MathMax(0, last - InpQtdTexto + 1);
      for(int i = ini; i <= last; i++)
        {
         double fc, fv, rv;
         CalcForca(i, open, high, low, close, vol, fc, fv, rv);
         bool domC = (fc >= fv);
         string txt = domC ? StringFormat("C%.0f%%", fc) : StringFormat("V%.0f%%", fv);
         double py = domC ? high[i] + gAtr[last] * 0.15 : low[i] - gAtr[last] * 0.15;
         color cc = domC ? (gPcol ? clrLime : gAcc) : (gPcol ? clrTomato : C'150,150,150');
         Txt(P + "TXT_" + IntegerToString(i), time[i], py, txt, cc, domC ? ANCHOR_LOWER : ANCHOR_UPPER, 8);
        }
     }

   if(gB[B_SR] && InpMostrarSR && last > InpSRLookback)
     {
      double maxH = high[last], minL = low[last];
      for(int k = last - InpSRLookback; k <= last; k++)
        {
         if(high[k] > maxH) maxH = high[k];
         if(low[k] < minL) minL = low[k];
        }
      string r = P + "RES", s = P + "SUP";
      if(ObjectFind(0, r) < 0) ObjectCreate(0, r, OBJ_HLINE, 0, 0, maxH);
      ObjectSetDouble(0, r, OBJPROP_PRICE, maxH);
      ObjectSetInteger(0, r, OBJPROP_COLOR, C'170,170,170');
      ObjectSetInteger(0, r, OBJPROP_STYLE, STYLE_DOT);
      if(ObjectFind(0, s) < 0) ObjectCreate(0, s, OBJ_HLINE, 0, 0, minL);
      ObjectSetDouble(0, s, OBJPROP_PRICE, minL);
      ObjectSetInteger(0, s, OBJPROP_COLOR, C'110,110,110');
      ObjectSetInteger(0, s, OBJPROP_STYLE, STYLE_DOT);
     }

   string stPos = "", stEnt = "", stSL = "", stTP = "", stTrl = "";
   if(gB[B_PLN] && InpMostrarPlano) PlanoTrade(last + 1, time, open, high, low, close, stPos, stEnt, stSL, stTP, stTrl);

   if(InpMostrarPainel)
     {
      double fc, fv, rv;
      CalcForca(last, open, high, low, close, vol, fc, fv, rv);
      int rest = (int)((time[last] + PeriodSeconds()) - TimeCurrent());
      string ativas, prox;
      StatusSessoes(ativas, prox);
      color cp = gTxt;
      if(StringFind(stPos, "COMPRADO") >= 0) cp = gPcol ? clrLime : gAcc;
      else if(StringFind(stPos, "VENDIDO") >= 0) cp = gPcol ? clrTomato : clrWhite;
      int y = 20;
      Lbl(P + "H0", "BONECA RUSSA PRO V6 | " + _Symbol, y, gAcc); y += 16;
      Lbl(P + "H1", StringFormat("Compra %.0f%% | Venda %.0f%% | Vol %.1fx | ATR %.0f pts | Fecha %s",
                                 fc, fv, rv, gAtr[last] / _Point, Hms(rest)), y, gTxt); y += 16;
      if(gB[B_PLN] && InpMostrarPlano)
        {
         Lbl(P + "H2", "Posicao: " + stPos, y, cp); y += 16;
         if(stEnt != "") { Lbl(P + "H3", stEnt, y, gTxt); y += 16; }
         if(stSL != "")  { Lbl(P + "H4", stSL, y, gTxt); y += 16; }
         if(stTP != "")  { Lbl(P + "H5", stTP, y, gTxt); y += 16; }
         if(stTrl != "") { Lbl(P + "H6", stTrl, y, gTxt); y += 16; }
        }
      Lbl(P + "H7", "Sessao ativa: " + ativas, y, gAcc); y += 16;
      Lbl(P + "H8", "Proximo: " + prox, y, gTxt); y += 16;
      {
         int om = SrvOffMin();
         int am = (int)MathAbs(om);
         Lbl(P + "H9", StringFormat("Fuso servidor: GMT%s%d:%02d (%s) | sessoes em UTC",
                                    (om < 0 ? "-" : "+"), am / 60, am % 60,
                                    (InpGMTAuto ? "auto" : "manual")), y, gTxt);
      }
     }
  }

//--- redesenho completo -------------------------------------------------
void RedrawAll(const int n, const datetime &time[], const double &open[], const double &high[],
               const double &low[], const double &close[], const long &vol[])
  {
   int last = n - 1;
   DesenharHUD(last, time, open, high, low, close, vol);
   DesenharMTF();
   if(InpMostrarSes && gB[B_SES]) DesenharSessoes();
   if(gB[B_CVP] && InpMostrarCVP) DesenharCVP(last, time, high, low, close);
   gFullSes = false;
   ChartRedraw();
  }

void Redesenha()
  {
   int n = ArraySize(gAtr);
   if(n < InpHmaPeriodo + 20) return;
   if(Bars(_Symbol, _Period) != n) return;
   datetime t[];
   double o[], h[], l[], c[];
   long v[];
   if(CopyTime(_Symbol, _Period, 0, n, t) != n) return;
   if(CopyOpen(_Symbol, _Period, 0, n, o) != n) return;
   if(CopyHigh(_Symbol, _Period, 0, n, h) != n) return;
   if(CopyLow(_Symbol, _Period, 0, n, l) != n) return;
   if(CopyClose(_Symbol, _Period, 0, n, c) != n) return;
   if(CopyTickVolume(_Symbol, _Period, 0, n, v) != n) return;
   RedrawAll(n, t, o, h, l, c, v);
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0, BufHA_O, INDICATOR_DATA);
   SetIndexBuffer(1, BufHA_H, INDICATOR_DATA);
   SetIndexBuffer(2, BufHA_L, INDICATOR_DATA);
   SetIndexBuffer(3, BufHA_C, INDICATOR_DATA);
   SetIndexBuffer(4, BufHA_Col, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(5, BufBuy, INDICATOR_DATA);
   SetIndexBuffer(6, BufSell, INDICATOR_DATA);

   PlotIndexSetInteger(1, PLOT_ARROW, 233);
   PlotIndexSetInteger(2, PLOT_ARROW, 234);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   // estado inicial dos botoes
   for(int i = 0; i < NB; i++) gB[i] = false;
   gB[B_HA] = InpMostrarHA;
   gB[B_SES] = InpMostrarSes;
   gB[B_TOQ] = true; gB[B_LON] = true; gB[B_NY] = true;
   gB[B_PLN] = InpMostrarPlano;
   gB[B_CVP] = InpMostrarCVP;
   gB[B_SR] = InpMostrarSR;
   gB[B_PCT] = InpTextoCandles;
   gB[B_PRECO] = InpMostrarPrecos;
   gEst = (int)InpEstilo;

   gSesOn[0] = InpTokOn; gSesS[0] = MinDia(InpTokIni); gSesE[0] = MinDia(InpTokFim); gSesNome[0] = InpTokNome;
   gSesCust[0] = InpTokCor; gSesLs[0] = InpTokLs; gSesW[0] = InpTokW; gSesH[0] = InpTokHigh; gSesL[0] = InpTokLow; gSesTS[0] = InpTokTS;
   gSesOn[1] = InpLonOn; gSesS[1] = MinDia(InpLonIni); gSesE[1] = MinDia(InpLonFim); gSesNome[1] = InpLonNome;
   gSesCust[1] = InpLonCor; gSesLs[1] = InpLonLs; gSesW[1] = InpLonW; gSesH[1] = InpLonHigh; gSesL[1] = InpLonLow; gSesTS[1] = InpLonTS;
   gSesOn[2] = InpNyOn; gSesS[2] = MinDia(InpNyIni); gSesE[2] = MinDia(InpNyFim); gSesNome[2] = InpNyNome;
   gSesCust[2] = InpNyCor; gSesLs[2] = InpNyLs; gSesW[2] = InpNyW; gSesH[2] = InpNyHigh; gSesL[2] = InpNyLow; gSesTS[2] = InpNyTS;

   ApplyTheme();
   CriaBotoes();
   EventSetMillisecondTimer(1000);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectsDeleteAll(0, P);
   ChartRedraw();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   string pre = P + "BTN_";
   if(StringFind(sparam, pre) != 0) return;
   int i = (int)StringToInteger(StringSubstr(sparam, StringLen(pre)));
   if(i < 0 || i >= NB) return;

   if(i == B_ESTILO)
     {
      gEst = (gEst + 1) % 5;
      ApagaSes();
     }
   else
      gB[i] = !gB[i];

   if(i >= B_TOQ && i <= B_NY) ApagaSes(i - B_TOQ);
   if(i == B_SES || i == B_FOCO || i == B_PRECO) ApagaSes();
   if(i == B_PLN && !gB[i]) { ObjectsDeleteAll(0, P + "TRD_"); ObjectsDeleteAll(0, P + "H2"); ObjectsDeleteAll(0, P + "H3");
                              ObjectsDeleteAll(0, P + "H4"); ObjectsDeleteAll(0, P + "H5"); ObjectsDeleteAll(0, P + "H6"); }
   if(i == B_CVP && !gB[i]) ObjectsDeleteAll(0, P + "CVP_");
   if(i == B_SR && !gB[i]) { ObjectDelete(0, P + "RES"); ObjectDelete(0, P + "SUP"); }
   if(i == B_PCT && !gB[i]) ObjectsDeleteAll(0, P + "TXT_");

   ApplyTheme();
   AtualizaBotoes();
   gFullSes = true;
   Redesenha();
  }

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
  {
   if(rates_total < InpHmaPeriodo + 20) return 0;

   ArrayResize(gTrail, rates_total);
   ArrayResize(gDiff, rates_total);
   ArrayResize(gHma, rates_total);
   ArrayResize(gAtr, rates_total);

   int half = MathMax(1, (int)MathRound(InpHmaPeriodo / 2.0));
   int sqn  = MathMax(1, (int)MathRound(MathSqrt((double)InpHmaPeriodo)));
   int atrP = MathMax(1, InpPeriodoATR);
   int start = (prev_calculated > 1) ? prev_calculated - 1 : 0;

   for(int i = start; i < rates_total; i++)
     {
      if(i == 0)
        {
         BufHA_O[i] = (open[i] + close[i]) / 2.0;
         BufHA_C[i] = (open[i] + high[i] + low[i] + close[i]) / 4.0;
        }
      else
        {
         BufHA_O[i] = (BufHA_O[i - 1] + BufHA_C[i - 1]) / 2.0;
         BufHA_C[i] = (open[i] + high[i] + low[i] + close[i]) / 4.0;
        }
      BufHA_H[i]   = MathMax(high[i], MathMax(BufHA_O[i], BufHA_C[i]));
      BufHA_L[i]   = MathMin(low[i],  MathMin(BufHA_O[i], BufHA_C[i]));
      BufHA_Col[i] = (BufHA_C[i] >= BufHA_O[i]) ? 0 : 1;

      double tr = (i == 0) ? (high[i] - low[i])
                  : MathMax(high[i] - low[i], MathMax(MathAbs(high[i] - close[i - 1]), MathAbs(low[i] - close[i - 1])));
      gAtr[i] = (i == 0) ? tr : (gAtr[i - 1] * (atrP - 1) + tr) / atrP;

      double src = InpSinalHA ? BufHA_C[i] : close[i];
      double nLoss = InpUtKey * gAtr[i];
      if(i == 0) gTrail[i] = src - nLoss;
      else
        {
         double tp = gTrail[i - 1];
         if(src > tp) gTrail[i] = MathMax(tp, src - nLoss);
         else         gTrail[i] = MathMin(tp, src + nLoss);
        }
      gDiff[i] = 2.0 * WmaArr(close, i, half) - WmaArr(close, i, InpHmaPeriodo);
     }

   for(int i = start; i < rates_total; i++)
     {
      gHma[i] = WmaArr(gDiff, i, sqn);
      BufBuy[i]  = EMPTY_VALUE;
      BufSell[i] = EMPTY_VALUE;
      if(i > 1)
        {
         double s0 = InpSinalHA ? BufHA_C[i] : close[i];
         double s1 = InpSinalHA ? BufHA_C[i - 1] : close[i - 1];
         bool hmaUp = (gHma[i] > gHma[i - 1]);
         if(s1 < gTrail[i - 1] && s0 > gTrail[i] && hmaUp)
            BufBuy[i] = low[i] - gAtr[i] * 0.35;
         else if(s1 > gTrail[i - 1] && s0 < gTrail[i] && !hmaUp)
            BufSell[i] = high[i] + gAtr[i] * 0.35;
        }
     }

   int last = rates_total - 1;

   if(InpAlertas && last > 2 && time[last - 1] != gLastAlert)
     {
      if(BufBuy[last - 1] != EMPTY_VALUE || BufSell[last - 1] != EMPTY_VALUE)
        {
         gLastAlert = time[last - 1];
         string m = StringFormat("%s %s: SINAL DE %s", _Symbol, EnumToString(_Period),
                                 BufBuy[last - 1] != EMPTY_VALUE ? "COMPRA" : "VENDA");
         Alert(m);
         if(InpPush) SendNotification(m);
        }
     }

   static datetime lastBarT = 0;
   if(prev_calculated == 0 || time[last] != lastBarT) { gFullSes = true; lastBarT = time[last]; }

   RedrawAll(rates_total, time, open, high, low, close, tick_volume);
   return rates_total;
  }

void OnTimer()
  {
   ChartRedraw();
  }
//+------------------------------------------------------------------+
