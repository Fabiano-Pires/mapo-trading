//+------------------------------------------------------------------+
//|                       Matrioshka_SuperCockpit_Pro_V5_14DEZ26.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                               Matrioshka_SuperCockpit_Pro_V5.mq5 |
//|                        Cockpit Visual M15->M5 + Matriz 0 a 100%  |
//+------------------------------------------------------------------+
#property copyright "Matrioshka Pro V5"
#property version   "5.00"
#property strict

#include <Canvas\Canvas.mqh>
#include <Trade\Trade.mqh>

CCanvas Canvas;
CTrade  Trade;

//+------------------------------------------------------------------+
//| INPUTS - CONFIGURAÇÃO GERAL & GESTÃO DE RISCO                    |
//+------------------------------------------------------------------+
input group "=== 0. GESTÃO DE RISCO & EXECUÇÃO M5 ==="
input bool     InpAutoTrade         = false;      // Ativar Execução Automática (Auto-Trade)
input double   InpMinScoreOperate   = 70.0;       // Nota Mínima (0 a 100%) para Liberar Entrada
input double   InpLotSize           = 0.01;       // Lote Fixo por Operação
input double   InpRiskReward        = 2.0;        // Alvo Take Profit (x Distância do Stop AI_MA)
input double   InpATR_StopBuffer    = 1.2;        // Folga de ATR além da linha AI_MA para o Stop
input bool     InpUseTrailingStop   = true;       // Ativar Trailing Stop pela linha AI_MA
input int      InpMaxSpreadPoints   = 350;        // Spread Máximo Permitido (Pontos)
input ulong    InpMagicNumber       = 20260515;   // Magic Number do EA

input group "=== 1. ESTRUTURA & MACRO (35 PTS PADRÃO) ==="
// [01] Anatomia Fractal M15 (Boneca Russa)
input bool     Inp01_Show_Chart     = true;       // [01] M15 Boneca Russa: Mostrar no Gráfico
input bool     Inp01_Use_Decision   = true;       // [01] M15 Boneca Russa: Usar na Decisão
input int      Inp01_Weight         = 15;         // [01] M15 Boneca Russa: Peso (0 a 20)

// [02] Alinhamento EMAs 20 / 50 / 200 (M15)
input bool     Inp02_Show_Chart     = true;       // [02] EMAs 20/50/200 M15: Mostrar no Gráfico
input bool     Inp02_Use_Decision   = true;       // [02] EMAs 20/50/200 M15: Usar na Decisão
input int      Inp02_Weight         = 10;         // [02] EMAs 20/50/200 M15: Peso (0 a 20)

// [03] Radar Multi-Timeframe (M1, M5, M15, H1, H4)
input bool     Inp03_Show_Chart     = true;       // [03] Radar MTF: Mostrar no Gráfico
input bool     Inp03_Use_Decision   = true;       // [03] Radar MTF: Usar na Decisão
input int      Inp03_Weight         = 10;         // [03] Radar MTF: Peso (0 a 20)

input group "=== 2. FORÇA & FLUXO (25 PTS PADRÃO) ==="
// [04] Pressão Vol % (Compradora vs Vendedora)
input bool     Inp04_Show_Chart     = true;       // [04] Pressão Vol %: Mostrar Tags no Gráfico
input bool     Inp04_Use_Decision   = true;       // [04] Pressão Vol %: Usar na Decisão
input int      Inp04_Weight         = 15;         // [04] Pressão Vol %: Peso (0 a 20)

// [05] Filtro Anti-Inércia / Compressão (M15)
input bool     Inp05_Show_Chart     = true;       // [05] Anti-Inércia ATR: Mostrar Alerta no Gráfico
input bool     Inp05_Use_Decision   = true;       // [05] Anti-Inércia ATR: Usar na Decisão
input int      Inp05_Weight         = 10;         // [05] Anti-Inércia ATR: Peso (0 a 20)

input group "=== 3. GATILHOS DE ENTRADA M5 (25 PTS PADRÃO) ==="
// [06] UT Bot Heikin Ashi (M5)
input bool     Inp06_Show_Chart     = true;       // [06] UT Bot M5: Mostrar Setas no Gráfico
input bool     Inp06_Use_Decision   = true;       // [06] UT Bot M5: Usar na Decisão
input int      Inp06_Weight         = 15;         // [06] UT Bot M5: Peso (0 a 20)
input double   InpUT_KeyValue       = 1.5;        // [06] UT Bot: Sensibilidade (Key Value)
input int      InpUT_ATRPeriod      = 10;         // [06] UT Bot: Período ATR

// [07] Zonas SMC / Fair Value Gap (FVG M15/M5)
input bool     Inp07_Show_Chart     = true;       // [07] Zonas FVG/SMC: Mostrar Caixas no Gráfico
input bool     Inp07_Use_Decision   = true;       // [07] Zonas FVG/SMC: Usar na Decisão
input int      Inp07_Weight         = 10;         // [07] Zonas FVG/SMC: Peso (0 a 20)

input group "=== 4. PROTEÇÃO & PROJEÇÃO (15 PTS PADRÃO) ==="
// [08] Trilho de Stop AI_MA (SMMA Dinâmica)
input bool     Inp08_Show_Chart     = true;       // [08] Trilho Stop AI_MA: Mostrar Linha no Gráfico
input bool     Inp08_Use_Decision   = true;       // [08] Trilho Stop AI_MA: Usar na Decisão
input int      Inp08_Weight         = 5;          // [08] Trilho Stop AI_MA: Peso (0 a 20)
input int      InpAI_MA_Period      = 21;         // [08] Período da Linha AI_MA

