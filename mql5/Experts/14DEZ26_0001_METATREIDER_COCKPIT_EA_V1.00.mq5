//+------------------------------------------------------------------+
//|                                    METATREIDER_COCKPIT_EA_V1.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
//+------------------------------------------------------------------+
//|                                   METATREIDAR_COCKPIT_EA_V1.mq5  |
//|         MetaTreidar.com.br // Super Painel + Gestao de Ordens    |
//|   SMC/FVG + Matrioshka + AL_MA + Projecao 5/10/15m + Execucao    |
//+------------------------------------------------------------------+
#property copyright "MetaTreidar.com.br - Fabiano Correia Pires Monteiro"
#property link      "https://www.metatreidar.com.br"
#property version   "1.00"

#include <Trade\Trade.mqh>
CTrade trade;

//--- Inputs
input group "=== 01. GESTAO DE RISCO E EXECUCAO ==="
input double           InpLote          = 0.01;               // Lote Padrao
input double           InpMultSL_ATR    = 1.5;                // Distancia SL (x ATR)
input double           InpMultTP_ATR    = 3.0;                // Distancia TP (x ATR)
input ulong            InpMagic         = 20260515;           // Magic Number MetaTreidar
input bool             InpGerenciarTodas= true;               // Botoes gerenciam todas ordens do ativo (mesmo manuais/outros EAs)

input group "=== 02. CALIBRACAO DOS MOTORES ==="
input int              InpSwingBars     = 45;                 // Barras Estrutura SMC
input double           InpMinRR         = 2.5;                // Risco/Retorno minimo SMC
input int              InpJanelaVel     = 15;                 // Segundos para velocidade (5/10/15m)

input group "=== 03. POSICAO DO PAINEL ==="
input ENUM_BASE_CORNER InpCanto         = CORNER_RIGHT_LOWER; // Canto inferior direito
input int              InpX             = 495;                // Distancia X da borda direita
input int              InpY             = 15;                 // Distancia Y da borda inferior
input color            InpBgColor       = C'11,16,28';        // Fundo escuro cockpit

//--- Estados dos Botoes Visuais
bool g_showSMC  = true;
bool g_showFVG  = true;
bool g_showProj = true;

//--- Handles Persistentes
int hAlma, hEma50, hATR, hMACD;
int hEma20_M1, hEma50_M1, hEma20_M5, hEma50_M5, hEma20_M15, hEma50_M15, hEma20_H1, hEma50_H1;

//--- Memoria de Velocidade
double g_spreadM1_ant = 0, g_spreadM5_ant = 0, g_spreadM15_ant = 0;
double g_velM1 = 0, g_velM5 = 0, g_velM15 = 0;
ulong  g_lastVelMs = 0;

string PFX = "MT_CKP_" + IntegerToString(ChartID()) + "_";

//+------------------------------------------------------------------+
//| Leitura Segura de Buffer                                         |
//+------------------------------------------------------------------+
double GetVal(int handle, int bufIdx=0, int shift=0)
  {
   if(handle == INVALID_HANDLE) return 0.0;
   double b[2];
   int c = CopyBuffer(handle, bufIdx, shift, 2, b);
   if(c <= 0) return 0.0;
   return (c == 2 && b[1] > 0.0 && b[1] != EMPTY_VALUE) ? b[1] : b[0];
  }

string TimerCandle(ENUM_TIMEFRAMES tf)
  {
   datetime t0 = iTime(_Symbol, tf, 0);
   int rest = (int)((t0 + PeriodSeconds(tf)) - TimeCurrent());
   if(rest < 0) rest = 0;
   return StringFormat("%02d:%02d", rest / 60, rest % 60);
  }

double CalcForcaCompraPct()
  {
   double o = iOpen(_Symbol, _Period, 0);
   double h = iHigh(_Symbol, _Period, 0);
   double l = iLow(_Symbol, _Period, 0);
   double c = iClose(_Symbol, _Period, 0);
   double rng = MathMax(_Point, h - l);
   double pc  = (c - o) / rng;
   double clv = ((c - l) - (h - c)) / rng;
   double fc  = 50.0 + pc * 30.0 + clv * 20.0;
   return MathMax(5.0, MathMin(95.0, fc));
  }

