//+------------------------------------------------------------------+
//|                              PURE_STRUCTURE_PRO_V2_CALIBRADO.mq5 |
//|   Calibrado Automaticamente para XAUUSD (Ouro) e BTCUSD (Crypto) |
//|   100% Configurado em Percentuais (%) e Dólar ($) - Zero Pips    |
//+------------------------------------------------------------------+
#property copyright "Fabiano Correia Pires Monteiro"
#property version   "2.10"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//====================================================================
// 1. CONTROLE DE LICENÇA COMERCIAL (EDITE ANTES DE COMPILAR .EX5)
//====================================================================
const bool     LICENCA_LIBERAR_DEMO = false;               // True = Roda livre em contas Demo
const datetime LICENCA_VALIDADE     = D'2027.01.31 23:59'; // Validade para clientes
const long     CONTAS_AUTORIZADAS[] = {
   201155849, // Conta Cliente 1
   87654321, // Conta Cliente 2
   0
};

//====================================================================
// 2. MODOS OPERACIONAIS
//====================================================================
enum ENUM_MODO_SETUP
{
   MODO_1_FELIPE_AMORIM   = 1, // 1: Estrutura Pura + Zona O/D + Confirmação
   MODO_2_SMC_BREAKER     = 2, // 2: Varredura Liquidez + CHoCH + Breaker
   MODO_3_PDH_PDL_SWEEP   = 3, // 3: Varredura Máx/Mín Dia Anterior (PDH/PDL)
   MODO_4_FVG_SNIPER      = 4, // 4: Fair Value Gap (FVG 50%) + Confirmação
   MODO_5_CUNHA_FIBO      = 5, // 5: Retração Fibo (50%-61.8%) + Exaustão
   MODO_6_MANUAL_ASSIST   = 6  // 6: 100% Manual Assistido (Botões + Gestão)
};

enum ENUM_TIPO_RISCO
{
   RISCO_EM_DOLAR      = 0, // Risco Fixo em Dólar ($) por Operação
   RISCO_EM_PERCENTUAL = 1  // Risco em Percentual (%) da Banca por Operação
};

enum ENUM_PERFIL_ATIVO
{
   PERFIL_AUTO_DETECT  = 0, // Automático (Detecta XAUUSD ou BTCUSD na hora)
   PERFIL_OURO_XAUUSD  = 1, // Forçar Calibração Ouro (XAUUSD)
   PERFIL_BITCOIN_BTC  = 2  // Forçar Calibração Bitcoin (BTCUSD)
};

//====================================================================
// 3. PARÂMETROS (100% EM % E DÓLAR)
//====================================================================
input group "=== 1. PERFIL DE ATIVO E METODOLOGIA ==="
input ENUM_PERFIL_ATIVO InpPerfilAtivo       = PERFIL_AUTO_DETECT;   // Calibração por Ativo
input ENUM_MODO_SETUP   InpModoSetup         = MODO_1_FELIPE_AMORIM; // Metodologia Ativa
input bool              InpAutoTradingAtivo  = true;                 // Iniciar Robô Automático Ligado?
input int               InpJanelaCandles     = 180;                  // Candles de Referência (150-250 ideal)

input group "=== 2. CONFIRMAÇÃO DOS INDICADORES (A MALÍCIA DA TELA) ==="
input bool              InpUsarConfirmMAPO   = true;                 // Exigir Confirmação MAPO (LuxAlgo)?
input bool              InpUsarConfirmSetas  = true;                 // Exigir Heiken Ashi + Hull MA + Força %?
input bool              InpUsarStopAIMA      = true;                 // Proteger Stop pela linha AI_MA (SMMA)?

input group "=== 3. GESTÃO DE RISCO EM DÓLAR ($) E PERCENTUAL (%) ==="
input ENUM_TIPO_RISCO   InpTipoRisco         = RISCO_EM_DOLAR;       // Tipo de Cálculo de Risco
input double            InpValorRisco        = 10.0;                 // Risco por Ordem ($ Dólar OU % Banca)
input double            InpRetornoMinimoPct  = 200.0;                // Retorno Mínimo (% do Risco - Ex: 200% = 2:1)
input double            InpStopPadraoManual  = 0.35;                 // Stop padrão clique Manual (% do preço)

input group "=== 4. PROTEÇÃO DE LUCRO (BREAKEVEN E TRAILING EM %) ==="
input bool              InpUsarBreakeven     = true;                 // Ativar Breakeven Automático?
input double            InpGatilhoBEPct      = 35.0;                 // Gatilho Breakeven (% até o Alvo)
input double            InpLucroTravaBEPct   = 12.0;                 // Lucro garantido no BE (% do Risco)
input bool              InpUsarTrailing      = true;                 // Ativar Trailing Stop Protetor?
input double            InpGatilhoTrailPct   = 55.0;                 // Gatilho Trailing (% até o Alvo)
input double            InpDistanciaTrailPct = 28.0;                 // Distância Trailing (% do Alvo)

input group "=== 5. BLINDAGEM DIÁRIA E EXECUÇÃO REAL ==="
input double            InpMetaDiariaPct     = 6.0;                  // Meta de Ganho Diário (% Banca - 0=Off)
input double            InpPerdaMaximaDiaPct = 4.0;                  // Limite Perda Diária (% Banca - 0=Off)
input long              InpMagicNumber       = 202621;               // Número Mágico Único

//====================================================================
// 4. VARIÁVEIS CALIBRADAS POR ATIVO E GLOBAIS
//====================================================================
CTrade         trade;
CPositionInfo  posInfo;
CSymbolInfo    symInfo;

// Parâmetros calibrados dinamicamente para Ouro vs Bitcoin
string g_nomePerfil = "";
int    g_forcaFractal = 3;
double g_impulsoMinPct = 130.0;
double g_mapoNivelCompra = 52.0;
double g_mapoNivelVenda  = 48.0;
double g_forcaCandleMinPct = 58.0;
double g_folgaStopPct = 20.0;
double g_maxSpreadPctStop = 18.0;
double g_maxDesvioPctStop = 12.0;

ENUM_MODO_SETUP g_modoAtual;
bool            g_autoAtivo;
datetime        g_ultimaBarra = 0;
double          g_saldoInicioDia = 0.0;
int             g_diaAtual = -1;
bool            g_bloqueioDiario = false;
string          g_motivoBloqueio = "";

int      g_tendencia = 0;
double   g_topoValido = 0.0;
double   g_fundoValido = 0.0;
double   g_ultimoTopoSwing = 0.0;
double   g_ultimoFundoSwing = 0.0;

struct ZonaOperacional
{
   bool     ativa;
   bool     mitigada;
   int      direcao;
   double   precoSup;
   double   precoInf;
   datetime tempoInicio;
   string   etiqueta;
};
ZonaOperacional g_zonaAtiva;

double g_mapoPer = 50.0, g_mapoProx = 50.0, g_mapoProxAnt = 50.0;
int    g_haDirecao = 0, g_hmaDirecao = 0;
double g_forcaCompraPct = 50.0, g_forcaVendaPct = 50.0;
double g_aimaValor = 0.0, g_atrAtual = 0.0;

const string PFX = "PSP_CAL_";

//====================================================================
// 3-B. TRADE MANUAL: inputs e estado
//====================================================================
input group "=== 6. TRADE MANUAL (painel inferior) ==="
input int    InpManualDistPts  = 300;   // Distancia dos pendentes (pontos)
input int    InpGridQtdInicial = 5;     // Quantidade de ordens do GRID
input int    InpGridEspacoPts  = 300;   // Espaco entre ordens do GRID (pontos)
input double InpManualLote     = 0.0;   // Lote manual fixo (0 = calcular pelo risco)

bool g_travaTotal   = false;            // kill switch do painel manual
string g_ultimoErro = "";               // ultima recusa do servidor (mostrada no painel)
int  g_gridQtd      = 5;
int  g_gridEspacoPt = 300;

