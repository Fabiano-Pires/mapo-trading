//+------------------------------------------------------------------+
//|                                              GRID_PRO_SINAIS.mq5 |
//|  Sinais COMPRA/VENDA + SL + 3 alvos + trailing com step + stats  |
//+------------------------------------------------------------------+
#property copyright "2026"
#property version   "1.00"
#property description "Plota sinais (pullback / rompimento / lateral) com Entrada, SL, TP1-TP3 e trailing com step."
#property description "Os sinais usam só barras FECHADAS (não repintam). O painel mostra o desempenho REAL do histórico."
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   2

#property indicator_label1  "COMPRA"
#property indicator_type1   DRAW_ARROW
#property indicator_color1  clrLime
#property indicator_width1  2
#property indicator_label2  "VENDA"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrRed
#property indicator_width2  2

#define PFX_ "GPS_"

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input group "=== SINAIS ==="
input ENUM_TIMEFRAMES Trend_TF         = PERIOD_H6;  // Timeframe da tendência (EMA50/200)
input int    ADX_Min                   = 22;         //20 ADX mínimo p/ sinais de tendência
input int    Max_Bars                  = 120;        //600 Barras analisadas no histórico
input bool   Use_Pullback              = true;       // Sinal: pullback na EMA21 a favor da tendência
input bool   Use_Breakout              = true;       // Sinal: rompimento (Donchian) a favor da tendência
input bool   Use_Range                 = true;       // Sinal: reversão nas Bollinger quando lateral
input double Pullback_Tol_ATR          = 0.35;       // Tolerância do toque na EMA21 (ATR)
input int    Donchian_Bars             = 30;         // Janela do rompimento
input bool   Allow_Overlap             = false;      // false = 1 operação por vez

input group "=== STOP E ALVOS ==="
input int    Swing_Bars                = 5;          // SL atrás do swing das últimas N barras
input double SL_ATR_Min                = 1.0;        // Distância mínima do SL (ATR)
input double SL_ATR_Max                = 2.5;        // Distância máxima do SL (ATR)
input double TP1_R                     = 1.0;        // TP1 em múltiplos do risco
input double TP2_R                     = 2.0;
input double TP3_R                     = 3.0;
input double Part1_Pct                 = 40.0;       // % da posição fechada no TP1
input double Part2_Pct                 = 30.0;       // % da posição fechada no TP2 (resto vai ao TP3)

input group "=== TRAILING COM STEP ==="
input int    Trail_After_Stage         = 1;          // 0 = sem trailing | 1 = após TP1 | 2 = após TP2
input bool   Lock_TP1_At_TP2           = true;       // Ao bater TP2, SL sobe para o TP1
input double Trail_ATR                 = 1.5;        // Distância do trailing atrás do extremo (ATR)
input double Trail_Step_ATR            = 0.3;        // Só sobe o SL se o ganho for >= step (ATR)

input group "=== VISUAL E ALERTAS ==="
input int    Max_Trades_Drawn          = 6;          // Quantas operações recentes desenham as linhas
input bool   Show_Panel                = true;
input int    Panel_X                   = 10;
input int    Panel_Y                   = 22;
input bool   Alert_Popup               = true;
input bool   Alert_Push                = false;
input bool   Alert_Sound               = true;

//+------------------------------------------------------------------+
//| Dados                                                            |
//+------------------------------------------------------------------+
struct Trd
{
   int      dir;
   int      sigShift, entryShift, exitShift, stage, status;   // status: 0 ativo, 1 ganho, 2 perda, 3 zero a zero
   double   entry, sl0, tp1, tp2, tp3, risk, exitPrice, R, curSL;
   datetime tEntry;
   datetime slT[40];
   double   slV[40];
   int      slN;
   string   type;
};

double bufBuy[], bufSell[];
int hEma = INVALID_HANDLE, hEmaS = INVALID_HANDLE, hAtr = INVALID_HANDLE, hAdx = INVALID_HANDLE;
int hRsi = INVALID_HANDLE, hBb = INVALID_HANDLE, hT72 = INVALID_HANDLE, hT288 = INVALID_HANDLE;

MqlRates g_r[];
double a_ema[], a_emaS[], a_atr[], a_adx[], a_rsi[], a_bbU[], a_bbL[];
double a_t72[], a_t288[], a_tc[];
Trd    g_tr[];
int    g_nTr = 0;
int    g_bias = 0, g_score = 0;
datetime g_lastAlert = 0;
bool   g_firstRun = true;

