//+------------------------------------------------------------------+
//|                       MATRIOSHKA_MISTO_V19.mq5                   |
//|  Boneca Russa Matrioshka MISTO - Fabiano Correia Pires Monteiro  |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka MISTO V19 - Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "19.00"
#property description "3 motores independentes - Estrutura/Amorim + Sweep-FVG + Micro 10s"

#include <Canvas\Canvas.mqh>
#include <Trade\Trade.mqh>

#define NBTN_MAX 200
#define NVOTOS   12
#define NPAN     3
#define NLOG     6

enum ENUM_MA_TIPO { MA_SMA = 0, MA_EMA = 1, MA_RMA = 2, MA_WMA = 3 };

//--- INPUTS ---------------------------------------------------------
input group "=== IDENTIDADE E LICENCA ==="
input ulong    InpMagic          = 20260101;
input long     InpContaPermitida = 0;
input string   InpAutor          = "Fabiano Correia Pires Monteiro";
input string   InpEmail          = "cpm.fabiano@gmail.com";
input datetime InpLicencaExpira  = D'2027.01.01 00:00';

input group "=== LAYOUT ==="
input double InpAltA_Pct = 60.0;

input group "=== MOTOR A - ESTRUTURA (AMORIM) ==="
input ENUM_TIMEFRAMES InpA_TF = PERIOD_M5;
input int    InpA_Qtd = 6;
input bool   InpA_Use = true;
input double InpA_Lote = 0.01;
input double InpA_AlvoUSD = 5.0;
input double InpA_StopUSD = 2.0;
input int    InpA_CooldownMs = 400;

input group "=== MOTOR B - SWEEP + FVG (LIQUIDEZ) ==="
input ENUM_TIMEFRAMES InpB_TF = PERIOD_M5;
input int    InpB_Qtd = 6;
input bool   InpB_Use = true;
input double InpB_Lote = 0.01;
input double InpB_AlvoUSD = 5.0;
input double InpB_StopUSD = 2.0;
input int    InpB_CooldownMs = 400;

input group "=== MOTOR C - MICRO 10s (TIMING) ==="
input int    InpC_Qtd10s = 45;
input bool   InpC_Use = true;
input double InpC_Lote = 0.01;
input double InpC_AlvoUSD = 2.0;
input double InpC_StopUSD = 1.0;
input int    InpC_CooldownMs = 800;
input double InpC_ForcaMin = 70.0;

input group "=== ESTRATEGIA COMPARTILHADA ==="
input int             InpEstr_Piv       = 3;
input int             InpEstr_Lookback  = 300;
input double          InpEstr_BodyMult  = 1.8;
input int             InpEstr_MaxZonas  = 6;
input double          InpRRmin          = 2.5;
input double          InpSLBufferATR    = 0.15;
input ENUM_TIMEFRAMES InpFVG_HTF        = PERIOD_H4;
input int             InpFVG_Lookback   = 200;
input double          InpFVG_BodyMult   = 1.6;
input double          InpFVG_MinGapPts  = 2.0;
input int             InpFVG_SweepBars  = 12;
input double          InpFVG_DispMult   = 1.5;
input int             InpFVG_ExpireBars = 60;

input group "=== GATE OPERACIONAL ==="
input bool   InpExigirSincronia   = true;
input double InpMargemReservaPct  = 20.0;
input double InpMargemMinimaUSD   = 50.0;
input int    InpMaxPos            = 4;
input int    InpMaxPend           = 8;
input double InpMaxSpreadPts      = 150;
input double InpSpreadAssumido  = 100.0;  // custo minimo assumido (pts): faz o testador pagar o mesmo pedagio do real
input double InpTPvsSpreadMin   = 20.0;   // (TP+SL) minimo em multiplos do spread efetivo
input double InpPerdaMaxUSD       = 15.0;
input double InpPerdaMaxDiaUSD    = 10.0;  // trava de perda do DIA por instancia (0 = desligada)
input int    InpMaxPosTotal       = 2;     // teto de posicoes somando os 3 motores (risco correlacionado)
input double InpMetaDisparoUSD    = 3.00;
input double InpTravaLucroUSD     = 1.00;
input bool   InpDeixarLucroCorrer = true;
input int    InpSlippage          = 150;
/* linhas residuais desativadas
input double InpSpreadAssumido  = 100.0;  // custo minimo assumido (pts): faz o testador pagar o mesmo pedagio do real
input double InpTPvsSpreadMin   = 20.0;   // (TP+SL) minimo em multiplos do spread efetivo

*/
input group "=== INDICADORES ==="
input double InpUtKey        = 3.0;
input int    InpUtAtr        = 10;
input int    InpMediaVol     = 25;
input double InpForcaMin     = 52.0;
input double InpExtremoForca = 70.0;
input double InpInerciaATR   = 0.30;

input group "=== MICRO 10s ==="
input int    InpSegundos10s = 10;
input bool   Inp10sHA       = true;
input bool   Inp10sSetas    = true;

input group "=== VISUAL ==="
input int    InpFonte       = 10;
input color  InpCorBorda    = C'75,90,115';
input bool   InpOcultarMT   = true;

//--- STRUCTS --------------------------------------------------------
struct Bar10 { datetime time; double open, high, low, close; long vol; };
struct ZonaDS { double top, bot; datetime t; int tipo; bool ativo; int toques; };
struct FVGbox { double top, bot; datetime t; int dir; bool touched; bool used; int idades; };

struct Eng
  {
   ENUM_TIMEFRAMES tf; int qtd; bool use;
   double lote, alvoUSD, stopUSD; int cd; ulong lastMs; int magic;
   int trend, zonaSig, fvgSig, htfDir;
   double vLow, vHigh, lastPH, lastPL;
   double zTop, zBot, zAlvo, fTop, fBot, fAlvo;
   double atr, trail; int utPos; bool sigBuy, sigSell;
   double fC, fV, vol, cfC, cfV, cvol; string cls; color clsCor;
   ZonaDS zonas[]; FVGbox fvgs[];
   int vBuy, vSell, vN; string vNome[NVOTOS]; int vVal[NVOTOS]; string decisao;
   string status; datetime lastBar, lastTradeBar;
   bool metaArmada; double pico;
  };

//--- GLOBAIS --------------------------------------------------------
CCanvas  g_cv[NPAN];
CTrade   trade;
string   P = "MST19_" + IntegerToString(ChartID()) + "_";
bool     g_cvOk[NPAN];
int      g_px[NPAN], g_py[NPAN], g_pw[NPAN], g_ph[NPAN], g_btnBot[NPAN];
int      g_W = 0, g_H = 0, g_FontPainel = 10;
bool     g_Grade = true, g_ShowAssin = true;
int      g_Foco = 0;
string   g_NomeMotor[3] = {"A", "B", "C"};
ENUM_TIMEFRAMES g_Base[7] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_H1, PERIOD_H4, PERIOD_D1, PERIOD_W1};

string   g_bn[NBTN_MAX];
int      g_bw[NBTN_MAX], g_bp[NBTN_MAX], g_nb = 0;
string   g_log[NLOG];

Eng      g_E[3];
string   g_UltRet = "--";

double   g10o[], g10h[], g10l[], g10c[], g10tr[], g10atr[];
bool     g10buy[], g10sell[];
long     g10vol[];
int      g10n = 0, g_10sDir = 0;
ulong    g_last10 = 0, g_lastDraw = 0;

//--- UTILITARIOS ----------------------------------------------------
double ClampVal(double v, double mn, double mx) { return MathMax(mn, MathMin(mx, v)); }
string TFName(const ENUM_TIMEFRAMES tf) { string s = EnumToString(tf); StringReplace(s, "PERIOD_", ""); return s; }
int  BaseIdx(const ENUM_TIMEFRAMES tf) { for(int i = 0; i < 7; i++) if(g_Base[i] == tf) return i; return -1; }
ENUM_TIMEFRAMES NextBaseTF(const ENUM_TIMEFRAMES tf, const int dir)
  { int i = BaseIdx(tf); if(i < 0) i = 1; i = MathMax(0, MathMin(6, i + dir)); return g_Base[i]; }

datetime AgoraChart() { datetime t = TimeCurrent(); if(t <= 0) t = iTime(_Symbol, PERIOD_M1, 0); return t; }

int PrecoY(double p, double pMax, double pMin, int topY, int botY)
  { if(pMax <= pMin) return (topY + botY) / 2;
    int y = topY + (int)MathRound(((pMax - p) / (pMax - pMin)) * (botY - topY));
    return MathMax(topY, MathMin(botY, y)); }

string TempoRestante(ENUM_TIMEFRAMES tf)
  { datetime t0 = iTime(_Symbol, tf, 0); int rest = (int)((t0 + PeriodSeconds(tf)) - AgoraChart());
    if(rest < 0) rest = 0; int h = rest / 3600, m = (rest % 3600) / 60, s = rest % 60;
    return (h > 0) ? StringFormat("%02d:%02d:%02d", h, m, s) : StringFormat("%02d:%02d", m, s); }

bool LicencaOk() { return (TimeCurrent() < InpLicencaExpira); }
int  DiasLicenca() { return (int)((InpLicencaExpira - TimeCurrent()) / 86400); }
bool ContaOk() { return (InpContaPermitida <= 0 || AccountInfoInteger(ACCOUNT_LOGIN) == InpContaPermitida); }

