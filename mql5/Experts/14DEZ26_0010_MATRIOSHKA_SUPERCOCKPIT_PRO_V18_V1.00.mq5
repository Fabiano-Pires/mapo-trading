//+------------------------------------------------------------------+
//|                      Matrioshka_SuperCockpit_Pro_V18_14DEZ26.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                Matrioshka_SuperCockpit_V18_PRO.mq5 |
//|     Boneca Russa Gigante (S10 a MN1) + Visor 10s HFT + Matriz 100% |
//+------------------------------------------------------------------+
#property copyright "Fabiano Correia Pires Monteiro"
#property version   "18.00"
#property strict

#include <Canvas\Canvas.mqh>
#include <Trade\Trade.mqh>

#define NBTN_MAX 160

enum ENUM_MA_TIPO { MA_SMA = 0, MA_EMA = 1, MA_RMA = 2, MA_WMA = 3 };

//+------------------------------------------------------------------+
//| INPUTS - CONFIGURAÇÃO GERAL, HFT E MATRIZ 0 A 100%               |
//+------------------------------------------------------------------+
input group "=== 0. AUTOMACAO, HFT & GESTAO EM DOLARES ==="
input bool         InpAutoTrade         = true;       // Ativar Robo Automatico ao Iniciar
input double       InpMinScoreOperate   = 65.0;       // Nota Minima (0 a 100%) para Entrar
input bool         InpAgendaAtiva       = false;      // false = Opera 24h (Destravado para Ouro/Cripto)
input string       InpHorarioInicio     = "00:00";    // Inicio (se Agenda = true)
input string       InpHorarioFim        = "23:59";    // Fim (se Agenda = true)
input int          InpMaxPos            = 10;         // Maximo de Posicoes Simultaneas
input int          InpRajadaAuto        = 2;          // Ordens por Sinal (1 = Unica, >1 = Rajada)
input double       InpLote              = 0.01;       // Lote por Ordem
input double       InpMetaDisparoUSD    = 5.00;       // Lucro ($) que Arma Trava de Lucro
input double       InpTravaLucroUSD     = 1.50;       // Recuo Maximo ($) apos Armar Meta
input double       InpPerdaMaxUSD       = 25.00;      // Stop Global em Dolares (0 = Desliga)
input double       InpAlvoUSD           = 6.00;       // Take Profit por Ordem ($)
input double       InpStopUSD           = 6.00;       // Stop Loss Base por Ordem ($)
input bool         InpStopAI_MA         = true;       // Usar Linha AI_MA como Stop Inteligente
input int          InpMaxSpread         = 500;        // Spread Maximo (Pontos, 0 = Ignora)
input ulong        InpMagic             = 20261818;   // Magic Number

input group "=== 1. BONECA RUSSA PRINCIPAL (S10 ATE MN1) ==="
input ENUM_TIMEFRAMES InpTF_Macro       = PERIOD_M15; // Tempo Grafico Principal da Boneca
input int          InpQtdCandles        = 8;          // Quantidade de Candles Macro na Tela
input double       InpLarguraPrincipalPct = 71.0;     // Largura da Boneca Principal (% da Tela)

input group "=== 2. VISOR CANTO DIREITO: CANDLES 10 SEGUNDOS (GRID/HFT) ==="
input int          InpSegundos10s       = 10;         // Tempo do Micro Candle (Segundos)
input int          InpQtdCandles10s     = 45;         // Quantidade de Candles 10s
input bool         Inp10sHeikenAshi     = true;       // Usar Heikin Ashi no Visor 10s
input bool         InpHFT_Rajada10s     = true;       // Permitir Disparo HFT na Rajada de 10s
input int          InpImpulseCandles    = 2;          // Candles seguidos para detectar Rajada 10s
input double       InpBodyMult          = 1.6;        // Multiplicador de Corpo para Rajada 10s
input int          InpMA1_Periodo       = 9;          // Media 1 (10s)
input int          InpMA2_Periodo       = 21;         // Media 2 (10s)
input int          InpMA3_Periodo       = 50;         // Media 3 (10s)

input group "=== 3. CHECKLIST DE 10 INDICADORES (PESO 0 A 20 = 100%) ==="
// [01] Estrutura Boneca Russa
input bool   Inp01_Show = true;  input bool Inp01_Dec = true;  input int Inp01_Peso = 15; // [01] Boneca Russa Macro
// [02] EMAs 20/50/200
input bool   Inp02_Show = true;  input bool Inp02_Dec = true;  input int Inp02_Peso = 10; // [02] EMAs 20/50/200
// [03] Radar MTF (M1 a H4)
input bool   Inp03_Show = true;  input bool Inp03_Dec = true;  input int Inp03_Peso = 10; // [03] Radar MTF (M1-H4)
// [04] Pressao Vol % (Comprador vs Vendedor)
input bool   Inp04_Show = true;  input bool Inp04_Dec = true;  input int Inp04_Peso = 15; // [04] Pressao Vol %
// [05] Anti-Inercia ATR
input bool   Inp05_Show = true;  input bool Inp05_Dec = true;  input int Inp05_Peso = 5;  // [05] Anti-Inercia ATR
// [06] UT Bot Heikin Ashi
input bool   Inp06_Show = true;  input bool Inp06_Dec = true;  input int Inp06_Peso = 15; // [06] UT Bot Heikin Ashi
// [07] Zonas FVG / SMC
input bool   Inp07_Show = true;  input bool Inp07_Dec = true;  input int Inp07_Peso = 10; // [07] Zonas FVG / SMC
// [08] Trilho Stop AI_MA
input bool   Inp08_Show = true;  input bool Inp08_Dec = true;  input int Inp08_Peso = 5;  // [08] Trilho Stop AI_MA
// [09] Micro 10s + Rajada HFT
input bool   Inp09_Show = true;  input bool Inp09_Dec = true;  input int Inp09_Peso = 10; // [09] Micro 10s & Rajada
// [10] Spread & Liquidez
input bool   Inp10_Show = false; input bool Inp10_Dec = true;  input int Inp10_Peso = 5;  // [10] Spread & Liquidez

//+------------------------------------------------------------------+
//| ESTRUTURAS DE DADOS                                              |
//+------------------------------------------------------------------+
struct IndicatorModule
  {
   string name;
   bool   showChart;
   bool   useDecision;
   int    weight;
   double buyPoints;
   double sellPoints;
   string statusText;
  };

struct Bar10 { datetime time; double open, high, low, close; long vol; };

IndicatorModule Modules[10];
CCanvas cvMain, cvRight;
CTrade  trade;
string  P = "BR18_" + IntegerToString(ChartID()) + "_";

// Todos os Timeframes de M1 até MN1
ENUM_TIMEFRAMES g_AllTF[9] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_M30, PERIOD_H1, PERIOD_H4, PERIOD_D1, PERIOD_W1, PERIOD_MN1};

// Paletas de Cores (Igual Imagem 2)
color g_palUp[3][4] = {{C'22,163,74',  C'14,165,233', C'234,179,8',  C'0,229,255'},
                       {C'0,255,140',  C'0,200,255',  C'160,255,0',  C'255,230,0'},
                       {C'220,235,255',C'100,190,255',C'80,230,180', C'255,210,90'}};
color g_palDn[3][4] = {{C'220,38,38',  C'217,119,6',  C'168,85,247', C'244,63,94'},
                       {C'255,0,110',  C'255,120,0',  C'210,0,255',  C'255,80,80'},
                       {C'255,110,110',C'255,165,70', C'190,120,255',C'255,90,150'}};

// Estado Visual da Boneca Russa Principal
ENUM_TIMEFRAMES g_TF = PERIOD_M15;
int    g_Qtd = 8, g_Offset = 0, g_Palette = 0, g_Opac = 225, g_Gap = 12, g_FontMain = 10, g_BgIdx = 0;
bool   g_MacroCheio = true, g_Pavio = true, g_Lay[3] = {true, true, true}, g_ShowS10 = true, g_Grade = true;
double g_ZoomY = 1.0, g_PanY = 0.0;

// Estado Operacional & HFT
bool   g_AutoTrade = true, g_MetaArmada = false, g_GridStop = false, g_TrailOn = true;
int    g_AbaDir = 0; // 0 = Checklist 0-100%, 1 = Ordens/Grid/HFT, 2 = Parametros
double g_Lote = 0.01, g_AlvoUSD = 6.0, g_PicoLucro = 0.0;
int    g_Rajada = 2, g_GridN = 5, g_GridDist = 150, g_DistPend = 200;
double g_BuyScore = 0, g_SellScore = 0;
string g_Veredito = "INICIANDO...", g_StatusOp = "AGUARDANDO SINAL";
color  g_VereditoCor = clrSilver;
datetime g_LastBarTrade = 0;

