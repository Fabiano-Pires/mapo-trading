//+------------------------------------------------------------------+
//|                        Matrioshka_Cockpit_V25_Master_15DEZ26.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                  Matrioshka_Cockpit_V25_MASTER.mq5 |
//|   Layout 5 Quadrantes (Estilo BR16) + Motor SMC V22 + Escada USD |
//+------------------------------------------------------------------+
#property copyright "Fabiano Correia Pires Monteiro - V25 Master"
#property link      "https://www.mql5.com"
#property version   "25.00"
#property strict

#include <Canvas\Canvas.mqh>
#include <Trade\Trade.mqh>

#define NBTN_MAX 260
#define NPAN     5   // 0=A(Esq Sup), 1=B(Esq Inf), 2=Q5 Dir Sup(Botoes+Votacao), 3=Q6 Dir Inf(10s), 4=Barra Centro
#define NLOG     6

enum ENUM_MA_TIPO { MA_SMA = 0, MA_EMA = 1, MA_RMA = 2, MA_WMA = 3 };

//--- INPUTS ---------------------------------------------------------
input group "=== 0. IDENTIDADE E CONTA ==="
input ulong    InpMagic             = 20262500;
input long     InpContaPermitida    = 0;          // 0 = Qualquer conta
input datetime InpLicencaExpira     = D'2027.12.31 23:59';
input bool     InpLicencaAtiva      = false;      // false = Livre 24h

input group "=== 1. GESTAO DE RISCO & ESCADA PROPORCIONAL ($) ==="
input bool     InpAuto              = true;       // Iniciar Robo Automatico Ligado
input bool     InpModoHFTInicial    = false;      // false = NORMAL (SMC/Votacao) | true = HFT 10s
input double   InpLoteInicial       = 0.01;
input int      InpMaxPosicoes       = 6;
input int      InpRajadaNormal      = 1;          // Ordens por sinal no modo NORMAL
input int      InpRajadaHFT         = 3;          // Ordens por disparo/sinal no modo HFT
input bool     InpPermitirHedge     = true;       // Permite Compra e Venda simultaneas
input double   InpStopUSD           = 6.00;       // Stop Loss Inicial por Ordem ($)
input double   InpAlvoUSD           = 20.00;      // Take Profit por Ordem ($) (amplo p/ escada)
input bool     InpEscadaUSDAtiva    = true;       // Ativar Escada Proporcional em Dolares ($)
input bool     InpEscadaIndividual  = true;       // Mover SL real de cada ordem no grafico
input bool     InpEscadaCestaGlobal = true;       // Proteger tambem o lucro total da cesta
input double   InpPerdaMaxDiaUSD    = 30.00;      // Stop Global ($) (0 = Desliga)
input int      InpMaxSpreadPts      = 0;          // 0 = Ignora Spread
input int      InpSlippage          = 50;

input group "=== 2. SETUPS SMC / ICT (PLOTADOS NO GRAFICO CENTRAL) ==="
input ENUM_TIMEFRAMES InpTF_Macro   = PERIOD_H1;
input ENUM_TIMEFRAMES InpTF_Exec    = PERIOD_M5;
input double   InpFiboMin           = 50.0;
input double   InpFiboMax           = 61.8;
input int      InpVotosMinNormal    = 4;          // Minimo de votos (de 8) no modo NORMAL

input group "=== 3. LAYOUT, DISTANCIAS E ESCALA (EXATO SEU PEDIDO) ==="
input int      InpMargemEsqPx       = 40;         // Distancia da esquerda (X = 40)
input int      InpMargemTopoPx      = 25;         // Distancia do topo (Y = 25)
input int      InpMargemDirPx       = 78;         // Espaco livre a direita (Escala de Precos)
input int      InpMargemBasePx      = 22;         // Espaco livre embaixo (Escala de Datas)
input double   InpLarguraEsqPct     = 26.0;       // Largura dos Quadrantes das Bonecas (%)
input double   InpLarguraDirPct     = 29.0;       // Largura dos Quadrantes da Direita (%)
input double   InpAlturaDirSupPct   = 53.0;       // Altura Quadrante 5 (Dir Sup - Botoes/Votos)
input double   InpAlturaBarraCenPct = 36.0;       // Altura da Barra Central inferior (%)
input int      InpFonteBase         = 10;         // Tamanho inicial das fontes
input double   InpFatorConteudo     = 1.00;       // Escala inicial do conteudo

input group "=== 4. BONECAS RUSSAS (ESQUERDA) & MICRO 10S ==="
input ENUM_TIMEFRAMES InpA_TF       = PERIOD_M1;
input int      InpA_Qtd             = 5;
input ENUM_TIMEFRAMES InpB_TF       = PERIOD_M15;
input int      InpB_Qtd             = 5;
input int      InpSegundos10s       = 10;
input int      InpQtdCandles10s     = 45;
input bool     InpMA1_Ativa = true;  input ENUM_MA_TIPO InpMA1_Tipo = MA_EMA; input int InpMA1_Periodo = 9;  input color InpMA1_Cor = clrCyan;
input bool     InpMA2_Ativa = true;  input ENUM_MA_TIPO InpMA2_Tipo = MA_EMA; input int InpMA2_Periodo = 21; input color InpMA2_Cor = clrGold;
input bool     InpMA3_Ativa = true;  input ENUM_MA_TIPO InpMA3_Tipo = MA_RMA; input int InpMA3_Periodo = 50; input color InpMA3_Cor = clrMagenta;

//--- ESTRUTURAS -----------------------------------------------------
struct FractalCfg
  {
   ENUM_TIMEFRAMES tf, tfDef;
   int    qtd, offset, palette, opac, gap, fonte;
   bool   cheio, pavio, s10;
   bool   lay[3];
   double zoomY, panY;
  };

struct ZonaSMC
  {
   string   tipo;
   double   topo, fundo, alvo, stop;
   datetime inicio;
   bool     valida;
  };

struct Bar10 { datetime time; double open, high, low, close; long vol; };

CCanvas g_cv[NPAN];
CTrade  trade;
string  P = "MST25_" + IntegerToString(ChartID()) + "_";
bool    g_cvOk[NPAN];
int     g_px[NPAN], g_py[NPAN], g_pw[NPAN], g_ph[NPAN], g_btnBot[NPAN];
int     g_W = 0, g_H = 0;

// Layout dinamico
bool    g_TrocarLados   = false; // false = Bonecas Esq / Painel Dir | true = Inverte
double  g_PctEsq        = 26.0;
double  g_PctDir        = 29.0;
double  g_PctDirSup     = 53.0;
double  g_PctBarCen     = 36.0;
double  g_UserX[NPAN], g_UserY[NPAN], g_UserW[NPAN], g_UserH[NPAN];
bool    g_CustomDrag    = false;

int     g_FonteAtual    = 10;
double  g_EscalaCont    = 1.0;
int     g_BgIdx         = 0;     // 0=Azul Escuro, 1=Preto, 2=Claro (Dia), 3=Transparente
bool    g_Contorno      = true, g_Grade = true, g_ShowPanels = true;
bool    g_EscalaCentro  = true;
double  g_CenZoom       = 1.0, g_CenOff = 0.0; // Sobe/desce e zoom do grafico operacional central

// Modos e Automacao
bool    g_AutoTrade     = true;
bool    g_ModoHFT       = false; // false = NORMAL | true = HFT
bool    g_HedgeMode     = true;
bool    g_UseSweepFVG   = true, g_UseBreaker = true, g_UseFiboSR = true, g_UseMTF = true, g_Use10s = true, g_UseUT = true;
bool    g_TrailOn       = true;
double  g_Lote          = 0.01, g_AlvoUSD = 20.0;
int     g_RajNorm       = 1, g_RajHFT = 3;

int     g_MacroDir      = 0, g_Micro10sDir = 0, g_utPos = 0, g_bias = 0;
double  g_fC = 50, g_fV = 50, g_atrNow = 0;
double  g_PicoLucroUSD  = 0.0;
bool    g_MetaAtingida  = false;
string  g_StatusGeral   = "MONITORANDO";
string  g_SetupAtual    = "BUSCANDO SETUP...";
string  g_log[NLOG];

// Votacao
string  g_vNome[8]; int g_vVal[8]; string g_vSt[8];
int     g_vBuy = 0, g_vSell = 0;

// Zonas SMC e Bonecas
ZonaSMC g_Zonas[];
ENUM_TIMEFRAMES g_Base[9] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_M30, PERIOD_H1, PERIOD_H4, PERIOD_D1, PERIOD_W1, PERIOD_MN1};
FractalCfg g_F[2];
color g_palUp[3][4] = {{C'22,163,74',  C'16,120,55',  C'2,132,199',  C'14,165,233'},
                       {C'0,255,140',  C'0,200,255',  C'120,255,0',  C'0,255,255'},
                       {C'15,118,110', C'3,105,161',  C'29,78,216',  C'67,56,202'}};
color g_palDn[3][4] = {{C'220,38,38',  C'185,28,28',  C'217,119,6',  C'234,179,8'},
                       {C'255,0,110',  C'255,120,0',  C'255,0,255',  C'255,230,0'},
                       {C'185,28,28',  C'194,65,12',  C'162,28,175', C'190,18,60'}};

// Micro 10s
bool    g_10sHA = true, g_10sSetas = true, g_MaOn[3], g_MarcaRaj = true;
int     g_Qtd10s = 45, g10n = 0;
double  g10o[], g10h[], g10l[], g10c[], g10tr[], g10m1[], g10m2[], g10m3[];
bool    g10buy[], g10sell[]; int g10bd[];
double  g_10Zoom = 1.0;
ulong   g_last10 = 0, g_lastDraw = 0;
datetime g_lastBar = 0, g_lastTradeBar = 0;

// Botoes
string  g_bn[NBTN_MAX]; int g_bw[NBTN_MAX], g_bg[NBTN_MAX], g_bp[NBTN_MAX], g_nb = 0;
bool    g_GrpOn[4]; // 0=sempre, 1=MOD(Setups/Filtros), 2=PAR(Lote/Alvo/Raj), 3=ORD(Ordens Extra)

void Refresh();

//--- UTILITARIOS ----------------------------------------------------
double ClampVal(double v, double mn, double mx) { return MathMax(mn, MathMin(mx, v)); }
string TFName(const ENUM_TIMEFRAMES tf) { string s = EnumToString(tf); StringReplace(s, "PERIOD_", ""); return s; }
datetime AgoraChart() { datetime t = TimeCurrent(); return (t > 0) ? t : iTime(_Symbol, PERIOD_M1, 0); }
int BaseIdx(const ENUM_TIMEFRAMES tf) { for(int i = 0; i < 9; i++) if(g_Base[i] == tf) return i; return 1; }
ENUM_TIMEFRAMES NextBaseTF(const ENUM_TIMEFRAMES tf, const int dir) { return g_Base[MathMax(0, MathMin(8, BaseIdx(tf) + dir))]; }
ENUM_TIMEFRAMES LayerTF(const ENUM_TIMEFRAMES macro, const int k) { int s = BaseIdx(macro) - 1 - k; return (s < 0) ? PERIOD_CURRENT : g_Base[s]; }
bool LicencaOk() { return (!InpLicencaAtiva || TimeCurrent() < InpLicencaExpira); }

int PrecoY(double p, double pMax, double pMin, int topY, int botY)
  {
   if(pMax <= pMin) return (topY + botY) / 2;
   int y = topY + (int)MathRound(((pMax - p) / (pMax - pMin)) * (botY - topY));
   return MathMax(topY, MathMin(botY, y));
  }

string TempoRestante(ENUM_TIMEFRAMES tf)
  {
   datetime t0 = iTime(_Symbol, tf, 0);
   int rest = MathMax(0, (int)((t0 + PeriodSeconds(tf)) - AgoraChart()));
   int h = rest / 3600, m = (rest % 3600) / 60, s = rest % 60;
   return (h > 0) ? StringFormat("%02d:%02d:%02d", h, m, s) : StringFormat("%02d:%02d", m, s);
  }

void AddLog(const string s)
  {
   for(int i = NLOG - 1; i > 0; i--) g_log[i] = g_log[i - 1];
   g_log[0] = TimeToString(TimeCurrent(), TIME_SECONDS) + " " + s;
  }

