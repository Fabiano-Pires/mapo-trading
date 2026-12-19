//+------------------------------------------------------------------+
//|                       SuperCockpit_Fusion_ByDeepSeek_16DEZ26.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                   SuperCockpit_Fusion.mq5        |
//|        Unificador: Matrioshka V18 + Tinga V4.13 + HFT Grid V2    |
//|                    + Boneca Russa Sessoes V6 (indicador)         |
//|        Modo de execucao: MANUAL ou RANDOM (token exclusivo)      |
//+------------------------------------------------------------------+
#property copyright "SuperCockpit Fusion"
#property version   "1.00"
#property strict

#include <Canvas\Canvas.mqh>
#include <Trade\Trade.mqh>

#define NBTN_MAX 220

//====================================================================
// 1. ENUMS DE CONTROLE
//====================================================================
enum ENUM_EXEC_MODE
  {
   EXEC_MANUAL = 0,   // Escolha manual (1 bot ON)
   EXEC_RANDOM = 1    // Sorteio por ciclo entre os bots ON
  };

enum ENUM_EXEC_BOT
  {
   BOT_NENHUM = 0,
   BOT_1      = 1,    // Matrioshka V18
   BOT_2      = 2,    // Tinga Fusion V4.13
   BOT_3      = 3     // HFT Grid Pro V2 (+ Sessoes V6 visual)
  };

//====================================================================
// 2. INPUTS GERAIS DO UNIFICADOR
//====================================================================
input group "=== 0. UNIFICADOR: MODO DE EXECUCAO ==="
input ENUM_EXEC_MODE InpExecMode      = EXEC_MANUAL; // Modo de execucao
input bool           InpExecBot1      = true;        // EXEC BOT1 (Matrioshka)
input bool           InpExecBot2      = false;       // EXEC BOT2 (Tinga)
input bool           InpExecBot3      = false;       // EXEC BOT3 (HFT Grid)
input bool           InpShowBot1      = true;        // SHOW BOT1 (canvas)
input bool           InpShowBot2      = true;        // SHOW BOT2 (canvas)
input bool           InpShowBot3      = true;        // SHOW BOT3 (sessoes/HFT visual)
input bool           InpAutoTradeOnInit = true;      // Auto trade ligado ao iniciar
input ulong          InpMagicBot1     = 20261818;    // Magic BOT1
input ulong          InpMagicBot2     = 37532;       // Magic BOT2
input ulong          InpMagicBot3     = 20260101;    // Magic BOT3
input int            InpTokenLiberaMs = 0;           // 0 = libera quando ciclo fecha (pos+pend=0)

//====================================================================
// 3. INPUTS BOT1 (Matrioshka V18) - resumo dos essenciais
//====================================================================
input group "=== 1. BOT1 MATRIOSHKA (essenciais) ==="
input ENUM_TIMEFRAMES InpB1_TF_Macro   = PERIOD_M15;
input int             InpB1_QtdCandles = 8;
input double          InpB1_MinScore   = 65.0;
input double          InpB1_Lote       = 0.01;
input double          InpB1_AlvoUSD    = 6.0;
input double          InpB1_StopUSD    = 6.0;
input int             InpB1_MaxPos     = 10;
input int             InpB1_Rajada     = 2;

//====================================================================
// 4. INPUTS BOT2 (Tinga Fusion V4.13) - resumo dos essenciais
//====================================================================
input group "=== 2. BOT2 TINGA (essenciais) ==="
input double InpB2_LotFix          = 0.02;
input int    InpB2_DistancePips    = 22;
input int    InpB2_ClosePips       = 20;
input int    InpB2_MaxOrders       = 8;
input double InpB2_BasketStopPct   = 6.0;
input double InpB2_DailyLossPct    = 5.0;
input bool   InpB2_UseSetasFilter  = true;
input bool   InpB2_UseAdaptiveSR   = true;
input bool   InpB2_UsePavioFilter  = true;

//====================================================================
// 5. INPUTS BOT3 (HFT Grid Pro V2) + VISUAL SESSOES V6
//====================================================================
input group "=== 3. BOT3 HFT GRID (essenciais) ==="
input int    InpB3_GridOrders      = 10;
input double InpB3_GridDistanceATR = 0.5;
input int    InpB3_ATRPeriod       = 14;
input double InpB3_TP_ATR          = 1.5;
input double InpB3_SL_ATR          = 1.0;
input double InpB3_LotSize         = 0.01;
input int    InpB3_MaxPositions    = 3;
input double InpB3_MaxSpreadPts    = 150.0;
input double InpB3_DailyLossPct    = 3.0;

input group "=== 4. BOT3 VISUAL: SESSOES V6 ==="
input bool   InpB3_MostrarHA     = true;
input bool   InpB3_MostrarSes    = true;
input bool   InpB3_MostrarPlano  = true;
input bool   InpB3_MostrarCVP    = false;
input bool   InpB3_MostrarSR     = true;
input bool   InpB3_TextoCandles  = true;
input int    InpB3_GMTServidor   = 3;

//====================================================================
// 6. ESTRUTURAS DE ESTADO
//====================================================================
struct ExecToken
  {
   bool            ativo;        // token preso a um bot
   ENUM_EXEC_BOT   dono;         // bot que detem o token
   datetime        desde;        // quando pegou
   int             ciclo;        // contador de ciclos
  };

struct BotRuntime
  {
   bool            show;         // SHOW BOTx
   bool            exec;         // EXEC BOTx
   ulong           magic;
   int             posAbertas;
   int             pendentes;
   double          lucroAberto;
   string          status;
  };

//====================================================================
// 7. GLOBAIS
//====================================================================
CTrade        g_trade;
ExecToken     g_token;
BotRuntime    g_bot[4];          // indice 1..3
ENUM_EXEC_MODE g_execMode;
bool          g_autoTrade      = true;
bool          g_manualWarned   = false;
string        g_globalStatus   = "INICIANDO";
datetime      g_lastTokenCheck = 0;
int           g_cicloAtual     = 0;

// prefixos de objetos por modulo (isolados)
string g_PfxB1  = "SCF_B1_";
string g_PfxB2  = "SCF_B2_";
string g_PfxB3  = "SCF_B3_";
string g_PfxUI  = "SCF_UI_";

//====================================================================
// 8. UTILITARIOS BASICOS
//====================================================================
string BotName(ENUM_EXEC_BOT b)
  {
   if(b == BOT_1) return "BOT1 Matrioshka";
   if(b == BOT_2) return "BOT2 Tinga";
   if(b == BOT_3) return "BOT3 HFT Grid";
   return "NENHUM";
  }

string BotShort(ENUM_EXEC_BOT b)
  {
   if(b == BOT_1) return "B1";
   if(b == BOT_2) return "B2";
   if(b == BOT_3) return "B3";
   return "--";
  }

ulong BotMagic(ENUM_EXEC_BOT b)
  {
   if(b == BOT_1) return g_bot[1].magic;
   if(b == BOT_2) return g_bot[2].magic;
   if(b == BOT_3) return g_bot[3].magic;
   return 0;
  }

double Clamp(double v, double lo, double hi)
  {
   if(v < lo) return lo;
   if(v > hi) return hi;
   return v;
  }

//====================================================================
// 9. CONTAGEM DE POSICOES / PENDENTES POR MAGIC
//====================================================================
int CountPosByMagic(ulong magic)
  {
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic) continue;
      c++;
     }
   return c;
  }

int CountPendByMagic(ulong magic)
  {
   int c = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != magic) continue;
      c++;
     }
   return c;
  }

double ProfitByMagic(ulong magic)
  {
   double s = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic) continue;
      s += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
   return s;
  }

void RefreshBotRuntime()
  {
   for(int i = 1; i <= 3; i++)
     {
      g_bot[i].posAbertas  = CountPosByMagic(g_bot[i].magic);
      g_bot[i].pendentes   = CountPendByMagic(g_bot[i].magic);
      g_bot[i].lucroAberto = ProfitByMagic(g_bot[i].magic);
     }
  }

