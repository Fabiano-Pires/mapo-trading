//+------------------------------------------------------------------+
//|                      MATRIOSHKA_ANALYZER_SCANNER_EA.mq5          |
//|   Scanner multi-fator + stop MA/swing/ATR + trailing em R        |
//|   + trava de risco real com fallback configuravel                |
//+------------------------------------------------------------------+
#property copyright "MetaTrader Assistant"
#property version   "3.10"
#property description "Scanner EMA/VWAP/estrutura/momentum/MA-stop, trailing em R e trava de risco real"

#include <Trade\Trade.mqh>

//--- o que fazer quando o risco do lote minimo estoura o limite
enum ENUM_RISK_FALLBACK
  {
   RISK_SKIP      = 0, // Bloquear entrada (seguro)
   RISK_FIT_STOP  = 1, // Encurtar o stop para caber no limite
   RISK_ALLOW_MIN = 2  // Aceitar o risco do lote minimo (arriscado)
  };

//--- identificacao / risco
input long               InpMagic           = 20251208;  // Magic number
input double             InpRiskPercent     = 0.10;      // Risco alvo por trade (% da equity)
input int                InpMaxPositions     = 1;        // Maximo de posicoes simultaneas
input double             InpMaxDailyLossPct  = 2.00;     // Perda diaria maxima (% equity, 0=off)
input double             InpMaxRiskTradePct  = 0.50;     // Risco REAL maximo por trade (% equity, 0=off)
input ENUM_RISK_FALLBACK InpRiskFallback     = RISK_SKIP;// Fallback quando o risco real estoura
input int                InpLogThrottleSec   = 60;       // Intervalo minimo entre logs de bloqueio (s)
input int                InpMaxSpreadPoints  = 0;        // Spread maximo em pontos (0=off)

//--- alvo / trailing
input bool               InpUseTakeProfit    = false;    // Usar Take Profit fixo
input double             InpTakeProfitR      = 2.00;     // TP em multiplos de R
input double             InpTrailStartR      = 1.00;     // Ativa o trailing a partir de X R
input double             InpTrailLockR       = 0.50;     // Lucro minimo travado (em R)
input double             InpTrailStepR       = 1.00;     // Passo do trailing (em R)

//--- stop
input bool               InpUseMaStop        = true;     // Usar MA como referencia de stop
input ENUM_MA_METHOD     InpStopMaMethod     = MODE_SMMA;// Metodo da MA de stop
input int                InpStopMaPeriod     = 12;       // Periodo da MA de stop
input double             InpStopMaGapAtr     = 0.10;     // Folga da MA de stop (x ATR)
input double             InpStopAtrMult      = 1.50;     // Multiplicador de ATR do stop base

//--- filtro multi-timeframe
input bool               InpUseMtfFilter     = false;    // Exigir vies dos TFs maiores
input ENUM_TIMEFRAMES    InpMtfTF1           = PERIOD_H1;// TF 1
input ENUM_TIMEFRAMES    InpMtfTF2           = PERIOD_H4;// TF 2
input int                InpMtfEma           = 50;       // Periodo da media dos TFs maiores

//--- scanner
input ENUM_TIMEFRAMES    InpSignalTF         = PERIOD_M15;// TF do sinal
input int                InpEmaFast          = 21;       // EMA rapida
input int                InpEmaSlow          = 50;       // EMA lenta
input int                InpAtrPeriod        = 14;       // Periodo do ATR
input int                InpVwapBars         = 240;      // Barras do VWAP rolante
input int                InpSwingLookback    = 2;        // Lookback dos swings
input int                InpScanSeconds      = 10;       // Intervalo do scanner (s)
input int                InpMinScore         = 40;       // Score minimo absoluto para entrar
input bool               InpShowPanel        = true;     // Mostrar painel no grafico

//--- objetos globais
CTrade   trade;
int      hEmaFast = INVALID_HANDLE;
int      hEmaSlow = INVALID_HANDLE;
int      hAtr     = INVALID_HANDLE;
int      hMaStop  = INVALID_HANDLE;

int      g_score      = 0;
int      g_dir        = 0;
double   g_atr        = 0.0;
double   g_maStop     = 0.0;
double   g_swingHigh  = 0.0;
double   g_swingLow   = 0.0;
double   g_vwap       = 0.0;

