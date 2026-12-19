//+------------------------------------------------------------------+
//|                                                 FUNIL_EA_V1.mq5  |
//|                                                                  |
//|  Implementacao: MetaTrader Assistant                              |
//|  Conceito: expectativa matematica (Larry Williams), estrutura      |
//|  e relacao risco/retorno (Felipe Amorim), seletividade por         |
//|  confluencia multi-timeframe.                                     |
//|                                                                  |
//|  -----------------------------------------------------------------|
//|  O QUE ESTE ROBOT FAZ: recusa.                                     |
//|  Ele existe para operar POUCO. Cada etapa do funil pode fechar    |
//|  a porta, e fechar a porta e o resultado desejado na maioria      |
//|  das vezes. Mil graos entram, uma colher de caldo sai.            |
//|                                                                  |
//|  ETAPA 1 - MACRO   : H4 e D1 concordam (preco x MA, MA inclinada) |
//|  ETAPA 2 - DIRECAO : M15 e M5 concordam (Bollinger, MA 9x21, MACD)|
//|  ETAPA 3 - ESPACO  : o candle M1 ainda tem espaco >= K x spread   |
//|  ETAPA 4 - GATILHO : os ultimos 10 segundos confirmam a direcao   |
//|                                                                  |
//|  GEOMETRIA (em PONTOS, nunca em dolares):                         |
//|    SL = InpSlAtr  x ATR(M1)   com piso InpSlMinPts                |
//|    TP = InpTpAtr  x ATR(M1)   com piso InpTpMinPts                |
//|    lote = risco$ / (SL_pontos x valor_do_ponto)                   |
//|  Alvo e stop em DOLARES foi o erro que matou o V15: a 0,05 lote   |
//|  um alvo de $5 virava 100 pontos, contra um spread de 90-103.     |
//|                                                                  |
//|  NAO USA: martingale, grid, media de preco, aumento de lote.      |
//|  Toda ordem tem stop. Se o stop nao couber, nao ha ordem.         |
//|                                                                  |
//|  AVISO: backtest nao garante resultado futuro. Medir antes de     |
//|  operar valor real.                                               |
//+------------------------------------------------------------------+
#include <Trade\Trade.mqh>

//--- IDENTIDADE ------------------------------------------------------
input group             "=== IDENTIDADE ==="
input ulong              InpMagic           = 20261212;
input string             InpComentario      = "FUNIL";

//--- RISCO -----------------------------------------------------------
input group             "=== RISCO (percentuais do saldo) ==="
input double             InpRiscoPct        = 0.50;   // Risco por operacao (% do saldo)
input double             InpPerdaMaxDiaPct  = 3.00;   // Para no dia ao perder X% (0 = sem)
input int                InpMaxPos          = 1;      // Posicoes simultaneas
input int                InpMaxSpreadPts    = 120;    // Bloqueia acima deste spread
input int                InpSlippage        = 150;    // Desvio maximo (pts)

//--- ETAPA 1: MACRO --------------------------------------------------
input group             "=== ETAPA 1: SENTIMENTO MAIOR ==="
input ENUM_TIMEFRAMES    InpMacroA          = PERIOD_H4;
input ENUM_TIMEFRAMES    InpMacroB          = PERIOD_D1;
input int                InpMacroMA         = 50;
input int                InpMacroSlope      = 10;     // Barras para a inclinacao

//--- ETAPA 2: DIRECAO ------------------------------------------------
input group             "=== ETAPA 2: DIRECAO ==="
input ENUM_TIMEFRAMES    InpDirA            = PERIOD_M15;
input ENUM_TIMEFRAMES    InpDirB            = PERIOD_M5;
input int                InpBolPeriod       = 20;
input double             InpBolDev          = 2.0;
input int                InpMaRapida        = 9;
input int                InpMaLenta         = 21;
input int                InpMacdFast        = 12;
input int                InpMacdSlow        = 26;
input int                InpMacdSignal      = 9;

