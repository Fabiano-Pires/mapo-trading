//+------------------------------------------------------------------+
//|                                        BRV6_PAINEL_TRADE.mq5     |
//|  Painel de operacao: compra/venda, grid (market/limit/stop/      |
//|  stop-limit), fechar tudo, pausa, AUTO no sinal UT Bot + HMA,    |
//|  trailing stop com step, break-even e linha de stop arrastavel.  |
//|                                                                  |
//|  AVISO: envia ordens REAIS na conta conectada. Teste em DEMO.    |
//|  Nao ha garantia de resultado; backtest nao prova lucro futuro.  |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka PRO"
#property version   "1.00"
#property description "Painel manual/auto com grid, trailing e SL arrastavel"

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>

// micro-estrutura por ticks reais (include do projeto original)
#include <Impulso10s.mqh>

//=== ENUMS ==========================================================
enum ENUM_TIPO_GRID
  {
   GRID_MARKET    = 0,   // Market
   GRID_LIMIT     = 1,   // Limit
   GRID_STOP      = 2,   // Stop
   GRID_STOPLIMIT = 3    // Stop Limit
  };

//=== INPUTS =========================================================
input group "=== GERAL ==="
input long   InpMagicBase     = 20261200; // Base da familia de magic (conta todas as instancias)
input bool   InpLogCSV        = true;      // Gravar cada negocio em CSV (MQL5\Files)
input bool   InpContarTodas    = true;    // Contar TODAS as posicoes da conta (inclusive de outros robos/manuais)
input double InpMargemLivrePct = 30.0;    // Margem livre minima que deve sobrar DEPOIS da ordem (% do equity)
input double InpRiscoUSD     = 0.0;      // Risco por operacao em USD (0 = usa o lote fixo)
input double InpMetaDia      = 0.0;      // Meta de lucro do dia em USD (0 = sem meta)
input bool   InpMetaFechar   = false;    // Fechar as posicoes ao bater a meta do dia
input double InpMaxPerdaDia  = 0.0;      // Perda maxima no dia em USD (0 = sem limite)
input double InpMargemNivelPct = 300.0;   // Nivel de margem minimo para abrir nova ordem (%)
input int    InpMaxPosicoesTotal = 0;     // Maximo de posicoes da familia na conta (0 = sem limite)
input long   InpMagic        = 20261217;  // Magic number
input double InpLote         = 0.01;      // Lote inicial
input int    InpDesvio       = 20;        // Desvio/slippage (pontos)
input string InpComentario   = "BRV6";    // Comentario das ordens

input group "=== STOP / ALVO ==="
input int    InpSLPoints     = 600;       // Stop em pontos (0 = usa ATR)
input double InpSLAtrMult    = 1.5;       // Stop = ATR x (se SLPoints = 0)
input int    InpTPPoints     = 0;         // Alvo em pontos (0 = sem TP)

input group "=== TRAILING / BREAK-EVEN ==="
input bool   InpTrailOn      = true;      // Trailing ligado ao iniciar
input int    InpTrailStart   = 300;       // Comeca o trailing com lucro de X pontos
input int    InpTrailDist    = 250;       // Distancia do trailing (pontos)
input int    InpTrailStep    = 50;        // Passo minimo para mover (pontos)
input bool   InpTrailAuto   = false;     // Trailing adaptativo pelo ATR (ignora os pontos acima)
input double InpTrailKStart = 0.50;      // auto: start = K x ATR
input double InpTrailKDist  = 0.30;      // auto: dist  = K x ATR (minimo = spread + stops level)
input double InpTrailKStep  = 0.10;      // auto: step  = K x ATR
input bool   InpBEOn         = true;      // Break-even ligado ao iniciar
input int    InpBEStart      = 200;       // Break-even ao atingir X pontos
input int    InpBEOffset     = 20;        // Folga do break-even (pontos)

input group "=== AUTO (SINAL) ==="
input bool   InpAutoOn       = false;     // AUTO ligado ao iniciar (executa no sinal)
input bool   InpAutoOposto   = true;      // Fecha posicao no sinal contrario
input double InpUtKey        = 3.0;       // Sensibilidade UT Bot (Key)
input int    InpHmaPeriodo   = 31;        // Filtro Hull MA
input int    InpAtrPeriodo   = 14;        // Periodo ATR
input bool   InpSinalHA      = true;      // Sinal sobre Heiken Ashi

input group "=== GRID ==="
input ENUM_TIPO_GRID InpTipoGrid = GRID_LIMIT; // Tipo inicial do grid
input int    InpNGrid        = 3;         // Quantidade de ordens do grid
input int    InpGridStep     = 300;       // Passo entre ordens (pontos)
input double InpGridLoteMult = 1.0;       // Multiplicador de lote por nivel
input int    InpGridSLPoints = 600;       // Stop de cada ordem do grid (0 = sem)
input int    InpGridTPPoints = 600;       // Alvo de cada ordem do grid (0 = sem)
input int    InpGridStopLimOffset = 30;   // Offset do stop-limit (pontos)

input group "=== VISUAL ==="
input color  InpCorFundo     = C'24,24,24';    // Fundo do painel
input color  InpCorBotao     = C'58,58,58';    // Botao inativo
input color  InpCorAtivo     = C'255,204,0';   // Botao ativo (amarelo)
input color  InpCorTexto     = C'200,200,200'; // Texto
input int    InpFonteSize    = 8;              // Tamanho da fonte
input bool   InpMostraLucro  = true;           // Mostrar resultado aberto
input int    InpPainelX      = -1;             // X do painel (-1 = automatico)
input int    InpPainelY      = -1;             // Y do painel (-1 = centralizado)

input group "=== MICRO 10 SEGUNDOS (TICKS) ==="
input bool   InpMicroOn       = true;      // Mostrar o micro 10s no painel
input int    InpMicroSegundos = 10;        // Janela do micro (segundos)
input int    InpMicroMinTicks = 8;         // Ticks minimos na janela
input bool   InpMicroFiltro   = false;     // AUTO so entra se o micro concordar

enum ENUM_MICRO_MODO
  {
   MICRO_DIR  = 0,  // Direcao dos ticks
   MICRO_3MA  = 1   // 3 medias no 10s (EMA9 / EMA21 / RMA50)
  };

input group "=== FUNIL DE 4 ETAPAS (opcional) ==="
input bool   InpFunilOn       = false;     // AUTO so entra se passar no funil
input int    InpFunilMacroMA  = 50;        // MA do macro (H4 + D1)
input int    InpFunilSlope    = 3;         // Barras para medir a inclinacao
input int    InpFunilCorpoMin = 50;        // Corpo minimo do candle de 10s (%)
input int    InpFunilEspacoX  = 8;         // Espaco restante minimo (x spread)

input group "=== JANELA DE OPERACAO (horario do PC) ==="
input bool   InpJanelaOn    = false;      // AUTO so abre dentro da janela abaixo
input int    InpJanelaDiaIni = 0;         // Dia inicial (0=domingo ... 6=sabado)
input int    InpJanelaHrIni  = 20;        // Hora inicial (0-23)
input int    InpJanelaDiaFim = 5;         // Dia final (0=domingo ... 6=sabado)
input int    InpJanelaHrFim  = 12;        // Hora final (0-23)
input bool   InpJanelaFechar = false;     // Fechar as posicoes quando sair da janela
input ENUM_MICRO_MODO InpMicroModo = MICRO_DIR; // Gatilho do micro: direcao ou 3 medias

//=== GLOBAIS ========================================================
#define PREFIX "BRV7_"
#define NBTN   18

CTrade        trade;
CPositionInfo pos;
CSymbolInfo   sym;

int    hAtr = INVALID_HANDLE;
int    hFunMA_H4    = INVALID_HANDLE;
int    hFunMA_D1    = INVALID_HANDLE;
int    hFunBB_M15   = INVALID_HANDLE;
int    hFunBB_M5    = INVALID_HANDLE;
int    hFunF_M15    = INVALID_HANDLE;
int    hFunF_M5     = INVALID_HANDLE;
int    hFunS_M15    = INVALID_HANDLE;
int    hFunS_M5     = INVALID_HANDLE;
int    hFunMacd_M15 = INVALID_HANDLE;
int    hFunMacd_M5  = INVALID_HANDLE;

