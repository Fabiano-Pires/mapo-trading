//+------------------------------------------------------------------+
//|                                        MAPO_UTBot_Robot_V3.mq5   |
//|  EA completo: MAPO + UT Bot + RadarX MTF (tudo desenhado AO VIVO) |
//|  Manual e automatico | MKT / LIMIT / STOP / STOP LIMIT            |
//|  SL: ALMA / UT / pontos   TP: US$ / % / pontos                    |
//|  Gestao: DD, margem, win/loss, limites diarios, trailing, BE      |
//+------------------------------------------------------------------+
#property copyright "EA de confluencia MAPO + UT Bot + RadarX"
#property version   "3.04"
#property description "V3: usa ChartIndicatorAdd para desenhar UT Bot, MAPO e RadarX no grafico real."

// Faz o Strategy Tester copiar estes indicadores para o agente (necessario p/ nomes vindos de input)
#property tester_indicator "RadarX_EspacoTempo_MTF_V52.ex5"
#property tester_indicator "MAPO_LuxAlgo.ex5"
#property tester_indicator "UT_HMA_ORB.ex5"
#property tester_indicator "AI_MA.ex5"

#include <Trade\Trade.mqh>

//+------------------------------------------------------------------+
//| MODO "ARQUIVO UNICO"                                             |
//| 1) Compile os 4 indicadores (MAPO_LuxAlgo, UT_HMA_ORB, AI_MA,    |
//|    RadarX_EspacoTempo_MTF_V52) -> geram os .ex5 em Indicators.   |
//| 2) Tire as 2 barras "//" da linha abaixo e compile este EA.      |
//| O .ex5 do EA passa a carregar os indicadores DENTRO dele.        |
//+------------------------------------------------------------------+
//#define EMBUTIR_INDICADORES

#ifdef EMBUTIR_INDICADORES
   #resource "\\Indicators\\MAPO_LuxAlgo.ex5"
   #resource "\\Indicators\\UT_HMA_ORB.ex5"
   #resource "\\Indicators\\AI_MA.ex5"
   #resource "\\Indicators\\RadarX_EspacoTempo_MTF_V52.ex5"
   #define NOME_MAPO  "::Indicators\\MAPO_LuxAlgo.ex5"
   #define NOME_UT    "::Indicators\\UT_HMA_ORB.ex5"
   #define NOME_AIMA  "::Indicators\\AI_MA.ex5"
   #define NOME_RADAR "::Indicators\\RadarX_EspacoTempo_MTF_V52.ex5"
#else
   #define NOME_MAPO  "MAPO_LuxAlgo"
   #define NOME_UT    "UT_HMA_ORB"
   #define NOME_AIMA  InpAiMaNome
   #define NOME_RADAR InpRadarNome
#endif

#define PFX "MAPO3_"

enum ENUM_ORDER_MODE { ORD_MARKET, ORD_LIMIT, ORD_STOP, ORD_STOP_LIMIT };
enum ENUM_SL_MODE    { SL_ALMA, SL_UT, SL_MANUAL, SL_AIMA };
enum ENUM_TP_MODE    { TP_USD, TP_PCT, TP_POINTS };

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input group "========== OPERACAO =========="
input double InpVolume          = 0.01;      // Volume padrao (lotes)
input ulong  InpMagic           = 20261122;  // Magic number
input int    InpSlippage        = 20;        // Desvio maximo (pontos)
input bool   InpAutoStart       = false;     // Iniciar com AUTO ligado (false = mais seguro)
input bool   InpRequireHisto    = true;      // Exigir confirmacao do histograma MAPO
input bool   InpCloseOnOpposite = true;      // Fechar posicao no sinal contrario (so a mercado)
input bool   InpOneTradePerBar  = true;      // Uma entrada por barra
input int    InpCooldownSec     = 60;        // Intervalo minimo entre entradas (s)
input int    InpMaxSpreadPoints = 0;         // Spread maximo em pontos (0 = off)
input int    InpStopLimitOffPts = 50;        // Distancia stop->limit na ordem STOP LIMIT (pts)

input group "========== INDICADORES NO GRAFICO =========="
input bool   InpDesenharIndicadores = true;  // Desenhar UT Bot + MAPO no grafico ao vivo
input bool   InpTesterCarregaExtras = false; // No TESTADOR: carregar RadarX e AI_MA (precisam estar compilados)
input bool   InpCarregarRadarX  = true;      // Carregar o RadarX automaticamente
input string InpRadarNome       = "RadarX_EspacoTempo_MTF_V52"; // Nome do indicador (pasta Indicators)
input ENUM_BASE_CORNER InpRadarCanto = CORNER_RIGHT_LOWER;      // Canto do painel RadarX
input int    InpRadarX          = 10;        // RadarX: distancia X
input int    InpRadarY          = 30;        // RadarX: distancia Y
input int    InpRadarMinConf    = 4;         // RadarX: minimo de TFs alinhados
input int    InpRadarMinTFs     = 3;         // RadarX: minimo de TFs ligados

input group "========== RADARX (CONFLUENCIA MTF) =========="
input bool   InpUsarRadarX      = true;      // Exigir confluencia do RadarX
input string InpRadarPrefix     = "RADARX_"; // Prefixo das variaveis globais
input bool   InpRadarUsarAlma   = true;      // Usar ALMA Stop do RadarX como SL
input int    InpRadarMaxAgeSec  = 30;        // Idade maxima do dado do RadarX (0 = off)

input group "========== STOP LOSS / TAKE PROFIT =========="
input ENUM_SL_MODE InpSlModeIni = SL_ALMA;   // Modo inicial do SL
input ENUM_TP_MODE InpTpModeIni = TP_USD;    // Modo inicial do TP
input double InpTpValueIni      = 5.0;       // Valor inicial do TP (US$, % ou pontos)
input bool   InpUseUtTrailAsSL  = true;      // Permitir trailing do UT Bot como SL
input int    InpSLPoints        = 500;       // SL fixo em pontos (modo pts / fallback)
input bool   InpUseAlmaSL       = true;      // Permitir ALMA Stop como SL
input double InpAlmaSlBufPts    = 5.0;       // Folga do ALMA Stop (pontos)

input group "========== AI_MA (LINHA DO STOP) =========="
input bool   InpDesenharAiMa  = true;        // Desenhar o AI_MA no grafico
input string InpAiMaNome      = "AI_MA";     // Nome do indicador AI_MA
input int    InpAiMaTipo      = 12;          // Tipo de MA do AI_MA (12 = SMMA)
input int    InpAiMaLen       = 12;          // Periodo do AI_MA
input double InpAiMaBufPts    = 10.0;        // Folga abaixo/acima da linha (pontos)
input bool   InpAiMaSegue     = true;        // SL acompanha a linha AI_MA (so aperta)

input group "========== TRAILING STOP =========="
input bool   InpUseTrailing     = true;
input int    InpTrailStart      = 300;       // Inicia apos X pontos de lucro
input int    InpTrailDist       = 200;       // Distancia (pontos)
input int    InpTrailStep       = 50;        // Passo minimo (pontos)

input group "========== BREAKEVEN =========="
input bool   InpUseBreakEven    = true;
input int    InpBETrigger       = 200;       // Lucro para acionar (pontos)
input int    InpBEOffset        = 20;        // Offset sobre o preco de entrada

input group "========== GESTAO DE RISCO =========="
input double InpDailyLossPct    = 3.5;       // Perda maxima do dia (%) (0 = off)
input double InpDailyProfitPct  = 5.0;       // Meta de lucro do dia (%) (0 = off)
input double InpMaxDDPeakPct    = 0.0;       // DD maximo desde o pico do dia (%) (0 = off)
input int    InpMaxConsecLoss   = 0;         // Max. losses seguidos no dia (0 = off)
input double InpMinMarginLevel  = 0.0;       // Nivel de margem minimo p/ operar (%) (0 = off)
input bool   InpCloseAtLimit    = true;      // Fechar tudo ao bater um limite