//--- ETAPA 3 e 4 -----------------------------------------------------
input group             "=== ETAPA 3: ESPACO (candle M1) ==="
input int                InpAtrPeriodo      = 14;
input double             InpFolgaSpread     = 3.5;    // Espaco minimo em multiplos do spread

input group             "=== ETAPA 4: GATILHO 10 SEGUNDOS ==="
input bool               InpExigirMicro     = true;
input double             InpCorpoMin        = 50.0;   // Corpo minimo do 10s (%)
input int                InpMinTicks        = 6;

//--- ALVO E STOP -----------------------------------------------------
input group             "=== ALVO E STOP (em ATR do M1) ==="
input double             InpSlAtr           = 1.00;   // Stop em ATR(M1)
input double             InpTpAtr           = 1.50;   // Alvo em ATR(M1)
input int                InpSlMinPts        = 400;    // Piso do stop (pts)
input int                InpTpMinPts        = 600;    // Piso do alvo (pts)
input int                InpMaxMinutos      = 25;     // Fecha por tempo (0 = sem)

//--- SAIDA -----------------------------------------------------------
input group             "=== SAIDA ==="
input bool               InpBreakeven       = true;
input double             InpBEatR           = 1.0;    // Move ao breakeven apos X R

//--- REGISTRO --------------------------------------------------------
input group             "=== REGISTRO ==="
input bool               InpLogCsv          = true;
input string             InpCsvNome         = "FUNIL_EA_TRADES.csv";
input bool               InpLogOrdens       = true;
input bool               InpPainel          = true;

//--- internos --------------------------------------------------------
#define ET_ENTRA        1
#define ET_ESPERA       0
#define ET_BLOQUEADO   (-1)

CTrade   trade;
int      hMacroMA[2];
int      hBol[2];
int      hMaF[2];
int      hMaS[2];
int      hMacd[2];
int      hAtrM1 = INVALID_HANDLE;

int      g_ultimoEstado = -99;
string   g_motivo = "";
int      g_direcao = 0;
double   g_consumido = 0.0;
double   g_restante = 0.0;
double   g_atrPts = 0.0;
int      g_spread = 0;
ulong    g_ticket = 0;
double   g_slPtsAberto = 0.0;
datetime g_abertura = 0;
//--- estado de execucao
bool     g_beFeito = false;
int      g_ordensHoje = 0;
datetime g_ultimaOrdem = 0;

//+------------------------------------------------------------------+
//| utilitarios                                                      |
//+------------------------------------------------------------------+
double Ponto() { return SymbolInfoDouble(_Symbol, SYMBOL_POINT); }

double ValorPontoPorLote()
  {
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(ts <= 0.0) return 0.0;
   return tv * (Ponto() / ts);
  }

int CasasDoStep()
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st <= 0.0) return 2;
   int d = 0;
   double s = st;
   while(d < 8 && MathAbs(s - MathRound(s)) > 1e-9) { s *= 10.0; d++; }
   return d;
  }

int SpreadPontos()
  {
   double a = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double b = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(a <= b) return 0;
   return (int)MathRound((a - b) / Ponto());
  }

double NormPreco(const double p)
  {
   return NormalizeDouble(p, (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS));
  }

double Ler(const int h, const int buf, const int shift)
  {
   double v[];
   if(h == INVALID_HANDLE) return 0.0;
   if(CopyBuffer(h, buf, shift, 1, v) != 1) return 0.0;
   return v[0];
  }

string NomeTF(const ENUM_TIMEFRAMES tf) { return EnumToString(tf); }

//+------------------------------------------------------------------+
//| lote por risco                                                   |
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
   return NormalizeDouble(lote, CasasDoStep());
  }

//+------------------------------------------------------------------+
//| perda do dia (deals do proprio magic)                            |
//+------------------------------------------------------------------+
double ResultadoHoje()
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
      if((ENUM_DEAL_ENTRY)HistoryDealGetInteger(tk, DEAL_ENTRY) != DEAL_ENTRY_OUT) continue;
      total += HistoryDealGetDouble(tk, DEAL_PROFIT);
      total += HistoryDealGetDouble(tk, DEAL_SWAP);
      total += HistoryDealGetDouble(tk, DEAL_COMMISSION);
     }
   return total;
  }

