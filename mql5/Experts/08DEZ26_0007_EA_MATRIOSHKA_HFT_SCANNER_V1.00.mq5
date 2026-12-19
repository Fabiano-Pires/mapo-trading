//+------------------------------------------------------------------+
//|                               EA_Matrioshka_HFT_Scanner_V1.4.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                   EA_Matrioshka_HFT_Scanner.mq5 |
//|                                    Copyright 2026, Fabiano Pires |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Fabiano Pires"
#property link      "https://www.mql5.com"
#property version   "1.40"

#include <Trade\Trade.mqh>
#include <Impulso10s.mqh>
CTrade trade;

#define IMP10_SEC 10

//+------------------------------------------------------------------+
//| Parâmetros de Entrada                                            |
//+------------------------------------------------------------------+
input group "=== 1. SCANNER MULTI-ATIVOS ===";
input string InpScannerSymbols    = "VOL_75,VOL_100,XAUUSD,BTCUSD,EURUSD"; // Lista de Ativos (separados por virgula)
input bool   InpAutoTradeScanner  = true;         // Operar automaticamente os sinais do Scanner?
input int    InpMaxConcurrentPos  = 1;            // Maximo de posicoes abertas simultaneas
input int    InpMaxSpreadPoints   = 100;          // Spread maximo permitido (pontos, 0 = sem filtro)

input group "=== 2. MOTOR FRACTAL (M5 + M1 + 10S) & UT BOT ===";
input ENUM_TIMEFRAMES InpMacroTF  = PERIOD_M5;    // Camada Macro (Bussola)
input ENUM_TIMEFRAMES InpMicroTF  = PERIOD_M1;    // Camada Operacional (Gatilho)
input bool   InpReplicateBacktest = true;         // MODO BACKTEST: desliga a camada de 10s (real = testador)
input bool   InpUse10SecImpulse   = true;         // Exigir confirmacao dos ultimos 10 segundos (Ticks)?
input int    InpMinTicks10s       = 5;            // Minimo de ticks em 10s para o impulso valer (0 = desliga)
input bool   InpFailOpenNoTicks   = true;         // Sem historico de ticks: nao bloquear a entrada
input int    InpUT_ATRPeriod      = 10;           // UT Bot: Periodo ATR
input double InpUT_ATRMultiplier  = 1.5;          // UT Bot: Multiplicador ATR
input bool   InpUT_HeikinAshi     = true;         // UT Bot: Usar Heikin Ashi

input group "=== 3. FILTRO SUPORTE/RESISTENCIA & STOP AI_MA ===";
input bool   InpUseSRFilter       = true;         // Evitar compra perto de Resistencia / venda perto de Suporte?
input int    InpSR_Lookback       = 40;           // Velas para mapear Suporte/Resistencia
input int    InpAI_MAPeriod       = 12;           // Periodo AI_MA (SMMA) para Stop Loss
input double InpAI_MAGapATR       = 0.25;         // Folga extra do Stop alem da AI_MA (em x ATR)
input double InpMaxStopATR        = 4.00;         // Rejeita entrada se o stop passar disso (x ATR M1, 0 = off)

input group "=== 4. META FINANCEIRA ($5) & TRAILING FRACTAL ===";
input double InpDefaultLot        = 0.01;         // Lote Padrao
input double InpTargetProfitUSD   = 5.00;         // Meta de Lucro por Operacao ($)
input bool   InpUseAutoFractalTS  = true;         // Calcular Trailing (1x) e Step (3x) pela media fractal?
input double InpFractalBaseMult   = 0.40;         // Base do movimento fractal (em x ATR M1)
input int    InpManualTrailPts    = 150;          // Trailing manual se AutoFractalTS = false (pontos)
input int    InpManualStepPts     = 450;          // Step manual (3x) se AutoFractalTS = false (pontos)

input group "=== 5. PAINEL, DIAGNOSTICO E ORDENS MANUAIS ===";
input int    InpPendingDistPts    = 200;          // Distancia Ordem Pendente Manual (pontos)
input int    InpStopLimitOffPts   = 50;           // Offset Stop-Limit Manual (pontos)
input double InpDailyLossLimitUSD = 25.00;        // Trava de Perda Maxima no Dia ($, 0 = off)
input int    InpDiagSeconds       = 30;           // Intervalo do log DIAG/PLANO (segundos, 0 = desliga)
input ulong  InpMagicNumber       = 202610;       // Numero Magico

//--- Estruturas
struct SymbolScanData
{
   string   symbol;
   bool     valid;
   int      macroDir;
   int      utDir;
   bool     utFlip;
   int      sec10Dir;
   int      sec10Ticks;
   bool     sec10Valid;
   bool     srClearBuy;
   bool     srClearSell;
   double   aiMaStop;
   double   atrM1;
   datetime lastEntryBar;
   string   statusText;
};

SymbolScanData g_scanList[];
string   g_dayKey = "";
double   g_dayStartBalance = 0.0;

bool     g_autoEnabled   = true;
double   g_panelLot      = 0.01;
double   g_panelTarget   = 5.00;
int      g_panelTrailPts = 150;
int      g_panelStepPts  = 450;
int      g_panelPendDist = 200;

uint     g_lastDiag = 0;
string   PFX = "MTR_HFT_";

//+------------------------------------------------------------------+
int OnInit()
{
   if(InpMaxConcurrentPos < 1)  return(INIT_PARAMETERS_INCORRECT);
   if(InpDefaultLot <= 0.0)     return(INIT_PARAMETERS_INCORRECT);
   if(InpAI_MAPeriod < 2)       return(INIT_PARAMETERS_INCORRECT);
   if(InpUT_ATRPeriod < 2)      return(INIT_PARAMETERS_INCORRECT);
   if(InpMacroTF == InpMicroTF) return(INIT_PARAMETERS_INCORRECT);

   g_autoEnabled   = InpAutoTradeScanner;
   g_panelLot      = InpDefaultLot;
   g_panelTarget   = InpTargetProfitUSD;
   g_panelTrailPts = InpManualTrailPts;
   g_panelStepPts  = InpManualStepPts;
   g_panelPendDist = InpPendingDistPts;

   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(50);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.LogLevel(LOG_LEVEL_ERRORS);

   InicializarListaScanner();
   CriarPainel();

   PrintFormat("INIT OK | HFT Scanner v1.40 | macro=%s micro=%s | meta=%.2f %s | lote=%.2f | ativos=%d | MODO BACKTEST=%s | 10s=%s (min %d ticks) | SR=%s lb=%d | stop=AI_MA(%d)+%.2f ATR (max %.2f ATR) | diag=%ds | magic=%I64u",
               EnumToString(InpMacroTF), EnumToString(InpMicroTF),
               g_panelTarget, AccountInfoString(ACCOUNT_CURRENCY), g_panelLot,
               ArraySize(g_scanList),
               InpReplicateBacktest ? "SIM (sem camada de 10s)" : "nao",
               InpUse10SecImpulse ? "on" : "off", InpMinTicks10s,
               InpUseSRFilter ? "on" : "off", InpSR_Lookback,
               InpAI_MAPeriod, InpAI_MAGapATR, InpMaxStopATR,
               InpDiagSeconds, InpMagicNumber);

   for(int i = 0; i < ArraySize(g_scanList); i++)
      LogSymbolProps(g_scanList[i].symbol);

   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      Print("ATENCAO: 'Algo Trading' esta DESLIGADO no terminal. O robo NAO vai operar.");
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      Print("ATENCAO: 'Permitir negociacao algoritmica' esta desmarcado nas propriedades do EA.");
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))
      Print("ATENCAO: a CONTA nao permite negociacao automatizada.");

   if(!EventSetMillisecondTimer(500))
   {
      Print("ERRO: nao foi possivel criar o timer de 500ms.");
      return(INIT_FAILED);
   }
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, PFX);
}