// Estado do Visor 10s
bool   g_10sHA = true, g_10sSetas = true, g_10sRajada = true, g_MaOn[3] = {true, true, true};
int    g_Qtd10s = 45, g_10sDir = 0;
double g_10Zoom = 1.0;
double g10o[], g10h[], g10l[], g10c[], g10tr[], g10m1[], g10m2[], g10m3[], g10atr[];
bool   g10buy[], g10sell[];
int    g10bd[], g10n = 0;
long   g10vol[];

// Handles Nativos
int hEMA20, hEMA50, hEMA200, hATR14, hAI_MA, hEMA_M1, hEMA_H1, hEMA_H4;

// Botões
string g_bn[NBTN_MAX];
int    g_bw[NBTN_MAX], g_bp[NBTN_MAX], g_bgrp[NBTN_MAX], g_nb = 0;
int    g_MainBtnBot = 36, g_RightBtnBot = 65;

//+------------------------------------------------------------------+
//| UTILITÁRIOS DE TEMPO, PREÇO E CONVERSÃO                          |
//+------------------------------------------------------------------+
string TFName(ENUM_TIMEFRAMES tf) { string s = EnumToString(tf); StringReplace(s, "PERIOD_", ""); return s; }
double Clamp(double v, double mn, double mx) { return MathMax(mn, MathMin(mx, v)); }

int TFIndex(ENUM_TIMEFRAMES tf)
  {
   for(int i = 0; i < 9; i++) if(g_AllTF[i] == tf) return i;
   return 2; // M15 padrão
  }

ENUM_TIMEFRAMES StepTF(ENUM_TIMEFRAMES tf, int dir)
  {
   int idx = MathMax(0, MathMin(8, TFIndex(tf) + dir));
   return g_AllTF[idx];
  }

// Retorna o timeframe da camada interna (ex: se Macro = MN1 -> W1, D1, H4; se M30 -> M15, M5, M1)
ENUM_TIMEFRAMES GetInnerTF(ENUM_TIMEFRAMES macro, int layer)
  {
   int idx = TFIndex(macro) - 1 - layer;
   if(idx < 0) return PERIOD_CURRENT;
   return g_AllTF[idx];
  }

int PrecoY(double p, double pMax, double pMin, int topY, int botY)
  {
   if(pMax <= pMin) return (topY + botY) / 2;
   int y = topY + (int)MathRound(((pMax - p) / (pMax - pMin)) * (botY - topY));
   return MathMax(topY, MathMin(botY, y));
  }

string TempoRestante(ENUM_TIMEFRAMES tf)
  {
   datetime t0 = iTime(_Symbol, tf, 0);
   datetime now = TimeCurrent();
   if(now <= 0) now = iTime(_Symbol, PERIOD_M1, 0);
   int rest = MathMax(0, (int)((t0 + PeriodSeconds(tf)) - now));
   int d = rest / 86400, h = (rest % 86400) / 3600, m = (rest % 3600) / 60, s = rest % 60;
   if(d > 0) return StringFormat("%dd %02d:%02d", d, h, m);
   if(h > 0) return StringFormat("%02d:%02d:%02d", h, m, s);
   return StringFormat("%02d:%02d", m, s);
  }

void SetModule(int idx, string name, bool show, bool useDec, int weight)
  {
   Modules[idx].name        = name;
   Modules[idx].showChart   = show;
   Modules[idx].useDecision = useDec;
   Modules[idx].weight      = MathMin(20, MathMax(0, weight));
   Modules[idx].buyPoints   = 0.0;
   Modules[idx].sellPoints  = 0.0;
   Modules[idx].statusText  = "--";
  }

void InitModules()
  {
   SetModule(0, "01. Boneca Russa",   Inp01_Show, Inp01_Dec, Inp01_Peso);
   SetModule(1, "02. EMAs 20/50/200", Inp02_Show, Inp02_Dec, Inp02_Peso);
   SetModule(2, "03. Radar MTF",      Inp03_Show, Inp03_Dec, Inp03_Peso);
   SetModule(3, "04. Pressao Vol %",  Inp04_Show, Inp04_Dec, Inp04_Peso);
   SetModule(4, "05. Anti-Inercia",   Inp05_Show, Inp05_Dec, Inp05_Peso);
   SetModule(5, "06. UT Bot HA",      Inp06_Show, Inp06_Dec, Inp06_Peso);
   SetModule(6, "07. Zonas FVG/SMC",  Inp07_Show, Inp07_Dec, Inp07_Peso);
   SetModule(7, "08. Stop AI_MA",     Inp08_Show, Inp08_Dec, Inp08_Peso);
   SetModule(8, "09. Micro 10s/Raj",  Inp09_Show, Inp09_Dec, Inp09_Peso);
   SetModule(9, "10. Spread/Liq.",    Inp10_Show, Inp10_Dec, Inp10_Peso);
  }




//+------------------------------------------------------------------+
//| CÁLCULO DOS CANDLES DE 10 SEGUNDOS (VISOR CANTO DIREITO + S10)   |
//+------------------------------------------------------------------+
//--- VARIÁVEIS DE CONTROLE DE PERFORMANCE (ANTI-TRAVAMENTO) ---
ulong g_Last10sCalcMs = 0;
ulong g_LastRenderMs  = 0;

//+------------------------------------------------------------------+
//| COLETA OTIMIZADA DE CANDLES 10S (COM CACHE DE 1 SEGUNDO)         |
//+------------------------------------------------------------------+
int ColetarBars10s(int maxBars, Bar10 &bars[])
  {
   ArrayResize(bars, 0);
   int sec = MathMax(2, InpSegundos10s);
   datetime now = TimeCurrent();
   if(now <= 0) now = iTime(_Symbol, PERIOD_M1, 0);
   datetime from = now - (datetime)(sec * (maxBars + 5));

   MqlTick ticks[];
   int total = CopyTicksRange(_Symbol, ticks, COPY_TICKS_INFO, (ulong)from * 1000, (ulong)(now + 1) * 1000);
   
   // Limita processamento máximo para nunca travar a CPU em picos de volatilidade
   int startIdx = (total > 15000) ? (total - 15000) : 0;

   if(total > 0)
     {
      int idx = startIdx;
      while(idx < total)
        {
         long bucket = ((long)ticks[idx].time / sec) * sec;
         double o = (ticks[idx].bid > 0) ? ticks[idx].bid : ticks[idx].last;
         double h = o, l = o, c = o;
         long tv = 0;
         while(idx < total && ((long)ticks[idx].time / sec) * sec == bucket)
           {
            double pr = (ticks[idx].bid > 0) ? ticks[idx].bid : ticks[idx].last;
            if(pr > 0)
              {
               if(o <= 0) { o = h = l = c = pr; }
               if(pr > h) h = pr;
               if(pr < l) l = pr;
               c = pr; tv++;
              }
            idx++;
           }
         if(o > 0)
           {
            int k = ArraySize(bars);
            ArrayResize(bars, k + 1);
            bars[k].time = (datetime)bucket; bars[k].open = o; bars[k].high = h;
            bars[k].low = l; bars[k].close = c; bars[k].vol = tv;
           }
        }
     }

   if(ArraySize(bars) < 10)
     {
      ArrayResize(bars, 0);
      MqlRates m1[]; ArraySetAsSeries(m1, false);
      int nm = CopyRates(_Symbol, PERIOD_M1, 0, (maxBars / 6) + 3, m1);
      for(int i = 0; i < nm; i++)
        {
         double stepP = (m1[i].close - m1[i].open) / 6.0;
         for(int s = 0; s < 6; s++)
           {
            int k = ArraySize(bars); ArrayResize(bars, k + 1);
            double o = m1[i].open + stepP * s, c = m1[i].open + stepP * (s + 1);
            bars[k].time = m1[i].time + s * 10; bars[k].open = o; bars[k].close = c;
            bars[k].high = (s == 2) ? m1[i].high : MathMax(o, c);
            bars[k].low  = (s == 4) ? m1[i].low  : MathMin(o, c);
            bars[k].vol  = MathMax(1, m1[i].tick_volume / 6);
           }
        }
     }

   int n = ArraySize(bars);
   if(n > maxBars)
     {
      Bar10 trim[]; ArrayResize(trim, maxBars);
      for(int i = 0; i < maxBars; i++) trim[i] = bars[n - maxBars + i];
      ArrayResize(bars, maxBars);
      for(int i = 0; i < maxBars; i++) bars[i] = trim[i];
      return maxBars;
     }
   return n;
  }

