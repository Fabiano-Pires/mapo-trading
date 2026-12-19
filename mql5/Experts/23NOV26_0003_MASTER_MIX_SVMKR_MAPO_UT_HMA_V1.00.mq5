//+------------------------------------------------------------------+
//|                                 MASTER_MIX_SVMKR_MAPO_UT_HMA.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                              SVMKR_SUPER_EA.mq5  |
//|   SVMKR SUPER EA | UT + HMA + ORB + MAPO                          |
//|   Criado por Claude (Anthropic)                                   |
//+------------------------------------------------------------------+
//  REQUISITOS: compilar e deixar na pasta MQL5\Indicators os dois
//  indicadores que voce enviou, com estes nomes de arquivo:
//        UT_HMA_ORB.mex5   (compilado de UT_HMA_ORB.mq5)
//        MAPO_LuxAlgo.mex5 (compilado de MAPO_LuxAlgo.mq5)
//
//  COMO FUNCIONA
//   - O EA abre o UT_HMA_ORB no grafico principal (setas, HMA, candles)
//     e o MAPO em UMA JANELA ABAIXO do grafico, sincronizados.
//   - ENTRADA: seta do UT Bot (buffer 7 compra / 8 venda) numa barra
//     FECHADA + confirmacao do MAPO (histograma > 50 compra, < 50 venda).
//   - Se a seta aparece e o MAPO ainda nao confirmou, o EA espera ate
//     InpSignalBars barras pela confirmacao (sincronia).
//   - SL = trailing stop do UT Bot, TP = RR x distancia do SL,
//     trailing do SL acompanhando o UT Bot (opcional).
//   - Painel cockpit: X=40 da lateral, Y=30 do topo, secoes recolhiveis.
//+------------------------------------------------------------------+
#property copyright "SVMKR SUPER EA - criado por Claude (Anthropic)"
#property version   "1.00"
#property description "SVMKR SUPER EA | UT + HMA + ORB + MAPO - por Claude"

#include <Trade\Trade.mqh>

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input group "=== Indicadores (nomes dos arquivos) ==="
input string InpIndUT          = "UT_HMA_ORB";     // Arquivo do indicador UT/HMA/ORB
input string InpIndMAPO        = "MAPO_LuxAlgo";   // Arquivo do indicador MAPO
input bool   InpShowIndicators = true;             // Mostrar indicadores no grafico

input group "=== UT Bot + HMA + ORB ==="
input double InpUtKey          = 3.0;              // UT Key Value
input int    InpAtrPeriod      = 1;                // UT ATR Period
input bool   InpUseHeikinAshi  = false;            // Sinais em Heikin Ashi
input int    InpHmaPeriod      = 31;               // Hull MA Period
input bool   InpColorBars      = true;             // Colorir candles
input bool   InpShowArrows     = true;             // Mostrar setas
input string InpOrbSession     = "1010-1015";      // Sessao ORB (HHMM-HHMM)
input int    InpOrbMaxMinutes  = 5;                // ORB total time (min)

input group "=== MAPO ==="
input int    InpMapoMin        = 5;                // MAPO Minimum Length
input int    InpMapoMax        = 100;              // MAPO Maximum Length
input int    InpMapoSmooth     = 3;                // MAPO Smoothing

input group "=== Regras de entrada ==="
input bool   InpUseMapoFilter  = true;             // Exigir confirmacao MAPO
input double InpMapoLevel      = 50.0;             // Nivel central MAPO
input bool   InpUseHmaFilter   = false;            // Exigir cor da HMA a favor
input int    InpSignalBars     = 3;                // Barras de espera pela confirmacao
input bool   InpCloseOnOpposite= true;             // Fechar na seta oposta do UT
input int    InpMaxPositions   = 1;                // Max. posicoes do EA
input int    InpCooldownSec    = 300;              // Cooldown entre entradas (s)
input int    InpMaxSpread      = 0;                // Spread maximo (pontos, 0=off)
input bool   InpUseHours       = false;            // Filtrar horario (servidor)
input int    InpHourStart      = 8;                // Hora inicial
input int    InpHourEnd        = 20;               // Hora final

input group "=== Risco / Ordens ==="
input double InpLot            = 0.01;             // Lote fixo
input double InpRiskPercent    = 0.0;              // Risco % do saldo (0 = lote fixo)
input double InpMaxLot         = 1.0;              // Lote maximo
input bool   InpUseTP          = true;             // Usar Take Profit
input double InpRR             = 1.5;              // TP = RR x distancia do SL
input bool   InpTrailUT        = true;             // SL acompanha o trailing do UT
input double InpDailyLossPct   = 0.0;              // Limite perda diaria % (0=off)
input long   InpMagic          = 4733618;          // Magic number
input int    InpSlippage       = 30;               // Slippage (pontos)

