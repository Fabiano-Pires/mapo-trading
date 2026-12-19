//+------------------------------------------------------------------+
//|                               MATRIOSHKA_ANALYZER_SCANNER_EA.mq5 |
//|  Scanner multi-fator + filtro Matrioshka (TFs maiores) +         |
//|  stop no AI_MA + trailing em escada de lucro em USD              |
//+------------------------------------------------------------------+
#property copyright "MetaTrader Assistant"
#property link      "https://www.mql5.com"
#property version   "1.00"
#property description "Scanner: EMA + VWAP + estrutura + momentum + AI_MA + vies multi-TF"

#include <Trade\Trade.mqh>

//--- identificacao
input group "=== Identificacao"
input long            InpMagic            = 20261208;   // Magic number
input double          InpRiskPercent      = 0.50;       // Risco por trade (% da banca)
input int             InpMaxPositions     = 1;          // Max. posicoes simultaneas
input double          InpMaxDailyLossPct  = 2.00;       // Trava de perda diaria (% equity) - 0 desliga

//--- alvo e trailing em USD
input group "=== Alvo e trailing (lucro em USD)"
input bool            InpUseTakeProfit    = false;      // TP fixo? (false = deixa rolar)
input double          InpTargetMoney      = 5.00;       // Alvo em USD
input double          InpTrailStartMoney  = 4.50;       // Ativa trailing (USD de lucro)
input double          InpTrailStepMoney   = 1.00;       // Distancia inicial (USD)
input double          InpLadderStartMoney = 5.50;       // Inicio da escada
input double          InpLadderStepMoney  = 0.75;       // Passo da escada (USD)
input double          InpLadderLift1      = 0.15;       // Quanto o SL sobe por ciclo
input int             InpLadderCycles1    = 4;          // Ciclos com lift1
input double          InpLadderLift2      = 0.25;       // Lift do 5o ciclo em diante

//--- stop pelo AI_MA
input group "=== Stop pelo AI_MA"
input bool            InpUseAlMaStop      = true;       // Usar AI_MA como stop
input string          InpAlMaPath         = "AI_MA"; // em MQL5\Indicators, sem .ex5
input int             InpAlMaType         = 12;         // 0 SMA 1 EMA 2 WMA 3 VWMA 4 RMA 5 DEMA 6 TEMA 7 ZLEMA 8 HMA 9 ALMA 10 LSMA 11 SWMA 12 SMMA 13 DONCHIAN
input int             InpAlMaLength       = 12;         // MA Period
input double          InpAlMaOffset       = 0.85;       // Offset (ALMA)
input int             InpAlMaSigma        = 6;          // Sigma (ALMA/LSMA)
input double          InpAlMaGapAtr       = 0.10;       // Folga do stop em ATR

//--- filtro Matrioshka (vies dos TFs maiores)
input group "=== Filtro Matrioshka (TFs maiores)"
input bool            InpUseMtfFilter     = true;       // So entra a favor dos TFs maiores
input ENUM_TIMEFRAMES InpMtfTF1           = PERIOD_H1;  // Camada macro 1
input ENUM_TIMEFRAMES InpMtfTF2           = PERIOD_H4;  // Camada macro 2
input int             InpMtfEma           = 50;         // EMA de referencia dos TFs maiores

//--- scanner
input group "=== Scanner"
input ENUM_TIMEFRAMES InpSignalTF         = PERIOD_M15; // Timeframe do sinal
input int             InpEmaFast          = 21;
input int             InpEmaSlow          = 50;
input int             InpAtrPeriod        = 14;
input int             InpVwapBars         = 240;        // Barras do VWAP rolante
input int             InpSwingLookback    = 2;          // Barras de cada lado do swing
input int             InpScanSeconds      = 10;         // Intervalo da auto-avaliacao
input int             InpMinScore         = 55;         // |score| minimo p/ entrar
input double          InpStopAtrMult      = 1.50;       // Stop base = preco -/+ ATR * mult
input bool            InpShowPanel        = true;

