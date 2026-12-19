//+------------------------------------------------------------------+
//|                  MATRIOSHKA_SMC_MISTO_V22.1_13DEZ26.mq5          |
//|                        Copyright 2026, Fabiano Correia P. M.     |
//|  Cockpit + Estrutura Validada + Oferta/Demanda + Lista de Setups |
//|  Estrategia base: "3 etapas" (Felipe Amorim)                     |
//|    1) Estrutura: fundo/topo so validam se romperem o extremo     |
//|       oposto; tendencia so muda quando o extremo valido rompe.   |
//|    2) Zonas: demanda em alta / oferta em baixa, marcadas pela    |
//|       maxima e minima do candle ANTERIOR ao impulso.             |
//|    3) Risco:Retorno minimo 2,5 (invalida o setup se menor).      |
//+------------------------------------------------------------------+
#property copyright "Fabiano Correia Pires Monteiro - V22.1 Cockpit"
#property link      "https://www.mql5.com"
#property version   "22.10"
#property description "Estrutura validada + Oferta/Demanda + RR>=2.5 + lista de setups na entrada"

#include <Trade\Trade.mqh>

//--- INPUTS DE IDENTIDADE E RISCO -----------------------------------
input group "=== IDENTIDADE E CONTA ==="
input ulong    InpMagic          = 20261213;
input long     InpContaPermitida = 0;          // 0 = Qualquer conta
input datetime InpLicencaExpira  = D'2027.06.01 00:00';

input group "=== GESTAO DE RISCO (MERCADO REAL) ==="
input double   InpLoteInicial    = 0.01;
input double   InpAlvoUSD        = 10.0;       // Take Profit em USD
input double   InpStopUSD        = 4.0;        // Stop Loss em USD (trava maxima por ordem)
input double   InpRRmin          = 2.5;        // Risco:Retorno minimo (estrategia: > 2,5)
input int      InpMaxPosicoes    = 3;          // Maximo de ordens simultaneas
input bool     InpPermitirHedge  = true;       // Permite Compra e Venda juntas
input double   InpMaxSpreadPts   = 150;        // Trava de spread maximo (pontos)
input int      InpSlippage       = 50;

input group "=== PROTECAO DE LUCRO (TRAILING / BE) ==="
input double   InpGatilhoBE_USD  = 2.50;       // Lucro p/ puxar Stop p/ Zero (BE)
input double   InpMetaDisparoUSD = 5.00;       // Lucro p/ armar Trava Movel
input double   InpRecuoTravaUSD  = 1.50;       // Recuo maximo apos armar meta
input double   InpPerdaMaxDiaUSD = 30.0;       // Stop Diario (realizado + flutuante)

input group "=== TIMEFRAMES E SETUPS NATIVOS ==="
input ENUM_TIMEFRAMES InpTF_Macro = PERIOD_H1; // Tendencia Maior (Alinhamento MTF)
input ENUM_TIMEFRAMES InpTF_Exec  = PERIOD_M5; // Grafico de Execucao e Plotagem
input int      InpPivoLookback   = 5;          // Barras p/ identificar Topos/Fundos
input double   InpFiboMin        = 50.0;       // Zona de Ouro Fibo Min (%)
input double   InpFiboMax        = 61.8;       // Zona de Ouro Fibo Max (%)
input int      InpSegundosMicro  = 10;         // Janela do timing de 10s

input group "=== ESTRATEGIA: ESTRUTURA + OFERTA/DEMANDA ==="
input bool     InpUsarEstrategiaFA    = true;  // Ligar estrutura + oferta/demanda
input int      InpBarrasEstrutura     = 2;     // Barras de cada lado p/ validar pivo
input int      InpATRPeriodo          = 14;    // Periodo do ATR (forca do impulso)
input double   InpImpulsoFatorATR     = 1.2;   // Impulso = corpo > fator x ATR
input double   InpBufferZonaPts       = 20;    // Buffer do SL fora da zona (pontos)
input bool     InpFiltrarRRnaZona     = true;  // So aceitar setup com RR >= InpRRmin
input bool     InpMicroExigeAlinhamento = true;// Timing 10s precisa estar a favor
input int      InpMaxSetupsLista      = 4;     // Linhas da lista de setups no painel
input bool     InpLogSetupArquivo     = true;  // Gravar setups em MQL5\Files\MST22_Setups.csv

input group "=== POSICAO DO PAINEL ==="
input int      InpPainelX        = 12;         // Distancia da borda esquerda
input int      InpPainelY        = 28;         // Distancia do topo

//--- GLOBAIS --------------------------------------------------------
CTrade   trade;
string   P = "MST22_" + IntegerToString(ChartID()) + "_";

bool     g_RoboAtivo      = true;
bool     g_Minimizado     = false;
bool     g_UseMTF         = true;
bool     g_UseSweepFVG    = true;
bool     g_UseBreaker     = true;
bool     g_UseFiboSR      = true;
bool     g_UseMicro10s    = true;
bool     g_HedgeMode      = true;

double   g_LoteAtual      = 0.01;
int      g_MacroDir       = 0;
int      g_Micro10sDir    = 0;
int      g_TendEstrutura  = 0;      // 1 alta, -1 baixa, 0 indefinida
double   g_TopoValido     = 0.0;    // ultimo topo confirmado (alvo de compra)
double   g_FundoValido    = 0.0;    // ultimo fundo confirmado (alvo de venda)
string   g_SetupAtivoNome = "BUSCANDO PADRAO...";
string   g_MotivoStatus   = "Monitorando liquidez...";
color    g_CorStatus      = clrSilver;

struct ZonaSMC
{
   string   tipo;
   double   topo;
   double   fundo;
   double   alvo;
   double   stop;
   double   rr;
   datetime inicio;
   bool     valida;
};
ZonaSMC g_Zonas[];

struct SetupLog
{
   datetime hora;
   string   tipo;
   double   entrada;
   double   sl;
   double   tp;
   double   rr;
   double   lote;
   ulong    ticket;
};
SetupLog g_SetupsLog[];

double   g_PicoLucro       = 0.0;
bool     g_MetaArmada      = false;
datetime g_UltimaBarra     = 0;

datetime g_DiaRef          = 0;
bool     g_DiaBloqueado    = false;
datetime g_UltResultHora   = 0;
double   g_UltResult       = 0.0;

string   g_Setas[];

//--- FUNCOES AUXILIARES DE MERCADO REAL -----------------------------
bool LicencaEContaOk()
{
   if(TimeCurrent() > InpLicencaExpira) return false;
   if(InpContaPermitida > 0 && AccountInfoInteger(ACCOUNT_LOGIN) != InpContaPermitida) return false;
   return true;
}

bool TerminalTradingOk()
{
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return false;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))           return false;
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))   return false;
   if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))    return false;
   if(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) != SYMBOL_TRADE_MODE_FULL) return false;
   return true;
}

double TickSize()
{
   double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0) tick = _Point;
   return tick;
}