bool   gAuto   = false;
bool   gPausa  = false;
bool   gTrail  = false;
bool   gBE     = false;
int    gTipoGrid = 1;
int    gNGrid    = 3;
int    gStepPts  = 300;
double gLote     = 0.01;
datetime gUltimoSinal = 0;
uint     gUltimoPainel = 0;
int      gPX = 10;      // posicao X do painel (borda esquerda)
int      gPY = 200;     // posicao Y do painel (meio vertical)

string P;
string gBtnId[NBTN]  = {"BUY","SELL","CLOSE","GBUY","GSELL","DELPEND",
                        "TIPO","GN-","GN+","GS-","GS+","SLLINE",
                        "AUTO","PAUSE","TRAIL","BE","LOT-","LOT+"};
int    gBtnCol[NBTN] = {0,1,2, 0,1,2, 0,1,2, 0,1,2, 0,1,2, 0,1,2};
int    gBtnRow[NBTN] = {0,0,0, 1,1,1, 2,2,2, 3,3,3, 4,4,4, 5,5,5};

//+------------------------------------------------------------------+
string TipoTxt()
  {
   switch(gTipoGrid)
     {
      case 0:  return " MARKET";
      case 1:  return " LIMIT";
      case 2:  return " STOP";
      default: return " STOPL";
     }
  }

int VolDigits()
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st <= 0.0) return 2;
   int d = 0;
   double v = st;
   while(v < 1.0 && d < 8) { v *= 10.0; d++; }
   return d;
  }

double LoteNorm(double v)
  {
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st <= 0.0) st = 0.01;
   if(mn <= 0.0) mn = st;
   v = MathRound(v / st) * st;
   if(v < mn) v = mn;
   if(v > mx) v = mx;
   return NormalizeDouble(v, VolDigits());
  }

double MinDist()
  {
   double sl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double fr = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * _Point;
   double d  = MathMax(sl, fr);
   if(d < 10 * _Point) d = 10 * _Point;
   return d;
  }

double AtrAtual()
  {
   if(hAtr == INVALID_HANDLE) return 0.0;

   hFunMA_H4    = iMA(_Symbol, PERIOD_H4,  InpFunilMacroMA, 0, MODE_EMA, PRICE_CLOSE);
   hFunMA_D1    = iMA(_Symbol, PERIOD_D1,  InpFunilMacroMA, 0, MODE_EMA, PRICE_CLOSE);
   hFunBB_M15   = iBands(_Symbol, PERIOD_M15, 20, 0, 2.0, PRICE_CLOSE);
   hFunBB_M5    = iBands(_Symbol, PERIOD_M5,  20, 0, 2.0, PRICE_CLOSE);
   hFunF_M15    = iMA(_Symbol, PERIOD_M15,  9, 0, MODE_EMA, PRICE_CLOSE);
   hFunF_M5     = iMA(_Symbol, PERIOD_M5,   9, 0, MODE_EMA, PRICE_CLOSE);
   hFunS_M15    = iMA(_Symbol, PERIOD_M15, 21, 0, MODE_EMA, PRICE_CLOSE);
   hFunS_M5     = iMA(_Symbol, PERIOD_M5,  21, 0, MODE_EMA, PRICE_CLOSE);
   hFunMacd_M15 = iMACD(_Symbol, PERIOD_M15, 12, 26, 9, PRICE_CLOSE);
   hFunMacd_M5  = iMACD(_Symbol, PERIOD_M5,  12, 26, 9, PRICE_CLOSE);

   if(InpFunilOn && (hFunMA_H4 == INVALID_HANDLE || hFunMA_D1 == INVALID_HANDLE ||
                     hFunBB_M15 == INVALID_HANDLE || hFunBB_M5 == INVALID_HANDLE ||
                     hFunMacd_M15 == INVALID_HANDLE || hFunMacd_M5 == INVALID_HANDLE))
     { Print("BRV6: funil ligado, mas falhou criar os indicadores auxiliares."); return INIT_FAILED; }
   double a[];
   if(CopyBuffer(hAtr, 0, 0, 2, a) < 1) return 0.0;
   return a[0];
  }

double StopDist()
  {
   if(InpSLPoints > 0) return InpSLPoints * _Point;
   double a = AtrAtual();
   if(a <= 0.0) return 0.0;
   return MathMax(a * InpSLAtrMult, MinDist());
  }

bool NegociacaoOk()
  {
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
     { Print("BRV6: AutoTrading desligado no terminal."); return false; }
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))
     { Print("BRV6: conta nao permite negociacao."); return false; }
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
     { Print("BRV6: EA sem permissao de negociacao."); return false; }
   long modo = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(modo == SYMBOL_TRADE_MODE_DISABLED || modo == SYMBOL_TRADE_MODE_CLOSEONLY)
     { Print("BRV6: simbolo nao aceita ordens novas agora."); return false; }
   return true;
  }

//+------------------------------------------------------------------+
//| sinal UT Bot + HMA + Heiken Ashi (barra fechada)                 |
//+------------------------------------------------------------------+
double BrWma(const double &a[], const int t, const int len)
  {
   int sz = ArraySize(a);
   if(len <= 0 || t < len - 1 || t >= sz) return (t >= 0 && t < sz) ? a[t] : 0.0;
   double s = 0.0, w = 0.0;
   for(int i = 0; i < len; i++)
     {
      double ww = (double)(len - i);
      s += a[t - i] * ww;
      w += ww;
     }
   return (w > 0.0) ? s / w : a[t];
  }

int SinalFechado()
  {
   int n = MathMin(Bars(_Symbol, _Period), 500);
   if(n < 120) return 0;
   MqlRates r[];
   if(CopyRates(_Symbol, _Period, 0, n, r) <= 0) return 0;
   ArraySetAsSeries(r, false);

   double cl[], haO[], haC[], atr[], dif[], hma[], trl[];
   ArrayResize(cl, n);   ArrayResize(haO, n); ArrayResize(haC, n);
   ArrayResize(atr, n);  ArrayResize(dif, n); ArrayResize(hma, n);
   ArrayResize(trl, n);

   int half = MathMax(1, (int)MathRound(InpHmaPeriodo / 2.0));
   int sqn  = MathMax(1, (int)MathRound(MathSqrt((double)InpHmaPeriodo)));
   int atrP = MathMax(1, InpAtrPeriodo);

   for(int i = 0; i < n; i++)
     {
      double o = r[i].open, h = r[i].high, l = r[i].low, c = r[i].close;
      cl[i] = c;
      if(i == 0) { haO[i] = (o + c) / 2.0; haC[i] = (o + h + l + c) / 4.0; }
      else
        {
         haO[i] = (haO[i - 1] + haC[i - 1]) / 2.0;
         haC[i] = (o + h + l + c) / 4.0;
        }
      double tr = (i == 0) ? (h - l)
                  : MathMax(h - l, MathMax(MathAbs(h - r[i - 1].close), MathAbs(l - r[i - 1].close)));
      atr[i] = (i == 0) ? tr : (atr[i - 1] * (atrP - 1) + tr) / atrP;
      dif[i] = 2.0 * BrWma(cl, i, half) - BrWma(cl, i, InpHmaPeriodo);
     }
   for(int i = 0; i < n; i++) hma[i] = BrWma(dif, i, sqn);

   for(int i = 0; i < n; i++)
     {
      double src   = InpSinalHA ? haC[i] : cl[i];
      double nLoss = InpUtKey * atr[i];
      if(i == 0) trl[i] = src - nLoss;
      else
        {
         if(src > trl[i - 1]) trl[i] = MathMax(trl[i - 1], src - nLoss);
         else                 trl[i] = MathMin(trl[i - 1], src + nLoss);
        }
     }

   int k = n - 2;                       // ultima barra fechada
   if(k < 3) return 0;
   double s0 = InpSinalHA ? haC[k]     : cl[k];
   double s1 = InpSinalHA ? haC[k - 1] : cl[k - 1];
   bool up = (hma[k] > hma[k - 1]);
   if(s1 < trl[k - 1] && s0 > trl[k] && up)  return 1;
   if(s1 > trl[k - 1] && s0 < trl[k] && !up) return -1;
   return 0;
  }

