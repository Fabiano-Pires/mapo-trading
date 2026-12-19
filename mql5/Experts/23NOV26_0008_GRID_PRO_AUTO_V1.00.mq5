//+------------------------------------------------------------------+
//|                                                GRID_PRO_AUTO.mq5 |
//|  Opera os sinais: SL + TP1/TP2/TP3 com parciais + trailing/step  |
//+------------------------------------------------------------------+
#property copyright "2026"
#property version   "1.00"
#property description "Robô dos sinais GRID PRO: entrada a mercado, SL e TP3 na corretora, parciais em TP1/TP2,"
#property description "SL sobe para o zero a zero e para o TP1, trailing com step, Cofre diário e Cockpit."
#property strict

#include <Trade/Trade.mqh>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

#define PFX      "GPA_"
#define PFXS     "GPAS_"
#define GS       84
#define PANEL_W  392

enum ENUM_DIR_MODE { DIRM_BOTH = 0, DIRM_BUY = 1, DIRM_SELL = 2 };
enum ENUM_THEME    { THM_ABYSS = 0, THM_MATRIX = 1, THM_AMBER = 2, THM_LIGHT = 3 };

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input group "=== 1. SINAIS ==="
input ENUM_DIR_MODE   Direction_Mode      = DIRM_BOTH;   // Filtro de direção (também no botão DIR)
input ENUM_TIMEFRAMES Trend_TF            = PERIOD_H4;   // Timeframe da tendência (EMA50/200)
input int    ADX_Min                      = 20;
input bool   Use_Pullback                 = true;
input bool   Use_Breakout                 = true;
input bool   Use_Range                    = true;
input double Pullback_Tol_ATR             = 0.25;
input int    Donchian_Bars                = 20;

input group "=== 2. STOP E ALVOS ==="
input int    Swing_Bars                   = 5;
input double SL_ATR_Min                   = 1.0;
input double SL_ATR_Max                   = 2.5;
input double TP1_R                        = 1.0;
input double TP2_R                        = 2.0;
input double TP3_R                        = 3.0;         // TP3 vai como TP na corretora
input double Part1_Pct                    = 40.0;        // % fechado no TP1 (se o lote permitir dividir)
input double Part2_Pct                    = 30.0;        // % fechado no TP2

input group "=== 3. TRAILING COM STEP ==="
input int    Trail_After_Stage            = 1;           // 0 = sem trailing | 1 = após TP1 | 2 = após TP2
input bool   Lock_TP1_At_TP2              = true;        // No TP2, SL sobe para o TP1
input double BE_Offset_Points             = 20;          // Zero a zero + folga (pontos)
input double Trail_ATR                    = 1.5;
input double Trail_Step_ATR               = 0.3;

input group "=== 4. RISCO ==="
input double Risk_Pct                     = 1.0;         // Risco por operação (% do saldo)
input double Max_Risk_Pct_Hard            = 5.0;         // Se o lote mínimo arrisca mais que isso, NÃO opera
input int    Max_Positions                = 1;
input double Min_Margin_Level             = 300.0;
input int    Stop_Buffer_Points           = 30;

input group "=== 5. COFRE ==="
input double Day_Target_Pct               = 10.0;
input double Day_Trail_Step_Pct           = 3.0;
input double Day_Loss_Limit_Pct           = 8.0;
input double Max_DD_Pct                   = 30.0;
input int    Halt_Hours                   = 12;
input bool   Reset_Peak_On_Start          = false;

input group "=== 6. FILTROS ==="
input int    Max_Spread_Points            = 80;
input bool   Use_Hours                    = true;
input int    Hour_Start                   = 1;
input int    Hour_End                     = 22;
input bool   Close_Friday                 = true;
input int    Friday_NoNew_Hour            = 18;
input int    Friday_Close_Hour            = 21;

input group "=== 7. GERAIS ==="
input long   MagicNumber                  = 777002;
input string Comment_Prefix               = "GPA";
input int    Slippage_Points              = 30;

input group "=== 8. COCKPIT ==="
input bool       Show_Cockpit             = true;
input ENUM_THEME Cockpit_Theme            = THM_ABYSS;
input int        Panel_X                  = 12;
input int        Panel_Y                  = 28;
input bool       Draw_Chart_Lines         = true;

//+------------------------------------------------------------------+
//| Globais                                                          |
//+------------------------------------------------------------------+
struct PosSt { ulong tk; bool p1; bool p2; double ext; };

CTrade   trade;
PosSt    g_ps[];
MqlRates g_r[];
double   g_point = 0, g_tick = 0;
int      g_digits = 2;
long     g_stopsLvl = 0;
bool     g_hedging = true;

int hEma = INVALID_HANDLE, hEmaS = INVALID_HANDLE, hAtr = INVALID_HANDLE, hAdx = INVALID_HANDLE;
int hRsi = INVALID_HANDLE, hBb = INVALID_HANDLE, hT50 = INVALID_HANDLE, hT200 = INVALID_HANDLE;

double   g_atr = 0, g_adx = 0, g_rsi = 50;
int      g_bias = 0, g_score = 0;
int      g_lastSigDir = 0;
string   g_lastSigType = "";
datetime g_lastSigTime = 0;

bool     g_paused = false;
int      g_dirMode = 0;
datetime g_haltUntil = 0;
double   g_peakEq = 0, g_dayStartEq = 0, g_dayPeakEq = 0;
datetime g_dayKey = 0;
bool     g_dayArmed = false, g_dayHalt = false;

string   g_led[6];
int      g_theme = 0;
bool     g_collapsed = false;
int      g_tickPos = 0;
int      g_gLast[4];

color cBg, cHdr, cCard, cBrd, cTit, cTxt, cBuy, cSell, cNeu, cWarn, cAcc, cBtn, cGBg;

//+------------------------------------------------------------------+
//| Utilitários                                                      |
//+------------------------------------------------------------------+
double NP(double p)
{
   if(g_tick > 0) p = MathRound(p / g_tick) * g_tick;
   return NormalizeDouble(p, g_digits);
}

double ClampD(double v, double lo, double hi)
{
   if(v < lo) return lo;
   if(v > hi) return hi;
   return v;
}

double Get(int h, int b, int s)
{
   double a[];
   if(CopyBuffer(h, b, s, 1, a) != 1) return 0.0;
   return a[0];
}