//+------------------------------------------------------------------+
//| DESENHO S10 INTERNO PROTEGIDO CONTRA SOBRECARGA                  |
//+------------------------------------------------------------------+
void DrawS10Inside(CCanvas &cv, datetime tI, datetime tF, int secM, int xs, int xe, double pMax, double pMin, int topY, int botY, bool fill, uchar op)
  {
   // Só desenha micro-candles S10 dentro da Boneca se o TF principal for M15 ou menor (evita travar)
   if(secM > 900) return;
   double pps = (double)(xe - xs) / (double)secM;
   if(pps * 10.0 < 2.0) return;

   MqlTick tk[];
   int tot = CopyTicksRange(_Symbol, tk, COPY_TICKS_INFO, (ulong)tI * 1000, (ulong)tF * 1000);
   if(tot <= 0 || tot > 30000) return;

   int i = 0;
   while(i < tot)
     {
      long b = ((long)tk[i].time / 10) * 10;
      double o = tk[i].bid, h = o, l = o, c = o;
      while(i < tot && ((long)tk[i].time / 10) * 10 == b)
        {
         double pr = tk[i].bid;
         if(pr > 0) { if(o <= 0) { o = h = l = c = pr; } if(pr > h) h = pr; if(pr < l) l = pr; c = pr; }
         i++;
        }
      int sb = (int)(b - (long)tI);
      if(o > 0 && sb >= 0 && sb < secM)
        {
         int bx1 = xs + (int)MathRound(sb * pps);
         int bx2 = xs + (int)MathRound((sb + 10) * pps) - 1;
         if(bx2 >= bx1) DrawCandle(cv, bx1, bx2, o, h, l, c, pMax, pMin, topY, botY, g_palUp[g_Palette][3], g_palDn[g_Palette][3], fill, 1, g_Pavio, op);
        }
     }
  }

//+------------------------------------------------------------------+
//| LOOP PRINCIPAL OTIMIZADO (EXECUÇÃO RÁPIDA + VISUAL LEVE)         |
//+------------------------------------------------------------------+
void OnTick()
  {
   ulong nowMs = GetTickCount();

   // 1. Verifica cliques no Testador de Estratégias imediatamente
   if(MQLInfoInteger(MQL_TESTER))
     {
      for(int i = 0; i < g_nb; i++)
        {
         string o = P + g_bn[i];
         if(ObjectGetInteger(0, o, OBJPROP_STATE))
           {
            ObjectSetInteger(0, o, OBJPROP_STATE, false);
            HandleButton(g_bn[i]);
            g_LastRenderMs = 0; // Força atualização visual imediata após o clique
           }
        }
     }

   // 2. Atualiza cálculo dos 10s no máximo 2x por segundo (500ms) para não travar a CPU
   if(nowMs - g_Last10sCalcMs >= 500)
     {
      g_Last10sCalcMs = nowMs;
      Calc10s();
     }

   // 3. Motor de Decisão e Execução de Ordens (Roda ultra-rápido em todo tick!)
   UpdateDecisionMatrix();
   ProtegerMetaGlobal();
   ExecutarAutomacao();

   // 4. Atualiza o Canvas Visual no máximo a cada 400ms (evita gargalo de placa de vídeo/CPU)
   if(nowMs - g_LastRenderMs >= 400)
     {
      g_LastRenderMs = nowMs;
      UpdateLayoutAndButtons();
     }
  }

void OnTimer()
  {
   ulong nowMs = GetTickCount();
   if(nowMs - g_Last10sCalcMs >= 500)
     {
      g_Last10sCalcMs = nowMs;
      Calc10s();
     }
   UpdateDecisionMatrix();
   if(nowMs - g_LastRenderMs >= 400)
     {
      g_LastRenderMs = nowMs;
      UpdateLayoutAndButtons();
     }
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE)
     {
      g_LastRenderMs = GetTickCount();
      UpdateLayoutAndButtons();
     }
   else if(id == CHARTEVENT_OBJECT_CLICK && StringFind(sparam, P) == 0)
     {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      HandleButton(StringSubstr(sparam, StringLen(P)));
      g_Last10sCalcMs = 0; // Recalcula na hora
      g_LastRenderMs  = GetTickCount();
      Calc10s();
      UpdateDecisionMatrix();
      UpdateLayoutAndButtons();
     }
  }
  
  
void CalcMA_10s(const double &src[], int n, int per, double &out[])
  {
   ArrayResize(out, n);
   if(n <= 0) return;
   double al = 2.0 / (MathMax(1, per) + 1.0);
   out[0] = src[0];
   for(int i = 1; i < n; i++) out[i] = src[i] * al + out[i - 1] * (1.0 - al);
  }

void Calc10s()
  {
   Bar10 bars[];
   int n = ColetarBars10s(g_Qtd10s + 40, bars);
   if(n < 6) { g10n = 0; return; }

   ArrayResize(g10o, n); ArrayResize(g10h, n); ArrayResize(g10l, n); ArrayResize(g10c, n);
   ArrayResize(g10tr, n); ArrayResize(g10atr, n); ArrayResize(g10buy, n); ArrayResize(g10sell, n);
   ArrayResize(g10bd, n); ArrayResize(g10vol, n);

   for(int i = 0; i < n; i++)
     {
      if(g_10sHA)
        {
         g10c[i] = (bars[i].open + bars[i].high + bars[i].low + bars[i].close) / 4.0;
         g10o[i] = (i == 0) ? (bars[0].open + bars[0].close) / 2.0 : (g10o[i - 1] + g10c[i - 1]) / 2.0;
         g10h[i] = MathMax(bars[i].high, MathMax(g10o[i], g10c[i]));
         g10l[i] = MathMin(bars[i].low,  MathMin(g10o[i], g10c[i]));
        }
      else { g10o[i] = bars[i].open; g10h[i] = bars[i].high; g10l[i] = bars[i].low; g10c[i] = bars[i].close; }
      g10vol[i] = bars[i].vol;

      double tr = (i == 0) ? (bars[0].high - bars[0].low)
                  : MathMax(bars[i].high - bars[i].low, MathMax(MathAbs(bars[i].high - bars[i - 1].close), MathAbs(bars[i].low - bars[i - 1].close)));
      g10atr[i] = (i == 0) ? tr : (g10atr[i - 1] * 9.0 + tr) / 10.0;

      double nLoss = 1.6 * g10atr[i];
      if(i == 0) g10tr[i] = g10c[0] - nLoss;
      else
        {
         if(g10c[i] > g10tr[i - 1] && g10c[i - 1] > g10tr[i - 1]) g10tr[i] = MathMax(g10tr[i - 1], g10c[i] - nLoss);
         else if(g10c[i] < g10tr[i - 1] && g10c[i - 1] < g10tr[i - 1]) g10tr[i] = MathMin(g10tr[i - 1], g10c[i] + nLoss);
         else if(g10c[i] > g10tr[i - 1]) g10tr[i] = g10c[i] - nLoss;
         else g10tr[i] = g10c[i] + nLoss;
        }
      g10buy[i]  = (i > 0 && g10c[i - 1] < g10tr[i - 1] && g10c[i] > g10tr[i]);
      g10sell[i] = (i > 0 && g10c[i - 1] > g10tr[i - 1] && g10c[i] < g10tr[i]);
     }
   g_10sDir = (g10c[n - 1] > g10tr[n - 1]) ? 1 : -1;

   CalcMA_10s(g10c, n, InpMA1_Periodo, g10m1);
   CalcMA_10s(g10c, n, InpMA2_Periodo, g10m2);
   CalcMA_10s(g10c, n, InpMA3_Periodo, g10m3);

   // Detecção de Rajada HFT nos 10s (Corpo explosivo consecutivo)
   ArrayInitialize(g10bd, 0);
   double soma = 0;
   for(int i = 0; i < n; i++) soma += MathAbs(bars[i].close - bars[i].open);
   double meanBody = soma / n;
   int imp = MathMax(1, InpImpulseCandles);
   if(meanBody > 0 && n > imp + 2)
     {
      for(int i = n - 1; i >= imp; i--)
        {
         bool up = true, dn = true;
         for(int k = 0; k < imp; k++)
           {
            double cBody = bars[i - k].close - bars[i - k].open;
            if(cBody <= 0 || MathAbs(cBody) < meanBody * InpBodyMult) up = false;
            if(cBody >= 0 || MathAbs(cBody) < meanBody * InpBodyMult) dn = false;
           }
         if(up) g10bd[i] = 1;
         else if(dn) g10bd[i] = -1;
        }
     }
   g10n = n;
  }

