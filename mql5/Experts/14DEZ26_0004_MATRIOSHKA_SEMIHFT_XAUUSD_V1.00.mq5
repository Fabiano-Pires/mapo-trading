//+------------------------------------------------------------------+
//|                                    MATRIOSHKA_SEMIHFT_XAUUSD.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//| MATRIOSHKA_SEMIHFT_XAU.mq5                                       |
//| Semi-HFT focado em OURO.                                         |
//|  1) Scanner multi-TF (Boneca Russa): M1/M5/M15 = entrada,        |
//|     H1/H4/D1 = vies. Escolhe o TF e mostra a janela no grafico.  |
//|  2) Seletor de ordem: MARKET / LIMIT / STOP / STOP LIMIT.        |
//|  3) Trailing exponencial: respiracao (ATR+spread+10s+fractal),   |
//|     devolve menos conforme o lucro cresce.                       |
//|  4) Gestao: dias, horarios, spread, perda diaria, cooldown.      |
//+------------------------------------------------------------------+
#property copyright "Matrioshka"
#property version   "1.00"
#property description "Semi-HFT XAU: scanner multi-TF + seletor de ordens + trailing exponencial"

#include <Trade/Trade.mqh>

enum ENUM_TPMODE { TP_FIXO=0, TP_HIBRIDO=1, TP_LIVRE=2 };

//==================== INPUTS =======================================
input group "=== GERAL ==="
input bool        InpAuto           = true;       // AUTO ligado
input long        InpMagic          = 20261214;   // Magic number
input string      InpTag            = "MTK";      // Tag nos comentarios
input double      InpLot            = 0.01;       // Lote fixo
input double      InpRiskPct        = 0.0;        // Risco % do saldo por trade (0 = lote fixo)
input double      InpMaxLot         = 0.10;       // Lote maximo
input double      InpTargetMoney    = 5.0;        // Alvo por operacao (US$)
input ENUM_TPMODE InpTPMode         = TP_HIBRIDO; // TP: fixo / hibrido (alvo x mult) / livre (so trailing)
input double      InpTPFarMult      = 3.0;        // Hibrido: TP = alvo x este valor
input int         InpMaxPositions   = 2;          // Posicoes simultaneas
input int         InpMaxPendings    = 1;          // Pendentes simultaneas
input int         InpMinSecEntries  = 20;         // Segundos minimos entre entradas
input int         InpDeviation      = 30;         // Desvio maximo (pontos)

input group "=== SCANNER MULTI-TF (Boneca Russa 360) ==="
input int         InpScanSec        = 10;         // Giro do scanner (segundos)
input double      InpMinScore       = 62.0;       // Score minimo para entrar (0-100)
input double      InpBiasMin        = 0.35;       // Vies minimo H1/H4/D1 (0-1)
input double      InpMinRoom        = 0.9;        // Espaco livre ate estrutura HTF (x alvo)
input bool        InpUseM1          = true;       // Considerar M1 como TF de entrada
input bool        InpUseM5          = true;       // Considerar M5
input bool        InpUseM15         = true;       // Considerar M15
input int         InpEMAFast        = 9;          // EMA rapida
input int         InpEMASlow        = 21;         // EMA lenta
input int         InpATRPeriod      = 14;         // ATR
input int         InpFractalSide    = 2;          // Barras de cada lado do fractal

input group "=== SELETOR DE ORDEM ==="
input double      InpBreakWindowATR = 1.0;        // Janela ate o nivel de rompimento (x ATR)
input double      InpBreakBufferATR = 0.10;       // Folga acima do nivel (x ATR)
input double      InpChaseMaxATR    = 0.6;        // Maximo que aceita "perseguir" apos rompimento (x ATR)
input double      InpStopLimitATR   = 0.25;       // Stop Limit: recuo do limit apos o gatilho (x ATR)
input double      InpSpreadSpike    = 1.8;        // Spread > media x isto = anormal
input double      InpVolSpike       = 1.8;        // Volatilidade 10s > media x isto = anormal
input int         InpPendingTTL     = 120;        // Validade da pendente (s)
input double      InpSLMinATR       = 0.8;        // SL minimo (x ATR do TF)
input double      InpSLMaxATR       = 2.2;        // SL maximo (x ATR do TF)

input group "=== TRAILING INTELIGENTE ==="
input double      InpBreathATR      = 0.9;        // Respiracao base (x ATR do TF de entrada)
input double      InpBreathSpread   = 3.0;        // Respiracao minima (x spread)
input double      InpBEFrac         = 0.40;       // Break-even quando lucro >= x alvo
input double      InpLockFrac       = 0.60;       // Ao atingir o alvo, trava x do alvo
input double      InpGBMax          = 0.55;       // Devolucao maxima do lucro (inicio)
input double      InpGBMin          = 0.18;       // Devolucao minima do lucro (lucro grande)
input double      InpGBDecay        = 0.80;       // Velocidade da queda da devolucao (exponencial)
input bool        InpFractalAnchor  = true;       // Ancorar SL no ultimo fractal do M1
input int         InpStepPts        = 5;          // Passo minimo para mover SL (pontos)
input int         InpTrailMs        = 250;        // Intervalo do trailing (ms)
input int         InpStaleSec       = 600;        // Fecha operacao parada apos X s (0 = desliga)

input group "=== GESTAO: DIAS E HORARIOS (hora do SERVIDOR) ==="
input bool        InpMon            = true;       // Segunda
input bool        InpTue            = true;       // Terca
input bool        InpWed            = true;       // Quarta
input bool        InpThu            = true;       // Quinta
input bool        InpFri            = true;       // Sexta
input string      InpSess1          = "09:00-13:00"; // Janela 1 (HH:MM-HH:MM)
input bool        InpUseSess2       = true;       // Usar janela 2
input string      InpSess2          = "15:30-20:00"; // Janela 2
input int         InpFridayNoNew    = 19;         // Sexta: sem novas a partir de (hora)
input int         InpFridayClose    = 21;         // Sexta: fecha tudo a partir de (hora)

