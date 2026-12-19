//+------------------------------------------------------------------+
//|                                          MCP_COCKPIT_SKIN_V1.mq5 |
//|              MetaTreidar - Fabiano Correia Pires Monteiro         |
//|                                                                  |
//|  PELE UNIVERSAL DE COCKPIT.                                      |
//|  NAO OPERA. NAO ENVIA ORDEM. NAO MODIFICA POSICAO.                |
//|                                                                  |
//|  E um INDICADOR: pode ficar no mesmo grafico do seu robo sem      |
//|  interferir em nada. Ele le o mercado e a conta e desenha.        |
//|                                                                  |
//|  Regra de arquitetura: MOTOR != PELE != SINAL                     |
//|  O robo decide. A pele mostra. Um arquivo, tres produtos.         |
//+------------------------------------------------------------------+
#property copyright "MetaTreidar - Fabiano Correia Pires Monteiro"
#property link      "https://www.metatreidar.com.br"
#property version   "1.00"
#property description "Pele de cockpit universal. Nao opera: le mercado e conta e desenha."
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

//--- ESTILOS --------------------------------------------------------
enum ENUM_SKIN_ESTILO
  {
   SKIN_DARK_NEON  = 0,   // 0 - Dark Neon (preto + ciano)
   SKIN_SCIFI_AZUL = 1,   // 1 - Sci-Fi Azul (glass azul)
   SKIN_GRAFITE    = 2    // 2 - Grafite institucional
  };

//--- INPUTS ---------------------------------------------------------
input group "=== ESTILO E POSICAO ==="
input ENUM_SKIN_ESTILO InpEstilo  = SKIN_DARK_NEON;   // Estilo visual
input ENUM_BASE_CORNER InpCanto   = CORNER_LEFT_UPPER; // Canto (use os dois de cima)
input int    InpX        = 14;      // Distancia X
input int    InpY        = 24;      // Distancia Y
input int    InpLargura  = 318;     // Largura do painel
input int    InpFonte    = 9;       // Tamanho da fonte

input group "=== BLOCOS VISIVEIS ==="
input bool   InpMostrarMTF    = true;  // Mostrar bloco multi-timeframe
input bool   InpMostrarConta  = true;  // Mostrar bloco conta/risco
input bool   InpMostrarRegime = true;  // Mostrar bloco regime/tendencia

input group "=== TELEMETRIA ==="
input int    InpADXPeriodo    = 14;    // Periodo do ADX (regime)
input int    InpATRPeriodo    = 14;    // Periodo do ATR (volatilidade)
input int    InpEmaRapida     = 20;    // EMA rapida (direcao)
input int    InpEmaLenta      = 50;    // EMA lenta (direcao)

//--- PALETA ---------------------------------------------------------
color g_bg, g_hd, g_ac, g_tx, g_dm, g_ok, g_bad, g_gd;

//--- ESTADO ---------------------------------------------------------
string  g_pfx   = "";
string  g_sim   = "";
bool    g_handlesOk = false;

int     g_hAdx  = INVALID_HANDLE;
int     g_hAtr  = INVALID_HANDLE;

#define NMTF 4
ENUM_TIMEFRAMES g_tfMTF[NMTF];
string          g_nomeMTF[NMTF];
int             g_hEmaR[NMTF];
int             g_hEmaL[NMTF];

double  g_lucroHoje   = 0.0;
datetime g_ultHist    = 0;
ulong    g_ultDraw    = 0;

//--- LAYOUT ---------------------------------------------------------
#define NROWS 17
int g_linhaH  = 18;
int g_altura  = 350;
int g_baseY   = 0;

