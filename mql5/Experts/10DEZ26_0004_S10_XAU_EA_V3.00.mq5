//+------------------------------------------------------------------+
//|                                             S10_XAU_EA.mq5       |
//|  S10 BURST - TUDO EM UM ARQUIVO                                   |
//|  - Sem nenhum #include: o codigo nao depende de biblioteca externa |
//|  - Indicadores (ATR, EMA, RSI) calculados AQUI, sem handle         |
//|  - Ordem enviada por OrderSend nativo (sem CTrade)                 |
//|  - Candles de 10s montados de ticks reais                          |
//+------------------------------------------------------------------+
#property copyright   "S10 Burst"
#property version     "3.00"
#property description "Arquivo unico: motor S10, indicadores e execucao no mesmo codigo."
#property description "SL e TP validados contra o stops level do servidor. Nao ha garantia de lucro."

//+------------------------------------------------------------------+
//| 1. ENTRADAS                                                      |
//+------------------------------------------------------------------+
input group "=== 1. MOTOR S10 (candles de 10 segundos) ==="
input int    InpImpulseCandles   = 2;    // Candles de 10s alinhados = rajada
input double InpBodyMult         = 1.8;  // Corpo minimo de cada candle (x media)
input int    InpLookback         = 40;   // Base da media de corpo (candles de 10s)
input int    InpBreakBars        = 6;    // Romper max/min de N candles de 10s (0=off)
input double InpMinMoveSpreadMult= 8.0;  // Rajada minima = spread real x este valor
input int    InpCooldownSeconds  = 60;   // Cooldown entre entradas (s)

input group "=== 2. INDICADORES (calculados dentro do codigo) ==="
input bool   InpUseTrendFilter   = true;      // Filtro de tendencia (EMA interna)
input ENUM_TIMEFRAMES InpTrendTF = PERIOD_M5; // Timeframe da EMA
input int    InpEMAPeriod        = 100;       // Periodo da EMA
input bool   InpUseRSIFilter     = true;      // Filtro de esgotamento (RSI interno)
input int    InpRSIPeriod        = 14;        // Periodo do RSI (M1)
input double InpRSIMax           = 78.0;      // Nao compra com RSI acima disto
input double InpRSIMin           = 22.0;      // Nao vende com RSI abaixo disto
input int    InpATRPeriod        = 14;        // Periodo do ATR (M1) usado no SL

input group "=== 3. RISCO (trava dura) ==="
input double InpMaxLot           = 0.01;  // Teto ABSOLUTO de lote
input double InpRiskPercent      = 1.50;  // Risco % do saldo por entrada
input double InpMaxRiskMoney     = 8.00;  // Teto de dinheiro por entrada (moeda da conta)
input double InpSLATRMult        = 2.50;  // SL = ATR(M1) x este valor
input int    InpMinSLPoints      = 250;   // SL minimo em pontos
input double InpRR               = 1.50;  // TP = SL x este valor
input int    InpSlippage         = 50;    // Desvio maximo (pontos)
input ulong  InpMagic            = 881010; // Magic number

input group "=== 4. GESTAO DA POSICAO ==="
input bool   InpUseBreakEven     = true;  // Break-even automatico
input double InpBEStartR         = 1.00;  // Lucro (em R) que ativa o break-even
input bool   InpUseTrailing      = true;  // Trailing stop
input double InpTrailStartR      = 1.50;  // Lucro (em R) que ativa o trailing
input double InpTrailDistR       = 0.80;  // Distancia do trailing (em R)
input int    InpMaxHoldSeconds   = 900;   // Tempo maximo na posicao (0=off)

input group "=== 5. FILTROS DE EXECUCAO E LIMITES ==="
input int    InpMaxSpreadPoints  = 60;    // Spread maximo (pontos, 0=off)
input int    InpMaxTradesPerDay  = 10;    // Maximo de entradas por dia
input double InpDailyLossPercent = 4.00;  // Trava do dia (% do saldo inicial do dia)
input int    InpMaxConsecLosses   = 3;    // Perdas seguidas que pausam (0=off)
input int    InpPauseMin          = 45;   // Minutos de pausa
input bool   InpSingleInstance    = true; // Bloquear 2a instancia no mesmo simbolo

input group "=== 6. PAINEL ==="
input bool   InpShowPanel        = true;  // Mostrar painel
input int    InpPanelX           = 15;    // Posicao X
input int    InpPanelY           = 25;    // Posicao Y

