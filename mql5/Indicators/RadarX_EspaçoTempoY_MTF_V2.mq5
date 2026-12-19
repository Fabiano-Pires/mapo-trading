//+------------------------------------------------------------------+
//|                                 RadarX_EspacoTempo_MTF_V52.mq5 |
//|   EMAs 14/36/50/72/144/200 em 15 TFs + ALMA nativo (Stop/Canal)  |
//|   + Calculadora de Alvo + Seta + GlobalVars + TFs selecionaveis  |
//|   V5.2: painel corrigido (nao vaza), inputs por TF, leve         |
//+------------------------------------------------------------------+
#property copyright "MetaTreidar.com.br - Fabiano Correia Pires Monteiro"
#property link      "https://www.metatreidar.com.br"
#property version   "5.20"
#property indicator_chart_window
#property indicator_buffers 8
#property indicator_plots   8

#property indicator_label1  "EMA 14"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_width1  1

#property indicator_label2  "EMA 36"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrLightSteelBlue
#property indicator_width2  1

#property indicator_label3  "EMA 50"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrGold
#property indicator_width3  1

#property indicator_label4  "EMA 72"
#property indicator_type4   DRAW_LINE
#property indicator_color4  clrMediumAquamarine
#property indicator_width4  1

#property indicator_label5  "EMA 144"
#property indicator_type5   DRAW_LINE
#property indicator_color5  clrCoral
#property indicator_width5  1

#property indicator_label6  "EMA 200"
#property indicator_type6   DRAW_LINE
#property indicator_color6  clrViolet
#property indicator_width6  1

#property indicator_label7  "Seta Alvo BUY"
#property indicator_type7   DRAW_ARROW
#property indicator_color7  clrLime
#property indicator_width7  3

#property indicator_label8  "Seta Alvo SELL"
#property indicator_type8   DRAW_ARROW
#property indicator_color8  clrTomato
#property indicator_width8  3

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input group "========== MEDIAS =========="
input int              InpEma14         = 14;
input int              InpEma36         = 36;
input int              InpEma50         = 50;
input int              InpEma72         = 72;
input int              InpEma144        = 144;
input int              InpEma200        = 200;

input group "========== ALMA (STOP / CANAL) =========="
input bool             InpUseAlma       = true;
input int              InpAlmaLen       = 14;
input double           InpAlmaOffStop   = 0.25;
input double           InpAlmaOffCanal  = 0.85;
input int              InpAlmaSigma     = 6;

input group "========== TIMEFRAMES ATIVOS =========="
input bool             InpTF_M1         = true;
input bool             InpTF_M2         = true;
input bool             InpTF_M3         = true;
input bool             InpTF_M5         = true;
input bool             InpTF_M10        = true;
input bool             InpTF_M15        = true;
input bool             InpTF_M30        = true;
input bool             InpTF_H1         = true;
input bool             InpTF_H2         = true;
input bool             InpTF_H4         = true;
input bool             InpTF_H8         = true;
input bool             InpTF_H12        = true;
input bool             InpTF_D1         = true;
input bool             InpTF_W1         = true;
input bool             InpTF_MN1        = true;
input int              InpMinConfluencia= 4;     // Minimo de TFs alinhados p/ sinal
input int              InpMinTFsAtivos  = 3;     // Minimo de TFs ligados p/ operar

input group "========== PAINEL =========="
input bool             InpModoDidatico  = true;
input ENUM_BASE_CORNER InpCantoPainel   = CORNER_LEFT_UPPER;
input int              InpPainelX       = 20;
input int              InpPainelY       = 25;
input color            InpCorFundo      = C'15,23,42';
input color            InpCorBorda      = clrDodgerBlue;

input group "========== CALCULADORA DE ALVO =========="
input double           InpLote          = 0.01;
input double           InpAlvoUSD       = 5.00;
input bool             InpUsarAlvoUSD   = true;
input int              InpPontosAlvo    = 500;
input bool             InpMostrarSeta   = true;
input int              InpSetaCodigo    = 233;

input group "========== AUTOMACAO =========="
input string           InpGlobalPrefix  = "RADARX_";
input bool             InpPublicarGlobals = true;

//+------------------------------------------------------------------+
//| Buffers                                                          |
//+------------------------------------------------------------------+
double BufEma14[], BufEma36[], BufEma50[], BufEma72[], BufEma144[], BufEma200[];
double BufSetaBuy[], BufSetaSell[];

