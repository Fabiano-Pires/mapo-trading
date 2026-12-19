//+------------------------------------------------------------------+
//|                                  19DEZ26_0008_S10_XAU_EA_HFT.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                          S10_XAU_EA_V2.mq5       |
//|  HFT 10s - Rajada (S10_VISOR) + 3MA Micro + RadarX MTF + Spread  |
//|  Modos: MARKET / LIMIT / STOP / STOP LIMIT                       |
//|  SL: ALMA / UT Bot / Fixo   TP: US$ / % / Pontos                 |
//+------------------------------------------------------------------+
#property copyright "MetaTreidar - S10_XAU_EA_V2"
#property version   "2.00"
#property description "HFT 10s: rajada + 3MA + RadarX + spread. MARKET/LIMIT/STOP/STOPLIMIT. Painel editavel."

#include <Trade\Trade.mqh>

#define OBJ_PREFIX "S10EA2_"

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input group "========== OPERACAO =========="
input double InpVolume          = 0.01;      // Volume padrao (lotes)
input ulong  InpMagic           = 20261219;  // Magic number
input int    InpSlippage        = 20;        // Desvio maximo (pontos)
input bool   InpAutoStart       = true;      // Iniciar em modo automatico
input bool   InpOneTradePerBar  = true;      // Uma entrada por rajada
input int    InpCooldownSec     = 5;         // Intervalo minimo entre entradas (s)
input int    InpMaxSpreadPoints = 100;       // Spread maximo em pontos

input group "========== S10 (RAJADA 10s) =========="
input int    InpImpulseCandles   = 2;        // Candles alinhados = rajada
input double InpBodyMult         = 1.8;      // Corpo minimo (x media)
input int    InpBreakBars        = 6;        // Romper range de N candles
input double InpMinMoveSpreadMult= 8.0;      // Rajada minima = spread x este valor
input int    InpMinTicksJanela   = 3;        // Minimo de ticks na janela de 10s

input group "========== RADARX (CONFLUENCIA MTF) =========="
input bool   InpUsarRadarX      = true;      // Exigir confluencia do RadarX
input string InpRadarPrefix     = "RADARX_"; // Prefixo das variaveis globais

input group "========== 3 MA MICRO 10s =========="
input bool   InpUsar3MA         = true;      // Exigir alinhamento das 3 MAs
input int    InpMA1_Periodo     = 9;         // MA1 (rapida)
input int    InpMA2_Periodo     = 21;        // MA2 (media)
input int    InpMA3_Periodo     = 50;        // MA3 (lenta)

input group "========== STOP LOSS / TAKE PROFIT =========="
input bool   InpUseUtTrailAsSL  = true;      // Usar trailing do UT Bot como SL
input int    InpSLPoints        = 500;       // SL fixo em pontos (fallback)
input int    InpTPPoints        = 0;         // TP em pontos (se nao usar US$ ou %)
input bool   InpUseAlmaSL       = true;      // Usar ALMA Stop como SL (prioritario)
input double InpAlmaSlBufPts    = 5.0;       // Folga do ALMA Stop em pontos

input group "========== TRAILING STOP =========="
input bool   InpUseTrailing     = true;      // Usar trailing stop
input int    InpTrailStart      = 300;       // Inicia apos X pontos de lucro
input int    InpTrailDist       = 200;       // Distancia do trailing (pontos)
input int    InpTrailStep       = 50;        // Passo minimo para mover (pontos)

input group "========== BREAKEVEN =========="
input bool   InpUseBreakEven    = true;      // Usar breakeven
input int    InpBETrigger       = 200;       // Lucro para acionar (pontos)
input int    InpBEOffset        = 20;        // Offset acima do preco de entrada

input group "========== LIMITES DIARIOS =========="
input double InpDailyLossPct    = 3.5;       // Perda maxima do dia (%)
input double InpDailyProfitPct  = 5.0;       // Meta de lucro do dia (%)
input bool   InpCloseAtLimit    = true;      // Fechar tudo ao bater o limite

input group "========== PAINEL =========="
input bool   InpShowPanel       = true;
input int    InpPanelX          = 12;
input int    InpPanelY          = 22;

