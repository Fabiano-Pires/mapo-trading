//+------------------------------------------------------------------+
//|                            Indicador_Grafico_Setas_Timer_Pro.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                            INDICADOR_GRAFICO_DE_SETAS_PRO_V4.mq5 |
//|        DooTechnology & Fabiano Correia - Edicao Especial Pro     |
//|  Setas 3D + Heiken Ashi + ATR & Volume Compra/Venda + HUD + S/R  |
//+------------------------------------------------------------------+
#property copyright "DooTechnology & Fabiano Correia"
#property link      "https://www.mql5.com"
#property version   "4.00"
#property description "Grafico de Setas PRO V4: Heiken Ashi, ATR por candle, Volume Compra/Venda % e Painel HUD."
#property indicator_chart_window
#property indicator_buffers 5
#property indicator_plots   1

#property indicator_type1   DRAW_COLOR_CANDLES
#property indicator_color1  clrDodgerBlue, clrRed
#property indicator_label1  "HA Open;HA High;HA Low;HA Close"

//==================================================================
// ENUMS
//==================================================================
enum ENUM_TAG_MODE
  {
   TAG_TUDO          = 0, // Completo: Vol % Compra/Venda + ATR (ex: C68% V32% | ATR 125)
   TAG_VOL_PCT       = 1, // Apenas Volume Compra/Venda % (ex: C68% V32%)
   TAG_ATR_ONLY      = 2, // Apenas Valor do ATR (ex: ATR 125)
   TAG_VOL_REL_ATR   = 3  // Volume Relativo + ATR (ex: 1.8x | ATR 125)
  };

//==================================================================
// INPUTS DE CONFIGURACAO VISUAL & CORES
//==================================================================
input group "═══════════ 1. PAINEL FRONTAL HUD COM RELOGIO ═══════════"
input bool              InpShowHUD           = true;              // Mostrar Painel HUD de Forca
input int               InpHudX              = 35;                // Posicao X do Painel (pixels)
input int               InpHudY              = 35;                // Posicao Y do Painel (pixels)
input color             InpCorRelogio        = clrAqua;           // Cor do Relogio Regressivo

input group "═══════════ 2. HEIKEN ASHI + SETAS + TAGS (ATR & VOL) ═══════════"
input bool              InpMostrarHA         = true;              // Plotar Candles Heiken Ashi no fundo
input color             InpCorHAAlta         = C'30,144,255';     // Cor Heiken Ashi Alta (DodgerBlue)
input color             InpCorHABaixa        = C'220,38,38';      // Cor Heiken Ashi Baixa (Red)
input int               InpMaxBarras         = 40;                // Quantidade de barras com setas e tags
input bool              InpEsconderCandles   = true;              // Esconder candles originais do MT5
input bool              InpAtivarSombra      = true;              // Ativar efeito de sombra/aura 3D nas setas
input ENUM_TAG_MODE     InpModoTag           = TAG_TUDO;          // Informacao exibida em cada candle/seta
input int               InpFontSizeTag       = 7;                 // Tamanho da fonte das tags no candle

input group "═══════════ 3. SUPORTE & RESISTENCIA AUTOMATICOS ═══════════"
input bool              InpDesenharSR        = true;              // Tracar linhas de Suporte e Resistencia
input color             InpCorSuporte        = C'0,180,130';      // Cor da linha de Suporte
input color             InpCorResistencia    = C'235,65,75';      // Cor da linha de Resistencia
input int               InpEspessuraSR       = 1;                 // Espessura das linhas S/R

input group "═══════════ 4. PALETA DE CORES DAS SETAS ═══════════"
input color             InpCorAlta           = C'0,220,135';      // Cor da Seta Compradora
input color             InpCorBaixa          = C'245,60,75';      // Cor da Seta Vendedora
input color             InpCorInercia        = C'230,190,65';     // Cor da Caixa de Inercia
input color             InpCorSombra         = C'10,12,18';       // Cor da Sombra/Aura 3D
input color             InpCorTextoVol       = clrWhite;          // Cor do texto Volume Compra/Venda
input color             InpCorTextoATR       = clrGold;           // Cor do texto do valor ATR

