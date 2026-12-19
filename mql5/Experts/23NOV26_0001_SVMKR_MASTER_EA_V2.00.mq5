//+------------------------------------------------------------------+
//|                                              SVMKR_MASTER_EA.mq5 |
//|  Consolidacao dos robos:                                         |
//|   - MAPO_UTBot_Robot : seta do UT Bot + confirmacao no MAPO      |
//|   - SVMKR_ONE_EA     : Hull MA + ORB + TP1/TP2/TP3 + linha STOP  |
//|   - UT_Bot_MAC_Robot : zona extra em ATR + lote por risco        |
//|   - v1.20            : trailing, breakeven, cooldown, DD, painel |
//|                                                                  |
//|  TUDO calculado INTERNAMENTE (nao usa iCustom):                   |
//|  a seta desenhada no grafico e exatamente a seta que dispara.     |
//|                                                                  |
//|  Entrada = seta do UT Bot + confirmacao do histograma MAPO        |
//|            (+ Hull MA e ORB, opcionais).                          |
//|  Saida   = STOP (trail do UT / distancia), TP1/TP2/TP3,           |
//|            trailing, breakeven, sinal contrario, limite diario.   |
//|                                                                  |
//|  Aviso: implementa a logica descrita, requer backtest e demo.     |
//|  Nenhum resultado e garantido.                                   |
//+------------------------------------------------------------------+
#property copyright "Conversao Pine Script -> MQL5"
#property version   "2.00"
#property description "UT Bot + MAPO [LuxAlgo] + Hull MA + ORB calculados internamente."
#property description "Entrada por seta + histograma. SL/TP1/TP2/TP3, trailing, breakeven,"
#property description "limites diarios, lote por risco e painel com botoes manuais."

#include <Trade\Trade.mqh>

//--- prefixo unico dos objetos graficos deste EA
#define PFX        "MSTR_"
//--- vagas para rastrear TP parcial por ticket
#define MAXTRACK   8
//--- linhas informativas do painel
#define PANEL_ROWS 12

//====================== ENUMS ======================================
enum ENUM_UNIT
{
   UNIT_ATR    = 0,   // ATR (adapta a qualquer simbolo)
   UNIT_POINTS = 1    // Pontos
};

enum ENUM_SLMODE
{
   SL_UT_TRAIL = 0,   // Trailing stop do UT Bot
   SL_DIST     = 1    // Distancia fixa (InpSLDist)
};

enum ENUM_TPMODE
{
   TP_OFF  = 0,       // Sem take profit
   TP_DIST = 1        // TP1/TP2/TP3 por distancia
};

//====================== INPUTS =====================================
input group "========== OPERACAO =========="
input double   InpVolume          = 0.01;    // Volume fixo (lotes)
input bool     InpUseRiskPct      = false;   // Dimensionar volume por risco
input double   InpRiskPct         = 1.0;     // Risco por trade (% do equity)
input ulong    InpMagic           = 20261123;// Magic number
input int      InpSlippage        = 30;      // Desvio maximo (pontos)
input bool     InpAutoStart       = true;    // Iniciar em modo automatico
input bool     InpTradeOnAttach   = false;   // Operar o sinal da barra atual ao anexar
input bool     InpOnePerDirection = true;    // Uma posicao por direcao
input bool     InpCloseOnOpposite = true;    // Sinal contrario fecha a posicao
input int      InpCooldownSec     = 60;      // Intervalo minimo entre entradas (s)
input int      InpMaxSpreadPoints = 0;       // Spread maximo em pontos (0 = off)
input bool     InpAllowMultiChart = false;   // Permitir 2 instancias no mesmo simbolo

input group "========== SINAL: UT BOT =========="
input double   InpUtKey           = 3.0;     // UT Key (sensibilidade)
input int      InpUtAtrPeriod     = 1;       // UT ATR Period
input double   InpConfirmATR      = 0.0;     // Zona extra de confirmacao (x ATR)
input bool     InpUseHA           = false;   // Sinais a partir de Heikin Ashi

input group "========== SINAL: MAPO [LuxAlgo] =========="
input bool     InpRequireHisto    = true;    // Exigir confirmacao do histograma
input int      InpMapoMin         = 5;       // MAPO: Minimum Length
input int      InpMapoMax         = 100;     // MAPO: Maximum Length
input int      InpMapoSmooth      = 3;       // MAPO: Smoothing
input bool     InpMapoNormalized  = true;    // MAPO: Normalized (0..100)
input ENUM_APPLIED_PRICE InpMapoSource = PRICE_CLOSE; // MAPO: Applied Price

input group "========== SINAL: FILTROS OPCIONAIS =========="
input bool     InpUseHmaFilter    = false;   // Filtrar pela Hull MA
input int      InpHmaPeriod       = 31;      // Hull MA Period
input bool     InpUseOrbFilter    = false;   // Filtrar pelo Open Range Breakout
input string   InpOrbSession      = "1010-1015"; // ORB: sessao (HHMM-HHMM, hora do servidor)
input int      InpOrbMaxMinutes   = 5;       // ORB: duracao (minutos)

input group "========== STOP LOSS / TAKE PROFIT =========="
input ENUM_UNIT   InpStopUnits    = UNIT_ATR;// Unidade das distancias abaixo
input ENUM_SLMODE InpSLMode       = SL_UT_TRAIL; // Modo do Stop Loss
input double      InpSLDist       = 2.0;     // SL quando nao usa o trail do UT
input ENUM_TPMODE InpTPMode       = TP_DIST; // Modo do Take Profit
input double      InpTP1Dist      = 2.0;     // Distancia do TP1
input double      InpTP2Dist      = 3.5;     // Distancia do TP2
input double      InpTP3Dist      = 5.0;     // Distancia do TP3 (TP final da ordem)
input bool        InpUsePartialTP = true;    // Fechar parcialmente no TP1/TP2
input double      InpTP1Pct       = 33.0;    // % fechado no TP1
input double      InpTP2Pct       = 33.0;    // % fechado no TP2

input group "========== TRAILING STOP / BREAKEVEN =========="
input bool     InpUseTrailing     = true;    // Usar trailing stop
input double   InpTrailStart      = 1.0;     // Lucro para iniciar o trailing
input double   InpTrailDist       = 1.0;     // Distancia do trailing
input double   InpTrailStep       = 0.1;     // Passo minimo para mover o SL
input bool     InpUseBreakEven    = true;    // Usar breakeven
input double   InpBETrigger       = 0.8;     // Lucro para acionar o breakeven
input double   InpBEOffset        = 0.1;     // Offset do breakeven acima da entrada

input group "========== LIMITES DE RISCO =========="
input double   InpDailyLossPct    = 3.5;     // Perda maxima do dia (%)
input double   InpDailyProfitPct  = 5.0;     // Meta de lucro do dia (%)
input double   InpMaxDDPct        = 0.0;     // DD maximo do pico de equity (%) 0 = off
input bool     InpCloseAtLimit    = true;    // Fechar tudo ao bater um limite

input group "========== VISUAL =========="
input bool     InpShowArrows      = true;    // Plotar setas dos sinais
input bool     InpShowLevels      = true;    // Plotar linhas STOP / TP1 / TP2 / TP3
input bool     InpShowPanel       = true;    // Mostrar painel
input int      InpPanelX          = 12;      // Painel X
input int      InpPanelY          = 22;      // Painel Y
input int      InpHistBars        = 600;     // Velas de historico para calculo

