//+------------------------------------------------------------------+
//|                                          S10_BURST_HFT_V4.mq5    |
//|  S10 Burst HFT - Tudo em um arquivo (V4)                         |
//+------------------------------------------------------------------+
#property copyright   "S10 Burst HFT V4"
#property version     "4.00"
#property description "HFT 10s all-in-one: motor S10, indicadores internos, execucao nativa, painel editavel."

//+------------------------------------------------------------------+
//| 1. ENTRADAS                                                      |
//+------------------------------------------------------------------+
input group "=== 1. MOTOR S10 (candles de 10 segundos) ==="
input int    InpImpulseCandles   = 2;
input double InpBodyMult         = 1.8;
input int    InpLookback         = 40;
input int    InpBreakBars        = 6;
input double InpMinMoveSpreadMult= 8.0;
input int    InpCooldownSeconds  = 60;

input group "=== 2. INDICADORES (calculados dentro do codigo) ==="
input bool   InpUseTrendFilter   = true;
input ENUM_TIMEFRAMES InpTrendTF = PERIOD_M5;
input int    InpEMAPeriod        = 100;
input bool   InpUseRSIFilter     = true;
input int    InpRSIPeriod        = 14;
input double InpRSIMax           = 78.0;
input double InpRSIMin           = 22.0;
input int    InpATRPeriod        = 14;

input group "=== 3. RISCO (trava dura) ==="
input double InpMaxLot           = 0.01;
input double InpRiskPercent      = 1.50;
input double InpMaxRiskMoney     = 8.00;
input double InpSLATRMult        = 2.50;
input int    InpMinSLPoints      = 250;
input double InpRR               = 1.50;
input int    InpSlippage         = 50;
input ulong  InpMagic            = 881010;

input group "=== 4. GESTAO DA POSICAO ==="
input bool   InpUseBreakEven     = true;
input double InpBEStartR         = 1.00;
input bool   InpUseTrailing      = true;
input double InpTrailStartR      = 1.50;
input double InpTrailDistR       = 0.80;
input int    InpMaxHoldSeconds   = 900;

input group "=== 5. FILTROS DE EXECUCAO E LIMITES ==="
input int    InpMaxSpreadPoints  = 60;
input int    InpMaxTradesPerDay  = 10;
input double InpDailyLossPercent = 4.00;
input int    InpMaxConsecLosses  = 3;
input int    InpPauseMin         = 45;
input bool   InpSingleInstance   = true;

input group "=== 6. RADARX (opcional) ==="
input bool   InpUsarRadarX       = false;
input string InpRadarPrefix      = "RADARX_";

input group "=== 7. PAINEL ==="
input bool   InpShowPanel        = true;
input int    InpPanelX           = 15;
input int    InpPanelY           = 25;

//+------------------------------------------------------------------+
//| 2. ESTADO                                                        |
//+------------------------------------------------------------------+
#define PFX       "S10A4_"
#define OBJ_PREFIX PFX
#define S10SEC    10
#define MAXS10    600

long     g_bucket = 0;
double   g_bO = 0.0, g_bH = 0.0, g_bL = 0.0, g_bC = 0.0;
double   g_sO[], g_sH[], g_sL[], g_sC[];

ulong    g_ticket      = 0;
double   g_entryR      = 0.0;
datetime g_lastEntry   = 0;
datetime g_lastPanel   = 0;
datetime g_pauseUntil  = 0;
long     g_dayId       = 0;
double   g_dayStartBal = 0.0;
int      g_tradesToday = 0;
int      g_consecLoss  = 0;
string   g_status      = "INICIANDO";
string   g_lock        = "";
long     g_lockId      = 0;
ulong    g_lastPanelMs = 0;
datetime gLastPanel   = 0;

double   g_atr     = 0.0;
double   g_ema     = 0.0;
double   g_rsi     = 50.0;
double   g_emaRef  = 0.0;

enum ENUM_ORDER_MODE { ORD_MARKET, ORD_LIMIT, ORD_STOP, ORD_STOP_LIMIT };
enum ENUM_SL_MODE    { SL_ALMA, SL_ATR, SL_MANUAL };
enum ENUM_TP_MODE    { TP_RR, TP_USD, TP_POINTS };

ENUM_ORDER_MODE gOrderMode = ORD_MARKET;
ENUM_SL_MODE    gSlMode    = SL_ATR;
ENUM_TP_MODE    gTpMode    = TP_RR;

bool     gAuto    = true;
bool     gPaused  = false;
bool     gStopped = false;
bool     gUseTrailing = true;

double   gPanelLote       = 0.01;
double   gPanelPrice      = 0.0;
double   gPanelTPValue    = 5.0;
int      gPanelSLPoints   = 250;
double   gPanelTrailStart = 1.5;
double   gPanelTrailDist  = 0.8;

double   gRadarSinal = 0.0, gRadarAlvoOk = 0.0, gRadarTfAlvo = 0.0, gRadarPontos = 0.0;
double   gRadarAlmaStop = 0.0, gRadarAlmaCanal = 0.0;

//+------------------------------------------------------------------+
//| 3. UTILIDADES                                                    |
//+------------------------------------------------------------------+
double MinStopDist()
{
   double ms = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double fr = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * _Point;
   double v  = MathMax(ms, fr);
   if(v < 10.0 * _Point) v = 10.0 * _Point;
   return v;
}

double SpreadNow()
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0) return 0.0;
   return ask - bid;
}

double NormalizePrice(const double price)
{
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(ts <= 0.0) ts = _Point;
   int dg = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   return NormalizeDouble(MathRound(price / ts) * ts, dg);
}

double NormalizeLot(const double lot)
{
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) return 0.0;
   int dec = 0;
   double s = step;
   while(dec < 8 && MathAbs(s - MathRound(s)) > 1e-9) { s *= 10.0; dec++; }
   double out = MathFloor(lot / step + 1e-9) * step;
   if(out > maxL) out = maxL;
   if(out < minL) return 0.0;
   return NormalizeDouble(out, dec);
}

