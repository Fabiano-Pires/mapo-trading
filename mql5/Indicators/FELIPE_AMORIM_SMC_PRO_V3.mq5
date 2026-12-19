//+------------------------------------------------------------------+
//|                                     FELIPE_AMORIM_SMC_PRO_V3.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                                   Felipe_Amorim_SMC_PRO_V3.mq5   |
//|         MetaTreidar // Teoria SMC + FVG + MACD Plotada com Texto |
//|   Passo 1: Estrutura Validada | Passo 2: Zona + FVG | Passo 3: RR|
//+------------------------------------------------------------------+
#property copyright "MetaTreidar.com.br - Fabiano Correia Pires Monteiro"
#property link      "https://www.metatreidar.com.br"
#property version   "3.00"
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   0

//--- Buffers invisiveis para leitura pelo CockpitMaster / Robo Bridge
// Buffer 0: Sinal (+1 Compra Liberada, -1 Venda Liberada, 0 Aguardando)
// Buffer 1: Relacao Risco/Retorno atual
double BufSinal[];
double BufRR[];

//--- Inputs
input group "=== 01. ESTRUTURA E ZONAS (FELIPE AMORIM + FVG) ==="
input int    InpLookbackPivos  = 60;          // Barras para buscar topos/fundos estruturais
input int    InpForcaFractal   = 3;           // Barras de cada lado para validar pivo
input double InpMinImpulsoATR  = 1.3;         // Impulso minimo (x ATR) para validar Zona
input bool   InpMostrarFVG     = true;        // Destacar FVG (Ineficiencia de 3 velas)

input group "=== 02. FILTRO DE GATILHO (MACD + RISCO/RETORNO) ==="
input double InpMinRR          = 2.5;         // Risco/Retorno minimo exigido (Regra Passo 3)
input bool   InpFiltrarMACD    = true;        // Exigir MACD (12,26,9) a favor + perda de forca no pullback

input group "=== 03. VISUAL E TEXTO DIDATICO ==="
input bool   InpMostrarPainel  = true;        // Mostrar checklist dos 3 passos na tela
input int    InpPainelX        = 20;          // Posicao X do mini-painel
input int    InpPainelY        = 220;         // Posicao Y (abaixo do CockpitMaster)
input color  InpCorDemanda     = C'22,163,74';  // Verde Demanda
input color  InpCorOferta      = C'220,38,38';  // Vermelho Oferta
input color  InpCorFVG         = C'56,189,248'; // Azul FVG

string PFX = "FA_PRO3_" + IntegerToString(ChartID()) + "_";
int hATR = INVALID_HANDLE, hMACD = INVALID_HANDLE;

//+------------------------------------------------------------------+
//| Helpers de Desenho com Texto                                     |
//+------------------------------------------------------------------+
void DesenharLinhaTexto(string nome, double preco, datetime t1, datetime t2, color cor,
                        ENUM_LINE_STYLE estilo, int largura, string rotulo, bool ladoDireito=true)
  {
   string ln = PFX + nome;
   if(ObjectFind(0, ln) < 0) ObjectCreate(0, ln, OBJ_TREND, 0, t1, preco, t2, preco);
   ObjectSetInteger(0, ln, OBJPROP_TIME, 0, t1);
   ObjectSetInteger(0, ln, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, ln, OBJPROP_PRICE, 0, preco);
   ObjectSetDouble(0, ln, OBJPROP_PRICE, 1, preco);
   ObjectSetInteger(0, ln, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, ln, OBJPROP_STYLE, estilo);
   ObjectSetInteger(0, ln, OBJPROP_WIDTH, largura);
   ObjectSetInteger(0, ln, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, ln, OBJPROP_SELECTABLE, false);

   string tx = PFX + nome + "_TXT";
   datetime tTxt = ladoDireito ? t2 : t1;
   if(ObjectFind(0, tx) < 0) ObjectCreate(0, tx, OBJ_TEXT, 0, tTxt, preco);
   ObjectSetInteger(0, tx, OBJPROP_TIME, 0, tTxt);
   ObjectSetDouble(0, tx, OBJPROP_PRICE, 0, preco);
   ObjectSetString(0, tx, OBJPROP_TEXT, " " + rotulo);
   ObjectSetInteger(0, tx, OBJPROP_COLOR, cor);
   ObjectSetString(0, tx, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, tx, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, tx, OBJPROP_ANCHOR, ladoDireito ? ANCHOR_LEFT : ANCHOR_LEFT_LOWER);
   ObjectSetInteger(0, tx, OBJPROP_SELECTABLE, false);
  }