input group "=== Painel (cockpit) ==="
input int    InpPanelX         = 40;               // Distancia da lateral (X)
input int    InpPanelY         = 30;               // Distancia do topo (Y)

//+------------------------------------------------------------------+
//| Globais                                                          |
//+------------------------------------------------------------------+
CTrade   trade;
int      hUT   = INVALID_HANDLE;
int      hMAPO = INVALID_HANDLE;

const string P = "SVMKR_";
const int    W = 330;
const int    HN = 44;          // barras do mini histograma
const int    HH = 60;          // altura do mini histograma

bool     g_auto      = true;
bool     g_pause     = false;
bool     g_dayLimit  = false;
bool     g_colMain   = false;
bool     g_colStatus = false;
bool     g_colHist   = false;
bool     g_colClock  = false;
bool     g_colCtl    = false;

datetime g_lastBar     = 0;
datetime g_lastSigTime = 0;
datetime g_lastTrade   = 0;
bool     g_firstRun    = true;
string   g_sigText     = "AGUARDANDO";
datetime g_lastCloseTime = 0; // <-- ADICIONE ESTA LINHA AQUI


double   g_peak        = 0.0;
datetime g_dayStamp    = 0;
double   g_closedToday = 0.0;
datetime g_lastHist    = 0;

int      g_histTop = 0;
int      g_histX   = 0;

//+------------------------------------------------------------------+
//| Utilidades                                                       |
//+------------------------------------------------------------------+
bool Valid(const double v)
{
   return(MathIsValidNumber(v) && v != EMPTY_VALUE && MathAbs(v) < 1e300);
}

double Buf(const int h, const int b, const int shift)
{
   double a[1];
   if(h == INVALID_HANDLE) return(EMPTY_VALUE);
   if(CopyBuffer(h, b, shift, 1, a) != 1) return(EMPTY_VALUE);
   return(a[0]);
}

int CountPositions()
{
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      n++;
   }
   return(n);
}

double Floating()
{
   double p = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      p += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
   return(p);
}

double ClosedToday()
{
   datetime ds = iTime(_Symbol, PERIOD_D1, 0);
   if(!HistorySelect(ds, TimeCurrent() + 86400)) return(g_closedToday);
   double p = 0.0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
   {
      ulong tk = HistoryDealGetTicket(i);
      if(tk == 0) continue;
      if(HistoryDealGetInteger(tk, DEAL_MAGIC) != InpMagic) continue;
      if(HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
      long e = HistoryDealGetInteger(tk, DEAL_ENTRY);
      if(e != DEAL_ENTRY_OUT && e != DEAL_ENTRY_INOUT && e != DEAL_ENTRY_OUT_BY) continue;
      p += HistoryDealGetDouble(tk, DEAL_PROFIT) + HistoryDealGetDouble(tk, DEAL_SWAP)
         + HistoryDealGetDouble(tk, DEAL_COMMISSION);
   }
   return(p);
}

void CloseAll(const int onlyDir = 0)   // 0 = todas, 1 = so compras, -1 = so vendas
{
   bool closedSomething = false;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      long type = PositionGetInteger(POSITION_TYPE);
      if(onlyDir == 1  && type != POSITION_TYPE_BUY)  continue;
      if(onlyDir == -1 && type != POSITION_TYPE_SELL) continue;
      
      if(trade.PositionClose(tk))
         closedSomething = true;
   }
   
   // Se fechou alguma coisa, registra o tempo para evitar reentrada imediata
   if(closedSomething)
      g_lastCloseTime = TimeCurrent();
}
//+------------------------------------------------------------------+
//| Horarios de mercado (DST aproximado a nivel de dia)              |
//+------------------------------------------------------------------+
int DaysIn(const int y, const int m)
{
   int d[] = {31,28,31,30,31,30,31,31,30,31,30,31};
   if(m == 2 && ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0)) return(29);
   return(d[m - 1]);
}

int DowOf(const int y, const int m, const int d)
{
   MqlDateTime s;
   s.year = y; s.mon = m; s.day = d; s.hour = 0; s.min = 0; s.sec = 0;
   datetime t = StructToTime(s);
   TimeToStruct(t, s);
   return(s.day_of_week);
}