void AddLog(const string s) { for(int i = NLOG - 1; i > 0; i--) g_log[i] = g_log[i - 1];
    g_log[0] = TimeToString(TimeCurrent(), TIME_SECONDS) + "  " + s; }

double DistMoney(const double lot, const double usd)
  { double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
    double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
    if(tv <= 0 || ts <= 0 || lot <= 0) return _Point * 200;
    return (usd / (lot * tv)) * ts; }

double NormLot(double l)
  { double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
    double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
    double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
    if(st <= 0) st = 0.01; if(mn <= 0) mn = 0.01; if(mx <= 0) mx = 100.0;
    l = MathFloor(l / st + 1e-9) * st; return NormalizeDouble(MathMax(mn, MathMin(mx, l)), 8); }

void BuildATR(const MqlRates &r[], const int n, double &atr[], const int period)
  { ArrayResize(atr, n); ArrayInitialize(atr, 0.0); double run = 0.0;
    for(int i = 1; i < n; i++)
      { double tr = MathMax(r[i].high - r[i].low, MathMax(MathAbs(r[i].high - r[i - 1].close), MathAbs(r[i].low - r[i - 1].close)));
        if(i <= period) { run += tr; if(i == period) atr[i] = run / period; }
        else atr[i] = (atr[i - 1] * (period - 1) + tr) / period; } }

//--- GATE -----------------------------------------------------------
bool TerminalSincronizado()
  {
   if(!TerminalInfoInteger(TERMINAL_CONNECTED))     return false;
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return false;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))           return false;
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))   return false;
   if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))    return false;
   ENUM_SYMBOL_TRADE_MODE tm = (ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   return !(tm == SYMBOL_TRADE_MODE_DISABLED || tm == SYMBOL_TRADE_MODE_CLOSEONLY);
  }

double SpreadRealPts()
  { double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    if(ask <= 0 || bid <= 0) return 999999.0;
    return (ask - bid) / _Point; }

double SpreadEfetivoPts()
  { // custo de giro usado no gate e no piso de TP: nunca abaixo de InpSpreadAssumido,
    // para que o testador pague o mesmo pedagio que o mercado real cobra
    return MathMax(SpreadRealPts(), MathMax(0.0, InpSpreadAssumido)); }

bool MargemOk(const ENUM_ORDER_TYPE ot, const double lot, const double price)
  {
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(lot < vmin || lot > vmax || price <= 0.0) return false;
   double margem = 0.0;
   if(!OrderCalcMargin(ot, _Symbol, lot, price, margem)) return false;
   double livre = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   return (livre - margem) >= (InpMargemMinimaUSD + livre * (InpMargemReservaPct / 100.0));
  }

bool PodeEnviar(const ENUM_ORDER_TYPE ot, const double lot, const double price)
  {
   if(!LicencaOk() || !ContaOk()) return false;
   if(InpExigirSincronia && !TerminalSincronizado()) return false;
   if(SpreadEfetivoPts() > InpMaxSpreadPts) return false;
   return MargemOk(ot, lot, price);
  }

//--- POSICOES / PENDENTES -------------------------------------------
int ContarPosicoes(const int magic)
  { int c = 0; for(int i = 0; i < PositionsTotal(); i++)
      { ulong tk = PositionGetTicket(i);
        if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (int)PositionGetInteger(POSITION_MAGIC) == magic) c++; }
    return c; }

int ContarPendentes(const int magic)
  { int c = 0; for(int i = 0; i < OrdersTotal(); i++)
      { ulong tk = OrderGetTicket(i);
        if(tk > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && (int)OrderGetInteger(ORDER_MAGIC) == magic) c++; }
    return c; }

double LucroEA(const int magic)
  { double t = 0.0; for(int i = 0; i < PositionsTotal(); i++)
      { ulong tk = PositionGetTicket(i);
        if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (int)PositionGetInteger(POSITION_MAGIC) == magic)
           t += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP); }
    return t; }

double PerdaDiaUSD(const int magic)
  { // resultado JA REALIZADO hoje para este magic: e o unico jeito de a trava diaria nao zerar quando fica flat
    MqlDateTime dt; TimeToStruct(AgoraChart(), dt);
    dt.hour = 0; dt.min = 0; dt.sec = 0;
    datetime ini = StructToTime(dt);
    if(!HistorySelect(ini, ini + 86400)) return 0.0;
    double soma = 0.0;
    for(int i = 0; i < HistoryDealsTotal(); i++)
      { ulong tk = HistoryDealGetTicket(i);
        if(tk == 0) continue;
        if(HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
        if((int)HistoryDealGetInteger(tk, DEAL_MAGIC) != magic) continue;
        ENUM_DEAL_ENTRY en = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(tk, DEAL_ENTRY);
        if(en != DEAL_ENTRY_OUT && en != DEAL_ENTRY_OUT_BY) continue;
        soma += HistoryDealGetDouble(tk, DEAL_PROFIT) + HistoryDealGetDouble(tk, DEAL_SWAP) + HistoryDealGetDouble(tk, DEAL_COMMISSION); }
    return soma; }

int PosicoesDaInstancia()
  { // os 3 motores apostam no MESMO ativo: o risco tem de ser somado, nao contado por motor
    int c = 0; for(int i = 0; i < PositionsTotal(); i++)
      { ulong tk = PositionGetTicket(i);
        if(tk <= 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
        int mg = (int)PositionGetInteger(POSITION_MAGIC);
        if(mg >= (int)InpMagic && mg <= (int)InpMagic + 2) c++; }
    return c; }

void FecharTudo(const int magic)
  { for(int i = PositionsTotal() - 1; i >= 0; i--)
      { ulong tk = PositionGetTicket(i);
        if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (int)PositionGetInteger(POSITION_MAGIC) == magic) trade.PositionClose(tk); } }

void CancelarPendentes(const int magic)
  { for(int i = OrdersTotal() - 1; i >= 0; i--)
      { ulong tk = OrderGetTicket(i);
        if(tk > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && (int)OrderGetInteger(ORDER_MAGIC) == magic) trade.OrderDelete(tk); } }

//--- MOTOR A: ESTRUTURA + ZONAS (FELIPE AMORIM) ---------------------
void CalcEstrutura(int idx)
  {
   g_E[idx].zonaSig = 0;
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, g_E[idx].tf, 1, InpEstr_Lookback, r);
   if(n < InpEstr_Piv * 4 + 30) return;
   int d = MathMax(1, InpEstr_Piv);
   double atr[]; BuildATR(r, n, atr, 14);
   g_E[idx].atr = atr[n - 1];
   double somaB = 0; for(int i = 1; i < n; i++) somaB += MathAbs(r[i].close - r[i].open);
   double avgB = somaB / MathMax(1, n - 1);

   int dir = 0; double lastPH = 0, lastPL = 0, vLow = 0, vHigh = 0;
   for(int i = d; i < n - d; i++)
     {
      bool ph = true, pl = true;
      for(int o = 1; o <= d; o++)
        { if(r[i].high <= r[i - o].high || r[i].high < r[i + o].high) ph = false;
          if(r[i].low  >= r[i - o].low  || r[i].low  >  r[i + o].low) pl = false; }
      if(ph && (dir >= 0) && r[i].high > lastPH) { lastPH = r[i].high; if(dir == 0) dir = 1; if(lastPL > 0) vLow = lastPL; }
      if(pl && (dir <= 0) && r[i].low  < lastPL) { lastPL = r[i].low;  if(dir == 0) dir = -1; if(lastPH > 0) vHigh = lastPH; }
      if(dir == 1  && vLow  > 0 && r[i].close < vLow)  { dir = -1; vHigh = lastPH; vLow = 0; }
      if(dir == -1 && vHigh > 0 && r[i].close > vHigh) { dir = 1;  vLow  = lastPL; vHigh = 0; }
     }
   g_E[idx].trend = dir; g_E[idx].vLow = vLow; g_E[idx].vHigh = vHigh; g_E[idx].lastPH = lastPH; g_E[idx].lastPL = lastPL;

   ArrayResize(g_E[idx].zonas, 0);
   for(int i = d + 1; i < n - 1; i++)
     {
      if(atr[i] <= 0) continue;
      double corpo = r[i].close - r[i].open;
      bool bull = (corpo >= avgB * InpEstr_BodyMult && (r[i].high - r[i].low) >= atr[i] * 1.2);
      bool bear = (corpo <= -avgB * InpEstr_BodyMult && (r[i].high - r[i].low) >= atr[i] * 1.2);
      if(!bull && !bear) continue;
      int tipo = bull ? 1 : -1;
      double zt = r[i - 1].high, zb = r[i - 1].low;
      if(zt - zb <= 0) continue;
      bool dup = false;
      for(int k = 0; k < ArraySize(g_E[idx].zonas); k++)
         if(g_E[idx].zonas[k].tipo == tipo && !(zt < g_E[idx].zonas[k].bot || zb > g_E[idx].zonas[k].top)) { dup = true; break; }
      if(dup || ArraySize(g_E[idx].zonas) >= InpEstr_MaxZonas) continue;
      int s = ArraySize(g_E[idx].zonas); ArrayResize(g_E[idx].zonas, s + 1);
      g_E[idx].zonas[s].top = zt; g_E[idx].zonas[s].bot = zb; g_E[idx].zonas[s].t = r[i - 1].time;
      g_E[idx].zonas[s].tipo = tipo; g_E[idx].zonas[s].ativo = true; g_E[idx].zonas[s].toques = 0;
     }

   double c0 = r[n - 1].close, h0 = r[n - 1].high, l0 = r[n - 1].low;
   for(int z = 0; z < ArraySize(g_E[idx].zonas); z++)
     {
      if(!g_E[idx].zonas[z].ativo) continue;
      if(g_E[idx].zonas[z].tipo > 0)
        {
         if(c0 < g_E[idx].zonas[z].bot) { g_E[idx].zonas[z].ativo = false; continue; }
         if(l0 <= g_E[idx].zonas[z].top && c0 > g_E[idx].zonas[z].top && g_E[idx].trend > 0)
           { g_E[idx].zonaSig = 1; g_E[idx].zTop = g_E[idx].zonas[z].top; g_E[idx].zBot = g_E[idx].zonas[z].bot;
             g_E[idx].zAlvo = (g_E[idx].lastPH > c0) ? g_E[idx].lastPH : c0 + atr[n - 1] * 3.0; g_E[idx].zonas[z].toques++; }
        }
      else
        {
         if(c0 > g_E[idx].zonas[z].top) { g_E[idx].zonas[z].ativo = false; continue; }
         if(h0 >= g_E[idx].zonas[z].bot && c0 < g_E[idx].zonas[z].bot && g_E[idx].trend < 0)
           { g_E[idx].zonaSig = -1; g_E[idx].zTop = g_E[idx].zonas[z].top; g_E[idx].zBot = g_E[idx].zonas[z].bot;
             g_E[idx].zAlvo = (g_E[idx].lastPL > 0 && g_E[idx].lastPL < c0) ? g_E[idx].lastPL : c0 - atr[n - 1] * 3.0; g_E[idx].zonas[z].toques++; }
        }
     }
  }