double MoneyPerUnit()
{
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv > 0.0 && ts > 0.0) return tv / ts;
   double p0 = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(p0 <= 0.0) p0 = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(p0 <= 0.0) return 0.0;
   double probe = (_Point > 0.0) ? _Point * 100.0 : 1.0;
   double pr = 0.0;
   if(!OrderCalcProfit(ORDER_TYPE_BUY, _Symbol, 1.0, p0, p0 + probe, pr)) return 0.0;
   double mpu = MathAbs(pr) / probe;
   return (mpu > 0.0 ? mpu : 0.0);
}

//+------------------------------------------------------------------+
//| 4. INDICADORES INTERNOS                                          |
//+------------------------------------------------------------------+
double IndicatorATR(const ENUM_TIMEFRAMES tf, const int period, const int shift)
{
   MqlRates r[];
   if(CopyRates(_Symbol, tf, shift, period + 1, r) <= 0) return 0.0;
   int n = ArraySize(r);
   if(n < 2) return 0.0;
   double soma = 0.0; int cnt = 0;
   for(int i = 1; i < n; i++)
   {
      double tr = MathMax(r[i].high - r[i].low,
                          MathMax(MathAbs(r[i].high - r[i - 1].close),
                                  MathAbs(r[i].low  - r[i - 1].close)));
      soma += tr; cnt++;
   }
   return (cnt > 0 ? soma / cnt : 0.0);
}

double IndicatorEMA(const ENUM_TIMEFRAMES tf, const int period, const int shift)
{
   double cl[];
   int need = period * 3;
   if(CopyClose(_Symbol, tf, shift, need, cl) <= 0) return 0.0;
   int n = ArraySize(cl);
   if(n < period + 1) return 0.0;
   double k = 2.0 / (period + 1.0);
   double ema = cl[0];
   for(int i = 1; i < n; i++) ema = cl[i] * k + ema * (1.0 - k);
   return ema;
}

double IndicatorRSI(const ENUM_TIMEFRAMES tf, const int period, const int shift)
{
   MqlRates r[];
   if(CopyRates(_Symbol, tf, shift, period * 2, r) <= 0) return 50.0;
   int n = ArraySize(r);
   if(n < period + 1) return 50.0;
   double gain = 0.0, loss = 0.0;
   int ini = n - period;
   for(int i = ini; i < n; i++)
   {
      double d = r[i].close - r[i - 1].close;
      if(d >= 0.0) gain += d; else loss -= d;
   }
   if(loss <= 0.0) return 100.0;
   double rs = gain / loss;
   return 100.0 - 100.0 / (1.0 + rs);
}

void RefreshIndicators()
{
   ulong now = GetTickCount();
   static ulong ultimo = 0;
   if(now - ultimo < 1000) return;
   ultimo = now;
   g_atr = IndicatorATR(PERIOD_M1, InpATRPeriod, 1);
   g_rsi = IndicatorRSI(PERIOD_M1, InpRSIPeriod, 1);
   g_ema = IndicatorEMA(InpTrendTF, InpEMAPeriod, 1);
   double cl[];
   if(CopyClose(_Symbol, InpTrendTF, 1, 1, cl) > 0 && ArraySize(cl) > 0) g_emaRef = cl[0];
   else g_emaRef = 0.0;
}

//+------------------------------------------------------------------+
//| 5. POSICAO / CONTA                                               |
//+------------------------------------------------------------------+
int CountOwn()
{
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      n++;
   }
   return n;
}

ulong FindOwnTicket()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      return tk;
   }
   return 0;
}

bool CanTrade()
{
   if(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) == 0) return false;
   if(MQLInfoInteger(MQL_TRADE_ALLOWED) == 0) return false;
   if(AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) == 0) return false;
   if(AccountInfoInteger(ACCOUNT_TRADE_EXPERT) == 0) return false;
   if(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) != SYMBOL_TRADE_MODE_FULL) return false;
   return true;
}

ENUM_ORDER_TYPE_FILLING ChooseFilling()
{
   long mode = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((mode & SYMBOL_FILLING_FOK) != 0) return ORDER_FILLING_FOK;
   if((mode & SYMBOL_FILLING_IOC) != 0) return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
}

//+------------------------------------------------------------------+
//| 6. EXECUCAO NATIVA                                               |
//+------------------------------------------------------------------+
bool SendMarket(const int dir, const double lot, const double sl, const double tp, string &erro)
{
   MqlTradeRequest req; MqlTradeResult res;
   ZeroMemory(req); ZeroMemory(res);
   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = _Symbol;
   req.volume       = lot;
   req.type         = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   req.price        = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   req.sl           = sl; req.tp = tp;
   req.deviation    = (ulong)InpSlippage;
   req.magic        = InpMagic;
   req.comment      = "S10 V4";
   req.type_filling = ChooseFilling();
   req.type_time    = ORDER_TIME_GTC;
   erro = "";
   if(!OrderSend(req, res))
   { erro = "OrderSend falhou rc=" + IntegerToString((int)res.retcode); return false; }
   if(res.retcode != TRADE_RETCODE_DONE && res.retcode != TRADE_RETCODE_PLACED &&
      res.retcode != TRADE_RETCODE_DONE_PARTIAL)
   { erro = "rc=" + IntegerToString((int)res.retcode) + " " + res.comment; return false; }
   g_ticket = (res.order > 0) ? (ulong)res.order : 0;
   return true;
}