int NthSun(const int y, const int m, const int n)
{
   int d1 = DowOf(y, m, 1);
   int f  = 1 + (7 - d1) % 7;
   return(f + 7 * (n - 1));
}

int LastSun(const int y, const int m)
{
   int dim = DaysIn(y, m);
   return(dim - DowOf(y, m, dim));
}

bool DstUS(const datetime g)
{
   MqlDateTime s; TimeToStruct(g, s);
   if(s.mon > 3 && s.mon < 11) return(true);
   if(s.mon == 3)  return(s.day >= NthSun(s.year, 3, 2));
   if(s.mon == 11) return(s.day <  NthSun(s.year, 11, 1));
   return(false);
}

bool DstEU(const datetime g)
{
   MqlDateTime s; TimeToStruct(g, s);
   if(s.mon > 3 && s.mon < 10) return(true);
   if(s.mon == 3)  return(s.day >= LastSun(s.year, 3));
   if(s.mon == 10) return(s.day <  LastSun(s.year, 10));
   return(false);
}

bool DstAU(const datetime g)   // hemisferio sul
{
   MqlDateTime s; TimeToStruct(g, s);
   if(s.mon >= 11 || s.mon <= 3) return(true);
   if(s.mon == 10) return(s.day >= NthSun(s.year, 10, 1));
   if(s.mon == 4)  return(s.day <  NthSun(s.year, 4, 1));
   return(false);
}

// retorna hora local da cidade; open = sessao aberta
datetime CityTime(const int city, const datetime g, bool &open)
{
   datetime lt = g;
   int a = 8, b = 17;
   switch(city)
   {
      case 0: lt = g + 9 * 3600;                          a = 9;  b = 18; break; // Toquio
      case 1: lt = g + (DstEU(g) ? 3600 : 0);             a = 8;  b = 17; break; // Londres
      case 2: lt = g - (DstUS(g) ? 4 : 5) * 3600;         a = 8;  b = 17; break; // Nova York
      case 3: lt = g + (DstAU(g) ? 11 : 10) * 3600;       a = 10; b = 16; break; // Sydney
   }
   MqlDateTime s; TimeToStruct(lt, s);
   open = (s.day_of_week >= 1 && s.day_of_week <= 5 && s.hour >= a && s.hour < b);
   return(lt);
}

//+------------------------------------------------------------------+
//| Primitivas de objeto                                             |
//+------------------------------------------------------------------+
void Rect(const string n, const int x, const int y, const int w, const int h,
          const color bg, const color bd)
{
   ObjectCreate(0, n, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, n, OBJPROP_COLOR, bd);
   ObjectSetInteger(0, n, OBJPROP_BACK, false);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
}

void Lbl(const string n, const int x, const int y, const string txt,
         const color c, const int sz = 9, const string font = "Segoe UI")
{
   ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);
   ObjectSetString(0, n, OBJPROP_FONT, font);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, sz);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
}

void Btn(const string n, const int x, const int y, const int w, const int h,
         const string txt, const color bg, const color fg, const int sz = 9)
{
   ObjectCreate(0, n, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);
   ObjectSetString(0, n, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, sz);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, n, OBJPROP_BORDER_COLOR, C'70,85,105');
   ObjectSetInteger(0, n, OBJPROP_STATE, false);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
}

