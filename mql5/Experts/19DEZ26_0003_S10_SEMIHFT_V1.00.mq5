//+------------------------------------------------------------------+
//| 19DEZ26_0003_S10_SEMIHFT_V1.00.mq5                               |
//| MetaTrader Assistant                                              |
//| SEMI-HFT S10: candles de 10s montados de ticks reais + rajada     |
//| com rompimento (mesma regra do S10_VISOR), entradas MARKET /      |
//| LIMIT / STOP / STOP LIMIT, trailing, breakeven, risco diario,     |
//| filtro de spread, confluencia RadarX e painel de comando.         |
//+------------------------------------------------------------------+
#property copyright "MetaTrader Assistant"
#property version   "1.00"
#property description "Semi-HFT S10: rajadas de 10s por ticks, MARKET/LIMIT/STOP/STOP LIMIT, trailing, BE, risco e painel."

#include <Trade\Trade.mqh>

#define PREF "S10H_"

//====================================================================
// ENUMS
//====================================================================
enum ENUM_MODO_ENTRADA
  {
   ENT_MARKET  = 0,   // MARKET (a mercado)
   ENT_LIMIT   = 1,   // LIMIT (recuo da rajada)
   ENT_STOP    = 2,   // STOP (rompimento)
   ENT_STOPLIM = 3    // STOP LIMIT
  };

//====================================================================
// INPUTS
//====================================================================
input group "=== OPERACAO ==="
input double InpLote            = 0.01;         // lote
input int    InpMagic           = 20261220;     // magic number
input int    InpSlippage        = 30;           // desvio (pontos)
input bool   InpLigarAoAnexar   = false;        // ja liga o AUTO ao anexar
input ENUM_MODO_ENTRADA InpModoEntrada = ENT_MARKET; // modo de entrada
input int    InpSlPts           = 300;          // SL maximo (pontos)
input bool   InpUsarAlvoUSD     = true;         // alvo em dinheiro
input double InpAlvoUSD         = 5.0;          // alvo por operacao (USD)
input int    InpAlvoPts         = 500;          // alvo em pontos (se nao usar USD)
input int    InpCooldownSeg     = 5;            // intervalo minimo entre entradas (s)
input int    InpMaxTradesDia    = 60;           // maximo de entradas por dia
input bool   InpFecharOposta    = true;         // fecha a oposta ao inverter
input bool   InpUmaPorRajada    = true;         // uma tentativa por rajada

input group "=== MOTOR S10 (RAJADA) ==="
input int    InpCandlesJanela   = 120;          // candles de 10s na janela
input int    InpImpulseCandles  = 2;            // candles alinhados = rajada
input double InpBodyMult        = 1.8;          // corpo minimo (x media)
input int    InpBreakBars       = 6;            // romper range de N candles
input double InpMinMoveSpread   = 8.0;          // rajada minima = spread x este valor
input int    InpMaxSpreadPts    = 150;          // spread maximo (pontos, 0 = off)
input bool   InpUsarRadarX      = false;        // exigir confluencia RadarX
input string InpRadarPrefixo    = "RADARX_";    // prefixo das GlobalVars do RadarX
input int    InpRadarMinPontos  = 0;            // PONTOS minimo do RadarX (0 = off)

input group "=== ORDENS PENDENTES ==="
input double InpLimRecuoPct     = 50.0;         // LIMIT: recuo % do candle da rajada
input int    InpStopExtraPts    = 20;           // STOP: pontos alem do extremo
input int    InpStopLimitOffPts = 30;           // STOP LIMIT: offset do limite
input int    InpPendValidadeSeg = 120;          // cancela pendente apos N s (0 = GTC)
input int    InpPendDistMinPts  = 30;           // distancia minima do preco (pontos)

input group "=== GESTAO ==="
input bool   InpUsarTrailing    = true;         // trailing stop
input int    InpTrailStart      = 150;          // lucro p/ iniciar (pontos)
input int    InpTrailDist       = 100;          // distancia do trailing (pontos)
input int    InpTrailStep       = 20;           // passo minimo (pontos)
input bool   InpUsarBE          = true;         // breakeven
input int    InpBeTrigger       = 100;          // gatilho do BE (pontos)
input int    InpBeOffset        = 10;           // offset do BE (pontos)

input group "=== RISCO ==="
input double InpDdDiaPct        = 3.0;          // DD diario maximo (%)
input double InpAlvoDiaUSD      = 50.0;         // alvo do dia (USD)
input double InpMargemMinima    = 0.0;          // margem livre minima

input group "=== PAINEL / ALERTAS ==="
input bool   InpMostrarPainel   = true;
input int    InpPainelX         = 40;
input int    InpPainelY         = 25;
input bool   InpPopup           = true;
input bool   InpPush            = false;
input bool   InpSom             = true;