double NormLot(double l)
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(st <= 0) st = 0.01;
   l = MathFloor(l / st + 1e-9) * st;
   return NormalizeDouble(MathMax(mn, MathMin(mx, l)), 2);
  }

double DistMoney(const double lot, const double usd)
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0.0) tv = 1.0;
   if(ts <= 0.0) ts = _Point;
   if(lot <= 0.0) return _Point * 150;
   return (usd / (lot * tv)) * ts;
  }

int ContarPosicoes(int tipo = -1)
  {
   int c = 0;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic)
         if(tipo == -1 || PositionGetInteger(POSITION_TYPE) == tipo) c++;
     }
   return c;
  }

double LucroEA()
  {
   double total = 0.0;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic)
         total += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
   return total;
  }

//--- SUA ESCADA PROPORCIONAL EM DOLARES ($) -------------------------
double CalcularPisoEscadaUSD(const double lucroPicoUSD)
  {
   if(lucroPicoUSD < 0.50)  return -999999.0;
   if(lucroPicoUSD < 1.00)  return 0.10;
   if(lucroPicoUSD < 1.50)  return 0.25;
   if(lucroPicoUSD < 2.00)  return 0.50;
   if(lucroPicoUSD < 2.50)  return 1.00;
   if(lucroPicoUSD < 3.00)  return 1.50;
   if(lucroPicoUSD < 4.00)  return 2.00;
   if(lucroPicoUSD < 5.00)  return 3.00;
   if(lucroPicoUSD < 6.00)  return 3.50;
   if(lucroPicoUSD < 7.00)  return 4.00;
   if(lucroPicoUSD < 8.00)  return 4.50;
   if(lucroPicoUSD < 9.00)  return 5.00;
   if(lucroPicoUSD < 10.00) return 5.50;
   if(lucroPicoUSD < 11.00) return 6.00;
   return NormalizeDouble(lucroPicoUSD * 0.60, 2); // Acima de $10: 60% protegido, 40% respiro
  }

//--- ANALISE MACRO, FORCA, UT BOT E SETUPS SMC/ICT ------------------
void AtualizarIndicadores()
  {
   // 1. Macro H1
   double cl[]; ArraySetAsSeries(cl, true);
   if(CopyClose(_Symbol, InpTF_Macro, 0, 55, cl) >= 55)
     {
      double e21 = cl[50], e50 = cl[50], k21 = 2.0 / 22.0, k50 = 2.0 / 51.0;
      for(int i = 49; i >= 0; i--) { e21 = cl[i] * k21 + e21 * (1.0 - k21); e50 = cl[i] * k50 + e50 * (1.0 - k50); }
      g_MacroDir = (cl[0] > e21 && e21 > e50) ? 1 : ((cl[0] < e21 && e21 < e50) ? -1 : 0);
     }

   // 2. Bias MTF (M5, M15, H1)
   ENUM_TIMEFRAMES tfs[3] = {PERIOD_M5, PERIOD_M15, PERIOD_H1};
   g_bias = 0;
   for(int k = 0; k < 3; k++) { MqlRates x[]; if(CopyRates(_Symbol, tfs[k], 0, 1, x) == 1) g_bias += (x[0].close > x[0].open) ? 1 : ((x[0].close < x[0].open) ? -1 : 0); }

   // 3. Forca e UT Bot no TF atual
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, _Period, 0, 100, r);
   if(n >= 30)
     {
      double atr = 0, trail = r[0].close; int pos = 0;
      for(int t = 1; t < n; t++)
        {
         double tr = MathMax(r[t].high - r[t].low, MathMax(MathAbs(r[t].high - r[t - 1].close), MathAbs(r[t].low - r[t - 1].close)));
         atr = (t == 1) ? tr : (atr * 13.0 + tr) / 14.0;
         double nl = 2.2 * atr, s = r[t].close, sp = r[t - 1].close, tp = trail;
         if(s > tp && sp > tp) trail = MathMax(tp, s - nl);
         else if(s < tp && sp < tp) trail = MathMin(tp, s + nl);
         else if(s > tp) trail = s - nl;
         else trail = s + nl;
         if(sp < tp && s > tp) pos = 1; else if(sp > tp && s < tp) pos = -1;
        }
      g_atrNow = atr; g_utPos = pos;

      int c = n - 1;
      double rng = MathMax(_Point, r[c].high - r[c].low);
      double pc = (r[c].close - r[c].open) / rng;
      double clv = ((r[c].close - r[c].low) - (r[c].high - r[c].close)) / rng;
      g_fC = ClampVal(50.0 + pc * 30.0 + clv * 20.0, 5.0, 95.0);
      g_fV = 100.0 - g_fC;
     }
  }

void AdicionarZona(string tipo, double topo, double fundo, double alvo, double stop, datetime t)
  {
   for(int i = 0; i < ArraySize(g_Zonas); i++)
      if(g_Zonas[i].tipo == tipo && MathAbs(g_Zonas[i].topo - topo) < _Point * 20) return;
   if(ArraySize(g_Zonas) >= 6) ArrayRemove(g_Zonas, 0, 1);
   int s = ArraySize(g_Zonas); ArrayResize(g_Zonas, s + 1);
   g_Zonas[s].tipo = tipo; g_Zonas[s].topo = topo; g_Zonas[s].fundo = fundo;
   g_Zonas[s].alvo = alvo; g_Zonas[s].stop = stop; g_Zonas[s].inicio = t; g_Zonas[s].valida = true;
  }

void EscanearSetupsSMC()
  {
   MqlRates r[]; ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, InpTF_Exec, 0, 80, r);
   if(n < 50) return;

   for(int i = ArraySize(g_Zonas) - 1; i >= 0; i--)
      if(!g_Zonas[i].valida) ArrayRemove(g_Zonas, i, 1);

   double swingHigh = 0, swingLow = DBL_MAX; int idxHigh = 0, idxLow = 0;
   for(int i = 3; i < 35; i++)
     {
      if(r[i].high > swingHigh) { swingHigh = r[i].high; idxHigh = i; }
      if(r[i].low  < swingLow)  { swingLow  = r[i].low;  idxLow  = i; }
     }

   if(g_UseSweepFVG)
     {
      if((r[2].low < swingLow || r[3].low < swingLow) && r[1].close > swingLow && r[1].low > r[3].high + _Point * 5)
         AdicionarZona("FVG_BUY", r[1].low, r[3].high, swingHigh, r[2].low - _Point * 15, r[2].time);
      if((r[2].high > swingHigh || r[3].high > swingHigh) && r[1].close < swingHigh && r[1].high < r[3].low - _Point * 5)
         AdicionarZona("FVG_SELL", r[3].low, r[1].high, swingLow, r[2].high + _Point * 15, r[2].time);
     }

   if(g_UseBreaker)
     {
      if(r[3].close < r[3].open && r[2].low < r[3].low && r[1].close > r[3].high && (r[1].close - r[1].open) > (r[3].open - r[3].close) * 1.3)
         AdicionarZona("BRK_BUY", r[3].high, r[3].low, swingHigh, r[2].low - _Point * 15, r[3].time);
      if(r[3].close > r[3].open && r[2].high > r[3].high && r[1].close < r[3].low && (r[1].open - r[1].close) > (r[3].close - r[3].open) * 1.3)
         AdicionarZona("BRK_SELL", r[3].high, r[3].low, swingLow, r[2].high + _Point * 15, r[3].time);
     }

   if(g_UseFiboSR && swingHigh > swingLow)
     {
      double amp = swingHigh - swingLow;
      if(idxLow > idxHigh)
         AdicionarZona("FIBO_BUY", swingHigh - amp * (InpFiboMin / 100.0), swingHigh - amp * (InpFiboMax / 100.0), swingHigh, swingLow, r[idxHigh].time);
      else
         AdicionarZona("FIBO_SELL", swingLow + amp * (InpFiboMax / 100.0), swingLow + amp * (InpFiboMin / 100.0), swingLow, swingHigh, r[idxLow].time);
     }
  }

void PlotarSetupsNoGrafico()
  {
   for(int i = ObjectsTotal(0) - 1; i >= 0; i--)
     {
      string nm = ObjectName(0, i);
      if(StringFind(nm, P + "ZONA_") == 0 || StringFind(nm, P + "LBLZ_") == 0) ObjectDelete(0, nm);
     }
   datetime tFim = AgoraChart() + PeriodSeconds(InpTF_Exec) * 8;
   for(int i = 0; i < ArraySize(g_Zonas); i++)
     {
      if(!g_Zonas[i].valida) continue;
      string zName = P + "ZONA_" + IntegerToString(i), lName = P + "LBLZ_" + IntegerToString(i);
      color cor = (StringFind(g_Zonas[i].tipo, "FIBO") >= 0) ? clrGold : ((StringFind(g_Zonas[i].tipo, "BUY") > 0) ? C'0,175,95' : C'220,50,60');
      ObjectCreate(0, zName, OBJ_RECTANGLE, 0, g_Zonas[i].inicio, g_Zonas[i].topo, tFim, g_Zonas[i].fundo);
      ObjectSetInteger(0, zName, OBJPROP_COLOR, cor); ObjectSetInteger(0, zName, OBJPROP_FILL, true);
      ObjectSetInteger(0, zName, OBJPROP_BACK, true); ObjectSetInteger(0, zName, OBJPROP_SELECTABLE, false);

      ObjectCreate(0, lName, OBJ_TEXT, 0, tFim, g_Zonas[i].topo);
      ObjectSetString(0, lName, OBJPROP_TEXT, " " + g_Zonas[i].tipo);
      ObjectSetString(0, lName, OBJPROP_FONT, "Segoe UI Bold");
      ObjectSetInteger(0, lName, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, lName, OBJPROP_COLOR, cor);
     }
  }

void PlotarSetaEntrada(bool compra, double preco, string txt)
  {
   string nm = P + "ENT_" + IntegerToString(GetTickCount64());
   ObjectCreate(0, nm, compra ? OBJ_ARROW_BUY : OBJ_ARROW_SELL, 0, AgoraChart(), preco);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, compra ? clrLime : clrRed);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, nm, OBJPROP_ZORDER, 150);
   ObjectSetString(0, nm, OBJPROP_TOOLTIP, txt);
  }

//--- MICRO 10 SEGUNDOS (QUADRANTE 6 - INFERIOR DIREITO) -------------
void CalcMA_Array(const double &src[], const int n, const int periodo, const ENUM_MA_TIPO tipo, double &out[])
  {
   ArrayResize(out, n);
   if(n <= 0 || periodo <= 0) return;
   double alpha = (tipo == MA_RMA) ? (1.0 / periodo) : (2.0 / (periodo + 1.0));
   for(int i = 0; i < n; i++)
     {
      if(tipo == MA_SMA) { int ini = MathMax(0, i - periodo + 1); double s = 0; for(int k = ini; k <= i; k++) s += src[k]; out[i] = s / (i - ini + 1); }
      else out[i] = (i == 0) ? src[0] : (src[i] * alpha + out[i - 1] * (1.0 - alpha));
     }
  }