void SetT(const string n, const string txt, const color c)
{
   if(ObjectFind(0, n) < 0) return;
   ObjectSetString(0, n, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
}

void SecBtn(const string n, const string title, const bool collapsed, const int x, const int y)
{
   Btn(n, x + 6, y, W - 12, 22, (collapsed ? "[+]  " : "[-]  ") + title,
       C'28,36,50', C'170,200,230', 8);
}

//+------------------------------------------------------------------+
//| Construcao do painel                                             |
//+------------------------------------------------------------------+
void BuildPanel()
{
   ObjectsDeleteAll(0, P);
   const int x = InpPanelX;
   int y = InpPanelY;

   Rect(P + "bg", x, y, W, 40, C'16,20,28', C'70,85,110');
   Rect(P + "hd", x, y, W, 28, C'24,32,46', C'70,85,110');
   Lbl(P + "title", x + 10, y + 5, "SVMKR SUPER EA  |  UT + HMA + ORB + MAPO", clrWhite, 9);
   Btn(P + "b_main", x + W - 30, y + 3, 24, 22, g_colMain ? "+" : "-", C'40,50,70', clrWhite, 10);
   y += 32;

   if(!g_colMain)
   {
      //--- STATUS
      SecBtn(P + "b_sec1", "STATUS", g_colStatus, x, y);
      y += 26;
      if(!g_colStatus)
      {
         Lbl(P + "st1", x + 12, y,      "", clrWhite);
         Lbl(P + "st2", x + 12, y + 18, "", clrWhite);
         Lbl(P + "st3", x + 12, y + 36, "", clrWhite);
         Lbl(P + "st4", x + 12, y + 54, "", clrWhite);
         Lbl(P + "st5", x + 12, y + 72, "", clrWhite);
         Lbl(P + "st6", x + 12, y + 90, "", clrSilver, 8);
         y += 112;
      }

      //--- HISTOGRAMA MAPO
      SecBtn(P + "b_sec2", "MAPO HISTOGRAM", g_colHist, x, y);
      y += 26;
      if(!g_colHist)
      {
         Lbl(P + "hl", x + 12, y, "MAPO HISTOGRAM  |  80 / 50 / 20", C'200,210,225', 8);
         Lbl(P + "hv", x + W - 60, y, "--", clrAqua, 8);
         y += 18;
         g_histTop = y;
         g_histX   = x + 12;
         Rect(P + "hbox", x + 10, y, W - 20, HH + 4, C'10,13,19', C'80,90,110');
         // linhas 80 / 50 / 20
         int y80 = y + 2 + (int)(HH * 0.20);
         int y50 = y + 2 + (int)(HH * 0.50);
         int y20 = y + 2 + (int)(HH * 0.80);
         Rect(P + "l80", x + 11, y80, W - 22, 1, C'60,70,85', C'60,70,85');
         Rect(P + "l50", x + 11, y50, W - 22, 1, C'110,120,140', C'110,120,140');
         Rect(P + "l20", x + 11, y20, W - 22, 1, C'60,70,85', C'60,70,85');
         for(int i = 0; i < HN; i++)
            Rect(P + "hb" + IntegerToString(i), g_histX + i * 7, y50, 6, 1, C'0,160,150', C'0,160,150');
         y += HH + 10;
      }

      //--- RELOGIOS
      SecBtn(P + "b_sec3", "RELOGIOS / SESSOES", g_colClock, x, y);
      y += 26;
      if(!g_colClock)
      {
         Lbl(P + "c_srv", x + 12,  y,      "", clrWhite, 8);
         Lbl(P + "c_loc", x + 170, y,      "", clrWhite, 8);
         Lbl(P + "c_gmt", x + 12,  y + 16, "", clrSilver, 8);
         Lbl(P + "c_bar", x + 170, y + 16, "", clrGold, 8);
         Lbl(P + "c_tok", x + 12,  y + 36, "", clrGray, 8);
         Lbl(P + "c_lon", x + 170, y + 36, "", clrGray, 8);
         Lbl(P + "c_ny",  x + 12,  y + 52, "", clrGray, 8);
         Lbl(P + "c_syd", x + 170, y + 52, "", clrGray, 8);
         y += 74;
      }

      //--- CONTROLES
      SecBtn(P + "b_sec4", "CONTROLES", g_colCtl, x, y);
      y += 26;
      if(!g_colCtl)
      {
         Btn(P + "b_buy",   x + 10,  y, 72, 24, "BUY",   C'20,120,40', clrWhite);
         Btn(P + "b_sell",  x + 88,  y, 72, 24, "SELL",  C'160,30,30', clrWhite);
         Btn(P + "b_pause", x + 166, y, 72, 24, g_pause ? "RESUME" : "PAUSE",
             g_pause ? C'190,120,0' : C'45,55,75', clrWhite);
         Btn(P + "b_stop",  x + 244, y, 72, 24, "STOP",  C'120,20,20', clrWhite);
         y += 30;
         Btn(P + "b_close", x + 10,  y, 150, 24, "CLOSE EA", C'45,55,75', clrWhite);
         Btn(P + "b_auto",  x + 166, y, 150, 24, g_auto ? "AUTO ON" : "AUTO OFF",
             g_auto ? C'20,120,60' : C'110,40,40', clrWhite);
         y += 32;
      }

      //--- RODAPE
      Lbl(P + "ft1", x + 12, y, "Magic: " + IntegerToString(InpMagic) + " | Cooldown: " +
          IntegerToString(InpCooldownSec) + "s", clrSilver, 8);
      Lbl(P + "ft2", x + 12, y + 15, "SVMKR SUPER EA  -  criado por Claude (Anthropic)", C'120,150,200', 8);
      y += 36;
   }

   ObjectSetInteger(0, P + "bg", OBJPROP_YSIZE, y - InpPanelY);
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Atualizacao do painel                                            |
//+------------------------------------------------------------------+
void UpdateStatus()
{
   const double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   const double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   const double fl  = Floating();

   MqlDateTime now; TimeToStruct(TimeCurrent(), now);
   datetime dstamp = iTime(_Symbol, PERIOD_D1, 0);
   if(dstamp != g_dayStamp) { g_dayStamp = dstamp; g_peak = eq; g_dayLimit = false; }
   if(eq > g_peak) g_peak = eq;
   const double dd = (g_peak > 0.0) ? (g_peak - eq) / g_peak * 100.0 : 0.0;

   if(TimeCurrent() - g_lastHist >= 3)
   {
      g_closedToday = ClosedToday();
      g_lastHist = TimeCurrent();
   }
   const double dayRes   = g_closedToday + fl;
   const double dayStart = bal - g_closedToday;
   const double dayPct   = (dayStart > 0.0) ? dayRes / dayStart * 100.0 : 0.0;
   if(InpDailyLossPct > 0.0 && dayPct <= -InpDailyLossPct) g_dayLimit = true;

   const double mapo = Buf(hMAPO, 1, 0);
   const int    npos = CountPositions();
   const double utp  = Buf(hUT, 12, 0);
   const double hmac = Buf(hUT, 6, 1);
   const long   spr  = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   long cd = InpCooldownSec - (long)(TimeCurrent() - g_lastTrade);
   if(cd < 0 || g_lastTrade == 0) cd = 0;

   const color cfl = (fl >= 0.0) ? C'60,200,90' : C'240,90,90';
   const color cdy = (dayPct >= 0.0) ? C'60,200,90' : C'240,90,90';

   SetT(P + "st1", StringFormat("Balance: %.2f   Equity: %.2f", bal, eq), clrWhite);
   SetT(P + "st2", StringFormat("Flutuante: %.2f   DD: %.2f%%", fl, dd), cfl);
   SetT(P + "st3", StringFormat("Resultado do dia: %.2f%%   MAPO: %s", dayPct,
        Valid(mapo) ? DoubleToString(mapo, 1) : "--"), cdy);

   string at; color ac;
   if(!g_auto)          { at = "AUTOMATICO DESLIGADO"; ac = C'240,90,90'; }
   else if(g_dayLimit)  { at = "LIMITE DIARIO ATINGIDO"; ac = C'240,90,90'; }
   else if(g_pause)     { at = "AUTOMATICO PAUSADO"; ac = C'240,170,40'; }
   else                 { at = "AUTOMATICO ATIVO"; ac = C'60,200,90'; }
   SetT(P + "st4", at, ac);

   SetT(P + "st5", "Sinal: " + g_sigText + "   |   Posicoes EA: " + IntegerToString(npos), clrWhite);
   SetT(P + "st6", StringFormat("UT: %s | HMA: %s | Spread: %d | CD: %ds",
        Valid(utp) ? (utp > 0 ? "ALTA" : (utp < 0 ? "BAIXA" : "NEUTRO")) : "--",
        Valid(hmac) ? (hmac == 0.0 ? "SOBE" : "DESCE") : "--",
        (int)spr, (int)cd), clrSilver);
}

void UpdateHist()
{
   if(ObjectFind(0, P + "hbox") < 0) return;
   double a[];
   ArraySetAsSeries(a, false);
   int n = CopyBuffer(hMAPO, 1, 0, HN, a);
   if(n <= 0) return;

   const int y50 = g_histTop + 2 + (int)(HH * 0.50);
   for(int i = 0; i < HN; i++)
   {
      string nm = P + "hb" + IntegerToString(i);
      int j = i - (HN - n);
      int top = y50, hgt = 1;
      color c = C'60,70,85';
      if(j >= 0 && Valid(a[j]))
      {
         double v = MathMax(0.0, MathMin(100.0, a[j]));
         int yv = g_histTop + 2 + (int)((100.0 - v) / 100.0 * HH);
         if(v >= InpMapoLevel) { top = yv; hgt = MathMax(1, y50 - yv); c = C'0,170,160'; }
         else                  { top = y50; hgt = MathMax(1, yv - y50); c = C'235,80,60'; }
      }
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, top);
      ObjectSetInteger(0, nm, OBJPROP_YSIZE, hgt);
      ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, c);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   }
   double cur = Buf(hMAPO, 1, 0);
   if(Valid(cur))
      SetT(P + "hv", DoubleToString(cur, 1), (cur >= InpMapoLevel) ? C'0,200,190' : C'240,100,80');
}

