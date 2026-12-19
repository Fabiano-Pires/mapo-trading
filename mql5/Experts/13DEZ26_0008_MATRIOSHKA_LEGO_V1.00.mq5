//+------------------------------------------------------------------+
//|                                      MATRIOSHKA_LEGO_13DEZ26.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                              MATRIOSHKA_LEGO.mq5 |
//|  5 graficos NATIVOS (OBJ_CHART) independentes, tipo LEGO:        |
//|  mover, redimensionar, trocar TF, fundo, zoom, mostrar/ocultar.  |
//|  + Motor Felipe Amorim (estrutura valida + zona O/D + RR) com    |
//|  execucao HFT (unica / escada / rajada com gatilho de 10s).      |
//+------------------------------------------------------------------+
#property copyright "Fabiano Correia Pires Monteiro"
#property version   "1.00"
#property description "Matrioshka LEGO: paineis nativos leves + motor de estrutura + HFT"

#include <Trade\Trade.mqh>

#define NP   5
#define HDR  18
#define BW   26

enum ENUM_LAYOUT { LAY_PIP = 0,    // Encaixado (um dentro do outro)
                   LAY_TILE = 1,   // Lado a lado colados
                   LAY_INPUTS = 2  // Posicoes individuais dos inputs
                 };
enum ENUM_HFT    { HFT_UNICA = 0,  // Entrada unica (LIMIT no topo da zona)
                   HFT_ESCADA = 1, // Escada de LIMITs dentro da zona
                   HFT_RAJADA = 2  // Rajada a mercado no gatilho de 10s
                 };

//--- LICENCA ---------------------------------------------------------
input group "=== LICENCA ==="
input ulong      InpMagic          = 20261213;
input long       InpConta          = 0;                      // 0 = qualquer conta
input datetime   InpValidade       = D'2027.12.31 23:59';

//--- LAYOUT ----------------------------------------------------------
input group "=== LAYOUT AO ABRIR ==="
input ENUM_LAYOUT InpLayout        = LAY_PIP;
input bool       InpLembrarLayout  = true;   // se existir layout salvo (botao SALVAR), abre nele
input int        InpBarraX         = 6;      // barra de botoes: X
input int        InpBarraY         = 4;      // barra de botoes: Y
input int        InpPipX           = 10;     // Encaixado: X do painel 1
input int        InpPipY           = 34;     // Encaixado: Y do painel 1
input int        InpPipW           = 640;    // Encaixado: largura painel 1
input int        InpPipH           = 380;    // Encaixado: altura painel 1
input double     InpPipRazao       = 70.0;   // Encaixado: tamanho de cada filho (% do pai)
input int        InpTileX          = 0;      // Lado a lado: X inicial
input int        InpTileY          = 34;     // Lado a lado: Y
input int        InpTileW          = 360;    // Lado a lado: largura de cada
input int        InpTileH          = 300;    // Lado a lado: altura de cada
input color      InpCorAlta        = C'22,163,74';
input color      InpCorBaixa       = C'220,38,38';
input color      InpCorHeader      = C'22,28,40';
input bool       InpFundoPrincipal = false;  // pintar o fundo do grafico principal
input color      InpCorFundoPrinc  = clrBlack;

input group "=== PAINEL 1 ==="
input bool            InpP1_On = true;
input ENUM_TIMEFRAMES InpP1_TF = PERIOD_H4;
input int             InpP1_X = 10;   input int InpP1_Y = 34;
input int             InpP1_W = 640;  input int InpP1_H = 380;
input color           InpP1_BG = C'8,10,14';
input int             InpP1_Zoom = 3;       // 0 a 5
input group "=== PAINEL 2 ==="
input bool            InpP2_On = true;
input ENUM_TIMEFRAMES InpP2_TF = PERIOD_H1;
input int             InpP2_X = 240;  input int InpP2_Y = 58;
input int             InpP2_W = 410;  input int InpP2_H = 260;
input color           InpP2_BG = C'10,14,22';
input int             InpP2_Zoom = 3;
input group "=== PAINEL 3 ==="
input bool            InpP3_On = true;
input ENUM_TIMEFRAMES InpP3_TF = PERIOD_M15;
input int             InpP3_X = 380;  input int InpP3_Y = 82;
input int             InpP3_W = 270;  input int InpP3_H = 190;
input color           InpP3_BG = C'14,10,22';
input int             InpP3_Zoom = 3;
input group "=== PAINEL 4 ==="
input bool            InpP4_On = true;
input ENUM_TIMEFRAMES InpP4_TF = PERIOD_M5;
input int             InpP4_X = 440;  input int InpP4_Y = 106;
input int             InpP4_W = 250;  input int InpP4_H = 130;
input color           InpP4_BG = C'20,30,45';
input int             InpP4_Zoom = 3;
input group "=== PAINEL 5 ==="
input bool            InpP5_On = true;
input ENUM_TIMEFRAMES InpP5_TF = PERIOD_M1;
input int             InpP5_X = 470;  input int InpP5_Y = 130;
input int             InpP5_W = 250;  input int InpP5_H = 100;
input color           InpP5_BG = C'0,0,0';
input int             InpP5_Zoom = 3;

//--- MOTOR -----------------------------------------------------------
input group "=== ESTRUTURA (FELIPE AMORIM) ==="
input ENUM_TIMEFRAMES InpTFEntrada = PERIOD_M15;  // onde acha tendencia valida + zona
input bool            InpUsarHTF   = true;        // exigir mesma tendencia no TF de direcao
input ENUM_TIMEFRAMES InpTFDirecao = PERIOD_H1;
input int             InpFractal   = 3;           // candles de cada lado do topo/fundo
input int             InpLookback  = 300;
input double          InpBodyMult  = 1.5;         // corpo do impulso (x corpo medio)
input int             InpZonaIdadeMax = 120;      // idade maxima da zona (candles)
input double          InpRRmin     = 2.5;         // retorno minimo (Felipe: 2.5)
input double          InpFolgaATR  = 0.15;        // folga do stop alem da zona (x ATR14)

input group "=== EXECUCAO HFT ==="
input ENUM_HFT   InpHFT            = HFT_RAJADA;
input bool       InpAuto           = true;
input double     InpRiscoUSD       = 5.0;    // risco TOTAL do setup (soma de todas as entradas)
input bool       InpAceitaLoteMin  = false;  // true = usa lote minimo mesmo se passar do risco
input int        InpRajadaN        = 4;      // entradas na rajada
input int        InpEscadaN        = 4;      // degraus da escada
input int        InpSeg            = 10;     // segundos do micro-candle
input int        InpGatilhoN10s    = 1;      // micro-candles seguidos a favor
input int        InpMaxPos         = 8;
input double     InpMaxSpreadPctSL = 15.0;   // spread max (% do stop)
input double     InpMargemMinUSD   = 50.0;
input bool       InpExigirSync     = true;
input int        InpSlippage       = 30;