//+------------------------------------------------------------------+
//| CÁLCULO DA MATRIZ DE DECISÃO PONDERADA (0 A 100%)                |
//+------------------------------------------------------------------+
void UpdateDecisionMatrix()
  {
   MqlRates r[]; ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, g_TF, 0, 20, r) < 15) return;

   double e20[], e50[], e200[], atr[], aima[], em1[], eh1[], eh4[];
   ArraySetAsSeries(e20, true); ArraySetAsSeries(e50, true); ArraySetAsSeries(e200, true);
   ArraySetAsSeries(atr, true); ArraySetAsSeries(aima, true);
   ArraySetAsSeries(em1, true); ArraySetAsSeries(eh1, true); ArraySetAsSeries(eh4, true);

   CopyBuffer(hEMA20, 0, 0, 3, e20);
   CopyBuffer(hEMA50, 0, 0, 3, e50);
   CopyBuffer(hEMA200, 0, 0, 3, e200);
   CopyBuffer(hATR14, 0, 0, 8, atr);
   CopyBuffer(hAI_MA, 0, 0, 5, aima);
   CopyBuffer(hEMA_M1, 0, 0, 2, em1);
   CopyBuffer(hEMA_H1, 0, 0, 2, eh1);
   CopyBuffer(hEMA_H4, 0, 0, 2, eh4);

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   // [01] Boneca Russa Macro
   double w0 = Modules[0].weight;
   if(r[0].close > r[0].open) { Modules[0].buyPoints = w0; Modules[0].sellPoints = 0; Modules[0].statusText = "ALTA"; }
   else                       { Modules[0].buyPoints = 0; Modules[0].sellPoints = w0; Modules[0].statusText = "BAIXA"; }

   // [02] EMAs 20/50/200
   double w1 = Modules[1].weight;
   if(bid > e20[0] && e20[0] > e50[0])      { Modules[1].buyPoints = w1; Modules[1].sellPoints = 0; Modules[1].statusText = "TEND. ALTA"; }
   else if(bid < e20[0] && e20[0] < e50[0]) { Modules[1].buyPoints = 0; Modules[1].sellPoints = w1; Modules[1].statusText = "TEND. BAIXA"; }
   else                                     { Modules[1].buyPoints = w1*0.4; Modules[1].sellPoints = w1*0.4; Modules[1].statusText = "CRUZANDO"; }

   // [03] Radar MTF
   double w2 = Modules[2].weight;
   int bull = (bid > em1[0]) + (bid > aima[0]) + (bid > e20[0]) + (bid > eh1[0]) + (bid > eh4[0]);
   Modules[2].buyPoints  = w2 * (bull / 5.0);
   Modules[2].sellPoints = w2 * ((5 - bull) / 5.0);
   Modules[2].statusText = IntegerToString(bull) + "/5 ALTA";

   // [04] Pressao Vol %
   double w3 = Modules[3].weight;
   double rng = MathMax(_Point, r[0].high - r[0].low);
   double bPct = Clamp(((r[0].close - r[0].low) / rng) * 100.0, 5.0, 95.0);
   double sPct = 100.0 - bPct;
   Modules[3].buyPoints  = (bPct >= 55.0) ? w3 : w3 * (bPct / 100.0);
   Modules[3].sellPoints = (sPct >= 55.0) ? w3 : w3 * (sPct / 100.0);
   Modules[3].statusText = StringFormat("C:%.0f%% V:%.0f%%", bPct, sPct);

   // [05] Anti-Inercia ATR
   double w4 = Modules[4].weight;
   double atrMed = (atr[1] + atr[2] + atr[3] + atr[4]) / 4.0;
   bool inercia = (atr[0] < atrMed * 0.65);
   Modules[4].buyPoints  = inercia ? 0 : w4;
   Modules[4].sellPoints = inercia ? 0 : w4;
   Modules[4].statusText = inercia ? "INERCIA" : "ATIVO";

   // [06] UT Bot HA (no TF ativo)
   double w5 = Modules[5].weight;
   double nLoss = 1.8 * atr[0];
   bool utUp = (r[0].close > aima[0] - nLoss * 0.2);
   Modules[5].buyPoints  = utUp ? w5 : 0;
   Modules[5].sellPoints = !utUp ? w5 : 0;
   Modules[5].statusText = utUp ? "COMPRA" : "VENDA";

   // [07] Zonas FVG / SMC
   double w6 = Modules[6].weight;
   bool fvgUp = (r[1].low > r[3].high), fvgDn = (r[1].high < r[3].low);
   Modules[6].buyPoints  = fvgUp ? w6 : (fvgDn ? 0 : w6 * 0.5);
   Modules[6].sellPoints = fvgDn ? w6 : (fvgUp ? 0 : w6 * 0.5);
   Modules[6].statusText = fvgUp ? "FVG ALTA" : (fvgDn ? "FVG BAIXA" : "NEUTRO");

   // [08] Trilho Stop AI_MA
   double w7 = Modules[7].weight;
   Modules[7].buyPoints  = (bid > aima[0]) ? w7 : 0;
   Modules[7].sellPoints = (bid < aima[0]) ? w7 : 0;
   Modules[7].statusText = (bid > aima[0]) ? "ACIMA MA" : "ABAIXO MA";

   // [09] Micro 10s + Rajada HFT
   double w8 = Modules[8].weight;
   int raj10 = (g10n > 2 && g10bd[g10n - 1] != 0) ? g10bd[g10n - 1] : g_10sDir;
   Modules[8].buyPoints  = (raj10 > 0) ? w8 : 0;
   Modules[8].sellPoints = (raj10 < 0) ? w8 : 0;
   Modules[8].statusText = (raj10 > 0) ? "10s ALTA" : "10s BAIXA";

   // [10] Spread & Liquidez
   double w9 = Modules[9].weight;
   long spr = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   bool sprOk = (InpMaxSpread <= 0 || spr <= InpMaxSpread);
   Modules[9].buyPoints  = sprOk ? w9 : 0;
   Modules[9].sellPoints = sprOk ? w9 : 0;
   Modules[9].statusText = sprOk ? ("SPR " + IntegerToString(spr)) : "SPR ALTO";

   // Soma Ponderada Normalizada (0 a 100%)
   double totPeso = 0, sumB = 0, sumS = 0;
   for(int i = 0; i < 10; i++)
     {
      if(Modules[i].useDecision && Modules[i].weight > 0)
        {
         totPeso += Modules[i].weight;
         sumB    += Modules[i].buyPoints;
         sumS    += Modules[i].sellPoints;
        }
     }
   g_BuyScore  = (totPeso > 0) ? (sumB / totPeso) * 100.0 : 0;
   g_SellScore = (totPeso > 0) ? (sumS / totPeso) * 100.0 : 0;

   if(g_BuyScore >= InpMinScoreOperate && g_BuyScore > g_SellScore)
     { g_Veredito = StringFormat("COMPRA LIBERADA (%.1f%%)", g_BuyScore); g_VereditoCor = clrLime; }
   else if(g_SellScore >= InpMinScoreOperate && g_SellScore > g_BuyScore)
     { g_Veredito = StringFormat("VENDA LIBERADA (%.1f%%)", g_SellScore); g_VereditoCor = clrTomato; }
   else
     { g_Veredito = StringFormat("AGUARDANDO >= %.0f%% (C:%.0f%% V:%.0f%%)", InpMinScoreOperate, g_BuyScore, g_SellScore); g_VereditoCor = clrGold; }
  }

//+------------------------------------------------------------------+
//| EXECUÇÃO DE ORDENS, GRID HFT & PROTEÇÃO EM DÓLARES               |
//+------------------------------------------------------------------+
double DistUSD(double lot, double usd)
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0 || ts <= 0 || lot <= 0) return _Point * 300;
   return (usd / (lot * tv)) * ts;
  }

int ContarPos()
  {
   int c = 0;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic) c++;
     }
   return c;
  }

double LucroAberto()
  {
   double s = 0;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic)
         s += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
   return s;
  }

bool AbrirOrdem(bool buy, string cmt)
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double entry = buy ? ask : bid;
   double slDist = DistUSD(g_Lote, InpStopUSD);
   double tpDist = DistUSD(g_Lote, g_AlvoUSD);

   if(InpStopAI_MA)
     {
      double aima[], atr[]; ArraySetAsSeries(aima, true); ArraySetAsSeries(atr, true);
      if(CopyBuffer(hAI_MA, 0, 0, 2, aima) >= 2 && CopyBuffer(hATR14, 0, 0, 2, atr) >= 2)
        {
         double techDist = MathAbs(entry - aima[0]) + atr[0] * 0.5;
         if(techDist > _Point * 20) slDist = MathMin(slDist * 1.5, MathMax(DistUSD(g_Lote, 2.0), techDist));
        }
     }

   double sl = NormalizeDouble(buy ? entry - slDist : entry + slDist, _Digits);
   double tp = NormalizeDouble(buy ? entry + tpDist : entry - tpDist, _Digits);
   return buy ? trade.Buy(g_Lote, _Symbol, 0, sl, tp, cmt) : trade.Sell(g_Lote, _Symbol, 0, sl, tp, cmt);
  }

void DisparoHFT(bool buy, int qtd, string tag)
  {
   int n = MathMax(1, MathMin(15, qtd));
   for(int i = 0; i < n; i++) AbrirOrdem(buy, tag);
  }

