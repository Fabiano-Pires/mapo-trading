//+------------------------------------------------------------------+
//|                                            ZCODE_Apex_Robot.mq5 |
//|         ZCODE SUPER ROBOT v4.0 - criado por ZCode (Z.ai)        |
//|                                                                  |
//|  NOVO NA v4.0 - OS 3 PINES VIRARAM UM ROBO SO:                   |
//|   1. SVMKR_UT_HMA_ORB  -> as SETAS (Key 3 / ATR 1 / Hull 31)     |
//|   2. MAPO [LuxAlgo]    -> LINHA DE FORCA embutida no robo:       |
//|      linha >= 80 = movimento FORTE; < 80 = FRACO. Os pinos       |
//|      (colunas) verdes/vermelhos dao a tendencia                  |
//|   3. Autoview Build-a-bot -> GESTAO em % do preco de entrada:    |
//|      sinal FRACO = perfil SCALP (SL/TP/trailing apertados)       |
//|      sinal FORTE = perfil FOLGADO (SL/TP/trailing amplos)        |
//|   Tudo DENTRO do robo (sem indicador externo) e sincronizado.    |
//|                                                                  |
//|  A ARQUITETURA (SIMPLES DE ENTENDER):                            |
//|   ENTRADA  = seta do UT BOT (confirma na vela fechada)           |
//|   CONFIRMA = MAC (tendencia) + Hull MA + ORB concordam em ate N  |
//|              velas (InpConfirmBars) - e so isso, nada escondido  |
//|   SAIDA    = o proprio UT Bot reverte: o preco cruza o trailing  |
//|              stop ATR e ele mesmo inverte a direcao              |
//|   EXTRAS OPCIONAIS (padrao OFF, ligue se quiser): saidas por  |
//|   desvio da LinReg (InpUseExits), saida pela seta do Perfil B    |
//|   (InpExitOnHmaArrow), ou o modo Perfil B no dropdown            |
//|                                                                  |
//|  NOVO NA v3.3: o modo SIMPLES virou o padrao. O antigo modo      |
//|  "Sincronizado" foi REMOVIDO - ele fazia exatamente o mesmo que  |
//|  o modo UT Bot (sinnimo confuso). Menos camadas, mesmo robo.     |
//|                                                                  |
//|  NOVO NA v3.1 - ZCODE FITA DE MERCADO no topo do grafico:       |
//|   - Forex (10) + Dolar, Criptos (20), Metais (5), Commodities   |
//|     (15) e Indices do mundo (20), incl. B3                      |
//|   - Cada ativo: variacao % do dia (verde sobe/vermelho desce)   |
//|     + CORRELACAO com o simbolo do grafico (Pearson, returns)    |
//|   - LED LOG + SPREAD rolando no cabecalho (estilo fita de voo)  |
//|   - Botao FITA liga/desliga; o painel desce abaixo dela         |
//|                                                                  |
//|  ROBO COMPLETO E AUTONOMO - TODOS OS INDICADORES EMBUTIDOS      |
//|  Nao depende de nenhum indicador externo (sem iCustom):         |
//|  o EA e os indicadores rodam JUNTOS, no mesmo codigo.           |
//|                                                                  |
//|  MOTORES EMBUTIDOS (sincronizados):                             |
//|   1. UT BOT PERFIL A - ATR trailing stop + setas                |
//|      (Pine perfeito: Key 2.0 / ATR 7 / zona extra 0.2 ATR)      |
//|   2. UT BOT PERFIL B - estilo UT_HMA_ORB (Key 3.0 / ATR 1)      |
//|   3. HULL MA (31)          - direcao da tendencia               |
//|   4. MAC LuxAlgo Converging (100/10/10) - filtro de tendencia   |
//|   5. ORB (1010-1015)       - range de abertura do dia           |
//|   6. LINREG (20) +-0.6%    - saidas com atraso 1, uma vez/trade |
//|   7. RSI (14)              - forca do mercado no painel         |
//|                                                                  |
//|  CORRECOES PRINCIPAIS:                                          |
//|   - TRAILING STOP REAL: roda a CADA TICK. O SL da posicao       |
//|     segue o trailing do UT Bot (so aperta, nunca afrouxa).      |
//|   - HISTOGRAMAS DO PAINEL CORRIGIDOS: agora sao DOIS            |
//|     INDICADORES DIFERENTES (MOMENTUM MAC e FORCA RSI), com      |
//|     barras divergindo do zero: forca compradora empurra pra     |
//|     CIMA (verde), vendedora pra BAIXO (vermelha). Nunca         |
//|     ficam iguais, porque medem coisas diferentes.               |
//|   - COFRE DIARIO: se a perda do dia passar do limite, o robo    |
//|     fecha tudo e para ate o dia seguinte.                       |
//|                                                                  |
//|  OPERACAO: plotou seta = entrou (direto ou apos confirmacao     |
//|  dos filtros em ate N velas). Botoes manuais no painel.         |
//|  Painel: X=40 da lateral, Y=25 do topo (ajustavel).             |
//+------------------------------------------------------------------+
#property copyright "ZCODE SUPER ROBOT v4.0 - criado por ZCode (Z.ai)"
#property version   "4.00"
#property description "SUPER: setas UT ORB + MAPO 80 (forca do movimento) + gestao % dupla."
#property description "Sinal FRACO = perfil SCALP (SL/TP/trailing apertados); FORTE (>=80) = folgado."
#property description "UT Bot (2 perfis) + Hull MA + MAC LuxAlgo + ORB + LinReg + RSI, tudo embutido."
#property description "FITA DE MERCADO no topo + painel. Trailing stop real a cada tick."
#property description "Cofre diario. Sem indicador externo: tudo calculado dentro do robo."

#include <Trade\Trade.mqh>

//====================== ENUMS ======================================
enum ENUM_STRATEGY
{
   STRAT_UTBOT  = 0,  // SIMPLES: UT Bot entra, indicadores confirmam
   STRAT_HMAORB = 1,  // PERFIL B (estilo UT_HMA_ORB)
   STRAT_SUPER  = 2   // SUPER: setas UT ORB + MAPO 80 + gestao % dupla
};

enum ENUM_TRAILMODE
{
   TRAIL_OFF    = 0,  // Desligado
   TRAIL_POINTS = 1,  // Trailing classico (pontos)
   TRAIL_UTBOT  = 2,  // SL segue o trailing do UT Bot
   TRAIL_PCT    = 3   // SUPER: trailing/SL/TP em % (scalp x forte)
};

//====================== ENTRADAS (INPUTS) ==========================
input group "==== ZCODE APEX | ESTRATEGIA ===="
input ENUM_STRATEGY InpStrategy      = STRAT_SUPER; // Modo: SUPER (padrao) / SIMPLES / Perfil B
input int    InpConfirmBars          = 2;          // Velas de espera pela confirmacao dos filtros
input bool   InpUseHmaFilter         = false;      // EXTRA: exigir direcao da Hull MA concordante
input bool   InpExitOnHmaArrow       = false;      // EXTRA: sair na seta contraria do Perfil B

input group "==== UT BOT - PERFIL A (Pine perfeito) ===="
input double InpKeyValue   = 2.0;       // Key Value (sensibilidade)
input int    InpATRPeriod  = 7;         // Periodo do ATR (RMA, igual ao Pine)
input bool   InpUseHA      = false;     // Sinais de velas Heikin Ashi
input double InpBufferATR  = 0.2;       // Zona extra de confirmacao (x ATR)

input group "==== UT BOT - PERFIL B (estilo UT_HMA_ORB) ===="
input double InpKeyB       = 3.0;       // Key Value do Perfil B
input int    InpAtrB       = 1;         // Periodo do ATR do Perfil B

input group "==== FILTRO MAC (LuxAlgo Converging) ===="
input bool   InpUseMAC     = true;      // Exigir concordancia da tendencia MAC
input int    InpMACLength  = 100;       // MAC: length
input int    InpMACIncr    = 10;        // MAC: increment
input int    InpMACFast    = 10;        // MAC: fast

input group "==== HULL MA ===="
input int    InpHmaPeriod  = 31;        // Periodo da Hull MA

input group "==== ORB (range de abertura) ===="
input bool   InpUseOrbFilter = false;   // Exigir rompimento do ORB para entrar
input string InpOrbSession   = "1010-1015"; // Sessao do ORB (HHMM-HHMM)

input group "==== SUPER | MAPO: FORCA DO MOVIMENTO ===="
input int    InpMapoMin    = 10;       // MAPO: tamanho minimo das medias
input int    InpMapoMax    = 100;      // MAPO: tamanho maximo das medias
input int    InpMapoSmooth = 9;        // MAPO: suavizacao das linhas
input double InpMapoStrong = 80.0;     // Nivel FORTE da linha (80 = como no TradingView)
input bool   InpMapoPins   = true;     // Pinos concordantes: verdes=compra, vermelhos=venda

input group "==== SUPER | GESTAO % (sinal FRACO = SCALP) ===="
input double InpScalpSLPct    = 0.15;  // SCALP: Stop Loss (% da entrada)
input double InpScalpTPPct    = 0.30;  // SCALP: Take Profit (% da entrada)
input double InpScalpTSactPct = 0.10;  // SCALP: trailing ativa com lucro de (%)
input double InpScalpTSDstPct = 0.12;  // SCALP: distancia do trailing (%)

input group "==== SUPER | GESTAO % (sinal FORTE >= 80) ===="
input double InpStrongSLPct    = 0.60; // FORTE: Stop Loss (% da entrada)
input double InpStrongTPPct    = 1.50; // FORTE: Take Profit (% da entrada)
input double InpStrongTSactPct = 0.40; // FORTE: trailing ativa com lucro de (%)
input double InpStrongTSDstPct = 0.35; // FORTE: distancia do trailing (%)

input group "==== EXTRA OPCIONAL: SAIDAS LINREG (padrao OFF) ===="
input bool   InpUseExits   = false;     // EXTRA: sair quando o preco desvia da LinReg
input int    InpLRPeriod   = 20;        // Periodo da regressao linear
input double InpExitPct    = 0.6;       // Desvio de saida (%)
input int    InpExitDelay  = 1;         // Atraso da saida (velas)

input group "==== RSI (forca no painel) ===="
input int    InpRsiPeriod  = 14;        // Periodo do RSI

input group "==== TRAILING STOP (SL movel) ===="
input ENUM_TRAILMODE InpTrailMode  = TRAIL_PCT; // Modo: % (SUPER), UT Bot, pontos ou OFF
input int    InpTrailPoints  = 200;     // Trailing classico: distancia (pontos)
input int    InpTrailStep    = 10;      // Passo minimo para mover o SL (pontos)
input int    InpLineWindow   = 250;     // Velas das linhas no grafico (0 = ocultas)

input group "==== FILTROS DE TEMPO ===="
input bool   InpUseSession  = true;       // Bloquear ENTRADAS na sessao abaixo
input string InpSession     = "2200-0500"; // Sessao bloqueada (HHMM-HHMM)
input bool   InpUseCooldown = true;       // Cooldown entre sinais (minutos)
input int    InpCooldownMin = 5;          // Cooldown (minutos)

input group "==== RISCO / GERENCIAMENTO ===="
input double InpLots          = 0.10;    // Lote fixo
input bool   InpUseRisk       = false;   // Dimensionar lote por risco (%)
input double InpRiskPct       = 1.0;     // Risco por trade (% do equity)
input bool   InpUseRRTP       = false;   // Take Profit = RR x distancia do SL
input double InpRR            = 2.0;     // Relacao Risco/Retorno do TP
input int    InpSLPoints      = 0;       // SL inicial fixo (pontos, 0 = usar trailing)
input int    InpTPPoints      = 0;       // TP fixo (pontos, 0 = sem TP fixo)
input bool   InpReverse       = true;    // Sinal oposto fecha a posicao
input bool   InpUseDailyGuard = true;    // Cofre diario (para no limite)
input bool   InpGuardByPct    = true;    // Limite em % do equity (senao em dinheiro)
input double InpMaxDailyLoss  = 5.0;     // Perda maxima do dia (5 = 5%)

input group "==== OPERACAO ===="
input bool   InpAlerts        = true;    // Alertas pop-up nos sinais
input ulong  InpMagic         = 882301;  // Magic number

input group "==== PAINEL / VISUAL ===="
input int    InpPanelX        = 40;      // Distancia X do painel
input int    InpPanelY        = 25;      // Distancia Y do painel
input int    InpHistLen       = 30;      // Barras dos histogramas do painel
input bool   InpPlotArrows    = true;    // Plotar setas dos sinais
input bool   InpShowLevels    = true;    // Mostrar niveis de saida (LinReg)

input group "==== FITA DE MERCADO (topo) ===="
input bool   InpTapeOn        = true;    // Mostrar a FITA de mercados no topo
input string InpTapeSuffix     = "";      // Sufixo dos simbolos no seu corretor (ex: .m)
input int    InpTapeRefresh   = 5;       // Refresh dos precos (segundos)
input int    InpTapeBars      = 60;      // Barras para calcular a correlacao
input bool   InpTapeDump      = false;   // Salvar lista de simbolos da corretora (MQL5\Files)
input string InpTapeExtra      = "";      // Extras da fita: MOSTRAR:SIMBOLO|MOSTRAR:SIMBOLO

//====================== GLOBAIS ====================================
#define PANEL_W 320
#define PANEL_H 680

CTrade    trade;
datetime  g_lastBar    = 0;
bool      g_firstRun   = true;
bool      g_paused     = false;
bool      g_dayStopped = false;
datetime  g_guardDay   = 0;
datetime  g_lastAlert  = 0;
string    PFX          = "ZCODE_";

int  g_blkA = -1, g_blkB = -1;      // sessao bloqueada (minutos)
int  g_orbA = -1, g_orbB = -1;      // janela do ORB (minutos)

// Serie cronologica (indice 0 = vela mais antiga da janela)
int      g_n = 0;
datetime g_t[];
double   g_src[], g_close[], g_atrA[], g_atrB[];
double   g_stopA[], g_stopB[], g_lr[], g_fma[], g_ma[], g_hma[], g_diff[];
double   g_orbH[], g_orbL[], g_rsi[];
int      g_posA[], g_posB[];
bool     g_buy[], g_sell[], g_buyB[], g_sellB[], g_exl[], g_exs[];
bool     g_disable[], g_macUp[], g_hmaUp[];

// Confirmacao sincronizada (seta espera os filtros por N velas)
int      g_pendDir = 0;      // 1 compra, -1 venda, 0 nada
int      g_pendBars = 0;

// Entradas executadas (setas em negrito no grafico)
datetime g_exeT[];
double   g_exeP[];
int      g_exeDir[];

// Registry dos objetos do painel (para minimizar)
string   g_objs[];
bool     g_min = false;

// Geometria dos histogramas
int      g_histAy = 0, g_histBy = 0;
int      g_histW = 300, g_histH = 76;
int      g_histN = 30;