//====================================================================
// 5. CALIBRAÇÃO AUTOMÁTICA XAUUSD vs BTCUSD
//====================================================================
void AplicarCalibracaoAtivo()
{
   string sym = _Symbol;
   StringToUpper(sym);

   bool ehBitcoin = false;
   if(InpPerfilAtivo == PERFIL_BITCOIN_BTC) ehBitcoin = true;
   else if(InpPerfilAtivo == PERFIL_OURO_XAUUSD) ehBitcoin = false;
   else
   {
      if(StringFind(sym, "BTC") >= 0 || StringFind(sym, "ETH") >= 0 || StringFind(sym, "CRYPTO") >= 0)
         ehBitcoin = true;
      else
         ehBitcoin = false; // Padrão XAUUSD / Ouro / Metais
   }

   if(ehBitcoin)
   {
      // BITCOIN (BTCUSD): Movimentos mais explosivos e pavios longos -> exige maior impulso e folga extra no stop
      g_nomePerfil        = "BTCUSD (Crypto)";
      g_forcaFractal      = 3;
      g_impulsoMinPct     = 140.0; // Exige candle de rompimento forte (140% da base)
      g_mapoNivelCompra   = 50.0;  // Só compra em desconto real (<= 50%)
      g_mapoNivelVenda    = 50.0;  // Só vende em prêmio real (>= 50%)
      g_forcaCandleMinPct = 60.0;  // Exige >= 60% de força no candle gatilho
      g_folgaStopPct      = 25.0;  // 25% de folga extra no stop para aguentar pavios do BTC
      g_maxSpreadPctStop  = 20.0;  // Tolera spread de cripto até 20% do stop
      g_maxDesvioPctStop  = 15.0;
   }
   else
   {
      // OURO (XAUUSD): Respeita milimetricamente zonas O/D e AI_MA -> entradas mais precisas e stop justo
      g_nomePerfil        = "XAUUSD (Ouro)";
      g_forcaFractal      = 3;
      g_impulsoMinPct     = 125.0; // Rompimento limpo de 125%
      g_mapoNivelCompra   = 54.0;  // Aceita pullback raso de tendência forte no Ouro
      g_mapoNivelVenda    = 46.0;
      g_forcaCandleMinPct = 57.0;  // Força >= 57% já confirma continuidade no Ouro
      g_folgaStopPct      = 18.0;  // 18% de folga além da zona/AI_MA
      g_maxSpreadPctStop  = 15.0;  // Bloqueia se spread passar de 15% do stop (horário de rollover)
      g_maxDesvioPctStop  = 10.0;
   }
}

//====================================================================
// 6. INICIALIZAÇÃO
//====================================================================
int OnInit()
{
   if(!VerificarLicenca())
   {
      Alert("LICENÇA INVÁLIDA OU EXPIRADA! Conta: ", AccountInfoInteger(ACCOUNT_LOGIN));
      return(INIT_FAILED);
   }

   if(!symInfo.Name(_Symbol)) return(INIT_FAILED);
   symInfo.RefreshRates();

   AplicarCalibracaoAtivo();

   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetTypeFilling(DetectarFillingMode());
   trade.SetAsyncMode(false);

   g_modoAtual = InpModoSetup;
   g_autoAtivo = InpAutoTradingAtivo;
   g_zonaAtiva.ativa = false;

   AtualizarControleDiario();
   CriarPainel();
   CriarPainelManual();
   AtualizarPainelManual();
   RecalcularTudo();

   EventSetMillisecondTimer(250);
   Print("PURE STRUCTURE PRO V2 iniciado | Perfil Calibrado: ", g_nomePerfil);
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, PFX);
}

//====================================================================
// 7. EXECUÇÃO EM TEMPO REAL
//====================================================================
void OnTick()
{
   if(!symInfo.RefreshRates()) return;

   AtualizarControleDiario();
   if(g_bloqueioDiario) return;

   GerenciarPosicoesAbertas();

   datetime tempoBarra0 = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(tempoBarra0 != g_ultimaBarra)
   {
      g_ultimaBarra = tempoBarra0;
      RecalcularTudo();
   }

   if(g_autoAtivo && ContarPosicoesAbertas() == 0)
   {
      if(g_modoAtual == MODO_6_MANUAL_ASSIST) return;
      AvaliarGatilhoUnificado();
   }
}

void OnTimer()
{
   AtualizarPainel();
   AtualizarPainelManual();
   DesenharCaixasPosicaoAtiva();
   ChartRedraw(0);
}

//====================================================================
// 8. INDICADORES EMBUTIDOS & ESTRUTURA MODULAR
//====================================================================
void RecalcularTudo()
{
   CalcularIndicadoresEmbutidos();

   switch(g_modoAtual)
   {
      case MODO_1_FELIPE_AMORIM:   AnalisarModo1_EstruturaOD(); break;
      case MODO_2_SMC_BREAKER:     AnalisarModo2_SMCBreaker();  break;
      case MODO_3_PDH_PDL_SWEEP:   AnalisarModo3_PDH_PDL();     break;
      case MODO_4_FVG_SNIPER:      AnalisarModo4_FVG();         break;
      case MODO_5_CUNHA_FIBO:      AnalisarModo5_FiboCunha();   break;
      case MODO_6_MANUAL_ASSIST:   AnalisarModo1_EstruturaOD(); break;
   }

   DesenharZonaEIndicadores();
}

void CalcularIndicadoresEmbutidos()
{
   int barras = MathMin(220, iBars(_Symbol, PERIOD_CURRENT) - 2);
   if(barras < 120) return;

   double close[], open[], high[], low[];
   long vol[];
   ArraySetAsSeries(close, true); ArraySetAsSeries(open, true);
   ArraySetAsSeries(high, true);  ArraySetAsSeries(low, true);
   ArraySetAsSeries(vol, true);

   CopyClose(_Symbol, PERIOD_CURRENT, 0, barras, close);
   CopyOpen(_Symbol, PERIOD_CURRENT, 0, barras, open);
   CopyHigh(_Symbol, PERIOD_CURRENT, 0, barras, high);
   CopyLow(_Symbol, PERIOD_CURRENT, 0, barras, low);
   CopyTickVolume(_Symbol, PERIOD_CURRENT, 0, barras, vol);

   // ATR 14
   double somaTR = 0;
   for(int i = 1; i <= 14; i++)
   {
      double tr = MathMax(high[i] - low[i], MathMax(MathAbs(high[i] - close[i+1]), MathAbs(low[i] - close[i+1])));
      somaTR += tr;
   }
   g_atrAtual = somaTR / 14.0;

   // AI_MA (SMMA 18)
   double smma = close[50];
   for(int i = 49; i >= 1; i--)
      smma = (smma * 17.0 + close[i]) / 18.0;
   g_aimaValor = smma;

   // Heiken Ashi
   double haO = (open[10] + close[10]) / 2.0;
   double haC = (open[10] + high[10] + low[10] + close[10]) / 4.0;
   for(int i = 9; i >= 1; i--)
   {
      haO = (haO + haC) / 2.0;
      haC = (open[i] + high[i] + low[i] + close[i]) / 4.0;
   }
   g_haDirecao = (haC >= haO) ? 1 : -1;

   // Hull MA (31)
   double hma1 = CalcHMA(close, 31, 1);
   double hma2 = CalcHMA(close, 31, 2);
   g_hmaDirecao = (hma1 > hma2) ? 1 : -1;

   // Força Compradora / Vendedora %
   double somaVol = 0;
   for(int k = 2; k <= 26; k++) somaVol += (double)vol[k];
   double medVol = somaVol / 25.0;
   double relVol = (medVol > 0) ? (double)vol[1] / medVol : 1.0;

   double rng = MathMax(_Point, high[1] - low[1]);
   double pc  = (close[1] - open[1]) / rng;
   double clv = ((close[1] - low[1]) - (high[1] - close[1])) / rng;
   double base = 50.0 + pc * 30.0 + clv * 20.0;
   if(relVol > 1.2)
   {
      if(pc > 0) base += MathMin(15.0, (relVol - 1.0) * 10.0);
      else if(pc < 0) base -= MathMin(15.0, (relVol - 1.0) * 10.0);
   }
   g_forcaCompraPct = MathMax(5.0, MathMin(95.0, base));
   g_forcaVendaPct  = 100.0 - g_forcaCompraPct;

   // MAPO [LuxAlgo]
   CalcMAPOBar(close, 1, g_mapoPer, g_mapoProx);
   double dummyPer;
   CalcMAPOBar(close, 2, dummyPer, g_mapoProxAnt);
}

