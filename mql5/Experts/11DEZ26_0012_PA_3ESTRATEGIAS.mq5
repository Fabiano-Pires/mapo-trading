//+------------------------------------------------------------------+
//|                                        PA_3ESTRATEGIAS_V1.mq5    |
//|                                                                  |
//|  TRES ESTRATEGIAS SEPARADAS EM UM UNICO EA.                      |
//|  Escolha UMA em InpEstrategia. Elas NUNCA se misturam.           |
//|                                                                  |
//|  1) PA_LARRY     - Larry Williams: expectativa matematica,       |
//|                    payoff >= 3, risco fixo, sem antecipar.       |
//|  2) PA_AMORIM    - Felipe Amorim: estrutura validada (fundo so    |
//|                    vale se rompeu o topo anterior) + zona de      |
//|                    demanda/oferta + RR >= 2.5.                    |
//|  3) PA_QUADRANTE - Regime MA/ATR + pullback (semi-HFT/day/swing). |
//|                                                                  |
//|  Regras de risco identicas nas tres: risco por trade em % do      |
//|  saldo, limite de perda diaria, gate de spread, trailing.         |
//|                                                                  |
//|  AVISO: nenhuma taxa de acerto e garantida. O que este EA faz e    |
//|  respeitar a geometria (payoff x risco x custo). Um backtest nao  |
//|  garante resultado futuro.                                       |
//+------------------------------------------------------------------+
#include <Trade\Trade.mqh>

enum ENUM_PA_ESTRATEGIA
  {
   PA_LARRY     = 0,  // 1 - LARRY: payoff >= 3, risco fixo, sem antecipar
   PA_AMORIM    = 1,  // 2 - AMORIM: estrutura validada + zona + RR >= 2.5
   PA_QUADRANTE = 2   // 3 - QUADRANTE: regime MA/ATR + pullback
  };

//--- ESTRATEGIA ------------------------------------------------------
input group             "=== ESTRATEGIA (escolha UMA) ==="
input ENUM_PA_ESTRATEGIA InpEstrategia    = PA_AMORIM;   // Estrategia ativa
input ulong              InpMagic         = 20261212;

//--- RISCO (igual para as tres) --------------------------------------
input group             "=== RISCO (comum) ==="
input double             InpRiscoPct      = 1.0;    // Risco por operacao (% do saldo)
input double             InpPerdaMaxDiaPct= 6.0;    // Para no dia ao perder X% (0 = sem)
input int                InpMaxPos        = 1;      // Posicoes simultaneas
input int                InpMaxSpreadPts  = 120;    // Bloqueia entrada acima deste spread
input int                InpSlippage      = 150;
input int                InpAtrPeriod     = 14;

//--- 1) LARRY --------------------------------------------------------
input group             "=== 1) LARRY ==="
input double             InpRR_Larry      = 3.0;    // Payoff minimo (3 => 30% de acerto basta)
input int                InpLarryMinBars  = 3;      // Tendencia ja iniciou (minimo)
input int                InpLarryMaxBars  = 40;     // Maturidade maxima (evita exaustao)
input double             InpLarryMaxRisco = 2.5;    // Stop maximo em ATR

//--- 2) AMORIM -------------------------------------------------------
input group             "=== 2) AMORIM ==="
input double             InpRR_Amorim     = 2.5;    // Payoff minimo exigido
input int                InpSwingN        = 2;      // Barras de cada lado para o pivo
input int                InpSwLookback    = 250;    // Barras varridas na estrutura
input int                InpImpulsoBars   = 3;      // Barras do impulso que forma a zona
input double             InpImpulsoAtr    = 1.5;    // Impulso minimo em ATR
input int                InpZonaLookback  = 120;    // Barras buscando a zona
input double             InpBufferZonaAtr = 0.10;   // Buffer do SL alem da zona (ATR)