//--- MOTOR B: SWEEP + CHoCH + FVG + TP LIQUIDEZ ---------------------
bool SweptLiquidity(const MqlRates &r[], const int i, const int dir)
  {
   int lb = MathMax(3, InpFVG_SweepBars); int ini = MathMax(1, i - 1 - lb);
   if(i - 3 < ini) return false;
   double base = (dir > 0) ? DBL_MAX : -DBL_MAX;
   for(int k = ini; k <= i - 3; k++) if(dir > 0) base = MathMin(base, r[k].low); else base = MathMax(base, r[k].high);
   for(int k = i - 2; k <= i - 1; k++)
     { if(dir > 0 && r[k].low < base && r[k].close > base) return true;
       if(dir < 0 && r[k].high > base && r[k].close < base) return true; }
   return false;
  }

double UltimoTopo(const MqlRates &r[], const int n) { double h = 0; for(int i = MathMax(0, n - 40); i < n; i++) if(r[i].high > h) h = r[i].high; return h; }
double UltimoFundo(const MqlRates &r[], const int n) { double l = 0; for(int i = MathMax(0, n - 40); i < n; i++) if(l == 0 || r[i].low < l) l = r[i].low; return l; }

void CalcFVG(int idx)
  {
   g_E[idx].fvgSig = 0;
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, g_E[idx].tf, 1, InpFVG_Lookback, r);
   if(n < 40) return;
   double hc[]; int nh = CopyClose(_Symbol, InpFVG_HTF, 1, 30, hc);
   if(nh >= 25) { double a = 2.0 / 21.0, em = hc[0]; for(int i = 1; i < nh; i++) em = hc[i] * a + em * (1.0 - a);
                  g_E[idx].htfDir = (hc[nh - 1] > em) ? 1 : ((hc[nh - 1] < em) ? -1 : g_E[idx].htfDir); }
   double somaB = 0; for(int i = 1; i < n; i++) somaB += MathAbs(r[i].close - r[i].open);
   double avgB = somaB / MathMax(1, n - 1);
   double atr[]; BuildATR(r, n, atr, 14);

   for(int i = 2; i < n; i++)
     {
      if(atr[i - 1] <= 0) continue;
      double corpo = r[i - 1].close - r[i - 1].open;
      if(MathAbs(corpo) < avgB * InpFVG_BodyMult || MathAbs(corpo) < atr[i - 1] * 0.8) continue;
      double ft = 0, fb = 0; int fdir = 0;
      if(corpo > 0 && r[i].low > r[i - 2].high + _Point * InpFVG_MinGapPts && g_E[idx].htfDir >= 0 && SweptLiquidity(r, i, 1))
        { ft = r[i].low; fb = r[i - 2].high; fdir = 1; }
      else if(corpo < 0 && r[i].high < r[i - 2].low - _Point * InpFVG_MinGapPts && g_E[idx].htfDir <= 0 && SweptLiquidity(r, i, -1))
        { ft = r[i - 2].low; fb = r[i].high; fdir = -1; }
      if(fdir == 0) continue;
      bool dup = false;
      for(int k = 0; k < ArraySize(g_E[idx].fvgs); k++)
         if(g_E[idx].fvgs[k].dir == fdir && MathAbs((long)(g_E[idx].fvgs[k].t - r[i].time)) < PeriodSeconds(g_E[idx].tf) * 2) { dup = true; break; }
      if(dup) continue;
      int s = ArraySize(g_E[idx].fvgs);
      if(s >= 8) { for(int k = 0; k < s - 1; k++) g_E[idx].fvgs[k] = g_E[idx].fvgs[k + 1]; s--; ArrayResize(g_E[idx].fvgs, s); }
      ArrayResize(g_E[idx].fvgs, s + 1);
      g_E[idx].fvgs[s].top = ft; g_E[idx].fvgs[s].bot = fb; g_E[idx].fvgs[s].t = r[i].time; g_E[idx].fvgs[s].dir = fdir;
      g_E[idx].fvgs[s].touched = false; g_E[idx].fvgs[s].used = false; g_E[idx].fvgs[s].idades = 0;
     }

   for(int k = 0; k < ArraySize(g_E[idx].fvgs); k++)
     {
      if(g_E[idx].fvgs[k].used) continue;
      g_E[idx].fvgs[k].idades++;
      if(g_E[idx].fvgs[k].idades > InpFVG_ExpireBars) { g_E[idx].fvgs[k].used = true; continue; }
      double top = g_E[idx].fvgs[k].top, bot = g_E[idx].fvgs[k].bot, corpo = r[n - 1].close - r[n - 1].open;
      if(g_E[idx].fvgs[k].dir > 0)
        {
         if(r[n - 1].close < bot) { g_E[idx].fvgs[k].used = true; continue; }
         if(!g_E[idx].fvgs[k].touched && r[n - 1].low <= top) g_E[idx].fvgs[k].touched = true;
         if(g_E[idx].fvgs[k].touched && corpo >= avgB * InpFVG_DispMult && r[n - 1].close > top && g_E[idx].htfDir > 0)
           { g_E[idx].fvgSig = 1; g_E[idx].fTop = top; g_E[idx].fBot = bot; g_E[idx].fAlvo = UltimoTopo(r, n); g_E[idx].fvgs[k].used = true; }
        }
      else
        {
         if(r[n - 1].close > top) { g_E[idx].fvgs[k].used = true; continue; }
         if(!g_E[idx].fvgs[k].touched && r[n - 1].high >= bot) g_E[idx].fvgs[k].touched = true;
         if(g_E[idx].fvgs[k].touched && corpo <= -avgB * InpFVG_DispMult && r[n - 1].close < bot && g_E[idx].htfDir < 0)
           { g_E[idx].fvgSig = -1; g_E[idx].fTop = top; g_E[idx].fBot = bot; g_E[idx].fAlvo = UltimoFundo(r, n); g_E[idx].fvgs[k].used = true; }
        }
     }
  }

//--- UT + FORCA -----------------------------------------------------
void CalcUTForca(int idx)
  {
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, g_E[idx].tf, 0, 120, r);
   if(n < InpUtAtr + 30) return;
   double atr[], trail[]; int pos[];
   ArrayResize(atr, n); ArrayResize(trail, n); ArrayResize(pos, n);
   BuildATR(r, n, atr, InpUtAtr);
   for(int t = 0; t < n; t++)
     {
      double nLoss = InpUtKey * atr[t];
      if(t == 0) { trail[0] = r[0].close - nLoss; pos[0] = 0; }
      else
        {
         double tp = trail[t - 1], sp = r[t - 1].close, s = r[t].close, tl;
         if(s > tp && sp > tp) tl = MathMax(tp, s - nLoss);
         else if(s < tp && sp < tp) tl = MathMin(tp, s + nLoss);
         else if(s > tp) tl = s - nLoss; else tl = s + nLoss;
         trail[t] = tl;
         if(sp < tp && s > tp) pos[t] = 1; else if(sp > tp && s < tp) pos[t] = -1; else pos[t] = pos[t - 1];
        }
     }
   int c = n - 2;
   g_E[idx].utPos = pos[c]; g_E[idx].trail = trail[c];
   g_E[idx].sigBuy  = (r[c - 1].close < trail[c - 1] && r[c].close > trail[c]);
   g_E[idx].sigSell = (trail[c - 1] < r[c - 1].close && trail[c] > r[c].close);

   MqlRates q[]; ArraySetAsSeries(q, true);
   int nq = CopyRates(_Symbol, g_E[idx].tf, 0, InpMediaVol + 2, q);
   if(nq < InpMediaVol + 2) return;
   for(int sh = 0; sh < 2; sh++)
     {
      double soma = 0; for(int k = sh + 1; k <= sh + InpMediaVol; k++) soma += (double)q[k].tick_volume;
      double med = soma / InpMediaVol, rng = MathMax(_Point, q[sh].high - q[sh].low);
      double corpo = q[sh].close - q[sh].open, pc = corpo / rng;
      double clv = ((q[sh].close - q[sh].low) - (q[sh].high - q[sh].close)) / rng;
      double vr = (med > 0.0) ? (double)q[sh].tick_volume / med : 1.0;
      double base = 50.0 + pc * 30.0 + clv * 20.0;
      if(vr > 1.2) { if(pc > 0) base += MathMin(15.0, (vr - 1.0) * 10.0); else if(pc < 0) base -= MathMin(15.0, (vr - 1.0) * 10.0); }
      double fc = ClampVal(base, 5.0, 95.0);
      if(sh == 0)
        {
         g_E[idx].fC = fc; g_E[idx].fV = 100.0 - fc; g_E[idx].vol = vr;
         double atrE = (g_E[idx].atr > 0) ? g_E[idx].atr : rng;
         if(rng <= InpInerciaATR * atrE || MathAbs(corpo) / rng < 0.12) { g_E[idx].cls = "INERCIA"; g_E[idx].clsCor = C'230,190,65'; }
         else if(fc >= 75.0) { g_E[idx].cls = "CONTROLE C."; g_E[idx].clsCor = C'0,220,135'; }
         else if(g_E[idx].fV >= 75.0) { g_E[idx].cls = "CONTROLE V."; g_E[idx].clsCor = C'245,60,75'; }
         else { g_E[idx].cls = "EQUILIBRIO"; g_E[idx].clsCor = clrSilver; }
        }
      else { g_E[idx].cfC = fc; g_E[idx].cfV = 100.0 - fc; g_E[idx].cvol = vr; }
     }
  }