void CalcMAPOBar(const double &close[], int shift, double &outPer, double &outLen)
{
   int minL = 5, maxL = 100, sm = 3;
   double span = (double)(maxL - minL + 1);
   double sumPer = 0, sumLen = 0;

   for(int s = 0; s < sm; s++)
   {
      int idx = shift + s;
      double src = close[idx];
      double sum = 0;
      for(int k = 0; k < minL; k++) sum += close[idx + k];

      double maxMin = MathAbs(src - sum / minL);
      double lenVal = minL;
      double perVal = 0;

      for(int i = minL; i <= maxL; i++)
      {
         if(i > minL) sum += close[idx + i - 1];
         double ma = sum / i;
         if(src > ma) perVal += 1.0;
         double ae = MathAbs(src - ma);
         if(ae <= maxMin) { maxMin = ae; lenVal = i; }
      }
      sumPer += perVal;
      sumLen += lenVal;
   }
   outPer = ((sumPer / sm) / span) * 100.0;
   outLen = (((sumLen / sm) - minL) / span) * 100.0;
}

double CalcWMA(const double &arr[], int len, int shift)
{
   double s = 0, w = 0;
   for(int i = 0; i < len; i++)
   {
      double ww = (double)(len - i);
      s += arr[shift + i] * ww;
      w += ww;
   }
   return (w > 0) ? s / w : arr[shift];
}

double CalcHMA(const double &close[], int period, int shift)
{
   int half = MathMax(1, period / 2);
   int sqn  = MathMax(1, (int)MathRound(MathSqrt((double)period)));
   double diff[];
   ArrayResize(diff, sqn + 2);
   for(int i = 0; i < sqn; i++)
      diff[i] = 2.0 * CalcWMA(close, half, shift + i) - CalcWMA(close, period, shift + i);
   return CalcWMA(diff, sqn, 0);
}

void AnalisarModo1_EstruturaOD()
{
   int lookback = MathMin(InpJanelaCandles, iBars(_Symbol, PERIOD_CURRENT) - 10);
   if(lookback < 50) return;

   int f = MathMax(2, g_forcaFractal);
   g_tendencia = 0; g_topoValido = 0; g_fundoValido = 0;
   g_ultimoTopoSwing = 0; g_ultimoFundoSwing = 0;

   for(int i = lookback; i >= f; i--)
   {
      double hI = iHigh(_Symbol, PERIOD_CURRENT, i);
      double lI = iLow(_Symbol, PERIOD_CURRENT, i);
      double cI = iClose(_Symbol, PERIOD_CURRENT, i);

      bool sh = true, sl = true;
      for(int k = 1; k <= f; k++)
      {
         if(iHigh(_Symbol, PERIOD_CURRENT, i + k) >= hI || iHigh(_Symbol, PERIOD_CURRENT, i - k) > hI) sh = false;
         if(iLow(_Symbol, PERIOD_CURRENT, i + k) <= lI || iLow(_Symbol, PERIOD_CURRENT, i - k) < lI) sl = false;
      }
      if(sh) { g_ultimoTopoSwing = hI; if(g_topoValido == 0) g_topoValido = hI; }
      if(sl) { g_ultimoFundoSwing = lI; if(g_fundoValido == 0) g_fundoValido = lI; }

      if(g_topoValido > 0 && cI > g_topoValido)
      {
         g_tendencia = 1;
         if(g_ultimoFundoSwing > 0) g_fundoValido = g_ultimoFundoSwing;
         g_topoValido = hI;
         BuscarCandleBase(i, 1, "M1_DEMANDA");
      }
      else if(g_fundoValido > 0 && cI < g_fundoValido)
      {
         g_tendencia = -1;
         if(g_ultimoTopoSwing > 0) g_topoValido = g_ultimoTopoSwing;
         g_fundoValido = lI;
         BuscarCandleBase(i, -1, "M1_OFERTA");
      }
   }

   int bMax = iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, 25, 1);
   int bMin = iLowest(_Symbol, PERIOD_CURRENT, MODE_LOW, 25, 1);
   if(g_tendencia == 1 && bMax >= 1) g_topoValido = MathMax(g_topoValido, iHigh(_Symbol, PERIOD_CURRENT, bMax));
   if(g_tendencia == -1 && bMin >= 1) g_fundoValido = MathMin(g_fundoValido, iLow(_Symbol, PERIOD_CURRENT, bMin));
}

void BuscarCandleBase(int idxRomp, int dir, string label)
{
   for(int j = idxRomp; j < idxRomp + 12; j++)
   {
      double o = iOpen(_Symbol, PERIOD_CURRENT, j);
      double c = iClose(_Symbol, PERIOD_CURRENT, j);
      double h = iHigh(_Symbol, PERIOD_CURRENT, j);
      double l = iLow(_Symbol, PERIOD_CURRENT, j);
      double rng = h - l;
      if(rng <= 0) continue;

      if(dir == 1 && c < o)
      {
         double imp = ((iHigh(_Symbol, PERIOD_CURRENT, idxRomp) - h) / rng) * 100.0;
         if(imp >= g_impulsoMinPct)
         {
            g_zonaAtiva.ativa = true; g_zonaAtiva.mitigada = false; g_zonaAtiva.direcao = 1;
            g_zonaAtiva.precoSup = h; g_zonaAtiva.precoInf = l;
            g_zonaAtiva.tempoInicio = iTime(_Symbol, PERIOD_CURRENT, j);
            g_zonaAtiva.etiqueta = label;
            return;
         }
      }
      else if(dir == -1 && c > o)
      {
         double imp = ((l - iLow(_Symbol, PERIOD_CURRENT, idxRomp)) / rng) * 100.0;
         if(imp >= g_impulsoMinPct)
         {
            g_zonaAtiva.ativa = true; g_zonaAtiva.mitigada = false; g_zonaAtiva.direcao = -1;
            g_zonaAtiva.precoSup = h; g_zonaAtiva.precoInf = l;
            g_zonaAtiva.tempoInicio = iTime(_Symbol, PERIOD_CURRENT, j);
            g_zonaAtiva.etiqueta = label;
            return;
         }
      }
   }
}

void AnalisarModo2_SMCBreaker()
{
   AnalisarModo1_EstruturaOD();
   double low1 = iLow(_Symbol, PERIOD_CURRENT, 1), close1 = iClose(_Symbol, PERIOD_CURRENT, 1);
   double high1 = iHigh(_Symbol, PERIOD_CURRENT, 1);
   if(low1 < g_fundoValido && close1 > g_fundoValido)
   {
      g_tendencia = 1;
      g_zonaAtiva.ativa = true; g_zonaAtiva.mitigada = false; g_zonaAtiva.direcao = 1;
      g_zonaAtiva.precoSup = high1; g_zonaAtiva.precoInf = low1;
      g_zonaAtiva.tempoInicio = iTime(_Symbol, PERIOD_CURRENT, 1);
      g_zonaAtiva.etiqueta = "M2_SWEEP_BUY";
   }
   else if(high1 > g_topoValido && close1 < g_topoValido)
   {
      g_tendencia = -1;
      g_zonaAtiva.ativa = true; g_zonaAtiva.mitigada = false; g_zonaAtiva.direcao = -1;
      g_zonaAtiva.precoSup = high1; g_zonaAtiva.precoInf = low1;
      g_zonaAtiva.tempoInicio = iTime(_Symbol, PERIOD_CURRENT, 1);
      g_zonaAtiva.etiqueta = "M2_SWEEP_SELL";
   }
}

void AnalisarModo3_PDH_PDL()
{
   double pdh = iHigh(_Symbol, PERIOD_D1, 1);
   double pdl = iLow(_Symbol, PERIOD_D1, 1);
   if(pdh <= 0 || pdl <= 0) return;
   g_topoValido = pdh; g_fundoValido = pdl;

   double low1 = iLow(_Symbol, PERIOD_CURRENT, 1), high1 = iHigh(_Symbol, PERIOD_CURRENT, 1);
   double close1 = iClose(_Symbol, PERIOD_CURRENT, 1);

   if(low1 < pdl && close1 > pdl)
   {
      g_tendencia = 1;
      g_zonaAtiva.ativa = true; g_zonaAtiva.mitigada = false; g_zonaAtiva.direcao = 1;
      g_zonaAtiva.precoSup = close1; g_zonaAtiva.precoInf = low1;
      g_zonaAtiva.tempoInicio = iTime(_Symbol, PERIOD_CURRENT, 1);
      g_zonaAtiva.etiqueta = "M3_PDL_SWEEP";
   }
   else if(high1 > pdh && close1 < pdh)
   {
      g_tendencia = -1;
      g_zonaAtiva.ativa = true; g_zonaAtiva.mitigada = false; g_zonaAtiva.direcao = -1;
      g_zonaAtiva.precoSup = high1; g_zonaAtiva.precoInf = close1;
      g_zonaAtiva.tempoInicio = iTime(_Symbol, PERIOD_CURRENT, 1);
      g_zonaAtiva.etiqueta = "M3_PDH_SWEEP";
   }
}