// Distancia minima exigida pelo servidor (stops/freeze) + 1 tick
double DistanciaMinima()
{
   double stops  = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double freeze = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * _Point;
   return MathMax(stops, freeze) + TickSize();
}

double NormalizarPreco(double preco)
{
   double tick = TickSize();
   return NormalizeDouble(MathRound(preco / tick) * tick, _Digits);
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

// Converte um valor em USD na distancia de preco correspondente
double CalcDistUSD(double lote, double usd)
{
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0 || ts <= 0 || lote <= 0 || usd <= 0) return 0;
   return (usd / (lote * tv)) * ts;
}

int ContarPosicoes(int tipo = -1)
{
   int c = 0;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;
      if(tipo == -1 || PositionGetInteger(POSITION_TYPE) == tipo) c++;
   }
   return c;
}

double LucroAbertoTotal()
{
   double lucro = 0;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;
      lucro += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
   return lucro;
}

// Resultado do dia: deals fechados + posicoes abertas (cache de 5s)
double ResultadoDia()
{
   datetime agora = TimeCurrent();
   if(g_UltResultHora > 0 && agora - g_UltResultHora < 5) return g_UltResult;

   double total = LucroAbertoTotal();
   datetime ini = StringToTime(TimeToString(agora, TIME_DATE));

   if(HistorySelect(ini, agora + 60))
   {
      int nd = HistoryDealsTotal();
      for(int i = 0; i < nd; i++)
      {
         ulong dt = HistoryDealGetTicket(i);
         if(dt == 0) continue;
         if(HistoryDealGetString(dt, DEAL_SYMBOL) != _Symbol) continue;
         if(HistoryDealGetInteger(dt, DEAL_MAGIC) != (long)InpMagic) continue;
         total += HistoryDealGetDouble(dt, DEAL_PROFIT)
                + HistoryDealGetDouble(dt, DEAL_SWAP)
                + HistoryDealGetDouble(dt, DEAL_COMMISSION);
      }
   }

   g_UltResultHora = agora;
   g_UltResult     = total;
   return total;
}

int LinhasLog()
{
   return (InpMaxSetupsLista > 0 ? InpMaxSetupsLista : 1);
}

string Encurtar(string txt, int maxCar)
{
   if(StringLen(txt) <= maxCar) return txt;
   return StringSubstr(txt, 0, maxCar - 2) + "..";
}

string TFparaTexto(ENUM_TIMEFRAMES tf)
{
   switch(tf)
   {
      case PERIOD_M1:  return "M1";
      case PERIOD_M5:  return "M5";
      case PERIOD_M15: return "M15";
      case PERIOD_M30: return "M30";
      case PERIOD_H1:  return "H1";
      case PERIOD_H4:  return "H4";
      case PERIOD_D1:  return "D1";
      case PERIOD_W1:  return "W1";
      default:         return EnumToString(tf);
   }
}

//--- ANALISE 1: ALINHAMENTO MACRO (MTF) -----------------------------
void AtualizarTendenciaMacro()
{
   double close[];
   ArraySetAsSeries(close, true);
   if(CopyClose(_Symbol, InpTF_Macro, 0, 55, close) < 55) { g_MacroDir = 0; return; }

   double ema21 = close[50], ema50 = close[50];
   double k21 = 2.0 / 22.0, k50 = 2.0 / 51.0;
   for(int i = 49; i >= 0; i--)
   {
      ema21 = close[i] * k21 + ema21 * (1.0 - k21);
      ema50 = close[i] * k50 + ema50 * (1.0 - k50);
   }

   if(close[0] > ema21 && ema21 > ema50)      g_MacroDir = 1;
   else if(close[0] < ema21 && ema21 < ema50) g_MacroDir = -1;
   else                                       g_MacroDir = 0;
}

//--- ANALISE 2: TIMING MICRO (janela de InpSegundosMicro) -----------
void AtualizarMicro10s()
{
   datetime agora = TimeCurrent();
   MqlTick ticks[];
   int qtd = CopyTicksRange(_Symbol, ticks, COPY_TICKS_INFO,
                            (ulong)(agora - InpSegundosMicro * 3) * 1000,
                            (ulong)agora * 1000);
   if(qtd < 4) { g_Micro10sDir = 0; return; }

   double pIni = ticks[0].bid > 0 ? ticks[0].bid : ticks[0].last;
   double pFim = ticks[qtd - 1].bid > 0 ? ticks[qtd - 1].bid : ticks[qtd - 1].last;
   if(pIni <= 0 || pFim <= 0) { g_Micro10sDir = 0; return; }

   if(pFim > pIni + _Point * 2)      g_Micro10sDir = 1;
   else if(pFim < pIni - _Point * 2) g_Micro10sDir = -1;
   else                              g_Micro10sDir = 0;
}

//--- ANALISE 3: ESTRUTURA DE MERCADO (regra do fundo/topo valido) ---
void AtualizarEstrutura()
{
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, InpTF_Exec, 0, 220, r);
   int k = (InpBarrasEstrutura > 0 ? InpBarrasEstrutura : 1);
   if(n < k * 4 + 12) { g_TendEstrutura = 0; return; }

   double sh1 = 0, sh2 = 0, sl1 = 0, sl2 = 0;

   for(int i = k + 1; i < n - k - 1 && i < 180; i++)
   {
      bool isH = true, isL = true;
      for(int j = 1; j <= k; j++)
      {
         if(r[i].high <= r[i - j].high || r[i].high <= r[i + j].high) isH = false;
         if(r[i].low  >= r[i - j].low  || r[i].low  >= r[i + j].low)  isL = false;
      }
      if(isH)
      {
         if(sh1 == 0) sh1 = r[i].high;
         else if(sh2 == 0) sh2 = r[i].high;
      }
      if(isL)
      {
         if(sl1 == 0) sl1 = r[i].low;
         else if(sl2 == 0) sl2 = r[i].low;
      }
      if(sh1 > 0 && sh2 > 0 && sl1 > 0 && sl2 > 0) break;
   }

   if(sh1 <= 0 || sl1 <= 0) { g_TendEstrutura = 0; return; }

   g_TopoValido  = sh1;
   g_FundoValido = sl1;

   // Regra: a tendencia so muda quando o extremo valido e rompido
   int tend = g_TendEstrutura;
   double c = r[1].close;

   if(c > sh1)      tend = 1;
   else if(c < sl1) tend = -1;
   else if(tend == 0 && sh2 > 0 && sl2 > 0)
   {
      if(sh1 > sh2 && sl1 > sl2)      tend = 1;
      else if(sh1 < sh2 && sl1 < sl2) tend = -1;
   }
   g_TendEstrutura = tend;
}

double ATRcurto(int periodo)
{
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, InpTF_Exec, 0, periodo + 2, r) < periodo + 1) return 0;

   double soma = 0;
   for(int i = 1; i <= periodo; i++) soma += (r[i].high - r[i].low);
   return soma / periodo;
}

