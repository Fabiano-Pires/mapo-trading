//+------------------------------------------------------------------+
//|                                        META_CHART_GRID_HUB_V1.mq5 |
//|              MetaTreidar - Fabiano Correia Pires Monteiro         |
//|  HUB de GRADE: abre graficos REAIS do MetaTrader 5, um por canal. |
//|  Nada e desenhado em Canvas: cada janela e do proprio terminal,   |
//|  leve, arrastavel, redimensionavel, com seus candles e escala.    |
//|  Aplica KITS de indicadores (templates) e traz GUIA na tela.      |
//+------------------------------------------------------------------+
#property copyright "MetaTreidar - Fabiano Correia Pires Monteiro"
#property link      "https://www.metatreidar.com.br"
#property version   "1.00"
#property description "Hub de grade de graficos reais MT5 + kits de indicadores + guia didatico."

//--- AVISO DE SEGURANCA ---------------------------------------------
// Este EA NAO abre, fecha nem modifica ordens. Ele apenas gerencia
// JANELAS de grafico. Aviso: ChartApplyTemplate pode carregar junto
// um Expert Advisor que esteja salvo no template. Confira o template
// antes de aplicar em conta real.

#define NSLOT 6

//--- INPUTS ---------------------------------------------------------
input group "=== APARENCIA DO PAINEL ==="
input int    InpFonte   = 9;                 // Tamanho da fonte
input int    InpPainelX = 12;                // Distancia da borda esquerda
input int    InpPainelY = 26;                // Distancia do topo
input color  InpFundo   = C'10,14,22';       // Cor do fundo
input color  InpBorda   = C'70,85,110';      // Cor da borda

input group "=== CANAIS DA GRADE (simbolo vazio = canal desligado) ==="
input string          InpSim1 = "XAUUSD";
input ENUM_TIMEFRAMES InpTf1  = PERIOD_M5;
input string          InpSim2 = "EURUSD";
input ENUM_TIMEFRAMES InpTf2  = PERIOD_M5;
input string          InpSim3 = "GBPUSD";
input ENUM_TIMEFRAMES InpTf3  = PERIOD_M15;
input string          InpSim4 = "USDJPY";
input ENUM_TIMEFRAMES InpTf4  = PERIOD_M15;
input string          InpSim5 = "BTCUSD";
input ENUM_TIMEFRAMES InpTf5  = PERIOD_M15;
input string          InpSim6 = "HW_100";          // vazio = desligado
input ENUM_TIMEFRAMES InpTf6  = PERIOD_H1;

input group "=== KITS DE INDICADORES (nomes de template do MT5) ==="
input string InpKit1      = "";              // Kit 1 (vazio usa HUB_KIT_1)
input string InpKit2      = "";              // Kit 2 (vazio usa HUB_KIT_2)
input string InpKit3      = "";              // Kit 3 (vazio usa HUB_KIT_3)
input string InpKitRussa  = "";              // Template onde a Boneca Russa foi salva
input bool   InpKitAoAbrir = false;          // Aplicar Kit 1 ao abrir os graficos
input bool   InpFecharAoRemover = false;     // Fechar os graficos ao remover o EA

input group "=== INDICADORES DE VERIFICACAO (nomes em MQL5\\Indicators) ==="
input string InpIndEstrutura = "FELIPE_AMORIM_SMC_PRO_V3";   // Estrutura / rompimento / FVG
input string InpIndRussa     = "BONECA_RUSSA_VISUAL_PRO";    // Boneca Russa (verificacao)

//--- GLOBAIS --------------------------------------------------------
string           g_pfx = "";
long             g_id[NSLOT];
string           g_sim[NSLOT];
ENUM_TIMEFRAMES  g_tf[NSLOT];
int              g_foco      = 0;
bool             g_soFoco    = false;
bool             g_guia      = false;
string           g_status    = "Pronto. Clique em ABRIR GRADE.";
string           g_kit1      = "";
string           g_kit2      = "";
string           g_kit3      = "";
string           g_kitRussa  = "";
string           g_mw[];                     // simbolos do Market Watch
int              g_hInd[NSLOT][2];           // handles dos indicadores por canal
string           g_hSim[NSLOT];              // simbolo usado na criacao do handle
ENUM_TIMEFRAMES  g_hTf[NSLOT];               // periodo usado na criacao do handle
ENUM_TIMEFRAMES  g_tfs[] = {PERIOD_M1, PERIOD_M2, PERIOD_M3, PERIOD_M5, PERIOD_M10,
                            PERIOD_M15, PERIOD_M30, PERIOD_H1, PERIOD_H2, PERIOD_H4,
                            PERIOD_D1, PERIOD_W1, PERIOD_MN1};