//+------------------------------------------------------------------+
void OnTimer()
{
   CheckDailyReset();

   GerenciarPosicoesAbertas();

   if(InpDailyLossLimitUSD > 0.0 && g_dayStartBalance > 0.0)
   {
      double dayPL = AccountInfoDouble(ACCOUNT_EQUITY) - g_dayStartBalance;
      if(dayPL <= -InpDailyLossLimitUSD)
      {
         AtualizarPainel("TRAVA DIARIA ATINGIDA ($" + DoubleToString(dayPL, 2) + ")");
         LogDiag();
         return;
      }
   }

   ExecutarScannerMultiAtivos();

   if(g_autoEnabled && ContarPosicoesTotais() < InpMaxConcurrentPos)
      AvaliarEntradasScanner();

   if(g_autoEnabled)
      AtualizarPainel(InpReplicateBacktest ? "SCANNER ATIVO [MODO BACKTEST]" : "SCANNER HFT ATIVO");
   else
      AtualizarPainel("MODO MANUAL (AUTO OFF)");

   LogDiag();
}

void OnTick()
{
   GerenciarPosicoesAbertas();
}

//+------------------------------------------------------------------+
void LogSymbolProps(const string sym)
{
   double point  = SymbolInfoDouble(sym, SYMBOL_POINT);
   int    digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   long   spread = SymbolInfoInteger(sym, SYMBOL_SPREAD);
   long   stops  = SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL);
   double ts     = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   double tv     = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
   double vmin   = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
   double vstep  = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
   double vmax   = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
   long   mode   = SymbolInfoInteger(sym, SYMBOL_TRADE_MODE);
   int    dg     = (digits > 1) ? digits : 5;

   PrintFormat("PROPS %s | digits=%d point=%s spread=%d stopsLvl=%d | tickSize=%s tickValue=%.5f | vol min=%s step=%s max=%s | tradeMode=%d",
               sym, digits, DoubleToString(point, dg), (int)spread, (int)stops,
               DoubleToString(ts, dg), tv,
               DoubleToString(vmin, 2), DoubleToString(vstep, 2), DoubleToString(vmax, 2),
               (int)mode);
}

//+------------------------------------------------------------------+
void InicializarListaScanner()
{
   string raw[];
   int count = StringSplit(InpScannerSymbols, ',', raw);
   ArrayResize(g_scanList, 0);

   for(int i = 0; i < count; i++)
   {
      string sym = raw[i];
      StringTrimLeft(sym);
      StringTrimRight(sym);
      if(sym == "") continue;

      if(SymbolSelect(sym, true))
      {
         int idx = ArraySize(g_scanList);
         ArrayResize(g_scanList, idx + 1);
         g_scanList[idx].symbol       = sym;
         g_scanList[idx].valid        = true;
         g_scanList[idx].macroDir     = 0;
         g_scanList[idx].utDir        = 0;
         g_scanList[idx].utFlip       = false;
         g_scanList[idx].sec10Dir     = 0;
         g_scanList[idx].sec10Ticks   = 0;
         g_scanList[idx].sec10Valid   = false;
         g_scanList[idx].srClearBuy   = true;
         g_scanList[idx].srClearSell  = true;
         g_scanList[idx].aiMaStop     = 0.0;
         g_scanList[idx].atrM1        = 0.0;
         g_scanList[idx].lastEntryBar = 0;
         g_scanList[idx].statusText   = "Aguardando dados...";
      }
      else
         Print("Ativo nao encontrado na corretora: ", sym);
   }

   bool foundCurrent = false;
   for(int i = 0; i < ArraySize(g_scanList); i++)
      if(g_scanList[i].symbol == _Symbol) foundCurrent = true;

   if(!foundCurrent)
   {
      int idx = ArraySize(g_scanList);
      ArrayResize(g_scanList, idx + 1);
      g_scanList[idx].symbol       = _Symbol;
      g_scanList[idx].valid        = true;
      g_scanList[idx].macroDir     = 0;
      g_scanList[idx].utDir        = 0;
      g_scanList[idx].utFlip       = false;
      g_scanList[idx].sec10Dir     = 0;
      g_scanList[idx].sec10Ticks   = 0;
      g_scanList[idx].sec10Valid   = false;
      g_scanList[idx].srClearBuy   = true;
      g_scanList[idx].srClearSell  = true;
      g_scanList[idx].aiMaStop     = 0.0;
      g_scanList[idx].atrM1        = 0.0;
      g_scanList[idx].lastEntryBar = 0;
      g_scanList[idx].statusText   = "Aguardando dados...";
   }
}

//+------------------------------------------------------------------+
void LerImpulso10s(int idx)
{
   Impulso10sData imp;
   if(Imp10_Read(g_scanList[idx].symbol, IMP10_SEC, imp))
   {
      g_scanList[idx].sec10Dir   = imp.dir;
      g_scanList[idx].sec10Ticks = imp.ticks;
      g_scanList[idx].sec10Valid = true;
   }
   else
   {
      g_scanList[idx].sec10Dir   = 0;
      g_scanList[idx].sec10Ticks = 0;
      g_scanList[idx].sec10Valid = false;
   }
}

//+------------------------------------------------------------------+
bool UsaCamada10s()
{
   return(InpUse10SecImpulse && !InpReplicateBacktest);
}