//+------------------------------------------------------------------+
//| 2. ESTADO                                                        |
//+------------------------------------------------------------------+
#define PFX    "S10A_"
#define S10SEC 10
#define MAXS10 600

//--- candle de 10s em formacao
long     g_bucket = 0;
double   g_bO = 0.0, g_bH = 0.0, g_bL = 0.0, g_bC = 0.0;

//--- candles de 10s fechados (cronologico: ultimo indice = mais novo)
double   g_sO[], g_sH[], g_sL[], g_sC[];

//--- estado operacional
ulong    g_ticket      = 0;
double   g_entryR      = 0.0;
datetime g_lastEntry   = 0;
datetime g_pauseUntil  = 0;
long     g_dayId       = 0;
double   g_dayStartBal = 0.0;
int      g_tradesToday = 0;
int      g_consecLoss  = 0;
string   g_status      = "INICIANDO";
string   g_lock        = "";
long     g_lockId      = 0;
ulong    g_lastPanelMs = 0;

//--- cache dos indicadores (recalculados 1x por segundo, nao por tick)
double   g_atr     = 0.0;
double   g_ema     = 0.0;
double   g_rsi     = 50.0;
double   g_emaRef  = 0.0;
datetime g_indTime = 0;

//+------------------------------------------------------------------+
//| 3. UTILIDADES DE SIMBOLO                                         |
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

//--- dinheiro da conta por 1.0 de variacao de preco, para 1 lote.
//    Em XAUUSD.c ('cfd leverage') o terminal devolve tick_value/tick_size = 0,
//    entao o valor sai de uma sonda de OrderCalcProfit.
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
   if(!OrderCalcProfit(ORDER_TYPE_BUY, _Symbol, 1.0, p0, p0 + probe, pr))
      return 0.0;
   double mpu = MathAbs(pr) / probe;
   return (mpu > 0.0 ? mpu : 0.0);
  }

//+------------------------------------------------------------------+
//| 4. INDICADORES INTERNOS (nenhum handle, nenhum arquivo externo)   |
//+------------------------------------------------------------------+
//--- ATR: media do true range das ultimas barras
double IndicatorATR(const ENUM_TIMEFRAMES tf, const int period, const int shift)
  {
   MqlRates r[];
   if(CopyRates(_Symbol, tf, shift, period + 1, r) <= 0) return 0.0;
   int n = ArraySize(r);
   if(n < 2) return 0.0;
   double soma = 0.0;
   int cnt = 0;
   for(int i = 1; i < n; i++)
     {
      double tr = MathMax(r[i].high - r[i].low,
                          MathMax(MathAbs(r[i].high - r[i - 1].close),
                                  MathAbs(r[i].low  - r[i - 1].close)));
      soma += tr;
      cnt++;
     }
   return (cnt > 0 ? soma / cnt : 0.0);
  }

//--- EMA: suavizada sobre os ultimos fechamentos
double IndicatorEMA(const ENUM_TIMEFRAMES tf, const int period, const int shift)
  {
   double cl[];
   int need = period * 3;
   if(CopyClose(_Symbol, tf, shift, need, cl) <= 0) return 0.0;
   int n = ArraySize(cl);
   if(n < period + 1) return 0.0;
   double k = 2.0 / (period + 1.0);
   double ema = cl[0];
   for(int i = 1; i < n; i++)
      ema = cl[i] * k + ema * (1.0 - k);
   return ema;
  }

//--- RSI (Wilder simplificado) das ultimas barras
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
      if(d >= 0.0) gain += d;
      else         loss -= d;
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
   if(CopyClose(_Symbol, InpTrendTF, 1, 1, cl) > 0 && ArraySize(cl) > 0)
      g_emaRef = cl[0];
   else
      g_emaRef = 0.0;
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
//| 6. EXECUCAO NATIVA (OrderSend, sem CTrade)                        |
//+------------------------------------------------------------------+
bool SendMarket(const int dir, const double lot, const double sl,
                const double tp, string &erro)
  {
   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = _Symbol;
   req.volume       = lot;
   req.type         = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   req.price        = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                                : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   req.sl           = sl;
   req.tp           = tp;
   req.deviation    = (ulong)InpSlippage;
   req.magic        = InpMagic;
   req.comment      = "S10 all-in-one";
   req.type_filling = ChooseFilling();
   req.type_time    = ORDER_TIME_GTC;

   erro = "";
   if(!OrderSend(req, res))
     {
      erro = "OrderSend falhou rc=" + IntegerToString((int)res.retcode);
      return false;
     }
   if(res.retcode != TRADE_RETCODE_DONE &&
      res.retcode != TRADE_RETCODE_PLACED &&
      res.retcode != TRADE_RETCODE_DONE_PARTIAL)
     {
      erro = "rc=" + IntegerToString((int)res.retcode) + " " + res.comment;
      return false;
     }
   g_ticket = (res.order > 0) ? (ulong)res.order : 0;
   return true;
  }