//--- estado
CTrade   trade;
int      hEmaFast = INVALID_HANDLE;
int      hEmaSlow = INVALID_HANDLE;
int      hAtr     = INVALID_HANDLE;
int      hAlMa    = INVALID_HANDLE;
int      hMtf1    = INVALID_HANDLE;
int      hMtf2    = INVALID_HANDLE;

datetime g_lastSignalBar = 0;
int      g_score   = 0;
int      g_dir     = 0;
int      g_mtfBias = 0;
string   g_reason  = "";
double   g_atr = 0, g_vwap = 0, g_emaF = 0, g_emaS = 0;
double   g_swingHigh = 0, g_swingLow = 0;
double   g_alMa = 0;

//+------------------------------------------------------------------+
int OnInit()
  {
   hEmaFast = iMA(_Symbol, InpSignalTF, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
   hEmaSlow = iMA(_Symbol, InpSignalTF, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);
   hAtr     = iATR(_Symbol, InpSignalTF, InpAtrPeriod);

   if(hEmaFast == INVALID_HANDLE || hEmaSlow == INVALID_HANDLE || hAtr == INVALID_HANDLE)
     {
      Print("Falha ao criar handles de indicadores base");
      return(INIT_FAILED);
     }

   if(InpUseAlMaStop)
     {
      hAlMa = iCustom(_Symbol, InpSignalTF, InpAlMaPath,
                      InpAlMaType, InpAlMaLength, InpAlMaOffset, InpAlMaSigma);
      if(hAlMa == INVALID_HANDLE)
        {
         PrintFormat("iCustom falhou em '%s' (erro %d). Confira a pasta, o nome e se o AI_MA compilou.",
                     InpAlMaPath, GetLastError());
         return(INIT_FAILED);
        }
     }

   if(InpUseMtfFilter)
     {
      hMtf1 = iMA(_Symbol, InpMtfTF1, InpMtfEma, 0, MODE_EMA, PRICE_CLOSE);
      hMtf2 = iMA(_Symbol, InpMtfTF2, InpMtfEma, 0, MODE_EMA, PRICE_CLOSE);
      if(hMtf1 == INVALID_HANDLE || hMtf2 == INVALID_HANDLE)
        {
         Print("Falha ao criar handles do filtro multi-TF");
         return(INIT_FAILED);
        }
     }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(20);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetAsyncMode(false);

   EventSetTimer(InpScanSeconds > 0 ? InpScanSeconds : 10);

   Scan();
   if(InpShowPanel)
      DrawPanel();

   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(hEmaFast != INVALID_HANDLE) IndicatorRelease(hEmaFast);
   if(hEmaSlow != INVALID_HANDLE) IndicatorRelease(hEmaSlow);
   if(hAtr     != INVALID_HANDLE) IndicatorRelease(hAtr);
   if(hAlMa    != INVALID_HANDLE) IndicatorRelease(hAlMa);
   if(hMtf1    != INVALID_HANDLE) IndicatorRelease(hMtf1);
   if(hMtf2    != INVALID_HANDLE) IndicatorRelease(hMtf2);
   Comment("");
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   ManageTrailing();
   TryEntry();
  }

//+------------------------------------------------------------------+
void OnTimer()
  {
   Scan();
   if(InpShowPanel)
      DrawPanel();
  }

//+------------------------------------------------------------------+ SCANNER
void Scan()
  {
   g_score = 0; g_dir = 0; g_reason = ""; g_alMa = 0.0;

   double emaF[], emaS[], atr[];
   if(CopyBuffer(hEmaFast, 0, 0, 3, emaF) < 3 ||
      CopyBuffer(hEmaSlow, 0, 0, 3, emaS) < 3 ||
      CopyBuffer(hAtr,     0, 0, 3, atr)  < 3)
     {
      g_reason = "sem dados de indicador";
      return;
     }

   ArraySetAsSeries(emaF, true);
   ArraySetAsSeries(emaS, true);
   ArraySetAsSeries(atr,  true);

   g_emaF = emaF[1];
   g_emaS = emaS[1];
   g_atr  = atr[1];

   if(g_atr <= 0.0)
     {
      g_reason = "ATR invalido";
      return;
     }

   g_vwap  = CalcVwap(InpVwapBars);
   g_mtfBias = MtfBias();

   double close1 = iClose(_Symbol, InpSignalTF, 1);
   double open1  = iOpen(_Symbol, InpSignalTF, 1);
   if(close1 <= 0.0 || open1 <= 0.0)
     {
      g_reason = "sem preco de fechamento";
      return;
     }

   int    score = 0;
   string why   = "";

   if(g_emaF > g_emaS)      { score += 30; why += "EMA21>EMA50 "; }
   else if(g_emaF < g_emaS) { score -= 30; why += "EMA21<EMA50 "; }

   if(g_vwap > 0.0)
     {
      if(close1 > g_vwap) { score += 20; why += "acima VWAP "; }
      else                { score -= 20; why += "abaixo VWAP "; }
     }

   if(FindSwings(InpSwingLookback, g_swingHigh, g_swingLow))
     {
      if(g_swingHigh > 0.0 && close1 > g_swingHigh)       { score += 25; why += "rompeu swingH "; }
      else if(g_swingLow > 0.0 && close1 < g_swingLow)    { score -= 25; why += "rompeu swingL "; }
      else if(close1 > (g_swingHigh + g_swingLow) * 0.5)  { score += 10; why += "metade alta "; }
      else                                                 { score -= 10; why += "metade baixa "; }
     }

   if(close1 - open1 > 0.25 * g_atr) { score += 15; why += "corpo comprador "; }
   if(open1 - close1 > 0.25 * g_atr) { score -= 15; why += "corpo vendedor "; }

   if(InpUseAlMaStop && ReadAlMa(g_alMa))
     {
      if(close1 > g_alMa) { score += 10; why += "acima AI_MA "; }
      else                { score -= 10; why += "abaixo AI_MA "; }
     }

   if(InpUseMtfFilter)
     {
      if(g_mtfBias > 0)      { score += 15; why += "MTF alta "; }
      else if(g_mtfBias < 0) { score -= 15; why += "MTF baixa "; }
     }

   g_score  = score;
   g_reason = why;

   if(g_score >=  InpMinScore) g_dir =  1;
   if(g_score <= -InpMinScore) g_dir = -1;
  }

//+------------------------------------------------------------------+ VWAP
double CalcVwap(int bars)
  {
   if(bars < 10)
      return(0.0);

   MqlRates r[];
   int n = CopyRates(_Symbol, InpSignalTF, 0, bars, r);
   if(n <= 0)
      return(0.0);

   double pv = 0.0, vol = 0.0;
   for(int i = 0; i < n; i++)
     {
      double typical = (r[i].high + r[i].low + r[i].close) / 3.0;
      double v = (double)r[i].tick_volume;
      if(v <= 0.0)
         v = 1.0;
      pv  += typical * v;
      vol += v;
     }
   return(vol > 0.0 ? pv / vol : 0.0);
  }

//+------------------------------------------------------------------+ swings
bool FindSwings(int lookback, double &swingHigh, double &swingLow)
  {
   swingHigh = 0.0;
   swingLow  = 0.0;

   if(lookback < 1)
      lookback = 1;

   MqlRates r[];
   int n = CopyRates(_Symbol, InpSignalTF, 0, 60, r);
   if(n < lookback * 2 + 5)
      return(false);

   bool foundH = false, foundL = false;

   for(int i = n - 1 - lookback; i >= lookback; i--)
     {
      bool isH = true, isL = true;
      for(int k = 1; k <= lookback; k++)
        {
         if(r[i].high <= r[i - k].high || r[i].high <= r[i + k].high) isH = false;
         if(r[i].low  >= r[i - k].low  || r[i].low  >= r[i + k].low ) isL = false;
        }
      if(isH && !foundH) { swingHigh = r[i].high; foundH = true; }
      if(isL && !foundL) { swingLow  = r[i].low;  foundL = true; }
      if(foundH && foundL)
         break;
     }
   return(foundH || foundL);
  }

//+------------------------------------------------------------------+ AI_MA
bool ReadAlMa(double &value)
  {
   value = 0.0;
   if(hAlMa == INVALID_HANDLE)
      return(false);
   if(BarsCalculated(hAlMa) < InpAlMaLength + 3)
      return(false);

   double buf[];
   if(CopyBuffer(hAlMa, 0, 0, 3, buf) < 3)
      return(false);

   ArraySetAsSeries(buf, true);

   double v = buf[1];
   if(!MathIsValidNumber(v) || v <= 0.0 || v == EMPTY_VALUE)
      return(false);

   value = v;
   return(true);
  }

//+------------------------------------------------------------------+ vies multi-TF
int MtfBias()
  {
   if(!InpUseMtfFilter || hMtf1 == INVALID_HANDLE || hMtf2 == INVALID_HANDLE)
      return(0);

   double e1[], e2[];
   if(CopyBuffer(hMtf1, 0, 0, 2, e1) < 2)
      return(0);
   if(CopyBuffer(hMtf2, 0, 0, 2, e2) < 2)
      return(0);

   ArraySetAsSeries(e1, true);
   ArraySetAsSeries(e2, true);

   double c1 = iClose(_Symbol, InpMtfTF1, 1);
   double c2 = iClose(_Symbol, InpMtfTF2, 1);
   if(c1 <= 0.0 || c2 <= 0.0)
      return(0);

   int b1 = (c1 > e1[1] ? 1 : (c1 < e1[1] ? -1 : 0));
   int b2 = (c2 > e2[1] ? 1 : (c2 < e2[1] ? -1 : 0));

   if(b1 == b2 && b1 != 0)
      return(b1);

   return(0);
  }

//+------------------------------------------------------------------+ trava diaria
bool DailyGuardOk()
  {
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   datetime today = StringToTime(StringFormat("%04d.%02d.%02d", t.year, t.mon, t.day));

   static datetime storedDay      = 0;
   static double   dayStartEquity = 0.0;

   if(storedDay != today)
     {
      storedDay      = today;
      dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
     }

   if(InpMaxDailyLossPct <= 0.0)
      return(true);

   double loss = dayStartEquity - AccountInfoDouble(ACCOUNT_EQUITY);
   if(loss >= dayStartEquity * InpMaxDailyLossPct / 100.0)
      return(false);

   return(true);
  }

//+------------------------------------------------------------------+ ENTRADA
void TryEntry()
  {
   if(g_dir == 0)
      return;
   if(CountMyPositions() >= InpMaxPositions)
      return;
   if(!DailyGuardOk())
      return;
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      return;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      return;
   if((ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_DISABLED)
      return;
   if(InpUseMtfFilter && g_mtfBias != 0 && g_mtfBias != g_dir)
      return;

   datetime curBar = iTime(_Symbol, InpSignalTF, 0);
   if(curBar == g_lastSignalBar)
      return;

   MqlTick t;
   if(!SymbolInfoTick(_Symbol, t))
      return;

   double price = (g_dir > 0 ? t.ask : t.bid);
   if(price <= 0.0)
      return;

   double alMa     = 0.0;
   bool   haveAlMa = (InpUseAlMaStop ? ReadAlMa(alMa) : false);

   double slPrice = 0.0, slDist = 0.0;

   if(g_dir > 0)
     {
      double base = price - g_atr * InpStopAtrMult;
      if(haveAlMa)       base = MathMin(base, alMa);
      if(g_swingLow > 0) base = MathMin(base, g_swingLow);
      slPrice = NormalizePrice(base - g_atr * InpAlMaGapAtr);
      slDist  = price - slPrice;
     }
   else
     {
      double base = price + g_atr * InpStopAtrMult;
      if(haveAlMa)        base = MathMax(base, alMa);
      if(g_swingHigh > 0) base = MathMax(base, g_swingHigh);
      slPrice = NormalizePrice(base + g_atr * InpAlMaGapAtr);
      slDist  = slPrice - price;
     }

   if(slPrice <= 0.0 || slDist <= _Point)
     {
      PrintFormat("Stop invalido (alMa=%.5f sl=%.5f) - ordem descartada", alMa, slPrice);
      return;
     }

   int stops = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   if(stops > 0 && slDist < stops * _Point)
     {
      PrintFormat("Stop curto: %.1f pts < stops level %d", slDist / _Point, stops);
      return;
     }

   double lots = LotsForRisk(slDist);
   if(lots <= 0.0)
     {
      Print("Volume invalido - sem entrada");
      return;
     }

   double slMoney = MoneyRisk(slDist, lots);
   double tp = 0.0;

   if(InpUseTakeProfit)
     {
      double tpDist = MoneyToPrice(InpTargetMoney, lots);
      if(tpDist > 0.0)
         tp = (g_dir > 0 ? NormalizePrice(price + tpDist)
                         : NormalizePrice(price - tpDist));
     }

   bool ok = (g_dir > 0)
             ? trade.Buy(lots,  _Symbol, 0.0, slPrice, tp, "MatrioshkaEA")
             : trade.Sell(lots, _Symbol, 0.0, slPrice, tp, "MatrioshkaEA");

   uint ret = trade.ResultRetcode();
   if(!ok || (ret != TRADE_RETCODE_DONE && ret != TRADE_RETCODE_PLACED))
     {
      PrintFormat("Falha na ordem: ret=%u %s", ret, trade.ResultComment());
      return;
     }

   g_lastSignalBar = curBar;
   PrintFormat("Entrada %s %.2f lote | SL %.5f | risco %.2f USD | score %d | %s",
               (g_dir > 0 ? "BUY" : "SELL"), lots, slPrice, slMoney, g_score, g_reason);
  }

//+------------------------------------------------------------------+ TRAILING
void ManageTrailing()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !PositionSelectByTicket(ticket))
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((long)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      double profit = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if(profit < InpTrailStartMoney)
         continue;

      double lock = CalcLockMoney(profit);
      if(lock < 0.0)
         continue;

      double vol   = PositionGetDouble(POSITION_VOLUME);
      double open  = PositionGetDouble(POSITION_PRICE_OPEN);
      double curSl = PositionGetDouble(POSITION_SL);
      double curTp = PositionGetDouble(POSITION_TP);
      long   type  = PositionGetInteger(POSITION_TYPE);
      if(vol <= 0.0 || open <= 0.0)
         continue;

      double dist = MoneyToPrice(lock, vol);
      if(dist < 0.0)
         continue;

      int stops = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);

      if(type == POSITION_TYPE_BUY)
        {
         double newSl = NormalizePrice(open + dist);
         double bid   = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         if(stops > 0 && (bid - newSl) < stops * _Point)
            continue;
         if(newSl <= curSl + _Point / 2.0)
            continue;
         if(!trade.PositionModify(ticket, newSl, curTp))
            PrintFormat("Modify falhou #%I64u ret=%u %s", ticket,
                        trade.ResultRetcode(), trade.ResultComment());
        }
      else if(type == POSITION_TYPE_SELL)
        {
         double newSl = NormalizePrice(open - dist);
         double ask   = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         if(stops > 0 && (newSl - ask) < stops * _Point)
            continue;
         if(curSl > 0.0 && newSl >= curSl - _Point / 2.0)
            continue;
         if(!trade.PositionModify(ticket, newSl, curTp))
            PrintFormat("Modify falhou #%I64u ret=%u %s", ticket,
                        trade.ResultRetcode(), trade.ResultComment());
        }
     }
  }