void AbrirGrid10s(bool buy)
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double slD = DistUSD(g_Lote, InpStopUSD), tpD = DistUSD(g_Lote, g_AlvoUSD);
   for(int k = 1; k <= g_GridN; k++)
     {
      double step = g_GridDist * _Point * k;
      double pr = NormalizeDouble(g_GridStop ? (buy ? ask + step : bid - step) : (buy ? ask - step : bid + step), _Digits);
      double sl = NormalizeDouble(buy ? pr - slD : pr + slD, _Digits);
      double tp = NormalizeDouble(buy ? pr + tpD : pr - tpD, _Digits);
      if(g_GridStop) { if(buy) trade.BuyStop(g_Lote, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GRID10_STP"); else trade.SellStop(g_Lote, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GRID10_STP"); }
      else           { if(buy) trade.BuyLimit(g_Lote, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GRID10_LMT"); else trade.SellLimit(g_Lote, pr, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "GRID10_LMT"); }
     }
  }

void FecharTudo()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic)
         trade.PositionClose(tk);
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && (ulong)OrderGetInteger(ORDER_MAGIC) == InpMagic)
         trade.OrderDelete(tk);
     }
  }

void BreakEven()
  {
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      double op = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
      bool isb = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if(isb && bid > op + 30*_Point && (sl == 0 || sl < op)) trade.PositionModify(tk, NormalizeDouble(op, _Digits), tp);
      if(!isb && ask < op - 30*_Point && (sl == 0 || sl > op)) trade.PositionModify(tk, NormalizeDouble(op, _Digits), tp);
     }
  }

void ProtegerMetaGlobal()
  {
   int pos = ContarPos();
   if(pos == 0) { g_MetaArmada = false; g_PicoLucro = 0; return; }
   double pl = LucroAberto();
   if(InpPerdaMaxUSD > 0 && pl <= -InpPerdaMaxUSD) { FecharTudo(); g_StatusOp = "STOP GLOBAL ACIONADO"; return; }
   if(pl > g_PicoLucro) g_PicoLucro = pl;
   if(!g_MetaArmada && pl >= InpMetaDisparoUSD) { g_MetaArmada = true; g_StatusOp = "META ARMADA (TRAVA)"; }
   if(g_MetaArmada && pl < MathMax(InpMetaDisparoUSD, g_PicoLucro - InpTravaLucroUSD))
     { FecharTudo(); g_MetaArmada = false; g_PicoLucro = 0; g_StatusOp = "LUCRO PROTEGIDO!"; }
  }

void ExecutarAutomacao()
  {
   if(!g_AutoTrade) { g_StatusOp = "AUTO DESLIGADO"; return; }
   int pos = ContarPos();
   if(pos >= InpMaxPos) { g_StatusOp = StringFormat("LIMITE POS (%d/%d)", pos, InpMaxPos); return; }

   datetime barNow = iTime(_Symbol, g_TF, 0);
   bool novoCandle = (barNow != g_LastBarTrade);

   // Gatilho 1: Matriz 0 a 100% atingiu a nota mínima
   if(novoCandle && g_BuyScore >= InpMinScoreOperate && g_BuyScore > g_SellScore)
     {
      DisparoHFT(true, MathMin(InpMaxPos - pos, g_Rajada), "MATRIOSHKA_BUY");
      g_LastBarTrade = barNow;
      g_StatusOp = StringFormat("COMPRA EXEC (%.0f%%)", g_BuyScore);
      return;
     }
   if(novoCandle && g_SellScore >= InpMinScoreOperate && g_SellScore > g_BuyScore)
     {
      DisparoHFT(false, MathMin(InpMaxPos - pos, g_Rajada), "MATRIOSHKA_SELL");
      g_LastBarTrade = barNow;
      g_StatusOp = StringFormat("VENDA EXEC (%.0f%%)", g_SellScore);
      return;
     }

   // Gatilho 2: Rajada Explosiva no Visor 10s a favor do Score
   if(InpHFT_Rajada10s && g10n > 2 && g10bd[g10n - 1] != 0 && novoCandle)
     {
      if(g10bd[g10n - 1] > 0 && g_BuyScore >= 55.0)
        { AbrirOrdem(true, "HFT_10S_BUY"); g_LastBarTrade = barNow; g_StatusOp = "HFT 10S COMPRA!"; }
      else if(g10bd[g10n - 1] < 0 && g_SellScore >= 55.0)
        { AbrirOrdem(false, "HFT_10S_SELL"); g_LastBarTrade = barNow; g_StatusOp = "HFT 10S VENDA!"; }
     }
  }

//+------------------------------------------------------------------+
//| DESENHO DA BONECA RUSSA GIGANTE (S10 ATÉ MN1)                    |
//+------------------------------------------------------------------+
void DrawCandle(CCanvas &cv, int x1, int x2, double o, double hi, double lo, double c,
                double pMax, double pMin, int topY, int botY, color cu, color cd, bool fill, int esp, bool pavio, uchar op)
  {
   if(x2 < x1) return;
   bool up = (c >= o);
   color col = up ? cu : cd;
   uint cl = ColorToARGB(col, 255), cb = ColorToARGB(col, op);
   int yO = PrecoY(o, pMax, pMin, topY, botY), yC = PrecoY(c, pMax, pMin, topY, botY);
   int yH = PrecoY(hi, pMax, pMin, topY, botY), yL = PrecoY(lo, pMax, pMin, topY, botY);
   int yT = MathMin(yO, yC), yB = MathMax(yO, yC);
   if(yB - yT < 2) yB = yT + 2;

   if(x2 - x1 < 2) { cv.LineVertical(x1, yH, yL, cl); return; }
   if(pavio)
     {
      int xm = (x1 + x2) / 2;
      if(fill) cv.LineVertical(xm, yH, yL, cl);
      else { if(yH < yT) cv.LineVertical(xm, yH, yT, cl); if(yL > yB) cv.LineVertical(xm, yB, yL, cl); }
     }
   if(fill)
     {
      cv.FillRectangle(x1, yT, x2, yB, cb);
      cv.Rectangle(x1, yT, x2, yB, ColorToARGB(clrBlack, 150));
     }
   else
     {
      for(int b = 0; b < esp; b++)
         if(x1 + b < x2 - b && yT + b < yB - b) cv.Rectangle(x1 + b, yT + b, x2 - b, yB - b, cl);
     }
  }

