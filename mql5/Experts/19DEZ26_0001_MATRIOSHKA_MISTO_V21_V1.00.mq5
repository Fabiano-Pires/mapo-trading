//+------------------------------------------------------------------+
//|                                 Matrioshka_Misto_V21_19DEZ26.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                       MATRIOSHKA_MISTO_V21.mq5                   |
//|  Multi-Timeframe Hierárquico: D1→H4→H1→M15→M5→M1→10s            |
//|  + Zonas D/S + FVG + RR>=2.5 + Gate + Debug Visual              |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka MISTO V21 - Fabiano Correia Pires Monteiro"
#property link      "https://www.mql5.com"
#property version   "21.00"
#property description "MTF Hierárquico: D1(tendência) H4(zonas) H1(pullback) M15(confirma) M5(pullback) M1(gatilho) 10s(execução)"

#include <Canvas\Canvas.mqh>
#include <Trade\Trade.mqh>

#define NBTN_MAX 200
#define NVOTOS   12
#define NPAN     3
#define NLOG     15

enum ENUM_MA_TIPO { MA_SMA = 0, MA_EMA = 1, MA_RMA = 2, MA_WMA = 3 };

//--- INPUTS ---------------------------------------------------------
input group "=== IDENTIDADE E LICENCA ==="
input ulong    InpMagic          = 20260101;
input long     InpContaPermitida = 0;
input string   InpAutor          = "Fabiano Correia Pires Monteiro";
input datetime InpLicencaExpira  = D'2027.01.01 00:00';

input group "=== LAYOUT ==="
input double InpAltA_Pct = 60.0;
input bool   InpDebugMode = true;

input group "=== TIMEFRAMES HIERÁRQUICOS ==="
input ENUM_TIMEFRAMES InpTF_Macro    = PERIOD_D1;    // Tendência macro
input ENUM_TIMEFRAMES InpTF_Zonas    = PERIOD_H4;    // Zonas D/S
input ENUM_TIMEFRAMES InpTF_Pullback = PERIOD_H1;    // Pullbacks
input ENUM_TIMEFRAMES InpTF_Confirma = PERIOD_M15;   // Confirmação
input ENUM_TIMEFRAMES InpTF_Gatilho  = PERIOD_M5;    // Gatilhos
input ENUM_TIMEFRAMES InpTF_Exec     = PERIOD_M1;    // Execução
input int             InpQtd10s      = 6;            // Candles de 10s dentro do M1

input group "=== ESTRATEGIA ==="
input int             InpEstr_Piv       = 3;
input int             InpEstr_Lookback  = 300;
input double          InpEstr_BodyMult  = 1.8;
input int             InpEstr_MaxZonas  = 6;
input double          InpRRmin          = 2.5;
input double          InpSLBufferATR    = 0.15;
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
input double InpMaxSpreadPts      = 150;
input double InpPerdaMaxUSD       = 15.0;
input double InpMetaDisparoUSD    = 3.00;
input double InpTravaLucroUSD     = 1.00;
input bool   InpDeixarLucroCorrer = true;
input int    InpSlippage          = 150;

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

input group "=== OPERACIONAL ==="
input double InpLote         = 0.01;
input double InpAlvoUSD      = 5.0;
input double InpStopUSD      = 2.0;
input int    InpCooldownMs   = 400;

input group "=== VISUAL ==="
input int    InpFonte       = 10;
input color  InpCorBorda    = C'75,90,115';
input bool   InpOcultarMT   = false;

//--- STRUCTS --------------------------------------------------------
struct Bar10 { datetime time; double open, high, low, close; long vol; };
struct ZonaDS { double top, bot; datetime t; int tipo; bool ativo; int toques; };
struct FVGbox { double top, bot; datetime t; int dir; bool touched; bool used; int idades; };