void AddVoto(int idx, const string nome, const int v, const int peso)
  {
   if(peso <= 0 || g_E[idx].vN >= NVOTOS) return;
   g_E[idx].vNome[g_E[idx].vN] = nome; g_E[idx].vVal[g_E[idx].vN] = v; g_E[idx].vN++;
   if(v > 0) g_E[idx].vBuy += peso; if(v < 0) g_E[idx].vSell += peso;
  }

void CalcVotos(int idx)
  {
   g_E[idx].vN = 0; g_E[idx].vBuy = 0; g_E[idx].vSell = 0;
   AddVoto(idx, "UT", (g_E[idx].utPos > 0) ? 1 : ((g_E[idx].utPos < 0) ? -1 : 0), 1);
   AddVoto(idx, "Forca", (g_E[idx].cfC >= InpForcaMin) ? 1 : ((g_E[idx].cfV >= InpForcaMin) ? -1 : 0), 1);
   int rev = 0;
   if(g_E[idx].cfV >= InpExtremoForca && g_E[idx].fC > g_E[idx].cfC) rev = 1;
   else if(g_E[idx].cfC >= InpExtremoForca && g_E[idx].fV > g_E[idx].cfV) rev = -1;
   AddVoto(idx, "Reversao", rev, 1);
   AddVoto(idx, "Estrutura", g_E[idx].trend, 1);
   if(g_E[idx].zonaSig != 0) AddVoto(idx, "Zona", g_E[idx].zonaSig, 2);
   AddVoto(idx, "HTF", g_E[idx].htfDir, 1);
   if(g_E[idx].fvgSig != 0) AddVoto(idx, "FVG", g_E[idx].fvgSig, 2);
   AddVoto(idx, "10s", g_10sDir, 1);
   g_E[idx].decisao = "AGUARDA";
   if(g_E[idx].vBuy >= 5 && g_E[idx].vBuy > g_E[idx].vSell) g_E[idx].decisao = "COMPRA";
   if(g_E[idx].vSell >= 5 && g_E[idx].vSell > g_E[idx].vBuy) g_E[idx].decisao = "VENDA";
  }

//--- MICRO 10s (inline) ---------------------------------------------
void Calc10s()
  {
   ulong now = GetTickCount();
   if(now - g_last10 < 150) return;
   g_last10 = now;
   Bar10 bars[]; ArrayResize(bars, 0);
   int sec = MathMax(2, InpSegundos10s);
   int maxBars = MathMax(15, MathMin(150, InpC_Qtd10s)) + 60;
   datetime now2 = AgoraChart();
   datetime from = now2 - (datetime)(sec * (maxBars + 25));
   MqlTick ticks[];
   int total = CopyTicksRange(_Symbol, ticks, COPY_TICKS_INFO, (ulong)from * 1000, (ulong)(now2 + 2) * 1000);
   if(total > 0)
     {
      int idx = 0;
      while(idx < total)
        {
         long bucket = ((long)ticks[idx].time / sec) * sec;
         double o = ticks[idx].bid; if(o <= 0) o = ticks[idx].last;
         double h = o, l = o, c = o; long tv = 0;
         while(idx < total && ((long)ticks[idx].time / sec) * sec == bucket)
           {
            double pr = ticks[idx].bid; if(pr <= 0) pr = ticks[idx].last;
            if(pr > 0) { if(o <= 0) { o = h = l = c = pr; } if(pr > h) h = pr; if(pr < l) l = pr; c = pr; tv++; }
            idx++;
           }
         if(o > 0)
           {
            int k = ArraySize(bars); ArrayResize(bars, k + 1);
            bars[k].time = (datetime)bucket; bars[k].open = o; bars[k].high = h;
            bars[k].low = l; bars[k].close = c; bars[k].vol = tv;
           }
        }
     }
   int n = ArraySize(bars);
   if(n < 6) { g10n = 0; return; }
   if(n > maxBars)
     {
      Bar10 trim[]; ArrayResize(trim, maxBars);
      for(int i = 0; i < maxBars; i++) trim[i] = bars[n - maxBars + i];
      ArrayResize(bars, maxBars);
      for(int i = 0; i < maxBars; i++) bars[i] = trim[i];
      n = maxBars;
     }
   ArrayResize(g10o, n); ArrayResize(g10h, n); ArrayResize(g10l, n); ArrayResize(g10c, n);
   ArrayResize(g10tr, n); ArrayResize(g10atr, n); ArrayResize(g10buy, n); ArrayResize(g10sell, n);
   ArrayResize(g10vol, n);
   for(int i = 0; i < n; i++)
     {
      if(Inp10sHA)
        {
         g10c[i] = (bars[i].open + bars[i].high + bars[i].low + bars[i].close) / 4.0;
         g10o[i] = (i == 0) ? (bars[0].open + bars[0].close) / 2.0 : (g10o[i - 1] + g10c[i - 1]) / 2.0;
         g10h[i] = MathMax(bars[i].high, MathMax(g10o[i], g10c[i]));
         g10l[i] = MathMin(bars[i].low,  MathMin(g10o[i], g10c[i]));
        }
      else { g10o[i] = bars[i].open; g10h[i] = bars[i].high; g10l[i] = bars[i].low; g10c[i] = bars[i].close; }
      g10vol[i] = bars[i].vol;
      double tr = (i == 0) ? (bars[0].high - bars[0].low)
                  : MathMax(bars[i].high - bars[i].low, MathMax(MathAbs(bars[i].high - bars[i - 1].close), MathAbs(bars[i].low - bars[i - 1].close)));
      g10atr[i] = (i == 0) ? tr : (g10atr[i - 1] * 9.0 + tr) / 10.0;
      double nLoss = 1.8 * g10atr[i];
      if(i == 0) g10tr[i] = g10c[0] - nLoss;
      else
        {
         if(g10c[i] > g10tr[i - 1] && g10c[i - 1] > g10tr[i - 1]) g10tr[i] = MathMax(g10tr[i - 1], g10c[i] - nLoss);
         else if(g10c[i] < g10tr[i - 1] && g10c[i - 1] < g10tr[i - 1]) g10tr[i] = MathMin(g10tr[i - 1], g10c[i] + nLoss);
         else if(g10c[i] > g10tr[i - 1]) g10tr[i] = g10c[i] - nLoss;
         else g10tr[i] = g10c[i] + nLoss;
        }
      g10buy[i]  = (i > 0 && g10c[i - 1] < g10tr[i - 1] && g10c[i] > g10tr[i]);
      g10sell[i] = (i > 0 && g10c[i - 1] > g10tr[i - 1] && g10c[i] < g10tr[i]);
     }
   g_10sDir = (g10c[n - 1] > g10tr[n - 1]) ? 1 : -1;
   g10n = n;
  }

double Forca10s()
  {
   if(g10n < 2) return 50;
   int last = g10n - 1;
   double rng = MathMax(_Point, g10h[last] - g10l[last]);
   return ClampVal(50.0 + ((g10c[last] - g10o[last]) / rng) * 45.0, 5.0, 95.0);
  }

//--- EXECUCAO -------------------------------------------------------
bool CalcSLTP(int idx, const bool buy, const double entry, const double lot, double &sl, double &tp)
  {
   double stopLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double tpD = DistMoney(lot, g_E[idx].alvoUSD), slD = DistMoney(lot, g_E[idx].stopUSD);
   if(tpD <= 0 || slD <= 0) return false;
   tpD = MathMax(tpD, stopLvl + _Point * 10);
   slD = MathMax(slD, stopLvl + _Point * 10);
   // paridade backtest x real: a barreira total (TP+SL) tem de ser grande diante do custo.
   // Custo relativo = spread/(TP+SL). Abaixo disso o giro e estruturalmente perdedor.
   if(InpTPvsSpreadMin > 0.0 && (tpD + slD) < InpTPvsSpreadMin * SpreadEfetivoPts() * _Point)
     { g_E[idx].status = StringFormat("CUSTO ALTO %.0f/%.0f", (tpD + slD) / _Point, InpTPvsSpreadMin * SpreadEfetivoPts()); return false; }
   sl = NormalizeDouble(buy ? entry - slD : entry + slD, _Digits);
   tp = NormalizeDouble(buy ? entry + tpD : entry - tpD, _Digits);
   return true;
  }

