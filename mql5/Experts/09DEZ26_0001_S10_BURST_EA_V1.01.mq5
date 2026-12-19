//+------------------------------------------------------------------+
//|                                                 S10_BURST_EA.mq5 |
//|                              S10 Burst - rajada por candles de 10s|
//+------------------------------------------------------------------+
#property copyright   "S10 Burst EA"
#property link        "https://www.mql5.com"
#property version     "1.01"
#property description "Entra na rajada montada com candles REAIS de 10 segundos dentro do M1."
#property description "MESMO codigo no testador e no ao vivo: o candle de 10s sai do tick real."
#property description "Sempre com Stop Loss. Nao ha garantia de lucro."

#include <Trade\Trade.mqh>
CTrade trade;

enum ENUM_S10_MODE
  {
   S10_MOMENTUM = 0,   // A favor da rajada (momentum)
   S10_REVERSAL = 1    // Contra a rajada (reversao)
  };

input group "=== 1. MOTOR S10 (candles de 10 segundos) ==="
input ENUM_S10_MODE InpMode           = S10_MOMENTUM; // Direcao da entrada
input int    InpImpulseCandles        = 2;      // Candles de 10s alinhados = impulso
input double InpBodyMult              = 2.0;    // Corpo minimo de cada candle (x media)
input int    InpLookbackS10           = 40;     // Base da media de corpo (candles de 10s)
input int    InpBreakBars             = 6;      // Romper max/min das N velas de 10s (0=off)
input double InpMinMoveSpreadMult     = 8.0;    // Rajada minima = spread real x este valor
input int    InpCooldownSeconds       = 30;     // Cooldown entre entradas (s)

input group "=== 2. RISCO E ALVOS ==="
input double InpRiskPercent           = 0.50;   // Risco % do saldo por entrada
input double InpFixedLot              = 0.00;   // Lote fixo (>0 ignora risco %)
input double InpMaxLot                = 0.01;   // Teto ABSOLUTO de lote (aplicado sempre)
input double InpMaxRiskMoney          = 2.00;   // Teto ABSOLUTO de dinheiro por entrada (0=off)
input bool   InpBlockLowMarginTrade   = true;   // Nao entrar se o lote minimo ja arrisca mais que o teto
input double InpSLATRMult             = 3.00;   // SL = ATR(M1) x este valor
input double InpMinSLSpreadMult       = 3.00;   // SL minimo = spread real x este valor
input double InpRR                    = 1.50;   // TP = SL x este valor
input ulong  InpMagic                 = 881010; // Magic number
input int    InpSlippagePoints        = 50;     // Desvio maximo (pontos)

input group "=== 3. GESTAO DA POSICAO ==="
input bool   InpUseBreakEven          = true;   // Break-even automatico
input double InpBEStartR              = 1.20;   // Lucro (em R) que ativa o break-even
input bool   InpUseTrailing           = true;   // Trailing stop
input double InpTrailStartR           = 1.50;   // Lucro (em R) que ativa o trailing
input double InpTrailDistR            = 0.80;   // Distancia do trailing (em R)
input int    InpMaxHoldSeconds        = 900;    // Tempo maximo na posicao (0 = desliga)

input group "=== 4. FILTROS E LIMITES ==="
input double InpMaxSpreadPoints       = 0.0;    // Spread maximo absoluto (pontos, 0=off)
input bool   InpSingleInstance        = true;   // Bloquear 2a instancia no mesmo simbolo
input int    InpMaxTradesPerDay       = 30;     // Maximo de entradas por dia
input double InpDailyLossPercent      = 3.0;    // Para de entrar se perder isto no dia (%)
input int    InpMaxConsecLosses       = 5;      // Perdas seguidas que pausam (0=off)
input int    InpPauseAfterLossesMin   = 20;     // Minutos de pausa
input bool   InpUseSession            = false;  // Filtrar horario
input int    InpSessionStartHour      = 7;      // Hora inicio (servidor)
input int    InpSessionEndHour        = 22;     // Hora fim (servidor)

input group "=== 5. PAINEL ==="
input bool   InpShowPanel             = true;   // Mostrar painel
input int    InpPanelX                = 20;     // Posicao X
input int    InpPanelY                = 30;     // Posicao Y

#define PFX    "S10B_"
#define S10SEC 10

