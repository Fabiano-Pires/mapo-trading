//+------------------------------------------------------------------+
//|                             MATRIOSHKA_SMC_MISTO_V21_13DEZ26.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                 MATRIOSHKA_PRO_V21_COCKPIT.mq5   |
//|                        Copyright 2026, Fabiano Correia P. M.     |
//|  Cockpit Canto Superior Direito + Setups SMC/ICT + Plotagem Real |
//+------------------------------------------------------------------+
#property copyright "Fabiano Correia Pires Monteiro - V21 Cockpit"
#property version   "21.00"
#property description "Painel Superior Direito | Setups SMC/FVG/Breaker/Fibo | Gestao Completa"

#include <Trade\Trade.mqh>

//--- INPUTS DE IDENTIDADE E RISCO -----------------------------------
input group "=== IDENTIDADE E CONTA ==="
input ulong    InpMagic          = 20261213;
input long     InpContaPermitida = 0;          // 0 = Qualquer conta
input datetime InpLicencaExpira  = D'2027.06.01 00:00';

input group "=== GESTAO DE RISCO (MERCADO REAL) ==="
input double   InpLoteInicial    = 0.01;
input double   InpAlvoUSD        = 10.0;       // Take Profit em USD
input double   InpStopUSD        = 4.0;        // Stop Loss em USD
input double   InpRRmin          = 2.0;        // Risco:Retorno minimo tecnico
input int      InpMaxPosicoes    = 3;          // Maximo de ordens simultaneas
input bool     InpPermitirHedge  = true;       // Permite Compra e Venda juntas (Estilo Lotus)
input double   InpMaxSpreadPts   = 150;        // Trava de spread maximo (pontos)
input int      InpSlippage       = 50;

input group "=== PROTECAO DE LUCRO (TRAILING / BE) ==="
input double   InpGatilhoBE_USD  = 2.50;       // Lucro p/ puxar Stop p/ Zero (0x0)
input double   InpMetaDisparoUSD = 5.00;       // Lucro p/ armar Trava Movel
input double   InpRecuoTravaUSD  = 1.50;       // Recuo maximo apos armar meta
input double   InpPerdaMaxDiaUSD = 30.0;       // Stop Diario Financeiro (USD)

input group "=== TIMEFRAMES E SETUPS NATIVOS ==="
input ENUM_TIMEFRAMES InpTF_Macro = PERIOD_H1; // Tendencia Maior (Alinhamento MTF)
input ENUM_TIMEFRAMES InpTF_Exec  = PERIOD_M5; // Grafico de Execucao e Plotagem
input int      InpPivoLookback   = 5;          // Barras para identificar Topos/Fundos
input double   InpFiboMin        = 50.0;       // Zona de Ouro Fibo Min (%)
input double   InpFiboMax        = 61.8;       // Zona de Ouro Fibo Max (%)
input int      InpSegundosMicro  = 10;         // Grafico interno de 10s (Timing)

input group "=== VISUAL DO PAINEL ==="
input int      InpOffsetX        = 15;         // Distancia da borda direita
input int      InpOffsetY        = 25;         // Distancia do topo

//--- GLOBAIS --------------------------------------------------------
CTrade   trade;
string   P = "MST21_" + IntegerToString(ChartID()) + "_";

// Estados dos Botoes / Setups (Alteraveis em tempo real no painel)
bool     g_RoboAtivo      = true;
bool     g_Minimizado     = false;
bool     g_UseMTF         = true;   // Alinhamento Macro (H1) x Execucao (M5)
bool     g_UseSweepFVG    = true;   // Setup Liquidity Sweep + CHoCH + FVG
bool     g_UseBreaker     = true;   // Setup Breaker Block (Reversao SMC)
bool     g_UseFiboSR      = true;   // Setup Retracao 50-61.8% + Sup/Res
bool     g_UseMicro10s    = true;   // Gatilho fino nos 10 segundos
bool     g_HedgeMode      = true;   // Compra e Venda simultaneas

double   g_LoteAtual      = 0.01;
int      g_MacroDir       = 0;      // 1 = Alta, -1 = Baixa, 0 = Neutro
int      g_Micro10sDir    = 0;
string   g_SetupAtivoNome = "BUSCANDO PADRAO...";
string   g_MotivoStatus   = "Monitorando liquidez...";
color    g_CorStatus      = clrSilver;