//--- 3) QUADRANTE ----------------------------------------------------
input group             "=== 3) QUADRANTE ==="
input ENUM_TIMEFRAMES    InpTFRegime      = PERIOD_H4;  // TF do regime
input int                InpRegimeMA      = 50;         // Periodo da MA do regime
input double             InpPullbackAtr   = 0.35;       // Dist. maxima da MA para entrar
input double             InpSlAtrQ        = 1.5;        // SL em ATR
input double             InpTpAtrQ        = 3.0;        // TP em ATR

//--- SAIDA -----------------------------------------------------------
input group             "=== SAIDA / TRAILING ==="
input bool               InpUsarTrailing  = true;
input double             InpTrailInicioR  = 1.0;    // Comeca o trailing depois de X R
input double             InpTrailAtr      = 2.0;    // Distancia do trailing em ATR
input bool               InpLogOrdens     = true;

//--- globais ---------------------------------------------------------
CTrade   trade;
int      hATR  = INVALID_HANDLE;
int      hMA   = INVALID_HANDLE;
datetime g_ultimaBarra = 0;
int      g_diaRef      = -1;
double   g_perdaInicioDia = 0.0;

struct SEst
  {
   int    idxH1, idxH2, idxL1, idxL2;
   double h1, h2, l1, l2;
   bool   ok;
  };

//+------------------------------------------------------------------+
//| utilitarios                                                      |
//+------------------------------------------------------------------+
double Ponto()   { return SymbolInfoDouble(_Symbol, SYMBOL_POINT); }
double TickVal() { return SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE); }
double TickSz()  { return SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE); }

double ValorPontoPorLote()
  {
   double ts = TickSz();
   if(ts <= 0.0) return 0.0;
   return TickVal() * (Ponto() / ts);
  }

int SpreadPontos()
  {
   double ask = 0.0, bid = 0.0;
   if(!SymbolInfoDouble(_Symbol, SYMBOL_ASK, ask)) return 0;
   if(!SymbolInfoDouble(_Symbol, SYMBOL_BID, bid)) return 0;
   if(ask <= bid) return 0;
   return (int)MathRound((ask - bid) / Ponto());
  }

double Atr()
  {
   double b[];
   if(CopyBuffer(hATR, 0, 1, 1, b) != 1) return 0.0;
   return b[0];
  }

int CasasDoStep(const double step)
  {
   if(step <= 0.0) return 2;
   int d = 0;
   double s = step;
   while(d < 8 && MathAbs(s - MathRound(s)) > 1e-9) { s *= 10.0; d++; }
   return d;
  }

double NormalizaPreco(const double p)
  {
   double ts = TickSz();
   if(ts <= 0.0) return NormalizeDouble(p, (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS));
   return NormalizeDouble(MathRound(p / ts) * ts, (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS));
  }

//+------------------------------------------------------------------+
//| lote por risco (sempre igual, nas tres estrategias)               |
//+------------------------------------------------------------------+
double LotePorRisco(const double slPontos)
  {
   double vpp = ValorPontoPorLote();
   if(vpp <= 0.0 || slPontos <= 0.0) return 0.0;
   double risco = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiscoPct / 100.0;
   double lote  = risco / (slPontos * vpp);

   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st > 0.0) lote = MathFloor(lote / st) * st;
   lote = MathMax(mn, MathMin(mx, lote));
   return NormalizeDouble(lote, CasasDoStep(st));
  }

//+------------------------------------------------------------------+
//| controle de dia e perda maxima                                    |
//+------------------------------------------------------------------+
double PerdaHoje()
  {
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   datetime ini = StructToTime(dt);
   if(!HistorySelect(ini, TimeCurrent())) return 0.0;
   double total = 0.0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong tk = HistoryDealGetTicket(i);
      if(tk == 0) continue;
      if((ulong)HistoryDealGetInteger(tk, DEAL_MAGIC) != InpMagic) continue;
      if(HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
      total += HistoryDealGetDouble(tk, DEAL_PROFIT);
      total += HistoryDealGetDouble(tk, DEAL_SWAP);
      total += HistoryDealGetDouble(tk, DEAL_COMMISSION);
     }
   return total;
  }