input group "=== PROTECAO ==="
input bool       InpUsarBE         = true;
input double     InpBEPct          = 40.0;   // gatilho BE (% do caminho ate o alvo)
input bool       InpUsarTrail      = true;
input double     InpTrailPct       = 60.0;   // gatilho trailing (% ate o alvo)
input double     InpTrailDistPct   = 30.0;   // distancia do trailing (% do alvo)
input double     InpMetaCestaUSD   = 0.0;    // 0 = desligado (deixa o alvo da estrutura correr)
input double     InpRecuoUSD       = 1.0;    // recuo permitido apos bater a meta da cesta
input double     InpPerdaDiaUSD    = 30.0;   // 0 = desligado
input double     InpMetaDiaUSD     = 0.0;    // 0 = desligado
input double     InpManualSLATR    = 1.5;    // botoes BUY/SELL manual: stop em ATR
input double     InpManualRR       = 2.0;

//====================================================================
struct Pan  { bool vis; ENUM_TIMEFRAMES tf; int x, y, w, h; color bg; int scale; bool okProps; };
struct Estr { int trend; double vLow, vHigh, zTop, zBot, target; bool zok; int zdir; datetime zT; int zIdade; };
struct B10  { long t; double o, h, l, c; };

const string PFX = "MLG_";
CTrade   trade;
Pan      g_p[NP];
Estr     g_e, g_h;
ENUM_LAYOUT g_layout;
ENUM_HFT    g_hft;
bool     g_show = true, g_lock = false, g_auto = true, g_zonasOn = true;
ENUM_TIMEFRAMES g_tfs[8] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_M30, PERIOD_H1, PERIOD_H4, PERIOD_D1, PERIOD_W1};
color    g_bgPre[6] = {C'0,0,0', C'8,10,14', C'20,30,45', C'30,12,40', C'255,255,255', C'18,40,28'};
int      g_hAtr = INVALID_HANDLE;
double   g_atr = 0, g_rr = 0;
datetime g_barE = 0, g_barH = 0;
long     g_usada = 0, g_pendZ = 0;
string   g_st = "INICIANDO";
bool     g_bloq = false; string g_bmot = "";
int      g_dia = -1; double g_saldo0 = 0;
double   g_pico = 0; bool g_meta = false;
int      g_drag = -1, g_dragMode = 0, g_dx = 0, g_dy = 0; bool g_btnPrev = false;
B10      g_cur; B10 g_hist[40]; int g_n10 = 0;
string   g_tbCodes[20]; int g_tbN = 0;

//====================================================================
//  UTILITARIOS
//====================================================================
string N(const string s, const int i) { return PFX + s + IntegerToString(i); }
string BN(const int i, const string c) { return PFX + "B" + c + "_" + IntegerToString(i); }
string TFN(const ENUM_TIMEFRAMES tf) { string s = EnumToString(tf); StringReplace(s, "PERIOD_", ""); return s; }
int TfIdx(const ENUM_TIMEFRAMES tf) { for(int i = 0; i < 8; i++) if(g_tfs[i] == tf) return i; return 4; }
string TS(const int t) { return t > 0 ? "ALTA" : (t < 0 ? "BAIXA" : "--"); }

void SetP(const string n, const int x, const int y, const int w = -1, const int h = -1)
{
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   if(w >= 0) ObjectSetInteger(0, n, OBJPROP_XSIZE, w);
   if(h >= 0) ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
}
void Vis(const string n, const bool v) { ObjectSetInteger(0, n, OBJPROP_TIMEFRAMES, v ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS); }

void MkBtn(const string n, const string t, const int w, const color bg, const int fs = 7)
{
   ObjectCreate(0, n, OBJ_BUTTON, 0, 0, 0);
   ObjectSetString(0, n, OBJPROP_TEXT, t);
   ObjectSetString(0, n, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, n, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_BORDER_COLOR, C'90,100,115');
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, n, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_ZORDER, 10);
}
void SetBtn(const string n, const string t, const color bg)
{
   ObjectSetString(0, n, OBJPROP_TEXT, t);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
}

bool LicOk()
{
   if(InpConta > 0 && AccountInfoInteger(ACCOUNT_LOGIN) != InpConta) return false;
   return TimeCurrent() <= InpValidade;
}

bool Sinc()
{
   if(!TerminalInfoInteger(TERMINAL_CONNECTED)) return false;
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return false;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) return false;
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED)) return false;
   return true;
}

//====================================================================
//  PAINEIS (LEGO)
//====================================================================
void ApplyInput(const int i)
{
   switch(i)
   {
      case 0: g_p[0].vis=InpP1_On; g_p[0].tf=InpP1_TF; g_p[0].x=InpP1_X; g_p[0].y=InpP1_Y; g_p[0].w=InpP1_W; g_p[0].h=InpP1_H; g_p[0].bg=InpP1_BG; g_p[0].scale=InpP1_Zoom; break;
      case 1: g_p[1].vis=InpP2_On; g_p[1].tf=InpP2_TF; g_p[1].x=InpP2_X; g_p[1].y=InpP2_Y; g_p[1].w=InpP2_W; g_p[1].h=InpP2_H; g_p[1].bg=InpP2_BG; g_p[1].scale=InpP2_Zoom; break;
      case 2: g_p[2].vis=InpP3_On; g_p[2].tf=InpP3_TF; g_p[2].x=InpP3_X; g_p[2].y=InpP3_Y; g_p[2].w=InpP3_W; g_p[2].h=InpP3_H; g_p[2].bg=InpP3_BG; g_p[2].scale=InpP3_Zoom; break;
      case 3: g_p[3].vis=InpP4_On; g_p[3].tf=InpP4_TF; g_p[3].x=InpP4_X; g_p[3].y=InpP4_Y; g_p[3].w=InpP4_W; g_p[3].h=InpP4_H; g_p[3].bg=InpP4_BG; g_p[3].scale=InpP4_Zoom; break;
      default:g_p[4].vis=InpP5_On; g_p[4].tf=InpP5_TF; g_p[4].x=InpP5_X; g_p[4].y=InpP5_Y; g_p[4].w=InpP5_W; g_p[4].h=InpP5_H; g_p[4].bg=InpP5_BG; g_p[4].scale=InpP5_Zoom; break;
   }
   g_p[i].scale = (int)MathMax(0, MathMin(5, g_p[i].scale));
   g_p[i].okProps = false;
}

void AplicarLayout(const ENUM_LAYOUT m)
{
   if(m == LAY_INPUTS) { for(int i = 0; i < NP; i++) { bool v = g_p[i].vis; ApplyInput(i); g_p[i].vis = v; } return; }
   if(m == LAY_TILE)
   {
      int x = InpTileX;
      for(int i = 0; i < NP; i++)
      {
         g_p[i].x = x; g_p[i].y = InpTileY; g_p[i].w = InpTileW; g_p[i].h = InpTileH;
         if(g_p[i].vis) x += g_p[i].w;
      }
      return;
   }
   int px = InpPipX, py = InpPipY, pw = InpPipW, ph = InpPipH; bool first = true;
   for(int i = 0; i < NP; i++)
   {
      if(!g_p[i].vis) continue;
      if(first) { g_p[i].x = px; g_p[i].y = py; g_p[i].w = pw; g_p[i].h = ph; first = false; }
      else
      {
         int nw = (int)MathMax(250, pw * InpPipRazao / 100.0);
         int nh = (int)MathMax(80,  ph * InpPipRazao / 100.0);
         g_p[i].w = nw; g_p[i].h = nh;
         g_p[i].x = px + pw - nw - 6;
         g_p[i].y = py + HDR + 6;
      }
      px = g_p[i].x; py = g_p[i].y; pw = g_p[i].w; ph = g_p[i].h;
   }
}

