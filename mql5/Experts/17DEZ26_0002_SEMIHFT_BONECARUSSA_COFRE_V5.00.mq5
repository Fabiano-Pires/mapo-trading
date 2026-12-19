//+------------------------------------------------------------------+
//|                                BonecaRussa_Cofre_V5.mq5          |
//|  Semi-HFT: logica do indicador PRO V6 + travas do HFT GRID V2    |
//|  Escolhe MARKET / LIMIT / STOP / STOP LIMIT pelo contexto        |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka PRO"
#property version   "5.00"
#include <Trade\Trade.mqh>

input group "=== SINAL (iguais ao indicador V6) ==="
input bool   InpSinalHA        = true;    // Sinal sobre Heiken Ashi
input double InpUtKey          = 3.0;     // UT Bot Key
input int    InpHmaPeriodo     = 31;      // Hull MA
input int    InpPeriodoATR     = 14;      // ATR
input int    InpSRLookback     = 120;     // Candles de suporte/resistencia
input int    InpMediaVol       = 25;      // Media de tick volume
input int    InpVAPct          = 70;      // Value Area %

input group "=== INTELIGENCIA DE ENTRADA ==="
input ENUM_TIMEFRAMES InpTFEntrada = PERIOD_M5; // Tempo grafico das ENTRADAS (fixo)
input ENUM_TIMEFRAMES InpTF1   = PERIOD_M15; // Confirmacao 1
input ENUM_TIMEFRAMES InpTF2   = PERIOD_H1;  // Confirmacao 2
input bool   InpExigirTF1      = true;    // So operar a favor da confirmacao 1
input int    InpScoreMin       = 60;      // Nota minima (0-100)
input int    InpScoreMarket    = 75;      // Nota minima para MARKET
input int    InpSinalFresco    = 1;       // Sinal "fresco": ate N candles
input double InpEsticadoATR    = 1.0;     // Preco esticado: distancia da HMA (ATR)
input double InpExplosaoATR    = 1.8;     // Explosao: candle > ATR x
input double InpERmin          = 0.30;    // Abaixo disso = lateral (0-1)
input bool   InpUsarMarket     = true;
input bool   InpUsarLimit      = true;
input bool   InpUsarStop       = true;
input bool   InpUsarStopLimit  = true;
input int    InpValidadeBarras = 3;       // Pendente expira apos N candles
input int    InpSegundos       = 2;       // Analisar entrada a cada N segundos

input group "=== ABERTURAS E FECHAMENTOS ==="
input bool   InpEvitarAbreFecha = true;   // Bloquear em torno de abertura/fechamento
input int    InpAbreAntes       = 5;      // Abertura: parar N min antes
input int    InpAbreDepois      = 15;     // Abertura: esperar N min depois
input int    InpFechaAntes      = 15;     // Fechamento: parar N min antes
input int    InpFechaDepois     = 15;     // Fechamento: esperar N min depois
input bool   InpSoComSessao     = true;   // Operar so com alguma bolsa aberta
input bool   InpExigirFaixa     = true;   // Exigir rompimento da faixa de abertura
input int    InpFaixaMin        = 15;     // Minutos que formam a faixa de abertura
input bool   InpSessoesGlobais  = true;   // Toquio / Londres / Nova York
input bool   InpHorarioAtivo    = true;   // Sessao do proprio ativo na corretora
input bool   InpZerarNaJanela   = false;  // Fechar posicoes ao entrar na janela
input bool   InpAjusteVerao     = true;   // Horario de verao Londres/NY automatico
input bool   InpGMTAuto         = true;   // Detectar fuso do servidor (so ao vivo)
input int    InpGMTServidor     = 2;      // Fuso manual (backtest)

input group "=== RISCO ==="
input double InpLote           = 0.01;    // Lote fixo
input double InpRiscoPct       = 0.0;     // Risco % por trade (0 = lote fixo)
input int    InpMaxPosicoes    = 3;       // Teto de posicoes (liberadas pelo lucro)
input double InpSpreadMaxATR   = 0.30;    // Spread maximo (fracao do ATR)
input double InpPerdaDiaPct    = 6.0;     // Trava de perda no dia % (0 = off)
input double InpMetaDiaPct     = 0.0;     // Meta do dia % (0 = off)
input int    InpMaxTradesDia   = 30;      // Maximo de trades por dia
input int    InpMaxPerdasSeg   = 3;       // Perdas seguidas para pausar
input int    InpPausaMin       = 30;      // Pausa em minutos

input group "=== COFRE, NIVEIS E COOLDOWN ==="
input double InpRiscoMaxPct    = 2.0;     // Risco maximo por entrada (% do capital livre)
input double InpPerdaTotalPct  = 30.0;    // Perda maxima da banca inicial (%)
input double InpCofrePct       = 50.0;    // % do lucro guardado no cofre
input double InpLiberaPct      = 100.0;   // Nova posicao a cada X% de lucro livre
input bool   InpReiniciarCofre = false;   // Zerar memoria do cofre
input int    InpCooldownGanho  = 60;      // Segundos apos ganho
input int    InpCooldownPerda  = 600;     // Segundos apos perda