//--- constantes de layout -------------------------------------------
#define PW        344
#define PH        404
#define ROW_H     22
#define ROW_Y0    74
#define BTN_H     20

//+------------------------------------------------------------------+
//| Utilitarios                                                      |
//+------------------------------------------------------------------+
string TFName(const ENUM_TIMEFRAMES tf)
  {
   string s = EnumToString(tf);
   StringReplace(s, "PERIOD_", "");
   return s;
  }

string NomeComTpl(const string nome, const string padrao)
  {
   string n = (StringLen(nome) > 0) ? nome : padrao;
   if(StringFind(n, ".tpl") < 0)
      n += ".tpl";
   return n;
  }

bool ChartVivo(const long id)
  {
   if(id <= 0)
      return false;
   string s = ChartSymbol(id);
   return (StringLen(s) > 0);
  }

void CarregarMarketWatch()
  {
   ArrayResize(g_mw, 0);
   int tot = SymbolsTotal(true);
   for(int i = 0; i < tot; i++)
     {
      string s = SymbolName(i, true);
      if(StringLen(s) == 0)
         continue;
      int k = ArraySize(g_mw);
      ArrayResize(g_mw, k + 1);
      g_mw[k] = s;
     }
   if(ArraySize(g_mw) == 0)
     {
      ArrayResize(g_mw, 1);
      g_mw[0] = _Symbol;
     }
  }

int TfIdx(const ENUM_TIMEFRAMES tf)
  {
   int n = ArraySize(g_tfs);
   for(int i = 0; i < n; i++)
      if(g_tfs[i] == tf)
         return i;
   return 3; // M5 como fallback
  }

//+------------------------------------------------------------------+
//| Desenho de objetos do painel                                     |
//+------------------------------------------------------------------+
void Rect(const string nome, const int x, const int y, const int w, const int h,
          const color fundo, const color borda)
  {
   string o = g_pfx + nome;
   if(ObjectFind(0, o) < 0)
      ObjectCreate(0, o, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, InpPainelX + x);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, InpPainelY + y);
   ObjectSetInteger(0, o, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, o, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, fundo);
   ObjectSetInteger(0, o, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, o, OBJPROP_COLOR, borda);
   ObjectSetInteger(0, o, OBJPROP_BACK, false);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, o, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, o, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, o, OBJPROP_ZORDER, 200);
  }

void Lbl(const string nome, const int x, const int y, const int w,
         const string txt, const color cor, const int fs = 0)
  {
   string o = g_pfx + nome;
   if(ObjectFind(0, o) < 0)
      ObjectCreate(0, o, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, InpPainelX + x);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, InpPainelY + y);
   ObjectSetInteger(0, o, OBJPROP_XSIZE, w);
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetString(0, o, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, o, OBJPROP_FONTSIZE, (fs > 0) ? fs : InpFonte);
   ObjectSetInteger(0, o, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, o, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, o, OBJPROP_ZORDER, 300);
  }

void Btn(const string nome, const int x, const int y, const int w, const int h,
         const string txt, const color fundo, const color fonte = clrWhite, const int fs = 0)
  {
   string o = g_pfx + nome;
   if(ObjectFind(0, o) < 0)
      ObjectCreate(0, o, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, InpPainelX + x);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, InpPainelY + y);
   ObjectSetInteger(0, o, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, o, OBJPROP_YSIZE, h);
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetString(0, o, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, o, OBJPROP_FONTSIZE, (fs > 0) ? fs : InpFonte);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, fundo);
   ObjectSetInteger(0, o, OBJPROP_COLOR, fonte);
   ObjectSetInteger(0, o, OBJPROP_BORDER_COLOR, InpBorda);
   ObjectSetInteger(0, o, OBJPROP_STATE, false);
   ObjectSetInteger(0, o, OBJPROP_BACK, false);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, o, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, o, OBJPROP_ZORDER, 300);
  }