//====================== GLOBAIS ====================================
CTrade   trade;

//--- estado operacional
bool     gAuto         = true;
bool     gPaused       = false;
bool     gStopped      = false;
bool     gDayLimitHit  = false;
bool     gOtherInst    = false;
bool     gFirstRun     = true;
datetime gLastBar      = 0;
datetime gLastTrade    = 0;
datetime gLastPlot     = 0;
double   gDayStartEq   = 0.0;
double   gPeakEq       = 0.0;
int      gDayKey       = 0;
double   gDayPct       = 0.0;
double   gDDPct        = 0.0;
double   gPeakDDPct    = 0.0;
double   gSpreadPts    = 0.0;
double   gLvl          = 50.0;
string   gSigTxt       = "aguardando...";
string   gGvName       = "";

//--- series cronologicas (indice 0 = vela mais antiga da janela)
int      gN   = 0;
MqlRates gR[];
datetime gT[];
double   gSrc[];        // preco usado pelo UT Bot (close ou Heikin Ashi)
double   gMSrc[];       // preco usado pelo MAPO (InpMapoSource)
double   gAtr[];
double   gTrail[];
double   gHma[];
double   gRawPer[];
double   gRawLen[];
double   gMapoPer[];
double   gOrbHi[];
double   gOrbLo[];
int      gUt[];
bool     gUtBuy[];
bool     gUtSell[];
bool     gPassHmaUp[];
bool     gPassHmaDn[];
bool     gPassOrbUp[];
bool     gPassOrbDn[];
bool     gSigBuy[];
bool     gSigSell[];

//--- TPs da posicao corrente: [0] = compra, [1] = venda
double   gTp1[2];
double   gTp2[2];
double   gTp3[2];

//--- rastreio de TP parcial
ulong    gTk[MAXTRACK];
int      gTkStage[MAXTRACK];

//====================== HELPERS BASICOS ============================
double Pt()
{
   const double p = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   return(p > 0.0 ? p : 0.00001);
}

int Dg()
{
   return((int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS));
}

double Ask()
{
   return(SymbolInfoDouble(_Symbol, SYMBOL_ASK));
}

double Bid()
{
   return(SymbolInfoDouble(_Symbol, SYMBOL_BID));
}

//--- alinha o preco ao tick size do simbolo
double AlignPrice(const double price)
{
   const double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0.0)
      return(NormalizeDouble(price, Dg()));
   return(NormalizeDouble(MathRound(price / tick) * tick, Dg()));
}

//--- alinha o volume ao step/min/max do simbolo
double NormalizeLots(double lots)
{
   const double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   const double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   const double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   if(st > 0.0)
      lots = MathFloor(lots / st + 0.0000001) * st;
   if(lots < mn)
      lots = mn;
   if(lots > mx)
      lots = mx;
   return(lots);
}

double SpreadPoints()
{
   const double pt = Pt();
   return((Ask() - Bid()) / pt);
}

//--- distancia minima segura: stops level do broker ou 2x o spread
double MinGap()
{
   const double pt  = Pt();
   const double lvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * pt;
   const double spd = (Ask() - Bid()) * 2.0;
   return(MathMax(lvl, spd));
}

int DayKey(const datetime t)
{
   MqlDateTime dt;
   TimeToStruct(t, dt);
   return(dt.year * 10000 + dt.mon * 100 + dt.day);
}

string TfName()
{
   const string s = EnumToString(_Period);
   if(StringLen(s) > 7)
      return(StringSubstr(s, 7));
   return(s);
}

//====================== HELPER DE DISTANCIA ========================
//--- converte uma distancia (ATR ou pontos) em preco
double DistToPrice(const double v, const int idx)
{
   if(v <= 0.0)
      return(0.0);

   if(InpStopUnits == UNIT_ATR)
   {
      if(idx < 0 || idx >= gN)
         return(0.0);
      const double a = gAtr[idx];
      if(a == EMPTY_VALUE || a <= 0.0)
         return(0.0);
      return(v * a);
   }
   return(v * Pt());
}

//--- preco de 1 unidade (mede lucro na mesma unidade das distancias)
double UnitPrice(const int idx)
{
   if(InpStopUnits == UNIT_ATR && idx >= 0 && idx < gN)
   {
      const double a = gAtr[idx];
      if(a != EMPTY_VALUE && a > 0.0)
         return(a);
   }
   return(Pt());
}

//====================== MATEMATICA =================================
double WmaCloseAt(const int t, const int len)
{
   double sum = 0.0, wsum = 0.0;
   for(int i = 0; i < len; i++)
   {
      const double w = (double)(len - i);
      sum  += gR[t - i].close * w;
      wsum += w;
   }
   return(wsum > 0.0 ? sum / wsum : 0.0);
}

double WmaArrAt(const double &arr[], const int t, const int len)
{
   double sum = 0.0, wsum = 0.0;
   for(int i = 0; i < len; i++)
   {
      const double w = (double)(len - i);
      sum  += arr[t - i] * w;
      wsum += w;
   }
   return(wsum > 0.0 ? sum / wsum : 0.0);
}

//--- preco de origem do MAPO
double MapoSourceAt(const int i)
{
   switch(InpMapoSource)
   {
      case PRICE_OPEN:     return(gR[i].open);
      case PRICE_HIGH:     return(gR[i].high);
      case PRICE_LOW:      return(gR[i].low);
      case PRICE_MEDIAN:   return((gR[i].high + gR[i].low) / 2.0);
      case PRICE_TYPICAL:  return((gR[i].high + gR[i].low + gR[i].close) / 3.0);
      case PRICE_WEIGHTED: return((gR[i].high + gR[i].low + 2.0 * gR[i].close) / 4.0);
      case PRICE_CLOSE:
      default:             return(gR[i].close);
   }
}

//--- MAPO cru: quantas medias o preco esta acima + comprimento mais proximo
void MapoRawAt(const int t, double &perVal, double &lenVal)
{
   perVal = EMPTY_VALUE;
   lenVal = EMPTY_VALUE;

   if(t < InpMapoMax)
      return;

   const double src = gMSrc[t];

   double sum = 0.0;
   for(int k = 1; k <= InpMapoMin; k++)
      sum += gMSrc[t - k + 1];

   double maxMin = MathAbs(src - sum / InpMapoMin);
   double len    = 0.0;
   double per    = 0.0;

   for(int L = InpMapoMin; L <= InpMapoMax; L++)
   {
      if(L > InpMapoMin)
         sum += gMSrc[t - L + 1];

      const double ma = sum / L;

      if(src > ma)
         per += 1.0;

      const double ae = MathAbs(src - ma);
      if(ae <= maxMin)
      {
         maxMin = ae;
         len    = L;
      }
   }

   perVal = per;
   lenVal = len;
}

//====================== ORB: SESSOES ===============================
int ParseHHMM(const string v)
{
   const int n = StringLen(v);
   if(n == 4)
   {
      const int h = (int)StringToInteger(StringSubstr(v, 0, 2));
      const int m = (int)StringToInteger(StringSubstr(v, 2, 2));
      if(h < 0 || h > 23 || m < 0 || m > 59)
         return(-1);
      return(h * 60 + m);
   }
   if(n == 3)
   {
      const int h = (int)StringToInteger(StringSubstr(v, 0, 1));
      const int m = (int)StringToInteger(StringSubstr(v, 1, 2));
      if(h < 0 || h > 23 || m < 0 || m > 59)
         return(-1);
      return(h * 60 + m);
   }
   if(n == 2)
   {
      const int h = (int)StringToInteger(v);
      if(h < 0 || h > 23)
         return(-1);
      return(h * 60);
   }
   return(-1);
}