//--- HELPERS DE ZONA ------------------------------------------------
bool ZonaEhCompra(const string tipo)
{
   if(StringFind(tipo, "DEMANDA") >= 0) return true;
   if(StringFind(tipo, "OFERTA")  >= 0) return false;
   return (StringFind(tipo, "BUY") >= 0);
}

color CorDoSetup(const string tipo)
{
   if(StringFind(tipo, "FIBO") >= 0) return C'224,179,74';
   return ZonaEhCompra(tipo) ? C'25,169,116' : C'217,59,75';
}

//--- ANALISE 4: SETUPS (ESTRUTURA/OFERTA-DEMANDA + SMC) -------------
void EscanearSetupsMercado()
{
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, InpTF_Exec, 0, 120, r);
   if(n < 60) return;

   for(int i = ArraySize(g_Zonas) - 1; i >= 0; i--)
      if(!g_Zonas[i].valida) ArrayRemove(g_Zonas, i, 1);

   AtualizarEstrutura();

   double atr = ATRcurto(InpATRPeriodo > 1 ? InpATRPeriodo : 2);
   double buf = InpBufferZonaPts * _Point;

   double sh = 0, sl = DBL_MAX;
   for(int i = (InpPivoLookback > 1 ? InpPivoLookback : 3); i < 40; i++)
   {
      if(r[i].high > sh) sh = r[i].high;
      if(r[i].low  < sl) sl = r[i].low;
   }
   if(sl == DBL_MAX) return;

   double alvoCompra = (g_TopoValido  > 0 ? g_TopoValido  : sh);
   double alvoVenda  = (g_FundoValido > 0 ? g_FundoValido : sl);
   double precoAtual = r[1].close;

   //--- ETAPA 1+2 DA ESTRATEGIA: zonas de oferta e demanda ----------
   if(InpUsarEstrategiaFA && atr > 0)
   {
      for(int i = 3; i < 60; i++)
      {
         if(r[i].high <= r[i].low) continue;

         double corpo = MathAbs(r[i - 1].close - r[i - 1].open);
         if(corpo < atr * InpImpulsoFatorATR) continue;

         bool impulsoAlta = (r[i - 1].close > r[i - 1].open);
         double topoZ  = r[i].high;      // candle ANTERIOR ao impulso
         double fundoZ = r[i].low;
         double distZ  = topoZ - fundoZ;
         if(distZ <= 0 || distZ > atr * 6) continue;   // zona gigante = ruido

         if(impulsoAlta && g_TendEstrutura > 0)
         {
            double stopZ = fundoZ - buf;
            double rr    = (alvoCompra - topoZ) / MathMax(topoZ - stopZ, _Point);
            if(alvoCompra > topoZ && precoAtual > topoZ &&
               (!InpFiltrarRRnaZona || rr >= InpRRmin))
               AdicionarZona("DEMANDA", topoZ, fundoZ, alvoCompra, stopZ, r[i].time, rr);
         }

         if(!impulsoAlta && g_TendEstrutura < 0)
         {
            double stopZ = topoZ + buf;
            double rr    = (fundoZ - alvoVenda) / MathMax(stopZ - fundoZ, _Point);
            if(alvoVenda < fundoZ && precoAtual < fundoZ &&
               (!InpFiltrarRRnaZona || rr >= InpRRmin))
               AdicionarZona("OFERTA", topoZ, fundoZ, alvoVenda, stopZ, r[i].time, rr);
         }
      }
   }

   //--- SETUP SWEEP + FVG -------------------------------------------
   if(g_UseSweepFVG)
   {
      bool varreuFundo = (r[2].low < sl || r[3].low < sl) && r[1].close > sl;
      if(varreuFundo && r[1].low > r[3].high + _Point * 5)
      {
         double topoZ = r[1].low, fundoZ = r[3].high;
         double stopZ = r[2].low - buf;
         double rr    = (sh - topoZ) / MathMax(topoZ - stopZ, _Point);
         if(!InpFiltrarRRnaZona || rr >= InpRRmin)
            AdicionarZona("FVG_BUY", topoZ, fundoZ, sh, stopZ, r[2].time, rr);
      }
      bool varreuTopo = (r[2].high > sh || r[3].high > sh) && r[1].close < sh;
      if(varreuTopo && r[1].high < r[3].low - _Point * 5)
      {
         double topoZ = r[3].low, fundoZ = r[1].high;
         double stopZ = r[2].high + buf;
         double rr    = (fundoZ - sl) / MathMax(stopZ - fundoZ, _Point);
         if(!InpFiltrarRRnaZona || rr >= InpRRmin)
            AdicionarZona("FVG_SELL", topoZ, fundoZ, sl, stopZ, r[2].time, rr);
      }
   }

   //--- SETUP BREAKER BLOCK -----------------------------------------
   if(g_UseBreaker)
   {
      if(r[3].close < r[3].open && r[2].low < r[3].low && r[1].close > r[3].high &&
         (r[1].close - r[1].open) > (r[3].open - r[3].close) * 1.3)
      {
         double topoZ = r[3].high, fundoZ = r[3].low;
         double stopZ = r[2].low - buf;
         double rr    = (sh - topoZ) / MathMax(topoZ - stopZ, _Point);
         if(!InpFiltrarRRnaZona || rr >= InpRRmin)
            AdicionarZona("BRK_BUY", topoZ, fundoZ, sh, stopZ, r[3].time, rr);
      }
      if(r[3].close > r[3].open && r[2].high > r[3].high && r[1].close < r[3].low &&
         (r[1].open - r[1].close) > (r[3].close - r[3].open) * 1.3)
      {
         double topoZ = r[3].high, fundoZ = r[3].low;
         double stopZ = r[2].high + buf;
         double rr    = (fundoZ - sl) / MathMax(stopZ - fundoZ, _Point);
         if(!InpFiltrarRRnaZona || rr >= InpRRmin)
            AdicionarZona("BRK_SELL", topoZ, fundoZ, sl, stopZ, r[3].time, rr);
      }
   }

   //--- SETUP FIBONACCI (zona de ouro) ------------------------------
   if(g_UseFiboSR && sh > sl)
   {
      // a favor da estrutura: compra so em alta, venda so em baixa
      if(g_TendEstrutura >= 0)
      {
         double fib50  = sh - (sh - sl) * (InpFiboMin / 100.0);
         double fib618 = sh - (sh - sl) * (InpFiboMax / 100.0);
         double topoZ  = MathMax(fib50, fib618), fundoZ = MathMin(fib50, fib618);
         double rr     = (sh - topoZ) / MathMax(topoZ - sl, _Point);
         if(!InpFiltrarRRnaZona || rr >= InpRRmin)
            AdicionarZona("FIBO_BUY", topoZ, fundoZ, sh, sl - buf, r[3].time, rr);
      }
      if(g_TendEstrutura <= 0)
      {
         double fib50  = sl + (sh - sl) * (InpFiboMin / 100.0);
         double fib618 = sl + (sh - sl) * (InpFiboMax / 100.0);
         double topoZ  = MathMax(fib50, fib618), fundoZ = MathMin(fib50, fib618);
         double rr     = (fundoZ - sl) / MathMax(sh - fundoZ, _Point);
         if(!InpFiltrarRRnaZona || rr >= InpRRmin)
            AdicionarZona("FIBO_SELL", topoZ, fundoZ, sl, sh + buf, r[3].time, rr);
      }
   }
}

