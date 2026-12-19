//+------------------------------------------------------------------+
//|                                          MT_PrimeiroCandle.mqh   |
//|   MetaTreidar - Motor do "1o CANDLE" da abertura                 |
//|                                                                  |
//|   Ideia: todo comeco de mercado/sessao tem "brecada". Nao opera  |
//|   enquanto o 1o candle forma. Quando o 1o candle de referencia   |
//|   (ex.: M15) fecha, ele vira a FAIXA. O gatilho e o FECHAMENTO   |
//|   de um candle menor (ex.: M5) fora da faixa. Score 0..6.        |
//+------------------------------------------------------------------+
#ifndef MT_PRIMEIRO_CANDLE_MQH
#define MT_PRIMEIRO_CANDLE_MQH

enum ENUM_FC_MODO
  {
   FC_HORA   = 0,   // Cada nova barra do TF macro (ex.: cada H1)
   FC_SESSAO = 1    // Horarios de abertura da lista (UTC)
  };

enum ENUM_FC_ESTADO
  {
   FC_FORA = 0,     // Fora da janela / mercado fechado
   FC_FORMANDO,     // 1o candle formando: NAO OPERAR
   FC_ARMADO,       // 1o candle fechou: aguardando rompimento
   FC_COMPRA,       // Fechamento acima da faixa
   FC_VENDA,        // Fechamento abaixo da faixa
   FC_FALSO,        // Rompeu e voltou para dentro
   FC_SEM_DADOS     // Historico ainda carregando
  };

struct FCConfig
  {
   ENUM_FC_MODO    modo;
   int             gmt;        // fuso do servidor (GMT+X)
   string          sessoes;    // "00:00,08:00,13:30" (UTC)
   ENUM_TIMEFRAMES tfMacro;    // H1
   ENUM_TIMEFRAMES tfRef;      // M15 (1o candle de referencia)
   ENUM_TIMEFRAMES tfGat;      // M5  (gatilho)
   double          corpoMin;   // % minimo do corpo do candle de referencia
   double          tp1R;
   double          tp2R;
   int             janelaMin;  // validade da abertura (modo sessao), em minutos
  };

struct FCCandle
  {
   bool     ok;
   bool     fechado;
   datetime t;
   double   o, h, l, c;
   double   corpo;          // corpo em % do range
   int      dir;            // +1 alta, -1 baixa, 0 doji
  };

struct FCResultado
  {
   datetime       T0;
   FCCandle       macro, ref, gat;
   ENUM_FC_ESTADO estado;
   int            dir;
   int            score;     // 0..6
   datetime       tBreak;    // abertura do candle que rompeu
   double         faixaH, faixaL;
   double         entrada, stop, tp1, tp2;
   double         preco;
  };

//+------------------------------------------------------------------+
string FC_TF(const ENUM_TIMEFRAMES tf)
  {
   string s = EnumToString(tf);
   StringReplace(s, "PERIOD_", "");
   return s;
  }

string FC_TxtEstado(const ENUM_FC_ESTADO e)
  {
   switch(e)
     {
      case FC_FORMANDO:  return "FORMANDO 1o CANDLE - NAO OPERAR";
      case FC_ARMADO:    return "ARMADO - AGUARDANDO ROMPIMENTO";
      case FC_COMPRA:    return "COMPRA CONFIRMADA";
      case FC_VENDA:     return "VENDA CONFIRMADA";
      case FC_FALSO:     return "FALSO ROMPIMENTO - AGUARDE";
      case FC_SEM_DADOS: return "CARREGANDO HISTORICO...";
      default:           break;
     }
   return "FORA DA JANELA / MERCADO FECHADO";
  }

int FC_MinDia(const string s)
  {
   string x = s;
   StringTrimLeft(x);
   StringTrimRight(x);
   int p = StringFind(x, ":");
   if(p < 0)
      return 0;
   return (int)StringToInteger(StringSubstr(x, 0, p)) * 60 + (int)StringToInteger(StringSubstr(x, p + 1));
  }

//+------------------------------------------------------------------+
//| Lista as ultimas aberturas (mais nova primeiro)                  |
//+------------------------------------------------------------------+
int FC_Aberturas(const string sym, const FCConfig &cfg, const int qtd, datetime &out[])
  {
   ArrayResize(out, 0);
   datetime now = TimeCurrent();

   if(cfg.modo == FC_HORA)
     {
      for(int i = 0; i < qtd; i++)
        {
         datetime t = iTime(sym, cfg.tfMacro, i);
         if(t == 0)
            break;
         int n = ArraySize(out);
         ArrayResize(out, n + 1);
         out[n] = t;
        }
      return ArraySize(out);
     }

   string parts[];
   int np = StringSplit(cfg.sessoes, ',', parts);
   datetime d0 = iTime(sym, PERIOD_D1, 0);
   if(np < 1 || d0 == 0)
      return 0;

   datetime all[];
   for(int d = 0; d < 30; d++)
     {
      datetime base = d0 - (datetime)d * 86400;
      for(int k = 0; k < np; k++)
        {
         datetime t = base + (datetime)((FC_MinDia(parts[k]) + cfg.gmt * 60) * 60);
         if(t > now)
            continue;
         MqlDateTime mt;
         TimeToStruct(t, mt);
         if(mt.day_of_week == 0 || mt.day_of_week == 6)
            continue;
         int n = ArraySize(all);
         ArrayResize(all, n + 1);
         all[n] = t;
        }
     }
   ArraySort(all);
   for(int i = ArraySize(all) - 1; i >= 0 && ArraySize(out) < qtd; i--)
     {
      int n = ArraySize(out);
      ArrayResize(out, n + 1);
      out[n] = all[i];
     }
   return ArraySize(out);
  }