void AnalisarModo4_FVG()
{
   AnalisarModo1_EstruturaOD();
   for(int i = 2; i <= 25; i++)
   {
      double hPlus = iHigh(_Symbol, PERIOD_CURRENT, i + 1);
      double lPlus = iLow(_Symbol, PERIOD_CURRENT, i + 1);
      double hMinus = iHigh(_Symbol, PERIOD_CURRENT, i - 1);
      double lMinus = iLow(_Symbol, PERIOD_CURRENT, i - 1);

      if(g_tendencia == 1 && lMinus > hPlus)
      {
         g_zonaAtiva.ativa = true; g_zonaAtiva.mitigada = false; g_zonaAtiva.direcao = 1;
         g_zonaAtiva.precoSup = lMinus; g_zonaAtiva.precoInf = hPlus;
         g_zonaAtiva.tempoInicio = iTime(_Symbol, PERIOD_CURRENT, i);
         g_zonaAtiva.etiqueta = "M4_FVG_BULL";
         return;
      }
      else if(g_tendencia == -1 && hMinus < lPlus)
      {
         g_zonaAtiva.ativa = true; g_zonaAtiva.mitigada = false; g_zonaAtiva.direcao = -1;
         g_zonaAtiva.precoSup = lPlus; g_zonaAtiva.precoInf = hMinus;
         g_zonaAtiva.tempoInicio = iTime(_Symbol, PERIOD_CURRENT, i);
         g_zonaAtiva.etiqueta = "M4_FVG_BEAR";
         return;
      }
   }
}

void AnalisarModo5_FiboCunha()
{
   AnalisarModo1_EstruturaOD();
   if(g_topoValido <= g_fundoValido) return;
   double amp = g_topoValido - g_fundoValido;

   if(g_tendencia == 1)
   {
      g_zonaAtiva.ativa = true; g_zonaAtiva.mitigada = false; g_zonaAtiva.direcao = 1;
      g_zonaAtiva.precoSup = g_topoValido - amp * 0.50;
      g_zonaAtiva.precoInf = g_topoValido - amp * 0.65;
      g_zonaAtiva.tempoInicio = iTime(_Symbol, PERIOD_CURRENT, 15);
      g_zonaAtiva.etiqueta = "M5_FIBO_50_61.8";
   }
   else if(g_tendencia == -1)
   {
      g_zonaAtiva.ativa = true; g_zonaAtiva.mitigada = false; g_zonaAtiva.direcao = -1;
      g_zonaAtiva.precoSup = g_fundoValido + amp * 0.65;
      g_zonaAtiva.precoInf = g_fundoValido + amp * 0.50;
      g_zonaAtiva.tempoInicio = iTime(_Symbol, PERIOD_CURRENT, 15);
      g_zonaAtiva.etiqueta = "M5_FIBO_50_61.8";
   }
}

//====================================================================
// 9. GATILHO UNIFICADO CALIBRADO
//====================================================================
void AvaliarGatilhoUnificado()
{
   if(!g_zonaAtiva.ativa || g_zonaAtiva.mitigada) return;

   double ask = symInfo.Ask();
   double bid = symInfo.Bid();
   double spread = ask - bid;
   double tamZona = MathMax(g_atrAtual * 0.5, g_zonaAtiva.precoSup - g_zonaAtiva.precoInf);

   if(g_tendencia == 1 && g_zonaAtiva.direcao == 1)
   {
      bool naZona = (ask <= g_zonaAtiva.precoSup + g_atrAtual * 0.25 && ask >= g_zonaAtiva.precoInf - g_atrAtual * 0.25);
      if(!naZona) return;

      if(InpUsarConfirmMAPO && (g_mapoPer > g_mapoNivelCompra || g_mapoProx < g_mapoProxAnt)) return;
      if(InpUsarConfirmSetas && (g_haDirecao != 1 || g_hmaDirecao != 1 || g_forcaCompraPct < g_forcaCandleMinPct)) return;

      double baseStop = g_zonaAtiva.precoInf;
      if(InpUsarStopAIMA && g_aimaValor > 0 && g_aimaValor < ask)
         baseStop = MathMin(baseStop, g_aimaValor);

      double stopLoss = baseStop - (tamZona * (g_folgaStopPct / 100.0));
      double takeProfit = MathMax(g_topoValido, ask + (ask - stopLoss) * (InpRetornoMinimoPct / 100.0));

      double distStop = ask - stopLoss;
      double distAlvo = takeProfit - ask;
      if(distStop <= 0 || ((distAlvo / distStop) * 100.0) < InpRetornoMinimoPct) return;
      if(((spread / distStop) * 100.0) > g_maxSpreadPctStop) return;

      if(EnviarOrdemReal(ORDER_TYPE_BUY, ask, stopLoss, takeProfit, g_zonaAtiva.etiqueta))
         g_zonaAtiva.mitigada = true;
   }
   else if(g_tendencia == -1 && g_zonaAtiva.direcao == -1)
   {
      bool naZona = (bid >= g_zonaAtiva.precoInf - g_atrAtual * 0.25 && bid <= g_zonaAtiva.precoSup + g_atrAtual * 0.25);
      if(!naZona) return;

      if(InpUsarConfirmMAPO && (g_mapoPer < g_mapoNivelVenda || g_mapoProx < g_mapoProxAnt)) return;
      if(InpUsarConfirmSetas && (g_haDirecao != -1 || g_hmaDirecao != -1 || g_forcaVendaPct < g_forcaCandleMinPct)) return;

      double baseStop = g_zonaAtiva.precoSup;
      if(InpUsarStopAIMA && g_aimaValor > 0 && g_aimaValor > bid)
         baseStop = MathMax(baseStop, g_aimaValor);

      double stopLoss = baseStop + (tamZona * (g_folgaStopPct / 100.0));
      double takeProfit = MathMin(g_fundoValido, bid - (stopLoss - bid) * (InpRetornoMinimoPct / 100.0));

      double distStop = stopLoss - bid;
      double distAlvo = bid - takeProfit;
      if(distStop <= 0 || ((distAlvo / distStop) * 100.0) < InpRetornoMinimoPct) return;
      if(((spread / distStop) * 100.0) > g_maxSpreadPctStop) return;

      if(EnviarOrdemReal(ORDER_TYPE_SELL, bid, stopLoss, takeProfit, g_zonaAtiva.etiqueta))
         g_zonaAtiva.mitigada = true;
   }
}