//====================================================================
// 10. MOTOR DE EXECUCAO: TOKEN EXCLUSIVO + MANUAL/RANDOM
//====================================================================

// Quantos bots estao EXEC ON
int BotsExecOn()
  {
   int n = 0;
   if(g_bot[1].exec) n++;
   if(g_bot[2].exec) n++;
   if(g_bot[3].exec) n++;
   return n;
  }

// Verifica se o ciclo do token atual fechou (pos + pend = 0)
bool TokenCicloFechou()
  {
   if(!g_token.ativo) return false;
   ulong m = BotMagic(g_token.dono);
   if(m == 0) return true;
   return (CountPosByMagic(m) == 0 && CountPendByMagic(m) == 0);
  }

// Libera o token quando o ciclo fechou
void ChecarLiberacaoToken()
  {
   if(!g_token.ativo) return;
   bool fechou = TokenCicloFechou();
   bool porTempo = (InpTokenLiberaMs > 0 &&
                    (GetTickCount() - (ulong)g_token.desde * 1000) > (ulong)InpTokenLiberaMs);
   if(fechou || porTempo)
     {
      g_globalStatus = "TOKEN LIBERADO (" + BotShort(g_token.dono) + ")";
      g_token.ativo = false;
      g_token.dono  = BOT_NENHUM;
     }
  }

// Escolhe qual bot pega o token neste ciclo
ENUM_EXEC_BOT EscolherBotDoCiclo()
  {
   int n = BotsExecOn();
   if(n == 0) return BOT_NENHUM;

   // MANUAL: exige exatamente 1 EXEC ON
   if(g_execMode == EXEC_MANUAL)
     {
      if(n > 1)
        {
         if(!g_manualWarned)
           {
            g_manualWarned = true;
            g_globalStatus = "MANUAL: mais de 1 EXEC ON - bloqueado";
           }
         return BOT_NENHUM;
        }
      g_manualWarned = false;
      if(g_bot[1].exec) return BOT_1;
      if(g_bot[2].exec) return BOT_2;
      if(g_bot[3].exec) return BOT_3;
      return BOT_NENHUM;
     }

   // RANDOM: sorteia entre os EXEC ON
   int cand[3];
   int k = 0;
   if(g_bot[1].exec) cand[k++] = 1;
   if(g_bot[2].exec) cand[k++] = 2;
   if(g_bot[3].exec) cand[k++] = 3;
   if(k == 0) return BOT_NENHUM;
   int pick = cand[MathRand() % k];
   if(pick == 1) return BOT_1;
   if(pick == 2) return BOT_2;
   return BOT_3;
  }

// Pode o bot b executar agora?
bool PodeExecutar(ENUM_EXEC_BOT b)
  {
   if(!g_autoTrade) return false;
   if(!g_bot[(int)b].exec) return false;
   if(g_token.ativo && g_token.dono != b) return false;
   // se token livre, pega para si
   if(!g_token.ativo)
     {
      g_token.ativo  = true;
      g_token.dono   = b;
      g_token.desde  = TimeCurrent();
      g_token.ciclo  = ++g_cicloAtual;
      g_globalStatus = "TOKEN -> " + BotShort(b);
     }
   return (g_token.dono == b);
  }

// Chamado antes de qualquer disparo real
bool AutorizarDisparo(ENUM_EXEC_BOT b)
  {
   ChecarLiberacaoToken();
   if(!PodeExecutar(b)) return false;
   return true;
  }

//====================================================================
// 11. INICIALIZACAO DO MOTOR
//====================================================================
void InitEngine()
  {
   g_execMode = InpExecMode;
   g_autoTrade = InpAutoTradeOnInit;

   g_bot[1].magic = InpMagicBot1;
   g_bot[2].magic = InpMagicBot2;
   g_bot[3].magic = InpMagicBot3;

   g_bot[1].show = InpShowBot1;
   g_bot[2].show = InpShowBot2;
   g_bot[3].show = InpShowBot3;

   g_bot[1].exec = InpExecBot1;
   g_bot[2].exec = InpExecBot2;
   g_bot[3].exec = InpExecBot3;

   g_bot[1].status = "OK";
   g_bot[2].status = "OK";
   g_bot[3].status = "OK";

   g_token.ativo = false;
   g_token.dono  = BOT_NENHUM;
   g_token.ciclo = 0;
   g_cicloAtual  = 0;

   MathSrand((int)TimeCurrent());
   RefreshBotRuntime();
  }
  
  //====================================================================
// 12. MODULO BOT1 - MATRIOSHKA V18 (canvas + matriz 0-100%)
//====================================================================
CCanvas g_cvB1;
int     g_b1_hEMA20, g_b1_hEMA50, g_b1_hEMA200, g_b1_hATR, g_b1_hAI;
double  g_b1_buyScore = 0, g_b1_sellScore = 0;
string  g_b1_veredito = "AGUARDANDO";
color   g_b1_vereditoCor = clrSilver;
datetime g_b1_lastBarTrade = 0;
int     g_b1_tfIdx = 2; // M15
double  g_b1_lote = 0.01;

// Pesos dos 10 modulos (0-20)
int g_b1_w[10] = {15,10,10,15,5,15,10,5,10,5};

ENUM_TIMEFRAMES B1_TF()
  {
   ENUM_TIMEFRAMES tf[9] = {PERIOD_M1,PERIOD_M5,PERIOD_M15,PERIOD_M30,
                            PERIOD_H1,PERIOD_H4,PERIOD_D1,PERIOD_W1,PERIOD_MN1};
   return tf[MathMax(0, MathMin(8, g_b1_tfIdx))];
  }

string B1_TFName()
  {
   string s = EnumToString(B1_TF());
   StringReplace(s, "PERIOD_", "");
   return s;
  }

bool B1_Init()
  {
   ENUM_TIMEFRAMES tf = B1_TF();
   g_b1_hEMA20  = iMA(_Symbol, tf, 20, 0, MODE_EMA, PRICE_CLOSE);
   g_b1_hEMA50  = iMA(_Symbol, tf, 50, 0, MODE_EMA, PRICE_CLOSE);
   g_b1_hEMA200 = iMA(_Symbol, tf, 200, 0, MODE_EMA, PRICE_CLOSE);
   g_b1_hATR    = iATR(_Symbol, tf, 14);
   g_b1_hAI     = iMA(_Symbol, tf, 21, 0, MODE_SMMA, PRICE_MEDIAN);
   g_b1_lote    = InpB1_Lote;
   if(g_b1_hEMA20 == INVALID_HANDLE) return false;
   g_cvB1.CreateBitmapLabel(0, 0, g_PfxB1 + "CV", 2, 2, 800, 500, COLOR_FORMAT_ARGB_NORMALIZE);
   return true;
  }

void B1_Deinit()
  {
   g_cvB1.Destroy();
   ObjectsDeleteAll(0, g_PfxB1);
   if(g_b1_hEMA20  != INVALID_HANDLE) IndicatorRelease(g_b1_hEMA20);
   if(g_b1_hEMA50  != INVALID_HANDLE) IndicatorRelease(g_b1_hEMA50);
   if(g_b1_hEMA200 != INVALID_HANDLE) IndicatorRelease(g_b1_hEMA200);
   if(g_b1_hATR    != INVALID_HANDLE) IndicatorRelease(g_b1_hATR);
   if(g_b1_hAI     != INVALID_HANDLE) IndicatorRelease(g_b1_hAI);
  }