// SUPER: MAPO (forca do movimento) + gestao % dupla (scalp x forte)
double   g_mapoLen[], g_mapoPer[];     // linhas normalizadas 0-100 (len = forca, per = pinos)
double   g_mapoLenRaw[], g_mapoPerRaw[];
double   g_csum[];                     // soma cumulativa do src (igual ao ta.cum do Pine)
bool     g_mapoValid[];
int      g_curProfile = 0;             // perfil da gestao: 0 = SCALP (fraco), 1 = FORTE (>=80)
double   g_pEntry = 0.0;               // preco de entrada p/ gestao %
double   g_pExtreme = 0.0;             // extremo favoravel desde a entrada
bool     g_tsArmed = false;            // trailing % armado (lucro >= ativacao)
double   g_pTrail = 0.0;               // nivel atual do trailing %

//====================== FITA DE MERCADO ============================
#define TAPE_H 188        // altura padrao da fita (cabecalho + 6 linhas)

bool     g_tapeOn     = false;     // estado real (definido no OnInit a partir do input)
int      g_tapeN      = 0;         // total de ativos na fita
string   g_tapeDisp[];             // nome exibido na celula
string   g_tapeSym[];              // simbolo resolvido ("" = nao achou)
double   g_tapeRef[];              // fechamento D1 anterior (referencia do %)
double   g_tapeCorr[];             // correlacao com o grafico (-2 = sem dados)
int      g_tapeRow[], g_tapeCol[];
int      g_rowsN = 6;              // 6 linhas fixas + CUSTOM (se usar extras)
int      g_rowCells[7];
string   g_rowNames[7];
string   g_rowCsv[7];
int      g_tapeH = TAPE_H;         // altura real da fita (cresce com a linha CUSTOM)
string   g_allSym[];               // lista completa de simbolos do corretor (MAIUSCULAS)
datetime g_tapeRefT = 0;
datetime g_tapePxT  = 0;
int      g_tapePos  = 0;
string   g_ledLog[4];

//====================== HELPERS DE OBJETOS =========================
void RegObj(const string nm)
{
   int n = ArraySize(g_objs);
   ArrayResize(g_objs, n + 1);
   g_objs[n] = nm;
}

void SetObjProps(const string name, bool back)
{
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, back);
   RegObj(name);
}

void CreateLabel(const string name, int x, int y, const string text,
                 color clr, int fontSize, const string font)
{
   string nm = PFX + name;
   ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetString(0, nm, OBJPROP_TEXT, text);
   ObjectSetString(0, nm, OBJPROP_FONT, font);
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, fontSize);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   SetObjProps(nm, false);
}

