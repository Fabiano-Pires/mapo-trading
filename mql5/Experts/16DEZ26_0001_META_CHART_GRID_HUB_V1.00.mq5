//+------------------------------------------------------------------+
//|                            META_CHART_GRID_HUB_V2_PROJETO001.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                        META_CHART_GRID_HUB_V2.mq5 |
//|              MetaTreidar - Fabiano Correia Pires Monteiro         |
//|  AQUARIO GRID HUB: ate 12 graficos REAIS do MT5 + RADAR do 1o     |
//|  CANDLE (H1 -> M15 -> M5) + kits de indicadores + guia na tela.   |
//|  Este EA NAO opera: so organiza janelas e le o mercado.           |
//+------------------------------------------------------------------+
#property copyright "MetaTreidar - Fabiano Correia Pires Monteiro"
#property link      "https://www.metatreidar.com.br"
#property version   "3.00"
#property description "Hub Aquario: 12 ativos, radar do 1o candle, kits e guia. Nao abre ordens."

//--- AVISO: ChartApplyTemplate pode carregar junto um Expert Advisor salvo
//--- no template. Confira o template antes de aplicar em conta real.

#include <MT_Aquario.mqh>
#include <MT_PrimeiroCandle.mqh>

#define NSLOT 24
#define NROWS 12
#define NPAGES ((NSLOT + NROWS - 1) / NROWS)

//=== INPUTS ==========================================================
input group "=== 01. GRADE (ate 24 ativos, 12 por pagina) ==="
input string          InpSimbolos      = "XAUUSD,EURUSD,GBPUSD,USDJPY,BTCUSD,USTEC,US30,GBPJPY,AUDUSD,USDCAD,NZDUSD,USDCHF"; // Ativos separados por virgula. Use ATIVO:TF para TF proprio
input ENUM_TIMEFRAMES InpTfPadrao      = PERIOD_M15;  // TF padrao dos graficos
input bool            InpAbrirAoIniciar= false;       // Abrir a grade ao iniciar o EA
input bool            InpFecharAoRemover = false;     // Fechar os graficos ao remover o EA

input group "=== 02. RADAR DO 1o CANDLE ==="
input ENUM_FC_MODO    InpFcModo        = FC_HORA;           // Modo: cada H1 ou horarios de sessao
input int             InpFcGMT         = 3;                 // Fuso do servidor (GMT+X)
input string          InpFcSessoes     = "00:00,08:00,13:30"; // Aberturas de sessao (UTC)
input ENUM_TIMEFRAMES InpFcTfMacro     = PERIOD_H1;         // TF macro (a abertura)
input ENUM_TIMEFRAMES InpFcTfRef       = PERIOD_M15;        // 1o candle de referencia (faixa)
input ENUM_TIMEFRAMES InpFcTfGat       = PERIOD_M5;         // Gatilho (fechamento fora da faixa)
input int             InpFcJanelaMin   = 240;               // Validade da abertura (min), modo sessao
input double          InpFcCorpoMin    = 40.0;              // Corpo minimo do 1o candle (%)
input double          InpFcTP1R        = 1.0;               // TP1 (x R)
input double          InpFcTP2R        = 2.0;               // TP2 (x R)
input int             InpFcScoreMin    = 4;                 // Score minimo p/ alertar compra/venda
input bool            InpAlertas       = true;              // Alertas do radar
input bool            InpPush          = false;             // Push no celular

input group "=== 03. KITS (nomes de template do MT5) ==="
input string InpKit1       = "";    // Kit 1 (vazio usa HUB_KIT_1)
input string InpKit2       = "";    // Kit 2 (vazio usa HUB_KIT_2)
input string InpKit3       = "";    // Kit 3 (vazio usa HUB_KIT_3)
input bool   InpKitAoAbrir = false; // Aplicar Kit 1 ao abrir os graficos

input group "=== 04. INDICADORES (nomes em MQL5\\Indicators) ==="
input string InpIndEstrutura = "FELIPE_AMORIM_SMC_PRO_V4_PROJETO001"; // Estrutura / zona / FVG
input string InpIndRussa     = "BONECA_RUSSA_VISUAL_PRO";  // Boneca Russa
input string InpIndPrimeiro  = "PRIMEIRO_CANDLE_PROJETO001";      // 1o Candle

input group "=== 05. PAINEL ==="
input int InpPainelX = 12;   // Distancia da borda esquerda
input int InpPainelY = 26;   // Distancia do topo

//=== LAYOUT ==========================================================
#define PW      590
#define PH      (ROW_Y0 + NROWS * ROW_H + 78)
#define ROW_H   22
#define ROW_Y0  120
#define BTN_H   20

//=== GLOBAIS =========================================================
string           g_pfx = "";
long             g_id[NSLOT];
string           g_sim[NSLOT];
ENUM_TIMEFRAMES  g_tf[NSLOT];
bool             g_symOk[NSLOT];
FCResultado      g_fc[NSLOT];
string           g_estKey[NSLOT];
bool             g_alertaPronto = false;
FCConfig         g_cfg;