input group "========== MAPO [LuxAlgo] =========="
input int                InpMapoMin        = 5;
input int                InpMapoMax        = 100;
input int                InpMapoSmooth     = 3;
input bool               InpMapoNormalized = true;
input ENUM_APPLIED_PRICE InpMapoSource     = PRICE_CLOSE;

input group "========== UT BOT =========="
input double InpUtKey          = 3.0;
input int    InpUtAtrPeriod    = 1;
input bool   InpUtHeikinAshi   = false;
input int    InpUtHmaPeriod    = 31;
input string InpUtOrbSession   = "1010-1015";
input int    InpUtOrbMaxMinutes= 5;

input group "========== PAINEL =========="
input bool   InpShowPanel      = true;
input int    InpPanelX         = 10;
input int    InpPanelY         = 22;

//+------------------------------------------------------------------+
//| Estado                                                           |
//+------------------------------------------------------------------+
CTrade   trade;
int      hMapo  = INVALID_HANDLE;
int      hUt    = INVALID_HANDLE;
int      hRadar = INVALID_HANDLE;
int      hAiMa  = INVALID_HANDLE;   // AI_MA (so desenho)
int      hAiMaCalc = INVALID_HANDLE; // SMMA nativa (valor p/ o SL)
double   gAiMaVal = 0.0;

string   gUtName = "", gMapoName = "", gRadarName = "", gAiMaName = "";
int      gMapoWin = 0;

bool     gAuto = false;
bool     gPaused = false;
bool     gLimitHit = false;
bool     gOverride = false;
string   gLimitMsg = "";
datetime gLastBar = 0;
datetime gLastTrade = 0;
ulong    gLastPanelMs = 0;
ulong    gLastStatsMs = 0;
int      gDayKey = -1;
double   gDayStartEquity = 0.0;
double   gDayPeakEquity  = 0.0;
double   gPeakEquity = 0.0;
double   gSpreadPts = 0.0;
string   gSigTxt = "-";
string   gMsg = "";
int      gInfoY = 0;

ENUM_ORDER_MODE gOrderMode = ORD_MARKET;
ENUM_SL_MODE    gSlMode    = SL_ALMA;
ENUM_TP_MODE    gTpMode    = TP_USD;
bool   gUseTrailing = true;
bool   gUseBE       = true;

double gPanelLote       = 0.01;
double gPanelPrice      = 0.0;
double gPanelTPValue    = 5.0;
int    gPanelSLPoints   = 500;
int    gPanelTrailStart = 300;
int    gPanelTrailDist  = 200;
int    gPanelTrailStep  = 50;

//--- Estatisticas do dia
int    gWins = 0, gLosses = 0, gConsecLoss = 0;
double gDayPL = 0.0;

//--- RadarX
bool   gRadarOn        = false;
bool   gRadarRequired  = true;
double gRadarSinal     = 0.0;
double gRadarTfAlvo    = 0.0;
double gRadarPontos    = 0.0;
double gRadarAlvoOk    = 0.0;
double gRadarAlmaStop  = 0.0;
double gRadarAlmaCanal = 0.0;
double gAlmaNativaStop = 0.0;

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
double Pt() { return SymbolInfoDouble(_Symbol, SYMBOL_POINT); }
int    Dg() { return (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS); }

void Msg(const string s)
{
   gMsg = TimeToString(TimeCurrent(), TIME_SECONDS) + " " + s;
   Print(s);
}

double AlignPrice(const double price)
{
   const double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0.0) return NormalizeDouble(price, Dg());
   return NormalizeDouble(MathRound(price / tick) * tick, Dg());
}

double NormalizeVolume(const double volume)
{
   const double vmin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   const double vmax  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   const double vstep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(vstep <= 0.0) return 0.0;
   double v = MathFloor(volume / vstep + 1e-8) * vstep;
   if(v < vmin) v = vmin;
   if(v > vmax) v = vmax;
   int digits = 2;
   if(vstep >= 1.0)       digits = 0;
   else if(vstep >= 0.1)  digits = 1;
   else if(vstep >= 0.01) digits = 2;
   else                   digits = 3;
   return NormalizeDouble(v, digits);
}

int DayKey(const datetime t)
{
   MqlDateTime d;
   TimeToStruct(t, d);
   return d.year * 10000 + d.mon * 100 + d.day;
}

datetime DayStart(const datetime t)
{
   MqlDateTime d;
   TimeToStruct(t, d);
   d.hour = 0; d.min = 0; d.sec = 0;
   return StructToTime(d);
}

double PontoValor()
{
   const double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   const double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   return (ts > 0.0) ? (tv / ts) * Pt() : 0.0;
}

bool TradingAllowed(string &err)
{
   err = "";
   if(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) == 0) { err = "AutoTrading desligado"; return false; }
   if(MQLInfoInteger(MQL_TRADE_ALLOWED) == 0)           { err = "trading nao permitido p/ o EA"; return false; }
   if(AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) == 0)   { err = "conta sem permissao"; return false; }
   if(AccountInfoInteger(ACCOUNT_TRADE_EXPERT) == 0)    { err = "conta sem permissao p/ EA"; return false; }
   return true;
}

double CurrentSpreadPoints()
{
   return (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / Pt();
}

string TFName() { return StringSubstr(EnumToString(_Period), 7); }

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
      norm += w;
      sum  += src[idx] * w;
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
//| RadarX via variaveis globais                                     |
//+------------------------------------------------------------------+
bool RadarFresh()
{
   const string n = InpRadarPrefix + "ALVO_OK";
   if(!GlobalVariableCheck(n)) return false;
   if(InpRadarMaxAgeSec > 0 && !MQLInfoInteger(MQL_TESTER) &&
      (TimeCurrent() - GlobalVariableTime(n)) > InpRadarMaxAgeSec)
      return false;
   return true;
}

void UpdateRadarX()
{
   gRadarOn = RadarFresh();
   if(!gRadarOn)
   {
      gRadarSinal = 0.0; gRadarTfAlvo = 0.0; gRadarPontos = 0.0;
      gRadarAlvoOk = 0.0; gRadarAlmaStop = 0.0; gRadarAlmaCanal = 0.0;
      return;
   }
   gRadarSinal  = GlobalVariableGet(InpRadarPrefix + "SINAL");
   gRadarTfAlvo = GlobalVariableGet(InpRadarPrefix + "TF_ALVO");
   gRadarPontos = GlobalVariableGet(InpRadarPrefix + "PONTOS");
   gRadarAlvoOk = GlobalVariableGet(InpRadarPrefix + "ALVO_OK");
   gRadarAlmaStop  = GlobalVariableCheck(InpRadarPrefix + "ALMA_STOP")
                     ? GlobalVariableGet(InpRadarPrefix + "ALMA_STOP") : 0.0;
   gRadarAlmaCanal = GlobalVariableCheck(InpRadarPrefix + "ALMA_CANAL")
                     ? GlobalVariableGet(InpRadarPrefix + "ALMA_CANAL") : 0.0;
}

bool RadarXOk(const int dir)
{
   if(!gRadarRequired) return true;
   if(!gRadarOn) return false;
   if(gRadarAlvoOk < 0.5) return false;
   if(dir > 0 && gRadarSinal <= 0.5) return false;
   if(dir < 0 && gRadarSinal >= -0.5) return false;
   return true;
}

double GetAlmaStop()
{
   if(InpRadarUsarAlma && gRadarAlmaStop > 0.0) return gRadarAlmaStop;
   if(gAlmaNativaStop > 0.0) return gAlmaNativaStop;
   return 0.0;
}

//+------------------------------------------------------------------+
//| Posicoes e ordens do EA                                          |
//+------------------------------------------------------------------+
bool CurrentPosition(int &dir, ulong &ticket)
{
   dir = 0; ticket = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      dir = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      ticket = t;
      return true;
   }
   return false;
}