void CriarPainel(const int i)
{
   string hd = N("H", i);
   ObjectCreate(0, hd, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, hd, OBJPROP_BGCOLOR, InpCorHeader);
   ObjectSetInteger(0, hd, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, hd, OBJPROP_COLOR, C'75,90,115');
   ObjectSetInteger(0, hd, OBJPROP_SELECTABLE, false);

   string tt = N("T", i);
   ObjectCreate(0, tt, OBJ_LABEL, 0, 0, 0);
   ObjectSetString(0, tt, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, tt, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, tt, OBJPROP_COLOR, clrGold);
   ObjectSetInteger(0, tt, OBJPROP_SELECTABLE, false);

   MkBtn(BN(i, "CL"), "X",   BW, C'150,40,40');
   MkBtn(BN(i, "RS"), "<>",  BW, C'0,105,180');
   MkBtn(BN(i, "BG"), "BG",  BW, C'60,60,100');
   MkBtn(BN(i, "ZP"), "Z+",  BW, C'35,39,46');
   MkBtn(BN(i, "ZM"), "Z-",  BW, C'35,39,46');
   MkBtn(BN(i, "TP"), "TF+", BW, C'35,39,46');
   MkBtn(BN(i, "TM"), "TF-", BW, C'35,39,46');

   string ch = N("C", i);
   ObjectCreate(0, ch, OBJ_CHART, 0, 0, 0);
   ObjectSetString(0, ch, OBJPROP_SYMBOL, _Symbol);
   ObjectSetInteger(0, ch, OBJPROP_PERIOD, g_p[i].tf);
   ObjectSetInteger(0, ch, OBJPROP_CHART_SCALE, g_p[i].scale);
   ObjectSetInteger(0, ch, OBJPROP_DATE_SCALE, true);
   ObjectSetInteger(0, ch, OBJPROP_PRICE_SCALE, true);
   ObjectSetInteger(0, ch, OBJPROP_SELECTABLE, false);
}

void PosPainel(const int i)
{
   bool v = g_show && g_p[i].vis;
   g_p[i].w = (int)MathMax(250, g_p[i].w);
   g_p[i].h = (int)MathMax(80,  g_p[i].h);
   g_p[i].x = (int)MathMax(0, g_p[i].x);
   g_p[i].y = (int)MathMax(0, g_p[i].y);
   string codes[7] = {"CL", "RS", "BG", "ZP", "ZM", "TP", "TM"};
   SetP(N("H", i), g_p[i].x, g_p[i].y, g_p[i].w, HDR);
   SetP(N("T", i), g_p[i].x + 6, g_p[i].y + 3);
   for(int k = 0; k < 7; k++)
      SetP(BN(i, codes[k]), g_p[i].x + g_p[i].w - (k + 1) * (BW + 2), g_p[i].y + 1, BW, HDR - 2);
   SetP(N("C", i), g_p[i].x, g_p[i].y + HDR, g_p[i].w, g_p[i].h);
   ObjectSetString(0, N("T", i), OBJPROP_TEXT, StringFormat("P%d  %s  %s", i + 1, _Symbol, TFN(g_p[i].tf)));
   Vis(N("H", i), v); Vis(N("T", i), v); Vis(N("C", i), v);
   for(int k = 0; k < 7; k++) Vis(BN(i, codes[k]), v);
}

void PosTodos() { for(int i = 0; i < NP; i++) PosPainel(i); ChartRedraw(); }

bool AplicarProps(const int i)
{
   long cid = ObjectGetInteger(0, N("C", i), OBJPROP_CHART_ID);
   if(cid <= 0) return false;
   color bg = g_p[i].bg;
   int lum = (bg & 0xFF) + ((bg >> 8) & 0xFF) + ((bg >> 16) & 0xFF);
   color fg = (lum > 380) ? clrBlack : C'200,208,220';
   ChartSetInteger(cid, CHART_MODE, CHART_CANDLES);
   ChartSetInteger(cid, CHART_COLOR_BACKGROUND, bg);
   ChartSetInteger(cid, CHART_COLOR_FOREGROUND, fg);
   ChartSetInteger(cid, CHART_COLOR_CANDLE_BULL, InpCorAlta);
   ChartSetInteger(cid, CHART_COLOR_CANDLE_BEAR, InpCorBaixa);
   ChartSetInteger(cid, CHART_COLOR_CHART_UP, InpCorAlta);
   ChartSetInteger(cid, CHART_COLOR_CHART_DOWN, InpCorBaixa);
   ChartSetInteger(cid, CHART_COLOR_GRID, (lum > 380) ? C'220,220,220' : C'30,38,50');
   ChartSetInteger(cid, CHART_SHOW_GRID, true);
   ChartSetInteger(cid, CHART_SHOW_OHLC, false);
   ChartSetInteger(cid, CHART_SHOW_ASK_LINE, false);
   ChartSetInteger(cid, CHART_AUTOSCROLL, true);
   ChartSetInteger(cid, CHART_SHIFT, true);
   g_p[i].okProps = true;
   return true;
}

void CicloBG(const int i)
{
   int idx = -1;
   for(int k = 0; k < 6; k++) if(g_bgPre[k] == g_p[i].bg) { idx = k; break; }
   g_p[i].bg = g_bgPre[(idx + 1) % 6];
   AplicarProps(i);
}

string GVKey(const bool tmp, const int i, const string f) { return StringFormat("MLG%s_%s_%d_%s", tmp ? "T" : "S", _Symbol, i, f); }

void SalvarLayout(const bool tmp)
{
   for(int i = 0; i < NP; i++)
   {
      GlobalVariableSet(GVKey(tmp, i, "v"), g_p[i].vis ? 1 : 0);
      GlobalVariableSet(GVKey(tmp, i, "tf"), (double)g_p[i].tf);
      GlobalVariableSet(GVKey(tmp, i, "x"), g_p[i].x);
      GlobalVariableSet(GVKey(tmp, i, "y"), g_p[i].y);
      GlobalVariableSet(GVKey(tmp, i, "w"), g_p[i].w);
      GlobalVariableSet(GVKey(tmp, i, "h"), g_p[i].h);
      GlobalVariableSet(GVKey(tmp, i, "bg"), (double)g_p[i].bg);
      GlobalVariableSet(GVKey(tmp, i, "sc"), g_p[i].scale);
   }
}