//====================================================================
// ESTADO
//====================================================================
struct S10Bar
  {
   long     bucket;
   datetime t;
   double   o, h, l, c;
   int      ticks;
  };

S10Bar   g_b[];
int      g_n = 0;
bool     g_bUp[], g_bDn[];
double   g_meanBody  = 0.0;
double   g_spreadPts = 0.0;
int      g_numBursts = 0;
long     g_ultimoBucketSinal = -1;
long     g_ultimoBucketPrint = -1;
datetime g_ultimoTrade  = 0;
datetime g_ultimaMontagem = 0;
string   g_diaAtual = "";
bool     g_bloqDD = false, g_bloqAlvo = false;
bool     g_ligado = false, g_pausa = false, g_trailing = true;
int      g_modo = ENT_MARKET;
bool     g_be = true;
double   g_lote = 0.01;
double   g_plDia = 0.0, g_ddPct = 0.0;
string   g_msg = "";
CTrade   trade;

//====================================================================
// HELPERS
//====================================================================
double Pt()
  {
   double p = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(p <= 0.0)
      p = _Point;
   return p;
  }

double NormPreco(double preco)
  {
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(ts <= 0.0)
      ts = Pt();
   return NormalizeDouble(MathRound(preco / ts) * ts, _Digits);
  }

double MinStopDist()
  {
   long stops  = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long freeze = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   return (double)MathMax(stops, freeze) * Pt();
  }

double NormalizarVolume(double v)
  {
   double vmin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double vstep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(vstep <= 0.0) vstep = 0.01;
   if(vmin  <= 0.0) vmin  = vstep;
   v = MathRound(v / vstep) * vstep;
   if(v < vmin) v = vmin;
   if(v > vmax) v = vmax;
   return NormalizeDouble(v, 2);
  }

double DistPorDolar(const double usd, const double lote)
  {
   if(usd <= 0.0 || lote <= 0.0)
      return 0.0;
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv > 0.0 && ts > 0.0)
      return (usd * ts) / (tv * lote);
   // fallback: simbolos com tick_value/tick_size zerados (ex.: indices sinteticos)
   double cs = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
   if(cs > 0.0)
      return usd / (cs * lote);
   return 0.0;
  }

ENUM_ORDER_TYPE_FILLING MelhorFilling()
  {
   long m = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((m & SYMBOL_FILLING_FOK) != 0) return ORDER_FILLING_FOK;
   if((m & SYMBOL_FILLING_IOC) != 0) return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
  }

void Notificar(const string msg)
  {
   g_msg = msg;
   Print(msg);
   if(InpPopup) Alert(msg);
   if(InpPush)  SendNotification(msg);
   if(InpSom)   PlaySound("alert.wav");
   AtualizarPainel();
  }