//+------------------------------------------------------------------+ ESCADA
double CalcLockMoney(double profit)
  {
   if(profit < InpTrailStartMoney)
      return(-1.0);

   if(profit < InpLadderStartMoney)
      return(MathMax(0.0, profit - InpTrailStepMoney));

   double blocks = MathFloor((profit - InpLadderStartMoney) / InpLadderStepMoney);
   double lift;

   if(blocks < (double)InpLadderCycles1)
      lift = blocks * InpLadderLift1;
   else
      lift = (double)InpLadderCycles1 * InpLadderLift1
           + (blocks - (double)InpLadderCycles1) * InpLadderLift2;

   double base = InpLadderStartMoney - InpTrailStepMoney;
   return(MathMax(0.0, base + lift));
  }

//+------------------------------------------------------------------+ HELPERS
double TickValue()
  {
   return(SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE));
  }

double TickSize()
  {
   double v = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   return(v > 0.0 ? v : _Point);
  }

double NormalizePrice(double p)
  {
   int d = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   return(NormalizeDouble(p, d));
  }

double MoneyToPrice(double money, double volume)
  {
   if(volume <= 0.0)
      return(-1.0);
   double tv = TickValue(), ts = TickSize();
   if(tv <= 0.0 || ts <= 0.0)
      return(-1.0);
   return(money / (volume * tv / ts));
  }