bool EnviarMercado(int idx, const bool buy, const double lot, const string cmt)
  {
   double entry = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(!PodeEnviar(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, lot, entry))
     { g_E[idx].status = TerminalSincronizado() ? "GATE: SPREAD/MARGEM" : "GATE: SEM SINCRONIA"; return false; }
   double sl, tp;
   if(!CalcSLTP(idx, buy, entry, lot, sl, tp)) return false;
   trade.SetExpertMagicNumber((ulong)g_E[idx].magic);   // magic por motor: sem isso a gestao de B e C nao enxerga as ordens
   bool ok = buy ? trade.Buy(lot, _Symbol, 0, sl, tp, cmt) : trade.Sell(lot, _Symbol, 0, sl, tp, cmt);
   g_UltRet = StringFormat("%u", trade.ResultRetcode());
   if(!ok) { g_E[idx].status = "FALHA " + g_UltRet; AddLog(cmt + " FALHOU " + g_UltRet); return false; }
   g_E[idx].lastMs = GetTickCount64();
   return true;
  }

bool EnviarComSLTP(int idx, const bool buy, const double lot, double sl, double tp, const string cmt)
  {
   double entry = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(!PodeEnviar(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, lot, entry))
     { g_E[idx].status = TerminalSincronizado() ? "GATE: SPREAD/MARGEM" : "GATE: SEM SINCRONIA"; return false; }
   double stopLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   if(buy) { sl = NormalizeDouble(MathMin(sl, entry - stopLvl - _Point), _Digits); tp = NormalizeDouble(MathMax(tp, entry + stopLvl + _Point), _Digits); }
   else    { sl = NormalizeDouble(MathMax(sl, entry + stopLvl + _Point), _Digits); tp = NormalizeDouble(MathMin(tp, entry - stopLvl - _Point), _Digits); }
   // paridade backtest x real: mesma exigencia de barreira minima do CalcSLTP
   double spanPts = (buy ? (tp - entry) : (entry - tp)) + (buy ? (entry - sl) : (sl - entry));
   if(InpTPvsSpreadMin > 0.0 && spanPts < InpTPvsSpreadMin * SpreadEfetivoPts() * _Point)
     { g_E[idx].status = StringFormat("CUSTO ALTO %.0f/%.0f", spanPts / _Point, InpTPvsSpreadMin * SpreadEfetivoPts()); return false; }
   trade.SetExpertMagicNumber((ulong)g_E[idx].magic);   // magic por motor: sem isso a gestao de B e C nao enxerga as ordens
   bool ok = buy ? trade.Buy(lot, _Symbol, 0, sl, tp, cmt) : trade.Sell(lot, _Symbol, 0, sl, tp, cmt);
   g_UltRet = StringFormat("%u", trade.ResultRetcode());
   if(!ok) { g_E[idx].status = "FALHA " + g_UltRet; AddLog(cmt + " FALHOU " + g_UltRet); return false; }
   g_E[idx].lastMs = GetTickCount64();
   return true;
  }

void Rajada(int idx, const bool buy)
  {
   if(ContarPendentes(g_E[idx].magic) + ContarPosicoes(g_E[idx].magic) >= InpMaxPos + 2) { g_E[idx].status = "LIMITE"; return; }
   double lot = NormLot(g_E[idx].lote);
   for(int k = 1; k <= 3; k++) EnviarMercado(idx, buy, lot, "RAJADA " + IntegerToString(k));
  }

void ProtegerMeta(int idx)
  {
   if(ContarPosicoes(g_E[idx].magic) == 0) { g_E[idx].metaArmada = false; g_E[idx].pico = 0.0; return; }
   double meta = InpMetaDisparoUSD, recuo = InpTravaLucroUSD, lucro = LucroEA(g_E[idx].magic);
   bool gestaoDolar = (meta > 0.0 && recuo > 0.0);   // 0 desliga a gestao em dolar: deixa o SL/TP trabalhar
   if(InpPerdaMaxUSD > 0.0 && lucro <= -InpPerdaMaxUSD)
     { FecharTudo(g_E[idx].magic); CancelarPendentes(g_E[idx].magic); g_E[idx].metaArmada = false; g_E[idx].pico = 0.0;
       AddLog(StringFormat("M%d PERDA MAX %.2f FECHOU", g_E[idx].magic, lucro)); return; }
   if(!gestaoDolar) return;   // sem meta/trava em dolar: quem fecha e o SL/TP, nao um recuo de $1
   if(lucro > g_E[idx].pico) g_E[idx].pico = lucro;
   if(!g_E[idx].metaArmada && lucro >= meta) { g_E[idx].metaArmada = true; CancelarPendentes(g_E[idx].magic); AddLog(StringFormat("M%d META ARMADA", g_E[idx].magic)); }
   if(!g_E[idx].metaArmada) return;
   double piso = InpDeixarLucroCorrer ? MathMax(meta, g_E[idx].pico - recuo) : meta;
   if(lucro < piso)
     { FecharTudo(g_E[idx].magic); AddLog(StringFormat("M%d TRAVA %.2f", g_E[idx].magic, lucro)); g_E[idx].metaArmada = false; g_E[idx].pico = 0.0; }
  }

void Automacao(int idx)
  {
   if(!g_E[idx].use) { g_E[idx].status = "OFF"; return; }
   if(!LicencaOk()) { g_E[idx].status = "LICENCA"; return; }
   if(!ContaOk()) { g_E[idx].status = "CONTA"; return; }
   if(InpExigirSincronia && !TerminalSincronizado()) { g_E[idx].status = "SEM SINCRONIA"; return; }
   if(ContarPosicoes(g_E[idx].magic) >= InpMaxPos) { g_E[idx].status = "MAX POS"; return; }
   if(InpMaxPosTotal > 0 && PosicoesDaInstancia() >= InpMaxPosTotal) { g_E[idx].status = "MAX TOTAL"; return; }
   if(InpPerdaMaxDiaUSD > 0.0)
     { double dia = PerdaDiaUSD(g_E[idx].magic);
       if(dia <= -InpPerdaMaxDiaUSD) { g_E[idx].status = StringFormat("TRAVA DIA %.2f", dia); return; } }
   if(SpreadEfetivoPts() > InpMaxSpreadPts) { g_E[idx].status = StringFormat("SPREAD %.0f", SpreadEfetivoPts()); return; }
   if((GetTickCount64() - g_E[idx].lastMs) < (ulong)MathMax(0, g_E[idx].cd)) { g_E[idx].status = "COOLDOWN"; return; }
   datetime bar = iTime(_Symbol, g_E[idx].tf, 0);
   if(bar == g_E[idx].lastTradeBar) { g_E[idx].status = "AGUARDA CANDLE"; return; }

   double atrE = (g_E[idx].atr > 0) ? g_E[idx].atr : _Point * 10;
   bool bt = false, st = false; double vSL = 0, vTP = 0; string tag = "";

   if(g_E[idx].zonaSig > 0 && g_E[idx].trend > 0)
     {
      double entry = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double sl = g_E[idx].zBot - atrE * InpSLBufferATR, tp = g_E[idx].zAlvo;
      if(tp > entry && (tp - entry) / MathMax(_Point, entry - sl) >= InpRRmin)
        { bt = true; vSL = sl; vTP = tp; tag = "ZONA"; }
     }
   else if(g_E[idx].zonaSig < 0 && g_E[idx].trend < 0)
     {
      double entry = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double sl = g_E[idx].zTop + atrE * InpSLBufferATR, tp = g_E[idx].zAlvo;
      if(tp < entry && (entry - tp) / MathMax(_Point, sl - entry) >= InpRRmin)
        { st = true; vSL = sl; vTP = tp; tag = "ZONA"; }
     }
   if(!bt && !st && g_E[idx].fvgSig != 0 && g_E[idx].htfDir == g_E[idx].fvgSig)
     {
      if(g_E[idx].fvgSig > 0)
        { double entry = SymbolInfoDouble(_Symbol, SYMBOL_ASK); double sl = g_E[idx].fBot - atrE * InpSLBufferATR, tp = g_E[idx].fAlvo;
          if(tp > entry && (tp - entry) / MathMax(_Point, entry - sl) >= InpRRmin) { bt = true; vSL = sl; vTP = tp; tag = "FVG"; } }
      else
        { double entry = SymbolInfoDouble(_Symbol, SYMBOL_BID); double sl = g_E[idx].fTop + atrE * InpSLBufferATR, tp = g_E[idx].fAlvo;
          if(tp < entry && (entry - tp) / MathMax(_Point, sl - entry) >= InpRRmin) { st = true; vSL = sl; vTP = tp; tag = "FVG"; } }
     }
   if(!bt && !st && g10n > 3 && g_E[idx].htfDir != 0)
     {
      double f10 = Forca10s();
      if(g10buy[g10n - 1] && g_10sDir > 0 && g_E[idx].htfDir > 0 && f10 >= InpC_ForcaMin)
        { bt = true; tag = "10s"; }
      else if(g10sell[g10n - 1] && g_10sDir < 0 && g_E[idx].htfDir < 0 && (100.0 - f10) >= InpC_ForcaMin)
        { st = true; tag = "10s"; }
     }

   if(bt || st)
     {
      bool ok2;
      if(tag == "10s") ok2 = EnviarMercado(idx, bt, NormLot(g_E[idx].lote), "MISTO 10s");
      else ok2 = EnviarComSLTP(idx, bt, NormLot(g_E[idx].lote), vSL, vTP, "MISTO " + tag);
      if(ok2)
        {
         g_E[idx].lastTradeBar = bar; g_E[idx].status = "ENTROU " + tag;
         AddLog(StringFormat("M%d %s via %s", g_E[idx].magic, bt ? "BUY" : "SELL", tag));
         g_E[idx].zonaSig = 0; g_E[idx].fvgSig = 0;
         return;
        }
     }
   g_E[idx].status = "FILTRANDO...";
  }

