//+------------------------------------------------------------------+
//|                                     CONCURSO_RANKING_V1.mq5      |
//|  Headway Demo Contest - painel de ESCOLHA DIARIA de 1 ativo.     |
//|                                                                  |
//|  ESTE PROGRAMA NAO ABRE ORDEM. Ele apenas:                       |
//|   - calcula um score para cada ativo da sua lista;               |
//|   - escolhe 1 ativo por dia e TRAVA a escolha ate o dia seguinte;|
//|   - mostra o ranking, o ativo travado, o vies e o tempo p/ o     |
//|     proximo reset;                                               |
//|   - grava a escolha em MQL5\Files\concurso_ranking.csv            |
//|                                                                  |
//|  Score = 40% volatilidade (ATR% H1) + 30% tendencia alinhada +   |
//|          20% spread/liquidez + 10% nao esticado (dist. da EMA20) |
//+------------------------------------------------------------------+
#property copyright "MetaTreidar - Fabiano Correia Pires Monteiro"
#property version   "1.00"
#property description "Ranking diario de ativos para concurso. Nao opera."
#property strict

#include <MT_Aquario.mqh>

#define MAXATIVOS 40

//--- INPUTS ---------------------------------------------------------
input group "=== 01. LISTA DE ATIVOS DO CONCURSO ==="
input string InpAtivos = "XAUUSD,EURUSD,GBPUSD,USDJPY,US30,USTEC,US500,BTCUSD,ETHUSD,EURJPY,GBPJPY,AUDUSD"; // separados por virgula

input group "=== 02. REGRA DE ESCOLHA ==="
input double InpDepositoDia       = 15.0;        // Deposito diario na banca (US$)
input double InpRiscoDiaPct       = 30.0;        // % do deposito diario arriscado por operacao
input double InpStopPct           = 1.5;         // Stop em % do preco (igual ao gatilho)
input ENUM_TIMEFRAMES InpTfBase   = PERIOD_H1;   // TF do ranking
input int    InpAtrPeriodo        = 14;          // Periodo do ATR
input int    InpSpreadMaxPts      = 60;          // Spread acima disso perde nota
input double InpAtrAlvoPct        = 1.5;         // ATR% que vale nota cheia
input bool   InpTravarDia         = true;        // Trava a escolha ate o proximo dia
input int    InpHoraReset         = 0;           // Hora do servidor p/ novo sorteio (0-23)
input bool   InpGravarCSV         = true;        // Grava a escolha em CSV
input string InpArquivoCSV        = "concurso_ranking.csv";

input group "=== 03. PAINEL ==="
input int    InpPainelX           = 16;
input int    InpPainelY           = 28;
input int    InpMaxLinhas         = 12;          // Linhas visiveis do ranking

//--- ESTRUTURAS -----------------------------------------------------
struct Ranking
  {
   string sim;
   double score;
   double atrPct;
   int    spread;
   int    tend;
   double distAtr;
   double lote;
   bool   ok;
   bool   cabe;
  };

//--- GLOBAIS --------------------------------------------------------
Ranking  g_rk[MAXATIVOS];
int      g_n = 0;
string   g_escolhido = "";
double   g_scoreEsc = 0.0;
datetime g_diaChave = 0;
datetime g_proxReset = 0;
string   g_status = "Iniciando...";
string   g_pfx = "";
bool     g_travar = true;      // espelho de InpTravarDia (input nao pode ser alterado)

#define PW     640
#define ROWH   20
#define TOPO   118

//+------------------------------------------------------------------+
//| UTILITARIOS                                                      |
//+------------------------------------------------------------------+
string Trim(string s)
  {
   StringTrimLeft(s);
   StringTrimRight(s);
   return s;
  }

double EMAof(const MqlRates &r[], const int per)
  {
   int n = ArraySize(r);
   if(n < per || per <= 1) return 0.0;
   double k = 2.0 / (per + 1.0);
   double e = r[n - 1].close;
   for(int i = n - 2; i >= 0; i--)
      e = r[i].close * k + e * (1.0 - k);
   return e;
  }