int hCurEma14  = INVALID_HANDLE;
int hCurEma36  = INVALID_HANDLE;
int hCurEma50  = INVALID_HANDLE;
int hCurEma72  = INVALID_HANDLE;
int hCurEma144 = INVALID_HANDLE;
int hCurEma200 = INVALID_HANDLE;

//+------------------------------------------------------------------+
//| Grade MTF                                                        |
//+------------------------------------------------------------------+
#define QTDE_TF 15
struct TFNode
  {
   ENUM_TIMEFRAMES tf;
   string          nome;
   bool            ativo;
   int             h[6];
   double          v[6];
   double          dist14_50;
   double          dist50_200;
   double          dist14_50_ant;
   double          velPtsMin;
   int             direcao;
   bool            valido;
  };

TFNode Grade[QTDE_TF];
ulong  ultimaAmostraMs = 0;
string PFX = "MT_RADAR52_" + IntegerToString(ChartID()) + "_";

double gAlmaStopVal  = 0.0;
double gAlmaCanalVal = 0.0;

double gTickValue   = 0.0;
double gTickSize    = 0.0;
double gPontoValor  = 0.0;
int    gTFAlvoIdx   = -1;
int    gDirAlvo     = 0;
double gPontosAlvo  = 0.0;
bool   gAlvoValido  = false;
int    gQtdAtivos   = 0;
int    gQtdAlta     = 0;
int    gQtdBaixa    = 0;

//+------------------------------------------------------------------+
//| Leitura segura                                                   |
//+------------------------------------------------------------------+
bool LerUltimoValorMA(int handle, double &valor)
  {
   if(handle == INVALID_HANDLE) return false;
   double buf[2];
   int copied = CopyBuffer(handle, 0, 0, 2, buf);
   if(copied <= 0) return false;
   double v = (copied == 2 && buf[1] > 0.0 && buf[1] != EMPTY_VALUE) ? buf[1] : buf[0];
   if(v <= 0.0 || v == EMPTY_VALUE) return false;
   valor = v;
   return true;
  }

//+------------------------------------------------------------------+
//| ALMA nativo                                                      |
//+------------------------------------------------------------------+
double AlvoAlma(const double &src[], int length, double offset, int sigma, int index)
  {
   double m = MathFloor(offset * (double)(length - 1));
   double s = (double)length / (double)sigma;
   double norm = 0.0, sum = 0.0;
   for(int i = 0; i < length; i++)
     {
      int idx = index + i;
      if(idx >= ArraySize(src)) break;
      double w = MathExp(-1.0 * MathPow((double)i - m, 2.0) / (2.0 * MathPow(s, 2.0)));
      norm += w;
      sum  += src[idx] * w;
     }
   return (norm > 0.0) ? (sum / norm) : EMPTY_VALUE;
  }