//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, bufBuy, INDICATOR_DATA);
   SetIndexBuffer(1, bufSell, INDICATOR_DATA);
   PlotIndexSetInteger(0, PLOT_ARROW, 233);
   PlotIndexSetInteger(1, PLOT_ARROW, 234);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, 0.0);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, 0.0);
   ArraySetAsSeries(bufBuy, true);
   ArraySetAsSeries(bufSell, true);
   IndicatorSetString(INDICATOR_SHORTNAME, "GRID PRO SINAIS");

   hEma  = iMA(_Symbol, PERIOD_CURRENT, 26, 0, MODE_EMA, PRICE_CLOSE);
   hEmaS = iMA(_Symbol, PERIOD_CURRENT, 72, 0, MODE_EMA, PRICE_CLOSE);
   hAtr  = iATR(_Symbol, PERIOD_CURRENT, 14);
   hAdx  = iADX(_Symbol, PERIOD_CURRENT, 14);
   hRsi  = iRSI(_Symbol, PERIOD_CURRENT, 14, PRICE_CLOSE);
   hBb   = iBands(_Symbol, PERIOD_CURRENT, 26, 0, 2.0, PRICE_CLOSE);
   hT72  = iMA(_Symbol, Trend_TF, 72, 0, MODE_EMA, PRICE_CLOSE);
   hT288 = iMA(_Symbol, Trend_TF, 288, 0, MODE_EMA, PRICE_CLOSE);
   if(hEma == INVALID_HANDLE || hEmaS == INVALID_HANDLE || hAtr == INVALID_HANDLE || hAdx == INVALID_HANDLE ||
      hRsi == INVALID_HANDLE || hBb == INVALID_HANDLE || hT72 == INVALID_HANDLE || hT288 == INVALID_HANDLE)
      return INIT_FAILED;
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, PFX_);
   if(hEma != INVALID_HANDLE)  IndicatorRelease(hEma);
   if(hEmaS != INVALID_HANDLE) IndicatorRelease(hEmaS);
   if(hAtr != INVALID_HANDLE)  IndicatorRelease(hAtr);
   if(hAdx != INVALID_HANDLE)  IndicatorRelease(hAdx);
   if(hRsi != INVALID_HANDLE)  IndicatorRelease(hRsi);
   if(hBb != INVALID_HANDLE)   IndicatorRelease(hBb);
   if(hT72 != INVALID_HANDLE)  IndicatorRelease(hT72);
   if(hT288 != INVALID_HANDLE) IndicatorRelease(hT288);
   ChartRedraw();
}

//+------------------------------------------------------------------+
bool Load(int h, int b, int cnt, double &a[])
{
   ArraySetAsSeries(a, true);
   return (CopyBuffer(h, b, 0, cnt, a) == cnt);
}

int BiasAt(int s, int &score)
{
   int ts = iBarShift(_Symbol, Trend_TF, g_r[s].time, false) + 1;
   if(ts < 1 || ts >= ArraySize(a_t288) || ts >= ArraySize(a_t72) || ts >= ArraySize(a_tc)) { score = 0; return 0; }
   int sc = 0;
   sc += (a_tc[ts] > a_t288[ts]) ? 1 : -1;
   sc += (a_t72[ts] > a_t288[ts]) ? 1 : -1;
   sc += (a_ema[s] > a_emaS[s]) ? 1 : -1;
   score = sc;
   return (sc >= 2) ? 1 : ((sc <= -2) ? -1 : 0);
}