//+------------------------------------------------------------------+
//| ordens                                                           |
//+------------------------------------------------------------------+
int DirPosicao()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(pos.SelectByIndex(i))
         if(pos.Symbol() == _Symbol && pos.Magic() == InpMagic)
            return (pos.PositionType() == POSITION_TYPE_BUY) ? 1 : -1;
   return 0;
  }

bool AbreMercado(int dir, double lote, const string tag)
  {
   if(gPausa) { Print("BRV6: pausado, ordem ignorada."); return false; }
   if(!NegociacaoOk()) return false;

   lote = LoteNorm(lote);

   // trava de risco: soma de posicoes de TODAS as instancias da familia
   if(InpMaxPosicoesTotal > 0)
     {
      int totFam = TotalContado();
      if(totFam >= InpMaxPosicoesTotal)
        {
         PrintFormat("BRV6: limite da familia atingido (%d/%d) - ordem %s cancelada.",
                     totFam, InpMaxPosicoesTotal, tag);
         return false;
        }
     }
   double dist = StopDist();
   if(dist <= 0.0)
     { Print("BRV6: stop invalido (configure InpSLPoints ou ATR). Cancelado."); return false; }

   if(InpRiscoUSD > 0.0) lote = LotePorRisco(dir, dist / _Point);

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl = 0.0, tp = 0.0;
   if(dir > 0)
     {
      sl = NormalizeDouble(ask - dist, _Digits);
      if(InpTPPoints > 0) tp = NormalizeDouble(ask + InpTPPoints * _Point, _Digits);
     }
   else
     {
      sl = NormalizeDouble(bid + dist, _Digits);
      if(InpTPPoints > 0) tp = NormalizeDouble(bid - InpTPPoints * _Point, _Digits);
     }

   double margem = 0.0;
   ENUM_ORDER_TYPE ot = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!OrderCalcMargin(ot, _Symbol, lote, (dir > 0 ? ask : bid), margem))
     { Print("BRV6: nao consegui calcular a margem. Ordem cancelada."); return false; }

   double livre  = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double nivel  = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);

   // 1) a ordem tem de caber na margem livre, com sobra
   if(margem > livre)
     { PrintFormat("BRV6: margem insuficiente (precisa %.2f, livre %.2f)", margem, livre); return false; }

   // 2) depois de abrir, tem de sobrar margem livre minima (% do equity)
   if(InpMargemLivrePct > 0.0 && equity > 0.0)
     {
      double sobraPct = (livre - margem) / equity * 100.0;
      if(sobraPct < InpMargemLivrePct)
        {
         PrintFormat("BRV6: sobraria so %.1f%% de margem livre (minimo %.1f%%). Ordem cancelada.",
                     sobraPct, InpMargemLivrePct);
         return false;
        }
     }

   // 3) nivel de margem da conta (protecao quando ja ha posicoes)
   if(nivel > 0.0 && InpMargemNivelPct > 0.0 && nivel < InpMargemNivelPct)
     {
      PrintFormat("BRV6: nivel de margem %.0f%% abaixo do minimo %.0f%%. Ordem cancelada.",
                  nivel, InpMargemNivelPct);
      return false;
     }

   // meta do dia: se ja ganhou o suficiente, para de abrir
   if(InpMetaDia > 0.0)
     {
      double ganho = ResultadoDiaFamilia();
      if(ganho >= InpMetaDia)
        {
         PrintFormat("BRV6: meta do dia atingida (%.2f de %.2f) - ordem %s bloqueada.",
                     ganho, InpMetaDia, tag);
         return false;
        }
     }

   // trava de perda diaria: soma dos negocios da familia fechados hoje
   if(InpMaxPerdaDia > 0.0)
     {
      double dia = ResultadoDiaFamilia();
      if(dia <= -InpMaxPerdaDia)
        {
         PrintFormat("BRV6: perda do dia %.2f atingiu o limite %.2f - ordem %s cancelada.",
                     dia, InpMaxPerdaDia, tag);
         return false;
        }
     }

   bool ok = (dir > 0) ? trade.Buy(lote, _Symbol, 0.0, sl, tp, InpComentario + " " + tag)
                       : trade.Sell(lote, _Symbol, 0.0, sl, tp, InpComentario + " " + tag);
   if(!ok || (trade.ResultRetcode() != TRADE_RETCODE_DONE &&
              trade.ResultRetcode() != TRADE_RETCODE_PLACED))
     {
      PrintFormat("BRV6: falha ordem %s ret=%d (%s)", tag, trade.ResultRetcode(),
                  trade.ResultRetcodeDescription());
      return false;
     }
   PrintFormat("BRV6: %s %.2f lotes ok (order %I64u)", tag, lote, trade.ResultOrder());
   return true;
  }

ENUM_ORDER_TYPE_FILLING FillMode()
  {
   long fm = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((fm & SYMBOL_FILLING_FOK) != 0) return ORDER_FILLING_FOK;
   if((fm & SYMBOL_FILLING_IOC) != 0) return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
  }

bool SendStopLimit(int dir, double lote, double gatilho, double limite,
                   double sl, double tp, const string tag)
  {
   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);
   req.action       = TRADE_ACTION_PENDING;
   req.symbol       = _Symbol;
   req.volume       = lote;
   req.type         = (dir > 0) ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT;
   req.price        = NormalizeDouble(gatilho, _Digits);
   req.stoplimit    = NormalizeDouble(limite, _Digits);
   req.sl           = sl;
   req.tp           = tp;
   req.magic        = InpMagic;
   req.type_time    = ORDER_TIME_GTC;
   req.type_filling = FillMode();
   req.comment      = InpComentario + " " + tag;
   if(!OrderSend(req, res))
     {
      PrintFormat("BRV6: stoplimit falhou ret=%d (%s)", res.retcode, res.comment);
      return false;
     }
   if(res.retcode != TRADE_RETCODE_DONE && res.retcode != TRADE_RETCODE_PLACED)
     {
      PrintFormat("BRV6: stoplimit ret=%d (%s)", res.retcode, res.comment);
      return false;
     }
   return true;
  }

bool AbrePendente(int dir, double lote, double preco, const string tag)
  {
   if(gPausa) { Print("BRV6: pausado, ordem ignorada."); return false; }
   if(!NegociacaoOk()) return false;

   lote = LoteNorm(lote);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double md  = MinDist();
   preco = NormalizeDouble(preco, _Digits);

   double sl = 0.0, tp = 0.0;
   if(InpGridSLPoints > 0)
      sl = NormalizeDouble(dir > 0 ? preco - InpGridSLPoints * _Point
                                   : preco + InpGridSLPoints * _Point, _Digits);
   if(InpGridTPPoints > 0)
      tp = NormalizeDouble(dir > 0 ? preco + InpGridTPPoints * _Point
                                   : preco - InpGridTPPoints * _Point, _Digits);

   bool ok = false;
   if(gTipoGrid == 1)                                   // LIMIT
     {
      if(dir > 0 && preco > ask - md) { Print("BRV6: limit compra deve ficar abaixo do Ask."); return false; }
      if(dir < 0 && preco < bid + md) { Print("BRV6: limit venda deve ficar acima do Bid."); return false; }
      ok = (dir > 0) ? trade.BuyLimit(lote, preco, _Symbol, sl, tp, ORDER_TIME_GTC, 0, tag)
                     : trade.SellLimit(lote, preco, _Symbol, sl, tp, ORDER_TIME_GTC, 0, tag);
     }
   else if(gTipoGrid == 2)                              // STOP
     {
      if(dir > 0 && preco < ask + md) { Print("BRV6: stop compra deve ficar acima do Ask."); return false; }
      if(dir < 0 && preco > bid - md) { Print("BRV6: stop venda deve ficar abaixo do Bid."); return false; }
      ok = (dir > 0) ? trade.BuyStop(lote, preco, _Symbol, sl, tp, ORDER_TIME_GTC, 0, tag)
                     : trade.SellStop(lote, preco, _Symbol, sl, tp, ORDER_TIME_GTC, 0, tag);
     }
   else                                                 // STOP LIMIT
     {
      if(dir > 0 && preco < ask + md) { Print("BRV6: stop-limit compra deve ficar acima do Ask."); return false; }
      if(dir < 0 && preco > bid - md) { Print("BRV6: stop-limit venda deve ficar abaixo do Bid."); return false; }
      double lim = NormalizeDouble(preco + dir * InpGridStopLimOffset * _Point, _Digits);
      ok = SendStopLimit(dir, lote, preco, lim, sl, tp, tag);
     }

   if(!ok)
      PrintFormat("BRV6: falha %s ret=%d (%s)", tag, trade.ResultRetcode(),
                  trade.ResultRetcodeDescription());
   return ok;
  }