int              g_foco    = 0;
int              g_pag     = 0;
bool             g_soFoco  = false;
bool             g_guia    = false;
bool             g_alertas = true;
string           g_status  = "";
string           g_kit1 = "", g_kit2 = "", g_kit3 = "";
string           g_mw[];
int              g_hInd[NSLOT][3];
string           g_hSim[NSLOT][3];
ENUM_TIMEFRAMES  g_hTf[NSLOT][3];
ENUM_TIMEFRAMES  g_tfs[] = {PERIOD_M1, PERIOD_M2, PERIOD_M3, PERIOD_M5, PERIOD_M10, PERIOD_M15,
                            PERIOD_M30, PERIOD_H1, PERIOD_H2, PERIOD_H4, PERIOD_D1, PERIOD_W1, PERIOD_MN1};

//+------------------------------------------------------------------+
//| UTILITARIOS                                                      |
//+------------------------------------------------------------------+
string TFName(const ENUM_TIMEFRAMES tf)
  {
   return FC_TF(tf);
  }

ENUM_TIMEFRAMES ParseTF(string s, const ENUM_TIMEFRAMES def)
  {
   StringTrimLeft(s);
   StringTrimRight(s);
   StringToUpper(s);
   for(int i = 0; i < ArraySize(g_tfs); i++)
      if(TFName(g_tfs[i]) == s)
         return g_tfs[i];
   return def;
  }

int TfIdx(const ENUM_TIMEFRAMES tf)
  {
   for(int i = 0; i < ArraySize(g_tfs); i++)
      if(g_tfs[i] == tf)
         return i;
   return 5;
  }

string NomeComTpl(const string nome, const string padrao)
  {
   string n = (StringLen(nome) > 0) ? nome : padrao;
   if(StringFind(n, ".tpl") < 0)
      n += ".tpl";
   return n;
  }

string SemTpl(const string nome)
  {
   string n = nome;
   StringReplace(n, ".tpl", "");
   return n;
  }

bool ChartVivo(const long id)
  {
   if(id <= 0)
      return false;
   return (StringLen(ChartSymbol(id)) > 0);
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

void CarregarSimbolos()
  {
   for(int i = 0; i < NSLOT; i++)
     {
      g_sim[i]   = "";
      g_tf[i]    = InpTfPadrao;
      g_symOk[i] = false;
     }
   string parts[];
   int n = StringSplit(InpSimbolos, ',', parts);
   int k = 0;
   for(int i = 0; i < n && k < NSLOT; i++)
     {
      string p = parts[i];
      StringTrimLeft(p);
      StringTrimRight(p);
      if(StringLen(p) == 0)
         continue;
      string sym = p;
      ENUM_TIMEFRAMES tf = InpTfPadrao;
      int c = StringFind(p, ":");
      if(c > 0)
        {
         sym = StringSubstr(p, 0, c);
         tf  = ParseTF(StringSubstr(p, c + 1), InpTfPadrao);
        }
      g_sim[k] = sym;
      g_tf[k]  = tf;
      g_symOk[k] = SymbolSelect(sym, true);
      k++;
     }
  }

void Avisar(const string msg)
  {
   if(!g_alertas)
      return;
   Alert(msg);
   if(InpPush)
      SendNotification(msg);
  }

//+------------------------------------------------------------------+
//| GRAFICOS REAIS                                                   |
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
   ChartSetInteger(id, CHART_COLOR_BACKGROUND, AQ_BG);
   ChartSetInteger(id, CHART_COLOR_GRID, AQ_PANEL);
   ChartSetInteger(id, CHART_COLOR_FOREGROUND, AQ_MUT);
   ChartSetInteger(id, CHART_COLOR_CANDLE_BULL, AQ_UP);
   ChartSetInteger(id, CHART_COLOR_CANDLE_BEAR, AQ_DN);
   ChartSetInteger(id, CHART_COLOR_CHART_UP, AQ_UP);
   ChartSetInteger(id, CHART_COLOR_CHART_DOWN, AQ_DN);
   ChartSetInteger(id, CHART_COLOR_CHART_LINE, AQ_TXT);
   ChartSetInteger(id, CHART_COLOR_ASK, AQ_DN);
   ChartSetInteger(id, CHART_COLOR_BID, AQ_BLUE);
   ChartSetInteger(id, CHART_SCALE, 2);
  }

bool AbrirCanal(const int i)
  {
   if(StringLen(g_sim[i]) == 0)
      return false;
   if(ChartVivo(g_id[i]))
      return true;
   if(!SymbolSelect(g_sim[i], true))
     {
      g_status = "Simbolo indisponivel: " + g_sim[i];
      return false;
     }
   long id = ChartOpen(g_sim[i], g_tf[i]);
   if(id == 0)
     {
      g_status = "Falha ao abrir " + g_sim[i];
      return false;
     }
   g_id[i] = id;
   PrepararGrafico(id);
   if(InpKitAoAbrir && StringLen(g_kit1) > 0)
      ChartApplyTemplate(id, g_kit1);
   return true;
  }

void FecharCanal(const int i)
  {
   if(ChartVivo(g_id[i]))
      ChartClose(g_id[i]);
   g_id[i] = 0;
  }

