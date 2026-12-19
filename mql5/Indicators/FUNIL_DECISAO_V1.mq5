//+------------------------------------------------------------------+
//|                                          FUNIL_DECISAO_V1.mq5    |
//|                                                                  |
//|  O FUNIL. Mil graos entram, uma colher de caldo sai.              |
//|                                                                  |
//|  ETAPA 1 - SENTIMENTO MAIOR (H4 + D1)                             |
//|      Preco do lado da MA50 e MA50 inclinada na mesma direcao.     |
//|      Os dois tem de concordar. Se nao concordam, o funil fecha    |
//|      aqui e nada mais e avaliado. (mata ~80% das barras)          |
//|                                                                  |
//|  ETAPA 2 - DIRECAO (M15 + M5)                                     |
//|      Tres votos por TF: Bollinger (posicao), cruzamento de MA     |
//|      (9x21) e MACD (linha x sinal). Precisa 2 de 3 em cada TF e   |
//|      os dois TFs na mesma direcao. (mata mais ~90% do resto)      |
//|                                                                  |
//|  ETAPA 3 - ESPACO (M1)                                            |
//|      Quanto do candle M1 ja foi consumido. Se sobrou menos que    |
//|      8x o spread, nao ha espaco para pagar o custo. ESPERA.       |
//|                                                                  |
//|  ETAPA 4 - GATILHO (10 segundos)                                  |
//|      Direcao dos ultimos 10s a favor e corpo >= 50%. ENTRA.       |
//|                                                                  |
//|  Nao opera. Publica o veredito em global variable para um EA.     |
//|  Grava cada ENTRA no CSV: e a colheita dos 10 metros quadrados.   |
//+------------------------------------------------------------------+
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_color1  clrNONE
#property indicator_label1  "FUNIL"

//--- entrada ---------------------------------------------------------
input group             "=== ETAPA 1: SENTIMENTO MAIOR ==="
input ENUM_TIMEFRAMES    InpMacroA          = PERIOD_H4;   // Macro A
input ENUM_TIMEFRAMES    InpMacroB          = PERIOD_D1;   // Macro B
input int                InpMacroMA         = 50;          // MA do macro
input int                InpMacroSlope      = 10;          // Barras para medir a inclinacao

input group             "=== ETAPA 2: DIRECAO (M15 + M5) ==="
input ENUM_TIMEFRAMES    InpDirA            = PERIOD_M15;  // Direcao A
input ENUM_TIMEFRAMES    InpDirB            = PERIOD_M5;   // Direcao B
input int                InpBolPeriod       = 20;          // Bollinger periodo
input double             InpBolDev          = 2.0;         // Bollinger desvio
input int                InpMaRapida        = 9;           // MA rapida
input int                InpMaLenta         = 21;          // MA lenta
input int                InpMacdFast        = 12;
input int                InpMacdSlow        = 26;
input int                InpMacdSignal      = 9;

input group             "=== ETAPA 3: ESPACO (M1) ==="
input int                InpAtrPeriodo      = 14;
input double             InpFolgaSpread     = 3.5;         // Restante minimo em multiplos do spread (teto: ATR_M1/spread)

input group             "=== ETAPA 4: GATILHO 10s ==="
input double             InpCorpoMin        = 50.0;        // Corpo minimo do 10s (%)
input int                InpMinTicks        = 6;           // Ticks minimos na janela de 10s

input group             "=== PAINEL E REGISTRO ==="
input int                InpX               = 12;
input int                InpY               = 24;
input int                InpFonte           = 9;
input bool               InpPublicar        = true;
input string             InpCsvNome         = "FUNIL_COLHEITA.csv";

//--- estados ---------------------------------------------------------
#define F_BLOQ_MACRO   0
#define F_BLOQ_DIRECAO 1
#define F_ESPERA       2
#define F_ESTICADO     3
#define F_INVERSO      4
#define F_ENTRA        5
#define F_SEMDADOS     6

double BufVazio[];