void SetTxt(const string nome, const string txt, const color cor = clrNONE)
  {
   string o = g_pfx + nome;
   if(ObjectFind(0, o) < 0)
      return;
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   if(cor != clrNONE)
      ObjectSetInteger(0, o, OBJPROP_COLOR, cor);
  }

void SetBg(const string nome, const color cor)
  {
   string o = g_pfx + nome;
   if(ObjectFind(0, o) < 0)
      return;
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, cor);
  }

//+------------------------------------------------------------------+
//| Preparacao estetica dos graficos abertos                         |
//+------------------------------------------------------------------+
void PrepararGrafico(const long id)
  {
   ChartSetInteger(id, CHART_MODE, CHART_CANDLES);
   ChartSetInteger(id, CHART_SHOW_GRID, false);
   ChartSetInteger(id, CHART_SHIFT, true);
   ChartSetInteger(id, CHART_AUTOSCROLL, true);
   ChartSetInteger(id, CHART_SHOW_PERIOD_SEP, true);
   ChartSetInteger(id, CHART_SHOW_ASK_LINE, true);
   ChartSetInteger(id, CHART_SHOW_BID_LINE, true);
   ChartSetInteger(id, CHART_SHOW_VOLUMES, CHART_VOLUME_HIDE);
   ChartSetInteger(id, CHART_COLOR_BACKGROUND, C'8,10,16');
   ChartSetInteger(id, CHART_COLOR_GRID, C'28,34,46');
   ChartSetInteger(id, CHART_COLOR_FOREGROUND, C'180,190,205');
   ChartSetInteger(id, CHART_COLOR_CANDLE_BULL, C'22,163,74');
   ChartSetInteger(id, CHART_COLOR_CANDLE_BEAR, C'220,38,38');
   ChartSetInteger(id, CHART_COLOR_CHART_UP, C'22,163,74');
   ChartSetInteger(id, CHART_COLOR_CHART_DOWN, C'220,38,38');
   ChartSetInteger(id, CHART_COLOR_CHART_LINE, C'200,205,215');
   ChartSetInteger(id, CHART_COLOR_ASK, C'235,80,80');
   ChartSetInteger(id, CHART_COLOR_BID, C'80,150,235');
   ChartSetInteger(id, CHART_SCALE, 2);
  }

//+------------------------------------------------------------------+
//| Acoes da grade                                                   |
//+------------------------------------------------------------------+
void AbrirGrade()
  {
   int abertos = 0, falhas = 0;
   for(int i = 0; i < NSLOT; i++)
     {
      if(StringLen(g_sim[i]) == 0)
         continue;
      if(ChartVivo(g_id[i]))
        {
         abertos++;
         continue;
        }
      if(!SymbolSelect(g_sim[i], true))
        {
         falhas++;
         g_status = "Simbolo indisponivel: " + g_sim[i];
         continue;
        }
      long id = ChartOpen(g_sim[i], g_tf[i]);
      if(id == 0)
        {
         falhas++;
         g_status = "Falha ao abrir " + g_sim[i];
         continue;
        }
      g_id[i] = id;
      PrepararGrafico(id);
      if(InpKitAoAbrir && StringLen(g_kit1) > 0)
         ChartApplyTemplate(id, g_kit1);
      abertos++;
     }
   g_status = StringFormat("Grade: %d canal(is) aberto(s), %d falha(s).", abertos, falhas);
  }

void FecharGrade()
  {
   for(int i = 0; i < NSLOT; i++)
     {
      if(ChartVivo(g_id[i]))
         ChartClose(g_id[i]);
      g_id[i] = 0;
     }
   g_status = "Grade fechada.";
  }

void CicloSimbolo(const int slot, const int passo)
  {
   int n = ArraySize(g_mw);
   if(n <= 0)
      return;
   int pos = -1;
   for(int i = 0; i < n; i++)
      if(g_mw[i] == g_sim[slot])
        {
         pos = i;
         break;
        }
   if(pos < 0)
      pos = 0;
   pos = (pos + passo + n * 4) % n;
   g_sim[slot] = g_mw[pos];
   SymbolSelect(g_sim[slot], true);
   if(ChartVivo(g_id[slot]))
      ChartSetSymbolPeriod(g_id[slot], g_sim[slot], g_tf[slot]);
   g_status = StringFormat("Canal %d -> %s", slot + 1, g_sim[slot]);
  }