bool ParseSession(const string text, int &startMin, int &endMin)
{
   startMin = -1;
   endMin   = -1;

   string body = text;
   const int colon = StringFind(body, ":");
   if(colon >= 0)
      body = StringSubstr(body, 0, colon);

   const int dash = StringFind(body, "-");
   if(dash <= 0)
      return(false);

   string a = StringSubstr(body, 0, dash);
   string b = StringSubstr(body, dash + 1);
   StringTrimLeft(a);
   StringTrimRight(a);
   StringTrimLeft(b);
   StringTrimRight(b);

   const int ha = ParseHHMM(a);
   const int hb = ParseHHMM(b);
   if(ha < 0 || hb < 0)
      return(false);

   startMin = ha;
   endMin   = hb;
   return(true);
}

bool InSessionAt(const datetime when, const int startMin, const int endMin)
{
   if(startMin < 0 || endMin < 0)
      return(false);

   MqlDateTime dt;
   TimeToStruct(when, dt);
   const int m = dt.hour * 60 + dt.min;

   if(startMin <= endMin)
      return(m >= startMin && m < endMin);
   return(m >= startMin || m < endMin);   // sessao que cruza a meia-noite
}

//====================== MOTOR DE CALCULO ===========================
// Recalcula a janela inteira a cada nova vela.
// Vantagem: nenhum estado escondido entre barras, portanto nenhum
// risco de desalinhamento apos recarga de historico ou troca de TF.
bool ComputeSeries()
{
   const int need = InpMapoMax + InpMapoSmooth + 20;
   const int W    = (int)MathMax(InpHistBars, need);

   ArraySetAsSeries(gR, false);
   const int copied = CopyRates(_Symbol, _Period, 0, W + 1, gR);
   if(copied < need)
      return(false);

   const int n = copied - 1;              // descarta a vela em formacao
   if(n < need)
      return(false);

   gN = n;

   ArrayResize(gT, n);
   ArrayResize(gSrc, n);
   ArrayResize(gMSrc, n);
   ArrayResize(gAtr, n);
   ArrayResize(gTrail, n);
   ArrayResize(gHma, n);
   ArrayResize(gRawPer, n);
   ArrayResize(gRawLen, n);
   ArrayResize(gMapoPer, n);
   ArrayResize(gOrbHi, n);
   ArrayResize(gOrbLo, n);
   ArrayResize(gUt, n);
   ArrayResize(gUtBuy, n);
   ArrayResize(gUtSell, n);
   ArrayResize(gPassHmaUp, n);
   ArrayResize(gPassHmaDn, n);
   ArrayResize(gPassOrbUp, n);
   ArrayResize(gPassOrbDn, n);
   ArrayResize(gSigBuy, n);
   ArrayResize(gSigSell, n);

   //--- 1) precos de origem (Heikin Ashi opcional, como no indicador)
   double haOpen[];
   double haClose[];
   ArrayResize(haOpen, n);
   ArrayResize(haClose, n);

   for(int i = 0; i < n; i++)
   {
      gT[i]    = gR[i].time;
      gMSrc[i] = MapoSourceAt(i);

      const double haC = (gR[i].open + gR[i].high + gR[i].low + gR[i].close) / 4.0;

      if(i == 0)
         haOpen[i] = (gR[i].open + gR[i].close) / 2.0;
      else
         haOpen[i] = (haOpen[i - 1] + haClose[i - 1]) / 2.0;

      haClose[i] = haC;

      gSrc[i] = InpUseHA ? haC : gR[i].close;
   }

   //--- 2) ATR = RMA do True Range (mesma formula do Pine)
   const int atrP = (int)MathMax(1, InpUtAtrPeriod);
   for(int i = 0; i < n; i++)
   {
      double tr;
      if(i == 0)
         tr = gR[0].high - gR[0].low;
      else
      {
         const double pc = gR[i - 1].close;
         tr = MathMax(gR[i].high - gR[i].low,
                      MathMax(MathAbs(gR[i].high - pc), MathAbs(gR[i].low - pc)));
      }

      if(i < atrP - 1)
         gAtr[i] = EMPTY_VALUE;
      else if(i == atrP - 1)
      {
         double sum = 0.0;
         for(int k = 0; k < atrP; k++)
         {
            const int j = i - k;
            if(j == 0)
               sum += gR[0].high - gR[0].low;
            else
            {
               const double pc = gR[j - 1].close;
               sum += MathMax(gR[j].high - gR[j].low,
                              MathMax(MathAbs(gR[j].high - pc), MathAbs(gR[j].low - pc)));
            }
         }
         gAtr[i] = sum / atrP;
      }
      else
         gAtr[i] = (gAtr[i - 1] * (atrP - 1) + tr) / atrP;
   }

   //--- 3) UT Bot: trailing stop + posicao
   for(int i = 0; i < n; i++)
   {
      gUt[i] = 0;

      if(gAtr[i] == EMPTY_VALUE)
      {
         gTrail[i] = EMPTY_VALUE;
         continue;
      }

      const double nLoss = InpUtKey * gAtr[i];
      const double s     = gSrc[i];

      if(i == 0 || gTrail[i - 1] == EMPTY_VALUE)
      {
         gTrail[i] = s - nLoss;
         continue;
      }

      const double tp = gTrail[i - 1];
      const double sp = gSrc[i - 1];

      if(s > tp && sp > tp)
         gTrail[i] = MathMax(tp, s - nLoss);
      else if(s < tp && sp < tp)
         gTrail[i] = MathMin(tp, s + nLoss);
      else if(s > tp)
         gTrail[i] = s - nLoss;
      else
         gTrail[i] = s + nLoss;

      if(sp < tp && s > tp)
         gUt[i] = 1;
      else if(sp > tp && s < tp)
         gUt[i] = -1;
      else
         gUt[i] = (i > 0 ? gUt[i - 1] : 0);
   }

   //--- 4) setas do UT Bot (crossover estrito + zona extra opcional)
   for(int i = 0; i < n; i++)
   {
      gUtBuy[i]  = false;
      gUtSell[i] = false;

      if(i == 0 || gTrail[i] == EMPTY_VALUE || gTrail[i - 1] == EMPTY_VALUE)
         continue;

      const bool above = (gSrc[i - 1] < gTrail[i - 1]) && (gSrc[i] > gTrail[i]);
      const bool below = (gTrail[i - 1] < gSrc[i - 1]) && (gTrail[i] > gSrc[i]);

      bool b = above && (gSrc[i] > gTrail[i]);
      bool s = below && (gSrc[i] < gTrail[i]);

      if(InpConfirmATR > 0.0 && gAtr[i] != EMPTY_VALUE)
      {
         b = b && (gSrc[i] > gTrail[i] + InpConfirmATR * gAtr[i]);
         s = s && (gSrc[i] < gTrail[i] - InpConfirmATR * gAtr[i]);
      }

      gUtBuy[i]  = b;
      gUtSell[i] = s;
   }

   //--- 5) MAPO: valores crus
   for(int i = 0; i < n; i++)
      MapoRawAt(i, gRawPer[i], gRawLen[i]);

   //--- 6) MAPO: suavizacao + normalizacao
   const double span   = (double)(InpMapoMax - InpMapoMin + 1);
   const int    firstS = InpMapoMax + InpMapoSmooth - 1;

   for(int i = 0; i < n; i++)
   {
      gMapoPer[i] = EMPTY_VALUE;

      if(i < firstS)
         continue;

      double smPer = 0.0;
      double smLen = 0.0;
      bool   ok    = true;

      for(int k = 0; k < InpMapoSmooth; k++)
      {
         if(gRawPer[i - k] == EMPTY_VALUE)
         {
            ok = false;
            break;
         }
         smPer += gRawPer[i - k];
         smLen += gRawLen[i - k];
      }
      if(!ok)
         continue;

      smPer /= InpMapoSmooth;
      smLen /= InpMapoSmooth;

      if(InpMapoNormalized)
         gMapoPer[i] = smPer / span * 100.0;
      else
         gMapoPer[i] = smPer + InpMapoMin;
   }

   gLvl = InpMapoNormalized ? 50.0 : ((double)(InpMapoMax + InpMapoMin + 1) / 2.0);

   //--- 7) Hull MA
   const int half = (int)MathMax(1, (int)MathRound(InpHmaPeriod / 2.0));
   const int sqn  = (int)MathMax(1, (int)MathRound(MathSqrt((double)InpHmaPeriod)));

   double diff[];
   ArrayResize(diff, n);
   for(int i = 0; i < n; i++)
      diff[i] = EMPTY_VALUE;

   for(int i = 0; i < n; i++)
   {
      gHma[i] = EMPTY_VALUE;
      if(i < InpHmaPeriod - 1)
         continue;

      diff[i] = 2.0 * WmaCloseAt(i, half) - WmaCloseAt(i, InpHmaPeriod);

      if(i < InpHmaPeriod - 1 + sqn - 1)
         continue;

      gHma[i] = WmaArrAt(diff, i, sqn);
   }

   for(int i = 0; i < n; i++)
   {
      const bool ok = (gHma[i] != EMPTY_VALUE);
      gPassHmaUp[i] = (!InpUseHmaFilter) || (ok && gR[i].close > gHma[i]);
      gPassHmaDn[i] = (!InpUseHmaFilter) || (ok && gR[i].close < gHma[i]);
   }

   //--- 8) Open Range Breakout
   int sMin = -1;
   int eMin = -1;
   const bool hasSess  = ParseSession(InpOrbSession, sMin, eMin);
   const int  sessSecs = PeriodSeconds(_Period);
   const bool orbOff   = (!hasSess) ||
                         ((sessSecs < 86400) && ((sessSecs / 60) <= InpOrbMaxMinutes));

   double oh = EMPTY_VALUE;
   double ol = EMPTY_VALUE;

   for(int i = 0; i < n; i++)
   {
      gOrbHi[i] = EMPTY_VALUE;
      gOrbLo[i] = EMPTY_VALUE;

      if(orbOff)
         continue;

      const bool inS   = InSessionAt(gT[i], sMin, eMin);
      const bool prevS = (i > 0) ? InSessionAt(gT[i - 1], sMin, eMin) : false;

      if(inS && !prevS)
      {
         oh = gR[i].high;
         ol = gR[i].low;
      }

      if(inS)
      {
         if(oh == EMPTY_VALUE || gR[i].high > oh)
            oh = gR[i].high;
         if(ol == EMPTY_VALUE || gR[i].low < ol)
            ol = gR[i].low;
      }

      gOrbHi[i] = oh;
      gOrbLo[i] = ol;
   }

   for(int i = 0; i < n; i++)
   {
      const bool ok = (gOrbHi[i] != EMPTY_VALUE && gOrbLo[i] != EMPTY_VALUE);
      gPassOrbUp[i] = (!InpUseOrbFilter) || (!ok) || (gR[i].close > gOrbHi[i]);
      gPassOrbDn[i] = (!InpUseOrbFilter) || (!ok) || (gR[i].close < gOrbLo[i]);
   }

   //--- 9) sinal final por barra
   for(int i = 0; i < n; i++)
   {
      const bool hOk = (gMapoPer[i] != EMPTY_VALUE);

      const bool histoBuy  = (!InpRequireHisto) || (hOk && gMapoPer[i] > gLvl);
      const bool histoSell = (!InpRequireHisto) || (hOk && gMapoPer[i] <= gLvl);

      gSigBuy[i]  = gUtBuy[i]  && histoBuy  && gPassHmaUp[i] && gPassOrbUp[i];
      gSigSell[i] = gUtSell[i] && histoSell && gPassHmaDn[i] && gPassOrbDn[i];
   }

   return(true);
}