void Grid(int dir)
  {
   if(gPausa) { Print("BRV6: pausado."); return; }
   if(!NegociacaoOk()) return;

   double ask  = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid  = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double base = (dir > 0) ? ask : bid;
   int feitas = 0;

   for(int i = 0; i < gNGrid; i++)
     {
      double lote = LoteNorm(gLote * MathPow(InpGridLoteMult, i));
      if(gTipoGrid == 0)                                // MARKET
        {
         if(AbreMercado(dir, lote, "GRID")) feitas++;
         continue;
        }
      double dist  = gStepPts * _Point * (i + 1);
      double preco = (gTipoGrid == 2) ? (dir > 0 ? base + dist : base - dist)
                                      : (dir > 0 ? base - dist : base + dist);
      if(AbrePendente(dir, lote, preco, "GRID")) feitas++;
     }
   PrintFormat("BRV6: grid %s -> %d/%d ordens", (dir > 0 ? "compra" : "venda"), feitas, gNGrid);
  }

void FechaTudo()
  {
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!pos.SelectByIndex(i)) continue;
      if(pos.Symbol() != _Symbol || pos.Magic() != InpMagic) continue;
      if(trade.PositionClose(pos.Ticket())) n++;
      else PrintFormat("BRV6: falha fechar %I64u ret=%d", pos.Ticket(), trade.ResultRetcode());
     }
   PrintFormat("BRV6: %d posicao(oes) fechada(s).", n);
  }

void DeletaPendentes()
  {
   int n = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((long)OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      if(trade.OrderDelete(tk)) n++;
     }
   PrintFormat("BRV6: %d pendente(s) removida(s).", n);
  }


//+------------------------------------------------------------------+
//| Trailing efetivo: fixo em pontos OU adaptativo pelo ATR.          |
//| No modo ATR a distancia nunca fica menor que spread + stops level,|
//| senao o stop e recusado pelo servidor ou vira ruido.              |
//+------------------------------------------------------------------+
void TrailEfetivo(double &pStart, double &pDist, double &pStep)
  {
   pStart = (double)InpTrailStart;
   pDist  = (double)InpTrailDist;
   pStep  = (double)InpTrailStep;
   if(!InpTrailAuto || _Point <= 0.0) return;

   double a = 0.0;
   double b[];
   if(CopyBuffer(hAtr, 0, 0, 1, b) == 1) a = b[0];
   if(a <= 0.0) return;

   double aPts   = a / _Point;
   double spread = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / _Point;
   double minD   = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) + spread + 5.0;

   pStart = MathMax(InpTrailKStart * aPts, 1.0);
   pDist  = MathMax(InpTrailKDist  * aPts, minD);
   pStep  = MathMax(InpTrailKStep  * aPts, 1.0);
  }
//+------------------------------------------------------------------+
//| gestao: trailing / break-even                                    |
//+------------------------------------------------------------------+
void GerePosicoes()
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double md  = MinDist();

   double efStart = 0.0, efDist = 0.0, efStep = 0.0;
   TrailEfetivo(efStart, efDist, efStep);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!pos.SelectByIndex(i)) continue;
      if(pos.Symbol() != _Symbol || pos.Magic() != InpMagic) continue;

      bool   isBuy = (pos.PositionType() == POSITION_TYPE_BUY);
      double open  = pos.PriceOpen();
      double sl    = pos.StopLoss();
      double tp    = pos.TakeProfit();
      double novo  = sl;
      double preco = isBuy ? bid : ask;
      double lucro = isBuy ? (preco - open) : (open - preco);

      if(gBE && InpBEStart > 0 && lucro >= InpBEStart * _Point)
        {
         double be = isBuy ? open + InpBEOffset * _Point : open - InpBEOffset * _Point;
         if(isBuy  && (sl == 0.0 || be > sl + _Point / 2)) novo = be;
         if(!isBuy && (sl == 0.0 || be < sl - _Point / 2)) novo = be;
        }

      if(gTrail && efDist > 0.0 && lucro >= efStart * _Point)
        {
          double cand  = isBuy ? preco - efDist * _Point : preco + efDist * _Point;
          double passo = efStep * _Point;
         if(isBuy  && cand > novo + passo) novo = cand;
         if(!isBuy && (novo == 0.0 || cand < novo - passo)) novo = cand;
        }

      if(novo == sl) continue;

      novo = NormalizeDouble(novo, _Digits);
      if(isBuy  && novo > bid - md) novo = NormalizeDouble(bid - md, _Digits);
      if(!isBuy && novo < ask + md) novo = NormalizeDouble(ask + md, _Digits);
      if(MathAbs(novo - sl) < _Point / 2) continue;

      if(trade.PositionModify(pos.Ticket(), novo, tp))
         PrintFormat("BRV6: SL %I64u -> %s", pos.Ticket(), DoubleToString(novo, _Digits));
      else
         PrintFormat("BRV6: falha SL %I64u ret=%d (%s)", pos.Ticket(),
                     trade.ResultRetcode(), trade.ResultRetcodeDescription());
     }
  }

//+------------------------------------------------------------------+
//| linha de stop arrastavel                                         |
//+------------------------------------------------------------------+
void SincronizaLinha()
  {
   string nm = P + "SLLINE";

   double sl = 0.0;
   bool   tem = false;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(pos.SelectByIndex(i))
         if(pos.Symbol() == _Symbol && pos.Magic() == InpMagic)
           {
            tem = true;
            if(pos.StopLoss() > 0.0) { sl = pos.StopLoss(); break; }
           }

   if(!tem)
     {
      if(ObjectFind(0, nm) >= 0) ObjectDelete(0, nm);
      return;
     }

   if(ObjectFind(0, nm) < 0)
     {
      ObjectCreate(0, nm, OBJ_HLINE, 0, 0, 0);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, clrTomato);
      ObjectSetInteger(0, nm, OBJPROP_STYLE, STYLE_DASHDOT);
      ObjectSetInteger(0, nm, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, true);
      ObjectSetInteger(0, nm, OBJPROP_SELECTED, false);
      ObjectSetString(0, nm, OBJPROP_TOOLTIP, "Arraste para mover o Stop Loss");
      double p = (sl > 0.0) ? sl : SymbolInfoDouble(_Symbol, SYMBOL_BID);
      ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p);
      ChartRedraw();
      return;
     }

   // nao sobrescreve a linha enquanto ela esta selecionada (usuario arrastando)
   if(ObjectGetInteger(0, nm, OBJPROP_SELECTED) == 0 && sl > 0.0)
     {
      double atual = ObjectGetDouble(0, nm, OBJPROP_PRICE, 0);
      if(MathAbs(atual - sl) > _Point / 2)
         ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, sl);
     }
  }