//+------------------------------------------------------------------+
//| Definicao da paleta                                              |
//+------------------------------------------------------------------+
void AplicarPaleta()
  {
   if(InpEstilo == SKIN_DARK_NEON)
     {
      g_bg = C'6,10,16';
      g_hd = C'0,52,64';
      g_ac = C'0,220,235';
      g_tx = C'205,218,232';
      g_dm = C'108,126,146';
      g_ok = C'40,220,120';
      g_bad= C'255,88,96';
      g_gd = C'255,190,60';
     }
   else if(InpEstilo == SKIN_SCIFI_AZUL)
     {
      g_bg = C'8,16,34';
      g_hd = C'18,44,88';
      g_ac = C'88,158,255';
      g_tx = C'212,226,246';
      g_dm = C'120,142,176';
      g_ok = C'0,206,255';
      g_bad= C'255,84,112';
      g_gd = C'130,198,255';
     }
   else
     {
      g_bg = C'26,28,32';
      g_hd = C'42,46,52';
      g_ac = C'198,206,218';
      g_tx = C'218,224,232';
      g_dm = C'132,140,152';
      g_ok = C'40,200,120';
      g_bad= C'230,90,84';
      g_gd = C'206,176,92';
     }
  }

//+------------------------------------------------------------------+
//| Primitivas de desenho                                            |
//+------------------------------------------------------------------+
void Rec(const string nome, const int x, const int y, const int w, const int h,
         const color fundo, const color borda)
  {
   string o = g_pfx + nome;
   if(ObjectFind(0, o) < 0)
      ObjectCreate(0, o, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_CORNER, InpCanto);
   ObjectSetInteger(0, o, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, o, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, o, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, fundo);
   ObjectSetInteger(0, o, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, o, OBJPROP_COLOR, borda);
   ObjectSetInteger(0, o, OBJPROP_BACK, false);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, o, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, o, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, o, OBJPROP_ZORDER, 100);
  }

void Lab(const string nome, const int x, const int y, const int w,
         const string txt, const color cor, const int fs)
  {
   string o = g_pfx + nome;
   if(ObjectFind(0, o) < 0)
      ObjectCreate(0, o, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_CORNER, InpCanto);
   ObjectSetInteger(0, o, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, o, OBJPROP_XSIZE, w);
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetString(0, o, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, o, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, o, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, o, OBJPROP_BACK, false);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, o, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, o, OBJPROP_ZORDER, 110);
  }

int Ydalinha(const int idx)
  {
   return g_baseY + 36 + idx * g_linhaH;
  }

//+------------------------------------------------------------------+
//| Leitura de indicadores                                           |
//+------------------------------------------------------------------+
bool LerBuf(const int handle, double &valor, const int shift = 0)
  {
   if(handle == INVALID_HANDLE)
      return false;
   double b[2];
   int c = CopyBuffer(handle, 0, shift, 2, b);
   if(c <= 0)
      return false;
   double v = (c == 2 && b[1] > 0.0) ? b[1] : b[0];
   if(v == EMPTY_VALUE)
      return false;
   valor = v;
   return true;
  }

string NomeTF(const ENUM_TIMEFRAMES tf)
  {
   string s = EnumToString(tf);
   StringReplace(s, "PERIOD_", "");
   return s;
  }

//+------------------------------------------------------------------+
//| Reinicia handles (simbolo ou periodo podem mudar)                |
//+------------------------------------------------------------------+
void LiberarHandles()
  {
   if(g_hAdx != INVALID_HANDLE) { IndicatorRelease(g_hAdx); g_hAdx = INVALID_HANDLE; }
   if(g_hAtr != INVALID_HANDLE) { IndicatorRelease(g_hAtr); g_hAtr = INVALID_HANDLE; }
   for(int i = 0; i < NMTF; i++)
     {
      if(g_hEmaR[i] != INVALID_HANDLE) { IndicatorRelease(g_hEmaR[i]); g_hEmaR[i] = INVALID_HANDLE; }
      if(g_hEmaL[i] != INVALID_HANDLE) { IndicatorRelease(g_hEmaL[i]); g_hEmaL[i] = INVALID_HANDLE; }
     }
  }