bool CarregarLayout(const bool tmp)
{
   if(!GlobalVariableCheck(GVKey(tmp, 0, "x"))) return false;
   for(int i = 0; i < NP; i++)
   {
      g_p[i].vis   = GlobalVariableGet(GVKey(tmp, i, "v")) > 0.5;
      g_p[i].tf    = (ENUM_TIMEFRAMES)(int)GlobalVariableGet(GVKey(tmp, i, "tf"));
      g_p[i].x     = (int)GlobalVariableGet(GVKey(tmp, i, "x"));
      g_p[i].y     = (int)GlobalVariableGet(GVKey(tmp, i, "y"));
      g_p[i].w     = (int)GlobalVariableGet(GVKey(tmp, i, "w"));
      g_p[i].h     = (int)GlobalVariableGet(GVKey(tmp, i, "h"));
      g_p[i].bg    = (color)(long)GlobalVariableGet(GVKey(tmp, i, "bg"));
      g_p[i].scale = (int)GlobalVariableGet(GVKey(tmp, i, "sc"));
      g_p[i].okProps = false;
   }
   return true;
}

void ResetPaineis()
{
   for(int i = 0; i < NP; i++) ApplyInput(i);
   g_layout = InpLayout;
   AplicarLayout(g_layout);
   for(int i = 0; i < NP; i++)
   {
      ObjectSetInteger(0, N("C", i), OBJPROP_PERIOD, g_p[i].tf);
      ObjectSetInteger(0, N("C", i), OBJPROP_CHART_SCALE, g_p[i].scale);
   }
   PosTodos();
}

//====================================================================
//  BARRA DE BOTOES
//====================================================================
void AddTB(const string code, const string txt, const int w, int &x, int &y, const int cw)
{
   if(x + w > cw - 6 && x > InpBarraX) { x = InpBarraX; y += 20; }
   string n = PFX + "TB_" + code;
   MkBtn(n, txt, w, C'35,39,46', 8);
   SetP(n, x, y);
   g_tbCodes[g_tbN++] = code;
   x += w + 2;
}

void CriarBarra()
{
   int cw = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   if(cw < 400) cw = 1200;
   int x = InpBarraX, y = InpBarraY; g_tbN = 0;
   AddTB("P1", "P1", 30, x, y, cw); AddTB("P2", "P2", 30, x, y, cw); AddTB("P3", "P3", 30, x, y, cw);
   AddTB("P4", "P4", 30, x, y, cw); AddTB("P5", "P5", 30, x, y, cw);
   AddTB("LA", "LAYOUT", 62, x, y, cw); AddTB("RE", "RESET", 52, x, y, cw); AddTB("SV", "SALVAR", 58, x, y, cw);
   AddTB("HD", "OCULTAR", 64, x, y, cw); AddTB("LK", "TRAVA", 52, x, y, cw);
   AddTB("AU", "AUTO", 52, x, y, cw); AddTB("HF", "HFT", 96, x, y, cw); AddTB("ZN", "ZONAS", 56, x, y, cw);
   AddTB("BY", "BUY", 42, x, y, cw); AddTB("SE", "SELL", 42, x, y, cw);
   AddTB("CP", "CANC PEND", 74, x, y, cw); AddTB("FT", "FECHA TUDO", 84, x, y, cw);
}

void AtualizaBarra()
{
   color on = C'25,115,60', off = C'65,70,78';
   for(int i = 0; i < NP; i++)
      SetBtn(PFX + "TB_P" + IntegerToString(i + 1), "P" + IntegerToString(i + 1), g_p[i].vis ? on : off);
   string ln = (g_layout == LAY_PIP) ? "ENCAIXADO" : (g_layout == LAY_TILE ? "LADO A LADO" : "INPUTS");
   SetBtn(PFX + "TB_LA", ln, C'0,105,180');
   SetBtn(PFX + "TB_RE", "RESET", C'130,60,160');
   SetBtn(PFX + "TB_SV", "SALVAR", C'160,90,0');
   SetBtn(PFX + "TB_HD", g_show ? "OCULTAR" : "MOSTRAR", g_show ? on : off);
   SetBtn(PFX + "TB_LK", g_lock ? "TRAVADO" : "TRAVA", g_lock ? C'170,40,40' : off);
   SetBtn(PFX + "TB_AU", g_auto ? "AUTO ON" : "AUTO OFF", g_auto ? on : C'170,40,40');
   string hf = (g_hft == HFT_UNICA) ? "HFT: UNICA" : (g_hft == HFT_ESCADA ? "HFT: ESCADA" : "HFT: RAJADA");
   SetBtn(PFX + "TB_HF", hf, C'180,120,20');
   SetBtn(PFX + "TB_ZN", g_zonasOn ? "ZONAS ON" : "ZONAS OFF", g_zonasOn ? on : off);
   SetBtn(PFX + "TB_BY", "BUY", C'22,120,60');
   SetBtn(PFX + "TB_SE", "SELL", C'170,40,40');
   SetBtn(PFX + "TB_CP", "CANC PEND", C'120,90,20');
   SetBtn(PFX + "TB_FT", "FECHA TUDO", C'150,40,40');
}

//====================================================================
//  STATUS NO GRAFICO
//====================================================================
void CriarStatus()
{
   for(int j = 0; j < 7; j++)
   {
      string n = N("S", j);
      ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_LOWER);
      ObjectSetInteger(0, n, OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
      ObjectSetInteger(0, n, OBJPROP_XDISTANCE, 10);
      ObjectSetInteger(0, n, OBJPROP_YDISTANCE, 24 + (6 - j) * 15);
      ObjectSetString(0, n, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, n, OBJPROP_BACK, false);
   }
}

int ContaPos()
{
   int c = 0;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic) c++;
   }
   return c;
}
int ContaPend()
{
   int c = 0;
   for(int i = 0; i < OrdersTotal(); i++)
   {
      ulong tk = OrderGetTicket(i);
      if(tk > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && (ulong)OrderGetInteger(ORDER_MAGIC) == InpMagic) c++;
   }
   return c;
}
double LucroAberto()
{
   double t = 0;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic)
         t += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
   return t;
}