bool PerdaDiaEstourou()
  {
   if(InpPerdaMaxDiaPct <= 0.0) return false;
   double lim = -AccountInfoDouble(ACCOUNT_BALANCE) * InpPerdaMaxDiaPct / 100.0;
   return (ResultadoHoje() <= lim);
  }

//+------------------------------------------------------------------+
//| posicoes do EA                                                    |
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

bool TemPosicao()
  {
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      g_ticket = tk;
      return true;
     }
   return false;
  }

//+------------------------------------------------------------------+
//| ETAPA 1                                                          |
//+------------------------------------------------------------------+
int VotoMacro(const int idx, const ENUM_TIMEFRAMES tf)
  {
   double ma  = Ler(hMacroMA[idx], 0, 1);
   double maA = Ler(hMacroMA[idx], 0, 1 + InpMacroSlope);
   double p   = iClose(_Symbol, tf, 1);
   if(ma <= 0.0 || maA <= 0.0 || p <= 0.0) return 0;
   if(p > ma && ma > maA) return  1;
   if(p < ma && ma < maA) return -1;
   return 0;
  }

//+------------------------------------------------------------------+
//| ETAPA 2 - 3 votos por timeframe                                  |
//+------------------------------------------------------------------+
int VotoDirecao(const int idx, const ENUM_TIMEFRAMES tf)
  {
   double base = Ler(hBol[idx], 0, 1);
   double p    = iClose(_Symbol, tf, 1);
   double f    = Ler(hMaF[idx], 0, 1);
   double s    = Ler(hMaS[idx], 0, 1);
   double mac  = Ler(hMacd[idx], 0, 1);
   double sig  = Ler(hMacd[idx], 1, 1);
   if(base <= 0.0 || p <= 0.0 || f <= 0.0 || s <= 0.0) return 0;

   int v = 0;
   if(p > base)  v++; else if(p < base)  v--;     // Bollinger (posicao)
   if(f > s)     v++; else if(f < s)     v--;     // cruzamento de medias
   if(mac > sig) v++; else if(mac < sig) v--;     // MACD linha x sinal

   if(v >= 2)  return  1;
   if(v <= -2) return -1;
   return 0;
  }

//+------------------------------------------------------------------+
//| ETAPA 4 - micro 10 segundos                                      |
//+------------------------------------------------------------------+
void Micro10s(int &dir, double &corpo, int &ticks)
  {
   dir = 0; corpo = 0.0; ticks = 0;
   MqlTick t[];
   long agora = (long)TimeCurrent() * 1000;
   int n = CopyTicks(_Symbol, t, COPY_TICKS_ALL, agora - 10000, 0);
   ticks = n;
   if(n < 2) return;
   double prim = t[0].bid, ult = t[n - 1].bid;
   if(prim <= 0.0 || ult <= 0.0) return;
   double alto = prim, baixo = prim;
   for(int i = 1; i < n; i++)
     {
      if(t[i].bid <= 0.0) continue;
      if(t[i].bid > alto)  alto  = t[i].bid;
      if(t[i].bid < baixo) baixo = t[i].bid;
     }
   if(ult > prim) dir =  1;
   else if(ult < prim) dir = -1;
   double rng = alto - baixo;
   if(rng > 0.0) corpo = 100.0 * MathAbs(ult - prim) / rng;
  }