void DesenharCaixaZona(string nome, double topo, double fundo, datetime t1, datetime t2,
                       color cor, string legenda, bool preencher=true)
  {
   string bx = PFX + nome;
   if(ObjectFind(0, bx) < 0) ObjectCreate(0, bx, OBJ_RECTANGLE, 0, t1, topo, t2, fundo);
   ObjectSetInteger(0, bx, OBJPROP_TIME, 0, t1);
   ObjectSetInteger(0, bx, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, bx, OBJPROP_PRICE, 0, topo);
   ObjectSetDouble(0, bx, OBJPROP_PRICE, 1, fundo);
   ObjectSetInteger(0, bx, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, bx, OBJPROP_BGCOLOR, cor);
   ObjectSetInteger(0, bx, OBJPROP_FILL, preencher);
   ObjectSetInteger(0, bx, OBJPROP_BACK, true);
   ObjectSetInteger(0, bx, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, bx, OBJPROP_SELECTABLE, false);

   string tx = PFX + nome + "_LBL";
   if(ObjectFind(0, tx) < 0) ObjectCreate(0, tx, OBJ_TEXT, 0, t1, topo);
   ObjectSetInteger(0, tx, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, tx, OBJPROP_PRICE, 0, topo);
   ObjectSetString(0, tx, OBJPROP_TEXT, legenda);
   ObjectSetInteger(0, tx, OBJPROP_COLOR, cor);
   ObjectSetString(0, tx, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, tx, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, tx, OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
   ObjectSetInteger(0, tx, OBJPROP_SELECTABLE, false);
  }

void AtualizarPainelTeoria(string p1, color c1, string p2, color c2, string p3, color c3, string veredito, color cVer)
  {
   if(!InpMostrarPainel) return;
   string bg = PFX + "PANEL_BG";
   if(ObjectFind(0, bg) < 0) ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, InpPainelX);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, InpPainelY);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, 390);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, 115);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, C'13,19,33');
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, clrDodgerBlue);

   string textos[5] = {
      "TEORIA FELIPE AMORIM + FVG + MACD (3 PASSOS)",
      p1, p2, p3, veredito
   };
   color cores[5] = { clrDeepSkyBlue, c1, c2, c3, cVer };

   for(int i = 0; i < 5; i++)
     {
      string lb = PFX + "PL_" + IntegerToString(i);
      if(ObjectFind(0, lb) < 0) ObjectCreate(0, lb, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, lb, OBJPROP_XDISTANCE, InpPainelX + 10);
      ObjectSetInteger(0, lb, OBJPROP_YDISTANCE, InpPainelY + 8 + (i * 20));
      ObjectSetString(0, lb, OBJPROP_TEXT, textos[i]);
      ObjectSetInteger(0, lb, OBJPROP_COLOR, cores[i]);
      ObjectSetString(0, lb, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, lb, OBJPROP_FONTSIZE, 8);
     }
  }