input group "=== GESTAO: RISCO ==="
input double      InpMaxSpreadPct   = 8.0;        // Spread maximo (% do alvo em preco)
input int         InpMaxSpreadPts   = 0;          // Spread maximo absoluto em pontos (0 = off)
input double      InpMaxDailyLoss   = 15.0;       // Perda diaria maxima US$ (0 = off)
input double      InpDailyTarget    = 0.0;        // Meta diaria US$ (0 = off)
input int         InpMaxTradesDay   = 40;         // Maximo de entradas por dia
input int         InpMaxConsecLoss  = 3;          // Perdas seguidas = para o dia
input int         InpCooldownSec    = 180;        // Pausa apos uma perda (s)
input double      InpMaxEquityDD    = 10.0;       // Para se equity < saldo - X%

input group "=== PAINEL ==="
input int         InpBtnX           = 10;         // Botoes: X
input int         InpBtnY           = 200;        // Botoes: Y
input bool        InpExport         = true;       // Exportar estado em MQL5/Files/mtk_state.json

//==================== ESTRUTURAS ===================================
struct TFData
{
   int    hF, hS, hA;
   double atr, emaF, emaS, slope, mom, dirScore;
   double hi1, hi2, lo1, lo2;
   bool   ok;
};

struct S10Bar { datetime t; double o, h, l, c; int n; };

struct PosState { ulong tk; double peak; double atr0; };

struct OrderPlan
{
   bool            ok;
   ENUM_ORDER_TYPE type;
   double          price;
   double          limit;
   double          sl;
   double          tp;
   double          lots;
   string          txt;
};

//==================== GLOBAIS ======================================
CTrade          trade;
TFData          g_tf[6];
ENUM_TIMEFRAMES TFS[6] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_H1, PERIOD_H4, PERIOD_D1};
string          TFN[6] = {"M1", "M5", "M15", "H1", "H4", "D1"};

S10Bar   g_s10[40];
int      g_s10n = 0;
S10Bar   g_cur;
bool     g_curOk = false;

PosState g_ps[];

bool     g_auto = true;
bool     g_dayOK[7];
int      g_s1a, g_s1b, g_s2a, g_s2b;
bool     g_s2use = false;

double   g_spreadEMA = 0;
double   g_bias = 0;
int      g_dir = 0;
int      g_bestIdx = -1;
double   g_bestScore = 0;
double   g_bestRoom = 0;
OrderPlan g_plan;
string   g_planTxt = "-";
string   g_why = "iniciando";
string   g_whyPrev = "";

datetime g_lastScan = 0;
long     g_lastTrailMsc = 0;
datetime g_lastEntry = 0;
double   g_entryATR = 0;
datetime g_entryTime = 0;
datetime g_lastFridayCheck = 0;

datetime g_statsTime = 0;
double   g_dayPL = 0;
int      g_dayEntries = 0;
int      g_consec = 0;
datetime g_lastLoss = 0;

//==================== UTILITARIOS ==================================
double Cl(const double v, const double a, const double b) { return (v < a) ? a : ((v > b) ? b : v); }

double PV()
{
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0 || ts <= 0) return 100.0;
   return tv / ts;   // US$ por unidade de preco por 1 lote
}

double TargetDist(const double lots) { return InpTargetMoney / MathMax(lots * PV(), 1e-9); }

double MinDist(const double spr)
{
   double lv = (double)MathMax(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL),
                               SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL));
   return lv * _Point + spr;
}

double NP(const double p)
{
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(ts <= 0) ts = _Point;
   return NormalizeDouble(MathRound(p / ts) * ts, _Digits);
}

double NormLots(double l)
{
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(st <= 0) st = 0.01;
   l = MathMin(l, InpMaxLot);
   l = MathFloor(l / st + 1e-9) * st;
   l = MathMax(mn, MathMin(mx, l));
   return NormalizeDouble(l, (int)MathMax(0.0, MathCeil(-MathLog10(st))));
}

int ToMin(const string h)
{
   string q[];
   if(StringSplit(h, ':', q) != 2) return -1;
   return (int)StringToInteger(q[0]) * 60 + (int)StringToInteger(q[1]);
}

bool ParseWin(const string s, int &a, int &b)
{
   string p[];
   if(StringSplit(s, '-', p) != 2) return false;
   a = ToMin(p[0]);
   b = ToMin(p[1]);
   return (a >= 0 && b >= 0);
}

bool InWin(const int m, const int a, const int b)
{
   if(a <= b) return (m >= a && m < b);
   return (m >= a || m < b);
}

string OT(const ENUM_ORDER_TYPE t)
{
   switch(t)
   {
      case ORDER_TYPE_BUY:             return "BUY MARKET";
      case ORDER_TYPE_SELL:            return "SELL MARKET";
      case ORDER_TYPE_BUY_LIMIT:       return "BUY LIMIT";
      case ORDER_TYPE_SELL_LIMIT:      return "SELL LIMIT";
      case ORDER_TYPE_BUY_STOP:        return "BUY STOP";
      case ORDER_TYPE_SELL_STOP:       return "SELL STOP";
      case ORDER_TYPE_BUY_STOP_LIMIT:  return "BUY STOP LIMIT";
      case ORDER_TYPE_SELL_STOP_LIMIT: return "SELL STOP LIMIT";
   }
   return "?";
}

void SetWhy(const string w) { g_why = w; }

bool UseTF(const int i)
{
   if(i == 0) return InpUseM1;
   if(i == 1) return InpUseM5;
   if(i == 2) return InpUseM15;
   return false;
}

//==================== CANDLES DE 10 SEGUNDOS =======================
void UpdateS10(const MqlTick &tk)
{
   datetime b = (datetime)((long)tk.time - ((long)tk.time % 10));
   double   p = tk.bid;
   if(!g_curOk)
   {
      g_cur.t = b; g_cur.o = p; g_cur.h = p; g_cur.l = p; g_cur.c = p; g_cur.n = 1;
      g_curOk = true;
      return;
   }
   if(b == g_cur.t)
   {
      if(p > g_cur.h) g_cur.h = p;
      if(p < g_cur.l) g_cur.l = p;
      g_cur.c = p;
      g_cur.n++;
      return;
   }
   for(int i = 39; i > 0; i--) g_s10[i] = g_s10[i - 1];
   g_s10[0] = g_cur;
   if(g_s10n < 40) g_s10n++;
   g_cur.t = b; g_cur.o = p; g_cur.h = p; g_cur.l = p; g_cur.c = p; g_cur.n = 1;
}