void CreateButton(const string name, int x, int y, int w, int h,
                  const string text, color bg, color fg)
{
   string nm = PFX + name;
   ObjectCreate(0, nm, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nm, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nm, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetString(0, nm, OBJPROP_TEXT, text);
   ObjectSetString(0, nm, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, nm, OBJPROP_BORDER_COLOR, clrBlack);
   ObjectSetInteger(0, nm, OBJPROP_STATE, false);
   SetObjProps(nm, false);
}

void CreateRect(const string name, int x, int y, int w, int h, color bg)
{
   string nm = PFX + name;
   ObjectCreate(0, nm, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nm, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nm, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nm, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, bg);
   SetObjProps(nm, false);
}

void SetText(const string name, const string text, color clr)
{
   string nm = PFX + name;
   ObjectSetString(0, nm, OBJPROP_TEXT, text);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
}

//====================== SESSOES / TEMPO ============================
// Aceita "1010-1015" e "2200-0500" (HHMM ou HMM, com ou sem ":")
int ParseHHMM(const string token)
{
   int L = StringLen(token);
   if (L < 3 || L > 4) return -1;
   int h = (int)StringToInteger(StringSubstr(token, 0, L - 2));
   int m = (int)StringToInteger(StringSubstr(token, L - 2));
   if (h < 0 || h > 23 || m < 0 || m > 59) return -1;
   return h * 60 + m;
}

bool ParseRange(const string text, int &a, int &b)
{
   a = -1; b = -1;
   string s = text;
   StringReplace(s, ":", "");
   StringReplace(s, " ", "");
   int dash = StringFind(s, "-");
   if (dash < 0) return false;
   a = ParseHHMM(StringSubstr(s, 0, dash));
   b = ParseHHMM(StringSubstr(s, dash + 1));
   return (a >= 0 && b >= 0);
}

int MinutesOf(datetime t)
{
   MqlDateTime dt;
   TimeToStruct(t, dt);
   return dt.hour * 60 + dt.min;
}

bool InMinutesRange(const int m, const int a, const int b)
{
   if (a < 0 || b < 0) return false;
   if (a <= b) return (m >= a && m < b);
   return (m >= a || m < b);     // janela cruzando a meia-noite
}

bool InBlockedSession(datetime t) { return InMinutesRange(MinutesOf(t), g_blkA, g_blkB); }
bool InOrbWindow(datetime t)      { return InMinutesRange(MinutesOf(t), g_orbA, g_orbB); }

//====================== MATEMATICA (PINE -> MQL5) ==================
double SmaSrc(int endIdx, int len)
{
   if (endIdx < len - 1) return -1.0;
   double s = 0.0;
   for (int j = endIdx - len + 1; j <= endIdx; j++) s += g_src[j];
   return s / (double)len;
}

double HighestHigh(const MqlRates &r[], int endIdx, int len, bool &valid)
{
   valid = (endIdx >= len - 1);
   int start = MathMax(0, endIdx - len + 1);
   double mx = r[start].high;
   for (int j = start + 1; j <= endIdx; j++)
      if (r[j].high > mx) mx = r[j].high;
   return mx;
}

double LowestLow(const MqlRates &r[], int endIdx, int len, bool &valid)
{
   valid = (endIdx >= len - 1);
   int start = MathMax(0, endIdx - len + 1);
   double mn = r[start].low;
   for (int j = start + 1; j <= endIdx; j++)
      if (r[j].low < mn) mn = r[j].low;
   return mn;
}

// WMA com pesos len..1 (igual ao ta.wma do Pine), sobre g_close
double WmaCl(int endIdx, int len, bool &ok)
{
   ok = (endIdx >= len - 1 && len >= 1);
   if (!ok) return 0.0;
   double num = 0.0, den = 0.0;
   for (int k = 0; k < len; k++)
   {
      double w = (double)(len - k);              // mais antigo = peso maior
      num += g_close[endIdx - (len - 1) + k] * w;
      den += w;
   }
   return num / den;
}

// WMA sobre o array Diff (2a etapa da Hull MA)
double WmaDiff(int endIdx, int len, bool &ok)
{
   ok = (endIdx >= len - 1 && len >= 1);
   if (!ok) return 0.0;
   double num = 0.0, den = 0.0;
   for (int k = 0; k < len; k++)
   {
      double w = (double)(len - k);
      num += g_diff[endIdx - (len - 1) + k] * w;
      den += w;
   }
   return num / den;
}

// ta.linreg(src, len, 0): valor da reta de regressao na vela atual
double LinRegAt(int endIdx, int len, bool &valid)
{
   valid = (endIdx >= len - 1 && len >= 2);
   if (!valid) return 0.0;
   int    n = len;
   double sumX = 0, sumY = 0, sumXY = 0, sumX2 = 0;
   for (int x = 0; x < n; x++)
   {
      double y = g_src[endIdx - n + 1 + x];
      sumX  += x;
      sumY  += y;
      sumXY += x * y;
      sumX2 += x * x;
   }
   double denom = n * sumX2 - sumX * sumX;
   if (denom == 0.0) { valid = false; return 0.0; }
   double b = (n * sumXY - sumX * sumY) / denom;
   double a = (sumY - b * sumX) / n;
   return a + b * (n - 1);
}

//====================== MOTOR DE CALCULO ===========================
// Tudo calculado por vela FECHADA (sem repaint), igual ao Pine.
bool ComputeSeries()
{
   int W = MathMax(MathMax(InpMACLength, InpHmaPeriod),
                   MathMax(InpLRPeriod, MathMax(InpMapoMax + InpMapoSmooth, 300)));
   W = MathMax(W + 10, 400);
   MqlRates r[];
   ArraySetAsSeries(r, false);
   int copied = CopyRates(_Symbol, _Period, 0, W, r);
   if (copied < 200) return false;

   int n = copied - 1;               // descarta a vela em formacao
   g_n = n;
   ArrayResize(g_t, n);     ArrayResize(g_src, n);    ArrayResize(g_close, n);
   ArrayResize(g_atrA, n);  ArrayResize(g_atrB, n);   ArrayResize(g_stopA, n);
   ArrayResize(g_stopB, n); ArrayResize(g_lr, n);     ArrayResize(g_fma, n);
   ArrayResize(g_ma, n);    ArrayResize(g_hma, n);    ArrayResize(g_diff, n);
   ArrayResize(g_orbH, n);  ArrayResize(g_orbL, n);   ArrayResize(g_rsi, n);
   ArrayResize(g_posA, n);  ArrayResize(g_posB, n);   ArrayResize(g_buy, n);
   ArrayResize(g_sell, n);  ArrayResize(g_buyB, n);   ArrayResize(g_sellB, n);
   ArrayResize(g_exl, n);   ArrayResize(g_exs, n);    ArrayResize(g_disable, n);
   ArrayResize(g_macUp, n); ArrayResize(g_hmaUp, n);
   ArrayResize(g_mapoLen, n);    ArrayResize(g_mapoPer, n);
   ArrayResize(g_mapoLenRaw, n); ArrayResize(g_mapoPerRaw, n);
   ArrayResize(g_csum, n);       ArrayResize(g_mapoValid, n);

   // Hull MA
   int half = InpHmaPeriod / 2;
   int sqn  = (int)MathRound(MathSqrt((double)InpHmaPeriod));

   // Estado ATR (RMA igual ao ta.atr do Pine)
   double trSumA = 0.0, atrA = 0.0;
   double trSumB = 0.0, atrB = 0.0;

   // Estado dos trails
   double stopA = 0.0, stopB = 0.0;
   int    posA = 0, posB = 0, utA = 0, utPrev = 0;

   // Estado MAC (Moving Average Converging, LuxAlgo)
   double k = 1.0 / (double)InpMACIncr;
   double macAlpha = 0.0, macMA = 0.0, macMA2 = 0.0, macFMA = 0.0;
   bool   maValid = false, ma2Valid = false, fmaValid = false, upPrevValid = false;
   double prevUpper = 0.0, prevLower = 0.0;

   // Estado das saidas LinReg
   int    shortCnt = 0, longCnt = 0;
   bool   prevExL = false, prevExS = false, firedL = false, firedS = false;
   datetime lastSigT = 0;

   // Estado RSI (Wilder)
   double avgG = 0.0, avgL = 0.0, gSum = 0.0, lSum = 0.0, rsiVal = 50.0;
   int    rsiCnt = 0;

   // Estado ORB
   double orbCurH = EMPTY_VALUE, orbCurL = EMPTY_VALUE;

   // Estado HMA
   bool hmaPrevValid = false;

   // Estado MAPO (soma cumulativa do src, igual ao ta.cum do Pine)
   double cumSum = 0.0;

   for (int i = 0; i < n; i++)
   {
      g_t[i]    = r[i].time;
      g_close[i] = r[i].close;
      double haC = (r[i].open + r[i].high + r[i].low + r[i].close) / 4.0;
      g_src[i]  = InpUseHA ? haC : r[i].close;
      cumSum   += g_src[i];
      g_csum[i] = cumSum;

      //----- ATR RMA (duas sementes: perfil A e perfil B)
      double tr = (i == 0)
                  ? (r[i].high - r[i].low)
                  : MathMax(r[i].high - r[i].low,
                            MathMax(MathAbs(r[i].high - r[i - 1].close),
                                    MathAbs(r[i].low  - r[i - 1].close)));
      trSumA += tr;
      if (i < InpATRPeriod - 1)       atrA = trSumA / (i + 1);
      else if (i == InpATRPeriod - 1) atrA = trSumA / (double)InpATRPeriod;
      else                            atrA = (atrA * (InpATRPeriod - 1) + tr) / (double)InpATRPeriod;
      trSumB += tr;
      if (i < InpAtrB - 1)            atrB = trSumB / (i + 1);
      else if (i == InpAtrB - 1)      atrB = trSumB / (double)InpAtrB;
      else                            atrB = (atrB * (InpAtrB - 1) + tr) / (double)InpAtrB;
      g_atrA[i] = atrA;
      g_atrB[i] = atrB;

      //----- TRAILING STOP A (UT Bot, recursao exata do Pine)
      double nLossA = InpKeyValue * atrA;
      double prevA  = (i == 0) ? 0.0 : stopA;
      double prevSrc = (i == 0) ? 0.0 : g_src[i - 1];
      double sA;
      if (g_src[i] > prevA && prevSrc > prevA)      sA = MathMax(prevA, g_src[i] - nLossA);
      else if (g_src[i] < prevA && prevSrc < prevA) sA = MathMin(prevA, g_src[i] + nLossA);
      else                                          sA = (g_src[i] > prevA) ? g_src[i] - nLossA
                                                                          : g_src[i] + nLossA;
      stopA = sA;
      g_stopA[i] = sA;
      if (i >= 1)
      {
         if (prevSrc < prevA && g_src[i] > prevA)      posA = 1;
         else if (prevSrc > prevA && g_src[i] < prevA) posA = -1;
      }
      g_posA[i] = posA;

      //----- TRAILING STOP B (estilo UT_HMA_ORB) + setas estritas
      double nLossB = InpKeyB * atrB;
      double prevB  = (i == 0) ? 0.0 : stopB;
      double sB;
      if (g_src[i] > prevB && prevSrc > prevB)      sB = MathMax(prevB, g_src[i] - nLossB);
      else if (g_src[i] < prevB && prevSrc < prevB) sB = MathMin(prevB, g_src[i] + nLossB);
      else                                          sB = (g_src[i] > prevB) ? g_src[i] - nLossB
                                                                          : g_src[i] + nLossB;
      stopB = sB;
      g_stopB[i] = sB;
      bool arrowBBuy = false, arrowBSell = false;
      if (prevSrc < prevB && g_src[i] > prevB)      posB = 1;
      else if (prevSrc > prevB && g_src[i] < prevB) posB = -1;
      if (i >= 1)
      {
         if (prevSrc < prevB && g_src[i] > sB)      arrowBBuy = true;
         else if (prevSrc > prevB && g_src[i] < sB) arrowBSell = true;
      }
      g_posB[i]  = posB;
      g_buyB[i]  = arrowBBuy;
      g_sellB[i] = arrowBSell;

      //----- UT Bot Perfil A: cruzamento estrito + zona extra (buffer)
      bool strongBuy = false, strongSell = false, buyBuf = false, sellBuf = false;
      if (i >= 1)
      {
         strongBuy  = (g_src[i] > sA) && (prevSrc <= prevA) && (g_src[i] > prevSrc);
         strongSell = (sA > g_src[i]) && (prevA <= prevSrc) && (g_src[i] < prevSrc);
         buyBuf  = strongBuy  && (g_src[i] > sA + InpBufferATR * atrA);
         sellBuf = strongSell && (g_src[i] < sA - InpBufferATR * atrA);
      }
      utA = buyBuf ? 1 : (sellBuf ? -1 : (i > 0 ? utA : 0));
      g_buy[i]  = buyBuf;
      g_sell[i] = sellBuf;

      //----- MAC (LuxAlgo Moving Average Converging)
      bool upValid = false, loValid = false;
      double upper = HighestHigh(r, i, InpMACLength, upValid);
      double lower = LowestLow (r, i, InpMACLength, loValid);

      bool crossNow = false;
      if (i >= 1 && maValid && ma2Valid)
         crossNow = (g_src[i] > macMA && g_src[i - 1] <= macMA2) ||
                    (g_src[i] < macMA && g_src[i - 1] >= macMA2);

      double aNew = macAlpha;
      if (crossNow)                                              aNew = 2.0 / (InpMACLength + 1);
      else if (maValid && upPrevValid && upValid &&
               g_src[i] > macMA && upper > prevUpper)            aNew = macAlpha + k;
      else if (maValid && upPrevValid && loValid &&
               g_src[i] < macMA && lower < prevLower)            aNew = macAlpha + k;

      bool   maNewValid = false;
      double maNew = 0.0;
      double initMA = SmaSrc(i, InpMACLength);
      if (initMA >= 0.0)
      {
         if (!maValid) { maNew = initMA; maNewValid = true; }
         else          { maNew = macMA + macAlpha * (g_src[i] - macMA); maNewValid = true; }
      }

      double fmaNew = 0.0;
      if (!fmaValid)                                 fmaNew = g_src[i];
      else if (crossNow)                             fmaNew = (g_src[i] + macFMA) / 2.0;
      else if (maNewValid && g_src[i] > maNew)       fmaNew = MathMax(g_src[i], macFMA) + (g_src[i] - macFMA) / InpMACFast;
      else                                           fmaNew = MathMin(g_src[i], macFMA) + (g_src[i] - macFMA) / InpMACFast;

      g_fma[i]   = fmaNew;
      g_ma[i]    = maNew;
      g_macUp[i] = (maNewValid && fmaNew > maNew);

      macMA2 = macMA;    ma2Valid = maValid;
      macMA  = maNew;    maValid  = maNewValid;
      macFMA = fmaNew;   fmaValid = true;
      prevUpper = upper; prevLower = lower; upPrevValid = true;
      macAlpha = aNew;

      //----- Hull MA (WMA de WMA, igual ao Pine)
      bool okFull = false, okHalf = false, okS = false;
      double wFull = WmaCl(i, InpHmaPeriod, okFull);
      double wHalf = WmaCl(i, half, okHalf);
      if (okFull && okHalf) g_diff[i] = 2.0 * wHalf - wFull;
      else                  g_diff[i] = 0.0;
      bool hmaReady = (i >= InpHmaPeriod - 1 + sqn - 1) && okFull && okHalf;
      if (hmaReady) g_hma[i] = WmaDiff(i, sqn, okS);
      else          g_hma[i] = 0.0;
      g_hmaUp[i] = hmaReady && hmaPrevValid && okS && (g_hma[i] > g_hma[i - 1]);
      hmaPrevValid = hmaReady && okS;

      //----- RSI (Wilder)
      if (i >= 1)
      {
         double ch = g_src[i] - g_src[i - 1];
         double gn = MathMax(ch, 0.0);
         double ls = MathMax(-ch, 0.0);
         rsiCnt++;
         if (rsiCnt <= InpRsiPeriod) { gSum += gn; lSum += ls; }
         if (rsiCnt == InpRsiPeriod)
         {
            avgG = gSum / (double)InpRsiPeriod;
            avgL = lSum / (double)InpRsiPeriod;
         }
         else if (rsiCnt > InpRsiPeriod)
         {
            avgG = (avgG * (InpRsiPeriod - 1) + gn) / (double)InpRsiPeriod;
            avgL = (avgL * (InpRsiPeriod - 1) + ls) / (double)InpRsiPeriod;
         }
         if (rsiCnt >= InpRsiPeriod)
            rsiVal = (avgL > 0.0) ? 100.0 - 100.0 / (1.0 + avgG / avgL) : 100.0;
      }
      else { rsiVal = 50.0; rsiCnt = 0; }
      g_rsi[i] = rsiVal;

      //----- ORB (range de abertura, persiste apos a janela)
      bool inS = InOrbWindow(g_t[i]);
      bool prevS = (i > 0) ? InOrbWindow(g_t[i - 1]) : false;
      if (inS && !prevS)      { orbCurH = r[i].high; orbCurL = r[i].low; }
      else if (inS)
      {
         if (orbCurH == EMPTY_VALUE) { orbCurH = r[i].high; orbCurL = r[i].low; }
         else
         {
            if (r[i].high > orbCurH) orbCurH = r[i].high;
            if (r[i].low  < orbCurL) orbCurL = r[i].low;
         }
      }
      g_orbH[i] = orbCurH;
      g_orbL[i] = orbCurL;

      //----- MAPO (Moving Averages Proximity, LuxAlgo) - FORCA do movimento
      // per = % das medias (min..max) que o preco esta acima = os PINOS
      // len = tamanho da media mais PROXIMA do preco = a LINHA DE FORCA
      double lenRaw = 0.0, perRaw = 0.0;
      bool mapoOk = false;
      if (i >= InpMapoMax && InpMapoMax > InpMapoMin && InpMapoMin >= 1)
      {
         double maxMin = MathAbs(g_src[i] - (cumSum - g_csum[i - InpMapoMin]) / (double)InpMapoMin);
         int    bestLen = InpMapoMin;
         for (int k = InpMapoMin; k <= InpMapoMax; k++)
         {
            double maK = (cumSum - g_csum[i - k]) / (double)k;
            if (g_src[i] > maK) perRaw += 1.0;
            double ae = MathAbs(g_src[i] - maK);
            if (ae < maxMin)       { maxMin = ae; bestLen = k; }
            else if (ae == maxMin) bestLen = k;   // empate: vence o k maior (igual ao Pine)
         }
         lenRaw = (double)bestLen;
         mapoOk = true;
      }
      g_mapoLenRaw[i] = lenRaw;
      g_mapoPerRaw[i] = perRaw;
      if (mapoOk && i >= InpMapoMax + InpMapoSmooth - 1)
      {
         double sLen = 0.0, sPer = 0.0;
         for (int j = 0; j < InpMapoSmooth; j++)
         {
            sLen += g_mapoLenRaw[i - j];
            sPer += g_mapoPerRaw[i - j];
         }
         sLen /= (double)InpMapoSmooth;
         sPer /= (double)InpMapoSmooth;
         double span = (double)(InpMapoMax - InpMapoMin + 1);
         g_mapoLen[i]   = (sLen - (double)InpMapoMin) / span * 100.0;
         g_mapoPer[i]   = sPer / span * 100.0;
         g_mapoValid[i] = true;
      }
      else
      {
         g_mapoLen[i]   = 0.0;
         g_mapoPer[i]   = 50.0;
         g_mapoValid[i] = false;
      }

      //----- Saidas por desvio da regressao linear (Pine perfeito)
      bool lrValid = false;
      double lr = LinRegAt(i, InpLRPeriod, lrValid);
      g_lr[i] = lr;
      double lru = lr * (1.0 + InpExitPct / 100.0);
      double lrl = lr * (1.0 - InpExitPct / 100.0);
      bool exitShortCond = (utA == -1) && lrValid && (g_src[i] > lru);
      bool exitLongCond  = (utA ==  1) && lrValid && (g_src[i] < lrl);

      shortCnt = exitShortCond ? shortCnt + 1 : 0;
      longCnt  = exitLongCond  ? longCnt  + 1 : 0;
      bool exitLong  = InpUseExits && (longCnt  >= InpExitDelay);
      bool exitShort = InpUseExits && (shortCnt >= InpExitDelay);
      bool exlOnce = exitLong  && !prevExL;
      bool exsOnce = exitShort && !prevExS;
      if (i >= 1 && utA != utPrev) { firedL = false; firedS = false; }
      bool exlFinal = exlOnce && !firedL;
      bool exsFinal = exsOnce && !firedS;
      if (exlFinal) firedL = true;
      if (exsFinal) firedS = true;
      prevExL = exitLong;
      prevExS = exitShort;
      g_exl[i] = exlFinal;      // saidas NUNCA bloqueadas por filtro de tempo
      g_exs[i] = exsFinal;
      utPrev = utA;

      //----- Filtros de tempo (bloqueiam apenas ENTRADAS)
      bool inBlk = InpUseSession && InBlockedSession(g_t[i]);
      bool cool  = InpUseCooldown && (i > 0) &&
                   ((long)(g_t[i] - lastSigT) < (long)InpCooldownMin * 60);
      g_disable[i] = inBlk || cool;
      if (g_buy[i] || g_sell[i] || g_buyB[i] || g_sellB[i] || g_exl[i] || g_exs[i])
         lastSigT = g_t[i];
   }
   return true;
}

//====================== ESTADO DOS FILTROS =========================
// Fonte unica de verdade para TradeSignals e para o painel.
void FilterStates(int idx, bool &fltB, bool &fltS, bool &timeOk)
{
   bool macOkB = !InpUseMAC || g_macUp[idx];
   bool macOkS = !InpUseMAC || !g_macUp[idx];
   bool hmaOkB = !InpUseHmaFilter || g_hmaUp[idx];
   bool hmaOkS = !InpUseHmaFilter || !g_hmaUp[idx];
   bool orbOkB = !InpUseOrbFilter || (g_orbH[idx] == EMPTY_VALUE) || (g_src[idx] > g_orbH[idx]);
   bool orbOkS = !InpUseOrbFilter || (g_orbL[idx] == EMPTY_VALUE) || (g_src[idx] < g_orbL[idx]);
   // SUPER: pinos do MAPO (colunas) - verdes confirmam compra, vermelhos venda
   bool pins = (InpStrategy == STRAT_SUPER && InpMapoPins);
   bool pinsOkB = !pins || !g_mapoValid[idx] || (g_mapoPer[idx] > 50.0);
   bool pinsOkS = !pins || !g_mapoValid[idx] || (g_mapoPer[idx] < 50.0);
   fltB = macOkB && hmaOkB && orbOkB && pinsOkB;
   fltS = macOkS && hmaOkS && orbOkS && pinsOkS;
   timeOk = !g_disable[idx];
}

// SUPER: classifica a forca do sinal pela linha MAPO (>= 80 = FORTE)
void ClassifyStrength(const int idx)
{
   if (InpStrategy != STRAT_SUPER) { g_curProfile = 0; return; }
   g_curProfile = (g_mapoValid[idx] && g_mapoLen[idx] >= InpMapoStrong) ? 1 : 0;
}

string ProfileName()
{
   return (g_curProfile == 1) ? "FORTE" : "SCALP";
}

//====================== OPERACIONAL ================================
double NormalizeLots(double lots)
{
   double minV = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxV = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if (step > 0) lots = MathFloor(lots / step + 0.0000001) * step;
   return MathMin(maxV, MathMax(minV, lots));
}

// Nivel atual do trailing stop do perfil ativo (ultima vela fechada)
double TrailLevelNow()
{
   if (g_n < 1) return 0.0;
   int idx = g_n - 1;
   return (InpStrategy == STRAT_HMAORB) ? g_stopB[idx] : g_stopA[idx];
}

double CalcLots()
{
   if (!InpUseRisk) return NormalizeLots(InpLots);
   double slPoints = 0.0;
   double ref = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double tr = TrailLevelNow();
   if (tr > 0.0 && tr < ref) slPoints = (ref - tr) / _Point;
   if (InpTrailMode == TRAIL_PCT)
   {
      double slPct = (g_curProfile == 1) ? InpStrongSLPct : InpScalpSLPct;
      if (slPct > 0.0) slPoints = ref * slPct / 100.0 / _Point;
   }
   if (slPoints <= 0.0 && InpSLPoints > 0) slPoints = (double)InpSLPoints;
   if (slPoints <= 0.0)
   {
      double atrNow = (g_n > 0) ? g_atrA[g_n - 1] : 0.0;
      slPoints = (atrNow > 0) ? (2.0 * atrNow / _Point) : 200.0;
   }
   double riskMoney  = AccountInfoDouble(ACCOUNT_EQUITY) * InpRiskPct / 100.0;
   double tickValue  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize   = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if (tickSize <= 0 || tickValue <= 0 || slPoints <= 0) return NormalizeLots(InpLots);
   double pointValue = tickValue * (_Point / tickSize);
   double lots       = riskMoney / (slPoints * pointValue);
   return NormalizeLots(lots);
}

int CountPositions(ENUM_POSITION_TYPE type)
{
   int cnt = 0;
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket == 0) continue;
      if (PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if ((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == type) cnt++;
   }
   return cnt;
}

void CloseAllByMagic(const string reason)
{
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket == 0) continue;
      if (PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if ((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if (trade.PositionClose(ticket))
         Print("ZCODE APEX: posicao ", ticket, " fechada (", reason, ")");
      else
         Print("ZCODE APEX: falha ao fechar ", ticket, " ret=", trade.ResultRetcode());
   }
   LogMsg("Fechou tudo: " + reason);
}

void AddExe(int dir, double price)
{
   int n = ArraySize(g_exeT);
   ArrayResize(g_exeT, n + 1);
   ArrayResize(g_exeP, n + 1);
   ArrayResize(g_exeDir, n + 1);
   g_exeT[n]   = iTime(_Symbol, _Period, 0);
   g_exeP[n]   = price;
   g_exeDir[n] = dir;
   if (n > 200)   // mantem a lista limitada
   {
      ArrayRemove(g_exeT, 0, 1);
      ArrayRemove(g_exeP, 0, 1);
      ArrayRemove(g_exeDir, 0, 1);
   }
}

// SL inicial: nivel do trailing do UT Bot (se o modo usa trailing);
// fallback: SL fixo em pontos. TP: RR x SL (opcional) ou pontos fixos.
bool DoBuy(bool manual)
{
      // dentro de DoBuy, no lugar das 2 primeiras linhas:
   if (CountPositions(POSITION_TYPE_SELL) > 0 && InpReverse)
   {
      CloseAllByMagic("reversao p/ compra");
      if (CountPositions(POSITION_TYPE_SELL) > 0) return false;  // nao fechou: aborta
   }
   if (CountPositions(POSITION_TYPE_BUY) > 0) return false;

   double lots = CalcLots();
   double ask  = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double minStop = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double sl = 0.0;
   if (InpTrailMode == TRAIL_UTBOT)
   {
      double tr = TrailLevelNow();
      if (tr > 0.0 && tr < ask) sl = tr;
   }
   if (sl == 0.0 && InpTrailMode == TRAIL_PCT)
   {
      double slPct = (g_curProfile == 1) ? InpStrongSLPct : InpScalpSLPct;
      if (slPct > 0.0) sl = ask - ask * slPct / 100.0;
   }
   if (sl == 0.0 && InpSLPoints > 0) sl = ask - InpSLPoints * _Point;
   if (sl > 0.0 && (ask - sl) < minStop) sl = ask - minStop;   // respeita o stops level
   if (sl > 0.0) sl = NormalizeDouble(sl, _Digits);
   double tp = 0.0;
   if (InpTrailMode == TRAIL_PCT)
   {
      double tpPct = (g_curProfile == 1) ? InpStrongTPPct : InpScalpTPPct;
      if (tpPct > 0.0) tp = ask + ask * tpPct / 100.0;
   }
   if (tp == 0.0 && InpUseRRTP && sl > 0.0) tp = NormalizeDouble(ask + InpRR * (ask - sl), _Digits);
   else if (tp == 0.0 && InpTPPoints > 0)   tp = NormalizeDouble(ask + InpTPPoints * _Point, _Digits);
   if (tp > 0.0 && (tp - ask) < minStop) tp = ask + minStop;
   if (tp > 0.0) tp = NormalizeDouble(tp, _Digits);

   if (trade.Buy(lots, _Symbol, 0.0, sl, tp, manual ? "ZCODE manual BUY" : "ZCODE APEX BUY"))
   {
      Print("ZCODE APEX: COMPRA aberta [", ProfileName(), "] lote=", DoubleToString(lots, 2),
            " SL=", DoubleToString(sl, _Digits), " TP=", DoubleToString(tp, _Digits),
            " ret=", trade.ResultRetcode());
      AddExe(1, ask);
      g_pEntry = ask;  g_pExtreme = ask;  g_tsArmed = false;  g_pTrail = 0.0;
      LogMsg(StringFormat("ENTRADA BUY %s %.2f lote | SL %s | TP %s", ProfileName(), lots,
              DoubleToString(sl, _Digits), DoubleToString(tp, _Digits)));
      return true;
   }
   Print("ZCODE APEX: falha na COMPRA ret=", trade.ResultRetcode(), " ",
         trade.ResultRetcodeDescription());
   return false;
}

bool DoSell(bool manual)
{
      // dentro de DoSell, no lugar das 2 primeiras linhas:
   if (CountPositions(POSITION_TYPE_BUY) > 0 && InpReverse)
   {
      CloseAllByMagic("reversao p/ venda");
      if (CountPositions(POSITION_TYPE_BUY) > 0) return false;   // nao fechou: aborta
   }
   if (CountPositions(POSITION_TYPE_SELL) > 0) return false;
   
//   if (CountPositions(POSITION_TYPE_BUY) > 0 && InpReverse)
//      CloseAllByMagic("reversao p/ venda");
//   if (CountPositions(POSITION_TYPE_SELL) > 0) return false;

   double lots = CalcLots();
   double bid  = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double minStop = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double sl = 0.0;
   if (InpTrailMode == TRAIL_UTBOT)
   {
      double tr = TrailLevelNow();
      if (tr > bid) sl = tr;
   }
   if (sl == 0.0 && InpTrailMode == TRAIL_PCT)
   {
      double slPct = (g_curProfile == 1) ? InpStrongSLPct : InpScalpSLPct;
      if (slPct > 0.0) sl = bid + bid * slPct / 100.0;
   }
   if (sl == 0.0 && InpSLPoints > 0) sl = bid + InpSLPoints * _Point;
   if (sl > 0.0 && (sl - bid) < minStop) sl = bid + minStop;
   if (sl > 0.0) sl = NormalizeDouble(sl, _Digits);
   double tp = 0.0;
   if (InpTrailMode == TRAIL_PCT)
   {
      double tpPct = (g_curProfile == 1) ? InpStrongTPPct : InpScalpTPPct;
      if (tpPct > 0.0) tp = bid - bid * tpPct / 100.0;
   }
   if (tp == 0.0 && InpUseRRTP && sl > 0.0) tp = NormalizeDouble(bid - InpRR * (sl - bid), _Digits);
   else if (tp == 0.0 && InpTPPoints > 0)   tp = NormalizeDouble(bid - InpTPPoints * _Point, _Digits);
   if (tp > 0.0 && (bid - tp) < minStop) tp = bid - minStop;
   if (tp > 0.0) tp = NormalizeDouble(tp, _Digits);

   if (trade.Sell(lots, _Symbol, 0.0, sl, tp, manual ? "ZCODE manual SELL" : "ZCODE APEX SELL"))
   {
      Print("ZCODE APEX: VENDA aberta [", ProfileName(), "] lote=", DoubleToString(lots, 2),
            " SL=", DoubleToString(sl, _Digits), " TP=", DoubleToString(tp, _Digits),
            " ret=", trade.ResultRetcode());
      AddExe(-1, bid);
      g_pEntry = bid;  g_pExtreme = bid;  g_tsArmed = false;  g_pTrail = 0.0;
      LogMsg(StringFormat("ENTRADA SELL %s %.2f lote | SL %s | TP %s", ProfileName(), lots,
              DoubleToString(sl, _Digits), DoubleToString(tp, _Digits)));
      return true;
   }
   Print("ZCODE APEX: falha na VENDA ret=", trade.ResultRetcode(), " ",
         trade.ResultRetcodeDescription());
   return false;
}

void SignalAlert(const string msg)
{
   if (!InpAlerts) return;
   datetime bt = iTime(_Symbol, _Period, 0);
   if (bt == g_lastAlert) return;
   g_lastAlert = bt;
   Alert("ZCODE APEX: ", msg, " | ", _Symbol, " ", StringSubstr(EnumToString(_Period), 7));
}

//====================== TRAILING STOP REAL =========================
// Roda a CADA TICK. Correcao do bug reportado: o SL da posicao
// segue o trailing stop do UT Bot. So aperta, nunca afrouxa.
// TRAIL_UTBOT : SL = nivel do trailing do perfil ativo
// TRAIL_POINTS: trailing classico a distancia fixa em pontos
void ManageTrailing()
{
   if (InpTrailMode == TRAIL_OFF || g_n < 1) return;

   double trailLevel = TrailLevelNow();
   double minDist    = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double stepPts    = InpTrailStep * _Point;

   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket == 0) continue;
      if (PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if ((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      double curSL = PositionGetDouble(POSITION_SL);
      double curTP = PositionGetDouble(POSITION_TP);
      double newSL = 0.0;

      if (type == POSITION_TYPE_BUY)
      {
         double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         if (InpTrailMode == TRAIL_UTBOT)
         {
            if (trailLevel <= 0.0 || trailLevel >= bid - minDist) continue;
            newSL = NormalizeDouble(trailLevel, _Digits);
         }
         else if (InpTrailMode == TRAIL_PCT)
         {
            // SUPER: trailing em % (estilo Build-a-bot) - so aperta, nunca afrouxa
            if (g_pEntry <= 0.0)
            {
               g_pEntry   = PositionGetDouble(POSITION_PRICE_OPEN);
               g_pExtreme = MathMax(g_pEntry, bid);
            }
            double actPct = (g_curProfile == 1) ? InpStrongTSactPct : InpScalpTSactPct;
            double dstPct = (g_curProfile == 1) ? InpStrongTSDstPct : InpScalpTSDstPct;
            if (bid > g_pExtreme) g_pExtreme = bid;
            if (!g_tsArmed && g_pEntry > 0.0 &&
                (g_pExtreme - g_pEntry) / g_pEntry * 100.0 >= actPct)
               g_tsArmed = true;                          // lucro atingiu a ativacao
            if (!g_tsArmed || dstPct <= 0.0) continue;    // SL inicial segue no lugar
            double lvl = g_pExtreme - g_pExtreme * dstPct / 100.0;
            if (lvl > g_pTrail) g_pTrail = lvl;
            if (g_pTrail >= bid - minDist) continue;
            newSL = NormalizeDouble(g_pTrail, _Digits);
         }
         else
         {
            newSL = NormalizeDouble(bid - InpTrailPoints * _Point, _Digits);
            if (newSL >= bid - minDist) continue;
         }
         if (newSL <= 0.0) continue;
         if (curSL > 0.0 && newSL < curSL + stepPts) continue;   // so move pra cima
         if (!trade.PositionModify(ticket, newSL, curTP))
            Print("ZCODE APEX: trailing BUY falhou ret=", trade.ResultRetcode());
      }
      else if (type == POSITION_TYPE_SELL)
      {
         double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         if (InpTrailMode == TRAIL_UTBOT)
         {
            if (trailLevel <= ask + minDist) continue;
            newSL = NormalizeDouble(trailLevel, _Digits);
         }
         else if (InpTrailMode == TRAIL_PCT)
         {
            // SUPER: trailing em % - so aperta, nunca afrouxa
            if (g_pEntry <= 0.0)
            {
               g_pEntry   = PositionGetDouble(POSITION_PRICE_OPEN);
               g_pExtreme = MathMin(g_pEntry, ask);
            }
            double actPct = (g_curProfile == 1) ? InpStrongTSactPct : InpScalpTSactPct;
            double dstPct = (g_curProfile == 1) ? InpStrongTSDstPct : InpScalpTSDstPct;
            if (ask < g_pExtreme) g_pExtreme = ask;
            if (!g_tsArmed && g_pEntry > 0.0 &&
                (g_pEntry - g_pExtreme) / g_pEntry * 100.0 >= actPct)
               g_tsArmed = true;
            if (!g_tsArmed || dstPct <= 0.0) continue;
            double lvl = g_pExtreme + g_pExtreme * dstPct / 100.0;
            if (g_pTrail <= 0.0 || lvl < g_pTrail) g_pTrail = lvl;
            if (g_pTrail <= ask + minDist) continue;
            newSL = NormalizeDouble(g_pTrail, _Digits);
         }
         else
         {
            newSL = NormalizeDouble(ask + InpTrailPoints * _Point, _Digits);
            if (newSL <= ask + minDist) continue;
         }
         if (curSL > 0.0 && newSL > curSL - stepPts) continue;   // so move pra baixo
         if (!trade.PositionModify(ticket, newSL, curTP))
            Print("ZCODE APEX: trailing SELL falhou ret=", trade.ResultRetcode());
      }
   }
}

//====================== COFRE DIARIO ===============================
double RealizedToday(const datetime dayStart, int &trades, int &wins, int &losses)
{
   trades = 0; wins = 0; losses = 0;
   double prof = 0.0;
   if (!HistorySelect(dayStart, TimeCurrent() + 60)) return 0.0;
   int dts = HistoryDealsTotal();
   for (int i = 0; i < dts; i++)
   {
      ulong tk = HistoryDealGetTicket(i);
      if (tk == 0) continue;
      if (HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
      if ((ulong)HistoryDealGetInteger(tk, DEAL_MAGIC) != InpMagic) continue;
      ENUM_DEAL_ENTRY de = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(tk, DEAL_ENTRY);
      if (de == DEAL_ENTRY_OUT || de == DEAL_ENTRY_OUT_BY)
      {
         double p = HistoryDealGetDouble(tk, DEAL_PROFIT) +
                    HistoryDealGetDouble(tk, DEAL_SWAP) +
                    HistoryDealGetDouble(tk, DEAL_COMMISSION);
         prof += p;
         trades++;
         if (p >= 0) wins++; else losses++;
      }
   }
   return prof;
}

void CheckDailyGuard()
{
   datetime dayStart = iTime(_Symbol, PERIOD_D1, 0);
   if (g_guardDay != dayStart)
   {
      g_guardDay   = dayStart;
      g_dayStopped = false;
   }
   if (!InpUseDailyGuard || g_dayStopped) return;

   double limit = InpGuardByPct
                  ? AccountInfoDouble(ACCOUNT_EQUITY) * InpMaxDailyLoss / 100.0
                  : InpMaxDailyLoss;
   if (limit <= 0.0) return;
   int tr, w, l;
   double pl = RealizedToday(dayStart, tr, w, l);
   if (pl <= -limit)
   {
      g_dayStopped = true;
      CloseAllByMagic("cofre diario atingido");
      LogMsg("COFRE DIARIO ATIVADO - robo para ate amanha");
      Alert("ZCODE APEX: limite de perda diaria atingido (",
            DoubleToString(pl, 2), "). Robo pausado ate o proximo dia.");
   }
}

//====================== DECISAO DE TRADE ===========================
// Avalia a ultima vela FECHADA (indice g_n-1). Seta apareceu -> entra.
// Com InpConfirmBars > 0, a seta espera ate N velas pela confirmacao
// dos filtros (sincronia). Pausa/cofre bloqueiam apenas ENTRADAS.
void TradeSignals()
{
   if (g_n < 2) return;
   if (!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED)) return;
   int idx = g_n - 1;

   bool fltB = false, fltS = false, timeOk = false;
   FilterStates(idx, fltB, fltS, timeOk);

   // setas do perfil ativo (SUPER usa o UT_HMA_ORB: Key 3 / ATR 1)
   bool useB = (InpStrategy == STRAT_HMAORB || InpStrategy == STRAT_SUPER);
   bool mB = useB ? g_buyB[idx]  : g_buy[idx];
   bool mS = useB ? g_sellB[idx] : g_sell[idx];

   // mecanismo de confirmacao sincronizada
   if (mB)      { g_pendDir = 1;  g_pendBars = 0; }
   else if (mS) { g_pendDir = -1; g_pendBars = 0; }
   else if (g_pendDir != 0) g_pendBars++;

   bool sigBuy = false, sigSell = false;
   if (g_pendDir == 1)
   {
      if (fltB && timeOk)                     { sigBuy = true;  g_pendDir = 0; }
      else if (g_pendBars >= InpConfirmBars)    g_pendDir = 0;
   }
   else if (g_pendDir == -1)
   {
      if (fltS && timeOk)                     { sigSell = true; g_pendDir = 0; }
      else if (g_pendBars >= InpConfirmBars)    g_pendDir = 0;
   }

   bool entriesAllowed = !g_paused && !g_dayStopped && !g_firstRun;

   if (sigBuy && entriesAllowed)
   {
      ClassifyStrength(idx);
      if (DoBuy(false))
         SignalAlert("ENTRADA BUY " + ProfileName() + " (" + StrategyName() + ")");
   }
   else if (sigSell && entriesAllowed)
   {
      ClassifyStrength(idx);
      if (DoSell(false))
         SignalAlert("ENTRADA SELL " + ProfileName() + " (" + StrategyName() + ")");
   }
   else if (g_exl[idx] && CountPositions(POSITION_TYPE_BUY) > 0)
   {
      CloseAllByMagic("sinal Exit Long (LinReg)");
      SignalAlert("SAIDA: Exit Long (LinReg)");
   }
   else if (g_exs[idx] && CountPositions(POSITION_TYPE_SELL) > 0)
   {
      CloseAllByMagic("sinal Exit Short (LinReg)");
      SignalAlert("SAIDA: Exit Short (LinReg)");
   }
   else if (InpExitOnHmaArrow && g_sellB[idx] && CountPositions(POSITION_TYPE_BUY) > 0)
   {
      CloseAllByMagic("seta contraria do Perfil B");
      SignalAlert("SAIDA: seta contraria Perfil B");
   }
   else if (InpExitOnHmaArrow && g_buyB[idx] && CountPositions(POSITION_TYPE_SELL) > 0)
   {
      CloseAllByMagic("seta contraria do Perfil B");
      SignalAlert("SAIDA: seta contraria Perfil B");
   }
}

//====================== NOMES ======================================
string StrategyName()
{
   if (InpStrategy == STRAT_SUPER)  return "SUPER (UT ORB + MAPO 80)";
   if (InpStrategy == STRAT_HMAORB) return "PERFIL B (HMA ORB)";
   return "SIMPLES (UT Bot entra + confirmacoes)";
}

string TrailModeName()
{
   if (InpTrailMode == TRAIL_PCT)    return "PERCENTUAL %";
   if (InpTrailMode == TRAIL_UTBOT)  return "UT BOT";
   if (InpTrailMode == TRAIL_POINTS) return "PONTOS";
   return "OFF";
}

//====================== VISUAIS DO GRAFICO =========================
void TrendSeg(const string name, datetime t0, double p0, datetime t1, double p1,
              color clr, int width)
{
   if (ObjectFind(0, name) >= 0) return;
   ObjectCreate(0, name, OBJ_TREND, 0, t0, p0, t1, p1);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_SOLID);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
}

void ArrowAt(const string name, datetime t, double price, int code, color clr,
             bool belowBar, int width)
{
   if (ObjectFind(0, name) >= 0) return;
   ObjectCreate(0, name, OBJ_ARROW, 0, t, price);
   ObjectSetInteger(0, name, OBJPROP_ARROWCODE, code);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, belowBar ? ANCHOR_TOP : ANCHOR_BOTTOM);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
}

// Redesenha a janela visual: trailing stop, Hull MA, LinReg, ORB e setas
void ReplotWindow()
{
   ObjectsDeleteAll(0, PFX + "LN_", 0, -1);
   ObjectsDeleteAll(0, PFX + "ARW_", 0, -1);
   if (g_n < 2) { ChartRedraw(); return; }

   bool useB   = (InpStrategy == STRAT_HMAORB);
   int  maxBars = MathMax(InpLineWindow, InpPlotArrows ? 100 : 0);
   if (maxBars <= 0) { ChartRedraw(); return; }
   int from = MathMax(1, g_n - maxBars);

   for (int i = from; i < g_n; i++)
   {
      if (InpLineWindow > 0)
      {
         // linha do trailing stop do perfil ativo (verde acima / vermelho abaixo)
         double st0 = useB ? g_stopB[i - 1] : g_stopA[i - 1];
         double st1 = useB ? g_stopB[i]     : g_stopA[i];
         TrendSeg(PFX + "LN_TRA_" + IntegerToString(i),
                  g_t[i - 1], st0, g_t[i], st1,
                  (g_src[i] > st1) ? clrLime : clrTomato, 2);
         // Hull MA
         if (g_hma[i] > 0.0 && g_hma[i - 1] > 0.0)
            TrendSeg(PFX + "LN_HMA_" + IntegerToString(i),
                     g_t[i - 1], g_hma[i - 1], g_t[i], g_hma[i],
                     g_hmaUp[i] ? clrDeepSkyBlue : clrHotPink, 1);
         // LinReg
         if (g_lr[i] > 0.0 && g_lr[i - 1] > 0.0)
            TrendSeg(PFX + "LN_LR_" + IntegerToString(i),
                     g_t[i - 1], g_lr[i - 1], g_t[i], g_lr[i], clrGoldenrod, 1);
         // ORB (efeito degrau: desenha quando o nivel permanece igual)
         if (g_orbH[i] != EMPTY_VALUE && g_orbH[i - 1] != EMPTY_VALUE && g_orbH[i - 1] == g_orbH[i])
            TrendSeg(PFX + "LN_ORH_" + IntegerToString(i),
                     g_t[i], g_orbH[i], g_t[i] + PeriodSeconds(_Period), g_orbH[i], clrSlateBlue, 1);
         if (g_orbL[i] != EMPTY_VALUE && g_orbL[i - 1] != EMPTY_VALUE && g_orbL[i - 1] == g_orbL[i])
            TrendSeg(PFX + "LN_ORL_" + IntegerToString(i),
                     g_t[i], g_orbL[i], g_t[i] + PeriodSeconds(_Period), g_orbL[i], clrSaddleBrown, 1);
      }
      if (InpPlotArrows)
      {
         double off = 0.4 * g_atrA[i];
         if (g_buy[i])
            ArrowAt(PFX + "ARW_BUY_" + IntegerToString(i), g_t[i], g_src[i] - off, 233, clrLime, true, 1);
         if (g_sell[i])
            ArrowAt(PFX + "ARW_SELL_" + IntegerToString(i), g_t[i], g_src[i] + off, 234, clrRed, false, 1);
         if (g_buyB[i])
            ArrowAt(PFX + "ARW_BBUY_" + IntegerToString(i), g_t[i], g_src[i] - 1.4 * off, 217, clrDodgerBlue, true, 1);
         if (g_sellB[i])
            ArrowAt(PFX + "ARW_BSELL_" + IntegerToString(i), g_t[i], g_src[i] + 1.4 * off, 218, clrHotPink, false, 1);
         if (g_exl[i])
            ArrowAt(PFX + "ARW_EXL_" + IntegerToString(i), g_t[i], g_src[i] + 0.8 * off, 242, clrYellow, false, 1);
         if (g_exs[i])
            ArrowAt(PFX + "ARW_EXS_" + IntegerToString(i), g_t[i], g_src[i] - 0.8 * off, 241, clrMagenta, true, 1);
      }
   }

   // setas de execucao real (entradas do robo, em negrito)
   if (InpPlotArrows && g_n > 0)
   {
      double offNow = 1.2 * MathMax(g_atrA[g_n - 1], _Point);
      for (int e = 0; e < ArraySize(g_exeT); e++)
      {
         if (g_exeDir[e] == 1)
            ArrowAt(PFX + "ARW_EXEB_" + IntegerToString(e), g_exeT[e], g_exeP[e] - offNow, 233, clrAqua, true, 3);
         else if (g_exeDir[e] == -1)
            ArrowAt(PFX + "ARW_EXES_" + IntegerToString(e), g_exeT[e], g_exeP[e] + offNow, 234, clrGold, false, 3);
      }
   }
   ChartRedraw();
}

// Niveis de saida da LinReg (linhas horizontais)
void UpdateLevels()
{
   if (!InpShowLevels || g_n < 1) return;
   double lru = g_lr[g_n - 1] * (1.0 + InpExitPct / 100.0);
   double lrl = g_lr[g_n - 1] * (1.0 - InpExitPct / 100.0);
   string up = PFX + "LRUP", lo = PFX + "LRLRN";
   if (ObjectFind(0, up) < 0)
   {
      ObjectCreate(0, up, OBJ_HLINE, 0, 0, lru);
      ObjectSetInteger(0, up, OBJPROP_COLOR, clrAqua);
      ObjectSetInteger(0, up, OBJPROP_STYLE, STYLE_DOT);
      ObjectSetInteger(0, up, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, up, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, up, OBJPROP_HIDDEN, true);
      ObjectCreate(0, lo, OBJ_HLINE, 0, 0, lrl);
      ObjectSetInteger(0, lo, OBJPROP_COLOR, clrYellow);
      ObjectSetInteger(0, lo, OBJPROP_STYLE, STYLE_DOT);
      ObjectSetInteger(0, lo, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, lo, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, lo, OBJPROP_HIDDEN, true);
   }
   ObjectSetDouble(0, up, OBJPROP_PRICE, lru);
   ObjectSetDouble(0, lo, OBJPROP_PRICE, lrl);
}

//====================== PAINEL =====================================
void CreatePanel()
{
   int X = InpPanelX, Y = InpPanelY + (g_tapeOn ? g_tapeH + 6 : 0);

   CreateRect("BG", X, Y, PANEL_W, PANEL_H, C'14,17,26');
   ObjectSetInteger(0, PFX + "BG", OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, PFX + "BG", OBJPROP_COLOR, C'60,120,190');
   ObjectSetInteger(0, PFX + "BG", OBJPROP_WIDTH, 1);

   int y = Y + 8;
   CreateLabel("TITLE", X + 10, y, "ZCODE SUPER ROBOT v4.0", clrGold, 11, "Arial Bold"); y += 18;
   CreateLabel("MODE",  X + 10, y, "...", clrLime, 8, "Arial Bold"); y += 15;
   CreateLabel("SYM",   X + 10, y, "...", clrSilver, 8, "Consolas"); y += 14;
   CreateLabel("TIME",  X + 10, y, "...", clrSilver, 8, "Consolas"); y += 17;

   CreateLabel("H1", X + 10, y, "--- UT BOT PERFIL A (Pine) ---", clrDeepSkyBlue, 9, "Arial Bold"); y += 15;
   CreateLabel("UTSTATE", X + 10, y, "...", clrWhite, 8, "Consolas"); y += 14;
   CreateLabel("UTDATA",  X + 10, y, "...", clrSilver, 8, "Consolas"); y += 17;

   CreateLabel("H2", X + 10, y, "--- PERFIL B | HMA | ORB ---", clrOrchid, 9, "Arial Bold"); y += 15;
   CreateLabel("PBSTATE", X + 10, y, "...", clrWhite, 8, "Consolas"); y += 14;
   CreateLabel("PBDATA",  X + 10, y, "...", clrSilver, 8, "Consolas"); y += 17;

   CreateLabel("H3", X + 10, y, "--- FILTROS (ultima vela) ---", clrTeal, 9, "Arial Bold"); y += 15;
   CreateLabel("FL1", X + 10, y, "...", clrWhite, 8, "Consolas"); y += 14;
   CreateLabel("FL2", X + 10, y, "...", clrWhite, 8, "Consolas"); y += 17;

   CreateLabel("H3B", X + 10, y, "--- SUPER | MAPO: FORCA DO MOVIMENTO ---", clrGold, 9, "Arial Bold"); y += 15;
   CreateLabel("MAPO1", X + 10, y, "...", clrWhite, 8, "Consolas"); y += 14;
   CreateLabel("MAPO2", X + 10, y, "...", clrSilver, 8, "Consolas"); y += 17;

   CreateLabel("H4", X + 10, y, "--- MOMENTUM (MAC) ---", clrMediumSpringGreen, 9, "Arial Bold"); y += 14;
   g_histAy = y;
   CreateRect("HA_BG", X + 10, y, g_histW, g_histH, C'20,26,38');
   HistCreate("HA", X + 10, y, g_histW, g_histH);
   y += g_histH;
   CreateLabel("HACAP", X + 10, y, "...", clrSilver, 8, "Consolas"); y += 17;

   CreateLabel("H5", X + 10, y, "--- FORCA RSI ---", clrViolet, 9, "Arial Bold"); y += 14;
   g_histBy = y;
   CreateRect("HB_BG", X + 10, y, g_histW, g_histH, C'20,26,38');
   HistCreate("HB", X + 10, y, g_histW, g_histH);
   y += g_histH;
   CreateLabel("HBCAP", X + 10, y, "...", clrSilver, 8, "Consolas"); y += 17;

   CreateLabel("H6", X + 10, y, "--- SAIDA LINREG ---", clrKhaki, 9, "Arial Bold"); y += 15;
   CreateLabel("LR1", X + 10, y, "...", clrSilver, 8, "Consolas"); y += 14;
   CreateLabel("LR2", X + 10, y, "...", clrSilver, 8, "Consolas"); y += 17;

   CreateLabel("H7", X + 10, y, "--- POSICAO / TRAILING ---", clrOrange, 9, "Arial Bold"); y += 15;
   CreateLabel("POS",    X + 10, y, "...", clrWhite, 8, "Consolas"); y += 14;
   CreateLabel("POS2",   X + 10, y, "...", clrSilver, 8, "Consolas"); y += 14;
   CreateLabel("PNL",    X + 10, y, "...", clrWhite, 9, "Arial Bold"); y += 14;
   CreateLabel("TRAILSL", X + 10, y, "...", clrSilver, 8, "Consolas"); y += 17;

   CreateLabel("H8", X + 10, y, "--- ESTATISTICAS (hoje) ---", clrViolet, 9, "Arial Bold"); y += 15;
   CreateLabel("SIG",  X + 10, y, "...", clrSilver, 8, "Consolas"); y += 14;
   CreateLabel("STAT", X + 10, y, "...", clrSilver, 8, "Consolas"); y += 14;
   CreateLabel("PROF", X + 10, y, "...", clrSilver, 8, "Consolas"); y += 17;

   CreateButton("BTN_BUY",  X + 10,  y, 145, 24, "BUY",  C'0,150,80',  clrWhite);
   CreateButton("BTN_SELL", X + 165, y, 145, 24, "SELL", C'190,40,40', clrWhite);
   y += 28;
   CreateButton("BTN_CLOSE", X + 10,  y, 145, 24, "FECHAR TUDO", C'190,120,20', clrWhite);
   CreateButton("BTN_PAUSE", X + 165, y, 145, 24, "PAUSAR AUTO", C'60,70,90',  clrWhite);

   CreateButton("BTN_MIN", X + PANEL_W - 26, Y + 6, 18, 16, "-", C'60,70,90', clrWhite);

   ChartRedraw();
}

// Barras de um histograma (um OBJ_RECTANGLE_LABEL por barra)
void HistCreate(const string tag, int x, int y, int w, int h)
{
   int nb  = g_histN;
   int bw  = w / nb;
   int cy  = y + h / 2;
   CreateRect(tag + "_CL", x, cy, w, 2, C'70,90,120');
   for (int b = 0; b < nb; b++)
      CreateRect(tag + "_B" + IntegerToString(b), x + b * bw + 1, cy, bw - 2, 1, clrDimGray);
}

// Atualiza as barras: valor >= 0 cresce pra CIMA, < 0 pra BAIXO
void HistUpdate(const string tag, const double &vals[], int nb, int yTop, int h,
                double vmax, color cUp, color cDn)
{
   int cy = yTop + h / 2;
   int bw = g_histW / nb;
   for (int b = 0; b < nb; b++)
   {
      string nm = PFX + tag + "_B" + IntegerToString(b);
      double v = vals[b];
      if (v > vmax)  v = vmax;
      if (v < -vmax) v = -vmax;
      int hh = (int)MathRound(MathAbs(v) / vmax * (h / 2.0 - 2.0));
      if (hh < 1) hh = 1;
      int yy = (v >= 0.0) ? (cy - hh) : cy;
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, yy);
      ObjectSetInteger(0, nm, OBJPROP_YSIZE, hh);
      ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, (v >= 0.0) ? cUp : cDn);
   }
}