//====================================================================
// MOTOR S10 (ticks -> candles de 10s)
//====================================================================
bool MontarS10()
  {
   ArrayResize(g_b, 0);
   ArrayResize(g_bUp, 0);
   ArrayResize(g_bDn, 0);
   g_n = 0;

   datetime fim = TimeCurrent();
   datetime ini = fim - (datetime)(MathMax(20, InpCandlesJanela) * 10 + 60);

   MqlTick t[];
   int tot = CopyTicksRange(_Symbol, t, COPY_TICKS_INFO, (ulong)ini * 1000, ((ulong)fim + 5) * 1000);
   if(tot <= 0)
      return false;
   if(tot > 400000)
      tot = 400000;

   for(int k = 0; k < tot; k++)
     {
      double pr = t[k].bid;
      if(pr <= 0.0)
         pr = t[k].last;
      if(pr <= 0.0)
         continue;
      long bk = (long)(t[k].time / 10);
      int n = g_n;
      if(n == 0 || g_b[n - 1].bucket != bk)
        {
         ArrayResize(g_b, n + 1);
         g_b[n].bucket = bk;
         g_b[n].t      = (datetime)(bk * 10);
         g_b[n].o = g_b[n].h = g_b[n].l = g_b[n].c = pr;
         g_b[n].ticks  = 1;
         g_n = n + 1;
        }
      else
        {
         if(pr > g_b[n - 1].h) g_b[n - 1].h = pr;
         if(pr < g_b[n - 1].l) g_b[n - 1].l = pr;
         g_b[n - 1].c = pr;
         g_b[n - 1].ticks++;
        }
     }

   if(g_n < 5)
      return false;

   int alvo = MathMax(15, InpCandlesJanela);
   if(g_n > alvo)
     {
      int off = g_n - alvo;
      for(int i = 0; i < alvo; i++)
         g_b[i] = g_b[i + off];
      ArrayResize(g_b, alvo);
      g_n = alvo;
     }

   double soma = 0.0;
   for(int i = 0; i < g_n; i++)
      soma += MathAbs(g_b[i].c - g_b[i].o);
   g_meanBody = soma / (double)g_n;

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double pt  = Pt();
   g_spreadPts = (ask > 0.0 && bid > 0.0 && pt > 0.0) ? (ask - bid) / pt : 0.0;

   ArrayResize(g_bUp, g_n);
   ArrayResize(g_bDn, g_n);
   ArrayInitialize(g_bUp, false);
   ArrayInitialize(g_bDn, false);

   if(g_n < InpImpulseCandles + InpBreakBars + 3)
      return true;
   if(g_meanBody <= 0.0)
      return true;

   double minMove = g_spreadPts * pt * InpMinMoveSpread;

   for(int i = g_n - 1; i >= InpImpulseCandles + InpBreakBars; i--)
     {
      bool up = true, dn = true;
      double somaMove = 0.0;
      for(int k = 0; k < InpImpulseCandles; k++)
        {
         int j = i - k;
         double corpo = g_b[j].c - g_b[j].o;
         if(corpo <= 0.0 || MathAbs(corpo) < g_meanBody * InpBodyMult) up = false;
         if(corpo >= 0.0 || MathAbs(corpo) < g_meanBody * InpBodyMult) dn = false;
         somaMove += MathAbs(corpo);
        }
      if(!up && !dn)
         continue;
      if(somaMove < minMove)
         continue;

      double hi = g_b[i - InpImpulseCandles].h;
      double lo = g_b[i - InpImpulseCandles].l;
      for(int k = InpImpulseCandles + 1; k <= InpBreakBars; k++)
        {
         int j = i - k;
         if(j < 0) break;
         if(g_b[j].h > hi) hi = g_b[j].h;
         if(g_b[j].l < lo) lo = g_b[j].l;
        }
      if(up && g_b[i].c <= hi) up = false;
      if(dn && g_b[i].c >= lo) dn = false;
      g_bUp[i] = up;
      g_bDn[i] = dn;
     }

   g_numBursts = 0;
   for(int i = 0; i < g_n; i++)
      if(g_bUp[i] || g_bDn[i])
         g_numBursts++;

   return true;
  }

//====================================================================
// CONTA / RISCO
//====================================================================
double EqInicioDia()
  {
   string key = "S10H_EQ_" + TimeToString(TimeCurrent(), TIME_DATE);
   if(!GlobalVariableCheck(key))
      GlobalVariableSet(key, AccountInfoDouble(ACCOUNT_EQUITY));
   return GlobalVariableGet(key);
  }

void ChecarDia()
  {
   string d = TimeToString(TimeCurrent(), TIME_DATE);
   if(d != g_diaAtual)
     {
      g_diaAtual   = d;
      g_bloqDD     = false;
      g_bloqAlvo   = false;
      g_ultimoBucketSinal = -1;
     }
  }

int TradesHoje()
  {
   datetime ini = StringToTime(TimeToString(TimeCurrent(), TIME_DATE));
   if(!HistorySelect(ini, TimeCurrent() + 60))
      return 0;
   int n = 0;
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
     {
      ulong tk = HistoryDealGetTicket(i);
      if(tk == 0)
         continue;
      if((int)HistoryDealGetInteger(tk, DEAL_MAGIC) != InpMagic)
         continue;
      if(HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol)
         continue;
      if((ENUM_DEAL_ENTRY)HistoryDealGetInteger(tk, DEAL_ENTRY) == DEAL_ENTRY_IN)
         n++;
     }
   return n;
  }

int ContarPosicoes(int dir = 0)
  {
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((int)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      long tipo = PositionGetInteger(POSITION_TYPE);
      if(dir > 0 && tipo != POSITION_TYPE_BUY)  continue;
      if(dir < 0 && tipo != POSITION_TYPE_SELL) continue;
      n++;
     }
   return n;
  }

bool PodeOperar(const bool alertar = false)
  {
   string motivo = "";
   if(!g_ligado)
      motivo = "AUTO DESLIGADO";
   else if(g_pausa)
      motivo = "EM PAUSA";
   else if(g_bloqDD)
      motivo = "DD DIARIO ATINGIDO";
   else if(g_bloqAlvo)
      motivo = "ALVO DO DIA ATINGIDO";
   else if(InpMargemMinima > 0.0 && AccountInfoDouble(ACCOUNT_MARGIN_FREE) < InpMargemMinima)
      motivo = "MARGEM LIVRE BAIXA";
   else if(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_DISABLED)
      motivo = "SIMBOLO SEM TRADING";
   else if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      motivo = "TRADING DESABILITADO NO TERMINAL";
   else if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      motivo = "TRADING DESABILITADO NO EA";

   if(motivo == "")
      return true;
   if(alertar)
      Notificar("BLOQUEADO: " + motivo);
   return false;
  }