void AbrirGrade()
  {
   int ok = 0, falhas = 0;
   for(int i = 0; i < NSLOT; i++)
     {
      if(StringLen(g_sim[i]) == 0)
         continue;
      if(AbrirCanal(i)) ok++; else falhas++;
     }
   g_status = StringFormat("Grade: %d aberto(s), %d falha(s). Dica: Alt+R organiza as janelas (Tile).", ok, falhas);
  }

void FecharGrade()
  {
   for(int i = 0; i < NSLOT; i++)
      FecharCanal(i);
   g_status = "Grade fechada.";
  }

void CicloSimbolo(const int slot, const int passo)
  {
   int n = ArraySize(g_mw);
   if(n <= 0)
      return;
   int pos = 0;
   for(int i = 0; i < n; i++)
      if(g_mw[i] == g_sim[slot])
        {
         pos = i;
         break;
        }
   pos = (pos + passo + n * 4) % n;
   g_sim[slot]   = g_mw[pos];
   g_symOk[slot] = SymbolSelect(g_sim[slot], true);
   if(ChartVivo(g_id[slot]))
      ChartSetSymbolPeriod(g_id[slot], g_sim[slot], g_tf[slot]);
   g_status = StringFormat("Canal %d -> %s", slot + 1, g_sim[slot]);
  }

void CicloTempo(const int slot, const int passo)
  {
   int n = ArraySize(g_tfs);
   int pos = (TfIdx(g_tf[slot]) + passo + n * 4) % n;
   g_tf[slot] = g_tfs[pos];
   if(ChartVivo(g_id[slot]))
      ChartSetSymbolPeriod(g_id[slot], g_sim[slot], g_tf[slot]);
   g_status = StringFormat("Canal %d -> %s", slot + 1, TFName(g_tf[slot]));
  }

// Se o usuario trocou o ativo/TF direto na janela do grafico, o hub acompanha
void SincronizarCanais()
  {
   for(int i = 0; i < NSLOT; i++)
     {
      if(!ChartVivo(g_id[i]))
         continue;
      string s = ChartSymbol(g_id[i]);
      if(s != g_sim[i])
        {
         g_sim[i]   = s;
         g_symOk[i] = true;
        }
      g_tf[i] = ChartPeriod(g_id[i]);
     }
  }

//+------------------------------------------------------------------+
//| KITS E INDICADORES                                               |
//+------------------------------------------------------------------+
void AplicarKit(const string kit, const bool soFoco)
  {
   if(StringLen(kit) == 0)
     {
      g_status = "Kit vazio: configure o nome do template.";
      return;
     }
   int ok = 0, err = 0;
   for(int i = 0; i < NSLOT; i++)
     {
      if(soFoco && i != g_foco)
         continue;
      if(!ChartVivo(g_id[i]))
         continue;
      if(ChartApplyTemplate(g_id[i], kit)) ok++; else err++;
     }
   g_status = (ok + err == 0) ? "Nenhum grafico aberto para aplicar o kit."
              : StringFormat("Kit %s: %d aplicado(s), %d falha(s).", kit, ok, err);
  }

int LimparIndicadores(const long id)
  {
   if(!ChartVivo(id))
      return 0;
   int removidos = 0;
   int janelas = (int)ChartGetInteger(id, CHART_WINDOWS_TOTAL);
   for(int w = janelas - 1; w >= 0; w--)
      for(int guard = 0; guard < 64; guard++)
        {
         if(ChartIndicatorsTotal(id, w) <= 0)
            break;
         string nome = ChartIndicatorName(id, w, 0);
         if(StringLen(nome) == 0 || !ChartIndicatorDelete(id, w, nome))
            break;
         removidos++;
        }
   return removidos;
  }

void LimparKit(const bool soFoco)
  {
   int total = 0;
   for(int i = 0; i < NSLOT; i++)
     {
      if(soFoco && i != g_foco)
         continue;
      total += LimparIndicadores(g_id[i]);
     }
   g_status = StringFormat("Indicadores removidos: %d", total);
  }

void SalvarKit()
  {
   if(!ChartVivo(g_id[g_foco]))
     {
      g_status = "Selecione um canal aberto antes de salvar o kit.";
      return;
     }
   if(ChartSaveTemplate(g_id[g_foco], SemTpl(g_kit1)))
      g_status = "Kit salvo: " + g_kit1 + " (canal " + IntegerToString(g_foco + 1) + ")";
   else
      g_status = "Falha ao salvar template " + g_kit1;
  }

string NomeInd(const int q)
  {
   return (q == 0) ? InpIndEstrutura : ((q == 1) ? InpIndRussa : InpIndPrimeiro);
  }

bool TemIndicador(const long id, const string parte)
  {
   int tot = ChartIndicatorsTotal(id, 0);
   for(int k = 0; k < tot; k++)
      if(StringFind(ChartIndicatorName(id, 0, k), parte) >= 0)
         return true;
   return false;
  }

