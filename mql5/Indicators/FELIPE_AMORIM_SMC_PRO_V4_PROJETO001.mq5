//+------------------------------------------------------------------+
//|                          FELIPE_AMORIM_SMC_PRO_V4_PROJETO001.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                                   FELIPE_AMORIM_SMC_PRO_V4.mq5   |
//|   MetaTreidar - Fabiano Correia Pires Monteiro                   |
//|   Passo 1: estrutura VALIDADA | Passo 2: zona + FVG | Passo 3: RR |
//|   V4: codigo organizado, visual Aquario, plano estilo "posicao"  |
//+------------------------------------------------------------------+
#property copyright "MetaTreidar - Fabiano Correia Pires Monteiro"
#property link      "https://www.metatreidar.com.br"
#property version   "4.00"
#property description "Teoria Felipe Amorim: estrutura validada + zona + FVG + MACD + RR minimo."
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   0

#include <MT_Aquario.mqh>

//=== INPUTS ==========================================================
input group "=== 01. ESTRUTURA ==="
input int    InpLookback        = 120;   // Barras analisadas
input int    InpForcaFractal    = 3;     // Barras de cada lado para validar pivo
input bool   InpExigirValidacao = true;  // Pivo so vale se rompeu o pivo anterior (regra Felipe)

input group "=== 02. ZONA E FVG ==="
input double InpMinImpulsoATR   = 1.3;   // Impulso minimo (x ATR) para validar a zona
input bool   InpMostrarFVG      = true;  // Destacar FVG
input double InpFVGMinATR       = 0.25;  // Tamanho minimo do FVG (x ATR)

input group "=== 03. GATILHO ==="
input double InpMinRR           = 2.5;   // Risco/Retorno minimo
input bool   InpFiltrarMACD     = true;  // Exigir MACD (12,26,9) a favor

input group "=== 04. VISUAL ==="
input bool   InpMostrarPainel   = true;  // Painel dos 3 passos
input int    InpPainelX         = 14;    // Painel X
input int    InpPainelY         = 150;   // Painel Y (abaixo do painel do 1o Candle)
input int    InpAlcance         = 14;    // Largura do plano (candles a frente)

input group "=== 05. ALERTAS ==="
input bool   InpAlerta          = true;  // Alerta (popup) quando liberar
input bool   InpPush            = false; // Push no celular

//=== ESTADO ==========================================================
struct SMCEstado
  {
   bool     alta, validado, temFVG, naZona, rrOk, macdOk;
   int      sinal;
   double   atr, topo, fundo, zTopo, zFundo, entry, stop, alvo, rr;
   double   fvgTopo, fvgFundo;
   datetime tTopo, tFundo, tZona, tFvg, tAgora, tFim;
  };

SMCEstado E;
double    BufSinal[], BufRR[];
string    PFX = "FA4_" + IntegerToString(ChartID()) + "_";
int       hATR = INVALID_HANDLE, hMACD = INVALID_HANDLE;
datetime  g_ultAlerta = 0;

//+------------------------------------------------------------------+
//| PASSO 1 - pivos e validacao                                      |
//+------------------------------------------------------------------+
bool AchaPivos(const double &h[], const double &l[], const int look, const int forca, int &ph[], int &pl[])
  {
   ArrayResize(ph, 0);
   ArrayResize(pl, 0);
   for(int i = forca; i < look - forca; i++)
     {
      bool isT = true, isF = true;
      for(int k = 1; k <= forca; k++)
        {
         if(h[i] <= h[i - k] || h[i] < h[i + k]) isT = false;
         if(l[i] >= l[i - k] || l[i] > l[i + k]) isF = false;
        }
      if(isT && ArraySize(ph) < 4)
        {
         int n = ArraySize(ph);
         ArrayResize(ph, n + 1);
         ph[n] = i;
        }
      if(isF && ArraySize(pl) < 4)
        {
         int n = ArraySize(pl);
         ArrayResize(pl, n + 1);
         pl[n] = i;
        }
      if(ArraySize(ph) >= 4 && ArraySize(pl) >= 4)
         break;
     }
   return (ArraySize(ph) > 0 && ArraySize(pl) > 0);
  }