bool SendPending(const int dir, const ENUM_ORDER_TYPE type, const double price,
                 const double lot, const double sl, const double tp, string &erro)
{
   MqlTradeRequest req; MqlTradeResult res;
   ZeroMemory(req); ZeroMemory(res);
   req.action       = TRADE_ACTION_PENDING;
   req.symbol       = _Symbol;
   req.volume       = lot;
   req.type         = type;
   req.price        = price;
   req.stoplimit    = (type == ORDER_TYPE_BUY_STOP_LIMIT || type == ORDER_TYPE_SELL_STOP_LIMIT) ? price : 0.0;
   req.sl           = sl; req.tp = tp;
   req.deviation    = (ulong)InpSlippage;
   req.magic        = InpMagic;
   req.comment      = "S10 pending";
   req.type_filling = ChooseFilling();
   req.type_time    = ORDER_TIME_GTC;
   erro = "";
   if(!OrderSend(req, res))
   { erro = "OrderSend falhou rc=" + IntegerToString((int)res.retcode); return false; }
   if(res.retcode != TRADE_RETCODE_DONE && res.retcode != TRADE_RETCODE_PLACED)
   { erro = "rc=" + IntegerToString((int)res.retcode) + " " + res.comment; return false; }
   g_ticket = (res.order > 0) ? (ulong)res.order : 0;
   return true;
}

bool ModifySLTP(const ulong ticket, const double sl, const double tp)
{
   if(!PositionSelectByTicket(ticket)) return false;
   MqlTradeRequest req; MqlTradeResult res;
   ZeroMemory(req); ZeroMemory(res);
   req.action = TRADE_ACTION_SLTP;
   req.symbol = PositionGetString(POSITION_SYMBOL);
   req.position = ticket;
   req.sl = sl; req.tp = tp;
   req.magic = (ulong)PositionGetInteger(POSITION_MAGIC);
   bool ok = OrderSend(req, res);
   return (ok && (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED));
}

bool ClosePosition(const ulong ticket)
{
   if(!PositionSelectByTicket(ticket)) return true;
   long type = PositionGetInteger(POSITION_TYPE);
   MqlTradeRequest req; MqlTradeResult res;
   ZeroMemory(req); ZeroMemory(res);
   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = _Symbol;
   req.position     = ticket;
   req.volume       = PositionGetDouble(POSITION_VOLUME);
   req.type         = (type == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   req.price        = (type == POSITION_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   req.deviation    = (ulong)InpSlippage;
   req.magic        = InpMagic;
   req.type_filling = ChooseFilling();
   bool ok = OrderSend(req, res);
   return (ok && (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_DONE_PARTIAL));
}

void CloseAllOwn()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      ClosePosition(tk);
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      MqlTradeRequest req; MqlTradeResult res;
      ZeroMemory(req); ZeroMemory(res);
      req.action = TRADE_ACTION_REMOVE;
      req.order  = tk;
      bool ok = OrderSend(req, res);
      if(!ok) Print("Falha ao remover pendente #", tk);
   }
}

//+------------------------------------------------------------------+
//| 7. DIA / TRAVAS                                                  |
//+------------------------------------------------------------------+
void SaveDay()
{
   GlobalVariableSet(PFX + _Symbol + "_DIA", (double)g_dayId);
   GlobalVariableSet(PFX + _Symbol + "_BAL", g_dayStartBal);
   GlobalVariableSet(PFX + _Symbol + "_TRADES", (double)g_tradesToday);
}

void CheckDay()
{
   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   long hoje = (long)dt.year * 10000 + (long)dt.mon * 100 + (long)dt.day;
   if(g_dayId == hoje) return;
   double gvDia = GlobalVariableGet(PFX + _Symbol + "_DIA");
   if((long)gvDia == hoje)
   {
      g_dayId = hoje;
      g_dayStartBal = GlobalVariableGet(PFX + _Symbol + "_BAL");
      g_tradesToday = (int)GlobalVariableGet(PFX + _Symbol + "_TRADES");
      if(g_dayStartBal <= 0.0) g_dayStartBal = AccountInfoDouble(ACCOUNT_BALANCE);
   }
   else
   {
      g_dayId = hoje;
      g_dayStartBal = AccountInfoDouble(ACCOUNT_BALANCE);
      g_tradesToday = 0;
      SaveDay();
   }
}

bool DayLossHit()
{
   if(InpDailyLossPercent <= 0.0 || g_dayStartBal <= 0.0) return false;
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   return (eq <= g_dayStartBal * (1.0 - InpDailyLossPercent / 100.0));
}

//+------------------------------------------------------------------+
//| 8. CANDLES DE 10 SEGUNDOS                                        |
//+------------------------------------------------------------------+
void ShiftArrays(const int keep)
{
   int n = ArraySize(g_sC);
   if(n <= keep) return;
   int off = n - keep;
   for(int i = 0; i < keep; i++)
   {
      g_sO[i] = g_sO[i + off];
      g_sH[i] = g_sH[i + off];
      g_sL[i] = g_sL[i + off];
      g_sC[i] = g_sC[i + off];
   }
   ArrayResize(g_sO, keep); ArrayResize(g_sH, keep);
   ArrayResize(g_sL, keep); ArrayResize(g_sC, keep);
}

void PushS10(const double o, const double h, const double l, const double c)
{
   int n = ArraySize(g_sC);
   ArrayResize(g_sO, n + 1); ArrayResize(g_sH, n + 1);
   ArrayResize(g_sL, n + 1); ArrayResize(g_sC, n + 1);
   g_sO[n] = o; g_sH[n] = h; g_sL[n] = l; g_sC[n] = c;
   if(n + 1 > MAXS10) ShiftArrays(MAXS10 / 2);
}

void BuildS10()
{
   MqlTick t;
   if(!SymbolInfoTick(_Symbol, t)) return;
   if(t.bid <= 0.0) return;
   long b = (long)(t.time / S10SEC);
   if(g_bucket == 0)
   { g_bucket = b; g_bO = t.bid; g_bH = t.bid; g_bL = t.bid; g_bC = t.bid; return; }
   if(b == g_bucket)
   {
      if(t.bid > g_bH) g_bH = t.bid;
      if(t.bid < g_bL) g_bL = t.bid;
      g_bC = t.bid; return;
   }
   if(b < g_bucket) return;
   PushS10(g_bO, g_bH, g_bL, g_bC);
   long falta = b - g_bucket - 1;
   if(falta > 0 && falta <= 30)
      for(long z = 0; z < falta; z++) PushS10(g_bC, g_bC, g_bC, g_bC);
   g_bucket = b; g_bO = t.bid; g_bH = t.bid; g_bL = t.bid; g_bC = t.bid;
}