bool AdicionarIndicador(const int slot, const int q)
  {
   if(!ChartVivo(g_id[slot]))
      return false;
   long id = g_id[slot];
   string sim = ChartSymbol(id);
   ENUM_TIMEFRAMES t = ChartPeriod(id);
   string nome = NomeInd(q);
   if(StringLen(nome) == 0)
      return false;
   if(TemIndicador(id, nome))
      return true;     // ja esta no grafico

   if(g_hInd[slot][q] != INVALID_HANDLE && (g_hSim[slot][q] != sim || g_hTf[slot][q] != t))
     {
      IndicatorRelease(g_hInd[slot][q]);
      g_hInd[slot][q] = INVALID_HANDLE;
     }

   int h;
   if(q == 2)
      h = iCustom(sim, t, nome, (int)InpFcModo, InpFcGMT, InpFcSessoes, (int)InpFcTfMacro, (int)InpFcTfRef,
                  (int)InpFcTfGat, InpFcJanelaMin, InpFcCorpoMin, InpFcTP1R, InpFcTP2R);
   else
      h = iCustom(sim, t, nome);
   if(h == INVALID_HANDLE)
      return false;
   if(!ChartIndicatorAdd(id, 0, h))
     {
      IndicatorRelease(h);
      return false;
     }
   g_hInd[slot][q] = h;
   g_hSim[slot][q] = sim;
   g_hTf[slot][q]  = t;
   return true;
  }

void AplicarIndicador(const int q)
  {
   string nome = NomeInd(q);
   int ok = 0, falha = 0;
   for(int i = 0; i < NSLOT; i++)
     {
      if(g_soFoco && i != g_foco)
         continue;
      if(!ChartVivo(g_id[i]))
         continue;
      if(AdicionarIndicador(i, q)) ok++; else falha++;
     }
   if(ok + falha == 0)
      g_status = "Nenhum grafico aberto para receber " + nome;
   else if(falha > 0)
      g_status = StringFormat("%s: %d ok, %d falha (confira nome/pasta)", nome, ok, falha);
   else
      g_status = StringFormat("%s aplicado em %d grafico(s)", nome, ok);
  }

//+------------------------------------------------------------------+
//| RADAR DO 1o CANDLE                                               |
//+------------------------------------------------------------------+
void AtualizarRadar()
  {
   for(int i = 0; i < NSLOT; i++)
     {
      ZeroMemory(g_fc[i]);
      if(StringLen(g_sim[i]) == 0 || !g_symOk[i])
         continue;
      datetime ab[];
      if(FC_Aberturas(g_sim[i], g_cfg, 1, ab) < 1)
        {
         g_fc[i].estado = FC_SEM_DADOS;
         continue;
        }
      FC_Analisar(g_sim[i], g_cfg, ab[0], 0, true, g_fc[i]);

      ENUM_FC_ESTADO e = g_fc[i].estado;
      string key = IntegerToString((long)ab[0]) + "_" + IntegerToString((int)e);
      if(key == g_estKey[i])
         continue;
      g_estKey[i] = key;
      if(!g_alertaPronto)
         continue;
      if(e == FC_ARMADO)
         Avisar(StringFormat("%s: 1o candle %s fechou. Faixa %s - %s", g_sim[i], TFName(g_cfg.tfRef),
                DoubleToString(g_fc[i].faixaL, (int)SymbolInfoInteger(g_sim[i], SYMBOL_DIGITS)),
                DoubleToString(g_fc[i].faixaH, (int)SymbolInfoInteger(g_sim[i], SYMBOL_DIGITS))));
      else if((e == FC_COMPRA || e == FC_VENDA) && g_fc[i].score >= InpFcScoreMin)
         Avisar(StringFormat("%s: %s confirmada (%d/6) entrada %s", g_sim[i], (e == FC_COMPRA ? "COMPRA" : "VENDA"),
                g_fc[i].score, DoubleToString(g_fc[i].entrada, (int)SymbolInfoInteger(g_sim[i], SYMBOL_DIGITS))));
     }
   g_alertaPronto = true;
  }

void ChipCandle(const string nome, const FCCandle &c, const bool vivo)
  {
   if(!c.ok)
     {
      AQ_Set(nome, "--", AQ_MUT, AQ_PANEL2);
      return;
     }
   if(!c.fechado && !vivo)
     {
      AQ_Set(nome, "···", AQ_GOLD, AQ_GOLD_T);
      return;
     }
   string s = (c.dir > 0 ? "▲" : (c.dir < 0 ? "▼" : "■")) + StringFormat("%.0f", c.corpo);
   AQ_Set(nome, s, (c.dir > 0 ? AQ_UP : (c.dir < 0 ? AQ_DN : AQ_MUT)), (c.dir > 0 ? AQ_UP_T : (c.dir < 0 ? AQ_DN_T : AQ_PANEL2)));
  }