void AplicarLinha()
  {
   string nm = P + "SLLINE";
   if(ObjectFind(0, nm) < 0) return;
   double preco = ObjectGetDouble(0, nm, OBJPROP_PRICE, 0);
   if(preco <= 0.0) return;

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double md  = MinDist();
   int n = 0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!pos.SelectByIndex(i)) continue;
      if(pos.Symbol() != _Symbol || pos.Magic() != InpMagic) continue;
      bool isBuy = (pos.PositionType() == POSITION_TYPE_BUY);
      double novo = NormalizeDouble(preco, _Digits);
      if(isBuy && novo > bid - md) { Print("BRV6: linha acima do Bid (posicao de compra)."); continue; }
      if(!isBuy && novo < ask + md) { Print("BRV6: linha abaixo do Ask (posicao de venda)."); continue; }
      if(trade.PositionModify(pos.Ticket(), novo, pos.TakeProfit())) n++;
     }
   if(n > 0) PrintFormat("BRV6: linha aplicada em %d posicao(oes): %s", n, DoubleToString(preco, _Digits));
  }

//+------------------------------------------------------------------+
//| auto no sinal                                                    |
//+------------------------------------------------------------------+
void AutoSinal()
  {
   if(!gAuto || gPausa) return;

   // janela de operacao: fora dela nao abre nada novo
   if(InpJanelaOn && !DentroJanela())
     {
      if(InpJanelaFechar)
        {
         static datetime fechouEm = 0;
         if(fechouEm != iTime(_Symbol, _Period, 0))
           {
            fechouEm = iTime(_Symbol, _Period, 0);
            if(DirPosicao() != 0) FechaTudo();
           }
        }
      static datetime avisoJ = 0;
      if(avisoJ != iTime(_Symbol, _Period, 0))
        {
         avisoJ = iTime(_Symbol, _Period, 0);
         Print("BRV6: fora da janela de operacao - AUTO nao abre.");
        }
      return;
     }

   datetime t = iTime(_Symbol, _Period, 0);
   if(t == gUltimoSinal) return;

   int s = SinalFechado();
   if(s == 0) return;

   // funil de 4 etapas (opcional): macro -> direcao -> espaco -> gatilho 10s
   if(InpFunilOn && FunilAvalia(s, true) != s)
     {
      static datetime avisoF = 0;
      if(avisoF != t) { avisoF = t; PrintFormat("BRV6: AUTO bloqueado | %s", gFunilTxt); }
      return;
     }

   // gatilho simples do micro 10s (opcional)
   if(InpMicroOn && InpMicroFiltro)
     {
      int md = MicroDir();
      if(md != s)
        {
         static datetime aviso = 0;
         if(aviso != t)
           {
            aviso = t;
            PrintFormat("BRV6: AUTO aguardando micro %ds (sinal %s, micro %d)",
                        InpMicroSegundos, (s > 0 ? "COMPRA" : "VENDA"), md);
           }
         return;
        }
     }
   gUltimoSinal = t;

   int dir = DirPosicao();
   if(s > 0 && dir > 0) return;
   if(s < 0 && dir < 0) return;

   if(InpAutoOposto && dir != 0 && dir != s) FechaTudo();
   if(DirPosicao() == 0)
     {
      if(AbreMercado(s, gLote, "AUTO"))
         Alert(StringFormat("%s %s: AUTO executou %s", _Symbol, EnumToString(_Period),
                            (s > 0 ? "COMPRA" : "VENDA")));
     }
  }

//+------------------------------------------------------------------+
//| painel                                                           |
//+------------------------------------------------------------------+
void CriaBtn(const string id, int col, int row)
  {
   string nm = P + "B_" + id;
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, gPX + col * 70);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, gPY + 16 + row * 22);
   ObjectSetInteger(0, nm, OBJPROP_XSIZE, 68);
   ObjectSetInteger(0, nm, OBJPROP_YSIZE, 20);
   ObjectSetInteger(0, nm, OBJPROP_ZORDER, 10);
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, InpFonteSize);
   ObjectSetString(0, nm, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, InpCorBotao);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, InpCorTexto);
   ObjectSetInteger(0, nm, OBJPROP_BORDER_COLOR, C'90,90,90');
   ObjectSetInteger(0, nm, OBJPROP_STATE, false);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

//--- painel -----------------------------------------------------------
// Calcula a posicao do painel: borda esquerda, centro vertical.
// O minimo de 190 px evita colidir com o HUD do indicador no topo esquerdo.
void CalcPanelPos()
  {
   long h = ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(h <= 0) h = 600;
   const int alturaPainel = 196;
   int centro = (int)((h - alturaPainel) / 2);
   int minimo = 190;                                  // evita o HUD do indicador
   gPY = (int)MathMax(centro, minimo);
   int limite = (int)MathMax(10, h - alturaPainel - 4); // nao deixa sair da tela
   if(gPY > limite) gPY = limite;
   if(gPY < 10) gPY = 10;

   // Em grafico baixo nao ha espaco para painel + HUD na mesma coluna:
   // o painel desloca para a direita do HUD. Em grafico alto, fica na borda.
   gPX = (h < 420) ? 400 : 10;

   if(InpPainelX >= 0) gPX = InpPainelX;
   if(InpPainelY >= 0) gPY = InpPainelY;
  }

void CriaPainel()
  {
   CalcPanelPos();

   string bg = P + "BG";
   if(ObjectFind(0, bg) < 0) ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, gPX - 6);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, gPY - 8);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, 226);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, 224);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, InpCorFundo);
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, C'70,70,70');
   ObjectSetInteger(0, bg, OBJPROP_BACK, false);
   ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);

   // titulo do painel (deixa claro que e o EA, e nao um objeto solto)
   string tt = P + "T";
   if(ObjectFind(0, tt) < 0) ObjectCreate(0, tt, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, tt, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, tt, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, tt, OBJPROP_XDISTANCE, gPX);
   ObjectSetInteger(0, tt, OBJPROP_YDISTANCE, gPY - 1);
   ObjectSetString(0, tt, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, tt, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, tt, OBJPROP_COLOR, InpCorAtivo);
   ObjectSetString(0, tt, OBJPROP_TEXT, "BRV6 TRADE  " + _Symbol + " " + EnumToString(_Period));
   ObjectSetInteger(0, tt, OBJPROP_ZORDER, 20);
   ObjectSetInteger(0, tt, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, tt, OBJPROP_HIDDEN, true);

   // botoes DEPOIS do fundo: garantia de ficarem visiveis por cima
   for(int i = 0; i < NBTN; i++) CriaBtn(gBtnId[i], gBtnCol[i], gBtnRow[i]);

   for(int k = 0; k < 5; k++)
     {
      string nm = P + "L" + IntegerToString(k);
      if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, gPX);
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, gPY + 152 + k * 12);
      ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, InpCorTexto);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
     }
  }