//--- Matriz de decisao 0-100%
void B1_UpdateMatrix()
  {
   MqlRates r[]; ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, B1_TF(), 0, 20, r) < 15) return;

   double e20[], e50[], e200[], atr[], aima[];
   ArraySetAsSeries(e20, true); ArraySetAsSeries(e50, true);
   ArraySetAsSeries(e200, true); ArraySetAsSeries(atr, true);
   ArraySetAsSeries(aima, true);
   CopyBuffer(g_b1_hEMA20, 0, 0, 3, e20);
   CopyBuffer(g_b1_hEMA50, 0, 0, 3, e50);
   CopyBuffer(g_b1_hEMA200, 0, 0, 3, e200);
   CopyBuffer(g_b1_hATR, 0, 0, 8, atr);
   CopyBuffer(g_b1_hAI, 0, 0, 5, aima);

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double bPts[10], sPts[10];

   // [01] Boneca macro
   if(r[0].close > r[0].open) { bPts[0] = g_b1_w[0]; sPts[0] = 0; }
   else                       { bPts[0] = 0; sPts[0] = g_b1_w[0]; }

   // [02] EMAs
   if(bid > e20[0] && e20[0] > e50[0])      { bPts[1] = g_b1_w[1]; sPts[1] = 0; }
   else if(bid < e20[0] && e20[0] < e50[0]) { bPts[1] = 0; sPts[1] = g_b1_w[1]; }
   else                                     { bPts[1] = g_b1_w[1]*0.4; sPts[1] = g_b1_w[1]*0.4; }

   // [03] Radar MTF (simplificado: bid vs EMA20/50/200/AI)
   int bull = (bid > e20[0]) + (bid > e50[0]) + (bid > e200[0]) + (bid > aima[0]);
   bPts[2] = g_b1_w[2] * (bull / 4.0);
   sPts[2] = g_b1_w[2] * ((4 - bull) / 4.0);

   // [04] Pressao vol %
   double rng = MathMax(_Point, r[0].high - r[0].low);
   double bPct = Clamp(((r[0].close - r[0].low) / rng) * 100.0, 5.0, 95.0);
   bPts[3] = (bPct >= 55.0) ? g_b1_w[3] : g_b1_w[3] * (bPct/100.0);
   sPts[3] = (100.0-bPct >= 55.0) ? g_b1_w[3] : g_b1_w[3] * ((100.0-bPct)/100.0);

   // [05] Anti-inercia ATR
   double atrMed = (atr[1]+atr[2]+atr[3]+atr[4])/4.0;
   bool inercia = (atr[0] < atrMed * 0.65);
   bPts[4] = inercia ? 0 : g_b1_w[4];
   sPts[4] = inercia ? 0 : g_b1_w[4];

   // [06] UT Bot HA (simplificado via AI_MA)
   bool utUp = (r[0].close > aima[0] - 1.8*atr[0]*0.2);
   bPts[5] = utUp ? g_b1_w[5] : 0;
   sPts[5] = !utUp ? g_b1_w[5] : 0;

   // [07] FVG / SMC
   bool fvgUp = (r[1].low > r[3].high), fvgDn = (r[1].high < r[3].low);
   bPts[6] = fvgUp ? g_b1_w[6] : (fvgDn ? 0 : g_b1_w[6]*0.5);
   sPts[6] = fvgDn ? g_b1_w[6] : (fvgUp ? 0 : g_b1_w[6]*0.5);

   // [08] Trilho AI_MA
   bPts[7] = (bid > aima[0]) ? g_b1_w[7] : 0;
   sPts[7] = (bid < aima[0]) ? g_b1_w[7] : 0;

   // [09] Micro 10s (usa direcao simplificada do ultimo candle)
   bool microUp = (r[0].close > r[0].open);
   bPts[8] = microUp ? g_b1_w[8] : 0;
   sPts[8] = !microUp ? g_b1_w[8] : 0;

   // [10] Spread
   long spr = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   bool sprOk = (spr <= 500);
   bPts[9] = sprOk ? g_b1_w[9] : 0;
   sPts[9] = sprOk ? g_b1_w[9] : 0;

   double totW = 0, sumB = 0, sumS = 0;
   for(int i = 0; i < 10; i++) { totW += g_b1_w[i]; sumB += bPts[i]; sumS += sPts[i]; }
   g_b1_buyScore  = (totW > 0) ? (sumB/totW)*100.0 : 0;
   g_b1_sellScore = (totW > 0) ? (sumS/totW)*100.0 : 0;

   if(g_b1_buyScore >= InpB1_MinScore && g_b1_buyScore > g_b1_sellScore)
     { g_b1_veredito = StringFormat("COMPRA %.0f%%", g_b1_buyScore); g_b1_vereditoCor = clrLime; }
   else if(g_b1_sellScore >= InpB1_MinScore && g_b1_sellScore > g_b1_buyScore)
     { g_b1_veredito = StringFormat("VENDA %.0f%%", g_b1_sellScore); g_b1_vereditoCor = clrTomato; }
   else
     { g_b1_veredito = StringFormat("AGUARDA (C:%.0f V:%.0f)", g_b1_buyScore, g_b1_sellScore);
       g_b1_vereditoCor = clrGold; }
  }

//--- Distancia em USD -> preco
double B1_DistUSD(double lot, double usd)
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0 || ts <= 0 || lot <= 0) return _Point * 300;
   return (usd / (lot * tv)) * ts;
  }

//--- Abre ordem BOT1 (passa pelo token)
bool B1_AbrirOrdem(bool buy)
  {
   if(!AutorizarDisparo(BOT_1)) return false;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double entry = buy ? ask : bid;
   double slDist = B1_DistUSD(g_b1_lote, InpB1_StopUSD);
   double tpDist = B1_DistUSD(g_b1_lote, InpB1_AlvoUSD);
   double sl = NormalizeDouble(buy ? entry - slDist : entry + slDist, _Digits);
   double tp = NormalizeDouble(buy ? entry + tpDist : entry - tpDist, _Digits);

   g_trade.SetExpertMagicNumber(g_bot[1].magic);
   g_trade.SetTypeFillingBySymbol(_Symbol);
   bool ok = buy ? g_trade.Buy(g_b1_lote, _Symbol, 0, sl, tp, "BOT1_BUY")
                 : g_trade.Sell(g_b1_lote, _Symbol, 0, sl, tp, "BOT1_SELL");
   if(ok) g_bot[1].status = buy ? "COMPRA EXEC" : "VENDA EXEC";
   return ok;
  }

//--- Execucao automatica BOT1
void B1_Executar()
  {
   if(!g_bot[1].exec) return;
   int pos = CountPosByMagic(g_bot[1].magic);
   if(pos >= InpB1_MaxPos) { g_bot[1].status = "LIMITE POS"; return; }

   datetime barNow = iTime(_Symbol, B1_TF(), 0);
   bool novoCandle = (barNow != g_b1_lastBarTrade);

   if(novoCandle && g_b1_buyScore >= InpB1_MinScore && g_b1_buyScore > g_b1_sellScore)
     {
      int qtd = MathMin(InpB1_MaxPos - pos, InpB1_Rajada);
      for(int i = 0; i < qtd; i++) B1_AbrirOrdem(true);
      g_b1_lastBarTrade = barNow;
      return;
     }
   if(novoCandle && g_b1_sellScore >= InpB1_MinScore && g_b1_sellScore > g_b1_buyScore)
     {
      int qtd = MathMin(InpB1_MaxPos - pos, InpB1_Rajada);
      for(int i = 0; i < qtd; i++) B1_AbrirOrdem(false);
      g_b1_lastBarTrade = barNow;
      return;
     }
  }