void RenderMainBoneca(int W, int H)
  {
   color bg = (g_BgIdx == 0) ? C'11,15,22' : (g_BgIdx == 1 ? clrBlack : C'18,24,34');
   cvMain.Erase(ColorToARGB(bg, 255));
   cvMain.Rectangle(0, 0, W - 1, H - 1, ColorToARGB(C'65,80,105', 255));

   MqlRates m[]; ArraySetAsSeries(m, true);
   int nm = CopyRates(_Symbol, g_TF, g_Offset, g_Qtd, m);
   if(nm <= 0) { cvMain.Update(); return; }

   double pMax = -DBL_MAX, pMin = DBL_MAX;
   for(int i = 0; i < nm; i++) { if(m[i].high > pMax) pMax = m[i].high; if(m[i].low < pMin) pMin = m[i].low; }
   double mg = MathMax(_Point * 20, (pMax - pMin) * 0.08);
   pMax += mg; pMin -= mg;
   if(MathAbs(g_ZoomY - 1.0) > 0.01) { double ctr = m[0].close, half = (pMax - pMin) / 2.0 / g_ZoomY; pMax = ctr + half; pMin = ctr - half; }
   if(MathAbs(g_PanY) > 0.001) { double sh = g_PanY * (pMax - pMin); pMax += sh; pMin += sh; }

   int topY = g_MainBtnBot + 8;
   int botY = H - 42;
   int scaleW = 72; // Espaço garantido para os preços nunca ficarem cortados!
   int areaW = W - 16 - scaleW;
   int cw = (areaW - g_Gap * (nm - 1)) / nm;
   if(cw < 8) cw = 8;

   // Grade e Régua de Preços à Direita (Sempre Visível!)
   cvMain.FillRectangle(W - scaleW, topY - 4, W - 2, botY + 4, ColorToARGB(C'16,20,28', 255));
   cvMain.LineVertical(W - scaleW, topY - 4, botY + 4, ColorToARGB(C'55,70,90', 255));
   cvMain.FontSet("Segoe UI", 9, FW_NORMAL);
   for(int g = 0; g <= 6; g++)
     {
      double pr = pMin + (pMax - pMin) * (double)g / 6.0;
      int y = PrecoY(pr, pMax, pMin, topY, botY);
      if(g_Grade) for(int x = 10; x < W - scaleW; x += 12) cvMain.LineHorizontal(x, x + 5, y, ColorToARGB(C'32,40,54', 255));
      cvMain.TextOut(W - scaleW + 6, y - 6, DoubleToString(pr, _Digits), ColorToARGB(clrLightSteelBlue, 255));
     }

   bool fillL[4]; fillL[0] = g_MacroCheio;
   for(int k = 1; k < 4; k++) fillL[k] = !fillL[k - 1];
   int secM = PeriodSeconds(g_TF);
   uchar op = (uchar)g_Opac;

   for(int i = 0; i < nm; i++)
     {
      int mi = nm - 1 - i;
      datetime tI = m[mi].time, tF = tI + secM;
      int x1 = 10 + i * (cw + g_Gap), x2 = x1 + cw;

      MqlDateTime dt; TimeToStruct(tI, dt);
      string lbl = (secM >= 86400) ? StringFormat("%02d/%02d/%02d", dt.day, dt.mon, dt.year%100) : StringFormat("%02d/%02d %02d:%02d", dt.day, dt.mon, dt.hour, dt.min);
      cvMain.FontSet("Segoe UI", 9, FW_BOLD);
      cvMain.TextOut(x1 + 2, botY + 4, lbl, ColorToARGB(clrSilver, 220));

      color mu = g_palUp[g_Palette][0], md = g_palDn[g_Palette][0];
      if(fillL[0]) DrawCandle(cvMain, x1, x2, m[mi].open, m[mi].high, m[mi].low, m[mi].close, pMax, pMin, topY, botY, mu, md, true, 3, g_Pavio, op);

      // Camadas Internas Aninhadas (Ex: H1 -> M15 -> M5 -> M1 -> S10)
      int xs = x1 + 4, xe = x2 - 4, lastK = 0;
      double pxs = (double)(xe - xs) / (double)secM;
      for(int k = 0; k < 3; k++)
        {
         if(!g_Lay[k]) continue;
         ENUM_TIMEFRAMES tk = GetInnerTF(g_TF, k);
         if(tk == PERIOD_CURRENT) continue;
         int ts = PeriodSeconds(tk);
         if(ts <= 0 || ts >= secM || pxs * ts < 1.2) continue;
         MqlRates r[]; ArraySetAsSeries(r, false);
         int n = CopyRates(_Symbol, tk, tI, tF - 1, r);
         if(n <= 0) continue;
         lastK = k + 1;
         for(int j = 0; j < n; j++)
           {
            int sx1 = xs + (int)MathRound((double)(r[j].time - tI) * pxs);
            int sx2 = xs + (int)MathRound((double)(r[j].time + ts - tI) * pxs) - 1;
            DrawCandle(cvMain, sx1, sx2, r[j].open, r[j].high, r[j].low, r[j].close, pMax, pMin, topY, botY,
                       g_palUp[g_Palette][k + 1], g_palDn[g_Palette][k + 1], fillL[k + 1], (k == 0 ? 2 : 1), g_Pavio, op);
           }
        }
      if(g_ShowS10 && secM <= 1800)
         DrawS10Inside(cvMain, tI, tF, secM, xs, xe, pMax, pMin, topY, botY, !fillL[lastK], op);

      if(!fillL[0]) DrawCandle(cvMain, x1, x2, m[mi].open, m[mi].high, m[mi].low, m[mi].close, pMax, pMin, topY, botY, mu, md, false, 3, g_Pavio, op);
     }

   // Linha de Preço Atual (Bid) destacada na régua
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(bid > pMin && bid < pMax && g_Offset == 0)
     {
      int yb = PrecoY(bid, pMax, pMin, topY, botY);
      for(int x = 10; x < W - scaleW; x += 8) cvMain.LineHorizontal(x, x + 4, yb, ColorToARGB(clrWhite, 160));
      cvMain.FillRectangle(W - scaleW + 1, yb - 9, W - 2, yb + 9, ColorToARGB(C'0,120,215', 255));
      cvMain.FontSet("Segoe UI", 9, FW_BOLD);
      cvMain.TextOut(W - scaleW + 5, yb - 7, DoubleToString(bid, _Digits), ColorToARGB(clrWhite, 255));
     }

   // Barra Inferior: Legenda das Camadas + Veredito da Matriz 0-100%
   int ly = H - 22, lx = 12;
   cvMain.FontSet("Segoe UI", 10, FW_BOLD);
   string t0 = TFName(g_TF);
   cvMain.TextOut(lx, ly, t0, ColorToARGB(g_palUp[g_Palette][0], 255)); lx += cvMain.TextWidth(t0) + 8;
   for(int k = 0; k < 3; k++)
     {
      ENUM_TIMEFRAMES tk = GetInnerTF(g_TF, k);
      if(tk == PERIOD_CURRENT || !g_Lay[k]) continue;
      string ts = "| " + TFName(tk);
      cvMain.TextOut(lx, ly, ts, ColorToARGB(g_palUp[g_Palette][k + 1], 255)); lx += cvMain.TextWidth(ts) + 8;
     }
   if(g_ShowS10 && secM <= 1800) { cvMain.TextOut(lx, ly, "| S10", ColorToARGB(g_palUp[g_Palette][3], 255)); lx += 45; }
   cvMain.TextOut(lx + 6, ly, "FECHA: " + TempoRestante(g_TF), ColorToARGB(clrLime, 255));

   // Veredito no canto inferior direito do painel principal
   cvMain.TextOut(W - scaleW - 310, ly, "VEREDITO: " + g_Veredito, ColorToARGB(g_VereditoCor, 255));
   cvMain.Update();
  }

//+------------------------------------------------------------------+
//| DESENHO DO PAINEL DIREITO: COMANDO + CHECKLIST + VISOR 10S HFT   |
//+------------------------------------------------------------------+
void RenderRightPanel(int W, int H)
  {
   cvRight.Erase(ColorToARGB(C'14,18,26', 255));
   cvRight.Rectangle(0, 0, W - 1, H - 1, ColorToARGB(C'65,80,105', 255));

   int topY = g_RightBtnBot + 4;
   int splitY = (int)(H * 0.56); // Metade superior: Comando & Checklist 0-100%; Metade inferior: Visor 10s HFT!

   // --- PARTE SUPERIOR: STATUS + CHECKLIST PONDERADO (0 A 100%) ---
   cvRight.FillRectangle(6, topY, W - 6, splitY - 4, ColorToARGB(C'20,25,34', 255));
   cvRight.Rectangle(6, topY, W - 6, splitY - 4, ColorToARGB(C'45,55,70', 255));

   cvRight.FontSet("Segoe UI", 9, FW_BOLD);
   double pl = LucroAberto();
   cvRight.TextOut(12, topY + 4, StringFormat("POS:%d/%d | LOTE:%.2f | LUCRO:%+.2f | %s", ContarPos(), InpMaxPos, g_Lote, pl, g_StatusOp), ColorToARGB(pl >= 0 ? clrLime : clrTomato, 255));
   cvRight.TextOut(12, topY + 20, StringFormat("SCORE COMPRA: %.1f%%   |   SCORE VENDA: %.1f%%", g_BuyScore, g_SellScore), ColorToARGB(clrDeepSkyBlue, 255));

   int rowY = topY + 38;
   int rowH = MathMax(15, (splitY - rowY - 8) / 10);
   cvRight.FontSet("Segoe UI", 8, FW_NORMAL);
   for(int i = 0; i < 10; i++)
     {
      if(rowY + rowH > splitY - 4) break;
      string vTag = Modules[i].showChart ? "[V]" : "[ ]";
      string dTag = Modules[i].useDecision ? "[D]" : "[ ]";
      color cRow = Modules[i].useDecision ? clrWhiteSmoke : clrGray;
      cvRight.TextOut(12, rowY, vTag + dTag + " " + Modules[i].name, ColorToARGB(cRow, 255));
      cvRight.TextOut(W - 125, rowY, StringFormat("P:%d | %s", Modules[i].weight, Modules[i].statusText), ColorToARGB(clrLightSteelBlue, 255));
      rowY += rowH;
     }

   // --- PARTE INFERIOR: VISOR DE CANDLES 10 SEGUNDOS (GRID / HFT) ---
   int y10 = splitY + 2;
   cvRight.FillRectangle(6, y10, W - 6, H - 6, ColorToARGB(C'10,13,18', 255));
   cvRight.Rectangle(6, y10, W - 6, H - 6, ColorToARGB(C'65,80,105', 255));

   cvRight.FontSet("Segoe UI", 9, FW_BOLD);
   int sec = MathMax(2, InpSegundos10s);
   int rest10 = sec - (int)(TimeCurrent() % sec);
   cvRight.TextOut(12, y10 + 4, StringFormat("VISOR 10s [%s] | FECHA 00:%02d | GRID/HFT", g_10sHA ? "HA" : "NORM", rest10), ColorToARGB(clrGold, 255));

   if(g10n >= 6)
     {
      int showN = MathMin(g10n, g_Qtd10s), st = g10n - showN;
      double pMax = -DBL_MAX, pMin = DBL_MAX;
      for(int i = st; i < g10n; i++) { if(g10h[i] > pMax) pMax = g10h[i]; if(g10l[i] < pMin) pMin = g10l[i]; }
      double mg = MathMax(_Point * 10, (pMax - pMin) * 0.12);
      pMax += mg; pMin -= mg;
      if(MathAbs(g_10Zoom - 1.0) > 0.01) { double mid = g10c[g10n - 1], half = (pMax - pMin) / 2.0 / g_10Zoom; pMax = mid + half; pMin = mid - half; }

      int cTop = y10 + 22, cBot = H - 22, padL = 12, padR = W - 56;
      double stepX = (double)MathMax(40, padR - padL) / (double)showN;
      int cw = MathMax(3, (int)MathFloor(stepX * 0.72));

      // Régua de Preço do 10s
      cvRight.FontSet("Segoe UI", 8, FW_NORMAL);
      for(int g = 0; g <= 3; g++)
        {
         double pr = pMin + (pMax - pMin) * (double)g / 3.0;
         int y = PrecoY(pr, pMax, pMin, cTop, cBot);
         cvRight.TextOut(padR + 4, y - 5, DoubleToString(pr, _Digits), ColorToARGB(clrGray, 255));
        }

      int prevX = -1, py1 = 0, py2 = 0, py3 = 0;
      for(int k = 0; k < showN; k++)
        {
         int i = st + k;
         int cx = padL + (int)MathRound((k + 0.5) * stepX);
         bool up = (g10c[i] >= g10o[i]);
         color col = up ? C'22,163,74' : C'220,38,38';
         int yO = PrecoY(g10o[i], pMax, pMin, cTop, cBot), yC = PrecoY(g10c[i], pMax, pMin, cTop, cBot);
         int yH = PrecoY(g10h[i], pMax, pMin, cTop, cBot), yL = PrecoY(g10l[i], pMax, pMin, cTop, cBot);
         int yT = MathMin(yO, yC), yB = MathMax(yO, yC);
         if(yB - yT < 2) yB = yT + 2;

         cvRight.LineVertical(cx, yH, yL, ColorToARGB(col, 255));
         cvRight.FillRectangle(cx - cw/2, yT, cx + cw/2, yB, ColorToARGB(col, 240));

         int cy1 = PrecoY(g10m1[i], pMax, pMin, cTop, cBot), cy2 = PrecoY(g10m2[i], pMax, pMin, cTop, cBot), cy3 = PrecoY(g10m3[i], pMax, pMin, cTop, cBot);
         if(prevX >= 0)
           {
            if(g_MaOn[0]) cvRight.Line(prevX, py1, cx, cy1, ColorToARGB(clrCyan, 240));
            if(g_MaOn[1]) cvRight.Line(prevX, py2, cx, cy2, ColorToARGB(clrGold, 240));
            if(g_MaOn[2]) cvRight.Line(prevX, py3, cx, cy3, ColorToARGB(clrMagenta, 240));
           }
         prevX = cx; py1 = cy1; py2 = cy2; py3 = cy3;

         if(g_10sSetas && (g10buy[i] || g10sell[i]))
            cvRight.TextOut(cx - 4, g10buy[i] ? yL + 1 : yH - 12, g10buy[i] ? "^" : "v", ColorToARGB(g10buy[i] ? clrLime : clrRed, 255));

         if(g_10sRajada && g10bd[i] != 0)
            cvRight.Rectangle(cx - cw/2 - 1, yT - 1, cx + cw/2 + 1, yB + 1, ColorToARGB(clrYellow, 255));
        }

      // Preço atual no 10s
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      if(bid > pMin && bid < pMax)
        {
         int yb = PrecoY(bid, pMax, pMin, cTop, cBot);
         cvRight.FillRectangle(padR + 2, yb - 7, W - 8, yb + 7, ColorToARGB(C'0,120,215', 255));
         cvRight.TextOut(padR + 4, yb - 6, DoubleToString(bid, _Digits), ColorToARGB(clrWhite, 255));
        }
     }
   cvRight.Update();
  }