input group "═══════════ 5. SENSIBILIDADE DO MOTOR ═══════════"
input int               InpPeriodoATR        = 14;                // Periodo do ATR
input double            InpDeslocamentoATR   = 0.40;              // Deslocamento para Seta Alta/Baixa (x ATR)
input double            InpInerciaATR        = 0.30;              // Limite maximo para Caixa de Inercia (x ATR)
input int               InpMediaVolume       = 25;                // Periodo da media de volume

//==================================================================
// BUFFERS HEIKEN ASHI
//==================================================================
double ExtOBuffer[];
double ExtHBuffer[];
double ExtLBuffer[];
double ExtCBuffer[];
double ExtColorBuffer[];

//==================================================================
// GLOBAIS
//==================================================================
#define PFX "GSP4_"

int    g_hATR        = INVALID_HANDLE;
double g_point       = 0.0;
int    g_digits      = 0;
long   g_origMode    = CHART_CANDLES;

double g_forcaCompradora = 50.0;
double g_forcaVendedora  = 50.0;
string g_classificacao   = "ANALISANDO...";
color  g_corClassif      = clrSilver;
double g_supAtivo        = 0.0;
double g_resAtiva        = 0.0;
double g_ultimoVolRatio  = 1.0;
double g_ultimoATR       = 0.0;

//+------------------------------------------------------------------+
//| UTILS                                                            |
//+------------------------------------------------------------------+
string ObterTempoRestanteCandle()
  {
   datetime tAbertura   = iTime(_Symbol, _Period, 0);
   int duracaoSec       = PeriodSeconds(_Period);
   datetime tFechamento = tAbertura + duracaoSec;
   int restante         = (int)(tFechamento - TimeCurrent());
   if(restante < 0) restante = 0;

   int horas = restante / 3600;
   int mins  = (restante % 3600) / 60;
   int segs  = restante % 60;

   if(horas > 0) return StringFormat("%02d:%02d:%02d", horas, mins, segs);
   return StringFormat("%02d:%02d", mins, segs);
  }

string TFTag(ENUM_TIMEFRAMES tf)
  {
   string s = EnumToString(tf);
   StringReplace(s, "PERIOD_", "");
   return s;
  }

double ClampVal(double v, double mn, double mx)
  {
   if(v < mn) return mn;
   if(v > mx) return mx;
   return v;
  }

//--- Calcula pressao de Compra e Venda de qualquer candle (0..100%)
void CalcularPressaoCandle(const MqlRates &r, double volMed, double &pctBuy, double &pctSell, double &ratioVol)
  {
   double rng = r.high - r.low;
   if(rng <= 0.0) rng = g_point;

   double corpo     = r.close - r.open;
   double propCorpo = corpo / rng;
   double clv       = ((r.close - r.low) - (r.high - r.close)) / rng;
   ratioVol         = (volMed > 0.0) ? (double)r.tick_volume / volMed : 1.0;

   double base = 50.0 + (propCorpo * 30.0) + (clv * 20.0);
   if(ratioVol > 1.2)
     {
      if(propCorpo > 0) base += MathMin(15.0, (ratioVol - 1.0) * 10.0);
      else if(propCorpo < 0) base -= MathMin(15.0, (ratioVol - 1.0) * 10.0);
     }

   pctBuy  = ClampVal(base, 5.0, 95.0);
   pctSell = 100.0 - pctBuy;
  }