//====================== LEITURA DO SINAL ===========================
int EvalSignal(const int idx, string &why)
{
   why = "sem dados";

   if(idx < 1 || idx >= gN)
      return(0);

   if(gSigBuy[idx])
   {
      why = "COMPRA: seta + histograma";
      return(1);
   }
   if(gSigSell[idx])
   {
      why = "VENDA: seta + histograma";
      return(-1);
   }

   const bool hOk = (gMapoPer[idx] != EMPTY_VALUE);
   const bool hB  = (!InpRequireHisto) || (hOk && gMapoPer[idx] > gLvl);
   const bool hS  = (!InpRequireHisto) || (hOk && gMapoPer[idx] <= gLvl);

   if(gUtBuy[idx])
   {
      if(!hB)
         why = "seta BUY sem MAPO";
      else if(!gPassHmaUp[idx])
         why = "seta BUY: HMA bloqueou";
      else if(!gPassOrbUp[idx])
         why = "seta BUY: ORB bloqueou";
      else
         why = "seta BUY";
   }
   else if(gUtSell[idx])
   {
      if(!hS)
         why = "seta SELL sem MAPO";
      else if(!gPassHmaDn[idx])
         why = "seta SELL: HMA bloqueou";
      else if(!gPassOrbDn[idx])
         why = "seta SELL: ORB bloqueou";
      else
         why = "seta SELL";
   }
   else if(!hOk)
      why = "MAPO sem janela";
   else
      why = "neutro";

   return(0);
}

//====================== CONTAS DE POSICAO ==========================
int CountMine(const ENUM_POSITION_TYPE type)
{
   int cnt = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong tk = PositionGetTicket(i);
      if(tk == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == type)
         cnt++;
   }
   return(cnt);
}

void CloseAllMine(const string reason)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong tk = PositionGetTicket(i);
      if(tk == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      if(trade.PositionClose(tk))
         Print("Posicao #", tk, " fechada (", reason, ")");
      else
         Print("Falha ao fechar #", tk, " ret=", trade.ResultRetcode(),
               " ", trade.ResultRetcodeDescription());
   }
}

//====================== RASTREIO DE TP PARCIAL =====================
int TrackFind(const ulong tk)
{
   for(int i = 0; i < MAXTRACK; i++)
      if(gTk[i] == tk)
         return(i);
   return(-1);
}

int TrackGet(const ulong tk)
{
   const int i = TrackFind(tk);
   return(i < 0 ? 0 : gTkStage[i]);
}

void TrackSet(const ulong tk, const int stage)
{
   int slot = TrackFind(tk);
   if(slot < 0)
   {
      slot = -1;
      for(int i = 0; i < MAXTRACK; i++)
         if(gTk[i] == 0)
         {
            slot = i;
            break;
         }
      if(slot < 0)
         slot = (int)(tk % MAXTRACK);
      gTk[slot] = tk;
   }
   gTkStage[slot] = stage;
}