void Led(string m)
{
   for(int i = 5; i > 0; i--) g_led[i] = g_led[i - 1];
   g_led[0] = TimeToString(TimeCurrent(), TIME_MINUTES | TIME_SECONDS) + " " + m;
   Print("[GPA] ", m);
}

bool Done()
{
   uint r = trade.ResultRetcode();
   return (r == TRADE_RETCODE_DONE || r == TRADE_RETCODE_PLACED || r == TRADE_RETCODE_DONE_PARTIAL);
}

string GK(string n)
{
   return "GPA_" + IntegerToString((long)AccountInfoInteger(ACCOUNT_LOGIN)) + "_" + IntegerToString(MagicNumber) + "_" + n;
}

void SaveState()
{
   if(MQLInfoInteger(MQL_TESTER)) return;
   GlobalVariableSet(GK("peak"), g_peakEq);
   GlobalVariableSet(GK("dkey"), (double)g_dayKey);
   GlobalVariableSet(GK("dstart"), g_dayStartEq);
   GlobalVariableSet(GK("dpeak"), g_dayPeakEq);
   GlobalVariableSet(GK("dhalt"), g_dayHalt ? 1.0 : 0.0);
   GlobalVariableSet(GK("darm"), g_dayArmed ? 1.0 : 0.0);
   GlobalVariableSet(GK("halt"), (double)g_haltUntil);
}

void LoadState()
{
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   g_peakEq = eq;
   if(MQLInfoInteger(MQL_TESTER)) return;
   if(GlobalVariableCheck(GK("peak")) && !Reset_Peak_On_Start) g_peakEq = MathMax(eq, GlobalVariableGet(GK("peak")));
   if(GlobalVariableCheck(GK("dkey")))
   {
      g_dayKey     = (datetime)GlobalVariableGet(GK("dkey"));
      g_dayStartEq = GlobalVariableGet(GK("dstart"));
      g_dayPeakEq  = GlobalVariableGet(GK("dpeak"));
      g_dayHalt    = (GlobalVariableGet(GK("dhalt")) > 0.5);
      g_dayArmed   = (GlobalVariableGet(GK("darm")) > 0.5);
   }
   if(GlobalVariableCheck(GK("halt"))) g_haltUntil = (datetime)GlobalVariableGet(GK("halt"));
}