//--- GEOMETRIA ------------------------------------------------------
bool Geometria()
  {
   int W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(W < 600 || H < 320) return false;
   g_W = W; g_H = H;
   int aH = (int)MathRound(H * ClampVal(InpAltA_Pct, 45.0, 80.0) / 100.0);
   int bH = H - aH - 2;
   int halfW = W / 2;
   g_px[0] = 0; g_py[0] = 0; g_pw[0] = W; g_ph[0] = aH;
   g_px[1] = 0; g_py[1] = aH + 2; g_pw[1] = halfW - 2; g_ph[1] = bH;
   g_px[2] = halfW + 2; g_py[2] = aH + 2; g_pw[2] = W - halfW - 2; g_ph[2] = bH;
   return true;
  }

bool EnsureCanvas(const int p)
  {
   string nm = P + "CV" + IntegerToString(p);
   if(!g_cvOk[p])
     {
      if(!g_cv[p].CreateBitmapLabel(0, 0, nm, g_px[p], g_py[p], g_pw[p], g_ph[p], COLOR_FORMAT_ARGB_NORMALIZE)) return false;
      g_cvOk[p] = true;
      ObjectSetInteger(0, nm, OBJPROP_BACK, false); ObjectSetInteger(0, nm, OBJPROP_ZORDER, 0); ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
     }
   else
     {
      if(g_cv[p].Width() != g_pw[p] || g_cv[p].Height() != g_ph[p]) g_cv[p].Resize(g_pw[p], g_ph[p]);
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, g_px[p]); ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, g_py[p]);
     }
   return true;
  }

void Txt(CCanvas &cv, const int x, const int y, const string s, const color c, const int fs, const bool bold = false, const uchar a = 255)
  { cv.FontSet("Segoe UI", fs, bold ? FW_BOLD : FW_NORMAL); cv.TextOut(x, y, s, ColorToARGB(c, a)); }

void DrawCandleF(CCanvas &cv, const int x1, const int x2, const double o, const double hi, const double lo, const double c,
                 const double pMax, const double pMin, const int topY, const int botY, const color cu, const color cd, const bool fill)
  {
   if(x2 < x1) return;
   bool up = (c >= o); color col = up ? cu : cd; uint cl = ColorToARGB(col, (uchar)255), cb = ColorToARGB(col, (uchar)235);
   int yO = PrecoY(o, pMax, pMin, topY, botY), yC = PrecoY(c, pMax, pMin, topY, botY);
   int yH = PrecoY(hi, pMax, pMin, topY, botY), yL = PrecoY(lo, pMax, pMin, topY, botY);
   int yT = MathMin(yO, yC), yB = MathMax(yO, yC); if(yB - yT < 2) yB = yT + 2;
   if(x2 - x1 < 2) { cv.LineVertical(x1, yH, yL, cl); return; }
   int xm = (x1 + x2) / 2;
   if(fill) { cv.LineVertical(xm, yH, yL, cl); cv.FillRectangle(x1, yT, x2, yB, cb); cv.Rectangle(x1, yT, x2, yB, ColorToARGB(clrBlack, (uchar)160)); }
   else { if(yH < yT) cv.LineVertical(xm, yH, yT, cl); if(yL > yB) cv.LineVertical(xm, yB, yL, cl); cv.Rectangle(x1, yT, x2, yB, cl); }
  }

