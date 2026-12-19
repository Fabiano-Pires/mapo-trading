//+------------------------------------------------------------------+
//|                                     FiboAutoCharts_V6_3IND.mq5   |
//|  Fibo 61.8% + UT Bot (catraca HA+HMA+ATR) + SMC + HTF + Micro 10s|
//|  + ADX/Lateral. Sem stop de perda. Alvo US$5.                     |
//|  Trailing progressivo em DOLARES a partir de US$4,55              |
//|  buscando 10 / 20 / 50 / 100 dolares.                            |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026"
#property link      "https://www.mql5.com"
#property version   "6.00"
#property description "FiboAutoCharts V6 - 6 fontes de sinal votaveis. Entrada simples (market, sem stop de perda). Alvo US$5. Trailing progressivo em dolares armando em US$4,55."

#include <Trade/Trade.mqh>
#include <Impulso10s.mqh>

CTrade trade;

//======================= ENTRADAS =========================
input group           "=== ATIVOS E EXECUCAO ==="
input string          InpSymbols           = "XAUUSD";     // Ativos (separar por virgula, ex: XAUUSD,EURUSD)
input bool            InpUsarTFGrafico     = true;         // Usar o TF do grafico como TF de sinal
input ENUM_TIMEFRAMES InpTF                = PERIOD_H1;    // TF de sinal (se nao usar o do grafico)
input int             MAGIC_NUMBER         = 20261218;     // Numero magico
input double          InpLot               = 0.01;         // Lote
input int             InpMaxSpreadPoints   = 80;           // Spread maximo (pontos)
input int             InpMaxPosTotal       = 2;            // Maximo de posicoes simultaneas (deste EA)
input double          InpMargemLivrePct    = 25.0;         // Usar no maximo % da margem livre por ordem
input double          InpMargemMinimaPct   = 150.0;        // Nivel de margem minimo (%) para entrar
input int             InpCooldownSeg       = 120;          // Espera apos fechar posicao (segundos)
input int             InpIntervaloSeg      = 30;           // Intervalo minimo entre entradas (segundos)
input bool            InpAceitarVariasNoAtivo = false;     // Aceitar mais de uma posicao no mesmo ativo

input group           "=== ALVO E TRAILING (USD) ==="
input double          InpAlvoUSD           = 5.00;         // Alvo fixo em dolares (sair se nao armou)
input double          InpArmaUSD           = 4.55;         // Armazena o trailing a partir de (USD)
input double          InpTravaArma         = 1.50;         // Trava ao armar = Arma - este valor (USD)
input double          InpNivel1USD         = 10.00;        // 1o nivel de trava (USD)
input double          InpNivel2USD         = 20.00;        // 2o nivel de trava (USD)
input double          InpNivel3USD         = 50.00;        // 3o nivel de trava (USD)
input double          InpNivel4USD         = 100.00;       // 4o nivel de trava (USD)
input double          InpTravaNivel        = 2.00;         // Folga do nivel (trava = nivel - este valor)
input double          InpGivebackUSD       = 2.50;         // Devolve no maximo isto do pico (USD, 0=off)
input int             InpAlvoModo          = 0;            // 0 = alvo USD fixo | 1 = alvo em multiplos de risco
input double          InpAlvoMult          = 5.0;          // Alvo = N x risco (modo 1)
input double          InpRiscoUSD          = 1.00;         // Risco de referencia em USD (modo 1, define o lote)
input double          InpRiscoATR          = 1.0;          // Distancia de referencia = N x ATR
input int             InpMaxOpsDia         = 0;            // Maximo de operacoes por dia (0 = sem limite)
input bool            InpTrailingNoServidor = true;        // Gravar o trailing como SL (SOMENTE em lucro)

input group           "=== PROTECAO DE BANCA (opcional) ==="
input double          InpPerdaDiaMaxUSD    = 0.0;          // Perda maxima do dia em USD (0 = desligado)
input double          InpCatastrofeUSD     = 0.0;          // Fechar se o prejuizo passar de X USD (0 = desligado)
input double          InpMetaDiaUSD        = 0.0;          // Meta do dia em USD (0 = desligado)
input bool            InpFecharNaMeta      = false;        // Fechar tudo ao bater a meta
input bool            InpJanelaOn          = false;        // Operar somente em janela de horario
input int             InpHrIni             = 1;            // Hora inicio (hora do servidor)
input int             InpHrFim             = 22;           // Hora fim (hora do servidor)

input group           "=== SINAIS: UT BOT (catraca) ==="
input bool            InpUtOn              = true;         // Ligar UT Bot interno
input int             InpUtBars            = 200;          // Barras para o calculo
input double          InpUtKey             = 3.0;          // UT key (multiplicador do ATR)
input int             InpHmaPeriodo        = 31;           // HMA (filtro de direcao)
input int             InpATRPeriodo        = 14;           // ATR do UT

input group           "=== SINAIS: FIBO 61.8 ==="
input bool            InpFiboOn            = true;         // Ligar Fibo 61.8 interno
input int             InpFiboRecentBars    = 150;          // Janela recente
input int             InpFiboPriorBars     = 150;          // Janela anterior
input double          InpFiboNivel         = 0.618;        // Nivel do Fibo
input bool            InpDesenharFibo      = true;         // Desenhar o Fibo no grafico

input group           "=== SINAIS: TENDENCIA / SMC / MICRO ==="
input bool            InpHtfOn             = true;         // Ligar filtro de TF maior
input ENUM_TIMEFRAMES InpHtf               = PERIOD_H4;    // TF maior
input int             InpHtfMaPeriodo      = 50;           // MA do TF maior
input bool            InpSmcOn             = true;         // Ligar votos SMC internos
input int             InpMinVotosSMC       = 3;            // Minimo de votos SMC (de 4)
input bool            InpMicroOn           = true;         // Ligar micro-estrutura de 10s
input int             InpMicroSeg          = 10;           // Segundos da micro-janela
input bool            InpAdxOn             = true;         // Bloquear mercado lateral (ADX/range)
input int             InpADXPeriod         = 14;           // Periodo do ADX
input double          InpADXMin            = 15.0;         // ADX minimo (abaixo = lateral)
input double          InpRangeATRMult      = 1.8;          // Range minimo em ATR

input group           "=== VOTACAO ==="
input int             InpMinVotos          = 4;            // Votos necessarios para entrar (de 6)

input group           "=== PAINEL E LOG ==="
input bool            InpMostrarPainel     = true;         // Mostrar painel
input int             InpPainelX           = 8;            // X do painel
input int             InpPainelY           = 18;           // Y do painel
input bool            InpLogCSV            = true;         // Gravar log CSV
input bool            InpMostrarAlertas    = false;        // Alert() na abertura
input bool            InpPuxarIndicador   = true;         // Anexar o indicador no grafico ao iniciar
input string          InpIndicadorNome    = "BONECA_RUSSA_SESSOES_PRO_V6"; // Indicador a anexar

//======================= INFRA =========================
#define FAC6_PFX "FAC6_"