void AdicionarZona(string tipo, double topo, double fundo, double alvo, double stop,
                   datetime t, double rr)
{
   if(topo <= fundo || alvo <= 0 || stop <= 0) return;

   for(int i = 0; i < ArraySize(g_Zonas); i++)
   {
      if(g_Zonas[i].tipo == tipo &&
         MathAbs(g_Zonas[i].topo  - topo)  < _Point * 20 &&
         MathAbs(g_Zonas[i].fundo - fundo) < _Point * 20) return;
   }

   if(ArraySize(g_Zonas) >= 8) ArrayRemove(g_Zonas, 0, 1);

   int s = ArraySize(g_Zonas);
   ArrayResize(g_Zonas, s + 1);
   g_Zonas[s].tipo   = tipo;
   g_Zonas[s].topo   = topo;
   g_Zonas[s].fundo  = fundo;
   g_Zonas[s].alvo   = alvo;
   g_Zonas[s].stop   = stop;
   g_Zonas[s].rr     = rr;
   g_Zonas[s].inicio = t;
   g_Zonas[s].valida = true;
}

//--- PLOTAGEM NO GRAFICO REAL DO METATRADER 5 -----------------------
void PlotarSetupsNoGrafico()
{
   datetime tFim = TimeCurrent() + PeriodSeconds(InpTF_Exec) * 8;

   for(int i = 0; i < ArraySize(g_Zonas); i++)
   {
      if(!g_Zonas[i].valida) continue;

      string zName = P + "ZONA_" + IntegerToString(i);
      string lName = P + "LBLZ_" + IntegerToString(i);
      color  cor   = CorDoSetup(g_Zonas[i].tipo);

      if(ObjectFind(0, zName) < 0)
      {
         ObjectCreate(0, zName, OBJ_RECTANGLE, 0, g_Zonas[i].inicio, g_Zonas[i].topo,
                      tFim, g_Zonas[i].fundo);
         ObjectSetInteger(0, zName, OBJPROP_FILL, true);
         ObjectSetInteger(0, zName, OBJPROP_BACK, true);
         ObjectSetInteger(0, zName, OBJPROP_SELECTABLE, false);
      }
      ObjectMove(0, zName, 0, g_Zonas[i].inicio, g_Zonas[i].topo);
      ObjectMove(0, zName, 1, tFim, g_Zonas[i].fundo);
      ObjectSetInteger(0, zName, OBJPROP_COLOR, cor);

      if(ObjectFind(0, lName) < 0)
      {
         ObjectCreate(0, lName, OBJ_TEXT, 0, tFim, g_Zonas[i].topo);
         ObjectSetString(0, lName, OBJPROP_FONT, "Segoe UI");
         ObjectSetInteger(0, lName, OBJPROP_FONTSIZE, 8);
      }
      ObjectMove(0, lName, 0, tFim, g_Zonas[i].topo);
      ObjectSetString(0, lName, OBJPROP_TEXT, " " + g_Zonas[i].tipo +
                      "  RR " + DoubleToString(g_Zonas[i].rr, 1));
      ObjectSetInteger(0, lName, OBJPROP_COLOR, cor);
   }

   // remove zonas/fantasmas de indices que nao existem mais
   for(int i = ArraySize(g_Zonas); i < ArraySize(g_Zonas) + 10; i++)
   {
      ObjectDelete(0, P + "ZONA_" + IntegerToString(i));
      ObjectDelete(0, P + "LBLZ_" + IntegerToString(i));
   }
}

//--- SETAS DE ENTRADA COM LIMPEZA -----------------------------------
void PlotarSetaEntrada(bool compra, double preco, string setupNome)
{
   string nm  = P + "ENT_" + IntegerToString((int)(TimeCurrent() % 100000)) + "_" +
                IntegerToString(GetTickCount() % 10000);
   string txt = nm + "_TXT";

   if(!ObjectCreate(0, nm, compra ? OBJ_ARROW_BUY : OBJ_ARROW_SELL, 0, TimeCurrent(), preco))
      return;
   ObjectSetInteger(0, nm, OBJPROP_COLOR, compra ? clrLime : clrRed);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);

   ObjectCreate(0, txt, OBJ_TEXT, 0, TimeCurrent(),
                compra ? preco - _Point * 25 : preco + _Point * 25);
   ObjectSetString(0, txt, OBJPROP_TEXT, " " + setupNome);
   ObjectSetString(0, txt, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, txt, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, txt, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, txt, OBJPROP_SELECTABLE, false);

   int q = ArraySize(g_Setas);
   if(q >= 24)
   {
      ObjectDelete(0, g_Setas[0]);
      ObjectDelete(0, g_Setas[0] + "_TXT");
      for(int i = 0; i < q - 1; i++) g_Setas[i] = g_Setas[i + 1];
      q--;
      ArrayResize(g_Setas, q);
   }
   q = ArraySize(g_Setas);
   ArrayResize(g_Setas, q + 1);
   g_Setas[q] = nm;
}

//--- LISTA DE SETUPS (PAINEL + LOG + CSV) ---------------------------
void GravarSetupCSV(string tipo, double entrada, double sl, double tp, double rr, ulong tk)
{
   int h = FileOpen("MST22_Setups.csv", FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(h == INVALID_HANDLE) return;

   FileSeek(h, 0, SEEK_END);
   if(FileTell(h) == 0)
      FileWrite(h, "data", "tipo", "entrada", "sl", "tp", "rr", "lote", "ticket");

   FileWrite(h,
             TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS),
             tipo,
             DoubleToString(entrada, _Digits),
             DoubleToString(sl, _Digits),
             DoubleToString(tp, _Digits),
             DoubleToString(rr, 2),
             DoubleToString(g_LoteAtual, 2),
             IntegerToString((long)tk));
   FileClose(h);
}