//====================================================================
// 10. EXECUÇÃO REAL E GESTÃO DE POSIÇÕES
//====================================================================
bool EnviarOrdemReal(ENUM_ORDER_TYPE tipo, double preco, double sl, double tp, string com)
{
   int digits = (int)symInfo.Digits();
   sl = NormalizeDouble(sl, digits);
   tp = NormalizeDouble(tp, digits);

   double minStop = symInfo.StopsLevel() * symInfo.Point();
   if(tipo == ORDER_TYPE_BUY)
   {
      if(preco - sl < minStop) sl = NormalizeDouble(preco - minStop, digits);
      if(tp - preco < minStop) tp = NormalizeDouble(preco + minStop, digits);
   }
   else
   {
      if(sl - preco < minStop) sl = NormalizeDouble(preco + minStop, digits);
      if(preco - tp < minStop) tp = NormalizeDouble(preco - minStop, digits);
   }

   double distStop = MathAbs(preco - sl);
   double tickSize = symInfo.TickSize();
   double tickVal  = symInfo.TickValue();
   // Símbolos CFD/sintéticos (ex.: HW_100) podem vir com tick_value e tick_size = 0.
   // Fallback: valor de 1 ponto = point * contract_size.
   if(tickSize <= 0.0) tickSize = symInfo.Point();
   if(tickVal  <= 0.0) tickVal  = symInfo.Point() * symInfo.ContractSize();
   if(distStop <= 0 || tickSize <= 0 || tickVal <= 0) return false;

   double riscoUsd = (InpTipoRisco == RISCO_EM_DOLAR) ? InpValorRisco : (AccountInfoDouble(ACCOUNT_BALANCE) * InpValorRisco / 100.0);
   double perdaPorLote = (distStop / tickSize) * tickVal;
   if(perdaPorLote <= 0) return false;

   double lote = MathFloor((riscoUsd / perdaPorLote) / symInfo.LotsStep()) * symInfo.LotsStep();
   lote = MathMax(symInfo.LotsMin(), MathMin(symInfo.LotsMax(), NormalizeDouble(lote, 2)));

   ulong devPts = (ulong)MathMax(5, MathRound((distStop * (g_maxDesvioPctStop / 100.0)) / symInfo.Point()));
   trade.SetDeviationInPoints(devPts);

   // Trava de margem: nunca pedir volume que a conta nao suporta.
   double margemLivre = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double margemLote  = 0.0;
   if(margemLivre > 0.0 && OrderCalcMargin(tipo, _Symbol, lote, preco, margemLote) && margemLote > 0.0)
     {
      if(margemLote > margemLivre * 0.90)
        {
         lote = NormalizarLoteManual(lote * (margemLivre * 0.90) / margemLote);
         if(lote < symInfo.LotsMin())
           {
            Print("EnviarOrdemReal: margem insuficiente. Livre=$", DoubleToString(margemLivre, 2));
            return false;
           }
        }
     }

   bool okReal = (tipo == ORDER_TYPE_BUY) ? trade.Buy(lote, _Symbol, 0.0, sl, tp, com)
                                   : trade.Sell(lote, _Symbol, 0.0, sl, tp, com);
   if(!okReal)
      g_ultimoErro = StringFormat("RECUSA %d: %s", trade.ResultRetcode(), trade.ResultComment());
      Print("ORDEM RECUSADA | retcode=", trade.ResultRetcode(),
            " | ", trade.ResultComment(),
            " | lote=", DoubleToString(lote, 2),
            " sl=", DoubleToString(sl, (int)symInfo.Digits()),
            " tp=", DoubleToString(tp, (int)symInfo.Digits()));
   return okReal;
}

void GerenciarPosicoesAbertas()
{
   int digits = (int)symInfo.Digits();
   double minStop = symInfo.StopsLevel() * symInfo.Point();

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!posInfo.SelectByIndex(i)) continue;
      if(posInfo.Symbol() != _Symbol || posInfo.Magic() != InpMagicNumber) continue;

      double openP = posInfo.PriceOpen();
      double sl    = posInfo.StopLoss();
      double tp    = posInfo.TakeProfit();
      if(sl <= 0 || tp <= 0) continue;

      if(posInfo.PositionType() == POSITION_TYPE_BUY)
      {
         double bid = symInfo.Bid();
         double alvoTot = tp - openP;
         double riscoIn = MathAbs(openP - sl);
         if(alvoTot <= 0) continue;
         double prog = ((bid - openP) / alvoTot) * 100.0;

         if(InpUsarBreakeven && prog >= InpGatilhoBEPct)
         {
            double nSL = NormalizeDouble(openP + riscoIn * (InpLucroTravaBEPct / 100.0), digits);
            if(nSL > sl && (bid - nSL) >= minStop) trade.PositionModify(posInfo.Ticket(), nSL, tp);
         }
         if(InpUsarTrailing && prog >= InpGatilhoTrailPct)
         {
            double nSL = NormalizeDouble(bid - alvoTot * (InpDistanciaTrailPct / 100.0), digits);
            if(nSL > sl && (bid - nSL) >= minStop) trade.PositionModify(posInfo.Ticket(), nSL, tp);
         }
      }
      else
      {
         double ask = symInfo.Ask();
         double alvoTot = openP - tp;
         double riscoIn = MathAbs(sl - openP);
         if(alvoTot <= 0) continue;
         double prog = ((openP - ask) / alvoTot) * 100.0;

         if(InpUsarBreakeven && prog >= InpGatilhoBEPct)
         {
            double nSL = NormalizeDouble(openP - riscoIn * (InpLucroTravaBEPct / 100.0), digits);
            if(nSL < sl && (nSL - ask) >= minStop) trade.PositionModify(posInfo.Ticket(), nSL, tp);
         }
         if(InpUsarTrailing && prog >= InpGatilhoTrailPct)
         {
            double nSL = NormalizeDouble(ask + alvoTot * (InpDistanciaTrailPct / 100.0), digits);
            if(nSL < sl && (nSL - ask) >= minStop) trade.PositionModify(posInfo.Ticket(), nSL, tp);
         }
      }
   }
}

//====================================================================
// 11. PAINEL VISUAL NO GRÁFICO
//====================================================================
void DesenharZonaEIndicadores()
{
   datetime tAgora = TimeCurrent();
   datetime tIni   = iTime(_Symbol, PERIOD_CURRENT, 35);

   CriarOuMoverLinha(PFX + "TopoVal", tIni, g_topoValido, tAgora, clrCrimson, STYLE_DOT);
   CriarOuMoverLinha(PFX + "FundoVal", tIni, g_fundoValido, tAgora, clrDodgerBlue, STYLE_DOT);
   CriarOuMoverLinha(PFX + "AIMA", tIni, g_aimaValor, tAgora, clrGold, STYLE_SOLID);

   string nomeZona = PFX + "Zona";
   if(g_zonaAtiva.ativa)
   {
      color corZ = (g_zonaAtiva.direcao == 1) ? C'20,90,180' : C'180,40,40';
      DesenharRetangulo(nomeZona, g_zonaAtiva.tempoInicio, g_zonaAtiva.precoSup, tAgora + PeriodSeconds()*8, g_zonaAtiva.precoInf, corZ);
   }
   else ObjectDelete(0, nomeZona);
}

void DesenharCaixasPosicaoAtiva()
{
   bool tem = false;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!posInfo.SelectByIndex(i)) continue;
      if(posInfo.Symbol() != _Symbol || posInfo.Magic() != InpMagicNumber) continue;

      tem = true;
      double openP = posInfo.PriceOpen(), slP = posInfo.StopLoss(), tpP = posInfo.TakeProfit(), lots = posInfo.Volume();
      datetime t1 = (datetime)posInfo.Time();
      datetime t2 = TimeCurrent() + PeriodSeconds() * 6;

      double riscoUsd = (MathAbs(openP - slP) / symInfo.TickSize()) * symInfo.TickValue() * lots;
      double alvoUsd  = (MathAbs(tpP - openP) / symInfo.TickSize()) * symInfo.TickValue() * lots;
      double rr       = (riscoUsd > 0) ? (alvoUsd / riscoUsd) : 0;

      DesenharRetangulo(PFX + "BoxSL", t1, openP, t2, slP, C'140,30,30');
      DesenharTexto(PFX + "TxtSL", t1, slP, StringFormat(" STOP: -$%.2f", riscoUsd), clrTomato);

      DesenharRetangulo(PFX + "BoxTP", t1, openP, t2, tpP, C'25,120,60');
      DesenharTexto(PFX + "TxtTP", t1, tpP, StringFormat(" ALVO: +$%.2f (1:%.1f)", alvoUsd, rr), clrLimeGreen);
      break;
   }
   if(!tem)
   {
      ObjectDelete(0, PFX + "BoxSL"); ObjectDelete(0, PFX + "BoxTP");
      ObjectDelete(0, PFX + "TxtSL"); ObjectDelete(0, PFX + "TxtTP");
   }
}

//====================================================================
// 11-B. TRADE MANUAL: lote, pendentes, grid, reset
//====================================================================
double NormalizarLoteManual(double l)
  {
   double st = symInfo.LotsStep();
   if(st <= 0.0)
      st = 0.01;
   l = MathFloor(l / st + 1e-9) * st;
   return NormalizeDouble(MathMax(symInfo.LotsMin(), MathMin(symInfo.LotsMax(), l)), 2);
  }

// Lote do painel: fixo se InpManualLote > 0, senao derivado do risco por distancia.
double LoteManual(double dist)
  {
   if(InpManualLote > 0.0)
      return NormalizarLoteManual(InpManualLote);

   double tickSize = symInfo.TickSize();
   double tickVal  = symInfo.TickValue();
   if(tickSize <= 0.0) tickSize = symInfo.Point();
   if(tickVal  <= 0.0) tickVal  = symInfo.Point() * symInfo.ContractSize();
   if(dist <= 0.0 || tickSize <= 0.0 || tickVal <= 0.0)
      return NormalizarLoteManual(symInfo.LotsMin());

   double riscoUsd = (InpTipoRisco == RISCO_EM_DOLAR)
                     ? InpValorRisco
                     : (AccountInfoDouble(ACCOUNT_BALANCE) * InpValorRisco / 100.0);
   double perdaPorLote = (dist / tickSize) * tickVal;
   if(perdaPorLote <= 0.0)
      return NormalizarLoteManual(symInfo.LotsMin());
   return NormalizarLoteManual(riscoUsd / perdaPorLote);
  }