//+------------------------------------------------------------------+
void ExecutarScannerMultiAtivos()
{
   for(int i = 0; i < ArraySize(g_scanList); i++)
   {
      string sym = g_scanList[i].symbol;

      double mOpen  = iOpen(sym, InpMacroTF, 1);
      double mClose = iClose(sym, InpMacroTF, 1);
      if(mOpen <= 0.0 || mClose <= 0.0)
      {
         g_scanList[i].macroDir     = 0;
         g_scanList[i].utDir        = 0;
         g_scanList[i].sec10Dir     = 0;
         g_scanList[i].sec10Ticks   = 0;
         g_scanList[i].sec10Valid   = false;
         g_scanList[i].aiMaStop     = 0.0;
         g_scanList[i].atrM1        = 0.0;
         g_scanList[i].statusText   = "Sem historico " + EnumToString(InpMacroTF);
         continue;
      }
      g_scanList[i].macroDir = (mClose >= mOpen) ? 1 : -1;

      int    utCurr = 0, utPrev = 0;
      double atrVal = 0.0;
      if(!CalcularUTBotSimbolo(sym, InpMicroTF, utCurr, utPrev, atrVal))
      {
         g_scanList[i].utDir        = 0;
         g_scanList[i].utFlip       = false;
         g_scanList[i].sec10Dir     = 0;
         g_scanList[i].sec10Ticks   = 0;
         g_scanList[i].sec10Valid   = false;
         g_scanList[i].aiMaStop     = 0.0;
         g_scanList[i].atrM1        = 0.0;
         g_scanList[i].statusText   = "Carregando historico...";
         continue;
      }
      g_scanList[i].utDir  = utCurr;
      g_scanList[i].utFlip = (utCurr != utPrev);
      g_scanList[i].atrM1  = atrVal;

      LerImpulso10s(i);

      g_scanList[i].aiMaStop = CalcularSMMA(sym, InpMicroTF, InpAI_MAPeriod, 1);

      VerificarZonasSR(sym, atrVal, g_scanList[i].srClearBuy, g_scanList[i].srClearSell);

      string sMacro = (g_scanList[i].macroDir == 1) ? "M5:ALTA" : (g_scanList[i].macroDir == -1 ? "M5:BAIXA" : "M5:==");
      string sUT    = (g_scanList[i].utDir == 1)    ? "UT:COMPRA" : (g_scanList[i].utDir == -1 ? "UT:VENDA" : "UT:==");
      string s10;
      if(!UsaCamada10s())
         s10 = "10s:off";
      else if(!g_scanList[i].sec10Valid)
         s10 = "10s:sem ticks";
      else
      {
         s10 = (g_scanList[i].sec10Dir == 1) ? "10s:+" : (g_scanList[i].sec10Dir == -1 ? "10s:-" : "10s:=");
         s10 += "(" + IntegerToString(g_scanList[i].sec10Ticks) + "t";
         if(InpMinTicks10s > 0 && g_scanList[i].sec10Ticks < InpMinTicks10s) s10 += "!ruido";
         s10 += ")";
      }

      bool ok10buy  = (!UsaCamada10s() || !g_scanList[i].sec10Valid || g_scanList[i].sec10Dir == 1);
      bool ok10sell = (!UsaCamada10s() || !g_scanList[i].sec10Valid || g_scanList[i].sec10Dir == -1);

      bool buyTrig  = (g_scanList[i].macroDir == 1  && g_scanList[i].utDir == 1  && ok10buy  &&
                       (!InpUseSRFilter || g_scanList[i].srClearBuy));
      bool sellTrig = (g_scanList[i].macroDir == -1 && g_scanList[i].utDir == -1 && ok10sell &&
                       (!InpUseSRFilter || g_scanList[i].srClearSell));

      if(buyTrig)
         g_scanList[i].statusText = ">>> GATILHO COMPRA (" + sMacro + " | " + sUT + " | " + s10 + ")";
      else if(sellTrig)
         g_scanList[i].statusText = ">>> GATILHO VENDA (" + sMacro + " | " + sUT + " | " + s10 + ")";
      else
         g_scanList[i].statusText = sMacro + " | " + sUT + " | " + s10;
   }
}

//+------------------------------------------------------------------+
//| Calcula o plano completo de uma entrada (preco, SL, TP, lote)     |
//+------------------------------------------------------------------+
bool CalcularPlano(int i, const int dir,
                   double &price, double &slPrice, double &tpPrice,
                   double &lot, double &slDist, double &riskMoney)
{
   string sym    = g_scanList[i].symbol;
   double atr    = g_scanList[i].atrM1;
   double maStop = g_scanList[i].aiMaStop;
   if(atr <= 0.0 || maStop <= 0.0) return(false);

   double ask   = SymbolInfoDouble(sym, SYMBOL_ASK);
   double bid   = SymbolInfoDouble(sym, SYMBOL_BID);
   double point = SymbolInfoDouble(sym, SYMBOL_POINT);
   if(ask <= 0.0 || bid <= 0.0 || point <= 0.0) return(false);

   price = (dir > 0) ? ask : bid;

   double minDist = MinStopPriceDist(sym) + atr * 0.2;
   slPrice = (dir > 0) ? maStop - atr * InpAI_MAGapATR
                       : maStop + atr * InpAI_MAGapATR;
   slDist  = MathAbs(price - slPrice);
   if(slDist < minDist)
   {
      slDist  = minDist;
      slPrice = (dir > 0) ? price - slDist : price + slDist;
   }

   lot = NormalizeVolume(sym, g_panelLot);

   double tpDist = CalcularDistanciaParaMetaUSD(sym, lot, g_panelTarget) * 1.5;
   if(tpDist < minDist) tpDist = minDist * 1.5;
   tpPrice = (dir > 0) ? price + tpDist : price - tpDist;

   slPrice = NormalizePriceTo(sym, slPrice);
   tpPrice = NormalizePriceTo(sym, tpPrice);

   double ts = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   double tv = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
   riskMoney = (ts > 0.0) ? (slDist / ts) * tv * lot : 0.0;

   return(true);
}

//+------------------------------------------------------------------+
bool AbrirOrdem(int i, const int dir, const string origem)
{
   string sym = g_scanList[i].symbol;

   double price, slPrice, tpPrice, lot, slDist, riskMoney;
   if(!CalcularPlano(i, dir, price, slPrice, tpPrice, lot, slDist, riskMoney))
   {
      PrintFormat("BLOQUEADO %s: plano nao calculavel (historico/ATR/volume)", sym);
      return(false);
   }

   double point  = SymbolInfoDouble(sym, SYMBOL_POINT);
   int    digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   double atr    = g_scanList[i].atrM1;

   if(InpMaxStopATR > 0.0 && slDist > atr * InpMaxStopATR)
   {
      PrintFormat("BLOQUEADO %s: stop %.1f pts = %.2f ATR (max %.2f ATR)",
                  sym, slDist / point, slDist / atr, InpMaxStopATR);
      return(false);
   }

   double marginNeeded = 0.0;
   if(OrderCalcMargin(dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, sym, lot, price, marginNeeded))
   {
      if(marginNeeded > AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.90)
      {
         PrintFormat("BLOQUEADO %s: margem %.2f > 90%% da livre %.2f",
                     sym, marginNeeded, AccountInfoDouble(ACCOUNT_MARGIN_FREE));
         return(false);
      }
   }

   trade.SetTypeFillingBySymbol(sym);
   bool ok = (dir > 0)
             ? trade.Buy(lot, sym, 0.0, slPrice, tpPrice, "Matrioshka HFT BUY")
             : trade.Sell(lot, sym, 0.0, slPrice, tpPrice, "Matrioshka HFT SELL");

   if(ok)
   {
      g_scanList[i].lastEntryBar = iTime(sym, InpMicroTF, 0);
      PrintFormat("%s %s %s | entrada %s | SL %s (%.1f pts) | TP %s | lote %s | risco %.2f %s | 10s %d ticks (dir %d) | pos %d/%d",
                  origem, dir > 0 ? "COMPRA" : "VENDA", sym,
                  DoubleToString(price, digits),
                  DoubleToString(slPrice, digits), slDist / point,
                  DoubleToString(tpPrice, digits),
                  DoubleToString(lot, 2), riskMoney,
                  AccountInfoString(ACCOUNT_CURRENCY),
                  g_scanList[i].sec10Ticks, g_scanList[i].sec10Dir,
                  ContarPosicoesTotais(), InpMaxConcurrentPos);
   }
   else
   {
      PrintFormat("FALHA %s %s: retcode=%d (%s)",
                  dir > 0 ? "BUY" : "SELL", sym,
                  trade.ResultRetcode(), trade.ResultRetcodeDescription());
   }
   return(ok);
}