void Calc10s()
  {
   ulong now = GetTickCount();
   if(now - g_last10 < 350) return;
   g_last10 = now;

   int sec = MathMax(2, InpSegundos10s), maxBars = g_Qtd10s + 30;
   datetime dtNow = AgoraChart(), from = dtNow - (datetime)(sec * (maxBars + 5));
   Bar10 bars[]; ArrayResize(bars, 0);

   MqlTick ticks[];
   int total = CopyTicksRange(_Symbol, ticks, COPY_TICKS_INFO, (ulong)from * 1000, (ulong)(dtNow + 1) * 1000);
   int idx = (total > 12000) ? (total - 12000) : 0;
   while(idx < total)
     {
      long bucket = ((long)ticks[idx].time / sec) * sec;
      double o = (ticks[idx].bid > 0) ? ticks[idx].bid : ticks[idx].last, h = o, l = o, c = o; long tv = 0;
      while(idx < total && ((long)ticks[idx].time / sec) * sec == bucket)
        {
         double pr = (ticks[idx].bid > 0) ? ticks[idx].bid : ticks[idx].last;
         if(pr > 0) { if(o <= 0) o = h = l = c = pr; if(pr > h) h = pr; if(pr < l) l = pr; c = pr; tv++; }
         idx++;
        }
      if(o > 0) { int k = ArraySize(bars); ArrayResize(bars, k + 1); bars[k].time = (datetime)bucket; bars[k].open = o; bars[k].high = h; bars[k].low = l; bars[k].close = c; bars[k].vol = tv; }
     }

   if(ArraySize(bars) < 10)
     {
      ArrayResize(bars, 0); MqlRates m1[]; ArraySetAsSeries(m1, false);
      int nm = CopyRates(_Symbol, PERIOD_M1, 0, (maxBars / 6) + 3, m1);
      for(int i = 0; i < nm; i++)
        {
         double stp = (m1[i].close - m1[i].open) / 6.0;
         for(int s = 0; s < 6; s++)
           {
            int k = ArraySize(bars); ArrayResize(bars, k + 1);
            double o = m1[i].open + stp * s, c = m1[i].open + stp * (s + 1);
            bars[k].time = m1[i].time + s * 10; bars[k].open = o; bars[k].close = c;
            bars[k].high = (s == 2) ? m1[i].high : MathMax(o, c); bars[k].low = (s == 4) ? m1[i].low : MathMin(o, c); bars[k].vol = 1;
           }
        }
     }

   int n = ArraySize(bars);
   if(n < 6) { g10n = 0; return; }
   if(n > maxBars) { for(int i = 0; i < maxBars; i++) bars[i] = bars[n - maxBars + i]; ArrayResize(bars, maxBars); n = maxBars; }

   ArrayResize(g10o, n); ArrayResize(g10h, n); ArrayResize(g10l, n); ArrayResize(g10c, n);
   ArrayResize(g10tr, n); ArrayResize(g10buy, n); ArrayResize(g10sell, n); ArrayResize(g10bd, n);
   double atr = 0;
   for(int i = 0; i < n; i++)
     {
      if(g_10sHA)
        {
         g10c[i] = (bars[i].open + bars[i].high + bars[i].low + bars[i].close) / 4.0;
         g10o[i] = (i == 0) ? (bars[0].open + bars[0].close) / 2.0 : (g10o[i - 1] + g10c[i - 1]) / 2.0;
         g10h[i] = MathMax(bars[i].high, MathMax(g10o[i], g10c[i]));
         g10l[i] = MathMin(bars[i].low, MathMin(g10o[i], g10c[i]));
        }
      else { g10o[i] = bars[i].open; g10h[i] = bars[i].high; g10l[i] = bars[i].low; g10c[i] = bars[i].close; }

      double tr = (i == 0) ? (bars[0].high - bars[0].low) : MathMax(bars[i].high - bars[i].low, MathMax(MathAbs(bars[i].high - bars[i - 1].close), MathAbs(bars[i].low - bars[i - 1].close)));
      atr = (i == 0) ? tr : (atr * 9.0 + tr) / 10.0;
      double nl = 1.8 * atr;
      if(i == 0) g10tr[0] = g10c[0] - nl;
      else
        {
         if(g10c[i] > g10tr[i - 1] && g10c[i - 1] > g10tr[i - 1]) g10tr[i] = MathMax(g10tr[i - 1], g10c[i] - nl);
         else if(g10c[i] < g10tr[i - 1] && g10c[i - 1] < g10tr[i - 1]) g10tr[i] = MathMin(g10tr[i - 1], g10c[i] + nl);
         else if(g10c[i] > g10tr[i - 1]) g10tr[i] = g10c[i] - nl;
         else g10tr[i] = g10c[i] + nl;
        }
      g10buy[i]  = (i > 0 && g10c[i - 1] < g10tr[i - 1] && g10c[i] > g10tr[i]);
      g10sell[i] = (i > 0 && g10c[i - 1] > g10tr[i - 1] && g10c[i] < g10tr[i]);
      g10bd[i]   = (MathAbs(bars[i].close - bars[i].open) > atr * 1.4) ? (bars[i].close > bars[i].open ? 1 : -1) : 0;
     }
   g_Micro10sDir = (g10c[n - 1] > g10tr[n - 1]) ? 1 : -1;
   CalcMA_Array(g10c, n, InpMA1_Periodo, InpMA1_Tipo, g10m1);
   CalcMA_Array(g10c, n, InpMA2_Periodo, InpMA2_Tipo, g10m2);
   CalcMA_Array(g10c, n, InpMA3_Periodo, InpMA3_Tipo, g10m3);
   g10n = n;
  }

//--- MATRIZ DE VOTACAO (8 CRITERIOS) --------------------------------
void CalcVotacao()
  {
   g_vBuy = 0; g_vSell = 0;
   double oA = iOpen(_Symbol, g_F[0].tf, 0), cA = iClose(_Symbol, g_F[0].tf, 0);
   double oB = iOpen(_Symbol, g_F[1].tf, 0), cB = iClose(_Symbol, g_F[1].tf, 0);

   int zonaDir = 0; double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   for(int i = 0; i < ArraySize(g_Zonas); i++)
      if(g_Zonas[i].valida && bid <= g_Zonas[i].topo && bid >= g_Zonas[i].fundo)
         zonaDir += (StringFind(g_Zonas[i].tipo, "BUY") > 0) ? 1 : -1;

   g_vNome[0] = "1. Boneca A (" + TFName(g_F[0].tf) + ")"; g_vVal[0] = (cA >= oA) ? 1 : -1; g_vSt[0] = (cA >= oA) ? "COMPRA" : "VENDA";
   g_vNome[1] = "2. Boneca B (" + TFName(g_F[1].tf) + ")"; g_vVal[1] = (cB >= oB) ? 1 : -1; g_vSt[1] = (cB >= oB) ? "COMPRA" : "VENDA";
   g_vNome[2] = "3. Macro H1 (MTF)";     g_vVal[2] = g_MacroDir;      g_vSt[2] = g_MacroDir > 0 ? "COMPRA" : (g_MacroDir < 0 ? "VENDA" : "--");
   g_vNome[3] = "4. Vies M5/M15/H1";     g_vVal[3] = (g_bias > 0 ? 1 : (g_bias < 0 ? -1 : 0)); g_vSt[3] = g_bias > 0 ? "COMPRA" : (g_bias < 0 ? "VENDA" : "--");
   g_vNome[4] = "5. UT Bot Tendencia";   g_vVal[4] = g_utPos;         g_vSt[4] = g_utPos > 0 ? "COMPRA" : (g_utPos < 0 ? "VENDA" : "--");
   g_vNome[5] = "6. Forca Candle %";     g_vVal[5] = (g_fC >= 55 ? 1 : (g_fV >= 55 ? -1 : 0)); g_vSt[5] = StringFormat("C%.0f%%", g_fC);
   g_vNome[6] = "7. Micro 10s HFT";      g_vVal[6] = g_Micro10sDir;   g_vSt[6] = g_Micro10sDir > 0 ? "COMPRA" : (g_Micro10sDir < 0 ? "VENDA" : "--");
   g_vNome[7] = "8. Zona SMC/FVG/Fibo";  g_vVal[7] = (zonaDir > 0 ? 1 : (zonaDir < 0 ? -1 : 0)); g_vSt[7] = zonaDir > 0 ? "Z.BUY" : (zonaDir < 0 ? "Z.SELL" : "--");

   for(int i = 0; i < 8; i++) { if(g_vVal[i] > 0) g_vBuy++; else if(g_vVal[i] < 0) g_vSell++; }
  }

//--- EXECUCAO DE ORDENS (NORMAL vs HFT) E GESTAO COM ESCADA USD -----
bool EnviarOrdem(const bool compra, const double lote, const string tag, double slTec = 0, double tpTec = 0)
  {
   if(!LicencaOk()) { g_StatusGeral = "LICENCA EXPIRADA"; return false; }
   if(InpMaxSpreadPts > 0 && SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > InpMaxSpreadPts) { g_StatusGeral = "SPREAD ALTO"; return false; }
   if(ContarPosicoes() >= InpMaxPosicoes) { g_StatusGeral = "MAX POSICOES"; return false; }
   if(!g_HedgeMode)
     {
      if(compra && ContarPosicoes(POSITION_TYPE_SELL) > 0) { g_StatusGeral = "HEDGE OFF (TEM VENDA)"; return false; }
      if(!compra && ContarPosicoes(POSITION_TYPE_BUY) > 0) { g_StatusGeral = "HEDGE OFF (TEM COMPRA)"; return false; }
     }

   double entry = compra ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl = slTec, tp = tpTec;
   if(sl == 0.0 || tp == 0.0)
     {
      double dSL = DistMoney(lote, InpStopUSD);
      double dTP = DistMoney(lote, g_AlvoUSD);
      sl = compra ? entry - dSL : entry + dSL;
      tp = compra ? entry + dTP : entry - dTP;
     }
   sl = NormalizeDouble(sl, _Digits); tp = NormalizeDouble(tp, _Digits);
   trade.SetExpertMagicNumber(InpMagic); trade.SetDeviationInPoints(InpSlippage);

   bool ok = compra ? trade.Buy(lote, _Symbol, 0, sl, tp, tag) : trade.Sell(lote, _Symbol, 0, sl, tp, tag);
   if(ok) { PlotarSetaEntrada(compra, entry, tag); g_StatusGeral = tag; }
   return ok;
  }

void DispararRajada(const bool compra, const int qtd, const string prefixo)
  {
   int n = MathMax(1, MathMin(InpMaxPosicoes - ContarPosicoes(), qtd));
   double l = NormLot(g_Lote);
   int ok = 0;
   for(int k = 1; k <= n; k++) if(EnviarOrdem(compra, l, prefixo + " #" + IntegerToString(k))) ok++;
   if(ok > 0) AddLog(StringFormat("%s %s x%d (Lote %.2f)", prefixo, compra ? "BUY" : "SELL", ok, l));
  }

void FecharTudo() { for(int i = PositionsTotal() - 1; i >= 0; i--) { ulong tk = PositionGetTicket(i); if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic) trade.PositionClose(tk); } }
void CancelarPendentes() { for(int i = OrdersTotal() - 1; i >= 0; i--) { ulong tk = OrderGetTicket(i); if(tk > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && (ulong)OrderGetInteger(ORDER_MAGIC) == InpMagic) trade.OrderDelete(tk); } }

void BreakEvenTodas()
  {
   double sl0 = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double op = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      if(isb && bid > op + sl0 && (sl == 0 || sl < op)) trade.PositionModify(tk, NormalizeDouble(op + _Point * 5, _Digits), tp);
      if(!isb && ask < op - sl0 && (sl == 0 || sl > op)) trade.PositionModify(tk, NormalizeDouble(op - _Point * 5, _Digits), tp);
     }
   AddLog("BE aplicado nas ordens");
  }

void GerenciarEscadaUSD()
  {
   if(ContarPosicoes() == 0) { g_MetaAtingida = false; g_PicoLucroUSD = 0.0; return; }
   double lucroTotal = LucroEA();

   if(InpPerdaMaxDiaUSD > 0.0 && lucroTotal <= -InpPerdaMaxDiaUSD)
     {
      FecharTudo(); CancelarPendentes(); g_AutoTrade = false;
      AddLog(StringFormat("STOP DIARIO -$%.2f ATINGIDO!", InpPerdaMaxDiaUSD)); return;
     }

   if(lucroTotal > g_PicoLucroUSD) g_PicoLucroUSD = lucroTotal;

   // 1. Trava Global da Cesta pela Escada ($)
   if(InpEscadaUSDAtiva && InpEscadaCestaGlobal)
     {
      double pisoCesta = CalcularPisoEscadaUSD(g_PicoLucroUSD);
      if(pisoCesta > -900000.0)
        {
         if(!g_MetaAtingida) { g_MetaAtingida = true; AddLog(StringFormat("ESCADA CESTA: Pico $%.2f | Piso $%.2f", g_PicoLucroUSD, pisoCesta)); }
         if(lucroTotal < pisoCesta)
           {
            FecharTudo(); CancelarPendentes();
            AddLog(StringFormat("ESCADA FECHOU CESTA: $%.2f (Pico $%.2f)", lucroTotal, g_PicoLucroUSD));
            g_MetaAtingida = false; g_PicoLucroUSD = 0.0; return;
           }
        }
     }

   // 2. Trailing Stop Real no Grafico (Ordem por Ordem) pela Escada ($)
   if(!g_TrailOn || !InpEscadaUSDAtiva || !InpEscadaIndividual) return;
   double sl0 = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double op = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP), vol = PositionGetDouble(POSITION_VOLUME);
      double swap = PositionGetDouble(POSITION_SWAP), lucroOrd = PositionGetDouble(POSITION_PROFIT) + swap;
      double pisoOrd = CalcularPisoEscadaUSD(lucroOrd);
      if(pisoOrd > -900000.0)
        {
         double dist = DistMoney(vol, pisoOrd - MathMin(0.0, swap));
         double ns = NormalizeDouble(isb ? (op + dist) : (op - dist), _Digits);
         if(isb && ns < bid - sl0 && (sl == 0.0 || ns > sl + _Point)) trade.PositionModify(tk, ns, tp);
         if(!isb && ns > ask + sl0 && (sl == 0.0 || ns < sl - _Point)) trade.PositionModify(tk, ns, tp);
        }
     }
  }