bool PerdaDiariaEstourou()
  {
   if(InpPerdaMaxDiaPct <= 0.0) return false;
   double lim = -AccountInfoDouble(ACCOUNT_BALANCE) * InpPerdaMaxDiaPct / 100.0;
   return (PerdaHoje() <= lim);
  }

//+------------------------------------------------------------------+
//| posicoes do EA                                                   |
//+------------------------------------------------------------------+
int ContarPosicoes()
  {
   int c = 0;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      c++;
     }
   return c;
  }

//+------------------------------------------------------------------+
//| estrutura de mercado (pivos)                                     |
//+------------------------------------------------------------------+
bool PivoAlto(const int i, const int n)
  {
   double h = iHigh(_Symbol, _Period, i);
   for(int k = 1; k <= n; k++)
     {
      if(iHigh(_Symbol, _Period, i + k) > h) return false;
      if(iHigh(_Symbol, _Period, i - k) > h) return false;
     }
   return true;
  }

bool PivoBaixo(const int i, const int n)
  {
   double l = iLow(_Symbol, _Period, i);
   for(int k = 1; k <= n; k++)
     {
      if(iLow(_Symbol, _Period, i + k) < l) return false;
      if(iLow(_Symbol, _Period, i - k) < l) return false;
     }
   return true;
  }

bool AcharEstrutura(SEst &s)
  {
   s.ok = false;
   s.idxH1 = -1; s.idxH2 = -1; s.idxL1 = -1; s.idxL2 = -1;
   s.h1 = 0.0; s.h2 = 0.0; s.l1 = 0.0; s.l2 = 0.0;

   int achouH = 0, achouL = 0;
   int limite = (int)MathMin(InpSwLookback, Bars(_Symbol, _Period) - InpSwingN - 3);
   if(limite < InpSwingN + 3) return false;

   for(int i = InpSwingN + 1; i <= limite; i++)
     {
      if(achouH < 2 && PivoAlto(i, InpSwingN))
        {
         if(achouH == 0) { s.idxH1 = i; s.h1 = iHigh(_Symbol, _Period, i); }
         else            { s.idxH2 = i; s.h2 = iHigh(_Symbol, _Period, i); }
         achouH++;
        }
      if(achouL < 2 && PivoBaixo(i, InpSwingN))
        {
         if(achouL == 0) { s.idxL1 = i; s.l1 = iLow(_Symbol, _Period, i); }
         else            { s.idxL2 = i; s.l2 = iLow(_Symbol, _Period, i); }
         achouL++;
        }
      if(achouH >= 2 && achouL >= 2) break;
     }
   s.ok = (achouH >= 2 && achouL >= 2);
   return s.ok;
  }

//--- +1 alta | -1 baixa | 0 neutro
//--- regra do Amorim: fundo/topo so vale quando o extremo anterior foi rompido,
//--- o que em termos de pivos e exatamente HH+HL (alta) ou LH+LL (baixa).
int Tendencia(const SEst &s)
  {
   if(!s.ok) return 0;
   if(s.h1 > s.h2 && s.l1 > s.l2) return  1;
   if(s.h1 < s.h2 && s.l1 < s.l2) return -1;
   return 0;
  }

//+------------------------------------------------------------------+
//| zona de demanda (impulso de alta) / oferta (impulso de baixa)     |
//+------------------------------------------------------------------+
bool ZonaDemanda(double &zLow, double &zHigh)
  {
   double atr = Atr();
   if(atr <= 0.0) return false;
   int limite = (int)MathMin(InpZonaLookback, Bars(_Symbol, _Period) - InpImpulsoBars - 3);
   for(int i = InpImpulsoBars + 1; i <= limite; i++)
     {
      double base = iLow(_Symbol, _Period, i);
      double topo = iHigh(_Symbol, _Period, i - InpImpulsoBars);
      if(topo - base >= InpImpulsoAtr * atr)
        {
         zLow  = iLow(_Symbol, _Period, i + 1);
         zHigh = iHigh(_Symbol, _Period, i + 1);
         return (zHigh > zLow);
        }
     }
   return false;
  }