// Retorna 1 (compra), -1 (venda) ou 0 — só com dados da barra s já FECHADA
int SignalAt(int s, string &type)
{
   double atr = a_atr[s];
   if(atr <= 0) return 0;
   int score = 0;
   int bias = BiasAt(s, score);
   double cl = g_r[s].close, op = g_r[s].open, hi = g_r[s].high, lo = g_r[s].low;
   double adx = a_adx[s], rsi = a_rsi[s], rsiP = a_rsi[s + 1];
   bool bull = (cl > op), bear = (cl < op);

   double dH = -DBL_MAX, dL = DBL_MAX;
   for(int k = s + 1; k <= s + Donchian_Bars; k++)
   {
      if(g_r[k].high > dH) dH = g_r[k].high;
      if(g_r[k].low < dL) dL = g_r[k].low;
   }

   if(bias > 0 && adx >= ADX_Min)
   {
      if(Use_Pullback && lo <= a_ema[s] + Pullback_Tol_ATR * atr && cl > a_ema[s] && bull && rsi >= 40.0 && rsi <= 68.0 && rsi > rsiP)
      { type = "PULLBACK"; return 1; }
      if(Use_Breakout && cl > dH && adx > a_adx[s + 2] && (cl - a_ema[s]) < 1.5 * atr && (cl - op) > 0.3 * atr)
      { type = "ROMPIMENTO"; return 1; }
   }
   if(bias < 0 && adx >= ADX_Min)
   {
      if(Use_Pullback && hi >= a_ema[s] - Pullback_Tol_ATR * atr && cl < a_ema[s] && bear && rsi <= 60.0 && rsi >= 32.0 && rsi < rsiP)
      { type = "PULLBACK"; return -1; }
      if(Use_Breakout && cl < dL && adx > a_adx[s + 2] && (a_ema[s] - cl) < 1.5 * atr && (op - cl) > 0.3 * atr)
      { type = "ROMPIMENTO"; return -1; }
   }
   if(bias == 0 && Use_Range)
   {
      if(lo <= a_bbL[s] && cl > a_bbL[s] && bull && rsi < 40.0) { type = "LATERAL"; return 1; }
      if(hi >= a_bbU[s] && cl < a_bbU[s] && bear && rsi > 60.0) { type = "LATERAL"; return -1; }
   }
   return 0;
}

void AddSL(Trd &t, datetime tm, double lv)
{
   if(t.slN >= 40) { t.slV[39] = lv; t.slT[39] = tm; return; }
   t.slT[t.slN] = tm;
   t.slV[t.slN] = lv;
   t.slN++;
}

// Simula a operação barra a barra (conservador: se SL e alvo na mesma barra, vale o SL)
void Simulate(Trd &t)
{
   double p1 = MathMin(1.0, MathMax(0.0, Part1_Pct / 100.0));
   double p2 = MathMin(1.0 - p1, MathMax(0.0, Part2_Pct / 100.0));
   bool buy = (t.dir > 0);
   double sl = t.sl0, rem = 1.0, real = 0.0, ext = t.entry;
   int stage = 0;
   t.slN = 0;
   t.exitShift = -1;
   t.exitPrice = 0;
   AddSL(t, g_r[t.entryShift].time, sl);

   for(int s = t.entryShift; s >= 0; s--)
   {
      double hi = g_r[s].high, lo = g_r[s].low;
      double adv = buy ? lo : hi;
      double fav = buy ? hi : lo;

      if(buy ? (adv <= sl) : (adv >= sl))
      {
         real += rem * (t.dir * (sl - t.entry)) / t.risk;
         rem = 0.0;
         t.exitShift = s; t.exitPrice = sl;
         break;
      }
      if(stage < 1 && (buy ? fav >= t.tp1 : fav <= t.tp1)) { stage = 1; real += p1 * TP1_R; rem -= p1; }
      if(stage < 2 && (buy ? fav >= t.tp2 : fav <= t.tp2)) { stage = 2; real += p2 * TP2_R; rem -= p2; }
      if(stage < 3 && (buy ? fav >= t.tp3 : fav <= t.tp3))
      {
         stage = 3;
         real += rem * TP3_R;
         rem = 0.0;
         t.exitShift = s; t.exitPrice = t.tp3;
         break;
      }

      if(buy) ext = MathMax(ext, hi); else ext = MathMin(ext, lo);
      double nsl = sl;
      if(stage >= 1) nsl = buy ? MathMax(nsl, t.entry) : MathMin(nsl, t.entry);
      if(stage >= 2 && Lock_TP1_At_TP2) nsl = buy ? MathMax(nsl, t.tp1) : MathMin(nsl, t.tp1);
      if(Trail_After_Stage >= 1 && stage >= Trail_After_Stage)
      {
         double tr = buy ? ext - Trail_ATR * a_atr[s] : ext + Trail_ATR * a_atr[s];
         double stp = Trail_Step_ATR * a_atr[s];
         if(buy ? (tr >= nsl + stp) : (tr <= nsl - stp)) nsl = tr;
      }
      nsl = NormalizeDouble(nsl, _Digits);
      if(MathAbs(nsl - sl) > _Point)
      {
         sl = nsl;
         datetime tm = (s > 0) ? g_r[s - 1].time : g_r[0].time + PeriodSeconds();
         AddSL(t, tm, sl);
      }
   }
   t.stage = stage;
   t.curSL = sl;
   if(t.exitShift < 0)
   {
      t.status = 0;
      t.R = real + rem * (t.dir * (g_r[0].close - t.entry)) / t.risk;
   }
   else
   {
      t.R = real;
      t.status = (real > 0.05) ? 1 : ((real < -0.05) ? 2 : 3);
   }
}