void AtualizaStatus()
{
   string hf = (g_hft == HFT_UNICA) ? "UNICA" : (g_hft == HFT_ESCADA ? "ESCADA" : "RAJADA");
   string z = g_e.zok ? StringFormat("zona %s %s..%s alvo %s", g_e.zdir > 0 ? "DEMANDA" : "OFERTA",
              DoubleToString(g_e.zBot, _Digits), DoubleToString(g_e.zTop, _Digits), DoubleToString(g_e.target, _Digits)) : "sem zona fresca";
   double res = AccountInfoDouble(ACCOUNT_BALANCE) - g_saldo0 + LucroAberto();
   string l[7];
   l[0] = "MATRIOSHKA LEGO | HFT " + hf + " | risco $" + DoubleToString(InpRiscoUSD, 2);
   l[1] = StringFormat("%s tendencia: %s | %s", TFN(InpTFEntrada), TS(g_e.trend), z);
   l[2] = StringFormat("%s direcao: %s%s", TFN(InpTFDirecao), TS(g_h.trend), InpUsarHTF ? "" : " (filtro OFF)");
   l[3] = "STATUS: " + g_st;
   l[4] = StringFormat("RR %.2f (min %.1f) | Pos %d | Pend %d | Cesta $%.2f", g_rr, InpRRmin, ContaPos(), ContaPend(), LucroAberto());
   l[5] = StringFormat("Dia $%.2f | Spread %.0f pts | ATR %.0f pts | micro %ds n=%d", res, (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / _Point, g_atr / _Point, InpSeg, g_n10);
   l[6] = LicOk() ? StringFormat("%s | licenca ate %s", "Fabiano Correia Pires Monteiro", TimeToString(InpValidade, TIME_DATE)) : "LICENCA EXPIRADA";
   color cs[7] = {clrGold, clrAqua, clrAqua, clrYellow, clrWhite, clrSilver, LicOk() ? clrGray : clrRed};
   for(int j = 0; j < 7; j++)
   {
      ObjectSetString(0, N("S", j), OBJPROP_TEXT, l[j]);
      ObjectSetInteger(0, N("S", j), OBJPROP_COLOR, cs[j]);
   }
}

//====================================================================
//  ESTRUTURA (REGRA DO FELIPE: fundo so e valido se rompe o topo anterior)
//====================================================================
double HH(const MqlRates &r[], const int a, const int b) { double v = -DBL_MAX; for(int i = a; i <= b; i++) if(r[i].high > v) v = r[i].high; return v; }
double LL(const MqlRates &r[], const int a, const int b) { double v = DBL_MAX;  for(int i = a; i <= b; i++) if(r[i].low  < v) v = r[i].low;  return v; }
int HHi(const MqlRates &r[], const int a, const int b) { int k = a; for(int i = a; i <= b; i++) if(r[i].high >= r[k].high) k = i; return k; }
int LLi(const MqlRates &r[], const int a, const int b) { int k = a; for(int i = a; i <= b; i++) if(r[i].low  <= r[k].low)  k = i; return k; }

bool Estrutura(const ENUM_TIMEFRAMES tf, Estr &e)
{
   e.trend = 0; e.vLow = 0; e.vHigh = 0; e.zok = false; e.zdir = 0; e.target = 0; e.zTop = 0; e.zBot = 0; e.zT = 0; e.zIdade = 0;
   int fr = (int)MathMax(2, InpFractal);
   MqlRates r[]; ArraySetAsSeries(r, false);
   int Nb = CopyRates(_Symbol, tf, 1, (int)MathMax(100, InpLookback), r);
   if(Nb < fr * 4 + 20) return false;

   double sb = 0; for(int i = 0; i < Nb; i++) sb += MathAbs(r[i].close - r[i].open);
   double avgB = sb / Nb;

   double lastPH = 0, lastPL = 0; int phI = 0, plI = 0;
   int trend = 0; double vLow = 0, vHigh = 0;
   int zB = -1, zD = 0, zK = -1;

   for(int k = 2 * fr; k < Nb; k++)
   {
      int p = k - fr; bool ph = true, pl = true;
      for(int o = 1; o <= fr; o++)
      {
         if(r[p].high <= r[p - o].high || r[p].high < r[p + o].high) ph = false;
         if(r[p].low  >= r[p - o].low  || r[p].low  > r[p + o].low)  pl = false;
      }
      if(ph) { lastPH = r[p].high; phI = p; }
      if(pl) { lastPL = r[p].low;  plI = p; }
      double c = r[k].close;

      // virada: so vira quando rompe o fundo/topo VALIDO
      if(trend == 1 && vLow > 0 && c < vLow)
      { trend = -1; vHigh = HH(r, phI, k); vLow = 0; lastPL = r[k].low; plI = k; lastPH = 0; zB = -1; zD = 0; continue; }
      if(trend == -1 && vHigh > 0 && c > vHigh)
      { trend = 1; vLow = LL(r, plI, k); vHigh = 0; lastPH = r[k].high; phI = k; lastPL = 0; zB = -1; zD = 0; continue; }

      if(lastPH > 0 && c > lastPH && trend >= 0)
      {
         trend = 1; int li = LLi(r, phI, k); vLow = r[li].low; vHigh = 0;
         int b = li;
         for(int j = li; j <= k; j++)
         {
            double body = r[j].close - r[j].open;
            if(body > 0 && body >= avgB * InpBodyMult) { b = (j > li) ? j - 1 : li; break; }
         }
         zB = b; zD = 1; zK = k; lastPH = 0;
      }
      else if(lastPL > 0 && c < lastPL && trend <= 0)
      {
         trend = -1; int hi = HHi(r, plI, k); vHigh = r[hi].high; vLow = 0;
         int b = hi;
         for(int j = hi; j <= k; j++)
         {
            double body = r[j].open - r[j].close;
            if(body > 0 && body >= avgB * InpBodyMult) { b = (j > hi) ? j - 1 : hi; break; }
         }
         zB = b; zD = -1; zK = k; lastPL = 0;
      }
   }

   e.trend = trend; e.vLow = vLow; e.vHigh = vHigh;
   if(zB >= 0 && zD == trend)
   {
      double zt = r[zB].high, zb = r[zB].low; bool ok = (zt > zb);
      for(int j = zK + 1; j < Nb && ok; j++)
      {
         if(zD > 0 && r[j].close < zb) ok = false;
         if(zD < 0 && r[j].close > zt) ok = false;
      }
      if(ok)
      {
         e.zTop = zt; e.zBot = zb; e.zdir = zD; e.zT = r[zB].time; e.zIdade = Nb - 1 - zB;
         e.target = (zD > 0) ? HH(r, zB, Nb - 1) : LL(r, zB, Nb - 1);
         e.zok = (zD > 0) ? (e.target > zt) : (e.target < zb);
      }
   }
   return true;
}

void Recalcula()
{
   Estrutura(InpTFEntrada, g_e);
   if(InpUsarHTF) Estrutura(InpTFDirecao, g_h); else g_h.trend = 0;
   double a[]; ArraySetAsSeries(a, true);
   if(g_hAtr != INVALID_HANDLE && CopyBuffer(g_hAtr, 0, 1, 1, a) == 1) g_atr = a[0];
   DesenhaZona();
}

void DesenhaZona()
{
   string nz = PFX + "ZN", nt = PFX + "ZT", ns = PFX + "ZS";
   if(!g_zonasOn || !g_e.zok) { ObjectDelete(0, nz); ObjectDelete(0, nt); ObjectDelete(0, ns); return; }
   datetime t2 = TimeCurrent() + PeriodSeconds(InpTFEntrada) * 20;
   color cz = (g_e.zdir > 0) ? C'20,90,180' : C'180,40,40';
   if(ObjectFind(0, nz) < 0) ObjectCreate(0, nz, OBJ_RECTANGLE, 0, g_e.zT, g_e.zTop, t2, g_e.zBot);
   ObjectSetInteger(0, nz, OBJPROP_TIME, 0, g_e.zT); ObjectSetDouble(0, nz, OBJPROP_PRICE, 0, g_e.zTop);
   ObjectSetInteger(0, nz, OBJPROP_TIME, 1, t2);     ObjectSetDouble(0, nz, OBJPROP_PRICE, 1, g_e.zBot);
   ObjectSetInteger(0, nz, OBJPROP_COLOR, cz); ObjectSetInteger(0, nz, OBJPROP_FILL, true); ObjectSetInteger(0, nz, OBJPROP_BACK, true);
   ObjectSetInteger(0, nz, OBJPROP_SELECTABLE, false);
   if(ObjectFind(0, nt) < 0) ObjectCreate(0, nt, OBJ_HLINE, 0, 0, g_e.target);
   ObjectSetDouble(0, nt, OBJPROP_PRICE, g_e.target);
   ObjectSetInteger(0, nt, OBJPROP_COLOR, clrLimeGreen); ObjectSetInteger(0, nt, OBJPROP_STYLE, STYLE_DOT); ObjectSetInteger(0, nt, OBJPROP_SELECTABLE, false);
   double sl = (g_e.zdir > 0) ? g_e.zBot - g_atr * InpFolgaATR : g_e.zTop + g_atr * InpFolgaATR;
   if(ObjectFind(0, ns) < 0) ObjectCreate(0, ns, OBJ_HLINE, 0, 0, sl);
   ObjectSetDouble(0, ns, OBJPROP_PRICE, sl);
   ObjectSetInteger(0, ns, OBJPROP_COLOR, clrTomato); ObjectSetInteger(0, ns, OBJPROP_STYLE, STYLE_DOT); ObjectSetInteger(0, ns, OBJPROP_SELECTABLE, false);
}

long ZonaId() { return (long)g_e.zT * 10 + (g_e.zdir > 0 ? 1 : 2); }

//====================================================================
//  MICRO-CANDLES DE 10s (montados tick a tick, sem custo de CopyTicks)
//====================================================================
void Atualiza10s()
{
   MqlTick t;
   if(!SymbolInfoTick(_Symbol, t)) return;
   double p = (t.bid > 0) ? t.bid : t.last;
   if(p <= 0) return;
   long sec = (long)MathMax(2, InpSeg);
   long bk = ((long)t.time / sec) * sec;
   if(g_cur.t == 0) { g_cur.t = bk; g_cur.o = g_cur.h = g_cur.l = g_cur.c = p; return; }
   if(bk != g_cur.t)
   {
      if(g_n10 >= 40) { for(int k = 0; k < 39; k++) g_hist[k] = g_hist[k + 1]; g_n10 = 39; }
      g_hist[g_n10++] = g_cur;
      g_cur.t = bk; g_cur.o = g_cur.h = g_cur.l = g_cur.c = p;
   }
   else { if(p > g_cur.h) g_cur.h = p; if(p < g_cur.l) g_cur.l = p; g_cur.c = p; }
}

bool Gatilho10s(const int dir)
{
   int n = (int)MathMax(1, InpGatilhoN10s);
   if(g_n10 < n) return false;
   for(int j = 0; j < n; j++)
   {
      int k = g_n10 - 1 - j;
      if((g_hist[k].c - g_hist[k].o) * dir <= 0) return false;
   }
   if(g_cur.t > 0 && (g_cur.c - g_cur.o) * dir < 0) return false;
   return true;
}

//====================================================================
//  EXECUCAO
//====================================================================
double LotRisco(const double risk, const double dist)
{
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0 || ts <= 0 || dist <= 0) return 0;
   double perLot = dist / ts * tv;
   if(perLot <= 0) return 0;
   double lot = risk / perLot;
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(st <= 0) st = 0.01;
   lot = MathFloor(lot / st + 1e-9) * st;
   if(lot < mn) { if(InpAceitaLoteMin) lot = mn; else return 0; }
   return NormalizeDouble(MathMin(mx, lot), 8);
}