//+------------------------------------------------------------------+
//| O FUNIL COMPLETO                                                 |
//| retorno: 1 = entra | 0 = espera | -1 = bloqueado                 |
//+------------------------------------------------------------------+
int AvaliarFunil(int &dir, double &slPts, double &tpPts)
  {
   dir = 0; slPts = 0.0; tpPts = 0.0;
   g_spread = SpreadPontos();

   //--- ETAPA 1 ----------------------------------------------------
   int mA = VotoMacro(0, InpMacroA);
   int mB = VotoMacro(1, InpMacroB);
   if(mA == 0 || mB == 0 || mA != mB)
     {
      g_motivo = StringFormat("1 MACRO: %s %+d / %s %+d",
                              NomeTF(InpMacroA), mA, NomeTF(InpMacroB), mB);
      return ET_BLOQUEADO;
     }

   //--- ETAPA 2 ----------------------------------------------------
   int dA = VotoDirecao(0, InpDirA);
   int dB = VotoDirecao(1, InpDirB);
   if(dA != mA || dB != mA)
     {
      g_motivo = StringFormat("2 DIRECAO: %s %+d / %s %+d (macro %+d)",
                              NomeTF(InpDirA), dA, NomeTF(InpDirB), dB, mA);
      return ET_BLOQUEADO;
     }

   dir = mA;

   //--- ETAPA 3 ----------------------------------------------------
   g_atrPts = Ler(hAtrM1, 0, 1) / Ponto();
   if(g_atrPts <= 0.0)
     {
      g_motivo = "3 ESPACO: ATR indisponivel";
      return ET_BLOQUEADO;
     }

   double abre = iOpen(_Symbol, _Period, 0);
   double preco = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                            : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(abre <= 0.0 || preco <= 0.0)
     {
      g_motivo = "3 ESPACO: preco indisponivel";
      return ET_BLOQUEADO;
     }

   double aFavor = (preco - abre) * dir / Ponto();
   double contra = (abre - preco) * dir / Ponto();
   g_consumido = MathMax(0.0, aFavor);
   g_restante  = MathMax(0.0, g_atrPts - g_consumido);

   if(contra > 0.60 * g_atrPts)
     {
      g_motivo = StringFormat("3 ESPACO: INVERSO (contra %.0f de %.0f pts)", contra, g_atrPts);
      return ET_ESPERA;
     }
   if(g_consumido > 1.50 * g_atrPts)
     {
      g_motivo = StringFormat("3 ESPACO: ESTICADO (consumido %.0f de %.0f pts)", g_consumido, g_atrPts);
      return ET_ESPERA;
     }
   if(g_restante < InpFolgaSpread * (double)g_spread)
     {
      g_motivo = StringFormat("3 ESPACO: restam %.0f pts < %.0f (%.1fx spread %d)",
                              g_restante, InpFolgaSpread * g_spread, InpFolgaSpread, g_spread);
      return ET_ESPERA;
     }

   //--- ETAPA 4 ----------------------------------------------------
   if(InpExigirMicro)
     {
      int md = 0; double mc = 0.0; int mt = 0;
      Micro10s(md, mc, mt);
      if(mt < InpMinTicks || md != dir || mc < InpCorpoMin)
        {
         g_motivo = StringFormat("4 GATILHO: 10s dir %+d corpo %.0f%% ticks %d", md, mc, mt);
         return ET_ESPERA;
        }
     }

   //--- geometria --------------------------------------------------
   slPts = MathMax((double)InpSlMinPts, InpSlAtr * g_atrPts);
   tpPts = MathMax((double)InpTpMinPts, InpTpAtr * g_atrPts);

   //--- o alvo tem de pagar o spread com folga
   if(tpPts < 8.0 * (double)g_spread)
     {
      g_motivo = StringFormat("GEOMETRIA: alvo %.0f pts < 8x spread (%d)", tpPts, g_spread);
      return ET_BLOQUEADO;
     }

   g_motivo = StringFormat("ENTRA: restam %.0f | SL %.0f | TP %.0f | spread %d",
                           g_restante, slPts, tpPts, g_spread);
   return ET_ENTRA;
  }