struct FAC6Pos
{
   ulong    ticket;
   string   sym;
   int      tipo;          // POSITION_TYPE_BUY / POSITION_TYPE_SELL
   double   entrada;
   double   pico;          // maior resultado liquido (USD)
   double   trava;         // trava efetiva (USD)
   double   alvo;          // alvo desta posicao (USD)
   bool     armado;
   double   ultimoSL;
   datetime aberta;
};

//--- estado por simbolo (arrays paralelos para evitar struct com string)
string   gSym[];
int      gAdxH[];
int      gAtrH[];
int      gHtfMaH[];
int      gEma21H[];
int      gEma50H[];
int      gMacdH[];
datetime gLastBar[];
double   gFibBuyA[];   double gFibBuyB[];
double   gFibSellA[];  double gFibSellB[];
bool     gLateral[];
int      gVUt[];       int gVFibo[];   int gVHtf[];
int      gVSmc[];      int gVMicro[];  int gVAdx[];
int      gDir[];       int gVotos[];   int gMotivo[];
datetime gUltSaida[];
datetime gUltEntrada[];

FAC6Pos  gPos[];

//--- estado global
double   gPerdaDiaIni = 0.0;
bool     gBloqueadoDia = false;
string   gStatusGeral = "";
ENUM_TIMEFRAMES gTF = PERIOD_H1;
double   gAlvoAtual = 5.00;   // alvo da posicao em tratamento (USD)
double   gAlvoSimb[];         // alvo calculado por simbolo na entrada
int      gIndHandle = INVALID_HANDLE;   // indicador anexado por este EA

//======================= UTILIDADES =========================
int Dig(const string s)
{
   int d = (int)SymbolInfoInteger(s, SYMBOL_DIGITS);
   if(d <= 0) d = (int)_Digits;
   return d;
}

double Pt(const string s)
{
   double p = SymbolInfoDouble(s, SYMBOL_POINT);
   if(p <= 0.0) p = MathPow(10.0, -(double)Dig(s));
   return p;
}

string Trim(string s)
{
   StringTrimLeft(s);
   StringTrimRight(s);
   return s;
}