// Fundo (alta) so e valido se depois dele o preco FECHOU acima do topo anterior.
// Topo (baixa) so e valido se depois dele o preco FECHOU abaixo do fundo anterior.
bool PivoValidado(const bool alta, const int idxPivo, const int &ph[], const int &pl[],
                  const double &h[], const double &l[], const double &c[])
  {
   if(alta)
     {
      for(int k = 0; k < ArraySize(ph); k++)
         if(ph[k] > idxPivo)
           {
            for(int j = idxPivo - 1; j >= 0; j--)
               if(c[j] > h[ph[k]])
                  return true;
            return false;
           }
      return false;
     }
   for(int k = 0; k < ArraySize(pl); k++)
      if(pl[k] > idxPivo)
        {
         for(int j = idxPivo - 1; j >= 0; j--)
            if(c[j] < l[pl[k]])
               return true;
         return false;
        }
   return false;
  }

//+------------------------------------------------------------------+
//| PASSO 2 - zona e FVG                                             |
//+------------------------------------------------------------------+
int AchaZona(const double &h[], const double &l[], const double &o[], const double &c[],
             const int idxPivo, const bool alta)
  {
   double minImp = E.atr * InpMinImpulsoATR;
   int idx = -1;
   if(alta)
     {
      for(int i = idxPivo; i >= 2; i--)
         if(h[i - 1] - l[i] >= minImp && c[i - 1] > o[i - 1])
           { idx = i; break; }
      if(idx < 0) idx = idxPivo;
      E.zTopo = h[idx];
      E.zFundo = l[idx];
     }
   else
     {
      for(int i = idxPivo; i >= 2; i--)
         if(h[i] - l[i - 1] >= minImp && c[i - 1] < o[i - 1])
           { idx = i; break; }
      if(idx < 0) idx = idxPivo;
      E.zTopo = h[idx];
      E.zFundo = l[idx];
     }
   return idx;
  }

void AchaFVG(const double &h[], const double &l[], const datetime &t[], const int look)
  {
   E.temFVG = false;
   if(!InpMostrarFVG)
      return;
   double minGap = E.atr * InpFVGMinATR;
   for(int i = 1; i < look - 3; i++)
     {
      if(E.alta && l[i] > h[i + 2] && (l[i] - h[i + 2]) >= minGap)
        {
         E.fvgTopo = l[i]; E.fvgFundo = h[i + 2]; E.tFvg = t[i + 2]; E.temFVG = true;
         return;
        }
      if(!E.alta && h[i] < l[i + 2] && (l[i + 2] - h[i]) >= minGap)
        {
         E.fvgTopo = l[i + 2]; E.fvgFundo = h[i]; E.tFvg = t[i + 2]; E.temFVG = true;
         return;
        }
     }
  }

//+------------------------------------------------------------------+
//| DESENHO                                                          |
//+------------------------------------------------------------------+
void DesenhaEstrutura()
  {
   string mk = E.validado ? "  ✔ validado" : "  ✖ sem rompimento";
   AQ_Lin(PFX + "TOPO", E.tTopo, E.topo, E.tFim, E.topo, AQ_BLUE, STYLE_DOT, 1);
   AQ_Txt(PFX + "TOPO_T", E.tTopo, E.topo, "TOPO " + DoubleToString(E.topo, _Digits) + (E.alta ? "  (alvo)" : mk), AQ_BLUE, ANCHOR_LEFT_LOWER, 8);
   AQ_Lin(PFX + "FUNDO", E.tFundo, E.fundo, E.tFim, E.fundo, AQ_GOLD, STYLE_DOT, 1);
   AQ_Txt(PFX + "FUNDO_T", E.tFundo, E.fundo, "FUNDO " + DoubleToString(E.fundo, _Digits) + (E.alta ? mk : "  (alvo)"), AQ_GOLD, ANCHOR_LEFT_UPPER, 8);
  }