//--- (handles declarados abaixo)

//--- handles ---------------------------------------------------------
int hMacroMA[2];
int hBol[2];
int hMaF[2];
int hMaS[2];
int hMacd[2];
int hAtr = INVALID_HANDLE;

//--- estado ----------------------------------------------------------
int    g_direcao   = 0;      // +1 compra | -1 venda | 0 sem direcao
int    g_estado    = F_SEMDADOS;
int    g_macroA    = 0;
int    g_macroB    = 0;
int    g_dirA      = 0;
int    g_dirB      = 0;
int    g_microDir  = 0;
double g_microCorpo= 0.0;
int    g_microTicks= 0;
double g_consumido = 0.0;
double g_restante  = 0.0;
double g_atrM1     = 0.0;
int    g_spread    = 0;
int    g_entraHoje = 0;
datetime g_dia     = 0;
bool   g_entrou    = false;
string g_motivo    = "";
string g_ultimoGatilho = "";

//+------------------------------------------------------------------+
double Ponto() { return SymbolInfoDouble(_Symbol, SYMBOL_POINT); }

int SpreadPontos()
  {
   double a = 0.0, b = 0.0;
   if(!SymbolInfoDouble(_Symbol, SYMBOL_ASK, a)) return 0;
   if(!SymbolInfoDouble(_Symbol, SYMBOL_BID, b)) return 0;
   if(a <= b) return 0;
   return (int)MathRound((a - b) / Ponto());
  }

double Ler(const int h, const int buf, const int shift)
  {
   double v[];
   if(h == INVALID_HANDLE) return 0.0;
   if(CopyBuffer(h, buf, shift, 1, v) != 1) return 0.0;
   return v[0];
  }

string NomeEstado()
  {
   switch(g_estado)
     {
      case F_BLOQ_MACRO:   return "BLOQUEADO: MACRO";
      case F_BLOQ_DIRECAO: return "BLOQUEADO: DIRECAO";
      case F_ESPERA:       return "ESPERA (sem espaco)";
      case F_ESTICADO:     return "ESTICADO (ja foi)";
      case F_INVERSO:      return "INVERSO (sinal falhou)";
      case F_ENTRA:        return "ENTRA";
     }
   return "SEM DADOS";
  }

//+------------------------------------------------------------------+
//| ETAPA 1 - macro: +1/-1/0                                          |
//+------------------------------------------------------------------+
int MacroVoto(const int idx, const ENUM_TIMEFRAMES tf)
  {
   double ma  = Ler(hMacroMA[idx], 0, 1);
   double maA = Ler(hMacroMA[idx], 0, 1 + InpMacroSlope);
   double p   = iClose(_Symbol, tf, 1);
   if(ma <= 0.0 || p <= 0.0 || maA <= 0.0) return 0;
   if(p > ma && ma > maA) return  1;
   if(p < ma && ma < maA) return -1;
   return 0;
  }

//+------------------------------------------------------------------+
//| ETAPA 2 - direcao: 3 votos (BB, MA, MACD) em cada TF              |
//+------------------------------------------------------------------+
int DirecaoVoto(const int idx, const ENUM_TIMEFRAMES tf)
  {
   double base = Ler(hBol[idx], 0, 1);      // BB base (media)
   double p    = iClose(_Symbol, tf, 1);
   double f    = Ler(hMaF[idx], 0, 1);
   double s    = Ler(hMaS[idx], 0, 1);
   double mac  = Ler(hMacd[idx], 0, 1);
   double sig  = Ler(hMacd[idx], 1, 1);
   if(base <= 0.0 || p <= 0.0) return 0;

   int v = 0;
   if(p > base)  v++; else if(p < base)  v--;      // Bollinger
   if(f > s)     v++; else if(f < s)     v--;      // cruzamento de medias
   if(mac > sig) v++; else if(mac < sig) v--;      // MACD

   if(v >= 2)  return  1;
   if(v <= -2) return -1;
   return 0;
  }