//+------------------------------------------------------------------+
//| Candle de um TF que ABRE exatamente em T0                        |
//+------------------------------------------------------------------+
bool FC_Candle(const string sym, const ENUM_TIMEFRAMES tf, const datetime T0, FCCandle &c)
  {
   ZeroMemory(c);
   int ps = PeriodSeconds(tf);
   MqlRates r[];
   int n = CopyRates(sym, tf, T0, T0 + ps - 1, r);
   if(n < 1 || r[0].time != T0)
      return false;
   c.ok      = true;
   c.t       = r[0].time;
   c.o       = r[0].open;
   c.h       = r[0].high;
   c.l       = r[0].low;
   c.c       = r[0].close;
   c.fechado = (TimeCurrent() >= T0 + ps);
   double rg = c.h - c.l;
   c.corpo   = (rg > 0.0) ? MathAbs(c.c - c.o) / rg * 100.0 : 0.0;
   c.dir     = (c.c > c.o) ? 1 : ((c.c < c.o) ? -1 : 0);
   return true;
  }

//+------------------------------------------------------------------+
//| Analise completa de UMA abertura                                 |
//|  fim = abertura seguinte (0 = ate agora)                         |
//+------------------------------------------------------------------+
bool FC_Analisar(const string sym, const FCConfig &cfg, const datetime T0, const datetime fim,
                 const bool checaJanela, FCResultado &R)
  {
   ZeroMemory(R);
   R.T0 = T0;
   R.estado = FC_FORA;
   if(T0 <= 0)
      return false;
   datetime now = TimeCurrent();

   if(checaJanela)
     {
      long jan = (cfg.modo == FC_HORA) ? (long)PeriodSeconds(cfg.tfMacro) * 2 : (long)cfg.janelaMin * 60;
      if((long)(now - T0) > jan)
         return false;
     }

   FC_Candle(sym, cfg.tfMacro, T0, R.macro);
   if(!FC_Candle(sym, cfg.tfRef, T0, R.ref))
     {
      R.estado = FC_SEM_DADOS;
      return false;
     }
   FC_Candle(sym, cfg.tfGat, T0, R.gat);

   R.faixaH = R.ref.h;
   R.faixaL = R.ref.l;
   R.preco  = SymbolInfoDouble(sym, SYMBOL_BID);

   if(!R.ref.fechado)
     {
      R.estado = FC_FORMANDO;
      return true;
     }

   R.estado = FC_ARMADO;
   R.dir    = R.ref.dir;

   //--- candles do gatilho depois do fechamento do 1o candle de referencia
   int psG = PeriodSeconds(cfg.tfGat);
   datetime ini  = T0 + PeriodSeconds(cfg.tfRef);
   datetime stop = now;
   if(fim > 0 && fim - 1 < now)
      stop = fim - 1;
   if(stop <= ini)
      return true;

   MqlRates g[];
   int n = CopyRates(sym, cfg.tfGat, ini, stop, g);
   if(n < 1)
      return true;

   int dirB = 0, iB = -1, iLast = -1;
   for(int i = 0; i < n; i++)
     {
      if(g[i].time + psG > now)
         break;                       // ainda formando
      iLast = i;
      if(dirB == 0)
        {
         if(g[i].close > R.faixaH)      { dirB = 1;  iB = i; }
         else if(g[i].close < R.faixaL) { dirB = -1; iB = i; }
        }
     }
   if(dirB == 0 || iLast < 0)
      return true;

   R.dir    = dirB;
   R.tBreak = g[iB].time;

   double lastC = g[iLast].close;
   bool dentro  = (lastC <= R.faixaH && lastC >= R.faixaL);
   bool contra  = (dirB > 0 && lastC < R.faixaL) || (dirB < 0 && lastC > R.faixaH);
   if(dentro || contra)
      R.estado = FC_FALSO;
   else
      R.estado = (dirB > 0) ? FC_COMPRA : FC_VENDA;

   //--- niveis
   R.entrada = g[iB].close;
   R.stop    = (dirB > 0) ? R.faixaL : R.faixaH;
   double risco = MathAbs(R.entrada - R.stop);
   R.tp1 = R.entrada + dirB * risco * cfg.tp1R;
   R.tp2 = R.entrada + dirB * risco * cfg.tp2R;

   //--- score 0..6
   int sc = 0;
   if(R.ref.corpo >= cfg.corpoMin)                              sc++;   // 1o candle com corpo
   if(R.ref.dir == dirB)                                        sc++;   // 1o candle a favor
   if(R.gat.ok && R.gat.fechado && R.gat.dir == dirB)           sc++;   // 1o candle do gatilho a favor
   double refMacro = R.macro.ok ? R.macro.o : iOpen(sym, PERIOD_D1, 0);
   if((dirB > 0 && lastC > refMacro) || (dirB < 0 && lastC < refMacro))
                                                                sc++;   // macro (H1 / dia) a favor
   double rgB = g[iB].high - g[iB].low;
   double cpB = (rgB > 0.0) ? MathAbs(g[iB].close - g[iB].open) / rgB * 100.0 : 0.0;
   if(cpB >= 50.0)                                              sc++;   // candle de rompimento forte
   if((long)(g[iB].time - ini) <= (long)psG * 6)                sc++;   // rompimento "fresco"
   R.score = sc;
   return true;
  }

#endif