datetime g_lastEntryBar  = 0;
datetime g_lastBlockLog  = 0;
int      g_blockCount    = 0;
bool     g_warnedRisk    = false;

//+------------------------------------------------------------------+
//| Helpers de nome                                                  |
//+------------------------------------------------------------------+
string TfName(ENUM_TIMEFRAMES tf)
  {
   switch(tf)
     {
      case PERIOD_M1:  return("M1");
      case PERIOD_M5:  return("M5");
      case PERIOD_M15: return("M15");
      case PERIOD_M30: return("M30");
      case PERIOD_H1:  return("H1");
      case PERIOD_H4:  return("H4");
      case PERIOD_D1:  return("D1");
      case PERIOD_W1:  return("W1");
      case PERIOD_MN1: return("MN1");
     }
   return("TF" + IntegerToString((int)tf));
  }

string MaName(ENUM_MA_METHOD m)
  {
   switch(m)
     {
      case MODE_SMA:   return("SMA");
      case MODE_EMA:   return("EMA");
      case MODE_SMMA:  return("SMMA");
      case MODE_LWMA:  return("LWMA");
     }
   return("MA" + IntegerToString((int)m));
  }

string RiskModeName(ENUM_RISK_FALLBACK m)
  {
   switch(m)
     {
      case RISK_SKIP:      return("SKIP");
      case RISK_FIT_STOP:  return("FIT_STOP");
      case RISK_ALLOW_MIN: return("ALLOW_MIN");
     }
   return("?");
  }

//+------------------------------------------------------------------+
//| Propriedades do simbolo                                          |
//+------------------------------------------------------------------+
double TickValue()
  {
   double v = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(v <= 0.0) v = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_PROFIT);
   return(v);
  }

double TickSize()
  {
   double v = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(v <= 0.0) v = _Point;
   return(v);
  }

double NormalizePrice(double p)
  {
   double ts = TickSize();
   if(ts <= 0.0) return(NormalizeDouble(p, _Digits));
   return(NormalizeDouble(MathRound(p / ts) * ts, _Digits));
  }

//--- distancia minima aceitavel para SL/TP (stops level + spread)
double MinStopDistance()
  {
   long   lvl = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long   spr = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   double d   = (double)lvl * _Point + (double)spr * _Point;
   if(d < _Point) d = _Point;
   return(d + _Point);
  }

//--- quanto vale em dinheiro uma distancia de preco
double MoneyRisk(double priceDist, double volume)
  {
   double ts = TickSize(), tv = TickValue();
   if(ts <= 0.0 || tv <= 0.0 || volume <= 0.0) return(0.0);
   return(priceDist / ts * tv * volume);
  }

//--- quanto de distancia de preco corresponde a um valor em dinheiro
double MoneyToPrice(double money, double volume)
  {
   double ts = TickSize(), tv = TickValue();
   if(ts <= 0.0 || tv <= 0.0 || volume <= 0.0) return(0.0);
   return(money / (volume * tv / ts));
  }

//+------------------------------------------------------------------+
//| Lote para um risco alvo                                          |
//+------------------------------------------------------------------+
double LotsForRisk(double riskMoney, double slDist, bool &hitMin)
  {
   hitMin = false;
   double ts = TickSize(), tv = TickValue();
   if(ts <= 0.0 || tv <= 0.0 || slDist <= 0.0 || riskMoney <= 0.0) return(0.0);

   double lossPerLot = slDist / ts * tv;
   if(lossPerLot <= 0.0) return(0.0);

   double raw   = riskMoney / lossPerLot;
   double vmin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double vstep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(vstep <= 0.0) vstep = 0.01;
   if(vmax <= 0.0)  vmax  = 100.0;

   double lots = MathFloor(raw / vstep) * vstep;
   if(lots < vmin)
     {
      lots   = vmin;
      hitMin = true;
     }
   if(lots > vmax) lots = vmax;

   int digitsVol = (int)MathMax(0.0, MathRound(-MathLog10(vstep)));
   return(NormalizeDouble(lots, digitsVol));
  }

