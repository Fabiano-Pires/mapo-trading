//+------------------------------------------------------------------+
//|                        RADAR_ESPACO_TEMPO_MTF_V2_DIDATICO.mq5    |
//|              MetaTreidar // Radar Visual + Tradutor para Leigos  |
//|   EMAs 20/50/200 nos 6 TFs + Placar de Tendencia + Veredito      |
//+------------------------------------------------------------------+
#property copyright "MetaTreidar.com.br - Fabiano Correia Pires Monteiro"
#property link      "https://www.metatreidar.com.br"
#property version   "2.00"
#property indicator_chart_window
#property indicator_buffers 3
#property indicator_plots   3

#property indicator_label1  "EMA 20 (Curta)"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_width1  2

#property indicator_label2  "EMA 50 (Media)"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrGold
#property indicator_width2  2

#property indicator_label3  "EMA 200 (Longa)"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrMagenta
#property indicator_width3  2

//--- Inputs
input bool             InpModoDidatico   = true;               // Texto simples para iniciantes
input int              InpEmaRapida      = 20;                 // Media Rapida
input int              InpEmaMedia       = 50;                 // Media Intermediaria
input int              InpEmaLenta       = 200;                // Media Lenta
input int              InpJanelaDeltaSeg = 15;                 // Atualizacao da velocidade (segundos)
input ENUM_BASE_CORNER InpCantoPainel    = CORNER_RIGHT_UPPER;  // Canto do Painel
input int              InpPainelX        = 40;                 // Distancia X (livre de BUY/SELL/SL)
input int              InpPainelY        = 35;                 // Distancia Y da borda inferior
input color            InpCorFundo       = C'15,23,42';        // Fundo escuro cockpit

//--- Buffers do grafico atual
double BufEma20[], BufEma50[], BufEma200[];

struct TFNode
  {
   ENUM_TIMEFRAMES tf;
   string          nome;
   int             h20;
   int             h50;
   int             h200;
   double          v20;
   double          v50;
   double          v200;
   double          dist20_50;
   double          dist50_200;
   double          dist20_50_ant;
   double          velPtsMin;
   int             direcao; // +1 Alta, -1 Baixa, 0 Indeciso
  };

TFNode Grade[6];
ulong ultimaAmostraMs = 0;
string PFX = "MT_RADAR2_" + IntegerToString(ChartID()) + "_";

//+------------------------------------------------------------------+
//| Leitura segura de buffer (evita 0 pt na carga inicial)           |
//+------------------------------------------------------------------+
bool LerUltimoValorMA(int handle, double &valor)
  {
   double buf[2];
   int copied = CopyBuffer(handle, 0, 0, 2, buf);
   if(copied <= 0) return false;
   // buf[1] = barra atual (se copied == 2), buf[0] = barra fechada
   double v = (copied == 2 && buf[1] > 0.0 && buf[1] != EMPTY_VALUE) ? buf[1] : buf[0];
   if(v <= 0.0 || v == EMPTY_VALUE) return false;
   valor = v;
   return true;
  }

