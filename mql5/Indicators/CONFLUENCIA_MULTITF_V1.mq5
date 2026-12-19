//+------------------------------------------------------------------+
//|                                     CONFLUENCIA_MULTITF_V1.mq5   |
//|                                                                  |
//|  PAINEL DE CONFLUENCIA: 8 ferramentas x 7 timeframes = 56 luzes.  |
//|  Nao opera: acende luzes, soma votos e publica um VEREDITO.       |
//|                                                                  |
//|  Ferramentas (linhas):                                            |
//|    TEND   - MA rapida x MA lenta + posicao do preco               |
//|    FORCA  - ADX / DI+ / DI-                                       |
//|    VWAP   - preco acima/abaixo do VWAP rolante                    |
//|    ATR    - termometro de volatilidade (expansao x compressao)    |
//|    RSI    - forca relativa direcional                             |
//|    LLHH   - estrutura HH/HL (alta) x LH/LL (baixa)                |
//|    FVG    - gap de valor justo (imbalance de 3 candles)           |
//|    CHOC   - change of character (rompimento contra a estrutura)   |
//|                                                                  |
//|  Timeframes (colunas): M1 M5 M15 H1 H4 D1 MN1 + TOTAL             |
//|  Extras: candle de 10 SEGUNDOS (micro) e publicacao do veredito   |
//|  em GlobalVariable para um EA consumir (automacao).               |
//+------------------------------------------------------------------+
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_color1  clrNONE
#property indicator_label1  "CFX"

#define TFTOTAL 7
#define FERR    8
#define COLS    8      // 7 timeframes + coluna TOTAL

//--- entrada ---------------------------------------------------------
input group             "=== PAINEL ==="
input int                InpX                = 12;
input int                InpY                = 24;
input int                InpFonte           = 9;

input group             "=== PARAMETROS DAS FERRAMENTAS ==="
input int                InpMArapida         = 9;      // MA rapida
input int                InpMAlenta           = 21;     // MA lenta
input int                InpRSIPeriodo       = 14;
input int                InpADXPeriodo       = 14;
input int                InpATRPeriodo       = 14;
input int                InpVwapBars         = 50;     // Barras do VWAP rolante
input int                InpPivoN            = 2;      // Barras de cada lado do pivo
input int                InpBarras          = 160;    // Historico copiado por TF
input double             InpAtrExpansao      = 1.20;   // ATR acima disso x media = expansao

input group             "=== VEREDITO ==="
input int                InpScoreMinimo      = 10;     // |score| minimo para sair de INCERTEZA
input double             InpTFPesoMenor      = 0.5;    // Peso dos TFs menores (M1/M5)
input bool               InpPublicar         = true;   // Gravar GlobalVariable + CSV
input string             InpCsvNome          = "CFX_SNAPSHOT.csv";

//--- cores -----------------------------------------------------------
input group             "=== CORES ==="
input color              InpCorCompra        = C'0,190,110';
input color              InpCorVenda         = C'210,55,70';
input color              InpCorNeutro        = C'70,78,92';
input color              InpCorFundo         = C'14,18,26';
input color              InpCorTexto         = clrWhiteSmoke;

//--- estados ---------------------------------------------------------
#define V_NEUTRO  0
#define V_COMPRA  1
#define V_VENDA  (-1)

//--- buffers ---------------------------------------------------------
double BufVazio[];

//--- handles por timeframe -------------------------------------------
int    hMAf[TFTOTAL];
int    hMAs[TFTOTAL];
int    hRSI[TFTOTAL];
int    hADX[TFTOTAL];
int    hATR[TFTOTAL];

//--- estado do painel ------------------------------------------------
int    g_voto[FERR][TFTOTAL];
double g_peso[TFTOTAL];
double g_score = 0.0;
double g_scoreMax = 1.0;
int    g_veredito = V_NEUTRO;
int    g_microDir = 0;
double g_microCorpo = 0.0;
int    g_microTicks = 0;
string g_ultimoErro = "";
bool   g_primeiro = true;

ENUM_TIMEFRAMES g_tfs[TFTOTAL];

