//+------------------------------------------------------------------+
//|                             RoboCockpit_Post_Social_1080x1350.mq5|
//|                                                                  |
//|  INDICADOR PARA POSTAR NAS REDES SOCIAIS (Instagram / Facebook)  |
//|                                                                  |
//|  Ele NAO opera. Ele so desenha, sobre o grafico, um cartao       |
//|  1080 x 1350 px (formato 4:5 do Instagram) com os numeros do     |
//|  RoboCockpit: veredito, conviccao, luzes, conta, posicao e        |
//|  cadeia multi-timeframe. Tire um print do grafico e poste.        |
//|                                                                  |
//|  COMO USAR                                                        |
//|  1. Anexe num grafico (pode ser o mesmo do RoboCockpit).          |
//|  2. Ajuste a escala do grafico ate o cartao ocupar a tela.        |
//|  3. Esconda o painel do RoboCockpit se quiser o cartao limpo.     |
//|  4. Use o botao direito > Salvar como imagem (Ctrl+Alt+S).        |
//|                                                                  |
//|  IMPORTANTE: e um cartao de APRESENTACAO. Ele le os numeros      |
//|  reais da conta e do grafico onde esta rodando. Para postar o     |
//|  resultado real, rode junto com o RoboCockpit no mesmo grafico.   |
//+------------------------------------------------------------------+
#property copyright "ZE JOAO - assistente pessoal de Fabiano Pires"
#property version   "1.00"
#property indicator_chart_window
#property indicator_plots 0
#property description "Cartao 1080x1350 para redes sociais com os dados do RoboCockpit."

//====================================================================
//=========================== INPUTS =================================
//====================================================================
input group "== CARTAO SOCIAL =="
input int    InpMagic         = 3377195;   // Magic Number do RoboCockpit (para achar a posicao)
input string InpTitulo        = "ROBO COCKPIT";     // Titulo do cartao
input string InpSubtitulo     = "ESTRATEGIA TOTAL"; // Subtitulo
input string InpAssinatura    = "@seu.perfil";      // Assinatura (seu @)
input string InpRodape        = "Resultados passados nao garantem resultados futuros."; // Rodape
input bool   InpMostrarCadeia = true;      // Mostrar aneis multi-timeframe
input bool   InpMostrarConta  = true;      // Mostrar bloco de conta
input int    InpEscala        = 100;       // Escala do cartao (%) 70 a 140
input int    InpX             = 60;        // Posicao X
input int    InpY             = 40;        // Posicao Y

//====================================================================
//=========================== CORES ==================================
//====================================================================
#define C_BG    C'10,21,18'
#define C_PANEL C'16,31,42'
#define C_LINE  C'30,58,71'
#define C_TXT   C'240,246,246'
#define C_LBL   C'143,163,173'
#define C_GOOD  C'0,230,118'
#define C_CYAN  C'43,179,196'
#define C_AMB   C'245,166,35'
#define C_BAD   C'255,92,122'
#define C_BLUE  C'74,155,232'

#define PFX "RSOC_"
#define FONTE "Consolas"

int g_scale = 100;

//====================================================================
//========================== DESENHO =================================
//====================================================================
int S(const int v) { return (int)MathRound(v * g_scale / 100.0); }

void Rect(const string nome, const int x, const int y, const int w, const int h, const color cor)
{
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nome, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nome, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, nome, OBJPROP_BGCOLOR, cor);
   ObjectSetInteger(0, nome, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nome, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nome, OBJPROP_BACK, false);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
}

void Txt(const string nome, const int x, const int y, const string texto,
         const color cor, const int tam)
{
   if(ObjectFind(0, nome) < 0)
      ObjectCreate(0, nome, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nome, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, nome, OBJPROP_TEXT, texto);
   ObjectSetString(0, nome, OBJPROP_FONT, FONTE);
   ObjectSetInteger(0, nome, OBJPROP_FONTSIZE, tam);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nome, OBJPROP_ZORDER, 10);
}