double LerAlmaAtual(int length, double offset, int sigma)
  {
   double closeBuf[];
   ArraySetAsSeries(closeBuf, true);
   int copied = CopyClose(_Symbol, _Period, 0, length + 2, closeBuf);
   if(copied < length + 1) return 0.0;
   double v = AlvoAlma(closeBuf, length, offset, sigma, 1);
   if(v == EMPTY_VALUE || v <= 0.0) return 0.0;
   return v;
  }

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0, BufEma14,  INDICATOR_DATA);
   SetIndexBuffer(1, BufEma36,  INDICATOR_DATA);
   SetIndexBuffer(2, BufEma50,  INDICATOR_DATA);
   SetIndexBuffer(3, BufEma72,  INDICATOR_DATA);
   SetIndexBuffer(4, BufEma144, INDICATOR_DATA);
   SetIndexBuffer(5, BufEma200, INDICATOR_DATA);
   SetIndexBuffer(6, BufSetaBuy,  INDICATOR_DATA);
   SetIndexBuffer(7, BufSetaSell, INDICATOR_DATA);

   PlotIndexSetInteger(6, PLOT_ARROW, InpSetaCodigo);
   PlotIndexSetInteger(7, PLOT_ARROW, InpSetaCodigo);
   PlotIndexSetDouble(6, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(7, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   hCurEma14  = iMA(_Symbol, _Period, InpEma14,  0, MODE_EMA, PRICE_CLOSE);
   hCurEma36  = iMA(_Symbol, _Period, InpEma36,  0, MODE_EMA, PRICE_CLOSE);
   hCurEma50  = iMA(_Symbol, _Period, InpEma50,  0, MODE_EMA, PRICE_CLOSE);
   hCurEma72  = iMA(_Symbol, _Period, InpEma72,  0, MODE_EMA, PRICE_CLOSE);
   hCurEma144 = iMA(_Symbol, _Period, InpEma144, 0, MODE_EMA, PRICE_CLOSE);
   hCurEma200 = iMA(_Symbol, _Period, InpEma200, 0, MODE_EMA, PRICE_CLOSE);

   if(hCurEma14 == INVALID_HANDLE || hCurEma36 == INVALID_HANDLE ||
      hCurEma50 == INVALID_HANDLE || hCurEma72 == INVALID_HANDLE ||
      hCurEma144 == INVALID_HANDLE || hCurEma200 == INVALID_HANDLE)
     {
      Print("Falha ao criar handles do grafico atual");
      return INIT_FAILED;
     }

   ENUM_TIMEFRAMES tfs[QTDE_TF] = {
      PERIOD_M1, PERIOD_M2, PERIOD_M3, PERIOD_M5, PERIOD_M10,
      PERIOD_M15, PERIOD_M30, PERIOD_H1, PERIOD_H2, PERIOD_H4,
      PERIOD_H8, PERIOD_H12, PERIOD_D1, PERIOD_W1, PERIOD_MN1
   };
   string nomes[QTDE_TF] = {
      "M1 ", "M2 ", "M3 ", "M5 ", "M10",
      "M15", "M30", "H1 ", "H2 ", "H4 ",
      "H8 ", "H12", "D1 ", "W1 ", "MN1"
   };
   bool ativos[QTDE_TF] = {
      InpTF_M1, InpTF_M2, InpTF_M3, InpTF_M5, InpTF_M10,
      InpTF_M15, InpTF_M30, InpTF_H1, InpTF_H2, InpTF_H4,
      InpTF_H8, InpTF_H12, InpTF_D1, InpTF_W1, InpTF_MN1
   };
   int emas[6] = {InpEma14, InpEma36, InpEma50, InpEma72, InpEma144, InpEma200};

   gQtdAtivos = 0;
   for(int i = 0; i < QTDE_TF; i++)
     {
      Grade[i].tf      = tfs[i];
      Grade[i].nome    = nomes[i];
      Grade[i].ativo   = ativos[i];
      Grade[i].valido  = false;
      Grade[i].direcao = 0;
      Grade[i].dist14_50_ant = 0.0;
      Grade[i].velPtsMin = 0.0;
      if(Grade[i].ativo) gQtdAtivos++;

      for(int k = 0; k < 6; k++)
        {
         Grade[i].v[k] = 0.0;
         if(!Grade[i].ativo)
           {
            Grade[i].h[k] = INVALID_HANDLE;
            continue;
           }
         Grade[i].h[k] = iMA(_Symbol, tfs[i], emas[k], 0, MODE_EMA, PRICE_CLOSE);
         if(Grade[i].h[k] == INVALID_HANDLE)
           {
            Print("Falha ao criar EMA ", emas[k], " no TF ", nomes[i]);
            return INIT_FAILED;
           }
        }
     }

   gTickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   gTickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double pt  = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   gPontoValor = (gTickSize > 0.0) ? (gTickValue / gTickSize) * pt : 0.0;

   CriarPainel();
   EventSetMillisecondTimer(1000);
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| OnDeinit                                                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(hCurEma14  != INVALID_HANDLE) IndicatorRelease(hCurEma14);
   if(hCurEma36  != INVALID_HANDLE) IndicatorRelease(hCurEma36);
   if(hCurEma50  != INVALID_HANDLE) IndicatorRelease(hCurEma50);
   if(hCurEma72  != INVALID_HANDLE) IndicatorRelease(hCurEma72);
   if(hCurEma144 != INVALID_HANDLE) IndicatorRelease(hCurEma144);
   if(hCurEma200 != INVALID_HANDLE) IndicatorRelease(hCurEma200);
   for(int i = 0; i < QTDE_TF; i++)
      for(int k = 0; k < 6; k++)
         if(Grade[i].h[k] != INVALID_HANDLE)
            IndicatorRelease(Grade[i].h[k]);
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| Atualiza grade MTF                                               |
//+------------------------------------------------------------------+
void AtualizarGradeParalela()
  {
   ulong agoraMs = GetTickCount64();
   ulong janelaMs = 15000;
   bool atualizarDerivada = (ultimaAmostraMs == 0 || (agoraMs - ultimaAmostraMs) >= janelaMs);
   double dtMin = (ultimaAmostraMs > 0)
                  ? MathMax(0.08, (double)(agoraMs - ultimaAmostraMs) / 60000.0)
                  : 0.25;

   gQtdAlta = 0; gQtdBaixa = 0;

   for(int i = 0; i < QTDE_TF; i++)
     {
      if(!Grade[i].ativo) { Grade[i].valido = false; continue; }

      bool ok = true;
      for(int k = 0; k < 6; k++)
         if(!LerUltimoValorMA(Grade[i].h[k], Grade[i].v[k])) { ok = false; break; }
      Grade[i].valido = ok;
      if(!ok) continue;

      Grade[i].dist14_50  = MathAbs(Grade[i].v[0] - Grade[i].v[2]) / _Point;
      Grade[i].dist50_200 = MathAbs(Grade[i].v[2] - Grade[i].v[5]) / _Point;

      bool alta  = (Grade[i].v[0] > Grade[i].v[1] && Grade[i].v[1] > Grade[i].v[2] &&
                    Grade[i].v[2] > Grade[i].v[3] && Grade[i].v[3] > Grade[i].v[4] &&
                    Grade[i].v[4] > Grade[i].v[5]);
      bool baixa = (Grade[i].v[0] < Grade[i].v[1] && Grade[i].v[1] < Grade[i].v[2] &&
                    Grade[i].v[2] < Grade[i].v[3] && Grade[i].v[3] < Grade[i].v[4] &&
                    Grade[i].v[4] < Grade[i].v[5]);
      Grade[i].direcao = alta ? +1 : (baixa ? -1 : 0);

      if(Grade[i].direcao ==  1) gQtdAlta++;
      if(Grade[i].direcao == -1) gQtdBaixa++;

      if(atualizarDerivada)
        {
         if(Grade[i].dist14_50_ant > 0.0)
            Grade[i].velPtsMin = (Grade[i].dist14_50 - Grade[i].dist14_50_ant) / dtMin;
         Grade[i].dist14_50_ant = Grade[i].dist14_50;
        }
     }
   if(atualizarDerivada) ultimaAmostraMs = agoraMs;

   if(InpUseAlma)
     {
      gAlmaStopVal  = LerAlmaAtual(InpAlmaLen, InpAlmaOffStop,  InpAlmaSigma);
      gAlmaCanalVal = LerAlmaAtual(InpAlmaLen, InpAlmaOffCanal, InpAlmaSigma);
     }
  }

//+------------------------------------------------------------------+
//| Calcula alvo                                                     |
//+------------------------------------------------------------------+
void CalcularAlvo()
  {
   gAlvoValido = false;
   gTFAlvoIdx  = -1;
   gDirAlvo    = 0;
   if(gPontoValor <= 0.0) return;

   double pontos = 0.0;
   if(InpUsarAlvoUSD)
     {
      if(InpLote <= 0.0 || InpAlvoUSD <= 0.0) return;
      pontos = InpAlvoUSD / (gPontoValor * InpLote);
     }
   else pontos = (double)InpPontosAlvo;
   gPontosAlvo = pontos;

   //--- Regra de confluencia adaptada ao numero de TFs ativos
   if(gQtdAtivos < InpMinTFsAtivos)
     {
      if(InpPublicarGlobals)
        {
         GlobalVariableSet(InpGlobalPrefix + "SINAL",   0.0);
         GlobalVariableSet(InpGlobalPrefix + "ALVO_OK", 0.0);
         GlobalVariableSet(InpGlobalPrefix + "TF_ALVO", 0.0);
         GlobalVariableSet(InpGlobalPrefix + "PONTOS",  gPontosAlvo);
        }
      return;
     }

   int limiar = MathMin(InpMinConfluencia, gQtdAtivos);
   int qtdLado = (gQtdAlta >= gQtdBaixa) ? gQtdAlta : gQtdBaixa;

   if(qtdLado < limiar)
     {
      if(InpPublicarGlobals)
        {
         GlobalVariableSet(InpGlobalPrefix + "SINAL",   0.0);
         GlobalVariableSet(InpGlobalPrefix + "ALVO_OK", 0.0);
         GlobalVariableSet(InpGlobalPrefix + "TF_ALVO", 0.0);
         GlobalVariableSet(InpGlobalPrefix + "PONTOS",  gPontosAlvo);
        }
      return;
     }

   //--- Escolhe o TF alvo entre os ativos com direcao dominante
   int dirDom = (gQtdAlta >= gQtdBaixa) ? +1 : -1;
   int melhorIdx = -1;
   double melhorScore = -1e18;
   for(int i = 0; i < QTDE_TF; i++)
     {
      if(!Grade[i].ativo || !Grade[i].valido || Grade[i].direcao != dirDom) continue;
      double projH1 = Grade[i].velPtsMin * 60.0;
      double cobertura = (pontos > 0.0) ? MathMin(1.0, MathAbs(projH1) / pontos) : 0.0;
      double confluencia = (Grade[i].dist14_50 > 0.0 && Grade[i].dist50_200 > 0.0) ? 1.0 : 0.5;
      double score = cobertura * confluencia - i * 0.01;
      if(score > melhorScore) { melhorScore = score; melhorIdx = i; }
     }
   if(melhorIdx >= 0 && melhorScore > 0.0)
     {
      gTFAlvoIdx  = melhorIdx;
      gDirAlvo    = Grade[melhorIdx].direcao;
      gAlvoValido = (melhorScore >= 0.25);
     }

   if(InpPublicarGlobals)
     {
      GlobalVariableSet(InpGlobalPrefix + "SINAL",    (double)gDirAlvo);
      GlobalVariableSet(InpGlobalPrefix + "TF_ALVO",  (double)(gTFAlvoIdx >= 0 ? (int)Grade[gTFAlvoIdx].tf : 0));
      GlobalVariableSet(InpGlobalPrefix + "PONTOS",   gPontosAlvo);
      GlobalVariableSet(InpGlobalPrefix + "ALVO_OK",  gAlvoValido ? 1.0 : 0.0);
      GlobalVariableSet(InpGlobalPrefix + "LOTE",     InpLote);
      GlobalVariableSet(InpGlobalPrefix + "ALVO_USD", InpAlvoUSD);
      GlobalVariableSet(InpGlobalPrefix + "ALMA_STOP",  gAlmaStopVal);
      GlobalVariableSet(InpGlobalPrefix + "ALMA_CANAL", gAlmaCanalVal);
     }
  }

//+------------------------------------------------------------------+
//| Timer formatado                                                  |
//+------------------------------------------------------------------+
string FormatTimerTF(ENUM_TIMEFRAMES tf)
  {
   datetime t0 = iTime(_Symbol, tf, 0);
   int rest = (int)((t0 + PeriodSeconds(tf)) - TimeCurrent());
   if(rest < 0) rest = 0;
   return StringFormat("%02d:%02d", rest / 60, rest % 60);
  }

//+------------------------------------------------------------------+
//| Painel - posicionamento CORRIGIDO (nao vaza do fundo)            |
//+------------------------------------------------------------------+
int gLarguraPainel = 580;
int gAlturaPainel  = 305;

// Converte o canto escolhido em ancoragem sempre LEFT_UPPER
void CalcAncora(int chartW, int chartH, int &ancX, int &ancY, bool &isLower, bool &isRight)
  {
   isLower = (InpCantoPainel == CORNER_LEFT_LOWER || InpCantoPainel == CORNER_RIGHT_LOWER);
   isRight = (InpCantoPainel == CORNER_RIGHT_UPPER || InpCantoPainel == CORNER_RIGHT_LOWER);

   // Posicao absoluta do canto superior-esquerdo do painel, em pixels
   if(isRight)
      ancX = chartW - InpPainelX - gLarguraPainel;   // painel cresce p/ esquerda
   else
      ancX = InpPainelX;

   if(isLower)
      ancY = chartH - InpPainelY - gAlturaPainel;    // painel cresce p/ cima
   else
      ancY = InpPainelY;
  }

void CriarPainel()
  {
   int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int chartH = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   int ancX, ancY; bool isLower, isRight;
   CalcAncora(chartW, chartH, ancX, ancY, isLower, isRight);

   //--- Fundo: sempre CORNER_LEFT_UPPER com posicao absoluta
   string bg = PFX + "BG";
   ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, ancX);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, ancY);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, gLarguraPainel);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, gAlturaPainel);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, InpCorFundo);
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, InpCorBorda);
   ObjectSetInteger(0, bg, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, bg, OBJPROP_BACK, false);
   ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);

   //--- Labels: mesma ancora CORNER_LEFT_UPPER, deslocamento interno
   for(int row = 0; row < 14; row++)
     {
      string lbl = PFX + "L_" + IntegerToString(row);
      ObjectCreate(0, lbl, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, lbl, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, lbl, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0, lbl, OBJPROP_XDISTANCE, ancX + 12);
      ObjectSetInteger(0, lbl, OBJPROP_YDISTANCE, ancY + 10 + (row * 20));
      ObjectSetString(0, lbl, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, lbl, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, lbl, OBJPROP_BACK, false);
      ObjectSetInteger(0, lbl, OBJPROP_SELECTABLE, false);
     }
  }