//+------------------------------------------------------------------+
//| nomes                                                             |
//+------------------------------------------------------------------+
string NomeTF(const int i)
  {
   switch(i)
     {
      case 0: return "M1";
      case 1: return "M5";
      case 2: return "M15";
      case 3: return "H1";
      case 4: return "H4";
      case 5: return "D1";
      case 6: return "MN1";
     }
   return "?";
  }

string NomeFerr(const int f)
  {
   switch(f)
     {
      case 0: return "TEND";
      case 1: return "FORCA";
      case 2: return "VWAP";
      case 3: return "ATR";
      case 4: return "RSI";
      case 5: return "LLHH";
      case 6: return "FVG";
      case 7: return "CHOC";
     }
   return "?";
  }

//+------------------------------------------------------------------+
//| celula                                                            |
//+------------------------------------------------------------------+
double LerBuf(const int h, const int buf, const int shift)
  {
   double v[];
   if(h == INVALID_HANDLE) return 0.0;
   if(CopyBuffer(h, buf, shift, 1, v) != 1) return 0.0;
   return v[0];
  }

//+------------------------------------------------------------------+
//| estrutura de pivos no array em serie                              |
//+------------------------------------------------------------------+
bool PivoAltoS(const MqlRates &r[], const int i, const int n, const int limite)
  {
   if(i - n < 1 || i + n > limite) return false;
   for(int k = 1; k <= n; k++)
     {
      if(r[i + k].high > r[i].high) return false;
      if(r[i - k].high > r[i].high) return false;
     }
   return true;
  }

bool PivoBaixoS(const MqlRates &r[], const int i, const int n, const int limite)
  {
   if(i - n < 1 || i + n > limite) return false;
   for(int k = 1; k <= n; k++)
     {
      if(r[i + k].low < r[i].low) return false;
      if(r[i - k].low < r[i].low) return false;
     }
   return true;
  }

int EstruturaNoTF(const MqlRates &r[], const int limite, const int n,
                  double &h1, double &l1)
  {
   h1 = 0.0; l1 = 0.0;
   int achouH = 0, achouL = 0;
   double h2 = 0.0, l2 = 0.0;
   for(int i = n + 1; i <= limite; i++)
     {
      if(achouH < 2 && PivoAltoS(r, i, n, limite))
        {
         if(achouH == 0) h1 = r[i].high; else h2 = r[i].high;
         achouH++;
        }
      if(achouL < 2 && PivoBaixoS(r, i, n, limite))
        {
         if(achouL == 0) l1 = r[i].low; else l2 = r[i].low;
         achouL++;
        }
      if(achouH >= 2 && achouL >= 2) break;
     }
   if(achouH < 2 || achouL < 2) return 0;
   if(h1 > h2 && l1 > l2) return  1;
   if(h1 < h2 && l1 < l2) return -1;
   return 0;
  }

//+------------------------------------------------------------------+
//| VWAP rolante                                                      |
//+------------------------------------------------------------------+
double VwapNoTF(const MqlRates &r[], const int limite, const int barras)
  {
   double somaPV = 0.0, somaV = 0.0;
   int fim = (int)MathMin(barras, limite);
   for(int i = 1; i <= fim; i++)
     {
      double vol = (double)r[i].tick_volume;
      if(vol <= 0.0) vol = 1.0;
      double tp = (r[i].high + r[i].low + r[i].close) / 3.0;
      somaPV += tp * vol;
      somaV  += vol;
     }
   if(somaV <= 0.0) return 0.0;
   return somaPV / somaV;
  }

//+------------------------------------------------------------------+
//| ATR medio (para o termometro)                                     |
//+------------------------------------------------------------------+
double AtrMedio(const MqlRates &r[], const int limite, const int periodo, const int janela)
  {
   double soma = 0.0;
   int c = 0;
   for(int i = 1; i <= janela && i + periodo < limite; i++)
     {
      double tr = MathMax(r[i].high - r[i].low,
                          MathMax(MathAbs(r[i].high - r[i + 1].close),
                                  MathAbs(r[i].low  - r[i + 1].close)));
      soma += tr;
      c++;
     }
   if(c == 0) return 0.0;
   return soma / (double)c;
  }