double S10Avg()
{
   int n = MathMin(g_s10n, 20);
   if(n < 3) return _Point * 10;
   double s = 0;
   for(int i = 0; i < n; i++) s += (g_s10[i].h - g_s10[i].l);
   return MathMax(s / n, _Point);
}

// -1..1 : direcao liquida das ultimas 3 barras de 10s
double S10Dir()
{
   if(g_s10n < 6) return 0;
   double net = g_s10[0].c - g_s10[2].o;
   double den = MathMax(S10Avg() * 1.5, _Point);
   return Cl(net / den, -1.0, 1.0);
}

// energia atual vs media: >1 = acelerando
double S10VolRatio()
{
   if(g_s10n < 6) return 1.0;
   double r = 0;
   for(int i = 0; i < 3; i++) r += (g_s10[i].h - g_s10[i].l);
   return (r / 3.0) / S10Avg();
}

//==================== SCANNER DE TF ================================
bool ScanTF(const int i)
{
   double f[], s[], a[];
   ArraySetAsSeries(f, true); ArraySetAsSeries(s, true); ArraySetAsSeries(a, true);
   if(CopyBuffer(g_tf[i].hF, 0, 0, 3, f) < 3) return false;
   if(CopyBuffer(g_tf[i].hS, 0, 0, 6, s) < 6) return false;
   if(CopyBuffer(g_tf[i].hA, 0, 0, 3, a) < 3) return false;

   const int need = 80;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, TFS[i], 0, need, r) < need) return false;

   double atr = a[1];
   if(atr <= 0) return false;

   g_tf[i].atr  = atr;
   g_tf[i].emaF = f[1];
   g_tf[i].emaS = s[1];
   g_tf[i].slope = (s[1] - s[4]) / atr;

   // direcao por medias
   double dirE = (g_tf[i].emaF > g_tf[i].emaS) ? 1.0 : -1.0;
   double sep  = MathAbs(g_tf[i].emaF - g_tf[i].emaS) / atr;
   double mag  = 0.5 * MathMin(1.0, sep / 0.4) + 0.5 * MathMin(1.0, MathAbs(g_tf[i].slope) / 0.3);
   if(g_tf[i].slope * dirE < 0) mag *= 0.4;
   double eScore = dirE * mag;

   // fractais confirmados (so barras fechadas)
   int side = InpFractalSide;
   double h1 = 0, h2 = 0, l1 = 0, l2 = 0;
   int nh = 0, nl = 0;
   for(int k = side + 1; k < need - side && (nh < 2 || nl < 2); k++)
   {
      bool isH = true, isL = true;
      for(int j = 1; j <= side; j++)
      {
         if(r[k].high <= r[k - j].high || r[k].high <= r[k + j].high) isH = false;
         if(r[k].low  >= r[k - j].low  || r[k].low  >= r[k + j].low)  isL = false;
      }
      if(isH && nh < 2) { if(nh == 0) h1 = r[k].high; else h2 = r[k].high; nh++; }
      if(isL && nl < 2) { if(nl == 0) l1 = r[k].low;  else l2 = r[k].low;  nl++; }
   }
   if(h1 <= 0) { double m = 0;       for(int k = 1; k <= 20; k++) m = MathMax(m, r[k].high); h1 = m; }
   if(l1 <= 0) { double m = DBL_MAX; for(int k = 1; k <= 20; k++) m = MathMin(m, r[k].low);  l1 = m; }
   g_tf[i].hi1 = h1; g_tf[i].hi2 = h2; g_tf[i].lo1 = l1; g_tf[i].lo2 = l2;

   double sScore = 0;
   if(h2 > 0 && l2 > 0)
   {
      int up = (h1 > h2 ? 1 : 0) + (l1 > l2 ? 1 : 0);
      int dn = (h1 < h2 ? 1 : 0) + (l1 < l2 ? 1 : 0);
      sScore = (up - dn) / 2.0;
   }
   g_tf[i].dirScore = 0.6 * eScore + 0.4 * sScore;
   g_tf[i].mom = Cl((r[0].close - r[3].close) / atr, -3.0, 3.0);
   return true;
}

// espaco livre ate a proxima estrutura de H1/H4 na direcao
double RoomTo(const int dir, const double px)
{
   double best = 1e9;
   for(int k = 3; k <= 4; k++)
   {
      double a = (dir > 0) ? g_tf[k].hi1 : g_tf[k].lo1;
      double b = (dir > 0) ? g_tf[k].hi2 : g_tf[k].lo2;
      if(a > 0 && dir * (a - px) > 0) best = MathMin(best, dir * (a - px));
      if(b > 0 && dir * (b - px) > 0) best = MathMin(best, dir * (b - px));
   }
   return best;
}

double ScoreEntry(const int i, const int dir, const double tDist, double &roomRatio)
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double spr = ask - bid;
   double px  = (dir > 0) ? ask : bid;
   roomRatio = 0;

   double al = g_tf[i].dirScore * dir;
   if(al <= 0.05) return 0;

   double sc = 0;
   sc += 25.0 * al;                                         // alinhamento do TF
   sc += 20.0 * Cl(g_tf[i].mom * dir / 1.2, 0.0, 1.0);      // momentum
   sc += 15.0 * Cl(S10Dir() * dir, 0.0, 1.0);               // microestrutura 10s

   double room = RoomTo(dir, px);
   roomRatio = room / tDist;
   if(roomRatio < InpMinRoom) return 0;                     // sem janela
   sc += 25.0 * Cl((roomRatio - 0.5) / 1.0, 0.0, 1.0);      // espaco livre

   double ratio = tDist / MathMax(g_tf[i].atr, _Point);     // alvo cabe no TF?
   sc += 15.0 * (1.0 - Cl(MathAbs(MathLog(ratio / 1.8)) / MathLog(2.5), 0.0, 1.0));

   double sp = spr / tDist;                                 // custo do spread
   sc *= (1.0 - Cl((sp - 0.04) / 0.12, 0.0, 0.6));
   return sc;
}