//+------------------------------------------------------------------+
//| Init / Deinit                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   g_point    = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   g_tick     = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(g_tick <= 0) g_tick = g_point;
   g_digits   = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   g_stopsLvl = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   g_hedging  = ((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);

   trade.SetExpertMagicNumber((ulong)MagicNumber);
   trade.SetDeviationInPoints(Slippage_Points);
   trade.SetTypeFillingBySymbol(_Symbol);

   hEma  = iMA(_Symbol, PERIOD_CURRENT, 21, 0, MODE_EMA, PRICE_CLOSE);
   hEmaS = iMA(_Symbol, PERIOD_CURRENT, 55, 0, MODE_EMA, PRICE_CLOSE);
   hAtr  = iATR(_Symbol, PERIOD_CURRENT, 14);
   hAdx  = iADX(_Symbol, PERIOD_CURRENT, 14);
   hRsi  = iRSI(_Symbol, PERIOD_CURRENT, 14, PRICE_CLOSE);
   hBb   = iBands(_Symbol, PERIOD_CURRENT, 20, 0, 2.0, PRICE_CLOSE);
   hT50  = iMA(_Symbol, Trend_TF, 50, 0, MODE_EMA, PRICE_CLOSE);
   hT200 = iMA(_Symbol, Trend_TF, 200, 0, MODE_EMA, PRICE_CLOSE);
   if(hEma == INVALID_HANDLE || hEmaS == INVALID_HANDLE || hAtr == INVALID_HANDLE || hAdx == INVALID_HANDLE ||
      hRsi == INVALID_HANDLE || hBb == INVALID_HANDLE || hT50 == INVALID_HANDLE || hT200 == INVALID_HANDLE)
   {
      Print("Erro ao criar indicadores.");
      return INIT_FAILED;
   }

   g_dirMode = (int)Direction_Mode;
   g_theme = (int)Cockpit_Theme;
   ApplyTheme(g_theme);
   ArrayInitialize(g_gLast, -1);
   for(int j = 0; j < 6; j++) g_led[j] = "";
   LoadState();
   string tmp;
   EvalSignal(tmp);
   Led("Robô iniciado em " + _Symbol);
   EventSetMillisecondTimer(500);
   DrawCockpit();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   SaveState();
   ObjectsDeleteAll(0, PFX);
   ObjectsDeleteAll(0, PFXS);
   for(int i = 0; i < 4; i++) ResourceFree("::GPA_g" + IntegerToString(i));
   if(hEma != INVALID_HANDLE)  IndicatorRelease(hEma);
   if(hEmaS != INVALID_HANDLE) IndicatorRelease(hEmaS);
   if(hAtr != INVALID_HANDLE)  IndicatorRelease(hAtr);
   if(hAdx != INVALID_HANDLE)  IndicatorRelease(hAdx);
   if(hRsi != INVALID_HANDLE)  IndicatorRelease(hRsi);
   if(hBb != INVALID_HANDLE)   IndicatorRelease(hBb);
   if(hT50 != INVALID_HANDLE)  IndicatorRelease(hT50);
   if(hT200 != INVALID_HANDLE) IndicatorRelease(hT200);
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Sinal (barra 1 = última fechada)                                 |
//+------------------------------------------------------------------+
int EvalSignal(string &type)
{
   int need = Donchian_Bars + Swing_Bars + 12;
   ArraySetAsSeries(g_r, true);
   if(CopyRates(_Symbol, PERIOD_CURRENT, 0, need, g_r) < need) return 0;
   double atr = Get(hAtr, 0, 1);
   if(atr <= 0) return 0;
   g_atr = atr;

   double ema = Get(hEma, 0, 1), emaS = Get(hEmaS, 0, 1);
   double adx = Get(hAdx, 0, 1), adx3 = Get(hAdx, 0, 3);
   double rsi = Get(hRsi, 0, 1), rsiP = Get(hRsi, 0, 2);
   double bbU = Get(hBb, 1, 1), bbL = Get(hBb, 2, 1);
   int ts = iBarShift(_Symbol, Trend_TF, g_r[1].time, false) + 1;
   double t50 = Get(hT50, 0, ts), t200 = Get(hT200, 0, ts);
   double ct = iClose(_Symbol, Trend_TF, ts);
   if(ema <= 0 || emaS <= 0 || t200 <= 0 || ct <= 0) return 0;

   int sc = 0;
   sc += (ct > t200) ? 1 : -1;
   sc += (t50 > t200) ? 1 : -1;
   sc += (ema > emaS) ? 1 : -1;
   g_score = sc;
   g_bias = (sc >= 2) ? 1 : ((sc <= -2) ? -1 : 0);
   g_adx = adx;
   g_rsi = rsi;

   double cl = g_r[1].close, op = g_r[1].open, hi = g_r[1].high, lo = g_r[1].low;
   bool bull = (cl > op), bear = (cl < op);
   double dH = -DBL_MAX, dL = DBL_MAX;
   for(int k = 2; k <= 1 + Donchian_Bars; k++)
   {
      if(g_r[k].high > dH) dH = g_r[k].high;
      if(g_r[k].low < dL) dL = g_r[k].low;
   }

   if(g_bias > 0 && adx >= ADX_Min)
   {
      if(Use_Pullback && lo <= ema + Pullback_Tol_ATR * atr && cl > ema && bull && rsi >= 40.0 && rsi <= 68.0 && rsi > rsiP)
      { type = "PULLBACK"; return 1; }
      if(Use_Breakout && cl > dH && adx > adx3 && (cl - ema) < 1.5 * atr && (cl - op) > 0.3 * atr)
      { type = "ROMPIMENTO"; return 1; }
   }
   if(g_bias < 0 && adx >= ADX_Min)
   {
      if(Use_Pullback && hi >= ema - Pullback_Tol_ATR * atr && cl < ema && bear && rsi <= 60.0 && rsi >= 32.0 && rsi < rsiP)
      { type = "PULLBACK"; return -1; }
      if(Use_Breakout && cl < dL && adx > adx3 && (ema - cl) < 1.5 * atr && (op - cl) > 0.3 * atr)
      { type = "ROMPIMENTO"; return -1; }
   }
   if(g_bias == 0 && Use_Range)
   {
      if(lo <= bbL && cl > bbL && bull && rsi < 40.0) { type = "LATERAL"; return 1; }
      if(hi >= bbU && cl < bbU && bear && rsi > 60.0) { type = "LATERAL"; return -1; }
   }
   return 0;
}

string RegimeText()
{
   if(g_bias == 0) return "LATERAL";
   string d = (g_bias > 0) ? "ALTA" : "BAIXA";
   return (g_adx >= ADX_Min) ? ("TENDÊNCIA " + d) : ("TENDÊNCIA FRACA " + d);
}

string DirText()
{
   if(g_dirMode == 1) return "COMPRA";
   if(g_dirMode == 2) return "VENDA";
   return "AMBOS";
}

//+------------------------------------------------------------------+
//| Filtros                                                          |
//+------------------------------------------------------------------+
bool Halted()
{
   return (g_paused || g_dayHalt || TimeCurrent() < g_haltUntil);
}

bool CanOpenNew(string &why)
{
   why = "";
   if(g_paused) { why = "pausado"; return false; }
   if(g_dayHalt) { why = "cofre do dia"; return false; }
   if(TimeCurrent() < g_haltUntil) { why = "pausa pós-DD"; return false; }
   long sp = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(Max_Spread_Points > 0 && sp > Max_Spread_Points) { why = "spread " + IntegerToString(sp); return false; }
   MqlDateTime d;
   TimeToStruct(TimeCurrent(), d);
   if(d.day_of_week == 0 || d.day_of_week == 6) { why = "fim de semana"; return false; }
   if(Use_Hours)
   {
      bool ok = (Hour_Start <= Hour_End) ? (d.hour >= Hour_Start && d.hour < Hour_End) : (d.hour >= Hour_Start || d.hour < Hour_End);
      if(!ok) { why = "fora do horário"; return false; }
   }
   if(Close_Friday && d.day_of_week == 5 && d.hour >= Friday_NoNew_Hour) { why = "sexta"; return false; }
   return true;
}

int CountMyPos()
{
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == MagicNumber) c++;
   }
   return c;
}

void CloseAll(string why)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      trade.PositionClose(tk);
   }
   Led(why);
}