//====================== PERMISSOES =================================
bool CanTrade(const bool manual)
{
   if(gStopped || gDayLimitHit)
      return(false);

   if(!manual && (!gAuto || gPaused))
      return(false);

   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      return(false);
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      return(false);
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))
      return(false);
   if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
      return(false);

   if((ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) != SYMBOL_TRADE_MODE_FULL)
      return(false);

   if(InpMaxSpreadPoints > 0 && SpreadPoints() > (double)InpMaxSpreadPoints)
      return(false);

   return(true);
}

bool CooldownOk()
{
   if(InpCooldownSec <= 0)
      return(true);
   return((TimeCurrent() - gLastTrade) >= (long)InpCooldownSec);
}

//====================== CALCULO DE STOPS ===========================
double StopPrice(const int dir, const double entry, const int idx)
{
   double sl = 0.0;

   if(InpSLMode == SL_UT_TRAIL && idx >= 0 && idx < gN && gTrail[idx] != EMPTY_VALUE)
   {
      const double t = gTrail[idx];
      if(dir > 0 && t < entry)
         sl = t;
      if(dir < 0 && t > entry)
         sl = t;
   }

   if(sl == 0.0)
   {
      const double d = DistToPrice(InpSLDist, idx);
      if(d > 0.0)
         sl = (dir > 0) ? entry - d : entry + d;
   }

   //--- garantia: nunca opera sem stop
   if(sl == 0.0)
   {
      const double a = (idx >= 0 && idx < gN) ? gAtr[idx] : 0.0;
      if(a != EMPTY_VALUE && a > 0.0)
         sl = (dir > 0) ? entry - 2.0 * a : entry + 2.0 * a;
   }

   return(sl > 0.0 ? AlignPrice(sl) : 0.0);
}

void ComputeTPs(const int dir, const double entry, const int idx,
                double &tp1, double &tp2, double &tp3)
{
   tp1 = 0.0;
   tp2 = 0.0;
   tp3 = 0.0;

   if(InpTPMode == TP_OFF)
      return;

   const double d1 = DistToPrice(InpTP1Dist, idx);
   const double d2 = DistToPrice(InpTP2Dist, idx);
   const double d3 = DistToPrice(InpTP3Dist, idx);

   if(d1 > 0.0)
      tp1 = AlignPrice(dir > 0 ? entry + d1 : entry - d1);
   if(d2 > 0.0)
      tp2 = AlignPrice(dir > 0 ? entry + d2 : entry - d2);
   if(d3 > 0.0)
      tp3 = AlignPrice(dir > 0 ? entry + d3 : entry - d3);
}

//--- recupera os TPs de uma posicao aberta (sobrevive a reinicio do EA)
void EnsureTPs(const int dir, const double entry)
{
   const int k = (dir > 0) ? 0 : 1;

   if(gTp1[k] <= 0.0 || gTp2[k] <= 0.0 || gTp3[k] <= 0.0)
   {
      double a, b, c;
      ComputeTPs(dir, entry, gN - 1, a, b, c);
      if(gTp1[k] <= 0.0) gTp1[k] = a;
      if(gTp2[k] <= 0.0) gTp2[k] = b;
      if(gTp3[k] <= 0.0) gTp3[k] = c;
   }
}

//====================== VOLUME =====================================
double CalcLots(const double sl, const double price)
{
   if(!InpUseRiskPct)
      return(NormalizeLots(InpVolume));

   const double pt    = Pt();
   const double slPts = (sl > 0.0) ? MathAbs(price - sl) / pt : 0.0;
   if(slPts <= 0.0)
      return(NormalizeLots(InpVolume));

   const double tickVal = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   const double tickSz  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickVal <= 0.0 || tickSz <= 0.0)
      return(NormalizeLots(InpVolume));

   const double pointVal = tickVal * (pt / tickSz);
   if(pointVal <= 0.0)
      return(NormalizeLots(InpVolume));

   const double riskMoney = AccountInfoDouble(ACCOUNT_EQUITY) * InpRiskPct / 100.0;
   if(riskMoney <= 0.0)
      return(NormalizeLots(InpVolume));

   return(NormalizeLots(riskMoney / (slPts * pointVal)));
}

//====================== ABERTURA DE ORDEM ==========================
bool OpenPosition(const int dir, const bool manual)
{
   if(dir == 0)
      return(false);

   if(!CanTrade(manual))
   {
      Print("Entrada bloqueada (permissoes / spread / limite).");
      return(false);
   }

   if(gOtherInst && !InpAllowMultiChart)
   {
      Print("Outra instancia do EA esta ativa em ", _Symbol, ". Entrada bloqueada.");
      return(false);
   }

   if(!manual && !CooldownOk())
      return(false);

   const ENUM_POSITION_TYPE opp  = (dir > 0) ? POSITION_TYPE_SELL : POSITION_TYPE_BUY;
   const ENUM_POSITION_TYPE same = (dir > 0) ? POSITION_TYPE_BUY  : POSITION_TYPE_SELL;

   if(InpCloseOnOpposite && CountMine(opp) > 0)
      CloseAllMine("reversao");

   if(InpOnePerDirection && CountMine(same) > 0)
      return(false);

   const int    idx   = gN - 1;
   const double price = (dir > 0) ? Ask() : Bid();
   if(price <= 0.0)
      return(false);

   const double gap = MinGap();

   double sl = StopPrice(dir, price, idx);
   if(sl <= 0.0)
   {
      Print("Sem Stop Loss valido; entrada cancelada.");
      return(false);
   }

   if(dir > 0 && (price - sl) < gap)
      sl = AlignPrice(price - gap);
   if(dir < 0 && (sl - price) < gap)
      sl = AlignPrice(price + gap);

   double tp1, tp2, tp3;
   ComputeTPs(dir, price, idx, tp1, tp2, tp3);

   double tp = (tp3 > 0.0) ? tp3 : ((tp2 > 0.0) ? tp2 : tp1);
   if(tp > 0.0)
   {
      if(dir > 0 && (tp - price) < gap)
      {
         tp = AlignPrice(price + gap);
         Print("AVISO: TP ajustado para a distancia minima do broker.");
      }
      if(dir < 0 && (price - tp) < gap)
      {
         tp = AlignPrice(price - gap);
         Print("AVISO: TP ajustado para a distancia minima do broker.");
      }
   }

   const double lots = CalcLots(sl, price);
   if(lots <= 0.0)
      return(false);

   //--- margem livre
   double margin = 0.0;
   const ENUM_ORDER_TYPE ot = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(OrderCalcMargin(ot, _Symbol, lots, price, margin))
   {
      const double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      if(margin > freeMargin * 0.95)
      {
         Print("Margem insuficiente: precisa ", DoubleToString(margin, 2),
               " livre ", DoubleToString(freeMargin, 2));
         return(false);
      }
   }

   const string cmt = manual ? "MASTER manual" : "MASTER sinal";

   bool ok = false;
   if(dir > 0)
      ok = trade.Buy(lots, _Symbol, 0.0, sl, tp, cmt);
   else
      ok = trade.Sell(lots, _Symbol, 0.0, sl, tp, cmt);

   const uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED &&
              rc != TRADE_RETCODE_DONE_PARTIAL))
   {
      Print("Falha na ordem dir=", dir, " ret=", rc, " ",
            trade.ResultRetcodeDescription());
      return(false);
   }

   const int k = (dir > 0) ? 0 : 1;
   gTp1[k] = tp1;
   gTp2[k] = tp2;
   gTp3[k] = tp3;

   gLastTrade = TimeCurrent();
   Print("Ordem executada dir=", dir, " lote=", DoubleToString(lots, 2),
         " SL=", DoubleToString(sl, Dg()), " TP=", DoubleToString(tp, Dg()),
         " ret=", rc);
   return(true);
}