void CicloTempo(const int slot, const int passo)
  {
   int n = ArraySize(g_tfs);
   int pos = TfIdx(g_tf[slot]);
   pos = (pos + passo + n * 4) % n;
   g_tf[slot] = g_tfs[pos];
   if(ChartVivo(g_id[slot]))
      ChartSetSymbolPeriod(g_id[slot], g_sim[slot], g_tf[slot]);
   g_status = StringFormat("Canal %d -> %s", slot + 1, TFName(g_tf[slot]));
  }

void AplicarKit(const string kit, const bool soFoco)
  {
   if(StringLen(kit) == 0)
     {
      g_status = "Kit vazio: configure o nome do template nos inputs.";
      return;
     }
   int ok = 0, err = 0;
   for(int i = 0; i < NSLOT; i++)
     {
      if(soFoco && i != g_foco)
         continue;
      if(!ChartVivo(g_id[i]))
         continue;
      if(ChartApplyTemplate(g_id[i], kit))
         ok++;
      else
         err++;
     }
   if(ok + err == 0)
      g_status = "Nenhum grafico aberto para aplicar o kit.";
   else
      g_status = StringFormat("Kit %s: %d aplicado(s), %d falha(s).", kit, ok, err);
  }

int LimparIndicadores(const long id)
  {
   if(!ChartVivo(id))
      return 0;
   int removidos = 0;
   int janelas = (int)ChartGetInteger(id, CHART_WINDOWS_TOTAL);
   for(int w = janelas - 1; w >= 0; w--)
     {
      for(int guard = 0; guard < 64; guard++)
        {
         int total = ChartIndicatorsTotal(id, w);
         if(total <= 0)
            break;
         string nome = ChartIndicatorName(id, w, 0);
         if(StringLen(nome) == 0)
            break;
         if(!ChartIndicatorDelete(id, w, nome))
            break;
         removidos++;
        }
     }
   return removidos;
  }

//--- Indicadores de verificacao: adicionados direto na janela do grafico
bool AdicionarIndicador(const int slot, const int qual)
  {
   if(!ChartVivo(g_id[slot]))
      return false;
   long id          = g_id[slot];
   string sim       = ChartSymbol(id);
   ENUM_TIMEFRAMES t = ChartPeriod(id);
   string nome      = (qual == 0) ? InpIndEstrutura : InpIndRussa;
   if(StringLen(nome) == 0)
      return false;

   // Se o grafico trocou de ativo/periodo, o handle antigo nao serve mais.
   if(g_hInd[slot][qual] != INVALID_HANDLE && (g_hSim[slot] != sim || g_hTf[slot] != t))
     {
      IndicatorRelease(g_hInd[slot][qual]);
      g_hInd[slot][qual] = INVALID_HANDLE;
     }

   int h = iCustom(sim, t, nome);
   if(h == INVALID_HANDLE)
      return false;

   if(!ChartIndicatorAdd(id, 0, h))
     {
      IndicatorRelease(h);
      return false;
     }

   g_hInd[slot][qual] = h;
   g_hSim[slot]       = sim;
   g_hTf[slot]        = t;
   return true;
  }

void AplicarIndicadorVerificacao(const int qual)
  {
   string nome = (qual == 0) ? InpIndEstrutura : InpIndRussa;
   int ok = 0, falha = 0;
   for(int i = 0; i < NSLOT; i++)
     {
      if(g_soFoco && i != g_foco)
         continue;
      if(!ChartVivo(g_id[i]))
         continue;
      if(AdicionarIndicador(i, qual))
         ok++;
      else
         falha++;
     }
   if(ok + falha == 0)
      g_status = "Nenhum grafico aberto para receber " + nome;
   else if(falha > 0)
      g_status = StringFormat("%s: %d ok, %d falha (confira o nome/pasta)", nome, ok, falha);
   else
      g_status = StringFormat("%s aplicado em %d grafico(s)", nome, ok);
  }