//+------------------------------------------------------------------+
bool Build(int rates_total)
{
   int N = MathMin(Max_Bars, rates_total - 120);
   if(N < 50) return false;
   int cnt = N + Donchian_Bars + Swing_Bars + 20;
   ArraySetAsSeries(g_r, true);
   if(CopyRates(_Symbol, PERIOD_CURRENT, 0, cnt, g_r) < cnt) return false;
   if(!Load(hEma, 0, cnt, a_ema) || !Load(hEmaS, 0, cnt, a_emaS) || !Load(hAtr, 0, cnt, a_atr) ||
      !Load(hAdx, 0, cnt, a_adx) || !Load(hRsi, 0, cnt, a_rsi) || !Load(hBb, 1, cnt, a_bbU) || !Load(hBb, 2, cnt, a_bbL))
      return false;

   int tsMax = iBarShift(_Symbol, Trend_TF, g_r[N].time, false);
   if(tsMax < 0) return false;
   int tcnt = tsMax + 5;
   if(!Load(hT72, 0, tcnt, a_t72) || !Load(hT288, 0, tcnt, a_t288)) return false;
   ArraySetAsSeries(a_tc, true);
   if(CopyClose(_Symbol, Trend_TF, 0, tcnt, a_tc) != tcnt) return false;

   ArrayInitialize(bufBuy, 0.0);
   ArrayInitialize(bufSell, 0.0);
   g_nTr = 0;
   ArrayResize(g_tr, 0);

   int lastExit = N + 5;
   for(int s = N; s >= 1; s--)
   {
      if(!Allow_Overlap)
      {
         if(lastExit == -1) break;
         if(s >= lastExit) continue;
      }
      string type = "";
      int dir = SignalAt(s, type);
      if(dir == 0) continue;

      int e = s - 1;
      double atr = a_atr[s];
      double entry = g_r[e].open;
      double swing = (dir > 0) ? DBL_MAX : -DBL_MAX;
      for(int k = s; k < s + Swing_Bars; k++)
      {
         if(dir > 0) swing = MathMin(swing, g_r[k].low);
         else        swing = MathMax(swing, g_r[k].high);
      }
      double slc = (dir > 0) ? swing - 0.1 * atr : swing + 0.1 * atr;
      double dist = MathAbs(entry - slc);
      dist = MathMax(SL_ATR_Min * atr, MathMin(SL_ATR_Max * atr, dist));

      ArrayResize(g_tr, g_nTr + 1);
      g_tr[g_nTr].dir = dir;
      g_tr[g_nTr].sigShift = s;
      g_tr[g_nTr].entryShift = e;
      g_tr[g_nTr].entry = NormalizeDouble(entry, _Digits);
      g_tr[g_nTr].risk = dist;
      g_tr[g_nTr].sl0 = NormalizeDouble(entry - dir * dist, _Digits);
      g_tr[g_nTr].tp1 = NormalizeDouble(entry + dir * TP1_R * dist, _Digits);
      g_tr[g_nTr].tp2 = NormalizeDouble(entry + dir * TP2_R * dist, _Digits);
      g_tr[g_nTr].tp3 = NormalizeDouble(entry + dir * TP3_R * dist, _Digits);
      g_tr[g_nTr].tEntry = g_r[e].time;
      g_tr[g_nTr].type = type;
      Simulate(g_tr[g_nTr]);
      lastExit = g_tr[g_nTr].exitShift;

      if(dir > 0) bufBuy[s] = g_r[s].low - 0.5 * atr;
      else        bufSell[s] = g_r[s].high + 0.5 * atr;
      g_nTr++;
   }
   g_bias = BiasAt(1, g_score);
   return true;
}

//+------------------------------------------------------------------+
//| Desenho                                                          |
//+------------------------------------------------------------------+
void TLine(string n, datetime t1, double p1, datetime t2, double p2, color c, int w, ENUM_LINE_STYLE st)
{
   if(t2 <= t1) t2 = t1 + PeriodSeconds();
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_TREND, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, n, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, n, OBJPROP_PRICE, 0, p1);
   ObjectSetInteger(0, n, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, n, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_WIDTH, w);
   ObjectSetInteger(0, n, OBJPROP_STYLE, st);
   ObjectSetInteger(0, n, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
}