int PendingCount()
{
   int n = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      const ulong t = OrderGetTicket(i);
      if(t == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      n++;
   }
   return n;
}

void CloseAllEaPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(!trade.PositionClose(t, (ulong)InpSlippage))
         Print("Falha ao fechar #", t, " / ", trade.ResultRetcodeDescription());
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      const ulong t = OrderGetTicket(i);
      if(t == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      if(!trade.OrderDelete(t))
         Print("Falha ao apagar ordem #", t, " / ", trade.ResultRetcodeDescription());
   }
}

//+------------------------------------------------------------------+
//| Estatisticas do dia (win / loss / lucro)                         |
//+------------------------------------------------------------------+
void UpdateStats()
{
   gLastStatsMs = GetTickCount64();
   const datetime now = TimeCurrent();
   if(!HistorySelect(DayStart(now), now + 60)) return;

   const int total = HistoryDealsTotal();
   int w = 0, l = 0, cons = 0;
   double pl = 0.0;
   for(int i = 0; i < total; i++)
   {
      const ulong tk = HistoryDealGetTicket(i);
      if(tk == 0) continue;
      if((ulong)HistoryDealGetInteger(tk, DEAL_MAGIC) != InpMagic) continue;
      const long en = HistoryDealGetInteger(tk, DEAL_ENTRY);
      if(en != DEAL_ENTRY_OUT && en != DEAL_ENTRY_OUT_BY && en != DEAL_ENTRY_INOUT) continue;
      const double p = HistoryDealGetDouble(tk, DEAL_PROFIT) + HistoryDealGetDouble(tk, DEAL_SWAP) +
                       HistoryDealGetDouble(tk, DEAL_COMMISSION) + HistoryDealGetDouble(tk, DEAL_FEE);
      pl += p;
      if(p > 0.0)      { w++; cons = 0; }
      else if(p < 0.0) { l++; cons++; }
   }
   gWins = w; gLosses = l; gConsecLoss = cons; gDayPL = pl;
}

//+------------------------------------------------------------------+
//| Sinais                                                           |
//+------------------------------------------------------------------+
bool GetSignals(int &dir, string &why)
{
   dir = 0; why = "";
   if(hMapo == INVALID_HANDLE || hUt == INVALID_HANDLE)
   { why = "handles invalidos"; return false; }
   if(BarsCalculated(hMapo) < 3 || BarsCalculated(hUt) < 3)
   { why = "indicadores calculando"; return false; }

   double buy[2], sell[2], per[2];
   if(CopyBuffer(hUt, 7, 1, 2, buy) < 2)   { why = "buffer 7"; return false; }
   if(CopyBuffer(hUt, 8, 1, 2, sell) < 2)  { why = "buffer 8"; return false; }
   if(CopyBuffer(hMapo, 1, 1, 2, per) < 2) { why = "buffer 1"; return false; }

   const bool arrowBuy  = (buy[1]  != EMPTY_VALUE && buy[1]  != 0.0);
   const bool arrowSell = (sell[1] != EMPTY_VALUE && sell[1] != 0.0);
   const double lvl = InpMapoNormalized ? 50.0 : ((double)(InpMapoMax + InpMapoMin + 1) / 2.0);
   const bool histoOk = (per[1] != EMPTY_VALUE);

   if(arrowBuy && (!InpRequireHisto || (histoOk && per[1] > lvl)))
   {
      if(!RadarXOk(1)) { why = "RadarX vetou COMPRA"; return true; }
      dir = 1;
      return true;
   }
   if(arrowSell && (!InpRequireHisto || (histoOk && per[1] <= lvl)))
   {
      if(!RadarXOk(-1)) { why = "RadarX vetou VENDA"; return true; }
      dir = -1;
      return true;
   }
   return true;
}

//+------------------------------------------------------------------+
//| TP / SL                                                          |
//+------------------------------------------------------------------+
double ReadAiMa()
{
   if(hAiMaCalc == INVALID_HANDLE) return 0.0;
   double b[1];
   if(CopyBuffer(hAiMaCalc, 0, 0, 1, b) < 1) return 0.0;
   return (b[0] > 0.0 && b[0] != EMPTY_VALUE) ? b[0] : 0.0;
}

double CalcTPPoints(const double vol)
{
   double pontos = 0.0;
   const double pv = PontoValor();
   if(gTpMode == TP_USD)
   {
      if(pv > 0.0 && vol > 0.0) pontos = gPanelTPValue / (pv * vol);
   }
   else if(gTpMode == TP_PCT)
   {
      const double alvoUSD = AccountInfoDouble(ACCOUNT_EQUITY) * (gPanelTPValue / 100.0);
      if(pv > 0.0 && vol > 0.0) pontos = alvoUSD / (pv * vol);
   }
   else
      pontos = gPanelTPValue;
   return (pontos < 0.0) ? 0.0 : pontos;
}