// Estruturas Tecnicas
struct ZonaSMC {
   string   tipo;     // "FVG_BUY", "FVG_SELL", "BRK_BUY", "BRK_SELL", "FIBO_BUY", "FIBO_SELL"
   double   topo;
   double   fundo;
   double   alvo;
   double   stop;
   datetime inicio;
   bool     valida;
};
ZonaSMC g_Zonas[];

// Controle Financeiro
double   g_PicoLucro      = 0.0;
bool     g_MetaArmada     = false;
datetime g_UltimaBarra    = 0;

//--- FUNCOES AUXILIARES DE MERCADO REAL -----------------------------
bool LicencaEContaOk()
{
   if(TimeCurrent() > InpLicencaExpira) return false;
   if(InpContaPermitida > 0 && AccountInfoInteger(ACCOUNT_LOGIN) != InpContaPermitida) return false;
   return true;
}

double SpreadAtualPts()
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0 || bid <= 0) return 99999;
   return (ask - bid) / _Point;
}

double NormLote(double l)
{
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(step <= 0) step = 0.01;
   l = MathFloor(l / step + 1e-9) * step;
   return NormalizeDouble(MathMax(minL, MathMin(maxL, l)), 2);
}

double CalcDistUSD(double lote, double usd)
{
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0 || ts <= 0 || lote <= 0) return _Point * 100;
   return (usd / (lote * tv)) * ts;
}

int ContarPosicoes(int tipo = -1) // -1 = todas, POSITION_TYPE_BUY, POSITION_TYPE_SELL
{
   int c = 0;
   for(int i = 0; i < PositionsTotal(); i++) {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic) {
         if(tipo == -1 || PositionGetInteger(POSITION_TYPE) == tipo) c++;
      }
   }
   return c;
}

double LucroAbertoTotal()
{
   double lucro = 0;
   for(int i = 0; i < PositionsTotal(); i++) {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic)
         lucro += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
   return lucro;
}

//--- ANALISE 1: ALINHAMENTO MACRO (MTF - VIDEO 4 E 5) ---------------
void AtualizarTendenciaMacro()
{
   double close[];
   ArraySetAsSeries(close, true);
   if(CopyClose(_Symbol, InpTF_Macro, 0, 55, close) < 55) { g_MacroDir = 0; return; }
   
   // Media 21 e 50 exponencial manual para alinhamento institucional
   double ema21 = close[50], ema50 = close[50];
   double k21 = 2.0 / 22.0, k50 = 2.0 / 51.0;
   for(int i = 49; i >= 0; i--) {
      ema21 = close[i] * k21 + ema21 * (1.0 - k21);
      ema50 = close[i] * k50 + ema50 * (1.0 - k50);
   }
   
   if(close[0] > ema21 && ema21 > ema50) g_MacroDir = 1;
   else if(close[0] < ema21 && ema21 < ema50) g_MacroDir = -1;
   else g_MacroDir = 0;
}

//--- ANALISE 2: TIMING MICRO 10 SEGUNDOS ---------------------------
void AtualizarMicro10s()
{
   datetime agora = TimeCurrent();
   MqlTick ticks[];
   int qtd = CopyTicksRange(_Symbol, ticks, COPY_TICKS_INFO, (ulong)(agora - InpSegundosMicro * 3) * 1000, (ulong)agora * 1000);
   if(qtd < 4) { g_Micro10sDir = 0; return; }
   
   double pIni = ticks[0].bid > 0 ? ticks[0].bid : ticks[0].last;
   double pFim = ticks[qtd-1].bid > 0 ? ticks[qtd-1].bid : ticks[qtd-1].last;
   if(pFim > pIni + _Point * 2) g_Micro10sDir = 1;
   else if(pFim < pIni - _Point * 2) g_Micro10sDir = -1;
   else g_Micro10sDir = 0;
}