//+------------------------------------------------------------------+
//| VWAP rolante                                                     |
//+------------------------------------------------------------------+
double CalcVwap(const MqlRates &r[], int bars)
  {
   int n = MathMin(bars, ArraySize(r) - 1);
   if(n <= 0) return(0.0);
   double pv = 0.0, vv = 0.0;
   for(int i = 1; i <= n; i++)
     {
      double tp  = (r[i].high + r[i].low + r[i].close) / 3.0;
      double vol = (double)r[i].tick_volume;
      if(vol <= 0.0) vol = 1.0;
      pv += tp * vol;
      vv += vol;
     }
   if(vv <= 0.0) return(0.0);
   return(pv / vv);
  }

//+------------------------------------------------------------------+
//| Swings mais recentes                                             |
//+------------------------------------------------------------------+
void FindSwings(const MqlRates &r[], int look, int bars,
                double &swingHigh, double &swingLow)
  {
   swingHigh = 0.0;
   swingLow  = 0.0;

   if(look < 1) look = 1;
   int from = look + 1;
   int to   = MathMin(bars, ArraySize(r) - 2 - look);
   if(to < from) return;

   for(int i = from; i <= to; i++)
     {
      bool isHigh = true, isLow = true;
      for(int k = 1; k <= look; k++)
        {
         if(r[i].high <= r[i-k].high || r[i].high <= r[i+k].high) isHigh = false;
         if(r[i].low  >= r[i-k].low  || r[i].low  >= r[i+k].low ) isLow  = false;
         if(!isHigh && !isLow) break;
        }
      if(isHigh && swingHigh == 0.0) swingHigh = r[i].high;
      if(isLow  && swingLow  == 0.0) swingLow  = r[i].low;
      if(swingHigh > 0.0 && swingLow > 0.0) break;
     }
  }

//+------------------------------------------------------------------+
//| Vies de um timeframe maior                                       |
//+------------------------------------------------------------------+
int MtfBiasOne(ENUM_TIMEFRAMES tf)
  {
   int need = InpMtfEma + 2;
   double c[];
   if(CopyClose(_Symbol, tf, 0, need, c) < need) return(0);
   ArraySetAsSeries(c, true);

   double sum = 0.0;
   for(int i = 1; i <= InpMtfEma; i++) sum += c[i];
   double sma = sum / InpMtfEma;
   if(sma <= 0.0) return(0);

   if(c[1] > sma) return(1);
   if(c[1] < sma) return(-1);
   return(0);
  }

int MtfBias()
  {
   int b1 = MtfBiasOne(InpMtfTF1);
   int b2 = MtfBiasOne(InpMtfTF2);
   if(b1 == 0 && b2 == 0) return(0);
   return((int)MathRound((b1 + b2) / 2.0));
  }

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpEmaFast >= InpEmaSlow)
     {
      Print("INIT ERRO: InpEmaFast deve ser menor que InpEmaSlow");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpMinScore < 0 || InpMinScore > 100)
     {
      Print("INIT ERRO: InpMinScore deve estar entre 0 e 100");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpScanSeconds < 1)
     {
      Print("INIT ERRO: InpScanSeconds deve ser >= 1");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpTrailStepR <= 0.0 || InpTrailLockR < 0.0 || InpTrailStartR < 0.0)
     {
      Print("INIT ERRO: parametros de trailing invalidos");
      return(INIT_PARAMETERS_INCORRECT);
     }

   hEmaFast = iMA(_Symbol, InpSignalTF, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
   hEmaSlow = iMA(_Symbol, InpSignalTF, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);
   hAtr     = iATR(_Symbol, InpSignalTF, InpAtrPeriod);
   if(InpUseMaStop)
      hMaStop = iMA(_Symbol, InpSignalTF, InpStopMaPeriod, 0, InpStopMaMethod, PRICE_CLOSE);

   if(hEmaFast == INVALID_HANDLE || hEmaSlow == INVALID_HANDLE ||
      hAtr == INVALID_HANDLE || (InpUseMaStop && hMaStop == INVALID_HANDLE))
     {
      PrintFormat("INIT ERRO: falha ao criar handles de indicador (erro %d)", GetLastError());
      return(INIT_FAILED);
     }

   trade.SetExpertMagicNumber((ulong)InpMagic);
   trade.SetDeviationInPoints(10);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetAsyncMode(false);

   EventSetTimer(InpScanSeconds);

   PrintFormat("INIT OK | %s %s | MAstop=%s(%s,%d) | score min=%d | trail=%.2fR trava %.2fR passo %.2fR | risco alvo %.2f%% max real %.2f%% | fallback=%s",
               _Symbol, TfName(InpSignalTF),
               (InpUseMaStop ? "on" : "off"), MaName(InpStopMaMethod), InpStopMaPeriod,
               InpMinScore, InpTrailStartR, InpTrailLockR, InpTrailStepR,
               InpRiskPercent, InpMaxRiskTradePct, RiskModeName(InpRiskFallback));

   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| OnDeinit                                                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();

   if(hEmaFast != INVALID_HANDLE) { IndicatorRelease(hEmaFast); hEmaFast = INVALID_HANDLE; }
   if(hEmaSlow != INVALID_HANDLE) { IndicatorRelease(hEmaSlow); hEmaSlow = INVALID_HANDLE; }
   if(hAtr     != INVALID_HANDLE) { IndicatorRelease(hAtr);     hAtr     = INVALID_HANDLE; }
   if(hMaStop  != INVALID_HANDLE) { IndicatorRelease(hMaStop);  hMaStop  = INVALID_HANDLE; }

   Comment("");
  }