//+------------------------------------------------------------------+
//| 9. RADARX + SINAL                                                |
//+------------------------------------------------------------------+
void UpdateRadarX()
{
   if(!InpUsarRadarX) return;
   if(!GlobalVariableCheck(InpRadarPrefix + "SINAL")) return;
   gRadarSinal  = GlobalVariableGet(InpRadarPrefix + "SINAL");
   gRadarTfAlvo = GlobalVariableGet(InpRadarPrefix + "TF_ALVO");
   gRadarPontos = GlobalVariableGet(InpRadarPrefix + "PONTOS");
   gRadarAlvoOk = GlobalVariableGet(InpRadarPrefix + "ALVO_OK");
   if(GlobalVariableCheck(InpRadarPrefix + "ALMA_STOP"))
      gRadarAlmaStop = GlobalVariableGet(InpRadarPrefix + "ALMA_STOP");
   if(GlobalVariableCheck(InpRadarPrefix + "ALMA_CANAL"))
      gRadarAlmaCanal = GlobalVariableGet(InpRadarPrefix + "ALMA_CANAL");
}

bool RadarXOk(const int dir)
{
   if(!InpUsarRadarX) return true;
   if(!GlobalVariableCheck(InpRadarPrefix + "ALVO_OK")) return false;
   if(gRadarAlvoOk < 0.5) return false;
   if(dir > 0 && gRadarSinal <= 0.5) return false;
   if(dir < 0 && gRadarSinal >= -0.5) return false;
   return true;
}

bool S10Signal(int &dir, string &why)
{
   dir = 0;
   int last = ArraySize(g_sC) - 1;
   if(last < InpLookback + InpBreakBars + InpImpulseCandles + 2)
   { why = "AQUECENDO " + IntegerToString(ArraySize(g_sC)); return false; }
   if(InpImpulseCandles < 1) { why = "IMPULSO INVALIDO"; return false; }

   double soma = 0.0; int cnt = 0;
   for(int i = 1; i <= InpLookback; i++)
   {
      int k = last - InpImpulseCandles - i;
      if(k < 0) break;
      soma += MathAbs(g_sC[k] - g_sO[k]); cnt++;
   }
   if(cnt < 10) { why = "BASE CURTA"; return false; }
   double media = soma / cnt;
   if(media <= 0.0) { why = "BASE INVALIDA"; return false; }

   double spread = SpreadNow();
   if(spread <= 0.0) { why = "SPREAD INVALIDO"; return false; }
   double minMove = spread * InpMinMoveSpreadMult;

   bool up = true, dn = true;
   double somaMove = 0.0;
   for(int i = 0; i < InpImpulseCandles; i++)
   {
      int k = last - i;
      double corpo = g_sC[k] - g_sO[k];
      if(corpo <= 0.0 || MathAbs(corpo) < media * InpBodyMult) up = false;
      if(corpo >= 0.0 || MathAbs(corpo) < media * InpBodyMult) dn = false;
      somaMove += MathAbs(corpo);
   }
   if(!up && !dn) { why = "IMPULSO DESALINHADO"; return false; }
   if(somaMove < minMove) { why = "RAJADA CURTA"; return false; }

   if(InpBreakBars > 0)
   {
      double hi = g_sH[last - InpImpulseCandles];
      double lo = g_sL[last - InpImpulseCandles];
      for(int i = InpImpulseCandles + 1; i <= InpBreakBars; i++)
      {
         int k = last - i;
         if(k < 0) break;
         hi = MathMax(hi, g_sH[k]);
         lo = MathMin(lo, g_sL[k]);
      }
      if(up && g_sC[last] < hi) { why = "SEM ROMPIMENTO"; return false; }
      if(dn && g_sC[last] > lo) { why = "SEM ROMPIMENTO"; return false; }
   }
   dir = up ? 1 : -1;
   return true;
}