//==================== SELETOR DE ORDEM =============================
bool BuildPlan(const int i, const int dir, OrderPlan &p)
{
   p.ok = false;
   p.txt = "-";
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0 || bid <= 0) return false;
   double spr  = ask - bid;
   double atr  = g_tf[i].atr;
   if(atr <= 0) return false;
   double px   = (dir > 0) ? ask : bid;
   double minD = MinDist(spr);

   double brk  = (dir > 0) ? g_tf[i].hi1 : g_tf[i].lo1;
   double dBrk = dir * (brk - px);                // >0: ainda nao rompeu

   bool spkS = (g_spreadEMA > 0) && ((spr / _Point) > g_spreadEMA * InpSpreadSpike);
   bool spkV = (S10VolRatio() > InpVolSpike);
   bool micro = (S10Dir() * dir >= 0.35);

   int    kind = 0;          // 0 market, 1 limit, 2 stop, 3 stoplimit
   double price = px, limit = 0;
   string why = "";

   if(dBrk > 0 && dBrk <= InpBreakWindowATR * atr)
   {
      price = brk + dir * (spr + InpBreakBufferATR * atr);
      if(spkS || spkV)
      {
         kind = 3;
         limit = price - dir * InpStopLimitATR * atr;
         why = "confirma o rompimento e entra no reteste (spread/vol anormais)";
      }
      else
      {
         kind = 2;
         why = "rompimento do fractal";
      }
   }
   else if(dBrk <= 0 && dBrk >= -InpChaseMaxATR * atr)
   {
      if(micro && !spkS && !spkV)
      {
         kind = 0;
         why = "rompeu e o 10s confirma";
      }
      else
      {
         kind = 1;
         price = brk + dir * spr;
         why = "reteste do nivel rompido";
      }
   }
   else
   {
      kind = 1;
      double pd = Cl(dir * (px - g_tf[i].emaF), 0.35 * atr, 1.0 * atr);
      price = px - dir * pd;
      why = "espera recuo na media (preco longe do nivel)";
   }

   // corretora aceita stop limit?
   if(kind == 3 && (SymbolInfoInteger(_Symbol, SYMBOL_ORDER_MODE) & SYMBOL_ORDER_STOP_LIMIT) == 0)
   {
      kind = 2;
      why += " [sem stop limit na corretora: usando stop]";
   }

   // distancias minimas da corretora
   if(kind == 1)
   {
      if(dir > 0) price = MathMin(price, ask - minD); else price = MathMax(price, bid + minD);
   }
   if(kind == 2 || kind == 3)
   {
      if(dir > 0) price = MathMax(price, ask + minD); else price = MathMin(price, bid - minD);
   }
   if(kind == 3)
   {
      limit = price - dir * InpStopLimitATR * atr;
      if(dir > 0) limit = MathMin(limit, price - _Point * 2); else limit = MathMax(limit, price + _Point * 2);
   }

   double ref = (kind == 0) ? px : ((kind == 3) ? limit : price);

   // SL por estrutura, limitado por ATR
   double opp = (dir > 0) ? g_tf[i].lo1 : g_tf[i].hi1;
   double slDist = dir * (ref - opp) + spr + 0.15 * atr;
   slDist = Cl(slDist, InpSLMinATR * atr, InpSLMaxATR * atr);
   slDist = MathMax(slDist, minD * 1.5);

   double lots = InpLot;
   if(InpRiskPct > 0)
      lots = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiskPct / 100.0 / MathMax(slDist * PV(), 1e-9);
   lots = NormLots(lots);

   double td  = TargetDist(lots);
   double tpd = td;
   if(InpTPMode == TP_HIBRIDO) tpd = td * InpTPFarMult;

   p.lots  = lots;
   p.price = NP(price);
   p.limit = NP(limit);
   p.sl    = NP(ref - dir * slDist);
   p.tp    = (InpTPMode == TP_LIVRE) ? 0.0 : NP(ref + dir * tpd);

   if(dir > 0) p.type = (kind == 0) ? ORDER_TYPE_BUY  : (kind == 1) ? ORDER_TYPE_BUY_LIMIT  : (kind == 2) ? ORDER_TYPE_BUY_STOP  : ORDER_TYPE_BUY_STOP_LIMIT;
   else        p.type = (kind == 0) ? ORDER_TYPE_SELL : (kind == 1) ? ORDER_TYPE_SELL_LIMIT : (kind == 2) ? ORDER_TYPE_SELL_STOP : ORDER_TYPE_SELL_STOP_LIMIT;

   p.txt = OT(p.type) + " @ " + DoubleToString(kind == 0 ? px : p.price, _Digits);
   if(kind == 3) p.txt += " (limit " + DoubleToString(p.limit, _Digits) + ")";
   p.txt += " | SL " + DoubleToString(p.sl, _Digits) + " | TP " + (p.tp > 0 ? DoubleToString(p.tp, _Digits) : "livre") +
            " | lote " + DoubleToString(p.lots, 2) + " | " + why;
   p.ok = true;
   return true;
}

bool SendPlan(const OrderPlan &p)
{
   string cm = InpTag + "|" + TFN[g_bestIdx] + "|" + DoubleToString(g_bestScore, 0);
   bool ok = false;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   if(p.type == ORDER_TYPE_BUY || p.type == ORDER_TYPE_SELL) trade.SetTypeFillingBySymbol(_Symbol);
   else trade.SetTypeFilling(ORDER_FILLING_RETURN);

   switch(p.type)
   {
      case ORDER_TYPE_BUY:             ok = trade.Buy(p.lots, _Symbol, ask, p.sl, p.tp, cm); break;
      case ORDER_TYPE_SELL:            ok = trade.Sell(p.lots, _Symbol, bid, p.sl, p.tp, cm); break;
      case ORDER_TYPE_BUY_LIMIT:       ok = trade.BuyLimit(p.lots, p.price, _Symbol, p.sl, p.tp, ORDER_TIME_GTC, 0, cm); break;
      case ORDER_TYPE_SELL_LIMIT:      ok = trade.SellLimit(p.lots, p.price, _Symbol, p.sl, p.tp, ORDER_TIME_GTC, 0, cm); break;
      case ORDER_TYPE_BUY_STOP:        ok = trade.BuyStop(p.lots, p.price, _Symbol, p.sl, p.tp, ORDER_TIME_GTC, 0, cm); break;
      case ORDER_TYPE_SELL_STOP:       ok = trade.SellStop(p.lots, p.price, _Symbol, p.sl, p.tp, ORDER_TIME_GTC, 0, cm); break;
      case ORDER_TYPE_BUY_STOP_LIMIT:  ok = trade.OrderOpen(_Symbol, ORDER_TYPE_BUY_STOP_LIMIT, p.lots, p.limit, p.price, p.sl, p.tp, ORDER_TIME_GTC, 0, cm); break;
      case ORDER_TYPE_SELL_STOP_LIMIT: ok = trade.OrderOpen(_Symbol, ORDER_TYPE_SELL_STOP_LIMIT, p.lots, p.limit, p.price, p.sl, p.tp, ORDER_TIME_GTC, 0, cm); break;
   }
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED && rc != TRADE_RETCODE_DONE_PARTIAL))
   {
      Print(InpTag, " ERRO ordem ", OT(p.type), " retcode=", rc, " ", trade.ResultRetcodeDescription());
      return false;
   }
   Print(InpTag, " ENVIADA: ", p.txt);
   return true;
}