double ValorPorPonto(const string sym, const int tipo, const double vol)
{
   double pt = Pt(sym);
   if(pt <= 0.0 || vol <= 0.0) return 0.0;
   double px = (tipo == (int)POSITION_TYPE_BUY) ? SymbolInfoDouble(sym, SYMBOL_BID)
                                                : SymbolInfoDouble(sym, SYMBOL_ASK);
   if(px <= 0.0) return 0.0;
   ENUM_ORDER_TYPE ot = (tipo == (int)POSITION_TYPE_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double p2 = (tipo == (int)POSITION_TYPE_BUY) ? px + 100.0 * pt : px - 100.0 * pt;
   double lucro = 0.0;
   if(!OrderCalcProfit(ot, sym, vol, px, p2, lucro)) return 0.0;
   if(lucro <= 0.0) return 0.0;
   return lucro / 100.0;   // USD (moeda da conta) por ponto
}

double NormalizaLote(const string sym, double vol)
{
   double vmin  = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
   double vmax  = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
   double vstep = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
   if(vstep <= 0.0) vstep = 0.01;
   vol = MathRound(vol / vstep) * vstep;
   if(vmin > 0.0 && vol < vmin) vol = vmin;
   if(vmax > 0.0 && vol > vmax) vol = vmax;
   return NormalizeDouble(vol, 2);
}

bool SpreadOK(const string sym)
{
   MqlTick tk;
   if(!SymbolInfoTick(sym, tk)) return false;
   double pt = Pt(sym);
   if(pt <= 0.0) return false;
   int sp = (int)MathRound((tk.ask - tk.bid) / pt);
   return (sp <= InpMaxSpreadPoints);
}

bool MercadoAberto(const string sym)
{
   if((ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(sym, SYMBOL_TRADE_MODE) != SYMBOL_TRADE_MODE_FULL)
      return false;
   if(!(bool)TerminalInfoInteger(TERMINAL_CONNECTED)) return false;
   if(!(bool)AccountInfoInteger(ACCOUNT_TRADE_ALLOWED)) return false;
   if(!(bool)MQLInfoInteger(MQL_TRADE_ALLOWED)) return false;
   return true;
}

bool DentroJanela()
{
   if(!InpJanelaOn) return true;
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(InpHrIni <= InpHrFim) return (dt.hour >= InpHrIni && dt.hour < InpHrFim);
   return (dt.hour >= InpHrIni || dt.hour < InpHrFim);
}

//======================= LOG CSV =========================
void Log(const string evento, const string sym, const int tipo,
         const double lote, const double preco, const string motivo)
{
   if(!InpLogCSV) return;
   string nome = StringFormat("FAC6_LOG_%d.csv", MAGIC_NUMBER);
   int h = FileOpen(nome, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(h == INVALID_HANDLE) return;
   if(FileSize(h) == 0)
      FileWrite(h, "data", "evento", "ativo", "tipo", "lote", "preco", "resultado", "motivo");
   double res = 0.0;
   if(PositionSelect(sym)) res = PositionGetDouble(POSITION_PROFIT);
   FileWrite(h, TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), evento, sym,
             (tipo == (int)POSITION_TYPE_BUY ? "BUY" : (tipo == (int)POSITION_TYPE_SELL ? "SELL" : "-")),
             DoubleToString(lote, 2), DoubleToString(preco, Dig(sym)),
             DoubleToString(res, 2), motivo);
   FileClose(h);
}

//======================= INDICADORES: HANDLES =========================
void CriaHandles(const int i)
{
   string sym = gSym[i];
   if(gAdxH[i]   == INVALID_HANDLE) gAdxH[i]   = iADX(sym, gTF, InpADXPeriod);
   if(gAtrH[i]   == INVALID_HANDLE) gAtrH[i]   = iATR(sym, gTF, InpATRPeriodo);
   if(gHtfMaH[i] == INVALID_HANDLE) gHtfMaH[i] = iMA(sym, InpHtf, InpHtfMaPeriodo, 0, MODE_EMA, PRICE_CLOSE);
   if(gEma21H[i] == INVALID_HANDLE) gEma21H[i] = iMA(sym, gTF, 21, 0, MODE_EMA, PRICE_CLOSE);
   if(gEma50H[i] == INVALID_HANDLE) gEma50H[i] = iMA(sym, gTF, 50, 0, MODE_EMA, PRICE_CLOSE);
   if(gMacdH[i]  == INVALID_HANDLE) gMacdH[i]  = iMACD(sym, gTF, 12, 26, 9, PRICE_CLOSE);
}

void LiberaHandles()
{
   int n = ArraySize(gSym);
   for(int i = 0; i < n; i++)
   {
      if(gAdxH[i]   != INVALID_HANDLE) { IndicatorRelease(gAdxH[i]);   gAdxH[i]   = INVALID_HANDLE; }
      if(gAtrH[i]   != INVALID_HANDLE) { IndicatorRelease(gAtrH[i]);   gAtrH[i]   = INVALID_HANDLE; }
      if(gHtfMaH[i] != INVALID_HANDLE) { IndicatorRelease(gHtfMaH[i]); gHtfMaH[i] = INVALID_HANDLE; }
      if(gEma21H[i] != INVALID_HANDLE) { IndicatorRelease(gEma21H[i]); gEma21H[i] = INVALID_HANDLE; }
      if(gEma50H[i] != INVALID_HANDLE) { IndicatorRelease(gEma50H[i]); gEma50H[i] = INVALID_HANDLE; }
      if(gMacdH[i]  != INVALID_HANDLE) { IndicatorRelease(gMacdH[i]);  gMacdH[i]  = INVALID_HANDLE; }
   }
}

//======================= MATEMATICA =========================
double WMA(const double &a[], const int end, const int p)
{
   if(p < 1 || end - p + 1 < 0) return EMPTY_VALUE;
   double soma = 0.0, pesos = 0.0;
   for(int k = 0; k < p; k++)
   {
      int idx = end - k;      // k=0 = mais recente
      double w = (double)(p - k);
      soma  += a[idx] * w;
      pesos += w;
   }
   if(pesos <= 0.0) return EMPTY_VALUE;
   return soma / pesos;
}

//--- UT Bot interno (catraca) sobre Heikin Ashi + HMA + ATR de Wilder
//    r[] em ordem crescente de tempo (r[0] = mais antiga)
int SinalUT(const string sym, const int barras, const double key,
            const int hmaPer, const int atrPer, int &estadoDir)
{
   estadoDir = 0;
   MqlRates r[];
   int got = CopyRates(sym, gTF, 0, barras, r);
   if(got < MathMax(60, hmaPer + atrPer + 10)) return 0;

   double haO[], haC[], src[], atr[], trail[], dif[], hma[];

   int n = got;
   ArrayResize(haO, n); ArrayResize(haC, n); ArrayResize(src, n);
   ArrayResize(atr, n); ArrayResize(trail, n); ArrayResize(dif, n); ArrayResize(hma, n);

   for(int i = 0; i < n; i++)
   {
      haC[i] = (r[i].open + r[i].high + r[i].low + r[i].close) / 4.0;
      haO[i] = (i == 0) ? (r[i].open + r[i].close) / 2.0 : (haO[i - 1] + haC[i - 1]) / 2.0;
      src[i] = haC[i];
   }

   //--- ATR de Wilder sobre o fechamento real
   double somaTr = 0.0;
   for(int i = 0; i < n; i++)
   {
      double tr;
      if(i == 0) tr = r[i].high - r[i].low;
      else
      {
         double h1 = r[i - 1].close;
         double a = MathAbs(r[i].high - r[i].low);
         double b = MathAbs(r[i].high - h1);
         double c = MathAbs(r[i].low  - h1);
         tr = MathMax(a, MathMax(b, c));
      }
      if(i < atrPer) { somaTr += tr; atr[i] = somaTr / (double)(i + 1); }
      else           { atr[i] = (atr[i - 1] * (atrPer - 1) + tr) / (double)atrPer; }
   }

   //--- catraca canonica do UT Bot
   trail[0] = src[0];
   for(int i = 1; i < n; i++)
   {
      double nLoss = key * atr[i];
      double prev  = trail[i - 1];
      if(src[i] > prev && src[i - 1] > prev) trail[i] = MathMax(prev, src[i] - nLoss);
      else if(src[i] < prev && src[i - 1] < prev) trail[i] = MathMin(prev, src[i] + nLoss);
      else trail[i] = (src[i] > prev) ? MathMax(prev, src[i] - nLoss)
                                       : MathMin(prev, src[i] + nLoss);
   }

   //--- HMA
   for(int i = 0; i < n; i++)
   {
      double w2 = WMA(src, i, MathMax(2, hmaPer / 2));
      double w1 = WMA(src, i, hmaPer);
      dif[i] = (w2 == EMPTY_VALUE || w1 == EMPTY_VALUE) ? src[i] : (2.0 * w2 - w1);
   }
   int raiz = (int)MathRound(MathSqrt((double)hmaPer));
   if(raiz < 2) raiz = 2;
   for(int i = 0; i < n; i++)
   {
      double v = WMA(dif, i, raiz);
      hma[i] = (v == EMPTY_VALUE) ? dif[i] : v;
   }

   int b1 = n - 2;   // ultima barra fechada
   int b2 = n - 3;   // anterior
   if(b2 < 0) return 0;

   bool hmaUp = (hma[b1] > hma[b2]);
   bool hmaDn = (hma[b1] < hma[b2]);

   estadoDir = (src[b1] > trail[b1]) ? 1 : -1;

   if(src[b2] < trail[b2] && src[b1] > trail[b1] && hmaUp) return  1;
   if(src[b2] > trail[b2] && src[b1] < trail[b1] && hmaDn) return -1;
   return 0;
}

//--- Niveis do Fibo sobre os fechamentos, janelas recente/anterior
bool CalculaFibo(const string sym, double &buyA, double &buyB, double &sellA, double &sellB)
{
   int need = InpFiboRecentBars + InpFiboPriorBars + 2;
   double c[];
   int got = CopyClose(sym, gTF, 0, need, c);
   if(got < need) return false;

   int b1 = got - 2;   // ultima barra fechada (indice no array crescente)

   //--- janela recente: barras [b1 .. b1-recent+1]
   double topR = -DBL_MAX, botR = DBL_MAX;
   for(int k = 0; k < InpFiboRecentBars; k++)
   {
      int idx = b1 - k;
      if(idx < 0) break;
      if(c[idx] > topR) topR = c[idx];
      if(c[idx] < botR) botR = c[idx];
   }
   //--- janela anterior
   double topP = -DBL_MAX, botP = DBL_MAX;
   for(int k = 0; k < InpFiboPriorBars; k++)
   {
      int idx = b1 - InpFiboRecentBars - k;
      if(idx < 0) break;
      if(c[idx] > topP) topP = c[idx];
      if(c[idx] < botP) botP = c[idx];
   }
   if(topR == -DBL_MAX || botP == DBL_MAX) return false;

   buyA  = botP;   buyB  = topR;    // rompimento de alta
   sellA = topP;   sellB = botR;    // rompimento de baixa
   return true;
}

int SinalFibo(const double lvlBuy, const double lvlSell)
{
   double c[];
   if(CopyClose(gSym[0], gTF, 1, 1, c) != 1) return 0;   // placeholder, sobrescrito abaixo
   return 0;
}

//--- leitura do Fibo para um simbolo
int SinalFiboAtivo(const string sym, const double buyA, const double buyB,
                   const double sellA, const double sellB)
{
   double c[];
   if(CopyClose(sym, gTF, 1, 1, c) != 1) return 0;
   double close1 = c[0];
   double pt = Pt(sym);

   if(InpFiboOn && buyA > 0.0 && buyB > 0.0 && MathAbs(buyB - buyA) > pt)
   {
      double lvlBuy = buyB - InpFiboNivel * (buyB - buyA);
      if(close1 > lvlBuy) return 1;
   }
   if(InpFiboOn && sellA > 0.0 && sellB > 0.0 && MathAbs(sellA - sellB) > pt)
   {
      double lvlSell = sellB + InpFiboNivel * (sellA - sellB);
      if(close1 < lvlSell) return -1;
   }
   return 0;
}

//--- Tendencia do TF maior
int SinalHTF(const int i)
{
   if(!InpHtfOn) return 0;
   if(gHtfMaH[i] == INVALID_HANDLE) return 0;
   double ma[], c[];
   if(CopyBuffer(gHtfMaH[i], 0, 0, 2, ma) != 2) return 0;
   if(CopyClose(gSym[i], InpHtf, 0, 2, c) != 2) return 0;
   //--- indice 0 = barra mais antiga das duas
   bool acima = (c[1] > ma[1]);
   bool subindo = (ma[1] > ma[0]);
   if(acima && subindo) return  1;
   if(!acima && !subindo) return -1;
   return 0;
}

//--- Votos SMC internos (4 fontes)
int SinalSMC(const int i, int &vAlta, int &vBaixa)
{
   vAlta = 0; vBaixa = 0;
   if(!InpSmcOn) return 0;
   string sym = gSym[i];

   double e21[], e50[], m0[], m1[], c[];
   if(CopyBuffer(gEma21H[i], 0, 0, 1, e21) == 1 &&
      CopyBuffer(gEma50H[i], 0, 0, 1, e50) == 1 &&
      CopyClose(sym, gTF, 0, 1, c) == 1)
   {
      if(c[0] > e21[0]) vAlta++; else vBaixa++;
      if(e21[0] > e50[0]) vAlta++; else vBaixa++;
   }
   if(CopyBuffer(gMacdH[i], 0, 0, 1, m0) == 1 &&
      CopyBuffer(gMacdH[i], 1, 0, 1, m1) == 1)
   {
      if(m0[0] > m1[0]) vAlta++; else vBaixa++;
   }
   //--- corpo da ultima barra fechada
   double o1[], h1[], l1[], cl1[];
   if(CopyOpen(sym, gTF, 1, 1, o1) == 1 && CopyHigh(sym, gTF, 1, 1, h1) == 1 &&
      CopyLow(sym, gTF, 1, 1, l1) == 1  && CopyClose(sym, gTF, 1, 1, cl1) == 1)
   {
      double rng = MathMax(Pt(sym), h1[0] - l1[0]);
      double corpo = (cl1[0] - o1[0]) / rng;
      if(corpo > 0.2) vAlta++; else if(corpo < -0.2) vBaixa++;
   }
   if(vAlta  >= InpMinVotosSMC) return  1;
   if(vBaixa >= InpMinVotosSMC) return -1;
   return 0;
}

//--- Micro-estrutura de N segundos (fonte unica: Impulso10s.mqh)
int SinalMicro(const string sym)
{
   if(!InpMicroOn) return 0;
   Impulso10sData d;
   if(!Imp10_Read(sym, InpMicroSeg, d)) return 0;
   if(!d.valid) return 0;
   if(d.ticks < Imp10_MinTicks(InpMicroSeg)) return 0;
   return d.dir;
}

//--- ADX e range: 1 = tende, 0 = lateral
int SinalTendencia(const int i)
{
   if(!InpAdxOn) return 1;
   string sym = gSym[i];
   double adx[];
   if(CopyBuffer(gAdxH[i], 0, 1, 20, adx) == 20)
   {
      double soma = 0.0;
      for(int k = 0; k < 20; k++) soma += adx[k];
      if(soma / 20.0 < InpADXMin) return 0;
   }
   double hi[], lo[], atr[];
   if(CopyHigh(sym, gTF, 1, 30, hi) == 30 &&
      CopyLow(sym, gTF, 1, 30, lo) == 30 &&
      CopyBuffer(gAtrH[i], 0, 1, 30, atr) == 30)
   {
      double hh = hi[0], ll = lo[0], sa = 0.0;
      for(int k = 0; k < 30; k++)
      {
         if(hi[k] > hh) hh = hi[k];
         if(lo[k] < ll) ll = lo[k];
         sa += atr[k];
      }
      double atrMed = sa / 30.0;
      if(atrMed > 0.0 && (hh - ll) < InpRangeATRMult * atrMed) return 0;
   }
   return 1;
}

//======================= CONTAS / MARGEM =========================
int PosicoesDoEA()
{
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if((long)PositionGetInteger(POSITION_MAGIC) == MAGIC_NUMBER) n++;
   }
   return n;
}

bool TemNoAtivo(const string sym)
{
   if(InpAceitarVariasNoAtivo) return false;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if((long)PositionGetInteger(POSITION_MAGIC) != MAGIC_NUMBER) continue;
      if(PositionGetString(POSITION_SYMBOL) == sym) return true;
   }
   return false;
}