bool ModifySLTP(const ulong ticket, const double sl, const double tp)
  {
   if(!PositionSelectByTicket(ticket)) return false;
   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action   = TRADE_ACTION_SLTP;
   req.symbol   = PositionGetString(POSITION_SYMBOL);
   req.position = ticket;
   req.sl       = sl;
   req.tp       = tp;
   req.magic    = (ulong)PositionGetInteger(POSITION_MAGIC);

   if(!OrderSend(req, res)) return false;
   return (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED);
  }

bool ClosePosition(const ulong ticket)
  {
   if(!PositionSelectByTicket(ticket)) return true;
   long type = PositionGetInteger(POSITION_TYPE);
   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = _Symbol;
   req.position     = ticket;
   req.volume       = PositionGetDouble(POSITION_VOLUME);
   req.type         = (type == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   req.price        = (type == POSITION_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_BID)
                                                  : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   req.deviation    = (ulong)InpSlippage;
   req.magic        = InpMagic;
   req.type_filling = ChooseFilling();

   if(!OrderSend(req, res)) return false;
   return (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_DONE_PARTIAL);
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
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   long hoje = (long)dt.year * 10000 + (long)dt.mon * 100 + (long)dt.day;
   if(g_dayId == hoje) return;

   double gvDia = GlobalVariableGet(PFX + _Symbol + "_DIA");
   if((long)gvDia == hoje)
     {
      g_dayId       = hoje;
      g_dayStartBal = GlobalVariableGet(PFX + _Symbol + "_BAL");
      g_tradesToday = (int)GlobalVariableGet(PFX + _Symbol + "_TRADES");
      if(g_dayStartBal <= 0.0) g_dayStartBal = AccountInfoDouble(ACCOUNT_BALANCE);
     }
   else
     {
      g_dayId       = hoje;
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
//| 8. CANDLES DE 10 SEGUNDOS A PARTIR DE TICKS REAIS                 |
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
   ArrayResize(g_sO, keep);
   ArrayResize(g_sH, keep);
   ArrayResize(g_sL, keep);
   ArrayResize(g_sC, keep);
  }

void PushS10(const double o, const double h, const double l, const double c)
  {
   int n = ArraySize(g_sC);
   ArrayResize(g_sO, n + 1);
   ArrayResize(g_sH, n + 1);
   ArrayResize(g_sL, n + 1);
   ArrayResize(g_sC, n + 1);
   g_sO[n] = o;
   g_sH[n] = h;
   g_sL[n] = l;
   g_sC[n] = c;
   if(n + 1 > MAXS10) ShiftArrays(MAXS10 / 2);
  }

void BuildS10()
  {
   MqlTick t;
   if(!SymbolInfoTick(_Symbol, t)) return;
   if(t.bid <= 0.0) return;

   long b = (long)(t.time / S10SEC);
   if(g_bucket == 0)
     {
      g_bucket = b; g_bO = t.bid; g_bH = t.bid; g_bL = t.bid; g_bC = t.bid;
      return;
     }
   if(b == g_bucket)
     {
      if(t.bid > g_bH) g_bH = t.bid;
      if(t.bid < g_bL) g_bL = t.bid;
      g_bC = t.bid;
      return;
     }
   if(b < g_bucket) return;

   PushS10(g_bO, g_bH, g_bL, g_bC);

   long falta = b - g_bucket - 1;
   if(falta > 0 && falta <= 30)
      for(long z = 0; z < falta; z++)
         PushS10(g_bC, g_bC, g_bC, g_bC);

   g_bucket = b; g_bO = t.bid; g_bH = t.bid; g_bL = t.bid; g_bC = t.bid;

   OnS10Closed();
  }

//+------------------------------------------------------------------+
//| 9. SINAL                                                         |
//+------------------------------------------------------------------+
void OnS10Closed()
  {
   int last = ArraySize(g_sC) - 1;
   if(last < InpLookback + InpBreakBars + InpImpulseCandles + 2) return;
   if(InpImpulseCandles < 1) return;

   double soma = 0.0;
   int cnt = 0;
   for(int i = 1; i <= InpLookback; i++)
     {
      int k = last - InpImpulseCandles - i;
      if(k < 0) break;
      soma += MathAbs(g_sC[k] - g_sO[k]);
      cnt++;
     }
   if(cnt < 10) return;
   double media = soma / cnt;
   if(media <= 0.0) return;

   double spread = SpreadNow();
   if(spread <= 0.0) spread = _Point;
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
   if(!up && !dn) return;

   if(somaMove < minMove)
     {
      g_status = "RAJADA CURTA " + DoubleToString(somaMove / _Point, 0) + " pts";
      return;
     }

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
      if(up && g_sC[last] < hi) { g_status = "SEM ROMPIMENTO"; return; }
      if(dn && g_sC[last] > lo) { g_status = "SEM ROMPIMENTO"; return; }
     }

   TryEnter(up ? 1 : -1);
  }

//+------------------------------------------------------------------+
//| 10. ENTRADA                                                      |
//+------------------------------------------------------------------+
void TryEnter(const int dir)
  {
   if(!CanTrade())                     { g_status = "TRADE DESABILITADO"; return; }
   if(CountOwn() > 0)                  { g_status = "JA EM POSICAO";       return; }
   if(TimeCurrent() < g_pauseUntil)    { g_status = "PAUSADO";             return; }
   if(g_lastEntry > 0 && (long)(TimeCurrent() - g_lastEntry) < InpCooldownSeconds)
     { g_status = "COOLDOWN"; return; }
   if(g_tradesToday >= InpMaxTradesPerDay) { g_status = "LIMITE DE ENTRADAS"; return; }
   if(DayLossHit())                    { g_status = "TRAVA DO DIA";        return; }

   double spread = SpreadNow();
   if(spread <= 0.0) return;
   if(InpMaxSpreadPoints > 0 && (spread / _Point) > (double)InpMaxSpreadPoints)
     {
      g_status = "SPREAD ALTO " + DoubleToString(spread / _Point, 0) + " pts";
      return;
     }

   //--- indicadores internos
   RefreshIndicators();
   if(InpUseTrendFilter && g_ema > 0.0 && g_emaRef > 0.0)
     {
      if(dir > 0 && g_emaRef < g_ema) { g_status = "CONTRA A EMA(" + IntegerToString(InpEMAPeriod) + ")"; return; }
      if(dir < 0 && g_emaRef > g_ema) { g_status = "CONTRA A EMA(" + IntegerToString(InpEMAPeriod) + ")"; return; }
     }
   if(InpUseRSIFilter)
     {
      if(dir > 0 && g_rsi > InpRSIMax) { g_status = "RSI ESGOTADO " + DoubleToString(g_rsi, 1); return; }
      if(dir < 0 && g_rsi < InpRSIMin) { g_status = "RSI ESGOTADO " + DoubleToString(g_rsi, 1); return; }
     }

   //--- risco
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

   if(slDist < minSL || slDist <= 0.0)
     {
      g_status = "SL NAO CABE NO RISCO";
      PrintFormat("Bloqueado: SL minimo %.0f pts custa %.2f > teto %.2f %s",
                  minSL / _Point, minSL * mpu * minLot, riskMoney,
                  AccountInfoString(ACCOUNT_CURRENCY));
      return;
     }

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
        {
         g_status = "MARGEM INSUFICIENTE";
         return;
        }

   double sl = (dir > 0) ? NormalizePrice(ask - slDist) : NormalizePrice(bid + slDist);
   double tp = (dir > 0) ? NormalizePrice(ask + slDist * InpRR)
                         : NormalizePrice(bid - slDist * InpRR);

   double distSL = (dir > 0) ? (ask - sl) : (sl - bid);
   if(distSL < minSL) { g_status = "SL INVALIDO"; return; }

   string erro = "";
   if(!SendMarket(dir, lot, sl, tp, erro))
     {
      Print("Ordem recusada: ", erro);
      g_status = "ORDEM RECUSADA";
      return;
     }

   g_ticket    = FindOwnTicket();
   g_entryR    = slDist;
   g_lastEntry = TimeCurrent();
   g_tradesToday++;
   SaveDay();

   PrintFormat("Entrada %s lote %.2f | SL %s | TP %s | R %.0f pts | risco %.2f %s | ATR %.0f pts | RSI %.1f",
               (dir > 0 ? "BUY" : "SELL"), lot, DoubleToString(sl, _Digits),
               DoubleToString(tp, _Digits), slDist / _Point, realRisk,
               AccountInfoString(ACCOUNT_CURRENCY), g_atr / _Point, g_rsi);
   g_status = (dir > 0) ? "COMPRADO" : "VENDIDO";
  }

//+------------------------------------------------------------------+
//| 11. GESTAO                                                       |
//+------------------------------------------------------------------+
bool Improves(const long type, const double curSL, const double newSL)
  {
   if(newSL <= 0.0) return false;
   double passo = MathMax(_Point * 10.0, 0.0000001);
   if(curSL <= 0.0) return true;
   if(type == POSITION_TYPE_BUY) return (newSL > curSL + passo);
   return (newSL < curSL - passo);
  }

void ManageOpen()
  {
   if(g_ticket == 0 || !PositionSelectByTicket(g_ticket))
     {
      g_ticket = FindOwnTicket();
      if(g_ticket == 0) return;
     }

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
      if(ClosePosition(g_ticket))
        {
         Print("TRAVA DO DIA atingida: posicao fechada.");
         g_status = "TRAVA DO DIA: FECHADO";
         g_ticket = 0;
        }
      return;
     }

   if(InpMaxHoldSeconds > 0 && (long)(TimeCurrent() - tOpen) > InpMaxHoldSeconds)
     {
      if(ClosePosition(g_ticket)) { g_status = "FECHADO POR TEMPO"; g_ticket = 0; }
      return;
     }

   double moved = (type == POSITION_TYPE_BUY) ? (price - open) : (open - price);
   double minStop = MinStopDist();

   if(InpUseBreakEven && moved >= r * InpBEStartR)
     {
      double folga = MathMax(minStop * 1.1, spread * 1.5);
      double be = NormalizePrice((type == POSITION_TYPE_BUY) ? (open + folga) : (open - folga));
      if(Improves(type, curSL, be))
         ModifySLTP(g_ticket, be, curTP);
     }

   if(InpUseTrailing && moved >= r * InpTrailStartR)
     {
      double dist = MathMax(r * InpTrailDistR, MathMax(minStop * 1.5, spread * 4.0));
      double nsl = NormalizePrice((type == POSITION_TYPE_BUY) ? (price - dist) : (price + dist));
      if(Improves(type, curSL, nsl))
         ModifySLTP(g_ticket, nsl, curTP);
     }
  }