// Os DOIS histogramas (agora indicadores DIFERENTES, nunca iguais):
//  HA = MOMENTUM MAC: (FMA - CMA) / ATR  -> direcao e forca da tendencia MAC
//  HB = FORCA RSI:    (RSI - 50) / 50    -> forca compradora/vendedora
void UpdateHistagrams()
{
   int nb = g_histN;
   if (g_n < nb + 1) return;
   double va[], vb[];
   ArrayResize(va, nb);
   ArrayResize(vb, nb);
   for (int b = 0; b < nb; b++)
   {
      int idx = g_n - nb + b;
      double atr = MathMax(g_atrA[idx], _Point);
      va[b] = (g_fma[idx] - g_ma[idx]) / atr;
      vb[b] = (g_rsi[idx] - 50.0) / 50.0;
   }
   HistUpdate("HA", va, nb, g_histAy, g_histH, 1.5, C'0,190,90', C'220,60,60');
   HistUpdate("HB", vb, nb, g_histBy, g_histH, 1.0, clrLime, clrOrangeRed);
}

void SetMinimized(bool m)
{
   g_min = m;
   ObjectSetInteger(0, PFX + "BG", OBJPROP_YSIZE, m ? 34 : PANEL_H);
   for (int i = 0; i < ArraySize(g_objs); i++)
   {
      string nm = g_objs[i];
      bool keep = (nm == PFX + "BG" || nm == PFX + "TITLE" || nm == PFX + "BTN_MIN");
      ObjectSetInteger(0, nm, OBJPROP_TIMEFRAMES, (!m || keep) ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
   }
   ObjectSetString(0, PFX + "BTN_MIN", OBJPROP_TEXT, m ? "+" : "-");
   ChartRedraw();
}

void UpdatePanel()
{
   if (g_n < 2) return;
   int idx = g_n - 1;

   // status geral
   string st; color sc;
   if (g_dayStopped)      { st = "COFRE DIARIO ATINGIDO - AGUARDE"; sc = clrTomato; }
   else if (g_paused)     { st = "AUTO PAUSADO (so manual)";        sc = clrOrange; }
   else                   { st = "AUTO ATIVO + MANUAL";             sc = clrLime; }
   if (!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
   { st += " | SEM PERMISSAO"; sc = clrTomato; }
   SetText("MODE", st + "  |  " + StrategyName(), sc);

   SetText("SYM", StringFormat("%s  %s  Spread: %d pts", _Symbol,
            StringSubstr(EnumToString(_Period), 7),
            (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD)), clrSilver);

   bool inBlkNow = InpUseSession && InBlockedSession(TimeCurrent());
   SetText("TIME", StringFormat("Servidor: %s | Sessao bloq: %s | Cooldown: %s",
            TimeToString(TimeCurrent(), TIME_MINUTES),
            inBlkNow ? "SIM" : "NAO",
            InpUseCooldown ? IntegerToString(InpCooldownMin) + "m" : "OFF"), clrSilver);

   // UT Bot Perfil A
   int dirA = (g_src[idx] > g_stopA[idx]) ? 1 : -1;
   string uts = (g_posA[idx] == 1) ? "LONG" : (g_posA[idx] == -1) ? "SHORT" : "NEUTRO";
   color  utc = (g_posA[idx] == 1) ? clrLime : (g_posA[idx] == -1) ? clrTomato : clrDodgerBlue;
   SetText("UTSTATE", StringFormat("Estado: %s | Trail: %s", uts,
            DoubleToString(g_stopA[idx], _Digits)), utc);
   SetText("UTDATA", StringFormat("Key %.1f | ATR(%d): %s | nLoss: %s",
            InpKeyValue, InpATRPeriod,
            DoubleToString(g_atrA[idx], _Digits),
            DoubleToString(InpKeyValue * g_atrA[idx], _Digits)), clrSilver);

   // Perfil B / HMA / ORB
   string pbs = (g_posB[idx] == 1) ? "LONG" : (g_posB[idx] == -1) ? "SHORT" : "NEUTRO";
   color  pbc = (g_posB[idx] == 1) ? clrLime : (g_posB[idx] == -1) ? clrTomato : clrSilver;
   SetText("PBSTATE", StringFormat("Perfil B: %s | HMA(%d): %s", pbs, InpHmaPeriod,
            g_hmaUp[idx] ? "SUBINDO" : "DESCENDO"), pbc);
   string orbH = (g_orbH[idx] == EMPTY_VALUE) ? "--" : DoubleToString(g_orbH[idx], _Digits);
   string orbL = (g_orbL[idx] == EMPTY_VALUE) ? "--" : DoubleToString(g_orbL[idx], _Digits);
   SetText("PBDATA", StringFormat("HMA: %s | ORB H: %s L: %s%s",
            DoubleToString(g_hma[idx], _Digits), orbH, orbL,
            InpUseOrbFilter ? " [filtro]" : ""), clrSilver);

   // filtros (voto para a direcao atual do Perfil A)
   bool macPass = !InpUseMAC || (dirA == 1 ? g_macUp[idx] : !g_macUp[idx]);
   bool hmaPass = !InpUseHmaFilter || (dirA == 1 ? g_hmaUp[idx] : !g_hmaUp[idx]);
   bool orbPass = !InpUseOrbFilter ||
                  (g_orbH[idx] == EMPTY_VALUE) ||
                  (dirA == 1 ? (g_src[idx] > g_orbH[idx]) : (g_src[idx] < g_orbL[idx]));
   SetText("FL1", StringFormat("MAC: %s [%s] | HMA: %s [%s]",
            g_macUp[idx] ? "ALTA" : "BAIXA", macPass ? "OK" : "NAO",
            g_hmaUp[idx] ? "SUBINDO" : "DESCENDO", hmaPass ? "OK" : "NAO"),
           (macPass && hmaPass) ? clrLime : clrOrange);
   SetText("FL2", StringFormat("ORB: [%s] | TEMPO: [%s] | Pend: %s",
            orbPass ? "OK" : "NAO",
            g_disable[idx] ? "BLOQ" : "OK",
            g_pendDir == 1 ? "BUY" : g_pendDir == -1 ? "SELL" : "-"),
           (orbPass && !g_disable[idx]) ? clrLime : clrOrange);

   // SUPER | MAPO: linha de forca + pinos (colunas)
   string mapoS; color mapoC;
   if (!g_mapoValid[idx])                    { mapoS = "AQUECENDO (historico)"; mapoC = clrDimGray; }
   else if (g_mapoLen[idx] >= InpMapoStrong) { mapoS = StringFormat("%.1f FORTE - gestao folgada", g_mapoLen[idx]); mapoC = clrLime; }
   else if (g_mapoLen[idx] >= 50.0)          { mapoS = StringFormat("%.1f MEDIA - scalpe", g_mapoLen[idx]); mapoC = clrGoldenrod; }
   else                                      { mapoS = StringFormat("%.1f FRACA - scalpe curto", g_mapoLen[idx]); mapoC = clrSilver; }
   SetText("MAPO1", "Linha: " + mapoS, mapoC);
   string pinsS = !g_mapoValid[idx] ? "--" : (g_mapoPer[idx] > 50.0 ? "VERDES (alta)" : "VERMELHOS (baixa)");
   color  pinsC = !g_mapoValid[idx] ? clrDimGray : (g_mapoPer[idx] > 50.0 ? clrLime : clrTomato);
   SetText("MAPO2", StringFormat("Pinos: %s | per: %s", pinsS,
            !g_mapoValid[idx] ? "--" : DoubleToString(g_mapoPer[idx], 1) + "%"), pinsC);

   // legendas dos histogramas
   double atrNow = MathMax(g_atrA[idx], _Point);
   double mom = (g_fma[idx] - g_ma[idx]) / atrNow;
   SetText("HACAP", StringFormat("FMA: %s | CMA: %s | MOM: %+.2f",
            DoubleToString(g_fma[idx], _Digits), DoubleToString(g_ma[idx], _Digits), mom), clrSilver);
   string zone;
   color  zc = clrSilver;
   if (g_rsi[idx] >= 70.0)      { zone = "SOBRECOMPRA";  zc = clrOrange; }
   else if (g_rsi[idx] <= 30.0) { zone = "SOBREVENDA";   zc = clrGold; }
   else if (g_rsi[idx] > 50.0)  { zone = "FORCA COMPRADORA"; zc = clrLime; }
   else                         { zone = "FORCA VENDEDORA"; zc = clrTomato; }
   SetText("HBCAP", StringFormat("RSI(%d): %.1f | %s", InpRsiPeriod, g_rsi[idx], zone), zc);

   // saidas LinReg
   double lru = g_lr[idx] * (1.0 + InpExitPct / 100.0);
   double lrl = g_lr[idx] * (1.0 - InpExitPct / 100.0);
   SetText("LR1", "LinReg(" + IntegerToString(InpLRPeriod) + "): " +
            DoubleToString(g_lr[idx], _Digits), clrSilver);
   SetText("LR2", StringFormat("ExitShort: %s | ExitLong: %s",
            DoubleToString(lru, _Digits), DoubleToString(lrl, _Digits)), clrSilver);

   // posicao + trailing
   double volBuy = 0, volSell = 0, profit = 0, sumPxV = 0, volTot = 0;
   double slPos = 0.0, tpPos = 0.0;
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if (tk == 0) continue;
      if (PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if ((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      double v = PositionGetDouble(POSITION_VOLUME);
      double p = PositionGetDouble(POSITION_PRICE_OPEN);
      profit += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      slPos = PositionGetDouble(POSITION_SL);
      tpPos = PositionGetDouble(POSITION_TP);
      ENUM_POSITION_TYPE ty = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      if (ty == POSITION_TYPE_BUY) volBuy += v; else volSell += v;
      sumPxV += p * v;
      volTot += v;
   }
   if (volTot > 0)
   {
      string dir = (volBuy > volSell) ? "COMPRADO" : (volSell > volBuy) ? "VENDIDO" : "MISTO";
      SetText("POS", StringFormat("Direcao: %s | Lotes: %.2f", dir, volTot), clrWhite);
      SetText("POS2", "Entrada: " + DoubleToString(sumPxV / volTot, _Digits) +
              " | Atual: " + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_BID), _Digits), clrSilver);
      SetText("PNL", StringFormat("P/L aberto: %+.2f %s", profit,
              AccountInfoString(ACCOUNT_CURRENCY)), profit >= 0 ? clrLime : clrTomato);
   }
   else
   {
      SetText("POS", "Direcao: SEM POSICAO", clrSilver);
      SetText("POS2", "", clrSilver);
      SetText("PNL", "P/L aberto: 0.00", clrSilver);
   }
   string tpTxt = (tpPos > 0) ? DoubleToString(tpPos, _Digits)
                : (InpUseRRTP ? "RR " + DoubleToString(InpRR, 1)
                : (InpTPPoints > 0 ? "fixo" : "aberto"));
   SetText("TRAILSL", "Trailing: " + TrailModeName() +
            (InpTrailMode == TRAIL_PCT ? StringFormat(" [%s]", ProfileName()) : "") +
            " | SL: " + (slPos > 0 ? DoubleToString(slPos, _Digits) : "--") +
            " | TP: " + tpTxt, clrSilver);

   // estatisticas do dia
   int sigB = 0, sigS = 0, sigE = 0;
   datetime dayStart = iTime(_Symbol, PERIOD_D1, 0);
   for (int i = 0; i < g_n; i++)
   {
      if (g_t[i] < dayStart) continue;
      if (g_buy[i])  sigB++;
      if (g_sell[i]) sigS++;
      if (g_exl[i] || g_exs[i]) sigE++;
   }
   SetText("SIG", StringFormat("Sinais hoje: Buy %d | Sell %d | Exits %d", sigB, sigS, sigE), clrSilver);

   int trades = 0, wins = 0, losses = 0;
   double profToday = RealizedToday(dayStart, trades, wins, losses);
   SetText("STAT", StringFormat("Trades: %d | Ganhos: %d | Perdas: %d", trades, wins, losses), clrSilver);

   double guardLimit = InpGuardByPct
                       ? AccountInfoDouble(ACCOUNT_EQUITY) * InpMaxDailyLoss / 100.0
                       : InpMaxDailyLoss;
   SetText("PROF", StringFormat("Hoje: %+.2f %s | Cofre: -%.2f",
           profToday, AccountInfoString(ACCOUNT_CURRENCY), guardLimit),
           profToday >= 0 ? clrLime : clrTomato);

   ChartRedraw();
}

//====================== EVENTOS ====================================
int OnInit()
{
   //--- VALIDACAO DOS INPUTS (blindagem contra divisao por zero)
   if(InpATRPeriod < 1 || InpAtrB < 1 || InpMACIncr < 1 ||
      InpRsiPeriod < 2 || InpMapoSmooth < 1 || InpMapoMin < 1 ||
      InpHmaPeriod < 4 || InpLRPeriod < 2)
   {
      Print("ZCODE APEX: parametros invalidos - periodos precisam ser >= 1 (RSI >= 2, Hull >= 4, LR >= 2). Cheque Key/ATR/MAPO/RSI/LinReg.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpMapoMax <= InpMapoMin)
      Print("ZCODE APEX: aviso - MAPO com max <= min: forca desativada (tudo SCALP)");

   //--- sessoes / tempo
   ParseRange(InpSession, g_blkA, g_blkB);
   if (InpUseSession && g_blkA < 0)
      Print("ZCODE APEX: aviso - sessao bloqueada invalida '", InpSession, "' (use HHMM-HHMM)");
   ParseRange(InpOrbSession, g_orbA, g_orbB);
   if (g_orbA < 0)
      Print("ZCODE APEX: aviso - sessao do ORB invalida '", InpOrbSession, "' (use HHMM-HHMM)");

   g_histN = MathMax(10, MathMin(60, InpHistLen));

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(30);
   trade.SetTypeFillingBySymbol(_Symbol);

   if (InpUseMAC && InpMACLength < 10)
   {
      Print("ZCODE APEX: MAC length muito pequeno");
      return INIT_PARAMETERS_INCORRECT;
   }

   g_lastBar    = 0;
   g_pendDir    = 0;
   g_pendBars   = 0;
   g_dayStopped = false;
   g_guardDay   = 0;

   //--- SINCRONIZA O ESTADO DO TRAILING % COM POSICAO JA ABERTA
   //    (se o EA foi recarregado com posicao aberta, o trailing nao
   //     comeca do zero: ele assume a entrada e o extremo atuais)
   g_pEntry = 0.0; g_pExtreme = 0.0; g_tsArmed = false; g_pTrail = 0.0;
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if (tk == 0) continue;
      if (PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if ((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      g_pEntry  = PositionGetDouble(POSITION_PRICE_OPEN);
      double px = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      g_pExtreme = ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)
                     == POSITION_TYPE_BUY) ? MathMax(g_pEntry, px)
                                           : MathMin(g_pEntry, px);
      break;   // este robo so mantem uma posicao por simbolo/magic
   }

   //--- ZCODE FITA DE MERCADO: no teste SEM visual a fita desliga
   //    sozinha (ninguem esta olhando) e o backteste NAO baixa o
   //    historico dos outros ativos - comeca na hora.
   bool testerSemVisual = (MQLInfoInteger(MQL_TESTER) != 0 &&
                           MQLInfoInteger(MQL_VISUAL_MODE) == 0);
   g_tapeOn = InpTapeOn && !testerSemVisual;
   if (InpTapeDump) TapeDumpSymbols();
   if (g_tapeOn) TapeBuild();          // so resolve simbolos se a fita vai aparecer
   if (g_tapeOn) TapeCreate();
   CreatePanel();
   EventSetTimer(1);
   if (g_tapeOn)
   {
      TapeCorrelations();
      TapeUpdate();
      TapeHeaderUpdate();
   }
   string fitaInfo = "OFF";
   if (g_tapeOn)
      fitaInfo = StringFormat("ON (%d/%d ativos)", TapeResolvedCount(), g_tapeN);
   else if (InpTapeOn && testerSemVisual)
      fitaInfo = "OFF (auto: teste sem visual)";
   Print("ZCODE SUPER ROBOT v4.0 iniciado | Estrategia: ", StrategyName(),
         " | Trailing: ", TrailModeName(),
         " | Cofre diario: ", InpUseDailyGuard ? "ON" : "OFF",
         " | FITA: ", fitaInfo,
         " | ", _Symbol, " ", EnumToString(_Period));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
}

void OnTick()
{
   // TRAILING STOP REAL: roda a CADA TICK (o SL acompanha o mercado)
   ManageTrailing();

   datetime bt = iTime(_Symbol, _Period, 0);
   if (bt != g_lastBar)
   {
      g_lastBar = bt;
      if (ComputeSeries())
      {
         CheckDailyGuard();
         ReplotWindow();
         UpdateLevels();
         UpdateHistagrams();
         TradeSignals();
         UpdatePanel();
         TapeCorrelations();   // correlacao da FITA: 1x por vela fechada
         g_firstRun = false;
      }
      else
         g_lastBar = 0;   // dados ainda nao prontos: tenta no proximo tick
   }
}

void OnTimer()
{
   if (g_n >= 2) UpdatePanel();
   if (g_tapeOn) TapeTick();   // LED LOG rolando + refresh dos precos da FITA
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if (id == CHARTEVENT_CHART_CHANGE)
   {
      if (g_tapeOn) TapeRelayout();   // redimensiona a FITA com o grafico
      return;
   }
   if (id != CHARTEVENT_OBJECT_CLICK) return;

   if (sparam == PFX + "BTN_BUY")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      if (DoBuy(true)) SignalAlert("ENTRADA MANUAL BUY");
      UpdatePanel();
   }
   else if (sparam == PFX + "BTN_SELL")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      if (DoSell(true)) SignalAlert("ENTRADA MANUAL SELL");
      UpdatePanel();
   }
   else if (sparam == PFX + "BTN_CLOSE")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      CloseAllByMagic("botao FECHAR TUDO");
      UpdatePanel();
   }
   else if (sparam == PFX + "BTN_PAUSE")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      g_paused = !g_paused;
      ObjectSetString(0, sparam, OBJPROP_TEXT, g_paused ? "REATIVAR AUTO" : "PAUSAR AUTO");
      UpdatePanel();
   }
   else if (sparam == PFX + "BTN_MIN")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      SetMinimized(!g_min);
   }
   else if (sparam == PFX + "BTN_TAPE")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      ToggleTape();
   }
}