// [09] Projeção Matemática (+5m / +10m / +15m)
input bool     Inp09_Show_Chart     = true;       // [09] Projeção Futura: Mostrar no Painel
input bool     Inp09_Use_Decision   = true;       // [09] Projeção Futura: Usar na Decisão
input int      Inp09_Weight         = 5;          // [09] Projeção Futura: Peso (0 a 20)

// [10] Filtro de Spread & Liquidez de Sessão
input bool     Inp10_Show_Chart     = false;      // [10] Spread & Sessão: Mostrar Detalhe
input bool     Inp10_Use_Decision   = true;       // [10] Spread & Sessão: Usar na Decisão
input int      Inp10_Weight         = 5;          // [10] Spread & Sessão: Peso (0 a 20)

//+------------------------------------------------------------------+
//| ESTRUTURA DO CHECKLIST DE DECISÃO                                |
//+------------------------------------------------------------------+
struct IndicatorModule
{
   string name;
   string groupName;
   bool   showChart;
   bool   useDecision;
   int    weight;       // 0 a 20
   double buyPoints;    // Pontos obtidos para Compra (0 a weight)
   double sellPoints;   // Pontos obtidos para Venda (0 a weight)
   string statusText;   // Leitura resumida atual
};

IndicatorModule Modules[10];

// Estados interativos do Painel
bool   g_AutoTrade      = false;
bool   g_ShowWicks      = true;
bool   g_ShowChecklist  = true;
double g_ZoomY          = 1.0;
int    g_CandlesM15View = 16; // Quantos candles M15 exibir na Boneca Russa

// Handles de indicadores nativos
int hEMA20_M15, hEMA50_M15, hEMA200_M15, hATR_M15;
int hEMA20_M5, hATR_M5, hAI_MA_M5;
int hEMA20_M1, hEMA20_H1, hEMA20_H4;

// Controle de execução
datetime g_LastTradeBarM5 = 0;
double   g_FinalBuyScore  = 0.0;
double   g_FinalSellScore = 0.0;
string   g_VerdictText    = "INICIALIZANDO...";
color    g_VerdictColor   = clrSilver;

// Áreas clicáveis (Hitboxes)
struct ClickZone { int x1, y1, x2, y2; string id; int index; };
ClickZone Hitboxes[40];
int       HitboxCount = 0;

//+------------------------------------------------------------------+
//| INICIALIZAÇÃO                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   g_AutoTrade = InpAutoTrade;
   Trade.SetExpertMagicNumber(InpMagicNumber);

   // Inicializa os 10 módulos com os Inputs
   InitModules();

   // Criação dos Handles
   hEMA20_M15  = iMA(_Symbol, PERIOD_M15, 20, 0, MODE_EMA, PRICE_CLOSE);
   hEMA50_M15  = iMA(_Symbol, PERIOD_M15, 50, 0, MODE_EMA, PRICE_CLOSE);
   hEMA200_M15 = iMA(_Symbol, PERIOD_M15, 200, 0, MODE_EMA, PRICE_CLOSE);
   hATR_M15    = iATR(_Symbol, PERIOD_M15, 14);

   hEMA20_M5   = iMA(_Symbol, PERIOD_M5, 20, 0, MODE_EMA, PRICE_CLOSE);
   hATR_M5     = iATR(_Symbol, PERIOD_M5, InpUT_ATRPeriod);
   hAI_MA_M5   = iMA(_Symbol, PERIOD_M5, InpAI_MA_Period, 0, MODE_SMMA, PRICE_MEDIAN);

   hEMA20_M1   = iMA(_Symbol, PERIOD_M1, 20, 0, MODE_EMA, PRICE_CLOSE);
   hEMA20_H1   = iMA(_Symbol, PERIOD_H1, 20, 0, MODE_EMA, PRICE_CLOSE);
   hEMA20_H4   = iMA(_Symbol, PERIOD_H4, 20, 0, MODE_EMA, PRICE_CLOSE);

   // Configura gráfico limpo atrás do Canvas
   ChartSetInteger(0, CHART_SHOW_GRID, false);
   ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, true);

   int w = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int h = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(w <= 0) w = 1280;
   if(h <= 0) h = 720;

   if(!Canvas.CreateBitmapLabel("MatrioshkaV5_Canvas", 0, 0, w, h, COLOR_FORMAT_ARGB_NORMALIZE))
      return(INIT_FAILED);

   EventSetMillisecondTimer(500); // Atualiza painel a cada 0.5s
   UpdateAllCalculations();
   RenderCockpit();

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| FINALIZAÇÃO                                                      |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   Canvas.Destroy();
   IndicatorRelease(hEMA20_M15); IndicatorRelease(hEMA50_M15); IndicatorRelease(hEMA200_M15);
   IndicatorRelease(hATR_M15);   IndicatorRelease(hEMA20_M5);  IndicatorRelease(hATR_M5);
   IndicatorRelease(hAI_MA_M5);  IndicatorRelease(hEMA20_M1);  IndicatorRelease(hEMA20_H1);
   IndicatorRelease(hEMA20_H4);
}

//+------------------------------------------------------------------+
//| CONFIGURA OS 10 INDICADORES                                      |
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
//| FUNÇÃO AUXILIAR E CONFIGURAÇÃO DOS 10 INDICADORES                |
//+------------------------------------------------------------------+
void SetModule(int idx, string name, string grp, bool show, bool useDec, int weight)
{
   Modules[idx].name        = name;
   Modules[idx].groupName   = grp;
   Modules[idx].showChart   = show;
   Modules[idx].useDecision = useDec;
   Modules[idx].weight      = MathMin(20, MathMax(0, weight));
   Modules[idx].buyPoints   = 0.0;
   Modules[idx].sellPoints  = 0.0;
   Modules[idx].statusText  = "";
}