//--- ANALISE 3: DETECCAO DE SETUPS SMC / BREAKER / FVG / FIBO -------
void EscanearSetupsMercado()
{
   MqlRates r[];
   ArraySetAsSeries(r, true); // 0 = candle atual, 1 = ultimo fechado
   int n = CopyRates(_Symbol, InpTF_Exec, 0, 80, r);
   if(n < 50) return;

   // Limpa zonas antigas invalidas
   for(int i = ArraySize(g_Zonas) - 1; i >= 0; i--) {
      if(!g_Zonas[i].valida) ArrayRemove(g_Zonas, i, 1);
   }

   // Encontra Topos e Fundos recentes (Swings)
   double swingHigh = 0, swingLow = DBL_MAX;
   int idxHigh = 0, idxLow = 0;
   for(int i = 3; i < 35; i++) {
      if(r[i].high > swingHigh) { swingHigh = r[i].high; idxHigh = i; }
      if(r[i].low  < swingLow)  { swingLow  = r[i].low;  idxLow  = i; }
   }

   // 1. SETUP SWEEP + FVG (Liquidez varrida + Deslocamento + Gap)
   if(g_UseSweepFVG) {
      // Compra: Varreu fundo recente nos ultimos candles e deixou FVG de alta (r[1].low > r[3].high)
      bool varreuFundo = (r[2].low < swingLow || r[3].low < swingLow) && r[1].close > swingLow;
      if(varreuFundo && r[1].low > r[3].high + _Point * 5) {
         AdicionarZona("FVG_BUY", r[1].low, r[3].high, swingHigh, r[2].low - _Point * 15, r[2].time);
      }
      // Venda: Varreu topo recente e deixou FVG de baixa (r[1].high < r[3].low)
      bool varreuTopo = (r[2].high > swingHigh || r[3].high > swingHigh) && r[1].close < swingHigh;
      if(varreuTopo && r[1].high < r[3].low - _Point * 5) {
         AdicionarZona("FVG_SELL", r[3].low, r[1].high, swingLow, r[2].high + _Point * 15, r[2].time);
      }
   }

   // 2. SETUP BREAKER BLOCK (Video 1: Falha de fundo/topo seguida de rompimento forte)
   if(g_UseBreaker) {
      // Breaker de Alta: Candle de baixa (r[3]) antes de queda, mas preco rompeu acima dele com forca (r[1])
      if(r[3].close < r[3].open && r[2].low < r[3].low && r[1].close > r[3].high && (r[1].close - r[1].open) > (r[3].open - r[3].close) * 1.3) {
         AdicionarZona("BRK_BUY", r[3].high, r[3].low, swingHigh, r[2].low - _Point * 15, r[3].time);
      }
      // Breaker de Baixa: Candle de alta (r[3]) antes de topo, mas preco rompeu abaixo com forca (r[1])
      if(r[3].close > r[3].open && r[2].high > r[3].high && r[1].close < r[3].low && (r[1].open - r[1].close) > (r[3].close - r[3].open) * 1.3) {
         AdicionarZona("BRK_SELL", r[3].high, r[3].low, swingLow, r[2].high + _Point * 15, r[3].time);
      }
   }

   // 3. SETUP FIBONACCI ZONA DE OURO (50% a 61.8% - Video 6)
   if(g_UseFiboSR && swingHigh > swingLow) {
      double amp = swingHigh - swingLow;
      if(idxLow > idxHigh) { // Perna de Alta (Fundo veio antes do Topo) -> Busca compra na retracao
         double fib50 = swingHigh - amp * (InpFiboMin / 100.0);
         double fib61 = swingHigh - amp * (InpFiboMax / 100.0);
         AdicionarZona("FIBO_BUY", fib50, fib61, swingHigh, swingLow, r[idxHigh].time);
      } else { // Perna de Baixa -> Busca venda na retracao
         double fib50 = swingLow + amp * (InpFiboMin / 100.0);
         double fib61 = swingLow + amp * (InpFiboMax / 100.0);
         AdicionarZona("FIBO_SELL", fib61, fib50, swingLow, swingHigh, r[idxLow].time);
      }
   }
}

void AdicionarZona(string tipo, double topo, double fundo, double alvo, double stop, datetime t)
{
   // Evita duplicar zona na mesma faixa de preco
   for(int i = 0; i < ArraySize(g_Zonas); i++) {
      if(g_Zonas[i].tipo == tipo && MathAbs(g_Zonas[i].topo - topo) < _Point * 20) return;
   }
   if(ArraySize(g_Zonas) >= 6) ArrayRemove(g_Zonas, 0, 1); // Mantem as 6 mais recentes
   
   int s = ArraySize(g_Zonas);
   ArrayResize(g_Zonas, s + 1);
   g_Zonas[s].tipo   = tipo;
   g_Zonas[s].topo   = topo;
   g_Zonas[s].fundo  = fundo;
   g_Zonas[s].alvo   = alvo;
   g_Zonas[s].stop   = stop;
   g_Zonas[s].inicio = t;
   g_Zonas[s].valida = true;
}