void AtualizaPainel()
  {
   if(ObjectFind(0, P + "B_BUY") < 0) return;

   string txt[NBTN];
   bool   ativo[NBTN];
   for(int i = 0; i < NBTN; i++) { txt[i] = gBtnId[i]; ativo[i] = false; }

   txt[0]  = "COMPRA";    txt[1]  = "VENDA";     txt[2]  = "FECHAR TUDO";
   txt[3]  = "GRID BUY";  txt[4]  = "GRID SELL"; txt[5]  = "DEL PEND";
   txt[6]  = "TIPO:" + TipoTxt();
   txt[7]  = "GRID-";     txt[8]  = "GRID+" + IntegerToString(gNGrid);
   txt[9]  = "STEP-";     txt[10] = "STEP+" + IntegerToString(gStepPts);
   txt[11] = "LINHA SL";
   txt[12] = (gAuto  ? "AUTO ON"  : "AUTO OFF");  ativo[12] = gAuto;
   txt[13] = (gPausa ? "PAUSA ON" : "PAUSA OFF"); ativo[13] = gPausa;
   txt[14] = (gTrail ? "TRAIL ON" : "TRAIL OFF"); ativo[14] = gTrail;
   txt[15] = (gBE    ? "BE ON"    : "BE OFF");    ativo[15] = gBE;
   txt[16] = "LOTE-";     txt[17] = "LOTE+" + DoubleToString(gLote, VolDigits());

   for(int i = 0; i < NBTN; i++)
     {
      string nm = P + "B_" + gBtnId[i];
      ObjectSetString(0, nm, OBJPROP_TEXT, txt[i]);
      ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, ativo[i] ? InpCorAtivo : InpCorBotao);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, ativo[i] ? clrBlack : InpCorTexto);
     }

   double lucro = 0.0;
   int    abertas = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(pos.SelectByIndex(i))
         if(pos.Symbol() == _Symbol && pos.Magic() == InpMagic)
           { lucro += pos.Profit() + pos.Swap(); abertas++; }

   double spr = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / _Point;
   bool   tradOk  = (bool)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED);
   bool   mqlOk   = (bool)MQLInfoInteger(MQL_TRADE_ALLOWED);
   bool   contaOk = (bool)AccountInfoInteger(ACCOUNT_TRADE_ALLOWED);
   string bloq    = "";
   if(!tradOk)       bloq = "AUTO-TRADING DO TERMINAL OFF (botao verde)";
   else if(!mqlOk)   bloq = "EA SEM PERMISSAO: F7 > Comum > marcar";
   else if(!contaOk) bloq = "CONTA SEM PERMISSAO DE NEGOCIACAO";

   ObjectSetString(0, P + "L0", OBJPROP_TEXT,
                   StringFormat("%s %s | spr %.0f | ATR %.0f pts%s",
                                _Symbol, EnumToString(_Period), spr, AtrAtual() / _Point,
                                (bloq == "" ? "" : "   <<< BLOQUEADO")));
   ObjectSetInteger(0, P + "L0", OBJPROP_COLOR, (bloq == "" ? InpCorTexto : clrOrangeRed));
   ObjectSetString(0, P + "L1", OBJPROP_TEXT,
                   StringFormat("grid %dx%d | SL %d | trail %d/%d |%s",
                                gNGrid, gStepPts, InpSLPoints, InpTrailDist, InpTrailStep,
                                TipoTxt()));
   if(bloq != "")
      ObjectSetString(0, P + "L2", OBJPROP_TEXT, bloq);
   else if(InpMostraLucro)
      ObjectSetString(0, P + "L2", OBJPROP_TEXT,
                      StringFormat("pos %d | aberto %+.2f %s", abertas, lucro,
                                   AccountInfoString(ACCOUNT_CURRENCY)));
   else
      ObjectSetString(0, P + "L2", OBJPROP_TEXT, "");
   ObjectSetInteger(0, P + "L2", OBJPROP_COLOR, (bloq == "" ? InpCorTexto : clrOrangeRed));

   // micro 10s (ticks reais) - atualiza no maximo 1x por segundo
   static datetime sMicroT  = 0;
   static string   sMicroTx = "10s: --";
   static color    sMicroCr = InpCorTexto;
   if(InpMicroOn && TimeCurrent() != sMicroT)
     {
      sMicroT = TimeCurrent();
      Impulso10sData md;
      if(Imp10_Read(_Symbol, InpMicroSegundos, md))
        {
         sMicroTx = StringFormat("10s %s %dt d%+.0f",
                                 (md.dir > 0 ? "ALTA " : (md.dir < 0 ? "BAIXA" : "NEUTRO")),
                                 md.ticks, md.delta / _Point);
         sMicroCr = (md.dir > 0 ? clrLime : (md.dir < 0 ? clrTomato : InpCorTexto));
        }
      else
        { sMicroTx = "10s: sem ticks"; sMicroCr = InpCorTexto; }
     }
   ObjectSetString(0, P + "L3", OBJPROP_TEXT,
                   (InpMicroOn ? sMicroTx + (InpMicroFiltro ? "  filtro ON" : "") : ""));
   ObjectSetInteger(0, P + "L3", OBJPROP_COLOR, sMicroCr);
   if(InpFunilOn) FunilAvalia(0, false);        // status do funil para a tela
   ObjectSetString(0, P + "L4", OBJPROP_TEXT, (InpFunilOn ? gFunilTxt : ""));
   ObjectSetInteger(0, P + "L4", OBJPROP_COLOR,
                    (StringFind(gFunilTxt, "ENTRA") >= 0 ? clrLime : clrSilver));
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| eventos                                                          |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE)
     {
      CriaPainel();          // recentraliza ao redimensionar a janela
      AtualizaPainel();
      return;
     }
   if(id == CHARTEVENT_OBJECT_DRAG)
     {
      if(sparam == P + "SLLINE") AplicarLinha();
      return;
     }
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   if(StringFind(sparam, P + "B_") != 0) return;

   string key = StringSubstr(sparam, StringLen(P + "B_"));
   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);

   if(key == "BUY")          AbreMercado(1, gLote, "MANUAL");
   else if(key == "SELL")    AbreMercado(-1, gLote, "MANUAL");
   else if(key == "CLOSE")   FechaTudo();
   else if(key == "DELPEND") DeletaPendentes();
   else if(key == "GBUY")    Grid(1);
   else if(key == "GSELL")   Grid(-1);
   else if(key == "SLLINE")  SincronizaLinha();
   else if(key == "TIPO")    gTipoGrid = (gTipoGrid + 1) % 4;
   else if(key == "GN-")     gNGrid = (int)MathMax(1, gNGrid - 1);
   else if(key == "GN+")     gNGrid = (int)MathMin(20, gNGrid + 1);
   else if(key == "GS-")     gStepPts = (int)MathMax(20, gStepPts - 20);
   else if(key == "GS+")     gStepPts += 20;
   else if(key == "AUTO")    gAuto = !gAuto;
   else if(key == "PAUSE")   gPausa = !gPausa;
   else if(key == "TRAIL")   gTrail = !gTrail;
   else if(key == "BE")      gBE = !gBE;
   else if(key == "LOT-")    gLote = LoteNorm(gLote - SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
   else if(key == "LOT+")    gLote = LoteNorm(gLote + SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));

   AtualizaPainel();
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   P = PREFIX + IntegerToString(ChartID());

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpDesvio);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.LogLevel(LOG_LEVEL_ERRORS);

   if(!sym.Name(_Symbol)) { Print("BRV6: falha SymbolInfo"); return INIT_FAILED; }
   sym.RefreshRates();

   hAtr = iATR(_Symbol, _Period, InpAtrPeriodo);
   if(hAtr == INVALID_HANDLE) { Print("BRV6: falha ao criar ATR"); return INIT_FAILED; }

   gAuto     = InpAutoOn;
   gTrail    = InpTrailOn;
   gBE       = InpBEOn;
   gTipoGrid = (int)InpTipoGrid;
   gNGrid    = (int)MathMax(1, MathMin(20, InpNGrid));
   gStepPts  = (int)MathMax(20, InpGridStep);
   gLote     = LoteNorm(InpLote);

   CriaPainel();
   AtualizaPainel();

   PrintFormat("BRV6 Painel pronto | %s %s | lote %.2f | AUTO %s | PAUSA %s",
               _Symbol, EnumToString(_Period), gLote,
               (gAuto ? "ON" : "OFF"), (gPausa ? "ON" : "OFF"));
   if(!NegociacaoOk())
      Print("BRV6: atencao, o terminal nao esta pronto para negociar agora.");
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, P);
   if(hAtr != INVALID_HANDLE) IndicatorRelease(hAtr);
   if(hFunMA_H4    != INVALID_HANDLE) IndicatorRelease(hFunMA_H4);
   if(hFunMA_D1    != INVALID_HANDLE) IndicatorRelease(hFunMA_D1);
   if(hFunBB_M15   != INVALID_HANDLE) IndicatorRelease(hFunBB_M15);
   if(hFunBB_M5    != INVALID_HANDLE) IndicatorRelease(hFunBB_M5);
   if(hFunF_M15    != INVALID_HANDLE) IndicatorRelease(hFunF_M15);
   if(hFunF_M5     != INVALID_HANDLE) IndicatorRelease(hFunF_M5);
   if(hFunS_M15    != INVALID_HANDLE) IndicatorRelease(hFunS_M15);
   if(hFunS_M5     != INVALID_HANDLE) IndicatorRelease(hFunS_M5);
   if(hFunMacd_M15 != INVALID_HANDLE) IndicatorRelease(hFunMacd_M15);
   if(hFunMacd_M5  != INVALID_HANDLE) IndicatorRelease(hFunMacd_M5);
   ChartRedraw();
  }