void PintaStatus(const int i)
  {
   int rw = i % NROWS;
   string n  = g_pfx + "RE" + IntegerToString(rw);
   string nf = g_pfx + "RF" + IntegerToString(rw);
   if(StringLen(g_sim[i]) == 0)
     {
      AQ_Set(n, "", AQ_MUT, AQ_BG);
      AQ_Set(nf, "", AQ_MUT, AQ_BG);
      return;
     }
   if(!g_symOk[i])
     {
      AQ_Set(n, "INDISPONIVEL", AQ_DN, AQ_DN_T);
      AQ_Set(nf, "", AQ_MUT, AQ_BG);
      return;
     }
   ENUM_FC_ESTADO e = g_fc[i].estado;
   string txt = "FORA DA JANELA";
   color fg = AQ_MUT, bg = AQ_PANEL2;
   string sc = "";
   color scFg = AQ_MUT;
   switch(e)
     {
      case FC_SEM_DADOS:
         txt = "CARREGANDO...";
         break;
      case FC_FORMANDO:
        {
         int rest = (int)((g_fc[i].T0 + PeriodSeconds(g_cfg.tfRef)) - TimeCurrent());
         if(rest < 0) rest = 0;
         txt = StringFormat("AGUARDE %02d:%02d", rest / 60, rest % 60);
         fg = AQ_GOLD; bg = AQ_GOLD_T;
         break;
        }
      case FC_ARMADO:
         txt = StringFormat("ARMADO %s", g_fc[i].dir > 0 ? "▲" : (g_fc[i].dir < 0 ? "▼" : "■"));
         fg = AQ_CYAN; bg = AQ_CYAN_T;
         break;
      case FC_COMPRA:
         txt = "COMPRA ▲"; fg = AQ_UP; bg = AQ_UP_T;
         sc = StringFormat("%d/6", g_fc[i].score);
         scFg = (g_fc[i].score >= InpFcScoreMin) ? AQ_UP : AQ_GOLD;
         break;
      case FC_VENDA:
         txt = "VENDA ▼"; fg = AQ_DN; bg = AQ_DN_T;
         sc = StringFormat("%d/6", g_fc[i].score);
         scFg = (g_fc[i].score >= InpFcScoreMin) ? AQ_DN : AQ_GOLD;
         break;
      case FC_FALSO:
         txt = "FALSO ROMP."; fg = AQ_ORANGE; bg = AQ_DN_T;
         break;
      default:
         break;
     }
   AQ_Set(n, txt, fg, bg);
   AQ_Set(nf, sc, scFg, AQ_PANEL2);
  }

//+------------------------------------------------------------------+
//| PAINEL                                                           |
//+------------------------------------------------------------------+
void Card(const string nome, const int x, const int y, const int w, const int h, const color bg, const color borda)
  {
   AQ_Card(g_pfx + nome, InpPainelX + x, InpPainelY + y, w, h, bg, borda);
  }

void Lab(const string nome, const int x, const int y, const string txt, const color c, const int fs = 8)
  {
   AQ_Label(g_pfx + nome, InpPainelX + x, InpPainelY + y, txt, c, fs);
  }

void Btn(const string nome, const int x, const int y, const int w, const string txt, const color bg,
         const color fg = AQ_TXT, const int fs = 8)
  {
   AQ_Botao(g_pfx + nome, InpPainelX + x, InpPainelY + y, w, BTN_H, txt, bg, fg, fs);
  }