void DesenharPainel()
  {
   //--- Reposiciona se a janela mudou de tamanho
   int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int chartH = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   int ancX, ancY; bool isLower, isRight;
   CalcAncora(chartW, chartH, ancX, ancY, isLower, isRight);

   ObjectSetInteger(0, PFX + "BG", OBJPROP_XDISTANCE, ancX);
   ObjectSetInteger(0, PFX + "BG", OBJPROP_YDISTANCE, ancY);
   for(int row = 0; row < 14; row++)
     {
      string lbl = PFX + "L_" + IntegerToString(row);
      ObjectSetInteger(0, lbl, OBJPROP_XDISTANCE, ancX + 12);
      ObjectSetInteger(0, lbl, OBJPROP_YDISTANCE, ancY + 10 + (row * 20));
     }

   //--- Placar adaptado ao numero de TFs ativos
   int limiar = MathMin(InpMinConfluencia, gQtdAtivos);
   string placarTxt; color placarCor;
   if(gQtdAtivos < InpMinTFsAtivos)
     {
      placarTxt = StringFormat("ATIVOS INSUFICIENTES: %d de %d (min %d)",
                               gQtdAtivos, QTDE_TF, InpMinTFsAtivos);
      placarCor = clrTomato;
     }
   else if(gQtdAlta >= limiar)
     {
      placarTxt = StringFormat("PLACAR MACRO: %d de %d ATIVOS EM ALTA (limiar %d)",
                               gQtdAlta, gQtdAtivos, limiar);
      placarCor = clrLime;
     }
   else if(gQtdBaixa >= limiar)
     {
      placarTxt = StringFormat("PLACAR MACRO: %d de %d ATIVOS EM BAIXA (limiar %d)",
                               gQtdBaixa, gQtdAtivos, limiar);
      placarCor = clrTomato;
     }
   else
     {
      placarTxt = StringFormat("PLACAR MACRO: ALTA %d x %d BAIXA (de %d ativos, limiar %d)",
                               gQtdAlta, gQtdBaixa, gQtdAtivos, limiar);
      placarCor = clrGold;
     }
   ObjectSetString(0, PFX + "L_0", OBJPROP_TEXT, placarTxt);
   ObjectSetInteger(0, PFX + "L_0", OBJPROP_COLOR, placarCor);

   string colHeader = InpModoDidatico
                      ? "TEMPO | TENDENCIA | DIST. CURTA | DIST. LONGA | RITMO AGORA"
                      : "TF    | FLUXO     | REGUA 14-50 | REGUA 50-200| RITMO/MIN";
   ObjectSetString(0, PFX + "L_1", OBJPROP_TEXT, colHeader);
   ObjectSetInteger(0, PFX + "L_1", OBJPROP_COLOR, clrSilver);

   //--- Mostra os 6 primeiros TFs ATIVOS (ou os 6 primeiros se todos ativos)
   int mostrados = 0;
   for(int i = 0; i < QTDE_TF && mostrados < 6; i++)
     {
      if(!Grade[i].ativo) continue;
      string flx = InpModoDidatico
                   ? ((Grade[i].direcao ==  1) ? "SUBINDO  " : ((Grade[i].direcao == -1) ? "CAINDO   " : "INDECISO "))
                   : ((Grade[i].direcao ==  1) ? "ALTA     " : ((Grade[i].direcao == -1) ? "BAIXA    " : "CRUZ     "));
      string estado;
      if(InpModoDidatico)
         estado = (Grade[i].velPtsMin >  0.5) ? "ACELERANDO" : ((Grade[i].velPtsMin < -0.5) ? "FREANDO   " : "ESTAVEL   ");
      else
         estado = (Grade[i].velPtsMin >  0.5) ? "EXP" : ((Grade[i].velPtsMin < -0.5) ? "CNT" : "EST");

      string linha = StringFormat("%s   | %s | %8.0f pt | %8.0f pt | %s (%+.0f)",
                                  Grade[i].nome, flx, Grade[i].dist14_50, Grade[i].dist50_200,
                                  estado, Grade[i].velPtsMin);
      color cor = (Grade[i].direcao ==  1) ? clrLimeGreen : ((Grade[i].direcao == -1) ? clrTomato : clrGold);
      ObjectSetString(0, PFX + "L_" + IntegerToString(mostrados + 2), OBJPROP_TEXT, linha);
      ObjectSetInteger(0, PFX + "L_" + IntegerToString(mostrados + 2), OBJPROP_COLOR, cor);
      mostrados++;
     }
   //--- Limpa linhas nao usadas
   for(int r = mostrados; r < 6; r++)
     {
      ObjectSetString(0, PFX + "L_" + IntegerToString(r + 2), OBJPROP_TEXT, "");
     }

   double proj15m = Grade[5].ativo ? Grade[5].velPtsMin * 15.0 : 0.0;
   double projH1  = Grade[7].ativo ? Grade[7].velPtsMin * 60.0 : 0.0;
   string rodape = StringFormat("RELOGIO: M15[%s] Proj:%+.0fpt | H1[%s] Proj:%+.0fpt",
                                FormatTimerTF(PERIOD_M15), proj15m,
                                FormatTimerTF(PERIOD_H1),  projH1);
   ObjectSetString(0, PFX + "L_8", OBJPROP_TEXT, rodape);
   ObjectSetInteger(0, PFX + "L_8", OBJPROP_COLOR, clrAqua);

   string almaTxt;
   color almaCor = clrSilver;
   if(InpUseAlma && gAlmaStopVal > 0.0 && gAlmaCanalVal > 0.0)
     {
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double distStop  = (bid - gAlmaStopVal)  / _Point;
      double distCanal = (bid - gAlmaCanalVal) / _Point;
      almaTxt = StringFormat("ALMA STOP: %s (%+.0fpt) | CANAL: %s (%+.0fpt)",
                             DoubleToString(gAlmaStopVal,  _Digits), distStop,
                             DoubleToString(gAlmaCanalVal, _Digits), distCanal);
      almaCor = (bid > gAlmaCanalVal) ? clrLime : ((bid < gAlmaStopVal) ? clrTomato : clrGold);
     }
   else
      almaTxt = "ALMA: aguardando historico suficiente...";
   ObjectSetString(0, PFX + "L_9", OBJPROP_TEXT, almaTxt);
   ObjectSetInteger(0, PFX + "L_9", OBJPROP_COLOR, almaCor);

   string alvoTxt; color alvoCor;
   if(gPontoValor <= 0.0)
     { alvoTxt = "CALCULADORA: ativo sem tick value valido."; alvoCor = clrTomato; }
   else if(gAlvoValido && gTFAlvoIdx >= 0)
     {
      alvoTxt = StringFormat("ALVO: US$ %.2f c/ %.2f lote = %.0f pts -> ENTRAR em %s (%s)",
                             InpAlvoUSD, InpLote, gPontosAlvo,
                             Grade[gTFAlvoIdx].nome, gDirAlvo > 0 ? "COMPRA" : "VENDA");
      alvoCor = (gDirAlvo > 0) ? clrLime : clrTomato;
     }
   else
     {
      alvoTxt = StringFormat("ALVO: US$ %.2f c/ %.2f lote = %.0f pts -> aguardando confluencia",
                             InpAlvoUSD, InpLote, gPontosAlvo);
      alvoCor = clrGold;
     }
   ObjectSetString(0, PFX + "L_10", OBJPROP_TEXT, alvoTxt);
   ObjectSetInteger(0, PFX + "L_10", OBJPROP_COLOR, alvoCor);

   double precoAtual = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   bool acimaEma14 = (Grade[0].ativo && precoAtual > Grade[0].v[0]);
   int limiar2 = MathMin(InpMinConfluencia, gQtdAtivos);
   string ver1, ver2; color verCor;
   if(gQtdAtivos < InpMinTFsAtivos)
     { ver1 = "LEITURA: TFs insuficientes ativos. Ligue mais timeframes."; ver2 = "ACAO: Ajuste os inputs InpTF_* para pelo menos " + IntegerToString(InpMinTFsAtivos) + " ativos."; verCor = clrTomato; }
   else if(gQtdBaixa >= limiar2 && !acimaEma14)
     { ver1 = "LEITURA: Tendencia forte de QUEDA. Preco abaixo das medias."; ver2 = "ACAO: Evite comprar no escuro; aguarde cruzamento confirmado."; verCor = clrTomato; }
   else if(gQtdBaixa >= limiar2 && acimaEma14)
     { ver1 = "LEITURA: Tentativa de REPIQUE contra a tendencia macro de queda."; ver2 = "ACAO: Cautela! Ainda ha resistencia das medias maiores acima."; verCor = clrGold; }
   else if(gQtdAlta >= limiar2 && acimaEma14)
     { ver1 = "LEITURA: Tendencia forte de ALTA. Preco acima das medias."; ver2 = "ACAO: Caminho favoravel para compras com stop abaixo do ALMA STOP."; verCor = clrLime; }
   else
     { ver1 = "LEITURA: Mercado em TRANSICAO / BRIGA entre compradores e vendedores."; ver2 = "ACAO: Espere o placar definir pelo menos " + IntegerToString(limiar2) + " tempos iguais."; verCor = clrGold; }

   ObjectSetString(0, PFX + "L_11", OBJPROP_TEXT, ver1);
   ObjectSetInteger(0, PFX + "L_11", OBJPROP_COLOR, verCor);
   ObjectSetString(0, PFX + "L_12", OBJPROP_TEXT, ver2);
   ObjectSetInteger(0, PFX + "L_12", OBJPROP_COLOR, clrWhite);

   string autoTxt = StringFormat("AUTOMACAO: SINAL=%s | TF=%s | ALVO_OK=%s | Ativos=%d/%d",
                                 gDirAlvo > 0 ? "BUY" : (gDirAlvo < 0 ? "SELL" : "NEUTRO"),
                                 gTFAlvoIdx >= 0 ? Grade[gTFAlvoIdx].nome : "---",
                                 gAlvoValido ? "SIM" : "NAO",
                                 gQtdAtivos, QTDE_TF);
   ObjectSetString(0, PFX + "L_13", OBJPROP_TEXT, autoTxt);
   ObjectSetInteger(0, PFX + "L_13", OBJPROP_COLOR, clrDeepSkyBlue);
  }