//+------------------------------------------------------------------+
//| 12. PAINEL                                                       |
//+------------------------------------------------------------------+
void SetLabel(const string texto, const int linha)
  {
   string obj = PFX + "L" + IntegerToString(linha);
   if(ObjectFind(0, obj) < 0)
     {
      ObjectCreate(0, obj, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, InpPanelX);
      ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, InpPanelY + linha * 15);
      ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, 8);
      ObjectSetString(0, obj, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
     }
   ObjectSetString(0, obj, OBJPROP_TEXT, texto);
   ObjectSetInteger(0, obj, OBJPROP_COLOR, (g_ticket > 0) ? clrGold : clrSilver);
  }

void UpdatePanel()
  {
   if(!InpShowPanel) return;
   ulong now = GetTickCount();
   if(now - g_lastPanelMs < 500) return;
   g_lastPanelMs = now;

   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double spr = SpreadNow() / _Point;

   SetLabel("S10 XAU  " + _Symbol + "  v3", 0);
   SetLabel("Status: " + g_status, 1);
   SetLabel(StringFormat("Equity %.2f %s | Spread %.0f pts",
                         eq, AccountInfoString(ACCOUNT_CURRENCY), spr), 2);
   SetLabel(StringFormat("ATR %.0f | RSI %.1f | EMA%s %.2f",
                         g_atr / _Point, g_rsi, EnumToString(InpTrendTF), g_ema), 3);
   SetLabel(StringFormat("Entradas %d/%d | Perdas seguidas %d | Trava %.2f%%",
                         g_tradesToday, InpMaxTradesPerDay, g_consecLoss,
                         InpDailyLossPercent), 4);
   if(g_ticket > 0 && PositionSelectByTicket(g_ticket))
      SetLabel(StringFormat("Posicao %s %.2f | P/L %.2f",
                            (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? "BUY" : "SELL",
                            PositionGetDouble(POSITION_VOLUME),
                            PositionGetDouble(POSITION_PROFIT)), 5);
   else
      SetLabel("Sem posicao", 5);
  }

//+------------------------------------------------------------------+
//| 13. EVENTOS                                                      |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpMaxLot <= 0.0)
     { Print("InpMaxLot deve ser > 0 (trava de lote)."); return INIT_PARAMETERS_INCORRECT; }
   if(InpRiskPercent <= 0.0 || InpRiskPercent > 5.0)
     { Print("InpRiskPercent deve ficar entre 0 e 5."); return INIT_PARAMETERS_INCORRECT; }
   if(InpRR <= 0.5 || InpRR > 10.0)
     { Print("InpRR deve ficar entre 0.5 e 10."); return INIT_PARAMETERS_INCORRECT; }
   if(InpImpulseCandles < 1 || InpImpulseCandles > 10)
     { Print("InpImpulseCandles deve ficar entre 1 e 10."); return INIT_PARAMETERS_INCORRECT; }
   if(InpATRPeriod < 2 || InpRSIPeriod < 2 || InpEMAPeriod < 2)
     { Print("Periodos de indicador invalidos."); return INIT_PARAMETERS_INCORRECT; }

   if(InpSingleInstance)
     {
      g_lock   = PFX + _Symbol + "_LOCK";
      g_lockId = (long)ChartID();
      double holder = GlobalVariableGet(g_lock);
      if(holder != 0.0 && (long)holder != g_lockId)
        {
         Print("S10 XAU: outra instancia ja roda em ", _Symbol,
               " (chart ", IntegerToString((long)holder), "). Bloqueando duplicidade.");
         return INIT_FAILED;
        }
      GlobalVariableSet(g_lock, (double)g_lockId);
     }

   ArrayResize(g_sO, 0);
   ArrayResize(g_sH, 0);
   ArrayResize(g_sL, 0);
   ArrayResize(g_sC, 0);

   CheckDay();
   RefreshIndicators();
   g_status = "AGUARDANDO SINAL";
   PrintFormat("S10 XAU v3 iniciado em %s | lote max %.2f | risco %.2f%% (teto %.2f %s) | ATR %.0f pts",
               _Symbol, InpMaxLot, InpRiskPercent, InpMaxRiskMoney,
               AccountInfoString(ACCOUNT_CURRENCY), g_atr / _Point);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   for(int i = 0; i < 10; i++)
     {
      string obj = PFX + "L" + IntegerToString(i);
      if(ObjectFind(0, obj) >= 0) ObjectDelete(0, obj);
     }
   if(InpSingleInstance && g_lock != "" && GlobalVariableGet(g_lock) == (double)g_lockId)
      GlobalVariableDel(g_lock);
  }