//==================== CONTAGENS / ESTADO ===========================
int CountPos()
{
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic) c++;
   }
   return c;
}

int CountPend()
{
   int c = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) == _Symbol && OrderGetInteger(ORDER_MAGIC) == InpMagic) c++;
   }
   return c;
}

double FloatingPL()
{
   double s = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic)
         s += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
   return s;
}

// piramide so quando tudo que esta aberto ja esta protegido (SL alem da abertura) e na mesma direcao
bool AllSecured(const int dir)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      int d = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      if(d != dir) return false;
      double sl = PositionGetDouble(POSITION_SL);
      double op = PositionGetDouble(POSITION_PRICE_OPEN);
      if(sl <= 0 || d * (sl - op) < 0) return false;
   }
   return true;
}

void UpdateDayStats()
{
   datetime now = TimeCurrent();
   if(now - g_statsTime < 5) return;
   g_statsTime = now;
   MqlDateTime dt;
   TimeToStruct(now, dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   datetime d0 = StructToTime(dt);
   if(!HistorySelect(d0, now + 60)) return;
   int n = HistoryDealsTotal();
   g_dayPL = 0; g_dayEntries = 0; g_consec = 0; g_lastLoss = 0;
   for(int i = 0; i < n; i++)
   {
      ulong tk = HistoryDealGetTicket(i);
      if(tk == 0) continue;
      if(HistoryDealGetInteger(tk, DEAL_MAGIC) != InpMagic) continue;
      if(HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
      long en = HistoryDealGetInteger(tk, DEAL_ENTRY);
      if(en == DEAL_ENTRY_IN) { g_dayEntries++; continue; }
      if(en != DEAL_ENTRY_OUT && en != DEAL_ENTRY_OUT_BY && en != DEAL_ENTRY_INOUT) continue;
      double p = HistoryDealGetDouble(tk, DEAL_PROFIT) + HistoryDealGetDouble(tk, DEAL_COMMISSION) + HistoryDealGetDouble(tk, DEAL_SWAP);
      g_dayPL += p;
      if(p < 0) { g_consec++; g_lastLoss = (datetime)HistoryDealGetInteger(tk, DEAL_TIME); }
      else g_consec = 0;
   }
}

bool CanTrade(string &why)
{
   if(!g_auto) { why = "AUTO desligado (botao)"; return false; }
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED))
   { why = "AutoTrading desligado no terminal/EA"; return false; }
   if(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) != SYMBOL_TRADE_MODE_FULL)
   { why = "simbolo sem negociacao completa agora"; return false; }

   datetime now = TimeCurrent();
   MqlDateTime dt;
   TimeToStruct(now, dt);
   if(!g_dayOK[dt.day_of_week]) { why = "dia fora da agenda"; return false; }
   int mm = dt.hour * 60 + dt.min;
   if(!(InWin(mm, g_s1a, g_s1b) || (g_s2use && InWin(mm, g_s2a, g_s2b))))
   { why = "fora das janelas de horario (" + IntegerToString(dt.hour) + ":" + StringFormat("%02d", dt.min) + " servidor)"; return false; }
   if(dt.day_of_week == 5 && dt.hour >= InpFridayNoNew) { why = "sexta: sem novas entradas"; return false; }

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double spr = ask - bid;
   double td = TargetDist(InpLot);
   if(spr > td * InpMaxSpreadPct / 100.0)
   { why = "spread " + DoubleToString(spr / _Point, 0) + " pts alto vs alvo"; return false; }
   if(InpMaxSpreadPts > 0 && spr / _Point > InpMaxSpreadPts)
   { why = "spread acima do limite absoluto"; return false; }

   double flo = FloatingPL();
   if(InpMaxDailyLoss > 0 && g_dayPL + flo <= -InpMaxDailyLoss) { why = "perda diaria atingida"; return false; }
   if(InpDailyTarget > 0 && g_dayPL + flo >= InpDailyTarget)    { why = "meta diaria atingida"; return false; }
   if(g_dayEntries >= InpMaxTradesDay) { why = "limite de entradas do dia"; return false; }
   if(g_consec >= InpMaxConsecLoss)    { why = "perdas seguidas: parado ate amanha"; return false; }
   if(g_lastLoss > 0 && now - g_lastLoss < InpCooldownSec) { why = "cooldown apos perda"; return false; }

   double eq = AccountInfoDouble(ACCOUNT_EQUITY), bal = AccountInfoDouble(ACCOUNT_BALANCE);
   if(eq < bal * (1.0 - InpMaxEquityDD / 100.0)) { why = "drawdown de equity acima do limite"; return false; }
   return true;
}

//==================== ENTRADA / PENDENTES ==========================
void TryEnter()
{
   if(!g_plan.ok) return;
   if(TimeCurrent() - g_lastEntry < InpMinSecEntries) return;
   int np = CountPos(), nd = CountPend();
   if(np >= InpMaxPositions) { SetWhy("limite de posicoes"); return; }
   if(nd >= InpMaxPendings)  { SetWhy("pendente ja aguardando"); return; }
   if(np > 0 && !AllSecured(g_dir)) { SetWhy("posicao aberta ainda sem protecao: nao adiciona"); return; }
   if(SendPlan(g_plan))
   {
      g_lastEntry = TimeCurrent();
      g_entryATR = g_tf[g_bestIdx].atr;
      g_entryTime = TimeCurrent();
   }
}