struct MTFState
  {
   int trendD1;           // +1 alta, -1 baixa, 0 neutro
   int trendH4;
   int trendH1;
   int trendM15;
   int trendM5;
   int trendM1;
   double zTop, zBot, zAlvo;
   int zonaSig;
   double fTop, fBot, fAlvo;
   int fvgSig;
   double atr;
   double utStop;
   int utPos;
   bool sigBuy, sigSell;
   double fC, fV;
   string cls; color clsCor;
   int vBuy, vSell, vN;
   string decisao;
   string status;
   datetime lastBar, lastTradeBar;
   bool metaArmada; double pico;
   double lote, alvoUSD, stopUSD;
   int magic;
  };

//--- GLOBAIS --------------------------------------------------------
CCanvas  g_cv[NPAN];
CTrade   trade;
string   P = "MST21_" + IntegerToString(ChartID()) + "_";
bool     g_cvOk[NPAN];
int      g_px[NPAN], g_py[NPAN], g_pw[NPAN], g_ph[NPAN], g_btnBot[NPAN];
int      g_W = 0, g_H = 0, g_FontPainel = 10;
bool     g_Grade = true, g_ShowAssin = true, g_DebugMode = true;
int      g_Foco = 0;
string   g_NomeMotor[3] = {"A", "B", "C"};

string   g_bn[NBTN_MAX];
int      g_bw[NBTN_MAX], g_bp[NBTN_MAX], g_nb = 0;
string   g_log[NLOG];

MTFState g_S;
string   g_UltRet = "--";

double   g10o[], g10h[], g10l[], g10c[], g10tr[], g10atr[];
bool     g10buy[], g10sell[];
long     g10vol[];
int      g10n = 0, g_10sDir = 0;
ulong    g_last10 = 0, g_lastDraw = 0;

//--- UTILITARIOS ----------------------------------------------------
double ClampVal(double v, double mn, double mx) { return MathMax(mn, MathMin(mx, v)); }
string TFName(const ENUM_TIMEFRAMES tf) { string s = EnumToString(tf); StringReplace(s, "PERIOD_", ""); return s; }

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

void AddLog(const string s)
  {
   for(int i = NLOG - 1; i > 0; i--) g_log[i] = g_log[i - 1];
   g_log[0] = TimeToString(TimeCurrent(), TIME_SECONDS) + "  " + s;
   if(g_DebugMode)
     {
      string lblName = P + "LOG_" + IntegerToString(g_S.vN % 10);
      if(ObjectFind(0, lblName) < 0)
        {
         ObjectCreate(0, lblName, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(0, lblName, OBJPROP_CORNER, CORNER_LEFT_LOWER);
         ObjectSetInteger(0, lblName, OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
         ObjectSetString(0, lblName, OBJPROP_FONT, "Segoe UI");
         ObjectSetInteger(0, lblName, OBJPROP_FONTSIZE, 8);
         ObjectSetInteger(0, lblName, OBJPROP_COLOR, clrWhite);
         ObjectSetInteger(0, lblName, OBJPROP_SELECTABLE, false);
        }
      ObjectSetInteger(0, lblName, OBJPROP_YDISTANCE, 10 + (g_S.vN % 10) * 12);
      ObjectSetString(0, lblName, OBJPROP_TEXT, s);
     }
  }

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
   if(SpreadRealPts() > InpMaxSpreadPts) return false;
   return MargemOk(ot, lot, price);
  }

//--- POSICOES -------------------------------------------------------
int ContarPosicoes()
  { int c = 0; for(int i = 0; i < PositionsTotal(); i++)
      { ulong tk = PositionGetTicket(i);
        if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (int)PositionGetInteger(POSITION_MAGIC) == g_S.magic) c++; }
    return c; }

double LucroEA()
  { double t = 0.0; for(int i = 0; i < PositionsTotal(); i++)
      { ulong tk = PositionGetTicket(i);
        if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (int)PositionGetInteger(POSITION_MAGIC) == g_S.magic)
           t += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP); }
    return t; }

void FecharTudo()
  { for(int i = PositionsTotal() - 1; i >= 0; i--)
      { ulong tk = PositionGetTicket(i);
        if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (int)PositionGetInteger(POSITION_MAGIC) == g_S.magic) trade.PositionClose(tk); } }