void MontarPainel()
  {
   Card("BG", 0, 0, PW, PH, AQ_BG, AQ_BORDER);
   Card("TOPO", 0, 0, PW, 3, AQ_GOLD, AQ_GOLD);
   Card("HDR", 0, 3, PW, 26, AQ_PANEL, AQ_PANEL);
   Lab("TIT", 10, 8, "AQUARIO  |  GRID HUB V3  |  24 CANAIS", AQ_GOLD, 10);
   Lab("TCLK", PW - 150, 10, "", AQ_MUT, 8);

   Btn("ABRIR",  8,   34, 108, "ABRIR GRADE", C'16,96,56');
   Btn("FECHAR", 120, 34, 80,  "FECHAR", C'130,38,38');
   Btn("GUIA",   204, 34, 96,  "GUIA", C'30,70,130');
   Btn("FOCO",   304, 34, 132, "SO NO FOCO: OFF", AQ_PANEL2);
   Btn("ALERTA", 440, 34, 142, "ALERTAS: ON", C'16,96,56');

   Btn("FC",     8,   58, 140, "+ 1o CANDLE", C'110,84,10');
   Btn("ESTRUT", 152, 58, 140, "+ ESTRUTURA SMC", C'20,80,120');
   Btn("RUSSA",  296, 58, 140, "+ BONECA RUSSA", C'100,40,96');
   Btn("LIMPO",  440, 58, 142, "LIMPAR INDICADORES", C'120,62,24');

   Card("SEC", 0, 84, PW, 18, AQ_PANEL, AQ_PANEL);
   Lab("SECT", 10, 87, "RADAR DO 1o CANDLE  -  nao opere enquanto 'AGUARDE': e a brecada da abertura", AQ_MUT, 8);

   Card("TH", 0, 104, PW, 14, AQ_PANEL2, AQ_PANEL2);
   Lab("TH1", 82, 105, "ATIVO / TF", AQ_MUT, 7);
   Lab("TH2", 280, 105, FC_TF(g_cfg.tfMacro), AQ_MUT, 7);
   Lab("TH3", 324, 105, FC_TF(g_cfg.tfRef), AQ_MUT, 7);
   Lab("TH4", 368, 105, FC_TF(g_cfg.tfGat), AQ_MUT, 7);
   Lab("TH5", 414, 105, "STATUS", AQ_MUT, 7);
   Lab("TH6", 556, 105, "SCORE", AQ_MUT, 7);

   for(int r = 0; r < NROWS; r++)
     {
      int i = r;
      int y = ROW_Y0 + r * ROW_H;
      string s = IntegerToString(i);
      Card("RW" + s, 0, y - 1, PW, ROW_H, (i % 2 == 0) ? AQ_BG : AQ_PANEL, (i % 2 == 0) ? AQ_BG : AQ_PANEL);
      Btn("CS" + s, 8,   y, 20, IntegerToString(i + 1), AQ_PANEL2);
      Btn("CM" + s, 30,  y, 22, "S-", AQ_PANEL2);
      Btn("CP" + s, 54,  y, 22, "S+", AQ_PANEL2);
      Btn("CY" + s, 78,  y, 118, "--", AQ_PANEL2);
      Btn("CT" + s, 198, y, 22, "T-", AQ_PANEL2);
      Btn("CU" + s, 222, y, 22, "T+", AQ_PANEL2);
      Btn("CO" + s, 246, y, 22, "▶", AQ_PANEL2);
      Btn("RA" + s, 274, y, 42, "--", AQ_PANEL2);
      Btn("RB" + s, 318, y, 42, "--", AQ_PANEL2);
      Btn("RD" + s, 362, y, 42, "--", AQ_PANEL2);
      Btn("RE" + s, 408, y, 140, "", AQ_PANEL2);
      Btn("RF" + s, 550, y, 32, "", AQ_PANEL2);
     }

   int yk = ROW_Y0 + NROWS * ROW_H + 6;
   Btn("KIT1",   8,   yk, 104, "KIT 1", C'24,64,100');
   Btn("KIT2",   116, yk, 104, "KIT 2", C'24,64,100');
   Btn("KIT3",   224, yk, 104, "KIT 3", C'24,64,100');
   Btn("SALVAR", 332, yk, 124, "SALVAR KIT (foco)", C'16,96,56');
   Btn("PAGM",   460, yk, 34, "PG-", AQ_PANEL2);
   Btn("PAGP",   498, yk, 34, "PG+", AQ_PANEL2);
   Lab("PAGT",   538, yk + 4, "1/2", AQ_MUT, 8);

   Card("STB", 0, PH - 24, PW, 24, AQ_PANEL, AQ_PANEL);
   Lab("ST", 10, PH - 19, g_status, AQ_UP, 8);
  }