//+------------------------------------------------------------------+
//| Abrir operação: SL, TP3 e lote por risco                         |
//+------------------------------------------------------------------+
void OpenTrade(int dir, string type)
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double entry = (dir > 0) ? ask : bid;
   double atr = g_atr;
   if(atr <= 0 || entry <= 0) return;

   double swing = (dir > 0) ? DBL_MAX : -DBL_MAX;
   for(int k = 1; k <= Swing_Bars; k++)
   {
      if(dir > 0) swing = MathMin(swing, g_r[k].low);
      else        swing = MathMax(swing, g_r[k].high);
   }
   double slc = (dir > 0) ? swing - 0.1 * atr : swing + 0.1 * atr;
   double dist = MathAbs(entry - slc);
   dist = MathMax(SL_ATR_Min * atr, MathMin(SL_ATR_Max * atr, dist));
   dist = MathMax(dist, (g_stopsLvl + Stop_Buffer_Points) * g_point);

   double sl = NP(entry - dir * dist);
   double tp = NP(entry + dir * TP3_R * dist);

   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tv <= 0) tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tsz = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0 || tsz <= 0) return;
   double lossPerLot = dist / tsz * tv;
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);

   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st <= 0) st = 0.01;
   double lot = (bal * Risk_Pct / 100.0) / lossPerLot;
   lot = MathMin(mx, lot);
   lot = MathFloor(lot / st + 1e-9) * st;
   if(lot < mn)
   {
      double riskMin = mn * lossPerLot / bal * 100.0;
      if(riskMin > Max_Risk_Pct_Hard)
      {
         Led(StringFormat("Sinal ignorado: lote mínimo arrisca %.1f%% (limite %.1f%%)", riskMin, Max_Risk_Pct_Hard));
         return;
      }
      lot = mn;
   }
   lot = NormalizeDouble(lot, 3);

   double price = entry, m = 0;
   if(!OrderCalcMargin(dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, lot, price, m)) return;
   double used = AccountInfoDouble(ACCOUNT_MARGIN), eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(used + m > 0 && eq / (used + m) * 100.0 < Min_Margin_Level) { Led("Sinal ignorado: margem insuficiente"); return; }

   string cmt = Comment_Prefix + "|" + type;
   bool ok = (dir > 0) ? trade.Buy(lot, _Symbol, 0.0, sl, tp, cmt) : trade.Sell(lot, _Symbol, 0.0, sl, tp, cmt);
   if(ok && Done())
   {
      Led(StringFormat("%s %s %.2f lt | SL %s | TP3 %s", (dir > 0 ? "COMPRA" : "VENDA"), type, lot, DoubleToString(sl, g_digits), DoubleToString(tp, g_digits)));
      string an = PFXS + "AR_" + IntegerToString((long)g_r[1].time);
      if(ObjectFind(0, an) < 0)
      {
         double ap = (dir > 0) ? g_r[1].low - 0.5 * atr : g_r[1].high + 0.5 * atr;
         ObjectCreate(0, an, (dir > 0) ? OBJ_ARROW_BUY : OBJ_ARROW_SELL, 0, g_r[1].time, ap);
         ObjectSetInteger(0, an, OBJPROP_COLOR, (dir > 0) ? clrLime : clrRed);
         ObjectSetInteger(0, an, OBJPROP_WIDTH, 2);
         ObjectSetInteger(0, an, OBJPROP_SELECTABLE, false);
      }
   }
   else
      Led("Falha ordem: " + IntegerToString((int)trade.ResultRetcode()) + " " + trade.ResultComment());
}

//+------------------------------------------------------------------+
//| Gestão: parciais, SL no zero a zero / TP1, trailing com step     |
//+------------------------------------------------------------------+
int StIdx(ulong tk, int dir, double entry, double sl, double tp1)
{
   int n = ArraySize(g_ps);
   for(int i = 0; i < n; i++) if(g_ps[i].tk == tk) return i;
   ArrayResize(g_ps, n + 1);
   g_ps[n].tk = tk;
   g_ps[n].p1 = (sl > 0) && ((dir > 0) ? (sl >= entry - g_point) : (sl <= entry + g_point));
   g_ps[n].p2 = (sl > 0) && ((dir > 0) ? (sl >= tp1 - g_point) : (sl <= tp1 + g_point));
   g_ps[n].ext = entry;
   return n;
}

void PartialClose(ulong tk, double vol, double pct)
{
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(st <= 0) st = 0.01;
   double pv = MathFloor(vol * pct / 100.0 / st + 1e-9) * st;
   pv = NormalizeDouble(pv, 3);
   if(pv < mn || vol - pv < mn) return;     // lote pequeno demais para dividir
   bool ok = g_hedging ? trade.PositionClosePartial(tk, pv) : trade.PositionClosePartial(_Symbol, pv);
   if(ok && Done()) Led(StringFormat("Parcial %.2f lt fechada (#%I64u)", pv, tk));
}

void ManagePositions()
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double minD = (g_stopsLvl + Stop_Buffer_Points) * g_point;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      int dir = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      double entry = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl = PositionGetDouble(POSITION_SL);
      double tp = PositionGetDouble(POSITION_TP);
      double vol = PositionGetDouble(POSITION_VOLUME);
      if(tp <= 0) continue;
      double R = MathAbs(tp - entry) / TP3_R;
      if(R <= 0) continue;
      double tp1 = entry + dir * TP1_R * R, tp2 = entry + dir * TP2_R * R;
      int ix = StIdx(tk, dir, entry, sl, tp1);

      double px = (dir > 0) ? bid : ask;
      if(dir > 0) g_ps[ix].ext = MathMax(g_ps[ix].ext, bid); else g_ps[ix].ext = MathMin(g_ps[ix].ext, ask);

      if(!g_ps[ix].p1 && (dir > 0 ? px >= tp1 : px <= tp1))
      {
         PartialClose(tk, vol, Part1_Pct);
         g_ps[ix].p1 = true;
         Led("TP1 atingido: SL vai para o zero a zero");
         if(!PositionSelectByTicket(tk)) continue;
         vol = PositionGetDouble(POSITION_VOLUME);
      }
      if(!g_ps[ix].p2 && (dir > 0 ? px >= tp2 : px <= tp2))
      {
         PartialClose(tk, vol, Part2_Pct);
         g_ps[ix].p2 = true;
         Led("TP2 atingido: SL sobe");
         if(!PositionSelectByTicket(tk)) continue;
      }

      double nsl = sl;
      double off = BE_Offset_Points * g_point;
      if(g_ps[ix].p1) nsl = (dir > 0) ? MathMax(nsl, entry + off) : ((nsl > 0) ? MathMin(nsl, entry - off) : entry - off);
      if(g_ps[ix].p2 && Lock_TP1_At_TP2) nsl = (dir > 0) ? MathMax(nsl, tp1) : MathMin(nsl, tp1);
      int stage = g_ps[ix].p2 ? 2 : (g_ps[ix].p1 ? 1 : 0);
      if(Trail_After_Stage >= 1 && stage >= Trail_After_Stage && g_atr > 0)
      {
         double tr = (dir > 0) ? g_ps[ix].ext - Trail_ATR * g_atr : g_ps[ix].ext + Trail_ATR * g_atr;
         double stp = Trail_Step_ATR * g_atr;
         if(dir > 0 ? (tr >= nsl + stp) : (tr <= nsl - stp)) nsl = tr;
      }
      nsl = NP(nsl);
      bool better = (dir > 0) ? (nsl > sl + g_tick * 0.5) : (sl <= 0 || nsl < sl - g_tick * 0.5);
      bool valid = (dir > 0) ? (nsl <= bid - minD) : (nsl >= ask + minD);
      if(better && valid) trade.PositionModify(tk, nsl, tp);
   }

   for(int j = ArraySize(g_ps) - 1; j >= 0; j--)
   {
      if(!PositionSelectByTicket(g_ps[j].tk))
      {
         int n = ArraySize(g_ps);
         g_ps[j] = g_ps[n - 1];
         ArrayResize(g_ps, n - 1);
      }
   }
}