bool PodeOperarManual()
  {
   if(g_travaTotal)
      return false;
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      return false;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      return false;
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))
      return false;
   if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
      return false;
   return true;
  }

//--- pendentes: BUY LIMIT / SELL LIMIT / BUY STOP / SELL STOP / STOP LIMIT
//--- CTrade nao expoe BuyStopLimit/SellStopLimit: usa OrderSend direto.
//    Mantem a mesma assinatura do CTrade para o chamador nao mudar.
bool EnviarStopLimit(const bool compra, const double lote, const double preco,
                     const double stoplimit, const string sym, const double sl,
                     const double tp, const ENUM_ORDER_TYPE_TIME tt,
                     const datetime exp, const string com)
  {
   if(lote <= 0.0 || preco <= 0.0 || stoplimit <= 0.0)
      return false;

   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action       = TRADE_ACTION_PENDING;
   req.symbol       = (StringLen(sym) > 0) ? sym : _Symbol;
   req.volume       = lote;
   req.type         = compra ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT;
   req.price        = preco;
   req.stoplimit    = stoplimit;
   req.sl           = sl;
   req.tp           = tp;
   req.deviation    = 50;
   req.magic        = InpMagicNumber;
   req.type_time    = tt;
   req.expiration   = exp;
   req.type_filling = DetectarFillingMode();
   req.comment      = com;

   if(!OrderSend(req, res))
     {
      Print("StopLimit falhou: retcode=", res.retcode, " / ", res.comment);
      return false;
     }
   return (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED);
  }

bool EnviarPendente(const ENUM_ORDER_TYPE tipo)
  {
   if(!PodeOperarManual())
     {
      Print("Painel manual: bloqueado (trava ou permissao de terminal).");
      return false;
     }
   if(!symInfo.RefreshRates())
      return false;

   double pt   = symInfo.Point();
   int    dg   = (int)symInfo.Digits();
   double dist = InpManualDistPts * pt;
   if(dist <= 0.0)
      return false;

   double ask = symInfo.Ask();
   double bid = symInfo.Bid();
   if(ask <= 0.0 || bid <= 0.0)
      return false;

   double preco = 0.0;
   double stoplimit = 0.0;
   bool   compra = false;

   switch(tipo)
     {
      case ORDER_TYPE_BUY_LIMIT:
         preco = bid - dist; compra = true;  break;
      case ORDER_TYPE_SELL_LIMIT:
         preco = ask + dist; compra = false; break;
      case ORDER_TYPE_BUY_STOP:
         preco = ask + dist; compra = true;  break;
      case ORDER_TYPE_SELL_STOP:
         preco = bid - dist; compra = false; break;
      case ORDER_TYPE_BUY_STOP_LIMIT:
         preco = ask + dist; stoplimit = preco + dist * 0.20; compra = true; break;
      case ORDER_TYPE_SELL_STOP_LIMIT:
         preco = bid - dist; stoplimit = preco - dist * 0.20; compra = false; break;
      default:
         return false;
     }

   preco = NormalizeDouble(preco, dg);
   if(preco <= 0.0)
      return false;

   double sl, tp;
   if(compra)
     {
      sl = preco - dist * 0.50;
      tp = preco + dist;
     }
   else
     {
      sl = preco + dist * 0.50;
      tp = preco - dist;
     }
   sl = NormalizeDouble(sl, dg);
   tp = NormalizeDouble(tp, dg);

   double lote = LoteManual(dist * 0.50);
   if(lote <= 0.0)
      return false;

   trade.SetDeviationInPoints(50);

   bool ok = false;
   switch(tipo)
     {
      case ORDER_TYPE_BUY_LIMIT:
         ok = trade.BuyLimit(lote, preco, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "M_BuyLimit");   break;
      case ORDER_TYPE_SELL_LIMIT:
         ok = trade.SellLimit(lote, preco, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "M_SellLimit"); break;
      case ORDER_TYPE_BUY_STOP:
         ok = trade.BuyStop(lote, preco, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "M_BuyStop");     break;
      case ORDER_TYPE_SELL_STOP:
         ok = trade.SellStop(lote, preco, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "M_SellStop");   break;
      case ORDER_TYPE_BUY_STOP_LIMIT:
         ok = EnviarStopLimit(true, lote, preco, NormalizeDouble(stoplimit, dg), _Symbol, sl, tp,
                                 ORDER_TIME_GTC, 0, "M_BuyStopLim");                          break;
      case ORDER_TYPE_SELL_STOP_LIMIT:
         ok = EnviarStopLimit(false, lote, preco, NormalizeDouble(stoplimit, dg), _Symbol, sl, tp,
                                  ORDER_TIME_GTC, 0, "M_SellStopLim");                         break;
     }

   if(!ok)
      Print("Painel manual: falha ao enviar pendente. retcode=", trade.ResultRetcode(),
            " comentario=", trade.ResultComment());
   return ok;
  }

//--- grid: N ordens limite espacadas. Compra abaixo do preco, venda acima.
bool EnviarGrid(const bool compra)
  {
   if(!PodeOperarManual())
     {
      Print("Painel manual: GRID bloqueado (trava ou permissao de terminal).");
      return false;
     }
   if(!symInfo.RefreshRates())
      return false;

   double pt  = symInfo.Point();
   int    dg  = (int)symInfo.Digits();
   double esp = g_gridEspacoPt * pt;
   if(esp <= 0.0 || g_gridQtd <= 0)
      return false;

   double base = compra ? symInfo.Bid() : symInfo.Ask();
   if(base <= 0.0)
      return false;

   double lote = LoteManual(esp);
   if(lote <= 0.0)
      return false;

   trade.SetDeviationInPoints(50);

   int enviados = 0;
   for(int i = 1; i <= g_gridQtd; i++)
     {
      double preco = compra ? (base - esp * i) : (base + esp * i);
      preco = NormalizeDouble(preco, dg);
      if(preco <= 0.0)
         continue;

      double sl, tp;
      if(compra)
        {
         sl = NormalizeDouble(preco - esp, dg);
         tp = NormalizeDouble(preco + esp * 1.5, dg);
        }
      else
        {
         sl = NormalizeDouble(preco + esp, dg);
         tp = NormalizeDouble(preco - esp * 1.5, dg);
        }

      bool ok = compra
                ? trade.BuyLimit(lote, preco, _Symbol, sl, tp, ORDER_TIME_GTC, 0,
                                 StringFormat("M_GridB%d", i))
                : trade.SellLimit(lote, preco, _Symbol, sl, tp, ORDER_TIME_GTC, 0,
                                  StringFormat("M_GridS%d", i));
      if(ok)
         enviados++;
     }

   Print("Painel manual: GRID ", (compra ? "COMPRA" : "VENDA"), " enviou ",
         enviados, " de ", g_gridQtd, " ordens.");
   return (enviados > 0);
  }

//--- reset: destrava o dia e o kill switch, sem mexer em posicao aberta
void ResetarControle()
  {
   g_bloqueioDiario = false;
   g_motivoBloqueio = "";
   g_saldoInicioDia = AccountInfoDouble(ACCOUNT_BALANCE);
   g_diaAtual       = -1;      // forca releitura do dia em AtualizarControleDiario()
   g_travaTotal     = false;
   Print("Painel manual: RESET aplicado. Bloqueio diario liberado.");
  }