void LimparKit(const bool soFoco)
  {
   int total = 0;
   for(int i = 0; i < NSLOT; i++)
     {
      if(soFoco && i != g_foco)
         continue;
      if(!ChartVivo(g_id[i]))
         continue;
      total += LimparIndicadores(g_id[i]);
     }
   g_status = StringFormat("Indicadores removidos: %d", total);
  }

void SalvarKit(const string nome)
  {
   if(!ChartVivo(g_id[g_foco]))
     {
      g_status = "Selecione um canal aberto antes de salvar o kit.";
      return;
     }
   if(ChartSaveTemplate(g_id[g_foco], nome))
      g_status = "Kit salvo: " + nome + " (canal " + IntegerToString(g_foco + 1) + ")";
   else
      g_status = "Falha ao salvar template " + nome;
  }

//+------------------------------------------------------------------+
//| GUIA                                                             |
//+------------------------------------------------------------------+
string g_guiaLinhas[] =
  {
   "GUIA RAPIDO - COMO FUNCIONA O HUB",
   "",
   "1) GRADE",
   "   Clique ABRIR GRADE. Para cada canal configurado o hub abre",
   "   um grafico REAL do MetaTrader 5 (ChartOpen). Nao existe painel",
   "   desenhado por cima: sao janelas do proprio terminal, leves,",
   "   com historico completo, indicadores e todos os recursos.",
   "",
   "2) MOVER E REDIMENSIONAR",
   "   Arraste a barra de titulo de cada janela para a posicao que",
   "   quiser e puxe as bordas para ajustar altura e largura.",
   "   Duplo clique no titulo maximiza. O MT5 grava esse layout no",
   "   perfil automaticamente ao fechar o terminal.",
   "",
   "3) ESCOLHER ATIVO E TEMPO GRAFICO",
   "   Clique no numero 1..6 para escolher o canal em foco.",
   "   S- / S+ percorrem os simbolos do Market Watch.",
   "   T- / T+ percorrem M1, M5, M15, H1, H4, D1...",
   "   O grafico muda na hora: nao precisa fechar e reabrir.",
   "",
   "4) DISTANCIA DOS PRECOS (ESCALA)",
   "   Cada janela tem escala propria. Use a roda do mouse ou as",
   "   teclas + e - dentro do grafico para comprimir ou esticar os",
   "   candles. Clique com o botao direito para escolher zoom exato.",
   "",
   "5) KITS DE INDICADORES",
   "   Um kit e um TEMPLATE do MT5. Os botoes KIT 1, KIT 2 e KIT 3",
   "   aplicam o template escolhido nos graficos da grade. LIMPO",
   "   devolve o grafico sem indicadores.",
   "",
   "6) CRIAR O SEU PROPRIO KIT",
   "   a) Escolha um canal e deixe o grafico como voce gosta",
   "      (indicadores arrastados, cores, zoom).",
   "   b) Clique SALVAR KIT. Ele grava o canal em foco com o nome",
   "      do Kit 1 (ou HUB_KIT_1 se o campo estiver vazio).",
   "   c) Preencha InpKit1 com esse mesmo nome e reinicie o EA.",
   "   Depois e so clicar KIT 1 nos outros canais.",
   "",
   "7) ESTRUTURA E BONECA RUSSA",
   "   ESTRUTURA adiciona o FELIPE_AMORIM_SMC_PRO_V3 em cada canal:",
   "   pivos, zonas de demanda/oferta, FVG, filtro de R:R e MACD.",
   "   RUSSA adiciona a BONECA_RUSSA_VISUAL_PRO: camadas macro,",
   "   sub-camadas e micro, para conferir o encaixe dos candles.",
   "",
   "8) OPERACIONAL",
   "   Aqui voce opera estrutura, rompimento e confirmacao. O hub",
   "   so organiza a leitura; a decisao e sua.",
   "",
   "9) RISCO",
   "   Nada aqui garante lucro. Atencao: um template pode carregar",
   "   um Expert Advisor junto com os indicadores. Confira o template",
   "   antes de aplicar em conta real."
  };