void OnTick()
  {
   ChecaMeta();
   GerePosicoes();
   SincronizaLinha();
   AutoSinal();

   if(GetTickCount() - gUltimoPainel > 500)
     {
      gUltimoPainel = GetTickCount();
      AtualizaPainel();
     }
  }
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| FUNIL DE 4 ETAPAS (portado do FUNIL_DECISAO_V1)                  |
//|  1 macro  : H4 + D1 do mesmo lado da MA e MA inclinada           |
//|  2 direcao: M15 + M5, 3 votos cada (BB, MA 9x21, MACD), 2 de 3   |
//|  3 espaco : quanto resta do candle atual, em multiplos do spread |
//|  4 gatilho: candle de 10s a favor, com corpo minimo e ticks      |
//+------------------------------------------------------------------+
string gFunilTxt = "FUNIL: off";

//--- le 1 valor de um buffer de indicador (0 se falhar)
double Buf1(const int h, const int idx, const int shift)
  {
   if(h == INVALID_HANDLE) return 0.0;
   double b[];
   if(CopyBuffer(h, idx, shift, 1, b) != 1) return 0.0;
   return b[0];
  }

//--- etapa 1: voto do macro
int FunMacro(const int hMA, const ENUM_TIMEFRAMES tf)
  {
   double ma  = Buf1(hMA, 0, 1);
   double maA = Buf1(hMA, 0, 1 + MathMax(1, InpFunilSlope));
   double p   = iClose(_Symbol, tf, 1);
   if(ma <= 0.0 || p <= 0.0 || maA <= 0.0) return 0;
   if(p > ma && ma > maA) return  1;
   if(p < ma && ma < maA) return -1;
   return 0;
  }

//--- etapa 2: 3 votos por timeframe
int FunDirecao(const int hBB, const int hF, const int hS, const int hMacd, const ENUM_TIMEFRAMES tf)
  {
   double base = Buf1(hBB, 0, 1);
   double p    = iClose(_Symbol, tf, 1);
   double f    = Buf1(hF, 0, 1);
   double s    = Buf1(hS, 0, 1);
   double mac  = Buf1(hMacd, 0, 1);
   double sig  = Buf1(hMacd, 1, 1);
   if(base <= 0.0 || p <= 0.0) return 0;

   int v = 0;
   if(p > base)  v++; else if(p < base)  v--;   // Bollinger (posicao)
   if(f > s)     v++; else if(f < s)     v--;   // MA 9 x MA 21
   if(mac > sig) v++; else if(mac < sig) v--;   // MACD x sinal

   if(v >=  2) return  1;
   if(v <= -2) return -1;
   return 0;
  }

//--- medias sobre os candles de 10s (k=2 -> EMA, k=1 -> RMA/Wilder)
void CalcMA10(const double &src[], const int n, const int per, const double k, double &out[])
  {
   ArrayResize(out, n);
   double alpha = (k >= 2.0) ? 2.0 / (per + 1.0) : 1.0 / (double)per;
   double v = (n > 0 ? src[0] : 0.0);
   for(int i = 0; i < n; i++)
     {
      v = (i == 0) ? src[0] : v + alpha * (src[i] - v);
      out[i] = v;
     }
  }

//--- direcao do micro 10s conforme o modo escolhido
int MicroDir()
  {
   int seg = MathMax(1, InpMicroSegundos);

   if(InpMicroModo == MICRO_3MA)
     {
      MqlRates b[];
      int n = Imp10_BuildBars(_Symbol, seg, 120, b);
      if(n < 60) return 0;
      double c[];
      ArrayResize(c, n);
      for(int i = 0; i < n; i++) c[i] = b[i].close;
      double m1[], m2[], m3[];
      CalcMA10(c, n, 9,  2.0, m1);   // EMA 9
      CalcMA10(c, n, 21, 2.0, m2);   // EMA 21
      CalcMA10(c, n, 50, 1.0, m3);   // RMA 50
      int k = n - 1;
      if(m1[k] > m2[k] && m2[k] > m3[k] && c[k] > m1[k]) return  1;
      if(m1[k] < m2[k] && m2[k] < m3[k] && c[k] < m1[k]) return -1;
      return 0;
     }

   Impulso10sData d;
   if(!Imp10_Read(_Symbol, seg, d)) return 0;
   if(d.ticks < InpMicroMinTicks) return 0;
   return d.dir;
  }

//--- etapa 4: gatilho no candle de 10s que esta em formacao
bool MicroGatilho(const int sinal)
  {
   MqlRates b[];
   int n = Imp10_BuildBars(_Symbol, MathMax(1, InpMicroSegundos), 90, b);
   if(n < 3) return false;

   int    ult = n - 1;
   double rng = b[ult].high - b[ult].low;
   double cor = b[ult].close - b[ult].open;
   if(rng <= 0.0) return false;
   if((int)b[ult].tick_volume < InpMicroMinTicks) return false;
   if(MathAbs(cor) / rng * 100.0 < InpFunilCorpoMin) return false;

   return ((cor > 0.0 && sinal > 0) || (cor < 0.0 && sinal < 0));
  }

//--- avalia o funil. exigirSinal=false serve so para mostrar na tela.
int FunilAvalia(const int sinal, const bool exigirSinal)
  {
   int m4 = FunMacro(hFunMA_H4, PERIOD_H4);
   int md = FunMacro(hFunMA_D1, PERIOD_D1);
   if(m4 == 0 || md == 0 || m4 != md) { gFunilTxt = "FUNIL BLOQ: macro"; return 0; }

   int d15 = FunDirecao(hFunBB_M15, hFunF_M15, hFunS_M15, hFunMacd_M15, PERIOD_M15);
   int d5  = FunDirecao(hFunBB_M5,  hFunF_M5,  hFunS_M5,  hFunMacd_M5,  PERIOD_M5);
   if(d15 == 0 || d5 == 0 || d15 != d5) { gFunilTxt = "FUNIL BLOQ: direcao"; return 0; }

   int dir = d15;
   if(exigirSinal && sinal != 0 && dir != sinal)
     { gFunilTxt = "FUNIL BLOQ: contra o sinal"; return 0; }

   double atrPts = Buf1(hAtr, 0, 1) / _Point;
   double sp     = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / _Point;
   double abre   = iOpen(_Symbol, _Period, 0);
   double preco  = (dir > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                            : SymbolInfoDouble(_Symbol, SYMBOL_BID));
   if(atrPts <= 0.0 || abre <= 0.0 || preco <= 0.0) { gFunilTxt = "FUNIL: sem dados"; return 0; }

   double restante = MathMax(0.0, atrPts - MathAbs(preco - abre) / _Point);
   if(restante < InpFunilEspacoX * MathMax(1.0, sp))
     { gFunilTxt = StringFormat("FUNIL espera: resta %.0f pts", restante); return 0; }

   if(!MicroGatilho(dir))
     { gFunilTxt = StringFormat("FUNIL %s: aguarda gatilho 10s", (dir > 0 ? "COMPRA" : "VENDA")); return 0; }

   gFunilTxt = StringFormat("FUNIL ENTRA: %s", (dir > 0 ? "COMPRA" : "VENDA"));
   return dir;
  }

//+------------------------------------------------------------------+
//| Posicoes da familia BRV em TODOS os ativos da conta.             |
//| Familia = magic entre InpMagicBase e InpMagicBase + 99.           |
//| Serve para uma instancia nao estourar o risco das outras.         |
//+------------------------------------------------------------------+
int TotalFamilia()
  {
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(pos.SelectByIndex(i))
        {
         long m = pos.Magic();
         if(m >= InpMagicBase && m <= InpMagicBase + 99) n++;
        }
   return n;
  }