//+------------------------------------------------------------------+
//| Cofre                                                            |
//+------------------------------------------------------------------+
void UpdateCofre()
{
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   datetime now = TimeCurrent();
   datetime day = now - (now % 86400);
   if(day != g_dayKey)
   {
      g_dayKey = day; g_dayStartEq = eq; g_dayPeakEq = eq;
      g_dayArmed = false; g_dayHalt = false;
      Led("Novo dia: base $" + DoubleToString(eq, 2));
   }
   if(eq > g_peakEq) g_peakEq = eq;
   if(eq > g_dayPeakEq) g_dayPeakEq = eq;
   if(g_dayStartEq <= 0) return;

   double dayPct  = (eq - g_dayStartEq) / g_dayStartEq * 100.0;
   double peakPct = (g_dayPeakEq - g_dayStartEq) / g_dayStartEq * 100.0;
   if(!g_dayHalt)
   {
      if(peakPct >= Day_Target_Pct)
      {
         if(!g_dayArmed) { g_dayArmed = true; Led(StringFormat("COFRE: meta do dia (%.1f%%). Mola armada.", peakPct)); }
         if(peakPct - dayPct >= Day_Trail_Step_Pct)
         {
            CloseAll(StringFormat("COFRE: dia travado em %.1f%% (pico %.1f%%)", dayPct, peakPct));
            g_dayHalt = true;
            return;
         }
      }
      if(dayPct <= -Day_Loss_Limit_Pct)
      {
         CloseAll(StringFormat("COFRE: perda do dia %.1f%%. Parado até amanhã.", dayPct));
         g_dayHalt = true;
         return;
      }
   }
   if(Max_DD_Pct > 0 && g_peakEq > 0)
   {
      double dd = (g_peakEq - eq) / g_peakEq * 100.0;
      if(dd >= Max_DD_Pct)
      {
         CloseAll(StringFormat("DD MÁXIMO %.1f%%: pausa de %dh", dd, Halt_Hours));
         g_haltUntil = now + Halt_Hours * 3600;
         g_peakEq = AccountInfoDouble(ACCOUNT_EQUITY);
      }
   }
}

bool NewBar()
{
   static datetime last = 0;
   datetime t = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(t == 0) return false;
   if(t != last) { last = t; return true; }
   return false;
}

//+------------------------------------------------------------------+
//| Tick                                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   UpdateCofre();

   MqlDateTime d;
   TimeToStruct(TimeCurrent(), d);
   if(Close_Friday && d.day_of_week == 5 && d.hour >= Friday_Close_Hour && CountMyPos() > 0)
      CloseAll("Sexta-feira: zerando antes do fim de semana");

   ManagePositions();

   if(NewBar())
   {
      string type = "";
      int sig = EvalSignal(type);
      if(sig != 0)
      {
         g_lastSigDir = sig; g_lastSigType = type; g_lastSigTime = g_r[1].time;
         string why;
         bool dirOk = (g_dirMode == 0) || (g_dirMode == 1 && sig > 0) || (g_dirMode == 2 && sig < 0);
         if(!dirOk) Led("Sinal " + (sig > 0 ? "COMPRA" : "VENDA") + " ignorado (filtro de direção)");
         else if(!Halted() && CanOpenNew(why) && CountMyPos() < Max_Positions) OpenTrade(sig, type);
         else if(CountMyPos() >= Max_Positions) Led("Sinal ignorado: já há operação aberta");
      }
   }

   static datetime lastSave = 0;
   if(TimeCurrent() - lastSave >= 30) { SaveState(); lastSave = TimeCurrent(); }
}

void OnTimer()
{
   DrawPosLines();
   DrawCockpit();
}

//+------------------------------------------------------------------+
//| Linhas da operação no gráfico (sobem junto com o SL/trailing)    |
//+------------------------------------------------------------------+
bool GetPos(int &dir, double &entry, double &sl, double &tp, double &vol, double &profit, bool &p1, bool &p2)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      dir = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      entry = PositionGetDouble(POSITION_PRICE_OPEN);
      sl = PositionGetDouble(POSITION_SL);
      tp = PositionGetDouble(POSITION_TP);
      vol = PositionGetDouble(POSITION_VOLUME);
      profit = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      p1 = false; p2 = false;
      for(int j = 0; j < ArraySize(g_ps); j++)
         if(g_ps[j].tk == tk) { p1 = g_ps[j].p1; p2 = g_ps[j].p2; break; }
      return true;
   }
   return false;
}

void HL(string n, double price, color c, ENUM_LINE_STYLE st, int w, string txt)
{
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_HLINE, 0, 0, price);
   ObjectSetDouble(0, n, OBJPROP_PRICE, 0, price);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_STYLE, st);
   ObjectSetInteger(0, n, OBJPROP_WIDTH, w);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, n, OBJPROP_BACK, true);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
}

void TTxt(string n, datetime t, double p, string txt, color c)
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

void DrawPosLines()
{
   if(!Draw_Chart_Lines) return;
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return;
   int dir; double entry, sl, tp, vol, pr; bool p1, p2;
   if(!GetPos(dir, entry, sl, tp, vol, pr, p1, p2))
   {
      ObjectsDeleteAll(0, PFX + "LN_");
      return;
   }
   double R = MathAbs(tp - entry) / TP3_R;
   double tp1 = entry + dir * TP1_R * R, tp2 = entry + dir * TP2_R * R;
   datetime tx = iTime(_Symbol, PERIOD_CURRENT, 0) + PeriodSeconds() * 3;
   string slTxt = (p1 ? (p2 ? " SL (protegido/trailing) " : " SL (zero a zero) ") : " SL ") + DoubleToString(sl, g_digits);

   HL(PFX + "LN_EN", entry, clrDodgerBlue, STYLE_DOT, 1, "ENTRADA");
   HL(PFX + "LN_SL", sl, (p1 ? clrOrange : clrTomato), STYLE_SOLID, 2, "SL");
   HL(PFX + "LN_T1", tp1, p1 ? clrDimGray : clrLimeGreen, p1 ? STYLE_DASH : STYLE_SOLID, 1, "TP1");
   HL(PFX + "LN_T2", tp2, p2 ? clrDimGray : clrSpringGreen, p2 ? STYLE_DASH : STYLE_SOLID, 1, "TP2");
   HL(PFX + "LN_T3", tp, clrAqua, STYLE_SOLID, 1, "TP3");
   TTxt(PFX + "LN_XE", tx, entry, " ENTRADA " + DoubleToString(entry, g_digits), clrDodgerBlue);
   TTxt(PFX + "LN_XS", tx, sl, slTxt, clrOrange);
   TTxt(PFX + "LN_X1", tx, tp1, " TP1 " + DoubleToString(tp1, g_digits) + (p1 ? " ✔" : ""), clrLimeGreen);
   TTxt(PFX + "LN_X2", tx, tp2, " TP2 " + DoubleToString(tp2, g_digits) + (p2 ? " ✔" : ""), clrSpringGreen);
   TTxt(PFX + "LN_X3", tx, tp, " TP3 " + DoubleToString(tp, g_digits), clrAqua);
}

