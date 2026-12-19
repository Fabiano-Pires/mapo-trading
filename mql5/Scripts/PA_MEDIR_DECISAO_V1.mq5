//+------------------------------------------------------------------+
//|                                     PA_MEDIR_DECISAO_V1.mq5      |
//|                                                                  |
//|  SCRIPT DE MEDICAO (nao opera, nao envia ordens).                |
//|                                                                  |
//|  Ele percorre o historico barra a barra e, em CADA barra,         |
//|  responde as quatro perguntas do motor de decisao:                |
//|                                                                  |
//|      NAO_ENTRA  - regra reprovada (sem estrutura / sem zona)      |
//|      ESPERA     - estrutura ok, mas preco longe da zona           |
//|      ENTRA      - estrutura ok, preco na zona, RR >= minimo       |
//|      INVERTE    - a zona falhou contra a tendencia                |
//|                                                                  |
//|  Depois simula o resultado de cada sinal (TP antes do SL) e        |
//|  imprime a TABELA DE ACERTO POR ESTADO + expectativa em R.        |
//|                                                                  |
//|  E assim que se prova (ou se derruba) a tese "3 de 4".           |
//|  Sem essa medicao, qualquer numero e chute.                       |
//+------------------------------------------------------------------+
#property script_show_inputs
#property description "Mede a taxa de acerto e a expectativa por estado de decisao"

//--- periodo ---------------------------------------------------------
input datetime InpDataIni        = D'2025.10.01 00:00';  // Inicio da medicao
input datetime InpDataFim        = D'2026.04.01 00:00';  // Fim da medicao

//--- regras (as mesmas do EA PA_3ESTRATEGIAS_V1) ---------------------
input double   InpRRMinimo       = 2.5;    // RR minimo para autorizar a entrada
input int      InpSwingN         = 2;      // Barras de cada lado para o pivo
input int      InpSwLookback     = 250;    // Barras olhando para tras na estrutura
input int      InpImpulsoBars    = 3;      // Barras do impulso que forma a zona
input double   InpImpulsoAtr     = 1.5;    // Impulso minimo em ATR
input int      InpZonaLookback   = 120;    // Barras buscando a zona
input double   InpBufferZonaAtr  = 0.10;   // Buffer do SL alem da zona (ATR)
input int      InpAtrPeriod      = 14;     // Periodo do ATR
input int      InpMaxBarrasTrade = 400;    // Desiste e marca "sem resultado" apos N barras
input bool     InpContarInverte  = true;   // Medir tambem o estado INVERTE
input string   InpCsvNome        = "PA_MEDICAO_DECISAO.csv";

//--- constantes de estado --------------------------------------------
#define EST_NAO_ENTRA 0
#define EST_ESPERA    1
#define EST_ENTRA     2
#define EST_INVERTE   3

//--- acumuladores ----------------------------------------------------
int    g_n[4];
int    g_w[4];
int    g_e[4];        // empates / sem resultado
double g_somaR[4];
double g_somaRisco[4];

//+------------------------------------------------------------------+
string NomeEstado(const int e)
  {
   switch(e)
     {
      case EST_NAO_ENTRA: return "NAO_ENTRA";
      case EST_ESPERA:    return "ESPERA";
      case EST_ENTRA:     return "ENTRA";
      case EST_INVERTE:   return "INVERTE";
     }
   return "?";
  }

//+------------------------------------------------------------------+
//| ATR classico sobre o array ascendente                            |
//+------------------------------------------------------------------+
double AtrNo(const MqlRates &r[], const int i, const int periodo)
  {
   if(i < periodo + 1) return 0.0;
   double soma = 0.0;
   for(int k = i - periodo + 1; k <= i; k++)
     {
      double tr1 = r[k].high - r[k].low;
      double tr2 = MathAbs(r[k].high - r[k - 1].close);
      double tr3 = MathAbs(r[k].low  - r[k - 1].close);
      soma += MathMax(tr1, MathMax(tr2, tr3));
     }
   return soma / (double)periodo;
  }