//+------------------------------------------------------------------+
void AvaliarEntradasScanner()
{
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))           return;
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))   return;

   for(int i = 0; i < ArraySize(g_scanList); i++)
   {
      if(ContarPosicoesTotais() >= InpMaxConcurrentPos) break;

      string sym = g_scanList[i].symbol;
      if(!g_scanList[i].valid) continue;
      if(ContarPosicoesSimbolo(sym) > 0) continue;

      datetime barNow = iTime(sym, InpMicroTF, 0);
      if(barNow == 0) continue;
      if(g_scanList[i].lastEntryBar == barNow) continue;

      if((long)SymbolInfoInteger(sym, SYMBOL_TRADE_MODE) == (long)SYMBOL_TRADE_MODE_DISABLED) continue;

      long spread = SymbolInfoInteger(sym, SYMBOL_SPREAD);
      if(InpMaxSpreadPoints > 0 && spread > InpMaxSpreadPoints) continue;

      if(g_scanList[i].atrM1 <= 0.0 || g_scanList[i].aiMaStop <= 0.0) continue;

      bool buyAlign  = (g_scanList[i].macroDir == 1  && g_scanList[i].utDir == 1);
      bool sellAlign = (g_scanList[i].macroDir == -1 && g_scanList[i].utDir == -1);

      if(UsaCamada10s())
      {
         if(!g_scanList[i].sec10Valid)
         {
            if(!InpFailOpenNoTicks) { buyAlign = false; sellAlign = false; }
         }
         else
         {
            bool quality = (g_scanList[i].sec10Dir != 0);
            if(InpMinTicks10s > 0 && g_scanList[i].sec10Ticks < InpMinTicks10s) quality = false;
            buyAlign  = buyAlign  && quality && (g_scanList[i].sec10Dir == 1);
            sellAlign = sellAlign && quality && (g_scanList[i].sec10Dir == -1);
         }
      }
      if(InpUseSRFilter)
      {
         buyAlign  = buyAlign  && g_scanList[i].srClearBuy;
         sellAlign = sellAlign && g_scanList[i].srClearSell;
      }
      if(!buyAlign && !sellAlign) continue;

      AbrirOrdem(i, buyAlign ? 1 : -1, "SCANNER");
   }
}

//+------------------------------------------------------------------+
//| Botao do painel: acha o melhor setup alinhado e executa           |
//+------------------------------------------------------------------+
void ExecutarMelhorSetup()
{
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED))
   {
      Print("Execucao manual bloqueada: negociacao desabilitada no terminal/EA.");
      return;
   }
   if(ContarPosicoesTotais() >= InpMaxConcurrentPos)
   {
      Print("Execucao manual bloqueada: limite de posicoes atingido.");
      return;
   }

   for(int i = 0; i < ArraySize(g_scanList); i++)
   {
      string sym = g_scanList[i].symbol;
      if(ContarPosicoesSimbolo(sym) > 0) continue;

      bool buy  = (g_scanList[i].macroDir == 1  && g_scanList[i].utDir == 1);
      bool sell = (g_scanList[i].macroDir == -1 && g_scanList[i].utDir == -1);
      if(!buy && !sell) continue;

      if(InpUseSRFilter)
      {
         if(buy  && !g_scanList[i].srClearBuy)  continue;
         if(sell && !g_scanList[i].srClearSell) continue;
      }

      PrintFormat("EXECUTANDO PLANO em %s (%s)", sym, buy ? "COMPRA" : "VENDA");
      AbrirOrdem(i, buy ? 1 : -1, "PLANO");
      return;
   }

   Print("Nenhum ativo com M5 e UT alinhados neste momento. Nada a executar.");
}

//+------------------------------------------------------------------+
double DiagStopATR(int i)
{
   double atr = g_scanList[i].atrM1;
   double ma  = g_scanList[i].aiMaStop;
   if(atr <= 0.0 || ma <= 0.0) return(-1.0);

   double price = SymbolInfoDouble(g_scanList[i].symbol, SYMBOL_BID);
   if(price <= 0.0) return(-1.0);

   int dir = (g_scanList[i].utDir != 0) ? g_scanList[i].utDir : 1;
   double sl = (dir > 0) ? ma - atr * InpAI_MAGapATR : ma + atr * InpAI_MAGapATR;
   return(MathAbs(price - sl) / atr);
}

string DiagVerdict(int i)
{
   string sym = g_scanList[i].symbol;
   if(!g_scanList[i].valid) return "sem dados";
   if(g_scanList[i].macroDir == 0 || g_scanList[i].atrM1 <= 0.0 || g_scanList[i].aiMaStop <= 0.0)
      return "sem historico";

   if((long)SymbolInfoInteger(sym, SYMBOL_TRADE_MODE) == (long)SYMBOL_TRADE_MODE_DISABLED)
      return "simbolo desabilitado";

   long spread = SymbolInfoInteger(sym, SYMBOL_SPREAD);
   if(InpMaxSpreadPoints > 0 && spread > InpMaxSpreadPoints)
      return StringFormat("spread %d > max %d", (int)spread, InpMaxSpreadPoints);

   if(ContarPosicoesSimbolo(sym) > 0) return "ja tem posicao neste ativo";
   if(ContarPosicoesTotais() >= InpMaxConcurrentPos) return "limite de posicoes";

   bool buy  = (g_scanList[i].macroDir == 1  && g_scanList[i].utDir == 1);
   bool sell = (g_scanList[i].macroDir == -1 && g_scanList[i].utDir == -1);
   if(!buy && !sell) return "M5 e UT nao alinhados";

   if(UsaCamada10s())
   {
      if(!g_scanList[i].sec10Valid)
      {
         if(!InpFailOpenNoTicks) return "sem ticks 10s (bloqueando)";
      }
      else
      {
         if(g_scanList[i].sec10Dir == 0) return "10s neutro";
         if(InpMinTicks10s > 0 && g_scanList[i].sec10Ticks < InpMinTicks10s)
            return StringFormat("10s ruido (%d < %d ticks)", g_scanList[i].sec10Ticks, InpMinTicks10s);
         if(buy  && g_scanList[i].sec10Dir != 1)  return "10s contra a compra";
         if(sell && g_scanList[i].sec10Dir != -1) return "10s contra a venda";
      }
   }

   if(InpUseSRFilter)
   {
      if(buy  && !g_scanList[i].srClearBuy)  return "resistencia proxima (SR bloqueou compra)";
      if(sell && !g_scanList[i].srClearSell) return "suporte proximo (SR bloqueou venda)";
   }

   double satr = DiagStopATR(i);
   if(InpMaxStopATR > 0.0 && satr > InpMaxStopATR)
      return StringFormat("stop longe (%.2f > %.2f ATR)", satr, InpMaxStopATR);

   datetime barNow = iTime(sym, InpMicroTF, 0);
   if(barNow != 0 && g_scanList[i].lastEntryBar == barNow) return "ja entrou nesta barra M1";

   return(buy ? "PRONTO PARA COMPRA" : "PRONTO PARA VENDA");
}