//+------------------------------------------------------------------+
//| Estado                                                           |
//+------------------------------------------------------------------+
CTrade   trade;
bool     gAuto = false;
bool     gPaused = false;
bool     gStopped = false;
datetime gLastTrade = 0;
datetime gLastPanel = 0;
int      gDayKey = -1;
double   gDayStartEquity = 0.0;
double   gPeakEquity = 0.0;
double   gSpreadPts = 0.0;
string   gPosTxt = "-";
string   gSigTxt = "-";

bool gUseTrailing = true;

enum ENUM_ORDER_MODE { ORD_MARKET, ORD_LIMIT, ORD_STOP, ORD_STOP_LIMIT };
enum ENUM_SL_MODE    { SL_ALMA, SL_UT, SL_MANUAL };
enum ENUM_TP_MODE    { TP_USD, TP_PCT, TP_POINTS };

ENUM_ORDER_MODE gOrderMode = ORD_MARKET;
ENUM_SL_MODE    gSlMode    = SL_ALMA;
ENUM_TP_MODE    gTpMode    = TP_USD;

double gPanelLote       = 0.01;
double gPanelPrice      = 0.0;
double gPanelTPValue    = 5.0;
int    gPanelSLPoints   = 500;
int    gPanelTrailStart = 300;
int    gPanelTrailDist  = 200;
int    gPanelTrailStep  = 50;

//--- RadarX cache
double gRadarSinal = 0.0, gRadarAlvoOk = 0.0, gRadarTfAlvo = 0.0, gRadarPontos = 0.0;
double gRadarAlmaStop = 0.0, gRadarAlmaCanal = 0.0;
double gAlmaNativaStop = 0.0;

//--- Rajada / 3MA
struct S10Bar { long bucket; double o,h,l,c; int ticks; };
S10Bar g_s10[];
bool   g_s10Burst = false;
int    g_s10Dir   = 0;
int    g_s10Ticks = 0;

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
double Pt() { return SymbolInfoDouble(_Symbol, SYMBOL_POINT); }
int    Dg() { return (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS); }

double AlignPrice(const double price)
{
   double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0.0) return NormalizeDouble(price, Dg());
   return NormalizeDouble(MathRound(price / tick) * tick, Dg());
}

double NormalizeVolume(const double volume)
{
   double vmin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double vstep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(vstep <= 0.0) return 0.0;
   double v = MathFloor(volume / vstep + 1e-8) * vstep;
   if(v < vmin) v = vmin;
   if(v > vmax) v = vmax;
   int digits = 2;
   if(vstep >= 1.0) digits = 0;
   else if(vstep >= 0.1) digits = 1;
   else if(vstep >= 0.01) digits = 2;
   else digits = 3;
   return NormalizeDouble(v, digits);
}

int DayKey(const datetime t)
{
   MqlDateTime d; TimeToStruct(t, d);
   return d.year * 10000 + d.mon * 100 + d.day;
}

bool TradingAllowed(string &err)
{
   err = "";
   if(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) == 0) { err = "AutoTrading desligado"; return false; }
   if(MQLInfoInteger(MQL_TRADE_ALLOWED) == 0) { err = "trading nao permitido"; return false; }
   if(AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) == 0) { err = "conta sem permissao"; return false; }
   if(AccountInfoInteger(ACCOUNT_TRADE_EXPERT) == 0) { err = "conta sem EA"; return false; }
   return true;
}

double CurrentSpreadPoints()
{
   return (SymbolInfoDouble(_Symbol, SYMBOL_ASK) -
           SymbolInfoDouble(_Symbol, SYMBOL_BID)) / Pt();
}

//+------------------------------------------------------------------+
//| ALMA nativo                                                      |
//+------------------------------------------------------------------+
double AlvoAlma(const double &src[], int length, double offset, int sigma, int index)
{
   double m = MathFloor(offset * (double)(length - 1));
   double s = (double)length / (double)sigma;
   double norm = 0.0, sum = 0.0;
   for(int i = 0; i < length; i++)
   {
      int idx = index + i;
      if(idx >= ArraySize(src)) break;
      double w = MathExp(-1.0 * MathPow((double)i - m, 2.0) / (2.0 * MathPow(s, 2.0)));
      norm += w; sum += src[idx] * w;
   }
   return (norm > 0.0) ? (sum / norm) : EMPTY_VALUE;
}