void ClassificarVelaAtual(const MqlRates &rAtual, double atr, double volMed)
  {
   double pctB, pctS, rVol;
   CalcularPressaoCandle(rAtual, volMed, pctB, pctS, rVol);

   g_forcaCompradora = pctB;
   g_forcaVendedora  = pctS;
   g_ultimoVolRatio  = rVol;
   g_ultimoATR       = atr;

   double rng = rAtual.high - rAtual.low;
   if(rng <= 0.0) rng = g_point;
   double corpo = rAtual.close - rAtual.open;
   double propCorpo = corpo / rng;
   double clv = ((rAtual.close - rAtual.low) - (rAtual.high - rAtual.close)) / rng;

   if(rng <= InpInerciaATR * atr || MathAbs(corpo) / rng < 0.12)
     {
      g_classificacao = "INERCIA / COMPRESSAO";
      g_corClassif    = InpCorInercia;
     }
   else if(g_forcaCompradora >= 75.0)
     {
      g_classificacao = (rVol > 1.5) ? "AGRESSAO COMPRADORA (FORTE)" : "CONTROLE COMPRADOR";
      g_corClassif    = InpCorAlta;
     }
   else if(g_forcaVendedora >= 75.0)
     {
      g_classificacao = (rVol > 1.5) ? "AGRESSAO VENDEDORA (FORTE)" : "CONTROLE VENDEDOR";
      g_corClassif    = InpCorBaixa;
     }
   else if(clv > 0.3 && propCorpo <= 0)
     {
      g_classificacao = "ABSORCAO COMPRADORA NO FUNDO";
      g_corClassif    = InpCorAlta;
     }
   else if(clv < -0.3 && propCorpo >= 0)
     {
      g_classificacao = "REJEICAO / EXAUSTAO NO TOPO";
      g_corClassif    = InpCorBaixa;
     }
   else
     {
      g_classificacao = "MERCADO EQUILIBRADO";
      g_corClassif    = clrSilver;
     }
  }

//+------------------------------------------------------------------+
//| DESENHO DAS TAGS DE VOLUME COMPRA/VENDA + VALOR DO ATR           |
//+------------------------------------------------------------------+
void DesenharTextoObj(string nome, datetime t, double preco, string texto, color corTxt, int anchor)
  {
   if(ObjectFind(0, nome) < 0) ObjectCreate(0, nome, OBJ_TEXT, 0, t, preco);
   ObjectSetInteger(0, nome, OBJPROP_TIME, t);
   ObjectSetDouble(0, nome, OBJPROP_PRICE, preco);
   ObjectSetString(0, nome, OBJPROP_TEXT, texto);
   ObjectSetString(0, nome, OBJPROP_FONT, "Segoe UI Semibold");
   ObjectSetInteger(0, nome, OBJPROP_FONTSIZE, InpFontSizeTag);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, corTxt);
   ObjectSetInteger(0, nome, OBJPROP_ANCHOR, anchor);
   ObjectSetInteger(0, nome, OBJPROP_BACK, false);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
  }

void DesenharTagsCandle(string base, datetime t, double pHigh, double pLow, double atr, double pctBuy, double pctSell, double ratioVol)
  {
   double atrPts = atr / g_point;
   string strATR = StringFormat("ATR %.0f", atrPts);
   string strVol = StringFormat("C%.0f%% V%.0f%%", pctBuy, pctSell);
   string strRel = StringFormat("%.1fx", ratioVol);

   double pad = atr * 0.12;

   if(InpModoTag == TAG_TUDO)
     {
      // Volume Compra/Venda acima do candle e ATR abaixo do candle
      DesenharTextoObj(base + "TV", t, pHigh + pad, strVol, InpCorTextoVol, ANCHOR_BOTTOM);
      DesenharTextoObj(base + "TA", t, pLow - pad,  strATR, InpCorTextoATR, ANCHOR_TOP);
     }
   else if(InpModoTag == TAG_VOL_PCT)
     {
      DesenharTextoObj(base + "TV", t, pHigh + pad, strVol, InpCorTextoVol, ANCHOR_BOTTOM);
      ObjectDelete(0, base + "TA");
     }
   else if(InpModoTag == TAG_ATR_ONLY)
     {
      DesenharTextoObj(base + "TA", t, pLow - pad, strATR, InpCorTextoATR, ANCHOR_TOP);
      ObjectDelete(0, base + "TV");
     }
   else
     {
      DesenharTextoObj(base + "TV", t, pHigh + pad, strRel + " | " + strATR, InpCorTextoVol, ANCHOR_BOTTOM);
      ObjectDelete(0, base + "TA");
     }
  }