bool MargemOK(const string sym, const double vol, const bool compra)
{
   double livre = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(livre <= 0.0) return false;
   double nivel = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   //--- nivel 0 = sem posicoes; so trava quando ha margem em uso
   if(nivel > 0.0 && nivel < InpMargemMinimaPct) return false;

   double preco = compra ? SymbolInfoDouble(sym, SYMBOL_ASK) : SymbolInfoDouble(sym, SYMBOL_BID);
   double precisa = 0.0;
   if(!OrderCalcMargin(compra ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, sym, vol, preco, precisa))
      return false;
   double limite = livre * (InpMargemLivrePct / 100.0);
   return (precisa > 0.0 && precisa <= limite);
}

double ResultadoDia()
{
   datetime ini = (datetime)StringToTime(TimeToString(TimeCurrent(), TIME_DATE));
   if(!HistorySelect(ini, TimeCurrent())) return 0.0;
   double soma = 0.0;
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      long magic = HistoryDealGetInteger(d, DEAL_MAGIC);
      if(magic != MAGIC_NUMBER) continue;
      long tipo = HistoryDealGetInteger(d, DEAL_TYPE);
      if(tipo != DEAL_TYPE_BUY && tipo != DEAL_TYPE_SELL) continue;
      soma += HistoryDealGetDouble(d, DEAL_PROFIT) +
              HistoryDealGetDouble(d, DEAL_SWAP) +
              HistoryDealGetDouble(d, DEAL_COMMISSION);
   }
   return soma;
}

//======================= POSICOES =========================
double NetUSD(const ulong ticket, double &custos)
{
   custos = 0.0;
   if(!PositionSelectByTicket(ticket)) return 0.0;
   double lucro = PositionGetDouble(POSITION_PROFIT);
   double swap  = PositionGetDouble(POSITION_SWAP);
   double comm  = 0.0;
   long posId = PositionGetInteger(POSITION_IDENTIFIER);
   if(HistorySelectByPosition(posId))
   {
      int total = HistoryDealsTotal();
      for(int i = 0; i < total; i++)
      {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0) continue;
         if((ENUM_DEAL_ENTRY)HistoryDealGetInteger(d, DEAL_ENTRY) == DEAL_ENTRY_IN)
            comm += HistoryDealGetDouble(d, DEAL_COMMISSION);
      }
   }
   custos = MathAbs(swap) + MathAbs(comm);
   return lucro + swap + comm;
}