input group "=== SL / TP / TRAILING ==="
input double InpSLAtr          = 1.5;     // Stop = ATR x
input double InpTP1R           = 1.0;     // TP1 (R): break-even / parcial
input double InpTP2R           = 2.0;     // TP final (R)
input bool   InpBreakEven      = true;
input bool   InpParcialTP1     = true;    // Realizar 50% no TP1 (se o lote permitir)
input bool   InpUsarTrail      = true;
input double InpTrailStartR    = 1.0;
input double InpTrailAtr       = 1.2;
input double InpTrailStep      = 0.3;
input bool   InpSairOposto     = true;

input group "=== GERAL ==="
input ulong  InpMagic          = 20261217;
input int    InpDesvio         = 150;     // Desvio maximo (pontos)
input bool   InpPainel         = true;

struct Leitura
  {
   datetime t;
   int      dir, idade;
   double   atr, hma, hmaAnt, haO, haC, poc, hi, lo, res, sup, relVol, forcaC, er;
  };

CTrade   trade;
Leitura  L, L1, L2;
datetime gBar = 0, gBar1 = 0, gBar2 = 0, gPausaAte = 0, gUltBarraOrdem = 0, gUltAnalise = 0;
int      gTrades = 0, gPerdas = 0, gScore = 0, gNiveis = 1;
double   gCofre = 0, gPiso = 0;
string   gStatus = "INICIANDO", gUltStatus = "", GV;

//====================== LEITURA DO INDICADOR ========================
double Wma(const double &a[], int t, int len)
  {
   if(t < len - 1) return a[t];
   double s = 0, w = 0;
   for(int i = 0; i < len; i++) { s += a[t - i] * (len - i); w += len - i; }
   return s / w;
  }

bool Ler(ENUM_TIMEFRAMES tf, Leitura &x)
  {
   MqlRates r[];
   int n = CopyRates(_Symbol, tf, 0, 600, r);
   if(n < InpSRLookback + InpHmaPeriodo + 20) return false;
   int c = n - 2;                       // ultimo candle FECHADO (nao repinta)
   double haO[], haC[], trail[], atr[], diff[], hma[];
   ArrayResize(haO, n); ArrayResize(haC, n); ArrayResize(trail, n);
   ArrayResize(atr, n); ArrayResize(diff, n); ArrayResize(hma, n);
   int half = MathMax(1, (int)MathRound(InpHmaPeriodo / 2.0));
   int sqn  = MathMax(1, (int)MathRound(MathSqrt((double)InpHmaPeriodo)));
   int idxSig = -1000, dirSig = 0;

   for(int i = 0; i <= c; i++)
     {
      haC[i] = (r[i].open + r[i].high + r[i].low + r[i].close) / 4.0;
      haO[i] = (i == 0) ? (r[i].open + r[i].close) / 2.0 : (haO[i-1] + haC[i-1]) / 2.0;
      double tr = r[i].high - r[i].low;
      if(i > 0) tr = MathMax(tr, MathMax(MathAbs(r[i].high - r[i-1].close), MathAbs(r[i].low - r[i-1].close)));
      atr[i] = (i == 0) ? tr : (atr[i-1] * (InpPeriodoATR - 1) + tr) / InpPeriodoATR;

      double src = InpSinalHA ? haC[i] : r[i].close;
      double loss = InpUtKey * atr[i];
      if(i == 0) trail[i] = src - loss;
      else
        {
         double tp = trail[i-1], sp = InpSinalHA ? haC[i-1] : r[i-1].close;
         if(src > tp && sp > tp)      trail[i] = MathMax(tp, src - loss);
         else if(src < tp && sp < tp) trail[i] = MathMin(tp, src + loss);
         else                         trail[i] = (src > tp) ? src - loss : src + loss;
        }
      // HMA: diferenca das WMAs
      double s1 = 0, w1 = 0, s2 = 0, w2 = 0;
      for(int k = 0; k < half && i - k >= 0; k++) { s1 += r[i-k].close * (half - k); w1 += half - k; }
      for(int k = 0; k < InpHmaPeriodo && i - k >= 0; k++) { s2 += r[i-k].close * (InpHmaPeriodo - k); w2 += InpHmaPeriodo - k; }
      double a = (i < half - 1) ? r[i].close : s1 / w1;
      double b = (i < InpHmaPeriodo - 1) ? r[i].close : s2 / w2;
      diff[i] = 2.0 * a - b;
      hma[i] = Wma(diff, i, sqn);

      if(i > 1)
        {
         double sa = InpSinalHA ? haC[i-1] : r[i-1].close;
         bool up = hma[i] > hma[i-1];
         if(sa < trail[i-1] && src > trail[i] && up)        { idxSig = i; dirSig = 1; }
         else if(sa > trail[i-1] && src < trail[i] && !up)  { idxSig = i; dirSig = -1; }
        }
     }

   x.t = r[c].time;
   x.atr = atr[c]; x.hma = hma[c]; x.hmaAnt = hma[c-1];
   x.haO = haO[c]; x.haC = haC[c];
   x.hi = r[c].high; x.lo = r[c].low;
   x.dir = ((InpSinalHA ? haC[c] : r[c].close) > trail[c]) ? 1 : -1;
   x.idade = (dirSig == x.dir) ? c - idxSig : 9999;

   // POC estimado (mesma formula do indicador)
   double rng = MathMax(_Point, r[c].high - r[c].low);
   double cp = (r[c].close - r[c].low) / rng;
   x.poc = (r[c].close > (r[c].high + r[c].low) / 2) ? r[c].low + rng * (0.5 + cp * 0.25)
                                                    : r[c].low + rng * (0.25 + cp * 0.25);
   // Suporte e resistencia SEM o candle do sinal
   x.res = r[c-1].high; x.sup = r[c-1].low;
   for(int k = c - InpSRLookback; k < c; k++)
     { x.res = MathMax(x.res, r[k].high); x.sup = MathMin(x.sup, r[k].low); }

   // Forca compra/venda
   double soma = 0;
   for(int k = c - InpMediaVol; k < c; k++) soma += (double)r[k].tick_volume;
   x.relVol = (soma > 0) ? (double)r[c].tick_volume / (soma / InpMediaVol) : 1.0;
   double pc = (r[c].close - r[c].open) / rng;
   double clv = ((r[c].close - r[c].low) - (r[c].high - r[c].close)) / rng;
   double f = 50.0 + pc * 30.0 + clv * 20.0;
   if(x.relVol > 1.2 && pc != 0) f += (pc > 0 ? 1 : -1) * MathMin(15.0, (x.relVol - 1.0) * 10.0);
   x.forcaC = MathMax(5.0, MathMin(95.0, f));

   // Eficiencia (Kaufman): 1 = tendencia limpa, 0 = serrote
   double path = 0;
   for(int k = c - 19; k <= c; k++) path += MathAbs(r[k].close - r[k-1].close);
   x.er = (path > 0) ? MathAbs(r[c].close - r[c-20].close) / path : 0;
   return true;
  }