void OnTick()
  {
   CheckDay();
   RefreshIndicators();
   BuildS10();
   ManageOpen();
   UpdatePanel();
  }

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   if(!HistoryDealSelect(trans.deal)) return;
   if((ulong)HistoryDealGetInteger(trans.deal, DEAL_MAGIC) != InpMagic) return;
   if((long)HistoryDealGetInteger(trans.deal, DEAL_ENTRY) != DEAL_ENTRY_OUT) return;

   double p = HistoryDealGetDouble(trans.deal, DEAL_PROFIT)
              + HistoryDealGetDouble(trans.deal, DEAL_SWAP)
              + HistoryDealGetDouble(trans.deal, DEAL_COMMISSION);

   if(p < 0.0)
     {
      g_consecLoss++;
      if(InpMaxConsecLosses > 0 && g_consecLoss >= InpMaxConsecLosses)
        {
         g_pauseUntil = TimeCurrent() + (datetime)(InpPauseMin * 60);
         PrintFormat("%d perdas seguidas: pausa de %d min.", g_consecLoss, InpPauseMin);
         g_consecLoss = 0;
        }
     }
   else
      g_consecLoss = 0;

   g_ticket = 0;
   g_status = (p < 0.0) ? "PERDA REGISTRADA" : "GANHO REGISTRADO";
  }
//+------------------------------------------------------------------+