//--- Render BOT1 (canvas simplificado: matriz + veredito)
void B1_Render(int W, int H)
  {
   if(!g_bot[1].show) { g_cvB1.Erase(ColorToARGB(clrNONE, 0)); g_cvB1.Update(); return; }
   g_cvB1.Erase(ColorToARGB(C'11,15,22', 255));
   g_cvB1.Rectangle(0, 0, W-1, H-1, ColorToARGB(C'65,80,105', 255));

   g_cvB1.FontSet("Segoe UI", 11, FW_BOLD);
   g_cvB1.TextOut(10, 8, "BOT1 MATRIOSHKA | " + _Symbol + " | " + B1_TFName(),
                  ColorToARGB(clrDeepSkyBlue, 255));

   g_cvB1.FontSet("Segoe UI", 10, FW_NORMAL);
   g_cvB1.TextOut(10, 32, StringFormat("Score COMPRA: %.1f%%   |   Score VENDA: %.1f%%",
                  g_b1_buyScore, g_b1_sellScore), ColorToARGB(clrWhiteSmoke, 255));
   g_cvB1.TextOut(10, 52, "Veredito: " + g_b1_veredito, ColorToARGB(g_b1_vereditoCor, 255));
   g_cvB1.TextOut(10, 72, StringFormat("Pos: %d/%d | Lote: %.2f | Lucro: %+.2f | %s",
                  g_bot[1].posAbertas, InpB1_MaxPos, g_b1_lote,
                  g_bot[1].lucroAberto, g_bot[1].status),
                  ColorToARGB(g_bot[1].lucroAberto >= 0 ? clrLime : clrTomato, 255));

   // Barra de score
   int barW = W - 40;
   int bFill = (int)(barW * (g_b1_buyScore / 100.0));
   g_cvB1.FillRectangle(20, 100, 20 + barW, 118, ColorToARGB(C'30,40,55', 255));
   g_cvB1.FillRectangle(20, 100, 20 + bFill, 118, ColorToARGB(C'22,163,74', 255));
   g_cvB1.TextOut(24, 102, StringFormat("COMPRA %.0f%%", g_b1_buyScore), ColorToARGB(clrWhite, 255));

   int sFill = (int)(barW * (g_b1_sellScore / 100.0));
   g_cvB1.FillRectangle(20, 122, 20 + barW, 140, ColorToARGB(C'30,40,55', 255));
   g_cvB1.FillRectangle(20, 122, 20 + sFill, 140, ColorToARGB(C'220,38,38', 255));
   g_cvB1.TextOut(24, 124, StringFormat("VENDA %.0f%%", g_b1_sellScore), ColorToARGB(clrWhite, 255));

   g_cvB1.Update();
  }
  
  //====================================================================
// 13. MODULO BOT2 - TINGA FUSION V4.13 (cockpit + cesta + filtros)
//====================================================================
CCanvas g_cvB2;
int     g_b2_hEMAfast, g_b2_hEMAslow, g_b2_hATR;
double  g_b2_pip = 0.0;
bool    g_b2_autoOn = true;
datetime g_b2_lastBar = 0;

// Telemetria simplificada
struct B2Tel
  {
   double emaFast, emaSlow, atr;
   double buyerForce, sellerForce;
   double nearestSup, nearestRes;
   double supDistPips, resDistPips;
   bool   gateEma, gateSetas, gateSR, gatePavio;
   string lastReason;
  };
B2Tel g_b2_tel;

bool B2_Init()
  {
   g_b2_hEMAfast = iMA(_Symbol, PERIOD_CURRENT, 5, 0, MODE_EMA, PRICE_CLOSE);
   g_b2_hEMAslow = iMA(_Symbol, PERIOD_CURRENT, 12, 0, MODE_EMA, PRICE_CLOSE);
   g_b2_hATR     = iATR(_Symbol, PERIOD_CURRENT, 14);
   if(g_b2_hEMAfast == INVALID_HANDLE) return false;
   g_b2_pip = _Point * (Digits() == 3 || Digits() == 5 ? 10.0 : 1.0);
   g_cvB2.CreateBitmapLabel(0, 0, g_PfxB2 + "CV", 804, 2, 400, 600, COLOR_FORMAT_ARGB_NORMALIZE);
   return true;
  }

void B2_Deinit()
  {
   g_cvB2.Destroy();
   ObjectsDeleteAll(0, g_PfxB2);
   if(g_b2_hEMAfast != INVALID_HANDLE) IndicatorRelease(g_b2_hEMAfast);
   if(g_b2_hEMAslow != INVALID_HANDLE) IndicatorRelease(g_b2_hEMAslow);
   if(g_b2_hATR     != INVALID_HANDLE) IndicatorRelease(g_b2_hATR);
  }

//--- Atualiza telemetria (EMA, ATR, forca, S/R simplificado)
void B2_UpdateTelemetry()
  {
   double ef[], es[], atr[];
   ArraySetAsSeries(ef, true); ArraySetAsSeries(es, true); ArraySetAsSeries(atr, true);
   if(CopyBuffer(g_b2_hEMAfast, 0, 0, 2, ef) < 2) return;
   if(CopyBuffer(g_b2_hEMAslow, 0, 0, 2, es) < 2) return;
   if(CopyBuffer(g_b2_hATR,     0, 0, 2, atr) < 2) return;

   g_b2_tel.emaFast = ef[0];
   g_b2_tel.emaSlow = es[0];
   g_b2_tel.atr     = atr[0];

   MqlRates r[]; ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, PERIOD_CURRENT, 0, 5, r) >= 5)
     {
      double rng = MathMax(_Point, r[0].high - r[0].low);
      double bPct = Clamp(((r[0].close - r[0].low)/rng)*100.0, 5.0, 95.0);
      g_b2_tel.buyerForce  = bPct;
      g_b2_tel.sellerForce = 100.0 - bPct;
     }

   // S/R simples: maxima/minima das ultimas 100 barras
   int lookback = 100;
   int hi = iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, lookback, 1);
   int lo = iLowest(_Symbol, PERIOD_CURRENT, MODE_LOW, lookback, 1);
   if(hi >= 0 && lo >= 0)
     {
      g_b2_tel.nearestRes = iHigh(_Symbol, PERIOD_CURRENT, hi);
      g_b2_tel.nearestSup = iLow(_Symbol, PERIOD_CURRENT, lo);
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      g_b2_tel.resDistPips = MathMax(0.0, (g_b2_tel.nearestRes - bid) / g_b2_pip);
      g_b2_tel.supDistPips = MathMax(0.0, (bid - g_b2_tel.nearestSup) / g_b2_pip);
     }

   // Gates simplificados
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   g_b2_tel.gateEma   = (MathAbs(g_b2_tel.emaFast - g_b2_tel.emaSlow) > 7 * g_b2_pip);
   g_b2_tel.gateSetas = (g_b2_tel.buyerForce >= 60.0 || g_b2_tel.sellerForce >= 60.0);
   g_b2_tel.gateSR    = (g_b2_tel.supDistPips >= 18 || g_b2_tel.resDistPips >= 18);
   g_b2_tel.gatePavio = true; // simplificado nesta versao
  }

//--- Sinal BOT2: compra se EMA fast > slow + forca compra + gates OK
int B2_Sinal()
  {
   if(!g_b2_tel.gateEma || !g_b2_tel.gateSetas || !g_b2_tel.gateSR) return 0;
   if(g_b2_tel.emaFast > g_b2_tel.emaSlow && g_b2_tel.buyerForce >= 60.0) return 1;
   if(g_b2_tel.emaFast < g_b2_tel.emaSlow && g_b2_tel.sellerForce >= 60.0) return -1;
   return 0;
  }

//--- Abre ordem BOT2 (passa pelo token)
bool B2_AbrirOrdem(bool buy)
  {
   if(!AutorizarDisparo(BOT_2)) return false;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double entry = buy ? ask : bid;
   double dist = InpB2_DistancePips * g_b2_pip;
   double sl = NormalizeDouble(buy ? entry - dist : entry + dist, _Digits);
   double tp = NormalizeDouble(buy ? entry + InpB2_ClosePips * g_b2_pip
                                   : entry - InpB2_ClosePips * g_b2_pip, _Digits);

   g_trade.SetExpertMagicNumber(g_bot[2].magic);
   g_trade.SetTypeFillingBySymbol(_Symbol);
   bool ok = buy ? g_trade.Buy(InpB2_LotFix, _Symbol, 0, sl, tp, "BOT2_BUY")
                 : g_trade.Sell(InpB2_LotFix, _Symbol, 0, sl, tp, "BOT2_SELL");
   if(ok) g_bot[2].status = buy ? "COMPRA EXEC" : "VENDA EXEC";
   return ok;
  }

//--- Execucao automatica BOT2
void B2_Executar()
  {
   if(!g_bot[2].exec || !g_b2_autoOn) return;
   int pos = CountPosByMagic(g_bot[2].magic);
   if(pos >= InpB2_MaxOrders) { g_bot[2].status = "LIMITE POS"; return; }

   datetime bar = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(bar == g_b2_lastBar) return;

   int sinal = B2_Sinal();
   if(sinal == 0) { g_bot[2].status = "SEM SINAL"; return; }
   if(B2_AbrirOrdem(sinal > 0)) g_b2_lastBar = bar;
  }