void DesenhaZona()
  {
   color c    = E.alta ? AQ_UP : AQ_DN;
   color tint = E.alta ? AQ_UP_T : AQ_DN_T;
   AQ_Ret(PFX + "Z", E.tZona, E.zTopo, E.tFim, E.zFundo, tint, true);
   AQ_Lin(PFX + "ZT", E.tZona, E.zTopo,  E.tFim, E.zTopo,  c, STYLE_SOLID, 1);
   AQ_Lin(PFX + "ZB", E.tZona, E.zFundo, E.tFim, E.zFundo, c, STYLE_SOLID, 1);
   AQ_Txt(PFX + "ZL", E.tZona, E.zTopo, E.alta ? " DEMANDA" : " OFERTA", c, ANCHOR_LEFT_LOWER, 8);
  }

void DesenhaFVG()
  {
   AQ_Apaga(PFX + "FVG");
   if(!E.temFVG)
      return;
   AQ_Ret(PFX + "FVG_F", E.tFvg, E.fvgTopo, E.tFim, E.fvgFundo, AQ_CYAN_T, true);
   AQ_Ret(PFX + "FVG_B", E.tFvg, E.fvgTopo, E.tFim, E.fvgFundo, AQ_CYAN, false, STYLE_DOT, 1);
   AQ_Txt(PFX + "FVG_T", E.tFvg, E.fvgTopo, " FVG", AQ_CYAN, ANCHOR_LEFT_LOWER, 7);
  }

// Plano no estilo "ferramenta de posicao": caixa de risco (vermelha) e de retorno (verde)
void DesenhaPlano()
  {
   datetime t1 = E.tAgora;
   datetime t2 = E.tFim;
   color cE   = E.rrOk ? AQ_GOLD : AQ_MUT;
   color cSL  = E.rrOk ? AQ_DN   : AQ_MUT;
   color cAL  = E.rrOk ? AQ_UP   : AQ_MUT;
   AQ_Ret(PFX + "RW", t1, E.entry, t2, E.alvo, E.rrOk ? AQ_UP_T : AQ_PANEL, true);
   AQ_Ret(PFX + "RK", t1, E.entry, t2, E.stop, E.rrOk ? AQ_DN_T : AQ_PANEL, true);
   AQ_Lin(PFX + "ENT", t1, E.entry, t2, E.entry, cE,  STYLE_SOLID, 2);
   AQ_Lin(PFX + "STP", t1, E.stop,  t2, E.stop,  cSL, STYLE_DASH,  1);
   AQ_Lin(PFX + "ALV", t1, E.alvo,  t2, E.alvo,  cAL, STYLE_SOLID, 1);
   AQ_Txt(PFX + "ENT_T", t2, E.entry, "  ENTRADA " + DoubleToString(E.entry, _Digits), cE, ANCHOR_LEFT, 8);
   AQ_Txt(PFX + "STP_T", t2, E.stop,  "  STOP " + DoubleToString(E.stop, _Digits), cSL, ANCHOR_LEFT, 8);
   AQ_Txt(PFX + "ALV_T", t2, E.alvo,
          StringFormat("  ALVO %s  RR %.1f:1%s", DoubleToString(E.alvo, _Digits), E.rr, E.rrOk ? "" : "  (bloqueado)"), cAL, ANCHOR_LEFT, 8);
  }