void SincronizaPosicoes()
{
   //--- remove as fechadas
   for(int i = ArraySize(gPos) - 1; i >= 0; i--)
   {
      if(PositionSelectByTicket(gPos[i].ticket)) continue;
      for(int k = i; k < ArraySize(gPos) - 1; k++) gPos[k] = gPos[k + 1];
      ArrayResize(gPos, ArraySize(gPos) - 1);
   }
   //--- adiciona as que ainda nao conhece
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if((long)PositionGetInteger(POSITION_MAGIC) != MAGIC_NUMBER) continue;

      bool existe = false;
      for(int k = 0; k < ArraySize(gPos); k++)
         if(gPos[k].ticket == tk) { existe = true; break; }
      if(existe) continue;

      FAC6Pos p;
      p.ticket   = tk;
      p.sym      = PositionGetString(POSITION_SYMBOL);
      p.tipo     = (int)PositionGetInteger(POSITION_TYPE);
      p.entrada  = PositionGetDouble(POSITION_PRICE_OPEN);
      p.pico     = 0.0;
      p.trava    = 0.0;
      int ixs    = IndexSimbolo(p.sym);
      p.alvo     = (ixs >= 0 && ixs < ArraySize(gAlvoSimb) && gAlvoSimb[ixs] > 0.0) ? gAlvoSimb[ixs] : InpAlvoUSD;
      p.armado   = false;
      p.ultimoSL = PositionGetDouble(POSITION_SL);
      p.aberta   = TimeCurrent();
      int n = ArraySize(gPos);
      ArrayResize(gPos, n + 1);
      gPos[n] = p;
   }
}

bool ModificaSL(const ulong ticket, const string sym, const double novoSL)
{
   if(!PositionSelectByTicket(ticket)) return false;
   double tp = PositionGetDouble(POSITION_TP);
   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);
   req.action   = TRADE_ACTION_SLTP;
   req.symbol   = sym;
   req.position = ticket;
   req.sl       = NormalizeDouble(novoSL, Dig(sym));
   req.tp       = tp;
   if(!OrderSend(req, res)) return false;
   return (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED);
}

void FechaTudo(const string motivo)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if((long)PositionGetInteger(POSITION_MAGIC) != MAGIC_NUMBER) continue;
      string sym = PositionGetString(POSITION_SYMBOL);
      int tipo = (int)PositionGetInteger(POSITION_TYPE);
      double vol = PositionGetDouble(POSITION_VOLUME);
      double preco = PositionGetDouble(POSITION_PRICE_CURRENT);
      if(trade.PositionClose(tk))
      {
         gUltSaida[MathMax(0, IndexSimbolo(sym))] = TimeCurrent();
         Log("FECHA", sym, tipo, vol, preco, motivo);
      }
   }
}

int IndexSimbolo(const string sym)
{
   for(int i = 0; i < ArraySize(gSym); i++)
      if(gSym[i] == sym) return i;
   return -1;
}

//======================= TRAILING EM DOLARES =========================
double EscalaAlvo()
{
   if(InpAlvoUSD <= 0.0) return 1.0;
   double e = gAlvoAtual / InpAlvoUSD;
   if(e <= 0.0) e = 1.0;
   return e;
}

double TravaEfetiva(const double pico)
{
   double e  = EscalaAlvo();
   double n1 = InpNivel1USD * e, n2 = InpNivel2USD * e;
   double n3 = InpNivel3USD * e, n4 = InpNivel4USD * e;
   double folga    = InpTravaNivel  * e;
   double giveback = InpGivebackUSD * e;
   double trava = (InpArmaUSD - InpTravaArma) * e;
   if(pico >= n1) trava = MathMax(trava, n1 - folga);
   if(pico >= n2) trava = MathMax(trava, n2 - folga);
   if(pico >= n3) trava = MathMax(trava, n3 - folga);
   if(pico >= n4) trava = MathMax(trava, n4 - folga);
   if(giveback > 0.0) trava = MathMax(trava, pico - giveback);
   return trava;
}

void GerirPosicoes()
{
   SincronizaPosicoes();

   for(int i = 0; i < ArraySize(gPos); i++)
   {
      ulong tk = gPos[i].ticket;
      if(!PositionSelectByTicket(tk)) continue;

      string sym = PositionGetString(POSITION_SYMBOL);
      int tipo   = (int)PositionGetInteger(POSITION_TYPE);
      double vol = PositionGetDouble(POSITION_VOLUME);
      double sl  = PositionGetDouble(POSITION_SL);
      double bid = SymbolInfoDouble(sym, SYMBOL_BID);
      double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
      double pt  = Pt(sym);

      double custos = 0.0;
      gAlvoAtual = gPos[i].alvo;
      double net = NetUSD(tk, custos);
      if(net > gPos[i].pico) gPos[i].pico = net;

      //--- 0) circuit breaker de catastrofe (0 = desligado)
      if(InpCatastrofeUSD > 0.0 && net <= -InpCatastrofeUSD)
      {
         if(trade.PositionClose(tk))
         {
            int ix0 = IndexSimbolo(sym);
            if(ix0 >= 0) gUltSaida[ix0] = TimeCurrent();
            Log("CAT", sym, tipo, vol, (tipo == (int)POSITION_TYPE_BUY ? bid : ask),
                StringFormat("net=%.2f limite=-%.2f", net, InpCatastrofeUSD));
            continue;
         }
      }

      //--- 1) ARMAR
      if(!gPos[i].armado && net >= InpArmaUSD * EscalaAlvo())
      {
         gPos[i].armado = true;
         Log("ARMA", sym, tipo, vol, (tipo == (int)POSITION_TYPE_BUY ? bid : ask),
             StringFormat("pico=%.2f", gPos[i].pico));
      }

      //--- 2) ALVO FIXO (so quando ainda nao armou)
      if(!gPos[i].armado && gPos[i].alvo > 0.0 && net >= gPos[i].alvo)
      {
         if(trade.PositionClose(tk))
         {
            int ix = IndexSimbolo(sym);
            if(ix >= 0) gUltSaida[ix] = TimeCurrent();
            Log("ALVO", sym, tipo, vol, (tipo == (int)POSITION_TYPE_BUY ? bid : ask),
                StringFormat("net=%.2f alvo=%.2f", net, gPos[i].alvo));
            continue;
         }
      }

      //--- 3) TRAILING
      if(gPos[i].armado)
      {
         double trava = TravaEfetiva(gPos[i].pico);
         gPos[i].trava = trava;

         if(net <= trava)
         {
            if(trade.PositionClose(tk))
            {
               int ix = IndexSimbolo(sym);
               if(ix >= 0) gUltSaida[ix] = TimeCurrent();
               Log("TRAIL", sym, tipo, vol, (tipo == (int)POSITION_TYPE_BUY ? bid : ask),
                   StringFormat("net=%.2f trava=%.2f pico=%.2f", net, trava, gPos[i].pico));
               continue;
            }
         }

         //--- grava o trailing como SL (somente acima do preco de entrada = lucro travado)
         if(InpTrailingNoServidor && trava > 0.0 && pt > 0.0)
         {
            double vp = ValorPorPonto(sym, tipo, vol);
            if(vp > 0.0)
            {
               double precoAtual = (tipo == (int)POSITION_TYPE_BUY) ? bid : ask;
               double distPts = (net - trava) / vp;
               if(distPts < 0.0) distPts = 0.0;

               double novoSL = (tipo == (int)POSITION_TYPE_BUY)
                               ? precoAtual - distPts * pt
                               : precoAtual + distPts * pt;

               int stops = (int)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL);
               double minD = (double)stops * pt;
               if(tipo == (int)POSITION_TYPE_BUY) novoSL = MathMin(novoSL, bid - minD);
               else                              novoSL = MathMax(novoSL, ask + minD);

               novoSL = NormalizeDouble(novoSL, Dig(sym));

               bool melhora = (tipo == (int)POSITION_TYPE_BUY)
                              ? (novoSL > sl + pt * 0.5)
                              : (sl == 0.0 || novoSL < sl - pt * 0.5);
               bool protege = (tipo == (int)POSITION_TYPE_BUY)
                              ? (novoSL > gPos[i].entrada)
                              : (novoSL < gPos[i].entrada);

               if(melhora && protege && ModificaSL(tk, sym, novoSL))
                  gPos[i].ultimoSL = novoSL;
            }
         }
      }
   }
}