//--- estado do candle de 10s em formacao
long     g_bucketId = 0;
double   g_bOpen = 0.0, g_bHigh = 0.0, g_bLow = 0.0, g_bClose = 0.0;
int      g_bTicks = 0;

//--- serie de candles de 10s fechados (mais novo no fim)
double   g_sO[], g_sH[], g_sL[], g_sC[];

//--- operacao e risco
ulong    g_ticket      = 0;
datetime g_lastEntry   = 0;
datetime g_pauseUntil  = 0;
long     g_dayId       = 0;
double   g_dayStartBal = 0.0;
double   g_peakEquity  = 0.0;
int      g_tradesToday = 0;
int      g_consecLoss  = 0;
int      g_totalTrades = 0;
int      g_totalWins   = 0;
double   g_totalNet    = 0.0;
bool     g_paused      = false;
double   g_entryR      = 0.0;   // distancia do SL na entrada (1 R)
double   g_lastZ       = 0.0;
string   g_status      = "INICIALIZANDO";
string   g_lotWhy      = "";
int      g_atrHandle   = INVALID_HANDLE;
ulong    g_lastPanelMs = 0;

//--- trava de instancia unica (o log de 09/12 mostrou o PULSE rodando 2x
//    no mesmo simbolo, dobrando a exposicao)
string   g_lock   = "";
long     g_lockId = 0;

