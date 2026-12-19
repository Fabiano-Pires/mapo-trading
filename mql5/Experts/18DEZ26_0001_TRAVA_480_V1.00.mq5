//+------------------------------------------------------------------+
//|                                                    TRAVA_480.mq5 |
//|  Trava o lucro em DOLARES em QUALQUER posicao da conta.          |
//|  Nao abre e nao fecha nada: apenas aperta o Stop Loss.           |
//|                                                                  |
//|  Regra: arma em US$4,80 e trava os US$4,80.                      |
//|         a cada US$1 de lucro novo, a trava sobe US$0,50           |
//|         (50% do excedente acima do ponto de arma)                |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026"
#property link      "https://www.mql5.com"
#property version   "1.00"
#property description "Trava o lucro em dolares em qualquer posicao. Arma em US$4,80; sobe 50% de cada dolar novo. Nao abre nem fecha ordens."

#include <Trade/Trade.mqh>
CTrade trade;

//======================= ENTRADAS =========================
input group           "=== A TRAVA ==="
input double          InpArmaUSD        = 4.80;   // Arma e trava a partir de (USD)
input double          InpPassoPct       = 50.0;   // % de cada dolar novo que a trava sobe (50 = 0,50 por 1,00)
input bool            InpSoMelhora      = true;   // Nunca piora um stop que ja existe
input bool            InpSoProtegeLucro = true;   // So grava SL acima do preco de entrada

input group           "=== QUAIS POSICOES ==="
input bool            InpPegarTodas     = true;   // Pegar TODAS as posicoes da conta (qualquer magic)
input bool            InpPegarManuais   = true;   // Incluir posicoes sem numero magico (manuais)
input string          InpMagicsExtra    = "";     // Outros magics, separados por ponto e virgula (ex: 20261217;20260101)
input string          InpIgnorarMagics  = "";     // Magics que NAO devem ser tocados

input group           "=== VISUAL E LOG ==="
input bool            InpMostrarPainel  = true;   // Mostrar painel
input int             InpPainelX        = 8;      // X do painel
input int             InpPainelY        = 470;    // Y do painel
input bool            InpLogCSV         = true;   // Gravar log CSV
input bool            InpFundo          = true;   // Desenhar fundo atras do painel
input color           InpCorFundo       = C'22,22,26';  // Cor do fundo do painel
input bool            InpMostrarAlerta  = true;   // Avisar em destaque quando JA tem posicao neste ativo
input bool            InpDestacarEntradas = true; // Marcar no grafico o preco de entrada de cada posicao
input color           InpCorEntradaBuy  = clrLime;        // Cor da linha de entrada (compra)
input color           InpCorEntradaSell = clrTomato;      // Cor da linha de entrada (venda)

//======================= INFRA =========================
#define TV480_PFX "TV480_"

struct TvPos
{
   ulong  ticket;
   string sym;
   int    tipo;
   double pico;
   double trava;
   double ultimoSL;
};

TvPos gPos[];

//======================= UTIL =========================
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
   return lucro / 100.0;      // USD por ponto
}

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

bool ListaContem(const string lista, const long valor)
{
   if(lista == "") return false;
   string partes[];
   int n = StringSplit(lista, ';', partes);
   for(int i = 0; i < n; i++)
     {
      string s = partes[i];
      StringTrimLeft(s);
      StringTrimRight(s);
      if(s == "") continue;
      if((long)StringToInteger(s) == valor) return true;
     }
   return false;
}

bool GerenciaMagic(const long magic)
{
   if(ListaContem(InpIgnorarMagics, magic)) return false;
   if(InpPegarTodas)             return true;
   if(magic == 0)                return InpPegarManuais;
   if(ListaContem(InpMagicsExtra, magic)) return true;
   return false;
}