//+------------------------------------------------------------------+
//| OnTick                                                           |
//+------------------------------------------------------------------+
void OnTick()
  {
   ManageTrailing();
  }

//+------------------------------------------------------------------+
//| OnTimer                                                          |
//+------------------------------------------------------------------+
void OnTimer()
  {
   Scan();
   DrawPanel();
   TryEntry();
  }

//+------------------------------------------------------------------+
//| Scanner                                                          |
//+------------------------------------------------------------------+
void Scan()
  {
   g_score = 0;
   g_dir   = 0;

   int need = MathMax(InpVwapBars + 10, InpEmaSlow + 20);
   MqlRates r[];
   int copied = CopyRates(_Symbol, InpSignalTF, 0, need, r);
   if(copied < InpEmaSlow + 20)
     {
      static datetime lastWarn = 0;
      if(TimeCurrent() - lastWarn > 60)
        {
         lastWarn = TimeCurrent();
         PrintFormat("SCAN aguardando historico (%d/%d barras)", copied, need);
        }
      return;
     }
   ArraySetAsSeries(r, true);

   double emaF[], emaS[], atr[], maStop[];
   ArraySetAsSeries(emaF, true);
   ArraySetAsSeries(emaS, true);
   ArraySetAsSeries(atr, true);
   ArraySetAsSeries(maStop, true);

   if(CopyBuffer(hEmaFast, 0, 0, 3, emaF) < 3) return;
   if(CopyBuffer(hEmaSlow, 0, 0, 3, emaS) < 3) return;
   if(CopyBuffer(hAtr,     0, 0, 3, atr)  < 3) return;

   g_atr = atr[1];
   if(g_atr <= 0.0) return;

   double close1 = r[1].close;
   g_vwap        = CalcVwap(r, InpVwapBars);
   FindSwings(r, InpSwingLookback, MathMin(60, copied - 3), g_swingHigh, g_swingLow);

   int score = 0;

   //--- 1) tendencia EMA
   if(emaF[1] > emaS[1])      score += 30;
   else if(emaF[1] < emaS[1]) score -= 30;

   //--- 2) preco vs VWAP
   if(g_vwap > 0.0)
     {
      if(close1 > g_vwap) score += 20;
      else                score -= 20;
     }

   //--- 3) estrutura
   if(g_swingHigh > 0.0 && close1 > g_swingHigh)      score += 25;
   else if(g_swingLow > 0.0 && close1 < g_swingLow)   score -= 25;
   else if(g_swingHigh > 0.0 && g_swingLow > 0.0)
     {
      double mid = (g_swingHigh + g_swingLow) / 2.0;
      score += (close1 > mid ? 10 : -10);
     }

   //--- 4) momentum da barra fechada
   double body = r[1].close - r[1].open;
   if(MathAbs(body) > 0.25 * g_atr)
      score += (body > 0.0 ? 15 : -15);

   //--- 5) MA de stop
   g_maStop = 0.0;
   if(InpUseMaStop && CopyBuffer(hMaStop, 0, 1, 1, maStop) == 1)
      g_maStop = maStop[0];
   if(g_maStop > 0.0)
      score += (close1 > g_maStop ? 10 : -10);

   //--- 6) multi-timeframe
   int bias = 0;
   if(InpUseMtfFilter)
     {
      bias = MtfBias();
      if(bias != 0) score += 15 * bias;
     }

   if(score >  100) score =  100;
   if(score < -100) score = -100;

   g_score = score;

   if(MathAbs(score) >= InpMinScore)
     {
      int dir = (score > 0 ? 1 : -1);
      if(InpUseMtfFilter && bias != 0 && dir != bias) return; // nao opera contra os TFs maiores
      g_dir = dir;
     }
  }