//--- PLOTAGEM NO GRAFICO REAL DO METATRADER 5 -----------------------
void PlotarSetupsNoGrafico()
{
   // Remove caixas antigas do prefixo de zonas
   for(int i = ObjectsTotal(0) - 1; i >= 0; i--) {
      string nm = ObjectName(0, i);
      if(StringFind(nm, P + "ZONA_") == 0 || StringFind(nm, P + "LBLZ_") == 0) ObjectDelete(0, nm);
   }

   datetime tFim = TimeCurrent() + PeriodSeconds(InpTF_Exec) * 8;

   for(int i = 0; i < ArraySize(g_Zonas); i++) {
      if(!g_Zonas[i].valida) continue;
      string zName = P + "ZONA_" + IntegerToString(i);
      string lName = P + "LBLZ_" + IntegerToString(i);
      
      color cor = clrDodgerBlue;
      string texto = g_Zonas[i].tipo;
      if(StringFind(texto, "BUY") > 0)  cor = C'0,180,100';
      if(StringFind(texto, "SELL") > 0) cor = C'220,50,60';
      if(StringFind(texto, "FIBO") >= 0) cor = clrGold;

      ObjectCreate(0, zName, OBJ_RECTANGLE, 0, g_Zonas[i].inicio, g_Zonas[i].topo, tFim, g_Zonas[i].fundo);
      ObjectSetInteger(0, zName, OBJPROP_COLOR, cor);
      ObjectSetInteger(0, zName, OBJPROP_FILL, true);
      ObjectSetInteger(0, zName, OBJPROP_BACK, true);
      ObjectSetInteger(0, zName, OBJPROP_SELECTABLE, false);

      ObjectCreate(0, lName, OBJ_TEXT, 0, tFim, g_Zonas[i].topo);
      ObjectSetString(0, lName, OBJPROP_TEXT, " " + texto);
      ObjectSetString(0, lName, OBJPROP_FONT, "Segoe UI");
      ObjectSetInteger(0, lName, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, lName, OBJPROP_COLOR, cor);
   }
}

void PlotarSetaEntrada(bool compra, double preco, string setupNome)
{
   string nm = P + "ENT_" + IntegerToString(GetTickCount64());
   ObjectCreate(0, nm, compra ? OBJ_ARROW_BUY : OBJ_ARROW_SELL, 0, TimeCurrent(), preco);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, compra ? clrLime : clrRed);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, 2);

   string txt = nm + "_TXT";
   ObjectCreate(0, txt, OBJ_TEXT, 0, TimeCurrent(), compra ? preco - _Point * 25 : preco + _Point * 25);
   ObjectSetString(0, txt, OBJPROP_TEXT, " " + setupNome);
   ObjectSetString(0, txt, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, txt, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, txt, OBJPROP_COLOR, clrWhite);
}