//+------------------------------------------------------------------+
//| Funcoes de Desenho                                               |
//+------------------------------------------------------------------+
void SetRect(string id, datetime t1, double p1, datetime t2, double p2, color cor, bool fill)
  {
   string nm = PFX + id;
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t1);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p1);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, cor);
   ObjectSetInteger(0, nm, OBJPROP_FILL, fill);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
  }

void SetTrend(string id, datetime t1, double p1, datetime t2, double p2, color cor, ENUM_LINE_STYLE st, int w)
  {
   string nm = PFX + id;
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_TREND, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t1);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p1);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, st);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, w);
   ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
  }

void SetText(string id, datetime t, double p, string txt, color cor)
  {
   string nm = PFX + id;
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_TEXT, 0, t, p);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, cor);
   ObjectSetString(0, nm, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_LEFT);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
  }

void CriarBotao(string id, int xDist, int yDist, int w, int h, string txt, color bgCol)
  {
   string nm = PFX + id;
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, InpCanto);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, xDist);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, yDist);
   ObjectSetInteger(0, nm, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nm, OBJPROP_YSIZE, h);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bgCol);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clrWhite);
   ObjectSetString(0, nm, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, nm, OBJPROP_BORDER_COLOR, clrDimGray);
   ObjectSetInteger(0, nm, OBJPROP_STATE, false);
  }

//+------------------------------------------------------------------+
//| Funcoes de Execucao e Gestao de Ordens                           |
//+------------------------------------------------------------------+
bool PodeGerenciarPosicao(ulong ticket)
  {
   if(!PositionSelectByTicket(ticket)) return false;
   if(PositionGetString(POSITION_SYMBOL) != _Symbol) return false;
   if(InpGerenciarTodas) return true;
   return (PositionGetInteger(POSITION_MAGIC) == (long)InpMagic);
  }

void AbrirOrdem(ENUM_ORDER_TYPE tipo)
  {
   double atr = MathMax(_Point * 10, GetVal(hATR));
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   trade.SetExpertMagicNumber(InpMagic);

   if(tipo == ORDER_TYPE_BUY)
     {
      double sl = NormalizeDouble(ask - atr * InpMultSL_ATR, digits);
      double tp = NormalizeDouble(ask + atr * InpMultTP_ATR, digits);
      trade.Buy(InpLote, _Symbol, ask, sl, tp, "MetaTreidar Cockpit");
     }
   else if(tipo == ORDER_TYPE_SELL)
     {
      double sl = NormalizeDouble(bid + atr * InpMultSL_ATR, digits);
      double tp = NormalizeDouble(bid - atr * InpMultTP_ATR, digits);
      trade.Sell(InpLote, _Symbol, bid, sl, tp, "MetaTreidar Cockpit");
     }
  }

void AplicarBreakeven()
  {
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double spreadPts = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID));

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(!PodeGerenciarPosicao(tk)) continue;

      double openP = PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL = PositionGetDouble(POSITION_SL);
      double curTP = PositionGetDouble(POSITION_TP);
      long   type  = PositionGetInteger(POSITION_TYPE);
      double profit= PositionGetDouble(POSITION_PROFIT);

      if(profit <= 0.0) continue;

      if(type == POSITION_TYPE_BUY)
        {
         double novoSL = NormalizeDouble(openP + spreadPts * 0.5, digits);
         if(curSL < novoSL) trade.PositionModify(tk, novoSL, curTP);
        }
      else if(type == POSITION_TYPE_SELL)
        {
         double novoSL = NormalizeDouble(openP - spreadPts * 0.5, digits);
         if(curSL == 0.0 || curSL > novoSL) trade.PositionModify(tk, novoSL, curTP);
        }
     }
  }