//+------------------------------------------------------------------+
//| FVG (imbalance de 3 candles)                                      |
//+------------------------------------------------------------------+
int FvgNoTF(const MqlRates &r[])
  {
   //--- r[1] e o candle fechado mais recente; r[3] o de duas barras antes
   if(r[1].low > r[3].high)  return  1;   // gap altista nao preenchido
   if(r[1].high < r[3].low)  return -1;   // gap baixista nao preenchido
   return 0;
  }

//+------------------------------------------------------------------+
//| CHOC: rompimento contra a estrutura anterior                     |
//+------------------------------------------------------------------+
int ChocNoTF(const int tend, const double h1, const double l1,
             const double preco)
  {
   if(tend < 0 && h1 > 0.0 && preco > h1) return  1;
   if(tend > 0 && l1 > 0.0 && preco < l1) return -1;
   return 0;
  }

//+------------------------------------------------------------------+
//| calcula UM timeframe                                              |
//+------------------------------------------------------------------+
void CalcTF(const int idx)
  {
   for(int f = 0; f < FERR; f++) g_voto[f][idx] = V_NEUTRO;

   ENUM_TIMEFRAMES tf = g_tfs[idx];
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, tf, 0, InpBarras, r);
   if(n < 40) { g_ultimoErro = "historico curto em " + NomeTF(idx); return; }
   int limite = n - 1;

   double preco = iClose(_Symbol, tf, 1);

   //--- 1) TEND
   double maF = LerBuf(hMAf[idx], 0, 1);
   double maS = LerBuf(hMAs[idx], 0, 1);
   if(maF > 0.0 && maS > 0.0 && preco > 0.0)
     {
      if(preco > maF && maF > maS)      g_voto[0][idx] = V_COMPRA;
      else if(preco < maF && maF < maS) g_voto[0][idx] = V_VENDA;
     }

   //--- 2) FORCA (ADX/DI)
   double adx = LerBuf(hADX[idx], 0, 1);
   double dip = LerBuf(hADX[idx], 1, 1);
   double dim = LerBuf(hADX[idx], 2, 1);
   if(adx > 0.0)
     {
      if(adx >= 20.0)
        {
         if(dip > dim)      g_voto[1][idx] = V_COMPRA;
         else if(dim > dip) g_voto[1][idx] = V_VENDA;
        }
     }

   //--- 3) VWAP
   double vwap = VwapNoTF(r, limite, InpVwapBars);
   if(vwap > 0.0 && preco > 0.0)
      g_voto[2][idx] = (preco > vwap) ? V_COMPRA : V_VENDA;

   //--- 4) ATR (termometro: expansao confirma a direcao do candle)
   double atr  = LerBuf(hATR[idx], 0, 1);
   double atrM = AtrMedio(r, limite, InpATRPeriodo, 30);
   if(atr > 0.0 && atrM > 0.0)
     {
      if(atr >= InpAtrExpansao * atrM)
        {
         double corpo = r[1].close - r[1].open;
         if(corpo > 0.0)      g_voto[3][idx] = V_COMPRA;
         else if(corpo < 0.0) g_voto[3][idx] = V_VENDA;
        }
     }

   //--- 5) RSI direcional
   double rsi = LerBuf(hRSI[idx], 0, 1);
   if(rsi > 0.0)
     {
      if(rsi > 55.0)      g_voto[4][idx] = V_COMPRA;
      else if(rsi < 45.0) g_voto[4][idx] = V_VENDA;
     }

   //--- 6) LLHH (estrutura)
   double h1 = 0.0, l1 = 0.0;
   int tend = EstruturaNoTF(r, limite, InpPivoN, h1, l1);
   if(tend > 0)      g_voto[5][idx] = V_COMPRA;
   else if(tend < 0) g_voto[5][idx] = V_VENDA;

   //--- 7) FVG
   g_voto[6][idx] = FvgNoTF(r);

   //--- 8) CHOC
   g_voto[7][idx] = ChocNoTF(tend, h1, l1, preco);
  }