//+------------------------------------------------------------------+
void PrintPlano(int i)
{
   string sym = g_scanList[i].symbol;
   if(g_scanList[i].macroDir == 0 || g_scanList[i].atrM1 <= 0.0) return;

   bool buy  = (g_scanList[i].macroDir == 1  && g_scanList[i].utDir == 1);
   bool sell = (g_scanList[i].macroDir == -1 && g_scanList[i].utDir == -1);
   if(!buy && !sell) return;

   int dir = buy ? 1 : -1;

   double price, slPrice, tpPrice, lot, slDist, riskMoney;
   if(!CalcularPlano(i, dir, price, slPrice, tpPrice, lot, slDist, riskMoney))
   {
      PrintFormat("PLANO %s %s | indisponivel (historico/ATR/volume)",
                  buy ? "COMPRA" : "VENDA", sym);
      return;
   }

   double point  = SymbolInfoDouble(sym, SYMBOL_POINT);
   int    digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   double eq     = AccountInfoDouble(ACCOUNT_EQUITY);
   double pct    = (eq > 0.0) ? (riskMoney / eq * 100.0) : 0.0;

   PrintFormat("PLANO %s %s | entrada %s | SL %s (%.1f pts) | TP %s | lote %s | risco %.2f %s (%.3f%% da equity) | %s",
               buy ? "COMPRA" : "VENDA", sym,
               DoubleToString(price, digits),
               DoubleToString(slPrice, digits), slDist / point,
               DoubleToString(tpPrice, digits),
               DoubleToString(lot, 2), riskMoney,
               AccountInfoString(ACCOUNT_CURRENCY), pct,
               DiagVerdict(i));
}

void LogDiag()
{
   if(InpDiagSeconds <= 0) return;
   uint now = GetTickCount();
   if(now - g_lastDiag < (uint)InpDiagSeconds * 1000) return;
   g_lastDiag = now;

   PrintFormat("DIAG | auto=%s pos=%d/%d | modoBacktest=%s | 10s=%s (min %d, failOpen=%s) | SR=%s lb=%d | stopMax=%.2f ATR | diag=%ds",
               g_autoEnabled ? "on" : "off", ContarPosicoesTotais(), InpMaxConcurrentPos,
               InpReplicateBacktest ? "SIM" : "nao",
               UsaCamada10s() ? "on" : "off", InpMinTicks10s,
               InpFailOpenNoTicks ? "sim" : "nao",
               InpUseSRFilter ? "on" : "off", InpSR_Lookback,
               InpMaxStopATR, InpDiagSeconds);

   for(int i = 0; i < ArraySize(g_scanList); i++)
   {
      string sym    = g_scanList[i].symbol;
      int    digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      double atr    = g_scanList[i].atrM1;
      double satr   = DiagStopATR(i);

      PrintFormat("DIAG %s | M5=%d UT=%d | 10s dir=%d ticks=%d valid=%d | SR buy=%d sell=%d | spread=%d | ATR=%s | stop=%.2f ATR | %s",
                  sym,
                  g_scanList[i].macroDir, g_scanList[i].utDir,
                  g_scanList[i].sec10Dir, g_scanList[i].sec10Ticks,
                  g_scanList[i].sec10Valid ? 1 : 0,
                  g_scanList[i].srClearBuy ? 1 : 0, g_scanList[i].srClearSell ? 1 : 0,
                  (int)SymbolInfoInteger(sym, SYMBOL_SPREAD),
                  DoubleToString(atr, digits),
                  satr,
                  DiagVerdict(i));

      PrintPlano(i);
   }
}