void AplicarTrailingALMA()
  {
   double alma = GetVal(hAlma);
   if(alma <= 0.0) return;
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(!PodeGerenciarPosicao(tk)) continue;

      double curSL = PositionGetDouble(POSITION_SL);
      double curTP = PositionGetDouble(POSITION_TP);
      long   type  = PositionGetInteger(POSITION_TYPE);

      if(type == POSITION_TYPE_BUY && bid > alma)
        {
         double novoSL = NormalizeDouble(alma, digits);
         if(novoSL > curSL) trade.PositionModify(tk, novoSL, curTP);
        }
      else if(type == POSITION_TYPE_SELL && ask < alma)
        {
         double novoSL = NormalizeDouble(alma, digits);
         if(curSL == 0.0 || novoSL < curSL) trade.PositionModify(tk, novoSL, curTP);
        }
     }
  }

void FecharPosicoes(bool apenasLucro)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(!PodeGerenciarPosicao(tk)) continue;
      double profit = PositionGetDouble(POSITION_PROFIT);
      if(apenasLucro && profit <= 0.0) continue;
      trade.PositionClose(tk);
     }
  }

void ResumoPosicoes(int &qtd, double &lucroTotal, double &loteTotal)
  {
   qtd = 0; lucroTotal = 0.0; loteTotal = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(!PodeGerenciarPosicao(tk)) continue;
      qtd++;
      lucroTotal += PositionGetDouble(POSITION_PROFIT);
      loteTotal  += PositionGetDouble(POSITION_VOLUME);
     }
  }

//+------------------------------------------------------------------+
//| OnInit / OnDeinit                                                |
//+------------------------------------------------------------------+
int OnInit()
  {
   hAlma      = iMA(_Symbol, _Period, 21, 0, MODE_EMA, PRICE_CLOSE);
   hEma50     = iMA(_Symbol, _Period, 50, 0, MODE_EMA, PRICE_CLOSE);
   hATR       = iATR(_Symbol, _Period, 14);
   hMACD      = iMACD(_Symbol, _Period, 12, 26, 9, PRICE_CLOSE);

   hEma20_M1  = iMA(_Symbol, PERIOD_M1,  20, 0, MODE_EMA, PRICE_CLOSE);
   hEma50_M1  = iMA(_Symbol, PERIOD_M1,  50, 0, MODE_EMA, PRICE_CLOSE);
   hEma20_M5  = iMA(_Symbol, PERIOD_M5,  20, 0, MODE_EMA, PRICE_CLOSE);
   hEma50_M5  = iMA(_Symbol, PERIOD_M5,  50, 0, MODE_EMA, PRICE_CLOSE);
   hEma20_M15 = iMA(_Symbol, PERIOD_M15, 20, 0, MODE_EMA, PRICE_CLOSE);
   hEma50_M15 = iMA(_Symbol, PERIOD_M15, 50, 0, MODE_EMA, PRICE_CLOSE);
   hEma20_H1  = iMA(_Symbol, PERIOD_H1,  20, 0, MODE_EMA, PRICE_CLOSE);
   hEma50_H1  = iMA(_Symbol, PERIOD_H1,  50, 0, MODE_EMA, PRICE_CLOSE);

   EventSetMillisecondTimer(500);
   ProcessarCockpit();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   IndicatorRelease(hAlma); IndicatorRelease(hEma50); IndicatorRelease(hATR); IndicatorRelease(hMACD);
   IndicatorRelease(hEma20_M1); IndicatorRelease(hEma50_M1);
   IndicatorRelease(hEma20_M5); IndicatorRelease(hEma50_M5);
   IndicatorRelease(hEma20_M15);IndicatorRelease(hEma50_M15);
   IndicatorRelease(hEma20_H1); IndicatorRelease(hEma50_H1);
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
  }

void OnTick()  { ProcessarCockpit(); }
void OnTimer() { ProcessarCockpit(); ChartRedraw(); }