//+------------------------------------------------------------------+
//| Log de negocios em CSV - um arquivo por instancia (ativo + magic) |
//| Arquivo: BRV6_TRADES_<ATIVO>_<MAGIC>.csv em MQL5\Files             |
//| Grava cada deal executado: serve de historico propria para medir.  |
//+------------------------------------------------------------------+
string NomeCSV()
  {
   return "BRV6_TRADES_" + _Symbol + "_" + IntegerToString((long)InpMagic) + ".csv";
  }

void LogDeal(const ulong ticket)
  {
   if(!InpLogCSV) return;
   if(!HistoryDealSelect(ticket)) return;
   if(HistoryDealGetString(ticket, DEAL_SYMBOL) != _Symbol) return;

   long mg = HistoryDealGetInteger(ticket, DEAL_MAGIC);
   if(mg < InpMagicBase || mg > InpMagicBase + 99) return;   // nao e da familia

   string fn = NomeCSV();
   bool   novo = (FileIsExist(fn) == false);
   int h = FileOpen(fn, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(h == INVALID_HANDLE)
     { PrintFormat("BRV6: nao consegui abrir %s (err %d)", fn, GetLastError()); return; }

   FileSeek(h, 0, SEEK_END);
   if(novo)
      FileWrite(h, "data_hora", "ativo", "magic", "entrada", "tipo", "volume",
                "preco", "lucro", "swap", "comissao", "comentario");

   FileWrite(h,
             TimeToString((datetime)HistoryDealGetInteger(ticket, DEAL_TIME),
                          TIME_DATE | TIME_SECONDS),
             HistoryDealGetString(ticket, DEAL_SYMBOL),
             IntegerToString(mg),
             EnumToString((ENUM_DEAL_ENTRY)HistoryDealGetInteger(ticket, DEAL_ENTRY)),
             EnumToString((ENUM_DEAL_TYPE)HistoryDealGetInteger(ticket, DEAL_TYPE)),
             DoubleToString(HistoryDealGetDouble(ticket, DEAL_VOLUME), 2),
             DoubleToString(HistoryDealGetDouble(ticket, DEAL_PRICE), _Digits),
             DoubleToString(HistoryDealGetDouble(ticket, DEAL_PROFIT), 2),
             DoubleToString(HistoryDealGetDouble(ticket, DEAL_SWAP), 2),
             DoubleToString(HistoryDealGetDouble(ticket, DEAL_COMMISSION), 2),
             HistoryDealGetString(ticket, DEAL_COMMENT));
   FileClose(h);
  }

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD)
      LogDeal(trans.deal);
  }

//+------------------------------------------------------------------+
//| Quantas posicoes entram na conta do risco.                        |
//| InpContarTodas = true -> TODAS as posicoes da conta (inclusive    |
//| de outros robos e manuais). false -> so a familia deste EA.       |
//+------------------------------------------------------------------+
int TotalContado()
  {
   return (InpContarTodas ? PositionsTotal() : TotalFamilia());
  }

//+------------------------------------------------------------------+
//| Janela semanal de operacao, em horario do PC (TimeLocal).         |
//| Ex.: domingo 20:00 -> sexta 12:00 = dia 0 hora 20 ate dia 5 h 12. |
//| A janela pode atravessar a semana; aceita virada de dia/semana.   |
//+------------------------------------------------------------------+
bool DentroJanela()
  {
   MqlDateTime dt;
   TimeToStruct(TimeLocal(), dt);

   int cur = dt.day_of_week * 1440 + dt.hour * 60 + dt.min;
   int ini = InpJanelaDiaIni * 1440 + InpJanelaHrIni * 60;
   int fim = InpJanelaDiaFim * 1440 + InpJanelaHrFim * 60;

   int dIni = (InpJanelaDiaIni < 0 ? 0 : (InpJanelaDiaIni > 6 ? 6 : InpJanelaDiaIni));
   int dFim = (InpJanelaDiaFim < 0 ? 0 : (InpJanelaDiaFim > 6 ? 6 : InpJanelaDiaFim));
   int hIni = (InpJanelaHrIni  < 0 ? 0 : (InpJanelaHrIni  > 23 ? 23 : InpJanelaHrIni));
   int hFim = (InpJanelaHrFim  < 0 ? 0 : (InpJanelaHrFim  > 23 ? 23 : InpJanelaHrFim));
   ini = dIni * 1440 + hIni * 60;
   fim = dFim * 1440 + hFim * 60;

   if(ini == fim) return true;            // janela desligada por configuracao
   if(ini <  fim) return (cur >= ini && cur < fim);
   return (cur >= ini || cur < fim);       // janela que vira a semana
  }

//+------------------------------------------------------------------+
//| Quanto custa, em USD, mover "distPts" pontos com "lote".          |
//| Usa OrderCalcProfit: funciona igual em ouro, gas, indice e cripto.|
//+------------------------------------------------------------------+
double ValorEmUSD(const int dir, const double lote, const double distPts)
  {
   if(lote <= 0.0 || distPts <= 0.0) return 0.0;

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double p1  = (dir > 0 ? ask : bid);
   double p2  = (dir > 0 ? p1 + distPts * _Point : p1 - distPts * _Point);
   if(p1 <= 0.0) return 0.0;

   double lucro = 0.0;
   ENUM_ORDER_TYPE ot = (dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
   if(!OrderCalcProfit(ot, _Symbol, lote, p1, p2, lucro)) return 0.0;
   return MathAbs(lucro);
  }

//+------------------------------------------------------------------+
//| Lote que faz o stop custar exatamente InpRiscoUSD.                |
//| Se o lote minimo do broker ja arrisca mais, avisa e usa o minimo. |
//+------------------------------------------------------------------+
double LotePorRisco(const int dir, const double distPts)
  {
   double base = LoteNorm(InpLote);
   double custoBase = ValorEmUSD(dir, base, distPts);
   if(custoBase <= 0.0) return base;

   double lote = LoteNorm(base * (InpRiscoUSD / custoBase));
   double custo = ValorEmUSD(dir, lote, distPts);

   if(custo > InpRiscoUSD * 1.5)
      PrintFormat("BRV6: atencao - o lote minimo (%.2f) arrisca %.2f USD neste stop (pedido %.2f).",
                  lote, custo, InpRiscoUSD);
   return lote;
  }

//+------------------------------------------------------------------+
//| Resultado dos negocios da familia fechados hoje (servidor).       |
//+------------------------------------------------------------------+
double ResultadoDiaFamilia()
  {
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   datetime ini = StructToTime(dt);

   if(!HistorySelect(ini, TimeCurrent() + 60)) return 0.0;

   double tot = 0.0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      long mg = HistoryDealGetInteger(d, DEAL_MAGIC);
      if(mg < InpMagicBase || mg > InpMagicBase + 99) continue;
      tot += HistoryDealGetDouble(d, DEAL_PROFIT)
           + HistoryDealGetDouble(d, DEAL_SWAP)
           + HistoryDealGetDouble(d, DEAL_COMMISSION);
     }
   return tot;
  }

//+------------------------------------------------------------------+
//| Meta do dia: se o resultado fechado de hoje ja passou do alvo,    |
//| para de operar (e, se pedido, fecha o que esta aberto).           |
//| Serve para nao devolver o ganho do dia, que e o erro classico.    |
//+------------------------------------------------------------------+
void ChecaMeta()
  {
   if(InpMetaDia <= 0.0) return;

   double ganho = ResultadoDiaFamilia();
   if(ganho < InpMetaDia) return;

   if(InpMetaFechar)
     {
      static datetime fechouMeta = 0;
      if(fechouMeta != iTime(_Symbol, _Period, 0))
        {
         fechouMeta = iTime(_Symbol, _Period, 0);
         if(DirPosicao() != 0)
           {
            FechaTudo();
            PrintFormat("BRV6: meta do dia atingida (%.2f) - posicoes fechadas.", ganho);
           }
        }
     }
  }