string HoraFalta(const datetime alvo)
  {
   long s = (long)alvo - (long)TimeCurrent();
   if(s < 0) s = 0;
   return StringFormat("%02d:%02d", (int)(s / 3600), (int)((s % 3600) / 60));
  }

datetime ProximoReset()
  {
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   dt.hour = InpHoraReset; dt.min = 0; dt.sec = 0;
   datetime hoje = StructToTime(dt);
   if(TimeCurrent() >= hoje) return hoje + 86400;
   return hoje;
  }

//+------------------------------------------------------------------+
//| SCORE DE UM ATIVO                                                |
//+------------------------------------------------------------------+
bool Avaliar(const string sym, Ranking &out)
  {
   out.sim = sym; out.score = -1.0; out.ok = false;
   if(!SymbolSelect(sym, true)) return false;

   int need = MathMax(60, InpAtrPeriodo + 5);
   MqlRates r[]; ArraySetAsSeries(r, true);
   if(CopyRates(sym, InpTfBase, 0, need, r) < need) return false;

   double soma = 0.0;
   for(int i = 0; i < InpAtrPeriodo; i++) soma += (r[i].high - r[i].low);
   double atr = soma / (double)InpAtrPeriodo;
   if(atr <= 0.0 || r[0].close <= 0.0) return false;

   out.atrPct = atr / r[0].close * 100.0;

   double e20 = EMAof(r, 20), e50 = EMAof(r, 50);
   out.tend = 0;
   if(e20 > 0.0 && e50 > 0.0)
     {
      if(r[0].close > e20 && e20 > e50)      out.tend = 1;
      else if(r[0].close < e20 && e20 < e50) out.tend = -1;
     }
   out.distAtr = (e20 > 0.0) ? MathAbs(r[0].close - e20) / atr : 3.0;

   double pt = SymbolInfoDouble(sym, SYMBOL_POINT);
   double ask = SymbolInfoDouble(sym, SYMBOL_ASK), bid = SymbolInfoDouble(sym, SYMBOL_BID);
   out.spread = (pt > 0.0 && ask > 0.0 && bid > 0.0) ? (int)MathRound((ask - bid) / pt) : 9999;

   double sAtr = MathMin(1.0, out.atrPct / MathMax(0.01, InpAtrAlvoPct));
   double sTen = (out.tend != 0) ? 1.0 : 0.0;
   double sSpr = 1.0 - MathMin(1.0, (double)out.spread / MathMax(1.0, (double)InpSpreadMaxPts));
   double sDis = 1.0 - MathMin(1.0, out.distAtr / 3.0);

   out.score = 100.0 * (0.40 * sAtr + 0.30 * sTen + 0.20 * sSpr + 0.10 * sDis);
   out.ok = true;

   //--- lote que cabe no deposito diario com o stop de InpStopPct
   out.lote = 0.0;
   double riskUSD = InpDepositoDia * (InpRiscoDiaPct / 100.0);
   double slDist  = r[0].close * (InpStopPct / 100.0);
   double ts      = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   double tv      = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
   double step    = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
   double minL    = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
   double maxL    = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
   if(step <= 0.0) step = 0.01;
   if(ts > 0.0 && tv > 0.0 && slDist > 0.0)
     {
      double ticks      = slDist / ts;
      double riskPerLot = ticks * tv;
      if(riskPerLot > 0.0)
        {
         double l = riskUSD / riskPerLot;
         l = MathFloor(l / step) * step;
         out.cabe = (l >= minL - 1e-9);
         l = MathMax(minL, MathMin(maxL, l));
         out.lote = l;
        }
     }
   return true;
  }

void Ordenar()
  {
   for(int i = 0; i < g_n - 1; i++)
      for(int j = i + 1; j < g_n; j++)
         if(g_rk[j].score > g_rk[i].score)
           {
            Ranking t = g_rk[i]; g_rk[i] = g_rk[j]; g_rk[j] = t;
           }
  }