//+------------------------------------------------------------------+
//| OnCalculate                                                      |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
  {
   if(rates_total < 2) return 0;

   if(hCurEma14  != INVALID_HANDLE) CopyBuffer(hCurEma14,  0, 0, rates_total, BufEma14);
   if(hCurEma36  != INVALID_HANDLE) CopyBuffer(hCurEma36,  0, 0, rates_total, BufEma36);
   if(hCurEma50  != INVALID_HANDLE) CopyBuffer(hCurEma50,  0, 0, rates_total, BufEma50);
   if(hCurEma72  != INVALID_HANDLE) CopyBuffer(hCurEma72,  0, 0, rates_total, BufEma72);
   if(hCurEma144 != INVALID_HANDLE) CopyBuffer(hCurEma144, 0, 0, rates_total, BufEma144);
   if(hCurEma200 != INVALID_HANDLE) CopyBuffer(hCurEma200, 0, 0, rates_total, BufEma200);

   AtualizarGradeParalela();
   CalcularAlvo();
   DesenharPainel();

   int last = rates_total - 1;
   BufSetaBuy[last]  = EMPTY_VALUE;
   BufSetaSell[last] = EMPTY_VALUE;

   if(InpMostrarSeta && gAlvoValido && gTFAlvoIdx >= 0 && _Period == Grade[gTFAlvoIdx].tf)
     {
      if(gDirAlvo > 0)      BufSetaBuy[last]  = low[last]  - 20 * _Point;
      else if(gDirAlvo < 0) BufSetaSell[last] = high[last] + 20 * _Point;
     }

   return rates_total;
  }

void OnTimer()
  {
   AtualizarGradeParalela();
   CalcularAlvo();
   DesenharPainel();
   ChartRedraw();
  }
//+------------------------------------------------------------------+