void DesenharGuia()
  {
   if(!g_guia)
     {
      ObjectsDeleteAll(0, g_pfx + "G");
      return;
     }
   int n = ArraySize(g_guiaLinhas);
   int lh = 15;
   int alt = n * lh + 24;
   int gx = InpPainelX + PW + 10;
   int gy = InpPainelY;
   int gw = 590;

   string bg = g_pfx + "GBG";
   if(ObjectFind(0, bg) < 0)
      ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, gx);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, gy);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, gw);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, alt);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, C'6,9,14');
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, clrGold);
   ObjectSetInteger(0, bg, OBJPROP_BACK, false);
   ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, bg, OBJPROP_ZORDER, 250);

   for(int i = 0; i < n; i++)
     {
      string o = g_pfx + "G" + IntegerToString(i);
      if(ObjectFind(0, o) < 0)
         ObjectCreate(0, o, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, o, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0, o, OBJPROP_XDISTANCE, gx + 14);
      ObjectSetInteger(0, o, OBJPROP_YDISTANCE, gy + 12 + i * lh);
      ObjectSetString(0, o, OBJPROP_TEXT, g_guiaLinhas[i]);
      ObjectSetString(0, o, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, o, OBJPROP_FONTSIZE, 9);
      color c = clrSilver;
      if(i == 0)
         c = clrGold;
      else if(StringLen(g_guiaLinhas[i]) > 0 && StringGetCharacter(g_guiaLinhas[i], 0) >= '0' &&
              StringGetCharacter(g_guiaLinhas[i], 0) <= '9' &&
              StringFind(g_guiaLinhas[i], ")") > 0)
         c = clrDeepSkyBlue;
      ObjectSetInteger(0, o, OBJPROP_COLOR, c);
      ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, o, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, o, OBJPROP_ZORDER, 300);
     }
  }

//+------------------------------------------------------------------+
//| Painel                                                           |
//+------------------------------------------------------------------+
void MontarPainel()
  {
   Rect("BG", 0, 0, PW, PH, InpFundo, InpBorda);
   Lbl("TIT", 10, 8, 320, "GRID HUB - GRAFICOS REAIS MT5", clrGold, InpFonte + 1);

   Btn("ABRIR",  8,  28, 100, 20, "ABRIR GRADE", C'20,120,65');
   Btn("FECHAR", 112, 28, 100, 20, "FECHAR", C'150,45,45');
   Btn("GUIA",   216, 28, 120, 20, "GUIA (COMO USAR)", C'35,90,160');

   Lbl("LCAN", 10, 54, 320, "CANAIS  (1..6 = foco | S = simbolo | T = tempo grafico)", C'130,145,170', 8);

   for(int i = 0; i < NSLOT; i++)
     {
      int y = ROW_Y0 + i * ROW_H;
      string s = IntegerToString(i + 1);
      Btn("S" + IntegerToString(i), 8,   y, 20,  BTN_H, s, C'45,52,66');
      Btn("M" + IntegerToString(i), 30,  y, 26,  BTN_H, "S-", C'38,44,56');
      Btn("P" + IntegerToString(i), 58,  y, 26,  BTN_H, "S+", C'38,44,56');
      Btn("Y" + IntegerToString(i), 86,  y, 150, BTN_H, "--", C'24,28,38');
      Btn("T" + IntegerToString(i), 238, y, 26,  BTN_H, "T-", C'38,44,56');
      Btn("U" + IntegerToString(i), 266, y, 26,  BTN_H, "T+", C'38,44,56');
      Btn("K" + IntegerToString(i), 294, y, 42,  BTN_H, "KIT", C'70,60,25');
     }

   int yk = ROW_Y0 + NSLOT * ROW_H + 6;
   Lbl("LKIT", 10, yk, 320, "KITS DE INDICADORES (templates)", C'130,145,170', 8);
   yk += 16;
   Btn("K1", 8,   yk, 104, BTN_H, "KIT 1", C'30,80,120');
   Btn("K2", 114, yk, 104, BTN_H, "KIT 2", C'30,80,120');
   Btn("K3", 220, yk, 104, BTN_H, "KIT 3", C'30,80,120');
   yk += ROW_H + 2;
   Btn("FOCO", 8, yk, 140, BTN_H, "SO NO FOCO: OFF", C'50,50,60');
   Btn("ESTRUT", 152, yk, 172, BTN_H, "ESTRUTURA (SMC)", C'30,95,140');
   yk += ROW_H + 2;
   Btn("SALVAR", 8, yk, 160, BTN_H, "SALVAR KIT (foco)", C'25,110,70');
   Btn("RUSSA", 172, yk, 152, BTN_H, "BONECA RUSSA", C'120,45,110');
   yk += ROW_H + 2;
   Btn("LIMPO", 8, yk, 160, BTN_H, "LIMPAR INDICADORES", C'110,60,30');
   Btn("PROX", 172, yk, 152, BTN_H, "PROXIMO CANAL", C'45,52,66');

   Lbl("ST", 10, PH - 26, 324, g_status, clrLime, 8);
  }