//+------------------------------------------------------------------+
//| BOTÕES INTERATIVOS (BONECA RUSSA + COMANDO + HFT 10S)            |
//+------------------------------------------------------------------+
void AddBtn(int pan, int grp, string id, int w, string txt)
  {
   if(g_nb >= NBTN_MAX) return;
   string o = P + id;
   ObjectCreate(0, o, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_XSIZE, w); ObjectSetInteger(0, o, OBJPROP_YSIZE, 20);
   ObjectSetString(0, o, OBJPROP_TEXT, txt); ObjectSetString(0, o, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, o, OBJPROP_FONTSIZE, 8); ObjectSetInteger(0, o, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, C'38,44,54'); ObjectSetInteger(0, o, OBJPROP_BORDER_COLOR, C'85,95,110');
   ObjectSetInteger(0, o, OBJPROP_ZORDER, 100); ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
   g_bn[g_nb] = id; g_bw[g_nb] = w; g_bp[g_nb] = pan; g_bgrp[g_nb] = grp; g_nb++;
  }

void BuildButtons()
  {
   g_nb = 0;
   // Controles da Boneca Russa Principal (Painel 0 - Esquerda)
   AddBtn(0, 0, "M_TF",  68, "TF: M15");
   AddBtn(0, 0, "M_TFM", 32, "TF-"); AddBtn(0, 0, "M_TFP", 32, "TF+");
   AddBtn(0, 0, "M_QM",  24, "-");   AddBtn(0, 0, "M_QV",  26, "8");   AddBtn(0, 0, "M_QP",  24, "+");
   AddBtn(0, 0, "M_OL",  24, "<");   AddBtn(0, 0, "M_AT",  46, "ATUAL"); AddBtn(0, 0, "M_OR", 24, ">");
   AddBtn(0, 0, "M_MAC", 96, "MACRO: CHEIO");
   AddBtn(0, 0, "M_PAV", 64, "PAVIO: ON");
   AddBtn(0, 0, "M_L1",  56, "L1");  AddBtn(0, 0, "M_L2",  56, "L2");  AddBtn(0, 0, "M_L3",  56, "L3");
   AddBtn(0, 0, "M_S10", 54, "S10: ON");
   AddBtn(0, 0, "M_PAL", 66, "PALETA 1");
   AddBtn(0, 0, "M_BG",  76, "FUNDO: AZUL");
   AddBtn(0, 0, "M_YM",  26, "Y-");  AddBtn(0, 0, "M_YR",  46, "1.0x"); AddBtn(0, 0, "M_YP",  26, "Y+");
   AddBtn(0, 0, "M_PU",  24, "^");   AddBtn(0, 0, "M_PD",  24, "v");

   // Controles do Painel Direito (Painel 1 - Comando, HFT & Visor 10s)
   AddBtn(1, 0, "R_AUTO", 74, "AUTO: ON");
   AddBtn(1, 0, "R_D5",   48, "DISP 5"); AddBtn(1, 0, "R_S5", 48, "SELL 5");
   AddBtn(1, 0, "R_GBUY", 58, "GRID BUY"); AddBtn(1, 0, "R_GSEL", 60, "GRID SELL");
   AddBtn(1, 0, "R_BE",   32, "BE");     AddBtn(1, 0, "R_CLS",  74, "FECHAR TUDO");
   AddBtn(1, 0, "R_LM",   22, "L-");     AddBtn(1, 0, "R_LV",   58, "LOTE 0.01"); AddBtn(1, 0, "R_LP", 22, "L+");
   AddBtn(1, 0, "R_10HA", 58, "10s: HA"); AddBtn(1, 0, "R_10M1", 40, "MA1"); AddBtn(1, 0, "R_10M2", 40, "MA2"); AddBtn(1, 0, "R_10M3", 40, "MA3");
  }

void SetBtn(string id, string txt, color bg)
  {
   ObjectSetString(0, P + id, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, P + id, OBJPROP_BGCOLOR, bg);
  }