void GerenciarRisco()
  {
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double eq0 = EqInicioDia();
   if(eq0 <= 0.0)
      return;
   g_plDia = eq - eq0;
   g_ddPct = (eq0 - eq) / eq0 * 100.0;

   if(InpDdDiaPct > 0.0 && g_ddPct >= InpDdDiaPct && !g_bloqDD)
     {
      g_bloqDD = true;
      Notificar("DD DIARIO ATINGIDO: " + DoubleToString(g_ddPct, 2) + "% - entradas bloqueadas");
     }
   if(InpAlvoDiaUSD > 0.0 && g_plDia >= InpAlvoDiaUSD && !g_bloqAlvo)
     {
      g_bloqAlvo = true;
      Notificar("ALVO DO DIA ATINGIDO: " + DoubleToString(g_plDia, 2) + " - entradas bloqueadas");
     }
  }

bool RadarConfirma(const int dir)
  {
   string ok = InpRadarPrefixo + "ALVO_OK";
   string sg = InpRadarPrefixo + "SINAL";
   string pt = InpRadarPrefixo + "PONTOS";
   if(!GlobalVariableCheck(ok) || !GlobalVariableCheck(sg))
      return false;
   if(GlobalVariableGet(ok) < 0.5)
      return false;
   double s = GlobalVariableGet(sg);
   if((dir > 0 && s <= 0.0) || (dir < 0 && s >= 0.0))
      return false;
   if(InpRadarMinPontos > 0 && GlobalVariableCheck(pt))
      if(GlobalVariableGet(pt) < (double)InpRadarMinPontos)
         return false;
   return true;
  }

//====================================================================
// ORDENS
//====================================================================
void CalcSlTp(const int dir, const double entry, const double estrutura, double &sl, double &tp)
  {
   double pt   = Pt();
   double minD = MinStopDist() + pt;

   double buf = MathMax(10.0 * pt, g_spreadPts * pt * 3.0);
   double slEstrut = (dir > 0) ? estrutura - buf : estrutura + buf;
   double slPts    = (dir > 0) ? entry - InpSlPts * pt   : entry + InpSlPts * pt;
   sl = (dir > 0) ? MathMax(slEstrut, slPts) : MathMin(slEstrut, slPts);
   sl = NormPreco(sl);
   if(dir > 0 && (entry - sl) < minD) sl = NormPreco(entry - minD);
   if(dir < 0 && (sl - entry) < minD) sl = NormPreco(entry + minD);

   double d = InpUsarAlvoUSD ? DistPorDolar(InpAlvoUSD, g_lote) : (InpAlvoPts * pt);
   if(d < minD) d = minD;
   tp = NormPreco((dir > 0) ? entry + d : entry - d);
  }

void FecharOpostas(const int dir)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((int)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      long tipo = PositionGetInteger(POSITION_TYPE);
      if((dir > 0 && tipo == POSITION_TYPE_SELL) || (dir < 0 && tipo == POSITION_TYPE_BUY))
         trade.PositionClose(tk);
     }
  }