//+------------------------------------------------------------------+
//| COCKPIT                                                          |
//+------------------------------------------------------------------+
void ApplyTheme(int t)
{
   if(t == THM_MATRIX)
   {
      cBg = C'6,14,8'; cHdr = C'10,28,14'; cCard = C'9,20,12'; cBrd = C'24,70,34'; cTit = C'110,190,120';
      cTxt = C'200,255,210'; cBuy = C'0,230,110'; cSell = C'255,80,80'; cNeu = C'80,120,90'; cWarn = C'240,200,60';
      cAcc = C'0,255,120'; cBtn = C'14,40,20'; cGBg = C'4,10,6';
   }
   else if(t == THM_AMBER)
   {
      cBg = C'20,14,6'; cHdr = C'40,28,10'; cCard = C'30,21,8'; cBrd = C'90,62,20'; cTit = C'200,160,90';
      cTxt = C'255,236,200'; cBuy = C'120,220,90'; cSell = C'240,80,60'; cNeu = C'130,110,80'; cWarn = C'255,200,60';
      cAcc = C'255,170,40'; cBtn = C'50,34,12'; cGBg = C'12,8,3';
   }
   else if(t == THM_LIGHT)
   {
      cBg = C'240,244,248'; cHdr = C'218,226,236'; cCard = C'250,252,254'; cBrd = C'160,174,192'; cTit = C'71,85,105';
      cTxt = C'15,23,42'; cBuy = C'0,150,90'; cSell = C'200,40,60'; cNeu = C'120,130,145'; cWarn = C'200,140,0';
      cAcc = C'0,120,180'; cBtn = C'200,210,224'; cGBg = C'230,236,244';
   }
   else
   {
      cBg = C'12,16,22'; cHdr = C'26,34,46'; cCard = C'20,26,36'; cBrd = C'48,60,76'; cTit = C'160,176,192';
      cTxt = C'232,238,244'; cBuy = C'0,200,130'; cSell = C'226,70,82'; cNeu = C'104,116,128'; cWarn = C'224,180,70';
      cAcc = C'0,200,180'; cBtn = C'36,46,60'; cGBg = C'8,12,18';
   }
}

uint ArgbC(color c, uchar a)
{
   return ((uint)a << 24) | ((uint)(c & 0xFF) << 16) | ((uint)((c >> 8) & 0xFF) << 8) | (uint)((c >> 16) & 0xFF);
}

void Rect(string n, int x, int y, int w, int h, color bg, color br)
{
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, MathMax(1, w));
   ObjectSetInteger(0, n, OBJPROP_YSIZE, MathMax(1, h));
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, n, OBJPROP_COLOR, br);
   ObjectSetInteger(0, n, OBJPROP_BACK, false);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
}

void Lbl(string n, int x, int y, string txt, color c, int fs, string font = "Segoe UI")
{
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, n, OBJPROP_TEXT, (txt == "" ? " " : txt));
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, fs);
   ObjectSetString(0, n, OBJPROP_FONT, font);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
}

void Btn(string n, int x, int y, int w, int h, string txt, color bg, color fg, int sz = 8)
{
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);
   ObjectSetString(0, n, OBJPROP_FONT, "Segoe UI Semibold");
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, n, OBJPROP_BORDER_COLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, sz);
   ObjectSetInteger(0, n, OBJPROP_STATE, false);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
}

void DrawGauge(int gi, double v01, double z1, double z2, color c0, color c1, color c2, int x, int y)
{
   const int S = GS;
   double v = ClampD(v01, 0.0, 1.0);
   int q = (int)MathRound(v * 100.0);
   string obj = PFX + "G" + IntegerToString(gi);
   if(g_gLast[gi] == q && ObjectFind(0, obj) >= 0)
   {
      ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, y);
      return;
   }
   g_gLast[gi] = q;
   uint buf[];
   ArrayResize(buf, S * S);
   double cx = (S - 1) / 2.0, cy = (S - 1) / 2.0, R = S / 2.0 - 1.0;
   for(int py = 0; py < S; py++)
      for(int px = 0; px < S; px++)
      {
         double dx = px - cx, dy = cy - py;
         double r = MathSqrt(dx * dx + dy * dy);
         uint o = 0;
         if(r <= R)
         {
            o = ArgbC(cGBg, 255);
            if(r > R - 1.6) o = ArgbC(cAcc, 255);
            else if(r >= R * 0.70 && r <= R * 0.90)
            {
               double a = MathArctan2(dy, dx) * 180.0 / M_PI;
               if(a < 0) a += 360.0;
               double t = 210.0 - a;
               if(t < 0) t += 360.0;
               if(t <= 240.0)
               {
                  double vv = t / 240.0;
                  color zc = (vv < z1 ? c0 : (vv < z2 ? c1 : c2));
                  o = ArgbC(zc, (vv <= v) ? 255 : 70);
               }
            }
         }
         buf[py * S + px] = o;
      }
   color nd = (g_theme == THM_LIGHT) ? C'15,23,42' : clrWhite;
   double ang = (210.0 - 240.0 * v) * M_PI / 180.0;
   int L = (int)(R * 0.80);
   for(int s = 0; s <= L; s++)
   {
      int nx = (int)MathRound(cx + MathCos(ang) * s), ny = (int)MathRound(cy - MathSin(ang) * s);
      for(int ox = 0; ox < 2; ox++)
         for(int oy = 0; oy < 2; oy++)
         {
            int xx = nx + ox, yy = ny + oy;
            if(xx >= 0 && yy >= 0 && xx < S && yy < S) buf[yy * S + xx] = ArgbC(nd, 255);
         }
   }
   int ic = (int)MathRound(cx), jc = (int)MathRound(cy);
   for(int yy = jc - 4; yy <= jc + 4; yy++)
      for(int xx = ic - 4; xx <= ic + 4; xx++)
         if(xx >= 0 && yy >= 0 && xx < S && yy < S && (xx - ic) * (xx - ic) + (yy - jc) * (yy - jc) <= 16)
            buf[yy * S + xx] = ArgbC(C'120,130,145', 255);

   string res = "GPA_g" + IntegerToString(gi);
   ResourceCreate(res, buf, S, S, 0, 0, S, COLOR_FORMAT_ARGB_NORMALIZE);
   if(ObjectFind(0, obj) < 0)
   {
      ObjectCreate(0, obj, OBJ_BITMAP_LABEL, 0, 0, 0);
      ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
   }
   ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, obj, OBJPROP_BMPFILE, "::" + res);
}