int Disparar(const int dir, double sl, double tp, const double &lv[], const int n, const bool pend, const long zid)
{
   int ok = 0;
   double riskEach = InpRiscoUSD / (double)MathMax(1, n);
   double stl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);
   string cmt = "MLG " + IntegerToString((int)(zid % 100000));
   for(int j = 0; j < n; j++)
   {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double px = lv[j];
      bool market = !pend || (dir > 0 ? px >= ask - stl : px <= bid + stl);
      double entry = market ? (dir > 0 ? ask : bid) : px;
      double s2 = NormalizeDouble(sl, _Digits), t2 = NormalizeDouble(tp, _Digits);
      if(MathAbs(entry - s2) < stl + _Point) s2 = NormalizeDouble(dir > 0 ? entry - stl - _Point : entry + stl + _Point, _Digits);
      double lot = LotRisco(riskEach, MathAbs(entry - s2));
      if(lot <= 0) { g_st = StringFormat("RISCO $%.2f/entrada < LOTE MINIMO (reduza N ou suba o risco)", riskEach); continue; }
      double m = 0;
      if(!OrderCalcMargin(dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, lot, entry, m)) continue;
      if(AccountInfoDouble(ACCOUNT_MARGIN_FREE) - m < InpMargemMinUSD) { g_st = "SEM MARGEM"; break; }
      bool r;
      if(market) r = (dir > 0) ? trade.Buy(lot, _Symbol, 0, s2, t2, cmt) : trade.Sell(lot, _Symbol, 0, s2, t2, cmt);
      else       r = (dir > 0) ? trade.BuyLimit(lot, px, _Symbol, s2, t2, ORDER_TIME_GTC, 0, cmt)
                               : trade.SellLimit(lot, px, _Symbol, s2, t2, ORDER_TIME_GTC, 0, cmt);
      if(r) ok++; else g_st = "FALHA " + IntegerToString(trade.ResultRetcode()) + " " + trade.ResultRetcodeDescription();
   }
   return ok;
}

void CancelaPend()
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && (ulong)OrderGetInteger(ORDER_MAGIC) == InpMagic) trade.OrderDelete(tk);
   }
   g_pendZ = 0;
}

void FechaTudo()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic) trade.PositionClose(tk);
   }
}

void ValidaPend()
{
   if(g_pendZ == 0) return;
   bool bom = g_e.zok && ZonaId() == g_pendZ && g_e.trend == g_e.zdir && (!InpUsarHTF || g_h.trend == g_e.zdir);
   if(!bom) { CancelaPend(); g_st = "PENDENTES CANCELADAS (zona/tendencia mudou)"; }
}