//====================== FECHAMENTO PARCIAL =========================
bool ClosePartial(const ulong tk, const double wanted)
{
   if(wanted <= 0.0)
      return(false);

   const double curVol = PositionGetDouble(POSITION_VOLUME);
   const double minV   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);

   const double vol = NormalizeLots(wanted);
   if(vol < minV)
      return(false);
   if(curVol - vol < minV)
      return(false);

   if(!trade.PositionClosePartial(tk, vol))
   {
      Print("Falha no fechamento parcial #", tk, " ret=", trade.ResultRetcode(),
            " ", trade.ResultRetcodeDescription());
      return(false);
   }
   return(true);
}

//====================== GESTAO DAS POSICOES ========================
void ManagePositions()
{
   const double bid = Bid();
   const double ask = Ask();
   const int    idx = gN - 1;

   if(gN < 2 || bid <= 0.0 || ask <= 0.0)
      return;

   const double unit = UnitPrice(idx);
   const double gap  = MinGap();

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong tk = PositionGetTicket(i);
      if(tk == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      const long   type = PositionGetInteger(POSITION_TYPE);
      const int    dir  = (type == POSITION_TYPE_BUY) ? 1 : -1;
      const double open = PositionGetDouble(POSITION_PRICE_OPEN);
      const double sl   = PositionGetDouble(POSITION_SL);
      const double tp   = PositionGetDouble(POSITION_TP);
      const double vol  = PositionGetDouble(POSITION_VOLUME);

      EnsureTPs(dir, open);

      //--- registra a posicao no rastreio de TP parcial
      if(TrackFind(tk) < 0)
         TrackSet(tk, 0);

      const int k = (dir > 0) ? 0 : 1;

      //--- 1) take profit parcial (TP1 / TP2)
      if(InpUsePartialTP && InpTPMode != TP_OFF)
      {
         const int stage = TrackGet(tk);

         if(stage == 0 && gTp1[k] > 0.0)
         {
            const bool hit = (dir > 0) ? (bid >= gTp1[k]) : (ask <= gTp1[k]);
            if(hit && ClosePartial(tk, vol * InpTP1Pct / 100.0))
            {
               TrackSet(tk, 1);
               Print("TP1 parcial #", tk);
            }
         }
         else if(stage == 1 && gTp2[k] > 0.0)
         {
            const bool hit = (dir > 0) ? (bid >= gTp2[k]) : (ask <= gTp2[k]);
            if(hit && ClosePartial(tk, vol * InpTP2Pct / 100.0))
            {
               TrackSet(tk, 2);
               Print("TP2 parcial #", tk);
            }
         }
      }

      //--- 2) breakeven e trailing
      double newSL = sl;

      if(dir > 0)
      {
         const double gain = (bid - open) / unit;

         if(InpUseBreakEven && gain >= InpBETrigger)
         {
            const double be = AlignPrice(open + InpBEOffset * unit);
            if(be > newSL + unit * 0.5 && (bid - be) >= gap)
               newSL = be;
         }
         if(InpUseTrailing && gain >= InpTrailStart)
         {
            double cand = AlignPrice(bid - InpTrailDist * unit);
            if((bid - cand) < gap)
               cand = AlignPrice(bid - gap);
            if(cand > newSL + InpTrailStep * unit)
               newSL = cand;
         }
      }
      else
      {
         const double gain = (open - ask) / unit;

         if(InpUseBreakEven && gain >= InpBETrigger)
         {
            const double be = AlignPrice(open - InpBEOffset * unit);
            if((newSL == 0.0 || be < newSL - unit * 0.5) && (be - ask) >= gap)
               newSL = be;
         }
         if(InpUseTrailing && gain >= InpTrailStart)
         {
            double cand = AlignPrice(ask + InpTrailDist * unit);
            if((cand - ask) < gap)
               cand = AlignPrice(ask + gap);
            if(newSL == 0.0 || cand < newSL - InpTrailStep * unit)
               newSL = cand;
         }
      }

      if(newSL > 0.0 && newSL != sl)
      {
         if(!trade.PositionModify(tk, newSL, tp))
            Print("SL nao modificado #", tk, " ret=", trade.ResultRetcode(),
                  " ", trade.ResultRetcodeDescription());
      }
   }
}

//====================== LIMITES DE RISCO ===========================
void DailyGuard()
{
   const int    key = DayKey(TimeCurrent());
   const double eq  = AccountInfoDouble(ACCOUNT_EQUITY);

   if(key != gDayKey || gDayStartEq <= 0.0)
   {
      gDayKey      = key;
      gDayStartEq  = eq;
      gPeakEq      = eq;
      gPeakDDPct   = 0.0;
      gDayLimitHit = false;
   }

   if(eq > gPeakEq)
      gPeakEq = eq;

   if(gDayStartEq > 0.0)
      gDayPct = (eq - gDayStartEq) / gDayStartEq * 100.0;

   if(gPeakEq > 0.0)
   {
      gDDPct = (gPeakEq - eq) / gPeakEq * 100.0;
      if(gDDPct > gPeakDDPct)
         gPeakDDPct = gDDPct;
   }

   bool hit = false;
   if(InpDailyLossPct > 0.0 && gDayPct <= -InpDailyLossPct)
      hit = true;
   if(InpDailyProfitPct > 0.0 && gDayPct >= InpDailyProfitPct)
      hit = true;
   if(InpMaxDDPct > 0.0 && gDDPct >= InpMaxDDPct)
      hit = true;

   if(!hit)
      return;

   if(!gDayLimitHit)
   {
      gDayLimitHit = true;
      Print("Limite atingido | Dia ", DoubleToString(gDayPct, 2),
            "% | DD ", DoubleToString(gDDPct, 2), "%");
   }

   if(InpCloseAtLimit &&
      (CountMine(POSITION_TYPE_BUY) + CountMine(POSITION_TYPE_SELL)) > 0)
      CloseAllMine("limite de risco");
}

//====================== CONTROLE DE INSTANCIA ======================
void Heartbeat()
{
   if(gGvName == "")
      return;
   GlobalVariableSet(gGvName, (double)ChartID());
}

bool OtherInstanceAlive()
{
   if(gGvName == "" || InpAllowMultiChart)
      return(false);
   if(!GlobalVariableCheck(gGvName))
      return(false);
   if((long)GlobalVariableGet(gGvName) == (long)ChartID())
      return(false);
   //--- sem heartbeat por 120s = instancia morta
   return((TimeCurrent() - GlobalVariableTime(gGvName)) < 120);
}

//====================== OBJETOS GRAFICOS ===========================
void BaseObjProps(const string nm)
{
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nm, OBJPROP_BACK, false);
}

void DrawArrowObj(const string key, const datetime t, const double price,
                  const int code, const color clr, const bool belowBar)
{
   if(!InpShowArrows)
      return;

   const string nm = PFX + key;
   if(ObjectFind(0, nm) >= 0)
      return;

   if(ObjectCreate(0, nm, OBJ_ARROW, 0, t, price))
   {
      ObjectSetInteger(0, nm, OBJPROP_ARROWCODE, code);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, nm, OBJPROP_WIDTH, 2);
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, belowBar ? ANCHOR_TOP : ANCHOR_BOTTOM);
      BaseObjProps(nm);
   }
}