//+------------------------------------------------------------------+
//| Posicoes do EA                                                   |
//+------------------------------------------------------------------+
int CountMyPositions()
  {
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(!PositionSelectByTicket(t)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((long)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      n++;
     }
   return(n);
  }

//+------------------------------------------------------------------+
//| Trava de perda diaria                                            |
//+------------------------------------------------------------------+
bool DailyGuardOk()
  {
   if(InpMaxDailyLossPct <= 0.0) return(true);

   static datetime dayBegin  = 0;
   static double   dayEquity = 0.0;

   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   datetime db = StringToTime(StringFormat("%04d.%02d.%02d 00:00:00", dt.year, dt.mon, dt.day));

   if(db != dayBegin)
     {
      dayBegin  = db;
      dayEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      return(true);
     }
   if(dayEquity <= 0.0)
     {
      dayEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      return(true);
     }

   double eq      = AccountInfoDouble(ACCOUNT_EQUITY);
   double lossPct = (dayEquity - eq) / dayEquity * 100.0;

   if(lossPct >= InpMaxDailyLossPct)
     {
      static datetime lastMsg = 0;
      if(TimeCurrent() - lastMsg > 300)
        {
         lastMsg = TimeCurrent();
         PrintFormat("TRAVA DIARIA: perda %.2f%% >= %.2f%% — sem novas entradas hoje",
                     lossPct, InpMaxDailyLossPct);
        }
      return(false);
     }
   return(true);
  }

//+------------------------------------------------------------------+
//| Log de bloqueio (com throttle)                                   |
//+------------------------------------------------------------------+
void BlockLog(double eq, double lots, double slDist, double realRisk)
  {
   g_blockCount++;

   datetime now = TimeCurrent();
   if(InpLogThrottleSec > 0 && g_lastBlockLog > 0 &&
      (long)(now - g_lastBlockLog) < InpLogThrottleSec)
      return;
   g_lastBlockLog = now;

   PrintFormat("BLOQUEADO: risco real %.2f USD = %.2f%% da equity (max %.2f%%) | lote %.2f | stop %.0f pontos | bloqueios: %d",
               realRisk, (eq > 0.0 ? realRisk / eq * 100.0 : 0.0), InpMaxRiskTradePct,
               lots, slDist / _Point, g_blockCount);

   if(!g_warnedRisk)
     {
      g_warnedRisk = true;
      double capMoney = eq * InpMaxRiskTradePct / 100.0;
      double capDist  = MoneyToPrice(capMoney, lots);
      PrintFormat("DIAGNOSTICO: equity %.2f, lote %.2f, stop %.0f pts = %.2f USD. "
                  "Para caber em %.2f%% (%.2f USD) o stop teria que ser %.0f pts. "
                  "Saidas: (1) aumentar InpMaxRiskTradePct; (2) simbolo com menor valor por ponto (EURUSD/XAUUSD); "
                  "(3) aumentar o deposito do teste; (4) RISK_FIT_STOP (stop curto).",
                  eq, lots, slDist / _Point, realRisk,
                  InpMaxRiskTradePct, capMoney, capDist / _Point);
     }
  }

void RiskWarningOnce(double eq, double lots, double slDist, double realRisk)
  {
   if(g_warnedRisk) return;
   g_warnedRisk = true;
   PrintFormat("AVISO: operando acima do limite — risco real %.2f USD = %.2f%% da equity (limite %.2f%%) | lote %.2f | stop %.0f pts",
               realRisk, (eq > 0.0 ? realRisk / eq * 100.0 : 0.0), InpMaxRiskTradePct,
               lots, slDist / _Point);
  }

//+------------------------------------------------------------------+
//| Entrada                                                          |
//+------------------------------------------------------------------+
void TryEntry()
  {
   if(g_dir == 0) return;

   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))           return;
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))   return;

   long tradeMode = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(tradeMode != SYMBOL_TRADE_MODE_FULL) return;

   if(CountMyPositions() >= InpMaxPositions) return;

   //--- uma entrada por barra de sinal
   datetime curBar = iTime(_Symbol, InpSignalTF, 0);
   if(curBar > 0 && g_lastEntryBar == curBar) return;

   if(!DailyGuardOk()) return;

   long spread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(InpMaxSpreadPoints > 0 && spread > InpMaxSpreadPoints) return;

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0) return;

   double price = (g_dir > 0 ? ask : bid);
   double atr   = g_atr;
   if(atr <= 0.0) return;

   //--- stop: base = ATR, apertado pela MA e pelo swing
   double base = (g_dir > 0 ? price - atr * InpStopAtrMult
                            : price + atr * InpStopAtrMult);

   if(InpUseMaStop && g_maStop > 0.0)
     {
      if(g_dir > 0) base = MathMin(base, g_maStop);
      else          base = MathMax(base, g_maStop);
     }
   if(g_dir > 0 && g_swingLow  > 0.0) base = MathMin(base, g_swingLow);
   if(g_dir < 0 && g_swingHigh > 0.0) base = MathMax(base, g_swingHigh);

   double gap     = atr * InpStopMaGapAtr;
   double slPrice = (g_dir > 0 ? base - gap : base + gap);
   slPrice = NormalizePrice(slPrice);

   double slDist  = MathAbs(price - slPrice);
   double minDist = MinStopDistance();
   if(slDist < minDist)
     {
      slDist  = minDist;
      slPrice = NormalizePrice(g_dir > 0 ? price - slDist : price + slDist);
     }
   if(slDist <= 0.0) return;

   //--- risco
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq <= 0.0) return;

   double riskMoney = eq * InpRiskPercent / 100.0;
   double capMoney  = (InpMaxRiskTradePct > 0.0 ? eq * InpMaxRiskTradePct / 100.0 : 0.0);

   bool   hitMin = false;
   double lots   = LotsForRisk(riskMoney, slDist, hitMin);
   if(lots <= 0.0) return;

   double realRisk = MoneyRisk(slDist, lots);

   if(capMoney > 0.0 && realRisk > capMoney)
     {
      if(InpRiskFallback == RISK_FIT_STOP)
        {
         double maxDist = MoneyToPrice(capMoney, lots);
         if(maxDist > 0.0 && maxDist < slDist && maxDist >= minDist)
           {
            slDist  = maxDist;
            slPrice = NormalizePrice(g_dir > 0 ? price - slDist : price + slDist);
            realRisk = MoneyRisk(slDist, lots);
           }
        }

      if(realRisk > capMoney && InpRiskFallback != RISK_ALLOW_MIN)
        {
         BlockLog(eq, lots, slDist, realRisk);
         return;
        }

      if(InpRiskFallback == RISK_ALLOW_MIN)
         RiskWarningOnce(eq, lots, slDist, realRisk);
     }

   //--- margem
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double marginNeed = 0.0;
   ENUM_ORDER_TYPE ot = (g_dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
   if(OrderCalcMargin(ot, _Symbol, lots, price, marginNeed))
     {
      if(marginNeed > freeMargin)
        {
         PrintFormat("SEM MARGEM: precisa %.2f, livre %.2f", marginNeed, freeMargin);
         return;
        }
     }

   //--- take profit opcional (em R)
   double tpPrice = 0.0;
   if(InpUseTakeProfit && InpTakeProfitR > 0.0)
     {
      double tpDist = slDist * InpTakeProfitR;
      tpPrice = NormalizePrice(g_dir > 0 ? price + tpDist : price - tpDist);
     }

   double rMoney = MoneyRisk(atr * InpStopAtrMult, lots);

   string comment = StringFormat("MATRI v3.10 sc%d", g_score);

   bool ok;
   if(g_dir > 0) ok = trade.Buy(lots, _Symbol, 0.0, slPrice, tpPrice, comment);
   else          ok = trade.Sell(lots, _Symbol, 0.0, slPrice, tpPrice, comment);

   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
     {
      PrintFormat("Ordem rejeitada: retcode=%u (%s) | lote %.2f | SL %s",
                  rc, trade.ResultComment(), lots, DoubleToString(slPrice, _Digits));
      return;
     }

   g_lastEntryBar = curBar;

   PrintFormat("Entrada %s %.2f lote | SL %s | risco %.2f USD | 1R~%.2f USD | score %d | spread %d pts | %s",
               (g_dir > 0 ? "BUY" : "SELL"), lots, DoubleToString(slPrice, _Digits),
               realRisk, rMoney, g_score, (int)spread,
               (hitMin ? "LOTE MINIMO" : "lote por risco"));
  }