bool ZonaOferta(double &zLow, double &zHigh)
  {
   double atr = Atr();
   if(atr <= 0.0) return false;
   int limite = (int)MathMin(InpZonaLookback, Bars(_Symbol, _Period) - InpImpulsoBars - 3);
   for(int i = InpImpulsoBars + 1; i <= limite; i++)
     {
      double topo = iHigh(_Symbol, _Period, i);
      double base = iLow(_Symbol, _Period, i - InpImpulsoBars);
      if(topo - base >= InpImpulsoAtr * atr)
        {
         zLow  = iLow(_Symbol, _Period, i + 1);
         zHigh = iHigh(_Symbol, _Period, i + 1);
         return (zHigh > zLow);
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
//| execucao                                                         |
//+------------------------------------------------------------------+
bool GateOk(string &motivo)
  {
   motivo = "";
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))    { motivo = "TERMINAL SEM TRADE";        return false; }
   if(!TerminalInfoInteger(TERMINAL_CONNECTED))        { motivo = "TERMINAL DESCONECTADO";     return false; }
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))              { motivo = "EA SEM PERMISSAO DE TRADE"; return false; }
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))      { motivo = "CONTA SEM TRADE";           return false; }
   if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))       { motivo = "CONTA SEM EA";              return false; }
   if((ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_DISABLED)
                                                       { motivo = "SIMBOLO DESABILITADO";      return false; }
   int sp = SpreadPontos();
   if(InpMaxSpreadPts > 0 && sp > InpMaxSpreadPts)     { motivo = StringFormat("SPREAD %d > %d", sp, InpMaxSpreadPts); return false; }
   if(PerdaDiariaEstourou())                           { motivo = "LIMITE DE PERDA DO DIA";     return false; }
   if(ContarPosicoes() >= InpMaxPos)                   { motivo = "MAX POSICOES";              return false; }
   return true;
  }

bool Abrir(const bool buy, const double sl, const double tp, const string cmt)
  {
   string motivo;
   if(!GateOk(motivo))
     {
      if(InpLogOrdens) Print("ENTRADA BLOQUEADA: ", motivo);
      return false;
     }

   double ask = 0.0, bid = 0.0;
   if(!SymbolInfoDouble(_Symbol, SYMBOL_ASK, ask)) return false;
   if(!SymbolInfoDouble(_Symbol, SYMBOL_BID, bid)) return false;
   double entrada = buy ? ask : bid;

   double slp = (buy ? (entrada - sl) : (sl - entrada)) / Ponto();
   if(slp <= 0.0) return false;

   long stopsLvl = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   if(stopsLvl > 0 && slp < (double)stopsLvl)
     {
      if(InpLogOrdens) PrintFormat("STOP MUITO PERTO: %.0f pts < nivel %d", slp, (int)stopsLvl);
      return false;
     }

   double lote = LotePorRisco(slp);
   if(lote <= 0.0) { if(InpLogOrdens) Print("LOTE INVALIDO"); return false; }

   double slN = NormalizaPreco(sl);
   double tpN = NormalizaPreco(tp);

   bool ok = buy ? trade.Buy(lote, _Symbol, 0.0, slN, tpN, cmt)
                 : trade.Sell(lote, _Symbol, 0.0, slN, tpN, cmt);
   if(InpLogOrdens)
      PrintFormat("%s %s lote=%.2f risco=%.0fpts SL=%.*f TP=%.*f spread=%d rc=%d %s",
                  ok ? "OK" : "FALHOU", buy ? "BUY" : "SELL", lote, slp,
                  (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS), slN,
                  (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS), tpN,
                  SpreadPontos(), (int)trade.ResultRetcode(), trade.ResultComment());
   return ok;
  }