void DesenharSetaVertical(string base, datetime t, double pHigh, double pLow, bool alta, color cor)
  {
   double pPonta = alta ? pHigh : pLow;
   double pBase  = alta ? pLow  : pHigh;

   if(InpAtivarSombra)
     {
      string nSombra = base + "SM";
      if(ObjectFind(0, nSombra) < 0) ObjectCreate(0, nSombra, OBJ_TREND, 0, t, pBase, t, pPonta);
      ObjectSetInteger(0, nSombra, OBJPROP_TIME, 0, t); ObjectSetDouble(0, nSombra, OBJPROP_PRICE, 0, pBase);
      ObjectSetInteger(0, nSombra, OBJPROP_TIME, 1, t); ObjectSetDouble(0, nSombra, OBJPROP_PRICE, 1, pPonta);
      ObjectSetInteger(0, nSombra, OBJPROP_COLOR, InpCorSombra);
      ObjectSetInteger(0, nSombra, OBJPROP_WIDTH, 7);
      ObjectSetInteger(0, nSombra, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, nSombra, OBJPROP_BACK, true);
     }

   string nHaste = base + "H";
   if(ObjectFind(0, nHaste) < 0) ObjectCreate(0, nHaste, OBJ_TREND, 0, t, pBase, t, pPonta);
   ObjectSetInteger(0, nHaste, OBJPROP_TIME, 0, t); ObjectSetDouble(0, nHaste, OBJPROP_PRICE, 0, pBase);
   ObjectSetInteger(0, nHaste, OBJPROP_TIME, 1, t); ObjectSetDouble(0, nHaste, OBJPROP_PRICE, 1, pPonta);
   ObjectSetInteger(0, nHaste, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nHaste, OBJPROP_WIDTH, 4);
   ObjectSetInteger(0, nHaste, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nHaste, OBJPROP_BACK, false);

   string nPonta = base + "P";
   int cod = alta ? 233 : 234;
   if(ObjectFind(0, nPonta) < 0) ObjectCreate(0, nPonta, OBJ_ARROW, 0, t, pPonta);
   ObjectSetInteger(0, nPonta, OBJPROP_TIME, t);
   ObjectSetDouble(0, nPonta, OBJPROP_PRICE, pPonta);
   ObjectSetInteger(0, nPonta, OBJPROP_ARROWCODE, cod);
   ObjectSetInteger(0, nPonta, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nPonta, OBJPROP_ANCHOR, alta ? ANCHOR_BOTTOM : ANCHOR_TOP);
  }

void DesenharSetaHorizontal(string base, datetime t, double pHigh, double pLow, bool paraDireita, color cor)
  {
   double meio = (pHigh + pLow) * 0.5;
   string nSeta = base + "S";
   int cod = paraDireita ? 235 : 236;
   if(ObjectFind(0, nSeta) < 0) ObjectCreate(0, nSeta, OBJ_ARROW, 0, t, meio);
   ObjectSetInteger(0, nSeta, OBJPROP_TIME, t);
   ObjectSetDouble(0, nSeta, OBJPROP_PRICE, meio);
   ObjectSetInteger(0, nSeta, OBJPROP_ARROWCODE, cod);
   ObjectSetInteger(0, nSeta, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nSeta, OBJPROP_ANCHOR, ANCHOR_CENTER);

   string nLinha = base + "L";
   if(ObjectFind(0, nLinha) < 0) ObjectCreate(0, nLinha, OBJ_TREND, 0, t, pLow, t, pHigh);
   ObjectSetInteger(0, nLinha, OBJPROP_TIME, 0, t); ObjectSetDouble(0, nLinha, OBJPROP_PRICE, 0, pLow);
   ObjectSetInteger(0, nLinha, OBJPROP_TIME, 1, t); ObjectSetDouble(0, nLinha, OBJPROP_PRICE, 1, pHigh);
   ObjectSetInteger(0, nLinha, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nLinha, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, nLinha, OBJPROP_RAY_RIGHT, false);
  }