//+------------------------------------------------------------------+
//| 10. ENTRADA                                                      |
//+------------------------------------------------------------------+
void TryEnter(const int dir)
{
   if(!gAuto || gPaused || gStopped) { g_status = "AUTO OFF/PAUSADO"; return; }
   if(!CanTrade()) { g_status = "TRADE DESABILITADO"; return; }
   if(CountOwn() > 0) { g_status = "JA EM POSICAO"; return; }
   if(TimeCurrent() < g_pauseUntil) { g_status = "PAUSADO"; return; }
   if(g_lastEntry > 0 && (long)(TimeCurrent() - g_lastEntry) < InpCooldownSeconds)
   { g_status = "COOLDOWN"; return; }
   if(g_tradesToday >= InpMaxTradesPerDay) { g_status = "LIMITE DE ENTRADAS"; return; }
   if(DayLossHit()) { g_status = "TRAVA DO DIA"; return; }

   double spread = SpreadNow();
   if(spread <= 0.0) return;
   if(InpMaxSpreadPoints > 0 && (spread / _Point) > (double)InpMaxSpreadPoints)
   { g_status = "SPREAD ALTO"; return; }

   RefreshIndicators();
   if(InpUseTrendFilter && g_ema > 0.0 && g_emaRef > 0.0)
   {
      if(dir > 0 && g_emaRef < g_ema) { g_status = "CONTRA A EMA"; return; }
      if(dir < 0 && g_emaRef > g_ema) { g_status = "CONTRA A EMA"; return; }
   }
   if(InpUseRSIFilter)
   {
      if(dir > 0 && g_rsi > InpRSIMax) { g_status = "RSI ESGOTADO"; return; }
      if(dir < 0 && g_rsi < InpRSIMin) { g_status = "RSI ESGOTADO"; return; }
   }
   if(!RadarXOk(dir)) { g_status = "RADARX VETOU"; return; }

   double mpu = MoneyPerUnit();
   if(mpu <= 0.0) { g_status = "SEM VALOR DE TICK"; return; }
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(minLot <= 0.0) return;

   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskMoney = bal * InpRiskPercent / 100.0;
   if(InpMaxRiskMoney > 0.0 && InpMaxRiskMoney < riskMoney) riskMoney = InpMaxRiskMoney;
   if(riskMoney <= 0.0) { g_status = "TETO DE RISCO ZERADO"; return; }

   double minStop = MinStopDist();
   double minSL   = MathMax(minStop * 1.5, spread * 3.0);
   double desired = MathMax(g_atr * InpSLATRMult, (double)InpMinSLPoints * _Point);
   if(desired < minSL) desired = minSL;

   double affordable = riskMoney / (mpu * minLot);
   double slDist = NormalizePrice(MathMin(desired, affordable));
   if(slDist < minSL || slDist <= 0.0) { g_status = "SL NAO CABE NO RISCO"; return; }

   double lot = NormalizeLot(MathMin(InpMaxLot, riskMoney / (slDist * mpu)));
   if(lot <= 0.0) { g_status = "LOTE ABAIXO DO MINIMO"; return; }

   double realRisk = lot * slDist * mpu;
   if(realRisk > riskMoney * 1.02) { g_status = "RISCO ACIMA DO TETO"; return; }

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ref = (dir > 0) ? ask : bid;
   double margin = 0.0;
   if(OrderCalcMargin((dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, lot, ref, margin))
      if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.50)
      { g_status = "MARGEM INSUFICIENTE"; return; }

   double sl = (dir > 0) ? NormalizePrice(ask - slDist) : NormalizePrice(bid + slDist);
   double tpDist = slDist * InpRR;
   double tp = (dir > 0) ? NormalizePrice(ask + tpDist) : NormalizePrice(bid - tpDist);

   if(gTpMode != TP_RR)
   {
      double tpv = 0.0;
      if(gTpMode == TP_USD) tpv = (gPanelTPValue / (mpu * lot));
      else if(gTpMode == TP_POINTS) tpv = gPanelTPValue * _Point;
      if(tpv > 0.0)
         tp = (dir > 0) ? NormalizePrice(ref + tpv) : NormalizePrice(ref - tpv);
   }

   if(gSlMode == SL_ALMA && gRadarAlmaStop > 0.0)
   {
      if(dir > 0 && gRadarAlmaStop < ref) sl = NormalizePrice(gRadarAlmaStop - 5 * _Point);
      if(dir < 0 && gRadarAlmaStop > ref) sl = NormalizePrice(gRadarAlmaStop + 5 * _Point);
   }
   else if(gSlMode == SL_MANUAL && gPanelSLPoints > 0)
   {
      sl = (dir > 0) ? NormalizePrice(ref - gPanelSLPoints * _Point)
                     : NormalizePrice(ref + gPanelSLPoints * _Point);
   }

   string erro = "";
   bool ok = false;
   if(gOrderMode == ORD_MARKET)
      ok = SendMarket(dir, lot, sl, tp, erro);
   else if(gOrderMode == ORD_LIMIT)
   {
      double px = (gPanelPrice > 0.0) ? gPanelPrice : ref;
      ok = SendPending(dir, dir > 0 ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_SELL_LIMIT,
                       px, lot, sl, tp, erro);
   }
   else if(gOrderMode == ORD_STOP)
   {
      double px = (gPanelPrice > 0.0) ? gPanelPrice : ref;
      ok = SendPending(dir, dir > 0 ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP,
                       px, lot, sl, tp, erro);
   }
   else
   {
      double px = (gPanelPrice > 0.0) ? gPanelPrice : ref;
      ok = SendPending(dir, dir > 0 ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT,
                       px, lot, sl, tp, erro);
   }

   if(!ok)
   {
      Print("Entrada recusada: ", erro);
      g_status = "ORDEM RECUSADA";
      return;
   }

   g_entryR = slDist;
   g_lastEntry = TimeCurrent();
   g_tradesToday++;
   SaveDay();
   g_status = (dir > 0) ? "COMPRADO" : "VENDIDO";
   Print("Entrada ", dir > 0 ? "BUY" : "SELL", " lote=", DoubleToString(lot, 2),
         " SL=", DoubleToString(sl, _Digits), " TP=", DoubleToString(tp, _Digits));
}

//+------------------------------------------------------------------+
//| 11. GESTAO                                                       |
//+------------------------------------------------------------------+
void ManageOpen()
{
   if(g_ticket == 0)
   {
      g_ticket = FindOwnTicket();
      if(g_ticket == 0) return;
   }
   if(!PositionSelectByTicket(g_ticket)) { g_ticket = 0; return; }

   long     type  = PositionGetInteger(POSITION_TYPE);
   double   open  = PositionGetDouble(POSITION_PRICE_OPEN);
   double   curSL = PositionGetDouble(POSITION_SL);
   double   curTP = PositionGetDouble(POSITION_TP);
   datetime tOpen = (datetime)PositionGetInteger(POSITION_TIME);
   double   bid   = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double   ask   = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double   price = (type == POSITION_TYPE_BUY) ? bid : ask;
   double   spread = ask - bid;
   double   r = g_entryR;
   if(r <= 0.0) return;

   if(DayLossHit())
   {
      if(ClosePosition(g_ticket)) { g_status = "TRAVA DO DIA"; g_ticket = 0; }
      return;
   }

   if(InpMaxHoldSeconds > 0 && (long)(TimeCurrent() - tOpen) > InpMaxHoldSeconds)
   {
      if(ClosePosition(g_ticket)) { g_status = "FECHADO POR TEMPO"; g_ticket = 0; }
      return;
   }

   double moved = (type == POSITION_TYPE_BUY) ? (price - open) : (open - price);
   double minStop = MinStopDist();
   double newSL = curSL;

   if(InpUseBreakEven && moved >= r * InpBEStartR)
   {
      double folga = MathMax(minStop * 1.1, spread * 1.5);
      double be = NormalizePrice((type == POSITION_TYPE_BUY) ? (open + folga) : (open - folga));
      if(newSL == 0.0) newSL = be;
      else newSL = (type == POSITION_TYPE_BUY) ? MathMax(newSL, be) : MathMin(newSL, be);
   }

   if(gUseTrailing && moved >= r * InpTrailStartR)
   {
      double dist = MathMax(r * InpTrailDistR, MathMax(minStop * 1.5, spread * 4.0));
      double nsl = NormalizePrice((type == POSITION_TYPE_BUY) ? (price - dist) : (price + dist));
      if(newSL == 0.0) newSL = nsl;
      else newSL = (type == POSITION_TYPE_BUY) ? MathMax(newSL, nsl) : MathMin(newSL, nsl);
   }

   if(newSL != curSL && newSL > 0.0)
      ModifySLTP(g_ticket, newSL, curTP);
}