string HMS(const long secs)
{
   long s = MathMax(0, secs);
   return(StringFormat("%02d:%02d:%02d", (int)(s / 3600), (int)((s % 3600) / 60), (int)(s % 60)));
}

void UpdateClocks()
{
   if(ObjectFind(0, P + "c_srv") < 0) return;
   datetime gmt = TimeGMT();
   SetT(P + "c_srv", "Servidor: " + TimeToString(TimeCurrent(), TIME_SECONDS), clrWhite);
   SetT(P + "c_loc", "Local: " + TimeToString(TimeLocal(), TIME_SECONDS), clrWhite);
   SetT(P + "c_gmt", "GMT: " + TimeToString(gmt, TIME_SECONDS), clrSilver);
   long left = (long)iTime(_Symbol, _Period, 0) + PeriodSeconds(_Period) - (long)TimeCurrent();
   SetT(P + "c_bar", "Fecha candle: " + HMS(left), clrGold);

   string names[4] = {"TOQUIO", "LONDRES", "N.YORK", "SYDNEY"};
   string ids[4]   = {"c_tok", "c_lon", "c_ny", "c_syd"};
   for(int i = 0; i < 4; i++)
   {
      bool op;
      datetime lt = CityTime(i, gmt, op);
      SetT(P + ids[i], names[i] + " " + TimeToString(lt, TIME_MINUTES) + (op ? "  ABERTA" : "  fechada"),
           op ? C'60,200,90' : C'120,125,140');
   }
}