void DesenharCaixaInercia(string base, datetime t, datetime tFim, double pHigh, double pLow, color cor)
  {
   string nBox = base + "B";
   if(ObjectFind(0, nBox) < 0) ObjectCreate(0, nBox, OBJ_RECTANGLE, 0, t, pHigh, tFim, pLow);
   ObjectSetInteger(0, nBox, OBJPROP_TIME, 0, t); ObjectSetDouble(0, nBox, OBJPROP_PRICE, 0, pHigh);
   ObjectSetInteger(0, nBox, OBJPROP_TIME, 1, tFim); ObjectSetDouble(0, nBox, OBJPROP_PRICE, 1, pLow);
   ObjectSetInteger(0, nBox, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nBox, OBJPROP_BGCOLOR, C'20,24,32');
   ObjectSetInteger(0, nBox, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, nBox, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, nBox, OBJPROP_FILL, false);
   ObjectSetInteger(0, nBox, OBJPROP_BACK, true);
  }

void AtualizarLinhasSR(double sup, double res)
  {
   if(!InpDesenharSR) return;
   datetime t0 = iTime(_Symbol, _Period, MathMin(80, Bars(_Symbol, _Period) - 1));
   datetime t1 = TimeCurrent() + (datetime)(PeriodSeconds(_Period) * 15);

   if(sup > 0.0)
     {
      string nSup = PFX + "SUP_LINE";
      if(ObjectFind(0, nSup) < 0) ObjectCreate(0, nSup, OBJ_TREND, 0, t0, sup, t1, sup);
      ObjectSetInteger(0, nSup, OBJPROP_TIME, 0, t0); ObjectSetDouble(0, nSup, OBJPROP_PRICE, 0, sup);
      ObjectSetInteger(0, nSup, OBJPROP_TIME, 1, t1); ObjectSetDouble(0, nSup, OBJPROP_PRICE, 1, sup);
      ObjectSetInteger(0, nSup, OBJPROP_COLOR, InpCorSuporte);
      ObjectSetInteger(0, nSup, OBJPROP_WIDTH, InpEspessuraSR);
      ObjectSetInteger(0, nSup, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, nSup, OBJPROP_BACK, true);
     }
   if(res > 0.0)
     {
      string nRes = PFX + "RES_LINE";
      if(ObjectFind(0, nRes) < 0) ObjectCreate(0, nRes, OBJ_TREND, 0, t0, res, t1, res);
      ObjectSetInteger(0, nRes, OBJPROP_TIME, 0, t0); ObjectSetDouble(0, nRes, OBJPROP_PRICE, 0, res);
      ObjectSetInteger(0, nRes, OBJPROP_TIME, 1, t1); ObjectSetDouble(0, nRes, OBJPROP_PRICE, 1, res);
      ObjectSetInteger(0, nRes, OBJPROP_COLOR, InpCorResistencia);
      ObjectSetInteger(0, nRes, OBJPROP_WIDTH, InpEspessuraSR);
      ObjectSetInteger(0, nRes, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, nRes, OBJPROP_BACK, true);
     }
  }