void Operar()
{
   ValidaPend();
   if(!g_auto)        { g_st = "AUTO DESLIGADO"; return; }
   if(!LicOk())       { g_st = "LICENCA EXPIRADA"; return; }
   if(g_bloq)         { g_st = g_bmot; return; }
   if(!g_e.zok)       { g_st = "SEM ZONA FRESCA NO " + TFN(InpTFEntrada); return; }
   int dir = g_e.zdir;
   if(g_e.trend != dir) { g_st = "ZONA CONTRA A TENDENCIA"; return; }
   if(InpUsarHTF && g_h.trend != dir) { g_st = "BLOQUEADO: " + TFN(InpTFDirecao) + " CONTRA"; return; }
   if(g_e.zIdade > InpZonaIdadeMax) { g_st = "ZONA VELHA"; return; }
   long zid = ZonaId();
   if(zid == g_usada) { g_st = "ZONA JA OPERADA"; return; }
   if(ContaPos() >= InpMaxPos) { g_st = "MAX POSICOES"; return; }
   if(InpExigirSync && !Sinc()) { g_st = "SEM SINCRONIA"; return; }

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), spr = ask - bid;
   double zt = g_e.zTop, zb = g_e.zBot, tp = g_e.target;
   double folga = g_atr * InpFolgaATR;
   double sl = (dir > 0) ? zb - folga : zt + folga;
   double lv[]; int n = 1; double entry = 0;
   double px = (dir > 0) ? ask : bid;

   if(g_hft == HFT_RAJADA)
   {
      bool dentro = (dir > 0) ? (px <= zt && px >= zb) : (px >= zb && px <= zt);
      if(!dentro) { g_st = StringFormat("AGUARDANDO PRECO NA ZONA (%s)", DoubleToString(px, _Digits)); return; }
      if(!Gatilho10s(dir)) { g_st = "NA ZONA - ESPERANDO GATILHO " + IntegerToString(InpSeg) + "s"; return; }
      n = (int)MathMax(1, InpRajadaN); ArrayResize(lv, n);
      for(int j = 0; j < n; j++) lv[j] = px;
      entry = px;
   }
   else
   {
      n = (g_hft == HFT_ESCADA) ? (int)MathMax(2, InpEscadaN) : 1; ArrayResize(lv, n);
      if(dir > 0 && px < zb) { g_st = "PRECO ABAIXO DA ZONA"; return; }
      if(dir < 0 && px > zt) { g_st = "PRECO ACIMA DA ZONA"; return; }
      for(int j = 0; j < n; j++)
      {
         double f = (n == 1) ? 0.0 : (double)j / (double)n;
         lv[j] = (dir > 0) ? zt - (zt - zb) * f : zb + (zt - zb) * f;
         entry += lv[j];
      }
      entry /= n;
   }

   double dS = MathAbs(entry - sl), dA = (dir > 0) ? tp - entry : entry - tp;
   if(dS <= 0 || dA <= 0) { g_st = "ALVO/STOP INVALIDO"; return; }
   g_rr = dA / dS;
   if(g_rr < InpRRmin) { g_st = StringFormat("RR %.2f < %.1f (nao entra)", g_rr, InpRRmin); return; }
   if(spr / dS * 100.0 > InpMaxSpreadPctSL) { g_st = "SPREAD ALTO vs STOP"; return; }

   int ok = Disparar(dir, sl, tp, lv, n, g_hft != HFT_RAJADA, zid);
   if(ok > 0)
   {
      g_usada = zid;
      if(g_hft != HFT_RAJADA) g_pendZ = zid;
      g_st = StringFormat("%s x%d | RR %.2f | SL %s TP %s", dir > 0 ? "COMPRA" : "VENDA", ok, g_rr, DoubleToString(sl, _Digits), DoubleToString(tp, _Digits));
   }
}

void Manual(const int dir)
{
   if(g_atr <= 0) return;
   double px = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double d = g_atr * InpManualSLATR;
   double sl = (dir > 0) ? px - d : px + d, tp = (dir > 0) ? px + d * InpManualRR : px - d * InpManualRR;
   int n = (int)MathMax(1, InpRajadaN); double lv[]; ArrayResize(lv, n);
   for(int j = 0; j < n; j++) lv[j] = px;
   int ok = Disparar(dir, sl, tp, lv, n, false, 0);
   g_st = StringFormat("MANUAL %s x%d", dir > 0 ? "BUY" : "SELL", ok);
}

//====================================================================
//  GESTAO
//====================================================================
void Gerir()
{
   double lucro = 0; int cnt = 0;
   double stl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double spr = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      lucro += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP); cnt++;
      double entry = PositionGetDouble(POSITION_PRICE_OPEN), cur = PositionGetDouble(POSITION_PRICE_CURRENT);
      double sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double total = MathAbs(tp - entry);
      if(tp <= 0 || total <= 0) continue;
      double prog = (isb ? cur - entry : entry - cur) / total;
      double nsl = sl;
      if(InpUsarBE && prog >= InpBEPct / 100.0)
      {
         double be = isb ? entry + spr * 2.0 : entry - spr * 2.0;
         if(isb ? be > nsl : (nsl == 0 || be < nsl)) nsl = be;
      }
      if(InpUsarTrail && prog >= InpTrailPct / 100.0)
      {
         double tr = isb ? cur - total * InpTrailDistPct / 100.0 : cur + total * InpTrailDistPct / 100.0;
         if(isb ? tr > nsl : (nsl == 0 || tr < nsl)) nsl = tr;
      }
      nsl = NormalizeDouble(nsl, _Digits);
      bool melhora = (nsl != sl) && (isb ? nsl > sl : (sl == 0 || nsl < sl));
      bool distOk = isb ? (cur - nsl) > stl : (nsl - cur) > stl;
      if(melhora && distOk) trade.PositionModify(tk, nsl, tp);
   }
   if(cnt == 0) { g_pico = 0; g_meta = false; return; }
   if(lucro > g_pico) g_pico = lucro;
   if(InpMetaCestaUSD > 0 && lucro >= InpMetaCestaUSD) g_meta = true;
   if(g_meta && lucro < g_pico - InpRecuoUSD)
   {
      FechaTudo(); CancelaPend(); g_meta = false; g_pico = 0;
      g_st = StringFormat("CESTA FECHADA $%.2f", lucro);
   }
}

void Diario()
{
   MqlDateTime d; TimeToStruct(TimeCurrent(), d);
   if(d.day_of_year != g_dia) { g_dia = d.day_of_year; g_saldo0 = AccountInfoDouble(ACCOUNT_BALANCE); g_bloq = false; g_bmot = ""; }
   double res = AccountInfoDouble(ACCOUNT_BALANCE) - g_saldo0 + LucroAberto();
   if(!g_bloq && InpPerdaDiaUSD > 0 && res <= -InpPerdaDiaUSD) { g_bloq = true; g_bmot = "STOP DIARIO ATINGIDO"; FechaTudo(); CancelaPend(); }
   else if(!g_bloq && InpMetaDiaUSD > 0 && res >= InpMetaDiaUSD) { g_bloq = true; g_bmot = "META DIARIA BATIDA"; CancelaPend(); }
}