//====================== HORARIOS ====================================
datetime DomingoDoMes(int ano, int mes, int qual)   // qual: 1,2... ou -1 = ultimo
  {
   MqlDateTime d; ZeroMemory(d);
   d.year = ano; d.mon = mes; d.day = 1;
   if(qual < 0) { d.mon = mes + 1; }
   datetime t = StructToTime(d);
   if(qual < 0) t -= 86400;
   TimeToStruct(t, d);
   if(qual < 0) return t - d.day_of_week * 86400;
   return t + (((7 - d.day_of_week) % 7) + 7 * (qual - 1)) * 86400;
  }

int OffsetServidor()
  {
   if(InpGMTAuto && !MQLInfoInteger(MQL_TESTER))
      return (int)MathRound((double)(TimeTradeServer() - TimeGMT()) / 1800.0) * 1800;
   return InpGMTServidor * 3600;
  }

bool JanelaBloqueada(string &motivo)
  {
   if(!InpEvitarAbreFecha) return false;
   datetime now = TimeCurrent();
   long abA = InpAbreAntes * 60, abD = InpAbreDepois * 60;
   long feA = InpFechaAntes * 60, feD = InpFechaDepois * 60;

   if(InpSessoesGlobais)
     {
      int off = OffsetServidor();
      datetime utc = now - off;
      datetime dia0 = utc - (utc % 86400);
      string nome[3] = {"TOQUIO", "LONDRES", "NOVA YORK"};
      for(int d = -1; d <= 1; d++)
        {
         datetime dia = dia0 + d * 86400;
         MqlDateTime m; TimeToStruct(dia, m);
         if(m.day_of_week == 0 || m.day_of_week == 6) continue;
         bool veraoUS = InpAjusteVerao && dia >= DomingoDoMes(m.year, 3, 2)  && dia < DomingoDoMes(m.year, 11, 1);
         bool veraoUK = InpAjusteVerao && dia >= DomingoDoMes(m.year, 3, -1) && dia < DomingoDoMes(m.year, 10, -1);
         int ini[3], fim[3];                     // minutos UTC
         ini[0] = 0;   fim[0] = 540;
         ini[1] = 480; fim[1] = 990;             // Londres 08:00-16:30
         ini[2] = 870; fim[2] = 1260;            // NY 14:30-21:00 (inverno)
         if(veraoUK) { ini[1] -= 60; fim[1] -= 60; }
         if(veraoUS) { ini[2] -= 60; fim[2] -= 60; }
         for(int s = 0; s < 3; s++)
            for(int e = 0; e < 2; e++)
              {
               datetime ev = dia + (e == 0 ? ini[s] : fim[s]) * 60 + off;
               if(now >= ev - (e == 0 ? abA : feA) && now < ev + (e == 0 ? abD : feD))
                 { motivo = (e == 0 ? "ABERTURA " : "FECHAMENTO ") + nome[s]; return true; }
              }
        }
     }

   if(InpHorarioAtivo)
     {
      datetime dia0 = now - (now % 86400);
      for(int d = -1; d <= 1; d++)
        {
         datetime dia = dia0 + d * 86400;
         MqlDateTime m; TimeToStruct(dia, m);
         datetime de, ate;
         for(uint k = 0; SymbolInfoSessionTrade(_Symbol, (ENUM_DAY_OF_WEEK)m.day_of_week, k, de, ate); k++)
           {
            long a = (long)de, b = (long)ate;
            if(b - a >= 86400) continue;          // ativo 24h: nao ha abertura
            datetime abre = dia + a, fecha = dia + b;
            if(a > 0 && now >= abre - abA && now < abre + abD)    { motivo = "ABERTURA DO ATIVO";   return true; }
            if(b < 86400 && now >= fecha - feA && now < fecha + feD) { motivo = "FECHAMENTO DO ATIVO"; return true; }
           }
        }
     }
   return false;
  }