void InitModules()
{
   SetModule(0, "01. Boneca Russa M15",  "ESTRUTURA", Inp01_Show_Chart, Inp01_Use_Decision, Inp01_Weight);
   SetModule(1, "02. EMAs 20/50/200 M15", "ESTRUTURA", Inp02_Show_Chart, Inp02_Use_Decision, Inp02_Weight);
   SetModule(2, "03. Radar MTF (M1-H4)",  "ESTRUTURA", Inp03_Show_Chart, Inp03_Use_Decision, Inp03_Weight);
   SetModule(3, "04. Pressão Vol % M15",  "FLUXO",     Inp04_Show_Chart, Inp04_Use_Decision, Inp04_Weight);
   SetModule(4, "05. Anti-Inércia ATR",   "FLUXO",     Inp05_Show_Chart, Inp05_Use_Decision, Inp05_Weight);
   SetModule(5, "06. UT Bot HA (M5)",     "GATILHO",   Inp06_Show_Chart, Inp06_Use_Decision, Inp06_Weight);
   SetModule(6, "07. Zonas FVG / SMC",    "GATILHO",   Inp07_Show_Chart, Inp07_Use_Decision, Inp07_Weight);
   SetModule(7, "08. Trilho Stop AI_MA",  "PROTEÇÃO",  Inp08_Show_Chart, Inp08_Use_Decision, Inp08_Weight);
   SetModule(8, "09. Projeção +5/+15m",   "PROTEÇÃO",  Inp09_Show_Chart, Inp09_Use_Decision, Inp09_Weight);
   SetModule(9, "10. Spread & Sessão",    "PROTEÇÃO",  Inp10_Show_Chart, Inp10_Use_Decision, Inp10_Weight);
}
//+------------------------------------------------------------------+
//| EVENTOS DE TICK, TIMER E CLIQUE NO PAINEL                        |
//+------------------------------------------------------------------+
void OnTick()
{
   UpdateAllCalculations();
   ManageTrailingStop();
   CheckAutoTradeExecution();
   RenderCockpit();
}

void OnTimer()
{
   UpdateAllCalculations();
   RenderCockpit();
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_CHART_CHANGE)
   {
      int w = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
      int h = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
      if(w > 0 && h > 0)
      {
         Canvas.Resize(w, h);
         RenderCockpit();
      }
   }
   else if(id == CHARTEVENT_CLICK)
   {
      int mx = (int)lparam;
      int my = (int)dparam;
      for(int i = 0; i < HitboxCount; i++)
      {
         if(mx >= Hitboxes[i].x1 && mx <= Hitboxes[i].x2 && my >= Hitboxes[i].y1 && my <= Hitboxes[i].y2)
         {
            HandleButtonClick(Hitboxes[i].id, Hitboxes[i].index);
            break;
         }
      }
   }
}

void HandleButtonClick(string btnId, int idx)
{
   if(btnId == "TOGGLE_AUTO")       g_AutoTrade = !g_AutoTrade;
   else if(btnId == "TOGGLE_WICK")  g_ShowWicks = !g_ShowWicks;
   else if(btnId == "TOGGLE_LIST")  g_ShowChecklist = !g_ShowChecklist;
   else if(btnId == "ZOOM_IN")      g_ZoomY = MathMin(3.0, g_ZoomY + 0.2);
   else if(btnId == "ZOOM_OUT")     g_ZoomY = MathMax(0.4, g_ZoomY - 0.2);
   else if(btnId == "CLOSE_ALL")    CloseAllPositions();
   else if(btnId == "MANUAL_BUY")   ExecuteOrder(ORDER_TYPE_BUY);
   else if(btnId == "MANUAL_SELL")  ExecuteOrder(ORDER_TYPE_SELL);
   else if(btnId == "MOD_VIS" && idx >= 0 && idx < 10)
      Modules[idx].showChart = !Modules[idx].showChart;
   else if(btnId == "MOD_DEC" && idx >= 0 && idx < 10)
      Modules[idx].useDecision = !Modules[idx].useDecision;

   UpdateAllCalculations();
   RenderCockpit();
}

//+------------------------------------------------------------------+
//| CÁLCULO DE UT BOT HEIKIN ASHI (M5)                               |
//+------------------------------------------------------------------+
int GetUTBotSignalM5(int shift, double &trailStopOut)
{
   double atr[];
   ArraySetAsSeries(atr, true);
   if(CopyBuffer(hATR_M5, 0, shift, 5, atr) < 5) return 0;

   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, PERIOD_M5, shift, 15, r) < 15) return 0;

   // Cálculo simplificado Heikin Ashi Close e Trailing Stop UT Bot
   double xATRTrailingStop = r[10].close;
   int pos = 0;
   int signal = 0;

   for(int i = 9; i >= 0; i--)
   {
      double haClose = (r[i].open + r[i].high + r[i].low + r[i].close) / 4.0;
      double nLoss   = InpUT_KeyValue * atr[MathMin(i, 4)];
      double prevStop = xATRTrailingStop;

      if(haClose > prevStop && r[i+1].close > prevStop)
         xATRTrailingStop = MathMax(prevStop, haClose - nLoss);
      else if(haClose < prevStop && r[i+1].close < prevStop)
         xATRTrailingStop = MathMin(prevStop, haClose + nLoss);
      else if(haClose > prevStop)
         xATRTrailingStop = haClose - nLoss;
      else
         xATRTrailingStop = haClose + nLoss;

      if(r[i+1].close < prevStop && haClose > prevStop) pos = 1;
      else if(r[i+1].close > prevStop && haClose < prevStop) pos = -1;

      if(i == 0)
      {
         trailStopOut = xATRTrailingStop;
         signal = pos;
      }
   }
   return signal; // +1 Compra, -1 Venda
}