//+------------------------------------------------------------------+
//| PAINEL HUD FRONTAL                                               |
//+------------------------------------------------------------------+
void DesenharPainelFrontal()
  {
   if(!InpShowHUD) return;
   int x = InpHudX, y = InpHudY, w = 310, h = 155;

   string nBg = PFX + "HUD_BG";
   if(ObjectFind(0, nBg) < 0) ObjectCreate(0, nBg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nBg, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, nBg, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nBg, OBJPROP_XSIZE, w); ObjectSetInteger(0, nBg, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, nBg, OBJPROP_BGCOLOR, C'12,15,22');
   ObjectSetInteger(0, nBg, OBJPROP_BORDER_COLOR, C'45,55,75');
   ObjectSetInteger(0, nBg, OBJPROP_CORNER, CORNER_LEFT_LOWER);

   string nTit = PFX + "HUD_TIT";
   if(ObjectFind(0, nTit) < 0) ObjectCreate(0, nTit, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nTit, OBJPROP_XDISTANCE, x + 10); ObjectSetInteger(0, nTit, OBJPROP_YDISTANCE, y + 6);
   ObjectSetString(0, nTit, OBJPROP_TEXT, "✦ RADAR SETAS + HEIKEN + ATR ✦");
   ObjectSetString(0, nTit, OBJPROP_FONT, "Segoe UI Semibold");
   ObjectSetInteger(0, nTit, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, nTit, OBJPROP_COLOR, clrGold);

   string nClock = PFX + "HUD_CLOCK";
   if(ObjectFind(0, nClock) < 0) ObjectCreate(0, nClock, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nClock, OBJPROP_XDISTANCE, x + w - 105); ObjectSetInteger(0, nClock, OBJPROP_YDISTANCE, y + 5);
   ObjectSetString(0, nClock, OBJPROP_TEXT, StringFormat("⏱ %s [%s]", ObterTempoRestanteCandle(), TFTag((ENUM_TIMEFRAMES)_Period)));
   ObjectSetString(0, nClock, OBJPROP_FONT, "Consolas Bold");
   ObjectSetInteger(0, nClock, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, nClock, OBJPROP_COLOR, InpCorRelogio);

   string nClas = PFX + "HUD_CLAS";
   if(ObjectFind(0, nClas) < 0) ObjectCreate(0, nClas, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nClas, OBJPROP_XDISTANCE, x + 10); ObjectSetInteger(0, nClas, OBJPROP_YDISTANCE, y + 26);
   ObjectSetString(0, nClas, OBJPROP_TEXT, g_classificacao);
   ObjectSetString(0, nClas, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, nClas, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, nClas, OBJPROP_COLOR, g_corClassif);

   string nTxtForca = PFX + "HUD_TXTF";
   if(ObjectFind(0, nTxtForca) < 0) ObjectCreate(0, nTxtForca, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nTxtForca, OBJPROP_XDISTANCE, x + 10); ObjectSetInteger(0, nTxtForca, OBJPROP_YDISTANCE, y + 48);
   ObjectSetString(0, nTxtForca, OBJPROP_TEXT, StringFormat("COMPRA %.0f%%   |   VENDA %.0f%%", g_forcaCompradora, g_forcaVendedora));
   ObjectSetString(0, nTxtForca, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, nTxtForca, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, nTxtForca, OBJPROP_COLOR, clrWhite);

   int barW = w - 20;
   int wCompra = (int)MathRound((double)barW * (g_forcaCompradora / 100.0));
   int wVenda  = barW - wCompra;

   string nBarC = PFX + "HUD_BC";
   if(ObjectFind(0, nBarC) < 0) ObjectCreate(0, nBarC, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nBarC, OBJPROP_XDISTANCE, x + 10); ObjectSetInteger(0, nBarC, OBJPROP_YDISTANCE, y + 66);
   ObjectSetInteger(0, nBarC, OBJPROP_XSIZE, wCompra); ObjectSetInteger(0, nBarC, OBJPROP_YSIZE, 7);
   ObjectSetInteger(0, nBarC, OBJPROP_BGCOLOR, InpCorAlta);
   ObjectSetInteger(0, nBarC, OBJPROP_BORDER_COLOR, InpCorAlta);

   string nBarV = PFX + "HUD_BV";
   if(ObjectFind(0, nBarV) < 0) ObjectCreate(0, nBarV, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nBarV, OBJPROP_XDISTANCE, x + 10 + wCompra); ObjectSetInteger(0, nBarV, OBJPROP_YDISTANCE, y + 66);
   ObjectSetInteger(0, nBarV, OBJPROP_XSIZE, wVenda); ObjectSetInteger(0, nBarV, OBJPROP_YSIZE, 7);
   ObjectSetInteger(0, nBarV, OBJPROP_BGCOLOR, InpCorBaixa);
   ObjectSetInteger(0, nBarV, OBJPROP_BORDER_COLOR, InpCorBaixa);

   string nInfo = PFX + "HUD_INFO";
   if(ObjectFind(0, nInfo) < 0) ObjectCreate(0, nInfo, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nInfo, OBJPROP_XDISTANCE, x + 10); ObjectSetInteger(0, nInfo, OBJPROP_YDISTANCE, y + 84);
   ObjectSetString(0, nInfo, OBJPROP_TEXT, StringFormat("Vol: %.1fx | ATR Atual: %.0f pts", g_ultimoVolRatio, g_ultimoATR / g_point));
   ObjectSetString(0, nInfo, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, nInfo, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, nInfo, OBJPROP_COLOR, clrGold);

   string nSR = PFX + "HUD_SR";
   if(ObjectFind(0, nSR) < 0) ObjectCreate(0, nSR, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nSR, OBJPROP_XDISTANCE, x + 10); ObjectSetInteger(0, nSR, OBJPROP_YDISTANCE, y + 104);
   ObjectSetString(0, nSR, OBJPROP_TEXT, StringFormat("Resist: %s | Suporte: %s",
                   (g_resAtiva > 0 ? DoubleToString(g_resAtiva, _Digits) : "--"),
                   (g_supAtivo > 0 ? DoubleToString(g_supAtivo, _Digits) : "--")));
   ObjectSetString(0, nSR, OBJPROP_FONT, "Segoe UI");
   ObjectSetInteger(0, nSR, OBJPROP_FONTSIZE, 7);
   ObjectSetInteger(0, nSR, OBJPROP_COLOR, clrSilver);
  }

