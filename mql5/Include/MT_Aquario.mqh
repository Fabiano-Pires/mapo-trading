//+------------------------------------------------------------------+
//|                                                    MT_Aquario.mqh |
//|         Biblioteca visual "Aquario" - MetaTreidar / Fabiano       |
//|                                                                   |
//|  Paleta + helpers de desenho usados por:                          |
//|    META_CHART_GRID_HUB*.mq5                                       |
//|    FELIPE_AMORIM_SMC_PRO_V4.mq5                                   |
//|    PRIMEIRO_CANDLE_PRO.mq5                                        |
//|                                                                   |
//|  Todos os objetos usam o prefixo informado pelo programa, por isso |
//|  AQ_Apaga(prefixo) nunca remove objetos de outro expert.          |
//+------------------------------------------------------------------+
#ifndef MT_AQUARIO_MQH
#define MT_AQUARIO_MQH

//--- PALETA (macros: podem ser usadas como valor padrao de parametro)
#define AQ_BG      C'8,12,20'
#define AQ_PANEL   C'14,20,30'
#define AQ_PANEL2  C'20,28,40'
#define AQ_BORDER  C'36,48,66'
#define AQ_MUT     C'124,140,162'
#define AQ_TXT     C'226,234,244'
#define AQ_GOLD    C'232,182,76'
#define AQ_GOLD_T  C'52,40,14'
#define AQ_CYAN    C'96,200,230'
#define AQ_CYAN_T  C'12,40,52'
#define AQ_UP      C'54,200,130'
#define AQ_UP_T    C'12,46,32'
#define AQ_DN      C'228,84,92'
#define AQ_DN_T    C'50,16,20'
#define AQ_ORANGE  C'236,150,60'
#define AQ_BLUE    C'92,150,235'

//--- UTILITARIOS ----------------------------------------------------
// Mistura "c" com o fundo do painel. k=0 -> fundo puro, k=1 -> cor pura.
color AQ_Mix(const color c, const double k)
  {
   double t = MathMax(0.0, MathMin(1.0, k));
   int r1 = (int)(c & 0xFF),        g1 = (int)((c >> 8) & 0xFF),   b1 = (int)((c >> 16) & 0xFF);
   int r2 = (int)(AQ_BG & 0xFF),    g2 = (int)((AQ_BG >> 8) & 0xFF), b2 = (int)((AQ_BG >> 16) & 0xFF);
   int r  = (int)(r1 * t + r2 * (1.0 - t));
   int g  = (int)(g1 * t + g2 * (1.0 - t));
   int b  = (int)(b1 * t + b2 * (1.0 - t));
   return (color)(r | (g << 8) | (b << 16));
  }

//--- APAGA TUDO QUE COMECA COM O PREFIXO ----------------------------
void AQ_Apaga(const string prefixo)
  {
   if(StringLen(prefixo) == 0)
      return;
   ObjectsDeleteAll(0, prefixo, 0, -1);
  }

//--- CARD (retangulo de fundo) --------------------------------------
void AQ_Card(const string nome, const int x, const int y, const int w, const int h,
             const color bg, const color borda)
  {
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nome, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nome, OBJPROP_XSIZE, MathMax(1, w));
   ObjectSetInteger(0, nome, OBJPROP_YSIZE, MathMax(1, h));
   ObjectSetInteger(0, nome, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nome, OBJPROP_BORDER_COLOR, borda);
   ObjectSetInteger(0, nome, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, nome, OBJPROP_BACK, false);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nome, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nome, OBJPROP_ZORDER, 0);
  }

//--- LABEL (texto de painel) ----------------------------------------
void AQ_Label(const string nome, const int x, const int y, const string txt,
              const color c, const int fs = 8)
  {
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nome, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nome, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, nome, OBJPROP_TEXT, txt);
   ObjectSetString(0, nome, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, nome, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nome, OBJPROP_ZORDER, 60);
  }