void RegistrarSetup(string tipo, double entrada, double sl, double tp, double rr, ulong tk)
{
   int n = ArraySize(g_SetupsLog);
   if(n >= LinhasLog())
   {
      for(int i = 0; i < n - 1; i++) g_SetupsLog[i] = g_SetupsLog[i + 1];
      n--;
      ArrayResize(g_SetupsLog, n);
   }

   int idx = ArraySize(g_SetupsLog);
   ArrayResize(g_SetupsLog, idx + 1);
   g_SetupsLog[idx].hora    = TimeCurrent();
   g_SetupsLog[idx].tipo    = tipo;
   g_SetupsLog[idx].entrada = entrada;
   g_SetupsLog[idx].sl      = sl;
   g_SetupsLog[idx].tp      = tp;
   g_SetupsLog[idx].rr      = rr;
   g_SetupsLog[idx].lote    = g_LoteAtual;
   g_SetupsLog[idx].ticket  = tk;

   PrintFormat("[SETUP] %s | %s | entrada %s | SL %s | TP %s | RR %.2f | lote %.2f | ticket %s",
               TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES),
               tipo,
               DoubleToString(entrada, _Digits),
               DoubleToString(sl, _Digits),
               DoubleToString(tp, _Digits),
               rr, g_LoteAtual,
               IntegerToString((long)tk));

   if(InpLogSetupArquivo) GravarSetupCSV(tipo, entrada, sl, tp, rr, tk);
}

//--- EXECUCAO -------------------------------------------------------
bool ExecutarOrdem(bool compra, string setup, double slTec = 0, double tpTec = 0)
{
   if(!LicencaEContaOk())       { g_MotivoStatus = "LICENCA/CONTA BLOQUEADA";  g_CorStatus = clrTomato; return false; }
   if(!TerminalTradingOk())     { g_MotivoStatus = "TRADING BLOQUEADO NO MT5"; g_CorStatus = clrTomato; return false; }
   if(g_DiaBloqueado)           { g_MotivoStatus = "STOP DIARIO ATIVO";        g_CorStatus = clrTomato; return false; }
   if(SpreadAtualPts() > InpMaxSpreadPts) { g_MotivoStatus = "BLOQ: SPREAD ALTO";  g_CorStatus = clrOrange; return false; }
   if(ContarPosicoes() >= InpMaxPosicoes) { g_MotivoStatus = "BLOQ: MAX POSICOES"; g_CorStatus = clrOrange; return false; }

   if(!g_HedgeMode)
   {
      if(compra && ContarPosicoes(POSITION_TYPE_SELL) > 0) { g_MotivoStatus = "HEDGE OFF: TEM VENDA";  g_CorStatus = clrOrange; return false; }
      if(!compra && ContarPosicoes(POSITION_TYPE_BUY) > 0) { g_MotivoStatus = "HEDGE OFF: TEM COMPRA"; g_CorStatus = clrOrange; return false; }
   }

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0 || bid <= 0) { g_MotivoStatus = "SEM COTACAO"; return false; }

   double entry   = compra ? ask : bid;
   double distSL  = CalcDistUSD(g_LoteAtual, InpStopUSD);
   double distTP  = CalcDistUSD(g_LoteAtual, InpAlvoUSD);
   double minDist = DistanciaMinima();

   double sl, tp;
   if(slTec > 0 && tpTec > 0) { sl = slTec; tp = tpTec; }
   else
   {
      sl = compra ? entry - distSL : entry + distSL;
      tp = compra ? entry + distTP : entry - distTP;
   }

   // Trava de risco: nenhum stop tecnico pode passar de InpStopUSD
   if(distSL > 0 && MathAbs(entry - sl) > distSL)
      sl = compra ? entry - distSL : entry + distSL;

   // Lado correto do SL/TP
   if(compra && (sl >= entry || tp <= entry))  { g_MotivoStatus = "SL/TP INVALIDO (COMPRA)"; g_CorStatus = clrTomato; return false; }
   if(!compra && (sl <= entry || tp >= entry)) { g_MotivoStatus = "SL/TP INVALIDO (VENDA)";  g_CorStatus = clrTomato; return false; }

   // Distancia minima do servidor (stops level)
   if(MathAbs(entry - sl) < minDist)
   {
      g_MotivoStatus = StringFormat("STOP CURTO (min %.0f pts)", minDist / _Point);
      g_CorStatus    = clrOrange;
      return false;
   }

   // Etapa 3 da estrategia: RR minimo
   double rr = MathAbs(tp - entry) / MathAbs(entry - sl);
   if(InpRRmin > 0 && rr < InpRRmin)
   {
      g_MotivoStatus = StringFormat("RR %.2f < %.2f (descartado)", rr, InpRRmin);
      g_CorStatus    = clrOrange;
      return false;
   }

   sl = NormalizarPreco(sl);
   tp = NormalizarPreco(tp);

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   bool ok = compra ? trade.Buy(g_LoteAtual, _Symbol, 0.0, sl, tp, "M22:" + setup)
                    : trade.Sell(g_LoteAtual, _Symbol, 0.0, sl, tp, "M22:" + setup);
   long rc = (long)trade.ResultRetcode();

   if(ok && (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_PLACED ||
             rc == TRADE_RETCODE_DONE_PARTIAL))
   {
      ulong tk = trade.ResultOrder();
      g_SetupAtivoNome = (compra ? "COMPRA: " : "VENDA: ") + setup;
      g_MotivoStatus   = "ORDEM EXECUTADA!";
      g_CorStatus      = clrLime;

      RegistrarSetup(setup, entry, sl, tp, rr, tk);
      PlotarSetaEntrada(compra, entry, setup + " RR " + DoubleToString(rr, 1));
      return true;
   }

   g_MotivoStatus = StringFormat("ERRO %d %s", (int)rc, trade.ResultComment());
   g_CorStatus    = clrRed;
   PrintFormat("[ORDEM FALHOU] %s | %s | retcode %d | %s",
               compra ? "COMPRA" : "VENDA", setup, (int)rc, trade.ResultComment());
   return false;
}

//--- GESTAO ---------------------------------------------------------
void GerenciarPosicoes()
{
   datetime hoje = StringToTime(TimeToString(TimeCurrent(), TIME_DATE));
   if(hoje != g_DiaRef)
   {
      g_DiaRef        = hoje;
      g_DiaBloqueado  = false;
      g_PicoLucro     = 0;
      g_MetaArmada    = false;
      g_UltResultHora = 0;
   }

   double resultado = ResultadoDia();

   if(InpPerdaMaxDiaUSD > 0 && !g_DiaBloqueado && resultado <= -InpPerdaMaxDiaUSD)
   {
      FecharTodasPosicoes();
      g_DiaBloqueado = true;
      g_RoboAtivo    = false;
      g_MotivoStatus = "STOP DIARIO ATINGIDO (realizado+aberto)!";
      g_CorStatus    = clrTomato;
      PrintFormat("[STOP DIA] Resultado do dia %.2f USD. Robo pausado ate amanha.", resultado);
      return;
   }

   double lucroTotal = LucroAbertoTotal();
   if(ContarPosicoes() > 0)
   {
      if(lucroTotal > g_PicoLucro) g_PicoLucro = lucroTotal;

      if(!g_MetaArmada && lucroTotal >= InpMetaDisparoUSD)
      {
         g_MetaArmada   = true;
         g_MotivoStatus = "TRAVA DE LUCRO ARMADA!";
         g_CorStatus    = clrGold;
      }
      if(g_MetaArmada && lucroTotal <= (g_PicoLucro - InpRecuoTravaUSD))
      {
         FecharTodasPosicoes();
         g_MetaArmada   = false;
         g_PicoLucro    = 0;
         g_MotivoStatus = "LUCRO PROTEGIDO NO BOLSO!";
         g_CorStatus    = clrLime;
         return;
      }
   }
   else
   {
      g_PicoLucro  = 0;
      g_MetaArmada = false;
   }

   AplicarBreakeven();
}