//====================================================================
//=========================== DADOS ==================================
//====================================================================
double Media(const ENUM_TIMEFRAMES tf, const int periodo)
{
   int h = iMA(_Symbol, tf, periodo, 0, MODE_EMA, PRICE_CLOSE);
   if(h == INVALID_HANDLE) return 0.0;
   double b[];
   double v = 0.0;
   if(CopyBuffer(h, 0, 1, 1, b) == 1) v = b[0];
   IndicatorRelease(h);
   return v;
}

string Setas(const double preco, const double ema)
{
   if(ema <= 0.0) return "NEUTRO";
   if(preco > ema * 1.0002) return "ALTA";
   if(preco < ema * 0.9998) return "BAIXA";
   return "NEUTRO";
}

color CorSeta(const string s)
{
   if(s == "ALTA")  return C_GOOD;
   if(s == "BAIXA") return C_BAD;
   return C_LBL;
}

//====================================================================
//=========================== CARTAO =================================
//====================================================================
void DesenharCartao()
{
   g_scale = MathMax(60, MathMin(160, InpEscala));

   int X = InpX, Y = InpY;
   int W = S(520);
   int H = S(650);

   // fundo do cartao
   Rect(PFX+"bg",  X, Y, W, H, C_BG);
   Rect(PFX+"top", X, Y, W, S(4), C_CYAN);

   // cabecalho
   Txt(PFX+"tit", X+S(20), Y+S(18), InpTitulo, C_TXT, S(20));
   Txt(PFX+"sub", X+S(20), Y+S(46), InpSubtitulo, C_LBL, S(10));
   Txt(PFX+"par", X+S(20), Y+S(66), _Symbol + "  |  " + EnumToString(_Period), C_CYAN, S(10));

   double preco = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double emaM5  = Media(PERIOD_M5, 21);
   double emaM15 = Media(PERIOD_M15, 21);
   double emaH1  = Media(PERIOD_H1, 21);
   double emaH4  = Media(PERIOD_H4, 21);
   double emaD1  = Media(PERIOD_D1, 21);

   string tM5  = Setas(preco, emaM5);
   string tM15 = Setas(preco, emaM15);
   string tH1  = Setas(preco, emaH1);
   string tH4  = Setas(preco, emaH4);
   string tD1  = Setas(preco, emaD1);

   int alinh = 0;
   if(tM5=="ALTA") { if(tM15=="ALTA") alinh++; if(tH1=="ALTA") alinh++; if(tH4=="ALTA") alinh++; if(tD1=="ALTA") alinh++; }
   if(tM5=="BAIXA"){ if(tM15=="BAIXA") alinh++; if(tH1=="BAIXA") alinh++; if(tH4=="BAIXA") alinh++; if(tD1=="BAIXA") alinh++; }

   // veredito
   Rect(PFX+"vp", X+S(16), Y+S(90), W-S(32), S(88), C_PANEL);
   Txt(PFX+"v1", X+S(30), Y+S(100), "VEREDITO", C_LBL, S(9));
   string dir = (tM5=="ALTA") ? "COMPRA" : (tM5=="BAIXA" ? "VENDA" : "SEM DIRECAO");
   Txt(PFX+"v2", X+S(30), Y+S(114), (tM5=="ALTA"?"▲ ": (tM5=="BAIXA"?"▼ ":"• ")) + dir,
       CorSeta(tM5), S(22));
   Txt(PFX+"v3", X+S(30), Y+S(148), "ALINHAMENTO " + IntegerToString(alinh) + " / 4 TIMEFRAMES",
       C_LBL, S(9));
   // barra de alinhamento
   Rect(PFX+"vbt", X+W-S(230), Y+S(116), S(190), S(10), C_LINE);
   int wf = (int)MathRound(S(190) * alinh / 4.0);
   if(wf < 2) wf = 2;
   Rect(PFX+"vbf", X+W-S(230), Y+S(116), wf, S(10), CorSeta(tM5));

   // cadeia multi-TF
   int y = Y + S(192);
   if(InpMostrarCadeia)
   {
      Rect(PFX+"cp", X+S(16), y, W-S(32), S(74), C_PANEL);
      Txt(PFX+"c1", X+S(30), y+S(8), "CADEIA MULTI-TIMEFRAME", C_LBL, S(9));
      string tf[4] = {"M15","H1","H4","D1"};
      string vv[4];
      vv[0]=tM15; vv[1]=tH1; vv[2]=tH4; vv[3]=tD1;
      int larg = (W - S(60)) / 4;
      for(int i=0; i<4; i++)
      {
         int bx = X + S(30) + i*larg;
         Txt(PFX+"ct"+IntegerToString(i), bx, y+S(26), tf[i], C_LBL, S(10));
         Txt(PFX+"cv"+IntegerToString(i), bx, y+S(42), vv[i], CorSeta(vv[i]), S(13));
      }
      y += S(84);
   }

   // conta
   if(InpMostrarConta)
   {
      Rect(PFX+"ap", X+S(16), y, W-S(32), S(74), C_PANEL);
      Txt(PFX+"a1", X+S(30), y+S(8), "CONTA", C_LBL, S(9));
      double saldo = AccountInfoDouble(ACCOUNT_BALANCE);
      double eq    = AccountInfoDouble(ACCOUNT_EQUITY);
      Txt(PFX+"a2", X+S(30), y+S(26), "SALDO", C_LBL, S(9));
      Txt(PFX+"a3", X+S(30), y+S(42), "$ " + DoubleToString(saldo,2), C_TXT, S(14));
      Txt(PFX+"a4", X+S(250), y+S(26), "EQUITY", C_LBL, S(9));
      Txt(PFX+"a5", X+S(250), y+S(42), "$ " + DoubleToString(eq,2), C_TXT, S(14));
      y += S(84);
   }

   // posicao
   Rect(PFX+"pp", X+S(16), y, W-S(32), S(74), C_PANEL);
   Txt(PFX+"p1", X+S(30), y+S(8), "POSICAO", C_LBL, S(9));
   bool achou = false;
   for(int i=PositionsTotal()-1; i>=0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((long)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      achou = true;
      bool compra = ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double vol  = PositionGetDouble(POSITION_VOLUME);
      double pl   = PositionGetDouble(POSITION_PROFIT);
      Txt(PFX+"p2", X+S(30), y+S(26),
          (compra?"COMPRA ":"VENDA ") + DoubleToString(vol,2) + " lot",
          (compra?C_GOOD:C_BAD), S(15));
      Txt(PFX+"p3", X+S(30), y+S(50),
          "RESULTADO  " + (pl>=0?"+$ ":"-$ ") + DoubleToString(MathAbs(pl),2),
          (pl>=0?C_GOOD:C_BAD), S(11));
      break;
   }
   if(!achou)
   {
      Txt(PFX+"p0", X+S(30), y+S(30), "SEM POSICAO ABERTA", C_LBL, S(12));
      ObjectDelete(0, PFX+"p2"); ObjectDelete(0, PFX+"p3");
   }
   y += S(84);

   // rodape
   Txt(PFX+"r1", X+S(20), Y+H-S(48), InpAssinatura, C_CYAN, S(12));
   Txt(PFX+"r2", X+S(20), Y+H-S(28), InpRodape, C_LBL, S(8));
   Rect(PFX+"bot", X, Y+H-S(4), W, S(4), C_GOOD);

   ChartRedraw(0);
}

//====================================================================
//=========================== EVENTOS ================================
//====================================================================
int OnInit()
{
   g_scale = MathMax(60, MathMin(160, InpEscala));
   DesenharCartao();
   EventSetTimer(2);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, PFX);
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
   return rates_total;
}

void OnTimer()
{
   DesenharCartao();
}
//+------------------------------------------------------------------+