void UpdateLayoutAndButtons()
  {
   int W = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(W < 500 || H < 350) return;

   int wMain = (int)(W * Clamp(InpLarguraPrincipalPct, 55.0, 82.0) / 100.0);
   int wRight = W - wMain - 4;

   if(cvMain.Width() != wMain || cvMain.Height() != H - 4) cvMain.Resize(wMain, H - 4);
   ObjectSetInteger(0, P + "CV_MAIN", OBJPROP_XDISTANCE, 2);
   ObjectSetInteger(0, P + "CV_MAIN", OBJPROP_YDISTANCE, 2);

   if(cvRight.Width() != wRight || cvRight.Height() != H - 4) cvRight.Resize(wRight, H - 4);
   ObjectSetInteger(0, P + "CV_RIGHT", OBJPROP_XDISTANCE, wMain + 4);
   ObjectSetInteger(0, P + "CV_RIGHT", OBJPROP_YDISTANCE, 2);

   color on = C'25,125,65', off = C'60,65,75';
   SetBtn("M_TF",  "TF: " + TFName(g_TF), C'0,110,180');
   SetBtn("M_QV",  IntegerToString(g_Qtd), C'38,44,54');
   SetBtn("M_AT",  "ATUAL", g_Offset == 0 ? on : C'180,100,0');
   SetBtn("M_MAC", g_MacroCheio ? "MACRO: CHEIO" : "MACRO: CONTORNO", C'125,60,160');
   SetBtn("M_PAV", g_Pavio ? "PAVIO: ON" : "PAVIO: OFF", g_Pavio ? on : off);
   for(int k = 0; k < 3; k++)
     {
      ENUM_TIMEFRAMES tk = GetInnerTF(g_TF, k);
      string lbl = (tk == PERIOD_CURRENT) ? "-" : TFName(tk) + (g_Lay[k] ? ":ON" : ":OFF");
      SetBtn("M_L" + IntegerToString(k + 1), lbl, (tk != PERIOD_CURRENT && g_Lay[k]) ? C'0,115,175' : off);
     }
   SetBtn("M_S10", g_ShowS10 ? "S10: ON" : "S10: OFF", (g_ShowS10 && PeriodSeconds(g_TF) <= 1800) ? C'185,125,20' : off);
   SetBtn("M_PAL", "PALETA " + IntegerToString(g_Palette + 1), C'65,65,110');
   SetBtn("M_BG",  (g_BgIdx == 0) ? "FUNDO: AZUL" : (g_BgIdx == 1 ? "FUNDO: PRETO" : "FUNDO: CINZA"), C'55,65,85');
   SetBtn("M_YR",  StringFormat("%.1fx", g_ZoomY), C'38,44,54');

   SetBtn("R_AUTO", g_AutoTrade ? "AUTO: ON" : "AUTO: OFF", g_AutoTrade ? C'22,145,65' : C'175,40,40');
   SetBtn("R_D5",   "DISP 5", C'22,125,60'); SetBtn("R_S5", "SELL 5", C'175,40,40');
   SetBtn("R_GBUY", "GRID BUY", C'0,105,170'); SetBtn("R_GSEL", "GRID SELL", C'150,70,20');
   SetBtn("R_BE",   "BE", C'0,105,170'); SetBtn("R_CLS", "FECHAR TUDO", C'160,35,35');
   SetBtn("R_LV",   "LOTE " + DoubleToString(g_Lote, 2), C'38,44,54');
   SetBtn("R_10HA", g_10sHA ? "10s: HA" : "10s: NORM", g_10sHA ? C'125,60,160' : off);
   SetBtn("R_10M1", "MA1", g_MaOn[0] ? C'0,120,140' : off);
   SetBtn("R_10M2", "MA2", g_MaOn[1] ? C'160,125,0' : off);
   SetBtn("R_10M3", "MA3", g_MaOn[2] ? C'140,40,140' : off);

   // Organiza botões em linhas dentro de cada painel sem estourar a largura
   int xs[2] = {8, wMain + 10}, ys[2] = {8, 8};
   int maxX[2] = {wMain - 8, W - 8};
   for(int i = 0; i < g_nb; i++)
     {
      int p = g_bp[i];
      string o = P + g_bn[i];
      int bw = g_bw[i];
      if(xs[p] + bw > maxX[p]) { xs[p] = (p == 0 ? 8 : wMain + 10); ys[p] += 22; }
      ObjectSetInteger(0, o, OBJPROP_XDISTANCE, xs[p]);
      ObjectSetInteger(0, o, OBJPROP_YDISTANCE, ys[p]);
      xs[p] += bw + 3;
     }
   g_MainBtnBot  = ys[0] + 24;
   g_RightBtnBot = ys[1] + 24;

   RenderMainBoneca(wMain, H - 4);
   RenderRightPanel(wRight, H - 4);
   ChartRedraw();
  }

void HandleButton(string id)
  {
   if(id == "M_TF")  { g_TF = InpTF_Macro; g_Offset = 0; }
   else if(id == "M_TFM") { g_TF = StepTF(g_TF, -1); g_Offset = 0; }
   else if(id == "M_TFP") { g_TF = StepTF(g_TF, +1); g_Offset = 0; }
   else if(id == "M_QM")  g_Qtd = MathMax(2, g_Qtd - 1);
   else if(id == "M_QP")  g_Qtd = MathMin(16, g_Qtd + 1);
   else if(id == "M_OL")  g_Offset++;
   else if(id == "M_AT")  g_Offset = 0;
   else if(id == "M_OR")  g_Offset = MathMax(0, g_Offset - 1);
   else if(id == "M_MAC") g_MacroCheio = !g_MacroCheio;
   else if(id == "M_PAV") g_Pavio = !g_Pavio;
   else if(id == "M_L1")  g_Lay[0] = !g_Lay[0];
   else if(id == "M_L2")  g_Lay[1] = !g_Lay[1];
   else if(id == "M_L3")  g_Lay[2] = !g_Lay[2];
   else if(id == "M_S10") g_ShowS10 = !g_ShowS10;
   else if(id == "M_PAL") g_Palette = (g_Palette + 1) % 3;
   else if(id == "M_BG")  g_BgIdx = (g_BgIdx + 1) % 3;
   else if(id == "M_YP")  g_ZoomY = MathMin(10.0, g_ZoomY * 1.25);
   else if(id == "M_YM")  g_ZoomY = MathMax(0.4, g_ZoomY / 1.25);
   else if(id == "M_YR")  { g_ZoomY = 1.0; g_PanY = 0.0; }
   else if(id == "M_PU")  g_PanY -= 0.08;
   else if(id == "M_PD")  g_PanY += 0.08;

   else if(id == "R_AUTO") g_AutoTrade = !g_AutoTrade;
   else if(id == "R_D5")   DisparoHFT(true, 5, "DISP5_HFT");
   else if(id == "R_S5")   DisparoHFT(false, 5, "SELL5_HFT");
   else if(id == "R_GBUY") AbrirGrid10s(true);
   else if(id == "R_GSEL") AbrirGrid10s(false);
   else if(id == "R_BE")   BreakEven();
   else if(id == "R_CLS")  FecharTudo();
   else if(id == "R_LP")   g_Lote = NormalizeDouble(g_Lote + 0.01, 2);
   else if(id == "R_LM")   g_Lote = NormalizeDouble(MathMax(0.01, g_Lote - 0.01), 2);
   else if(id == "R_10HA") g_10sHA = !g_10sHA;
   else if(id == "R_10M1") g_MaOn[0] = !g_MaOn[0];
   else if(id == "R_10M2") g_MaOn[1] = !g_MaOn[1];
   else if(id == "R_10M3") g_MaOn[2] = !g_MaOn[2];
  }

//+------------------------------------------------------------------+
//| CICLO DE VIDA (ONINIT, ONTICK, ONTIMER, CLICKS)                  |
//+------------------------------------------------------------------+
int OnInit()
  {
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_TF = InpTF_Macro;
   g_Qtd = MathMax(2, MathMin(16, InpQtdCandles));
   g_AutoTrade = InpAutoTrade;
   g_Lote = MathMax(0.01, InpLote);
   g_AlvoUSD = InpAlvoUSD;
   g_Rajada = MathMax(1, InpRajadaAuto);
   g_10sHA = Inp10sHeikenAshi;
   g_Qtd10s = MathMax(15, MathMin(120, InpQtdCandles10s));

   InitModules();

   hEMA20  = iMA(_Symbol, g_TF, 20, 0, MODE_EMA, PRICE_CLOSE);
   hEMA50  = iMA(_Symbol, g_TF, 50, 0, MODE_EMA, PRICE_CLOSE);
   hEMA200 = iMA(_Symbol, g_TF, 200, 0, MODE_EMA, PRICE_CLOSE);
   hATR14  = iATR(_Symbol, g_TF, 14);
   hAI_MA  = iMA(_Symbol, g_TF, 21, 0, MODE_SMMA, PRICE_MEDIAN);
   hEMA_M1 = iMA(_Symbol, PERIOD_M1, 20, 0, MODE_EMA, PRICE_CLOSE);
   hEMA_H1 = iMA(_Symbol, PERIOD_H1, 20, 0, MODE_EMA, PRICE_CLOSE);
   hEMA_H4 = iMA(_Symbol, PERIOD_H4, 20, 0, MODE_EMA, PRICE_CLOSE);

   ChartSetInteger(0, CHART_SHOW_GRID, false);
   ChartSetInteger(0, CHART_SHOW_PRICE_SCALE, false);
   ChartSetInteger(0, CHART_SHOW_DATE_SCALE, false);

   cvMain.CreateBitmapLabel(0, 0, P + "CV_MAIN", 2, 2, 800, 600, COLOR_FORMAT_ARGB_NORMALIZE);
   cvRight.CreateBitmapLabel(0, 0, P + "CV_RIGHT", 804, 2, 350, 600, COLOR_FORMAT_ARGB_NORMALIZE);

   BuildButtons();
   Calc10s();
   UpdateDecisionMatrix();
   UpdateLayoutAndButtons();
   EventSetMillisecondTimer(300);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   cvMain.Destroy();
   cvRight.Destroy();
   ObjectsDeleteAll(0, P);
   IndicatorRelease(hEMA20); IndicatorRelease(hEMA50); IndicatorRelease(hEMA200);
   IndicatorRelease(hATR14); IndicatorRelease(hAI_MA); IndicatorRelease(hEMA_M1);
   IndicatorRelease(hEMA_H1); IndicatorRelease(hEMA_H4);
   ChartSetInteger(0, CHART_SHOW_PRICE_SCALE, true);
   ChartSetInteger(0, CHART_SHOW_DATE_SCALE, true);
  }