void AtualizarPainel()
  {
   for(int i = 0; i < NSLOT; i++)
     {
      string nomeY = "Y" + IntegerToString(i);
      if(ChartVivo(g_id[i]))
        {
         string sim = ChartSymbol(g_id[i]);
         ENUM_TIMEFRAMES tf = ChartPeriod(g_id[i]);
         SetTxt(nomeY, sim + "  " + TFName(tf), clrWhite);
         SetBg(nomeY, (i == g_foco) ? C'20,90,140' : C'24,28,38');
        }
      else
        {
         SetTxt(nomeY, (StringLen(g_sim[i]) > 0) ? (g_sim[i] + "  " + TFName(g_tf[i])) : "-- canal off --",
                (i == g_foco) ? clrGold : C'120,130,150');
         SetBg(nomeY, (i == g_foco) ? C'40,60,85' : C'24,28,38');
        }
      SetBg("S" + IntegerToString(i), (i == g_foco) ? C'170,120,20' : C'45,52,66');
     }

   SetTxt("K1", "KIT 1", clrWhite);
   SetTxt("K2", "KIT 2", clrWhite);
   SetTxt("K3", "KIT 3", clrWhite);
   SetTxt("FOCO", g_soFoco ? "SO NO FOCO: ON" : "SO NO FOCO: OFF",
          g_soFoco ? clrLime : clrSilver);
   SetBg("FOCO", g_soFoco ? C'25,110,65' : C'50,50,60');
   SetTxt("GUIA", g_guia ? "FECHAR GUIA" : "GUIA (COMO USAR)", clrWhite);
   SetBg("GUIA", g_guia ? C'120,60,30' : C'35,90,160');
   SetTxt("ST", g_status, clrLime);

   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Cliques                                                          |
//+------------------------------------------------------------------+
void TratarClique(const string btn)
  {
   if(btn == "ABRIR")
     {
      AbrirGrade();
     }
   else if(btn == "FECHAR")
     {
      FecharGrade();
     }
   else if(btn == "GUIA")
     {
      g_guia = !g_guia;
     }
   else if(btn == "K1")
     {
      AplicarKit(g_kit1, g_soFoco);
     }
   else if(btn == "K2")
     {
      AplicarKit(g_kit2, g_soFoco);
     }
   else if(btn == "K3")
     {
      AplicarKit(g_kit3, g_soFoco);
     }
   else if(btn == "LIMPO")
     {
      LimparKit(g_soFoco);
     }
   else if(btn == "FOCO")
     {
      g_soFoco = !g_soFoco;
     }
   else if(btn == "SALVAR")
     {
      SalvarKit(g_kit1);
     }
   else if(btn == "ESTRUT")
     {
      AplicarIndicadorVerificacao(0);
     }
   else if(btn == "RUSSA")
     {
      AplicarIndicadorVerificacao(1);
     }
   else if(btn == "PROX")
     {
      g_foco = (g_foco + 1) % NSLOT;
      g_status = "Canal em foco: " + IntegerToString(g_foco + 1);
     }
   else if(btn == "ABRIRFOCO")
     {
      if(StringLen(g_sim[g_foco]) == 0 || ChartVivo(g_id[g_foco]))
        {
         g_status = "Canal em foco ja aberto ou desligado.";
        }
      else
        {
         if(!SymbolSelect(g_sim[g_foco], true))
           {
            g_status = "Simbolo indisponivel: " + g_sim[g_foco];
           }
         else
           {
            long id = ChartOpen(g_sim[g_foco], g_tf[g_foco]);
            if(id == 0)
               g_status = "Falha ao abrir " + g_sim[g_foco];
            else
              {
               g_id[g_foco] = id;
               PrepararGrafico(id);
               g_status = "Aberto: " + g_sim[g_foco] + " " + TFName(g_tf[g_foco]);
              }
           }
        }
     }
   else
     {
      // botoes por canal: S0..S5, M (S-), P (S+), Y (foco), T (T-), U (T+), K (kit no canal)
      if(StringLen(btn) < 2)
         return;
      string pref = StringSubstr(btn, 0, 1);
      int i = (int)StringToInteger(StringSubstr(btn, 1));
      if(i < 0 || i >= NSLOT)
         return;
      if(pref == "S" || pref == "Y")
        {
         g_foco = i;
         g_status = "Canal em foco: " + IntegerToString(i + 1);
        }
      else if(pref == "M")
        {
         CicloSimbolo(i, -1);
        }
      else if(pref == "P")
        {
         CicloSimbolo(i, +1);
        }
      else if(pref == "T")
        {
         CicloTempo(i, -1);
        }
      else if(pref == "U")
        {
         CicloTempo(i, +1);
        }
      else if(pref == "K")
        {
         if(!ChartVivo(g_id[i]))
            g_status = "Abra o canal antes de aplicar o kit.";
         else if(ChartApplyTemplate(g_id[i], g_kit1))
            g_status = "Kit aplicado no canal " + IntegerToString(i + 1);
         else
            g_status = "Falha ao aplicar o kit no canal " + IntegerToString(i + 1);
        }
     }
  }

//+------------------------------------------------------------------+
//| EVENTOS                                                          |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_pfx = "GHUB_" + IntegerToString(ChartID()) + "_";

   g_sim[0] = InpSim1;
   g_sim[1] = InpSim2;
   g_sim[2] = InpSim3;
   g_sim[3] = InpSim4;
   g_sim[4] = InpSim5;
   g_sim[5] = InpSim6;
   g_tf[0] = InpTf1;
   g_tf[1] = InpTf2;
   g_tf[2] = InpTf3;
   g_tf[3] = InpTf4;
   g_tf[4] = InpTf5;
   g_tf[5] = InpTf6;

   for(int i = 0; i < NSLOT; i++)
     {
      g_hInd[i][0] = INVALID_HANDLE;
      g_hInd[i][1] = INVALID_HANDLE;
      g_hSim[i]    = "";
      g_hTf[i]     = PERIOD_CURRENT;
     }
   for(int i = 0; i < NSLOT; i++)
      g_id[i] = 0;

   g_kit1     = NomeComTpl(InpKit1, "HUB_KIT_1");
   g_kit2     = NomeComTpl(InpKit2, "HUB_KIT_2");
   g_kit3     = NomeComTpl(InpKit3, "HUB_KIT_3");
   g_kitRussa = NomeComTpl(InpKitRussa, "HUB_RUSSA");

   CarregarMarketWatch();

   ChartSetInteger(0, CHART_COLOR_BACKGROUND, C'8,10,16');
   ChartSetInteger(0, CHART_SHOW_GRID, false);

   MontarPainel();
   AtualizarPainel();
   DesenharGuia();

   EventSetMillisecondTimer(900);
   g_status = "HUB iniciado. Pressione ABRIR GRADE.";
   AtualizarPainel();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   for(int i = 0; i < NSLOT; i++)
      for(int q = 0; q < 2; q++)
         if(g_hInd[i][q] != INVALID_HANDLE)
           {
            IndicatorRelease(g_hInd[i][q]);
            g_hInd[i][q] = INVALID_HANDLE;
           }
   if(InpFecharAoRemover)
      FecharGrade();
   ObjectsDeleteAll(0, g_pfx);
   ChartRedraw(0);
  }

void OnTick()
  {
   // O hub nao opera. Toda a logica roda em OnTimer.
  }

void OnTimer()
  {
   AtualizarPainel();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK)
      return;
   if(StringFind(sparam, g_pfx) != 0)
      return;

   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);

   string btn = StringSubstr(sparam, StringLen(g_pfx));
   if(StringLen(btn) == 0)
      return;

   TratarClique(btn);
   AtualizarPainel();
   DesenharGuia();
   ChartRedraw(0);
  }
//+------------------------------------------------------------------+