void ManagePendings()
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol || OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      ENUM_ORDER_TYPE t = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      int d = (t == ORDER_TYPE_BUY_LIMIT || t == ORDER_TYPE_BUY_STOP || t == ORDER_TYPE_BUY_STOP_LIMIT) ? 1 : -1;
      datetime ts = (datetime)OrderGetInteger(ORDER_TIME_SETUP);
      bool kill = false;
      if(TimeCurrent() - ts > InpPendingTTL) kill = true;
      if(g_dir != 0 && d != g_dir) kill = true;
      if(kill) { trade.OrderDelete(tk); Print(InpTag, " pendente cancelada (validade/vies)"); }
   }
}

void CloseAll()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic) trade.PositionClose(tk);
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) == _Symbol && OrderGetInteger(ORDER_MAGIC) == InpMagic) trade.OrderDelete(tk);
   }
}

//==================== TRAILING EXPONENCIAL =========================
int StateIdx(const ulong tk, const double px)
{
   int n = ArraySize(g_ps);
   for(int i = 0; i < n; i++) if(g_ps[i].tk == tk) return i;
   ArrayResize(g_ps, n + 1);
   g_ps[n].tk = tk;
   g_ps[n].peak = px;
   double a0 = g_tf[1].atr;
   if(g_entryATR > 0 && TimeCurrent() - g_entryTime < 120) a0 = g_entryATR;
   if(a0 <= 0) a0 = S10Avg() * 6.0;
   g_ps[n].atr0 = a0;
   return n;
}

void CleanStates()
{
   for(int i = ArraySize(g_ps) - 1; i >= 0; i--)
   {
      if(!PositionSelectByTicket(g_ps[i].tk))
      {
         int last = ArraySize(g_ps) - 1;
         if(i != last) g_ps[i] = g_ps[last];
         ArrayResize(g_ps, last);
      }
   }
}

void ManagePositions()
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0 || bid <= 0) return;
   double spr  = ask - bid;
   double minD = MinDist(spr);
   double s10a = S10Avg();
   double s10d = S10Dir();
   int    mi   = (g_bestIdx >= 0) ? g_bestIdx : 1;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      int    dir  = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl   = PositionGetDouble(POSITION_SL);
      double tp   = PositionGetDouble(POSITION_TP);
      double vol  = PositionGetDouble(POSITION_VOLUME);
      datetime t0 = (datetime)PositionGetInteger(POSITION_TIME);
      double px   = (dir > 0) ? bid : ask;

      int si = StateIdx(tk, px);
      if(dir > 0) g_ps[si].peak = MathMax(g_ps[si].peak, px); else g_ps[si].peak = MathMin(g_ps[si].peak, px);

      double P   = dir * (g_ps[si].peak - open);   // melhor lucro atingido (preco)
      double cur = dir * (px - open);              // lucro atual (preco)
      double td  = TargetDist(vol);

      // operacao parada: libera capital
      if(InpStaleSec > 0 && TimeCurrent() - t0 > InpStaleSec && P < 0.3 * td && cur < 0.1 * td)
      {
         trade.PositionClose(tk);
         Print(InpTag, " fechada por tempo (sem progresso) ticket ", tk);
         continue;
      }

      // respiracao: ATR do TF de entrada x momento, nunca menor que spread/10s/stops
      double momF = Cl(1.0 + 0.30 * s10d * dir + 0.20 * Cl(g_tf[mi].mom * dir / 1.2, -1.0, 1.0), 0.7, 1.4);
      double breath = MathMax(InpBreathATR * g_ps[si].atr0 * momF, MathMax(InpBreathSpread * spr, 2.0 * s10a));
      breath = MathMax(breath, minD * 1.2);

      // devolucao exponencial: quanto maior o lucro, menos devolve
      double x  = P / td;
      double gb = InpGBMin + (InpGBMax - InpGBMin) * MathExp(-InpGBDecay * x);
      double D  = MathMax(breath, P * gb);
      double cand = g_ps[si].peak - dir * D;

      // break-even
      if(P >= InpBEFrac * td)
      {
         double be = open + dir * (spr + 0.02 * td);
         cand = (dir > 0) ? MathMax(cand, be) : MathMin(cand, be);
      }
      // trava ao atingir o alvo (sem sufocar a respiracao)
      if(P >= td)
      {
         double lk  = open + dir * InpLockFrac * td;
         double lim = px - dir * MathMax(minD, 0.6 * breath);
         lk = (dir > 0) ? MathMin(lk, lim) : MathMax(lk, lim);
         cand = (dir > 0) ? MathMax(cand, lk) : MathMin(cand, lk);
      }
      // ancora no fractal do M1
      if(InpFractalAnchor && P >= 0.5 * td && g_tf[0].ok)
      {
         double fa = (dir > 0) ? (g_tf[0].lo1 - spr - 0.1 * g_tf[0].atr) : (g_tf[0].hi1 + spr + 0.1 * g_tf[0].atr);
         if(dir * (fa - open) > 0)
         {
            double lim2 = px - dir * MathMax(minD, 0.8 * breath);
            fa = (dir > 0) ? MathMin(fa, lim2) : MathMax(fa, lim2);
            cand = (dir > 0) ? MathMax(cand, fa) : MathMin(cand, fa);
         }
      }

      // validade na corretora
      if(dir > 0) cand = MathMin(cand, px - minD); else cand = MathMax(cand, px + minD);
      cand = NP(cand);

      double step = InpStepPts * _Point;
      bool better = (sl <= 0) ? true : ((dir > 0) ? (cand > sl + step) : (cand < sl - step));

      // TP elastico: se o preco encosta no TP com momento a favor, empurra o TP (so hibrido/livre)
      double newTP = tp;
      if(InpTPMode != TP_FIXO && tp > 0 && dir * (tp - px) < 0.3 * td && s10d * dir > 0.3) newTP = NP(tp + dir * td);

      if(better || newTP != tp)
      {
         double useSL = better ? cand : sl;
         if(!trade.PositionModify(tk, useSL, newTP))
            Print(InpTag, " modify falhou: ", trade.ResultRetcodeDescription());
      }
   }
   CleanStates();
}