//+------------------------------------------------------------------+
//| Inicializacao                                                    |
//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0, BufEma20, INDICATOR_DATA);
   SetIndexBuffer(1, BufEma50, INDICATOR_DATA);
   SetIndexBuffer(2, BufEma200, INDICATOR_DATA);

   ENUM_TIMEFRAMES tfs[6] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_M30, PERIOD_H1, PERIOD_H4};
   string nomes[6]        = {"M1 ", "M5 ", "M15", "M30", "H1 ", "H4 "};

   for(int i = 0; i < 6; i++)
     {
      Grade[i].tf   = tfs[i];
      Grade[i].nome = nomes[i];
      Grade[i].h20  = iMA(_Symbol, tfs[i], InpEmaRapida, 0, MODE_EMA, PRICE_CLOSE);
      Grade[i].h50  = iMA(_Symbol, tfs[i], InpEmaMedia,  0, MODE_EMA, PRICE_CLOSE);
      Grade[i].h200 = iMA(_Symbol, tfs[i], InpEmaLenta,  0, MODE_EMA, PRICE_CLOSE);
      Grade[i].dist20_50_ant = 0.0;
      Grade[i].velPtsMin     = 0.0;

      if(Grade[i].h20 == INVALID_HANDLE || Grade[i].h50 == INVALID_HANDLE || Grade[i].h200 == INVALID_HANDLE)
         return INIT_FAILED;
     }

   CriarPainel();
   EventSetMillisecondTimer(500);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   for(int i = 0; i < 6; i++)
     {
      if(Grade[i].h20  != INVALID_HANDLE) IndicatorRelease(Grade[i].h20);
      if(Grade[i].h50  != INVALID_HANDLE) IndicatorRelease(Grade[i].h50);
      if(Grade[i].h200 != INVALID_HANDLE) IndicatorRelease(Grade[i].h200);
     }
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| Atualiza Grade Paralela usando relogio real (GetTickCount64)     |
//+------------------------------------------------------------------+
void AtualizarGradeParalela()
  {
   ulong agoraMs = GetTickCount64();
   ulong janelaMs = (ulong)MathMax(5, InpJanelaDeltaSeg) * 1000;
   bool atualizarDerivada = (ultimaAmostraMs == 0 || (agoraMs - ultimaAmostraMs) >= janelaMs);
   double dtMin = (ultimaAmostraMs > 0) ? MathMax(0.08, (double)(agoraMs - ultimaAmostraMs) / 60000.0) : 0.25;

   for(int i = 0; i < 6; i++)
     {
      double v20, v50, v200;
      if(!LerUltimoValorMA(Grade[i].h20,  v20))  continue;
      if(!LerUltimoValorMA(Grade[i].h50,  v50))  continue;
      if(!LerUltimoValorMA(Grade[i].h200, v200)) continue;

      Grade[i].v20  = v20;
      Grade[i].v50  = v50;
      Grade[i].v200 = v200;

      Grade[i].dist20_50  = MathAbs(v20 - v50) / _Point;
      Grade[i].dist50_200 = MathAbs(v50 - v200) / _Point;

      if(v20 > v50 && v50 > v200)
         Grade[i].direcao = +1;
      else if(v20 < v50 && v50 < v200)
         Grade[i].direcao = -1;
      else
         Grade[i].direcao = 0;

      if(atualizarDerivada)
        {
         if(Grade[i].dist20_50_ant > 0.0)
            Grade[i].velPtsMin = (Grade[i].dist20_50 - Grade[i].dist20_50_ant) / dtMin;
         Grade[i].dist20_50_ant = Grade[i].dist20_50;
        }
     }

   if(atualizarDerivada)
      ultimaAmostraMs = agoraMs;
  }

string FormatTimerTF(ENUM_TIMEFRAMES tf)
  {
   datetime t0 = iTime(_Symbol, tf, 0);
   int rest = (int)((t0 + PeriodSeconds(tf)) - TimeCurrent());
   if(rest < 0) rest = 0;
   return StringFormat("%02d:%02d", rest / 60, rest % 60);
  }