//======================= SINAIS / ENTRADA =========================
//--- alvo e lote: modo 0 = USD fixo (InpLot) | modo 1 = N x risco (lote pelo ATR)
void CalculaAlvoELote(const int i, const bool compra, double &lote, double &alvo)
{
   string sym = gSym[i];
   alvo = (InpAlvoUSD > 0.0) ? InpAlvoUSD : 5.00;
   lote = NormalizaLote(sym, InpLot);
   if(InpAlvoModo != 1) return;
   if(InpRiscoUSD <= 0.0 || InpRiscoATR <= 0.0) return;
   double atr[];
   if(gAtrH[i] == INVALID_HANDLE) return;
   if(CopyBuffer(gAtrH[i], 0, 0, 1, atr) != 1) return;
   double pt = Pt(sym);
   if(pt <= 0.0 || atr[0] <= 0.0) return;
   double distPts = InpRiscoATR * atr[0] / pt;
   int tipo = compra ? (int)POSITION_TYPE_BUY : (int)POSITION_TYPE_SELL;
   double vp1 = ValorPorPonto(sym, tipo, 1.0);
   if(distPts <= 0.0 || vp1 <= 0.0) return;
   double calc = InpRiscoUSD / (distPts * vp1);
   lote = NormalizaLote(sym, calc);
   alvo = InpAlvoMult * InpRiscoUSD;
}

//--- quantas entradas ja foram feitas hoje (deste EA)
int OpsHoje()
{
   datetime ini = (datetime)StringToTime(TimeToString(TimeCurrent(), TIME_DATE));
   if(!HistorySelect(ini, TimeCurrent())) return 0;
   int n = 0;
   int total = HistoryDealsTotal();
   for(int k = 0; k < total; k++)
   {
      ulong d = HistoryDealGetTicket(k);
      if(d == 0) continue;
      if((long)HistoryDealGetInteger(d, DEAL_MAGIC) != MAGIC_NUMBER) continue;
      if((ENUM_DEAL_ENTRY)HistoryDealGetInteger(d, DEAL_ENTRY) != DEAL_ENTRY_IN) continue;
      n++;
   }
   return n;
}

void AvaliaSimbolo(const int i)
{
   string sym = gSym[i];
   if(sym == "") return;

   //--- recalcula apenas em barra nova (ou primeira vez)
   datetime t0 = (datetime)SeriesInfoInteger(sym, gTF, SERIES_LASTBAR_DATE);
   bool novaBarra = (gLastBar[i] != t0);
   if(novaBarra)
   {
      gLastBar[i] = t0;

      //--- Fibo
      double bA = 0.0, bB = 0.0, sA = 0.0, sB = 0.0;
      if(CalculaFibo(sym, bA, bB, sA, sB))
      {
         gFibBuyA[i] = bA; gFibBuyB[i] = bB;
         gFibSellA[i] = sA; gFibSellB[i] = sB;
      }

      //--- votos
      int est = 0;
      gVUt[i]    = InpUtOn ? SinalUT(sym, InpUtBars, InpUtKey, InpHmaPeriodo, InpATRPeriodo, est) : 0;
      gVFibo[i]  = SinalFiboAtivo(sym, gFibBuyA[i], gFibBuyB[i], gFibSellA[i], gFibSellB[i]);
      gVHtf[i]   = SinalHTF(i);
      gVSmc[i]   = SinalSMC(i, gVAdx[i], gVMicro[i]);   // reusa arrays p/ votos alta/baixa
      gVMicro[i] = SinalMicro(sym);

      int tende = SinalTendencia(i);
      gLateral[i] = (tende == 0);

      int alta = 0, baixa = 0;
      if(gVUt[i]    > 0) alta++; else if(gVUt[i]    < 0) baixa++;
      if(gVFibo[i]  > 0) alta++; else if(gVFibo[i]  < 0) baixa++;
      if(gVHtf[i]   > 0) alta++; else if(gVHtf[i]   < 0) baixa++;
      if(gVSmc[i]   > 0) alta++; else if(gVSmc[i]   < 0) baixa++;
      if(gVMicro[i] > 0) alta++; else if(gVMicro[i] < 0) baixa++;

      int dir = 0;
      int votos = 0;
      if(alta >= InpMinVotos && alta > baixa) { dir = 1;  votos = alta;  }
      else if(baixa >= InpMinVotos && baixa > alta) { dir = -1; votos = baixa; }
      gDir[i]   = dir;
      gVotos[i] = votos;

      if(InpDesenharFibo) DesenhaFibo(sym);
   }

   //--- trava de lateral
   if(gLateral[i]) { gMotivo[i] = 3; return; }

   if(gDir[i] == 0) { gMotivo[i] = 4; return; }

   //--- cooldown / intervalo
   datetime agora = TimeCurrent();
   if(gUltSaida[i] > 0 && (agora - gUltSaida[i]) < InpCooldownSeg) { gMotivo[i] = 5; return; }
   if(gUltEntrada[i] > 0 && (agora - gUltEntrada[i]) < InpIntervaloSeg) { gMotivo[i] = 6; return; }

   //--- travas globais
   if(!DentroJanela()) { gMotivo[i] = 7; return; }
   if(!MercadoAberto(sym)) { gMotivo[i] = 8; return; }
   if(!SpreadOK(sym)) { gMotivo[i] = 9; return; }
   if(PosicoesDoEA() >= InpMaxPosTotal) { gMotivo[i] = 10; return; }
   if(TemNoAtivo(sym)) { gMotivo[i] = 11; return; }
   if(InpMaxOpsDia > 0 && OpsHoje() >= InpMaxOpsDia) { gMotivo[i] = 17; return; }

   double resDia = ResultadoDia();
   if(InpPerdaDiaMaxUSD > 0.0 && resDia <= -InpPerdaDiaMaxUSD) { gMotivo[i] = 12; return; }
   if(InpMetaDiaUSD > 0.0 && resDia >= InpMetaDiaUSD) { gMotivo[i] = 13; return; }

   double lote = 0.0, alvoUsd = 0.0;
   CalculaAlvoELote(i, gDir[i] > 0, lote, alvoUsd);
   gAlvoSimb[i] = alvoUsd;
   if(lote <= 0.0) { gMotivo[i] = 14; return; }
   if(!MargemOK(sym, lote, gDir[i] > 0)) { gMotivo[i] = 15; return; }

   //--- executa: entrada seca, sem stop, sem alvo no servidor
   trade.SetExpertMagicNumber(MAGIC_NUMBER);
   trade.SetDeviationInPoints(30);
   trade.SetTypeFillingBySymbol(sym);

   bool ok = false;
   if(gDir[i] > 0) ok = trade.Buy(lote, sym, 0.0, 0.0, 0.0, "FAC6_BUY");
   else            ok = trade.Sell(lote, sym, 0.0, 0.0, 0.0, "FAC6_SELL");

   if(ok)
   {
      gUltEntrada[i] = TimeCurrent();
      gMotivo[i] = 0;
      double preco = (gDir[i] > 0) ? SymbolInfoDouble(sym, SYMBOL_ASK) : SymbolInfoDouble(sym, SYMBOL_BID);
      Log("ABRE", sym, gDir[i] > 0 ? (int)POSITION_TYPE_BUY : (int)POSITION_TYPE_SELL,
          lote, preco, StringFormat("votos=%d/%d", gVotos[i], InpMinVotos));
      if(InpMostrarAlertas)
         Alert(StringFormat("FAC6 %s %s %.2f votos %d", sym, gDir[i] > 0 ? "BUY" : "SELL",
                            lote, gVotos[i]));
      SincronizaPosicoes();
   }
   else
   {
      gMotivo[i] = 16;
      Log("ERRO", sym, gDir[i] > 0 ? (int)POSITION_TYPE_BUY : (int)POSITION_TYPE_SELL,
          lote, 0.0, StringFormat("ret=%d %s", trade.ResultRetcode(), trade.ResultComment()));
   }
}