//====================================================================
//  EVENTOS
//====================================================================
void BotaoPainel(const string code, const int i)
{
   if(i < 0 || i >= NP) return;
   if(code == "CL") { g_p[i].vis = false; PosPainel(i); }
   else if(code == "BG") CicloBG(i);
   else if(code == "ZP") { g_p[i].scale = (int)MathMin(5, g_p[i].scale + 1); ObjectSetInteger(0, N("C", i), OBJPROP_CHART_SCALE, g_p[i].scale); }
   else if(code == "ZM") { g_p[i].scale = (int)MathMax(0, g_p[i].scale - 1); ObjectSetInteger(0, N("C", i), OBJPROP_CHART_SCALE, g_p[i].scale); }
   else if(code == "TP" || code == "TM")
   {
      int k = TfIdx(g_p[i].tf) + (code == "TP" ? 1 : -1);
      k = (int)MathMax(0, MathMin(7, k));
      g_p[i].tf = g_tfs[k];
      ObjectSetInteger(0, N("C", i), OBJPROP_PERIOD, g_p[i].tf);
      g_p[i].okProps = false;
      PosPainel(i);
   }
}

void BotaoBarra(const string code)
{
   if(StringLen(code) == 2 && StringGetCharacter(code, 0) == 'P')
   {
      int k = (int)StringToInteger(StringSubstr(code, 1)) - 1;
      if(k >= 0 && k < NP) { g_p[k].vis = !g_p[k].vis; PosPainel(k); }
   }
   else if(code == "LA") { g_layout = (ENUM_LAYOUT)(((int)g_layout + 1) % 3); AplicarLayout(g_layout); PosTodos(); }
   else if(code == "RE") ResetPaineis();
   else if(code == "SV") { SalvarLayout(false); g_st = "LAYOUT SALVO"; }
   else if(code == "HD") { g_show = !g_show; PosTodos(); }
   else if(code == "LK") g_lock = !g_lock;
   else if(code == "AU") { g_auto = !g_auto; }
   else if(code == "HF") { g_hft = (ENUM_HFT)(((int)g_hft + 1) % 3); CancelaPend(); g_usada = 0; }
   else if(code == "ZN") { g_zonasOn = !g_zonasOn; DesenhaZona(); }
   else if(code == "BY") Manual(1);
   else if(code == "SE") Manual(-1);
   else if(code == "CP") CancelaPend();
   else if(code == "FT") { FechaTudo(); CancelaPend(); }
   AtualizaBarra();
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_OBJECT_CLICK)
   {
      if(StringFind(sparam, PFX) != 0) return;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      int L = StringLen(PFX);
      if(StringSubstr(sparam, L, 3) == "TB_") BotaoBarra(StringSubstr(sparam, L + 3));
      else if(StringSubstr(sparam, L, 1) == "B")
         BotaoPainel(StringSubstr(sparam, L + 1, 2), (int)StringToInteger(StringSubstr(sparam, L + 4)));
      ChartRedraw();
      return;
   }
   if(id != CHARTEVENT_MOUSE_MOVE) return;

   int mx = (int)lparam, my = (int)dparam;
   bool down = (((uint)StringToInteger(sparam)) & 1) == 1;

   if(down && !g_btnPrev && g_drag < 0 && !g_lock && g_show)
   {
      for(int i = NP - 1; i >= 0; i--)
      {
         if(!g_p[i].vis) continue;
         int hx = g_p[i].x, hy = g_p[i].y;
         if(my < hy || my >= hy + HDR) continue;
         int rx = hx + g_p[i].w - 2 * (BW + 2);
         int titW = g_p[i].w - 7 * (BW + 2);
         if(mx >= rx && mx < rx + BW)
         { g_drag = i; g_dragMode = 2; g_dx = mx - (g_p[i].x + g_p[i].w); g_dy = my - (g_p[i].y + HDR + g_p[i].h); break; }
         if(mx >= hx && mx < hx + titW)
         { g_drag = i; g_dragMode = 1; g_dx = mx - hx; g_dy = my - hy; break; }
      }
      if(g_drag >= 0) ChartSetInteger(0, CHART_MOUSE_SCROLL, false);
   }
   else if(down && g_drag >= 0)
   {
      int i = g_drag;
      if(g_dragMode == 1) { g_p[i].x = mx - g_dx; g_p[i].y = my - g_dy; }
      else { g_p[i].w = mx - g_dx - g_p[i].x; g_p[i].h = my - g_dy - (g_p[i].y + HDR); }
      PosPainel(i);
      ChartRedraw();
   }
   else if(!down && g_drag >= 0)
   {
      g_drag = -1;
      ChartSetInteger(0, CHART_MOUSE_SCROLL, true);
   }
   g_btnPrev = down;
}

//====================================================================
//  CICLO DE VIDA
//====================================================================
int OnInit()
{
   if(InpConta > 0 && AccountInfoInteger(ACCOUNT_LOGIN) != InpConta) { Alert("MATRIOSHKA LEGO: conta nao autorizada"); return INIT_FAILED; }
   trade.SetExpertMagicNumber(InpMagic);
   g_auto = InpAuto; g_hft = InpHFT; g_layout = InpLayout;
   ZeroMemory(g_cur); ZeroMemory(g_e); ZeroMemory(g_h);

   for(int i = 0; i < NP; i++) ApplyInput(i);
   AplicarLayout(g_layout);
   int why = UninitializeReason();
   bool carregou = false;
   if(why == REASON_CHARTCHANGE) carregou = CarregarLayout(true);
   if(!carregou && InpLembrarLayout) carregou = CarregarLayout(false);

   g_hAtr = iATR(_Symbol, InpTFEntrada, 14);
   ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, true);
   if(InpFundoPrincipal) ChartSetInteger(0, CHART_COLOR_BACKGROUND, InpCorFundoPrinc);

   for(int i = 0; i < NP; i++) { CriarPainel(i); }
   CriarBarra();
   CriarStatus();
   PosTodos();
   AtualizaBarra();

   MqlDateTime d; TimeToStruct(TimeCurrent(), d); g_dia = d.day_of_year; g_saldo0 = AccountInfoDouble(ACCOUNT_BALANCE);
   Recalcula();
   g_barE = iTime(_Symbol, InpTFEntrada, 0);
   g_barH = iTime(_Symbol, InpTFDirecao, 0);
   EventSetMillisecondTimer(500);
   g_st = "PRONTO";
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   SalvarLayout(true);
   ChartSetInteger(0, CHART_MOUSE_SCROLL, true);
   if(g_hAtr != INVALID_HANDLE) IndicatorRelease(g_hAtr);
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
}

void OnTick()
{
   Atualiza10s();
   Diario();
   Gerir();
   datetime be = iTime(_Symbol, InpTFEntrada, 0), bh = iTime(_Symbol, InpTFDirecao, 0);
   if(be != g_barE || bh != g_barH) { g_barE = be; g_barH = bh; Recalcula(); }
   Operar();
}

void OnTimer()
{
   for(int i = 0; i < NP; i++) if(!g_p[i].okProps) AplicarProps(i);
   AtualizaStatus();
   AtualizaBarra();
   ChartRedraw();
}
//+------------------------------------------------------------------+