//--- DESENHO DAS ESTACOES -------------------------------------------
void DrawEstacao(CCanvas &cv, const int w, const int h, const int top, const int idx)
  {
   cv.Erase(ColorToARGB(C'8,10,14', (uchar)255));
   cv.Rectangle(0, 0, w - 1, h - 1, ColorToARGB(g_Foco == idx ? clrGold : InpCorBorda, g_Foco == idx ? (uchar)255 : (uchar)150));
   int fs = MathMax(8, g_FontPainel - (idx == 0 ? 0 : 2));
   Txt(cv, 6, 2, StringFormat("%s | %s | L%.2f | %s | %s", g_NomeMotor[idx], TFName(g_E[idx].tf), g_E[idx].lote, g_E[idx].decisao, g_E[idx].status),
       g_E[idx].use ? (g_Foco == idx ? clrGold : clrLime) : clrGray, fs, true);

   if(idx == 2)
     {
      if(g10n < 6) { Txt(cv, 8, top + 10, "aguardando ticks 10s...", clrOrange, fs); return; }
      int showN = MathMin(g10n, MathMax(15, MathMin(150, InpC_Qtd10s))), st = g10n - showN;
      double pMax = -DBL_MAX, pMin = DBL_MAX;
      for(int i = st; i < g10n; i++) { if(g10h[i] > pMax) pMax = g10h[i]; if(g10l[i] < pMin) pMin = g10l[i]; }
      double mg = (pMax - pMin) * 0.14; if(mg <= 0) mg = _Point * 10; pMax += mg; pMin -= mg;
      int topY = top + fs + 10, botY = h - fs - 14, padL = 8, padR = w - 56;
      if(botY - topY < 30) return;
      double stepX = (double)MathMax(40, padR - padL) / (double)showN;
      int cw = MathMax(2, (int)MathFloor(stepX * 0.72));
      for(int k = 0; k < showN; k++)
        {
         int i = st + k;
         int cx = padL + (int)MathRound((k + 0.5) * stepX);
         DrawCandleF(cv, cx - cw / 2, cx + cw / 2, g10o[i], g10h[i], g10l[i], g10c[i], pMax, pMin, topY, botY, C'22,163,74', C'220,38,38', true);
         if(Inp10sSetas && (g10buy[i] || g10sell[i]))
           {
            int yL = PrecoY(g10l[i], pMax, pMin, topY, botY), yH = PrecoY(g10h[i], pMax, pMin, topY, botY);
            Txt(cv, cx - 4, g10buy[i] ? yL + 2 : yH - 14, g10buy[i] ? "▲" : "▼", g10buy[i] ? clrLime : clrRed, fs - 1, true);
           }
        }
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      if(bid > pMin && bid < pMax)
        { int yb = PrecoY(bid, pMax, pMin, topY, botY);
          cv.LineHorizontal(padL, padR, yb, ColorToARGB(clrWhite, (uchar)140));
          cv.FillRectangle(padR, yb - 8, w - 2, yb + 8, ColorToARGB(C'0,120,200', (uchar)255));
          Txt(cv, padR + 3, yb - 6, DoubleToString(bid, _Digits), clrWhite, 8, true); }
      double f10 = Forca10s();
      Txt(cv, 8, h - fs - 2, StringFormat("10s C:%.0f%% V:%.0f%% | DIR:%s | FECHA 00:%02d", f10, 100 - f10,
          g_10sDir > 0 ? "ALTA" : "BAIXA", InpSegundos10s - (int)(AgoraChart() % InpSegundos10s)),
          f10 >= 50 ? clrLime : clrTomato, fs - 1, true);
      return;
     }

   MqlRates m[]; ArraySetAsSeries(m, true);
   int nm = CopyRates(_Symbol, g_E[idx].tf, 0, g_E[idx].qtd, m);
   if(nm <= 0) { Txt(cv, 8, top + 10, "carregando...", clrSilver, fs); return; }
   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = 0; i < nm; i++) { if(m[i].high > pMax) pMax = m[i].high; if(m[i].low < pMin) pMin = m[i].low; }
   double mg = (pMax - pMin) * 0.06; if(mg <= 0) mg = _Point * 10; pMax += mg; pMin -= mg;
   int topY = top + 4, botY = h - fs - 16;
   if(botY - topY < 30) return;
   int mx = 6, areaW = w - mx - 58, gap = idx == 0 ? 12 : 4;
   int cw = (areaW - gap * (nm - 1)) / nm; if(cw < 4) return;
   int secM = PeriodSeconds(g_E[idx].tf);
   datetime tOld = m[nm - 1].time, tNew = m[0].time + secM;
   double span = (double)MathMax(1, (long)(tNew - tOld));

   if(g_Grade) for(int g = 0; g <= 4; g++)
     { double pr = pMin + (pMax - pMin) * (double)g / 4.0; int y = PrecoY(pr, pMax, pMin, topY, botY);
       for(int x = mx; x < w - 58; x += 12) cv.LineHorizontal(x, MathMin(x + 4, w - 58), y, ColorToARGB(C'34,42,56', (uchar)255));
       Txt(cv, w - 56, y - fs / 2 - 2, DoubleToString(pr, _Digits), C'120,135,155', MathMax(7, fs - 2)); }

   for(int z = 0; z < ArraySize(g_E[idx].zonas); z++)
     {
      if(!g_E[idx].zonas[z].ativo) continue;
      double f0 = (double)(g_E[idx].zonas[z].t - tOld) / span;
      int zx1 = mx + (int)MathRound(f0 * areaW), zx2 = mx + areaW;
      int zy1 = PrecoY(g_E[idx].zonas[z].top, pMax, pMin, topY, botY), zy2 = PrecoY(g_E[idx].zonas[z].bot, pMax, pMin, topY, botY);
      if(zy2 < zy1) { int tt = zy1; zy1 = zy2; zy2 = tt; }
      color zc = g_E[idx].zonas[z].tipo > 0 ? C'22,163,74' : C'220,38,38';
      cv.FillRectangle(zx1, zy1, zx2, zy2, ColorToARGB(zc, (uchar)40));
      cv.Rectangle(zx1, zy1, zx2, zy2, ColorToARGB(zc, (uchar)220));
      if(idx == 0) Txt(cv, zx1 + 3, zy1 + 1, g_E[idx].zonas[z].tipo > 0 ? "DEMANDA" : "OFERTA", zc, MathMax(7, fs - 2), true, (uchar)230);
     }
   for(int k = 0; k < ArraySize(g_E[idx].fvgs); k++)
     {
      if(g_E[idx].fvgs[k].used) continue;
      double f0 = (double)(g_E[idx].fvgs[k].t - tOld) / span;
      int fx1 = mx + (int)MathRound(f0 * areaW), fx2 = mx + areaW;
      int fy1 = PrecoY(g_E[idx].fvgs[k].top, pMax, pMin, topY, botY), fy2 = PrecoY(g_E[idx].fvgs[k].bot, pMax, pMin, topY, botY);
      if(fy2 < fy1) { int tt = fy1; fy1 = fy2; fy2 = tt; }
      color fc = g_E[idx].fvgs[k].dir > 0 ? C'0,150,220' : C'250,204,21';
      cv.FillRectangle(fx1, fy1, fx2, fy2, ColorToARGB(fc, (uchar)34));
      cv.Rectangle(fx1, fy1, fx2, fy2, ColorToARGB(fc, (uchar)200));
      if(idx == 0) Txt(cv, fx1 + 3, fy2 - fs - 1, "FVG", fc, MathMax(7, fs - 2), true, (uchar)220);
     }
   if(g_E[idx].vLow > 0 && g_E[idx].vLow >= pMin && g_E[idx].vLow <= pMax)
     { int y = PrecoY(g_E[idx].vLow, pMax, pMin, topY, botY); for(int x = mx; x < mx + areaW; x += 8) cv.LineHorizontal(x, x + 4, y, ColorToARGB(C'0,229,255', (uchar)230)); }
   if(g_E[idx].vHigh > 0 && g_E[idx].vHigh >= pMin && g_E[idx].vHigh <= pMax)
     { int y = PrecoY(g_E[idx].vHigh, pMax, pMin, topY, botY); for(int x = mx; x < mx + areaW; x += 8) cv.LineHorizontal(x, x + 4, y, ColorToARGB(C'255,120,200', (uchar)230)); }

   for(int i = 0; i < nm; i++)
     {
      int mi = nm - 1 - i;
      int x1 = mx + i * (cw + gap), x2 = x1 + cw;
      DrawCandleF(cv, x1, x2, m[mi].open, m[mi].high, m[mi].low, m[mi].close, pMax, pMin, topY, botY, C'22,163,74', C'220,38,38', true);
      MqlDateTime dt; TimeToStruct(m[mi].time, dt);
      Txt(cv, x1 + 2, botY + 2, StringFormat("%02d %02d:%02d", dt.day, dt.hour, dt.min), clrSilver, MathMax(6, fs - 2), false, (uchar)200);
     }

   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || (int)PositionGetInteger(POSITION_MAGIC) != g_E[idx].magic) continue;
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double op = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
      if(op >= pMin && op <= pMax) { int y = PrecoY(op, pMax, pMin, topY, botY); cv.LineHorizontal(mx, mx + areaW, y, ColorToARGB(isb ? C'0,200,115' : C'225,50,65', (uchar)210)); }
      if(sl > 0 && sl >= pMin && sl <= pMax) { int y = PrecoY(sl, pMax, pMin, topY, botY); for(int x = mx; x < mx + areaW; x += 10) cv.LineHorizontal(x, x + 5, y, ColorToARGB(C'225,50,65', (uchar)200)); }
      if(tp > 0 && tp >= pMin && tp <= pMax) { int y = PrecoY(tp, pMax, pMin, topY, botY); for(int x = mx; x < mx + areaW; x += 10) cv.LineHorizontal(x, x + 5, y, ColorToARGB(C'0,200,115', (uchar)200)); }
     }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(bid > pMin && bid < pMax)
     { int yb = PrecoY(bid, pMax, pMin, topY, botY);
       for(int x = mx; x < w - 58; x += 8) cv.LineHorizontal(x, x + 3, yb, ColorToARGB(clrWhite, (uchar)140));
       cv.FillRectangle(w - 56, yb - 7, w - 2, yb + 7, ColorToARGB(C'0,120,200', (uchar)255));
       Txt(cv, w - 54, yb - 6, DoubleToString(bid, _Digits), clrWhite, MathMax(7, fs - 2), true); }

   Txt(cv, 6, h - fs - 2, StringFormat("C:%.0f%% V:%.0f%% | Estr:%s Zona:%s FVG:%s HTF:%s | V%d/%d | SPR:%.0f", g_E[idx].fC, g_E[idx].fV,
       g_E[idx].trend > 0 ? "ALTA" : (g_E[idx].trend < 0 ? "BAIXA" : "--"), g_E[idx].zonaSig != 0 ? "SIM" : "--", g_E[idx].fvgSig != 0 ? "SIM" : "--",
       g_E[idx].htfDir > 0 ? "ALTA" : (g_E[idx].htfDir < 0 ? "BAIXA" : "--"), g_E[idx].vBuy, g_E[idx].vSell, SpreadEfetivoPts()), g_E[idx].clsCor, fs - 1, true);
   Txt(cv, w - 150, h - fs - 2, StringFormat("FECHA %s", TempoRestante(g_E[idx].tf)), clrLime, fs - 1, true);
   if(idx == 0 && g_ShowAssin)
     { Txt(cv, w - 260, top + 4, "BONECA RUSSA MISTO V19", C'250,204,21', fs, true);
       Txt(cv, w - 260, top + 4 + fs + 3, StringFormat("%s | Lic %d dias", InpAutor, DiasLicenca()), LicencaOk() ? clrSilver : clrRed, fs - 2, false, (uchar)220); }
  }

void DesenharTudo()
  {
   if(!Geometria()) return;
   for(int p = 0; p < NPAN; p++) if(!EnsureCanvas(p)) return;
   DrawEstacao(g_cv[0], g_pw[0], g_ph[0], g_btnBot[0], 0);
   DrawEstacao(g_cv[1], g_pw[1], g_ph[1], g_btnBot[1], 1);
   DrawEstacao(g_cv[2], g_pw[2], g_ph[2], g_btnBot[2], 2);
   for(int p = 0; p < NPAN; p++) g_cv[p].Update();
  }

//--- BOTOES ---------------------------------------------------------
void AddBtn(const int pan, const string nome, const int w, const string texto)
  {
   if(g_nb >= NBTN_MAX) return;
   string obj = P + nome;
   ObjectCreate(0, obj, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w); ObjectSetInteger(0, obj, OBJPROP_YSIZE, 18);
   ObjectSetString(0, obj, OBJPROP_TEXT, texto); ObjectSetString(0, obj, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, 8); ObjectSetInteger(0, obj, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, C'35,39,46'); ObjectSetInteger(0, obj, OBJPROP_BORDER_COLOR, C'90,100,115');
   ObjectSetInteger(0, obj, OBJPROP_BACK, false); ObjectSetInteger(0, obj, OBJPROP_ZORDER, 100); ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
   g_bn[g_nb] = nome; g_bw[g_nb] = w; g_bp[g_nb] = pan; g_nb++;
  }

void CriarPainel()
  {
   g_nb = 0;
   for(int i = 0; i < 3; i++)
     {
      string pr = IntegerToString(i + 1) + "_";
      AddBtn(i, pr + "FOCO", 52, "FOCO"); AddBtn(i, pr + "USE", 46, "USE");
      AddBtn(i, pr + "TFM", 28, "TF-"); AddBtn(i, pr + "TFP", 28, "TF+");
      AddBtn(i, pr + "LM", 24, "L-"); AddBtn(i, pr + "LV", 54, "L"); AddBtn(i, pr + "LP", 24, "L+");
      AddBtn(i, pr + "BUY", 48, "BUY"); AddBtn(i, pr + "SELL", 50, "SELL");
      AddBtn(i, pr + "RAJ", 52, "RAJ"); AddBtn(i, pr + "FECH", 60, "FECHAR");
      AddBtn(i, pr + "CANC", 66, "CANC");
     }
   AddBtn(0, "S_GRD", 66, "GRADE: ON"); AddBtn(0, "S_SIG", 80, "ASSIN.: ON");
   AddBtn(0, "S_FM", 26, "F-"); AddBtn(0, "S_FV", 54, "FONTE 10"); AddBtn(0, "S_FP", 26, "F+");
  }