void ProcessarAutomacao()
  {
   if(!g_AutoTrade) { g_StatusGeral = "AUTO DESLIGADO"; return; }
   if(ContarPosicoes() >= InpMaxPosicoes) { g_StatusGeral = "LIMITE DE POSICOES"; return; }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   // MODO HFT: Entra rapido por impulso de 10s + votacao
   if(g_ModoHFT)
     {
      if(g10n > 2 && g10bd[g10n - 1] != 0)
        {
         datetime bar10 = (datetime)(AgoraChart() / MathMax(2, InpSegundos10s));
         if(bar10 != g_lastTradeBar)
           {
            bool buy = (g10bd[g10n - 1] > 0);
            if((buy && g_vBuy >= 4) || (!buy && g_vSell >= 4))
              {
               g_lastTradeBar = bar10;
               DispararRajada(buy, g_RajHFT, "HFT10s");
               return;
              }
           }
        }
      g_StatusGeral = "HFT: AGUARDANDO IMPULSO 10s";
      return;
     }

   // MODO NORMAL: Entra em Zonas SMC/FVG/Breaker/Fibo ou Votacao Forte
   for(int i = ArraySize(g_Zonas) - 1; i >= 0; i--)
     {
      if(!g_Zonas[i].valida) continue;
      bool isBuy = (StringFind(g_Zonas[i].tipo, "BUY") > 0);
      if(isBuy && bid < g_Zonas[i].fundo - _Point * 25) { g_Zonas[i].valida = false; continue; }
      if(!isBuy && ask > g_Zonas[i].topo + _Point * 25) { g_Zonas[i].valida = false; continue; }

      if(isBuy && bid <= g_Zonas[i].topo && bid >= g_Zonas[i].fundo)
        {
         g_SetupAtual = "ZONA ATIVA: " + g_Zonas[i].tipo;
         if(g_UseMTF && g_MacroDir < 0) { g_StatusGeral = "BLOQ H1 BAIXA"; continue; }
         if(g_Use10s && g_Micro10sDir <= 0) { g_StatusGeral = "ESPERANDO GATILHO 10s"; continue; }
         DispararRajada(true, g_RajNorm, g_Zonas[i].tipo);
         g_Zonas[i].valida = false; return;
        }
      if(!isBuy && ask >= g_Zonas[i].fundo && ask <= g_Zonas[i].topo)
        {
         g_SetupAtual = "ZONA ATIVA: " + g_Zonas[i].tipo;
         if(g_UseMTF && g_MacroDir > 0) { g_StatusGeral = "BLOQ H1 ALTA"; continue; }
         if(g_Use10s && g_Micro10sDir >= 0) { g_StatusGeral = "ESPERANDO GATILHO 10s"; continue; }
         DispararRajada(false, g_RajNorm, g_Zonas[i].tipo);
         g_Zonas[i].valida = false; return;
        }
     }

   datetime bar = iTime(_Symbol, _Period, 0);
   if(bar != g_lastTradeBar)
     {
      if(g_vBuy >= InpVotosMinNormal && g_vBuy > g_vSell && (!g_UseMTF || g_MacroDir >= 0))
        { g_lastTradeBar = bar; DispararRajada(true, g_RajNorm, "NORM_VOTO"); return; }
      if(g_vSell >= InpVotosMinNormal && g_vSell > g_vBuy && (!g_UseMTF || g_MacroDir <= 0))
        { g_lastTradeBar = bar; DispararRajada(false, g_RajNorm, "NORM_VOTO"); return; }
     }
   g_SetupAtual = StringFormat("MONITORANDO (%d ZONAS SMC)", ArraySize(g_Zonas));
   g_StatusGeral = StringFormat("NORMAL | VOTOS C:%d x V:%d", g_vBuy, g_vSell);
  }

//--- CORES DINAMICAS (INCLUINDO FUNDO CLARO) -------------------------
color CorFundoPainel(int idx)
  {
   if(g_BgIdx == 2) return C'236,240,245'; // FUNDO CLARO (DIA)
   if(g_BgIdx == 1) return clrBlack;
   return (idx == 2) ? C'12,16,24' : ((idx == 3) ? C'8,10,14' : C'10,13,18');
  }
color CorTextoPrincipal() { return (g_BgIdx == 2) ? C'20,25,35' : clrWhite; }
color CorTextoSecundario() { return (g_BgIdx == 2) ? C'70,80,95' : clrSilver; }
color CorBordaPainel()    { return (g_BgIdx == 2) ? C'150,165,185' : C'80,100,130'; }

//--- GEOMETRIA DOS 5 QUADRANTES + ALCAS ARRASTAVEIS -----------------
bool Geometria()
  {
   int W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS), H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(W < 500 || H < 350) return false;
   g_W = W; g_H = H;

   double x0 = InpMargemEsqPx, y0 = InpMargemTopoPx;
   double aw = MathMax(400.0, W - x0 - InpMargemDirPx);
   double ah = MathMax(260.0, H - y0 - InpMargemBasePx);

   if(!g_CustomDrag)
     {
      double wBoneca = ClampVal(g_PctEsq, 15.0, 42.0) / 100.0 * aw;
      double wDir    = ClampVal(g_PctDir, 18.0, 45.0) / 100.0 * aw;
      double wCen    = MathMax(180.0, aw - wBoneca - wDir);

      double xBoneca = g_TrocarLados ? (x0 + wCen + wDir) : x0;
      double xCen    = g_TrocarLados ? x0 : (x0 + wBoneca);
      double xDir    = g_TrocarLados ? (x0 + wCen) : (x0 + wBoneca + wCen);

      double hSup = ah * 0.50, hInf = ah - hSup;
      double hQ5  = ah * (ClampVal(g_PctDirSup, 25.0, 75.0) / 100.0);
      double hQ6  = ah - hQ5;
      double hBar = ah * (ClampVal(g_PctBarCen, 18.0, 55.0) / 100.0);

      // 0: Boneca A | 1: Boneca B | 2: Q5 Dir Sup (Botoes+Votos) | 3: Q6 Dir Inf (10s) | 4: Barra Centro
      g_px[0] = (int)xBoneca; g_py[0] = (int)y0;          g_pw[0] = (int)wBoneca; g_ph[0] = (int)hSup;
      g_px[1] = (int)xBoneca; g_py[1] = (int)(y0 + hSup); g_pw[1] = (int)wBoneca; g_ph[1] = (int)hInf;
      g_px[2] = (int)xDir;    g_py[2] = (int)y0;          g_pw[2] = (int)wDir;    g_ph[2] = (int)hQ5;
      g_px[3] = (int)xDir;    g_py[3] = (int)(y0 + hQ5);  g_pw[3] = (int)wDir;    g_ph[3] = (int)hQ6;
      g_px[4] = (int)xCen;    g_py[4] = (int)(y0 + ah - hBar); g_pw[4] = (int)wCen; g_ph[4] = (int)hBar;
     }
   else
     {
      for(int p = 0; p < NPAN; p++)
        {
         g_px[p] = (int)MathRound(x0 + aw * g_UserX[p]); g_py[p] = (int)MathRound(y0 + ah * g_UserY[p]);
         g_pw[p] = MathMax(120, (int)MathRound(aw * g_UserW[p])); g_ph[p] = MathMax(80, (int)MathRound(ah * g_UserH[p]));
        }
     }
   return true;
  }

void SalvarLayoutAtualParaArraste()
  {
   if(g_CustomDrag) return;
   double x0 = InpMargemEsqPx, y0 = InpMargemTopoPx;
   double aw = MathMax(400.0, g_W - x0 - InpMargemDirPx), ah = MathMax(260.0, g_H - y0 - InpMargemBasePx);
   for(int p = 0; p < NPAN; p++)
     {
      g_UserX[p] = (g_px[p] - x0) / aw; g_UserY[p] = (g_py[p] - y0) / ah;
      g_UserW[p] = g_pw[p] / aw;        g_UserH[p] = g_ph[p] / ah;
     }
   g_CustomDrag = true;
  }

bool EnsureCanvas(const int p)
  {
   string nm = P + "CV" + IntegerToString(p);
   if(!g_cvOk[p])
     {
      if(!g_cv[p].CreateBitmapLabel(0, 0, nm, g_px[p], g_py[p], g_pw[p], g_ph[p], COLOR_FORMAT_ARGB_NORMALIZE)) return false;
      g_cvOk[p] = true; ObjectSetInteger(0, nm, OBJPROP_BACK, false); ObjectSetInteger(0, nm, OBJPROP_ZORDER, 0); ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
     }
   else
     {
      if(g_cv[p].Width() != g_pw[p] || g_cv[p].Height() != g_ph[p]) g_cv[p].Resize(g_pw[p], g_ph[p]);
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, g_px[p]); ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, g_py[p]);
     }
   return true;
  }