//+------------------------------------------------------------------+
//| RENDERIZADOR DAS SETAS + TAGS                                    |
//+------------------------------------------------------------------+
void RenderizarSetas()
  {
   int nBarras = InpMaxBarras;
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   int copiados = CopyRates(_Symbol, _Period, 0, nBarras + InpMediaVolume + 5, rates);
   if(copiados < nBarras + 5) return;

   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(g_hATR, 0, 0, nBarras + 2, atrBuf) < nBarras) return;

   double somaVol = 0.0;
   for(int k = 1; k <= InpMediaVolume; k++) somaVol += (double)rates[k].tick_volume;
   double mediaVol = somaVol / (double)InpMediaVolume;

   ClassificarVelaAtual(rates[0], atrBuf[0], mediaVol);

   int pSec = PeriodSeconds(_Period);
   double ultSup = 0.0, ultRes = 0.0;

   for(int i = 0; i < nBarras; i++)
     {
      string base = PFX + IntegerToString(i) + "_";
      MqlRates cur  = rates[i];
      MqlRates prev = rates[i + 1];

      double atr = atrBuf[i];
      if(atr <= 0.0) atr = g_point * 30.0;

      double range = cur.high - cur.low;
      if(range <= 0.0) range = g_point;

      double pctBuy, pctSell, ratioVol;
      CalcularPressaoCandle(cur, mediaVol, pctBuy, pctSell, ratioVol);

      double clv = ((cur.close - cur.low) - (cur.high - cur.close)) / range;
      double deslocamento = (cur.close - prev.close) / atr;

      color corSeta = (clv >= 0.0) ? InpCorAlta : InpCorBaixa;
      datetime tFim = cur.time + pSec;

      ObjectDelete(0, base + "SM"); ObjectDelete(0, base + "H"); ObjectDelete(0, base + "P");
      ObjectDelete(0, base + "S");  ObjectDelete(0, base + "L"); ObjectDelete(0, base + "B");

      if(range <= InpInerciaATR * atr || MathAbs(cur.close - cur.open) / range < 0.12)
        {
         DesenharCaixaInercia(base, cur.time, tFim, cur.high, cur.low, InpCorInercia);
         if(ultSup == 0.0) ultSup = cur.low;
         if(ultRes == 0.0) ultRes = cur.high;
        }
      else if(deslocamento > InpDeslocamentoATR)
        {
         DesenharSetaVertical(base, cur.time, cur.high, cur.low, true, InpCorAlta);
         if(ultSup == 0.0) ultSup = cur.low;
        }
      else if(deslocamento < -InpDeslocamentoATR)
        {
         DesenharSetaVertical(base, cur.time, cur.high, cur.low, false, InpCorBaixa);
         if(ultRes == 0.0) ultRes = cur.high;
        }
      else if(cur.high <= prev.high)
        {
         DesenharSetaHorizontal(base, cur.time, cur.high, cur.low, false, corSeta);
        }
      else
        {
         DesenharSetaHorizontal(base, cur.time, cur.high, cur.low, true, corSeta);
        }

      // Desenha Volume Compra/Venda % e Valor do ATR em cada candle
      DesenharTagsCandle(base, cur.time, cur.high, cur.low, atr, pctBuy, pctSell, ratioVol);
     }

   g_supAtivo = ultSup;
   g_resAtiva = ultRes;

   AtualizarLinhasSR(g_supAtivo, g_resAtiva);
   DesenharPainelFrontal();
  }