//+------------------------------------------------------------------+
//| ETAPA 3 e 4 - micro                                              |
//+------------------------------------------------------------------+
void Micro()
  {
   g_spread = SpreadPontos();
   g_atrM1  = Ler(hAtr, 0, 1);

   double abre = iOpen(_Symbol, _Period, 0);
   double preco = 0.0, bid = 0.0, ask = 0.0;
   SymbolInfoDouble(_Symbol, SYMBOL_BID, bid);
   SymbolInfoDouble(_Symbol, SYMBOL_ASK, ask);
   preco = (g_direcao >= 0) ? bid : ask;
   if(abre <= 0.0 || preco <= 0.0) { g_consumido = 0.0; g_restante = 0.0; return; }

   g_consumido = MathAbs(preco - abre) / Ponto();
   g_restante  = MathMax(0.0, g_atrM1 / Ponto() - g_consumido);

   //--- 10 segundos
   MqlTick t[];
   long agora = (long)TimeCurrent() * 1000;
   int n = CopyTicks(_Symbol, t, COPY_TICKS_ALL, agora - 10000, 0);
   g_microTicks = n;
   g_microDir   = 0;
   g_microCorpo = 0.0;
   if(n < 2) return;

   double primeiro = t[0].bid, ultimo = t[n - 1].bid;
   double alto = primeiro, baixo = primeiro;
   for(int i = 1; i < n; i++)
     {
      if(t[i].bid <= 0.0) continue;
      if(t[i].bid > alto)  alto  = t[i].bid;
      if(t[i].bid < baixo) baixo = t[i].bid;
     }
   if(primeiro <= 0.0 || ultimo <= 0.0) return;
   if(ultimo > primeiro) g_microDir =  1;
   else if(ultimo < primeiro) g_microDir = -1;
   double range = alto - baixo;
   if(range > 0.0) g_microCorpo = 100.0 * MathAbs(ultimo - primeiro) / range;
  }