void CalcStops(const int dir, const double vol, const double entry, double &sl, double &tp)
{
   sl = 0.0; tp = 0.0;
   const double point = Pt();

   if(gSlMode == SL_ALMA && InpUseAlmaSL)
   {
      const double a = GetAlmaStop();
      if(a > 0.0)
      {
         if(dir > 0 && a < entry) sl = a - InpAlmaSlBufPts * point;
         if(dir < 0 && a > entry) sl = a + InpAlmaSlBufPts * point;
      }
   }
   if(gSlMode == SL_AIMA)
   {
      const double a = ReadAiMa();
      if(a > 0.0)
      {
         if(dir > 0 && a < entry) sl = a - InpAiMaBufPts * point;
         if(dir < 0 && a > entry) sl = a + InpAiMaBufPts * point;
      }
   }
   if(sl == 0.0 && gSlMode == SL_UT && InpUseUtTrailAsSL && hUt != INVALID_HANDLE)
   {
      double trail[2];
      if(CopyBuffer(hUt, 11, 0, 2, trail) >= 2 && trail[1] != EMPTY_VALUE)
      {
         const double t = trail[1];
         if(dir > 0 && t < entry) sl = t;
         if(dir < 0 && t > entry) sl = t;
      }
   }
   if(sl == 0.0 && gSlMode == SL_MANUAL && gPanelSLPoints > 0)
      sl = (dir > 0) ? entry - gPanelSLPoints * point : entry + gPanelSLPoints * point;
   if(sl == 0.0 && InpSLPoints > 0)
      sl = (dir > 0) ? entry - InpSLPoints * point : entry + InpSLPoints * point;

   const double tpPts = CalcTPPoints(vol);
   if(tpPts > 0.0)
      tp = (dir > 0) ? entry + tpPts * point : entry - tpPts * point;

   const double minD = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * point;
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
//| Ordens pendentes                                                 |
//+------------------------------------------------------------------+
bool ValidatePending(const int dir, const ENUM_ORDER_MODE mode, const double price, string &err)
{
   err = "";
   if(price <= 0.0) { err = "Informe o PRECO no painel para ordem pendente"; return false; }
   const double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   const double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   const double minD = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * Pt();

   if(mode == ORD_LIMIT)
   {
      if(dir > 0 && price > ask - minD) { err = "BUY LIMIT deve ficar ABAIXO do Ask"; return false; }
      if(dir < 0 && price < bid + minD) { err = "SELL LIMIT deve ficar ACIMA do Bid"; return false; }
   }
   else
   {
      if(dir > 0 && price < ask + minD) { err = "BUY STOP deve ficar ACIMA do Ask"; return false; }
      if(dir < 0 && price > bid - minD) { err = "SELL STOP deve ficar ABAIXO do Bid"; return false; }
   }
   return true;
}

bool EnviarStopLimit(const int dir, const double vol, const double price,
                     const double sl, const double tp, const string cmt)
{
   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   const double off = InpStopLimitOffPts * Pt();
   req.action       = TRADE_ACTION_PENDING;
   req.symbol       = _Symbol;
   req.volume       = vol;
   req.type         = (dir > 0) ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT;
   req.price        = price;                                   // preco de disparo (stop)
   req.stoplimit    = AlignPrice(dir > 0 ? price - off : price + off); // preco da ordem limit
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
//| Portao de entrada                                                |
//+------------------------------------------------------------------+
bool CanEnter(const bool manual, string &why)
{
   why = "";
   if(!TradingAllowed(why)) return false;
   if(InpMaxSpreadPoints > 0 && CurrentSpreadPoints() > InpMaxSpreadPoints)
   { why = "spread acima do limite"; return false; }
   if(gLimitHit && !gOverride)
   { why = "limite diario atingido (" + gLimitMsg + ") - use LIBERAR"; return false; }
   const double ml = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   if(InpMinMarginLevel > 0.0 && ml > 0.0 && ml < InpMinMarginLevel)
   { why = "nivel de margem baixo (" + DoubleToString(ml, 0) + "%)"; return false; }
   if(!manual)
   {
      if(!gAuto)   { why = "AUTO desligado"; return false; }
      if(gPaused)  { why = "pausado"; return false; }
      if(InpCooldownSec > 0 && (TimeCurrent() - gLastTrade) < InpCooldownSec)
      { why = "cooldown"; return false; }
   }
   return true;
}

//+------------------------------------------------------------------+
//| Entrada                                                          |
//+------------------------------------------------------------------+
bool ExecuteEntry(const int dir, const bool manual)
{
   string why;
   if(!CanEnter(manual, why)) { if(manual) Msg("Bloqueado: " + why); return false; }

   const ENUM_ORDER_MODE mode = manual ? gOrderMode : ORD_MARKET;  // AUTO sempre a mercado
   const double vol = NormalizeVolume(gPanelLote);
   if(vol <= 0.0) { Msg("Volume invalido"); return false; }

   double price = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                            : SymbolInfoDouble(_Symbol, SYMBOL_BID);

   if(mode == ORD_MARKET)
   {
      int curDir = 0; ulong curTicket = 0;
      if(CurrentPosition(curDir, curTicket))
      {
         if(curDir == dir) { Msg("Ja existe posicao no mesmo sentido #" + (string)curTicket); return false; }
         if(!InpCloseOnOpposite) { Msg("Posicao oposta aberta e InpCloseOnOpposite=false"); return false; }
         if(!trade.PositionClose(curTicket, (ulong)InpSlippage))
         { Msg("Falha ao fechar #" + (string)curTicket + ": " + trade.ResultRetcodeDescription()); return false; }
      }
   }
   else
   {
      price = AlignPrice(gPanelPrice);
      string perr;
      if(!ValidatePending(dir, mode, price, perr)) { Msg(perr); return false; }
   }

   double margin = 0.0;
   if(!OrderCalcMargin(dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, vol, price, margin))
   { Msg("OrderCalcMargin falhou. erro=" + (string)GetLastError()); return false; }
   if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
   { Msg("Margem insuficiente. necessario=" + DoubleToString(margin, 2)); return false; }

   double sl = 0.0, tp = 0.0;
   CalcStops(dir, vol, price, sl, tp);
   if(sl == 0.0) Print("AVISO: entrada sem Stop Loss.");

   const string cmt = manual ? "MAPO3_MAN" : "MAPO3_AUTO";
   bool ok = false;

   if(mode == ORD_MARKET)
      ok = (dir > 0) ? trade.Buy(vol, _Symbol, 0.0, sl, tp, cmt)
                     : trade.Sell(vol, _Symbol, 0.0, sl, tp, cmt);
   else if(mode == ORD_LIMIT)
      ok = (dir > 0) ? trade.BuyLimit(vol, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt)
                     : trade.SellLimit(vol, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   else if(mode == ORD_STOP)
      ok = (dir > 0) ? trade.BuyStop(vol, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt)
                     : trade.SellStop(vol, price, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   else
      ok = EnviarStopLimit(dir, vol, price, sl, tp, cmt);

   if(mode != ORD_STOP_LIMIT)
   {
      const uint rc = trade.ResultRetcode();
      ok = ok && (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_PLACED || rc == TRADE_RETCODE_DONE_PARTIAL);
      if(!ok) { Msg("Ordem recusada: " + trade.ResultRetcodeDescription()); return false; }
   }
   else if(!ok) { Msg("STOP LIMIT recusada"); return false; }

   gLastTrade = TimeCurrent();
   Msg(string(manual ? "MANUAL " : "AUTO ") + (dir > 0 ? "COMPRA " : "VENDA ") +
       DoubleToString(vol, 2) + " SL=" + DoubleToString(sl, Dg()) + " TP=" + DoubleToString(tp, Dg()));
   return true;
}

//+------------------------------------------------------------------+
//| Trailing + Breakeven                                             |
//+------------------------------------------------------------------+
void ManageTrailingBreakEven()
{
   const double point = Pt();
   const double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   const double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   const double minD = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * point;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      const ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      const long   type  = PositionGetInteger(POSITION_TYPE);
      const double open  = PositionGetDouble(POSITION_PRICE_OPEN);
      const double tp    = PositionGetDouble(POSITION_TP);
      const double oldSL = PositionGetDouble(POSITION_SL);
      double newSL = oldSL;

      if(type == POSITION_TYPE_BUY)
      {
         const double gain = (bid - open) / point;
         if(gUseBE && gain >= InpBETrigger)
         {
            const double be = AlignPrice(open + InpBEOffset * point);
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
         const double gain = (open - ask) / point;
         if(gUseBE && gain >= InpBETrigger)
         {
            const double be = AlignPrice(open - InpBEOffset * point);
            if((newSL == 0.0 || be < newSL - point * 0.5) && (be - ask) >= minD) newSL = be;
         }
         if(gUseTrailing && gain >= gPanelTrailStart)
         {
            double sl = AlignPrice(ask + gPanelTrailDist * point);
            if((sl - ask) < minD) sl = AlignPrice(ask + minD);
            if(newSL == 0.0 || sl < newSL - gPanelTrailStep * point) newSL = sl;
         }
      }

      if(gSlMode == SL_AIMA && InpAiMaSegue && gAiMaVal > 0.0)
      {
         if(type == POSITION_TYPE_BUY)
         {
            const double sa = AlignPrice(gAiMaVal - InpAiMaBufPts * point);
            if(sa < bid - minD && sa > newSL + point * 0.5) newSL = sa;
         }
         else
         {
            const double sa = AlignPrice(gAiMaVal + InpAiMaBufPts * point);
            if(sa > ask + minD && (newSL == 0.0 || sa < newSL - point * 0.5)) newSL = sa;
         }
      }

      if(newSL > 0.0 && MathAbs(newSL - oldSL) > point * 0.5)
      {
         if(!trade.PositionModify(t, newSL, tp))
            Print("SL nao modificado #", t, " / ", trade.ResultRetcodeDescription());
      }
   }
}

//+------------------------------------------------------------------+
//| Limites diarios / gestao de risco                                |
//+------------------------------------------------------------------+
void DailyGuard()
{
   const int key = DayKey(TimeCurrent());
   const double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(key != gDayKey)
   {
      gDayKey = key;
      gDayStartEquity = eq;
      gDayPeakEquity  = eq;
      gLimitHit = false;
      gOverride = false;
      gLimitMsg = "";
      UpdateStats();
   }
   if(eq > gDayPeakEquity) gDayPeakEquity = eq;
   if(eq > gPeakEquity)    gPeakEquity = eq;
   if(gLimitHit || gOverride || gDayStartEquity <= 0.0) return;

   const double change = (eq - gDayStartEquity) / gDayStartEquity * 100.0;
   const double ddDay  = (gDayPeakEquity > 0.0) ? (gDayPeakEquity - eq) / gDayPeakEquity * 100.0 : 0.0;

   string reason = "";
   if(InpDailyLossPct > 0.0 && change <= -InpDailyLossPct)            reason = "perda diaria " + DoubleToString(change, 2) + "%";
   else if(InpDailyProfitPct > 0.0 && change >= InpDailyProfitPct)    reason = "meta diaria " + DoubleToString(change, 2) + "%";
   else if(InpMaxDDPeakPct > 0.0 && ddDay >= InpMaxDDPeakPct)         reason = "DD do pico " + DoubleToString(ddDay, 2) + "%";
   else if(InpMaxConsecLoss > 0 && gConsecLoss >= InpMaxConsecLoss)   reason = IntegerToString(gConsecLoss) + " losses seguidos";

   if(reason != "")
   {
      gLimitHit = true;
      gLimitMsg = reason;
      Msg("LIMITE ATINGIDO: " + reason);
      if(InpCloseAtLimit) CloseAllEaPositions();
   }
}

//+------------------------------------------------------------------+
//| Indicadores no grafico (ChartIndicatorAdd)                       |
//+------------------------------------------------------------------+
bool ExisteIndicador(const string nome)
{
   if(nome == "")
      return false;
   const int wt = (int)ChartGetInteger(0, CHART_WINDOWS_TOTAL);
   for(int w = 0; w < wt; w++)
   {
      const int n = ChartIndicatorsTotal(0, w);
      for(int i = 0; i < n; i++)
         if(ChartIndicatorName(0, w, i) == nome)
            return true;
   }
   return false;
}

string LastIndName(const int win)
{
   const int n = ChartIndicatorsTotal(0, win);
   return (n > 0) ? ChartIndicatorName(0, win, n - 1) : "";
}

void AttachIndicators()
{
   if(!InpDesenharIndicadores) return;

   if(hUt != INVALID_HANDLE && !ExisteIndicador("UT Bot HMA ORB") && !ExisteIndicador("UT_HMA_ORB") && ChartIndicatorAdd(0, 0, hUt))
      gUtName = LastIndName(0);
   else
      Print("Nao foi possivel desenhar o UT Bot no grafico. erro=", GetLastError());

   const int win = (int)ChartGetInteger(0, CHART_WINDOWS_TOTAL);
   if(hMapo != INVALID_HANDLE && !ExisteIndicador("MAPO [LuxAlgo]") && !ExisteIndicador("MAPO_LuxAlgo") && ChartIndicatorAdd(0, win, hMapo))
   {
      gMapoWin  = win;
      gMapoName = LastIndName(win);
   }
   else
      Print("Nao foi possivel desenhar o MAPO no grafico. erro=", GetLastError());

   if(hRadar != INVALID_HANDLE && !ExisteIndicador(InpRadarNome) && ChartIndicatorAdd(0, 0, hRadar))
      gRadarName = LastIndName(0);
   else if(InpCarregarRadarX)
      Print("Nao foi possivel desenhar o RadarX no grafico. erro=", GetLastError());

   if(hAiMa != INVALID_HANDLE && !ExisteIndicador(InpAiMaNome) && ChartIndicatorAdd(0, 0, hAiMa))
      gAiMaName = LastIndName(0);
   else if(InpDesenharAiMa)
      Print("Nao foi possivel desenhar o AI_MA no grafico. erro=", GetLastError());
}

void DetachIndicators()
{
   if(gMapoName  != "") ChartIndicatorDelete(0, gMapoWin, gMapoName);
   if(gRadarName != "") ChartIndicatorDelete(0, 0, gRadarName);
   if(gAiMaName  != "") ChartIndicatorDelete(0, 0, gAiMaName);
   if(gUtName    != "") ChartIndicatorDelete(0, 0, gUtName);
   gUtName = ""; gMapoName = ""; gRadarName = ""; gAiMaName = "";
}

//+------------------------------------------------------------------+
//| Painel - criacao de objetos                                      |
//+------------------------------------------------------------------+
void MakeBG(const string name, const int x, const int y, const int w, const int h,
            const color bg, const color border)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, name, OBJPROP_COLOR, border);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void MakeLabel(const string name, const string text, const int x, const int y,
               const color clr, const int size)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, size);
   ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void MakeButton(const string name, const string text, const int x, const int y,
                const int w, const int h, const color bg)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_STATE, false);
}