//+------------------------------------------------------------------+

//====================== FITA DE MERCADO (v3.2) =====================
// Fita de ponta a ponta no topo do grafico, com os mercados do
// mundo: cada celula mostra o ativo, a variacao % do dia (verde
// sobe / vermelho desce) e a CORRELACAO (Pearson sobre retornos)
// com o simbolo do grafico. Cabecalho com LED LOG + SPREAD rolando.
// RESOLUCAO DE SIMBOLOS (v3.2): 1) nome exato; 2) nome + sufixo do
// input InpTapeSuffix; 3) VARREDURA COMPLETA da lista do corretor
// (prefixos naturais: BTCUSD.a, US500.cash, DAX40...). O que nao
// existir na corretora fica N/D - e o dump salva a lista inteira
// para voce apontar no input InpTapeExtra (MOSTRAR:SIMBOLO|...).

#define TAPE_ROW_H   25
#define TAPE_GAP     2
#define TAPE_TOP     22
#define TAPE_TITLE_W 62
#define TAPE_HDR_H   18

void LogMsg(const string msg)
{
   for (int i = 3; i > 0; i--) g_ledLog[i] = g_ledLog[i - 1];
   g_ledLog[0] = msg;
}

//--- helpers de objetos da fita (nao entram no registry do painel)
void TapeLbl(const string name, int x, int y, const string text,
             color clr, int fs, const string font)
{
   string nm = PFX + name;
   ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetString(0, nm, OBJPROP_TEXT, text);
   ObjectSetString(0, nm, OBJPROP_FONT, font);
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nm, OBJPROP_BACK, false);
}