bool EnviarEntrada(const int dir, const int idx)
  {
   double pt  = Pt();
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0)
      return false;

   double vol  = NormalizarVolume(g_lote);
   double minD = MinStopDist() + MathMax(0, InpPendDistMinPts) * pt;
   double ref  = g_b[idx].c;
   double hiB  = g_b[idx].h;
   double loB  = g_b[idx].l;

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFilling(MelhorFilling());

   bool   ok   = false;
   string desc = "";
   double entry = 0.0;

   if(g_modo == ENT_MARKET)
     {
      entry = (dir > 0) ? ask : bid;
      double sl = 0.0, tp = 0.0;
      CalcSlTp(dir, entry, (dir > 0) ? loB : hiB, sl, tp);
      ok   = (dir > 0) ? trade.Buy(vol, _Symbol, 0.0, sl, tp, "S10H")
                       : trade.Sell(vol, _Symbol, 0.0, sl, tp, "S10H");
      desc = "MARKET";
     }
   else if(g_modo == ENT_LIMIT)
     {
      double range = hiB - loB;
      if(range <= 0.0)
         return false;
      entry = (dir > 0) ? ref - range * InpLimRecuoPct / 100.0
                        : ref + range * InpLimRecuoPct / 100.0;
      entry = NormPreco(entry);
      if(dir > 0 && entry > ask - minD) entry = NormPreco(ask - minD);
      if(dir < 0 && entry < bid + minD) entry = NormPreco(bid + minD);
      double sl = 0.0, tp = 0.0;
      CalcSlTp(dir, entry, (dir > 0) ? loB : hiB, sl, tp);
      ok   = (dir > 0) ? trade.BuyLimit(vol, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "S10H LIM")
                       : trade.SellLimit(vol, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "S10H LIM");
      desc = "LIMIT";
     }
   else if(g_modo == ENT_STOP)
     {
      entry = (dir > 0) ? hiB + InpStopExtraPts * pt : loB - InpStopExtraPts * pt;
      entry = NormPreco(entry);
      if(dir > 0 && entry < ask + minD) entry = NormPreco(ask + minD);
      if(dir < 0 && entry > bid - minD) entry = NormPreco(bid - minD);
      double sl = 0.0, tp = 0.0;
      CalcSlTp(dir, entry, (dir > 0) ? loB : hiB, sl, tp);
      ok   = (dir > 0) ? trade.BuyStop(vol, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "S10H STP")
                       : trade.SellStop(vol, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "S10H STP");
      desc = "STOP";
     }
   else
     {
      double stop = (dir > 0) ? hiB + InpStopExtraPts * pt : loB - InpStopExtraPts * pt;
      stop = NormPreco(stop);
      if(dir > 0 && stop < ask + minD) stop = NormPreco(ask + minD);
      if(dir < 0 && stop > bid - minD) stop = NormPreco(bid - minD);
      double lim = (dir > 0) ? stop + InpStopLimitOffPts * pt : stop - InpStopLimitOffPts * pt;
      lim = NormPreco(lim);
      entry = lim;
      double sl = 0.0, tp = 0.0;
      CalcSlTp(dir, lim, (dir > 0) ? loB : hiB, sl, tp);
      ok = trade.OrderOpen(_Symbol,
                           (dir > 0) ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT,
                           vol, lim, stop, sl, tp, ORDER_TIME_GTC, 0, "S10H STL");
      desc = "STOP LIMIT";
     }

   if(!ok || trade.ResultRetcode() != TRADE_RETCODE_DONE)
     {
      Notificar("FALHA " + desc + ": " + IntegerToString((int)trade.ResultRetcode()) + " " + trade.ResultComment());
      return false;
     }

   g_ultimoTrade = TimeCurrent();
   Notificar(desc + " " + (dir > 0 ? "COMPRA " : "VENDA ") + DoubleToString(vol, 2) +
             " @ " + DoubleToString(entry, _Digits));
   return true;
  }