//--- EXECUCAO E GESTAO DE ORDENS ------------------------------------
void ExecutarOrdem(bool compra, string motivo, double slTecnico = 0, double tpTecnico = 0)
{
   if(!LicencaEContaOk()) { g_MotivoStatus = "LICENCA/CONTA BLOQUEADA"; return; }
   if(SpreadAtualPts() > InpMaxSpreadPts) { g_MotivoStatus = "BLOQ: SPREAD ALTO"; return; }
   if(ContarPosicoes() >= InpMaxPosicoes) { g_MotivoStatus = "BLOQ: MAX POSICOES"; return; }

   if(!g_HedgeMode) {
      if(compra && ContarPosicoes(POSITION_TYPE_SELL) > 0) { g_MotivoStatus = "HEDGE OFF: TEM VENDA"; return; }
      if(!compra && ContarPosicoes(POSITION_TYPE_BUY) > 0) { g_MotivoStatus = "HEDGE OFF: TEM COMPRA"; return; }
   }

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double entry = compra ? ask : bid;

   double sl = slTecnico, tp = tpTecnico;
   // Se nao veio SL/TP tecnico ou for entrada manual, usa o financeiro (USD)
   if(sl == 0 || tp == 0) {
      double distSL = CalcDistUSD(g_LoteAtual, InpStopUSD);
      double distTP = CalcDistUSD(g_LoteAtual, InpAlvoUSD);
      sl = compra ? entry - distSL : entry + distSL;
      tp = compra ? entry + distTP : entry - distTP;
   }

   sl = NormalizeDouble(sl, _Digits);
   tp = NormalizeDouble(tp, _Digits);

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);

   bool ok = compra ? trade.Buy(g_LoteAtual, _Symbol, 0, sl, tp, "M21:" + motivo)
                    : trade.Sell(g_LoteAtual, _Symbol, 0, sl, tp, "M21:" + motivo);

   if(ok) {
      g_SetupAtivoNome = (compra ? "COMPRA: " : "VENDA: ") + motivo;
      g_MotivoStatus   = "ORDEM EXECUTADA!";
      g_CorStatus      = clrLime;
      PlotarSetaEntrada(compra, entry, motivo);
   } else {
      g_MotivoStatus = "ERRO CORRETORA: " + IntegerToString(trade.ResultRetcode());
      g_CorStatus    = clrRed;
   }
}

void GerenciarPosicoes()
{
   double lucroTotal = LucroAbertoTotal();
   
   // Stop Diario Financeiro
   if(InpPerdaMaxDiaUSD > 0 && lucroTotal <= -InpPerdaMaxDiaUSD) {
      FecharTodasPosicoes();
      g_RoboAtivo = false;
      g_MotivoStatus = "STOP DIARIO ATINGIDO!";
      return;
   }

   // Trava de Lucro Global (Trailing Financeiro)
   if(ContarPosicoes() > 0) {
      if(lucroTotal > g_PicoLucro) g_PicoLucro = lucroTotal;
      if(!g_MetaArmada && lucroTotal >= InpMetaDisparoUSD) {
         g_MetaArmada = true;
         g_MotivoStatus = "TRAVA LUCRO ARMADA!";
      }
      if(g_MetaArmada && lucroTotal <= (g_PicoLucro - InpRecuoTravaUSD)) {
         FecharTodasPosicoes();
         g_MetaArmada = false;
         g_PicoLucro = 0;
         g_MotivoStatus = "LUCRO PROTEGIDO NO BOLSO!";
         return;
      }
   } else {
      g_PicoLucro = 0;
      g_MetaArmada = false;
   }

   // Breakeven Individual (0x0)
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      
      double lucroPos = PositionGetDouble(POSITION_PROFIT);
      if(lucroPos >= InpGatilhoBE_USD) {
         double openP = PositionGetDouble(POSITION_PRICE_OPEN);
         double sl    = PositionGetDouble(POSITION_SL);
         double tp    = PositionGetDouble(POSITION_TP);
         long   tipo  = PositionGetInteger(POSITION_TYPE);
         
         if(tipo == POSITION_TYPE_BUY && sl < openP) {
            trade.PositionModify(tk, NormalizeDouble(openP + _Point * 5, _Digits), tp);
         } else if(tipo == POSITION_TYPE_SELL && (sl > openP || sl == 0)) {
            trade.PositionModify(tk, NormalizeDouble(openP - _Point * 5, _Digits), tp);
         }
      }
   }
}

void FecharTodasPosicoes()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic)
         trade.PositionClose(tk);
   }
}

void MoverParaBreakevenAgora()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      ulong tk = PositionGetTicket(i);
      if(tk > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic) {
         double openP = PositionGetDouble(POSITION_PRICE_OPEN);
         double tp    = PositionGetDouble(POSITION_TP);
         trade.PositionModify(tk, NormalizeDouble(openP, _Digits), tp);
      }
   }
   g_MotivoStatus = "BREAKEVEN APLICADO!";
}