//==================== PAINEL / OBJETOS =============================
void PaintButtons()
{
   ObjectSetString(0, "MTK_BTN_AUTO", OBJPROP_TEXT, g_auto ? "AUTO: ON" : "AUTO: OFF");
   ObjectSetInteger(0, "MTK_BTN_AUTO", OBJPROP_BGCOLOR, g_auto ? clrSeaGreen : clrFireBrick);
}

void MakeBtn(const string name, const string txt, const int x, const int y, const color bg)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, 110);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, 24);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetString(0, name, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 10);
}

void DrawWindow()
{
   string n = "MTK_WIN", lb = "MTK_TFLBL";
   if(g_bestIdx < 0 || g_dir == 0)
   {
      ObjectDelete(0, n);
      if(ObjectFind(0, lb) < 0) ObjectCreate(0, lb, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, lb, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
      ObjectSetInteger(0, lb, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
      ObjectSetInteger(0, lb, OBJPROP_XDISTANCE, 15);
      ObjectSetInteger(0, lb, OBJPROP_YDISTANCE, 25);
      ObjectSetInteger(0, lb, OBJPROP_FONTSIZE, 14);
      ObjectSetInteger(0, lb, OBJPROP_COLOR, clrSilver);
      ObjectSetString(0, lb, OBJPROP_TEXT, "SEM JANELA");
      return;
   }
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double px = (g_dir > 0) ? ask : bid;
   double td = TargetDist(InpLot);
   double bars = Cl(MathPow(td / MathMax(g_tf[g_bestIdx].atr, _Point), 2.0), 1.0, 30.0);
   datetime t1 = TimeCurrent();
   datetime t2 = t1 + (datetime)(bars * PeriodSeconds(TFS[g_bestIdx]));
   color cc = (g_dir > 0) ? clrDodgerBlue : clrTomato;
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_RECTANGLE, 0, t1, px, t2, px + g_dir * td);
   ObjectMove(0, n, 0, t1, px);
   ObjectMove(0, n, 1, t2, px + g_dir * td);
   ObjectSetInteger(0, n, OBJPROP_COLOR, cc);
   ObjectSetInteger(0, n, OBJPROP_FILL, true);
   ObjectSetInteger(0, n, OBJPROP_BACK, true);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);

   if(ObjectFind(0, lb) < 0) ObjectCreate(0, lb, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, lb, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
   ObjectSetInteger(0, lb, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
   ObjectSetInteger(0, lb, OBJPROP_XDISTANCE, 15);
   ObjectSetInteger(0, lb, OBJPROP_YDISTANCE, 25);
   ObjectSetInteger(0, lb, OBJPROP_FONTSIZE, 14);
   ObjectSetInteger(0, lb, OBJPROP_COLOR, cc);
   ObjectSetString(0, lb, OBJPROP_TEXT, "OPERAR NO " + TFN[g_bestIdx] + "  " + (g_dir > 0 ? "COMPRA" : "VENDA") + "  (score " + DoubleToString(g_bestScore, 0) + ")");
}

void Dash()
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double spr = ask - bid;
   string d = "";
   d += "MATRIOSHKA SEMI-HFT  |  " + _Symbol + "  |  AUTO: " + (g_auto ? "ON" : "OFF") + "\n";
   d += "Vies H1/H4/D1: " + DoubleToString(g_bias, 2) + "  ->  " + (g_dir > 0 ? "COMPRA" : (g_dir < 0 ? "VENDA" : "SEM SINCRONIA")) + "\n";
   if(g_bestIdx >= 0)
      d += "TF de entrada: " + TFN[g_bestIdx] + "  score " + DoubleToString(g_bestScore, 0) + "  espaco livre " + DoubleToString(MathMin(g_bestRoom, 99.0), 1) + "x alvo\n";
   else
      d += "TF de entrada: nenhum (sem janela)\n";
   d += "Ordem: " + g_planTxt + "\n";
   d += "Spread: " + DoubleToString(spr / _Point, 0) + " pts (media " + DoubleToString(g_spreadEMA, 0) + ") | alvo US$ " + DoubleToString(InpTargetMoney, 2) +
        " = " + DoubleToString(TargetDist(InpLot), 2) + " de preco\n";
   d += "Dia: PL " + DoubleToString(g_dayPL, 2) + " | entradas " + IntegerToString(g_dayEntries) + " | perdas seguidas " + IntegerToString(g_consec) + "\n";
   d += "Posicoes " + IntegerToString(CountPos()) + " | pendentes " + IntegerToString(CountPend()) + " | flutuante " + DoubleToString(FloatingPL(), 2) + "\n";
   d += "STATUS: " + g_why + "\n";
   Comment(d);
}

void ExportState()
{
   if(!InpExport) return;
   int h = FileOpen("mtk_state.json", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE) return;
   string s = "{";
   s += "\"symbol\":\"" + _Symbol + "\",";
   s += "\"time\":\"" + TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS) + "\",";
   s += "\"auto\":" + (g_auto ? "true" : "false") + ",";
   s += "\"bias\":" + DoubleToString(g_bias, 3) + ",";
   s += "\"dir\":" + IntegerToString(g_dir) + ",";
   s += "\"tf\":\"" + (g_bestIdx >= 0 ? TFN[g_bestIdx] : "-") + "\",";
   s += "\"score\":" + DoubleToString(g_bestScore, 1) + ",";
   s += "\"plan\":\"" + g_planTxt + "\",";
   s += "\"status\":\"" + g_why + "\",";
   s += "\"day_pl\":" + DoubleToString(g_dayPL, 2) + ",";
   s += "\"floating\":" + DoubleToString(FloatingPL(), 2) + ",";
   s += "\"positions\":" + IntegerToString(CountPos());
   s += "}";
   FileWriteString(h, s);
   FileClose(h);
}