//======================= LOG =========================
void Log(const string evento, const string sym, const int tipo,
         const double lote, const double preco, const string motivo)
{
   if(!InpLogCSV) return;
   string nome = "TRAVA480_LOG.csv";
   int h = FileOpen(nome, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(h == INVALID_HANDLE) return;
   if(FileSize(h) == 0)
      FileWrite(h, "data", "evento", "ativo", "tipo", "lote", "preco", "motivo");
   FileWrite(h, TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), evento, sym,
             (tipo == (int)POSITION_TYPE_BUY ? "BUY" : "SELL"),
             DoubleToString(lote, 2), DoubleToString(preco, Dig(sym)), motivo);
   FileClose(h);
}

//======================= ESTADO =========================
int AchaPos(const ulong ticket)
{
   for(int i = 0; i < ArraySize(gPos); i++)
      if(gPos[i].ticket == ticket) return i;
   return -1;
}

void Sincroniza()
{
   for(int i = ArraySize(gPos) - 1; i >= 0; i--)
     {
      if(PositionSelectByTicket(gPos[i].ticket)) continue;
      for(int k = i; k < ArraySize(gPos) - 1; k++) gPos[k] = gPos[k + 1];
      ArrayResize(gPos, ArraySize(gPos) - 1);
     }

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      long magic = (long)PositionGetInteger(POSITION_MAGIC);
      if(!GerenciaMagic(magic)) continue;
      if(AchaPos(tk) >= 0) continue;

      TvPos p;
      p.ticket   = tk;
      p.sym      = PositionGetString(POSITION_SYMBOL);
      p.tipo     = (int)PositionGetInteger(POSITION_TYPE);
      p.pico     = 0.0;
      p.trava    = 0.0;
      p.ultimoSL = PositionGetDouble(POSITION_SL);
      int n = ArraySize(gPos);
      ArrayResize(gPos, n + 1);
      gPos[n] = p;
      Log("ADOTA", p.sym, p.tipo, PositionGetDouble(POSITION_VOLUME),
          PositionGetDouble(POSITION_PRICE_OPEN), "posicao sob vigilancia");
     }
}

//======================= TRAVA =========================
bool ModificaSL(const ulong ticket, const string sym, const double novoSL)
{
   if(!PositionSelectByTicket(ticket)) return false;
   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);
   req.action   = TRADE_ACTION_SLTP;
   req.symbol   = sym;
   req.position = ticket;
   req.sl       = NormalizeDouble(novoSL, Dig(sym));
   req.tp       = PositionGetDouble(POSITION_TP);
   if(!OrderSend(req, res))
     {
      Log("FALHA", sym, 0, 0.0, novoSL, StringFormat("OrderSend erro %d", GetLastError()));
      return false;
     }
   if(res.retcode != TRADE_RETCODE_DONE && res.retcode != TRADE_RETCODE_PLACED)
      Log("FALHA", sym, 0, 0.0, novoSL, StringFormat("retcode %d %s", (int)res.retcode, res.comment));
   return (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED);
}