//+------------------------------------------------------------------+
void GerenciarPosicoesAbertas()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;

      string sym       = PositionGetString(POSITION_SYMBOL);
      long   type      = PositionGetInteger(POSITION_TYPE);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double volume    = PositionGetDouble(POSITION_VOLUME);
      double curSL     = PositionGetDouble(POSITION_SL);
      double curTP     = PositionGetDouble(POSITION_TP);
      double profit    = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);

      double point   = SymbolInfoDouble(sym, SYMBOL_POINT);
      int    digits  = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      double minStop = MinStopPriceDist(sym);
      if(point <= 0.0) continue;

      double trailDist = g_panelTrailPts * point;
      double stepDist  = g_panelStepPts * point;

      if(InpUseAutoFractalTS)
      {
         double atr = ObterATRRapido(sym, InpMicroTF, InpUT_ATRPeriod);
         if(atr > 0.0)
         {
            trailDist = atr * InpFractalBaseMult;
            stepDist  = trailDist * 3.0;
         }
      }

      double spreadDist = (double)SymbolInfoInteger(sym, SYMBOL_SPREAD) * point;
      double floorDist  = MathMax(minStop + 5.0 * point, spreadDist * 3.0);
      if(trailDist < floorDist) trailDist = floorDist;
      if(trailDist <= 0.0) continue;

      if(profit >= g_panelTarget)
      {
         if(!InpUseAutoFractalTS && g_panelTrailPts <= 0)
         {
            trade.PositionClose(ticket);
            continue;
         }

         double lockDist = CalcularDistanciaParaMetaUSD(sym, volume, g_panelTarget * 0.90);
         if(lockDist > 0.0 && lockDist >= minStop)
         {
            if(type == POSITION_TYPE_BUY)
            {
               double lockSL = NormalizePriceTo(sym, openPrice + lockDist);
               double bid    = SymbolInfoDouble(sym, SYMBOL_BID);
               if(lockSL > curSL && bid - lockSL >= minStop)
               {
                  if(!trade.PositionModify(ticket, lockSL, curTP))
                     PrintFormat("FALHA trava %s: retcode=%d (%s)", sym,
                                 trade.ResultRetcode(), trade.ResultRetcodeDescription());
               }
            }
            else if(type == POSITION_TYPE_SELL)
            {
               double lockSL = NormalizePriceTo(sym, openPrice - lockDist);
               double ask    = SymbolInfoDouble(sym, SYMBOL_ASK);
               if((curSL == 0.0 || lockSL < curSL) && lockSL - ask >= minStop)
               {
                  if(!trade.PositionModify(ticket, lockSL, curTP))
                     PrintFormat("FALHA trava %s: retcode=%d (%s)", sym,
                                 trade.ResultRetcode(), trade.ResultRetcodeDescription());
               }
            }
         }
      }

      if(type == POSITION_TYPE_BUY)
      {
         double bid = SymbolInfoDouble(sym, SYMBOL_BID);
         if(bid - openPrice >= trailDist)
         {
            double newSL = NormalizePriceTo(sym, bid - trailDist);
            if(newSL > curSL + stepDist && bid - newSL >= minStop)
            {
               if(!trade.PositionModify(ticket, newSL, curTP))
                  PrintFormat("FALHA trailing %s: retcode=%d (%s)", sym,
                              trade.ResultRetcode(), trade.ResultRetcodeDescription());
            }
         }
      }
      else if(type == POSITION_TYPE_SELL)
      {
         double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
         if(openPrice - ask >= trailDist)
         {
            double newSL = NormalizePriceTo(sym, ask + trailDist);
            if((curSL == 0.0 || newSL < curSL - stepDist) && newSL - ask >= minStop)
            {
               if(!trade.PositionModify(ticket, newSL, curTP))
                  PrintFormat("FALHA trailing %s: retcode=%d (%s)", sym,
                              trade.ResultRetcode(), trade.ResultRetcodeDescription());
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
bool CalcularUTBotSimbolo(string sym, ENUM_TIMEFRAMES tf, int &outCurr, int &outPrev, double &outATR)
{
   outCurr = 0;
   outPrev = 0;
   outATR  = 0.0;

   int bars = 60;
   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   int got = CopyRates(sym, tf, 0, bars, rates);
   if(got < 8) return false;

   int n    = got;
   int last = n - 2;
   if(last < 3) return false;

   double atr[];
   ArrayResize(atr, n);
   atr[0] = rates[0].high - rates[0].low;
   for(int i = 1; i < n; i++)
   {
      double tr = MathMax(rates[i].high - rates[i].low,
                  MathMax(MathAbs(rates[i].high - rates[i - 1].close),
                          MathAbs(rates[i].low  - rates[i - 1].close)));
      atr[i] = (atr[i - 1] * (InpUT_ATRPeriod - 1) + tr) / InpUT_ATRPeriod;
   }
   outATR = atr[last];

   double src[];
   ArrayResize(src, n);
   if(InpUT_HeikinAshi)
   {
      double haOpen[], haClose[];
      ArrayResize(haOpen, n);
      ArrayResize(haClose, n);
      haOpen[0]  = (rates[0].open + rates[0].close) / 2.0;
      haClose[0] = (rates[0].open + rates[0].high + rates[0].low + rates[0].close) / 4.0;
      src[0]     = haClose[0];
      for(int i = 1; i < n; i++)
      {
         haClose[i] = (rates[i].open + rates[i].high + rates[i].low + rates[i].close) / 4.0;
         haOpen[i]  = (haOpen[i - 1] + haClose[i - 1]) / 2.0;
         src[i]     = haClose[i];
      }
   }
   else
   {
      for(int i = 0; i < n; i++) src[i] = rates[i].close;
   }

   double tStop[];
   int    trend[];
   ArrayResize(tStop, n);
   ArrayResize(trend, n);
   tStop[0] = src[0];
   trend[0] = 1;

   for(int i = 1; i <= last; i++)
   {
      double loss = atr[i] * InpUT_ATRMultiplier;
      double prev = tStop[i - 1];
      if(src[i] > prev && src[i - 1] > prev)      { tStop[i] = MathMax(prev, src[i] - loss); trend[i] = 1; }
      else if(src[i] < prev && src[i - 1] < prev) { tStop[i] = MathMin(prev, src[i] + loss); trend[i] = -1; }
      else if(src[i] > prev)                      { tStop[i] = src[i] - loss; trend[i] = 1; }
      else                                        { tStop[i] = src[i] + loss; trend[i] = -1; }
   }

   outCurr = trend[last];
   outPrev = trend[last - 1];
   return true;
}

//+------------------------------------------------------------------+
double CalcularSMMA(string sym, ENUM_TIMEFRAMES tf, int period, int shift)
{
   double closes[];
   ArraySetAsSeries(closes, false);
   int total = period * 3;
   if(total < period + 1) return 0.0;
   if(CopyClose(sym, tf, shift, total, closes) < total) return 0.0;

   double smma = 0.0;
   for(int i = 0; i < period; i++) smma += closes[i];
   smma /= (double)period;

   for(int i = period; i < total; i++)
      smma = (smma * (period - 1) + closes[i]) / (double)period;

   return smma;
}

void VerificarZonasSR(string sym, double atr, bool &clearBuy, bool &clearSell)
{
   clearBuy  = true;
   clearSell = true;
   if(atr <= 0.0) return;

   int lookback = InpSR_Lookback;
   if(lookback < 10) lookback = 10;

   int avail = Bars(sym, InpMicroTF);
   if(avail < 12) return;
   if(lookback > avail - 2) lookback = avail - 2;

   int hiIdx = iHighest(sym, InpMicroTF, MODE_HIGH, lookback, 2);
   int loIdx = iLowest(sym, InpMicroTF, MODE_LOW, lookback, 2);
   if(hiIdx < 0 || loIdx < 0) return;

   double resLevel = iHigh(sym, InpMicroTF, hiIdx);
   double supLevel = iLow(sym, InpMicroTF, loIdx);
   double price    = iClose(sym, InpMicroTF, 0);
   if(price <= 0.0 || resLevel <= 0.0 || supLevel <= 0.0) return;

   if(resLevel > price && (resLevel - price) < (atr * 0.3)) clearBuy  = false;
   if(supLevel < price && (price - supLevel) < (atr * 0.3)) clearSell = false;
}

//+------------------------------------------------------------------+
double CalcularDistanciaParaMetaUSD(string sym, double lot, double targetUSD)
{
   double tickSize = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   double tickVal  = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
   if(tickSize <= 0.0 || tickVal <= 0.0 || lot <= 0.0) return 0.0;
   return (targetUSD / (tickVal * lot)) * tickSize;
}

double ObterATRRapido(string sym, ENUM_TIMEFRAMES tf, int period)
{
   if(period < 2) return 0.0;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(sym, tf, 1, period + 1, r) < period + 1) return 0.0;

   double sum = 0.0;
   for(int i = 0; i < period; i++)
   {
      double tr = MathMax(r[i].high - r[i].low,
                  MathMax(MathAbs(r[i].high - r[i + 1].close),
                          MathAbs(r[i].low  - r[i + 1].close)));
      sum += tr;
   }
   return sum / (double)period;
}

//+------------------------------------------------------------------+
double MinStopPriceDist(string sym)
{
   double point = SymbolInfoDouble(sym, SYMBOL_POINT);
   long   stops = SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL);
   double d     = (double)stops * point;
   if(d <= 0.0 && point > 0.0) d = 10.0 * point;
   return d;
}

double NormalizePriceTo(string sym, double price)
{
   double tickSize = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   int    digits   = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   if(tickSize > 0.0) price = MathRound(price / tickSize) * tickSize;
   return NormalizeDouble(price, digits);
}

int VolumeDigits(double step)
{
   int d = 0;
   double s = step;
   while(s < 1.0 && d < 8) { s *= 10.0; d++; }
   return d;
}

double NormalizeVolume(string sym, double vol)
{
   double vmin  = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
   double vmax  = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
   double vstep = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
   if(vstep <= 0.0) vstep = 0.01;
   if(vmin  <= 0.0) vmin  = vstep;

   double v = MathRound(vol / vstep) * vstep;
   if(v < vmin) v = vmin;
   if(vmax > 0.0 && v > vmax) v = vmax;
   return NormalizeDouble(v, VolumeDigits(vstep));
}

//+------------------------------------------------------------------+
void CriarPainel()
{
   int x = 45, y = 25, w = 340, h = 470;
   CriarRet("Bg", x, y, w, h, C'18,22,29', C'65,75,90');
   CriarRet("Hdr", x, y, w, 28, C'30,38,50', C'65,75,90');
   CriarLbl("Tit", "MATRIOSHKA SCANNER HFT ($5 TARGET)", x + 10, y + 6, clrGold, 9, true);

   CriarLbl("Sts", "Status: Inicializando...", x + 10, y + 34, clrLimeGreen, 8, true);

   for(int i = 0; i < 5; i++)
      CriarLbl("Scn_" + IntegerToString(i), "", x + 10, y + 54 + (i * 16), clrLightGray, 8, false);

   CriarRet("Div1", x + 8, y + 140, w - 16, 1, C'55,65,80', C'55,65,80');

   CriarLbl("L1", "Lote:", x + 10, y + 150, clrWhite, 8, false);
   CriarEdt("EdtLot", DoubleToString(g_panelLot, 2), x + 50, y + 147, 50, 20);

   CriarLbl("L2", "Meta ($):", x + 115, y + 150, clrWhite, 8, false);
   CriarEdt("EdtTgt", DoubleToString(g_panelTarget, 2), x + 170, y + 147, 50, 20);

   CriarLbl("L3", "Dist Pend:", x + 230, y + 150, clrWhite, 8, false);
   CriarEdt("EdtDist", IntegerToString(g_panelPendDist), x + 285, y + 147, 45, 20);

   CriarLbl("L4", "Trail (1x):", x + 10, y + 176, clrWhite, 8, false);
   CriarEdt("EdtTS", IntegerToString(g_panelTrailPts), x + 68, y + 173, 55, 20);

   CriarLbl("L5", "Step (3x):", x + 145, y + 176, clrWhite, 8, false);
   CriarEdt("EdtStep", IntegerToString(g_panelStepPts), x + 205, y + 173, 55, 20);

   CriarBtn("BtnAuto", "SCANNER AUTO: LIGADO", x + 10, y + 202, w - 20, 24, C'22,120,65', clrWhite);

   int bw = 155, bh = 26, bx1 = x + 10, bx2 = x + 175, by = y + 234;
   CriarBtn("BtnBuyMkt",   "BUY MARKET",      bx1, by,       bw, bh, C'22,135,75',  clrWhite);
   CriarBtn("BtnSellMkt",  "SELL MARKET",     bx2, by,       bw, bh, C'185,45,45',  clrWhite);
   CriarBtn("BtnBuyLim",   "BUY LIMIT",       bx1, by + 32,  bw, bh, C'30,105,95',  clrWhite);
   CriarBtn("BtnSellLim",  "SELL LIMIT",      bx2, by + 32,  bw, bh, C'165,65,45',  clrWhite);
   CriarBtn("BtnBuyStp",   "BUY STOP",        bx1, by + 64,  bw, bh, C'35,95,145',  clrWhite);
   CriarBtn("BtnSellStp",  "SELL STOP",       bx2, by + 64,  bw, bh, C'155,55,95',  clrWhite);
   CriarBtn("BtnBuySLim",  "BUY STOP-LIMIT",  bx1, by + 96,  bw, bh, C'55,85,135',  clrWhite);
   CriarBtn("BtnSellSLim", "SELL STOP-LIMIT", bx2, by + 96,  bw, bh, C'140,60,110', clrWhite);

   CriarBtn("BtnPlano",    "EXECUTAR MELHOR SETUP AGORA", x + 10, by + 134, w - 20, 26, C'30,110,60', clrWhite);
   CriarBtn("BtnCloseAll", "FECHAR TUDO / ZERAR AGORA",   x + 10, by + 166, w - 20, 30, C'140,20,20', clrWhite);
}

void AtualizarPainel(string status)
{
   if(ObjectFind(0, PFX + "Sts") < 0) return;

   ObjectSetString(0, PFX + "Sts", OBJPROP_TEXT, "Status: " + status);

   int maxShow = ArraySize(g_scanList);
   if(maxShow > 5) maxShow = 5;

   for(int i = 0; i < maxShow; i++)
   {
      string txt = g_scanList[i].symbol + " -> " + g_scanList[i].statusText;
      color col = clrLightGray;
      if(StringFind(txt, "GATILHO COMPRA") >= 0) col = clrLimeGreen;
      if(StringFind(txt, "GATILHO VENDA")  >= 0) col = clrTomato;
      ObjectSetString(0, PFX + "Scn_" + IntegerToString(i), OBJPROP_TEXT, txt);
      ObjectSetInteger(0, PFX + "Scn_" + IntegerToString(i), OBJPROP_COLOR, col);
   }
   for(int i = maxShow; i < 5; i++)
      ObjectSetString(0, PFX + "Scn_" + IntegerToString(i), OBJPROP_TEXT, "");

   ObjectSetString(0, PFX + "BtnAuto", OBJPROP_TEXT,
                   g_autoEnabled ? "SCANNER AUTO: LIGADO" : "SCANNER AUTO: PAUSADO (SO MANUAL)");
   ObjectSetInteger(0, PFX + "BtnAuto", OBJPROP_BGCOLOR,
                    g_autoEnabled ? C'22,120,65' : C'90,95,105');
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_OBJECT_ENDEDIT)
   {
      if(sparam == PFX + "EdtLot")  g_panelLot      = MathMax(0.01, StringToDouble(ObjectGetString(0, sparam, OBJPROP_TEXT)));
      if(sparam == PFX + "EdtTgt")  g_panelTarget   = MathMax(0.50, StringToDouble(ObjectGetString(0, sparam, OBJPROP_TEXT)));
      if(sparam == PFX + "EdtDist") g_panelPendDist = MathMax(0, StringToInteger(ObjectGetString(0, sparam, OBJPROP_TEXT)));
      if(sparam == PFX + "EdtTS")   g_panelTrailPts = MathMax(0, StringToInteger(ObjectGetString(0, sparam, OBJPROP_TEXT)));
      if(sparam == PFX + "EdtStep") g_panelStepPts  = MathMax(0, StringToInteger(ObjectGetString(0, sparam, OBJPROP_TEXT)));
      return;
   }

   if(id == CHARTEVENT_OBJECT_CLICK && StringFind(sparam, PFX + "Btn") == 0)
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);

      if(sparam == PFX + "BtnAuto")     { g_autoEnabled = !g_autoEnabled; AtualizarPainel(""); return; }
      if(sparam == PFX + "BtnCloseAll") { FecharTudo(); return; }
      if(sparam == PFX + "BtnPlano")    { ExecutarMelhorSetup(); return; }

      if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED))
      {
         Print("Ordem manual bloqueada: negociacao desabilitada no terminal/EA.");
         return;
      }

      double ask  = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double bid  = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double pt   = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      double lot  = NormalizeVolume(_Symbol, g_panelLot);
      double dist = g_panelPendDist * pt;
      double off  = InpStopLimitOffPts * pt;
      double minD = MinStopPriceDist(_Symbol);

      double tpDist = CalcularDistanciaParaMetaUSD(_Symbol, lot, g_panelTarget);
      if(tpDist < minD) tpDist = minD;
      double slDist = MathMax(tpDist * 1.5, minD);

      trade.SetTypeFillingBySymbol(_Symbol);
      bool ok = false;

      if(sparam == PFX + "BtnBuyMkt")
         ok = trade.Buy(lot, _Symbol, 0.0, NormalizePriceTo(_Symbol, ask - slDist), NormalizePriceTo(_Symbol, ask + tpDist), "Manual HFT");
      else if(sparam == PFX + "BtnSellMkt")
         ok = trade.Sell(lot, _Symbol, 0.0, NormalizePriceTo(_Symbol, bid + slDist), NormalizePriceTo(_Symbol, bid - tpDist), "Manual HFT");
      else if(sparam == PFX + "BtnBuyLim")
         ok = trade.BuyLimit(lot, NormalizePriceTo(_Symbol, ask - dist), _Symbol,
                             NormalizePriceTo(_Symbol, ask - dist - slDist),
                             NormalizePriceTo(_Symbol, ask - dist + tpDist));
      else if(sparam == PFX + "BtnSellLim")
         ok = trade.SellLimit(lot, NormalizePriceTo(_Symbol, bid + dist), _Symbol,
                              NormalizePriceTo(_Symbol, bid + dist + slDist),
                              NormalizePriceTo(_Symbol, bid + dist - tpDist));
      else if(sparam == PFX + "BtnBuyStp")
         ok = trade.BuyStop(lot, NormalizePriceTo(_Symbol, ask + dist), _Symbol,
                            NormalizePriceTo(_Symbol, ask + dist - slDist),
                            NormalizePriceTo(_Symbol, ask + dist + tpDist));
      else if(sparam == PFX + "BtnSellStp")
         ok = trade.SellStop(lot, NormalizePriceTo(_Symbol, bid - dist), _Symbol,
                             NormalizePriceTo(_Symbol, bid - dist + slDist),
                             NormalizePriceTo(_Symbol, bid - dist - tpDist));
      else if(sparam == PFX + "BtnBuySLim")
      {
         double sp = NormalizePriceTo(_Symbol, ask + dist);
         ok = trade.OrderOpen(_Symbol, ORDER_TYPE_BUY_STOP_LIMIT, lot,
                              NormalizePriceTo(_Symbol, sp + off), sp,
                              NormalizePriceTo(_Symbol, sp - slDist),
                              NormalizePriceTo(_Symbol, sp + tpDist),
                              ORDER_TIME_GTC, 0, "Manual HFT");
      }
      else if(sparam == PFX + "BtnSellSLim")
      {
         double sp = NormalizePriceTo(_Symbol, bid - dist);
         ok = trade.OrderOpen(_Symbol, ORDER_TYPE_SELL_STOP_LIMIT, lot,
                              NormalizePriceTo(_Symbol, sp - off), sp,
                              NormalizePriceTo(_Symbol, sp + slDist),
                              NormalizePriceTo(_Symbol, sp - tpDist),
                              ORDER_TIME_GTC, 0, "Manual HFT");
      }

      if(!ok)
         PrintFormat("Ordem manual %s FALHOU: retcode=%d (%s) | spread=%d pts | stops=%d pts",
                     sparam, trade.ResultRetcode(), trade.ResultRetcodeDescription(),
                     (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD),
                     (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL));
      else
         PrintFormat("Ordem manual OK: %s lote %s", sparam, DoubleToString(lot, 2));
   }
}