//+------------------------------------------------------------------+
//| MOTOR DE DECISÃO PONDERADA (0 A 100%)                            |
//+------------------------------------------------------------------+
void UpdateAllCalculations()
{
   MqlRates m15[], m5[];
   ArraySetAsSeries(m15, true);
   ArraySetAsSeries(m5, true);
   if(CopyRates(_Symbol, PERIOD_M15, 0, 20, m15) < 20) return;
   if(CopyRates(_Symbol, PERIOD_M5, 0, 30, m5) < 30) return;

   double ema20_15[], ema50_15[], ema200_15[], atr15[];
   double aiMa5[], ema20_1[], ema20_60[], ema20_240[];
   ArraySetAsSeries(ema20_15, true); ArraySetAsSeries(ema50_15, true);
   ArraySetAsSeries(ema200_15, true); ArraySetAsSeries(atr15, true);
   ArraySetAsSeries(aiMa5, true); ArraySetAsSeries(ema20_1, true);
   ArraySetAsSeries(ema20_60, true); ArraySetAsSeries(ema20_240, true);

   CopyBuffer(hEMA20_M15, 0, 0, 3, ema20_15);
   CopyBuffer(hEMA50_M15, 0, 0, 3, ema50_15);
   CopyBuffer(hEMA200_M15, 0, 0, 3, ema200_15);
   CopyBuffer(hATR_M15, 0, 0, 10, atr15);
   CopyBuffer(hAI_MA_M5, 0, 0, 5, aiMa5);
   CopyBuffer(hEMA20_M1, 0, 0, 2, ema20_1);
   CopyBuffer(hEMA20_H1, 0, 0, 2, ema20_60);
   CopyBuffer(hEMA20_H4, 0, 0, 2, ema20_240);

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   // --- [01] ANATOMIA FRACTAL M15 (BONECA RUSSA) ---
   double w0 = Modules[0].weight;
   if(m15[0].close > m15[0].open && m15[0].close > m15[1].high)
   { Modules[0].buyPoints = w0; Modules[0].sellPoints = 0; Modules[0].statusText = "ALTA FORTE"; }
   else if(m15[0].close > m15[0].open)
   { Modules[0].buyPoints = w0 * 0.7; Modules[0].sellPoints = 0; Modules[0].statusText = "ALTA"; }
   else if(m15[0].close < m15[0].open && m15[0].close < m15[1].low)
   { Modules[0].buyPoints = 0; Modules[0].sellPoints = w0; Modules[0].statusText = "BAIXA FORTE"; }
   else
   { Modules[0].buyPoints = 0; Modules[0].sellPoints = w0 * 0.7; Modules[0].statusText = "BAIXA"; }

   // --- [02] ALINHAMENTO EMAS 20/50/200 (M15) ---
   double w1 = Modules[1].weight;
   if(bid > ema20_15[0] && ema20_15[0] > ema50_15[0])
   { Modules[1].buyPoints = w1; Modules[1].sellPoints = 0; Modules[1].statusText = "TEND. ALTA"; }
   else if(bid < ema20_15[0] && ema20_15[0] < ema50_15[0])
   { Modules[1].buyPoints = 0; Modules[1].sellPoints = w1; Modules[1].statusText = "TEND. BAIXA"; }
   else
   { Modules[1].buyPoints = w1 * 0.3; Modules[1].sellPoints = w1 * 0.3; Modules[1].statusText = "CRUZANDO"; }

   // --- [03] RADAR MULTI-TIMEFRAME (M1, M5, M15, H1, H4) ---
   double w2 = Modules[2].weight;
   int bullTF = 0;
   if(bid > ema20_1[0]) bullTF++;
   if(bid > aiMa5[0])   bullTF++;
   if(bid > ema20_15[0]) bullTF++;
   if(bid > ema20_60[0]) bullTF++;
   if(bid > ema20_240[0]) bullTF++;
   Modules[2].buyPoints  = w2 * (bullTF / 5.0);
   Modules[2].sellPoints = w2 * ((5 - bullTF) / 5.0);
   Modules[2].statusText = IntegerToString(bullTF) + "/5 ALTA";

   // --- [04] PRESSÃO VOL % (COMPRADORA VS VENDEDORA NO M15) ---
   double w3 = Modules[3].weight;
   double range15 = MathMax(_Point, m15[0].high - m15[0].low);
   double buyPct  = ((m15[0].close - m15[0].low) / range15) * 100.0;
   double sellPct = 100.0 - buyPct;
   if(buyPct >= 60.0)
   { Modules[3].buyPoints = w3; Modules[3].sellPoints = 0; }
   else if(sellPct >= 60.0)
   { Modules[3].buyPoints = 0; Modules[3].sellPoints = w3; }
   else
   { Modules[3].buyPoints = w3 * (buyPct/100.0); Modules[3].sellPoints = w3 * (sellPct/100.0); }
   Modules[3].statusText = StringFormat("C:%.0f%% V:%.0f%%", buyPct, sellPct);

   // --- [05] FILTRO ANTI-INÉRCIA / COMPRESSÃO ATR ---
   double w4 = Modules[4].weight;
   double atrAvg = (atr15[1] + atr15[2] + atr15[3] + atr15[4] + atr15[5]) / 5.0;
   bool isInertia = (atr15[0] < atrAvg * 0.72); // Mercado travado/comprimido
   if(isInertia)
   { Modules[4].buyPoints = 0; Modules[4].sellPoints = 0; Modules[4].statusText = "INÉRCIA (TRAVA)"; }
   else
   { Modules[4].buyPoints = w4; Modules[4].sellPoints = w4; Modules[4].statusText = "FLUXO ATIVO"; }

   // --- [06] UT BOT HEIKIN ASHI (M5 - GATILHO) ---
   double w5 = Modules[5].weight;
   double utTrail = 0;
   int utSig = GetUTBotSignalM5(0, utTrail);
   if(utSig == 1)
   { Modules[5].buyPoints = w5; Modules[5].sellPoints = 0; Modules[5].statusText = "SETA COMPRA"; }
   else if(utSig == -1)
   { Modules[5].buyPoints = 0; Modules[5].sellPoints = w5; Modules[5].statusText = "SETA VENDA"; }
   else
   { Modules[5].buyPoints = 0; Modules[5].sellPoints = 0; Modules[5].statusText = "NEUTRO"; }

   // --- [07] ZONAS SMC / FAIR VALUE GAP (FVG) ---
   double w6 = Modules[6].weight;
   bool bullFVG = (m15[1].low > m15[3].high);
   bool bearFVG = (m15[1].high < m15[3].low);
   if(bullFVG)
   { Modules[6].buyPoints = w6; Modules[6].sellPoints = 0; Modules[6].statusText = "FVG ALTA"; }
   else if(bearFVG)
   { Modules[6].buyPoints = 0; Modules[6].sellPoints = w6; Modules[6].statusText = "FVG BAIXA"; }
   else
   { Modules[6].buyPoints = w6 * 0.5; Modules[6].sellPoints = w6 * 0.5; Modules[6].statusText = "SEM FVG"; }

   // --- [08] TRILHO DE STOP AI_MA (M5) ---
   double w7 = Modules[7].weight;
   if(bid > aiMa5[0])
   { Modules[7].buyPoints = w7; Modules[7].sellPoints = 0; Modules[7].statusText = "ACIMA AI_MA"; }
   else
   { Modules[7].buyPoints = 0; Modules[7].sellPoints = w7; Modules[7].statusText = "ABAIXO AI_MA"; }

   // --- [09] PROJEÇÃO MATEMÁTICA (+5m / +15m) ---
   double w8 = Modules[8].weight;
   double slope = (m5[0].close - m5[3].close);
   if(slope > 0)
   { Modules[8].buyPoints = w8; Modules[8].sellPoints = 0; Modules[8].statusText = StringFormat("+%.1f pts", slope/_Point); }
   else
   { Modules[8].buyPoints = 0; Modules[8].sellPoints = w8; Modules[8].statusText = StringFormat("%.1f pts", slope/_Point); }

   // --- [10] FILTRO DE SPREAD & LIQUIDEZ ---
   double w9 = Modules[9].weight;
   long spread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spread <= InpMaxSpreadPoints)
   { Modules[9].buyPoints = w9; Modules[9].sellPoints = w9; Modules[9].statusText = "SPREAD OK (" + IntegerToString(spread) + ")"; }
   else
   { Modules[9].buyPoints = 0; Modules[9].sellPoints = 0; Modules[9].statusText = "SPREAD ALTO!"; }

   // --- NORMALIZAÇÃO FINAL (0 A 100%) ---
   double totalMaxWeight = 0;
   double sumBuy = 0, sumSell = 0;

   for(int i = 0; i < 10; i++)
   {
      if(Modules[i].useDecision && Modules[i].weight > 0)
      {
         totalMaxWeight += Modules[i].weight;
         sumBuy  += Modules[i].buyPoints;
         sumSell += Modules[i].sellPoints;
      }
   }

   if(totalMaxWeight > 0)
   {
      g_FinalBuyScore  = (sumBuy / totalMaxWeight) * 100.0;
      g_FinalSellScore = (sumSell / totalMaxWeight) * 100.0;
   }
   else
   {
      g_FinalBuyScore = 0;
      g_FinalSellScore = 0;
   }

   // Definição do Veredito Operacional
   if(isInertia && Modules[4].useDecision)
   {
      g_VerdictText  = "MERCADO EM INÉRCIA (M15 COMPRIMIDO) - OPERAÇÕES BLOQUEADAS";
      g_VerdictColor = clrGold;
   }
   else if(g_FinalBuyScore >= InpMinScoreOperate && Modules[0].buyPoints > 0)
   {
      g_VerdictText  = StringFormat("GATILHO DE COMPRA M5 LIBERADO! (SCORE: %.1f%%)", g_FinalBuyScore);
      g_VerdictColor = clrLime;
   }
   else if(g_FinalSellScore >= InpMinScoreOperate && Modules[0].sellPoints > 0)
   {
      g_VerdictText  = StringFormat("GATILHO DE VENDA M5 LIBERADO! (SCORE: %.1f%%)", g_FinalSellScore);
      g_VerdictColor = clrTomato;
   }
   else
   {
      g_VerdictText  = StringFormat("AGUARDANDO CONFLUÊNCIA (MÍN: %.0f%%) | C: %.1f%% / V: %.1f%%", InpMinScoreOperate, g_FinalBuyScore, g_FinalSellScore);
      g_VerdictColor = clrSilver;
   }
}