//+------------------------------------------------------------------+
//| ESTRATEGIA 1 - LARRY                                             |
//|  Sem antecipar: entra na confirmacao (rompimento da barra         |
//|  anterior), na maturidade da tendencia, com payoff >= 3.          |
//+------------------------------------------------------------------+
void SinalLarry()
  {
   SEst s;
   if(!AcharEstrutura(s)) return;
   int dir = Tendencia(s);
   if(dir == 0) return;

   double atr = Atr();
   if(atr <= 0.0) return;

   double ask = 0.0, bid = 0.0;
   SymbolInfoDouble(_Symbol, SYMBOL_ASK, ask);
   SymbolInfoDouble(_Symbol, SYMBOL_BID, bid);

   if(dir > 0)
     {
      //--- maturidade: nem no primeiro suspiro, nem na exaustao
      if(s.idxL1 < InpLarryMinBars || s.idxL1 > InpLarryMaxBars) return;
      //--- confirmacao, nao imaginacao: fechou acima da maxima da barra anterior
      if(iClose(_Symbol, _Period, 1) <= iHigh(_Symbol, _Period, 2)) return;
      //--- entrada nao pode estar longe da estrutura ja rompida
      if(ask - s.h1 > 1.0 * atr) return;

      double sl   = s.l1 - InpBufferZonaAtr * atr;
      double risk = ask - sl;
      if(risk <= 0.0 || risk > InpLarryMaxRisco * atr) return;
      double tp = ask + InpRR_Larry * risk;
      Abrir(true, sl, tp, "L1 LARRY BUY");
     }
   else
     {
      if(s.idxH1 < InpLarryMinBars || s.idxH1 > InpLarryMaxBars) return;
      if(iClose(_Symbol, _Period, 1) >= iLow(_Symbol, _Period, 2)) return;
      if(s.l1 - bid > 1.0 * atr) return;

      double sl   = s.h1 + InpBufferZonaAtr * atr;
      double risk = sl - bid;
      if(risk <= 0.0 || risk > InpLarryMaxRisco * atr) return;
      double tp = bid - InpRR_Larry * risk;
      Abrir(false, sl, tp, "L1 LARRY SELL");
     }
  }

//+------------------------------------------------------------------+
//| ESTRATEGIA 2 - AMORIM (3 passos)                                 |
//|  1 estrutura validada  2 zona de demanda/oferta  3 RR >= 2.5      |
//+------------------------------------------------------------------+
void SinalAmorim()
  {
   SEst s;
   if(!AcharEstrutura(s)) return;
   int dir = Tendencia(s);
   if(dir == 0) return;

   double atr = Atr();
   if(atr <= 0.0) return;

   double ask = 0.0, bid = 0.0;
   SymbolInfoDouble(_Symbol, SYMBOL_ASK, ask);
   SymbolInfoDouble(_Symbol, SYMBOL_BID, bid);

   if(dir > 0)
     {
      double zL = 0.0, zH = 0.0;
      if(!ZonaDemanda(zL, zH)) return;
      //--- o preco precisa ter voltado PARA DENTRO da zona (passo 2)
      if(bid > zH || bid < zL) return;

      double sl   = zL - InpBufferZonaAtr * atr;
      double risk = ask - sl;
      if(risk <= 0.0) return;
      //--- passo 3: alvo na maxima mais recente e RR minimo
      double tp   = s.h1;
      if(tp <= ask) return;
      double rr   = (tp - ask) / risk;
      if(rr < InpRR_Amorim)
        {
         if(InpLogOrdens) PrintFormat("AMORIM SKIP: RR %.2f < %.2f", rr, InpRR_Amorim);
         return;
        }
      Abrir(true, sl, tp, "L2 AMORIM BUY");
     }
   else
     {
      double zL = 0.0, zH = 0.0;
      if(!ZonaOferta(zL, zH)) return;
      if(ask < zL || ask > zH) return;

      double sl   = zH + InpBufferZonaAtr * atr;
      double risk = sl - bid;
      if(risk <= 0.0) return;
      double tp   = s.l1;
      if(tp >= bid) return;
      double rr   = (bid - tp) / risk;
      if(rr < InpRR_Amorim)
        {
         if(InpLogOrdens) PrintFormat("AMORIM SKIP: RR %.2f < %.2f", rr, InpRR_Amorim);
         return;
        }
      Abrir(false, sl, tp, "L2 AMORIM SELL");
     }
  }