bool CriarHandles()
  {
   g_hAdx = iADX(_Symbol, _Period, InpADXPeriodo);
   g_hAtr = iATR(_Symbol, _Period, InpATRPeriodo);
   if(g_hAdx == INVALID_HANDLE || g_hAtr == INVALID_HANDLE)
      return false;

   for(int i = 0; i < NMTF; i++)
     {
      g_hEmaR[i] = iMA(_Symbol, g_tfMTF[i], InpEmaRapida, 0, MODE_EMA, PRICE_CLOSE);
      g_hEmaL[i] = iMA(_Symbol, g_tfMTF[i], InpEmaLenta,  0, MODE_EMA, PRICE_CLOSE);
      if(g_hEmaR[i] == INVALID_HANDLE || g_hEmaL[i] == INVALID_HANDLE)
         return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Dados de conta                                                   |
//+------------------------------------------------------------------+
double LucroFechadoHoje()
  {
   ulong agora = GetTickCount64() / 1000;
   if(g_ultHist != 0 && (agora - (ulong)g_ultHist) < 3)
      return g_lucroHoje;

   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   dt.hour = 0;
   dt.min  = 0;
   dt.sec  = 0;
   datetime inicio = StructToTime(dt);

   double soma = 0.0;
   if(HistorySelect(inicio, TimeCurrent() + 60))
     {
      int total = HistoryDealsTotal();
      for(int i = 0; i < total; i++)
        {
         ulong tk = HistoryDealGetTicket(i);
         if(tk == 0)
            continue;
         if(HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol)
            continue;
         long entry = HistoryDealGetInteger(tk, DEAL_ENTRY);
         if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY)
            continue;
         soma += HistoryDealGetDouble(tk, DEAL_PROFIT)
               + HistoryDealGetDouble(tk, DEAL_SWAP)
               + HistoryDealGetDouble(tk, DEAL_COMMISSION);
        }
     }
   g_lucroHoje = soma;
   g_ultHist   = (datetime)agora;
   return soma;
  }

int    g_posQtd   = 0;
double g_posVol   = 0.0;
double g_posLucro = 0.0;

void LerPosicoes()
  {
   g_posQtd = 0;
   g_posVol = 0.0;
   g_posLucro = 0.0;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      g_posQtd++;
      g_posVol   += PositionGetDouble(POSITION_VOLUME);
      g_posLucro += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
  }

//+------------------------------------------------------------------+
//| Desenho principal                                                |
//+------------------------------------------------------------------+
void Desenhar()
  {
   int W = InpLargura;
   int lineH = InpFonte + 9;
   g_linhaH = lineH;

   int linhas = 1;                        // titulo
   int corpo  = 8;                        // fixas
   if(InpMostrarRegime) corpo += 4;
   if(InpMostrarMTF)    corpo += 2;
   if(InpMostrarConta)  corpo += 4;
   corpo += 2;                            // separadores / rodape

   g_altura = 36 + corpo * lineH + 10;

   // Posicao vertical: nos cantos de baixo, mede a partir do rodape
   int H = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   bool embaixo = (InpCanto == CORNER_LEFT_LOWER || InpCanto == CORNER_RIGHT_LOWER);
   g_baseY = embaixo ? (H - g_altura - InpY) : InpY;
   if(g_baseY < 0)
      g_baseY = 0;

   // Fundo e cabecalho
   Rec("BG", InpX, g_baseY, W, g_altura, g_bg, g_ac);
   Rec("HD", InpX, g_baseY, W, 30, g_hd, g_ac);
   Rec("AC", InpX, g_baseY + 28, W, 2, g_ac, g_ac);

   // Cabecalho
   Lab("TIT", InpX + 12, g_baseY + 7, W - 24,
       "MCP COCKPIT  //  " + _Symbol + "  " + NomeTF((ENUM_TIMEFRAMES)_Period), g_ac, InpFonte + 1);

   // Linha de status (direita do cabecalho)
   string rel = TimeToString(TimeCurrent(), TIME_SECONDS);
   Lab("CLK", InpX + W - 88, g_baseY + 7, 78, rel, g_dm, InpFonte);

   int r = 0;

   //--- simbolo / preco / spread
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double spr = (ask > 0.0 && bid > 0.0) ? (ask - bid) / _Point : 0.0;
   Lab("R0", InpX + 12, Ydalinha(r++), W - 24,
       StringFormat("PRECO %.5f   SPR %.0f pt", bid, spr), g_tx, InpFonte);
   Lab("S0", InpX + 12, Ydalinha(r++), W - 24,
       "----------------------------------------", g_dm, InpFonte - 2);

   //--- regime
   if(InpMostrarRegime)
     {
      double adx = 0.0, atr = 0.0;
      bool temAdx = LerBuf(g_hAdx, adx);
      bool temAtr = LerBuf(g_hAtr, atr);

      string classeAdx = "SEM DADO";
      color  corAdx    = g_dm;
      if(temAdx)
        {
         if(adx >= 25.0)      { classeAdx = "TENDENCIA"; corAdx = g_ok;  }
         else if(adx <= 20.0) { classeAdx = "LATERAL";   corAdx = g_gd;  }
         else                 { classeAdx = "TRANSICAO"; corAdx = g_tx;  }
        }
      Lab("R1", InpX + 12, Ydalinha(r++), W - 24,
          StringFormat("REGIME  ADX %.1f  %s", adx, classeAdx), corAdx, InpFonte);

      double atrPts = temAtr ? atr / _Point : 0.0;
      string volCls = "BAIXA";
      color  volCor = g_dm;
      if(temAtr)
        {
         double rng = (ask > 0.0 && bid > 0.0) ? (ask - bid) / _Point : 1.0;
         if(atrPts > rng * 60.0)      { volCls = "ALTA";  volCor = g_bad; }
         else if(atrPts > rng * 20.0) { volCls = "MEDIA"; volCor = g_gd;  }
         else                         { volCls = "BAIXA"; volCor = g_ok;  }
        }
      Lab("R2", InpX + 12, Ydalinha(r++), W - 24,
          StringFormat("VOLAT   ATR %.0f pt  %s", atrPts, volCls), volCor, InpFonte);

      // direcao no timeframe do grafico
      double er = 0.0, el = 0.0;
      string dirTxt = "SEM DADO";
      color  dirCor = g_dm;
      if(LerBuf(g_hEmaR[1], er) && LerBuf(g_hEmaL[1], el))
        {
         if(er > el) { dirTxt = "ALTA";  dirCor = g_ok;  }
         else        { dirTxt = "BAIXA"; dirCor = g_bad; }
        }
      Lab("R3", InpX + 12, Ydalinha(r++), W - 24,
          "DIRECAO " + dirTxt + "  (EMA " + IntegerToString(InpEmaRapida) + "/" + IntegerToString(InpEmaLenta) + ")", dirCor, InpFonte);

      Lab("S1", InpX + 12, Ydalinha(r++), W - 24,
          "----------------------------------------", g_dm, InpFonte - 2);
     }

   //--- multi timeframe
   if(InpMostrarMTF)
     {
      string linha1 = "MTF  ";
      string linha2 = "     ";
      for(int i = 0; i < NMTF; i++)
        {
         double a = 0.0, b = 0.0;
         string seta = "=";
         if(LerBuf(g_hEmaR[i], a) && LerBuf(g_hEmaL[i], b))
            seta = (a > b) ? "^" : "v";
         if(i < 2)
            linha1 += StringFormat("%-4s %s   ", g_nomeMTF[i], seta);
         else
            linha2 += StringFormat("%-4s %s   ", g_nomeMTF[i], seta);
        }
      Lab("R4", InpX + 12, Ydalinha(r++), W - 24, linha1, g_ac, InpFonte);
      Lab("R5", InpX + 12, Ydalinha(r++), W - 24, linha2, g_ac, InpFonte);
      Lab("S2", InpX + 12, Ydalinha(r++), W - 24,
          "----------------------------------------", g_dm, InpFonte - 2);
     }

   //--- conta
   if(InpMostrarConta)
     {
      color corPos = (g_posLucro > 0.0) ? g_ok : ((g_posLucro < 0.0) ? g_bad : g_tx);
      Lab("R6", InpX + 12, Ydalinha(r++), W - 24,
          StringFormat("POSICOES %d   VOL %.2f   FLUT %+.2f", g_posQtd, g_posVol, g_posLucro), corPos, InpFonte);

      double hoje = LucroFechadoHoje();
      color corHoje = (hoje > 0.0) ? g_ok : ((hoje < 0.0) ? g_bad : g_tx);
      Lab("R7", InpX + 12, Ydalinha(r++), W - 24,
          StringFormat("HOJE (fechado) %+.2f", hoje), corHoje, InpFonte);

      double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
      double mrg = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      Lab("R8", InpX + 12, Ydalinha(r++), W - 24,
          StringFormat("EQUITY %.2f   LIVRE %.2f", eq, mrg), g_tx, InpFonte);

      double nivel = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
      color corNiv = (nivel > 0.0 && nivel < 200.0) ? g_bad : g_tx;
      Lab("R9", InpX + 12, Ydalinha(r++), W - 24,
          StringFormat("NIVEL MARGEM %s", (nivel > 0.0 ? DoubleToString(nivel, 0) + "%" : "--")), corNiv, InpFonte);

      Lab("S3", InpX + 12, Ydalinha(r++), W - 24,
          "----------------------------------------", g_dm, InpFonte - 2);
     }

   //--- rodape: tempo restante do candle
   datetime t0 = iTime(_Symbol, _Period, 0);
   int rest = 0;
   if(t0 > 0)
      rest = (int)((t0 + PeriodSeconds(_Period)) - TimeCurrent());
   if(rest < 0)
      rest = 0;
   Lab("R10", InpX + 12, Ydalinha(r++), W - 24,
       StringFormat("FECHA CANDLE  %02d:%02d   |   %s", rest / 60, rest % 60,
                    (g_handlesOk ? "SKIN OK" : "SEM HANDLES")), g_dm, InpFonte);
  }

//+------------------------------------------------------------------+
//| Eventos                                                          |
//+------------------------------------------------------------------+
int OnInit()
  {
   AplicarPaleta();

   g_sim = _Symbol;
   g_pfx = "SKIN_" + IntegerToString(ChartID()) + "_";

   g_tfMTF[0] = PERIOD_M5;  g_nomeMTF[0] = "M5";
   g_tfMTF[1] = PERIOD_M15; g_nomeMTF[1] = "M15";
   g_tfMTF[2] = PERIOD_H1;  g_nomeMTF[2] = "H1";
   g_tfMTF[3] = PERIOD_H4;  g_nomeMTF[3] = "H4";

   for(int i = 0; i < NMTF; i++)
     {
      g_hEmaR[i] = INVALID_HANDLE;
      g_hEmaL[i] = INVALID_HANDLE;
     }

   g_handlesOk = CriarHandles();
   if(!g_handlesOk)
     {
      Print("MCP_COCKPIT_SKIN: falha ao criar handles de indicador no OnInit.");
      // Nao falha o carregamento: a pele ainda mostra conta e preco.
     }

   LerPosicoes();
   Desenhar();

   EventSetMillisecondTimer(700);
   ChartRedraw(0);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   LiberarHandles();
   ObjectsDeleteAll(0, g_pfx);
   ChartRedraw(0);
  }

void OnTimer()
  {
   // Simbolo ou periodo do grafico mudou: os handles antigos nao servem.
   if(g_sim != _Symbol)
     {
      g_sim = _Symbol;
      LiberarHandles();
      g_handlesOk = CriarHandles();
     }

   LerPosicoes();
   Desenhar();
   ChartRedraw(0);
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
   // A pele nao calcula serie. Redesenha no maximo 4x por segundo.
   ulong agora = GetTickCount64();
   if(agora - g_ultDraw > 250)
     {
      g_ultDraw = agora;
      LerPosicoes();
      Desenhar();
      ChartRedraw(0);
     }
   return rates_total;
  }
//+------------------------------------------------------------------+