void Vigia()
{
   Sincroniza();

   for(int i = 0; i < ArraySize(gPos); i++)
     {
      ulong tk = gPos[i].ticket;
      if(!PositionSelectByTicket(tk)) continue;

      string sym = PositionGetString(POSITION_SYMBOL);
      int    tipo = (int)PositionGetInteger(POSITION_TYPE);
      double vol  = PositionGetDouble(POSITION_VOLUME);
      double sl   = PositionGetDouble(POSITION_SL);
      double bid  = SymbolInfoDouble(sym, SYMBOL_BID);
      double ask  = SymbolInfoDouble(sym, SYMBOL_ASK);
      double pt   = Pt(sym);
      double entrada = PositionGetDouble(POSITION_PRICE_OPEN);

      double custos = 0.0;
      double net = NetUSD(tk, custos);
      if(net > gPos[i].pico) gPos[i].pico = net;

      //--- trava: so existe a partir do ponto de arma
      double trava = 0.0;
      if(gPos[i].pico >= InpArmaUSD)
        {
         double excedente = gPos[i].pico - InpArmaUSD;
         trava = InpArmaUSD + excedente * (InpPassoPct / 100.0);
        }
      gPos[i].trava = trava;

      if(trava <= 0.0) continue;          // ainda nao armou: nao mexe em nada

      double vp = ValorPorPonto(sym, tipo, vol);
      if(vp <= 0.0) continue;

      double precoAtual = (tipo == (int)POSITION_TYPE_BUY) ? bid : ask;
      double distPts = (net - trava) / vp;
      if(distPts < 0.0) distPts = 0.0;

      double novoSL = (tipo == (int)POSITION_TYPE_BUY) ? precoAtual - distPts * pt
                                                       : precoAtual + distPts * pt;

      int stops = (int)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL);
      double minD = (double)stops * pt;
      if(tipo == (int)POSITION_TYPE_BUY) novoSL = MathMin(novoSL, bid - minD);
      else                               novoSL = MathMax(novoSL, ask + minD);

      novoSL = NormalizeDouble(novoSL, Dig(sym));

      bool melhora = (tipo == (int)POSITION_TYPE_BUY) ? (novoSL > sl + pt * 0.5)
                                                      : (sl == 0.0 || novoSL < sl - pt * 0.5);
      bool protege = (tipo == (int)POSITION_TYPE_BUY) ? (novoSL > entrada) : (novoSL < entrada);

      if(InpSoMelhora && !melhora) continue;
      if(InpSoProtegeLucro && !protege) continue;

      if(ModificaSL(tk, sym, novoSL))
        {
         gPos[i].ultimoSL = novoSL;
         Log("TRAVA", sym, tipo, vol, novoSL,
             StringFormat("net=%.2f pico=%.2f trava=%.2f", net, gPos[i].pico, trava));
        }
     }
}

//======================= PAINEL =========================
void Painel()
{
   if(!InpMostrarPainel) return;
   string pfx = TV480_PFX + "L";
   int lin = 0;

   for(int i = 0; i < ArraySize(gPos); i++)
     {
      if(!PositionSelectByTicket(gPos[i].ticket)) continue;
      double custos = 0.0;
      double net = NetUSD(gPos[i].ticket, custos);
      string nm = pfx + IntegerToString(lin);
      if(ObjectFind(0, nm) < 0)
        {
         if(!ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0)) continue;
         ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nm, OBJPROP_ZORDER, 30);
         ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
         ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
        }
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, InpPainelX);
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, InpPainelY + lin * 12);
      ObjectSetString(0, nm, OBJPROP_TEXT,
         StringFormat("TRAVA480 %s net $%.2f pico $%.2f trava $%.2f (%s)",
                      gPos[i].sym, net, gPos[i].pico, gPos[i].trava,
                      (gPos[i].trava > 0.0 ? "ARMADA" : "aguardando")));
      ObjectSetInteger(0, nm, OBJPROP_COLOR, (net >= 0.0) ? clrLime : clrTomato);
      lin++;
     }

   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
     {
      string nmP = pfx + "X";
      if(ObjectFind(0, nmP) < 0)
        {
         ObjectCreate(0, nmP, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(0, nmP, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, nmP, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nmP, OBJPROP_ZORDER, 30);
         ObjectSetString(0, nmP, OBJPROP_FONT, "Consolas");
         ObjectSetInteger(0, nmP, OBJPROP_FONTSIZE, 8);
        }
      ObjectSetInteger(0, nmP, OBJPROP_XDISTANCE, InpPainelX);
      ObjectSetInteger(0, nmP, OBJPROP_YDISTANCE, InpPainelY + lin * 12);
      ObjectSetString(0, nmP, OBJPROP_TEXT, "<<< TRAVA480 SEM PERMISSAO (F7 > Comum) >>>");
      ObjectSetInteger(0, nmP, OBJPROP_COLOR, clrOrangeRed);
     }

   for(int i = lin; i < 8; i++)
     {
      string nm = pfx + IntegerToString(i);
      if(ObjectFind(0, nm) >= 0) ObjectSetString(0, nm, OBJPROP_TEXT, "");
     }
   ChartRedraw(0);
}