//+------------------------------------------------------------------+
//| Atualiza Velocidade de Espaco-Tempo (5m, 10m, 15m)               |
//+------------------------------------------------------------------+
void AtualizarVelocidade()
  {
   ulong agora = GetTickCount64();
   ulong janMs = (ulong)MathMax(5, InpJanelaVel) * 1000;
   if(g_lastVelMs != 0 && (agora - g_lastVelMs) < janMs) return;

   double dtMin = (g_lastVelMs > 0) ? MathMax(0.08, (double)(agora - g_lastVelMs) / 60000.0) : 0.25;

   double v20_1 = GetVal(hEma20_M1), v50_1 = GetVal(hEma50_M1);
   double v20_5 = GetVal(hEma20_M5), v50_5 = GetVal(hEma50_M5);
   double v20_15= GetVal(hEma20_M15),v50_15= GetVal(hEma50_M15);

   if(v20_1 > 0 && v50_1 > 0)
     {
      double spM1 = (v20_1 - v50_1) / _Point;
      if(g_spreadM1_ant != 0) g_velM1 = (spM1 - g_spreadM1_ant) / dtMin;
      g_spreadM1_ant = spM1;
     }
   if(v20_5 > 0 && v50_5 > 0)
     {
      double spM5 = (v20_5 - v50_5) / _Point;
      if(g_spreadM5_ant != 0) g_velM5 = (spM5 - g_spreadM5_ant) / dtMin;
      g_spreadM5_ant = spM5;
     }
   if(v20_15 > 0 && v50_15 > 0)
     {
      double spM15 = (v20_15 - v50_15) / _Point;
      if(g_spreadM15_ant != 0) g_velM15 = (spM15 - g_spreadM15_ant) / dtMin;
      g_spreadM15_ant = spM15;
     }

   g_lastVelMs = agora;
  }