void AplicarBreakeven()
{
   double minDist = DistanciaMinima();
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;

      if(PositionGetDouble(POSITION_PROFIT) < InpGatilhoBE_USD) continue;

      double openP = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl    = PositionGetDouble(POSITION_SL);
      double tp    = PositionGetDouble(POSITION_TP);
      long   tipo  = PositionGetInteger(POSITION_TYPE);

      double novoSL = 0;
      if(tipo == POSITION_TYPE_BUY)
      {
         novoSL = NormalizarPreco(openP + MathMax(minDist, 5 * _Point));
         if(sl > 0 && sl >= novoSL - 0.5 * _Point) continue;   // ja protegido
         if(bid - novoSL < minDist) continue;                  // violaria stops level
      }
      else
      {
         novoSL = NormalizarPreco(openP - MathMax(minDist, 5 * _Point));
         if(sl > 0 && sl <= novoSL + 0.5 * _Point) continue;
         if(novoSL - ask < minDist) continue;
      }

      if(trade.PositionModify(tk, novoSL, tp))
         PrintFormat("[BE] ticket %s SL -> %s",
                     IntegerToString((long)tk), DoubleToString(novoSL, _Digits));
   }
}

void FecharTodasPosicoes()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;
      trade.PositionClose(tk);
   }
}

void MoverParaBreakevenAgora()
{
   double minDist = DistanciaMinima();
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   int aplicados = 0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;

      double openP = PositionGetDouble(POSITION_PRICE_OPEN);
      double tp    = PositionGetDouble(POSITION_TP);
      long   tipo  = PositionGetInteger(POSITION_TYPE);
      double novoSL;

      if(tipo == POSITION_TYPE_BUY)
      {
         novoSL = NormalizarPreco(openP + MathMax(minDist, 5 * _Point));
         if(bid - novoSL < minDist) continue;
      }
      else
      {
         novoSL = NormalizarPreco(openP - MathMax(minDist, 5 * _Point));
         if(novoSL - ask < minDist) continue;
      }

      if(trade.PositionModify(tk, novoSL, tp)) aplicados++;
   }

   g_MotivoStatus = aplicados > 0 ? StringFormat("BREAKEVEN APLICADO (%d)", aplicados)
                                  : "BE NAO APLICADO (preco/stops level)";
   g_CorStatus    = aplicados > 0 ? clrLime : clrOrange;
}

//--- MOTOR DE DECISAO AUTOMATICA ------------------------------------
void ProcessarAutomacao()
{
   if(!g_RoboAtivo)
   {
      g_SetupAtivoNome = "ROBO PAUSADO (MANUAL)";
      g_MotivoStatus   = "Clique em ON para ativar";
      g_CorStatus      = clrOrange;
      return;
   }
   if(g_DiaBloqueado)
   {
      g_SetupAtivoNome = "STOP DIARIO";
      g_MotivoStatus   = "Aguardando o proximo dia";
      g_CorStatus      = clrTomato;
      return;
   }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid <= 0 || ask <= 0) return;

   bool motivoSetado = false;

   for(int i = ArraySize(g_Zonas) - 1; i >= 0; i--)
   {
      if(!g_Zonas[i].valida) continue;

      bool compra = ZonaEhCompra(g_Zonas[i].tipo);

      // Invalida zona violada
      if(compra && bid < g_Zonas[i].fundo - _Point * InpBufferZonaPts)
      { g_Zonas[i].valida = false; continue; }
      if(!compra && ask > g_Zonas[i].topo + _Point * InpBufferZonaPts)
      { g_Zonas[i].valida = false; continue; }

      bool dentro = compra ? (bid <= g_Zonas[i].topo && bid >= g_Zonas[i].fundo)
                           : (ask >= g_Zonas[i].fundo && ask <= g_Zonas[i].topo);
      if(!dentro) continue;

      // Etapa 3: se o RR com o stop tecnico nao fecha, o setup e descartado
      if(InpRRmin > 0)
      {
         double entryP   = compra ? ask : bid;
         double risco    = MathAbs(entryP - g_Zonas[i].stop);
         double riscoMax = CalcDistUSD(g_LoteAtual, InpStopUSD);
         if(riscoMax > 0 && risco > riscoMax) risco = riscoMax;
         double retorno  = MathAbs(g_Zonas[i].alvo - entryP);

         if(risco <= 0 || (retorno / risco) < InpRRmin)
         {
            g_Zonas[i].valida = false;
            g_MotivoStatus    = StringFormat("SETUP DESCARTADO: RR %.2f < %.2f",
                                             risco > 0 ? retorno / risco : 0.0, InpRRmin);
            g_CorStatus       = clrOrange;
            motivoSetado      = true;
            continue;
         }
      }

      g_SetupAtivoNome = StringFormat("NA ZONA: %s (RR %.1f)", g_Zonas[i].tipo, g_Zonas[i].rr);
      g_CorStatus      = clrGold;

      if(g_UseMTF && ((compra && g_MacroDir < 0) || (!compra && g_MacroDir > 0)))
      {
         g_MotivoStatus = "FILTRO MTF: contra a tendencia maior";
         motivoSetado   = true;
         continue;
      }

      if(g_UseMicro10s)
      {
         bool contra = compra ? (g_Micro10sDir < 0) : (g_Micro10sDir > 0);
         bool neutro = (g_Micro10sDir == 0);
         if(contra || (InpMicroExigeAlinhamento && neutro))
         {
            g_MotivoStatus = "AGUARDANDO GATILHO 10s...";
            motivoSetado   = true;
            continue;
         }
      }

      if(ExecutarOrdem(compra, g_Zonas[i].tipo, g_Zonas[i].stop, g_Zonas[i].alvo))
         g_Zonas[i].valida = false;

      return;
   }

   if(!motivoSetado)
   {
      g_SetupAtivoNome = StringFormat("MONITORANDO (%d ZONAS)", ArraySize(g_Zonas));
      g_MotivoStatus   = StringFormat("Estr:%s | H1:%s | 10s:%s | Spr:%.0f",
                                      g_TendEstrutura > 0 ? "ALTA" : (g_TendEstrutura < 0 ? "BAIXA" : "LATERAL"),
                                      g_MacroDir > 0 ? "ALTA" : (g_MacroDir < 0 ? "BAIXA" : "NEUTRO"),
                                      g_Micro10sDir > 0 ? "COMPRA" : (g_Micro10sDir < 0 ? "VENDA" : "--"),
                                      SpreadAtualPts());
      g_CorStatus      = clrDeepSkyBlue;
   }
}