//+------------------------------------------------------------------+
//| gates de execucao                                                |
//+------------------------------------------------------------------+
bool GatesOk()
  {
   if(!TerminalInfoInteger(TERMINAL_CONNECTED))     { g_motivo = "terminal desconectado"; return false; }
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) { g_motivo = "terminal sem permissao";  return false; }
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))           { g_motivo = "EA sem permissao";        return false; }
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))   { g_motivo = "conta sem trade";         return false; }
   if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))    { g_motivo = "conta sem EA";            return false; }
   if((ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_DISABLED)
                                                    { g_motivo = "simbolo desabilitado";    return false; }
   if(InpMaxSpreadPts > 0 && g_spread > InpMaxSpreadPts)
                                                    { g_motivo = StringFormat("spread %d > %d", g_spread, InpMaxSpreadPts); return false; }
   if(PerdaDiaEstourou())                           { g_motivo = "limite de perda do dia";  return false; }
   if(ContarPosicoes() >= InpMaxPos)                { g_motivo = "max posicoes";            return false; }
   return true;
  }

//+------------------------------------------------------------------+
//| registro                                                          |
//+------------------------------------------------------------------+
void LogCsv(const string linha)
  {
   if(!InpLogCsv) return;
   int fh = FileOpen(InpCsvNome, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(fh == INVALID_HANDLE) return;
   if(FileSize(fh) == 0)
      FileWrite(fh, "hora;dir;lote;sl_pts;tp_pts;spread;atr_pts;consumido;restante;resultado");
      //--- (cabecalho gravado acima, uma linha)
   FileSeek(fh, 0, SEEK_END);
   FileWrite(fh, linha);
   FileClose(fh);
  }

//+------------------------------------------------------------------+
//| abrir                                                            |
//+------------------------------------------------------------------+
bool Abrir(const int dir, const double slPts, const double tpPts)
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(dir > 0 && ask <= 0.0) return false;
   if(dir < 0 && bid <= 0.0) return false;

   double lote = LotePorRisco(slPts);
   if(lote <= 0.0) { g_motivo = "lote invalido"; return false; }

   double sl, tp;
   if(dir > 0)
     {
      sl = NormPreco(ask - slPts * Ponto());
      tp = NormPreco(ask + tpPts * Ponto());
     }
   else
     {
      sl = NormPreco(bid + slPts * Ponto());
      tp = NormPreco(bid - tpPts * Ponto());
     }

   bool ok = (dir > 0) ? trade.Buy(lote, _Symbol, 0.0, sl, tp, InpComentario)
                       : trade.Sell(lote, _Symbol, 0.0, sl, tp, InpComentario);

   if(ok)
     {
      g_abertura   = TimeCurrent();
      g_beFeito    = false;
      g_slPtsAberto = slPts;
      g_ultimaOrdem = TimeCurrent();
      g_ordensHoje++;
      if(InpLogOrdens)
         PrintFormat("FUNIL OK %s lote=%.2f SL=%.0fpts TP=%.0fpts spread=%d",
                     dir > 0 ? "BUY" : "SELL", lote, slPts, tpPts, g_spread);
     }
   else
     {
      g_motivo = StringFormat("recusa %d: %s", (int)trade.ResultRetcode(), trade.ResultComment());
      if(InpLogOrdens) PrintFormat("FUNIL FALHOU rc=%d %s",
                                   (int)trade.ResultRetcode(), trade.ResultComment());
     }
   return ok;
  }