void TText(string n, datetime t, double p, string txt, color c)
{
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_TEXT, 0, t, p);
   ObjectSetInteger(0, n, OBJPROP_TIME, 0, t);
   ObjectSetDouble(0, n, OBJPROP_PRICE, 0, p);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);
   ObjectSetString(0, n, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_ANCHOR, ANCHOR_LEFT);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
}

void DrawTrade(Trd &t, bool labels)
{
   string base = PFX_ + IntegerToString((long)t.tEntry) + "_";
   datetime t1 = t.tEntry;
   datetime t2 = (t.exitShift >= 0) ? g_r[t.exitShift].time + PeriodSeconds() : g_r[0].time + PeriodSeconds() * 8;

   TLine(base + "EN", t1, t.entry, t2, t.entry, clrDodgerBlue, 1, STYLE_DOT);
   TLine(base + "T1", t1, t.tp1, t2, t.tp1, clrLimeGreen, 1, STYLE_SOLID);
   TLine(base + "T2", t1, t.tp2, t2, t.tp2, clrSpringGreen, 1, STYLE_SOLID);
   TLine(base + "T3", t1, t.tp3, t2, t.tp3, clrAqua, 1, STYLE_SOLID);
   for(int j = 0; j < t.slN; j++)
   {
      datetime a = t.slT[j];
      datetime b = (j + 1 < t.slN) ? t.slT[j + 1] : t2;
      TLine(base + "SL" + IntegerToString(j), a, t.slV[j], b, t.slV[j], (j == 0 ? clrTomato : clrOrange), (j == t.slN - 1 ? 2 : 1), STYLE_SOLID);
   }
   if(labels)
   {
      TText(base + "LE", t2, t.entry, " ENTRADA " + DoubleToString(t.entry, _Digits), clrDodgerBlue);
      TText(base + "L1", t2, t.tp1, " TP1 " + DoubleToString(t.tp1, _Digits), clrLimeGreen);
      TText(base + "L2", t2, t.tp2, " TP2 " + DoubleToString(t.tp2, _Digits), clrSpringGreen);
      TText(base + "L3", t2, t.tp3, " TP3 " + DoubleToString(t.tp3, _Digits), clrAqua);
      TText(base + "LS", t2, t.curSL, (t.slN > 1 ? " SL (trailing) " : " SL ") + DoubleToString(t.curSL, _Digits), clrOrange);
   }
}

void PRect(string n, int x, int y, int w, int h)
{
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, C'12,16,22');
   ObjectSetInteger(0, n, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, n, OBJPROP_COLOR, C'0,200,180');
   ObjectSetInteger(0, n, OBJPROP_BACK, false);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
}

void PLbl(string n, int x, int y, string txt, color c)
{
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, n, OBJPROP_TEXT, (txt == "" ? " " : txt));
   ObjectSetString(0, n, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
}