void MontarRanking()
  {
   g_n = 0;
   string parts[];
   int np = StringSplit(InpAtivos, ',', parts);
   for(int i = 0; i < np && g_n < MAXATIVOS; i++)
     {
      string s = Trim(parts[i]);
      if(StringLen(s) == 0) continue;
      Ranking r;
      if(Avaliar(s, r) && r.ok) g_rk[g_n++] = r;
     }
   Ordenar();
  }

void EscolherDoDia()
  {
   if(g_n <= 0) { g_escolhido = ""; g_scoreEsc = 0.0; g_status = "Nenhum ativo com historico suficiente."; return; }
   g_escolhido = g_rk[0].sim;
   g_scoreEsc  = g_rk[0].score;
   g_diaChave  = iTime(_Symbol, PERIOD_D1, 0);
   g_status    = "Ativo do dia: " + g_escolhido;
  }

void GravarCSV()
  {
   if(!InpGravarCSV) return;
   int h = FileOpen(InpArquivoCSV, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(h == INVALID_HANDLE) return;
   if(FileSize(h) == 0)
      FileWrite(h, "data", "ativo", "score", "atr_pct", "spread", "tendencia");
   FileSeek(h, 0, SEEK_END);
   FileWrite(h, TimeToString(TimeCurrent(), TIME_DATE),
             g_escolhido, DoubleToString(g_scoreEsc, 2),
             (g_n > 0) ? DoubleToString(g_rk[0].atrPct, 3) : "0",
             (g_n > 0) ? IntegerToString(g_rk[0].spread) : "0",
             (g_n > 0) ? IntegerToString(g_rk[0].tend) : "0");
   FileClose(h);
  }

//+------------------------------------------------------------------+
//| PAINEL                                                           |
//+------------------------------------------------------------------+
void DesenharPainel()
  {
   int linhas = MathMin(g_n, MathMin(InpMaxLinhas, MAXATIVOS));
   int ph = TOPO + MathMax(1, linhas) * ROWH + 56;

   AQ_Card(g_pfx + "BG", InpPainelX, InpPainelY, PW, ph, AQ_BG, AQ_BORDER);
   AQ_Card(g_pfx + "TOP", InpPainelX, InpPainelY, PW, 3, AQ_GOLD, AQ_GOLD);
   AQ_Card(g_pfx + "HDR", InpPainelX, InpPainelY + 3, PW, 26, AQ_PANEL, AQ_PANEL);
   AQ_Label(g_pfx + "TIT", InpPainelX + 10, InpPainelY + 9, "CONCURSO  |  ATIVO DO DIA", AQ_GOLD, 9);
   AQ_Label(g_pfx + "RES", InpPainelX + PW - 150, InpPainelY + 9, "reset em " + HoraFalta(g_proxReset), AQ_MUT, 8);

   // ativo escolhido
   AQ_Card(g_pfx + "SEL", InpPainelX + 8, InpPainelY + 32, PW - 16, 34,
           (StringLen(g_escolhido) > 0) ? AQ_UP_T : AQ_DN_T,
           (StringLen(g_escolhido) > 0) ? AQ_UP : AQ_DN);
   AQ_Label(g_pfx + "SEL1", InpPainelX + 16, InpPainelY + 38,
            (StringLen(g_escolhido) > 0) ? ("HOJE: " + g_escolhido) : "HOJE: --",
            AQ_TXT, 10);
   AQ_Label(g_pfx + "SEL2", InpPainelX + 16, InpPainelY + 53,
            StringFormat("score %.1f | risco/dia $%.2f (%s do dep. %.0f)",
                         g_scoreEsc, InpDepositoDia * (InpRiscoDiaPct / 100.0),
                         (g_travar ? "TRAVADO" : "RECALCULA"), InpDepositoDia),
            AQ_MUT, 8);

   // cabecalho da tabela
   AQ_Card(g_pfx + "TH", InpPainelX, InpPainelY + 70, PW, 14, AQ_PANEL2, AQ_PANEL2);
   AQ_Label(g_pfx + "H1", InpPainelX + 14,  InpPainelY + 71, "#",        AQ_MUT, 7);
   AQ_Label(g_pfx + "H2", InpPainelX + 40,  InpPainelY + 71, "ATIVO",    AQ_MUT, 7);
   AQ_Label(g_pfx + "H3", InpPainelX + 200, InpPainelY + 71, "SCORE",    AQ_MUT, 7);
   AQ_Label(g_pfx + "H4", InpPainelX + 268, InpPainelY + 71, "ATR%",     AQ_MUT, 7);
   AQ_Label(g_pfx + "H5", InpPainelX + 336, InpPainelY + 71, "SPREAD",   AQ_MUT, 7);
   AQ_Label(g_pfx + "H6", InpPainelX + 410, InpPainelY + 71, "TENDENCIA",AQ_MUT, 7);
   AQ_Label(g_pfx + "H7", InpPainelX + 482, InpPainelY + 71, "LOTE/" + StringFormat("%.0f", InpDepositoDia) + "U", AQ_MUT, 7);
   AQ_Label(g_pfx + "H8", InpPainelX + 560, InpPainelY + 71, "(!) nao cabe", AQ_ORANGE, 7);

   // linhas
   for(int i = 0; i < InpMaxLinhas; i++)
     {
      string s = IntegerToString(i);
      int y = InpPainelY + 86 + i * ROWH;
      AQ_Card(g_pfx + "R" + s, InpPainelX, y - 1, PW, ROWH,
              (i % 2 == 0) ? AQ_BG : AQ_PANEL, (i % 2 == 0) ? AQ_BG : AQ_PANEL);
      AQ_Label(g_pfx + "L" + s + "a", InpPainelX + 14,  y + 2, "", AQ_MUT, 8);
      AQ_Label(g_pfx + "L" + s + "b", InpPainelX + 40,  y + 2, "", AQ_TXT, 8);
      AQ_Label(g_pfx + "L" + s + "c", InpPainelX + 200, y + 2, "", AQ_TXT, 8);
      AQ_Label(g_pfx + "L" + s + "d", InpPainelX + 268, y + 2, "", AQ_MUT, 8);
      AQ_Label(g_pfx + "L" + s + "e", InpPainelX + 336, y + 2, "", AQ_MUT, 8);
      AQ_Label(g_pfx + "L" + s + "f", InpPainelX + 410, y + 2, "", AQ_MUT, 8);
      AQ_Label(g_pfx + "L" + s + "g", InpPainelX + 482, y + 2, "", AQ_GOLD, 8);
     }

   // botoes
   AQ_Botao(g_pfx + "BTN_REC", InpPainelX + 8,   InpPainelY + ph - 30, 130, 22, "RECALCULAR", C'24,64,100', AQ_TXT, 8);
   AQ_Botao(g_pfx + "BTN_TRA", InpPainelX + 144, InpPainelY + ph - 30, 150, 22, "TRAVA: ON", C'16,96,56', AQ_TXT, 8);
   AQ_Botao(g_pfx + "BTN_MIN", InpPainelX + 300, InpPainelY + ph - 30, 120, 22, "MINIMIZAR", AQ_PANEL2, AQ_TXT, 8);
   AQ_Label(g_pfx + "ST", InpPainelX + 10, InpPainelY + ph - 44, g_status, AQ_UP, 8);
  }

void AtualizarPainel()
  {
   AQ_Label(g_pfx + "RES", InpPainelX + PW - 150, InpPainelY + 9, "reset em " + HoraFalta(g_proxReset), AQ_MUT, 8);
   AQ_Set(g_pfx + "SEL1", (StringLen(g_escolhido) > 0) ? ("HOJE: " + g_escolhido) : "HOJE: --", AQ_TXT);
   AQ_Set(g_pfx + "ST", g_status, AQ_UP);
   AQ_Set(g_pfx + "BTN_TRA", g_travar ? "TRAVA: ON" : "TRAVA: OFF",
          AQ_TXT, g_travar ? C'16,96,56' : AQ_PANEL2);

   for(int i = 0; i < InpMaxLinhas; i++)
     {
      string s = IntegerToString(i);
      if(i >= g_n)
        {
         AQ_Set(g_pfx + "L" + s + "a", "", AQ_MUT);
         AQ_Set(g_pfx + "L" + s + "b", "", AQ_MUT);
         AQ_Set(g_pfx + "L" + s + "c", "", AQ_MUT);
         AQ_Set(g_pfx + "L" + s + "d", "", AQ_MUT);
         AQ_Set(g_pfx + "L" + s + "e", "", AQ_MUT);
         AQ_Set(g_pfx + "L" + s + "f", "", AQ_MUT);
         AQ_Set(g_pfx + "L" + s + "g", "", AQ_MUT);
         continue;
        }
      Ranking r = g_rk[i];
      bool sel = (r.sim == g_escolhido);
      color cc = sel ? AQ_GOLD : AQ_TXT;
      AQ_Set(g_pfx + "L" + s + "a", (i == 0 ? "*" : IntegerToString(i + 1)), sel ? AQ_GOLD : AQ_MUT);
      AQ_Set(g_pfx + "L" + s + "b", r.sim, cc);
      AQ_Set(g_pfx + "L" + s + "c", StringFormat("%.1f", r.score), cc);
      AQ_Set(g_pfx + "L" + s + "d", StringFormat("%.2f", r.atrPct), AQ_MUT);
      AQ_Set(g_pfx + "L" + s + "e", IntegerToString(r.spread), AQ_MUT);
      AQ_Set(g_pfx + "L" + s + "f",
             (r.tend > 0 ? "ALTA" : (r.tend < 0 ? "BAIXA" : "LATERAL")),
             (r.tend > 0 ? AQ_UP : (r.tend < 0 ? AQ_DN : AQ_MUT)));
      AQ_Set(g_pfx + "L" + s + "g", StringFormat("%.2f%s", r.lote, r.cabe ? "" : "!"), r.cabe ? (sel ? AQ_GOLD : AQ_CYAN) : AQ_ORANGE);
     }
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| EVENTOS                                                          |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_pfx = "CRK1_" + IntegerToString(ChartID()) + "_";
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, AQ_BG);
   ChartSetInteger(0, CHART_SHOW_GRID, false);

   g_proxReset = ProximoReset();
   MontarRanking();
   g_travar = InpTravarDia;
   EscolherDoDia();
   GravarCSV();
   DesenharPainel();
   AtualizarPainel();

   PrintFormat("CONCURSO RANKING V1 | ativos avaliados: %d | escolhido: %s (score %.1f)",
               g_n, g_escolhido, g_scoreEsc);
   EventSetMillisecondTimer(1000);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   AQ_Apaga(g_pfx);
   ChartRedraw(0);
  }