void DesenhaPainel()
  {
   if(!InpMostrarPainel)
      return;
   int x = InpPainelX, y = InpPainelY;
   color cT = E.alta ? AQ_UP : AQ_DN;
   AQ_Card(PFX + "PB", x, y, 330, 124, AQ_BG, AQ_BORDER);
   AQ_Card(PFX + "PT", x, y, 330, 3, cT, cT);
   AQ_Label(PFX + "P0", x + 10, y + 9, "FELIPE AMORIM  |  SMC PRO V4", AQ_GOLD, 9);

   string s1 = StringFormat("1  ESTRUTURA  %s  %s", E.alta ? "ALTA (so compra)" : "BAIXA (so venda)",
                            E.validado ? "✔ validada" : "✖ nao validada");
   string s2 = StringFormat("2  ZONA  %s%s  %s", E.alta ? "demanda" : "oferta", E.temFVG ? " + FVG" : "",
                            E.naZona ? "[PRECO NA ZONA]" : "[aguardando retorno]");
   string s3 = StringFormat("3  RR %.1f:1 %s %.1f   MACD %s", E.rr, E.rrOk ? ">=" : "<", InpMinRR,
                            InpFiltrarMACD ? (E.macdOk ? "OK" : "aguarda") : "off");
   AQ_Label(PFX + "P1", x + 10, y + 28, s1, (E.validado || !InpExigirValidacao) ? cT : AQ_ORANGE, 8);
   AQ_Label(PFX + "P2", x + 10, y + 44, s2, E.naZona ? AQ_CYAN : AQ_MUT, 8);
   AQ_Label(PFX + "P3", x + 10, y + 60, s3, E.rrOk ? AQ_UP : AQ_ORANGE, 8);

   string ver;
   color cv;
   if(E.sinal == 1)       { ver = "COMPRA LIBERADA - 3 passos OK"; cv = AQ_UP; }
   else if(E.sinal == -1) { ver = "VENDA LIBERADA - 3 passos OK";  cv = AQ_DN; }
   else if(InpExigirValidacao && !E.validado) { ver = "AGUARDE - estrutura ainda nao validada"; cv = AQ_ORANGE; }
   else if(!E.rrOk)       { ver = StringFormat("NAO ENTRAR - RR abaixo de %.1f", InpMinRR); cv = AQ_ORANGE; }
   else                   { ver = "AGUARDANDO RETORNO NA ZONA + REJEICAO"; cv = AQ_GOLD; }
   AQ_Card(PFX + "PV", x + 8, y + 86, 314, 26, AQ_Mix(cv, 0.22), cv);
   AQ_Label(PFX + "P4", x + 16, y + 92, ver, cv, 8);
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0, BufSinal, INDICATOR_CALCULATIONS);
   SetIndexBuffer(1, BufRR,    INDICATOR_CALCULATIONS);
   IndicatorSetString(INDICATOR_SHORTNAME, "FELIPE_AMORIM_SMC_PRO_V4");
   hATR  = iATR(_Symbol, _Period, 14);
   hMACD = iMACD(_Symbol, _Period, 12, 26, 9, PRICE_CLOSE);
   if(hATR == INVALID_HANDLE || hMACD == INVALID_HANDLE)
      return INIT_FAILED;
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   if(hATR  != INVALID_HANDLE) IndicatorRelease(hATR);
   if(hMACD != INVALID_HANDLE) IndicatorRelease(hMACD);
   AQ_Apaga(PFX);
   ChartRedraw();
  }

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
  {
   int look = MathMax(40, InpLookback);
   if(rates_total < look + 10)
      return 0;
   static datetime ult = 0;
   if(prev_calculated > 0 && TimeCurrent() == ult)
      return rates_total;
   ult = TimeCurrent();
   if(prev_calculated == 0)
     {
      ArrayInitialize(BufSinal, 0.0);
      ArrayInitialize(BufRR, 0.0);
     }

   double h[], l[], o[], c[], atr[], mm[], ms[];
   datetime t[];
   ArraySetAsSeries(h, true);  ArraySetAsSeries(l, true);
   ArraySetAsSeries(o, true);  ArraySetAsSeries(c, true);
   ArraySetAsSeries(t, true);  ArraySetAsSeries(atr, true);
   ArraySetAsSeries(mm, true); ArraySetAsSeries(ms, true);
   if(CopyHigh(_Symbol, _Period, 0, look, h)  < look) return 0;
   if(CopyLow(_Symbol, _Period, 0, look, l)   < look) return 0;
   if(CopyOpen(_Symbol, _Period, 0, look, o)  < look) return 0;
   if(CopyClose(_Symbol, _Period, 0, look, c) < look) return 0;
   if(CopyTime(_Symbol, _Period, 0, look, t)  < look) return 0;
   if(CopyBuffer(hATR, 0, 0, 5, atr)  < 5) return 0;
   if(CopyBuffer(hMACD, 0, 0, 5, mm)  < 5) return 0;
   if(CopyBuffer(hMACD, 1, 0, 5, ms)  < 5) return 0;

   ZeroMemory(E);
   E.atr = MathMax(_Point, atr[0]);

   //--- PASSO 1
   int ph[], pl[];
   if(!AchaPivos(h, l, look, InpForcaFractal, ph, pl))
      return rates_total;
   int iT = ph[0], iF = pl[0];
   E.topo  = h[iT];  E.tTopo  = t[iT];
   E.fundo = l[iF];  E.tFundo = t[iF];
   E.alta = (c[0] > E.fundo && (iF > iT || c[0] > E.topo));
   if(c[0] < E.fundo) E.alta = false;
   if(c[0] > E.topo)  E.alta = true;
   E.validado = PivoValidado(E.alta, E.alta ? iF : iT, ph, pl, h, l, c);

   int ps = PeriodSeconds(_Period);
   E.tAgora = t[0];
   E.tFim   = t[0] + ps * InpAlcance;

   //--- PASSO 2
   int iZ = AchaZona(h, l, o, c, E.alta ? iF : iT, E.alta);
   E.tZona = t[iZ];
   AchaFVG(h, l, t, look);

   //--- PASSO 3
   double pad = E.atr * 0.15;
   if(E.alta)
     {
      E.entry = E.zTopo;
      E.stop  = E.zFundo - pad;
      E.alvo  = E.topo;
      E.rr    = MathMax(0.0, E.topo - E.entry) / MathMax(_Point, E.entry - E.stop);
     }
   else
     {
      E.entry = E.zFundo;
      E.stop  = E.zTopo + pad;
      E.alvo  = E.fundo;
      E.rr    = MathMax(0.0, E.entry - E.fundo) / MathMax(_Point, E.stop - E.entry);
     }
   E.rrOk = (E.rr >= InpMinRR);

   double hist0 = mm[0] - ms[0], hist1 = mm[1] - ms[1];
   E.macdOk = true;
   if(InpFiltrarMACD)
      E.macdOk = E.alta ? (hist0 > hist1 && mm[0] > ms[0]) : (hist0 < hist1 && mm[0] < ms[0]);

   E.naZona = E.alta ? (l[0] <= E.zTopo && c[0] >= E.zFundo) : (h[0] >= E.zFundo && c[0] <= E.zTopo);
   bool okEstr = (!InpExigirValidacao || E.validado);
   E.sinal = (E.naZona && E.rrOk && E.macdOk && okEstr) ? (E.alta ? 1 : -1) : 0;

   BufSinal[rates_total - 1] = (double)E.sinal;
   BufRR[rates_total - 1]    = E.rr;

   //--- desenho
   DesenhaEstrutura();
   DesenhaZona();
   DesenhaFVG();
   DesenhaPlano();
   DesenhaPainel();

   if(InpAlerta && E.sinal != 0 && t[0] != g_ultAlerta)
     {
      g_ultAlerta = t[0];
      string m = StringFormat("%s %s: SMC %s LIBERADA (RR %.1f)", _Symbol, EnumToString(_Period), E.sinal > 0 ? "COMPRA" : "VENDA", E.rr);
      Alert(m);
      if(InpPush)
         SendNotification(m);
     }

   ChartRedraw();
   return rates_total;
  }
//+------------------------------------------------------------------+