//--- PAINEL COCKPIT -------------------------------------------------
void CriarElemento(string nome, ENUM_OBJECT tipo, int x, int y, int w, int h, string txt,
                   color bg, color fg, int fs = 8)
{
   string obj = P + nome;
   if(ObjectFind(0, obj) < 0) ObjectCreate(0, obj, tipo, 0, 0, 0);

   ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, obj, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, obj, OBJPROP_YSIZE, h);
   ObjectSetString(0, obj, OBJPROP_TEXT, txt);
   ObjectSetString(0, obj, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, obj, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, obj, OBJPROP_BORDER_COLOR, C'58,68,86');
   ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, obj, OBJPROP_ZORDER, 200);
   ObjectSetInteger(0, obj, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);
}

void CriarLabel(string nome, int x, int y, int w, int h, string txt, color fg, int fs = 8)
{
   string obj = P + nome;
   if(ObjectFind(0, obj) < 0) ObjectCreate(0, obj, OBJ_LABEL, 0, 0, 0);

   ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, obj, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, obj, OBJPROP_TEXT, txt);
   ObjectSetString(0, obj, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, obj, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, obj, OBJPROP_ZORDER, 201);
   ObjectSetInteger(0, obj, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);
}

void BarraProgresso(string nome, int x, int y, int w, int h, double pct, color cor)
{
   CriarElemento(nome + "_BG", OBJ_RECTANGLE_LABEL, x, y, w, h, "", C'30,38,50', clrNONE);
   double p = MathMax(0.0, MathMin(1.0, pct));
   int fill = (int)MathRound(w * p);
   if(fill < 0) fill = 0;
   CriarElemento(nome + "_FG", OBJ_RECTANGLE_LABEL, x, y, fill, h, "", cor, clrNONE);
}

void DesenharPainelCockpit()
{
   int W  = 300;
   int X  = InpPainelX;
   int Y  = InpPainelY;
   int BT = Y + 30;

   color corBg   = C'14,19,27';
   color corCard = C'20,27,38';
   color corTxt  = C'201,209,220';
   color corMudo = C'122,134,152';
   color corOuro = C'224,179,74';
   color corOk   = C'25,169,116';
   color corBad  = C'217,59,75';
   color corBtn  = C'34,43,58';

   // Cabecalho (sempre visivel)
   CriarElemento("BG_TOP", OBJ_RECTANGLE_LABEL, X, Y, W, 30, "", corCard, corTxt);
   CriarLabel("LBL_TIT", X + 10, Y + 4, 200, 14, "MATRIOSHKA V22.1", corOuro, 10);
   CriarLabel("LBL_SUB", X + 10, Y + 17, 200, 12,
              _Symbol + " " + TFparaTexto(InpTF_Exec), corMudo, 7);
   CriarElemento("BTN_ONOFF", OBJ_BUTTON, X + 214, Y + 5, 52, 20,
                 g_RoboAtivo ? "ON" : "OFF", g_RoboAtivo ? corOk : corBad, clrWhite, 8);
   CriarElemento("BTN_MIN", OBJ_BUTTON, X + 268, Y + 5, 24, 20,
                 g_Minimizado ? "+" : "-", corBtn, clrWhite, 9);

   if(g_Minimizado)
   {
      for(int i = ObjectsTotal(0) - 1; i >= 0; i--)
      {
         string nm = ObjectName(0, i);
         if(StringFind(nm, P) != 0) continue;
         if(nm == P + "BG_TOP" || nm == P + "LBL_TIT" || nm == P + "LBL_SUB" ||
            nm == P + "BTN_ONOFF" || nm == P + "BTN_MIN") continue;
         ObjectSetInteger(0, nm, OBJPROP_TIMEFRAMES, OBJ_NO_PERIODS);
      }
      return;
   }

   CriarElemento("BG_BODY", OBJ_RECTANGLE_LABEL, X, BT, W, 344, "", corBg, corTxt);

   // Status
   CriarLabel("LBL_SETUP",  X + 10, BT + 4,  W - 20, 16, Encurtar(g_SetupAtivoNome, 44), g_CorStatus, 8);
   CriarLabel("LBL_MOTIVO", X + 10, BT + 21, W - 20, 16, Encurtar(g_MotivoStatus, 46), corMudo, 7);

   // Financeiro + barra de progresso do alvo
   double lucro = LucroAbertoTotal();
   CriarLabel("LBL_FIN", X + 10, BT + 38, W - 20, 16,
              StringFormat("Pos %d/%d   Lucro $%.2f   Alvo $%.0f",
                           ContarPosicoes(), InpMaxPosicoes, lucro, InpAlvoUSD),
              lucro >= 0 ? corOk : corBad, 8);
   BarraProgresso("BAR_ALVO", X + 10, BT + 56, W - 20, 4,
                  InpAlvoUSD > 0 ? lucro / InpAlvoUSD : 0.0, lucro >= 0 ? corOk : corBad);

   // Estrutura de mercado (etapa 1 da estrategia)
   CriarLabel("LBL_ESTR", X + 10, BT + 64, W - 20, 14,
              StringFormat("ESTR %s | topo %s | fundo %s",
                           g_TendEstrutura > 0 ? "ALTA" : (g_TendEstrutura < 0 ? "BAIXA" : "LATERAL"),
                           DoubleToString(g_TopoValido, _Digits),
                           DoubleToString(g_FundoValido, _Digits)),
              g_TendEstrutura != 0 ? corTxt : corMudo, 7);

   // Filtros
   CriarLabel("LBL_S1", X + 10, BT + 82, W - 20, 12, "--- SETUPS & FILTROS ---", corMudo, 7);
   CriarElemento("BTN_FVG", OBJ_BUTTON, X + 10,  BT + 96, 132, 22,
                 g_UseSweepFVG ? "SWEEP+FVG: ON" : "SWEEP+FVG: OFF",
                 g_UseSweepFVG ? corOk : corBtn, clrWhite, 7);
   CriarElemento("BTN_BRK", OBJ_BUTTON, X + 158, BT + 96, 132, 22,
                 g_UseBreaker  ? "BREAKER: ON" : "BREAKER: OFF",
                 g_UseBreaker  ? corOk : corBtn, clrWhite, 7);
   CriarElemento("BTN_FIB", OBJ_BUTTON, X + 10,  BT + 120, 132, 22,
                 g_UseFiboSR   ? "FIBO: ON" : "FIBO: OFF",
                 g_UseFiboSR   ? corOk : corBtn, clrWhite, 7);
   CriarElemento("BTN_MTF", OBJ_BUTTON, X + 158, BT + 120, 132, 22,
                 g_UseMTF      ? "FILTRO H1: ON" : "FILTRO H1: OFF",
                 g_UseMTF      ? corOk : corBtn, clrWhite, 7);
   CriarElemento("BTN_10S", OBJ_BUTTON, X + 10,  BT + 144, 132, 22,
                 g_UseMicro10s ? "TIMING 10s: ON" : "TIMING 10s: OFF",
                 g_UseMicro10s ? corOk : corBtn, clrWhite, 7);
   CriarElemento("BTN_HDG", OBJ_BUTTON, X + 158, BT + 144, 132, 22,
                 g_HedgeMode   ? "HEDGE C/V: ON" : "HEDGE C/V: OFF",
                 g_HedgeMode   ? corOk : corBtn, clrWhite, 7);

   // LISTA DE SETUPS EXECUTADOS
   CriarLabel("LBL_LOG", X + 10, BT + 168, W - 20, 12,
              StringFormat("--- SETUPS NA ENTRADA (%d) ---", ArraySize(g_SetupsLog)), corMudo, 7);

   for(int i = 0; i < LinhasLog(); i++)
   {
      int yy = BT + 182 + i * 15;
      string txt = " -";
      color  cor = corMudo;

      if(i < ArraySize(g_SetupsLog))
      {
         txt = StringFormat("%s %s %s RR %.1f",
                            TimeToString(g_SetupsLog[i].hora, TIME_MINUTES),
                            g_SetupsLog[i].tipo,
                            DoubleToString(g_SetupsLog[i].entrada, _Digits),
                            g_SetupsLog[i].rr);
         cor = CorDoSetup(g_SetupsLog[i].tipo);
      }
      CriarLabel("LBL_LOG" + IntegerToString(i), X + 10, yy, W - 20, 14, Encurtar(txt, 46), cor, 7);
   }

   // Execucao manual
   CriarLabel("LBL_S2", X + 10, BT + 246, W - 20, 12, "--- EXECUCAO MANUAL & GESTAO ---", corMudo, 7);

   CriarElemento("BTN_LM", OBJ_BUTTON, X + 10,  BT + 260, 40, 22, "L-", corBtn, clrWhite, 8);
   CriarElemento("BTN_LV", OBJ_BUTTON, X + 54,  BT + 260, 88, 22,
                 "Lote " + DoubleToString(g_LoteAtual, 2), corCard, corOuro, 8);
   CriarElemento("BTN_LP", OBJ_BUTTON, X + 146, BT + 260, 40, 22, "L+", corBtn, clrWhite, 8);
   CriarElemento("BTN_BE", OBJ_BUTTON, X + 190, BT + 260, 100, 22, "0x0 (BE)", C'30,95,145', clrWhite, 8);

   CriarElemento("BTN_BUY",  OBJ_BUTTON, X + 10,  BT + 286, 132, 26,
                 "COMPRAR AGORA", C'20,140,65', clrWhite, 8);
   CriarElemento("BTN_SELL", OBJ_BUTTON, X + 158, BT + 286, 132, 26,
                 "VENDER AGORA", C'190,40,45', clrWhite, 8);

   CriarElemento("BTN_CLOSEALL", OBJ_BUTTON, X + 10, BT + 316, W - 20, 24,
                 "ZERAR TODAS AS ORDENS (PANICO)", C'135,25,25', clrWhite, 8);

   // Semaforo de estado no cabecalho
   CriarElemento("DOT", OBJ_RECTANGLE_LABEL, X + 198, Y + 9, 8, 8, "", g_CorStatus, clrNONE);
}