//+------------------------------------------------------------------+
//| ESTRATEGIA 3 - QUADRANTE (regime + pullback)                     |
//+------------------------------------------------------------------+
void SinalQuadrante()
  {
   double ma[];
   if(CopyBuffer(hMA, 0, 1, 4, ma) != 4) return;
   double atr = Atr();
   if(atr <= 0.0) return;

   double ask = 0.0, bid = 0.0;
   SymbolInfoDouble(_Symbol, SYMBOL_ASK, ask);
   SymbolInfoDouble(_Symbol, SYMBOL_BID, bid);

   double maAgora = ma[3];
   double maAntes = ma[0];
   double preco   = iClose(_Symbol, _Period, 1);
   if(preco <= 0.0) return;

   bool alta  = (maAgora > maAntes) && (preco > maAgora);
   bool baixa = (maAgora < maAntes) && (preco < maAgora);

   if(alta && MathAbs(preco - maAgora) <= InpPullbackAtr * atr)
     {
      double sl = bid - InpSlAtrQ * atr;
      double tp = bid + InpTpAtrQ * atr;
      Abrir(true, sl, tp, "L3 QUAD BUY");
     }
   else if(baixa && MathAbs(preco - maAgora) <= InpPullbackAtr * atr)
     {
      double sl = ask + InpSlAtrQ * atr;
      double tp = ask - InpTpAtrQ * atr;
      Abrir(false, sl, tp, "L3 QUAD SELL");
     }
  }

//+------------------------------------------------------------------+
//| trailing (so melhora o stop, nunca piora)                        |
//+------------------------------------------------------------------+
void Trailing()
  {
   if(!InpUsarTrailing) return;
   double atr = Atr();
   if(atr <= 0.0) return;
   double ask = 0.0, bid = 0.0;
   if(!SymbolInfoDouble(_Symbol, SYMBOL_ASK, ask)) return;
   if(!SymbolInfoDouble(_Symbol, SYMBOL_BID, bid)) return;

   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      double precoAbertura = PositionGetDouble(POSITION_PRICE_OPEN);
      double slAtual       = PositionGetDouble(POSITION_SL);
      bool   ehCompra      = ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);

      if(ehCompra)
        {
         if(bid - precoAbertura < InpTrailInicioR * InpTrailAtr * atr) continue;
         double novo = NormalizaPreco(bid - InpTrailAtr * atr);
         if(novo <= precoAbertura) continue;
         if(slAtual > 0.0 && novo <= slAtual) continue;
         if(trade.PositionModify(tk, novo, PositionGetDouble(POSITION_TP)))
            if(InpLogOrdens) PrintFormat("TRAIL BUY %I64u SL=%.*f", tk, (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS), novo);
        }
      else
        {
         if(precoAbertura - ask < InpTrailInicioR * InpTrailAtr * atr) continue;
         double novo = NormalizaPreco(ask + InpTrailAtr * atr);
         if(novo >= precoAbertura) continue;
         if(slAtual > 0.0 && novo >= slAtual) continue;
         if(trade.PositionModify(tk, novo, PositionGetDouble(POSITION_TP)))
            if(InpLogOrdens) PrintFormat("TRAIL SELL %I64u SL=%.*f", tk, (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS), novo);
        }
     }
  }