void SetBtn(const string nome, const string txt, const color bg)
  { ObjectSetString(0, P + nome, OBJPROP_TEXT, txt); ObjectSetInteger(0, P + nome, OBJPROP_BGCOLOR, bg); }

void OrganizarBotoes()
  {
   int xs[NPAN], ys[NPAN]; bool tem[NPAN];
   for(int p = 0; p < NPAN; p++) { xs[p] = 4; ys[p] = 4; tem[p] = false; }
   for(int i = 0; i < g_nb; i++)
     {
      string o = P + g_bn[i]; int p = g_bp[i];
      if(xs[p] + g_bw[i] > g_pw[p] - 4 && xs[p] > 4) { xs[p] = 4; ys[p] += 20; }
      ObjectSetInteger(0, o, OBJPROP_XDISTANCE, g_px[p] + xs[p]);
      ObjectSetInteger(0, o, OBJPROP_YDISTANCE, g_py[p] + ys[p]);
      xs[p] += g_bw[i] + 2; tem[p] = true;
     }
   for(int p = 0; p < NPAN; p++) g_btnBot[p] = tem[p] ? (ys[p] + 24) : 4;
  }

void AtualizarTextos()
  {
   color on = C'25,115,60', off = C'65,70,78';
   for(int i = 0; i < 3; i++)
     {
      string pr = IntegerToString(i + 1) + "_";
      SetBtn(pr + "FOCO", g_Foco == i ? "FOCO*" : "FOCO", g_Foco == i ? C'180,120,20' : off);
      SetBtn(pr + "USE", g_E[i].use ? "USE" : "OFF", g_E[i].use ? on : off);
      SetBtn(pr + "LV", "L" + DoubleToString(g_E[i].lote, 2), C'35,39,46');
      SetBtn(pr + "BUY", "BUY", C'22,120,60'); SetBtn(pr + "SELL", "SELL", C'170,40,40');
      SetBtn(pr + "RAJ", "RAJ", C'180,120,20'); SetBtn(pr + "FECH", "FECHAR", C'150,40,40');
      SetBtn(pr + "CANC", "CANC", C'120,90,20');
     }
   SetBtn("S_GRD", g_Grade ? "GRADE: ON" : "GRADE: OFF", g_Grade ? on : off);
   SetBtn("S_SIG", g_ShowAssin ? "ASSIN.: ON" : "ASSIN.: OFF", g_ShowAssin ? on : off);
   SetBtn("S_FV", "FONTE " + IntegerToString(g_FontPainel), C'35,39,46');
   OrganizarBotoes();
  }

void TratarBotao(const string b)
  {
   if(b == "S_GRD") { g_Grade = !g_Grade; return; }
   if(b == "S_SIG") { g_ShowAssin = !g_ShowAssin; return; }
   if(b == "S_FP") { g_FontPainel = MathMin(18, g_FontPainel + 1); return; }
   if(b == "S_FM") { g_FontPainel = MathMax(8, g_FontPainel - 1); return; }
   int us = (int)StringToInteger(StringSubstr(b, 0, 1));
   if(us < 1 || us > 3) return;
   int i = us - 1;
   string c = StringSubstr(b, 2);
   if(c == "FOCO") g_Foco = i;
   else if(c == "USE") g_E[i].use = !g_E[i].use;
   else if(c == "TFM") g_E[i].tf = NextBaseTF(g_E[i].tf, -1);
   else if(c == "TFP") g_E[i].tf = NextBaseTF(g_E[i].tf, +1);
   else if(c == "LM") g_E[i].lote = NormLot(g_E[i].lote - SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
   else if(c == "LP") g_E[i].lote = NormLot(g_E[i].lote + SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
   else if(c == "BUY") EnviarMercado(i, true, NormLot(g_E[i].lote), "MANUAL BUY");
   else if(c == "SELL") EnviarMercado(i, false, NormLot(g_E[i].lote), "MANUAL SELL");
   else if(c == "RAJ") Rajada(i, g_E[i].decisao == "VENDA" ? false : true);
   else if(c == "FECH") { FecharTudo(g_E[i].magic); AddLog(StringFormat("M%d fechado", g_E[i].magic)); }
   else if(c == "CANC") CancelarPendentes(g_E[i].magic);
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE) { if(Geometria()) { AtualizarTextos(); DesenharTudo(); ChartRedraw(); } }
   else if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(StringFind(sparam, P) != 0) return;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      TratarBotao(StringSubstr(sparam, StringLen(P)));
      AtualizarTextos(); DesenharTudo(); ChartRedraw();
     }
   else if(id == CHARTEVENT_CLICK)
     {
      int x = (int)lparam, y = (int)dparam;
      for(int p = 0; p < NPAN; p++)
         if(x >= g_px[p] && x < g_px[p] + g_pw[p] && y >= g_py[p] && y < g_py[p] + g_ph[p]) { g_Foco = p; break; }
      AtualizarTextos(); DesenharTudo(); ChartRedraw();
     }
  }

//--- CICLO ----------------------------------------------------------
void CalcEng(int idx)
  {
   CalcEstrutura(idx);
   CalcFVG(idx);
   CalcUTForca(idx);
   CalcVotos(idx);
  }

void Passo()
  {
   for(int i = 0; i < 3; i++)
     {
      datetime b0 = iTime(_Symbol, g_E[i].tf, 0);
      if(b0 != g_E[i].lastBar) { g_E[i].lastBar = b0; CalcEng(i); }
      else { CalcUTForca(i); CalcVotos(i); }
      Automacao(i);
      ProtegerMeta(i);
     }
   Calc10s();
  }

int OnInit()
  {
   if(!ContaOk()) { Print("Conta nao permitida"); return INIT_FAILED; }
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_FontPainel = InpFonte;
   g_E[0].tf = InpA_TF; g_E[0].qtd = InpA_Qtd; g_E[0].use = InpA_Use;
   g_E[0].lote = NormLot(InpA_Lote); g_E[0].alvoUSD = InpA_AlvoUSD; g_E[0].stopUSD = InpA_StopUSD;
   g_E[0].cd = InpA_CooldownMs; g_E[0].magic = (int)InpMagic + 0;
   g_E[1].tf = InpB_TF; g_E[1].qtd = InpB_Qtd; g_E[1].use = InpB_Use;
   g_E[1].lote = NormLot(InpB_Lote); g_E[1].alvoUSD = InpB_AlvoUSD; g_E[1].stopUSD = InpB_StopUSD;
   g_E[1].cd = InpB_CooldownMs; g_E[1].magic = (int)InpMagic + 1;
   g_E[2].tf = PERIOD_M1; g_E[2].qtd = 8; g_E[2].use = InpC_Use;
   g_E[2].lote = NormLot(InpC_Lote); g_E[2].alvoUSD = InpC_AlvoUSD; g_E[2].stopUSD = InpC_StopUSD;
   g_E[2].cd = InpC_CooldownMs; g_E[2].magic = (int)InpMagic + 2;
   for(int i = 0; i < 3; i++)
     {
      g_E[i].status = "INICIANDO"; g_E[i].decisao = "AGUARDA"; g_E[i].cls = "--"; g_E[i].clsCor = clrSilver;
      g_E[i].lastMs = 0; g_E[i].pico = 0.0; g_E[i].metaArmada = false; g_E[i].htfDir = 0; g_E[i].trend = 0;
     }

   ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, clrBlack);
   if(InpOcultarMT)
     { ChartSetInteger(0, CHART_COLOR_CANDLE_BULL, clrBlack); ChartSetInteger(0, CHART_COLOR_CANDLE_BEAR, clrBlack);
       ChartSetInteger(0, CHART_COLOR_CHART_UP, clrBlack); ChartSetInteger(0, CHART_COLOR_CHART_DOWN, clrBlack); }
   ChartSetInteger(0, CHART_SHIFT, true); ChartSetInteger(0, CHART_AUTOSCROLL, true);

   if(!Geometria()) { g_W = 1200; g_H = 800; }
   for(int p = 0; p < NPAN; p++) EnsureCanvas(p);
   CriarPainel(); AtualizarTextos();
   for(int i = 0; i < 3; i++) { g_E[i].lastBar = iTime(_Symbol, g_E[i].tf, 0); CalcEng(i); }
   Calc10s();
   AddLog("MISTO V19 - A:Amorim B:Liquidez C:10s");
   EventSetMillisecondTimer(350);
   DesenharTudo(); ChartRedraw();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   for(int p = 0; p < NPAN; p++) if(g_cvOk[p]) g_cv[p].Destroy();
   ObjectsDeleteAll(0, P);
   ChartSetInteger(0, CHART_COLOR_CANDLE_BULL, C'22,163,74'); ChartSetInteger(0, CHART_COLOR_CANDLE_BEAR, C'220,38,38');
   ChartSetInteger(0, CHART_COLOR_CHART_UP, C'22,163,74'); ChartSetInteger(0, CHART_COLOR_CHART_DOWN, C'220,38,38');
   ChartRedraw();
  }

void OnTick()
  {
   Passo();
   if(MQLInfoInteger(MQL_TESTER)) { ulong now = GetTickCount(); if(now - g_lastDraw > 250) { g_lastDraw = now; DesenharTudo(); ChartRedraw(); } }
  }

void OnTimer() { Passo(); DesenharTudo(); ChartRedraw(); }
//+------------------------------------------------------------------+