//+------------------------------------------------------------------+
//| candle de 10 segundos (micro)                                     |
//+------------------------------------------------------------------+
void Micro10s()
  {
   MqlTick t[];
   long agora = (long)TimeCurrent() * 1000;
   int n = CopyTicks(_Symbol, t, COPY_TICKS_ALL, agora - 10000, 0);
   g_microTicks = n;
   g_microDir = 0;
   g_microCorpo = 0.0;
   if(n < 2) return;

   double primeiro = t[0].bid;
   double ultimo   = t[n - 1].bid;
   double alto = t[0].bid, baixo = t[0].bid;
   for(int i = 1; i < n; i++)
     {
      if(t[i].bid <= 0.0) continue;
      if(t[i].bid > alto)  alto  = t[i].bid;
      if(t[i].bid < baixo) baixo = t[i].bid;
     }
   if(primeiro <= 0.0 || ultimo <= 0.0) return;

   if(ultimo > primeiro) g_microDir = V_COMPRA;
   else if(ultimo < primeiro) g_microDir = V_VENDA;

   double range = alto - baixo;
   if(range > 0.0) g_microCorpo = 100.0 * MathAbs(ultimo - primeiro) / range;
  }

//+------------------------------------------------------------------+
//| agrega                                                            |
//+------------------------------------------------------------------+
void Agregar()
  {
   g_score = 0.0;
   g_scoreMax = 0.0;
   for(int tf = 0; tf < TFTOTAL; tf++)
     {
      for(int f = 0; f < FERR; f++)
        {
         g_score    += g_voto[f][tf] * g_peso[tf];
         g_scoreMax += g_peso[tf];
        }
     }
   //--- o micro de 10s entra com peso de confirmacao
   g_score    += g_microDir * g_peso[0] * 2.0;
   g_scoreMax += g_peso[0] * 2.0;

   if(g_score >= (double)InpScoreMinimo)      g_veredito = V_COMPRA;
   else if(g_score <= -(double)InpScoreMinimo) g_veredito = V_VENDA;
   else                                        g_veredito = V_NEUTRO;
  }

//+------------------------------------------------------------------+
//| desenho                                                           |
//+------------------------------------------------------------------+
string NomeObj(const string tipo, const int r, const int c)
  {
   return StringFormat("CFX_%s_%d_%d", tipo, r, c);
  }

void CriarRotulo(const string nome, const int x, const int y,
                 const int w, const int h, const color bg, const bool comFundo)
  {
   if(!comFundo) return;
   if(ObjectFind(0, nome) < 0)
     {
      ObjectCreate(0, nome, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, nome, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, nome, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, nome, OBJPROP_BACK, false);
      ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, nome, OBJPROP_XSIZE, w);
      ObjectSetInteger(0, nome, OBJPROP_YSIZE, h);
     }
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nome, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, InpCorFundo);
  }

void CriarTexto(const string nome, const int x, const int y,
                const string txt, const color cor, const int fonte, const bool negrito)
  {
   if(ObjectFind(0, nome) < 0)
     {
      ObjectCreate(0, nome, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, nome, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
      ObjectSetString(0, nome, OBJPROP_FONT, negrito ? "Arial Black" : "Consolas");
     }
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nome, OBJPROP_FONTSIZE, fonte);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, cor);
   ObjectSetString(0, nome, OBJPROP_TEXT, txt);
  }

color CorDoVoto(const int v)
  {
   if(v > 0) return InpCorCompra;
   if(v < 0) return InpCorVenda;
   return InpCorNeutro;
  }