void PlotArrows()
{
   if(!InpShowArrows || gN < 2)
      return;

   for(int i = 0; i < gN; i++)
   {
      if(gT[i] <= gLastPlot)
         continue;

      const double off = 0.4 * ((gAtr[i] != EMPTY_VALUE) ? gAtr[i] : 0.0);

      if(gSigBuy[i])
         DrawArrowObj("BUY_" + (string)(long)gT[i], gT[i], gR[i].low - off,
                      233, clrLime, true);
      if(gSigSell[i])
         DrawArrowObj("SELL_" + (string)(long)gT[i], gT[i], gR[i].high + off,
                      234, clrRed, false);
   }

   gLastPlot = gT[gN - 1];
}

void DrawLevel(const string key, const double price, const color clr,
               const int style, const string text)
{
   const string nm = PFX + key;

   if(price <= 0.0)
   {
      if(ObjectFind(0, nm) >= 0)
         ObjectDelete(0, nm);
      return;
   }

   if(ObjectFind(0, nm) < 0)
   {
      if(!ObjectCreate(0, nm, OBJ_HLINE, 0, 0, price))
         return;
      BaseObjProps(nm);
   }

   ObjectSetDouble(0, nm, OBJPROP_PRICE, price);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, style);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, 1);
   ObjectSetString(0, nm, OBJPROP_TEXT, text);
}

void UpdateLevels()
{
   double sl = 0.0;
   int    dir = 0;
   int    k   = 0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong tk = PositionGetTicket(i);
      if(tk == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      dir = ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      k   = (dir > 0) ? 0 : 1;
      sl  = PositionGetDouble(POSITION_SL);
      EnsureTPs(dir, PositionGetDouble(POSITION_PRICE_OPEN));
      break;
   }

   if(!InpShowLevels || dir == 0)
   {
      DrawLevel("SL",  0.0, clrNONE, STYLE_SOLID, "");
      DrawLevel("TP1", 0.0, clrNONE, STYLE_DOT,   "");
      DrawLevel("TP2", 0.0, clrNONE, STYLE_DOT,   "");
      DrawLevel("TP3", 0.0, clrNONE, STYLE_DOT,   "");
      return;
   }

   DrawLevel("SL",  sl,      clrRed,  STYLE_SOLID, "STOP");
   DrawLevel("TP1", gTp1[k], clrLime, STYLE_DOT,   "TP1");
   DrawLevel("TP2", gTp2[k], clrAqua, STYLE_DOT,   "TP2");
   DrawLevel("TP3", gTp3[k], clrGold, STYLE_DOT,   "TP3");
}

//====================== PAINEL =====================================
int RowY(const int row)
{
   return(InpPanelY + 30 + row * 15);
}

void PanelLabel(const string key, const int x, const int y,
                const string text, const color clr, const int size,
                const string font)
{
   const string nm = PFX + key;

   if(ObjectFind(0, nm) < 0)
   {
      if(!ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0))
         return;
      ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
      ObjectSetString(0, nm, OBJPROP_FONT, font);
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, size);
      BaseObjProps(nm);
   }

   ObjectSetString(0, nm, OBJPROP_TEXT, text);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
}

void PanelButton(const string key, const int x, const int y, const int w,
                 const int h, const string text, const color bg, const color fg)
{
   const string nm = PFX + key;

   if(ObjectFind(0, nm) < 0)
   {
      if(!ObjectCreate(0, nm, OBJ_BUTTON, 0, 0, 0))
         return;
      ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_XSIZE, w);
      ObjectSetInteger(0, nm, OBJPROP_YSIZE, h);
      ObjectSetString(0, nm, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, nm, OBJPROP_BORDER_COLOR, clrBlack);
      BaseObjProps(nm);
   }

   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, nm, OBJPROP_TEXT, text);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, fg);
}

void BuildPanel()
{
   if(!InpShowPanel)
      return;

   const string bg = PFX + "BG";
   const int    x  = InpPanelX;
   const int    y  = InpPanelY;
   const int    h  = 30 + (PANEL_ROWS + 1) * 15 + 98;

   if(ObjectFind(0, bg) < 0)
   {
      if(!ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0))
         return;
      ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, x - 4);
      ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, y - 4);
      ObjectSetInteger(0, bg, OBJPROP_XSIZE, 344);
      ObjectSetInteger(0, bg, OBJPROP_YSIZE, h);
      ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, C'16,20,28');
      ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, bg, OBJPROP_COLOR, C'70,90,120');
      ObjectSetInteger(0, bg, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, bg, OBJPROP_BACK, false);
      ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);
   }

   PanelLabel("TITLE", x, y + 4,
              "MASTER EA  |  UT Bot + MAPO", clrGold, 11, "Arial Bold");

   const int by = RowY(PANEL_ROWS) + 8;

   PanelButton("BUY",   x,       by,      160, 26, "COMPRAR",     C'0,150,80',   clrWhite);
   PanelButton("SELL",  x + 168, by,      160, 26, "VENDER",      C'190,40,40',  clrWhite);
   PanelButton("CLOSE", x,       by + 32, 160, 24, "FECHAR TUDO", C'190,120,20', clrWhite);
   PanelButton("AUTO",  x + 168, by + 32, 160, 24, "AUTO: ON",    C'45,60,85',   clrWhite);
   PanelButton("PAUSE", x,       by + 60, 160, 24, "PAUSAR",      C'60,70,90',   clrWhite);

   ChartRedraw();
}