//+------------------------------------------------------------------+
//| EVENTOS MT5                                                      |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_point  = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   g_digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   SetIndexBuffer(0, ExtOBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, ExtHBuffer, INDICATOR_DATA);
   SetIndexBuffer(2, ExtLBuffer, INDICATOR_DATA);
   SetIndexBuffer(3, ExtCBuffer, INDICATOR_DATA);
   SetIndexBuffer(4, ExtColorBuffer, INDICATOR_COLOR_INDEX);

   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, InpCorHAAlta);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpCorHABaixa);
   PlotIndexSetInteger(0, PLOT_DRAW_TYPE, InpMostrarHA ? DRAW_COLOR_CANDLES : DRAW_NONE);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, 0.0);

   g_hATR = iATR(_Symbol, _Period, InpPeriodoATR);
   if(g_hATR == INVALID_HANDLE) return INIT_FAILED;

   g_origMode = ChartGetInteger(0, CHART_MODE);
   if(InpEsconderCandles)
     {
      ChartSetInteger(0, CHART_MODE, CHART_LINE);
      ChartSetInteger(0, CHART_COLOR_CHART_LINE, clrNONE);
     }

   EventSetTimer(1);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(g_hATR != INVALID_HANDLE) IndicatorRelease(g_hATR);
   ObjectsDeleteAll(0, PFX);

   if(InpEsconderCandles)
     {
      ChartSetInteger(0, CHART_MODE, g_origMode);
      ChartSetInteger(0, CHART_COLOR_CHART_LINE, clrSilver);
     }
   ChartRedraw();
  }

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
   if(rates_total < 2) return 0;

   int start;
   if(prev_calculated == 0)
     {
      ExtLBuffer[0] = low[0];
      ExtHBuffer[0] = high[0];
      ExtOBuffer[0] = open[0];
      ExtCBuffer[0] = close[0];
      ExtColorBuffer[0] = (open[0] <= close[0]) ? 0.0 : 1.0;
      start = 1;
     }
   else
      start = prev_calculated - 1;

   for(int i = start; i < rates_total && !IsStopped(); i++)
     {
      double ha_open  = (ExtOBuffer[i - 1] + ExtCBuffer[i - 1]) / 2.0;
      double ha_close = (open[i] + high[i] + low[i] + close[i]) / 4.0;
      double ha_high  = MathMax(high[i], MathMax(ha_open, ha_close));
      double ha_low   = MathMin(low[i], MathMin(ha_open, ha_close));

      ExtLBuffer[i] = ha_low;
      ExtHBuffer[i] = ha_high;
      ExtOBuffer[i] = ha_open;
      ExtCBuffer[i] = ha_close;
      ExtColorBuffer[i] = (ha_open <= ha_close) ? 0.0 : 1.0;
     }

   RenderizarSetas();
   return rates_total;
  }

void OnTimer()
  {
   if(InpShowHUD)
     {
      string nClock = PFX + "HUD_CLOCK";
      if(ObjectFind(0, nClock) >= 0)
        {
         ObjectSetString(0, nClock, OBJPROP_TEXT, StringFormat("⏱ %s [%s]", ObterTempoRestanteCandle(), TFTag((ENUM_TIMEFRAMES)_Period)));
         ChartRedraw();
        }
     }
  }
//+------------------------------------------------------------------+