void OnTick()
  {
   // O painel roda no timer; aqui nada e necessario.
  }

void OnTimer()
  {
   g_proxReset = ProximoReset();

   // novo dia (ou novo bloco de hora configurado) -> refaz o ranking
   datetime chaveDia = iTime(_Symbol, PERIOD_D1, 0);
   if(chaveDia != g_diaChave && g_travar)
     {
      MontarRanking();
      EscolherDoDia();
      GravarCSV();
      DesenharPainel();
     }

   AtualizarPainel();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   if(StringFind(sparam, g_pfx) != 0) return;
   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   string btn = StringSubstr(sparam, StringLen(g_pfx));

   if(btn == "BTN_REC")
     {
      MontarRanking();
      EscolherDoDia();
      GravarCSV();
      DesenharPainel();
      g_status = "Ranking recalculado: " + g_escolhido;
     }
   else if(btn == "BTN_TRA")
     {
      g_travar = !g_travar;
      g_status = g_travar ? "Trava diaria ATIVADA" : "Trava diaria DESLIGADA";
     }
   else if(btn == "BTN_MIN")
     {
      // minimiza escondendo as linhas do ranking (mantem o cabecalho)
      for(int i = 0; i < InpMaxLinhas; i++)
        {
         string s = IntegerToString(i);
         AQ_Apaga(g_pfx + "R" + s);
         AQ_Apaga(g_pfx + "L" + s);
        }
      g_status = "Painel minimizado. Use RECALCULAR para voltar.";
     }

   AtualizarPainel();
  }
//+------------------------------------------------------------------+