void TapeLblC(const string name, int x, int y, const string text,
              color clr, int fs, const string font)
{
   TapeLbl(name, x, y, text, clr, fs, font);
   ObjectSetInteger(0, PFX + name, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
}

void TapeRect(const string name, int x, int y, int w, int h, color bg, color border)
{
   string nm = PFX + name;
   ObjectCreate(0, nm, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nm, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nm, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nm, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, border);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
}

int TapeResolvedCount()
{
   int k = 0;
   for (int i = 0; i < g_tapeN; i++)
      if (g_tapeSym[i] != "") k++;
   return k;
}

// Guarda do sufixo natural: aceita nada (exato), separador
// (BTCUSD.a / US500.cash) ou apenas digitos (DAX40, SPX500).
// Rejeita misturas de letras (LE nao casa com LEVERAGE).
bool TapeRestOk(const string rest)
{
   int L = StringLen(rest);
   if (L == 0) return true;
   ushort c0 = StringGetCharacter(rest, 0);
   if (c0 == '.' || c0 == '_' || c0 == '-' || c0 == '/' || c0 == ' ') return true;
   for (int i = 0; i < L; i++)
   {
      ushort ch = StringGetCharacter(rest, i);
      if (ch < '0' || ch > '9') return false;
   }
   return true;
}

// Varre a lista completa do corretor uma unica vez (nomes em maiusculas)
void TapeScanBroker()
{
   int total = SymbolsTotal(false);
   ArrayResize(g_allSym, 0);
   for (int i = 0; i < total; i++)
   {
      string nm = SymbolName(i, false);
      StringToUpper(nm);
      int k = ArraySize(g_allSym);
      ArrayResize(g_allSym, k + 1);
      g_allSym[k] = nm;
   }
}

// 1) nome exato / +sufixo do input  2) varredura da lista do corretor
string ResolveTapeSymbol(const string cands)
{
   string parts[];
   int n = StringSplit(cands, ',', parts);
   for (int i = 0; i < n; i++)
   {
      string nm = parts[i];
      StringTrimLeft(nm);
      StringTrimRight(nm);
      StringToUpper(nm);
      if (nm == "") continue;
      if (SymbolInfoInteger(nm, SYMBOL_EXIST) != 0)
      {
         SymbolSelect(nm, true);
         return nm;
      }
      if (InpTapeSuffix != "")
      {
         string s2 = nm + InpTapeSuffix;
         if (SymbolInfoInteger(s2, SYMBOL_EXIST) != 0)
         {
            SymbolSelect(s2, true);
            return s2;
         }
      }
   }
   // varredura: simbolo que COMECA com o candidato + sufixo natural;
   // entre varios casamentos prefere o mais curto (sem sufixo)
   int total = ArraySize(g_allSym);
   for (int i = 0; i < n; i++)
   {
      string nm = parts[i];
      StringTrimLeft(nm);
      StringTrimRight(nm);
      StringToUpper(nm);
      if (nm == "" || StringLen(nm) < 3) continue;
      string best = "";
      for (int s = 0; s < total; s++)
      {
         if (StringFind(g_allSym[s], nm) != 0) continue;
         string rest = StringSubstr(g_allSym[s], StringLen(nm));
         if (!TapeRestOk(rest)) continue;
         if (best == "" || StringLen(g_allSym[s]) < StringLen(best))
            best = g_allSym[s];
      }
      if (best != "" && SymbolSelect(best, true)) return best;
   }
   return "";
}

// Salva TODOS os simbolos do corretor em MQL5\Files (input InpTapeDump)
void TapeDumpSymbols()
{
   int h = FileOpen("ZCODE_FITA_simbolos.txt", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if (h == INVALID_HANDLE)
   {
      Print("ZCODE FITA: nao consegui salvar a lista de simbolos (erro ", GetLastError(), ")");
      return;
   }
   int total = SymbolsTotal(false);
   FileWriteString(h, "SIMBOLOS DO CORRETOR (" + IntegerToString(total) + ")\r\n");
   FileWriteString(h, "Procure aqui o nome real dos ativos que aparecem como N/D na fita,\r\n");
   FileWriteString(h, "e use o input 'Extras da fita' p/ apontar: MOSTRAR:SIMBOLO|MOSTRAR2:SIMBOLO2\r\n\r\n");
   for (int i = 0; i < total; i++)
      FileWriteString(h, SymbolName(i, false) + "\r\n");
   FileClose(h);
   Print("ZCODE FITA: lista de ", total, " simbolos salva em MQL5\\Files\\ZCODE_FITA_simbolos.txt");
}

// Adiciona um ativo a fita (com override ja aplicado)
void TapeAppendCell(int r, int c, const string disp, const string cands)
{
   int n = g_tapeN;
   ArrayResize(g_tapeDisp, n + 1);
   ArrayResize(g_tapeSym, n + 1);
   ArrayResize(g_tapeRef, n + 1);
   ArrayResize(g_tapeCorr, n + 1);
   ArrayResize(g_tapeRow, n + 1);
   ArrayResize(g_tapeCol, n + 1);
   g_tapeDisp[n] = disp;
   g_tapeSym[n]  = ResolveTapeSymbol(cands);
   g_tapeRef[n]  = 0.0;
   g_tapeCorr[n] = -2.0;
   g_tapeRow[n]  = r;
   g_tapeCol[n]  = c;
   g_tapeN = n + 1;
}

// Define as linhas da fita, aplica os extras do input InpTapeExtra
// e resolve os simbolos por varredura completa do corretor.
// Formato das celulas: "MOSTRAR:CAN1,CAN2|MOSTRAR2:CAN3..."
void TapeBuild()
{
   // lista completa do corretor (uma varredura unica, p/ casar prefixos)
   TapeScanBroker();

   g_rowNames[0] = "FOREX";
   g_rowNames[1] = "CRIPTO A";
   g_rowNames[2] = "CRIPTO B";
   g_rowNames[3] = "METAIS";
   g_rowNames[4] = "COMMODITIES";
   g_rowNames[5] = "INDICES";

   g_rowCsv[0] = "EURUSD";//|GBPUSD|USDJPY|USDCHF|AUDUSD|USDCAD|NZDUSD|EURJPY|GBPJPY|EURGBP|DOLAR:USDOLLAR,USDINDEX,USDX,DX,DXY,USIDX,USDIDX";
 //  g_rowCsv[1] = "BTC:BTCUSD,BTCUSDT,BITCOIN|ETH:ETHUSD,ETHUSDT,ETHEREUM|XRP:XRPUSD,XRPUSDT,RIPPLE|LTC:LTCUSD,LTCUSDT|BCH:BCHUSD,BCHUSDT|ADA:ADAUSD,ADAUSDT,CARDANO|SOL:SOLUSD,SOLUSDT,SOLANA|DOT:DOTUSD,DOTUSDT,POLKADOT|DOGE:DOGEUSD,DOGEUSDT|AVAX:AVAXUSD,AVAXUSDT";
 //  g_rowCsv[2] = "LINK:LINKUSD,LINKUSDT,CHAINLINK|MATIC:MATICUSD,MATICUSDT,POLYGON|BNB:BNBUSD,BNBUSDT|TRX:TRXUSD,TRXUSDT,TRON|XLM:XLMUSD,XLMUSDT,STELLAR|ATOM:ATOMUSD,ATOMUSDT,COSMOS|XMR:XMRUSD,MONERO|EOS:EOSUSD,EOSUSDT|FIL:FILUSD,FILUSDT|UNI:UNIUSD,UNIUSDT";
 //  g_rowCsv[3] = "OURO:XAUUSD,GOLD|PRATA:XAGUSD,SILVER|PLATINA:XPTUSD,PLATINUM|PALADIO:XPDUSD,PALLADIUM|COBRE:COPPER,XCUUSD";
 //  g_rowCsv[4] = "WTI:USOIL,WTI,CRUDE,XTIUSD,OIL|BRENT:UKOIL,BRENT,XBRUSD|GAS NAT:NGAS,NATGAS,XNGUSD|TRIGO:WHEAT|MILHO:CORN|SOJA:SOYBEAN|ACUCAR:SUGAR|CAFE:COFFEE|CACAU:COCOA|ALGODAO:COTTON|GASOLINA:RBOB,GASOLINE|OLEO H:HEATING,HEATOIL|MADEIRA:LUMBER,WOOD|ARROZ:RICE|GADO:LIVECATTLE,CATTLE,LE";
 //  g_rowCsv[5] = "SPX:US500,SPX,SP500|NAS:US100,NAS100,NDX,USTEC,US_TECH100|DOW:US30,DJ30,DJI,DOW|RUSSELL:US2000,RUSSELL,RUT|DAX:GER40,DAX40,DAX,DE40,GER30,DE30|FTSE:UK100,FTSE,UKX|CAC:FRA40,CAC40,FR40|IBEX:ESP35,IBEX35,IBEX,SP35,ES35|MIB:ITA40,MIB40,IT40,FTSEMIB|STOXX:EU50,STX50,STOXX50E|AEX:NED25,AEX|SMI:SUI20,CH20,SMI,SWI20|NIKKEI:JPN225,NIKKEI,NK225,JP225,J225|HSI:HK50,HSI,HS50|CN50:CNH50,CHINA50,CHN50,XIN50|ASX:AUS200,ASX200|NIFTY:INDIA50,NIFTY50,NIFTY,IND50|VIX:VIX,VOLX,USVIX|B3:BVSP,BOVESPA,IBOV,IBOVESPA|TSX:TSX,CA60,TSX60,SPTSX";

   // overrides do usuario: "MOSTRAR:SIMBOLO|MOSTRAR:SIMBOLO" (fixa N/D
   // ou cria ativos novos na linha CUSTOM)
   string exD[], exC[];
   int nEx = 0;
   if (InpTapeExtra != "")
   {
      string ov[];
      int no = StringSplit(InpTapeExtra, '|', ov);
      for (int k = 0; k < no; k++)
      {
         int colon = StringFind(ov[k], ":");
         if (colon <= 0) continue;
         string d = StringSubstr(ov[k], 0, colon);
         StringTrimLeft(d);
         StringTrimRight(d);
         if (d == "") continue;
         ArrayResize(exD, nEx + 1);
         ArrayResize(exC, nEx + 1);
         exD[nEx] = d;
         exC[nEx] = StringSubstr(ov[k], colon + 1);
         nEx++;
      }
   }

   g_tapeN = 0;
   ArrayResize(g_tapeDisp, 0);
   ArrayResize(g_tapeSym, 0);
   ArrayResize(g_tapeRef, 0);
   ArrayResize(g_tapeCorr, 0);
   ArrayResize(g_tapeRow, 0);
   ArrayResize(g_tapeCol, 0);

   for (int r = 0; r < g_rowsN; r++)
   {
      string cells[];
      int nCells = StringSplit(g_rowCsv[r], '|', cells);
      g_rowCells[r] = nCells;
      for (int c = 0; c < nCells; c++)
      {
         string cell = cells[c];
         string disp = cell;
         string cands = cell;
         int colon = StringFind(cell, ":");
         if (colon >= 0)
         {
            disp = StringSubstr(cell, 0, colon);
            cands = StringSubstr(cell, colon + 1);
         }
         // override do usuario tem prioridade sobre os candidatos
         for (int j = 0; j < nEx; j++)
            if (exD[j] == disp) { cands = exC[j]; break; }
         TapeAppendCell(r, c, disp, cands);
      }
   }

   // extras que nao casam com nenhum ativo viram uma linha CUSTOM
   int extraRow = -1;
   for (int j = 0; j < nEx; j++)
   {
      bool used = false;
      for (int i = 0; i < g_tapeN; i++)
         if (g_tapeDisp[i] == exD[j]) { used = true; break; }
      if (!used)
      {
         if (extraRow < 0)
         {
            extraRow = g_rowsN;
            g_rowNames[extraRow] = "CUSTOM";
            g_rowCsv[extraRow] = "";
         }
         else
            g_rowCsv[extraRow] += "|";
         g_rowCsv[extraRow] += exD[j] + ":" + exC[j];
      }
   }
   if (extraRow >= 0)
   {
      string cells2[];
      int n2 = StringSplit(g_rowCsv[extraRow], '|', cells2);
      g_rowCells[extraRow] = n2;
      for (int c = 0; c < n2; c++)
      {
         string cell = cells2[c];
         string disp = cell;
         string cands = cell;
         int colon = StringFind(cell, ":");
         if (colon >= 0)
         {
            disp = StringSubstr(cell, 0, colon);
            cands = StringSubstr(cell, colon + 1);
         }
         TapeAppendCell(extraRow, c, disp, cands);
      }
      g_rowsN = extraRow + 1;
   }

   g_tapeH = TAPE_TOP + g_rowsN * (TAPE_ROW_H + TAPE_GAP) + 4;
   Print("ZCODE FITA DE MERCADO: ", TapeResolvedCount(), " de ", g_tapeN,
         " ativos encontrados na corretora (varreu ", ArraySize(g_allSym),
         " simbolos). Os que faltam ficam N/D: ative o input 'Salvar lista de",
         " simbolos' e/ou use o input 'Extras da fita' p/ apontar o nome certo.");
}

void TapeCreate()
{
   ObjectsDeleteAll(0, PFX + "TP_", 0, -1);
   int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   if (chartW < 400 || g_tapeN == 0) return;

   // cabecalho com LED LOG + SPREAD
   TapeRect("TP_HBG", 0, 0, chartW, TAPE_HDR_H, C'20,30,50', C'60,120,190');
   TapeLbl("TP_TITLE", 6, 3, "ZCODE FITA DE MERCADO", clrGold, 8, "Arial Bold");
   TapeLbl("TP_LED", 148, 3, "...", clrAqua, 7, "Consolas");

   // as 6 linhas de mercados
   for (int r = 0; r < g_rowsN; r++)
   {
      int rowY = TAPE_TOP + r * (TAPE_ROW_H + TAPE_GAP);
      color bgc = (r % 2 == 0) ? C'12,18,28' : C'18,26,40';
      TapeRect("TP_ROW_" + IntegerToString(r), 1, rowY, chartW - 2, TAPE_ROW_H, bgc, C'40,60,90');
      color tclr = clrDeepSkyBlue;
      if (r == 1 || r == 2) tclr = clrOrchid;
      else if (r == 3)      tclr = clrGold;
      else if (r == 4)      tclr = clrKhaki;
      else if (r == 5)      tclr = clrViolet;
      TapeLbl("TP_RT_" + IntegerToString(r), 6, rowY + 7, g_rowNames[r], tclr, 7, "Arial Bold");
   }

   // celulas de cada ativo (nome + variacao % + correlacao)
   int r2 = 0, c2 = 0;
   for (int i = 0; i < g_tapeN; i++)
   {
      if (g_tapeRow[i] != r2) { r2 = g_tapeRow[i]; c2 = 0; }
      int rowY = TAPE_TOP + r2 * (TAPE_ROW_H + TAPE_GAP);
      int cw = (chartW - TAPE_TITLE_W - 2) / MathMax(1, g_rowCells[r2]);
      int cx = TAPE_TITLE_W + c2 * cw;
      string si = IntegerToString(i);
      TapeLbl ("TP_N_" + si, cx + 2, rowY + 1,  g_tapeDisp[i], clrWhite, 7, "Arial Bold");
      TapeLbl ("TP_P_" + si, cx + 2, rowY + 13, "...", clrSilver, 7, "Consolas");
      TapeLblC("TP_C_" + si, cx + cw - 3, rowY + 13, "c --", clrDimGray, 7, "Consolas");
      c2++;
   }

   // botao liga/desliga (canto superior direito, fora do registry)
   string nm = PFX + "BTN_TAPE";
   ObjectCreate(0, nm, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, 96);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, 2);
   ObjectSetInteger(0, nm, OBJPROP_XSIZE, 90);
   ObjectSetInteger(0, nm, OBJPROP_YSIZE, 15);
   ObjectSetString(0, nm, OBJPROP_TEXT, "FITA ON");
   ObjectSetString(0, nm, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 7);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, C'40,70,110');
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, nm, OBJPROP_BORDER_COLOR, C'60,120,190');
   ObjectSetInteger(0, nm, OBJPROP_STATE, false);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   ChartRedraw();
}