//+------------------------------------------------------------------+
//| Processa Analise, Projecao e Desenha Super Painel + Gestao       |
//+------------------------------------------------------------------+
void ProcessarCockpit()
  {
   AtualizarVelocidade();

   int look = InpSwingBars;
   double h[], l[], o[], c[];
   datetime t[];
   ArraySetAsSeries(h, true); ArraySetAsSeries(l, true);
   ArraySetAsSeries(o, true); ArraySetAsSeries(c, true);
   ArraySetAsSeries(t, true);

   if(CopyHigh(_Symbol, _Period, 0, look, h) <= 0) return;
   if(CopyLow(_Symbol, _Period, 0, look, l)  <= 0) return;
   if(CopyOpen(_Symbol, _Period, 0, look, o) <= 0) return;
   if(CopyClose(_Symbol, _Period, 0, look, c)<= 0) return;
   if(CopyTime(_Symbol, _Period, 0, look, t) <= 0) return;

   double atrAtual = MathMax(_Point, GetVal(hATR));
   double preco    = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double alma     = GetVal(hAlma);
   if(alma <= 0.0) alma = preco;

   //--- 1. Estrutura SMC
   int idxT = -1, idxF = -1;
   for(int i = 3; i < look - 3; i++)
     {
      if(idxT < 0 && h[i] > h[i-1] && h[i] > h[i-2] && h[i] >= h[i+1] && h[i] >= h[i+2]) idxT = i;
      if(idxF < 0 && l[i] < l[i-1] && l[i] < l[i-2] && l[i] <= l[i+1] && l[i] <= l[i+2]) idxF = i;
      if(idxT >= 0 && idxF >= 0) break;
     }
   if(idxT < 0) idxT = 3;
   if(idxF < 0) idxF = 3;

   double topoEst  = h[idxT];
   double fundoEst = l[idxF];
   bool smcAlta    = (preco > fundoEst && (idxF > idxT || preco > topoEst));
   if(preco < fundoEst) smcAlta = false;

   datetime tFim = t[0] + PeriodSeconds(_Period) * 15;

   ObjectsDeleteAll(0, PFX + "SMC_");
   double zTop = 0, zBot = 0, rr = 0;
   if(smcAlta)
     {
      zTop = MathMax(o[idxF], h[idxF]); zBot = l[idxF];
      double stop = zBot - atrAtual * 0.15;
      rr = (topoEst - zTop) / MathMax(_Point, zTop - stop);
      if(g_showSMC)
        {
         SetRect("SMC_ZONA", t[idxF], zTop, tFim, zBot, C'22,163,74', true);
         SetTrend("SMC_ALVO", t[idxT], topoEst, tFim, topoEst, clrDodgerBlue, STYLE_DASH, 1);
         SetText("SMC_TXT_A", tFim, topoEst, StringFormat(" ALVO SMC (RR %.1f:1)", rr), clrDodgerBlue);
        }
     }
   else
     {
      zTop = h[idxT]; zBot = MathMin(o[idxT], l[idxT]);
      double stop = zTop + atrAtual * 0.15;
      rr = (zBot - fundoEst) / MathMax(_Point, stop - zBot);
      if(g_showSMC)
        {
         SetRect("SMC_ZONA", t[idxT], zTop, tFim, zBot, C'220,38,38', true);
         SetTrend("SMC_ALVO", t[idxF], fundoEst, tFim, fundoEst, clrTomato, STYLE_DASH, 1);
         SetText("SMC_TXT_A", tFim, fundoEst, StringFormat(" ALVO SMC (RR %.1f:1)", rr), clrTomato);
        }
     }

   //--- 2. FVG
   ObjectsDeleteAll(0, PFX + "FVG_");
   bool temFVG = false;
   for(int i = 1; i < look - 3; i++)
     {
      if(smcAlta && l[i] > h[i+2] && (l[i] - h[i+2]) >= atrAtual * 0.25)
        {
         temFVG = true;
         if(g_showFVG) SetRect("FVG_BOX", t[i+2], l[i], tFim, h[i+2], clrDeepSkyBlue, false);
         break;
        }
      if(!smcAlta && h[i] < l[i+2] && (l[i+2] - h[i]) >= atrAtual * 0.25)
        {
         temFVG = true;
         if(g_showFVG) SetRect("FVG_BOX", t[i+2], l[i+2], tFim, h[i], clrDeepSkyBlue, false);
         break;
        }
     }

   //--- 3. Votacao e Projecao 5 / 10 / 15m
   double fc = CalcForcaCompraPct();
   double m0 = GetVal(hMACD, 0, 0) - GetVal(hMACD, 1, 0);
   double m1 = GetVal(hMACD, 0, 1) - GetVal(hMACD, 1, 1);
   bool h1Alta = (GetVal(hEma20_H1) > GetVal(hEma50_H1));

   int vAlta = 0, vBaixa = 0;
   if(smcAlta) vAlta++; else vBaixa++;
   if(preco > alma) vAlta++; else vBaixa++;
   if(fc >= 60.0) vAlta++; else if(fc <= 40.0) vBaixa++;
   if(m0 > m1) vAlta++; else vBaixa++;
   if(h1Alta) vAlta++; else vBaixa++;

   double ritmoBase = (g_velM1 * 0.4) + (g_velM5 * 0.6);
   if(MathAbs(ritmoBase) < 1.0)
      ritmoBase = ((fc - 50.0) / 50.0) * (atrAtual / _Point) * 0.08;

   double d5  = ritmoBase * 5.0;
   double d10 = ritmoBase * 10.0;
   double d15 = ritmoBase * 15.0;
   double p5  = preco + d5  * _Point;
   double p10 = preco + d10 * _Point;
   double p15 = preco + d15 * _Point;

   ObjectsDeleteAll(0, PFX + "PRJ_");
   if(g_showProj)
     {
      SetTrend("PRJ_L5",  t[0], p5,  t[0] + 300, p5,  clrAqua, STYLE_DOT, 1);
      SetText("PRJ_T5",   t[0] + 300, p5,  StringFormat(" +5m: %." + IntegerToString(_Digits) + "f", p5), clrAqua);
      SetTrend("PRJ_L15", t[0], p15, t[0] + 900, p15, clrGold, STYLE_DASH, 1);
      SetText("PRJ_T15",  t[0] + 900, p15, StringFormat(" +15m: %." + IntegerToString(_Digits) + "f", p15), clrGold);
     }

   //--- 4. Painel Cockpit (Altura 335px - zero sobreposicao com botoes)
   int alt = 335, larg = 480;
   bool isLower = (InpCanto == CORNER_LEFT_LOWER || InpCanto == CORNER_RIGHT_LOWER);

   string bg = PFX + "BG";
   if(ObjectFind(0, bg) < 0) ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, InpCanto);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, InpX);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, isLower ? (InpY + alt) : InpY);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, larg);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, alt);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, InpBgColor);
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, clrDeepSkyBlue);

   int qtdOrd = 0; double lucroOrd = 0.0, loteOrd = 0.0;
   ResumoPosicoes(qtdOrd, lucroOrd, loteOrd);

   string linhas[11];
   color  cL[11];

   linhas[0]  = "METATREIDAR // COCKPIT & GESTAO DE ORDENS (5-10-15m)";
   cL[0]      = clrDeepSkyBlue;

   linhas[1]  = StringFormat("PLACAR: ALTA %d x %d BAIXA | Candle: C%.0f%% / V%.0f%%",
                             vAlta, vBaixa, fc, 100.0 - fc);
   cL[1]      = (vAlta >= 4) ? clrLime : ((vBaixa >= 4) ? clrTomato : clrGold);

   linhas[2]  = StringFormat("1. SMC Felipe: %s | RR Alvo: %.1f:1 (%s) %s",
                             smcAlta ? "ALTA" : "BAIXA", rr, (rr >= InpMinRR ? "OK" : "<2.5"),
                             temFVG ? "+ FVG" : "");
   cL[2]      = smcAlta ? clrLimeGreen : clrTomato;

   linhas[3]  = StringFormat("2. Guia AL_MA: Preco %s (Dist: %.0f pts) | H1: %s",
                             (preco > alma ? "ACIMA" : "ABAIXO"), MathAbs(preco - alma)/_Point,
                             h1Alta ? "ALTA" : "BAIXA");
   cL[3]      = (preco > alma) ? clrLimeGreen : clrTomato;

   linhas[4]  = StringFormat("3. MACD: %s | Fecha M15: %s | H1: %s",
                             (m0 > m1 ? "GANHANDO FORCA" : "PRESSAO VENDA"),
                             TimerCandle(PERIOD_M15), TimerCandle(PERIOD_H1));
   cL[4]      = (m0 > m1) ? clrAqua : clrOrange;

   linhas[5]  = StringFormat("PROJ +05m: %." + IntegerToString(_Digits) + "f (%+.0fpt) | +10m: %+.0fpt", p5, d5, d10);
   cL[5]      = (d5 >= 0) ? clrLime : clrTomato;

   linhas[6]  = StringFormat("PROJ +15m: %." + IntegerToString(_Digits) + "f (%+.0fpt)", p15, d15);
   cL[6]      = (d15 >= 0) ? clrLime : clrTomato;

   if(vAlta >= 4 && preco > alma)
      { linhas[7] = "VEREDITO: COMPRA ALINHADA - Proteja SL abaixo da AL_MA."; cL[7] = clrLime; }
   else if(vBaixa >= 4 && preco < alma)
      { linhas[7] = "VEREDITO: QUEDA DOMINANTE - Evite comprar no escuro."; cL[7] = clrTomato; }
   else
      { linhas[7] = "VEREDITO: TRANSICAO / ZONA DE RETESTE - Aguardar sinal."; cL[7] = clrGold; }

   linhas[8]  = "--------------------------------------------------------";
   cL[8]      = clrSlateGray;

   linhas[9]  = StringFormat("CARTEIRA ATIVA: %d ordem(ns) | Lote: %.2f | P/L: %+.2f USD",
                             qtdOrd, loteOrd, lucroOrd);
   cL[9]      = (lucroOrd > 0) ? clrLime : ((lucroOrd < 0) ? clrTomato : clrSilver);

   linhas[10] = "CONTROLES VISUAIS & GESTAO DE TRADE:";
   cL[10]     = clrSilver;

   for(int i = 0; i < 11; i++)
     {
      string nm = PFX + "TXT_" + IntegerToString(i);
      if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, nm, OBJPROP_CORNER, InpCanto);
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, InpX - 12);
      int yTop = isLower ? (InpY + alt - 10 - (i * 19)) : (InpY + 10 + (i * 19));
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, yTop);
      ObjectSetString(0, nm, OBJPROP_TEXT, linhas[i]);
      ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, cL[i]);
     }

   //--- Fileira 1 de Botoes (Camadas Visuais)
   int yBtn1 = isLower ? (InpY + 105) : (InpY + alt - 105);
   CriarBotao("BTN_SMC",  InpX - 12,       yBtn1, 148, 22, "Zonas SMC" + (g_showSMC ? " [ON]" : " [OFF]"),   g_showSMC ? C'20,90,140' : C'55,65,81');
   CriarBotao("BTN_FVG",  InpX - 12 - 154, yBtn1, 148, 22, "FVG" + (g_showFVG ? " [ON]" : " [OFF]"),         g_showFVG ? C'20,90,140' : C'55,65,81');
   CriarBotao("BTN_PROJ", InpX - 12 - 308, yBtn1, 148, 22, "Proj 5/15m" + (g_showProj ? " [ON]" : " [OFF]"), g_showProj? C'20,90,140' : C'55,65,81');

   //--- Fileira 2 de Botoes (Execucao: Compra / Venda / Breakeven)
   int yBtn2 = isLower ? (InpY + 75) : (InpY + alt - 75);
   CriarBotao("BTN_BUY",  InpX - 12,       yBtn2, 148, 24, StringFormat("COMPRAR %.2f", InpLote), C'16,130,65');
   CriarBotao("BTN_SELL", InpX - 12 - 154, yBtn2, 148, 24, StringFormat("VENDER %.2f", InpLote),  C'175,35,35');
   CriarBotao("BTN_BE",   InpX - 12 - 308, yBtn2, 148, 24, "BREAKEVEN (0x0)",                    C'180,115,15');

   //--- Fileira 3 de Botoes (Gestao Avancada: SL na AL_MA / Fechar Lucro / Zerar Tudo)
   int yBtn3 = isLower ? (InpY + 45) : (InpY + alt - 45);
   CriarBotao("BTN_TRAIL", InpX - 12,       yBtn3, 148, 24, "SL NA AL_MA",   C'14,116,144');
   CriarBotao("BTN_CLWIN", InpX - 12 - 154, yBtn3, 148, 24, "FECHAR LUCRO",  C'21,128,61');
   CriarBotao("BTN_CLALL", InpX - 12 - 308, yBtn3, 148, 24, "ZERAR TUDO",    C'153,27,27');
  }

//+------------------------------------------------------------------+
//| Eventos de Clique nos Botoes                                     |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(sparam == PFX + "BTN_SMC")   g_showSMC  = !g_showSMC;
      if(sparam == PFX + "BTN_FVG")   g_showFVG  = !g_showFVG;
      if(sparam == PFX + "BTN_PROJ")  g_showProj = !g_showProj;

      if(sparam == PFX + "BTN_BUY")   AbrirOrdem(ORDER_TYPE_BUY);
      if(sparam == PFX + "BTN_SELL")  AbrirOrdem(ORDER_TYPE_SELL);
      if(sparam == PFX + "BTN_BE")    AplicarBreakeven();
      if(sparam == PFX + "BTN_TRAIL") AplicarTrailingALMA();
      if(sparam == PFX + "BTN_CLWIN") FecharPosicoes(true);
      if(sparam == PFX + "BTN_CLALL") FecharPosicoes(false);

      ProcessarCockpit();
      ChartRedraw();
     }
  }
//+------------------------------------------------------------------+