//+------------------------------------------------------------------+
//| gestao da posicao aberta                                         |
//+------------------------------------------------------------------+
void GerirPosicao()
  {
   if(!TemPosicao()) return;

   ENUM_POSITION_TYPE tp   = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   double  entrada = PositionGetDouble(POSITION_PRICE_OPEN);
   double  slAtual = PositionGetDouble(POSITION_SL);
   double  tpAtual = PositionGetDouble(POSITION_TP);
   double  bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double  ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   bool    compra = (tp == POSITION_TYPE_BUY);

   //--- stop por tempo
   if(InpMaxMinutos > 0 && g_abertura > 0 &&
      (TimeCurrent() - g_abertura) >= InpMaxMinutos * 60)
     {
      if(trade.PositionClose(g_ticket))
        {
         if(InpLogOrdens) Print("FUNIL FECHOU POR TEMPO");
         g_ticket = 0;
         return;
        }
     }

   //--- breakeven
   if(InpBreakeven && !g_beFeito && g_slPtsAberto > 0.0)
     {
      double lucroPts = compra ? (bid - entrada) / Ponto() : (entrada - ask) / Ponto();
      if(lucroPts >= InpBEatR * g_slPtsAberto)
        {
         double be = NormPreco(entrada);
         bool melhora = compra ? (slAtual <= 0.0 || be > slAtual)
                               : (slAtual <= 0.0 || be < slAtual);
         if(melhora && trade.PositionModify(g_ticket, be, tpAtual))
           {
            g_beFeito = true;
            if(InpLogOrdens) PrintFormat("FUNIL BREAKEVEN em %.*f",
                                         (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS), be);
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| painel                                                           |
//+------------------------------------------------------------------+
void Painel()
  {
   if(!InpPainel) return;
   string linha1 = StringFormat("FUNIL_EA V1 | %s %s | %s",
                                _Symbol, EnumToString((ENUM_TIMEFRAMES)_Period),
                                g_ultimoEstado == ET_ENTRA ? "== ENTRA ==" :
                                (g_ultimoEstado == ET_ESPERA ? "espera" : "bloqueado"));
   string linha2 = StringFormat("spread %d pts | ATR M1 %.0f pts | consumido %.0f | restante %.0f",
                                g_spread, g_atrPts, g_consumido, g_restante);
   string linha3 = StringFormat("risco %.2f%% (%.2f USD) | pos %d/%d | ordens hoje %d | resultado hoje %.2f",
                                InpRiscoPct,
                                AccountInfoDouble(ACCOUNT_BALANCE) * InpRiscoPct / 100.0,
                                ContarPosicoes(), InpMaxPos, g_ordensHoje, ResultadoHoje());
   Comment(linha1 + "\n" + linha2 + "\n" + linha3 + "\n-> " + g_motivo);
  }

//+------------------------------------------------------------------+
//| OnInit                                                            |
//+------------------------------------------------------------------+
int OnInit()
  {
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetMarginMode();

   hMacroMA[0] = iMA(_Symbol, InpMacroA, InpMacroMA, 0, MODE_EMA, PRICE_CLOSE);
   hMacroMA[1] = iMA(_Symbol, InpMacroB, InpMacroMA, 0, MODE_EMA, PRICE_CLOSE);

   hBol[0] = iBands(_Symbol, InpDirA, InpBolPeriod, 0, InpBolDev, PRICE_CLOSE);
   hBol[1] = iBands(_Symbol, InpDirB, InpBolPeriod, 0, InpBolDev, PRICE_CLOSE);

   hMaF[0] = iMA(_Symbol, InpDirA, InpMaRapida, 0, MODE_EMA, PRICE_CLOSE);
   hMaF[1] = iMA(_Symbol, InpDirB, InpMaRapida, 0, MODE_EMA, PRICE_CLOSE);
   hMaS[0] = iMA(_Symbol, InpDirA, InpMaLenta,  0, MODE_EMA, PRICE_CLOSE);
   hMaS[1] = iMA(_Symbol, InpDirB, InpMaLenta,  0, MODE_EMA, PRICE_CLOSE);

   hMacd[0] = iMACD(_Symbol, InpDirA, InpMacdFast, InpMacdSlow, InpMacdSignal, PRICE_CLOSE);
   hMacd[1] = iMACD(_Symbol, InpDirB, InpMacdFast, InpMacdSlow, InpMacdSignal, PRICE_CLOSE);

   hAtrM1 = iATR(_Symbol, PERIOD_M1, InpAtrPeriodo);

   for(int i = 0; i < 2; i++)
      if(hMacroMA[i] == INVALID_HANDLE || hBol[i] == INVALID_HANDLE ||
         hMaF[i] == INVALID_HANDLE || hMaS[i] == INVALID_HANDLE ||
         hMacd[i] == INVALID_HANDLE)
        {
         Print("FUNIL: falha ao criar handles, indice ", i);
         return INIT_FAILED;
        }
   if(hAtrM1 == INVALID_HANDLE) { Print("FUNIL: falha no ATR"); return INIT_FAILED; }

   if(InpRiscoPct <= 0.0 || InpRiscoPct > 5.0)
     { Print("FUNIL: InpRiscoPct deve ficar entre 0 e 5"); return INIT_PARAMETERS_INCORRECT; }
   if(InpMaxPos < 1)
     { Print("FUNIL: InpMaxPos deve ser >= 1"); return INIT_PARAMETERS_INCORRECT; }
   if(InpFolgaSpread <= 0.0)
     { Print("FUNIL: InpFolgaSpread deve ser > 0"); return INIT_PARAMETERS_INCORRECT; }
   if(InpTpMinPts < 1 || InpSlMinPts < 1)
     { Print("FUNIL: pisos de TP/SL devem ser > 0"); return INIT_PARAMETERS_INCORRECT; }

   PrintFormat("FUNIL_EA_V1 | %s | risco %.2f%% | maxpos %d | maxspread %d | SLmin %d | TPmin %d | micro %s",
               _Symbol, InpRiscoPct, InpMaxPos, InpMaxSpreadPts,
               InpSlMinPts, InpTpMinPts, InpExigirMicro ? "ON" : "OFF");
   Print("FUNIL_EA_V1 | implementacao MetaTrader Assistant | sem martingale, sem grid, toda ordem com stop");
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| OnDeinit                                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   for(int i = 0; i < 2; i++)
     {
      if(hMacroMA[i] != INVALID_HANDLE) IndicatorRelease(hMacroMA[i]);
      if(hBol[i]     != INVALID_HANDLE) IndicatorRelease(hBol[i]);
      if(hMaF[i]     != INVALID_HANDLE) IndicatorRelease(hMaF[i]);
      if(hMaS[i]     != INVALID_HANDLE) IndicatorRelease(hMaS[i]);
      if(hMacd[i]    != INVALID_HANDLE) IndicatorRelease(hMacd[i]);
     }
   if(hAtrM1 != INVALID_HANDLE) IndicatorRelease(hAtrM1);
   Comment("");
   PrintFormat("FUNIL_EA_V1 encerrado. motivo=%d | ordens hoje=%d | resultado hoje=%.2f",
               reason, g_ordensHoje, ResultadoHoje());
  }

//+------------------------------------------------------------------+
//| OnTick                                                            |
//+------------------------------------------------------------------+
void OnTick()
  {
   GerirPosicao();

   int dir = 0;
   double slPts = 0.0, tpPts = 0.0;
   int estado = AvaliarFunil(dir, slPts, tpPts);
   g_direcao = dir;

   if(estado == ET_ENTRA)
     {
      g_ultimoEstado = ET_ENTRA;
      if(GatesOk())
        {
         //--- evita duas ordens no mesmo candle M1
         //--- evita duas ordens em menos de 45 segundos
         if((TimeCurrent() - g_ultimaOrdem) >= 45)
           {
            if(Abrir(dir, slPts, tpPts))
               LogCsv(StringFormat("%s;%s;%.2f;%.0f;%.0f;%d;%.0f;%.0f;%.0f;aberta",
                                   TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS),
                                   dir > 0 ? "BUY" : "SELL",
                                   LotePorRisco(slPts), slPts, tpPts, g_spread,
                                   g_atrPts, g_consumido, g_restante));
           }
        }
     }
   else
     {
      if(estado != g_ultimoEstado && InpLogOrdens)
         PrintFormat("FUNIL %s | %s", estado == ET_ESPERA ? "ESPERA" : "BLOQUEADO", g_motivo);
      g_ultimoEstado = estado;
     }

   Painel();
  }
//+------------------------------------------------------------------+