// Reposiciona tudo quando o grafico muda de largura
void TapeRelayout()
{
   if (!g_tapeOn || g_tapeN == 0) return;
   int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   if (chartW < 400) return;

   ObjectSetInteger(0, PFX + "TP_HBG", OBJPROP_XSIZE, chartW);
   int r = 0, c = 0;
   for (int i = 0; i < g_tapeN; i++)
   {
      if (g_tapeRow[i] != r) { r = g_tapeRow[i]; c = 0; }
      int rowY = TAPE_TOP + r * (TAPE_ROW_H + TAPE_GAP);
      ObjectSetInteger(0, PFX + "TP_ROW_" + IntegerToString(r), OBJPROP_XSIZE, chartW - 2);
      int cw = (chartW - TAPE_TITLE_W - 2) / MathMax(1, g_rowCells[r]);
      int cx = TAPE_TITLE_W + c * cw;
      string si = IntegerToString(i);
      ObjectSetInteger(0, PFX + "TP_N_" + si, OBJPROP_XDISTANCE, cx + 2);
      ObjectSetInteger(0, PFX + "TP_N_" + si, OBJPROP_YDISTANCE, rowY + 1);
      ObjectSetInteger(0, PFX + "TP_P_" + si, OBJPROP_XDISTANCE, cx + 2);
      ObjectSetInteger(0, PFX + "TP_P_" + si, OBJPROP_YDISTANCE, rowY + 13);
      ObjectSetInteger(0, PFX + "TP_C_" + si, OBJPROP_XDISTANCE, cx + cw - 3);
      ObjectSetInteger(0, PFX + "TP_C_" + si, OBJPROP_YDISTANCE, rowY + 13);
      c++;
   }
   ChartRedraw();
}