//+------------------------------------------------------------------+
int ContarPosicoesTotais()
{
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PositionGetTicket(i) == 0) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) == InpMagicNumber) c++;
   }
   return c;
}

int ContarPosicoesSimbolo(string sym)
{
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PositionGetTicket(i) == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == sym &&
         (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagicNumber) c++;
   }
   return c;
}

void FecharTudo()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;
      if(!trade.PositionClose(ticket))
         PrintFormat("Falha ao fechar #%I64u: %d (%s)", ticket,
                     trade.ResultRetcode(), trade.ResultRetcodeDescription());
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != InpMagicNumber) continue;
      trade.OrderDelete(ticket);
   }
}

void CheckDailyReset()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   string k = StringFormat("%04d.%02d.%02d", dt.year, dt.mon, dt.day);
   if(k != g_dayKey)
   {
      g_dayKey = k;
      g_dayStartBalance = AccountInfoDouble(ACCOUNT_EQUITY);
      PrintFormat("Novo dia %s | equity inicial %.2f | trava diaria %.2f",
                  g_dayKey, g_dayStartBalance, InpDailyLossLimitUSD);
   }
}

//+------------------------------------------------------------------+
void CriarRet(string id, int x, int y, int w, int h, color bg, color bd)
{
   string n = PFX + id;
   ObjectCreate(0, n, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_COLOR, bd);
   ObjectSetInteger(0, n, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
}

void CriarLbl(string id, string t, int x, int y, color c, int s, bool b)
{
   string n = PFX + id;
   ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, n, OBJPROP_TEXT, t);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, s);
   ObjectSetString(0, n, OBJPROP_FONT, b ? "Arial Bold" : "Arial");
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
}

void CriarEdt(string id, string t, int x, int y, int w, int h)
{
   string n = PFX + id;
   ObjectCreate(0, n, OBJ_EDIT, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetString(0, n, OBJPROP_TEXT, t);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, C'38,44,54');
   ObjectSetInteger(0, n, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, n, OBJPROP_ALIGN, ALIGN_CENTER);
}

void CriarBtn(string id, string t, int x, int y, int w, int h, color bg, color fg)
{
   string n = PFX + id;
   ObjectCreate(0, n, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetString(0, n, OBJPROP_TEXT, t);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 8);
   ObjectSetString(0, n, OBJPROP_FONT, "Arial Bold");
}