void CriarAlcas()
  {
   for(int p = 0; p < NPAN; p++)
     {
      string mv = P + "MOVE" + IntegerToString(p), sz = P + "SIZE" + IntegerToString(p);
      if(ObjectFind(0, mv) < 0) ObjectCreate(0, mv, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      if(ObjectFind(0, sz) < 0) ObjectCreate(0, sz, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      for(int k = 0; k < 2; k++)
        {
         string o = (k == 0 ? mv : sz);
         ObjectSetInteger(0, o, OBJPROP_XSIZE, k == 0 ? 36 : 11); ObjectSetInteger(0, o, OBJPROP_YSIZE, k == 0 ? 7 : 11);
         ObjectSetInteger(0, o, OBJPROP_BGCOLOR, k == 0 ? C'70,130,200' : C'235,175,30'); ObjectSetInteger(0, o, OBJPROP_BORDER_COLOR, clrWhite);
         ObjectSetInteger(0, o, OBJPROP_BACK, false); ObjectSetInteger(0, o, OBJPROP_SELECTABLE, true); ObjectSetInteger(0, o, OBJPROP_SELECTED, false); ObjectSetInteger(0, o, OBJPROP_ZORDER, 130);
         ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, g_ShowPanels ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
        }
      ObjectSetInteger(0, mv, OBJPROP_XDISTANCE, g_px[p] + 3); ObjectSetInteger(0, mv, OBJPROP_YDISTANCE, g_py[p] + 2);
      ObjectSetInteger(0, sz, OBJPROP_XDISTANCE, g_px[p] + g_pw[p] - 12); ObjectSetInteger(0, sz, OBJPROP_YDISTANCE, g_py[p] + g_ph[p] - 12);
     }
  }

void AtualizarAlcaArrastada(const string obj)
  {
   SalvarLayoutAtualParaArraste();
   int p = -1; bool mover = false;
   if(StringFind(obj, P + "MOVE") == 0) { p = (int)StringToInteger(StringSubstr(obj, StringLen(P + "MOVE"))); mover = true; }
   else if(StringFind(obj, P + "SIZE") == 0) p = (int)StringToInteger(StringSubstr(obj, StringLen(P + "SIZE")));
   if(p < 0 || p >= NPAN) return;
   double x0 = InpMargemEsqPx, y0 = InpMargemTopoPx;
   double aw = MathMax(400.0, g_W - x0 - InpMargemDirPx), ah = MathMax(260.0, g_H - y0 - InpMargemBasePx);
   int x = (int)ObjectGetInteger(0, obj, OBJPROP_XDISTANCE), y = (int)ObjectGetInteger(0, obj, OBJPROP_YDISTANCE);
   if(mover) { g_UserX[p] = ClampVal((x - x0) / aw, 0.0, 0.90); g_UserY[p] = ClampVal((y - y0) / ah, 0.0, 0.90); }
   else      { g_UserW[p] = ClampVal((x + 11 - g_px[p]) / aw, 0.12, 1.0 - g_UserX[p]); g_UserH[p] = ClampVal((y + 11 - g_py[p]) / ah, 0.10, 1.0 - g_UserY[p]); }
   Refresh();
  }

//--- DESENHO DOS PAINEIS (BONECAS, Q5 DIREITA, Q6 10S, BARRA CENTRO) --
void Txt(CCanvas &cv, const int x, const int y, const string s, const color c, const int fs, const bool bold = false, const uchar a = 255) { cv.FontSet("Segoe UI", fs, bold ? FW_BOLD : FW_NORMAL); cv.TextOut(x, y, s, ColorToARGB(c, a)); }
void FundoPainel(CCanvas &cv, const int w, const int h, const int idx) { uchar al = (g_BgIdx == 3) ? 175 : 248; cv.Erase(ColorToARGB(CorFundoPainel(idx), al)); if(g_Contorno) cv.Rectangle(0, 0, w - 1, h - 1, ColorToARGB(CorBordaPainel(), 255)); }
void BoxSub(CCanvas &cv, const int x1, const int y1, const int x2, const int y2) { color bg = (g_BgIdx == 2) ? C'222,228,236' : C'16,22,32'; cv.FillRectangle(x1, y1, x2, y2, ColorToARGB(bg, 240)); if(g_Contorno) cv.Rectangle(x1, y1, x2, y2, ColorToARGB(CorBordaPainel(), 255)); }

void DrawCandleF(CCanvas &cv, const int x1, const int x2, const double o, const double hi, const double lo, const double c, const double pMax, const double pMin, const int topY, const int botY, const color cu, const color cd, const bool fill, const int esp, const bool pavio, const uchar opac)
  {
   if(x2 < x1) return;
   bool up = (c >= o); color col = up ? cu : cd; uint cl = ColorToARGB(col, 255), cb = ColorToARGB(col, opac);
   int yO = PrecoY(o, pMax, pMin, topY, botY), yC = PrecoY(c, pMax, pMin, topY, botY), yH = PrecoY(hi, pMax, pMin, topY, botY), yL = PrecoY(lo, pMax, pMin, topY, botY);
   int yT = MathMin(yO, yC), yB = MathMax(yO, yC); if(yB - yT < 2) yB = yT + 2;
   if(x2 - x1 < 2) { cv.LineVertical(x1, yH, yL, cl); return; }
   if(pavio) { int xm = (x1 + x2) / 2; if(fill) cv.LineVertical(xm, yH, yL, cl); else { if(yH < yT) cv.LineVertical(xm, yH, yT, cl); if(yL > yB) cv.LineVertical(xm, yB, yL, cl); } }
   if(fill) { cv.FillRectangle(x1, yT, x2, yB, cb); cv.Rectangle(x1, yT, x2, yB, ColorToARGB(clrBlack, 150)); }
   else { for(int b = 0; b < esp; b++) if(x1 + b < x2 - b && yT + b < yB - b) cv.Rectangle(x1 + b, yT + b, x2 - b, yB - b, cl); }
  }

void DrawFractal(CCanvas &cv, const int w, const int h, const int topArea, FractalCfg &f, const string tag, const int idx)
  {
   FundoPainel(cv, w, h, idx);
   int fs = MathMax(7, (int)MathRound(g_FonteAtual * g_EscalaCont));
   MqlRates m[]; ArraySetAsSeries(m, true);
   int nm = CopyRates(_Symbol, f.tf, f.offset, f.qtd, m);
   if(nm <= 0) { Txt(cv, 10, topArea + 10, "Carregando " + TFName(f.tf) + "...", CorTextoPrincipal(), fs); return; }

   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = 0; i < nm; i++) { if(m[i].high > pMax) pMax = m[i].high; if(m[i].low < pMin) pMin = m[i].low; }
   double mg = MathMax(_Point * 10, (pMax - pMin) * 0.07); pMax += mg; pMin -= mg;
   if(MathAbs(f.zoomY - 1.0) > 0.001) { double ctr = m[0].close, half = (pMax - pMin) / 2.0 / f.zoomY; pMax = ctr + half; pMin = ctr - half; }
   if(MathAbs(f.panY) > 0.001) { double sh = f.panY * (pMax - pMin); pMax += sh; pMin += sh; }

   int topY = topArea + 4, botY = h - 2 * (fs + 5) - 6; if(botY - topY < 35) return;
   int mx = 8, areaW = w - mx - 54, gap = (nm > 1) ? f.gap : 0, cw = (areaW - gap * (nm - 1)) / nm;
   if(cw < 5) return;

   if(g_Grade)
      for(int g = 0; g <= 4; g++)
        {
         double pr = pMin + (pMax - pMin) * (double)g / 4.0; int y = PrecoY(pr, pMax, pMin, topY, botY);
         for(int x = mx; x < w - 54; x += 10) cv.LineHorizontal(x, MathMin(x + 4, w - 54), y, ColorToARGB((g_BgIdx == 2) ? C'195,205,215' : C'34,42,56', 255));
         Txt(cv, w - 52, y - fs / 2 - 2, DoubleToString(pr, _Digits), CorTextoSecundario(), MathMax(7, fs - 2));
        }

   bool fillL[4]; fillL[0] = f.cheio; for(int k = 1; k < 4; k++) fillL[k] = !fillL[k - 1];
   int secM = PeriodSeconds(f.tf); uchar op = (uchar)f.opac;

   for(int i = 0; i < nm; i++)
     {
      int mi = nm - 1 - i; datetime tI = m[mi].time, tF = tI + secM;
      int x1 = mx + i * (cw + gap), x2 = x1 + cw;
      MqlDateTime dt; TimeToStruct(tI, dt);
      Txt(cv, x1 + 2, botY + 2, StringFormat("%02d:%02d", dt.hour, dt.min), CorTextoSecundario(), MathMax(7, fs - 2), true);

      color mu = g_palUp[f.palette % 3][0], md = g_palDn[f.palette % 3][0];
      if(fillL[0]) DrawCandleF(cv, x1, x2, m[mi].open, m[mi].high, m[mi].low, m[mi].close, pMax, pMin, topY, botY, mu, md, true, 3, f.pavio, op);

      int xs = x1 + 3, xe = x2 - 3; double pxs = (double)(xe - xs) / (double)secM;
      for(int k = 0; k < 3; k++)
        {
         if(!f.lay[k]) continue;
         ENUM_TIMEFRAMES tk = LayerTF(f.tf, k); if(tk == PERIOD_CURRENT) continue;
         int ts = PeriodSeconds(tk); if(ts <= 0 || ts >= secM || pxs * ts < 1.0) continue;
         MqlRates r[]; ArraySetAsSeries(r, false); int n = CopyRates(_Symbol, tk, tI, tF - 1, r); if(n <= 0) continue;
         for(int j = 0; j < n; j++)
           {
            int sx1 = xs + (int)MathRound((double)(r[j].time - tI) * pxs), sx2 = xs + (int)MathRound((double)(r[j].time + ts - tI) * pxs) - 1;
            DrawCandleF(cv, sx1, sx2, r[j].open, r[j].high, r[j].low, r[j].close, pMax, pMin, topY, botY, g_palUp[f.palette % 3][(k + 1) % 4], g_palDn[f.palette % 3][(k + 1) % 4], fillL[k + 1], (k == 0 ? 2 : 1), f.pavio, op);
           }
        }
      if(!fillL[0]) DrawCandleF(cv, x1, x2, m[mi].open, m[mi].high, m[mi].low, m[mi].close, pMax, pMin, topY, botY, mu, md, false, 3, f.pavio, op);
     }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(bid > pMin && bid < pMax && f.offset == 0)
     {
      int yb = PrecoY(bid, pMax, pMin, topY, botY);
      cv.FillRectangle(w - 54, yb - fs / 2 - 2, w - 2, yb + fs / 2 + 2, ColorToARGB(C'0,120,200', 255));
      Txt(cv, w - 52, yb - fs / 2 - 1, DoubleToString(bid, _Digits), clrWhite, MathMax(7, fs - 2), true);
     }

   int ly = h - fs - 7;
   Txt(cv, 8, ly, StringFormat("%s: %s | FECHA: %s", tag, TFName(f.tf), TempoRestante(f.tf)), (g_BgIdx == 2) ? C'0,100,60' : clrLime, MathMax(8, fs - 1), true);
  }

//--- QUADRANTE 5 (SUPERIOR DIREITO): BOTOES HFT/NORMAL + VOTACAO ---
void DrawPanelQ5(CCanvas &cv, const int w, const int h, const int top)
  {
   FundoPainel(cv, w, h, 2);
   int fs = MathMax(8, (int)MathRound(g_FonteAtual * g_EscalaCont));
   int rowH = fs + 5, y0 = top + 2;
   if(y0 + rowH * 9 > h) return;

   int bw1 = (w - 14) / 2, bh = h - y0 - 6;
   BoxSub(cv, 5, y0, 5 + bw1, y0 + bh);
   Txt(cv, 10, y0 + 3, StringFormat("VOTACAO C:%d x V:%d", g_vBuy, g_vSell), clrDeepSkyBlue, fs, true);
   int cy = y0 + 4 + rowH;
   for(int i = 0; i < 8 && cy + rowH < y0 + bh - rowH; i++)
     {
      Txt(cv, 10, cy, g_vNome[i], CorTextoPrincipal(), fs - 1, true);
      color sc = (g_vVal[i] > 0) ? ((g_BgIdx == 2) ? C'0,130,60' : clrLime) : ((g_vVal[i] < 0) ? clrCrimson : clrDarkOrange);
      Txt(cv, 5 + bw1 - 54, cy, g_vSt[i], sc, fs - 1, true);
      cy += rowH;
     }
   string dec = (g_vBuy >= InpVotosMinNormal && g_vBuy > g_vSell) ? "COMPRA" : ((g_vSell >= InpVotosMinNormal && g_vSell > g_vBuy) ? "VENDA" : "AGUARDA");
   Txt(cv, 10, y0 + bh - rowH - 2, "SINAL: " + dec, dec == "COMPRA" ? clrLime : (dec == "VENDA" ? clrRed : clrGold), fs, true);

   int x2 = 5 + bw1 + 4, bw2 = w - x2 - 5;
   BoxSub(cv, x2, y0, x2 + bw2, y0 + bh);
   Txt(cv, x2 + 6, y0 + 3, g_ModoHFT ? "MODO: HFT 10s ATIVO" : "MODO: NORMAL SMC", g_ModoHFT ? clrOrange : clrDeepSkyBlue, fs, true);
   int barY = y0 + 4 + rowH, barW = bw2 - 12, wC = (int)MathRound(barW * (g_fC / 100.0));
   cv.FillRectangle(x2 + 6, barY, x2 + 6 + wC, barY + 9, ColorToARGB(C'0,200,115', 255));
   cv.FillRectangle(x2 + 6 + wC, barY, x2 + 6 + barW, barY + 9, ColorToARGB(C'230,55,70', 255));

   int ty = barY + 12; double pl = LucroEA(), piso = CalcularPisoEscadaUSD(g_PicoLucroUSD);
   Txt(cv, x2 + 6, ty, StringFormat("Forca C:%.0f%% V:%.0f%%", g_fC, g_fV), CorTextoPrincipal(), fs - 1, true); ty += rowH;
   Txt(cv, x2 + 6, ty, StringFormat("Pos:%d/%d | Lote:%.2f", ContarPosicoes(), InpMaxPosicoes, g_Lote), CorTextoPrincipal(), fs - 1, true); ty += rowH;
   Txt(cv, x2 + 6, ty, StringFormat("Lucro:%+.2f | Pico:%.2f", pl, g_PicoLucroUSD), pl >= 0 ? ((g_BgIdx == 2) ? C'0,130,60' : clrLime) : clrRed, fs - 1, true); ty += rowH;
   Txt(cv, x2 + 6, ty, (piso > -900000.0) ? StringFormat("Escada Trava: +$%.2f", piso) : "Escada: Arma em $0.50", clrGold, fs - 1, true); ty += rowH;
   Txt(cv, x2 + 6, ty, StringFormat("RajNorm:%d | RajHFT:%d", g_RajNorm, g_RajHFT), CorTextoSecundario(), fs - 1); ty += rowH;
   Txt(cv, x2 + 6, ty, g_StatusGeral, g_AutoTrade ? clrLime : clrOrange, fs - 1, true);
  }

//--- QUADRANTE 6 (INFERIOR DIREITO): CANDLES 10S + 3 MEDIAS --------
void DrawPanelQ6_10s(CCanvas &cv, const int w, const int h, const int top)
  {
   FundoPainel(cv, w, h, 3);
   int fs = MathMax(8, (int)MathRound(g_FonteAtual * g_EscalaCont));
   if(g10n < 6) { Txt(cv, 10, top + 8, "Aguardando ticks 10s...", clrOrange, fs, true); return; }

   int n = g10n, showN = MathMin(n, g_Qtd10s), st = n - showN;
   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = st; i < n; i++) { if(g10h[i] > pMax) pMax = g10h[i]; if(g10l[i] < pMin) pMin = g10l[i]; }
   double mg = MathMax(_Point * 10, (pMax - pMin) * 0.14); pMax += mg; pMin -= mg;
   if(MathAbs(g_10Zoom - 1.0) > 0.01) { double mid = g10c[n - 1], half = (pMax - pMin) / 2.0 / g_10Zoom; pMax = mid + half; pMin = mid - half; }

   int topY = top + fs + 10, botY = h - fs - 10, padL = 8, padR = w - 54; if(botY - topY < 35) return;
   double stepX = (double)MathMax(40, padR - padL) / (double)showN; int cw = MathMax(3, (int)MathFloor(stepX * 0.72));

   if(g_Grade) for(int g = 0; g <= 4; g++) { double pr = pMin + (pMax - pMin) * (double)g / 4.0; int y = PrecoY(pr, pMax, pMin, topY, botY); for(int x = padL; x < padR; x += 10) cv.LineHorizontal(x, MathMin(x + 4, padR), y, ColorToARGB((g_BgIdx == 2) ? C'195,205,215' : C'30,38,50', 255)); Txt(cv, padR + 3, y - 5, DoubleToString(pr, _Digits), CorTextoSecundario(), 7); }

   int prevX = -1, py1 = 0, py2 = 0, py3 = 0;
   for(int k = 0; k < showN; k++)
     {
      int i = st + k, cx = padL + (int)MathRound((k + 0.5) * stepX), bx1 = cx - cw / 2, bx2 = cx + cw / 2;
      color col = (g10c[i] >= g10o[i]) ? C'22,163,74' : C'220,38,38';
      int yO = PrecoY(g10o[i], pMax, pMin, topY, botY), yC = PrecoY(g10c[i], pMax, pMin, topY, botY), yH = PrecoY(g10h[i], pMax, pMin, topY, botY), yL = PrecoY(g10l[i], pMax, pMin, topY, botY);
      int yT = MathMin(yO, yC), yB = MathMax(yO, yC); if(yB - yT < 2) yB = yT + 2;
      cv.LineVertical(cx, yH, yL, ColorToARGB(col, 255)); cv.FillRectangle(bx1, yT, bx2, yB, ColorToARGB(col, 240));
      if(g_MarcaRaj && g10bd[i] != 0) cv.Rectangle(bx1, yT, bx2, yB, ColorToARGB(C'250,204,21', 255));

      int cy1 = PrecoY(g10m1[i], pMax, pMin, topY, botY), cy2 = PrecoY(g10m2[i], pMax, pMin, topY, botY), cy3 = PrecoY(g10m3[i], pMax, pMin, topY, botY);
      if(prevX >= 0)
        {
         if(InpMA1_Ativa && g_MaOn[0]) cv.Line(prevX, py1, cx, cy1, ColorToARGB(InpMA1_Cor, 245));
         if(InpMA2_Ativa && g_MaOn[1]) cv.Line(prevX, py2, cx, cy2, ColorToARGB(InpMA2_Cor, 245));
         if(InpMA3_Ativa && g_MaOn[2]) cv.Line(prevX, py3, cx, cy3, ColorToARGB(InpMA3_Cor, 245));
        }
      prevX = cx; py1 = cy1; py2 = cy2; py3 = cy3;
      if(g_10sSetas && (g10buy[i] || g10sell[i])) Txt(cv, cx - 4, g10buy[i] ? yL + 2 : yH - 12, g10buy[i] ? "^" : "v", g10buy[i] ? clrLime : clrRed, fs - 1, true);
     }
   int sec = MathMax(2, InpSegundos10s), rest10 = sec - (int)(AgoraChart() % sec);
   Txt(cv, 8, top + 2, StringFormat("MICRO 10s [%s] | FECHA 00:%02d", g_10sHA ? "HA" : "NORM", rest10), clrLime, fs - 1, true);
   Txt(cv, 8, h - fs - 6, StringFormat("MA1(%d) MA2(%d) MA3(%d) | Amarelo = Impulso HFT", InpMA1_Periodo, InpMA2_Periodo, InpMA3_Periodo), CorTextoSecundario(), MathMax(7, fs - 2));
  }