//--- Protecoes da cesta BOT2 (stop global em USD simplificado)
void B2_ProtegerCesta()
  {
   int pos = CountPosByMagic(g_bot[2].magic);
   if(pos == 0) return;
   double pl = ProfitByMagic(g_bot[2].magic);
   double limite = -AccountInfoDouble(ACCOUNT_BALANCE) * InpB2_BasketStopPct / 100.0;
   if(pl <= limite)
     {
      // fecha todas do BOT2
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong tk = PositionGetTicket(i);
         if(tk == 0) continue;
         if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
         if((ulong)PositionGetInteger(POSITION_MAGIC) != g_bot[2].magic) continue;
         g_trade.PositionClose(tk);
        }
      g_bot[2].status = "STOP CESTA";
     }
  }

//--- Render BOT2 (painel direito simplificado)
void B2_Render(int W, int H)
  {
   if(!g_bot[2].show) { g_cvB2.Erase(ColorToARGB(clrNONE, 0)); g_cvB2.Update(); return; }
   g_cvB2.Erase(ColorToARGB(C'12,16,22', 255));
   g_cvB2.Rectangle(0, 0, W-1, H-1, ColorToARGB(C'48,60,76', 255));

   g_cvB2.FontSet("Segoe UI", 10, FW_BOLD);
   g_cvB2.TextOut(10, 8, "BOT2 TINGA | " + _Symbol, ColorToARGB(clrGold, 255));

   g_cvB2.FontSet("Segoe UI", 9, FW_NORMAL);
   int y = 32;
   g_cvB2.TextOut(10, y, StringFormat("EMA fast %.5f | slow %.5f", g_b2_tel.emaFast, g_b2_tel.emaSlow),
                  ColorToARGB(clrWhiteSmoke, 255)); y += 16;
   g_cvB2.TextOut(10, y, StringFormat("ATR %.5f | pip %.5f", g_b2_tel.atr, g_b2_pip),
                  ColorToARGB(clrWhiteSmoke, 255)); y += 16;
   g_cvB2.TextOut(10, y, StringFormat("Compra %.0f%% | Venda %.0f%%",
                  g_b2_tel.buyerForce, g_b2_tel.sellerForce),
                  ColorToARGB(clrDeepSkyBlue, 255)); y += 16;
   g_cvB2.TextOut(10, y, StringFormat("Sup %.5f (%.0f p) | Res %.5f (%.0f p)",
                  g_b2_tel.nearestSup, g_b2_tel.supDistPips,
                  g_b2_tel.nearestRes, g_b2_tel.resDistPips),
                  ColorToARGB(clrSilver, 255)); y += 20;

   g_cvB2.TextOut(10, y, StringFormat("Gate EMA:%s SETAS:%s SR:%s PAVIO:%s",
                  g_b2_tel.gateEma?"OK":"--",
                  g_b2_tel.gateSetas?"OK":"--",
                  g_b2_tel.gateSR?"OK":"--",
                  g_b2_tel.gatePavio?"OK":"--"),
                  ColorToARGB(clrLightSteelBlue, 255)); y += 20;

   g_cvB2.TextOut(10, y, StringFormat("Pos: %d/%d | Lucro: %+.2f | %s",
                  g_bot[2].posAbertas, InpB2_MaxOrders,
                  g_bot[2].lucroAberto, g_bot[2].status),
                  ColorToARGB(g_bot[2].lucroAberto >= 0 ? clrLime : clrTomato, 255));
   g_cvB2.Update();
  }
  
  //====================================================================
// 14. MODULO BOT3 - HFT GRID PRO V2 + VISUAL SESSOES V6
//====================================================================
int     g_b3_hATR = INVALID_HANDLE;
int     g_b3_hEMA = INVALID_HANDLE;
double  g_b3_atr[], g_b3_ema[];
datetime g_b3_lastBar = 0;
string  g_b3_motivo = "INICIO";

//--- Sessoes V6 (visual) — configuracoes basicas
bool    g_b3_mostrarHA    = true;
bool    g_b3_mostrarSes   = true;
bool    g_b3_mostrarPlano = true;
bool    g_b3_mostrarCVP   = false;
bool    g_b3_mostrarSR    = true;
bool    g_b3_textoCandles = true;
int     g_b3_gmtServidor  = 3;

// buffers HA + setas (desenhados como objetos, nao como buffers de indicador)
double  g_b3_haO[], g_b3_haH[], g_b3_haL[], g_b3_haC[], g_b3_atrBuf[], g_b3_trail[];
double  g_b3_emaH[];

//--- Inicializacao BOT3
bool B3_Init()
  {
   g_b3_hATR = iATR(_Symbol, PERIOD_CURRENT, InpB3_ATRPeriod);
   g_b3_hEMA = iMA(_Symbol, PERIOD_CURRENT, 50, 0, MODE_EMA, PRICE_CLOSE);
   if(g_b3_hATR == INVALID_HANDLE || g_b3_hEMA == INVALID_HANDLE) return false;
   ArraySetAsSeries(g_b3_atr, true);
   ArraySetAsSeries(g_b3_ema, true);
   g_b3_mostrarHA    = InpB3_MostrarHA;
   g_b3_mostrarSes   = InpB3_MostrarSes;
   g_b3_mostrarPlano = InpB3_MostrarPlano;
   g_b3_mostrarCVP   = InpB3_MostrarCVP;
   g_b3_mostrarSR    = InpB3_MostrarSR;
   g_b3_textoCandles = InpB3_TextoCandles;
   g_b3_gmtServidor  = InpB3_GMTServidor;
   return true;
  }

void B3_Deinit()
  {
   ObjectsDeleteAll(0, g_PfxB3);
   if(g_b3_hATR != INVALID_HANDLE) IndicatorRelease(g_b3_hATR);
   if(g_b3_hEMA != INVALID_HANDLE) IndicatorRelease(g_b3_hEMA);
  }

//--- Spread real em pontos
double B3_SpreadPts()
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0 || ask <= bid) return 0.0;
   return (ask - bid) / _Point;
  }

double B3_DistanciaMinima()
  {
   double stops = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minimo = MathMax(stops, B3_SpreadPts()) + 20.0;
   return minimo * _Point;
  }

//--- Resultado fechado do dia para o magic do BOT3
double B3_ResultadoHoje()
  {
   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   datetime ini = StructToTime(dt);
   if(!HistorySelect(ini, TimeCurrent())) return 0.0;
   double total = 0.0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong tk = HistoryDealGetTicket(i);
      if(tk == 0) continue;
      if(HistoryDealGetInteger(tk, DEAL_MAGIC) != (long)g_bot[3].magic) continue;
      if(HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
      if((ENUM_DEAL_ENTRY)HistoryDealGetInteger(tk, DEAL_ENTRY) != DEAL_ENTRY_OUT) continue;
      total += HistoryDealGetDouble(tk, DEAL_PROFIT)
             + HistoryDealGetDouble(tk, DEAL_SWAP)
             + HistoryDealGetDouble(tk, DEAL_COMMISSION);
     }
   return total;
  }

//--- Cancela pendentes do BOT3
void B3_CancelarPendentes()
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != g_bot[3].magic) continue;
      g_trade.OrderDelete(tk);
     }
  }

bool B3_NivelExiste(const double preco, const ENUM_ORDER_TYPE tipo, const double tol)
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != g_bot[3].magic) continue;
      if((ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE) != tipo) continue;
      if(MathAbs(OrderGetDouble(ORDER_PRICE_OPEN) - preco) < tol) return true;
     }
   return false;
  }