void Desenhar()
  {
   int celW = 52, celH = 17, lblW = 78, topo = InpY;
   int fs = InpFonte;

   //--- fundo geral
   CriarRotulo("CFX_BG", InpX - 4, topo - 4,
               lblW + COLS * celW + 10, (FERR + 4) * celH + 46, InpCorFundo, true);

   //--- titulo
   string est = (g_veredito == V_COMPRA) ? "COMPRA"
              : ((g_veredito == V_VENDA) ? "VENDA" : "INCERTEZA");
   color estCor = (g_veredito == V_COMPRA) ? InpCorCompra
                : ((g_veredito == V_VENDA) ? InpCorVenda : InpCorNeutro);
   CriarTexto("CFX_TIT",
              InpX + 4, topo,
              StringFormat("CONFLUENCIA  %s  |  SCORE %+.1f de %.1f",
                           _Symbol, g_score, g_scoreMax),
              InpCorTexto, fs + 1, true);

   //--- cabecalho dos timeframes
   int y = topo + celH + 4;
   CriarTexto("CFX_H0", InpX + 4, y, "FERRAMENTA", InpCorTexto, fs, true);
   for(int c = 0; c < COLS; c++)
     {
      string nome = (c < TFTOTAL) ? NomeTF(c) : "TOTAL";
      int x = InpX + lblW + c * celW;
      CriarTexto(NomeObj("H", 0, c), x + 8, y, nome, InpCorTexto, fs, true);
     }

   //--- linhas
   for(int f = 0; f < FERR; f++)
     {
      y = topo + (f + 2) * celH + 4;
      CriarTexto(NomeObj("L", f, 0), InpX + 4, y, NomeFerr(f), InpCorTexto, fs, false);

      int soma = 0;
      for(int c = 0; c < COLS; c++)
        {
         int v = 0;
         if(c < TFTOTAL) v = g_voto[f][c];
         else
           {
            //--- coluna TOTAL: media dos votos da ferramenta nos 7 TFs
            for(int k = 0; k < TFTOTAL; k++) soma += g_voto[f][k];
            v = (soma > 0) ? V_COMPRA : ((soma < 0) ? V_VENDA : V_NEUTRO);
           }
         int x = InpX + lblW + c * celW;
         string bg = NomeObj("C", f, c);
         string tx = NomeObj("T", f, c);
         CriarRotulo(bg, x, y, celW - 3, celH - 2, CorDoVoto(v), true);
         string marca = (v > 0) ? "+" : ((v < 0) ? "-" : ".");
         CriarTexto(tx, x + (celW / 2) - 3, y + 1, marca, clrWhite, fs, true);
        }
     }

   //--- micro 10 segundos
   y = topo + (FERR + 2) * celH + 8;
   string microTxt = StringFormat("10s: %s  corpo %.0f%%  ticks %d",
                                  (g_microDir > 0) ? "COMPRA"
                                  : ((g_microDir < 0) ? "VENDA" : "NEUTRO"),
                                  g_microCorpo, g_microTicks);
   CriarTexto("CFX_MICRO", InpX + 4, y, microTxt, InpCorTexto, fs, false);

   //--- veredito
   y += celH + 2;
   CriarRotulo("CFX_VERBG", InpX + 2, y, lblW + COLS * celW - 6, celH + 4, estCor, true);
   CriarTexto("CFX_VER", InpX + 12, y + 2,
              StringFormat("VEREDITO: %s   (score %+.1f  |  minimo %d)",
                           est, g_score, InpScoreMinimo),
              clrBlack, fs + 1, true);

   //--- rodape
   if(g_ultimoErro != "")
      CriarTexto("CFX_ERR", InpX + 4, y + celH + 8, g_ultimoErro, clrOrange, fs - 1, false);
  }

//+------------------------------------------------------------------+
//| publica para um EA consumir                                       |
//+------------------------------------------------------------------+
void Publicar()
  {
   if(!InpPublicar) return;
   string pref = "CFX_" + _Symbol + "_" + IntegerToString((int)_Period) + "_";
   GlobalVariableSet(pref + "SCORE", g_score);
   GlobalVariableSet(pref + "VEREDITO", (double)g_veredito);
   GlobalVariableSet(pref + "MICRO", (double)g_microDir);
   GlobalVariableSet(pref + "HORA", (double)TimeCurrent());

   int fh = FileOpen(InpCsvNome, FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(fh == INVALID_HANDLE) return;
   FileWrite(fh, "hora", "simbolo", "tf", "score", "veredito", "micro_dir", "micro_corpo");
   FileWrite(fh, TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), _Symbol,
             NomeTF(0), DoubleToString(g_score, 2),
             (g_veredito == V_COMPRA ? "COMPRA" : (g_veredito == V_VENDA ? "VENDA" : "INCERTEZA")),
             IntegerToString(g_microDir), DoubleToString(g_microCorpo, 1));
   for(int f = 0; f < FERR; f++)
     {
      FileWrite(fh, NomeFerr(f),
                IntegerToString(g_voto[f][0]), IntegerToString(g_voto[f][1]),
                IntegerToString(g_voto[f][2]), IntegerToString(g_voto[f][3]),
                IntegerToString(g_voto[f][4]), IntegerToString(g_voto[f][5]),
                IntegerToString(g_voto[f][6]), "");
     }
   FileClose(fh);
  }