void MakeEdit(const string name, const string text, const int x, const int y,
              const int w, const int h)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_EDIT, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, C'30,41,59');
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, clrSlateGray);
   ObjectSetInteger(0, name, OBJPROP_ALIGN, ALIGN_CENTER);
   ObjectSetInteger(0, name, OBJPROP_READONLY, false);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void SetActive(const string name, const bool on, const color offCol)
{
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, on ? clrLime : offCol);
   ObjectSetInteger(0, name, OBJPROP_COLOR, on ? clrBlack : clrWhite);
}

void BuildPanel()
{
   if(!InpShowPanel) return;

   const int x0 = InpPanelX, y0 = InpPanelY, W = 330, pad = 8;
   const int ix = x0 + pad, iw = W - 2 * pad;     // largura interna = 314
   const int h = 22, g = 4;
   const int H = 6 + 18 + 18 + 9 * (h + g) + 4 + 10 * 15 + 8;

   MakeBG(PFX + "BG", x0, y0, W, H, C'15,23,42', clrDodgerBlue);

   int cy = y0 + 6;
   MakeLabel(PFX + "TTL",   "MAPO + UT BOT + RADARX  V3", ix, cy, clrWhite, 10);  cy += 18;
   MakeLabel(PFX + "ASSET", "", ix, cy, clrAqua, 8);                               cy += 18;

   const int bw2 = (iw - 6) / 2;
   MakeButton(PFX + "BUY",  "COMPRAR", ix,           cy, bw2, h, clrForestGreen);
   MakeButton(PFX + "SELL", "VENDER",  ix + bw2 + 6, cy, bw2, h, clrFireBrick);   cy += h + g;
   MakeButton(PFX + "CLOSE", "FECHAR TUDO", ix,           cy, bw2, h, clrDimGray);
   MakeButton(PFX + "AUTO",  "AUTO OFF",    ix + bw2 + 6, cy, bw2, h, clrDarkSlateGray); cy += h + g;
   MakeButton(PFX + "PAUSE", "PAUSAR AUTO", ix,           cy, bw2, h, clrDarkSlateGray);
   MakeButton(PFX + "LIBERAR", "LIBERAR LIMITE", ix + bw2 + 6, cy, bw2, h, clrDarkOrange); cy += h + g;

   const int ow = 75;
   MakeButton(PFX + "ORD_MKT", "MERCADO", ix,                cy, ow, h, clrSteelBlue);
   MakeButton(PFX + "ORD_LIM", "LIMIT",   ix + (ow + 4),     cy, ow, h, clrSteelBlue);
   MakeButton(PFX + "ORD_STP", "STOP",    ix + 2 * (ow + 4), cy, ow, h, clrSteelBlue);
   MakeButton(PFX + "ORD_STL", "STOP LIM", ix + 3 * (ow + 4), cy, ow, h, clrSteelBlue); cy += h + g;

   MakeLabel(PFX + "LBL_PRICE", "Preco", ix, cy + 5, clrSilver, 8);
   MakeEdit (PFX + "EDT_PRICE", DoubleToString(gPanelPrice, Dg()), ix + 44, cy, 106, h);
   MakeLabel(PFX + "LBL_LOTE", "Lote", ix + 160, cy + 5, clrSilver, 8);
   MakeEdit (PFX + "EDT_LOTE", DoubleToString(gPanelLote, 2), ix + 196, cy, 118, h); cy += h + g;

   MakeButton(PFX + "TP_USD", "TP US$",  ix,       cy, 60, h, clrCadetBlue);
   MakeButton(PFX + "TP_PCT", "TP %",    ix + 64,  cy, 50, h, clrCadetBlue);
   MakeButton(PFX + "TP_PTS", "TP pts",  ix + 118, cy, 60, h, clrCadetBlue);
   MakeEdit  (PFX + "EDT_TP", DoubleToString(gPanelTPValue, 2), ix + 186, cy, 128, h); cy += h + g;

   MakeLabel(PFX + "LBL_SL", "SL", ix, cy + 5, clrSilver, 8);
   MakeButton(PFX + "SL_ALMA", "ALMA", ix + 16, cy, 48, h, clrCadetBlue);
   MakeButton(PFX + "SL_UT", "UT", ix + 68, cy, 36, h, clrCadetBlue);
   MakeButton(PFX + "SL_AIMA", "AI_MA", ix + 108, cy, 52, h, clrCadetBlue);
   MakeButton(PFX + "SL_MAN", "pts", ix + 164, cy, 40, h, clrCadetBlue);
   MakeEdit  (PFX + "EDT_SL", IntegerToString(gPanelSLPoints), ix + 210, cy, 104, h); cy += h + g;

   MakeButton(PFX + "TRL_ON", "TRAILING", ix, cy, 70, h, clrCadetBlue);
   MakeLabel (PFX + "LBL_TS",  "Ini",  ix + 76,  cy + 5, clrSilver, 8);
   MakeEdit  (PFX + "EDT_TS",  IntegerToString(gPanelTrailStart), ix + 96,  cy, 48, h);
   MakeLabel (PFX + "LBL_TD",  "Dist", ix + 150, cy + 5, clrSilver, 8);
   MakeEdit  (PFX + "EDT_TD",  IntegerToString(gPanelTrailDist),  ix + 180, cy, 48, h);
   MakeLabel (PFX + "LBL_TST", "Step", ix + 234, cy + 5, clrSilver, 8);
   MakeEdit  (PFX + "EDT_TST", IntegerToString(gPanelTrailStep),  ix + 264, cy, 50, h); cy += h + g;

   MakeButton(PFX + "TRL_RST", "RESET TRAIL", ix,       cy, 100, h, clrDarkOrange);
   MakeButton(PFX + "BE_ON",   "BREAKEVEN",   ix + 107, cy, 100, h, clrCadetBlue);
   MakeButton(PFX + "INFO",    "INFO (LOG)",  ix + 214, cy, 100, h, clrDimGray);     cy += h + g;

   MakeBG(PFX + "DIV", ix, cy + 1, iw, 1, clrSlateGray, clrSlateGray);
   cy += 4;
   gInfoY = cy;
   for(int i = 0; i < 10; i++)
      MakeLabel(PFX + "I" + IntegerToString(i), "", ix, gInfoY + i * 15, clrSilver, 8);

   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Painel - atualizacao                                             |
//+------------------------------------------------------------------+
void UpdatePanel(const bool force = false)
{
   if(!InpShowPanel) return;
   const ulong nowMs = GetTickCount64();
   if(!force && (nowMs - gLastPanelMs) < 500) return;
   gLastPanelMs = nowMs;

   const double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   const double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   const double flt = AccountInfoDouble(ACCOUNT_PROFIT);
   const double mUsed = AccountInfoDouble(ACCOUNT_MARGIN);
   const double mFree = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   const double mLvl  = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   const double ddBal  = (bal > 0.0) ? (bal - eq) / bal * 100.0 : 0.0;
   const double ddPeak = (gPeakEquity > 0.0) ? (gPeakEquity - eq) / gPeakEquity * 100.0 : 0.0;
   const double daily  = (gDayStartEquity > 0.0) ? (eq - gDayStartEquity) / gDayStartEquity * 100.0 : 0.0;
   const double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   const int trades = gWins + gLosses;
   const double wr = (trades > 0) ? (double)gWins / trades * 100.0 : 0.0;

   //--- posicao / pendentes
   string posTxt;
   int dir = 0; ulong ticket = 0;
   if(CurrentPosition(dir, ticket))
   {
      posTxt = string(dir > 0 ? "COMPRA" : "VENDA") + " #" + (string)ticket +
               " P/L " + DoubleToString(PositionGetDouble(POSITION_PROFIT), 2) +
               " SL " + DoubleToString(PositionGetDouble(POSITION_SL), Dg()) +
               " TP " + DoubleToString(PositionGetDouble(POSITION_TP), Dg());
   }
   else
   {
      const int pend = PendingCount();
      posTxt = (pend > 0) ? ("Sem posicao | " + IntegerToString(pend) + " ordem(ns) pendente(s)") : "Sem posicao";
   }

   //--- sinal
   int sdir = 0; string why = "";
   if(GetSignals(sdir, why))
      gSigTxt = (sdir > 0) ? "Sinal: COMPRA" : ((sdir < 0) ? "Sinal: VENDA" : ("Sinal: neutro" + (why != "" ? " (" + why + ")" : "")));
   else
      gSigTxt = "Sinal: " + why;

   const string mode = gLimitHit && !gOverride ? "LIMITE" : (gPaused ? "PAUSADO" : (gAuto ? "AUTO ON" : "AUTO OFF"));
   const string orderStr = (gOrderMode == ORD_MARKET) ? "MKT" : (gOrderMode == ORD_LIMIT) ? "LIMIT" :
                           (gOrderMode == ORD_STOP) ? "STOP" : "STOP LIM";
   const string slStr = (gSlMode == SL_ALMA) ? "ALMA" : (gSlMode == SL_UT) ? "UT" : (gSlMode == SL_AIMA) ? "AI_MA" : "pts";
   const string tpStr = (gTpMode == TP_USD) ? "US$" : (gTpMode == TP_PCT) ? "%" : "pts";
   const string cur = AccountInfoString(ACCOUNT_CURRENCY);

   ObjectSetString(0, PFX + "ASSET", OBJPROP_TEXT,
                   StringFormat("%s  %s  Bid %s  Spread %.0f pts", _Symbol, TFName(), DoubleToString(bid, Dg()), gSpreadPts));

   const color cLimit = (gLimitHit && !gOverride) ? clrTomato : (gAuto && !gPaused ? clrLime : clrGold);

   ObjectSetString(0, PFX + "I0", OBJPROP_TEXT,
                   StringFormat("Bal %.2f  Eq %.2f  Flut %+.2f %s", bal, eq, flt, cur));
   ObjectSetInteger(0, PFX + "I0", OBJPROP_COLOR, flt >= 0.0 ? clrWhite : clrTomato);

   ObjectSetString(0, PFX + "I1", OBJPROP_TEXT,
                   StringFormat("Margem usada %.2f  livre %.2f  nivel %s", mUsed, mFree,
                                mLvl > 0.0 ? DoubleToString(mLvl, 0) + "%" : "---"));
   ObjectSetInteger(0, PFX + "I1", OBJPROP_COLOR,
                    (InpMinMarginLevel > 0.0 && mLvl > 0.0 && mLvl < InpMinMarginLevel) ? clrTomato : clrSilver);

   ObjectSetString(0, PFX + "I2", OBJPROP_TEXT,
                   StringFormat("DD %.2f%%  pico %.2f%%  Dia %+.2f%%", ddBal, ddPeak, daily));
   ObjectSetInteger(0, PFX + "I2", OBJPROP_COLOR, daily >= 0.0 ? clrLime : clrTomato);

   ObjectSetString(0, PFX + "I3", OBJPROP_TEXT,
                   StringFormat("WIN %d  LOSS %d  Taxa %.0f%%  Seq.loss %d  Dia %+.2f", gWins, gLosses, wr, gConsecLoss, gDayPL));
   ObjectSetInteger(0, PFX + "I3", OBJPROP_COLOR, gDayPL >= 0.0 ? clrLime : clrTomato);

   ObjectSetString(0, PFX + "I4", OBJPROP_TEXT,
                   StringFormat("%s | Ordem %s | SL %s | TP %s", mode, orderStr, slStr, tpStr));
   ObjectSetInteger(0, PFX + "I4", OBJPROP_COLOR, cLimit);

   string lim = (gLimitHit ? ("LIMITE: " + gLimitMsg + (gOverride ? " (liberado)" : "")) : "Limites do dia OK");
   ObjectSetString(0, PFX + "I5", OBJPROP_TEXT, lim);
   ObjectSetInteger(0, PFX + "I5", OBJPROP_COLOR, (gLimitHit && !gOverride) ? clrTomato : clrSilver);

   ObjectSetString(0, PFX + "I6", OBJPROP_TEXT,
                   StringFormat("RadarX %s SINAL %.0f OK %.0f TF %.0f", gRadarOn ? "ON " : "OFF", gRadarSinal, gRadarAlvoOk, gRadarTfAlvo));
   ObjectSetInteger(0, PFX + "I6", OBJPROP_COLOR, gRadarOn ? clrDeepSkyBlue : clrTomato);

   const double alma = GetAlmaStop();
   ObjectSetString(0, PFX + "I7", OBJPROP_TEXT,
                   StringFormat("ALMA stop %s  canal %s", alma > 0.0 ? DoubleToString(alma, Dg()) : "---",
                                gRadarAlmaCanal > 0.0 ? DoubleToString(gRadarAlmaCanal, Dg()) : "---"));
   ObjectSetString(0, PFX + "I7", OBJPROP_TEXT,
                   StringFormat("ALMA %s  AI_MA %s", alma > 0.0 ? DoubleToString(alma, Dg()) : "---",
                                gAiMaVal > 0.0 ? DoubleToString(gAiMaVal, Dg()) : "---"));
   ObjectSetInteger(0, PFX + "I7", OBJPROP_COLOR, clrSilver);

   ObjectSetString(0, PFX + "I8", OBJPROP_TEXT, gSigTxt + " | " + posTxt);
   ObjectSetInteger(0, PFX + "I8", OBJPROP_COLOR, clrWhite);

   ObjectSetString(0, PFX + "I9", OBJPROP_TEXT, gMsg);
   ObjectSetInteger(0, PFX + "I9", OBJPROP_COLOR, clrKhaki);

   //--- botoes
   ObjectSetString(0, PFX + "AUTO", OBJPROP_TEXT, gAuto ? "AUTO ON" : "AUTO OFF");
   SetActive(PFX + "AUTO",  gAuto, clrDarkSlateGray);
   ObjectSetString(0, PFX + "PAUSE", OBJPROP_TEXT, gPaused ? "RETOMAR AUTO" : "PAUSAR AUTO");
   SetActive(PFX + "ORD_MKT", gOrderMode == ORD_MARKET,     clrSteelBlue);
   SetActive(PFX + "ORD_LIM", gOrderMode == ORD_LIMIT,      clrSteelBlue);
   SetActive(PFX + "ORD_STP", gOrderMode == ORD_STOP,       clrSteelBlue);
   SetActive(PFX + "ORD_STL", gOrderMode == ORD_STOP_LIMIT, clrSteelBlue);
   SetActive(PFX + "SL_ALMA", gSlMode == SL_ALMA,   clrCadetBlue);
   SetActive(PFX + "SL_UT",   gSlMode == SL_UT,     clrCadetBlue);
   SetActive(PFX + "SL_MAN",  gSlMode == SL_MANUAL, clrCadetBlue);
   SetActive(PFX + "SL_AIMA", gSlMode == SL_AIMA,   clrCadetBlue);
   SetActive(PFX + "TP_USD",  gTpMode == TP_USD,    clrCadetBlue);
   SetActive(PFX + "TP_PCT",  gTpMode == TP_PCT,    clrCadetBlue);
   SetActive(PFX + "TP_PTS",  gTpMode == TP_POINTS, clrCadetBlue);
   SetActive(PFX + "TRL_ON",  gUseTrailing,         clrCadetBlue);
   SetActive(PFX + "BE_ON",   gUseBE,               clrCadetBlue);

   ChartRedraw();
}

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpMapoMin < 1 || InpMapoMax < InpMapoMin || InpMapoSmooth < 1 ||
      InpUtAtrPeriod < 1 || InpUtKey <= 0.0 || InpVolume <= 0.0)
   {
      Print("Parametros invalidos.");
      return(INIT_PARAMETERS_INCORRECT);
   }

   hMapo = iCustom(_Symbol, _Period, NOME_MAPO,
                   InpMapoMin, InpMapoMax, InpMapoSmooth, InpMapoNormalized,
                   InpMapoSource, clrTeal, clrRed, clrDodgerBlue);
   if(hMapo == INVALID_HANDLE) { Print("Falha no handle MAPO_LuxAlgo. Compile o indicador."); return(INIT_FAILED); }

   hUt = iCustom(_Symbol, _Period, NOME_UT,
                 InpUtKey, InpUtAtrPeriod, InpUtHeikinAshi, InpUtHmaPeriod,
                 true, true, InpUtOrbSession, InpUtOrbMaxMinutes,
                 clrLime, clrRed, clrGreen, clrRed, clrGreen, clrRed);
   if(hUt == INVALID_HANDLE) { Print("Falha no handle UT_HMA_ORB. Compile o indicador."); return(INIT_FAILED); }

   const bool extras = (!MQLInfoInteger(MQL_TESTER) || InpTesterCarregaExtras);
   //--- RadarX V52 carregado ja posicionado no canto escolhido (parametros na ordem dos inputs dele)
   if(InpCarregarRadarX && extras)
   {
      hRadar = iCustom(_Symbol, _Period, NOME_RADAR,
                       14, 36, 50, 72, 144, 200,                         // EMAs
                       true, 14, 0.25, 0.85, 6,                          // ALMA
                       true, true, true, true, true, true, true, true,   // M1..H1
                       true, true, true, true, true, true, true,         // H2..MN1
                       InpRadarMinConf, InpRadarMinTFs,
                       true,                                             // modo didatico
                       InpRadarCanto, InpRadarX, InpRadarY,
                       C'15,23,42', clrDodgerBlue,
                       InpVolume, InpTpValueIni, (InpTpModeIni == TP_USD), 500,
                       true, 233,
                       InpRadarPrefix, true);
      if(hRadar == INVALID_HANDLE)
         Print("RadarX nao encontrado (", InpRadarNome, "). Compile-o ou ajuste o nome. O EA segue sem ele.");
   }

   gRadarRequired = InpUsarRadarX && (hRadar != INVALID_HANDLE || !MQLInfoInteger(MQL_TESTER));
   if(InpUsarRadarX && !gRadarRequired)
      Print("Testador: RadarX nao carregado -> confluencia do RadarX DESLIGADA neste teste.");

   hAiMaCalc = iMA(_Symbol, _Period, InpAiMaLen, 0, MODE_SMMA, PRICE_CLOSE);
   if(InpDesenharAiMa && extras)
   {
      hAiMa = iCustom(_Symbol, _Period, NOME_AIMA, InpAiMaTipo, InpAiMaLen, 0.85, 6);
      if(hAiMa == INVALID_HANDLE)
         Print("AI_MA nao encontrado (", InpAiMaNome, "). O SL AI_MA continua funcionando, so nao desenha a linha.");
   }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints((ulong)InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetMarginMode();
   trade.LogLevel(LOG_LEVEL_ERRORS);

   gAuto = InpAutoStart; gPaused = false; gLimitHit = false; gOverride = false; gLimitMsg = "";
   gLastBar = 0; gLastTrade = 0; gLastPanelMs = 0;
   gDayKey = DayKey(TimeCurrent());
   gDayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   gDayPeakEquity  = gDayStartEquity;
   gPeakEquity     = gDayStartEquity;

   gPanelLote       = InpVolume;
   gPanelTPValue    = InpTpValueIni;
   gPanelSLPoints   = InpSLPoints;
   gPanelTrailStart = InpTrailStart;
   gPanelTrailDist  = InpTrailDist;
   gPanelTrailStep  = InpTrailStep;
   gUseTrailing     = InpUseTrailing;
   gUseBE           = InpUseBreakEven;
   gSlMode          = InpSlModeIni;
   gTpMode          = InpTpModeIni;
   gOrderMode       = ORD_MARKET;

   UpdateStats();
   BuildPanel();
   AttachIndicators();
   UpdateRadarX();
   gAlmaNativaStop = LerAlmaAtual(14, 0.25, 6);
   UpdatePanel(true);
   EventSetTimer(1);

   Print("MAPO_UTBot_Robot V3.00 iniciado | ", _Symbol, " ", TFName(), " | AUTO=", gAuto ? "ON" : "OFF");
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| OnDeinit                                                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   DetachIndicators();
   if(hMapo  != INVALID_HANDLE) { IndicatorRelease(hMapo);  hMapo  = INVALID_HANDLE; }
   if(hUt    != INVALID_HANDLE) { IndicatorRelease(hUt);    hUt    = INVALID_HANDLE; }
   if(hRadar != INVALID_HANDLE) { IndicatorRelease(hRadar); hRadar = INVALID_HANDLE; }
   if(hAiMa     != INVALID_HANDLE) { IndicatorRelease(hAiMa);     hAiMa     = INVALID_HANDLE; }
   if(hAiMaCalc != INVALID_HANDLE) { IndicatorRelease(hAiMaCalc); hAiMaCalc = INVALID_HANDLE; }
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| OnTick / OnTimer                                                 |
//+------------------------------------------------------------------+
void OnTick()
{
   gSpreadPts = CurrentSpreadPoints();
   UpdateRadarX();
   gAlmaNativaStop = LerAlmaAtual(14, 0.25, 6);

   gAiMaVal = ReadAiMa();
   ManageTrailingBreakEven();
   DailyGuard();
   UpdatePanel();

   const datetime barTime = iTime(_Symbol, _Period, 0);
   if(barTime == gLastBar) return;

   int dir = 0; string why = "";
   if(!GetSignals(dir, why)) return;
   gLastBar = barTime;

   if(!gAuto || gPaused || dir == 0) return;
   if(InpOneTradePerBar && TimeCurrent() - gLastTrade < PeriodSeconds(_Period)) return;

   ExecuteEntry(dir, false);
}

void OnTimer()
{
   gSpreadPts = CurrentSpreadPoints();
   UpdateRadarX();
   gAlmaNativaStop = LerAlmaAtual(14, 0.25, 6);
   DailyGuard();
   gAiMaVal = ReadAiMa();
   if(GetTickCount64() - gLastStatsMs > 5000) UpdateStats();
   UpdatePanel(true);
}

void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD)
   {
      UpdateStats();
      DailyGuard();
   }
}