//--- Coloca escada de pendentes (passa pelo token)
void B3_ColocarEscada(const double atr, const double spPts)
  {
   if(!AutorizarDisparo(BOT_3)) { g_b3_motivo = "TOKEN COM OUTRO BOT"; return; }

   double minDist  = B3_DistanciaMinima();
   double gridDist = MathMax(atr * InpB3_GridDistanceATR, minDist);
   double tpDist   = MathMax(atr * InpB3_TP_ATR, 4.0 * spPts * _Point);
   double slDist   = MathMax(atr * InpB3_SL_ATR, 2.0 * spPts * _Point);

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0) return;

   int trend = 0;
   double fech = iClose(_Symbol, PERIOD_CURRENT, 1);
   if(fech > g_b3_ema[1]) trend = 1;
   else if(fech < g_b3_ema[1]) trend = -1;

   double tol = gridDist * 0.5;

   // Recolhe niveis que sairam da escada
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != g_bot[3].magic) continue;
      ENUM_ORDER_TYPE ot = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      double op = OrderGetDouble(ORDER_PRICE_OPEN);
      bool manter = false;
      for(int k = 1; k <= InpB3_GridOrders; k++)
        {
         if(ot == ORDER_TYPE_BUY_STOP && trend >= 0 && MathAbs(op - (ask + k*gridDist)) < tol) { manter = true; break; }
         if(ot == ORDER_TYPE_SELL_STOP && trend <= 0 && MathAbs(op - (bid - k*gridDist)) < tol) { manter = true; break; }
        }
      if(!manter) g_trade.OrderDelete(tk);
     }

   g_trade.SetExpertMagicNumber(g_bot[3].magic);
   g_trade.SetTypeFillingBySymbol(_Symbol);
   int colocadas = 0;
   for(int k = 1; k <= InpB3_GridOrders; k++)
     {
      if(CountPendByMagic(g_bot[3].magic) >= InpB3_GridOrders) break;
      if(trend >= 0)
        {
         double preco = NormalizeDouble(ask + k*gridDist, _Digits);
         if(!B3_NivelExiste(preco, ORDER_TYPE_BUY_STOP, tol))
           {
            double sl = NormalizeDouble(preco - slDist, _Digits);
            double tp = NormalizeDouble(preco + tpDist, _Digits);
            if(g_trade.BuyStop(InpB3_LotSize, preco, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "BOT3_BUY")) colocadas++;
           }
        }
      if(trend <= 0)
        {
         double preco = NormalizeDouble(bid - k*gridDist, _Digits);
         if(!B3_NivelExiste(preco, ORDER_TYPE_SELL_STOP, tol))
           {
            double sl = NormalizeDouble(preco + slDist, _Digits);
            double tp = NormalizeDouble(preco - tpDist, _Digits);
            if(g_trade.SellStop(InpB3_LotSize, preco, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "BOT3_SELL")) colocadas++;
           }
        }
     }
   g_b3_motivo = StringFormat("ESCADA %d (trend %+d)", colocadas, trend);
   g_bot[3].status = g_b3_motivo;
  }

//--- Execucao automatica BOT3
void B3_Executar()
  {
   if(!g_bot[3].exec) return;
   double sp = B3_SpreadPts();
   if(sp <= 0.0) { g_b3_motivo = "SPREAD ZERADO"; return; }
   if(sp > InpB3_MaxSpreadPts) { g_b3_motivo = "SPREAD ALTO"; return; }

   double hoje = B3_ResultadoHoje();
   if(InpB3_DailyLossPct > 0.0)
     {
      double limite = -AccountInfoDouble(ACCOUNT_BALANCE) * InpB3_DailyLossPct / 100.0;
      if(hoje <= limite) { B3_CancelarPendentes(); g_b3_motivo = "PERDA DIA"; return; }
     }

   if(CopyBuffer(g_b3_hATR, 0, 0, 2, g_b3_atr) < 2) return;
   if(CopyBuffer(g_b3_hEMA, 0, 0, 2, g_b3_ema) < 2) return;
   double atr = g_b3_atr[1];
   if(atr <= 0.0) return;

   int pos = CountPosByMagic(g_bot[3].magic);
   if(pos >= InpB3_MaxPositions) { B3_CancelarPendentes(); g_b3_motivo = "MAX POS"; return; }

   datetime barra = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(barra == g_b3_lastBar) return;
   g_b3_lastBar = barra;

   B3_ColocarEscada(atr, sp);
  }

//====================================================================
// 15. VISUAL BOT3: SESSOES V6 (HA, setas, sessoes, POC, plano)
//====================================================================

//--- Helpers de objeto (prefixo B3)
void B3_Ln(const string nm, datetime t1, double p1, datetime t2, double p2,
           color c, ENUM_LINE_STYLE st = STYLE_SOLID, int w = 1)
  {
   string full = g_PfxB3 + nm;
   if(ObjectFind(0, full) < 0) ObjectCreate(0, full, OBJ_TREND, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, full, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, full, OBJPROP_PRICE, 0, p1);
   ObjectSetInteger(0, full, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, full, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, full, OBJPROP_COLOR, c);
   ObjectSetInteger(0, full, OBJPROP_STYLE, st);
   ObjectSetInteger(0, full, OBJPROP_WIDTH, w);
   ObjectSetInteger(0, full, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, full, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, full, OBJPROP_HIDDEN, true);
  }

void B3_VLine(const string nm, datetime t, color c, ENUM_LINE_STYLE st)
  {
   string full = g_PfxB3 + nm;
   if(ObjectFind(0, full) < 0) ObjectCreate(0, full, OBJ_VLINE, 0, t, 0);
   ObjectSetInteger(0, full, OBJPROP_TIME, 0, t);
   ObjectSetInteger(0, full, OBJPROP_COLOR, c);
   ObjectSetInteger(0, full, OBJPROP_STYLE, st);
   ObjectSetInteger(0, full, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, full, OBJPROP_BACK, true);
   ObjectSetInteger(0, full, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, full, OBJPROP_HIDDEN, true);
  }

void B3_Txt(const string nm, datetime t, double pr, const string txt, color c,
            ENUM_ANCHOR_POINT an = ANCHOR_LEFT_LOWER, int fs = 8)
  {
   string full = g_PfxB3 + nm;
   if(ObjectFind(0, full) < 0) ObjectCreate(0, full, OBJ_TEXT, 0, t, pr);
   ObjectSetInteger(0, full, OBJPROP_TIME, 0, t);
   ObjectSetDouble(0, full, OBJPROP_PRICE, 0, pr);
   ObjectSetString(0, full, OBJPROP_TEXT, txt);
   ObjectSetString(0, full, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, full, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, full, OBJPROP_COLOR, c);
   ObjectSetInteger(0, full, OBJPROP_ANCHOR, an);
   ObjectSetInteger(0, full, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, full, OBJPROP_HIDDEN, true);
  }

void B3_Rect(const string nm, datetime t1, double p1, datetime t2, double p2, color c, bool fill)
  {
   string full = g_PfxB3 + nm;
   if(ObjectFind(0, full) < 0) ObjectCreate(0, full, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, full, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, full, OBJPROP_PRICE, 0, p1);
   ObjectSetInteger(0, full, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, full, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, full, OBJPROP_COLOR, c);
   ObjectSetInteger(0, full, OBJPROP_FILL, fill);
   ObjectSetInteger(0, full, OBJPROP_BACK, true);
   ObjectSetInteger(0, full, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, full, OBJPROP_HIDDEN, true);
  }

//--- Sessoes (Touquio/Londres/NY) — horarios UTC
struct B3Sess { string nome; int iniMin; int fimMin; color cor; bool on; };
B3Sess g_b3_sess[3];

void B3_InitSessoes()
  {
   g_b3_sess[0].nome = "TOQUIO";   g_b3_sess[0].iniMin = 0*60;    g_b3_sess[0].fimMin = 9*60;    g_b3_sess[0].cor = clrDeepSkyBlue; g_b3_sess[0].on = true;
   g_b3_sess[1].nome = "LONDRES";  g_b3_sess[1].iniMin = 8*60;    g_b3_sess[1].fimMin = 16*60+30; g_b3_sess[1].cor = clrOrange;      g_b3_sess[1].on = true;
   g_b3_sess[2].nome = "NOVA YORK";g_b3_sess[2].iniMin = 13*60+30;g_b3_sess[2].fimMin = 20*60;    g_b3_sess[2].cor = clrMagenta;     g_b3_sess[2].on = true;
  }