void DrawPanel()
{
   int closed = 0, tp1hits = 0, wins = 0;
   double sumR = 0, gW = 0, gL = 0;
   for(int i = 0; i < g_nTr; i++)
   {
      if(g_tr[i].status == 0) continue;
      closed++;
      if(g_tr[i].stage >= 1) tp1hits++;
      if(g_tr[i].status == 1) { wins++; gW += g_tr[i].R; }
      if(g_tr[i].status == 2) gL += -g_tr[i].R;
      sumR += g_tr[i].R;
   }
   string reg = (g_bias == 0) ? "LATERAL" : ((g_bias > 0) ? "TENDÊNCIA DE ALTA" : "TENDÊNCIA DE BAIXA");
   string l0 = StringFormat("GRID PRO SINAIS | %s %s", _Symbol, EnumToString((ENUM_TIMEFRAMES)_Period));
   string l1 = StringFormat("Regime: %s | Placar %+d | ADX %.0f | RSI %.0f", reg, g_score, a_adx[1], a_rsi[1]);
   string l2, l3, l4, l5;
   if(closed > 0)
   {
      l2 = StringFormat("Histórico: %d operações encerradas | R total %+.1f | R médio %+.2f", closed, sumR, sumR / closed);
      l3 = StringFormat("Chegou ao TP1: %.0f%% | Fechou no lucro: %.0f%% | Fator de lucro: %s",
                        100.0 * tp1hits / closed, 100.0 * wins / closed, (gL > 0 ? DoubleToString(gW / gL, 2) : "n/d"));
   }
   else { l2 = "Histórico: sem operações encerradas"; l3 = ""; }

   color cl = clrSilver;
   if(g_nTr > 0)
   {
      Trd lt = g_tr[g_nTr - 1];
      string st = (lt.status == 0) ? StringFormat("ATIVA %+.2fR", lt.R) : ((lt.status == 1) ? StringFormat("GANHO %+.2fR", lt.R) : ((lt.status == 2) ? StringFormat("PERDA %+.2fR", lt.R) : "ZERO A ZERO"));
      l4 = StringFormat("ÚLTIMO: %s %s | Ent %s SL %s", (lt.dir > 0 ? "COMPRA" : "VENDA"), lt.type, DoubleToString(lt.entry, _Digits), DoubleToString(lt.sl0, _Digits));
      l5 = StringFormat("TP1 %s TP2 %s TP3 %s | SL atual %s | %s", DoubleToString(lt.tp1, _Digits), DoubleToString(lt.tp2, _Digits),
                        DoubleToString(lt.tp3, _Digits), DoubleToString(lt.curSL, _Digits), st);
      cl = (lt.dir > 0) ? clrLime : clrTomato;
   }
   else { l4 = "Nenhum sinal no período analisado."; l5 = ""; }

   PRect(PFX_ + "PBG", Panel_X, Panel_Y, 560, 112);
   PLbl(PFX_ + "P0", Panel_X + 8, Panel_Y + 5, l0, C'0,200,180');
   PLbl(PFX_ + "P1", Panel_X + 8, Panel_Y + 21, l1, clrWhite);
   PLbl(PFX_ + "P2", Panel_X + 8, Panel_Y + 37, l2, clrWhite);
   PLbl(PFX_ + "P3", Panel_X + 8, Panel_Y + 53, l3, clrWhite);
   PLbl(PFX_ + "P4", Panel_X + 8, Panel_Y + 69, l4, cl);
   PLbl(PFX_ + "P5", Panel_X + 8, Panel_Y + 85, l5, cl);
   PLbl(PFX_ + "P6", Panel_X + 8, Panel_Y + 99, "Simulação sem spread/slippage. Passado não garante futuro.", clrDimGray);
}

void DoAlerts()
{
   if(g_nTr == 0) return;
   Trd lt = g_tr[g_nTr - 1];
   if(lt.sigShift != 1) return;
   datetime key = g_r[1].time;
   if(g_firstRun) { g_lastAlert = key; return; }
   if(key == g_lastAlert) return;
   g_lastAlert = key;
   string msg = StringFormat("%s %s %s | Entrada %s | SL %s | TP1 %s | TP2 %s | TP3 %s", _Symbol, (lt.dir > 0 ? "COMPRA" : "VENDA"), lt.type,
                             DoubleToString(lt.entry, _Digits), DoubleToString(lt.sl0, _Digits), DoubleToString(lt.tp1, _Digits),
                             DoubleToString(lt.tp2, _Digits), DoubleToString(lt.tp3, _Digits));
   if(Alert_Popup) Alert(msg);
   if(Alert_Push) SendNotification(msg);
   if(Alert_Sound) PlaySound("alert.wav");
}

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[], const double &open[],
                const double &high[], const double &low[], const double &close[], const long &tick_volume[],
                const long &volume[], const int &spread[])
{
   static datetime lastBar = 0;
   static uint lastMs = 0;
   datetime t0 = iTime(_Symbol, PERIOD_CURRENT, 0);
   bool nb = (t0 != lastBar) || (prev_calculated == 0);
   uint ms = GetTickCount();
   if(!nb && ms - lastMs < 1500) return rates_total;
   lastMs = ms;

   if(nb) ObjectsDeleteAll(0, PFX_);
   if(!Build(rates_total)) return 0;
   lastBar = t0;

   int from = MathMax(0, g_nTr - Max_Trades_Drawn);
   for(int k = from; k < g_nTr; k++) DrawTrade(g_tr[k], (k == g_nTr - 1));
   if(Show_Panel) DrawPanel();
   DoAlerts();
   g_firstRun = false;
   ChartRedraw();
   return rates_total;
}
//+------------------------------------------------------------------+