//--- ANÁLISE MTF ----------------------------------------------------
int CalcTendencia(const ENUM_TIMEFRAMES tf, const int piv, const int lookback)
  {
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, tf, 1, lookback, r);
   if(n < piv * 4 + 30) return 0;
   int d = MathMax(1, piv);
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
   return dir;
  }

void CalcZonasH4()
  {
   g_S.zonaSig = 0;
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, InpTF_Zonas, 1, InpEstr_Lookback, r);
   if(n < InpEstr_Piv * 4 + 30) return;
   int d = MathMax(1, InpEstr_Piv);
   double atr[]; BuildATR(r, n, atr, 14);
   g_S.atr = atr[n - 1];
   double somaB = 0; for(int i = 1; i < n; i++) somaB += MathAbs(r[i].close - r[i].open);
   double avgB = somaB / MathMax(1, n - 1);

   int dir = g_S.trendH4;
   double c0 = r[n - 1].close, h0 = r[n - 1].high, l0 = r[n - 1].low;
   
   // Zonas de demanda (tendência de alta)
   if(dir > 0)
     {
      for(int i = d + 1; i < n - 1; i++)
        {
         if(atr[i] <= 0) continue;
         double corpo = r[i].close - r[i].open;
         if(corpo >= avgB * InpEstr_BodyMult && (r[i].high - r[i].low) >= atr[i] * 1.2)
           {
            double zt = r[i - 1].high, zb = r[i - 1].low;
            if(zt - zb <= 0) continue;
            if(l0 <= zt && c0 > zt)
              { g_S.zonaSig = 1; g_S.zTop = zt; g_S.zBot = zb;
                g_S.zAlvo = r[n - 1].high + atr[n - 1] * 2.0;
                break; }
           }
        }
     }
   // Zonas de oferta (tendência de baixa)
   else if(dir < 0)
     {
      for(int i = d + 1; i < n - 1; i++)
        {
         if(atr[i] <= 0) continue;
         double corpo = r[i].close - r[i].open;
         if(corpo <= -avgB * InpEstr_BodyMult && (r[i].high - r[i].low) >= atr[i] * 1.2)
           {
            double zt = r[i - 1].high, zb = r[i - 1].low;
            if(zt - zb <= 0) continue;
            if(h0 >= zb && c0 < zb)
              { g_S.zonaSig = -1; g_S.zTop = zt; g_S.zBot = zb;
                g_S.zAlvo = r[n - 1].low - atr[n - 1] * 2.0;
                break; }
           }
        }
     }
  }

void CalcFVG()
  {
   g_S.fvgSig = 0;
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, InpTF_Gatilho, 1, 200, r);
   if(n < 40) return;
   double somaB = 0; for(int i = 1; i < n; i++) somaB += MathAbs(r[i].close - r[i].open);
   double avgB = somaB / MathMax(1, n - 1);
   double atr[]; BuildATR(r, n, atr, 14);

   for(int i = 2; i < n; i++)
     {
      if(atr[i - 1] <= 0) continue;
      double corpo = r[i - 1].close - r[i - 1].open;
      if(MathAbs(corpo) < avgB * InpFVG_BodyMult || MathAbs(corpo) < atr[i - 1] * 0.8) continue;
      
      if(corpo > 0 && r[i].low > r[i - 2].high + _Point * InpFVG_MinGapPts && g_S.trendM5 > 0)
        { g_S.fvgSig = 1; g_S.fTop = r[i].low; g_S.fBot = r[i - 2].high; g_S.fAlvo = r[n - 1].high; break; }
      else if(corpo < 0 && r[i].high < r[i - 2].low - _Point * InpFVG_MinGapPts && g_S.trendM5 < 0)
        { g_S.fvgSig = -1; g_S.fTop = r[i - 2].low; g_S.fBot = r[i].high; g_S.fAlvo = r[n - 1].low; break; }
     }
  }