//--- MOTOR DE DECISAO AUTOMATICA ------------------------------------
void ProcessarAutomacao()
{
   if(!g_RoboAtivo) {
      g_SetupAtivoNome = "ROBO PAUSADO (MANUAL)";
      g_MotivoStatus   = "Clique em ON para ativar";
      g_CorStatus      = clrOrange;
      return;
   }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   // Verifica se o preco tocou em alguma Zona SMC/FVG/Breaker/Fibo ativa
   for(int i = ArraySize(g_Zonas) - 1; i >= 0; i--) {
      if(!g_Zonas[i].valida) continue;

      bool isBuy  = (StringFind(g_Zonas[i].tipo, "BUY") > 0);
      bool isSell = (StringFind(g_Zonas[i].tipo, "SELL") > 0);

      // Invalida zona se rompeu totalmente
      if(isBuy && bid < g_Zonas[i].fundo - _Point * 20)  { g_Zonas[i].valida = false; continue; }
      if(isSell && ask > g_Zonas[i].topo + _Point * 20)  { g_Zonas[i].valida = false; continue; }

      // Preco entrou na zona!
      if(isBuy && bid <= g_Zonas[i].topo && bid >= g_Zonas[i].fundo) {
         g_SetupAtivoNome = "PRECO NA ZONA: " + g_Zonas[i].tipo;
         g_CorStatus = clrGold;

         if(g_UseMTF && g_MacroDir < 0) { g_MotivoStatus = "FILTRO MTF: H1 EM BAIXA"; continue; }
         if(g_UseMicro10s && g_Micro10sDir <= 0) { g_MotivoStatus = "AGUARDANDO GATILHO 10s..."; continue; }

         ExecutarOrdem(true, g_Zonas[i].tipo, g_Zonas[i].stop, g_Zonas[i].alvo);
         g_Zonas[i].valida = false; // Consome a zona apos entrar
         return;
      }

      if(isSell && ask >= g_Zonas[i].fundo && ask <= g_Zonas[i].topo) {
         g_SetupAtivoNome = "PRECO NA ZONA: " + g_Zonas[i].tipo;
         g_CorStatus = clrGold;

         if(g_UseMTF && g_MacroDir > 0) { g_MotivoStatus = "FILTRO MTF: H1 EM ALTA"; continue; }
         if(g_UseMicro10s && g_Micro10sDir >= 0) { g_MotivoStatus = "AGUARDANDO GATILHO 10s..."; continue; }

         ExecutarOrdem(false, g_Zonas[i].tipo, g_Zonas[i].stop, g_Zonas[i].alvo);
         g_Zonas[i].valida = false;
         return;
      }
   }

   g_SetupAtivoNome = StringFormat("MONITORANDO (%d ZONAS)", ArraySize(g_Zonas));
   g_MotivoStatus   = StringFormat("H1:%s | 10s:%s | Spr:%.0f",
                                   g_MacroDir > 0 ? "ALTA" : (g_MacroDir < 0 ? "BAIXA" : "NEUTRO"),
                                   g_Micro10sDir > 0 ? "COMPRA" : (g_Micro10sDir < 0 ? "VENDA" : "--"),
                                   SpreadAtualPts());
   g_CorStatus      = clrDeepSkyBlue;
}

//--- PAINEL COCKPIT NO CANTO SUPERIOR DIREITO ------------------------
void CriarElemento(string nome, ENUM_OBJECT tipo, int xDist, int yDist, int w, int h, string txt, color bg, color fg, int fs = 8)
{
   string obj = P + nome;
   if(ObjectFind(0, obj) < 0) ObjectCreate(0, obj, tipo, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
   ObjectSetInteger(0, obj, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
   ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, xDist);
   ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, yDist);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, obj, OBJPROP_YSIZE, h);
   ObjectSetString(0, obj, OBJPROP_TEXT, txt);
   ObjectSetString(0, obj, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, obj, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, obj, OBJPROP_BORDER_COLOR, C'70,80,95');
   ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, obj, OBJPROP_ZORDER, 200);
}