double MoneyRisk(double priceDist, double volume)
  {
   double tv = TickValue(), ts = TickSize();
   if(tv <= 0.0 || ts <= 0.0)
      return(0.0);
   return(priceDist / ts * tv * volume);
  }

double LotsForRisk(double slDistPrice)
  {
   double tv = TickValue(), ts = TickSize();
   if(tv <= 0.0 || ts <= 0.0 || slDistPrice <= 0.0)
      return(0.0);

   double lossPerLot = slDistPrice / ts * tv;
   if(lossPerLot <= 0.0)
      return(0.0);

   double moneyRisk = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiskPercent / 100.0;
   double lots      = moneyRisk / lossPerLot;

   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double vstp = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(vstp <= 0.0)
      vstp = 0.01;

   lots = MathFloor(lots / vstp) * vstp;
   lots = MathMax(vmin, MathMin(vmax, lots));
   return(NormalizeDouble(lots, 2));
  }

int CountMyPositions()
  {
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !PositionSelectByTicket(ticket))
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((long)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;
      c++;
     }
   return(c);
  }

//+------------------------------------------------------------------+ PAINEL
void DrawPanel()
  {
   string dirTxt = (g_dir > 0 ? "COMPRA" : (g_dir < 0 ? "VENDA" : "neutro"));
   string mtfTxt = (g_mtfBias > 0 ? "alta" : (g_mtfBias < 0 ? "baixa" : "neutro"));

   string txt = StringFormat(
                   "SCANNER %s %s   score %d  ->  %s\n"
                   "motivo: %s\n"
                   "MTF: %s | AI_MA %.5f | VWAP %.5f\n"
                   "EMA%d %.5f | EMA%d %.5f | ATR %.5f\n"
                   "swingH %.5f | swingL %.5f\n"
                   "posicoes %d | equity %.2f | trava diaria: %s",
                   _Symbol, EnumToString(InpSignalTF), g_score, dirTxt, g_reason,
                   mtfTxt, g_alMa, g_vwap,
                   InpEmaFast, g_emaF, InpEmaSlow, g_emaS, g_atr,
                   g_swingHigh, g_swingLow,
                   CountMyPositions(), AccountInfoDouble(ACCOUNT_EQUITY),
                   (DailyGuardOk() ? "liberada" : "BLOQUEADA"));
   Comment(txt);
  }
//+------------------------------------------------------------------+