//+------------------------------------------------------------------+
//| o funil                                                           |
//+------------------------------------------------------------------+
void Avaliar()
  {
   g_direcao = 0;
   g_motivo  = "";
   g_spread  = SpreadPontos();
   g_atrM1   = Ler(hAtr, 0, 1);

   //--- ETAPA 1 ----------------------------------------------------
   g_macroA = MacroVoto(0, InpMacroA);
   g_macroB = MacroVoto(1, InpMacroB);
   if(g_macroA == 0 || g_macroB == 0 || g_macroA != g_macroB)
     {
      g_estado = F_BLOQ_MACRO;
      g_motivo = StringFormat("H4 %+d / D1 %+d", g_macroA, g_macroB);
      return;
     }
   int macro = g_macroA;

   //--- ETAPA 2 ----------------------------------------------------
   g_dirA = DirecaoVoto(0, InpDirA);
   g_dirB = DirecaoVoto(1, InpDirB);
   if(g_dirA != macro || g_dirB != macro)
     {
      g_estado = F_BLOQ_DIRECAO;
      g_motivo = StringFormat("%s %+d / %s %+d (macro %+d)",
                              EnumToString(InpDirA), g_dirA,
                              EnumToString(InpDirB), g_dirB, macro);
      return;
     }
   g_direcao = macro;

   //--- ETAPA 3 ----------------------------------------------------
   double abre = iOpen(_Symbol, _Period, 0);
   double preco = (macro > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                             : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(abre <= 0.0 || preco <= 0.0) { g_estado = F_SEMDADOS; return; }

   double andou = (preco - abre) * macro / Ponto();   // a favor, em pontos
   g_consumido = MathMax(0.0, andou);
   double atrPts = (g_atrM1 > 0.0) ? g_atrM1 / Ponto() : 0.0;
   g_restante = (atrPts > 0.0) ? MathMax(0.0, atrPts - g_consumido) : 0.0;

   //--- sinal invertido dentro do candle: rompeu o lado errado com forca
   double contra = (abre - preco) * macro / Ponto();
   if(atrPts > 0.0 && contra > 0.6 * atrPts)
     {
      g_estado = F_INVERSO;
      g_motivo = StringFormat("contra %.0f pts de %.0f", contra, atrPts);
      return;
     }

   //--- ja consumiu demais: o movimento ja foi
   if(atrPts > 0.0 && g_consumido > 1.5 * atrPts)
     {
      g_estado = F_ESTICADO;
      g_motivo = StringFormat("consumido %.0f / ATR %.0f", g_consumido, atrPts);
      return;
     }

   //--- nao ha espaco para pagar o spread
   if(g_restante < InpFolgaSpread * (double)g_spread)
     {
      g_estado = F_ESPERA;
      g_motivo = StringFormat("restante %.0f < %.0f (%.0fx spread %d)",
                              g_restante, InpFolgaSpread * g_spread, (int)InpFolgaSpread, g_spread);
      return;
     }

   //--- ETAPA 4 ----------------------------------------------------
   Micro();
   if(g_microTicks < InpMinTicks || g_microDir != macro || g_microCorpo < InpCorpoMin)
     {
      g_estado = F_ESPERA;
      g_motivo = StringFormat("10s dir %+d corpo %.0f%% ticks %d",
                              g_microDir, g_microCorpo, g_microTicks);
      return;
     }

   g_estado = F_ENTRA;
   g_motivo = StringFormat("restante %.0f pts | corpo %.0f%% | spread %d",
                           g_restante, g_microCorpo, g_spread);
  }

//+------------------------------------------------------------------+
//| painel                                                            |
//+------------------------------------------------------------------+
void Fundo(const string nome, const int x, const int y, const int w, const int h, const color bg)
  {
   if(ObjectFind(0, nome) < 0)
     {
      ObjectCreate(0, nome, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, nome, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, nome, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nome, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, nome, OBJPROP_BACK, false);
      ObjectSetInteger(0, nome, OBJPROP_XSIZE, w);
      ObjectSetInteger(0, nome, OBJPROP_YSIZE, h);
     }
   ObjectSetInteger(0, nome, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nome, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nome, OBJPROP_BGCOLOR, bg);
  }

void Texto(const string nome, const int x, const int y, const string txt,
           const color cor, const int fonte, const bool negrito)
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

string Marca(const int v) { return (v > 0) ? "COMPRA" : ((v < 0) ? "VENDA" : "---"); }
color  CorDe(const int v) { return (v > 0) ? C'0,190,110' : ((v < 0) ? C'210,55,70' : C'120,128,140'); }

void Desenhar()
  {
   int fs = InpFonte, h = fs + 6;
   int larg = 300, alt = h * 9 + 12;
   Fundo("FNL_BG", InpX - 4, InpY - 4, larg, alt, C'14,18,26');

   Texto("FNL_T", InpX + 4, InpY,
         StringFormat("FUNIL  %s  %s", _Symbol, EnumToString((ENUM_TIMEFRAMES)_Period)),
         clrWhiteSmoke, fs + 1, true);

   int y = InpY + h;

   Texto("FNL_1", InpX + 4, y,
         StringFormat("1 MACRO  H4 %-6s  D1 %-6s", Marca(g_macroA), Marca(g_macroB)),
         (g_macroA != 0 && g_macroA == g_macroB) ? clrLime : clrOrange, fs, false);
   y += h;

   Texto("FNL_2", InpX + 4, y,
         StringFormat("2 DIREC  M15 %-6s  M5 %-6s", Marca(g_dirA), Marca(g_dirB)),
         (g_direcao != 0) ? clrLime : clrOrange, fs, false);
   y += h;

   Texto("FNL_3", InpX + 4, y,
         StringFormat("3 ESPACO consumido %.0f / ATR %.0f  restam %.0f",
                      g_consumido, (g_atrM1 > 0 ? g_atrM1 / Ponto() : 0.0), g_restante),
         (g_restante >= InpFolgaSpread * g_spread) ? clrLime : clrOrange, fs, false);
   y += h;

   Texto("FNL_4", InpX + 4, y,
         StringFormat("4 10s    %-6s corpo %.0f%%  ticks %d",
                      Marca(g_microDir), g_microCorpo, g_microTicks),
         (g_microDir != 0 && g_microDir == g_direcao) ? clrLime : clrGray, fs, false);
   y += h;

   Texto("FNL_S", InpX + 4, y,
         StringFormat("spread %d pts | folga minima %.0f pts",
                      g_spread, InpFolgaSpread * g_spread),
         clrSilver, fs - 1, false);
   y += h;

   color corEst = (g_estado == F_ENTRA) ? C'0,190,110' : clrOrange;
   Fundo("FNL_VBG", InpX + 2, y, larg - 8, h + 4, corEst);
   Texto("FNL_V", InpX + 10, y + 2,
         StringFormat("VEREDITO: %s", NomeEstado()), clrBlack, fs + 1, true);
   y += h + 6;

   Texto("FNL_M", InpX + 4, y, g_motivo, clrSilver, fs - 1, false);
   y += h;

   Texto("FNL_C", InpX + 4, y,
         StringFormat("colheita hoje: %d   ultimo: %s", g_entraHoje, g_ultimoGatilho),
         clrGold, fs - 1, false);
  }

//+------------------------------------------------------------------+
//| publica                                                           |
//+------------------------------------------------------------------+
void Publicar()
  {
   if(!InpPublicar) return;
   string p = "FNL_" + _Symbol + "_" + IntegerToString((int)_Period) + "_";
   GlobalVariableSet(p + "ESTADO",   (double)g_estado);
   GlobalVariableSet(p + "ENTRA",    (double)(g_estado == F_ENTRA ? 1 : 0));
   GlobalVariableSet(p + "DIRECAO",  (double)g_direcao);
   GlobalVariableSet(p + "RESTANTE", g_restante);
   GlobalVariableSet(p + "SPREAD",   (double)g_spread);
   GlobalVariableSet(p + "HORA",     (double)TimeCurrent());
  }

//+------------------------------------------------------------------+
//| colheita: registra cada ENTRA (borda de subida)                   |
//+------------------------------------------------------------------+
void Registrar()
  {
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   datetime dia = StructToTime(dt);
   if(dia != g_dia) { g_dia = dia; g_entraHoje = 0; }

   bool agoraEntra = (g_estado == F_ENTRA);
   if(agoraEntra && !g_entrou)
     {
      g_entraHoje++;
      g_ultimoGatilho = TimeToString(TimeCurrent(), TIME_MINUTES | TIME_SECONDS);
      int fh = FileOpen(InpCsvNome, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
      if(fh != INVALID_HANDLE)
        {
         if(FileSize(fh) == 0)
            FileWrite(fh, "hora", "simbolo", "direcao", "consumido_pts",
                      "restante_pts", "atr_pts", "spread_pts", "corpo_10s");
         FileSeek(fh, 0, SEEK_END);
         FileWrite(fh, TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), _Symbol,
                   (g_direcao > 0 ? "COMPRA" : "VENDA"),
                   DoubleToString(g_consumido, 0), DoubleToString(g_restante, 0),
                   DoubleToString(g_atrM1 / Ponto(), 0), IntegerToString(g_spread),
                   DoubleToString(g_microCorpo, 0));
         FileClose(fh);
        }
     }
   g_entrou = agoraEntra;
  }

//+------------------------------------------------------------------+
void Atualizar()
  {
   g_spread = SpreadPontos();
   Avaliar();
   Desenhar();
   Publicar();
   Registrar();
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0, BufVazio, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "FUNIL DECISAO V1");

   hMacroMA[0] = iMA(_Symbol, InpMacroA, InpMacroMA, 0, MODE_EMA, PRICE_CLOSE);
   hMacroMA[1] = iMA(_Symbol, InpMacroB, InpMacroMA, 0, MODE_EMA, PRICE_CLOSE);

   hBol[0] = iBands(_Symbol, InpDirA, InpBolPeriod, 0, InpBolDev, PRICE_CLOSE);
   hBol[1] = iBands(_Symbol, InpDirB, InpBolPeriod, 0, InpBolDev, PRICE_CLOSE);

   hMaF[0] = iMA(_Symbol, InpDirA, InpMaRapida, 0, MODE_EMA, PRICE_CLOSE);
   hMaF[1] = iMA(_Symbol, InpDirB, InpMaRapida, 0, MODE_EMA, PRICE_CLOSE);
   hMaS[0] = iMA(_Symbol, InpDirA, InpMaLenta,  0, MODE_EMA, PRICE_CLOSE);
   hMaS[1] = iMA(_Symbol, InpDirB, InpMaLenta,  0, MODE_EMA, PRICE_CLOSE);

   hMacd[0] = iMACD(_Symbol, InpDirA, InpMacdFast, InpMacdSlow, InpMacdSignal, PRICE_CLOSE);
   hMacd[1] = iMACD(_Symbol, InpDirB, InpMacdFast, InpMacdSlow, InpMacdSignal, PRICE_CLOSE);

   hAtr = iATR(_Symbol, _Period, InpAtrPeriodo);

   for(int i = 0; i < 2; i++)
      if(hMacroMA[i] == INVALID_HANDLE || hBol[i] == INVALID_HANDLE ||
         hMaF[i] == INVALID_HANDLE || hMaS[i] == INVALID_HANDLE ||
         hMacd[i] == INVALID_HANDLE)
        {
         Print("Falha ao criar handles (macro/direcao) idx=", i);
         return INIT_FAILED;
        }
   if(hAtr == INVALID_HANDLE) { Print("Falha ao criar ATR"); return INIT_FAILED; }

   if(InpFolgaSpread <= 0.0) { Print("InpFolgaSpread deve ser > 0"); return INIT_PARAMETERS_INCORRECT; }
   EventSetTimer(1);
   Atualizar();
   PrintFormat("FUNIL_DECISAO_V1 iniciado | macro=%s/%s | direcao=%s/%s | folga=%.1fx spread",
               EnumToString(InpMacroA), EnumToString(InpMacroB),
               EnumToString(InpDirA), EnumToString(InpDirB), InpFolgaSpread);
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   for(int i = 0; i < 2; i++)
     {
      if(hMacroMA[i] != INVALID_HANDLE) IndicatorRelease(hMacroMA[i]);
      if(hBol[i]     != INVALID_HANDLE) IndicatorRelease(hBol[i]);
      if(hMaF[i]     != INVALID_HANDLE) IndicatorRelease(hMaF[i]);
      if(hMaS[i]     != INVALID_HANDLE) IndicatorRelease(hMaS[i]);
      if(hMacd[i]    != INVALID_HANDLE) IndicatorRelease(hMacd[i]);
     }
   if(hAtr != INVALID_HANDLE) IndicatorRelease(hAtr);

   int total = ObjectsTotal(0, -1, -1);
   for(int i = total - 1; i >= 0; i--)
     {
      string nm = ObjectName(0, i, -1, -1);
      if(StringFind(nm, "FNL_") == 0) ObjectDelete(0, nm);
     }
   ChartRedraw();
   PrintFormat("FUNIL_DECISAO_V1 encerrado. motivo=%d | sinais hoje=%d", reason, g_entraHoje);
  }

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total, const int prev_calculated,
                const datetime &time[], const double &open[], const double &high[],
                const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
  {
   if(rates_total <= 0) return 0;
   for(int i = prev_calculated; i < rates_total; i++) BufVazio[i] = EMPTY_VALUE;
   return rates_total;
  }

//+------------------------------------------------------------------+
void OnTimer()
  {
   Atualizar();
  }
//+------------------------------------------------------------------+