//+------------------------------------------------------------------+
//| pivos (sem lookahead: o pivo em j so usa j+k <= i)               |
//+------------------------------------------------------------------+
bool PivoAltoNo(const MqlRates &r[], const int j, const int n, const int iLimite)
  {
   if(j - n < 1 || j + n > iLimite) return false;
   for(int k = 1; k <= n; k++)
     {
      if(r[j + k].high > r[j].high) return false;
      if(r[j - k].high > r[j].high) return false;
     }
   return true;
  }

bool PivoBaixoNo(const MqlRates &r[], const int j, const int n, const int iLimite)
  {
   if(j - n < 1 || j + n > iLimite) return false;
   for(int k = 1; k <= n; k++)
     {
      if(r[j + k].low < r[j].low) return false;
      if(r[j - k].low < r[j].low) return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
//| estrutura + tendencia na barra i (usa somente barras <= i-1)     |
//+------------------------------------------------------------------+
bool EstruturaNo(const MqlRates &r[], const int i, const int n,
                 const int lookback, const int iLimite,
                 double &h1, double &h2, double &l1, double &l2,
                 int &idxH1, int &idxL1)
  {
   h1 = 0.0; h2 = 0.0; l1 = 0.0; l2 = 0.0; idxH1 = -1; idxL1 = -1;
   int achouH = 0, achouL = 0;
   int ini = i - 1;
   int fim = (int)MathMax(1, i - lookback);
   if(ini - fim < n + 2) return false;

   for(int j = ini; j >= fim; j--)
     {
      if(achouH < 2 && PivoAltoNo(r, j, n, iLimite))
        {
         if(achouH == 0) { h1 = r[j].high; idxH1 = j; }
         else            { h2 = r[j].high; }
         achouH++;
        }
      if(achouL < 2 && PivoBaixoNo(r, j, n, iLimite))
        {
         if(achouL == 0) { l1 = r[j].low; idxL1 = j; }
         else            { l2 = r[j].low; }
         achouL++;
        }
      if(achouH >= 2 && achouL >= 2) break;
     }
   return (achouH >= 2 && achouL >= 2);
  }

int TendenciaDe(const double h1, const double h2, const double l1, const double l2)
  {
   if(h1 > h2 && l1 > l2) return  1;
   if(h1 < h2 && l1 < l2) return -1;
   return 0;
  }

//+------------------------------------------------------------------+
//| zona (impulso) antes da barra i                                  |
//+------------------------------------------------------------------+
bool ZonaNo(const MqlRates &r[], const int i, const int dir,
            const double atr, const int impulsoBars, const double impulsoAtr,
            const int zonaLookback, double &zL, double &zH, int &zIdx)
  {
   zL = 0.0; zH = 0.0; zIdx = -1;
   if(atr <= 0.0) return false;
   int fim = (int)MathMax(2, i - zonaLookback);
   for(int j = i - 1; j >= fim; j--)
     {
      int base = j, topo = j - impulsoBars;
      if(topo < 1) continue;
      double mov = (dir > 0) ? (r[topo].high - r[base].low)
                            : (r[base].high - r[topo].low);
      if(mov >= impulsoAtr * atr)
        {
         int ant = j + 1;
         if(ant >= i) continue;
         zL = r[ant].low;
         zH = r[ant].high;
         zIdx = ant;
         return (zH > zL);
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
//| simulacao para frente: 0 = stop, 1 = alvo, -1 = sem resultado    |
//| Em barra ambigua (toca os dois) conta como STOP (conservador).    |
//+------------------------------------------------------------------+
int Simular(const MqlRates &r[], const int iIni, const bool compra,
            const double sl, const double tp, const int maxBarras)
  {
   int fim = (int)MathMin(ArraySize(r) - 1, iIni + maxBarras);
   for(int j = iIni + 1; j <= fim; j++)
     {
      if(compra)
        {
         bool bateuSL = (r[j].low  <= sl);
         bool bateuTP = (r[j].high >= tp);
         if(bateuSL) return 0;
         if(bateuTP) return 1;
        }
      else
        {
         bool bateuSL = (r[j].high >= sl);
         bool bateuTP = (r[j].low  <= tp);
         if(bateuSL) return 0;
         if(bateuTP) return 1;
        }
     }
   return -1;
  }

//+------------------------------------------------------------------+
void Registrar(const int estado, const int resultado, const double risco)
  {
   g_n[estado]++;
   g_somaRisco[estado] += risco;
   if(resultado == 1) { g_w[estado]++; g_somaR[estado] += 1.0; }
   else if(resultado == 0) { g_somaR[estado] -= 1.0; }
   else g_e[estado]++;
  }

//+------------------------------------------------------------------+
void OnStart()
  {
   ArraySetAsSeries(false);

   MqlRates r[];
   int n = CopyRates(_Symbol, _Period, InpDataIni, InpDataFim, r);
   if(n < InpSwLookback + 50)
     {
      PrintFormat("Historico insuficiente: %d barras. Aumente o periodo ou baixe InpSwLookback.", n);
      return;
     }
   ArraySetAsSeries(r, false);

   for(int k = 0; k < 4; k++) { g_n[k] = 0; g_w[k] = 0; g_e[k] = 0; g_somaR[k] = 0.0; g_somaRisco[k] = 0.0; }

   int emOperacao = -1;             // indice da barra em que a simulacao vai continuar
   int csv = FileOpen(InpCsvNome, FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(csv != INVALID_HANDLE)
      FileWrite(csv, "time", "estado", "resultado", "R", "entrada", "sl", "tp");

   int total = 0;
   for(int i = InpSwLookback + InpAtrPeriod + 5; i < n - 2; i++)
     {
      double atr = AtrNo(r, i - 1, InpAtrPeriod);
      if(atr <= 0.0) continue;

      double h1, h2, l1, l2;
      int idxH1, idxL1;
      if(!EstruturaNo(r, i, InpSwingN, InpSwLookback, i - 1, h1, h2, l1, l2, idxH1, idxL1))
        {
         Registrar(EST_NAO_ENTRA, -1, 0.0);
         continue;
        }

      int dir = TendenciaDe(h1, h2, l1, l2);
      if(dir == 0) { Registrar(EST_NAO_ENTRA, -1, 0.0); continue; }

      double zL, zH;
      int zIdx;
      if(!ZonaNo(r, i, dir, atr, InpImpulsoBars, InpImpulsoAtr, InpZonaLookback, zL, zH, zIdx))
        {
         Registrar(EST_NAO_ENTRA, -1, 0.0);
         continue;
        }

      double preco = r[i].close;

      //--- 1) preco na zona, a favor da tendencia
      if(preco >= zL && preco <= zH)
        {
         if(i <= emOperacao) { Registrar(EST_ESPERA, -1, 0.0); continue; }

         double sl, tp, risco;
         bool   compra = (dir > 0);
         if(compra)
           {
            sl = zL - InpBufferZonaAtr * atr;
            risco = preco - sl;
            if(risco <= 0.0) { Registrar(EST_NAO_ENTRA, -1, 0.0); continue; }
            tp = preco + InpRRMinimo * risco;
            if(h1 > preco) tp = MathMax(tp, h1);
           }
         else
           {
            sl = zH + InpBufferZonaAtr * atr;
            risco = sl - preco;
            if(risco <= 0.0) { Registrar(EST_NAO_ENTRA, -1, 0.0); continue; }
            tp = preco - InpRRMinimo * risco;
            if(l1 < preco) tp = MathMin(tp, l1);
           }

         double rr = MathAbs(tp - preco) / risco;
         if(rr < InpRRMinimo) { Registrar(EST_NAO_ENTRA, -1, 0.0); continue; }

         int res = Simular(r, i, compra, sl, tp, InpMaxBarrasTrade);
         Registrar(EST_ENTRA, res, risco);
         if(res >= 0) emOperacao = i + 1 + (int)MathMin(InpMaxBarrasTrade, (res == 1 ? 10 : 10));
         if(csv != INVALID_HANDLE)
            FileWrite(csv, TimeToString(r[i].time), "ENTRA",
                      (res == 1 ? "WIN" : (res == 0 ? "LOSS" : "ABERTO")),
                      (res == 1 ? "1.0" : (res == 0 ? "-1.0" : "0")),
                      DoubleToString(preco, _Digits), DoubleToString(sl, _Digits), DoubleToString(tp, _Digits));
         total++;
         continue;
        }

      //--- 2) a zona falhou contra a tendencia => estado INVERTE
      bool rompeu = (dir > 0) ? (preco < zL - InpBufferZonaAtr * atr)
                              : (preco > zH + InpBufferZonaAtr * atr);
      if(rompeu && InpContarInverte)
        {
         if(i <= emOperacao) { Registrar(EST_ESPERA, -1, 0.0); continue; }
         bool   compra = (dir < 0);          // inverso
         double sl, tp, risco;
         if(compra)
           {
            sl = zL - 2.0 * InpBufferZonaAtr * atr;
            risco = preco - sl;
            if(risco <= 0.0) { Registrar(EST_NAO_ENTRA, -1, 0.0); continue; }
            tp = preco + InpRRMinimo * risco;
           }
         else
           {
            sl = zH + 2.0 * InpBufferZonaAtr * atr;
            risco = sl - preco;
            if(risco <= 0.0) { Registrar(EST_NAO_ENTRA, -1, 0.0); continue; }
            tp = preco - InpRRMinimo * risco;
           }
         int res = Simular(r, i, compra, sl, tp, InpMaxBarrasTrade);
         Registrar(EST_INVERTE, res, risco);
         if(res >= 0) emOperacao = i + 11;
         if(csv != INVALID_HANDLE)
            FileWrite(csv, TimeToString(r[i].time), "INVERTE",
                      (res == 1 ? "WIN" : (res == 0 ? "LOSS" : "ABERTO")),
                      (res == 1 ? "1.0" : (res == 0 ? "-1.0" : "0")),
                      DoubleToString(preco, _Digits), DoubleToString(sl, _Digits), DoubleToString(tp, _Digits));
         total++;
         continue;
        }

      //--- 3) estrutura ok, mas preco fora da zona => ESPERA
      Registrar(EST_ESPERA, -1, 0.0);
     }

   if(csv != INVALID_HANDLE) FileClose(csv);

   //--- relatorio
   string cab = StringFormat("%-10s | %7s | %8s | %8s | %9s | %12s",
                             "ESTADO", "SINAIS", "VITORIAS", "ACERTO%", "R MEDIO", "EXPECT.(R)");
   Print("==============================================================");
   PrintFormat("MEDICAO DE DECISAO  %s  %s  RR minimo %.2f",
               _Symbol, EnumToString((ENUM_TIMEFRAMES)_Period), InpRRMinimo);
   PrintFormat("Periodo: %s ate %s  (%d barras)",
               TimeToString(InpDataIni), TimeToString(InpDataFim), n);
   Print("==============================================================");
   Print(cab);
   Print("--------------------------------------------------------------");

   for(int e = 0; e < 4; e++)
     {
      int decididos = g_n[e] - g_e[e];
      if(g_n[e] == 0) continue;
      double acerto = (decididos > 0) ? 100.0 * g_w[e] / (double)decididos : 0.0;
      double rmedio = (decididos > 0) ? g_somaR[e] / (double)decididos : 0.0;
      PrintFormat("%-10s | %7d | %8d | %7.1f%% | %+9.3f | %+12.3f",
                  NomeEstado(e), g_n[e], g_w[e], acerto, rmedio, g_somaR[e]);
     }
   Print("--------------------------------------------------------------");
   Print("EXPECT.(R) = soma de R do estado. Positivo = o estado da dinheiro.");
   Print("ACERTO% conta apenas sinais que chegaram a TP ou SL.");
   PrintFormat("CSV: MQL5\\Files\\%s", InpCsvNome);
   Print("==============================================================");
   Print("");
   PrintFormat("Nesta barra/periodo (%s) %d sinais foram autorizados.", _Symbol, total);
   Print("Compare ENTRA x INVERTE. Um estado negativo por muito tempo nao e ajuste,");
   Print("e falta de vantagem: nesse caso a resposta correta e NAO operar.");
  }
//+------------------------------------------------------------------+