//+------------------------------------------------------------------+
//| Eventos do painel                                                |
//+------------------------------------------------------------------+
double ReadNum(const string obj)
{
   string s = ObjectGetString(0, obj, OBJPROP_TEXT);
   StringReplace(s, ",", ".");
   return StringToDouble(s);
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_OBJECT_CLICK)
   {
      if(StringFind(sparam, PFX) != 0) return;

      if(sparam == PFX + "BUY")          ExecuteEntry(1, true);
      else if(sparam == PFX + "SELL")    ExecuteEntry(-1, true);
      else if(sparam == PFX + "CLOSE")   { CloseAllEaPositions(); Msg("Fechou posicoes e ordens do EA"); }
      else if(sparam == PFX + "PAUSE")   gPaused = !gPaused;
      else if(sparam == PFX + "AUTO")    gAuto = !gAuto;
      else if(sparam == PFX + "LIBERAR")
      {
         if(gLimitHit) { gOverride = true; Msg("Limite diario liberado ate o fim do dia"); }
         else Msg("Nenhum limite atingido");
      }
      else if(sparam == PFX + "ORD_MKT") gOrderMode = ORD_MARKET;
      else if(sparam == PFX + "ORD_LIM" || sparam == PFX + "ORD_STP" || sparam == PFX + "ORD_STL")
      {
         gOrderMode = (sparam == PFX + "ORD_LIM") ? ORD_LIMIT : (sparam == PFX + "ORD_STP") ? ORD_STOP : ORD_STOP_LIMIT;
         if(gPanelPrice <= 0.0)
         {
            gPanelPrice = SymbolInfoDouble(_Symbol, SYMBOL_BID);
            ObjectSetString(0, PFX + "EDT_PRICE", OBJPROP_TEXT, DoubleToString(gPanelPrice, Dg()));
         }
      }
      else if(sparam == PFX + "SL_ALMA") gSlMode = SL_ALMA;
      else if(sparam == PFX + "SL_UT")   gSlMode = SL_UT;
      else if(sparam == PFX + "SL_MAN")  gSlMode = SL_MANUAL;
      else if(sparam == PFX + "SL_AIMA") gSlMode = SL_AIMA;
      else if(sparam == PFX + "TP_USD")  gTpMode = TP_USD;
      else if(sparam == PFX + "TP_PCT")  gTpMode = TP_PCT;
      else if(sparam == PFX + "TP_PTS")  gTpMode = TP_POINTS;
      else if(sparam == PFX + "TRL_ON")  gUseTrailing = !gUseTrailing;
      else if(sparam == PFX + "BE_ON")   gUseBE = !gUseBE;
      else if(sparam == PFX + "TRL_RST")
      {
         gPanelTrailStart = InpTrailStart;
         gPanelTrailDist  = InpTrailDist;
         gPanelTrailStep  = InpTrailStep;
         ObjectSetString(0, PFX + "EDT_TS",  OBJPROP_TEXT, IntegerToString(gPanelTrailStart));
         ObjectSetString(0, PFX + "EDT_TD",  OBJPROP_TEXT, IntegerToString(gPanelTrailDist));
         ObjectSetString(0, PFX + "EDT_TST", OBJPROP_TEXT, IntegerToString(gPanelTrailStep));
      }
      else if(sparam == PFX + "INFO")
      {
         Print("=== INFO MAPO_UTBot_Robot V3 ===");
         Print("RadarX on=", gRadarOn, " SINAL=", gRadarSinal, " ALVO_OK=", gRadarAlvoOk,
               " TF_ALVO=", gRadarTfAlvo, " PONTOS=", gRadarPontos);
         Print("ALMA stop radar=", gRadarAlmaStop, " canal=", gRadarAlmaCanal, " nativo=", gAlmaNativaStop);
         Print("Ordem=", EnumToString(gOrderMode), " SL=", EnumToString(gSlMode), " TP=", EnumToString(gTpMode),
               " Lote=", gPanelLote, " TPVal=", gPanelTPValue, " Preco=", gPanelPrice);
         Print("Dia: win=", gWins, " loss=", gLosses, " seq.loss=", gConsecLoss, " P/L=", gDayPL);
      }

      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      UpdatePanel(true);
   }
   else if(id == CHARTEVENT_OBJECT_ENDEDIT)
   {
      if(StringFind(sparam, PFX) != 0) return;

      if(sparam == PFX + "EDT_PRICE")      gPanelPrice = ReadNum(sparam);
      else if(sparam == PFX + "EDT_LOTE")
      {
         const double v = NormalizeVolume(ReadNum(sparam));
         if(v > 0.0) gPanelLote = v;
         ObjectSetString(0, sparam, OBJPROP_TEXT, DoubleToString(gPanelLote, 2));
      }
      else if(sparam == PFX + "EDT_TP")    gPanelTPValue    = MathMax(0.0, ReadNum(sparam));
      else if(sparam == PFX + "EDT_SL")    gPanelSLPoints   = (int)MathMax(0.0, ReadNum(sparam));
      else if(sparam == PFX + "EDT_TS")    gPanelTrailStart = (int)MathMax(0.0, ReadNum(sparam));
      else if(sparam == PFX + "EDT_TD")    gPanelTrailDist  = (int)MathMax(0.0, ReadNum(sparam));
      else if(sparam == PFX + "EDT_TST")   gPanelTrailStep  = (int)MathMax(0.0, ReadNum(sparam));

      UpdatePanel(true);
   }
}
//+------------------------------------------------------------------+