void B3_DesenharSessoes()
  {
   if(!g_b3_mostrarSes) { ObjectsDeleteAll(0, g_PfxB3 + "SES_"); return; }
   datetime now = TimeCurrent();
   int dias = 3;
   for(int s = 0; s < 3; s++)
     {
      if(!g_b3_sess[s].on) continue;
      color c = g_b3_sess[s].cor;
      for(int d = 0; d < dias; d++)
        {
         datetime base = iTime(_Symbol, PERIOD_D1, d);
         if(base == 0) continue;
         MqlDateTime mt; TimeToStruct(base, mt);
         if(mt.day_of_week == 0 || mt.day_of_week == 6) continue;
         datetime st = base + (g_b3_sess[s].iniMin + g_b3_gmtServidor*60)*60;
         int dur = g_b3_sess[s].fimMin - g_b3_sess[s].iniMin;
         if(dur <= 0) dur += 1440;
         datetime en = st + dur*60;
         if(st > now) continue;
         datetime efEnd = (en > now) ? now : en;
         int sIdx = iBarShift(_Symbol, _Period, st, false);
         int eIdx = iBarShift(_Symbol, _Period, efEnd, false);
         if(sIdx < 0 || eIdx < 0 || sIdx < eIdx) continue;
         int cnt = sIdx - eIdx + 1;
         int ih = iHighest(_Symbol, _Period, MODE_HIGH, cnt, eIdx);
         int il = iLowest(_Symbol, _Period, MODE_LOW, cnt, eIdx);
         if(ih < 0 || il < 0) continue;
         double hi = iHigh(_Symbol, _Period, ih);
         double lo = iLow(_Symbol, _Period, il);
         string k = "SES_" + IntegerToString(s) + "_" + IntegerToString(d) + "_";
         B3_Rect(k + "R", st, hi, efEnd, lo, c, false);
         B3_Ln(k + "H", st, hi, efEnd + 6*3600, hi, c, STYLE_DOT, 1);
         B3_Ln(k + "L", st, lo, efEnd + 6*3600, lo, c, STYLE_DOT, 1);
         B3_VLine(k + "VO", st, c, STYLE_DOT);
         B3_VLine(k + "VC", en, c, STYLE_DASH);
         B3_Txt(k + "TH", efEnd, hi, g_b3_sess[s].nome + " MAX " + DoubleToString(hi, _Digits), c, ANCHOR_LEFT_LOWER, 8);
         B3_Txt(k + "TL", efEnd, lo, g_b3_sess[s].nome + " MIN " + DoubleToString(lo, _Digits), c, ANCHOR_LEFT_UPPER, 8);
        }
     }
  }

//--- HA + setas UT Bot simplificado (desenha setas no grafico)
void B3_DesenharSetas()
  {
   if(!g_b3_mostrarHA) { ObjectsDeleteAll(0, g_PfxB3 + "HA_"); return; }
   int bars = MathMin(200, Bars(_Symbol, _Period));
   if(bars < 20) return;

   double o[], h[], l[], c[];
   datetime t[];
   if(CopyOpen(_Symbol, _Period, 0, bars, o) < bars) return;
   if(CopyHigh(_Symbol, _Period, 0, bars, h) < bars) return;
   if(CopyLow(_Symbol, _Period, 0, bars, l) < bars) return;
   if(CopyClose(_Symbol, _Period, 0, bars, c) < bars) return;
   if(CopyTime(_Symbol, _Period, 0, bars, t) < bars) return;

   ArrayResize(g_b3_haO, bars); ArrayResize(g_b3_haC, bars);
   ArrayResize(g_b3_atrBuf, bars); ArrayResize(g_b3_trail, bars);

   for(int i = 0; i < bars; i++)
     {
      if(i == 0) g_b3_haO[i] = (o[i] + c[i]) / 2.0;
      else g_b3_haO[i] = (g_b3_haO[i-1] + g_b3_haC[i-1]) / 2.0;
      g_b3_haC[i] = (o[i] + h[i] + l[i] + c[i]) / 4.0;
      double tr = (i == 0) ? (h[i] - l[i])
                  : MathMax(h[i]-l[i], MathMax(MathAbs(h[i]-c[i-1]), MathAbs(l[i]-c[i-1])));
      g_b3_atrBuf[i] = (i == 0) ? tr : (g_b3_atrBuf[i-1]*13.0 + tr)/14.0;
      double nLoss = 3.0 * g_b3_atrBuf[i];
      if(i == 0) g_b3_trail[i] = g_b3_haC[i] - nLoss;
      else
        {
         double tp = g_b3_trail[i-1];
         if(g_b3_haC[i] > tp && g_b3_haC[i-1] > tp) g_b3_trail[i] = MathMax(tp, g_b3_haC[i]-nLoss);
         else if(g_b3_haC[i] < tp && g_b3_haC[i-1] < tp) g_b3_trail[i] = MathMin(tp, g_b3_haC[i]+nLoss);
         else if(g_b3_haC[i] > tp) g_b3_trail[i] = g_b3_haC[i] - nLoss;
         else g_b3_trail[i] = g_b3_haC[i] + nLoss;
        }
     }

   for(int i = 2; i < bars; i++)
     {
      bool buy  = (g_b3_haC[i-1] < g_b3_trail[i-1] && g_b3_haC[i] > g_b3_trail[i]);
      bool sell = (g_b3_haC[i-1] > g_b3_trail[i-1] && g_b3_haC[i] < g_b3_trail[i]);
      if(buy)
         B3_Txt("HA_BUY_" + IntegerToString(i), t[i], l[i] - g_b3_atrBuf[i]*0.35, "▲", clrLime, ANCHOR_CENTER, 10);
      if(sell)
         B3_Txt("HA_SELL_" + IntegerToString(i), t[i], h[i] + g_b3_atrBuf[i]*0.35, "▼", clrRed, ANCHOR_CENTER, 10);
     }
  }

//--- S/R recente (topo/fundo)
void B3_DesenharSR()
  {
   if(!g_b3_mostrarSR) { ObjectDelete(0, g_PfxB3 + "RES"); ObjectDelete(0, g_PfxB3 + "SUP"); return; }
   int lookback = 120;
   int hi = iHighest(_Symbol, _Period, MODE_HIGH, lookback, 1);
   int lo = iLowest(_Symbol, _Period, MODE_LOW, lookback, 1);
   if(hi < 0 || lo < 0) return;
   double res = iHigh(_Symbol, _Period, hi);
   double sup = iLow(_Symbol, _Period, lo);
   string r = g_PfxB3 + "RES", s = g_PfxB3 + "SUP";
   if(ObjectFind(0, r) < 0) ObjectCreate(0, r, OBJ_HLINE, 0, 0, res);
   ObjectSetDouble(0, r, OBJPROP_PRICE, res);
   ObjectSetInteger(0, r, OBJPROP_COLOR, C'170,170,170');
   ObjectSetInteger(0, r, OBJPROP_STYLE, STYLE_DOT);
   if(ObjectFind(0, s) < 0) ObjectCreate(0, s, OBJ_HLINE, 0, 0, sup);
   ObjectSetDouble(0, s, OBJPROP_PRICE, sup);
   ObjectSetInteger(0, s, OBJPROP_COLOR, C'110,110,110');
   ObjectSetInteger(0, s, OBJPROP_STYLE, STYLE_DOT);
  }

//--- Render BOT3 (chamado no ciclo de render)
void B3_Render()
  {
   if(!g_bot[3].show)
     {
      ObjectsDeleteAll(0, g_PfxB3);
      return;
     }
   B3_DesenharSessoes();
   B3_DesenharSetas();
   B3_DesenharSR();
  }
  
  //====================================================================
// 16. PAINEL UNIFICADO DE BOTOES
//====================================================================
string g_bn[NBTN_MAX];
int    g_bw[NBTN_MAX], g_bp[NBTN_MAX], g_bgrp[NBTN_MAX], g_nb = 0;
int    g_btnBotY = 36;