//+------------------------------------------------------------------+
//| painel                                                           |
//+------------------------------------------------------------------+
void Painel(const string ultimoMotivo)
  {
   SEst s;
   int dir = AcharEstrutura(s) ? Tendencia(s) : 0;
   string st = (dir > 0) ? "ALTA" : ((dir < 0) ? "BAIXA" : "NEUTRA");
   string est = (InpEstrategia == PA_LARRY) ? "1 LARRY"
              : ((InpEstrategia == PA_AMORIM) ? "2 AMORIM" : "3 QUADRANTE");

   Comment(StringFormat(
              "PA_3ESTRATEGIAS V1\n"
              "Estrategia : %s\n"
              "Estrutura  : %s\n"
              "ATR        : %.6f\n"
              "Spread     : %d pts (limite %d)\n"
              "Posicoes   : %d/%d\n"
              "Perda hoje : %.2f (limite %.1f%%)\n"
              "Saldo      : %.2f\n"
              "%s",
              est, st, Atr(), SpreadPontos(), InpMaxSpreadPts,
              ContarPosicoes(), InpMaxPos, PerdaHoje(), InpPerdaMaxDiaPct,
              AccountInfoDouble(ACCOUNT_BALANCE), ultimoMotivo));
  }

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
  {
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetMarginMode();

   hATR = iATR(_Symbol, _Period, InpAtrPeriod);
   if(hATR == INVALID_HANDLE) { Print("Falha ao criar ATR"); return INIT_FAILED; }

   hMA = iMA(_Symbol, InpTFRegime, InpRegimeMA, 0, MODE_EMA, PRICE_CLOSE);
   if(hMA == INVALID_HANDLE) { Print("Falha ao criar MA do regime"); return INIT_FAILED; }

   if(InpMaxPos < 1) { Print("InpMaxPos deve ser >= 1"); return INIT_PARAMETERS_INCORRECT; }
   if(InpRiscoPct <= 0.0 || InpRiscoPct > 10.0) { Print("InpRiscoPct deve ficar entre 0 e 10"); return INIT_PARAMETERS_INCORRECT; }

   string est = (InpEstrategia == PA_LARRY) ? "1 - LARRY"
              : ((InpEstrategia == PA_AMORIM) ? "2 - AMORIM" : "3 - QUADRANTE");
   PrintFormat("PA_3ESTRATEGIAS V1 | estrategia=%s | risco=%.2f%% | maxpos=%d | maxspread=%d | ATR=%d",
               est, InpRiscoPct, InpMaxPos, InpMaxSpreadPts, InpAtrPeriod);
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| OnDeinit                                                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(hATR != INVALID_HANDLE) IndicatorRelease(hATR);
   if(hMA  != INVALID_HANDLE) IndicatorRelease(hMA);
   Comment("");
   PrintFormat("PA_3ESTRATEGIAS V1 encerrado. motivo=%d", reason);
  }

//+------------------------------------------------------------------+
//| OnTick - uma decisao por barra fechada                           |
//+------------------------------------------------------------------+
void OnTick()
  {
   Trailing();

   datetime t = iTime(_Symbol, _Period, 0);
   if(t == g_ultimaBarra) return;
   g_ultimaBarra = t;

   if(Bars(_Symbol, _Period) < InpSwLookback / 2) { Painel("historico insuficiente"); return; }
   if(InpMaxPos <= ContarPosicoes())               { Painel("aguardando vaga");      return; }

   switch(InpEstrategia)
     {
      case PA_LARRY:     SinalLarry();     break;
      case PA_AMORIM:    SinalAmorim();    break;
      case PA_QUADRANTE: SinalQuadrante(); break;
     }

   Painel("barra " + TimeToString(t, TIME_DATE | TIME_MINUTES));
  }
//+------------------------------------------------------------------+