//--- BARRA CENTRAL INFERIOR (EXATO COMO NO SEU PRINT BR16) ---------
void DrawBarraCentro(CCanvas &cv, const int w, const int h, const int top)
  {
   FundoPainel(cv, w, h, 4);
   int fs = MathMax(8, (int)MathRound(g_FonteAtual * g_EscalaCont));
   int rowH = fs + 5, y = top + 4;
   if(y + rowH * 2 > h) return;

   int bw = (w - 16) / 2, bh = h - y - 6;
   BoxSub(cv, 5, y, 5 + bw, y + bh);
   Txt(cv, 10, y + 3, "SETUPS SMC PLOTADOS NO GRAFICO", clrDeepSkyBlue, fs - 1, true);
   Txt(cv, 10, y + 3 + rowH, g_SetupAtual, clrGold, fs - 1, true);
   Txt(cv, 10, y + 3 + rowH * 2, StringFormat("H1:%s | 10s:%s | Spr:%d", g_MacroDir > 0 ? "ALTA" : (g_MacroDir < 0 ? "BAIXA" : "--"), g_Micro10sDir > 0 ? "BUY" : (g_Micro10sDir < 0 ? "SELL" : "--"), (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD)), CorTextoPrincipal(), fs - 1);
   if(y + 3 + rowH * 3 < y + bh - 4)
      Txt(cv, 10, y + 3 + rowH * 3, "Use C^ / Cv e CY- / CY+ acima p/ mover o grafico!", CorTextoSecundario(), MathMax(7, fs - 2));

   int x2 = 5 + bw + 6;
   BoxSub(cv, x2, y, w - 5, y + bh);
   Txt(cv, x2 + 6, y + 3, "ULTIMOS EVENTOS & ESCADA ($)", clrDeepSkyBlue, fs - 1, true);
   for(int i = 0; i < NLOG && (y + 3 + rowH * (i + 1) < y + bh - 4); i++)
      Txt(cv, x2 + 6, y + 3 + rowH * (i + 1), g_log[i], CorTextoPrincipal(), MathMax(7, fs - 2));
  }

//--- AJUSTE DE ALTURA / ZOOM DO GRAFICO OPERACIONAL NATIVO CENTRAL --
void AjustarEscalaCentro()
  {
   if(!g_EscalaCentro || g_H <= 0) { ChartSetInteger(0, CHART_SCALEFIX, false); return; }
   int first = (int)ChartGetInteger(0, CHART_FIRST_VISIBLE_BAR), vis = (int)ChartGetInteger(0, CHART_VISIBLE_BARS);
   if(vis < 5) return;
   int r0 = MathMax(0, first - vis + 1); double hi[], lo[];
   if(CopyHigh(_Symbol, _Period, r0, vis, hi) <= 0 || CopyLow(_Symbol, _Period, r0, vis, lo) <= 0) return;
   double mx = hi[ArrayMaximum(hi)], mn = lo[ArrayMinimum(lo)], mg = MathMax(_Point * 20, (mx - mn) * 0.14);
   mx += mg; mn -= mg;
   double rng = (mx - mn) / MathMax(0.25, g_CenZoom);
   double mid = (mx + mn) / 2.0 + g_CenOff * (mx - mn);
   ChartSetInteger(0, CHART_SCALEFIX, true);
   ChartSetDouble(0, CHART_FIXED_MAX, mid + rng / 2.0);
   ChartSetDouble(0, CHART_FIXED_MIN, mid - rng / 2.0);
  }

void DesenharTudo()
  {
   if(!Geometria()) return;
   for(int p = 0; p < NPAN; p++)
     {
      if(!EnsureCanvas(p)) return;
      ObjectSetInteger(0, P + "CV" + IntegerToString(p), OBJPROP_TIMEFRAMES, g_ShowPanels ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
     }
   CriarAlcas();
   if(!g_ShowPanels) { ChartSetInteger(0, CHART_SCALEFIX, false); return; }

   DrawFractal(g_cv[0], g_pw[0], g_ph[0], g_btnBot[0], g_F[0], "A", 0);
   DrawFractal(g_cv[1], g_pw[1], g_ph[1], g_btnBot[1], g_F[1], "B", 1);
   DrawPanelQ5(g_cv[2], g_pw[2], g_ph[2], g_btnBot[2]);
   DrawPanelQ6_10s(g_cv[3], g_pw[3], g_ph[3], g_btnBot[3]);
   DrawBarraCentro(g_cv[4], g_pw[4], g_ph[4], g_btnBot[4]);

   for(int p = 0; p < NPAN; p++) g_cv[p].Update();
   AjustarEscalaCentro();
  }

//--- BOTOES (COM SEPARACAO HFT vs NORMAL NO QUADRANTE 5) ----------
void AddBtn(const int pan, const int grp, const string nome, const int w, const string texto)
  {
   if(g_nb >= NBTN_MAX) return;
   string obj = P + nome; ObjectCreate(0, obj, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w); ObjectSetInteger(0, obj, OBJPROP_YSIZE, 19);
   ObjectSetString(0, obj, OBJPROP_TEXT, texto); ObjectSetString(0, obj, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, 8); ObjectSetInteger(0, obj, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, C'35,39,46'); ObjectSetInteger(0, obj, OBJPROP_BORDER_COLOR, C'90,100,115');
   ObjectSetInteger(0, obj, OBJPROP_BACK, false); ObjectSetInteger(0, obj, OBJPROP_ZORDER, 110); ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
   g_bn[g_nb] = nome; g_bw[g_nb] = w; g_bg[g_nb] = grp; g_bp[g_nb] = pan; g_nb++;
  }

void OrganizarBotoes()
  {
   int bh = MathMax(17, (int)MathRound(19 * g_EscalaCont));
   int fs = MathMax(7, (int)MathRound((g_FonteAtual - 2) * g_EscalaCont));
   int xs[NPAN], ys[NPAN]; bool tem[NPAN];
   for(int p = 0; p < NPAN; p++) { xs[p] = 4; ys[p] = 4; tem[p] = false; }

   for(int i = 0; i < g_nb; i++)
     {
      string o = P + g_bn[i]; int p = g_bp[i];
      bool vis = (g_bg[i] == 0 || g_GrpOn[g_bg[i]]);
      if(!g_ShowPanels && g_bn[i] != "C_PNL") vis = false;
      if(!vis) { ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_NO_PERIODS); continue; }
      ObjectSetInteger(0, o, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);

      int bw = MathMax(22, (int)MathRound(g_bw[i] * g_EscalaCont));
      int need = (int)MathRound(StringLen(ObjectGetString(0, o, OBJPROP_TEXT)) * fs * 0.82) + 8;
      if(bw < need) bw = need;
      if(xs[p] + bw > g_pw[p] - 4 && xs[p] > 4) { xs[p] = 4; ys[p] += bh + 2; }
      ObjectSetInteger(0, o, OBJPROP_XDISTANCE, g_px[p] + xs[p]); ObjectSetInteger(0, o, OBJPROP_YDISTANCE, g_py[p] + ys[p]);
      ObjectSetInteger(0, o, OBJPROP_XSIZE, bw); ObjectSetInteger(0, o, OBJPROP_YSIZE, bh); ObjectSetInteger(0, o, OBJPROP_FONTSIZE, fs);
      xs[p] += bw + 2; tem[p] = true;
     }
   for(int p = 0; p < NPAN; p++) g_btnBot[p] = tem[p] ? (ys[p] + bh + 5) : 4;
  }