//====================== UTILITARIOS =================================
double Norm(double p)
  {
   double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0) tick = _Point;
   return NormalizeDouble(MathRound(p / tick) * tick, _Digits);
  }

double DistMin()
  {
   double s = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double f = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   double sp = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return MathMax(MathMax(s, f) * _Point, sp) + 2 * _Point;
  }

double Volume(double risco)
  {
   double v = InpLote;
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(InpRiscoPct > 0 && tv > 0 && ts > 0)
      v = AccountInfoDouble(ACCOUNT_EQUITY) * InpRiscoPct / 100.0 / (risco / ts * tv);
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(InpRiscoPct > 0 && v < mn) return 0;   // o minimo estouraria o risco pedido
   v = MathFloor(v / st + 1e-8) * st;
   return NormalizeDouble(MathMax(mn, MathMin(mx, v)), 8);
  }

bool MinhaPos(ulong tk)
  {
   return tk > 0 && PositionSelectByTicket(tk) && PositionGetString(POSITION_SYMBOL) == _Symbol
          && PositionGetInteger(POSITION_MAGIC) == (long)InpMagic;
  }

int Posicoes(int &dir, bool &protegidas)
  {
   int n = 0; dir = 0; protegidas = true;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!MinhaPos(PositionGetTicket(i))) continue;
      n++;
      dir = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      double sl = PositionGetDouble(POSITION_SL), op = PositionGetDouble(POSITION_PRICE_OPEN);
      if(sl == 0 || (sl - op) * dir < 0) protegidas = false;
     }
   return n;
  }

ulong Pendente()
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && OrderGetInteger(ORDER_MAGIC) == (long)InpMagic)
         return tk;
     }
   return 0;
  }

void Cancelar()
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && OrderGetInteger(ORDER_MAGIC) == (long)InpMagic)
         trade.OrderDelete(tk);
     }
  }

void FecharTudo()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(MinhaPos(tk)) trade.PositionClose(tk);
     }
  }

//====================== TRAVAS DO DIA (por equity) ==================
bool TravaDia(string &motivo)
  {
   string hoje = GV + TimeToString(TimeCurrent(), TIME_DATE);
   if(!GlobalVariableCheck(hoje))
     {
      GlobalVariableSet(hoje, AccountInfoDouble(ACCOUNT_EQUITY));
      gTrades = 0; gPerdas = 0;
     }
   double ini = GlobalVariableGet(hoje);
   double pct = (ini > 0) ? (AccountInfoDouble(ACCOUNT_EQUITY) - ini) / ini * 100.0 : 0;
   if(GlobalVariableCheck(hoje + "_X")) { motivo = "DIA ENCERRADO (perda/meta)"; return true; }
   if((InpPerdaDiaPct > 0 && pct <= -InpPerdaDiaPct) || (InpMetaDiaPct > 0 && pct >= InpMetaDiaPct))
     {
      GlobalVariableSet(hoje + "_X", 1);
      Cancelar(); FecharTudo();
      motivo = StringFormat("DIA ENCERRADO %.2f%%", pct);
      return true;
     }
   return false;
  }

bool Cofre()
  {
   double ini = GlobalVariableGet(GV + "INI");
   double bal = AccountInfoDouble(ACCOUNT_BALANCE), eq = AccountInfoDouble(ACCOUNT_EQUITY);
   int d; bool p;
   if(Posicoes(d, p) == 0 && bal > GlobalVariableGet(GV + "PICO")) GlobalVariableSet(GV + "PICO", bal);
   gCofre = MathMax(0.0, GlobalVariableGet(GV + "PICO") - ini) * InpCofrePct / 100.0;
   gPiso  = ini * (1.0 - InpPerdaTotalPct / 100.0) + gCofre;

   double livre = eq - gCofre - ini;
   gNiveis = 1;
   if(InpLiberaPct > 0 && ini > 0 && livre > 0) gNiveis += (int)(livre / (ini * InpLiberaPct / 100.0));
   gNiveis = MathMin(gNiveis, InpMaxPosicoes);
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING) gNiveis = 1;

   if(GlobalVariableCheck(GV + "STOP") || eq <= gPiso)
     {
      GlobalVariableSet(GV + "STOP", 1);
      Cancelar(); FecharTudo();
      return false;
     }
   return true;
  }