void AtualizarPainel()
  {
   AQ_Set(g_pfx + "TCLK", "servidor " + TimeToString(TimeCurrent(), TIME_SECONDS));

   for(int r = 0; r < NROWS; r++)
     {
      int i = g_pag * NROWS + r;
      if(i >= NSLOT)
        {
         string sr = IntegerToString(r);
         AQ_Set(g_pfx + "CY" + sr, "--", AQ_MUT, AQ_PANEL2);
         AQ_Set(g_pfx + "CS" + sr, "", AQ_MUT, AQ_PANEL2);
         AQ_Set(g_pfx + "CO" + sr, "", AQ_MUT, AQ_PANEL2);
         AQ_Set(g_pfx + "RA" + sr, "", AQ_MUT, AQ_BG);
         AQ_Set(g_pfx + "RB" + sr, "", AQ_MUT, AQ_BG);
         AQ_Set(g_pfx + "RD" + sr, "", AQ_MUT, AQ_BG);
         AQ_Set(g_pfx + "RE" + sr, "", AQ_MUT, AQ_BG);
         AQ_Set(g_pfx + "RF" + sr, "", AQ_MUT, AQ_BG);
         continue;
        }
      string s = IntegerToString(r);
      bool on   = (StringLen(g_sim[i]) > 0);
      bool vivo = ChartVivo(g_id[i]);
      bool foco = (i == g_foco);

      AQ_Set(g_pfx + "CY" + s, on ? (g_sim[i] + " " + TFName(g_tf[i])) : "--",
             foco ? AQ_GOLD : (vivo ? AQ_TXT : AQ_MUT), foco ? C'40,56,90' : AQ_PANEL2);
      AQ_Set(g_pfx + "CS" + s, IntegerToString(i + 1), foco ? AQ_BG : AQ_MUT, foco ? AQ_GOLD : AQ_PANEL2);
      AQ_Set(g_pfx + "CO" + s, vivo ? "■" : "▶", vivo ? AQ_UP : AQ_MUT, AQ_PANEL2);

      if(!on)
        {
         AQ_Set(g_pfx + "RA" + s, "", AQ_MUT, AQ_BG);
         AQ_Set(g_pfx + "RB" + s, "", AQ_MUT, AQ_BG);
         AQ_Set(g_pfx + "RD" + s, "", AQ_MUT, AQ_BG);
        }
      else
        {
         ChipCandle(g_pfx + "RA" + s, g_fc[i].macro, true);
         ChipCandle(g_pfx + "RB" + s, g_fc[i].ref, false);
         ChipCandle(g_pfx + "RD" + s, g_fc[i].gat, false);
        }
      PintaStatus(i);
     }

   AQ_Set(g_pfx + "FOCO", g_soFoco ? "SO NO FOCO: ON" : "SO NO FOCO: OFF", g_soFoco ? AQ_BG : AQ_TXT, g_soFoco ? AQ_UP : AQ_PANEL2);
   AQ_Set(g_pfx + "ALERTA", g_alertas ? "ALERTAS: ON" : "ALERTAS: OFF", AQ_TXT, g_alertas ? C'16,96,56' : AQ_PANEL2);
   AQ_Set(g_pfx + "GUIA", g_guia ? "FECHAR GUIA" : "GUIA", AQ_TXT, g_guia ? C'120,62,24' : C'30,70,130');
   AQ_Set(g_pfx + "PAGT", IntegerToString(g_pag + 1) + "/" + IntegerToString(NPAGES), AQ_MUT);
   AQ_Set(g_pfx + "ST", g_status);
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| GUIA                                                             |
//+------------------------------------------------------------------+
string g_guiaLinhas[] =
  {
   "GUIA RAPIDO - AQUARIO GRID HUB V2",
   "",
   "1) GRADE (ATE 12 ATIVOS)",
   "   Edite InpSimbolos: ATIVO,ATIVO:TF,... (ex.: XAUUSD:M5,EURUSD).",
   "   ABRIR GRADE abre um grafico REAL do MT5 por canal. Use Alt+R",
   "   (Janela > Lado a lado) para o MT5 organizar as janelas.",
   "   O botao ▶/■ de cada linha abre/fecha so aquele canal.",
   "",
   "2) ATIVO E TEMPO GRAFICO",
   "   S-/S+ percorrem o Market Watch. T-/T+ percorrem M1..MN1.",
   "   Se voce trocar o ativo direto na janela, o hub acompanha.",
   "",
   "3) RADAR DO 1o CANDLE (a ideia da brecada)",
   "   Abriu a H1 (ou a sessao): AGUARDE = o 1o candle M15 esta",
   "   formando. NAO OPERE. Quando fecha vira ARMADO e ele define a",
   "   FAIXA (maxima/minima). O gatilho e o FECHAMENTO de um M5 fora",
   "   da faixa: COMPRA ▲ ou VENDA ▼. FALSO ROMP. = voltou pra dentro.",
   "   SCORE 0-6: corpo do 1o candle, direcao, M5 a favor, macro a",
   "   favor, candle de rompimento forte e rompimento recente.",
   "   Alertas so disparam com score >= InpFcScoreMin.",
   "",
   "4) SESSOES / BOLSAS",
   "   Troque InpFcModo para FC_SESSAO e liste as aberturas em UTC",
   "   (ex.: 00:00,08:00,13:30). Ajuste InpFcGMT ao fuso do servidor.",
   "",
   "5) INDICADORES NOS GRAFICOS",
   "   + 1o CANDLE desenha faixa, seta e plano (entrada/SL/TP1/TP2).",
   "   + ESTRUTURA SMC desenha topo/fundo validados, zona, FVG e RR.",
   "   + BONECA RUSSA adiciona seu indicador. Nao duplica se ja estiver.",
   "",
   "6) KITS",
   "   Kit = template do MT5. SALVAR KIT grava o canal em foco com o",
   "   nome do Kit 1. Preencha InpKit1 com esse nome e reinicie.",
   "",
   "7) RISCO",
   "   Nada aqui garante lucro. Teste no demo e meça os resultados.",
   "   Um template pode carregar um EA junto: confira antes."
  };

void DesenharGuia()
  {
   if(!g_guia)
     {
      AQ_Apaga(g_pfx + "G");
      return;
     }
   int n = ArraySize(g_guiaLinhas);
   int lh = 15;
   int gx = InpPainelX + PW + 10;
   int gy = InpPainelY;
   AQ_Card(g_pfx + "GBG", gx, gy, 560, n * lh + 24, AQ_BG, AQ_GOLD);
   for(int i = 0; i < n; i++)
     {
      color c = AQ_MUT;
      string ln = g_guiaLinhas[i];
      if(i == 0)
         c = AQ_GOLD;
      else if(StringLen(ln) > 1 && StringGetCharacter(ln, 0) >= '0' && StringGetCharacter(ln, 0) <= '9' && StringGetCharacter(ln, 1) == ')')
         c = AQ_CYAN;
      AQ_Label(g_pfx + "G" + IntegerToString(i), gx + 14, gy + 12 + i * lh, ln, c, 9);
     }
  }

//+------------------------------------------------------------------+
//| CLIQUES                                                          |
//+------------------------------------------------------------------+
void CliqueCanal(const string letra, const int i)
  {
   if(letra == "S" || letra == "Y")
     {
      g_foco = i;
      g_status = "Canal em foco: " + IntegerToString(i + 1);
     }
   else if(letra == "M")
      CicloSimbolo(i, -1);
   else if(letra == "P")
      CicloSimbolo(i, +1);
   else if(letra == "T")
      CicloTempo(i, -1);
   else if(letra == "U")
      CicloTempo(i, +1);
   else if(letra == "O")
     {
      if(ChartVivo(g_id[i]))
        {
         FecharCanal(i);
         g_status = "Canal " + IntegerToString(i + 1) + " fechado.";
        }
      else if(AbrirCanal(i))
         g_status = "Aberto: " + g_sim[i] + " " + TFName(g_tf[i]);
     }
  }

void TratarClique(const string btn)
  {
   if(btn == "ABRIR")        AbrirGrade();
   else if(btn == "FECHAR")  FecharGrade();
   else if(btn == "GUIA")    g_guia = !g_guia;
   else if(btn == "FOCO")    g_soFoco = !g_soFoco;
   else if(btn == "ALERTA")  g_alertas = !g_alertas;
   else if(btn == "FC")      AplicarIndicador(2);
   else if(btn == "ESTRUT")  AplicarIndicador(0);
   else if(btn == "RUSSA")   AplicarIndicador(1);
   else if(btn == "LIMPO")   LimparKit(g_soFoco);
   else if(btn == "KIT1")    AplicarKit(g_kit1, g_soFoco);
   else if(btn == "KIT2")    AplicarKit(g_kit2, g_soFoco);
   else if(btn == "KIT3")    AplicarKit(g_kit3, g_soFoco);
   else if(btn == "SALVAR")  SalvarKit();
   else if(btn == "PAGM")    { g_pag = (g_pag + NPAGES - 1) % NPAGES; g_status = "Pagina " + IntegerToString(g_pag + 1) + "/" + IntegerToString(NPAGES); }
   else if(btn == "PAGP")    { g_pag = (g_pag + 1) % NPAGES; g_status = "Pagina " + IntegerToString(g_pag + 1) + "/" + IntegerToString(NPAGES); }
   else if(btn == "PROX")
     {
      g_foco = (g_foco + 1) % NSLOT;
      g_status = "Canal em foco: " + IntegerToString(g_foco + 1);
     }
   else if(StringLen(btn) >= 3 && StringSubstr(btn, 0, 1) == "C")
     {
      int row = (int)StringToInteger(StringSubstr(btn, 2));
      int i = g_pag * NROWS + row;
      if(i >= 0 && i < NSLOT)
         CliqueCanal(StringSubstr(btn, 1, 1), i);
     }
  }

//+------------------------------------------------------------------+
//| EVENTOS                                                          |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_pfx = "GHUB2_" + IntegerToString(ChartID()) + "_";

   g_cfg.modo      = InpFcModo;
   g_cfg.gmt       = InpFcGMT;
   g_cfg.sessoes   = InpFcSessoes;
   g_cfg.tfMacro   = InpFcTfMacro;
   g_cfg.tfRef     = InpFcTfRef;
   g_cfg.tfGat     = InpFcTfGat;
   g_cfg.corpoMin  = InpFcCorpoMin;
   g_cfg.tp1R      = InpFcTP1R;
   g_cfg.tp2R      = InpFcTP2R;
   g_cfg.janelaMin = InpFcJanelaMin;

   for(int i = 0; i < NSLOT; i++)
     {
      g_id[i] = 0;
      g_estKey[i] = "";
      ZeroMemory(g_fc[i]);
      for(int q = 0; q < 3; q++)
        {
         g_hInd[i][q] = INVALID_HANDLE;
         g_hSim[i][q] = "";
         g_hTf[i][q]  = PERIOD_CURRENT;
        }
     }

   g_kit1 = NomeComTpl(InpKit1, "HUB_KIT_1");
   g_kit2 = NomeComTpl(InpKit2, "HUB_KIT_2");
   g_kit3 = NomeComTpl(InpKit3, "HUB_KIT_3");
   g_alertas = InpAlertas;

   CarregarMarketWatch();
   CarregarSimbolos();

   ChartSetInteger(0, CHART_COLOR_BACKGROUND, AQ_BG);
   ChartSetInteger(0, CHART_SHOW_GRID, false);

   g_status = "HUB iniciado. Pressione ABRIR GRADE.";
   MontarPainel();
   if(InpAbrirAoIniciar)
      AbrirGrade();
   AtualizarRadar();
   AtualizarPainel();
   DesenharGuia();
   EventSetMillisecondTimer(900);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   for(int i = 0; i < NSLOT; i++)
      for(int q = 0; q < 3; q++)
         if(g_hInd[i][q] != INVALID_HANDLE)
           {
            IndicatorRelease(g_hInd[i][q]);
            g_hInd[i][q] = INVALID_HANDLE;
           }
   if(InpFecharAoRemover)
      FecharGrade();
   AQ_Apaga(g_pfx);
   ChartRedraw(0);
  }

void OnTick()
  {
   // O hub nao opera. Toda a logica roda em OnTimer.
  }

void OnTimer()
  {
   static int ciclo = 0;
   SincronizarCanais();
   if(ciclo % 2 == 0)
      AtualizarRadar();
   ciclo++;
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