//+------------------------------------------------------------------+
//| Criacao do Painel Didatico (11 linhas)                           |
//+------------------------------------------------------------------+
void CriarPainel()
  {
   int alturaPainel  = 245;
   int larguraPainel = 515;
   bool isLower = (InpCantoPainel == CORNER_LEFT_LOWER || InpCantoPainel == CORNER_RIGHT_LOWER);

   string bg = PFX + "BG";
   ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, InpCantoPainel);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, InpPainelX);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, isLower ? (InpPainelY + alturaPainel) : InpPainelY);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, larguraPainel);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, alturaPainel);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, InpCorFundo);
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, clrDodgerBlue);

   for(int row = 0; row < 11; row++)
     {
      string lbl = PFX + "L_" + IntegerToString(row);
      ObjectCreate(0, lbl, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, lbl, OBJPROP_CORNER, InpCantoPainel);
      ObjectSetInteger(0, lbl, OBJPROP_ANCHOR, isLower ? ANCHOR_LEFT_LOWER : ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0, lbl, OBJPROP_XDISTANCE, InpPainelX + 12);

      int yPos = isLower
                 ? (InpPainelY + alturaPainel - 22 - (row * 20))
                 : (InpPainelY + 10 + (row * 20));

      ObjectSetInteger(0, lbl, OBJPROP_YDISTANCE, yPos);
      ObjectSetString(0, lbl, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, lbl, OBJPROP_FONTSIZE, 9);
     }
  }