//====================== GESTAO ======================================
void Gerenciar()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(!MinhaPos(tk)) continue;
      int dir = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      double op = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
      double px = SymbolInfoDouble(_Symbol, dir > 0 ? SYMBOL_BID : SYMBOL_ASK);

      // sinal oposto NOVO, surgido depois da abertura
      if(InpSairOposto && L.dir == -dir && L.idade == 0 && L.t > (datetime)PositionGetInteger(POSITION_TIME))
        { trade.PositionClose(tk); continue; }

      double risco = (tp > 0) ? MathAbs(tp - op) / InpTP2R : L.atr * InpSLAtr;
      if(risco <= 0) continue;
      double lucro = (px - op) * dir;
      double novo = sl;
      double spread = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);

      if(lucro >= risco * InpTP1R)
        {
         bool semProtecao = (sl == 0 || (sl - op) * dir < 0);
         string marca = GV + "P" + IntegerToString((long)tk);
         if(InpParcialTP1 && semProtecao && !GlobalVariableCheck(marca))
           {
            double vol = PositionGetDouble(POSITION_VOLUME);
            double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
            double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
            double meio = MathFloor(vol / 2.0 / st + 1e-8) * st;
            if(meio >= mn && vol - meio >= mn &&
               AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
              {
               if(trade.PositionClosePartial(tk, meio)) GlobalVariableSet(marca, 1);
              }
           }
         if(InpBreakEven)
           {
            double be = op + dir * spread;
            if(novo == 0 || (be - novo) * dir > 0) novo = be;
           }
        }
      if(InpUsarTrail && lucro >= risco * InpTrailStartR)
        {
         double cand = px - dir * L.atr * InpTrailAtr;
         if(novo == 0 || (cand - novo) * dir >= L.atr * InpTrailStep) novo = cand;
        }
      novo = Norm(novo);
      if(novo > 0 && (sl == 0 || (novo - sl) * dir > _Point) && (px - novo) * dir > DistMin())
         trade.PositionModify(tk, novo, tp);
     }
  }

//====================== DECISAO =====================================
int Nota(double preco, double aberturaSessao)
  {
   int d = L.dir, n = 0;
   if(L.idade <= InpSinalFresco) n += 20;
   else if(L.idade <= 6)         n += 10;
   if((L.hma - L.hmaAnt) * d > 0) n += 15;
   if((L.haC - L.haO) * d > 0)    n += 10;
   if((d > 0 ? L.forcaC : 100 - L.forcaC) >= 55) n += 15;
   if(L1.dir == d) n += 15;
   if(L2.dir == d) n += 10;
   if(aberturaSessao > 0 && (preco - aberturaSessao) * d > 0) n += 10;
   double espaco = ((d > 0 ? L.res : L.sup) - preco) * d;
   if(espaco >= L.atr || espaco < 0) n += 5;
   return n;
  }

// inicio (hora do servidor) da sessao mais recente; aberta = ha bolsa aberta
datetime InicioSessao(bool &aberta)
  {
   int off = OffsetServidor();
   datetime utc = TimeCurrent() - off;
   datetime dia = utc - (utc % 86400);
   MqlDateTime m; TimeToStruct(dia, m);
   int lon = 480, ny = 870;
   if(InpAjusteVerao && dia >= DomingoDoMes(m.year, 3, -1) && dia < DomingoDoMes(m.year, 10, -1)) lon -= 60;
   if(InpAjusteVerao && dia >= DomingoDoMes(m.year, 3, 2)  && dia < DomingoDoMes(m.year, 11, 1))  ny -= 60;
   int minuto = (int)((utc - dia) / 60);
   aberta = m.day_of_week >= 1 && m.day_of_week <= 5 &&
            (minuto < 540 || (minuto >= lon && minuto < lon + 510) || (minuto >= ny && minuto < ny + 390));
   int ini = 0;
   if(minuto >= lon) ini = lon;
   if(minuto >= ny)  ini = ny;
   return dia + ini * 60 + off;
  }

double AberturaSessao()
  {
   bool ab;
   int sh = iBarShift(_Symbol, PERIOD_M5, InicioSessao(ab), false);
   return (sh >= 0) ? iOpen(_Symbol, PERIOD_M5, sh) : 0;
  }

// preco precisa estar fora da faixa dos primeiros minutos, do lado do sinal
bool RompeuFaixa(int d, double preco)
  {
   bool ab;
   datetime ini = InicioSessao(ab);
   datetime fim = ini + InpFaixaMin * 60;
   if(TimeCurrent() < fim) return false;
   double v[];
   if(d > 0)
     {
      int n = CopyHigh(_Symbol, PERIOD_M1, ini, fim - 1, v);
      return n > 0 && preco > v[ArrayMaximum(v)];
     }
   int n = CopyLow(_Symbol, PERIOD_M1, ini, fim - 1, v);
   return n > 0 && preco < v[ArrayMinimum(v)];
  }

bool Permitido(int flag)
  {
   return (SymbolInfoInteger(_Symbol, SYMBOL_ORDER_MODE) & flag) != 0;
  }