//+------------------------------------------------------------------+
//| 12. PAINEL                                                       |
//+------------------------------------------------------------------+
bool MakeLabel(const string name, const string text, const int x, const int y,
               const color clr, const int size)
{
   if(ObjectFind(0, name) < 0)
      if(!ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0)) return false;
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, size);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   return true;
}

bool MakeButton(const string name, const string text, const int x, const int y,
                const int w, const int h, const color bg)
{
   if(ObjectFind(0, name) < 0)
      if(!ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0)) return false;
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_STATE, false);
   return true;
}

bool MakeEdit(const string name, const string text, const int x, const int y,
              const int w, const int h, const color bg, const color fg)
{
   if(ObjectFind(0, name) < 0)
      if(!ObjectCreate(0, name, OBJ_EDIT, 0, 0, 0)) return false;
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   return true;
}

bool MakeBar(const string name, const int x, const int y, const int w, const int h, const color clr)
{
   if(ObjectFind(0, name) < 0)
      if(!ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0)) return false;
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   return true;
}

void BuildPanel()
{
   if(!InpShowPanel) return;
   const int x = InpPanelX, y = InpPanelY;
   const int w = 110, h = 24, gap = 6;
   const int x2 = x + w + gap;
   const int y1 = y + 20;
   const int y2 = y1 + h + gap;
   const int y3 = y2 + h + gap;
   const int y4 = y3 + h + gap;

   MakeLabel(PFX + "TTL", "S10 BURST HFT V4", x, y, clrWhite, 10);

   MakeButton(PFX + "BUY",  "COMPRAR", x,  y1, w, h, clrForestGreen);
   MakeButton(PFX + "SELL", "VENDER",  x2, y1, w, h, clrFireBrick);

   MakeButton(PFX + "CLOSE", "FECHAR", x,  y2, w, h, clrDimGray);
   MakeButton(PFX + "AUTO",  "AUTO ON", x2, y2, w, h, clrDarkSlateGray);
   MakeButton(PFX + "PAUSE", "PAUSAR", x,  y3, w, h, clrDarkSlateGray);

   MakeButton(PFX + "ORD_MKT", "MKT", x2, y3, w/2 - 2, h, clrSteelBlue);
   MakeButton(PFX + "ORD_LIM", "LIM", x2 + w/2 + 2, y3, w/2 - 2, h, clrSteelBlue);
   MakeButton(PFX + "ORD_STP", "STP", x, y4, w/2 - 2, h, clrSteelBlue);
   MakeButton(PFX + "ORD_STL", "STL", x + w/2 + 2, y4, w/2 - 2, h, clrSteelBlue);

   const int y5 = y4 + h + gap;
   MakeLabel(PFX + "LBL_PRICE", "Preco:", x, y5 + 4, clrSilver, 9);
   MakeEdit (PFX + "EDT_PRICE", DoubleToString(gPanelPrice, _Digits), x + 50, y5, w - 50, h, clrBlack, clrWhite);
   MakeLabel(PFX + "LBL_LOTE", "Lote:", x2, y5 + 4, clrSilver, 9);
   MakeEdit (PFX + "EDT_LOTE",  DoubleToString(gPanelLote, 2),  x2 + 50, y5, w - 50, h, clrBlack, clrWhite);

   const int y6 = y5 + h + gap;
   MakeButton(PFX + "TP_RR",  "TP RR", x,  y6, 60, h, clrCadetBlue);
   MakeButton(PFX + "TP_USD", "TP $",  x + 62, y6, 48, h, clrCadetBlue);
   MakeButton(PFX + "TP_PTS", "TP pts", x2, y6, 60, h, clrCadetBlue);
   MakeEdit  (PFX + "EDT_TP",  DoubleToString(gPanelTPValue, 2), x2 + 62, y6, w - 62, h, clrBlack, clrWhite);

   const int y7 = y6 + h + gap;
   MakeButton(PFX + "SL_ALMA", "SL ALMA", x,  y7, 60, h, clrCadetBlue);
   MakeButton(PFX + "SL_ATR",  "SL ATR",  x + 62, y7, 48, h, clrCadetBlue);
   MakeButton(PFX + "SL_MAN",  "SL pts",  x2, y7, 60, h, clrCadetBlue);
   MakeEdit  (PFX + "EDT_SL",  IntegerToString(gPanelSLPoints), x2 + 62, y7, w - 62, h, clrBlack, clrWhite);

   const int y8 = y7 + h + gap;
   MakeButton(PFX + "TRL_ON", "TRAILING", x,  y8, 60, h, clrCadetBlue);
   MakeLabel (PFX + "LBL_TS", "StartR",   x + 62, y8 + 4, clrSilver, 9);
   MakeEdit  (PFX + "EDT_TS", DoubleToString(gPanelTrailStart, 2), x + 100, y8, 40, h, clrBlack, clrWhite);
   MakeLabel (PFX + "LBL_TD", "DistR",   x2, y8 + 4, clrSilver, 9);
   MakeEdit  (PFX + "EDT_TD", DoubleToString(gPanelTrailDist, 2),  x2 + 40, y8, 40, h, clrBlack, clrWhite);

   const int y9 = y8 + h + gap;
   MakeButton(PFX + "TRL_RST", "RESET", x,  y9, 120, h, clrDarkOrange);
   MakeButton(PFX + "INFO",    "INFO",  x2, y9, 110, h, clrDimGray);

   const int yb = y9 + h + gap + 4;
   MakeBar(PFX + "BAR_BG", x, yb, 380, 14, C'30,41,59');
   MakeBar(PFX + "BAR_1",  x + 2, yb + 2, 80, 10, clrTomato);
   MakeBar(PFX + "BAR_2",  x + 84, yb + 2, 80, 10, clrGold);
   MakeBar(PFX + "BAR_3",  x + 166, yb + 2, 80, 10, clrLime);
   MakeBar(PFX + "BAR_4",  x + 248, yb + 2, 130, 10, clrDodgerBlue);

   ChartRedraw();
}