void AddFractalBtns(const int pan, const string pre)
  {
   AddBtn(pan, 0, pre + "_TF", 58, "TF"); AddBtn(pan, 0, pre + "_TFM", 30, "TF-"); AddBtn(pan, 0, pre + "_TFP", 30, "TF+");
   AddBtn(pan, 0, pre + "_QM", 22, "-"); AddBtn(pan, 0, pre + "_QV", 24, "5"); AddBtn(pan, 0, pre + "_QP", 22, "+");
   AddBtn(pan, 0, pre + "_OL", 22, "<"); AddBtn(pan, 0, pre + "_AT", 42, "ATUAL"); AddBtn(pan, 0, pre + "_OR", 22, ">");
   AddBtn(pan, 0, pre + "_MAC", 88, "CHEIO"); AddBtn(pan, 0, pre + "_PAV", 60, "PAVIO");
   AddBtn(pan, 0, pre + "_L1", 46, "-"); AddBtn(pan, 0, pre + "_L2", 46, "-"); AddBtn(pan, 0, pre + "_L3", 46, "-");
   AddBtn(pan, 0, pre + "_YM", 24, "Y-"); AddBtn(pan, 0, pre + "_YR", 44, "Y:1x"); AddBtn(pan, 0, pre + "_YP", 24, "Y+");
   AddBtn(pan, 0, pre + "_PAL", 60, "PAL 1");
  }

void CriarPainel()
  {
   g_nb = 0;
   AddFractalBtns(0, "A");
   AddFractalBtns(1, "B");

   // QUADRANTE 5 (DIREITA SUPERIOR): BOTOES SEPARADOS PARA HFT vs NORMAL
   AddBtn(2, 0, "Q_G1", 36, "SMC"); AddBtn(2, 0, "Q_G2", 36, "PAR"); AddBtn(2, 0, "Q_G3", 36, "ORD");
   AddBtn(2, 0, "Q_AUTO", 66, "AUTO: ON"); AddBtn(2, 0, "Q_MODO", 86, "MODO: NORMAL");
   AddBtn(2, 0, "Q_HBUY", 66, "HFT BUY"); AddBtn(2, 0, "Q_HSELL", 68, "HFT SELL");
   AddBtn(2, 0, "Q_NBUY", 72, "NORM BUY"); AddBtn(2, 0, "Q_NSELL", 74, "NORM SELL");
   AddBtn(2, 0, "Q_BE", 36, "0x0"); AddBtn(2, 0, "Q_TRL", 68, "ESCADA: ON"); AddBtn(2, 0, "Q_FECHAR", 78, "FECHAR TUDO");

   // Grupo 1 (SMC / Filtros)
   AddBtn(2, 1, "Q_FVG", 66, "FVG: ON"); AddBtn(2, 1, "Q_BRK", 66, "BRK: ON"); AddBtn(2, 1, "Q_FIB", 66, "FIBO: ON");
   AddBtn(2, 1, "Q_MTF", 60, "H1: ON"); AddBtn(2, 1, "Q_10S", 62, "10s: ON"); AddBtn(2, 1, "Q_HDG", 68, "HEDGE: ON");
   // Grupo 2 (Parametros Lote / Rajadas)
   AddBtn(2, 2, "Q_LM", 22, "L-"); AddBtn(2, 2, "Q_LV", 60, "LOTE 0.01"); AddBtn(2, 2, "Q_LP", 22, "L+");
   AddBtn(2, 2, "Q_RNM", 22, "N-"); AddBtn(2, 2, "Q_RNV", 62, "RAJ.N:1"); AddBtn(2, 2, "Q_RNP", 22, "N+");
   AddBtn(2, 2, "Q_RHM", 22, "H-"); AddBtn(2, 2, "Q_RHV", 62, "RAJ.H:3"); AddBtn(2, 2, "Q_RHP", 22, "H+");
   // Grupo 3 (Extras)
   AddBtn(2, 3, "Q_CANC", 82, "CANC. PEND"); AddBtn(2, 3, "Q_QD", 52, "QUAD-"); AddBtn(2, 3, "Q_QU", 52, "QUAD+");

   // QUADRANTE 6 (DIREITA INFERIOR - MICRO 10S)
   AddBtn(3, 0, "D_HA", 66, "10s HA: ON"); AddBtn(3, 0, "D_ST", 64, "SETAS");
   AddBtn(3, 0, "D_NM", 24, "N-"); AddBtn(3, 0, "D_NV", 38, "45"); AddBtn(3, 0, "D_NP", 24, "N+");
   AddBtn(3, 0, "D_M1", 42, "MA1"); AddBtn(3, 0, "D_M2", 42, "MA2"); AddBtn(3, 0, "D_M3", 42, "MA3");
   AddBtn(3, 0, "D_YM", 24, "Y-"); AddBtn(3, 0, "D_YR", 44, "Y:1x"); AddBtn(3, 0, "D_YP", 24, "Y+");

   // BARRA CENTRAL (CONTROLE DO GRAFICO OPERACIONAL, FONTES, FUNDOS E TROCA DE LADO)
   AddBtn(4, 0, "C_ESC", 82, "ESCALA FIXA"); AddBtn(4, 0, "C_GRD", 64, "GRADE: ON");
   AddBtn(4, 0, "C_BG", 82, "FUNDO: AZUL"); AddBtn(4, 0, "C_SWAP", 82, "TROCAR LADO");
   AddBtn(4, 0, "C_FM", 24, "F-"); AddBtn(4, 0, "C_FV", 58, "FONTE 10"); AddBtn(4, 0, "C_FP", 24, "F+");
   AddBtn(4, 0, "C_CM", 26, "C-"); AddBtn(4, 0, "C_CP", 26, "C+");
   AddBtn(4, 0, "C_CYM", 32, "CY-"); AddBtn(4, 0, "C_CYP", 32, "CY+");
   AddBtn(4, 0, "C_CU", 28, "C^"); AddBtn(4, 0, "C_CD", 28, "Cv");
   AddBtn(4, 0, "C_PNL", 78, "PAINEIS: ON");
  }

void SetBtn(const string nome, const string txt, const color bg) { ObjectSetString(0, P + nome, OBJPROP_TEXT, txt); ObjectSetInteger(0, P + nome, OBJPROP_BGCOLOR, bg); }

void TextosFractal(const string pre, FractalCfg &f)
  {
   color on = C'25,115,60', off = C'65,70,78';
   SetBtn(pre + "_TF", TFName(f.tf), f.tf == f.tfDef ? on : C'0,105,180');
   SetBtn(pre + "_QV", IntegerToString(f.qtd), C'35,39,46');
   SetBtn(pre + "_AT", "ATUAL", f.offset == 0 ? on : C'160,90,0');
   SetBtn(pre + "_MAC", f.cheio ? "CHEIO" : "CONTORNO", C'130,60,160');
   SetBtn(pre + "_PAV", f.pavio ? "PAVIO:ON" : "PAVIO:OFF", f.pavio ? on : off);
   for(int k = 0; k < 3; k++) { ENUM_TIMEFRAMES t = LayerTF(f.tf, k); SetBtn(pre + "_L" + IntegerToString(k + 1), (t == PERIOD_CURRENT) ? "-" : TFName(t) + (f.lay[k] ? ":ON" : ":OFF"), (t != PERIOD_CURRENT && f.lay[k]) ? C'0,110,170' : off); }
   SetBtn(pre + "_YR", StringFormat("Y:%.1fx", f.zoomY), C'35,39,46');
   SetBtn(pre + "_PAL", "PAL " + IntegerToString(f.palette + 1), C'60,60,100');
  }

void AtualizarTextos()
  {
   color on = C'25,115,60', off = C'65,70,78';
   TextosFractal("A", g_F[0]); TextosFractal("B", g_F[1]);

   SetBtn("Q_G1", "SMC", g_GrpOn[1] ? C'0,105,180' : off);
   SetBtn("Q_G2", "PAR", g_GrpOn[2] ? C'0,105,180' : off);
   SetBtn("Q_G3", "ORD", g_GrpOn[3] ? C'0,105,180' : off);
   SetBtn("Q_AUTO", g_AutoTrade ? "AUTO: ON" : "AUTO: OFF", g_AutoTrade ? C'22,140,65' : C'170,40,40');
   SetBtn("Q_MODO", g_ModoHFT ? "MODO: HFT" : "MODO: NORMAL", g_ModoHFT ? C'190,110,15' : C'0,110,175');
   SetBtn("Q_HBUY", "HFT BUY", C'200,115,10'); SetBtn("Q_HSELL", "HFT SELL", C'180,55,20');
   SetBtn("Q_NBUY", "NORM BUY", C'22,130,65'); SetBtn("Q_NSELL", "NORM SELL", C'175,40,45');
   SetBtn("Q_BE", "0x0", C'0,105,180');
   SetBtn("Q_TRL", g_TrailOn ? "ESCADA: ON" : "ESCADA: OFF", g_TrailOn ? on : off);
   SetBtn("Q_FECHAR", "FECHAR TUDO", C'150,35,35');

   SetBtn("Q_FVG", g_UseSweepFVG ? "FVG: ON" : "FVG: OFF", g_UseSweepFVG ? on : off);
   SetBtn("Q_BRK", g_UseBreaker ? "BRK: ON" : "BRK: OFF", g_UseBreaker ? on : off);
   SetBtn("Q_FIB", g_UseFiboSR ? "FIBO: ON" : "FIBO: OFF", g_UseFiboSR ? on : off);
   SetBtn("Q_MTF", g_UseMTF ? "H1: ON" : "H1: OFF", g_UseMTF ? on : off);
   SetBtn("Q_10S", g_Use10s ? "10s: ON" : "10s: OFF", g_Use10s ? on : off);
   SetBtn("Q_HDG", g_HedgeMode ? "HEDGE: ON" : "HEDGE: OFF", g_HedgeMode ? on : off);

   SetBtn("Q_LV", "LOTE " + DoubleToString(g_Lote, 2), C'35,39,46');
   SetBtn("Q_RNV", "RAJ.N:" + IntegerToString(g_RajNorm), C'35,39,46');
   SetBtn("Q_RHV", "RAJ.H:" + IntegerToString(g_RajHFT), C'35,39,46');

   SetBtn("D_HA", g_10sHA ? "10s HA: ON" : "10s HA: OFF", g_10sHA ? C'130,60,160' : off);
   SetBtn("D_ST", g_10sSetas ? "SETAS" : "S/SET", g_10sSetas ? on : off);
   SetBtn("D_NV", IntegerToString(g_Qtd10s), C'35,39,46');
   SetBtn("D_M1", "MA1", g_MaOn[0] ? C'0,110,130' : off); SetBtn("D_M2", "MA2", g_MaOn[1] ? C'150,120,0' : off); SetBtn("D_M3", "MA3", g_MaOn[2] ? C'130,40,130' : off);
   SetBtn("D_YR", StringFormat("Y:%.1fx", g_10Zoom), C'35,39,46');

   SetBtn("C_ESC", g_EscalaCentro ? "ESCALA FIXA" : "ESCALA LIVRE", g_EscalaCentro ? on : off);
   SetBtn("C_GRD", g_Grade ? "GRADE: ON" : "GRADE: OFF", g_Grade ? on : off);
   string bgTxt = (g_BgIdx == 0) ? "FUNDO: AZUL" : ((g_BgIdx == 1) ? "FUNDO: PRETO" : ((g_BgIdx == 2) ? "FUNDO: CLARO" : "FUNDO: TRANSP"));
   SetBtn("C_BG", bgTxt, C'60,60,100');
   SetBtn("C_SWAP", g_TrocarLados ? "LADO: DIR" : "LADO: ESQ", C'0,105,180');
   SetBtn("C_FV", "FONTE " + IntegerToString(g_FonteAtual), C'35,39,46');
   SetBtn("C_PNL", g_ShowPanels ? "PAINEIS: ON" : "PAINEIS: OFF", g_ShowPanels ? on : C'150,110,20');

   OrganizarBotoes();
  }