//+------------------------------------------------------------------+
//| Inicializacao                                                    |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpImpulseCandles < 1 || InpImpulseCandles > 10)
     {
      Print("InpImpulseCandles deve ficar entre 1 e 10.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpLookbackS10 < 10 || InpLookbackS10 > 200)
     {
      Print("InpLookbackS10 deve ficar entre 10 e 200.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpRR <= 0.5 || InpRR > 10.0)
     {
      Print("InpRR deve ficar entre 0.5 e 10.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpRiskPercent <= 0.0 || InpRiskPercent > 10.0)
     {
      Print("InpRiskPercent deve ficar entre 0 e 10.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpMaxLot <= 0.0)
     {
      Print("InpMaxLot deve ser maior que zero.");
      return INIT_PARAMETERS_INCORRECT;
     }

   //--- trava de instancia unica por simbolo
   if(InpSingleInstance)
     {
      g_lock   = PFX + _Symbol + "_LOCK";
      g_lockId = (long)ChartID();
      double holder = GlobalVariableGet(g_lock);
      if(holder != 0.0 && (long)holder != g_lockId)
        {
         Print("S10 Burst: ja existe outra instancia deste EA em " + _Symbol +
               " (chart " + IntegerToString((long)holder) + "). Bloqueando duplicidade.");
         return INIT_FAILED;
        }
      GlobalVariableSet(g_lock, (double)g_lockId);
     }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints((ulong)InpSlippagePoints);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_atrHandle = iATR(_Symbol, PERIOD_M1, 14);
   if(g_atrHandle == INVALID_HANDLE)
     {
      Print("Falha ao criar o ATR do M1.");
      return INIT_FAILED;
     }

   g_dayStartBal = AccountInfoDouble(ACCOUNT_BALANCE);
   g_peakEquity  = AccountInfoDouble(ACCOUNT_EQUITY);
   g_ticket      = FindMine();

   BuildPanel();
   EventSetTimer(1);

   Print("S10 Burst | " + _Symbol + " | modo=" +
         (InpMode == S10_MOMENTUM ? "MOMENTUM" : "REVERSAO") +
         " | impulso=" + IntegerToString(InpImpulseCandles) + " velas");
   Print("SL >= spread x " + DoubleToString(InpMinSLSpreadMult, 1) +
         " | SL = ATR x " + DoubleToString(InpSLATRMult, 2) +
         " | RR = " + DoubleToString(InpRR, 2));
   g_status = "AGUARDANDO";
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Finalizacao                                                      |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(g_lock != "" && (long)GlobalVariableGet(g_lock) == g_lockId)
      GlobalVariableDel(g_lock);
   if(g_atrHandle != INVALID_HANDLE) IndicatorRelease(g_atrHandle);
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| Tick principal                                                   |
//+------------------------------------------------------------------+
void OnTick()
  {
   CheckDay();
   UpdatePeakEquity();
   BuildS10();

   if(g_ticket != 0 && !PositionSelectByTicket(g_ticket))
      RegisterClose();

   if(g_ticket != 0 && PositionSelectByTicket(g_ticket))
      ManageOpen();
   else
     {
      ulong tk = FindMine();
      if(tk != 0) g_ticket = tk;
      else        TryEnter();
     }

   ulong ms = GetTickCount64();
   if(InpShowPanel && ms - g_lastPanelMs >= 400)
     {
      UpdatePanel();
      g_lastPanelMs = ms;
     }
  }

void OnTimer()
  {
   UpdatePeakEquity();
   UpdatePanel();
  }

//+------------------------------------------------------------------+
//| Construcao dos candles de 10 segundos a partir do tick REAL      |
//+------------------------------------------------------------------+
void BuildS10()
  {
   MqlTick t;
   if(!SymbolInfoTick(_Symbol, t)) return;
   if(t.bid <= 0.0) return;

   double px = (t.ask > 0.0) ? (t.bid + t.ask) / 2.0 : t.bid;
   long   b  = (long)t.time / S10SEC;

   if(g_bucketId == 0)
     {
      g_bucketId = b;
      g_bOpen = g_bHigh = g_bLow = g_bClose = px;
      g_bTicks = 1;
      return;
     }

   if(b == g_bucketId)
     {
      if(px > g_bHigh) g_bHigh = px;
      if(px < g_bLow)  g_bLow  = px;
      g_bClose = px;
      g_bTicks++;
      return;
     }

   if(b < g_bucketId) return;   // tick atrasado

   PushS10(g_bOpen, g_bHigh, g_bLow, g_bClose);

   //--- buckets sem tick (fim de semana / sem liquidez): candle neutro
   long faltando = b - g_bucketId - 1;
   if(faltando > 0 && faltando < 60)
      for(long k = 0; k < faltando; k++)
         PushS10(g_bClose, g_bClose, g_bClose, g_bClose);

   g_bucketId = b;
   g_bOpen = g_bHigh = g_bLow = g_bClose = px;
   g_bTicks = 1;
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

   int maxKeep = InpLookbackS10 + 60;
   if(n + 1 > maxKeep)
     {
      int cut = n + 1 - maxKeep;
      ArrayRemove(g_sO, 0, cut);
      ArrayRemove(g_sH, 0, cut);
      ArrayRemove(g_sL, 0, cut);
      ArrayRemove(g_sC, 0, cut);
     }
  }

//+------------------------------------------------------------------+
//| Sinal: impulso alinhado nos candles de 10s                       |
//+------------------------------------------------------------------+
bool S10Signal(int &dir, string &why)
  {
   dir = 0;
   int n    = ArraySize(g_sC);
   int need = InpLookbackS10 + InpImpulseCandles + InpBreakBars + 2;
   if(n < need)
     {
      why = "AQUECENDO " + IntegerToString(n) + "/" + IntegerToString(need);
      return false;
     }

   int iniMedia = n - InpImpulseCandles - 1;
   int cnt      = InpLookbackS10;
   if(cnt > iniMedia) cnt = iniMedia;
   if(cnt < 5)
     {
      why = "BASE CURTA";
      return false;
     }

   double avg = 0.0;
   for(int i = iniMedia - cnt; i < iniMedia; i++)
      avg += MathAbs(g_sC[i] - g_sO[i]);
   avg /= cnt;
   if(avg <= 0.0)
     {
      why = "BASE INVALIDA";
      return false;
     }

   bool   allUp = true, allDn = true;
   double soma  = 0.0;
   for(int k = 1; k <= InpImpulseCandles; k++)
     {
      int    i    = n - k;
      double body = g_sC[i] - g_sO[i];
      if(body <= 0.0) allUp = false;
      if(body >= 0.0) allDn = false;
      if(MathAbs(body) < InpBodyMult * avg)
        {
         why = "CORPO FRACO " + DoubleToString(MathAbs(body), _Digits) +
               " < " + DoubleToString(InpBodyMult * avg, _Digits);
         return false;
        }
      soma += MathAbs(body);
     }

   if(!allUp && !allDn)
     {
      why = "IMPULSO DESALINHADO";
      return false;
     }

   double spr = Sprd();
   if(spr <= 0.0)
     {
      why = "SPREAD INVALIDO";
      return false;
     }
   if(soma < InpMinMoveSpreadMult * spr)
     {
      why = "RAJADA " + DoubleToString(soma, _Digits) +
            " < " + DoubleToString(InpMinMoveSpreadMult * spr, _Digits);
      return false;
     }

   if(InpBreakBars > 0)
     {
      int    i0 = n - InpImpulseCandles - InpBreakBars;
      double hi = -DBL_MAX, lo = DBL_MAX;
      for(int i = i0; i < n - InpImpulseCandles; i++)
        {
         if(g_sH[i] > hi) hi = g_sH[i];
         if(g_sL[i] < lo) lo = g_sL[i];
        }
      if(allUp && g_sC[n - 1] <= hi)
        {
         why = "SEM ROMPIMENTO";
         return false;
        }
      if(allDn && g_sC[n - 1] >= lo)
        {
         why = "SEM ROMPIMENTO";
         return false;
        }
     }

   dir = allUp ? 1 : -1;
   if(InpMode == S10_REVERSAL) dir = -dir;

   g_lastZ = (avg > 0.0) ? (soma / (double)InpImpulseCandles) / avg : 0.0;
   return true;
  }

//+------------------------------------------------------------------+
//| Entrada                                                          |
//+------------------------------------------------------------------+
void TryEnter()
  {
   g_status = "AGUARDANDO";
   if(g_paused)                                   { g_status = "PAUSADO"; return; }
   if(!CanTrade())                                { g_status = "SEM PERMISSAO"; return; }
   if(TimeCurrent() < g_pauseUntil)               { g_status = "PAUSA PERDAS"; return; }
   if(InpUseSession && !InSession())              { g_status = "FORA DA SESSAO"; return; }
   if(g_tradesToday >= InpMaxTradesPerDay)        { g_status = "MAX TRADES/DIA"; return; }
   if(DayLossHit())                               { g_status = "LIMITE DIARIO"; return; }
   if(TimeCurrent() - g_lastEntry < InpCooldownSeconds) { g_status = "COOLDOWN"; return; }

   double spr = Sprd();
   double pt  = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(spr <= 0.0 || pt <= 0.0)                    { g_status = "PRECO INVALIDO"; return; }
   if(InpMaxSpreadPoints > 0.0 && spr / pt > InpMaxSpreadPoints)
     { g_status = "SPREAD ALTO"; return; }

   int    dir = 0;
   string why = "";
   if(!S10Signal(dir, why))
     {
      g_status = "SEM SINAL: " + why;
      return;
     }

   double atr = ATR();
   if(atr <= 0.0)
     {
      g_status = "ATR INVALIDO";
      return;
     }

   //--- [LIVE-PARITY] o SL nunca nasce dentro do spread real
   double minD   = MinStopDist();
   double slDist = MathMax(MathMax(atr * InpSLATRMult, spr * InpMinSLSpreadMult), minD * 1.2);
   double tpDist = slDist * InpRR;
   if(slDist <= 0.0)
     {
      g_status = "DISTANCIA INVALIDA";
      return;
     }

   double lot = CalcLot(slDist);
   double lpl   = slDist * MoneyPerUnit(SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE), SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE));
                  // (valor por tick resolvido em MoneyPerUnit)
   double riskM = lot * lpl;   // dinheiro arriscado ate o SL, no lote que vai ser enviado
   if(lot <= 0.0)
     {
      g_status = (g_lotWhy == "") ? "LOTE INVALIDO" : g_lotWhy;
      return;
     }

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
   double tp = (dir > 0) ? NormalizePrice(ask + tpDist) : NormalizePrice(bid - tpDist);

   bool ok = (dir > 0) ? trade.Buy(lot, _Symbol, 0.0, sl, tp, "S10 Burst")
                       : trade.Sell(lot, _Symbol, 0.0, sl, tp, "S10 Burst");
   if(!ok)
     {
      Print("Entrada recusada: " + IntegerToString((int)trade.ResultRetcode()) +
            " (" + trade.ResultRetcodeDescription() + ")");
      g_status = "ENTRADA RECUSADA";
      return;
     }

   ulong tk = FindMine();
   if(tk == 0)
     {
      g_status = "POSICAO NAO ENCONTRADA";
      return;
     }

   g_ticket = tk;
   g_entryR = slDist;
   if(!EnsureProtection(tk, slDist, tpDist))
     {
      g_status = "FALHA DE PROTECAO";
      return;
     }

   g_lastEntry = TimeCurrent();
   g_tradesToday++;
   GlobalVariableSet(PFX + _Symbol + "_TRADES", (double)g_tradesToday);
   g_status = "EM POSICAO";
   Print("Entrada " + (dir > 0 ? "BUY" : "SELL") + " lote " + DoubleToString(lot, 2) +
         " | SL " + DoubleToString(sl, _Digits) +
         " | TP " + DoubleToString(tp, _Digits) +
         " | R " + DoubleToString(slDist, _Digits) +
         " | risco " + DoubleToString(riskM, 2) + " " + AccountInfoString(ACCOUNT_CURRENCY));
  }

//+------------------------------------------------------------------+
//| Garante SL/TP na posicao (o testador nao falha, o servidor falha)|
//+------------------------------------------------------------------+
bool EnsureProtection(const ulong tk, const double slDistIn, const double tpDistIn)
  {
   if(!PositionSelectByTicket(tk)) return false;

   double open  = PositionGetDouble(POSITION_PRICE_OPEN);
   bool   isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
   double tp    = PositionGetDouble(POSITION_TP);
   double sl    = PositionGetDouble(POSITION_SL);

   if(sl != 0.0 && tp != 0.0) return true;   // ja protegida

   for(int tent = 0; tent < 3; tent++)
     {
      if(tent > 0) Sleep(200);

      double sprNow   = Sprd();
      double needDist = MathMax(MinStopDist() * 1.2, sprNow * InpMinSLSpreadMult);
      if(slDistIn > needDist) needDist = slDistIn;

      sl = isBuy ? NormalizePrice(open - needDist) : NormalizePrice(open + needDist);
      if(tp == 0.0)
         tp = isBuy ? NormalizePrice(open + tpDistIn) : NormalizePrice(open - tpDistIn);

      if(trade.PositionModify(tk, sl, tp))
        {
         g_entryR = needDist;
         return true;
        }
      Print("SL/TP recusado (" + IntegerToString((int)trade.ResultRetcode()) + " " +
            trade.ResultRetcodeDescription() + ") - tentativa " + IntegerToString(tent + 1));
     }

   Print("SL/TP nao aceito apos 3 tentativas - fechando a posicao desprotegida.");
   if(!trade.PositionClose(tk))
      Print("ALERTA: nao consegui fechar a posicao desprotegida!");
   g_ticket = 0;
   return false;
  }

//+------------------------------------------------------------------+
//| Gestao da posicao aberta                                         |
//+------------------------------------------------------------------+
void ManageOpen()
  {
   if(g_ticket == 0) return;
   if(!PositionSelectByTicket(g_ticket)) return;

   //--- [TRAVA] perda diaria atingida: fecha o que esta aberto e para de operar no dia
   if(DayLossHit())
     {
      if(trade.PositionClose(g_ticket))
         Print("TRAVA DIARIA: limite de " + DoubleToString(InpDailyLossPercent, 2) +
               "% atingido. Posicao fechada a mercado.");
      else
         Print("TRAVA DIARIA: falha ao fechar a posicao -> " +
               IntegerToString((int)trade.ResultRetcode()) + " (" +
               trade.ResultRetcodeDescription() + ")");
      g_status = "TRAVA DIARIA: FECHANDO";
      return;
     }

   double sl = PositionGetDouble(POSITION_SL);
   if(sl == 0.0 && g_entryR > 0.0)
     {
      EnsureProtection(g_ticket, g_entryR, g_entryR * InpRR);
      return;
     }

   double R = g_entryR;
   if(R <= 0.0) return;

   bool   isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
   double open  = PositionGetDouble(POSITION_PRICE_OPEN);
   double tp    = PositionGetDouble(POSITION_TP);
   double cur   = isBuy ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double move  = isBuy ? (cur - open) : (open - cur);

   double newSL = sl;

   if(InpUseBreakEven && move >= InpBEStartR * R)
     {
      double be = isBuy ? open + 0.10 * R : open - 0.10 * R;
      newSL = (newSL == 0.0) ? be : (isBuy ? MathMax(newSL, be) : MathMin(newSL, be));
     }

   if(InpUseTrailing && move >= InpTrailStartR * R)
     {
      double tr = isBuy ? cur - InpTrailDistR * R : cur + InpTrailDistR * R;
      newSL = (newSL == 0.0) ? tr : (isBuy ? MathMax(newSL, tr) : MathMin(newSL, tr));
     }

   if(InpMaxHoldSeconds > 0)
     {
      datetime opened = (datetime)PositionGetInteger(POSITION_TIME);
      if(TimeCurrent() - opened >= InpMaxHoldSeconds)
        {
         double he = isBuy ? cur - 0.20 * R : cur + 0.20 * R;
         newSL = (newSL == 0.0) ? he : (isBuy ? MathMax(newSL, he) : MathMin(newSL, he));
        }
     }

   if(newSL == sl || newSL <= 0.0) return;

   double minD = MinStopDist();
   newSL = isBuy ? MathMin(newSL, cur - minD) : MathMax(newSL, cur + minD);
   newSL = NormalizePrice(newSL);

   double step = MathMax(0.10 * R, SymbolInfoDouble(_Symbol, SYMBOL_POINT));
   bool improves = (sl == 0.0) || (isBuy ? newSL > sl + step : newSL < sl - step);
   if(!improves) return;

   if(!trade.PositionModify(g_ticket, newSL, tp))
      Print("Falha no SL/TP da gestao: " + IntegerToString((int)trade.ResultRetcode()) +
            " (" + trade.ResultRetcodeDescription() + ")");
  }

//+------------------------------------------------------------------+
//| Fechamento: estatisticas e circuit breaker                       |
//+------------------------------------------------------------------+
void RegisterClose()
  {
   double net = 0.0;
   if(HistorySelectByPosition(g_ticket))
      for(int i = 0; i < HistoryDealsTotal(); i++)
        {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0) continue;
         net += HistoryDealGetDouble(d, DEAL_PROFIT) +
                HistoryDealGetDouble(d, DEAL_SWAP) +
                HistoryDealGetDouble(d, DEAL_COMMISSION);
        }

   g_totalTrades++;
   if(net > 0.0)
     {
      g_totalWins++;
      g_consecLoss = 0;
     }
   else
     {
      g_consecLoss++;
      if(InpMaxConsecLosses > 0 && g_consecLoss >= InpMaxConsecLosses)
        {
         g_pauseUntil = TimeCurrent() + (datetime)InpPauseAfterLossesMin * 60;
         g_consecLoss = 0;
         Print("CIRCUIT BREAKER: pausa ate " +
               TimeToString(g_pauseUntil, TIME_DATE | TIME_MINUTES));
        }
     }

   g_totalNet += net;
   g_ticket    = 0;
   g_entryR    = 0.0;
   g_status    = "AGUARDANDO";
   Print("Fechada " + (net > 0.0 ? "LUCRO " : "PERDA ") + DoubleToString(net, 2) +
         " | acumulado " + DoubleToString(g_totalNet, 2) +
         " em " + IntegerToString(g_totalTrades) + " ops");
  }

//+------------------------------------------------------------------+
//| Rotinas de apoio                                                 |
//+------------------------------------------------------------------+
ulong FindMine()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;
      return t;
     }
   return 0;
  }

double Sprd()
  {
   double a = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double b = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(a <= 0.0 || b <= 0.0) return 0.0;
   return a - b;
  }

double MinStopDist()
  {
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   long   a  = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long   b  = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   return (double)MathMax(a, b) * pt;
  }

double ATR()
  {
   double buf[];
   ArraySetAsSeries(buf, true);
   if(CopyBuffer(g_atrHandle, 0, 1, 1, buf) < 1) return 0.0;
   return buf[0];
  }

double NormalizePrice(const double price)
  {
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   int    dg = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   if(ts <= 0.0) return NormalizeDouble(price, dg);
   return NormalizeDouble(MathRound(price / ts) * ts, dg);
  }

double NormalizeLot(double lot)
  {
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) return 0.0;

   int dec = 0;
   double s = step;
   while(dec < 8 && MathAbs(s - MathRound(s)) > 1e-9) { s *= 10.0; dec++; }

   lot = MathFloor(lot / step + 1e-9) * step;
   if(lot > maxL) lot = maxL;
   if(lot < minL) return 0.0;
   return NormalizeDouble(lot, dec);
  }

//--- dinheiro da conta por 1.0 de variacao de preco, para 1 lote.
//    Nao confia so em SYMBOL_TRADE_TICK_VALUE: em XAUUSD.c ('cfd leverage')
//    o terminal devolve tick_value/tick_size = 0 e o EA ficaria sem calcular
//    risco nenhum - ou seja, nunca entraria. O probe de OrderCalcProfit mede
//    o valor real do simbolo na conta.
double MoneyPerUnit(const double tickVal, const double tickSize)
  {
   if(tickVal > 0.0 && tickSize > 0.0)
      return tickVal / tickSize;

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

double CalcLot(const double slDist)
  {
   if(InpFixedLot > 0.0)
      { double lf = NormalizeLot(MathMin(InpFixedLot, InpMaxLot));
        if(lf <= 0.0) { g_lotWhy = "LOTE FIXO ABAIXO DO MINIMO DO BROKER"; return 0.0; }
        g_lotWhy = ""; return lf; }

   double bal      = AccountInfoDouble(ACCOUNT_BALANCE);
   double tickVal  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(bal <= 0.0 || slDist <= 0.0)
     { g_lotWhy = "DADOS DE RISCO INVALIDOS"; return 0.0; }

   double mpu = MoneyPerUnit(tickVal, tickSize);
   if(mpu <= 0.0)
     { g_lotWhy = "SEM VALOR DE TICK PARA CALCULAR RISCO"; return 0.0; }
   double lossPerLot = slDist * mpu;
   if(lossPerLot <= 0.0)
     { g_lotWhy = "PERDA POR LOTE INVALIDA"; return 0.0; }

   //--- teto de dinheiro: o que se aceita perder NESTA entrada
   double riskMoney = bal * InpRiskPercent / 100.0;
   if(InpMaxRiskMoney > 0.0 && InpMaxRiskMoney < riskMoney) riskMoney = InpMaxRiskMoney;
   double lot = riskMoney / lossPerLot;
   if(lot > InpMaxLot) lot = InpMaxLot;
   lot = NormalizeLot(lot);
   if(lot <= 0.0)
     { g_lotWhy = "LOTE ABAIXO DO MINIMO DO BROKER"; return 0.0; }
   //--- [TRAVA] o lote final nunca arrisca mais que o teto permitido
   double realRisk = lot * lossPerLot;
   if(InpBlockLowMarginTrade && realRisk > riskMoney * 1.02)
     {
      g_lotWhy = "LOTE " + DoubleToString(lot, 2) + " ARRISCA " +
                 DoubleToString(realRisk, 2) + " > TETO " + DoubleToString(riskMoney, 2);
      Print("Entrada bloqueada: " + g_lotWhy);
      return 0.0;
     }
   g_lotWhy = "";
   return lot;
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

bool InSession()
  {
   if(!InpUseSession) return true;
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(InpSessionStartHour <= InpSessionEndHour)
      return (dt.hour >= InpSessionStartHour && dt.hour < InpSessionEndHour);
   return (dt.hour >= InpSessionStartHour || dt.hour < InpSessionEndHour);
  }

void CheckDay()
  {
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   long hoje = (long)dt.year * 10000 + (long)dt.mon * 100 + (long)dt.day;
   if(g_dayId == hoje) return;

   //--- contador do dia persistido: reload do EA nao reinicia o limite
   double gvDia = GlobalVariableGet(PFX + _Symbol + "_DIA");
   double gvCnt = GlobalVariableGet(PFX + _Symbol + "_TRADES");

   g_dayId       = hoje;
   g_dayStartBal = AccountInfoDouble(ACCOUNT_BALANCE);
   if((long)gvDia == hoje)
      g_tradesToday = (int)gvCnt;
   else
     {
      GlobalVariableSet(PFX + _Symbol + "_DIA", (double)hoje);
      GlobalVariableSet(PFX + _Symbol + "_TRADES", 0.0);
      g_tradesToday = 0;
     }
  }

bool DayLossHit()
  {
   if(InpDailyLossPercent <= 0.0 || g_dayStartBal <= 0.0) return false;
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   return (eq <= g_dayStartBal * (1.0 - InpDailyLossPercent / 100.0));
  }

void UpdatePeakEquity()
  {
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq > g_peakEquity) g_peakEquity = eq;
  }

//+------------------------------------------------------------------+
//| Painel                                                           |
//+------------------------------------------------------------------+
void MakeRect(const string nome, const int x, const int y, const int w, const int h,
              const color bg, const color br)
  {
   string o = PFX + nome;
   if(ObjectFind(0, o) < 0) ObjectCreate(0, o, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, o, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, o, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, o, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, o, OBJPROP_COLOR, br);
   ObjectSetInteger(0, o, OBJPROP_BACK, false);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, o, OBJPROP_HIDDEN, true);
  }

void MakeLabel(const string nome, const int x, const int y, const string txt,
               const color c, const int sz)
  {
   string o = PFX + nome;
   if(ObjectFind(0, o) < 0) ObjectCreate(0, o, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetString(0, o, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, o, OBJPROP_FONTSIZE, sz);
   ObjectSetInteger(0, o, OBJPROP_COLOR, c);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, o, OBJPROP_HIDDEN, true);
  }

void BuildPanel()
  {
   if(!InpShowPanel) return;
   int x = InpPanelX, y = InpPanelY, w = 330, rh = 17;
   int h = 34 + 9 * rh + 8;

   MakeRect("bg", x, y, w, h, C'12,16,26', C'0,170,190');
   MakeLabel("ttl", x + 8, y + 8, "S10 BURST - candles reais de 10s", clrAqua, 9);

   string caps[9] = {"Ativo", "Status", "S10 / spread / ATR", "Saldo | Equity",
                     "P/L flutuante", "Trades hoje", "Perdas seguidas",
                     "Winrate | acumulado", "Protecao"};
   for(int i = 0; i < 9; i++)
     {
      int ry = y + 28 + i * rh;
      MakeLabel("c" + IntegerToString(i), x + 8, ry, caps[i], C'140,150,170', 8);
      MakeLabel("v" + IntegerToString(i), x + 150, ry, "-", clrWhite, 8);
     }
  }

void SetVal(const int i, const string txt, const color c)
  {
   string o = PFX + "v" + IntegerToString(i);
   if(ObjectFind(0, o) < 0) return;
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, o, OBJPROP_COLOR, c);
  }

void UpdatePanel()
  {
   if(!InpShowPanel) return;
   if(ObjectFind(0, PFX + "bg") < 0) return;

   double bal  = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq   = AccountInfoDouble(ACCOUNT_EQUITY);
   double spr  = Sprd();
   double pt   = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double atr  = ATR();
   double flut = 0.0;
   if(g_ticket != 0 && PositionSelectByTicket(g_ticket))
      flut = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   double wr = (g_totalTrades > 0) ? 100.0 * g_totalWins / g_totalTrades : 0.0;

   SetVal(0, _Symbol + "  " + EnumToString((ENUM_TIMEFRAMES)_Period), clrWhite);
   SetVal(1, g_status, (g_ticket != 0) ? clrAqua : clrGold);
   SetVal(2, IntegerToString(ArraySize(g_sC)) + " velas | spr " +
          DoubleToString((pt > 0.0 ? spr / pt : 0.0), 0) + " pts | ATR " +
          DoubleToString(atr, _Digits), clrSilver);
   SetVal(3, DoubleToString(bal, 2) + " | " + DoubleToString(eq, 2), clrWhite);
   SetVal(4, DoubleToString(flut, 2), (flut >= 0.0 ? clrLime : clrTomato));
   SetVal(5, IntegerToString(g_tradesToday) + " / " + IntegerToString(InpMaxTradesPerDay), clrWhite);
   SetVal(6, IntegerToString(g_consecLoss) + " / " + IntegerToString(InpMaxConsecLosses) +
          " | " + (TimeCurrent() < g_pauseUntil ? TimeToString(g_pauseUntil, TIME_MINUTES) : "-"),
          (g_consecLoss > 0 ? clrOrange : clrWhite));
   SetVal(7, DoubleToString(wr, 1) + "% | " + DoubleToString(g_totalNet, 2),
          (g_totalNet >= 0.0 ? clrLime : clrTomato));
   SetVal(8, "SL>=spr x" + DoubleToString(InpMinSLSpreadMult, 1) +
          " | RR " + DoubleToString(InpRR, 2) +
          " | BE " + (InpUseBreakEven ? "ON" : "OFF") +
          " | Tr " + (InpUseTrailing ? "ON" : "OFF"), clrSilver);

   ChartRedraw();
  }
//+------------------------------------------------------------------+