double LerAlmaAtual(int length, double offset, int sigma)
{
   double closeBuf[];
   ArraySetAsSeries(closeBuf, true);
   int copied = CopyClose(_Symbol, _Period, 0, length + 2, closeBuf);
   if(copied < length + 1) return 0.0;
   double v = AlvoAlma(closeBuf, length, offset, sigma, 1);
   if(v == EMPTY_VALUE || v <= 0.0) return 0.0;
   return v;
}

//+------------------------------------------------------------------+
//| RadarX                                                           |
//+------------------------------------------------------------------+
void UpdateRadarX()
{
   if(!InpUsarRadarX) return;
   if(!GlobalVariableCheck(InpRadarPrefix + "SINAL")) return;
   gRadarSinal   = GlobalVariableGet(InpRadarPrefix + "SINAL");
   gRadarTfAlvo  = GlobalVariableGet(InpRadarPrefix + "TF_ALVO");
   gRadarPontos  = GlobalVariableGet(InpRadarPrefix + "PONTOS");
   gRadarAlvoOk  = GlobalVariableGet(InpRadarPrefix + "ALVO_OK");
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

double GetAlmaStop()
{
   if(gRadarAlmaStop > 0.0) return gRadarAlmaStop;
   if(gAlmaNativaStop > 0.0) return gAlmaNativaStop;
   return 0.0;
}

//+------------------------------------------------------------------+
//| S10 Rajada 10s (motor do S10_VISOR)                              |
//+------------------------------------------------------------------+
bool CalcularRajada10s()
{
   g_s10Burst = false; g_s10Dir = 0; g_s10Ticks = 0;
   ArrayResize(g_s10, 0);

   datetime fim = TimeCurrent();
   datetime ini = fim - (datetime)(InpBreakBars + InpImpulseCandles + 20) * 10;

   MqlTick t[];
   int tot = CopyTicksRange(_Symbol, t, COPY_TICKS_INFO,
                            (ulong)ini * 1000, ((ulong)fim + 40) * 1000);
   if(tot <= 0) return false;
   if(tot > 200000) tot = 200000;

   bool asc = (t[0].time <= t[tot - 1].time);
   for(int k = 0; k < tot; k++)
   {
      int i = asc ? k : (tot - 1 - k);
      double pr = t[i].bid;
      if(pr <= 0.0) continue;
      long b = (long)(t[i].time / 10);
      int n = ArraySize(g_s10);
      if(n == 0 || g_s10[n-1].bucket != b)
      {
         ArrayResize(g_s10, n+1);
         g_s10[n].bucket = b; g_s10[n].o = pr; g_s10[n].h = pr;
         g_s10[n].l = pr; g_s10[n].c = pr; g_s10[n].ticks = 1;
      }
      else
      {
         if(pr > g_s10[n-1].h) g_s10[n-1].h = pr;
         if(pr < g_s10[n-1].l) g_s10[n-1].l = pr;
         g_s10[n-1].c = pr; g_s10[n-1].ticks++;
      }
   }

   int n = ArraySize(g_s10);
   if(n < InpImpulseCandles + InpBreakBars + 3) return false;

   //--- media de corpo
   double soma = 0.0;
   for(int i = 0; i < n; i++) soma += MathAbs(g_s10[i].c - g_s10[i].o);
   double meanBody = soma / n;
   if(meanBody <= 0.0) return false;

   double spread = SymbolInfoDouble(_Symbol, SYMBOL_ASK) -
                   SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(spread <= 0.0) spread = _Point;
   double minMove = spread * InpMinMoveSpreadMult;

   //--- ultimo candle (rajada)
   int i = n - 1;
   bool up = true, dn = true;
   double somaMove = 0.0;
   for(int k = 0; k < InpImpulseCandles; k++)
   {
      int j = i - k;
      if(j < 0) { up = false; dn = false; break; }
      double corpo = g_s10[j].c - g_s10[j].o;
      if(corpo <= 0.0 || MathAbs(corpo) < meanBody * InpBodyMult) up = false;
      if(corpo >= 0.0 || MathAbs(corpo) < meanBody * InpBodyMult) dn = false;
      somaMove += MathAbs(corpo);
   }
   if(!up && !dn) return false;
   if(somaMove < minMove) return false;

   double hi = g_s10[i - InpImpulseCandles].h;
   double lo = g_s10[i - InpImpulseCandles].l;
   for(int k = InpImpulseCandles + 1; k <= InpBreakBars; k++)
   {
      int j = i - k;
      if(j < 0) break;
      hi = MathMax(hi, g_s10[j].h);
      lo = MathMin(lo, g_s10[j].l);
   }
   if(up && g_s10[i].c < hi) return false;
   if(dn && g_s10[i].c > lo) return false;

   //--- valida ticks da janela
   int ticksJanela = 0;
   for(int k = 0; k < InpImpulseCandles; k++) ticksJanela += g_s10[i-k].ticks;
   if(ticksJanela < InpMinTicksJanela) return false;

   g_s10Ticks = ticksJanela;
   g_s10Burst = true;
   g_s10Dir   = up ? 1 : -1;
   return true;
}

//+------------------------------------------------------------------+
//| 3 MA Micro 10s                                                   |
//+------------------------------------------------------------------+
bool Alinhamento3MA(const int dir)
{
   if(!InpUsar3MA) return true;
   int n = ArraySize(g_s10);
   if(n < InpMA3_Periodo + 2) return false;

   double c[];
   ArrayResize(c, n);
   for(int i = 0; i < n; i++) c[i] = g_s10[i].c;

   // EMA rapida/media/lenta
   double m1[], m2[], m3[];
   ArrayResize(m1, n); ArrayResize(m2, n); ArrayResize(m3, n);
   double a1 = 2.0/(InpMA1_Periodo+1.0);
   double a2 = 2.0/(InpMA2_Periodo+1.0);
   double a3 = 2.0/(InpMA3_Periodo+1.0);
   for(int i = 0; i < n; i++)
   {
      m1[i] = (i==0) ? c[i] : c[i]*a1 + m1[i-1]*(1.0-a1);
      m2[i] = (i==0) ? c[i] : c[i]*a2 + m2[i-1]*(1.0-a2);
      m3[i] = (i==0) ? c[i] : c[i]*a3 + m3[i-1]*(1.0-a3);
   }
   int k = n - 1;
   if(dir > 0) return (m1[k] > m2[k] && m2[k] > m3[k]);
   if(dir < 0) return (m1[k] < m2[k] && m2[k] < m3[k]);
   return false;
}

//+------------------------------------------------------------------+
//| Posicao do EA                                                    |
//+------------------------------------------------------------------+
bool CurrentPosition(int &dir, ulong &ticket)
{
   dir = 0; ticket = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      dir = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      ticket = t; return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Sinais                                                           |
//+------------------------------------------------------------------+
bool GetSignals(int &dir, string &why)
{
   dir = 0; why = "";
   if(!CalcularRajada10s()) { why = "sem rajada 10s"; return true; }
   if(g_s10Dir == 0) { why = "rajada indefinida"; return true; }
   if(!Alinhamento3MA(g_s10Dir)) { why = "3MA desalinhadas"; return true; }
   if(!RadarXOk(g_s10Dir)) { why = "RadarX vetou"; return true; }
   dir = g_s10Dir;
   return true;
}

//+------------------------------------------------------------------+
//| TP em pontos                                                     |
//+------------------------------------------------------------------+
double CalcTPPoints(const int dir, const double vol)
{
   double pontos = 0.0;
   if(gTpMode == TP_USD)
   {
      double pt = Pt();
      double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double pv = (ts > 0.0) ? (tv / ts) * pt : 0.0;
      if(pv > 0.0 && vol > 0.0) pontos = gPanelTPValue / (pv * vol);
   }
   else if(gTpMode == TP_PCT)
   {
      double eq = AccountInfoDouble(ACCOUNT_EQUITY);
      double alvoUSD = eq * (gPanelTPValue / 100.0);
      double pt = Pt();
      double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double pv = (ts > 0.0) ? (tv / ts) * pt : 0.0;
      if(pv > 0.0 && vol > 0.0) pontos = alvoUSD / (pv * vol);
   }
   else pontos = gPanelTPValue;
   if(pontos < 0.0) pontos = 0.0;
   return pontos;
}

//+------------------------------------------------------------------+
//| Stops                                                            |
//+------------------------------------------------------------------+
void CalcStops(const int dir, const double vol, double &sl, double &tp)
{
   sl = 0.0; tp = 0.0;
   double point = Pt();
   double entry = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                            : SymbolInfoDouble(_Symbol, SYMBOL_BID);

   if(gSlMode == SL_ALMA && InpUseAlmaSL)
   {
      double a = GetAlmaStop();
      if(a > 0.0)
      {
         if(dir > 0 && a < entry) sl = a - InpAlmaSlBufPts * point;
         if(dir < 0 && a > entry) sl = a + InpAlmaSlBufPts * point;
      }
   }
   if(sl == 0.0 && gSlMode == SL_MANUAL && gPanelSLPoints > 0)
      sl = (dir > 0) ? entry - gPanelSLPoints * point : entry + gPanelSLPoints * point;
   if(sl == 0.0 && InpSLPoints > 0)
      sl = (dir > 0) ? entry - InpSLPoints * point : entry + InpSLPoints * point;

   double tpPts = CalcTPPoints(dir, vol);
   if(tpPts > 0.0)
      tp = (dir > 0) ? entry + tpPts * point : entry - tpPts * point;

   double minD = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * point;
   if(dir > 0)
   {
      if(sl > 0.0 && (entry - sl) < minD) sl = entry - minD;
      if(tp > 0.0 && (tp - entry) < minD) tp = entry + minD;
   }
   else
   {
      if(sl > 0.0 && (sl - entry) < minD) sl = entry + minD;
      if(tp > 0.0 && (entry - tp) < minD) tp = entry - minD;
   }
   if(sl > 0.0) sl = AlignPrice(sl);
   if(tp > 0.0) tp = AlignPrice(tp);
}

//+------------------------------------------------------------------+
//| Enviar STOP LIMIT via OrderSend nativo                           |
//+------------------------------------------------------------------+
bool EnviarStopLimit(const int dir, const double vol, const double price,
                     const double sl, const double tp, const string cmt)
{
   MqlTradeRequest req; MqlTradeResult res;
   ZeroMemory(req); ZeroMemory(res);
   req.action       = TRADE_ACTION_PENDING;
   req.symbol       = _Symbol;
   req.volume       = vol;
   req.type         = (dir > 0) ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT;
   req.price        = price;
   req.stoplimit    = price;
   req.sl           = sl;
   req.tp           = tp;
   req.deviation    = (ulong)InpSlippage;
   req.magic        = InpMagic;
   req.comment      = cmt;
   req.type_time    = ORDER_TIME_GTC;
   req.type_filling = ORDER_FILLING_RETURN;
   if(!OrderSend(req, res))
   {
      Print("OrderSend STOP LIMIT falhou. retcode=", res.retcode, " / ", res.comment);
      return false;
   }
   return (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED);
}

//+------------------------------------------------------------------+
//| Entrada                                                          |
//+------------------------------------------------------------------+
bool ExecuteEntry(const int dir, const bool manual)
{
   string err;
   if(!TradingAllowed(err)) { Print("Bloqueado: ", err); return false; }
   if(InpMaxSpreadPoints > 0 && CurrentSpreadPoints() > InpMaxSpreadPoints)
   { Print("Bloqueado: spread ", DoubleToString(CurrentSpreadPoints(), 0)); return false; }

   if(!manual)
   {
      if(!gAuto || gPaused || gStopped) return false;
      if(InpCooldownSec > 0 && (TimeCurrent() - gLastTrade) < InpCooldownSec) return false;
   }

   int curDir = 0; ulong curTicket = 0;
   if(CurrentPosition(curDir, curTicket))
   {
      if(curDir == dir) { Print("Ja existe posicao mesmo sentido #", curTicket); return false; }
      if(!trade.PositionClose(curTicket, (ulong)InpSlippage))
      { Print("Falha ao fechar #", curTicket); return false; }
   }

   double vol = NormalizeVolume(gPanelLote);
   if(vol <= 0.0) { Print("Volume invalido"); return false; }

   double price = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                            : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(gOrderMode != ORD_MARKET && gPanelPrice > 0.0) price = gPanelPrice;

   double margin = 0.0;
   if(!OrderCalcMargin(dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL,
                       _Symbol, vol, price, margin))
   { Print("OrderCalcMargin falhou"); return false; }
   if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
   { Print("Margem insuficiente"); return false; }

   double sl = 0.0, tp = 0.0;
   CalcStops(dir, vol, sl, tp);

   string cmt = manual ? "S10_MAN" : "S10_AUTO";
   bool ok = false;

   if(gOrderMode == ORD_MARKET)
      ok = (dir > 0) ? trade.Buy(vol, _Symbol, 0.0, sl, tp, cmt)
                     : trade.Sell(vol, _Symbol, 0.0, sl, tp, cmt);
   else if(gOrderMode == ORD_LIMIT)
      ok = (dir > 0) ? trade.BuyLimit(vol, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt)
                     : trade.SellLimit(vol, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   else if(gOrderMode == ORD_STOP)
      ok = (dir > 0) ? trade.BuyStop(vol, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt)
                     : trade.SellStop(vol, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   else
      ok = EnviarStopLimit(dir, vol, price, sl, tp, cmt);

   if(!ok) { Print("Ordem recusada retcode=", trade.ResultRetcode()); return false; }

   gLastTrade = TimeCurrent();
   Print(manual ? "Entrada MANUAL " : "Entrada AUTO ", dir > 0 ? "COMPRA" : "VENDA",
         " vol=", DoubleToString(vol, 2),
         " SL=", DoubleToString(sl, Dg()), " TP=", DoubleToString(tp, Dg()));
   return true;
}

void CloseAllEaPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      trade.PositionClose(t, (ulong)InpSlippage);
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      trade.OrderDelete(t);
   }
}

//+------------------------------------------------------------------+
//| Trailing + Breakeven                                             |
//+------------------------------------------------------------------+
void ManageTrailingBreakEven()
{
   double point = Pt();
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double minD = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * point;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      long type = PositionGetInteger(POSITION_TYPE);
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double tp   = PositionGetDouble(POSITION_TP);
      double oldSL= PositionGetDouble(POSITION_SL);
      double newSL = oldSL;

      if(type == POSITION_TYPE_BUY)
      {
         double gain = (bid - open) / point;
         if(InpUseBreakEven && gain >= InpBETrigger)
         {
            double be = AlignPrice(open + InpBEOffset * point);
            if(be > newSL + point * 0.5 && (bid - be) >= minD) newSL = be;
         }
         if(gUseTrailing && gain >= gPanelTrailStart)
         {
            double sl = AlignPrice(bid - gPanelTrailDist * point);
            if((bid - sl) < minD) sl = AlignPrice(bid - minD);
            if(sl > newSL + gPanelTrailStep * point) newSL = sl;
         }
      }
      else
      {
         double gain = (open - ask) / point;
         if(InpUseBreakEven && gain >= InpBETrigger)
         {
            double be = AlignPrice(open - InpBEOffset * point);
            if((newSL == 0.0 || be < newSL - point * 0.5) && (be - ask) >= minD) newSL = be;
         }
         if(gUseTrailing && gain >= gPanelTrailStart)
         {
            double sl = AlignPrice(ask + gPanelTrailDist * point);
            if((sl - ask) < minD) sl = AlignPrice(ask + minD);
            if(newSL == 0.0 || sl < newSL - gPanelTrailStep * point) newSL = sl;
         }
      }
      if(newSL != oldSL && newSL > 0.0)
         trade.PositionModify(t, newSL, tp);
   }
}

//+------------------------------------------------------------------+
//| Limites diarios                                                  |
//+------------------------------------------------------------------+
bool DailyGuard()
{
   int key = DayKey(TimeCurrent());
   if(key != gDayKey)
   {
      gDayKey = key;
      gDayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      gPaused = false;
   }
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq > gPeakEquity) gPeakEquity = eq;
   if(gDayStartEquity <= 0.0) return true;

   double change = (eq - gDayStartEquity) / gDayStartEquity * 100.0;
   if((InpDailyLossPct > 0.0 && change <= -InpDailyLossPct) ||
      (InpDailyProfitPct > 0.0 && change >= InpDailyProfitPct))
   {
      if(!gPaused)
      {
         gPaused = true;
         Print("Limite diario atingido (", Double