//--- EVENTOS DE CLIQUE ----------------------------------------------
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   if(StringFind(sparam, P) != 0) return;

   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   string btn = StringSubstr(sparam, StringLen(P));

   if(btn == "BTN_MIN")       g_Minimizado = !g_Minimizado;
   else if(btn == "BTN_ONOFF")
   {
      g_RoboAtivo = !g_RoboAtivo;
      if(!g_RoboAtivo) FecharTodasPosicoes();
   }
   else if(btn == "BTN_FVG")  g_UseSweepFVG = !g_UseSweepFVG;
   else if(btn == "BTN_BRK")  g_UseBreaker  = !g_UseBreaker;
   else if(btn == "BTN_FIB")  g_UseFiboSR   = !g_UseFiboSR;
   else if(btn == "BTN_MTF")  g_UseMTF      = !g_UseMTF;
   else if(btn == "BTN_10S")  g_UseMicro10s = !g_UseMicro10s;
   else if(btn == "BTN_HDG")  g_HedgeMode   = !g_HedgeMode;
   else if(btn == "BTN_LM")   g_LoteAtual   = NormLote(g_LoteAtual - SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
   else if(btn == "BTN_LP")   g_LoteAtual   = NormLote(g_LoteAtual + SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
   else if(btn == "BTN_BE")   MoverParaBreakevenAgora();
   else if(btn == "BTN_BUY")  ExecutarOrdem(true,  "MANUAL");
   else if(btn == "BTN_SELL") ExecutarOrdem(false, "MANUAL");
   else if(btn == "BTN_CLOSEALL")
   {
      FecharTodasPosicoes();
      g_MotivoStatus = "TODAS AS POSICOES ZERADAS!";
      g_CorStatus    = clrLime;
   }

   DesenharPainelCockpit();
   ChartRedraw();
}

//--- CICLO PRINCIPAL ------------------------------------------------
int OnInit()
{
   if(InpLoteInicial <= 0 || InpStopUSD <= 0 || InpAlvoUSD <= 0 || InpMaxPosicoes < 1)
   {
      Print("Parametros invalidos: lote/stop/alvo/max posicoes.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(!LicencaEContaOk())
   {
      Alert("Licenca expirada ou conta nao autorizada!");
      return INIT_FAILED;
   }
   if(!TerminalTradingOk())
      Print("[AVISO] Terminal/conta sem permissao de trading. O robo nao vai enviar ordens.");

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetAsyncMode(false);

   g_LoteAtual = NormLote(InpLoteInicial);

   g_HedgeMode = InpPermitirHedge;
   if((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) !=
      ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
      g_HedgeMode = false;

   ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
   ChartSetInteger(0, CHART_SHIFT, true);

   AtualizarTendenciaMacro();
   EscanearSetupsMercado();
   PlotarSetupsNoGrafico();
   DesenharPainelCockpit();

   EventSetMillisecondTimer(1000);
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
   static uint ultimoMicro = 0;
   uint agora = GetTickCount();
   if(ultimoMicro == 0 || agora - ultimoMicro >= 500)
   {
      ultimoMicro = agora;
      AtualizarMicro10s();
   }

   GerenciarPosicoes();
   ProcessarAutomacao();

   datetime bAtual = iTime(_Symbol, InpTF_Exec, 0);
   if(bAtual > 0 && bAtual != g_UltimaBarra)
   {
      g_UltimaBarra = bAtual;
      AtualizarTendenciaMacro();
      EscanearSetupsMercado();
      PlotarSetupsNoGrafico();
   }
}

void OnTimer()
{
   DesenharPainelCockpit();
   ChartRedraw();
}
//+------------------------------------------------------------------+