void UpdatePanel()
{
   if(!InpShowPanel || gN < 2)
      return;

   const double bal   = AccountInfoDouble(ACCOUNT_BALANCE);
   const double eq    = AccountInfoDouble(ACCOUNT_EQUITY);
   const double freeM = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   const int    idx   = gN - 1;
   const int    x     = InpPanelX;

   PanelLabel("L0", x, RowY(0),
              "Balance " + DoubleToString(bal, 2) + "   Equity " + DoubleToString(eq, 2),
              clrWhite, 9, "Consolas");

   double flt = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong tk = PositionGetTicket(i);
      if(tk == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;
      flt += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }

   PanelLabel("L1", x, RowY(1),
              "Flutuante " + DoubleToString(flt, 2) +
              "   Margem " + DoubleToString(freeM, 2),
              flt >= 0.0 ? clrLime : clrTomato, 9, "Consolas");

   PanelLabel("L2", x, RowY(2),
              "Dia " + DoubleToString(gDayPct, 2) + "%   DD " + DoubleToString(gDDPct, 2) + "%",
              gDayPct >= 0.0 ? clrLime : clrTomato, 9, "Consolas");

   PanelLabel("L3", x, RowY(3),
              "DD pico " + DoubleToString(gPeakDDPct, 2) + "%   Spread " +
              IntegerToString((int)MathRound(gSpreadPts)) + " pts",
              clrSilver, 9, "Consolas");

   //--- MAPO
   const bool   mapoOk  = (gMapoPer[idx] != EMPTY_VALUE);
   const string mapoTxt = mapoOk
      ? DoubleToString(gMapoPer[idx], 1) + "  (nivel " + DoubleToString(gLvl, 1) + ")"
      : "sem janela";

   PanelLabel("L4", x, RowY(4), "MAPO " + mapoTxt,
              (mapoOk && gMapoPer[idx] > gLvl) ? clrTeal : clrTomato, 9, "Consolas");

   //--- UT Bot
   const int    ut    = gUt[idx];
   const string utTxt = (ut == 1) ? "LONG" : ((ut == -1) ? "SHORT" : "NEUTRO");
   const string trTxt = (gTrail[idx] != EMPTY_VALUE)
      ? DoubleToString(gTrail[idx], Dg()) : "-";

   PanelLabel("L5", x, RowY(5), "UT " + utTxt + "   Trail " + trTxt,
              (ut == 1) ? clrLime : ((ut == -1) ? clrTomato : clrDodgerBlue),
              9, "Consolas");

   //--- filtros
   const string hma = InpUseHmaFilter ? (gPassHmaUp[idx] ? "ALTA" : "BAIXA") : "off";
   const string orb = InpUseOrbFilter
      ? ((gOrbHi[idx] != EMPTY_VALUE) ? "on" : "sem dado")
      : "off";

   PanelLabel("L6", x, RowY(6), "HMA " + hma + "   ORB " + orb, clrSilver, 9, "Consolas");

   //--- sinal
   PanelLabel("L7", x, RowY(7), "Sinal: " + gSigTxt,
              (StringFind(gSigTxt, "COMPRA") >= 0) ? clrLime
              : ((StringFind(gSigTxt, "VENDA") >= 0) ? clrTomato : clrSilver),
              9, "Consolas");

   //--- posicao
   string posTxt = "Sem posicao";
   string slTxt  = "";
   color  pnlClr = clrSilver;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong tk = PositionGetTicket(i);
      if(tk == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      const bool   isBuy = ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      const double p     = PositionGetDouble(POSITION_PROFIT);

      posTxt = (isBuy ? "COMPRA " : "VENDA ") + "#" + (string)tk +
               "  " + DoubleToString(PositionGetDouble(POSITION_VOLUME), 2) + " lotes";
      slTxt  = "SL " + DoubleToString(PositionGetDouble(POSITION_SL), Dg()) +
               "   TP " + DoubleToString(PositionGetDouble(POSITION_TP), Dg()) +
               "   P/L " + DoubleToString(p, 2);
      pnlClr = (p >= 0.0) ? clrLime : clrTomato;
      break;
   }

   PanelLabel("L8", x, RowY(8), posTxt, clrWhite, 9, "Consolas");
   PanelLabel("L9", x, RowY(9), slTxt,  pnlClr,  9, "Consolas");

   //--- modo
   string mode = gStopped ? "STOP TOTAL"
              : (gDayLimitHit ? "LIMITE DIARIO"
              : (gPaused ? "PAUSADO AUTO"
              : (gAuto ? "AUTO ON" : "AUTO OFF")));

   if(gOtherInst && !InpAllowMultiChart)
      mode += " | OUTRA INSTANCIA ATIVA";

   PanelLabel("L10", x, RowY(10), "Modo: " + mode,
              gDayLimitHit ? clrOrange : (gAuto ? clrLime : clrSilver),
              9, "Consolas");

   PanelLabel("L11", x, RowY(11),
              _Symbol + " " + TfName() + "   Magic " + (string)InpMagic,
              clrGray, 9, "Consolas");

   //--- rotulos dos botoes
   ObjectSetString(0, PFX + "AUTO", OBJPROP_TEXT, gAuto ? "AUTO: ON" : "AUTO: OFF");
   ObjectSetString(0, PFX + "PAUSE", OBJPROP_TEXT, gPaused ? "RETOMAR" : "PAUSAR");

   ChartRedraw();
}

//====================== EVENTOS ====================================
int OnInit()
{
   if(InpVolume <= 0.0 || InpUtKey <= 0.0 || InpUtAtrPeriod < 1 ||
      InpHmaPeriod < 2 || InpMapoMin < 1 || InpMapoMax < InpMapoMin ||
      InpMapoSmooth < 1 || InpHistBars < 200)
   {
      Print("Parametros invalidos.");
      return(INIT_PARAMETERS_INCORRECT);
   }

   if(InpUseRiskPct && (InpRiskPct <= 0.0 || InpRiskPct > 20.0))
   {
      Print("Risco por trade invalido (0 < risco <= 20%).");
      return(INIT_PARAMETERS_INCORRECT);
   }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints((ulong)MathMax(1, InpSlippage));
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetMarginMode();
   trade.LogLevel(LOG_LEVEL_ERRORS);

   gAuto       = InpAutoStart;
   gPaused     = false;
   gStopped    = false;
   gFirstRun   = !InpTradeOnAttach;
   gDayKey     = DayKey(TimeCurrent());
   gDayStartEq = AccountInfoDouble(ACCOUNT_EQUITY);
   gPeakEq     = gDayStartEq;
   gSpreadPts  = SpreadPoints();

   for(int i = 0; i < MAXTRACK; i++)
   {
      gTk[i]      = 0;
      gTkStage[i] = 0;
   }
   for(int i = 0; i < 2; i++)
   {
      gTp1[i] = 0.0;
      gTp2[i] = 0.0;
      gTp3[i] = 0.0;
   }

   gGvName    = PFX + "INST_" + _Symbol + "_" + (string)InpMagic;
   gOtherInst = OtherInstanceAlive();
   Heartbeat();

   if(gOtherInst)
      Print("AVISO: outra instancia deste EA esta ativa em ", _Symbol,
            ". Entradas serao bloqueadas.");

   BuildPanel();
   EventSetTimer(1);

   Print("SVMKR_MASTER_EA iniciado | ", _Symbol, " ", TfName(),
         " | AUTO=", gAuto ? "ON" : "OFF",
         " | Unidade=", (InpStopUnits == UNIT_ATR ? "ATR" : "Pontos"));

   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   EventKillTimer();

   if(gGvName != "" && GlobalVariableCheck(gGvName) &&
      (long)GlobalVariableGet(gGvName) == (long)ChartID())
      GlobalVariableDel(gGvName);

   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
}

void OnTick()
{
   Heartbeat();
   gOtherInst = OtherInstanceAlive();

   gSpreadPts = SpreadPoints();

   DailyGuard();
   ManagePositions();
   UpdateLevels();

   const datetime bar = iTime(_Symbol, _Period, 0);
   if(bar != gLastBar || gN < 2)
   {
      if(!ComputeSeries())
      {
         UpdatePanel();
         return;
      }

      gLastBar = bar;
      PlotArrows();
      UpdateLevels();

      string why = "";
      const int dir = EvalSignal(gN - 1, why);
      gSigTxt = why;

      if(!gFirstRun && dir != 0)
         OpenPosition(dir, false);

      gFirstRun = false;
   }

   UpdatePanel();
}

void OnTimer()
{
   Heartbeat();
   gOtherInst = OtherInstanceAlive();
   gSpreadPts = SpreadPoints();
   DailyGuard();
   UpdatePanel();
}

void OnChartEvent(const int id, const long &lparam, const double &dparam,
                  const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK)
      return;

   if(sparam == PFX + "BUY")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      OpenPosition(1, true);
      UpdatePanel();
   }
   else if(sparam == PFX + "SELL")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      OpenPosition(-1, true);
      UpdatePanel();
   }
   else if(sparam == PFX + "CLOSE")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      CloseAllMine("botao FECHAR TUDO");
      UpdateLevels();
      UpdatePanel();
   }
   else if(sparam == PFX + "AUTO")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      gAuto = !gAuto;
      UpdatePanel();
   }
   else if(sparam == PFX + "PAUSE")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      gPaused = !gPaused;
      UpdatePanel();
   }

   ChartRedraw();
}
//+------------------------------------------------------------------+