void UpdatePanel()
{
   if(!InpShowPanel) return;
   if(TimeCurrent() == gLastPanel) return;
   gLastPanel = TimeCurrent();

   const int x = InpPanelX, y = InpPanelY;
   const int lineY = y + 20 + 8 * (24 + 6) + 28;

   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double flt = AccountInfoDouble(ACCOUNT_PROFIT);
   double dd  = (bal > 0.0) ? (bal - eq) / bal * 100.0 : 0.0;
   double daily = (g_dayStartBal > 0.0) ? (eq - g_dayStartBal) / g_dayStartBal * 100.0 : 0.0;

   string posTxt = "Sem posicao";
   if(g_ticket != 0 && PositionSelectByTicket(g_ticket))
   {
      double profit = PositionGetDouble(POSITION_PROFIT);
      posTxt = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? "BUY" : "SELL") +
               " #" + (string)g_ticket + "  P/L " + DoubleToString(profit, 2);
   }

   string l1 = StringFormat("Balance %.2f  Equity %.2f  Flutuante %.2f", bal, eq, flt);
   string l2 = StringFormat("DD %.2f%%  Dia %.2f%%  Spread %.0f pts", dd, daily, SpreadNow() / _Point);
   string l3 = StringFormat("Status: %s  |  Trades hoje %d/%d", g_status, g_tradesToday, InpMaxTradesPerDay);
   string l4 = StringFormat("RadarX: SINAL %.0f  ALVO_OK %.0f  ALMA %.5f", gRadarSinal, gRadarAlvoOk, gRadarAlmaStop);
   string l5 = posTxt;

   MakeLabel(PFX + "L1", l1, x, lineY,        clrWhite, 9);
   MakeLabel(PFX + "L2", l2, x, lineY + 16,   (daily >= 0.0 ? clrLime : clrTomato), 9);
   MakeLabel(PFX + "L3", l3, x, lineY + 32,   clrAqua, 9);
   MakeLabel(PFX + "L4", l4, x, lineY + 48,   clrDeepSkyBlue, 9);
   MakeLabel(PFX + "L5", l5, x, lineY + 64,   clrWhite, 9);

   ObjectSetString(0, PFX + "AUTO", OBJPROP_TEXT, gAuto ? "AUTO ON" : "AUTO OFF");
   ObjectSetInteger(0, PFX + "AUTO", OBJPROP_BGCOLOR, gAuto ? clrForestGreen : clrDarkSlateGray);
   ObjectSetString(0, PFX + "PAUSE", OBJPROP_TEXT, gPaused ? "RETOMAR" : "PAUSAR");

   ObjectSetInteger(0, PFX + "ORD_MKT", OBJPROP_BGCOLOR, (gOrderMode == ORD_MARKET) ? clrLime : clrSteelBlue);
   ObjectSetInteger(0, PFX + "ORD_LIM", OBJPROP_BGCOLOR, (gOrderMode == ORD_LIMIT) ? clrLime : clrSteelBlue);
   ObjectSetInteger(0, PFX + "ORD_STP", OBJPROP_BGCOLOR, (gOrderMode == ORD_STOP) ? clrLime : clrSteelBlue);
   ObjectSetInteger(0, PFX + "ORD_STL", OBJPROP_BGCOLOR, (gOrderMode == ORD_STOP_LIMIT) ? clrLime : clrSteelBlue);
   ObjectSetInteger(0, PFX + "SL_ALMA", OBJPROP_BGCOLOR, (gSlMode == SL_ALMA) ? clrLime : clrCadetBlue);
   ObjectSetInteger(0, PFX + "SL_ATR",  OBJPROP_BGCOLOR, (gSlMode == SL_ATR) ? clrLime : clrCadetBlue);
   ObjectSetInteger(0, PFX + "SL_MAN",  OBJPROP_BGCOLOR, (gSlMode == SL_MANUAL) ? clrLime : clrCadetBlue);
   ObjectSetInteger(0, PFX + "TP_RR",   OBJPROP_BGCOLOR, (gTpMode == TP_RR) ? clrLime : clrCadetBlue);
   ObjectSetInteger(0, PFX + "TP_USD",  OBJPROP_BGCOLOR, (gTpMode == TP_USD) ? clrLime : clrCadetBlue);
   ObjectSetInteger(0, PFX + "TP_PTS",  OBJPROP_BGCOLOR, (gTpMode == TP_POINTS) ? clrLime : clrCadetBlue);
   ObjectSetInteger(0, PFX + "TRL_ON",  OBJPROP_BGCOLOR, gUseTrailing ? clrLime : clrCadetBlue);

   ObjectSetInteger(0, PFX + "BAR_1", OBJPROP_BGCOLOR, (flt < 0.0) ? clrTomato : C'30,41,59');
   ObjectSetInteger(0, PFX + "BAR_2", OBJPROP_BGCOLOR, (flt == 0.0) ? clrGold : C'30,41,59');
   ObjectSetInteger(0, PFX + "BAR_3", OBJPROP_BGCOLOR, (flt > 0.0) ? clrLime : C'30,41,59');
   ObjectSetInteger(0, PFX + "BAR_4", OBJPROP_BGCOLOR, (gRadarAlvoOk >= 0.5 ? clrLime : clrDodgerBlue));
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| 13. EVENTOS                                                      |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpMaxLot <= 0.0) { Print("InpMaxLot invalido"); return INIT_PARAMETERS_INCORRECT; }
   if(InpImpulseCandles < 1 || InpImpulseCandles > 10) { Print("InpImpulseCandles 1..10"); return INIT_PARAMETERS_INCORRECT; }
   if(InpATRPeriod < 2 || InpRSIPeriod < 2 || InpEMAPeriod < 2) { Print("Periodos invalidos"); return INIT_PARAMETERS_INCORRECT; }

   if(InpSingleInstance)
   {
      g_lock = PFX + _Symbol + "_LOCK";
      g_lockId = (long)ChartID();
      double holder = GlobalVariableGet(g_lock);
      if(holder != 0.0 && (long)holder != g_lockId)
      { Print("Outra instancia rodando em ", _Symbol); return INIT_FAILED; }
      GlobalVariableSet(g_lock, (double)g_lockId);
   }

   ArrayResize(g_sO, 0); ArrayResize(g_sH, 0);
   ArrayResize(g_sL, 0); ArrayResize(g_sC, 0);

   gPanelLote = InpMaxLot;
   gPanelTPValue = InpRR;
   gPanelSLPoints = InpMinSLPoints;
   gPanelTrailStart = InpTrailStartR;
   gPanelTrailDist = InpTrailDistR;
   gUseTrailing = InpUseTrailing;

   CheckDay();
   RefreshIndicators();
   BuildPanel();
   UpdatePanel();
   g_status = "AGUARDANDO SINAL";
   EventSetTimer(1);
   Print("S10 Burst HFT V4 iniciado | ", _Symbol, " | AUTO=", gAuto ? "ON" : "OFF");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(InpSingleInstance && g_lock != "" && (long)GlobalVariableGet(g_lock) == g_lockId)
      GlobalVariableDel(g_lock);
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
}