void FecharTudo()
  {
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((int)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(trade.PositionClose(tk)) n++;
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((int)OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      trade.OrderDelete(tk);
     }
   Notificar("FECHAR TUDO: " + IntegerToString(n) + " posicao(oes)");
  }

//====================================================================
// AVALIACAO DE ENTRADA
//====================================================================
void AvaliarEntrada()
  {
   if(!g_ligado || g_pausa)
      return;
   if(g_n < InpImpulseCandles + InpBreakBars + 4)
      return;

   int i = g_n - 2;           // ultimo candle de 10s FECHADO
   if(i < 0)
      return;

   long bk = g_b[i].bucket;
   if(InpUmaPorRajada && bk == g_ultimoBucketSinal)
      return;

   int dir = g_bUp[i] ? +1 : (g_bDn[i] ? -1 : 0);
   if(dir == 0)
      return;

   if(bk != g_ultimoBucketPrint)
     {
      g_ultimoBucketPrint = bk;
      PrintFormat("S10 RAJADA %s | barra %s | corpo medio %.0f pts | spread %.0f pts | modo %s",
                  (dir > 0 ? "COMPRA" : "VENDA"),
                  TimeToString(g_b[i].t, TIME_MINUTES | TIME_SECONDS),
                  g_meanBody / Pt(), g_spreadPts, NomeModo());
     }
   if(InpMaxSpreadPts > 0 && g_spreadPts > (double)InpMaxSpreadPts)
     {
      PrintFormat("S10: ignorada por SPREAD (%.0f > %d pts)", g_spreadPts, InpMaxSpreadPts);
      return;
     }
   if(!PodeOperar(false))
     {
      Print("S10: bloqueado (ON/OFF, pausa, risco, margem ou 'Permitir negociacao algoritmica' no EA)");
      return;
     }
   if(TradesHoje() >= InpMaxTradesDia)
     {
      PrintFormat("S10: bloqueado por max trades dia (%d/%d)", TradesHoje(), InpMaxTradesDia);
      return;
     }
   if(InpCooldownSeg > 0 && (TimeCurrent() - g_ultimoTrade) < InpCooldownSeg)
      return;
   if(InpUsarRadarX && !RadarConfirma(dir))
      return;

   if(ContarPosicoes(dir) > 0)
     {
      g_ultimoBucketSinal = bk;
      return;
     }

   g_ultimoBucketSinal = bk;
   if(InpFecharOposta)
      FecharOpostas(dir);
   EnviarEntrada(dir, i);
  }

//====================================================================
// GESTAO (trailing / BE / pendentes vencidas)
//====================================================================
void GerenciarPosicao(const ulong ticket)
  {
   if(!PositionSelectByTicket(ticket))
      return;

   long   tipo = PositionGetInteger(POSITION_TYPE);
   double ab   = PositionGetDouble(POSITION_PRICE_OPEN);
   double sl   = PositionGetDouble(POSITION_SL);
   double tp   = PositionGetDouble(POSITION_TP);
   double bid  = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask  = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double pt   = Pt();
   if(bid <= 0.0 || ask <= 0.0)
      return;

   bool   compra = (tipo == POSITION_TYPE_BUY);
   double pontos = compra ? (bid - ab) / pt : (ab - ask) / pt;
   double minD   = MinStopDist() + pt;

   if(g_be && InpBeTrigger > 0 && pontos >= InpBeTrigger)
     {
      double novo = compra ? ab + InpBeOffset * pt : ab - InpBeOffset * pt;
      novo = NormPreco(novo);
      bool melhora = compra ? (sl == 0.0 || novo > sl + pt * 0.5) : (sl == 0.0 || novo < sl - pt * 0.5);
      bool valido  = compra ? ((bid - novo) >= minD) : ((novo - ask) >= minD);
      if(melhora && valido)
        {
         if(trade.PositionModify(ticket, novo, tp))
            return;
        }
     }

   if(g_trailing && InpTrailStart > 0 && pontos >= InpTrailStart)
     {
      double dist = MathMax(InpTrailStep, InpTrailDist) * pt;
      double novo = compra ? bid - dist : ask + dist;
      novo = NormPreco(novo);
      bool melhora = compra ? (sl == 0.0 || novo >= sl + InpTrailStep * pt)
                            : (sl == 0.0 || novo <= sl - InpTrailStep * pt);
      bool valido  = compra ? ((bid - novo) >= minD) : ((novo - ask) >= minD);
      if(melhora && valido)
         trade.PositionModify(ticket, novo, tp);
     }
  }

void CancelarPendentesVencidas()
  {
   if(InpPendValidadeSeg <= 0)
      return;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((int)OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      datetime setup = (datetime)OrderGetInteger(ORDER_TIME_SETUP);
      if(setup > 0 && (TimeCurrent() - setup) >= InpPendValidadeSeg)
         trade.OrderDelete(tk);
     }
  }

void Gerenciar()
  {
   CancelarPendentesVencidas();
   if(!g_ligado || g_pausa)
      return;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((int)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      GerenciarPosicao(tk);
     }
  }

//====================================================================
// PAINEL
//====================================================================
void Cor2(int r, int gg, int b, color &c)
  {
   c = (color)(r + gg * 256 + b * 65536);
  }

void PRect(const string nome, const int x, const int y, const int w, const int h,
           const color bg, const color borda)
  {
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nome, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nome, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nome, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, nome, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nome, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, borda);
   ObjectSetInteger(0, nome, OBJPROP_BACK, false);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nome, OBJPROP_ZORDER, 0);
  }

void PLabel(const string nome, const int x, const int y, const string txt,
            const color clr, const int fs = 8)
  {
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nome, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, nome, OBJPROP_TEXT, txt);
   ObjectSetString(0, nome, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, nome, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nome, OBJPROP_ZORDER, 1);
  }

void PButton(const string nome, const int x, const int y, const int w, const int h,
             const string txt, const color bg)
  {
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, nome, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nome, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nome, OBJPROP_YSIZE, h);
   ObjectSetString(0, nome, OBJPROP_TEXT, txt);
   ObjectSetString(0, nome, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, nome, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, nome, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nome, OBJPROP_BORDER_COLOR, C'90,90,90');
   ObjectSetInteger(0, nome, OBJPROP_STATE, false);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nome, OBJPROP_ZORDER, 5);
  }

string NomeModo()
  {
   if(g_modo == ENT_MARKET)  return "MARKET";
   if(g_modo == ENT_LIMIT)   return "LIMIT";
   if(g_modo == ENT_STOP)    return "STOP";
   return "STOP LIMIT";
  }