//+------------------------------------------------------------------+
//| atualiza tudo                                                     |
//+------------------------------------------------------------------+
void Atualizar()
  {
   g_ultimoErro = "";
   for(int tf = 0; tf < TFTOTAL; tf++) CalcTF(tf);
   Micro10s();
   Agregar();
   Desenhar();
   Publicar();
  }

//+------------------------------------------------------------------+
//| OnInit                                                            |
//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0, BufVazio, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "CONFLUENCIA MULTITF V1");

   g_tfs[0] = PERIOD_M1;
   g_tfs[1] = PERIOD_M5;
   g_tfs[2] = PERIOD_M15;
   g_tfs[3] = PERIOD_H1;
   g_tfs[4] = PERIOD_H4;
   g_tfs[5] = PERIOD_D1;
   g_tfs[6] = PERIOD_MN1;

   //--- peso por timeframe: menor pesa menos
   for(int i = 0; i < TFTOTAL; i++)
     {
      if(i == 0)      g_peso[i] = InpTFPesoMenor;        // M1
      else if(i == 1) g_peso[i] = InpTFPesoMenor * 1.5;  // M5
      else            g_peso[i] = 1.0 + 0.15 * (i - 2);  // M15..MN1
     }

   for(int i = 0; i < TFTOTAL; i++)
     {
      hMAf[i] = iMA(_Symbol, g_tfs[i], InpMArapida, 0, MODE_EMA, PRICE_CLOSE);
      hMAs[i] = iMA(_Symbol, g_tfs[i], InpMAlenta,  0, MODE_EMA, PRICE_CLOSE);
      hRSI[i] = iRSI(_Symbol, g_tfs[i], InpRSIPeriodo, PRICE_CLOSE);
      hADX[i] = iADX(_Symbol, g_tfs[i], InpADXPeriodo);
      hATR[i] = iATR(_Symbol, g_tfs[i], InpATRPeriodo);
      if(hMAf[i] == INVALID_HANDLE || hMAs[i] == INVALID_HANDLE ||
         hRSI[i] == INVALID_HANDLE || hADX[i] == INVALID_HANDLE ||
         hATR[i] == INVALID_HANDLE)
        {
         Print("Falha ao criar handles no TF ", NomeTF(i));
         return INIT_FAILED;
        }
     }

   EventSetTimer(1);
   g_primeiro = true;
   Atualizar();
   PrintFormat("CONFLUENCIA_MULTITF_V1 iniciado | simbolo=%s | scoreMin=%d | publicar=%s",
               _Symbol, InpScoreMinimo, InpPublicar ? "ON" : "OFF");
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| OnDeinit                                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   for(int i = 0; i < TFTOTAL; i++)
     {
      if(hMAf[i] != INVALID_HANDLE) IndicatorRelease(hMAf[i]);
      if(hMAs[i] != INVALID_HANDLE) IndicatorRelease(hMAs[i]);
      if(hRSI[i] != INVALID_HANDLE) IndicatorRelease(hRSI[i]);
      if(hADX[i] != INVALID_HANDLE) IndicatorRelease(hADX[i]);
      if(hATR[i] != INVALID_HANDLE) IndicatorRelease(hATR[i]);
     }
   //--- remove SOMENTE objetos do proprio prefixo
   int total = ObjectsTotal(0, -1, -1);
   for(int i = total - 1; i >= 0; i--)
     {
      string nm = ObjectName(0, i, -1, -1);
      if(StringFind(nm, "CFX_") == 0) ObjectDelete(0, nm);
     }
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| OnCalculate                                                       |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
  {
   if(rates_total <= 0) return 0;
   for(int i = prev_calculated; i < rates_total; i++) BufVazio[i] = EMPTY_VALUE;
   if(g_primeiro && rates_total > 30) { g_primeiro = false; Atualizar(); }
   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer                                                           |
//+------------------------------------------------------------------+
void OnTimer()
  {
   if(Bars(_Symbol, _Period) < 40) return;
   Atualizar();
  }
//+------------------------------------------------------------------+