//--- painel inferior
void CriarPainelManual()
  {
   int x = 15, y = 300, w = 275, h = 318;

   CriarRetanguloPainel(PFX + "MBG", x, y, w, h, C'14,18,26', C'70,85,110');
   CriarLabelPainel(PFX + "MTit", x + 10, y + 8, "TRADE MANUAL", clrGold, 10, true);

   CriarBotao(PFX + "MBtnPause", x + 10,  y + 28, 123, 24, "PAUSAR AUTO", C'90,60,30');
   CriarBotao(PFX + "MBtnStop",  x + 141, y + 28, 123, 24, "STOP (TRAVA)", C'140,35,35');
   CriarBotao(PFX + "MBtnReset", x + 10,  y + 56, 254, 24, "RESET DIA / DESBLOQUEAR", C'45,70,110');

   CriarLabelPainel(PFX + "MPendL", x + 10, y + 88,
                    "PENDENTES  (" + IntegerToString(InpManualDistPts) + " pts)",
                    C'130,145,170', 8, false);

   CriarBotao(PFX + "MBtnBuyLimit",   x + 10,  y + 104, 123, 24, "BUY LIMIT",   C'20,95,160');
   CriarBotao(PFX + "MBtnSellLimit",  x + 141, y + 104, 123, 24, "SELL LIMIT",  C'165,50,50');
   CriarBotao(PFX + "MBtnBuyStop",    x + 10,  y + 130, 123, 24, "BUY STOP",    C'20,95,160');
   CriarBotao(PFX + "MBtnSellStop",   x + 141, y + 130, 123, 24, "SELL STOP",   C'165,50,50');
   CriarBotao(PFX + "MBtnBuyStopLim", x + 10,  y + 156, 123, 24, "BUY STOP LIM", C'25,75,130');
   CriarBotao(PFX + "MBtnSellStopLim",x + 141, y + 156, 123, 24, "SELL STOP LIM",C'130,45,45');

   CriarLabelPainel(PFX + "MGridL", x + 10, y + 188, "ENTRADA GRID", C'130,145,170', 8, false);

   CriarBotao(PFX + "MBtnQtdM", x + 10,  y + 204, 40,  24, "-", C'45,52,66');
   CriarLabelPainel(PFX + "MQtd", x + 60, y + 210, "QTD: 5", clrWhite, 8, true);
   CriarBotao(PFX + "MBtnQtdP", x + 198, y + 204, 41,  24, "+", C'45,52,66');

   CriarBotao(PFX + "MBtnEspM", x + 10,  y + 230, 40,  24, "-", C'45,52,66');
   CriarLabelPainel(PFX + "MEsp", x + 60, y + 236, "ESPACO: 300 pts", clrWhite, 8, true);
   CriarBotao(PFX + "MBtnEspP", x + 198, y + 230, 41,  24, "+", C'45,52,66');

   CriarBotao(PFX + "MBtnGridBuy",  x + 10,  y + 258, 123, 26, "GRID COMPRA", C'20,120,70');
   CriarBotao(PFX + "MBtnGridSell", x + 141, y + 258, 123, 26, "GRID VENDA",  C'175,50,50');

   CriarLabelPainel(PFX + "MRod", x + 10, y + 292, "...", clrGold, 8, false);
  }

void AtualizarPainelManual()
  {
   ObjectSetString(0, PFX + "MQtd",  OBJPROP_TEXT, "QTD: " + IntegerToString(g_gridQtd));
   ObjectSetString(0, PFX + "MEsp",  OBJPROP_TEXT,
                   "ESPACO: " + IntegerToString(g_gridEspacoPt) + " pts");
   ObjectSetString(0, PFX + "MBtnStop", OBJPROP_TEXT,
                   g_travaTotal ? "TRAVADO" : "STOP (TRAVA)");
   ObjectSetInteger(0, PFX + "MBtnStop", OBJPROP_BGCOLOR,
                    g_travaTotal ? C'200,40,40' : C'140,35,35');

   string loteTxt = (InpManualLote > 0.0) ? DoubleToString(InpManualLote, 2) : "auto(risco)";
   ObjectSetString(0, PFX + "MRod", OBJPROP_TEXT,
                   StringFormat("Lote: %s | Bloqueio dia: %s", loteTxt,
                                (g_bloqueioDiario ? "SIM" : "nao")));
   if(StringLen(g_ultimoErro) > 0)
     {
      ObjectSetString(0, PFX + "MRod", OBJPROP_TEXT, g_ultimoErro);
      ObjectSetInteger(0, PFX + "MRod", OBJPROP_COLOR, clrTomato);
     }
  }

// (auxiliar removida)

//--- retorna true se o clique era do painel manual
bool TratarPainelManual(const string s)
  {
   if(s == PFX + "MBtnPause")
     {
      g_autoAtivo = false;
      AtualizarPainelManual();
      return true;
     }
   if(s == PFX + "MBtnStop")
     {
      g_travaTotal = true;
      AtualizarPainelManual();
      return true;
     }
   if(s == PFX + "MBtnReset")
     {
      ResetarControle();
      AtualizarPainelManual();
      return true;
     }
   if(s == PFX + "MBtnBuyLimit")   { EnviarPendente(ORDER_TYPE_BUY_LIMIT);       AtualizarPainelManual(); return true; }
   if(s == PFX + "MBtnSellLimit")  { EnviarPendente(ORDER_TYPE_SELL_LIMIT);      AtualizarPainelManual(); return true; }
   if(s == PFX + "MBtnBuyStop")    { EnviarPendente(ORDER_TYPE_BUY_STOP);        AtualizarPainelManual(); return true; }
   if(s == PFX + "MBtnSellStop")   { EnviarPendente(ORDER_TYPE_SELL_STOP);       AtualizarPainelManual(); return true; }
   if(s == PFX + "MBtnBuyStopLim") { EnviarPendente(ORDER_TYPE_BUY_STOP_LIMIT);  AtualizarPainelManual(); return true; }
   if(s == PFX + "MBtnSellStopLim"){ EnviarPendente(ORDER_TYPE_SELL_STOP_LIMIT); AtualizarPainelManual(); return true; }
   if(s == PFX + "MBtnQtdM")
     {
      g_gridQtd = MathMax(1, g_gridQtd - 1);
      AtualizarPainelManual();
      return true;
     }
   if(s == PFX + "MBtnQtdP")
     {
      g_gridQtd = MathMin(50, g_gridQtd + 1);
      AtualizarPainelManual();
      return true;
     }
   if(s == PFX + "MBtnEspM")
     {
      g_gridEspacoPt = MathMax(10, g_gridEspacoPt - 50);
      AtualizarPainelManual();
      return true;
     }
   if(s == PFX + "MBtnEspP")
     {
      g_gridEspacoPt = MathMin(20000, g_gridEspacoPt + 50);
      AtualizarPainelManual();
      return true;
     }
   if(s == PFX + "MBtnGridBuy")  { EnviarGrid(true);  AtualizarPainelManual(); return true; }
   if(s == PFX + "MBtnGridSell") { EnviarGrid(false); AtualizarPainelManual(); return true; }
   return false;
  }

void CriarPainel()
{
   int x = 15, y = 25, w = 275, h = 265;
   CriarRetanguloPainel(PFX + "BG", x, y, w, h, C'18,22,30', C'60,70,90');
   CriarLabelPainel(PFX + "Tit",   x + 10, y + 8,  "PURE STRUCTURE PRO V2", clrGold, 10, true);
   CriarLabelPainel(PFX + "Perf",  x + 10, y + 26, "Perfil: " + g_nomePerfil, clrAquamarine, 8, true);
   CriarLabelPainel(PFX + "Inf1",  x + 10, y + 44, "...", clrWhite, 8, false);
   CriarLabelPainel(PFX + "Inf2",  x + 10, y + 62, "...", clrSilver, 8, false);
   CriarLabelPainel(PFX + "Inf3",  x + 10, y + 80, "...", clrSilver, 8, false);
   CriarLabelPainel(PFX + "Inf4",  x + 10, y + 98, "...", clrSilver, 8, false);

   CriarBotao(PFX + "BtnAuto",  x + 10,  y + 122, 123, 26, "AUTO: ON", clrForestGreen);
   CriarBotao(PFX + "BtnModo",  x + 141, y + 122, 123, 26, "MODO: 1", C'45,65,95');
   CriarBotao(PFX + "BtnBuy",   x + 10,  y + 156, 123, 30, "COMPRAR", C'20,110,180');
   CriarBotao(PFX + "BtnSell",  x + 141, y + 156, 123, 30, "VENDER", C'180,45,45');
   CriarBotao(PFX + "BtnBE",    x + 10,  y + 194, 123, 26, "BREAKEVEN", C'70,70,80');
   CriarBotao(PFX + "BtnClose", x + 141, y + 194, 123, 26, "ZERAR TUDO", C'130,30,30');

   CriarLabelPainel(PFX + "Rod",   x + 10, y + 232, "...", clrGold, 8, false);
}