void ConstruirPainel()
  {
   if(!InpMostrarPainel)
      return;

   int x = InpPainelX, y = InpPainelY, w = 262;
   PRect(PREF + "BG", x, y, w, 208, C'14,20,30', C'60,110,160');

   PLabel(PREF + "T",   x + 8,  y + 6,  "S10 SEMI-HFT", clrWhite, 10);
   PLabel(PREF + "L1",  x + 8,  y + 24, "---", clrLime, 8);
   PLabel(PREF + "L2",  x + 8,  y + 38, "---", clrSilver, 7);
   PLabel(PREF + "L3",  x + 8,  y + 52, "---", clrSilver, 7);
   PLabel(PREF + "L4",  x + 8,  y + 66, "---", clrSilver, 7);
   PLabel(PREF + "L5",  x + 8,  y + 80, "---", clrSilver, 7);
   PLabel(PREF + "L6",  x + 8,  y + 94, "---", clrSilver, 7);
   PLabel(PREF + "L7",  x + 8,  y + 108, "---", clrSilver, 7);

   PButton(PREF + "B_AUTO",  x + 8,   y + 128, 76, 22, "AUTO: OFF", C'90,30,30');
   PButton(PREF + "B_PAUSA", x + 92,  y + 128, 76, 22, "PAUSAR",    C'90,70,20');
   PButton(PREF + "B_MODO",  x + 176, y + 128, 78, 22, NomeModo(),  C'35,55,75');
   PButton(PREF + "B_TRAIL", x + 8,   y + 154, 76, 22, "TRAIL: ON", C'20,90,40');
   PButton(PREF + "B_BE",    x + 92,  y + 154, 76, 22, "BE: ON",    C'20,90,40');
   PButton(PREF + "B_FECH",  x + 176, y + 154, 78, 22, "FECHAR",    C'120,30,30');

   PLabel(PREF + "MSG", x + 8, y + 182, "", clrYellow, 7);
  }

void AtualizarPainel()
  {
   if(!InpMostrarPainel)
      return;
   if(ObjectFind(0, PREF + "BG") < 0)
      return;

   string estado = g_ligado ? "ON" : "OFF";
   if(g_pausa)
      estado += " | PAUSA";
   if(g_bloqDD)
      estado += " | DD";
   if(g_bloqAlvo)
      estado += " | ALVO";

   string txtAtual = (g_n > 0) ? DoubleToString(g_b[g_n - 1].c, _Digits) : "--";
   string sinalTxt = "sem rajada";
   if(g_ultimoBucketSinal > 0 && g_n > 0)
     {
      int i = g_n - 2;
      if(i >= 0 && g_b[i].bucket == g_ultimoBucketSinal)
         sinalTxt = g_bUp[i] ? "RAJADA COMPRA" : (g_bDn[i] ? "RAJADA VENDA" : "sem rajada");
     }

   ObjectSetString(0, PREF + "L1", OBJPROP_TEXT,
                   "ESTADO: " + estado + "   MODO: " + NomeModo());
   ObjectSetInteger(0, PREF + "L1", OBJPROP_COLOR, g_ligado ? clrLime : clrTomato);

   ObjectSetString(0, PREF + "L2", OBJPROP_TEXT,
                   _Symbol + " " + EnumToString(_Period) + "   preco " + txtAtual);
   ObjectSetString(0, PREF + "L3", OBJPROP_TEXT,
                   StringFormat("spread %.0f pts (max %d)   candles10s %d",
                                g_spreadPts, InpMaxSpreadPts, g_n));
   ObjectSetString(0, PREF + "L4", OBJPROP_TEXT,
                   StringFormat("corpo medio %.0f pts   rajada: %s",
                                g_meanBody / Pt(), sinalTxt));
   ObjectSetString(0, PREF + "L5", OBJPROP_TEXT,
                   StringFormat("posicoes %d   ordens %d   trades hoje %d/%d",
                                ContarPosicoes(0), OrdersTotal(), TradesHoje(), InpMaxTradesDia));
   ObjectSetString(0, PREF + "L6", OBJPROP_TEXT,
                   StringFormat("P&L dia %.2f   DD dia %.2f%% (max %.1f%%)",
                                g_plDia, g_ddPct, InpDdDiaPct));
   ObjectSetString(0, PREF + "L7", OBJPROP_TEXT,
                   "lote " + DoubleToString(g_lote, 2) +
                   "  alvo " + (InpUsarAlvoUSD ? DoubleToString(InpAlvoUSD, 2) + " USD"
                                              : IntegerToString(InpAlvoPts) + " pts"));
   ObjectSetString(0, PREF + "MSG", OBJPROP_TEXT, g_msg);

   ObjectSetString(0, PREF + "B_AUTO", OBJPROP_TEXT, g_ligado ? "AUTO: ON" : "AUTO: OFF");
   ObjectSetInteger(0, PREF + "B_AUTO", OBJPROP_BGCOLOR, g_ligado ? C'20,90,40' : C'90,30,30');
   ObjectSetString(0, PREF + "B_PAUSA", OBJPROP_TEXT, g_pausa ? "RETOMAR" : "PAUSAR");
   ObjectSetInteger(0, PREF + "B_PAUSA", OBJPROP_BGCOLOR, g_pausa ? C'120,30,30' : C'90,70,20');
   ObjectSetString(0, PREF + "B_MODO", OBJPROP_TEXT, NomeModo());
   ObjectSetString(0, PREF + "B_TRAIL", OBJPROP_TEXT, g_trailing ? "TRAIL: ON" : "TRAIL: OFF");
   ObjectSetInteger(0, PREF + "B_TRAIL", OBJPROP_BGCOLOR, g_trailing ? C'20,90,40' : C'60,60,60');
   ObjectSetString(0, PREF + "B_BE", OBJPROP_TEXT, g_be ? "BE: ON" : "BE: OFF");
   ObjectSetInteger(0, PREF + "B_BE", OBJPROP_BGCOLOR, g_be ? C'20,90,40' : C'60,60,60');
   ChartRedraw();
  }