void AddBtn(int grp, string id, int w, string txt)
  {
   if(g_nb >= NBTN_MAX) return;
   string o = g_PfxUI + id;
   ObjectCreate(0, o, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, o, OBJPROP_YSIZE, 20);
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetString(0, o, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, o, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, o, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, C'38,44,54');
   ObjectSetInteger(0, o, OBJPROP_BORDER_COLOR, C'85,95,110');
   ObjectSetInteger(0, o, OBJPROP_ZORDER, 100);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
   g_bn[g_nb] = id; g_bw[g_nb] = w; g_bgrp[g_nb] = grp; g_nb++;
  }

void BuildUI()
  {
   g_nb = 0;
   AddBtn(0, "MODE_MAN", 64, "MANUAL");
   AddBtn(0, "MODE_RND", 64, "RANDOM");
   AddBtn(0, "SHOW_B1",  58, "SHOW B1");
   AddBtn(0, "SHOW_B2",  58, "SHOW B2");
   AddBtn(0, "SHOW_B3",  58, "SHOW B3");
   AddBtn(0, "EXEC_B1",  58, "EXEC B1");
   AddBtn(0, "EXEC_B2",  58, "EXEC B2");
   AddBtn(0, "EXEC_B3",  58, "EXEC B3");
   AddBtn(0, "AUTO",     58, "AUTO ON");
   AddBtn(0, "FECHAR",   80, "FECHAR TUDO");
  }

void SetBtn(string id, string txt, color bg)
  {
   string o = g_PfxUI + id;
   if(ObjectFind(0, o) < 0) return;
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, bg);
  }

void UpdateUI()
  {
   int W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(W < 500 || H < 350) return;

   // Layout: BOT1 ocupa 55% esquerda, BOT2 45% direita; BOT3 desenha no grafico
   int wB1 = (int)(W * 0.55);
   int wB2 = W - wB1 - 4;
   int hB1 = (int)(H * 0.55);
   int hB2 = H - hB1 - 4;

   if(g_cvB1.Width() != wB1 || g_cvB1.Height() != hB1) g_cvB1.Resize(wB1, hB1);
   ObjectSetInteger(0, g_PfxB1 + "CV", OBJPROP_XDISTANCE, 2);
   ObjectSetInteger(0, g_PfxB1 + "CV", OBJPROP_YDISTANCE, 2);

   if(g_cvB2.Width() != wB2 || g_cvB2.Height() != H - 4) g_cvB2.Resize(wB2, H - 4);
   ObjectSetInteger(0, g_PfxB2 + "CV", OBJPROP_XDISTANCE, wB1 + 4);
   ObjectSetInteger(0, g_PfxB2 + "CV", OBJPROP_YDISTANCE, 2);

   // Render dos modulos
   B1_Render(wB1, hB1);
   B2_Render(wB2, H - 4);
   B3_Render();

   // Botoes no topo
   color on = C'25,125,65', off = C'60,65,75';
   SetBtn("MODE_MAN", "MANUAL", g_execMode == EXEC_MANUAL ? C'0,115,175' : off);
   SetBtn("MODE_RND", "RANDOM", g_execMode == EXEC_RANDOM ? C'0,115,175' : off);
   SetBtn("SHOW_B1",  "SHOW B1", g_bot[1].show ? on : off);
   SetBtn("SHOW_B2",  "SHOW B2", g_bot[2].show ? on : off);
   SetBtn("SHOW_B3",  "SHOW B3", g_bot[3].show ? on : off);
   SetBtn("EXEC_B1",  "EXEC B1", g_bot[1].exec ? C'0,115,175' : off);
   SetBtn("EXEC_B2",  "EXEC B2", g_bot[2].exec ? C'0,115,175' : off);
   SetBtn("EXEC_B3",  "EXEC B3", g_bot[3].exec ? C'0,115,175' : off);
   SetBtn("AUTO",     g_autoTrade ? "AUTO ON" : "AUTO OFF", g_autoTrade ? on : C'175,40,40');
   SetBtn("FECHAR",   "FECHAR TUDO", C'160,35,35');

   // Posiciona botoes em linha no topo
   int x = 8, y = 4;
   for(int i = 0; i < g_nb; i++)
     {
      int bw = g_bw[i];
      if(x + bw > W - 8) { x = 8; y += 22; }
      string o = g_PfxUI + g_bn[i];
      ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
      x += bw + 3;
     }
   g_btnBotY = y + 24;
   ChartRedraw();
  }

//====================================================================
// 17. HANDLE DE BOTOES
//====================================================================
void HandleButton(string id)
  {
   if(id == "MODE_MAN") g_execMode = EXEC_MANUAL;
   else if(id == "MODE_RND") g_execMode = EXEC_RANDOM;
   else if(id == "SHOW_B1") g_bot[1].show = !g_bot[1].show;
   else if(id == "SHOW_B2") g_bot[2].show = !g_bot[2].show;
   else if(id == "SHOW_B3") g_bot[3].show = !g_bot[3].show;
   else if(id == "EXEC_B1") g_bot[1].exec = !g_bot[1].exec;
   else if(id == "EXEC_B2") g_bot[2].exec = !g_bot[2].exec;
   else if(id == "EXEC_B3") g_bot[3].exec = !g_bot[3].exec;
   else if(id == "AUTO")    g_autoTrade = !g_autoTrade;
   else if(id == "FECHAR")  { FecharTudo(); g_token.ativo = false; g_token.dono = BOT_NENHUM; }
  }

//====================================================================
// 18. FECHAR TUDO (todos os magics)
//====================================================================
void FecharTudo()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      ulong m = (ulong)PositionGetInteger(POSITION_MAGIC);
      if(m != g_bot[1].magic && m != g_bot[2].magic && m != g_bot[3].magic) continue;
      g_trade.PositionClose(tk);
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      ulong m = (ulong)OrderGetInteger(ORDER_MAGIC);
      if(m != g_bot[1].magic && m != g_bot[2].magic && m != g_bot[3].magic) continue;
      g_trade.OrderDelete(tk);
     }
   g_globalStatus = "FECHAR TUDO EXECUTADO";
  }

//====================================================================
// 19. CICLO DE VIDA
//====================================================================
int OnInit()
  {
   g_trade.SetTypeFillingBySymbol(_Symbol);
   InitEngine();

   if(!B1_Init()) { Print("Falha BOT1"); return INIT_FAILED; }
   if(!B2_Init()) { Print("Falha BOT2"); return INIT_FAILED; }
   if(!B3_Init()) { Print("Falha BOT3"); return INIT_FAILED; }
   B3_InitSessoes();

   ChartSetInteger(0, CHART_SHOW_GRID, false);
   ChartSetInteger(0, CHART_SHOW_PRICE_SCALE, false);
   ChartSetInteger(0, CHART_SHOW_DATE_SCALE, false);

   BuildUI();
   B1_UpdateMatrix();
   B2_UpdateTelemetry();
   UpdateUI();
   EventSetMillisecondTimer(300);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   B1_Deinit();
   B2_Deinit();
   B3_Deinit();
   ObjectsDeleteAll(0, g_PfxUI);
   ChartSetInteger(0, CHART_SHOW_PRICE_SCALE, true);
   ChartSetInteger(0, CHART_SHOW_DATE_SCALE, true);
   ChartRedraw();
  }

void OnTick()
  {
   RefreshBotRuntime();
   ChecarLiberacaoToken();

   // BOT1
   if(g_bot[1].exec)
     {
      B1_UpdateMatrix();
      B1_Executar();
     }
   // BOT2
   if(g_bot[2].exec)
     {
      B2_UpdateTelemetry();
      B2_Executar();
      B2_ProtegerCesta();
     }
   // BOT3
   if(g_bot[3].exec) B3_Executar();

   static ulong lastRender = 0;
   ulong now = GetTickCount();
   if(now - lastRender >= 400)
     {
      lastRender = now;
      UpdateUI();
     }
  }

void OnTimer()
  {
   RefreshBotRuntime();
   ChecarLiberacaoToken();
   UpdateUI();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_OBJECT_CLICK && StringFind(sparam, g_PfxUI) == 0)
     {
      string idBtn = StringSubstr(sparam, StringLen(g_PfxUI));
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      HandleButton(idBtn);
      UpdateUI();
     }
  }
//+------------------------------------------------------------------+