void UpdateAll()
{
   UpdateStatus();
   UpdateHist();
   UpdateClocks();
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Indicadores no grafico                                           |
//+------------------------------------------------------------------+
void RemoveInd(const string shortName)
{
   for(int w = (int)ChartGetInteger(0, CHART_WINDOWS_TOTAL) - 1; w >= 0; w--)
      for(int i = ChartIndicatorsTotal(0, w) - 1; i >= 0; i--)
      {
         string nm = ChartIndicatorName(0, w, i);
         if(nm == shortName)
            ChartIndicatorDelete(0, w, nm);
      }
}

//+------------------------------------------------------------------+
//| Ordens                                                           |
//+------------------------------------------------------------------+
double MinStopDist()
{
   double lvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double frz = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   double spr = (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   return((MathMax(lvl, frz) + spr + 5.0) * _Point);
}

double CalcLot(const double dist)
{
   double lot = InpLot;
   if(InpRiskPercent > 0.0 && dist > 0.0)
   {
      double money = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiskPercent / 100.0;
      double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
      if(tv <= 0.0) tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      if(tv > 0.0 && ts > 0.0)
      {
         double lossPerLot = dist / ts * tv;
         if(lossPerLot > 0.0) lot = money / lossPerLot;
      }
   }
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stp  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stp > 0.0) lot = MathFloor(lot / stp + 1e-9) * stp;
   lot = MathMax(minL, MathMin(MathMin(maxL, InpMaxLot), lot));
   return(NormalizeDouble(lot, 2));
}

bool OpenTrade(const int dir, const string why)
{
   const double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   const double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   const double price = (dir > 0) ? ask : bid;
   const double minD = MinStopDist();

   double trail = Buf(hUT, 11, 1);
   double dist = Valid(trail) ? MathAbs(price - trail) : 0.0;
   bool wrongSide = Valid(trail) && ((dir > 0 && trail >= price) || (dir < 0 && trail <= price));
   if(!Valid(trail) || wrongSide || dist < minD)
   {
      double atr = Buf(hUT, 13, 1);
      dist = Valid(atr) ? atr * InpUtKey : 0.0;
   }
   dist = MathMax(dist, minD * 1.2);

   double sl = (dir > 0) ? price - dist : price + dist;
   double tp = 0.0;
   if(InpUseTP) tp = (dir > 0) ? price + dist * InpRR : price - dist * InpRR;
   sl = NormalizeDouble(sl, _Digits);
   if(tp > 0.0) tp = NormalizeDouble(tp, _Digits);

   double lot = CalcLot(dist);

   double margin = 0.0;
   if(OrderCalcMargin(dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, lot, price, margin))
      if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
      {
         Print("SVMKR: margem insuficiente para ", lot, " lotes.");
         return(false);
      }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   bool ok = (dir > 0) ? trade.Buy(lot, _Symbol, 0.0, sl, tp, "SVMKR " + why)
                       : trade.Sell(lot, _Symbol, 0.0, sl, tp, "SVMKR " + why);
   if(ok) g_lastTrade = TimeCurrent();
   else   Print("SVMKR: falha na ordem. Retcode=", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
   return(ok);
}

void TrailPositions()
{
   if(!InpTrailUT) return;
   double trail = Buf(hUT, 11, 1);
   if(!Valid(trail)) return;
   trail = NormalizeDouble(trail, _Digits);
   const double minD = MinStopDist();
   const double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   const double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      long type = PositionGetInteger(POSITION_TYPE);
      double sl = PositionGetDouble(POSITION_SL);
      double tp = PositionGetDouble(POSITION_TP);
      if(type == POSITION_TYPE_BUY)
      {
         if((sl == 0.0 || trail > sl) && trail < bid - minD)
            trade.PositionModify(tk, trail, tp);
      }
      else
      {
         if((sl == 0.0 || trail < sl) && trail > ask + minD)
            trade.PositionModify(tk, trail, tp);
      }
   }
}

//+------------------------------------------------------------------+
//| Logica de sinais (executada 1x por barra, sinais em barra fechada)|
//+------------------------------------------------------------------+
bool HourOk()
{
   if(!InpUseHours) return(true);
   MqlDateTime s; TimeToStruct(TimeCurrent(), s);
   if(InpHourStart <= InpHourEnd) return(s.hour >= InpHourStart && s.hour < InpHourEnd);
   return(s.hour >= InpHourStart || s.hour < InpHourEnd);
}

void OnNewBar()
{
   TrailPositions();

   //--- setas brutas do UT na barra fechada
   const double b1 = Buf(hUT, 7, 1);
   const double s1 = Buf(hUT, 8, 1);
   const bool rawBuy  = Valid(b1);
   const bool rawSell = Valid(s1);

   // Fecha na direção oposta, mas com proteção de tempo
   if(InpCloseOnOpposite)
   {
      if(rawBuy && CountPositions() > 0) 
      {
         bool hasSell = false;
         for(int i = PositionsTotal() - 1; i >= 0; i--) {
            if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_SELL && 
               PositionGetString(POSITION_SYMBOL) == _Symbol && 
               PositionGetInteger(POSITION_MAGIC) == InpMagic) hasSell = true;
         }
         if(hasSell) CloseAll(-1);
      }
      
      if(rawSell && CountPositions() > 0)
      {
         bool hasBuy = false;
         for(int i = PositionsTotal() - 1; i >= 0; i--) {
            if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY && 
               PositionGetString(POSITION_SYMBOL) == _Symbol && 
               PositionGetInteger(POSITION_MAGIC) == InpMagic) hasBuy = true;
         }
         if(hasBuy) CloseAll(1);
      }
   }

   //--- procura seta ainda nao utilizada dentro da janela de espera
   int      dir = 0;
   datetime sigBar = 0;
   for(int s = 1; s <= MathMax(1, InpSignalBars); s++)
   {
      datetime bt = iTime(_Symbol, _Period, s);
      if(bt <= g_lastSigTime) break;
      if(Valid(Buf(hUT, 7, s))) { dir = 1;  sigBar = bt; break; }
      if(Valid(Buf(hUT, 8, s))) { dir = -1; sigBar = bt; break; }
   }

   if(dir == 0) { g_sigText = "AGUARDANDO"; return; }

   //--- confirmacao MAPO (histograma na barra fechada)
   bool ok = true;
   if(InpUseMapoFilter)
   {
      double m = Buf(hMAPO, 1, 1);
      if(!Valid(m)) ok = false;
      else if(dir > 0 && m <= InpMapoLevel) ok = false;
      else if(dir < 0 && m >= InpMapoLevel) ok = false;
   }
   if(ok && InpUseHmaFilter)
   {
      double hc = Buf(hUT, 6, 1);
      if(!Valid(hc)) ok = false;
      else if(dir > 0 && hc != 0.0) ok = false;
      else if(dir < 0 && hc != 1.0) ok = false;
   }

   if(!ok)
   {
      g_sigText = (dir > 0 ? "BUY (aguard. MAPO)" : "SELL (aguard. MAPO)");
      return;
   }
   g_sigText = (dir > 0 ? "COMPRA" : "VENDA");

   //--- trava de execucao (COM PROTEÇÃO ANTI FLIP-FLOP)
   if(!g_auto || g_pause || g_dayLimit) return;
   if(!HourOk()) return;
   if(InpMaxSpread > 0 && SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > InpMaxSpread) return;
   
   // Proteção: Não entra se passou menos de InpCooldownSec desde o último fechamento OU abertura
   long timeSinceLastAction = TimeCurrent() - MathMax(g_lastTrade, g_lastCloseTime);
   if(timeSinceLastAction < InpCooldownSec) 
   {
      g_sigText += " (Cooldown)";
      return;
   }
   
   if(CountPositions() >= InpMaxPositions) return;

   if(OpenTrade(dir, dir > 0 ? "UT+MAPO BUY" : "UT+MAPO SELL"))
   {
      g_lastSigTime = sigBar;
      g_lastTrade = TimeCurrent(); 
   }
}
//+------------------------------------------------------------------+
//| Eventos                                                          |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- cria os handles (parametros na ordem dos inputs dos indicadores)
   hUT = iCustom(_Symbol, _Period, InpIndUT,
                 InpUtKey, InpAtrPeriod, InpUseHeikinAshi, InpHmaPeriod,
                 InpColorBars, InpShowArrows, InpOrbSession, InpOrbMaxMinutes);
   hMAPO = iCustom(_Symbol, _Period, InpIndMAPO,
                   InpMapoMin, InpMapoMax, InpMapoSmooth, true, PRICE_CLOSE);

   if(hUT == INVALID_HANDLE || hMAPO == INVALID_HANDLE)
   {
      Alert("SVMKR SUPER EA: nao consegui carregar os indicadores '", InpIndUT, "' e/ou '",
            InpIndMAPO, "'. Compile-os e coloque em MQL5\\Indicators.");
      return(INIT_FAILED);
   }

   if(InpShowIndicators)
   {
      RemoveInd("UT Bot HMA ORB");     // evita duplicar se ja estiver no grafico
      RemoveInd("MAPO [LuxAlgo]");
      ChartIndicatorAdd(0, 0, hUT);
      int sub = (int)ChartGetInteger(0, CHART_WINDOWS_TOTAL);
      ChartIndicatorAdd(0, sub, hMAPO);   // MAPO em janela propria, abaixo do grafico
   }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);

   g_firstRun = true;
   g_lastBar  = 0;
   g_peak     = AccountInfoDouble(ACCOUNT_EQUITY);

   BuildPanel();
   EventSetTimer(1);
   UpdateAll();
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, P);
   if(InpShowIndicators)
   {
      RemoveInd("UT Bot HMA ORB");
      RemoveInd("MAPO [LuxAlgo]");
   }
   if(hUT   != INVALID_HANDLE) IndicatorRelease(hUT);
   if(hMAPO != INVALID_HANDLE) IndicatorRelease(hMAPO);
   ChartRedraw();
}