//+------------------------------------------------------------------+
//| OnInit / OnDeinit                                                |
//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0, BufSinal, INDICATOR_CALCULATIONS);
   SetIndexBuffer(1, BufRR,    INDICATOR_CALCULATIONS);

   hATR  = iATR(_Symbol, _Period, 14);
   hMACD = iMACD(_Symbol, _Period, 12, 26, 9, PRICE_CLOSE);
   if(hATR == INVALID_HANDLE || hMACD == INVALID_HANDLE) return INIT_FAILED;

   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   if(hATR  != INVALID_HANDLE) IndicatorRelease(hATR);
   if(hMACD != INVALID_HANDLE) IndicatorRelease(hMACD);
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| OnCalculate                                                      |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
  {
   int look = InpLookbackPivos;
   if(rates_total < look + 10) return 0;

   double h[], l[], o[], c[], atr[], macdMain[], macdSig[];
   datetime t[];
   ArraySetAsSeries(h, true); ArraySetAsSeries(l, true);
   ArraySetAsSeries(o, true); ArraySetAsSeries(c, true);
   ArraySetAsSeries(t, true); ArraySetAsSeries(atr, true);
   ArraySetAsSeries(macdMain, true); ArraySetAsSeries(macdSig, true);

   if(CopyHigh(_Symbol, _Period, 0, look, h) <= 0) return 0;
   if(CopyLow(_Symbol, _Period, 0, look, l)  <= 0) return 0;
   if(CopyOpen(_Symbol, _Period, 0, look, o) <= 0) return 0;
   if(CopyClose(_Symbol, _Period, 0, look, c)<= 0) return 0;
   if(CopyTime(_Symbol, _Period, 0, look, t) <= 0) return 0;
   if(CopyBuffer(hATR, 0, 0, 5, atr) <= 0) return 0;
   if(CopyBuffer(hMACD, 0, 0, 5, macdMain) <= 0) return 0;
   if(CopyBuffer(hMACD, 1, 0, 5, macdSig)  <= 0) return 0;

   double atrAtual = MathMax(_Point, atr[0]);

   //--- PASSO 1: Achar ultimo Topo e Fundo Estrutural (Fractal)
   int idxTopo = -1, idxFundo = -1;
   for(int i = InpForcaFractal; i < look - InpForcaFractal; i++)
     {
      bool isTopo = true, isFundo = true;
      for(int k = 1; k <= InpForcaFractal; k++)
        {
         if(h[i] <= h[i - k] || h[i] < h[i + k]) isTopo = false;
         if(l[i] >= l[i - k] || l[i] > l[i + k]) isFundo = false;
        }
      if(isTopo  && idxTopo  < 0) idxTopo  = i;
      if(isFundo && idxFundo < 0) idxFundo = i;
      if(idxTopo >= 0 && idxFundo >= 0) break;
     }

   if(idxTopo < 0 || idxFundo < 0) return rates_total;

   double topoEstrutural  = h[idxTopo];
   double fundoEstrutural = l[idxFundo];

   // Define tendencia pela quebra mais recente (BOS - Break of Structure)
   bool tendenciaAlta = (c[0] > fundoEstrutural && (idxFundo > idxTopo || c[0] > topoEstrutural));
   if(c[0] < fundoEstrutural) tendenciaAlta = false;
   if(c[0] > topoEstrutural)  tendenciaAlta = true;

   datetime tIni = t[MathMax(idxTopo, idxFundo)];
   datetime tFim = t[0] + PeriodSeconds(_Period) * 12;

   DesenharLinhaTexto("TOPO_EST", topoEstrutural, t[idxTopo], tFim, clrDodgerBlue, STYLE_DASH, 1,
                      tendenciaAlta ? "ALVO / TOPO (Romper = Novo Fundo Valido)" : "TOPO VALIDO (Romper = Vira Alta)");
   DesenharLinhaTexto("FUNDO_EST", fundoEstrutural, t[idxFundo], tFim, clrTomato, STYLE_DASH, 1,
                      tendenciaAlta ? "FUNDO VALIDO (Perder = Vira Baixa)" : "ALVO / FUNDO (Romper = Continua Baixa)");

   //--- PASSO 2: Zona de Demanda/Oferta (Candle base antes do impulso) + FVG
   double zonaTopo = 0, zonaFundo = 0;
   int idxZona = -1;

   if(tendenciaAlta)
     {
      // Procura candle de baixa/consolidacao logo antes do impulso de alta a partir do fundo
      for(int i = idxFundo; i >= 2; i--)
        {
         double impulso = h[i - 1] - l[i];
         if(impulso >= atrAtual * InpMinImpulsoATR && c[i - 1] > o[i - 1])
           {
            idxZona   = i;
            zonaTopo  = MathMax(o[i], h[i]);
            zonaFundo = l[i];
            break;
           }
        }
      if(idxZona < 0) { idxZona = idxFundo; zonaTopo = h[idxFundo]; zonaFundo = l[idxFundo]; }

      DesenharCaixaZona("ZONA_SMC", zonaTopo, zonaFundo, t[idxZona], tFim, InpCorDemanda,
                        "ZONA DE DEMANDA (Comprar somente no retorno + rejeicao)", true);
     }
   else
     {
      // Procura candle de alta/consolidacao logo antes do impulso de baixa a partir do topo
      for(int i = idxTopo; i >= 2; i--)
        {
         double impulso = h[i] - l[i - 1];
         if(impulso >= atrAtual * InpMinImpulsoATR && c[i - 1] < o[i - 1])
           {
            idxZona   = i;
            zonaTopo  = h[i];
            zonaFundo = MathMin(o[i], l[i]);
            break;
           }
        }
      if(idxZona < 0) { idxZona = idxTopo; zonaTopo = h[idxTopo]; zonaFundo = l[idxTopo]; }

      DesenharCaixaZona("ZONA_SMC", zonaTopo, zonaFundo, t[idxZona], tFim, InpCorOferta,
                        "ZONA DE OFERTA (Vender somente no retorno + rejeicao)", true);
     }

   //--- FVG (Ineficiencia de 3 velas: lacuna entre pavio da vela 1 e vela 3)
   ObjectsDeleteAll(0, PFX + "FVG");
   bool temFVG = false;
   if(InpMostrarFVG)
     {
      for(int i = 1; i < look - 3; i++)
        {
         if(tendenciaAlta && l[i] > h[i + 2] && (l[i] - h[i + 2]) >= atrAtual * 0.25)
           {
            DesenharCaixaZona("FVG", l[i], h[i + 2], t[i + 2], tFim, InpCorFVG,
                              "FVG COMPRA (Ineficiencia - Aguardar Reteste)", false);
            temFVG = true;
            break;
           }
         if(!tendenciaAlta && h[i] < l[i + 2] && (l[i + 2] - h[i]) >= atrAtual * 0.25)
           {
            DesenharCaixaZona("FVG", l[i + 2], h[i], t[i + 2], tFim, InpCorFVG,
                              "FVG VENDA (Ineficiencia - Aguardar Reteste)", false);
            temFVG = true;
            break;
           }
        }
     }

   //--- PASSO 3: Entry, Stop, Alvo e Calculo Risco/Retorno (RR >= 2.5)
   double entry = 0, stop = 0, alvo = 0, risco = 0, retorno = 0, rr = 0;
   double padStop = atrAtual * 0.15;

   if(tendenciaAlta)
     {
      entry   = zonaTopo;
      stop    = zonaFundo - padStop;
      alvo    = MathMax(topoEstrutural, entry + (entry - stop) * InpMinRR);
      risco   = MathMax(_Point, entry - stop);
      retorno = MathMax(0.0, topoEstrutural - entry);
      rr      = retorno / risco;
     }
   else
     {
      entry   = zonaFundo;
      stop    = zonaTopo + padStop;
      alvo    = MathMin(fundoEstrutural, entry - (stop - entry) * InpMinRR);
      risco   = MathMax(_Point, stop - entry);
      retorno = MathMax(0.0, entry - fundoEstrutural);
      rr      = retorno / risco;
     }

   bool rrOk = (rr >= InpMinRR);
   string txtRR = rrOk ? StringFormat("OK (%.1f:1 >= %.1f)", rr, InpMinRR)
                       : StringFormat("BLOQUEADO (%.1f:1 < %.1f)", rr, InpMinRR);

   DesenharLinhaTexto("ENTRY", entry, t[idxZona], tFim, clrGold, STYLE_SOLID, 2,
                      "1. ENTRADA NA ZONA: " + DoubleToString(entry, _Digits));
   DesenharLinhaTexto("STOP", stop, t[idxZona], tFim, clrRed, STYLE_SOLID, 2,
                      "2. STOP LOSS TECNICO: " + DoubleToString(stop, _Digits));
   DesenharLinhaTexto("ALVO", tendenciaAlta ? topoEstrutural : fundoEstrutural, t[idxZona], tFim,
                      rrOk ? clrLime : clrOrange, STYLE_DOT, 2,
                      "3. ALVO ESTRUTURAL (" + txtRR + ")");

   //--- Filtro MACD (12,26,9): Exaustao de pullback + cruzamento a favor
   double hist0 = macdMain[0] - macdSig[0];
   double hist1 = macdMain[1] - macdSig[1];
   bool macdOk = true;
   if(InpFiltrarMACD)
     {
      if(tendenciaAlta) macdOk = (hist0 > hist1 && macdMain[0] > macdSig[0]);
      else              macdOk = (hist0 < hist1 && macdMain[0] < macdSig[0]);
     }

   //--- Verifica se preco tocou a zona com rejeicao agora
   bool naZona = (tendenciaAlta) ? (l[0] <= zonaTopo && c[0] >= zonaFundo)
                                 : (h[0] >= zonaFundo && c[0] <= zonaTopo);

   int sinalFinal = 0;
   if(naZona && rrOk && macdOk)
      sinalFinal = tendenciaAlta ? 1 : -1;

   BufSinal[rates_total - 1] = (double)sinalFinal;
   BufRR[rates_total - 1]    = rr;

   //--- Atualiza Painel Didatico dos 3 Passos
   string sP1 = tendenciaAlta ? "PASSO 1 [ESTRUTURA]: ALTA (So Compra)" : "PASSO 1 [ESTRUTURA]: BAIXA (So Venda)";
   string sP2 = (tendenciaAlta ? "PASSO 2 [ZONA]: Demanda" : "PASSO 2 [ZONA]: Oferta") +
                (temFVG ? " + FVG Ativo" : "") + (naZona ? " [PRECO NA ZONA!]" : " [Aguardando Retorno]");
   string sP3 = "PASSO 3 [RR >= " + DoubleToString(InpMinRR, 1) + "]: " + txtRR +
                (InpFiltrarMACD ? (macdOk ? " | MACD OK" : " | MACD Aguard.") : "");

   string sVer = "VEREDITO: ";
   color cVer  = clrGold;
   if(sinalFinal == 1)       { sVer += "COMPRA LIBERADA (Todos os 3 passos OK!)"; cVer = clrLime; }
   else if(sinalFinal == -1) { sVer += "VENDA LIBERADA (Todos os 3 passos OK!)";  cVer = clrTomato; }
   else if(!rrOk)            { sVer += "NAO ENTRAR - Risco/Retorno abaixo de 2.5:1"; cVer = clrOrangeRed; }
   else                      { sVer += "AGUARDANDO RETORNO NA ZONA + REJEICAO";    cVer = clrGold; }

   AtualizarPainelTeoria(sP1, tendenciaAlta ? clrLime : clrTomato,
                         sP2, naZona ? clrAqua : clrSilver,
                         sP3, rrOk ? clrLime : clrOrange,
                         sVer, cVer);

   ChartRedraw();
   return rates_total;
  }
//+------------------------------------------------------------------+