void Entrar()
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0 || bid <= 0 || ask < bid) return;
   double spread = ask - bid;
   if(spread > L.atr * InpSpreadMaxATR)
     { gStatus = StringFormat("SPREAD ALTO (%.0f%% do ATR)", spread / L.atr * 100); return; }

   int d = L.dir;
   if(InpExigirTF1 && L1.dir != d) { gStatus = "CONTRA A CONFIRMACAO 1"; return; }
   double px = (d > 0) ? ask : bid;
   if(InpExigirFaixa && !RompeuFaixa(d, (ask + bid) / 2)) { gStatus = "DENTRO DA FAIXA DE ABERTURA"; return; }
   gScore = Nota((ask + bid) / 2, AberturaSessao());
   if(gScore < InpScoreMin) { gStatus = "NOTA BAIXA"; return; }

   double md = DistMin(), atr = L.atr;
   double nivel = (d > 0) ? L.res : L.sup;
   double distNivel = (nivel - px) * d;
   bool fresco    = (L.idade <= InpSinalFresco);
   bool explosivo = (L.hi - L.lo > atr * InpExplosaoATR || L.relVol > InpExplosaoATR);
   bool barreira  = (distNivel >= 0 && distNivel <= atr * 0.6);
   bool lateral   = (L.er < InpERmin);
   bool esticado  = ((px - L.hma) * d > atr * InpEsticadoATR);

   string tipo;
   if(!fresco)                     tipo = "LMT";   // sinal velho: so no recuo
   else if(explosivo)              tipo = "STL";   // rompimento com teto de preco
   else if(barreira || lateral)    tipo = "STP";   // exige que o preco prove
   else if(esticado)               tipo = "LMT";   // nao persegue preco
   else if(gScore >= InpScoreMarket) tipo = "MKT";
   else                            tipo = "STP";

   if(tipo == "STL" && !Permitido(SYMBOL_ORDER_STOP_LIMIT)) tipo = "STP";
   if((tipo == "MKT" && (!InpUsarMarket || !Permitido(SYMBOL_ORDER_MARKET))) ||
      (tipo == "LMT" && (!InpUsarLimit  || !Permitido(SYMBOL_ORDER_LIMIT)))  ||
      (tipo == "STP" && (!InpUsarStop   || !Permitido(SYMBOL_ORDER_STOP)))   ||
      (tipo == "STL" && !InpUsarStopLimit))
     { gStatus = tipo + " DESLIGADO/NAO ACEITO"; return; }

   double entrada = px, gatilho = 0;
   if(tipo == "LMT")
     {
      entrada = L.poc;
      if((px - entrada) * d < md) entrada = px - d * MathMax(md, atr * 0.3);
      if((px - entrada) * d > atr * 1.5) entrada = px - d * atr * 0.5;
     }
   if(tipo == "STP" || tipo == "STL")
     {
      double ext = (d > 0) ? L.hi : L.lo;
      if(barreira) ext = nivel;
      entrada = ext + d * atr * 0.1 + (d > 0 ? spread : 0);   // compra dispara no ASK
      if((entrada - px) * d < md) entrada = px + d * md;
      if(tipo == "STL")
        {
         gatilho = Norm(entrada);
         entrada = gatilho - d * MathMax(md, atr * 0.25);      // limite apos o gatilho
        }
     }
   entrada = Norm(entrada);

   double risco = MathMax(atr * InpSLAtr, MathMax(md * 1.5, spread * 4));
   double sl = Norm(entrada - d * risco);
   double tp = Norm(entrada + d * risco * InpTP2R);
   double vol = Volume(risco);
   if(vol <= 0) { gStatus = "LOTE MINIMO PASSA DO RISCO"; return; }
   double perda = 0;
   if(!OrderCalcProfit(d > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, vol, entrada, sl, perda)) return;
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(MathAbs(perda) > (eq - gCofre) * InpRiscoMaxPct / 100.0 || eq - MathAbs(perda) <= gPiso)
     { gStatus = StringFormat("RISCO ALTO PARA A BANCA: stop custa %.2f", MathAbs(perda)); return; }

   double margem = 0;
   if(!OrderCalcMargin(d > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, vol, px, margem) ||
      margem > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
     { gStatus = "MARGEM INSUFICIENTE"; return; }

   string cm = "BR_" + tipo;
   bool ok = false;
   if(tipo == "MKT")
      ok = (d > 0) ? trade.Buy(vol, _Symbol, 0, sl, tp, cm) : trade.Sell(vol, _Symbol, 0, sl, tp, cm);
   else if(tipo == "LMT")
      ok = (d > 0) ? trade.BuyLimit(vol, entrada, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cm)
                   : trade.SellLimit(vol, entrada, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cm);
   else if(tipo == "STP")
      ok = (d > 0) ? trade.BuyStop(vol, entrada, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cm)
                   : trade.SellStop(vol, entrada, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cm);
   else
      ok = trade.OrderOpen(_Symbol, d > 0 ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT,
                           vol, entrada, gatilho, sl, tp, ORDER_TIME_GTC, 0, cm);

   uint rc = trade.ResultRetcode();
   gUltBarraOrdem = L.t;                       // uma tentativa por candle
   if(ok && (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_PLACED))
      gStatus = StringFormat("%s %s nota %d", d > 0 ? "COMPRA" : "VENDA", tipo, gScore);
   else
      gStatus = StringFormat("ERRO %s: %u %s", tipo, rc, trade.ResultRetcodeDescription());
  }

