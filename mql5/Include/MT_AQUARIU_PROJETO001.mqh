//+------------------------------------------------------------------+
//|                                        MT_AQUARIU_PROJETO001.mqh |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
//+------------------------------------------------------------------+
//|                                                  MT_Aquario.mqh  |
//|   MetaTreidar - paleta "Aquario" + helpers de desenho (MT5)      |
//|   Usado por: Grid Hub V2, Primeiro Candle PRO, SMC PRO V4        |
//+------------------------------------------------------------------+
#ifndef MT_AQUARIO_MQH
#define MT_AQUARIO_MQH

//--- PALETA (mesma dos HTMLs de broadcast) ---------------------------
#define AQ_BG       C'7,11,20'
#define AQ_PANEL    C'13,20,36'
#define AQ_PANEL2   C'22,32,54'
#define AQ_BORDER   C'30,41,59'
#define AQ_TXT      C'241,245,249'
#define AQ_MUT      C'148,163,184'
#define AQ_UP       C'34,197,94'
#define AQ_DN       C'239,68,68'
#define AQ_GOLD     C'251,191,36'
#define AQ_CYAN     C'34,211,238'
#define AQ_BLUE     C'96,165,250'
#define AQ_ORANGE   C'251,146,60'
//--- tons escuros para preenchimento (ficam atras dos candles) -------
#define AQ_UP_T     C'11,46,28'
#define AQ_DN_T     C'58,19,22'
#define AQ_GOLD_T   C'52,42,10'
#define AQ_CYAN_T   C'10,44,54'

//+------------------------------------------------------------------+
//| Cores                                                            |
//+------------------------------------------------------------------+
color AQ_Mix(const color c, const double f)
  {
   uint u = (uint)c;
   int r = (int)MathMin(255.0, (u & 0xFF) * f);
   int g = (int)MathMin(255.0, ((u >> 8) & 0xFF) * f);
   int b = (int)MathMin(255.0, ((u >> 16) & 0xFF) * f);
   return (color)(r | (g << 8) | (b << 16));
  }

void AQ_Apaga(const string prefixo)
  {
   ObjectsDeleteAll(0, prefixo);
  }

//+------------------------------------------------------------------+
//| Objetos ancorados em PRECO/TEMPO (dentro do grafico)             |
//+------------------------------------------------------------------+
void AQ_Ret(const string nm, const datetime t1, const double p1, const datetime t2, const double p2,
            const color c, const bool fill, const ENUM_LINE_STYLE st = STYLE_SOLID, const int w = 1)
  {
   if(ObjectFind(0, nm) < 0)
      ObjectCreate(0, nm, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p1);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, st);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, w);
   ObjectSetInteger(0, nm, OBJPROP_FILL, fill);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void AQ_Lin(const string nm, const datetime t1, const double p1, const datetime t2, const double p2,
            const color c, const ENUM_LINE_STYLE st = STYLE_SOLID, const int w = 1)
  {
   if(ObjectFind(0, nm) < 0)
      ObjectCreate(0, nm, OBJ_TREND, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p1);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, st);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, w);
   ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void AQ_Txt(const string nm, const datetime t, const double p, const string txt, const color c,
            const ENUM_ANCHOR_POINT an = ANCHOR_LEFT, const int fs = 8)
  {
   if(ObjectFind(0, nm) < 0)
      ObjectCreate(0, nm, OBJ_TEXT, 0, t, p);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetString(0, nm, OBJPROP_FONT, "Segoe UI Semibold");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, an);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void AQ_Seta(const string nm, const ENUM_OBJECT tipo, const datetime t, const double p, const color c)
  {
   if(ObjectFind(0, nm) < 0)
      ObjectCreate(0, nm, tipo, 0, t, p);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

//+------------------------------------------------------------------+
//| Objetos ancorados na TELA (paineis, cartoes, botoes)             |
//+------------------------------------------------------------------+
void AQ_Card(const string nm, const int x, const int y, const int w, const int h,
             const color bg, const color borda)
  {
   if(ObjectFind(0, nm) < 0)
      ObjectCreate(0, nm, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nm, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nm, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nm, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, borda);
   ObjectSetInteger(0, nm, OBJPROP_BACK, false);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nm, OBJPROP_ZORDER, 100);
  }

void AQ_Label(const string nm, const int x, const int y, const string txt, const color c,
              const int fs = 9, const string fonte = "Consolas")
  {
   if(ObjectFind(0, nm) < 0)
      ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetString(0, nm, OBJPROP_FONT, fonte);
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nm, OBJPROP_ZORDER, 300);
  }

void AQ_Botao(const string nm, const int x, const int y, const int w, const int h, const string txt,
              const color bg, const color fg = AQ_TXT, const int fs = 8)
  {
   if(ObjectFind(0, nm) < 0)
      ObjectCreate(0, nm, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nm, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nm, OBJPROP_YSIZE, h);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, nm, OBJPROP_BORDER_COLOR, AQ_BORDER);
   ObjectSetInteger(0, nm, OBJPROP_STATE, false);
   ObjectSetInteger(0, nm, OBJPROP_BACK, false);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nm, OBJPROP_ZORDER, 300);
  }

// Atualiza texto / cor da fonte / cor do fundo de um label ou botao ja criado
void AQ_Set(const string nm, const string txt, const color fg = clrNONE, const color bg = clrNONE)
  {
   if(ObjectFind(0, nm) < 0)
      return;
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   if(fg != clrNONE)
      ObjectSetInteger(0, nm, OBJPROP_COLOR, fg);
   if(bg != clrNONE)
      ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bg);
  }

#endif