//+------------------------------------------------------------------+
//| EXECUÇÃO SEGURA DE ORDENS COM STOP NA LINHA AI_MA                |
//+------------------------------------------------------------------+
void CheckAutoTradeExecution()
{
   if(!g_AutoTrade) return;

   datetime currentBarM5 = iTime(_Symbol, PERIOD_M5, 0);
   if(currentBarM5 == g_LastTradeBarM5) return; // Apenas 1 trade por candle M5

   if(CountOpenPositions() > 0) return; // Evita martingales ou sobreposição de risco

   // Compra: Score >= Mínimo + M15 a favor + UT Bot M5 Compra
   if(g_FinalBuyScore >= InpMinScoreOperate && Modules[0].buyPoints > 0 && Modules[5].buyPoints > 0)
   {
      if(ExecuteOrder(ORDER_TYPE_BUY))
         g_LastTradeBarM5 = currentBarM5;
   }
   // Venda: Score >= Mínimo + M15 a favor + UT Bot M5 Venda
   else if(g_FinalSellScore >= InpMinScoreOperate && Modules[0].sellPoints > 0 && Modules[5].sellPoints > 0)
   {
      if(ExecuteOrder(ORDER_TYPE_SELL))
         g_LastTradeBarM5 = currentBarM5;
   }
}