void DesenharPainelSuperiorDireito()
{
   int W = 285;
   int X = InpOffsetX;
   int Y = InpOffsetY;

   // Cabecalho sempre visivel
   CriarElemento("BG_TOP", OBJ_RECTANGLE_LABEL, X, Y, W, 28, "", C'18,22,30', clrWhite);
   CriarElemento("LBL_TIT", OBJ_LABEL, X + 55, Y + 6, 220, 18, "MATRIOSHKA V21 COCKPIT", clrGold, clrGold, 9);
   CriarElemento("BTN_MIN", OBJ_BUTTON, X + 5, Y + 4, 24, 20, g_Minimizado ? "+" : "-", C'45,50,60', clrWhite, 9);
   CriarElemento("BTN_ONOFF", OBJ_BUTTON, X + 32, Y + 4, 48, 20, g_RoboAtivo ? "ON" : "OFF",
                 g_RoboAtivo ? C'20,140,70' : C'180,40,40', clrWhite, 8);

   if(g_Minimizado) {
      // Esconde corpo se minimizado
      for(int i = ObjectsTotal(0) - 1; i >= 0; i--) {
         string nm = ObjectName(0, i);
         if(StringFind(nm, P) == 0 && nm != P+"BG_TOP" && nm != P+"LBL_TIT" && nm != P+"BTN_MIN" && nm != P+"BTN_ONOFF")
            ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, -500);
      }
      return;
   }

   int H = 285;
   CriarElemento("BG_BODY", OBJ_RECTANGLE_LABEL, X, Y + 28, W, H, "", C'12,15,22', clrWhite);

   // Bloco 1: Status e O que esta acontecendo
   CriarElemento("LBL_SETUP", OBJ_LABEL, X + 10, Y + 36, W - 20, 18, g_SetupAtivoNome, g_CorStatus, g_CorStatus, 8);
   CriarElemento("LBL_MOTIVO", OBJ_LABEL, X + 10, Y + 52, W - 20, 18, g_MotivoStatus, clrSilver, clrSilver, 8);

   double lucro = LucroAbertoTotal();
   string finTxt = StringFormat("Pos: %d/%d | Lucro: $%.2f", ContarPosicoes(), InpMaxPosicoes, lucro);
   CriarElemento("LBL_FIN", OBJ_LABEL, X + 10, Y + 70, W - 20, 18, finTxt, lucro >= 0 ? clrLime : clrTomato, lucro >= 0 ? clrLime : clrTomato, 9);

   // Bloco 2: Setups Nativos (Botoes de Ligar/Desligar)
   CriarElemento("LBL_S1", OBJ_LABEL, X + 10, Y + 94, W - 20, 16, "--- SETUPS & FILTROS ---", C'120,130,150', C'120,130,150', 7);
   
   color cOn = C'25,110,65', cOff = C'45,50,60';
   CriarElemento("BTN_FVG", OBJ_BUTTON, X + 146, Y + 110, 130, 22, g_UseSweepFVG ? "SWEEP+FVG: ON" : "SWEEP+FVG: OFF", g_UseSweepFVG ? cOn : cOff, clrWhite);
   CriarElemento("BTN_BRK", OBJ_BUTTON, X + 10,  Y + 110, 130, 22, g_UseBreaker  ? "BREAKER: ON"   : "BREAKER: OFF",   g_UseBreaker  ? cOn : cOff, clrWhite);
   
   CriarElemento("BTN_FIB", OBJ_BUTTON, X + 146, Y + 136, 130, 22, g_UseFiboSR   ? "FIBO 61.8: ON" : "FIBO 61.8: OFF", g_UseFiboSR   ? cOn : cOff, clrWhite);
   CriarElemento("BTN_MTF", OBJ_BUTTON, X + 10,  Y + 136, 130, 22, g_UseMTF      ? "FILTRO H1: ON" : "FILTRO H1: OFF", g_UseMTF      ? cOn : cOff, clrWhite);

   CriarElemento("BTN_10S", OBJ_BUTTON, X + 146, Y + 162, 130, 22, g_UseMicro10s ? "TIMING 10s: ON": "TIMING 10s: OFF",g_UseMicro10s ? cOn : cOff, clrWhite);
   CriarElemento("BTN_HDG", OBJ_BUTTON, X + 10,  Y + 162, 130, 22, g_HedgeMode   ? "HEDGE C/V: ON" : "HEDGE C/V: OFF", g_HedgeMode   ? cOn : cOff, clrWhite);

   // Bloco 3: Controle de Lote e Execucao Manual
   CriarElemento("LBL_S2", OBJ_LABEL, X + 10, Y + 190, W - 20, 16, "--- EXECUCAO MANUAL & GESTAO ---", C'120,130,150', C'120,130,150', 7);

   CriarElemento("BTN_LM",  OBJ_BUTTON, X + 236, Y + 206, 40, 22, "L-", C'45,50,60', clrWhite);
   CriarElemento("BTN_LV",  OBJ_BUTTON, X + 146, Y + 206, 86, 22, "Lote: " + DoubleToString(g_LoteAtual, 2), C'30,35,45', clrGold);
   CriarElemento("BTN_LP",  OBJ_BUTTON, X + 102, Y + 206, 40, 22, "L+", C'45,50,60', clrWhite);
   CriarElemento("BTN_BE",  OBJ_BUTTON, X + 10,  Y + 206, 88, 22, "0x0 (BE)", C'30,90,140', clrWhite);

   CriarElemento("BTN_BUY",  OBJ_BUTTON, X + 146, Y + 234, 130, 26, "COMPRAR AGORA", C'20,135,65', clrWhite, 8);
   CriarElemento("BTN_SELL", OBJ_BUTTON, X + 10,  Y + 234, 130, 26, "VENDER AGORA",  C'185,40,45', clrWhite, 8);

   // Bloco 4: Botao de Emergencia / Encerramento (Estilo Lotus)
   CriarElemento("BTN_CLOSEALL", OBJ_BUTTON, X + 10, Y + 266, W - 20, 24, "ZERAR TODAS AS ORDENS (PANICO)", C'130,25,25', clrWhite, 8);
}