//+------------------------------------------------------------------+
//| Trailing em multiplos de R                                       |
//+------------------------------------------------------------------+
double CalcLockMoneyR(double profit, double rMoney)
  {
   if(rMoney <= 0.0) return(-1.0);
   if(profit < InpTrailStartR * rMoney) return(-1.0);

   double lock = profit - InpTrailStepR * rMoney;
   lock = MathMax(lock, InpTrailLockR * rMoney);
   return(MathMax(0.0, lock));
  }

void ManageTrailing()
  {
   double ts = TickSize(), tv = TickValue();
   if(ts <= 0.0 || tv <= 0.0) return;

   double atr = g_atr;
   if(atr <= 0.0) return;

   double minDist = MinStopDistance();
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid <= 0.0 || ask <= 0.0) return;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(!PositionSelectByTicket(t)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((long)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      long   type  = PositionGetInteger(POSITION_TYPE);
      double open  = PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL = PositionGetDouble(POSITION_SL);
      double curTP = PositionGetDouble(POSITION_TP);
      double vol   = PositionGetDouble(POSITION_VOLUME);
      double prof  = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if(vol <= 0.0) continue;

      double rMoney = MoneyRisk(atr * InpStopAtrMult, vol);
      double lock   = CalcLockMoneyR(prof, rMoney);
      if(lock < 0.0) continue;

      double lockDist = MoneyToPrice(lock, vol);
      if(lockDist <= 0.0) continue;

      double newSL;
      if(type == POSITION_TYPE_BUY) newSL = open + lockDist;
      else                          newSL = open - lockDist;
      newSL = NormalizePrice(newSL);

      //--- respeita stops level
      if(type == POSITION_TYPE_BUY)
        {
         if(bid - newSL < minDist) continue;
        }
      else
        {
         if(newSL - ask < minDist) continue;
        }

      //--- so modifica se melhorar a protecao
      bool better = (curSL == 0.0);
      if(curSL > 0.0)
        {
         if(type == POSITION_TYPE_BUY) better = (newSL > curSL + ts * 0.5);
         else                          better = (newSL < curSL - ts * 0.5);
        }
      if(!better) continue;

      if(!trade.PositionModify(t, newSL, curTP))
        {
         static datetime lastModMsg = 0;
         if(TimeCurrent() - lastModMsg > 60)
           {
            lastModMsg = TimeCurrent();
            PrintFormat("PositionModify falhou: %u (%s)", trade.ResultRetcode(), trade.ResultComment());
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| Painel                                                           |
//+------------------------------------------------------------------+
void DrawPanel()
  {
   if(!InpShowPanel) return;

   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);

   string dirTxt = (g_dir > 0 ? "COMPRA" : (g_dir < 0 ? "VENDA" : "NEUTRO"));
   string mtfTxt = (InpUseMtfFilter ? "on" : "off");

   string txt = StringFormat(
                   "MATRIOSHKA SCANNER v3.10\n"
                   "%s  %s\n"
                   "Score: %d (min %d) -> %s\n"
                   "EMA %d/%d | VWAP %.5f | MAstop %.5f\n"
                   "ATR: %.5f | Spread: %d pts\n"
                   "Equity: %.2f | Balance: %.2f\n"
                   "Posicoes: %d/%d\n"
                   "Risco alvo %.2f%% | max real %.2f%% (%s)\n"
                   "MTF: %s | Bloqueios: %d",
                   _Symbol, TfName(InpSignalTF),
                   g_score, InpMinScore, dirTxt,
                   InpEmaFast, InpEmaSlow, g_vwap, g_maStop,
                   g_atr, (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD),
                   eq, bal,
                   CountMyPositions(), InpMaxPositions,
                   InpRiskPercent, InpMaxRiskTradePct, RiskModeName(InpRiskFallback),
                   mtfTxt, g_blockCount);

   Comment(txt);
  }
//+------------------------------------------------------------------+