//======================= DESENHO =========================
void DesenhaFibo(const string sym)
{
   if(ChartSymbol(0) != sym) return;
   int i = IndexSimbolo(sym);
   if(i < 0) return;

   string nome = StringFormat("%sFIBO_%s", FAC6_PFX, sym);
   if(ObjectFind(0, nome) < 0)
   {
      if(!ObjectCreate(0, nome, OBJ_FIBO, 0, TimeCurrent(), gFibBuyA[i], TimeCurrent(), gFibBuyB[i]))
         return;
      ObjectSetInteger(0, nome, OBJPROP_LEVELCOLOR, clrLime);
      ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nome, OBJPROP_BACK, true);
   }
   ObjectMove(0, nome, 0, TimeCurrent() - PeriodSeconds(gTF) * (InpFiboRecentBars + InpFiboPriorBars),
              gFibBuyA[i]);
   ObjectMove(0, nome, 1, TimeCurrent() - PeriodSeconds(gTF), gFibBuyB[i]);
   ChartRedraw(0);
}

//======================= PAINEL =========================
void Painel()
{
   if(!InpMostrarPainel) return;

   string pfx = StringFormat("%sP%d_", FAC6_PFX, MAGIC_NUMBER);
   int lin = 0;
   int x = InpPainelX;
   int y = InpPainelY;

   string txt[16];
   color  cl[16];
   int    k = 0;

   txt[k] = StringFormat("FAC6 v6.00  magic %d  %s", MAGIC_NUMBER, EnumToString(gTF));
   cl[k]  = clrDeepSkyBlue; k++;

   int totalPos = PosicoesDoEA();
   double resDia = ResultadoDia();
   txt[k] = StringFormat("Pos %d/%d | Dia $%.2f | Eq $%.2f | Livre $%.2f",
                         totalPos, InpMaxPosTotal, resDia,
                         AccountInfoDouble(ACCOUNT_EQUITY),
                         AccountInfoDouble(ACCOUNT_MARGIN_FREE));
   cl[k] = (resDia >= 0.0) ? clrLime : clrTomato; k++;

   for(int i = 0; i < ArraySize(gSym); i++)
   {
      double bid = SymbolInfoDouble(gSym[i], SYMBOL_BID);
      string sem = (gMotivo[i] == 0) ? "SINAL" :
                   (gMotivo[i] == 3) ? "lateral" :
                   (gMotivo[i] == 4) ? "sem votos" :
                   (gMotivo[i] == 5) ? "cooldown" :
                   (gMotivo[i] == 6) ? "intervalo" :
                   (gMotivo[i] == 7) ? "fora janela" :
                   (gMotivo[i] == 8) ? "mercado" :
                   (gMotivo[i] == 9) ? "spread" :
                   (gMotivo[i] == 10) ? "max pos" :
                   (gMotivo[i] == 11) ? "ja tem" :
                   (gMotivo[i] == 12) ? "perda dia" :
                   (gMotivo[i] == 13) ? "meta dia" :
                   (gMotivo[i] == 15) ? "margem" :
                   (gMotivo[i] == 17) ? "max dia" :
                   (gMotivo[i] == 16) ? "erro envio" : "-";

      string dirTxt = (gDir[i] > 0) ? "ALTA" : (gDir[i] < 0 ? "BAIXA" : "---");
      txt[k] = StringFormat("%s %s | UT%+d FI%+d HTF%+d SMC%+d MI%+d | %d/%d %s",
                            gSym[i], DoubleToString(bid, Dig(gSym[i])),
                            gVUt[i], gVFibo[i], gVHtf[i], gVSmc[i], gVMicro[i],
                            gVotos[i], InpMinVotos, dirTxt);
      cl[k] = (gVotos[i] >= InpMinVotos) ? clrGold : clrSilver; k++;
      double ltAlvo = 0.0, avAlvo = 0.0;
      CalculaAlvoELote(i, (gDir[i] >= 0), ltAlvo, avAlvo);
      txt[k] = StringFormat("   fibo %.2f/%.2f | alvo $%.2f lote %.2f ops %d | %s",
                            gFibBuyB[i], gFibSellB[i], avAlvo, ltAlvo, OpsHoje(), sem);
      cl[k] = clrSilver; k++;
   }

   //--- posicoes
   for(int i = 0; i < ArraySize(gPos); i++)
   {
      if(!PositionSelectByTicket(gPos[i].ticket)) continue;
      double custos = 0.0;
      double net = NetUSD(gPos[i].ticket, custos);
      double vp = ValorPorPonto(gPos[i].sym, gPos[i].tipo, PositionGetDouble(POSITION_VOLUME));
      double ptsAlvo = (vp > 0.0 && gPos[i].alvo > 0.0) ? gPos[i].alvo / vp : 0.0;
      txt[k] = StringFormat("%s %s %.2f net $%.2f pico $%.2f trava $%.2f %s",
                            gPos[i].sym,
                            (gPos[i].tipo == (int)POSITION_TYPE_BUY ? "BUY" : "SELL"),
                            PositionGetDouble(POSITION_VOLUME), net, gPos[i].pico,
                            gPos[i].trava, gPos[i].armado ? "ARM" : "aguard");
      cl[k] = (net >= 0.0) ? clrLime : clrTomato; k++;
      if(k > 0)
      {
         txt[k] = StringFormat("   alvo $%.2f = %.0f pts | SL servidor %.5f",
                               gPos[i].alvo, ptsAlvo, PositionGetDouble(POSITION_SL));
         cl[k] = clrAqua; k++;
      }
      if(k >= 15) break;
   }

   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
   {
      txt[k] = "<<< NEGOCIACAO BLOQUEADA (F7 > Comum) >>>";
      cl[k] = clrOrangeRed; k++;
   }

   for(int i = 0; i < k; i++)
   {
      string nm = pfx + IntegerToString(i);
      if(ObjectFind(0, nm) < 0)
      {
         if(!ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0)) continue;
         ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nm, OBJPROP_BACK, false);
         ObjectSetInteger(0, nm, OBJPROP_ZORDER, 20);
         ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
         ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
      }
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y + lin * 13);
      ObjectSetString(0, nm, OBJPROP_TEXT, txt[i]);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, cl[i]);
      lin++;
   }
   ChartRedraw(0);
}