//======================= ALERTA E DESTAQUES =========================
void AlertaEDestaques()
  {
   //--- fundo atras do painel
   string bg = TV480_PFX + "BG";
   if(InpFundo)
     {
      if(ObjectFind(0, bg) < 0)
        {
         if(ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0))
           {
            ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
            ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, bg, OBJPROP_BACK, false);
            ObjectSetInteger(0, bg, OBJPROP_ZORDER, 1);
            ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, InpPainelX - 4);
            ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, InpPainelY - 22);
            ObjectSetInteger(0, bg, OBJPROP_XSIZE, 400);
            ObjectSetInteger(0, bg, OBJPROP_YSIZE, 132);
            ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, InpCorFundo);
            ObjectSetInteger(0, bg, OBJPROP_COLOR, InpCorFundo);
           }
        }
     }
   else if(ObjectFind(0, bg) >= 0) ObjectDelete(0, bg);

   //--- aviso: ja existe posicao NO ATIVO DESTE GRAFICO
   if(InpMostrarAlerta)
     {
      int qtd = 0;
      double lucro = 0.0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong tk = PositionGetTicket(i);
         if(tk == 0 || !PositionSelectByTicket(tk)) continue;
         if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
         qtd++;
         lucro += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
        }

      string nm = TV480_PFX + "ALERTA";
      if(ObjectFind(0, nm) < 0)
        {
         if(ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0))
           {
            ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
            ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, nm, OBJPROP_ZORDER, 40);
            ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
            ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 11);
           }
        }
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, InpPainelX);
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, InpPainelY - 20);
      if(qtd > 0)
        {
         ObjectSetString(0, nm, OBJPROP_TEXT,
            StringFormat("!!! JA TEM %d POSICAO EM %s (%.2f) !!! NAO CLIQUE DE NOVO", qtd, _Symbol, lucro));
         ObjectSetInteger(0, nm, OBJPROP_COLOR, clrOrangeRed);
        }
      else
        {
         ObjectSetString(0, nm, OBJPROP_TEXT, "-- sem posicao em " + _Symbol + " -- pode entrar --");
         ObjectSetInteger(0, nm, OBJPROP_COLOR, clrMediumSeaGreen);
        }
     }
   else if(ObjectFind(0, TV480_PFX + "ALERTA") >= 0) ObjectDelete(0, TV480_PFX + "ALERTA");

   //--- destaca o preco de entrada de cada posicao no grafico
   if(InpDestacarEntradas)
     {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong tk = PositionGetTicket(i);
         if(tk == 0 || !PositionSelectByTicket(tk)) continue;
         if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
         int    tipo = (int)PositionGetInteger(POSITION_TYPE);
         double prc  = PositionGetDouble(POSITION_PRICE_OPEN);
         string nm   = TV480_PFX + "ENT_" + IntegerToString((long)tk);
         if(ObjectFind(0, nm) < 0)
           {
            if(!ObjectCreate(0, nm, OBJ_HLINE, 0, 0, prc)) continue;
            ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, nm, OBJPROP_STYLE, STYLE_DOT);
            ObjectSetInteger(0, nm, OBJPROP_WIDTH, 2);
           }
         ObjectMove(0, nm, 0, 0, prc);
         ObjectSetInteger(0, nm, OBJPROP_COLOR,
            (tipo == (int)POSITION_TYPE_BUY) ? InpCorEntradaBuy : InpCorEntradaSell);
         ObjectSetString(0, nm, OBJPROP_TEXT,
            StringFormat("%s ENTRADA %s", (tipo == (int)POSITION_TYPE_BUY ? "BUY" : "SELL"),
                          DoubleToString(prc, Dig(_Symbol))));
        }
     }
   ChartRedraw(0);
  }

//======================= CICLO =========================
int OnInit()
  {
   EventSetTimer(1);
   PrintFormat("TRAVA480: iniciado. Arma em US$%.2f, sobe %.0f%% de cada dolar novo. Posicoes manuais: %s.",
               InpArmaUSD, InpPassoPct, (InpPegarManuais ? "SIM" : "NAO"));
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectsDeleteAll(0, TV480_PFX);
   ChartRedraw(0);
  }

void OnTick()
  {
   Vigia();
  }

void OnTimer()
  {
   Vigia();
   Painel();
   AlertaEDestaques();
  }
//+------------------------------------------------------------------+