void CalcUTForca()
  {
   MqlRates r[]; ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, InpTF_Exec, 0, 120, r);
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
   g_S.utPos = pos[c]; g_S.utStop = trail[c];
   g_S.sigBuy  = (r[c - 1].close < trail[c - 1] && r[c].close > trail[c]);
   g_S.sigSell = (trail[c - 1] < r[c - 1].close && trail[c] > r[c].close);

   MqlRates q[]; ArraySetAsSeries(q, true);
   int nq = CopyRates(_Symbol, InpTF_Exec, 0, InpMediaVol + 2, q);
   if(nq < InpMediaVol + 2) return;
   double soma = 0; for(int k = 1; k <= InpMediaVol; k++) soma += (double)q[k].tick_volume;
   double med = soma / InpMediaVol, rng = MathMax(_Point, q[0].high - q[0].low);
   double corpo = q[0].close - q[0].open, pc = corpo / rng;
   double clv = ((q[0].close - q[0].low) - (q[0].high - q[0].close)) / rng;
   double vr = (med > 0.0) ? (double)q[0].tick_volume / med : 1.0;
   double base = 50.0 + pc * 30.0 + clv * 20.0;
   if(vr > 1.2) { if(pc > 0) base += MathMin(15.0, (vr - 1.0) * 10.0); else if(pc < 0) base -= MathMin(15.0, (vr - 1.0) * 10.0); }
   double fc = ClampVal(base, 5.0, 95.0);
   g_S.fC = fc; g_S.fV = 100.0 - fc;
   if(rng <= InpInerciaATR * g_S.atr || MathAbs(corpo) / rng < 0.12) { g_S.cls = "INERCIA"; g_S.clsCor = C'230,190,65'; }
   else if(fc >= 75.0) { g_S.cls = "CONTROLE C."; g_S.clsCor = C'0,220,135'; }
   else if(g_S.fV >= 75.0) { g_S.cls = "CONTROLE V."; g_S.clsCor = C'245,60,75'; }
   else { g_S.cls = "EQUILIBRIO"; g_S.clsCor = clrSilver; }
  }