// Correlacao de Pearson sobre RETORNOS (nao sobre precos)
double PearsonN(const double &a[], const double &b[], int n)
{
   if (n < 10) return 0.0;
   double ma = 0.0, mb = 0.0;
   for (int i = 0; i < n; i++) { ma += a[i]; mb += b[i]; }
   ma /= n; mb /= n;
   double num = 0.0, da = 0.0, db = 0.0;
   for (int i = 0; i < n; i++)
   {
      double x = a[i] - ma;
      double y = b[i] - mb;
      num += x * y;
      da  += x * x;
      db  += y * y;
   }
   if (da <= 0.0 || db <= 0.0) return 0.0;
   return num / MathSqrt(da * db);
}

// 1x por vela fechada: correlacao de cada ativo com o grafico
void TapeCorrelations()
{
   if (!g_tapeOn || g_tapeN == 0) return;
   for (int i = 0; i < g_tapeN; i++) g_tapeCorr[i] = -2.0;
   int K = MathMin(InpTapeBars, g_n - 1);
   if (K < 20 || g_n < 2) return;

   double ra[];
   ArrayResize(ra, K - 1);
   for (int j = 0; j < K - 1; j++)
      ra[j] = g_src[g_n - K + j + 1] - g_src[g_n - K + j];

   for (int i = 0; i < g_tapeN; i++)
   {
      if (g_tapeSym[i] == "") continue;
      double px[];
      ArraySetAsSeries(px, false);
      int copied = CopyClose(g_tapeSym[i], _Period, 1, K, px);
      if (copied < 20) continue;
      int m = MathMin(K - 1, copied - 1);
      if (m < 15) continue;
      double rb[];
      ArrayResize(rb, m);
      for (int j = 0; j < m; j++)
         rb[j] = px[copied - m + j + 1] - px[copied - m + j];
      double ca[], cb[];
      ArrayResize(ca, m);
      ArrayResize(cb, m);
      for (int j = 0; j < m; j++)
      {
         ca[j] = ra[(K - 1) - m + j];   // ultimas m returns do grafico
         cb[j] = rb[j];                 // ultimas m returns do ativo
      }
      g_tapeCorr[i] = PearsonN(ca, cb, m);
   }
}

// Precos e variacao % do dia (vs fechamento D1 anterior)
void TapeUpdate()
{
   if (!g_tapeOn || g_tapeN == 0) return;

   if (TimeCurrent() - g_tapeRefT > 300)
   {
      for (int i = 0; i < g_tapeN; i++)
      {
         g_tapeRef[i] = 0.0;
         if (g_tapeSym[i] == "") continue;
         double c[];
         if (CopyClose(g_tapeSym[i], PERIOD_D1, 1, 1, c) == 1) g_tapeRef[i] = c[0];
      }
      g_tapeRefT = TimeCurrent();
   }

   for (int i = 0; i < g_tapeN; i++)
   {
      string nP = "TP_P_" + IntegerToString(i);
      string nC = "TP_C_" + IntegerToString(i);
      double pct = 0.0;
      bool ok = false;
      if (g_tapeSym[i] != "")
      {
         double bid = SymbolInfoDouble(g_tapeSym[i], SYMBOL_BID);
         if (bid > 0.0 && g_tapeRef[i] > 0.0)
         {
            pct = (bid - g_tapeRef[i]) / g_tapeRef[i] * 100.0;
            ok = true;
         }
      }
      if (ok)
         SetText(nP, StringFormat("%+.2f%%", pct), pct >= 0.0 ? clrLime : clrTomato);
      else
         SetText(nP, "N/D", clrDimGray);

      double cv = g_tapeCorr[i];
      if (cv <= -1.5)
         SetText(nC, "c --", clrDimGray);
      else
      {
         color cc = (cv >= 0.5)  ? clrLime :
                    (cv >= 0.2)  ? C'120,200,120' :
                    (cv > -0.2)  ? clrSilver :
                    (cv > -0.5)  ? C'230,140,60' : clrTomato;
         SetText(nC, StringFormat("c%+.2f", cv), cc);
      }
   }
   ChartRedraw();
}

// Cabecalho: LOG + SPREAD + status rolando (estilo fita de voo)
void TapeHeaderUpdate()
{
   if (!g_tapeOn) return;
   string last = (g_ledLog[0] != "") ? g_ledLog[0] : "aguardando eventos...";
   int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   string st = g_dayStopped ? "COFRE ATIVO" : (g_paused ? "PAUSADO" : "AUTO ON");
   string stream = StringFormat(
      "  LOG: %s | SPREAD: %d pts | %s %s | ROBO: %s | FITA ZCODE: correlacao c/ %s - verde sobe junto, vermelho sobe contra   *   ",
      last, spread, _Symbol, StringSubstr(EnumToString(_Period), 7), st, _Symbol);
   int slen = StringLen(stream);
   if (slen <= 0) return;
   int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int midW = chartW - 148 - 100;
   int maxCh = MathMax(20, midW / 6);
   string doubled = stream + stream;
   string view = StringSubstr(doubled, g_tapePos % slen, MathMin(maxCh, slen));
   SetText("TP_LED", view, clrAqua);
}

// Chamado 1x por segundo pelo OnTimer
void TapeTick()
{
   if (!g_tapeOn) return;
   if (g_tapeN == 0) return;
   if (ObjectFind(0, PFX + "TP_HBG") < 0) TapeCreate();   // auto-reparo
   g_tapePos += 4;
   TapeHeaderUpdate();
   if (TimeCurrent() - g_tapePxT >= MathMax(1, InpTapeRefresh))
   {
      g_tapePxT = TimeCurrent();
      TapeUpdate();
   }
}

// Liga/desliga a fita (o painel sobe/desce junto)
void ToggleTape()
{
   if (g_tapeOn)
   {
      g_tapeOn = false;
      ObjectsDeleteAll(0, PFX + "TP_", 0, -1);
      ShiftPanel(-(g_tapeH + 6));
      ObjectSetString(0, PFX + "BTN_TAPE", OBJPROP_TEXT, "FITA OFF");
      LogMsg("FITA DE MERCADO ocultada");
   }
   else
   {
      g_tapeOn = true;
      if (g_tapeN == 0) TapeBuild();   // v3.2.1: monta agora se o OnInit pulou
      TapeCreate();
      TapeUpdate();
      TapeHeaderUpdate();
      ShiftPanel(g_tapeH + 6);
      ObjectSetString(0, PFX + "BTN_TAPE", OBJPROP_TEXT, "FITA ON");
      LogMsg("FITA DE MERCADO ligada");
   }
   ChartRedraw();
}

// Move todo o painel (registry do painel) verticalmente
void ShiftPanel(int dy)
{
   for (int i = 0; i < ArraySize(g_objs); i++)
      ObjectSetInteger(0, g_objs[i], OBJPROP_YDISTANCE,
                       (int)ObjectGetInteger(0, g_objs[i], OBJPROP_YDISTANCE) + dy);
}
//+------------------------------------------------------------------+