bool ExecuteOrder(ENUM_ORDER_TYPE type)
{
   double aiMa[], atr[];
   ArraySetAsSeries(aiMa, true); ArraySetAsSeries(atr, true);
   if(CopyBuffer(hAI_MA_M5, 0, 0, 2, aiMa) < 2) return false;
   if(CopyBuffer(hATR_M5, 0, 0, 2, atr) < 2) return false;

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double buffer = atr[0] * InpATR_StopBuffer;
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   if(type == ORDER_TYPE_BUY)
   {
      double sl = NormalizeDouble(MathMin(aiMa[0] - buffer, ask - atr[0] * 1.5), digits);
      double riskDist = ask - sl;
      double tp = NormalizeDouble(ask + (riskDist * InpRiskReward), digits);
      return Trade.Buy(InpLotSize, _Symbol, ask, sl, tp, "MatrioshkaV5_BUY");
   }
   else if(type == ORDER_TYPE_SELL)
   {
      double sl = NormalizeDouble(MathMax(aiMa[0] + buffer, bid + atr[0] * 1.5), digits);
      double riskDist = sl - bid;
      double tp = NormalizeDouble(bid - (riskDist * InpRiskReward), digits);
      return Trade.Sell(InpLotSize, _Symbol, bid, sl, tp, "MatrioshkaV5_SELL");
   }
   return false;
}

void ManageTrailingStop()
{
   if(!InpUseTrailingStop) return;
   double aiMa[];
   ArraySetAsSeries(aiMa, true);
   if(CopyBuffer(hAI_MA_M5, 0, 0, 2, aiMa) < 2) return;
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
      {
         if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
         {
            long type = PositionGetInteger(POSITION_TYPE);
            double sl = PositionGetDouble(POSITION_SL);
            double tp = PositionGetDouble(POSITION_TP);
            double newSL = NormalizeDouble(aiMa[0], digits);

            if(type == POSITION_TYPE_BUY && newSL > sl && newSL < SymbolInfoDouble(_Symbol, SYMBOL_BID))
               Trade.PositionModify(ticket, newSL, tp);
            else if(type == POSITION_TYPE_SELL && (sl == 0 || newSL < sl) && newSL > SymbolInfoDouble(_Symbol, SYMBOL_ASK))
               Trade.PositionModify(ticket, newSL, tp);
         }
      }
   }
}

int CountOpenPositions()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
         if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
            count++;
   }
   return count;
}

void CloseAllPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
         if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
            Trade.PositionClose(ticket);
   }
}

//+------------------------------------------------------------------+
//| RENDERIZAÇÃO DO COCKPIT VISUAL (CCANVAS)                         |
//+------------------------------------------------------------------+
void AddHitbox(int x1, int y1, int x2, int y2, string id, int idx = -1)
{
   if(HitboxCount >= 40) return;
   Hitboxes[HitboxCount].x1 = x1; Hitboxes[HitboxCount].y1 = y1;
   Hitboxes[HitboxCount].x2 = x2; Hitboxes[HitboxCount].y2 = y2;
   Hitboxes[HitboxCount].id = id; Hitboxes[HitboxCount].index = idx;
   HitboxCount++;
}

void DrawButton(int x, int y, int w, int h, string text, uint bgCol, uint txtCol, string id, int idx = -1)
{
   Canvas.FillRectangle(x, y, x + w, y + h, bgCol);
   Canvas.Rectangle(x, y, x + w, y + h, ColorToARGB(clrDimGray, 255));
   Canvas.TextOut(x + w/2, y + h/2, text, txtCol, TA_CENTER | TA_VCENTER);
   AddHitbox(x, y, x + w, y + h, id, idx);
}