//--- EVENTOS DE CLIQUE NOS BOTOES -----------------------------------
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   if(StringFind(sparam, P) != 0) return;

   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   string btn = StringSubstr(sparam, StringLen(P));

   if(btn == "BTN_MIN")   g_Minimizado = !g_Minimizado;
   else if(btn == "BTN_ONOFF") {
      g_RoboAtivo = !g_RoboAtivo;
      if(!g_RoboAtivo) FecharTodasPosicoes(); // Estilo Lotus: desliga e protege
   }
   else if(btn == "BTN_FVG") g_UseSweepFVG = !g_UseSweepFVG;
   else if(btn == "BTN_BRK") g_UseBreaker  = !g_UseBreaker;
   else if(btn == "BTN_FIB") g_UseFiboSR   = !g_UseFiboSR;
   else if(btn == "BTN_MTF") g_UseMTF      = !g_UseMTF;
   else if(btn == "BTN_10S") g_UseMicro10s = !g_UseMicro10s;
   else if(btn == "BTN_HDG") g_HedgeMode   = !g_HedgeMode;
   else if(btn == "BTN_LM")  g_LoteAtual   = NormLote(g_LoteAtual - SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
   else if(btn == "BTN_LP")  g_LoteAtual   = NormLote(g_LoteAtual + SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
   else if(btn == "BTN_BE")  MoverParaBreakevenAgora();
   else if(btn == "BTN_BUY") ExecutarOrdem(true, "MANUAL");
   else if(btn == "BTN_SELL")ExecutarOrdem(false, "MANUAL");
   else if(btn == "BTN_CLOSEALL") {
      FecharTodasPosicoes();
      g_MotivoStatus = "TODAS AS POSICOES ZERADAS!";
   }

   DesenharPainelSuperiorDireito();
   ChartRedraw();
}

//--- CICLO PRINCIPAL DO ROBO ----------------------------------------
int OnInit()
{
   if(!LicencaEContaOk()) { Alert("Licenca expirada ou conta nao autorizada!"); return INIT_FAILED; }
   g_LoteAtual = NormLote(InpLoteInicial);
   
   // Deixa o grafico limpo e visivel
   ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
   ChartSetInteger(0, CHART_SHIFT, true);
   
   AtualizarTendenciaMacro();
   EscanearSetupsMercado();
   PlotarSetupsNoGrafico();
   DesenharPainelSuperiorDireito();
   
   EventSetMillisecondTimer(400);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, P);
   ChartRedraw();
}

void OnTick()
{
   AtualizarMicro10s();
   GerenciarPosicoes();
   ProcessarAutomacao();

   datetime bAtual = iTime(_Symbol, InpTF_Exec, 0);
   if(bAtual != g_UltimaBarra) {
      g_UltimaBarra = bAtual;
      AtualizarTendenciaMacro();
      EscanearSetupsMercado();
      PlotarSetupsNoGrafico();
   }
}

void OnTimer()
{
   DesenharPainelSuperiorDireito();
   ChartRedraw();
}
//+------------------------------------------------------------------+