void AtualizarPainel()
{
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double lDia = bal - g_saldoInicioDia + CalcularLucroFlutuante();
   double lPct = (g_saldoInicioDia > 0) ? (lDia / g_saldoInicioDia) * 100.0 : 0.0;

   string strTend = (g_tendencia == 1) ? "ALTA (Compra)" : (g_tendencia == -1 ? "BAIXA (Venda)" : "NEUTRA");
   ObjectSetString(0, PFX + "Inf1", OBJPROP_TEXT, (g_bloqueioDiario ? g_motivoBloqueio : "TF: " + EnumToString(_Period) + " | Estrutura: " + strTend));
   ObjectSetString(0, PFX + "Inf2", OBJPROP_TEXT, StringFormat("Força C:%.0f%% V:%.0f%% | HA:%s", g_forcaCompraPct, g_forcaVendaPct, (g_haDirecao==1?"VERDE":"VERM")));
   ObjectSetString(0, PFX + "Inf3", OBJPROP_TEXT, StringFormat("MAPO: %.0f%% | Prox: %.0f%%", g_mapoPer, g_mapoProx));
   ObjectSetString(0, PFX + "Inf4", OBJPROP_TEXT, StringFormat("Dia: $%.2f (%.2f%%)", lDia, lPct));
   ObjectSetInteger(0, PFX + "Inf4", OBJPROP_COLOR, (lDia >= 0) ? clrLimeGreen : clrTomato);

   ObjectSetString(0, PFX + "BtnAuto", OBJPROP_TEXT, g_autoAtivo ? "AUTO: LIGADO" : "AUTO: PAUSADO");
   ObjectSetInteger(0, PFX + "BtnAuto", OBJPROP_BGCOLOR, g_autoAtivo ? clrForestGreen : C'90,60,30');
   ObjectSetString(0, PFX + "BtnModo", OBJPROP_TEXT, "MODO: " + IntegerToString((int)g_modoAtual));

   double rUsd = (InpTipoRisco == RISCO_EM_DOLAR) ? InpValorRisco : (bal * InpValorRisco / 100.0);
   ObjectSetString(0, PFX + "Rod", OBJPROP_TEXT, StringFormat("Risco: $%.2f | RR Min: %.0f%%", rUsd, InpRetornoMinimoPct));
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK) return;

   // Painel manual primeiro: se tratar o clique, encerra aqui.
   if(StringFind(sparam, PFX + "M") == 0)
     {
      if(TratarPainelManual(sparam))
        {
         ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
         ChartRedraw(0);
         return;
        }
     }


   if(sparam == PFX + "BtnAuto") { g_autoAtivo = !g_autoAtivo; ObjectSetInteger(0, sparam, OBJPROP_STATE, false); }
   else if(sparam == PFX + "BtnModo")
   {
      int m = (int)g_modoAtual + 1; if(m > 6) m = 1;
      g_modoAtual = (ENUM_MODO_SETUP)m;
      RecalcularTudo();
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   }
   else if(sparam == PFX + "BtnBuy")
   {
      double ask = symInfo.Ask();
      double sl = (g_aimaValor > 0 && g_aimaValor < ask) ? (g_aimaValor - g_atrAtual * 0.3) : (ask * (1.0 - InpStopPadraoManual / 100.0));
      double tp = ask + MathAbs(ask - sl) * (InpRetornoMinimoPct / 100.0);
      EnviarOrdemReal(ORDER_TYPE_BUY, ask, sl, tp, "Manual_Buy");
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   }
   else if(sparam == PFX + "BtnSell")
   {
      double bid = symInfo.Bid();
      double sl = (g_aimaValor > 0 && g_aimaValor > bid) ? (g_aimaValor + g_atrAtual * 0.3) : (bid * (1.0 + InpStopPadraoManual / 100.0));
      double tp = bid - MathAbs(sl - bid) * (InpRetornoMinimoPct / 100.0);
      EnviarOrdemReal(ORDER_TYPE_SELL, bid, sl, tp, "Manual_Sell");
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   }
   else if(sparam == PFX + "BtnBE")
   {
      int d = (int)symInfo.Digits();
      for(int i = PositionsTotal() - 1; i >= 0; i--)
         if(posInfo.SelectByIndex(i) && posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber)
            trade.PositionModify(posInfo.Ticket(), NormalizeDouble(posInfo.PriceOpen(), d), posInfo.TakeProfit());
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   }
   else if(sparam == PFX + "BtnClose")
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
         if(posInfo.SelectByIndex(i) && posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber)
            trade.PositionClose(posInfo.Ticket());
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   }
}

//====================================================================
// 12. AUXILIARES
//====================================================================
bool VerificarLicenca()
{
   if(LICENCA_LIBERAR_DEMO && AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_DEMO) return true;
   if(TimeCurrent() > LICENCA_VALIDADE) return false;
   long login = AccountInfoInteger(ACCOUNT_LOGIN);
   for(int i = 0; i < ArraySize(CONTAS_AUTORIZADAS); i++)
      if(CONTAS_AUTORIZADAS[i] == login && login != 0) return true;
   return false;
}

void AtualizarControleDiario()
{
   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   if(dt.day_of_year != g_diaAtual)
   {
      g_diaAtual = dt.day_of_year;
      g_saldoInicioDia = AccountInfoDouble(ACCOUNT_BALANCE);
      g_bloqueioDiario = false; g_motivoBloqueio = "";
   }
   if(g_saldoInicioDia <= 0) return;
   double resPct = ((AccountInfoDouble(ACCOUNT_BALANCE) - g_saldoInicioDia + CalcularLucroFlutuante()) / g_saldoInicioDia) * 100.0;
   if(InpMetaDiariaPct > 0 && resPct >= InpMetaDiariaPct && !g_bloqueioDiario) { g_bloqueioDiario = true; g_motivoBloqueio = "META DIÁRIA BATIDA!"; }
   else if(InpPerdaMaximaDiaPct > 0 && resPct <= -InpPerdaMaximaDiaPct && !g_bloqueioDiario) { g_bloqueioDiario = true; g_motivoBloqueio = "STOP DIÁRIO ATINGIDO!"; }
}

int ContarPosicoesAbertas()
{
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(posInfo.SelectByIndex(i) && posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber) c++;
   return c;
}

double CalcularLucroFlutuante()
{
   double p = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(posInfo.SelectByIndex(i) && posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber) p += posInfo.Profit() + posInfo.Swap();
   return p;
}

ENUM_ORDER_TYPE_FILLING DetectarFillingMode()
{
   uint f = (uint)SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((f & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK) return ORDER_FILLING_FOK;
   if((f & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC) return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
}

void CriarOuMoverLinha(string n, datetime t1, double p, datetime t2, color c, ENUM_LINE_STYLE st)
{
   if(p <= 0) return;
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_TREND, 0, t1, p, t2, p);
   else { ObjectMove(0, n, 0, t1, p); ObjectMove(0, n, 1, t2, p); }
   ObjectSetInteger(0, n, OBJPROP_COLOR, c); ObjectSetInteger(0, n, OBJPROP_STYLE, st); ObjectSetInteger(0, n, OBJPROP_RAY_RIGHT, true);
}

void DesenharRetangulo(string n, datetime t1, double p1, datetime t2, double p2, color c)
{
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
   else { ObjectMove(0, n, 0, t1, p1); ObjectMove(0, n, 1, t2, p2); }
   ObjectSetInteger(0, n, OBJPROP_COLOR, c); ObjectSetInteger(0, n, OBJPROP_FILL, true); ObjectSetInteger(0, n, OBJPROP_BACK, true);
}

void DesenharTexto(string n, datetime t, double p, string txt, color c)
{
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_TEXT, 0, t, p);
   else ObjectMove(0, n, 0, t, p);
   ObjectSetString(0, n, OBJPROP_TEXT, txt); ObjectSetInteger(0, n, OBJPROP_COLOR, c); ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 8);
}

void CriarRetanguloPainel(string n, int x, int y, int w, int h, color bg, color bd)
{
   ObjectCreate(0, n, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w); ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg); ObjectSetInteger(0, n, OBJPROP_BORDER_COLOR, bd);
}

void CriarLabelPainel(string n, int x, int y, string txt, color c, int sz, bool b)
{
   ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, n, OBJPROP_TEXT, txt); ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, sz); ObjectSetString(0, n, OBJPROP_FONT, b ? "Segoe UI Bold" : "Segoe UI");
}

void CriarBotao(string n, int x, int y, int w, int h, string txt, color bg)
{
   ObjectCreate(0, n, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w); ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetString(0, n, OBJPROP_TEXT, txt); ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_COLOR, clrWhite); ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 8);
}