void DesenharPainel()
  {
   int qtdAlta = 0, qtdBaixa = 0;
   for(int i = 0; i < 6; i++)
     {
      if(Grade[i].direcao == 1) qtdAlta++;
      else if(Grade[i].direcao == -1) qtdBaixa++;
     }

   // Cabecalho + Placar de Confluencia para Leigos
   string placarTxt;
   color placarCor;
   if(qtdAlta >= 4)
     {
      placarTxt = StringFormat("PLACAR MACRO: %d de 6 EM ALTA (Compradores no Comando)", qtdAlta);
      placarCor = clrLime;
     }
   else if(qtdBaixa >= 4)
     {
      placarTxt = StringFormat("PLACAR MACRO: %d de 6 EM BAIXA (Vendedores no Comando)", qtdBaixa);
      placarCor = clrTomato;
     }
   else
     {
      placarTxt = StringFormat("PLACAR MACRO: ALTA %d x %d BAIXA (Mercado Dividido / Lateral)", qtdAlta, qtdBaixa);
      placarCor = clrGold;
     }

   ObjectSetString(0, PFX + "L_0", OBJPROP_TEXT, placarTxt);
   ObjectSetInteger(0, PFX + "L_0", OBJPROP_COLOR, placarCor);

   string colHeader = InpModoDidatico
                      ? "TEMPO | TENDENCIA | DIST. CURTA | DIST. LONGA | RITMO AGORA"
                      : "TF    | FLUXO     | REGUA 20-50 | REGUA 50-200| RITMO/MIN";
   ObjectSetString(0, PFX + "L_1", OBJPROP_TEXT, colHeader);
   ObjectSetInteger(0, PFX + "L_1", OBJPROP_COLOR, clrSilver);

   for(int i = 0; i < 6; i++)
     {
      string flx = InpModoDidatico
                   ? ((Grade[i].direcao == 1) ? "SUBINDO  " : ((Grade[i].direcao == -1) ? "CAINDO   " : "INDECISO "))
                   : ((Grade[i].direcao == 1) ? "ALTA     " : ((Grade[i].direcao == -1) ? "BAIXA    " : "CRUZ     "));

      string estado;
      if(InpModoDidatico)
         estado = (Grade[i].velPtsMin > 0.5) ? "ACELERANDO" : ((Grade[i].velPtsMin < -0.5) ? "FREANDO   " : "ESTAVEL   ");
      else
         estado = (Grade[i].velPtsMin > 0.5) ? "EXP" : ((Grade[i].velPtsMin < -0.5) ? "CNT" : "EST");

      string linha = StringFormat("%s   | %s | %8.0f pt | %8.0f pt | %s (%+.0f)",
                                  Grade[i].nome, flx, Grade[i].dist20_50, Grade[i].dist50_200,
                                  estado, Grade[i].velPtsMin);

      color cor = (Grade[i].direcao == 1) ? clrLimeGreen : ((Grade[i].direcao == -1) ? clrTomato : clrGold);
      ObjectSetString(0, PFX + "L_" + IntegerToString(i + 2), OBJPROP_TEXT, linha);
      ObjectSetInteger(0, PFX + "L_" + IntegerToString(i + 2), OBJPROP_COLOR, cor);
     }

   // Linha 8: Timer + Projecao
   double proj15m = Grade[1].velPtsMin * 15.0;
   double projH1  = Grade[2].velPtsMin * 60.0;
   string rodape = StringFormat("RELOGIO: M15[%s] Proj:%+.0fpt | H1[%s] Proj:%+.0fpt",
                                FormatTimerTF(PERIOD_M15), proj15m,
                                FormatTimerTF(PERIOD_H1),  projH1);
   ObjectSetString(0, PFX + "L_8", OBJPROP_TEXT, rodape);
   ObjectSetInteger(0, PFX + "L_8", OBJPROP_COLOR, clrAqua);

   // Linhas 9 e 10: Veredito Traduzido em Portugues Claro
   double precoAtual = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   bool acimaEma20 = (precoAtual > Grade[1].v20);
   string veredito1, veredito2;
   color vereditoCor;

   if(qtdBaixa >= 4 && !acimaEma20)
     {
      veredito1 = "LEITURA: Tendencia forte de QUEDA. Preco abaixo das medias.";
      veredito2 = "ACAO: Evite comprar no escuro; aguarde cruzamento confirmado.";
      vereditoCor = clrTomato;
     }
   else if(qtdBaixa >= 4 && acimaEma20)
     {
      veredito1 = "LEITURA: Tentativa de REPIQUE contra a tendencia macro de queda.";
      veredito2 = "ACAO: Cautela! Ainda ha resistencia das medias maiores acima.";
      vereditoCor = clrGold;
     }
   else if(qtdAlta >= 4 && acimaEma20)
     {
      veredito1 = "LEITURA: Tendencia forte de ALTA. Preco acima das medias.";
      veredito2 = "ACAO: Caminho favoravel para compras com stop abaixo da EMA 20.";
      vereditoCor = clrLime;
     }
   else
     {
      veredito1 = "LEITURA: Mercado em TRANSICAO / BRIGA entre compradores e vendedores.";
      veredito2 = "ACAO: Espere o placar definir pelo menos 4 de 6 tempos iguais.";
      vereditoCor = clrGold;
     }

   ObjectSetString(0, PFX + "L_9", OBJPROP_TEXT, veredito1);
   ObjectSetInteger(0, PFX + "L_9", OBJPROP_COLOR, vereditoCor);

   ObjectSetString(0, PFX + "L_10", OBJPROP_TEXT, veredito2);
   ObjectSetInteger(0, PFX + "L_10", OBJPROP_COLOR, clrWhite);
  }

//+------------------------------------------------------------------+
//| OnCalculate                                                      |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
  {
   int hCur20  = iMA(_Symbol, _Period, InpEmaRapida, 0, MODE_EMA, PRICE_CLOSE);
   int hCur50  = iMA(_Symbol, _Period, InpEmaMedia,  0, MODE_EMA, PRICE_CLOSE);
   int hCur200 = iMA(_Symbol, _Period, InpEmaLenta,  0, MODE_EMA, PRICE_CLOSE);

   if(hCur20 != INVALID_HANDLE)  { CopyBuffer(hCur20,  0, 0, rates_total, BufEma20);  IndicatorRelease(hCur20); }
   if(hCur50 != INVALID_HANDLE)  { CopyBuffer(hCur50,  0, 0, rates_total, BufEma50);  IndicatorRelease(hCur50); }
   if(hCur200 != INVALID_HANDLE) { CopyBuffer(hCur200, 0, 0, rates_total, BufEma200); IndicatorRelease(hCur200); }

   AtualizarGradeParalela();
   DesenharPainel();
   return rates_total;
  }

void OnTimer()
  {
   AtualizarGradeParalela();
   DesenharPainel();
   ChartRedraw();
  }
//+------------------------------------------------------------------+