//====================== CICLO =======================================
void Painel()
  {
   if(gStatus != gUltStatus) { Print("DIAG: ", gStatus); gUltStatus = gStatus; }
   if(!InpPainel) return;
   int dir; bool prot;
   int n = Posicoes(dir, prot);
   Comment(StringFormat("BONECA RUSSA COFRE V5 | %s\n"
                        "Direcao: %s | TF1: %s | TF2: %s | Nota: %d\n"
                        "ATR: %.0f pts | Eficiencia: %.2f | Volume: %.1fx\n"
                        "Posicoes: %d | Trades hoje: %d | Perdas seguidas: %d\n"
                        "Cofre: %.2f | Piso: %.2f | Niveis: %d\n"
                        "STATUS: %s",
                        _Symbol, L.dir > 0 ? "COMPRA" : "VENDA", L1.dir > 0 ? "COMPRA" : "VENDA",
                        L2.dir > 0 ? "COMPRA" : "VENDA", gScore, L.atr / _Point, L.er, L.relVol,
                        n, gTrades, gPerdas, gCofre, gPiso, gNiveis, gStatus));
  }

bool Atualiza(ENUM_TIMEFRAMES tf, Leitura &x, datetime &ultima)
  {
   datetime b = iTime(_Symbol, tf, 0);
   if(b == 0) return false;
   if(b == ultima) return true;
   if(!Ler(tf, x)) return false;
   ultima = b;
   return true;
  }

void Ciclo()
  {
   if(!Atualiza(InpTFEntrada, L, gBar) || !Atualiza(InpTF1, L1, gBar1) || !Atualiza(InpTF2, L2, gBar2))
     { gStatus = "CARREGANDO HISTORICO"; Painel(); return; }

   string mot = "";
   if(!Cofre()) { gStatus = "PISO ATINGIDO - ROBO PARADO"; Painel(); return; }
   if(TravaDia(mot)) { gStatus = mot; Painel(); return; }

   Gerenciar();

   // desligado: nao abre nada novo, mas continua protegendo o que esta aberto
   if(GlobalVariableCheck(GV + "OFF"))
     { Cancelar(); gStatus = "DESLIGADO PELO BOTAO"; Painel(); return; }

   if(JanelaBloqueada(mot))
     {
      Cancelar();
      if(InpZerarNaJanela) FecharTudo();
      gStatus = "BLOQUEADO: " + mot; Painel(); return;
     }

   ulong pend = Pendente();
   if(pend > 0 && OrderSelect(pend))
     {
      long t = OrderGetInteger(ORDER_TYPE);
      int d = (t == ORDER_TYPE_BUY_LIMIT || t == ORDER_TYPE_BUY_STOP || t == ORDER_TYPE_BUY_STOP_LIMIT) ? 1 : -1;
      bool velha = TimeCurrent() - (datetime)OrderGetInteger(ORDER_TIME_SETUP) >= InpValidadeBarras * PeriodSeconds(InpTFEntrada);
      if(velha || d != L.dir) { trade.OrderDelete(pend); gStatus = velha ? "PENDENTE EXPIROU" : "SINAL VIROU"; }
      Painel(); return;
     }

   if(TimeCurrent() - gUltAnalise < InpSegundos) return;
   gUltAnalise = TimeCurrent();

   int dir; bool prot;
   int n = Posicoes(dir, prot);
   bool aberta; InicioSessao(aberta);
   if(TimeCurrent() < gPausaAte)        gStatus = "COOLDOWN / PAUSA";
   else if(InpSoComSessao && !aberta)   gStatus = "NENHUMA BOLSA ABERTA";
   else if(gTrades >= InpMaxTradesDia)  gStatus = "MAXIMO DE TRADES DO DIA";
   else if(n >= gNiveis)                gStatus = "POSICAO EM GESTAO";
   else if(n > 0 && (!prot || dir != L.dir)) gStatus = "SO EMPILHA COM STOP NO ZERO";
   else if(L.t == gUltBarraOrdem)       gStatus = "AGUARDANDO PROXIMO CANDLE";
   else if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED))
      gStatus = "ATIVE O ALGO TRADING";
   else Entrar();
   Painel();
  }

#define BTN "BRC_LIGA"

void Botao()
  {
   if(ObjectFind(0, BTN) < 0) ObjectCreate(0, BTN, OBJ_BUTTON, 0, 0, 0);
   bool ligado = !GlobalVariableCheck(GV + "OFF");
   ObjectSetInteger(0, BTN, OBJPROP_CORNER, CORNER_LEFT_LOWER);
   ObjectSetInteger(0, BTN, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, BTN, OBJPROP_YDISTANCE, 40);
   ObjectSetInteger(0, BTN, OBJPROP_XSIZE, 130);
   ObjectSetInteger(0, BTN, OBJPROP_YSIZE, 28);
   ObjectSetString(0, BTN, OBJPROP_TEXT, ligado ? "ROBO LIGADO" : "ROBO DESLIGADO");
   ObjectSetInteger(0, BTN, OBJPROP_BGCOLOR, ligado ? clrGreen : clrFireBrick);
   ObjectSetInteger(0, BTN, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, BTN, OBJPROP_STATE, false);
   ChartRedraw();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK || sparam != BTN) return;
   if(GlobalVariableCheck(GV + "OFF")) GlobalVariableDel(GV + "OFF");
   else { GlobalVariableSet(GV + "OFF", 1); Cancelar(); }
   Botao();
  }