//==================== CICLO DO SCANNER =============================
void RunScan()
{
   bool all = true;
   for(int i = 0; i < 6; i++) { g_tf[i].ok = ScanTF(i); if(!g_tf[i].ok) all = false; }
   if(!all) { SetWhy("aguardando historico dos timeframes"); Dash(); return; }

   g_bias = 0.5 * g_tf[3].dirScore + 0.3 * g_tf[4].dirScore + 0.2 * g_tf[5].dirScore;
   g_dir  = (g_bias >= InpBiasMin) ? 1 : ((g_bias <= -InpBiasMin) ? -1 : 0);

   g_bestIdx = -1; g_bestScore = 0; g_bestRoom = 0;
   double td = TargetDist(InpLot);
   if(g_dir != 0)
   {
      for(int i = 0; i < 3; i++)
      {
         if(!UseTF(i)) continue;
         double rr = 0;
         double sc = ScoreEntry(i, g_dir, td, rr);
         if(sc > g_bestScore) { g_bestScore = sc; g_bestIdx = i; g_bestRoom = rr; }
      }
   }

   g_plan.ok = false;
   g_planTxt = "-";
   if(g_bestIdx >= 0 && BuildPlan(g_bestIdx, g_dir, g_plan)) g_planTxt = g_plan.txt;

   ManagePendings();
   UpdateDayStats();

   string why = "";
   bool can = CanTrade(why);
   if(!can) SetWhy(why);
   else if(g_dir == 0) SetWhy("sem sincronia entre H1/H4/D1");
   else if(g_bestIdx < 0) SetWhy("sem janela: nenhum TF de entrada passou (alinhamento ou espaco ate estrutura HTF)");
   else if(g_bestScore < InpMinScore) SetWhy("melhor TF " + TFN[g_bestIdx] + " com score " + DoubleToString(g_bestScore, 0) + " < minimo " + DoubleToString(InpMinScore, 0));
   else { SetWhy("OK - pronto para entrar"); TryEnter(); }

   if(g_why != g_whyPrev) { Print(InpTag, " STATUS: ", g_why); g_whyPrev = g_why; }
   DrawWindow();
   Dash();
   ExportState();
}

void FridayGuard()
{
   datetime now = TimeCurrent();
   if(now - g_lastFridayCheck < 60) return;
   g_lastFridayCheck = now;
   MqlDateTime dt;
   TimeToStruct(now, dt);
   if(dt.day_of_week == 5 && dt.hour >= InpFridayClose && (CountPos() > 0 || CountPend() > 0))
   {
      Print(InpTag, " sexta: fechando tudo");
      CloseAll();
   }
}

//==================== EVENTOS ======================================
int OnInit()
{
   if(!ParseWin(InpSess1, g_s1a, g_s1b)) { Print("Janela 1 invalida: use HH:MM-HH:MM"); return INIT_PARAMETERS_INCORRECT; }
   g_s2use = (InpUseSess2 && ParseWin(InpSess2, g_s2a, g_s2b));

   g_dayOK[0] = false; g_dayOK[1] = InpMon; g_dayOK[2] = InpTue; g_dayOK[3] = InpWed;
   g_dayOK[4] = InpThu; g_dayOK[5] = InpFri; g_dayOK[6] = false;

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpDeviation);

   for(int i = 0; i < 6; i++)
   {
      g_tf[i].hF = iMA(_Symbol, TFS[i], InpEMAFast, 0, MODE_EMA, PRICE_CLOSE);
      g_tf[i].hS = iMA(_Symbol, TFS[i], InpEMASlow, 0, MODE_EMA, PRICE_CLOSE);
      g_tf[i].hA = iATR(_Symbol, TFS[i], InpATRPeriod);
      g_tf[i].ok = false;
      if(g_tf[i].hF == INVALID_HANDLE || g_tf[i].hS == INVALID_HANDLE || g_tf[i].hA == INVALID_HANDLE)
      { Print("Falha ao criar indicadores em ", TFN[i]); return INIT_FAILED; }
   }
   g_auto = InpAuto;
   g_plan.ok = false;

   MakeBtn("MTK_BTN_AUTO",  "AUTO", InpBtnX, InpBtnY, clrSeaGreen);
   MakeBtn("MTK_BTN_CLOSE", "FECHAR TUDO", InpBtnX, InpBtnY + 30, clrDarkSlateGray);
   PaintButtons();

   string up = _Symbol;
   StringToUpper(up);
   if(StringFind(up, "XAU") < 0 && StringFind(up, "GOLD") < 0)
      Print(InpTag, " AVISO: simbolo nao parece ouro; o EA funciona (tudo e relativo ao ATR e ao alvo em US$), mas foi calibrado para XAUUSD.");
   Print(InpTag, " iniciado em ", _Symbol, " | alvo US$ ", DoubleToString(InpTargetMoney, 2), " = ", DoubleToString(TargetDist(InpLot), 2), " de preco com lote ", DoubleToString(InpLot, 2));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   for(int i = 0; i < 6; i++)
   {
      if(g_tf[i].hF != INVALID_HANDLE) IndicatorRelease(g_tf[i].hF);
      if(g_tf[i].hS != INVALID_HANDLE) IndicatorRelease(g_tf[i].hS);
      if(g_tf[i].hA != INVALID_HANDLE) IndicatorRelease(g_tf[i].hA);
   }
   ObjectsDeleteAll(0, "MTK_");
   Comment("");
}

void OnTick()
{
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;
   UpdateS10(tk);

   double spp = (tk.ask - tk.bid) / _Point;
   g_spreadEMA = (g_spreadEMA <= 0) ? spp : (g_spreadEMA * 0.998 + spp * 0.002);

   FridayGuard();

   if(tk.time_msc - g_lastTrailMsc >= InpTrailMs)
   {
      g_lastTrailMsc = tk.time_msc;
      ManagePositions();
   }
   if(TimeCurrent() - g_lastScan >= InpScanSec)
   {
      g_lastScan = TimeCurrent();
      RunScan();
   }
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   if(sparam == "MTK_BTN_AUTO")
   {
      g_auto = !g_auto;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      PaintButtons();
      Print(InpTag, " AUTO ", g_auto ? "ON" : "OFF");
   }
   else if(sparam == "MTK_BTN_CLOSE")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      CloseAll();
      Print(InpTag, " FECHAR TUDO acionado");
   }
   ChartRedraw();
}
//+------------------------------------------------------------------+