void DrawTicker(double eq, double dayPct)
{
   long cw = ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int x0 = Panel_X + PANEL_W + 12;
   int w = (int)MathMin(560.0, (double)cw - x0 - 130.0);
   if(w < 240) return;
   string s = StringFormat("  GRID PRO AUTO | %s | %s | ADX %.0f RSI %.0f | EQ %.2f | DIA %+.2f%% | SPREAD %d  *  ",
                           _Symbol, RegimeText(), g_adx, g_rsi, eq, dayPct, (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD));
   int len = StringLen(s);
   if(len <= 0) return;
   g_tickPos = (g_tickPos + 1) % len;
   string dbl = s + s;
   int maxCh = MathMax(10, (w - 60) / 7);
   string view = StringSubstr(dbl, g_tickPos, MathMin(maxCh, len));
   Rect(PFX + "TK_BG", x0, 4, w, 18, cCard, cAcc);
   Rect(PFX + "TK_TG", x0, 4, 48, 18, cHdr, cAcc);
   Lbl(PFX + "TK_NM", x0 + 6, 6, "VOO", cAcc, 7, "Segoe UI Semibold");
   Lbl(PFX + "TK_TX", x0 + 54, 6, view, cTxt, 7, "Consolas");
}

void DrawCockpit()
{
   if(!Show_Cockpit) return;
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return;

   const int X = Panel_X, Y = Panel_Y, W = PANEL_W;
   double eq = AccountInfoDouble(ACCOUNT_EQUITY), bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double ddPk = (g_peakEq > 0) ? MathMax(0.0, (g_peakEq - eq) / g_peakEq * 100.0) : 0.0;
   double dayPct = (g_dayStartEq > 0) ? (eq - g_dayStartEq) / g_dayStartEq * 100.0 : 0.0;

   int pdir = 0; double pentry = 0, psl = 0, ptp = 0, pvol = 0, pprof = 0; bool pp1 = false, pp2 = false;
   bool hasPos = GetPos(pdir, pentry, psl, ptp, pvol, pprof, pp1, pp2);

   string why = "";
   bool can = CanOpenNew(why);
   string st; color sc;
   if(g_paused)                         { st = "PAUSADO";       sc = cWarn; }
   else if(g_dayHalt)                   { st = "COFRE TRAVADO"; sc = cWarn; }
   else if(TimeCurrent() < g_haltUntil) { st = "PAUSA PÓS-DD";  sc = cSell; }
   else if(hasPos)                      { st = (pdir > 0 ? "EM COMPRA" : "EM VENDA"); sc = (pdir > 0 ? cBuy : cSell); }
   else if(!can)                        { st = "AGUARDA: " + why; sc = cNeu; }
   else                                 { st = "CAÇANDO SINAL"; sc = cBuy; }

   int H = g_collapsed ? 30 : 402;
   Rect(PFX + "BG", X, Y, W, H, cBg, cBrd);
   Rect(PFX + "HD", X, Y, W, 30, cHdr, cBrd);
   Rect(PFX + "TL", X, Y, W, 3, cAcc, cAcc);
   Lbl(PFX + "TT", X + 10, Y + 8, "GRID PRO AUTO · " + _Symbol, cAcc, 9, "Segoe UI Semibold");
   Lbl(PFX + "ST", X + W - 168, Y + 9, st, sc, 8, "Segoe UI Semibold");
   Btn(PFX + "B_COL", X + W - 28, Y + 5, 22, 20, g_collapsed ? "+" : "-", cBtn, cTxt, 9);
   if(g_collapsed) { ChartRedraw(); return; }

   // R atual da operação
   double Rnow = 0, R0 = 0;
   if(hasPos)
   {
      R0 = MathAbs(ptp - pentry) / TP3_R;
      double px = (pdir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      if(R0 > 0) Rnow = pdir * (px - pentry) / R0;
   }
   double vTrade = hasPos ? ClampD((Rnow + 1.0) / (TP3_R + 1.0), 0.0, 1.0) : 0.25;
   double health = 1.0 - MathMin(1.0, ddPk / MathMax(1.0, (Max_DD_Pct > 0 ? Max_DD_Pct : 30.0)));
   double ml = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   double vMargin = (ml <= 0) ? 1.0 : MathMin(1.0, ml / 2000.0);

   int gy = Y + 38;
   DrawGauge(0, health, 0.35, 0.70, cSell, cWarn, cBuy, X + 11, gy);
   DrawGauge(1, vTrade, 1.0 / (TP3_R + 1.0), (1.0 + TP1_R) / (TP3_R + 1.0), cSell, cNeu, cBuy, X + 11 + (GS + 10), gy);
   DrawGauge(2, MathMin(1.0, g_adx / 50.0), 0.44, 0.70, cNeu, cAcc, cWarn, X + 11 + 2 * (GS + 10), gy);
   DrawGauge(3, vMargin, MathMin(0.5, Min_Margin_Level / 2000.0), 0.5, cSell, cWarn, cBuy, X + 11 + 3 * (GS + 10), gy);

   string tt[4] = {"SAÚDE", "OPERAÇÃO", "TENDÊNCIA", "MARGEM"};
   string vt[4];
   vt[0] = StringFormat("DD %.1f%%", ddPk);
   vt[1] = hasPos ? StringFormat("%+.2f R", Rnow) : "SEM POSIÇÃO";
   vt[2] = StringFormat("ADX %.0f", g_adx);
   vt[3] = (ml <= 0) ? "LIVRE" : StringFormat("%.0f%%", ml);
   for(int i = 0; i < 4; i++)
   {
      int gx = X + 11 + i * (GS + 10);
      Lbl(PFX + "GT" + IntegerToString(i), gx + 4, gy + GS + 2, tt[i], cTit, 7, "Segoe UI Semibold");
      Lbl(PFX + "GV" + IntegerToString(i), gx + 4, gy + GS + 15, vt[i], cAcc, 8, "Consolas");
   }

   int cy = Y + 162;
   Rect(PFX + "CARD", X + 8, cy, W - 16, 120, cCard, cBrd);
   string sig = (g_lastSigDir == 0) ? "último sinal: nenhum" :
                StringFormat("último sinal: %s %s (%s)", (g_lastSigDir > 0 ? "COMPRA" : "VENDA"), g_lastSigType, TimeToString(g_lastSigTime, TIME_DATE | TIME_MINUTES));
   Lbl(PFX + "L0", X + 14, cy + 4,   StringFormat("REGIME: %s | Placar %+d | RSI %.0f", RegimeText(), g_score, g_rsi), cAcc, 8, "Consolas");
   Lbl(PFX + "L1", X + 14, cy + 20,  sig, cTxt, 8, "Consolas");
   if(hasPos)
   {
      double tp1 = pentry + pdir * TP1_R * R0, tp2 = pentry + pdir * TP2_R * R0;
      Lbl(PFX + "L2", X + 14, cy + 36, StringFormat("%s %.2f lt | Ent %s | P&L $%+.2f", (pdir > 0 ? "COMPRA" : "VENDA"), pvol, DoubleToString(pentry, g_digits), pprof), (pprof >= 0 ? cBuy : cSell), 8, "Consolas");
      Lbl(PFX + "L3", X + 14, cy + 52, StringFormat("SL %s | TP1 %s | TP2 %s | TP3 %s", DoubleToString(psl, g_digits), DoubleToString(tp1, g_digits), DoubleToString(tp2, g_digits), DoubleToString(ptp, g_digits)), cTxt, 8, "Consolas");
      string stg = pp2 ? "TP1 ✔ TP2 ✔ | SL protegido + trailing" : (pp1 ? "TP1 ✔ | SL no zero a zero" : "aguardando TP1");
      Lbl(PFX + "L4", X + 14, cy + 68, "ESTÁGIO: " + stg, cWarn, 8, "Consolas");
   }
   else
   {
      Lbl(PFX + "L2", X + 14, cy + 36, "Sem operação aberta.", cTit, 8, "Consolas");
      Lbl(PFX + "L3", X + 14, cy + 52, StringFormat("Risco/op %.1f%% | Lote base calculado no sinal", Risk_Pct), cTit, 8, "Consolas");
      Lbl(PFX + "L4", X + 14, cy + 68, "Direção: " + DirText(), cTit, 8, "Consolas");
   }
   Lbl(PFX + "L5", X + 14, cy + 84,  StringFormat("CONTA: Eq $%.2f | Saldo $%.2f | DD %.1f%%", eq, bal, ddPk), cTxt, 8, "Consolas");
   Lbl(PFX + "L6", X + 14, cy + 100, StringFormat("DIA: %+.2f%% (meta %.0f%% / mola %.0f%% / perda %.0f%%)", dayPct, Day_Target_Pct, Day_Trail_Step_Pct, Day_Loss_Limit_Pct), (dayPct >= 0 ? cBuy : cSell), 8, "Consolas");

   int by = Y + 292, bw = (W - 20 - 18) / 4;
   Btn(PFX + "B_PAUSE", X + 10, by, bw, 22, g_paused ? "RETOMAR" : "PAUSAR", g_paused ? cBuy : cBtn, clrWhite, 8);
   Btn(PFX + "B_CLOSE", X + 10 + (bw + 6), by, bw, 22, "FECHAR TUDO", C'158,48,56', clrWhite, 8);
   Btn(PFX + "B_DIR", X + 10 + 2 * (bw + 6), by, bw, 22, "DIR: " + DirText(), cBtn, clrWhite, 8);
   Btn(PFX + "B_THEME", X + 10 + 3 * (bw + 6), by, bw, 22, "TEMA", cBtn, clrWhite, 8);

   Rect(PFX + "LEDBG", X + 8, Y + 322, W - 16, 74, cCard, cBrd);
   for(int j = 0; j < 5; j++)
      Lbl(PFX + "LED" + IntegerToString(j), X + 14, Y + 326 + j * 13, g_led[j], (j == 0 ? cTxt : cTit), 7, "Consolas");

   DrawTicker(eq, dayPct);
   ChartRedraw();
}

void ResetGaugeCache() { ArrayInitialize(g_gLast, -1); }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   if(StringFind(sparam, PFX) != 0) return;

   if(sparam == PFX + "B_PAUSE")
   {
      g_paused = !g_paused;
      Led(g_paused ? "PAUSADO: operação aberta segue protegida" : "RETOMADO");
   }
   else if(sparam == PFX + "B_CLOSE")
   {
      CloseAll("Botão FECHAR TUDO");
   }
   else if(sparam == PFX + "B_DIR")
   {
      g_dirMode = (g_dirMode + 1) % 3;
      Led("Direção: " + DirText());
   }
   else if(sparam == PFX + "B_THEME")
   {
      g_theme = (g_theme + 1) % 4;
      ApplyTheme(g_theme);
      ResetGaugeCache();
      ObjectsDeleteAll(0, PFX);
   }
   else if(sparam == PFX + "B_COL")
   {
      g_collapsed = !g_collapsed;
      ResetGaugeCache();
      ObjectsDeleteAll(0, PFX);
   }
   if(ObjectFind(0, sparam) >= 0) ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   DrawCockpit();
}
//+------------------------------------------------------------------+