//======================= CICLO DE VIDA =========================
int OnInit()
{
   gTF = InpUsarTFGrafico ? (ENUM_TIMEFRAMES)Period() : InpTF;

   //--- simbolos
   string partes[];
   int n = StringSplit(InpSymbols, ',', partes);
   if(n <= 0)
   {
      Print("FAC6: InpSymbols vazio. Usando o simbolo do grafico.");
      // segue: a lista vazia cai no fallback do simbolo do grafico
   }

   ArrayResize(gSym, 0);
   for(int i = 0; i < n; i++)
   {
      string s = Trim(partes[i]);
      if(s == "") continue;
      if(!SymbolSelect(s, true))
      {
         PrintFormat("FAC6: simbolo %s nao existe neste broker. Tentando o simbolo do grafico.", s);
         continue;
      }
      int pos = ArraySize(gSym);
      ArrayResize(gSym, pos + 1);
      gSym[pos] = s;
   }
   int total = ArraySize(gSym);
   if(total <= 0)
   {
      if(SymbolSelect(_Symbol, true))
      {
         ArrayResize(gSym, 1);
         gSym[0] = _Symbol;
         PrintFormat("FAC6: nenhum simbolo configurado existe aqui. Usando o simbolo do grafico: %s", _Symbol);
      }
      else
      {
         Print("FAC6: nenhum simbolo valido (nem o simbolo do grafico).");
         return INIT_PARAMETERS_INCORRECT;
      }
   }

   ArrayResize(gAdxH, total);   ArrayResize(gAtrH, total);   ArrayResize(gHtfMaH, total);
   ArrayResize(gEma21H, total); ArrayResize(gEma50H, total); ArrayResize(gMacdH, total);
   ArrayResize(gLastBar, total);
   ArrayResize(gFibBuyA, total); ArrayResize(gFibBuyB, total);
   ArrayResize(gFibSellA, total); ArrayResize(gFibSellB, total);
   ArrayResize(gLateral, total);
   ArrayResize(gVUt, total); ArrayResize(gVFibo, total); ArrayResize(gVHtf, total);
   ArrayResize(gVSmc, total); ArrayResize(gVMicro, total); ArrayResize(gVAdx, total);
   ArrayResize(gDir, total); ArrayResize(gVotos, total); ArrayResize(gMotivo, total);
   ArrayResize(gUltSaida, total); ArrayResize(gUltEntrada, total);
   ArrayResize(gAlvoSimb, total);

   for(int i = 0; i < total; i++)
   {
      gAdxH[i]   = INVALID_HANDLE;
      gAtrH[i]   = INVALID_HANDLE;
      gHtfMaH[i] = INVALID_HANDLE;
      gEma21H[i] = INVALID_HANDLE;
      gEma50H[i] = INVALID_HANDLE;
      gMacdH[i]  = INVALID_HANDLE;

      gLastBar[i]   = 0;
      gFibBuyA[i]   = 0.0; gFibBuyB[i]  = 0.0;
      gFibSellA[i]  = 0.0; gFibSellB[i] = 0.0;
      gLateral[i]   = false;
      gVUt[i] = 0; gVFibo[i] = 0; gVHtf[i] = 0;
      gVSmc[i] = 0; gVMicro[i] = 0; gVAdx[i] = 0;
      gDir[i] = 0; gVotos[i] = 0; gMotivo[i] = 4;
      gUltSaida[i] = 0; gUltEntrada[i] = 0;
      gAlvoSimb[i] = InpAlvoUSD;

      CriaHandles(i);
   }

   trade.SetExpertMagicNumber(MAGIC_NUMBER);
   trade.SetDeviationInPoints(30);
   trade.SetMarginMode();

   gPerdaDiaIni = ResultadoDia();
   //--- puxa o indicador junto (o painel bonito vem com ele)
   if(InpPuxarIndicador && InpIndicadorNome != "")
     {
      gIndHandle = iCustom(_Symbol, gTF, InpIndicadorNome);
      if(gIndHandle == INVALID_HANDLE)
         PrintFormat("FAC6: indicador '%s' nao encontrado em MQL5\\Indicators.", InpIndicadorNome);
      else if(!ChartIndicatorAdd(0, 0, gIndHandle))
         Print("FAC6: nao consegui anexar o indicador (talvez ja esteja no grafico).");
      else
         PrintFormat("FAC6: indicador '%s' anexado ao grafico.", InpIndicadorNome);
     }

   EventSetTimer(1);

   PrintFormat("FAC6: iniciado. %d ativo(s). TF %s. Magic %d. Sem stop de perda. Alvo $%.2f, arma $%.2f.",
               total, EnumToString(gTF), MAGIC_NUMBER, InpAlvoUSD, InpArmaUSD);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   LiberaHandles();
   if(gIndHandle != INVALID_HANDLE)
     {
      ChartIndicatorDelete(0, 0, InpIndicadorNome);
      IndicatorRelease(gIndHandle);
      gIndHandle = INVALID_HANDLE;
     }
   ObjectsDeleteAll(0, FAC6_PFX);
   ChartRedraw(0);
}

void OnTick()
{
   GerirPosicoes();   // trailing reativo
}

void OnTimer()
{
   GerirPosicoes();

   //--- meta do dia
   if(InpMetaDiaUSD > 0.0)
   {
      double res = ResultadoDia();
      if(InpFecharNaMeta && res >= InpMetaDiaUSD && PosicoesDoEA() > 0)
      {
         FechaTudo("meta dia");
         gBloqueadoDia = true;
      }
   }

   for(int i = 0; i < ArraySize(gSym); i++)
   {
      CriaHandles(i);
      AvaliaSimbolo(i);
   }

   Painel();
}

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   if(trans.deal == 0) return;
   if(!HistoryDealSelect(trans.deal)) return;

   long magic = HistoryDealGetInteger(trans.deal, DEAL_MAGIC);
   if(magic != MAGIC_NUMBER) return;

   long entry = HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
   string sym = HistoryDealGetString(trans.deal, DEAL_SYMBOL);
   int ix = IndexSimbolo(sym);

   if(entry == DEAL_ENTRY_IN)
   {
      if(ix >= 0) gUltEntrada[ix] = TimeCurrent();
      SincronizaPosicoes();
   }
   else if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY)
   {
      if(ix >= 0) gUltSaida[ix] = TimeCurrent();
      SincronizaPosicoes();
   }
}
//+------------------------------------------------------------------+