//====================================================================
// EVENTOS
//====================================================================
int OnInit()
  {
   g_lote     = NormalizarVolume(InpLote);
   g_ligado   = InpLigarAoAnexar;
   g_trailing = InpUsarTrailing;
   g_modo     = (int)InpModoEntrada;
   g_be       = InpUsarBE;
   g_diaAtual = TimeToString(TimeCurrent(), TIME_DATE);

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFilling(MelhorFilling());

   if(!SymbolInfoInteger(_Symbol, SYMBOL_SELECT))
      SymbolSelect(_Symbol, true);

   ConstruirPainel();
   MontarS10();
   PrintFormat("S10 SEMI-HFT iniciado | %s | candles10s %d | corpo medio %.0f pts | spread %.0f pts | AUTO %s",
               _Symbol, g_n, g_meanBody / Pt(), g_spreadPts, (g_ligado ? "ON" : "OFF"));
   AtualizarPainel();
   EventSetMillisecondTimer(250);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectsDeleteAll(0, PREF);
   ChartRedraw();
  }

void OnTick()
  {
   ChecarDia();
   GerenciarRisco();

   long bk = (long)(TimeCurrent() / 10);
   bool precisa = (g_n == 0) || (g_b[g_n - 1].bucket != bk) ||
                  (TimeCurrent() - g_ultimaMontagem) >= 2;
   if(precisa)
     {
      if(MontarS10())
        {
         g_ultimaMontagem = TimeCurrent();
         AvaliarEntrada();
        }
     }

   Gerenciar();
  }

void OnTimer()
  {
   ChecarDia();
   GerenciarRisco();
   Gerenciar();
   AtualizarPainel();

   static datetime ultStatus = 0;
   if(TimeCurrent() - ultStatus >= 30)
     {
      ultStatus = TimeCurrent();
      PrintFormat("S10 status | barras %d | corpo %.0f pts | spread %.0f pts | rajadas %d | AUTO %s%s",
                  g_n, g_meanBody / Pt(), g_spreadPts, g_numBursts,
                  (g_ligado ? "ON" : "OFF"), (g_pausa ? " PAUSA" : ""));
     }
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(StringFind(sparam, PREF) != 0)
         return;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);

      if(sparam == PREF + "B_AUTO")
        {
         g_ligado = !g_ligado;
         g_msg = g_ligado ? "AUTO LIGADO" : "AUTO DESLIGADO";
        }
      else if(sparam == PREF + "B_PAUSA")
        {
         g_pausa = !g_pausa;
         g_msg = g_pausa ? "EM PAUSA" : "RETOMADO";
        }
      else if(sparam == PREF + "B_MODO")
        {
         int m = (g_modo + 1) % 4;
         g_modo = m;
         g_msg = "MODO: " + NomeModo();
        }
      else if(sparam == PREF + "B_TRAIL")
        {
         g_trailing = !g_trailing;
         g_msg = g_trailing ? "TRAILING ON" : "TRAILING OFF";
        }
      else if(sparam == PREF + "B_BE")
        {
         g_be = !g_be;
         g_msg = g_be ? "BREAKEVEN ON" : "BREAKEVEN OFF";
        }
      else if(sparam == PREF + "B_FECH")
         FecharTudo();

      AtualizarPainel();
      return;
     }

   if(id == CHARTEVENT_CHART_CHANGE)
     {
      ConstruirPainel();
      AtualizarPainel();
     }
  }
//+------------------------------------------------------------------+