int OnInit()
  {
   if(InpTP2R <= 0 || InpPeriodoATR < 1 || InpHmaPeriodo < 4 || InpMediaVol < 1) return INIT_PARAMETERS_INCORRECT;
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpDesvio);
   trade.SetTypeFillingBySymbol(_Symbol);
   GV = "BRS_" + IntegerToString((long)InpMagic) + "_" + _Symbol + "_";
   if(InpReiniciarCofre || MQLInfoInteger(MQL_TESTER)) GlobalVariablesDeleteAll(GV);
   if(!GlobalVariableCheck(GV + "INI"))
     {
      GlobalVariableSet(GV + "INI", AccountInfoDouble(ACCOUNT_BALANCE));
      GlobalVariableSet(GV + "PICO", AccountInfoDouble(ACCOUNT_BALANCE));
     }
   Botao();
   EventSetTimer(1);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason) { EventKillTimer(); ObjectDelete(0, BTN); Comment(""); Relatorio(); }
void OnTick()  { Ciclo(); }
void OnTimer() { Ciclo(); }

void OnTradeTransaction(const MqlTradeTransaction &tr, const MqlTradeRequest &rq, const MqlTradeResult &rs)
  {
   if(tr.type != TRADE_TRANSACTION_DEAL_ADD || !HistoryDealSelect(tr.deal)) return;
   if(HistoryDealGetInteger(tr.deal, DEAL_MAGIC) != (long)InpMagic) return;
   if(HistoryDealGetString(tr.deal, DEAL_SYMBOL) != _Symbol) return;
   long entry = HistoryDealGetInteger(tr.deal, DEAL_ENTRY);
   if(entry == DEAL_ENTRY_IN) { gTrades++; return; }
   double res = HistoryDealGetDouble(tr.deal, DEAL_PROFIT) + HistoryDealGetDouble(tr.deal, DEAL_SWAP)
                + HistoryDealGetDouble(tr.deal, DEAL_COMMISSION);
   if(res < 0) gPerdas++; else gPerdas = 0;
   datetime fimCd = TimeCurrent() + (res < 0 ? InpCooldownPerda : InpCooldownGanho);
   if(fimCd > gPausaAte) gPausaAte = fimCd;
   if(InpMaxPerdasSeg > 0 && gPerdas >= InpMaxPerdasSeg)
     { gPausaAte = TimeCurrent() + InpPausaMin * 60; gPerdas = 0; }
  }

//====================== RELATORIO POR TIPO DE ORDEM =================
void Relatorio()
  {
   if(!HistorySelect(0, TimeCurrent())) return;
   string tag[4] = {"BR_MKT", "BR_LMT", "BR_STP", "BR_STL"};
   int    qtd[4] = {0, 0, 0, 0}, win[4] = {0, 0, 0, 0};
   double ganho[4] = {0, 0, 0, 0}, perda[4] = {0, 0, 0, 0};
   long ids[]; int tipos[]; double res[]; int m = 0;
   for(int i = 0; i < HistoryDealsTotal(); i++)
     {
      ulong tk = HistoryDealGetTicket(i);
      if(HistoryDealGetInteger(tk, DEAL_MAGIC) != (long)InpMagic || HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
      long id = HistoryDealGetInteger(tk, DEAL_POSITION_ID);
      double v = HistoryDealGetDouble(tk, DEAL_PROFIT) + HistoryDealGetDouble(tk, DEAL_SWAP) + HistoryDealGetDouble(tk, DEAL_COMMISSION);
      int j = m - 1;
      while(j >= 0 && ids[j] != id) j--;
      if(j < 0)
        {
         string cm = HistoryDealGetString(tk, DEAL_COMMENT);
         for(int t = 0; t < 4; t++)
            if(StringFind(cm, tag[t]) >= 0)
              {
               ArrayResize(ids, m + 1); ArrayResize(tipos, m + 1); ArrayResize(res, m + 1);
               ids[m] = id; tipos[m] = t; res[m] = v; m++;
               break;
              }
        }
      else res[j] += v;
     }
   for(int j = 0; j < m; j++)
     {
      int t = tipos[j]; qtd[t]++;
      if(res[j] > 0) { win[t]++; ganho[t] += res[j]; } else perda[t] -= res[j];
     }
   for(int t = 0; t < 4; t++)
      PrintFormat("%s: %d trades | acerto %.0f%% | liquido %.2f | fator de lucro %.2f", tag[t], qtd[t],
                  qtd[t] > 0 ? 100.0 * win[t] / qtd[t] : 0.0, ganho[t] - perda[t],
                  perda[t] > 0 ? ganho[t] / perda[t] : 0.0);
  }

// Criterio do otimizador: ignora amostra pequena
double OnTester()
  {
   double trades = TesterStatistics(STAT_TRADES);
   if(trades < 100) return 0;
   return TesterStatistics(STAT_PROFIT_FACTOR) * (1.0 - TesterStatistics(STAT_EQUITY_DDREL_PERCENT) / 100.0);
  }
//+------------------------------------------------------------------+