void OnTick()
{
   if(BarsCalculated(hUT) <= 0 || BarsCalculated(hMAPO) <= 0) return;

   datetime bt = iTime(_Symbol, _Period, 0);
   if(bt == g_lastBar) return;

   if(g_firstRun)
   {
      // ignora setas antigas que ja existiam quando o EA foi anexado
      g_lastSigTime = iTime(_Symbol, _Period, 1);
      g_firstRun = false;
   }
   g_lastBar = bt;
   OnNewBar();
}

void OnTimer()
{
   UpdateAll();
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   if(StringFind(sparam, P) != 0) return;

   if(ObjectFind(0, sparam) >= 0 && ObjectGetInteger(0, sparam, OBJPROP_TYPE) == OBJ_BUTTON)
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);

   if(sparam == P + "b_main")       { g_colMain   = !g_colMain;   BuildPanel(); }
   else if(sparam == P + "b_sec1")  { g_colStatus = !g_colStatus; BuildPanel(); }
   else if(sparam == P + "b_sec2")  { g_colHist   = !g_colHist;   BuildPanel(); }
   else if(sparam == P + "b_sec3")  { g_colClock  = !g_colClock;  BuildPanel(); }
   else if(sparam == P + "b_sec4")  { g_colCtl    = !g_colCtl;    BuildPanel(); }
   else if(sparam == P + "b_buy")   { OpenTrade(1,  "MANUAL BUY"); }
   else if(sparam == P + "b_sell")  { OpenTrade(-1, "MANUAL SELL"); }
   else if(sparam == P + "b_pause") { g_pause = !g_pause; BuildPanel(); }
   else if(sparam == P + "b_stop")  { CloseAll(); g_auto = false; BuildPanel(); }
   else if(sparam == P + "b_close") { CloseAll(); }
   else if(sparam == P + "b_auto")  { g_auto = !g_auto; if(g_auto) g_pause = false; BuildPanel(); }

   UpdateAll();
}
//+------------------------------------------------------------------+