//--- MICRO 10s ------------------------------------------------------
void Calc10s()
  {
   ulong now = GetTickCount();
   if(now - g_last10 < 150) return;
   g_last10 = now;
   Bar10 bars[]; ArrayResize(bars, 0);
   int sec = MathMax(2, InpSegundos10s);
   int maxBars = InpQtd10s + 10;
   datetime now2 = AgoraChart();
   datetime from = now2 - (datetime)(sec * (maxBars + 5));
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

//--- EXECUCAO -------------------------------------------------------
bool EnviarMercado(const bool buy, const double lot, const string cmt)
  {
   double entry = buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(!PodeEnviar(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, lot, entry))
     { g_S.status = TerminalSincronizado() ? "GATE: SPREAD/MARGEM" : "GATE: SEM SINCRONIA"; return false; }
   double stopLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double slD = DistMoney(lot, g_S.stopUSD), tpD = DistMoney(lot, g_S.alvoUSD);
   if(tpD <= 0 || slD <= 0) return false;
   tpD = MathMax(tpD, stopLvl + _Point * 10);
   slD = MathMax(slD, stopLvl + _Point * 10);
   double sl = NormalizeDouble(buy ? entry - slD : entry + slD, _Digits);
   double tp = NormalizeDouble(buy ? entry + tpD : entry - tpD, _Digits);
   bool ok = buy ? trade.Buy(lot, _Symbol, 0, sl, tp, cmt) : trade.Sell(lot, _Symbol, 0, sl, tp, cmt);
   g_UltRet = StringFormat("%u", trade.ResultRetcode());
   if(!ok) { g_S.status = "FALHA " + g_UltRet; AddLog(cmt + " FALHOU " + g_UltRet); return false; }
   g_S.lastTradeBar = iTime(_Symbol, InpTF_Exec, 0);
   return true;
  }

void ProtegerMeta()
  {
   if(ContarPosicoes() == 0) { g_S.metaArmada = false; g_S.pico = 0.0; return; }
   double meta = MathMax(0.01, InpMetaDisparoUSD), recuo = MathMax(0.01, InpTravaLucroUSD), lucro = LucroEA();
   if(InpPerdaMaxUSD > 0.0 && lucro <= -InpPerdaMaxUSD)
     { FecharTudo(); g_S.metaArmada = false; g_S.pico = 0.0;
       AddLog(StringFormat("PERDA MAX %.2f FECHOU", lucro)); return; }
   if(lucro > g_S.pico) g_S.pico = lucro;
   if(!g_S.metaArmada && lucro >= meta) { g_S.metaArmada = true; AddLog(StringFormat("META ARMADA")); }
   if(!g_S.metaArmada) return;
   double piso = InpDeixarLucroCorrer ? MathMax(meta, g_S.pico - recuo) : meta;
   if(lucro < piso)
     { FecharTudo(); AddLog(StringFormat("TRAVA %.2f", lucro)); g_S.metaArmada = false; g_S.pico = 0.0; }
  }

void Automacao()
  {
   if(!LicencaOk()) { g_S.status = "LICENCA"; return; }
   if(!ContaOk()) { g_S.status = "CONTA"; return; }
   if(InpExigirSincronia && !TerminalSincronizado()) { g_S.status = "SEM SINCRONIA"; return; }
   if(ContarPosicoes() >= InpMaxPos) { g_S.status = "MAX POS"; return; }
   if(SpreadRealPts() > InpMaxSpreadPts) { g_S.status = StringFormat("SPREAD %.0f", SpreadRealPts()); return; }
   if((GetTickCount64() - g_S.lastBar) < (ulong)MathMax(0, InpCooldownMs)) { g_S.status = "COOLDOWN"; return; }
   datetime bar = iTime(_Symbol, InpTF_Exec, 0);
   if(bar == g_S.lastTradeBar) { g_S.status = "AGUARDA CANDLE"; return; }

   //--- FILTRO MTF: só opera se D1, H4, H1 estiverem alinhados
   bool buySignal = (g_S.trendD1 > 0 && g_S.trendH4 > 0 && g_S.trendH1 > 0);
   bool sellSignal = (g_S.trendD1 < 0 && g_S.trendH4 < 0 && g_S.trendH1 < 0);
   
   if(!buySignal && !sellSignal) { g_S.status = "MTF DESALINHADO"; return; }

   //--- Confirmação M15 + M5
   if(buySignal && g_S.trendM15 > 0 && g_S.trendM5 > 0)
     {
      // Gatilho M1
      if(g_S.sigBuy || g_S.zonaSig > 0 || g_S.fvgSig > 0)
        {
         double entry = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         double sl = g_S.zBot - g_S.atr * InpSLBufferATR;
         double tp = g_S.zAlvo;
         double rr = (tp - entry) / MathMax(_Point, entry - sl);
         if(rr >= InpRRmin)
           {
            if(EnviarMercado(true, NormLot(g_S.lote), "MTF BUY"))
              { AddLog(StringFormat("BUY via MTF D1:%d H4:%d H1:%d M15:%d M5:%d M1:BUY RR:%.1f", g_S.trendD1, g_S.trendH4, g_S.trendH1, g_S.trendM15, g_S.trendM5, rr)); return; }
           }
        }
     }
   else if(sellSignal && g_S.trendM15 < 0 && g_S.trendM5 < 0)
     {
      if(g_S.sigSell || g_S.zonaSig < 0 || g_S.fvgSig < 0)
        {
         double entry = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         double sl = g_S.zTop + g_S.atr * InpSLBufferATR;
         double tp = g_S.zAlvo;
         double rr = (entry - tp) / MathMax(_Point, sl - entry);
         if(rr >= InpRRmin)
           {
            if(EnviarMercado(false, NormLot(g_S.lote), "MTF SELL"))
              { AddLog(StringFormat("SELL via MTF D1:%d H4:%d H1:%d M15:%d M5:%d M1:SELL RR:%.1f", g_S.trendD1, g_S.trendH4, g_S.trendH1, g_S.trendM15, g_S.trendM5, rr)); return; }
           }
        }
     }
   g_S.status = "FILTRANDO...";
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

void DrawEstacao(CCanvas &cv, const int w, const int h, const int top, const int idx)
  {
   cv.Erase(ColorToARGB(C'8,10,14', (uchar)255));
   cv.Rectangle(0, 0, w - 1, h - 1, ColorToARGB(g_Foco == idx ? clrGold : InpCorBorda, g_Foco == idx ? (uchar)255 : (uchar)150));
   int fs = MathMax(8, g_FontPainel - (idx == 0 ? 0 : 2));
   
   string mtfInfo = StringFormat("D1:%s H4:%s H1:%s M15:%s M5:%s",
       g_S.trendD1 > 0 ? "▲" : (g_S.trendD1 < 0 ? "▼" : "─"),
       g_S.trendH4 > 0 ? "▲" : (g_S.trendH4 < 0 ? "▼" : "─"),
       g_S.trendH1 > 0 ? "▲" : (g_S.trendH1 < 0 ? "▼" : "─"),
       g_S.trendM15 > 0 ? "▲" : (g_S.trendM15 < 0 ? "▼" : "─"),
       g_S.trendM5 > 0 ? "▲" : (g_S.trendM5 < 0 ? "▼" : "─"));
   
   Txt(cv, 6, 2, StringFormat("%s | %s | L%.2f | %s", g_NomeMotor[idx], mtfInfo, g_S.lote, g_S.status),
       g_Foco == idx ? clrGold : clrLime, fs, true);

   if(idx == 2)
     {
      if(g10n < 6) { Txt(cv, 8, top + 10, "aguardando ticks 10s...", clrOrange, fs); return; }
      int showN = MathMin(g10n, InpQtd10s), st = g10n - showN;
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
         bool up = (g10c[i] >= g10o[i]); color col = up ? C'22,163,74' : C'220,38,38';
         int yO = PrecoY(g10o[i], pMax, pMin, topY, botY), yC = PrecoY(g10c[i], pMax, pMin, topY, botY);
         int yH = PrecoY(g10h[i], pMax, pMin, topY, botY), yL = PrecoY(g10l[i], pMax, pMin, topY, botY);
         int yT = MathMin(yO, yC), yB = MathMax(yO, yC); if(yB - yT < 2) yB = yT + 2;
         cv.LineVertical(cx, yH, yL, ColorToARGB(col, (uchar)255));
         cv.FillRectangle(cx - cw/2, yT, cx + cw/2, yB, ColorToARGB(col, (uchar)235));
         if(Inp10sSetas && (g10buy[i] || g10sell[i]))
           Txt(cv, cx - 4, g10buy[i] ? yL + 2 : yH - 14, g10buy[i] ? "▲" : "▼", g10buy[i] ? clrLime : clrRed, fs - 1, true);
        }
      double f10 = ClampVal(50.0 + ((g10c[g10n-1] - g10o[g10n-1]) / MathMax(_Point, g10h[g10n-1] - g10l[g10n-1])) * 45.0, 5.0, 95.0);
      Txt(cv, 8, h - fs - 2, StringFormat("10s C:%.0f%% V:%.0f%% | DIR:%s", f10, 100 - f10, g_10sDir > 0 ? "ALTA" : "BAIXA"),
          f10 >= 50 ? clrLime : clrTomato, fs - 1, true);
      return;
     }

   MqlRates m[]; ArraySetAsSeries(m, true);
   int nm = CopyRates(_Symbol, InpTF_Exec, 0, 20, m);
   if(nm <= 0) { Txt(cv, 8, top + 10, "carregando...", clrSilver, fs); return; }
   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = 0; i < nm; i++) { if(m[i].high > pMax) pMax = m[i].high; if(m[i].low < pMin) pMin = m[i].low; }
   double mg = (pMax - pMin) * 0.06; if(mg <= 0) mg = _Point * 10; pMax += mg; pMin -= mg;
   int topY = top + 4, botY = h - fs - 16;
   if(botY - topY < 30) return;
   int mx = 6, areaW = w - mx - 58, gap = 8;
   int cw = (areaW - gap * (nm - 1)) / nm; if(cw < 4) return;

   for(int i = 0; i < nm; i++)
     {
      int mi = nm - 1 - i;
      int x1 = mx + i * (cw + gap), x2 = x1 + cw;
      bool up = (m[mi].close >= m[mi].open); color col = up ? C'22,163,74' : C'220,38,38';
      int yO = PrecoY(m[mi].open, pMax, pMin, topY, botY), yC = PrecoY(m[mi].close, pMax, pMin, topY, botY);
      int yH = PrecoY(m[mi].high, pMax, pMin, topY, botY), yL = PrecoY(m[mi].low, pMax, pMin, topY, botY);
      int yT = MathMin(yO, yC), yB = MathMax(yO, yC); if(yB - yT < 2) yB = yT + 2;
      cv.LineVertical((x1+x2)/2, yH, yL, ColorToARGB(col, (uchar)255));
      cv.FillRectangle(x1, yT, x2, yB, ColorToARGB(col, (uchar)235));
     }

   Txt(cv, 6, h - fs - 2, StringFormat("C:%.0f%% V:%.0f%% | Zona:%s FVG:%s", g_S.fC, g_S.fV,
       g_S.zonaSig != 0 ? "SIM" : "--", g_S.fvgSig != 0 ? "SIM" : "--"), g_S.clsCor, fs - 1, true);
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

//--- CICLO ----------------------------------------------------------
void CalcMTF()
  {
   g_S.trendD1 = CalcTendencia(InpTF_Macro, InpEstr_Piv, InpEstr_Lookback);
   g_S.trendH4 = CalcTendencia(InpTF_Zonas, InpEstr_Piv, InpEstr_Lookback);
   g_S.trendH1 = CalcTendencia(InpTF_Pullback, InpEstr_Piv, InpEstr_Lookback);
   g_S.trendM15 = CalcTendencia(InpTF_Confirma, InpEstr_Piv, InpEstr_Lookback);
   g_S.trendM5 = CalcTendencia(InpTF_Gatilho, InpEstr_Piv, InpEstr_Lookback);
   g_S.trendM1 = CalcTendencia(InpTF_Exec, InpEstr_Piv, 100);
   CalcZonasH4();
   CalcFVG();
   CalcUTForca();
  }

void Passo()
  {
   datetime b0 = iTime(_Symbol, InpTF_Exec, 0);
   if(b0 != g_S.lastBar) { g_S.lastBar = b0; CalcMTF(); }
   else { CalcUTForca(); }
   Automacao();
   ProtegerMeta();
   Calc10s();
  }

int OnInit()
  {
   if(!ContaOk()) { Print("Conta nao permitida"); return INIT_FAILED; }
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_FontPainel = InpFonte;
   g_DebugMode = InpDebugMode;
   g_S.lote = NormLot(InpLote); g_S.alvoUSD = InpAlvoUSD; g_S.stopUSD = InpStopUSD;
   g_S.magic = (int)InpMagic;
   g_S.status = "INICIANDO"; g_S.decisao = "AGUARDA"; g_S.cls = "--"; g_S.clsCor = clrSilver;
   g_S.lastBar = 0; g_S.lastTradeBar = 0; g_S.pico = 0.0; g_S.metaArmada = false;

   ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, clrBlack);
   ChartSetInteger(0, CHART_SHIFT, true); ChartSetInteger(0, CHART_AUTOSCROLL, true);

   if(!Geometria()) { g_W = 1200; g_H = 800; }
   for(int p = 0; p < NPAN; p++) EnsureCanvas(p);
   CalcMTF();
   Calc10s();
   AddLog("MISTO V21 INICIADO - MTF Hierárquico");
   EventSetMillisecondTimer(350);
   DesenharTudo(); ChartRedraw();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   for(int p = 0; p < NPAN; p++) if(g_cvOk[p]) g_cv[p].Destroy();
   ObjectsDeleteAll(0, P);
   ChartRedraw();
  }

void OnTick()
  {
   Passo();
   if(MQLInfoInteger(MQL_TESTER)) { ulong now = GetTickCount(); if(now - g_lastDraw > 250) { g_lastDraw = now; DesenharTudo(); ChartRedraw(); } }
  }

void OnTimer() { Passo(); DesenharTudo(); ChartRedraw(); }
//+------------------------------------------------------------------+