void RenderCockpit()
{
   int W = Canvas.Width();
   int H = Canvas.Height();
   if(W <= 100 || H <= 100) return;

   HitboxCount = 0;
   Canvas.Erase(ColorToARGB(C'14,17,23', 255)); // Fundo escuro institucional

   // --- 1. BARRA SUPERIOR DE COMANDO ---
   int topH = 44;
   Canvas.FillRectangle(0, 0, W, topH, ColorToARGB(C'22,27,34', 255));
   Canvas.FontSet("Segoe UI", 14, FW_BOLD);
   Canvas.TextOut(14, 14, "MATRIOSHKA SUPER COCKPIT V5", ColorToARGB(clrWhite, 255));

   uint autoCol = g_AutoTrade ? ColorToARGB(C'35,134,54', 255) : ColorToARGB(C'48,54,61', 255);
   DrawButton(260, 8, 130, 28, g_AutoTrade ? "AUTO-TRADE: ON" : "AUTO-TRADE: OFF", autoCol, ColorToARGB(clrWhite, 255), "TOGGLE_AUTO");
   DrawButton(400, 8, 85, 28, g_ShowWicks ? "PAVIO: ON" : "PAVIO: OFF", ColorToARGB(C'48,54,61', 255), ColorToARGB(clrWhite, 255), "TOGGLE_WICK");
   DrawButton(495, 8, 70, 28, "ZOOM +", ColorToARGB(C'48,54,61', 255), ColorToARGB(clrWhite, 255), "ZOOM_IN");
   DrawButton(570, 8, 70, 28, "ZOOM -", ColorToARGB(C'48,54,61', 255), ColorToARGB(clrWhite, 255), "ZOOM_OUT");
   DrawButton(650, 8, 115, 28, g_ShowChecklist ? "CHECKLIST: ON" : "CHECKLIST: OFF", ColorToARGB(C'31,111,235', 255), ColorToARGB(clrWhite, 255), "TOGGLE_LIST");

   // Botões Manuais de Emergência / Execução Rápida
   DrawButton(W - 310, 8, 95, 28, "COMPRAR M5", ColorToARGB(C'35,134,54', 255), ColorToARGB(clrWhite, 255), "MANUAL_BUY");
   DrawButton(W - 210, 8, 95, 28, "VENDER M5", ColorToARGB(C'218,54,51', 255), ColorToARGB(clrWhite, 255), "MANUAL_SELL");
   DrawButton(W - 105, 8, 95, 28, "ZERAR TUDO", ColorToARGB(C'110,118,129', 255), ColorToARGB(clrWhite, 255), "CLOSE_ALL");

   // --- 2. ÁREA CENTRAL: BONECA RUSSA (M15 EXTERNO + M5 INTERNO) ---
   int sideW = g_ShowChecklist ? 360 : 0;
   int botH  = 54;
   int chartX = 15;
   int chartY = topH + 15;
   int chartW = W - sideW - 30;
   int chartH = H - topH - botH - 30;

   Canvas.Rectangle(chartX, chartY, chartX + chartW, chartY + chartH, ColorToARGB(C'48,54,61', 255));

   MqlRates m15[], m5[];
   ArraySetAsSeries(m15, true); ArraySetAsSeries(m5, true);
   int count15 = g_CandlesM15View;
   int count5  = count15 * 3;
   if(CopyRates(_Symbol, PERIOD_M15, 0, count15, m15) >= count15 && CopyRates(_Symbol, PERIOD_M5, 0, count5, m5) >= count5)
   {
      double hi = m15[0].high, lo = m15[0].low;
      for(int i = 1; i < count15; i++)
      {
         if(m15[i].high > hi) hi = m15[i].high;
         if(m15[i].low < lo)  lo = m15[i].low;
      }
      double mid = (hi + lo) / 2.0;
      double span = MathMax(_Point * 50, (hi - lo) / g_ZoomY);
      double topPrice = mid + span * 0.6;
      double botPrice = mid - span * 0.6;

      double stepX15 = (double)(chartW - 40) / count15;

      // [07] Desenha Zona FVG M15 se ativado no Visual
      if(Modules[6].showChart && m15[1].low > m15[3].high)
      {
         int fy1 = chartY + (int)((topPrice - m15[1].low) / (topPrice - botPrice) * chartH);
         int fy2 = chartY + (int)((topPrice - m15[3].high) / (topPrice - botPrice) * chartH);
         Canvas.FillRectangle(chartX + 5, fy1, chartX + chartW - 5, fy2, ColorToARGB(clrDodgerBlue, 35));
      }

      // [01] Desenha Candles M15 (Contorno Externo Boneca Russa) e M5 (Interno)
      for(int i = count15 - 1; i >= 0; i--)
      {
         int idxDraw = (count15 - 1) - i;
         int xLeft  = chartX + 20 + (int)(idxDraw * stepX15);
         int xRight = xLeft + (int)(stepX15 * 0.88);
         int xMid   = (xLeft + xRight) / 2;

         if(Modules[0].showChart)
         {
            int yOpen  = chartY + (int)((topPrice - m15[i].open) / (topPrice - botPrice) * chartH);
            int yClose = chartY + (int)((topPrice - m15[i].close) / (topPrice - botPrice) * chartH);
            int yHigh  = chartY + (int)((topPrice - m15[i].high) / (topPrice - botPrice) * chartH);
            int yLow   = chartY + (int)((topPrice - m15[i].low) / (topPrice - botPrice) * chartH);

            uint c15 = (m15[i].close >= m15[i].open) ? ColorToARGB(clrLimeGreen, 220) : ColorToARGB(clrCrimson, 220);
            if(g_ShowWicks) Canvas.Line(xMid, yHigh, xMid, yLow, c15);
            Canvas.Rectangle(xLeft, MathMin(yOpen, yClose), xRight, MathMax(yOpen, yClose) + 1, c15);
            Canvas.Rectangle(xLeft+1, MathMin(yOpen, yClose)+1, xRight-1, MathMax(yOpen, yClose), c15);
         }

         // Desenha os 3 Candles M5 internos correspondentes a este M15
         int subW = (xRight - xLeft - 6) / 3;
         for(int k = 2; k >= 0; k--)
         {
            int m5Idx = i * 3 + k;
            if(m5Idx >= count5) continue;

            int sx1 = xLeft + 3 + (2 - k) * subW;
            int sx2 = sx1 + MathMax(3, subW - 2);
            int syO = chartY + (int)((topPrice - m5[m5Idx].open) / (topPrice - botPrice) * chartH);
            int syC = chartY + (int)((topPrice - m5[m5Idx].close) / (topPrice - botPrice) * chartH);
            uint c5 = (m5[m5Idx].close >= m5[m5Idx].open) ? ColorToARGB(C'63,185,80', 240) : ColorToARGB(C'248,81,73', 240);

            Canvas.FillRectangle(sx1, MathMin(syO, syC), sx2, MathMax(syO, syC) + 2, c5);
         }
      }

      // [08] Linha de Stop Dinâmico AI_MA
      if(Modules[7].showChart)
      {
         double aiMa[];
         ArraySetAsSeries(aiMa, true);
         if(CopyBuffer(hAI_MA_M5, 0, 0, count5, aiMa) >= count5)
         {
            for(int j = 0; j < count5 - 1; j++)
            {
               int x1 = chartX + chartW - 25 - (int)(j * (stepX15 / 3.0));
               int x2 = chartX + chartW - 25 - (int)((j+1) * (stepX15 / 3.0));
               int y1 = chartY + (int)((topPrice - aiMa[j]) / (topPrice - botPrice) * chartH);
               int y2 = chartY + (int)((topPrice - aiMa[j+1]) / (topPrice - botPrice) * chartH);
               Canvas.Line(x1, y1, x2, y2, ColorToARGB(clrAqua, 255));
            }
         }
      }
   }

   // --- 3. PAINEL DIREITO: CHECKLIST PONDERADO (0 A 100%) ---
   if(g_ShowChecklist)
   {
      int px = W - sideW - 5;
      int py = topH + 15;
      int ph = H - topH - botH - 30;
      Canvas.FillRectangle(px, py, px + sideW - 5, py + ph, ColorToARGB(C'22,27,34', 255));
      Canvas.Rectangle(px, py, px + sideW - 5, py + ph, ColorToARGB(C'48,54,61', 255));

      Canvas.FontSet("Segoe UI", 13, FW_BOLD);
      Canvas.TextOut(px + 12, py + 10, "MATRIZ DE DECISÃO (0 - 100%)", ColorToARGB(clrWhite, 255));

      // Barras de Score Total (Compra vs Venda)
      Canvas.FontSet("Segoe UI", 12, FW_BOLD);
      Canvas.TextOut(px + 12, py + 34, StringFormat("COMPRA: %.1f%%", g_FinalBuyScore), ColorToARGB(clrLime, 255));
      Canvas.TextOut(px + 185, py + 34, StringFormat("VENDA: %.1f%%", g_FinalSellScore), ColorToARGB(clrTomato, 255));

      int rowY = py + 62;
      int rowH = MathMax(26, (ph - 75) / 10);

      for(int i = 0; i < 10; i++)
      {
         uint rowBg = (i % 2 == 0) ? ColorToARGB(C'28,33,40', 255) : ColorToARGB(C'22,27,34', 255);
         Canvas.FillRectangle(px + 6, rowY, px + sideW - 11, rowY + rowH - 2, rowBg);

         // Botão [V] Visual no Gráfico
         uint vCol = Modules[i].showChart ? ColorToARGB(C'31,111,235', 255) : ColorToARGB(C'48,54,61', 255);
         DrawButton(px + 10, rowY + 3, 22, rowH - 8, "V", vCol, ColorToARGB(clrWhite, 255), "MOD_VIS", i);

         // Botão [D] Decisão no Score
         uint dCol = Modules[i].useDecision ? ColorToARGB(C'35,134,54', 255) : ColorToARGB(C'48,54,61', 255);
         DrawButton(px + 35, rowY + 3, 22, rowH - 8, "D", dCol, ColorToARGB(clrWhite, 255), "MOD_DEC", i);

         Canvas.FontSet("Segoe UI", 11, FW_NORMAL);
         uint txtCol = Modules[i].useDecision ? ColorToARGB(clrWhite, 255) : ColorToARGB(clrGray, 255);
         Canvas.TextOut(px + 64, rowY + 4, Modules[i].name, txtCol);

         // Peso e Leitura Atual
         string ptsStr = StringFormat("[Peso:%d] %s", Modules[i].weight, Modules[i].statusText);
         Canvas.TextOut(px + 205, rowY + 4, ptsStr, ColorToARGB(clrLightSteelBlue, 255));

         rowY += rowH;
      }
   }

   // --- 4. BARRA INFERIOR DE VEREDITO OPERACIONAL ---
   int botY = H - botH;
   Canvas.FillRectangle(0, botY, W, H, ColorToARGB(C'22,27,34', 255));
   Canvas.Line(0, botY, W, botY, ColorToARGB(C'48,54,61', 255));

   Canvas.FontSet("Segoe UI", 15, FW_BOLD);
   Canvas.TextOut(20, botY + 16, "VEREDITO: " + g_VerdictText, ColorToARGB(g_VerdictColor, 255));

   string posInfo = StringFormat("Posições Abertas: %d | Lote: %.2f | Corte Mínimo: %.0f%%", CountOpenPositions(), InpLotSize, InpMinScoreOperate);
   Canvas.FontSet("Segoe UI", 12, FW_NORMAL);
   Canvas.TextOut(W - 390, botY + 18, posInfo, ColorToARGB(clrSilver, 255));

   Canvas.Update();
}