//--- BOTAO (plano, sem relevo) --------------------------------------
void AQ_Botao(const string nome, const int x, const int y, const int w, const int h,
              const string txt, const color bg, const color fg = clrWhite, const int fs = 8)
  {
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, nome, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nome, OBJPROP_XSIZE, MathMax(8, w));
   ObjectSetInteger(0, nome, OBJPROP_YSIZE, MathMax(8, h));
   ObjectSetString(0, nome, OBJPROP_TEXT, txt);
   ObjectSetString(0, nome, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, nome, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, nome, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nome, OBJPROP_BORDER_COLOR, AQ_BORDER);
   ObjectSetInteger(0, nome, OBJPROP_BACK, false);
   ObjectSetInteger(0, nome, OBJPROP_STATE, false);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nome, OBJPROP_ZORDER, 50);
  }

//--- ATUALIZA TEXTO / COR DE UM OBJETO EXISTENTE ---------------------
void AQ_Set(const string nome, const string txt, const color fg = clrNONE, const color bg = clrNONE)
  {
   if(ObjectFind(0, nome) < 0)
      return;
   ObjectSetString(0, nome, OBJPROP_TEXT, txt);
   if(fg != clrNONE)
      ObjectSetInteger(0, nome, OBJPROP_COLOR, fg);
   if(bg != clrNONE)
      ObjectSetInteger(0, nome, OBJPROP_BGCOLOR, bg);
  }

//--- LINHA DE TENDENCIA (nivel / projecao) --------------------------
void AQ_Lin(const string nome, const datetime t1, const double p1, const datetime t2, const double p2,
            const color c, const ENUM_LINE_STYLE st = STYLE_SOLID, const int w = 1)
  {
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_TREND, 0, t1, p1, t2, p2);
   ObjectMove(0, nome, 0, t1, p1);
   ObjectMove(0, nome, 1, t2, p2);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nome, OBJPROP_STYLE, st);
   ObjectSetInteger(0, nome, OBJPROP_WIDTH, MathMax(1, w));
   ObjectSetInteger(0, nome, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nome, OBJPROP_RAY_LEFT, false);
   ObjectSetInteger(0, nome, OBJPROP_BACK, true);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
  }

//--- RETANGULO (zona / risco-retorno) -------------------------------
void AQ_Ret(const string nome, const datetime t1, const double p1, const datetime t2, const double p2,
            const color c, const bool fill, const ENUM_LINE_STYLE st = STYLE_SOLID, const int w = 1)
  {
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
   ObjectMove(0, nome, 0, t1, p1);
   ObjectMove(0, nome, 1, t2, p2);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nome, OBJPROP_FILL, fill);
   ObjectSetInteger(0, nome, OBJPROP_STYLE, st);
   ObjectSetInteger(0, nome, OBJPROP_WIDTH, MathMax(1, w));
   ObjectSetInteger(0, nome, OBJPROP_BACK, true);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
  }

//--- TEXTO NO GRAFICO (ancorado em tempo/preco) ---------------------
void AQ_Txt(const string nome, const datetime t, const double p, const string txt,
            const color c, const ENUM_ANCHOR_POINT anchor = ANCHOR_LEFT, const int fs = 8)
  {
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_TEXT, 0, t, p);
   ObjectMove(0, nome, 0, t, p);
   ObjectSetString(0, nome, OBJPROP_TEXT, txt);
   ObjectSetString(0, nome, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, nome, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nome, OBJPROP_ANCHOR, anchor);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
  }

//--- SETA DE ENTRADA ------------------------------------------------
void AQ_Seta(const string nome, const ENUM_OBJECT tipo, const datetime t, const double p, const color c)
  {
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, tipo, 0, t, p);
   ObjectMove(0, nome, 0, t, p);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nome, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
  }

#endif // MT_AQUARIO_MQH
//+------------------------------------------------------------------+