void FractalAction(FractalCfg &f, const string c)
  {
   if(c == "TF") { f.tf = f.tfDef; f.offset = 0; } else if(c == "TFM") { f.tf = NextBaseTF(f.tf, -1); f.offset = 0; } else if(c == "TFP") { f.tf = NextBaseTF(f.tf, +1); f.offset = 0; }
   else if(c == "QM") f.qtd = MathMax(1, f.qtd - 1); else if(c == "QP") f.qtd = MathMin(12, f.qtd + 1); else if(c == "OL") f.offset++; else if(c == "AT") f.offset = 0; else if(c == "OR") f.offset = MathMax(0, f.offset - 1);
   else if(c == "MAC") f.cheio = !f.cheio; else if(c == "PAV") f.pavio = !f.pavio; else if(c == "L1") f.lay[0] = !f.lay[0]; else if(c == "L2") f.lay[1] = !f.lay[1]; else if(c == "L3") f.lay[2] = !f.lay[2];
   else if(c == "YP") f.zoomY = MathMin(20.0, f.zoomY * 1.25); else if(c == "YM") f.zoomY = MathMax(0.4, f.zoomY / 1.25); else if(c == "YR") { f.zoomY = 1.0; f.panY = 0.0; }
   else if(c == "PAL") f.palette = (f.palette + 1) % 3;
  }

void TratarBotao(const string b)
  {
   string pre = StringSubstr(b, 0, 2);
   if(pre == "A_") { FractalAction(g_F[0], StringSubstr(b, 2)); return; }
   if(pre == "B_") { FractalAction(g_F[1], StringSubstr(b, 2)); return; }

   if(b == "Q_G1") g_GrpOn[1] = !g_GrpOn[1]; else if(b == "Q_G2") g_GrpOn[2] = !g_GrpOn[2]; else if(b == "Q_G3") g_GrpOn[3] = !g_GrpOn[3];
   else if(b == "Q_AUTO") { g_AutoTrade = !g_AutoTrade; AddLog(g_AutoTrade ? "AUTO ON" : "AUTO OFF"); }
   else if(b == "Q_MODO") { g_ModoHFT = !g_ModoHFT; AddLog(g_ModoHFT ? "Modo HFT 10s ativado" : "Modo NORMAL SMC ativado"); }
   else if(b == "Q_HBUY") DispararRajada(true, g_RajHFT, "HFT_MAN");
   else if(b == "Q_HSELL") DispararRajada(false, g_RajHFT, "HFT_MAN");
   else if(b == "Q_NBUY") DispararRajada(true, g_RajNorm, "NORM_MAN");
   else if(b == "Q_NSELL") DispararRajada(false, g_RajNorm, "NORM_MAN");
   else if(b == "Q_BE") BreakEvenTodas();
   else if(b == "Q_TRL") g_TrailOn = !g_TrailOn;
   else if(b == "Q_FECHAR") { FecharTudo(); AddLog("Todas as ordens encerradas"); }
   else if(b == "Q_FVG") g_UseSweepFVG = !g_UseSweepFVG; else if(b == "Q_BRK") g_UseBreaker = !g_UseBreaker;
   else if(b == "Q_FIB") g_UseFiboSR = !g_UseFiboSR; else if(b == "Q_MTF") g_UseMTF = !g_UseMTF;
   else if(b == "Q_10S") g_Use10s = !g_Use10s; else if(b == "Q_HDG") g_HedgeMode = !g_HedgeMode;
   else if(b == "Q_LP") g_Lote = NormLot(g_Lote + 0.01); else if(b == "Q_LM") g_Lote = NormLot(g_Lote - 0.01);
   else if(b == "Q_RNP") g_RajNorm = MathMin(15, g_RajNorm + 1); else if(b == "Q_RNM") g_RajNorm = MathMax(1, g_RajNorm - 1);
   else if(b == "Q_RHP") g_RajHFT = MathMin(20, g_RajHFT + 1); else if(b == "Q_RHM") g_RajHFT = MathMax(1, g_RajHFT - 1);
   else if(b == "Q_CANC") CancelarPendentes();
   else if(b == "Q_QU") { g_CustomDrag = false; g_PctEsq = MathMin(38.0, g_PctEsq + 2.0); g_PctDir = MathMin(42.0, g_PctDir + 2.0); }
   else if(b == "Q_QD") { g_CustomDrag = false; g_PctEsq = MathMax(18.0, g_PctEsq - 2.0); g_PctDir = MathMax(20.0, g_PctDir - 2.0); }

   else if(b == "D_HA") { g_10sHA = !g_10sHA; g_last10 = 0; Calc10s(); } else if(b == "D_ST") g_10sSetas = !g_10sSetas;
   else if(b == "D_NP") { g_Qtd10s = MathMin(120, g_Qtd10s + 5); g_last10 = 0; Calc10s(); } else if(b == "D_NM") { g_Qtd10s = MathMax(15, g_Qtd10s - 5); g_last10 = 0; Calc10s(); }
   else if(b == "D_M1") g_MaOn[0] = !g_MaOn[0]; else if(b == "D_M2") g_MaOn[1] = !g_MaOn[1]; else if(b == "D_M3") g_MaOn[2] = !g_MaOn[2];
   else if(b == "D_YP") g_10Zoom *= 1.25; else if(b == "D_YM") g_10Zoom /= 1.25; else if(b == "D_YR") g_10Zoom = 1.0;

   else if(b == "C_ESC") g_EscalaCentro = !g_EscalaCentro;
   else if(b == "C_GRD") g_Grade = !g_Grade;
   else if(b == "C_BG")  g_BgIdx = (g_BgIdx + 1) % 4;
   else if(b == "C_SWAP") { g_CustomDrag = false; g_TrocarLados = !g_TrocarLados; }
   else if(b == "C_FP")  { g_FonteAtual = MathMin(15, g_FonteAtual + 1); g_EscalaCont = MathMin(1.35, g_EscalaCont + 0.05); }
   else if(b == "C_FM")  { g_FonteAtual = MathMax(7, g_FonteAtual - 1); g_EscalaCont = MathMax(0.75, g_EscalaCont - 0.05); }
   else if(b == "C_CP")  { g_CustomDrag = false; g_PctBarCen = MathMin(50.0, g_PctBarCen + 4.0); }
   else if(b == "C_CM")  { g_CustomDrag = false; g_PctBarCen = MathMax(18.0, g_PctBarCen - 4.0); }
   else if(b == "C_CYP") { g_EscalaCentro = true; g_CenZoom = MathMin(5.0, g_CenZoom * 1.20); }
   else if(b == "C_CYM") { g_EscalaCentro = true; g_CenZoom = MathMax(0.30, g_CenZoom / 1.20); }
   else if(b == "C_CU")  { g_EscalaCentro = true; g_CenOff -= 0.12; } // Sobe os candles do grafico central
   else if(b == "C_CD")  { g_EscalaCentro = true; g_CenOff += 0.12; } // Desce os candles do grafico central
   else if(b == "C_PNL") g_ShowPanels = !g_ShowPanels;
  }

void Refresh() { AtualizarTextos(); DesenharTudo(); ChartRedraw(); }
void VerificarCliquesTestador() { for(int i = 0; i < g_nb; i++) { string obj = P + g_bn[i]; if(ObjectGetInteger(0, obj, OBJPROP_STATE)) { ObjectSetInteger(0, obj, OBJPROP_STATE, false); TratarBotao(g_bn[i]); Refresh(); } } }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_OBJECT_DRAG && (StringFind(sparam, P + "MOVE") == 0 || StringFind(sparam, P + "SIZE") == 0)) AtualizarAlcaArrastada(sparam);
   else if(id == CHARTEVENT_CHART_CHANGE && Geometria()) Refresh();
   else if(id == CHARTEVENT_OBJECT_CLICK && StringFind(sparam, P) == 0) { ObjectSetInteger(0, sparam, OBJPROP_STATE, false); TratarBotao(StringSubstr(sparam, StringLen(P))); Refresh(); }
  }

void InitFractal(FractalCfg &f, const ENUM_TIMEFRAMES tf, const int qtd, const bool cheio)
  {
   f.tf = tf; f.tfDef = tf; f.qtd = MathMax(1, MathMin(12, qtd)); f.offset = 0; f.palette = 0; f.opac = 230; f.gap = 8;
   f.fonte = InpFonteBase; f.cheio = cheio; f.pavio = true; f.s10 = false;
   f.lay[0] = true; f.lay[1] = true; f.lay[2] = false; f.zoomY = 1.0; f.panY = 0.0;
  }

void Passo()
  {
   datetime b0 = iTime(_Symbol, _Period, 0);
   if(b0 != g_lastBar)
     {
      g_lastBar = b0;
      AtualizarIndicadores();
      EscanearSetupsSMC();
      PlotarSetupsNoGrafico();
     }
   Calc10s();
   CalcVotacao();
   GerenciarEscadaUSD();
   ProcessarAutomacao();
  }

int OnInit()
  {
   if(InpContaPermitida > 0 && AccountInfoInteger(ACCOUNT_LOGIN) != InpContaPermitida) return INIT_FAILED;
   trade.SetExpertMagicNumber(InpMagic); trade.SetDeviationInPoints(InpSlippage); trade.SetTypeFillingBySymbol(_Symbol);

   g_AutoTrade = InpAuto; g_ModoHFT = InpModoHFTInicial; g_Lote = NormLot(InpLoteInicial);
   g_AlvoUSD = InpAlvoUSD; g_HedgeMode = InpPermitirHedge; g_TrailOn = InpEscadaUSDAtiva;
   g_RajNorm = MathMax(1, InpRajadaNormal); g_RajHFT = MathMax(1, InpRajadaHFT);
   g_PctEsq = InpLarguraEsqPct; g_PctDir = InpLarguraDirPct; g_PctDirSup = InpAlturaDirSupPct; g_PctBarCen = InpAlturaBarraCenPct;
   g_FonteAtual = InpFonteBase; g_EscalaCont = InpFatorConteudo;
   g_Qtd10s = MathMax(15, MathMin(120, InpQtdCandles10s));
   g_MaOn[0] = true; g_MaOn[1] = true; g_MaOn[2] = true;
   g_GrpOn[0] = true; g_GrpOn[1] = false; g_GrpOn[2] = false; g_GrpOn[3] = false;

   InitFractal(g_F[0], InpA_TF, InpA_Qtd, true);
   InitFractal(g_F[1], InpB_TF, InpB_Qtd, false);

   ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, clrBlack);
   ChartSetInteger(0, CHART_COLOR_CANDLE_BULL, C'22,163,74');
   ChartSetInteger(0, CHART_COLOR_CANDLE_BEAR, C'220,38,38');
   ChartSetInteger(0, CHART_SHOW_PRICE_SCALE, true);
   ChartSetInteger(0, CHART_SHOW_DATE_SCALE, true);
   ChartSetInteger(0, CHART_SHOW_TRADE_LEVELS, true);
   ChartSetInteger(0, CHART_SHOW_TRADE_HISTORY, true);
   ChartSetInteger(0, CHART_SHIFT, true);
   ChartSetDouble(0, CHART_SHIFT_SIZE, 34.0);

   if(!Geometria()) { g_W = 1280; g_H = 800; }
   for(int p = 0; p < NPAN; p++) EnsureCanvas(p);
   CriarPainel(); AtualizarIndicadores(); EscanearSetupsSMC(); PlotarSetupsNoGrafico(); Calc10s(); CalcVotacao();
   AddLog("V25 MASTER iniciado | Escada USD ativa");
   EventSetMillisecondTimer(350); Refresh();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   for(int p = 0; p < NPAN; p++) if(g_cvOk[p]) g_cv[p].Destroy();
   ObjectsDeleteAll(0, P);
   ChartSetInteger(0, CHART_SCALEFIX, false);
   ChartRedraw();
  }

void OnTick()
  {
   if(MQLInfoInteger(MQL_TESTER)) VerificarCliquesTestador();
   Passo();
   if(MQLInfoInteger(MQL_TESTER)) { ulong now = GetTickCount(); if(now - g_lastDraw > 300) { g_lastDraw = now; Refresh(); } }
  }

void OnTimer() { Passo(); Refresh(); }
//+------------------------------------------------------------------+