void OnTick()
{
   CheckDay();
   RefreshIndicators();
   UpdateRadarX();
   BuildS10();
   ManageOpen();

   if(gAuto && !gPaused && !gStopped)
   {
      int dir = 0; string why = "";
      if(S10Signal(dir, why) && dir != 0)
         TryEnter(dir);
   }

   ulong ms = GetTickCount64();
   if(ms - g_lastPanelMs >= 400) { UpdatePanel(); g_lastPanelMs = ms; }
}

void OnTimer()
{
   UpdatePanel();
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_OBJECT_CLICK)
   {
      if(StringFind(sparam, PFX) != 0) return;

      if(sparam == PFX + "BUY")        TryEnter(1);
      else if(sparam == PFX + "SELL")  TryEnter(-1);
      else if(sparam == PFX + "CLOSE") CloseAllOwn();
      else if(sparam == PFX + "PAUSE") gPaused = !gPaused;
      else if(sparam == PFX + "AUTO")  gAuto = !gAuto;
      else if(sparam == PFX + "ORD_MKT") gOrderMode = ORD_MARKET;
      else if(sparam == PFX + "ORD_LIM") gOrderMode = ORD_LIMIT;
      else if(sparam == PFX + "ORD_STP") gOrderMode = ORD_STOP;
      else if(sparam == PFX + "ORD_STL") gOrderMode = ORD_STOP_LIMIT;
      else if(sparam == PFX + "SL_ALMA") gSlMode = SL_ALMA;
      else if(sparam == PFX + "SL_ATR")  gSlMode = SL_ATR;
      else if(sparam == PFX + "SL_MAN")  gSlMode = SL_MANUAL;
      else if(sparam == PFX + "TP_RR")   gTpMode = TP_RR;
      else if(sparam == PFX + "TP_USD")  gTpMode = TP_USD;
      else if(sparam == PFX + "TP_PTS")  gTpMode = TP_POINTS;
      else if(sparam == PFX + "TRL_ON")  gUseTrailing = !gUseTrailing;
      else if(sparam == PFX + "TRL_RST")
      {
         gPanelTrailStart = InpTrailStartR;
         gPanelTrailDist  = InpTrailDistR;
         ObjectSetString(0, PFX + "EDT_TS", OBJPROP_TEXT, DoubleToString(gPanelTrailStart, 2));
         ObjectSetString(0, PFX + "EDT_TD", OBJPROP_TEXT, DoubleToString(gPanelTrailDist, 2));
      }
      else if(sparam == PFX + "INFO")
      {
         Print("INFO | status=", g_status, " | lote=", gPanelLote,
               " | RR=", InpRR, " | ATR=", g_atr/_Point, " pts | EMA=", g_ema,
               " | RSI=", g_rsi, " | RadarX=", gRadarSinal);
      }

      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      UpdatePanel();
      ChartRedraw();
   }
   else if(id == CHARTEVENT_OBJECT_ENDEDIT)
   {
      if(StringFind(sparam, PFX) != 0) return;
      string s = ObjectGetString(0, sparam, OBJPROP_TEXT);

      if(sparam == PFX + "EDT_PRICE")     gPanelPrice = StringToDouble(s);
      else if(sparam == PFX + "EDT_LOTE") gPanelLote = StringToDouble(s);
      else if(sparam == PFX + "EDT_TP")   gPanelTPValue = StringToDouble(s);
      else if(sparam == PFX + "EDT_SL")   gPanelSLPoints = (int)StringToInteger(s);
      else if(sparam == PFX + "EDT_TS")   gPanelTrailStart = StringToDouble(s);
      else if(sparam == PFX + "EDT_TD")   gPanelTrailDist = StringToDouble(s);

      UpdatePanel();
      ChartRedraw();
   }
}
//+------------------------------------------------------------------+