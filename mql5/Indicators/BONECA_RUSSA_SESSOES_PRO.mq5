//+------------------------------------------------------------------+
//|                                     BONECA_RUSSA_SESSOES_PRO.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                              BonecaRussa_Sessoes_Trade_PRO.mq5   |
//|   Setas UT Bot + Heiken Ashi + Sessoes (Toquio/Londres/NY)       |
//|   + POC/VAH/VAL por candle + Plano de Trade (SL/TP/Trailing)     |
//+------------------------------------------------------------------+
#property copyright "Boneca Russa Matrioshka PRO"
#property version   "5.00"
#property description "Mescla: Setas PRO V4 + Session Liquidity + Candle Volume Profile + Plano de Trade"
#property indicator_chart_window
#property indicator_buffers 7
#property indicator_plots   3

#property indicator_label1  "HA Open;HA High;HA Low;HA Close"
#property indicator_type1   DRAW_COLOR_CANDLES
#property indicator_color1  C'22,163,74', C'220,38,38'
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

#property indicator_label2  "Sinal Compra"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrLime
#property indicator_width2  3

#property indicator_label3  "Sinal Venda"
#property indicator_type3   DRAW_ARROW
#property indicator_color3  clrRed
#property indicator_width3  3

//=== INPUTS =========================================================
input group "=== SINAL / HEIKEN ASHI ==="
input bool   InpMostrarHA     = true;    // Desenhar candles Heiken Ashi
input double InpUtKey         = 3.0;     // Sensibilidade UT Bot (Key)
input int    InpUtAtr         = 1;       // (reservado) periodo ATR UT Bot
input int    InpHmaPeriodo    = 31;      // Filtro Hull MA
input int    InpPeriodoATR    = 14;      // Periodo ATR
input bool   InpAlertas       = true;    // Alerta (popup) em sinal confirmado
input bool   InpPush          = false;   // Alerta push no celular

input group "=== PLANO DE TRADE (SL / TP / TRAILING) ==="
input bool   InpMostrarPlano  = true;    // Desenhar plano do ultimo sinal
input double InpSLAtr         = 1.5;     // Stop = ATR x
input double InpTP1R          = 1.0;     // TP1 em multiplos de R
input double InpTP2R          = 2.0;     // TP2 em multiplos de R
input bool   InpBreakEven     = true;    // Mover stop p/ entrada ao bater TP1
input bool   InpUsarTrail     = true;    // Usar trailing stop
input double InpTrailStartR   = 1.0;     // Trailing comeca apos lucro de R x
input double InpTrailAtr      = 1.2;     // Distancia do trailing = ATR x
input double InpTrailStep     = 0.3;     // Step minimo p/ mover trailing = ATR x
input bool   InpSairOposto    = true;    // Sair no sinal oposto

input group "=== SESSOES (horarios em UTC/GMT) ==="
input bool   InpMostrarSes    = true;    // Mostrar sessoes
input int    InpGMTServidor   = 3;       // Fuso do servidor da corretora (GMT+X)
input int    InpDiasSessao    = 3;       // Dias de sessoes exibidos
input int    InpExtensaoH     = 6;       // Horas de extensao das linhas H/L
input bool   InpTextoSessao   = true;    // Textos ABRE/FECHA
input bool   InpSesToquio     = true;    // Toquio
input string InpToquioIni     = "00:00"; // Toquio abre (UTC)
input string InpToquioFim     = "09:00"; // Toquio fecha (UTC)
input color  InpToquioCor     = clrDeepSkyBlue;
input bool   InpSesLondres    = true;    // Londres
input string InpLondresIni    = "08:00"; // Londres abre (UTC)
input string InpLondresFim    = "16:30"; // Londres fecha (UTC)
input color  InpLondresCor    = clrOrange;
input bool   InpSesNY         = true;    // Nova York
input string InpNYIni         = "13:30"; // NY abre (UTC)
input string InpNYFim         = "20:00"; // NY fecha (UTC)
input color  InpNYCor         = clrMagenta;

input group "=== PERFIL POR CANDLE (POC / VAH / VAL) ==="
input bool   InpMostrarCVP    = false;   // Mostrar POC/VAH/VAL
input int    InpCVPCandles    = 10;      // Qtd de candles
input int    InpVAPct         = 70;      // Value Area %
input int    InpCVPComp       = 3;       // Comprimento (candles)
input color  InpPOCCor        = clrYellow;
input color  InpVAHCor        = clrLime;
input color  InpVALCor        = clrTomato;

input group "=== PAINEL / SUPORTE E RESISTENCIA ==="
input bool   InpMostrarPainel = true;    // Painel HUD
input bool   InpMostrarSR     = true;    // Topo/Fundo recente
input int    InpSRLookback    = 120;     // Candles para S/R
input int    InpMediaVol      = 25;      // Media de tick volume
input bool   InpTextoCandles  = true;    // C%/V% nos ultimos candles
input int    InpQtdTexto      = 8;       // Qtd candles com texto

//=== BUFFERS ========================================================
double BufHA_O[], BufHA_H[], BufHA_L[], BufHA_C[], BufHA_Col[];
double BufBuy[], BufSell[];
double gTrail[], gDiff[], gHma[], gAtr[];

string P = "BRSP_" + IntegerToString(ChartID()) + "_";
string SN[3] = {"TOQUIO", "LONDRES", "NOVA YORK"};
bool   gSesOn[3];
int    gSesS[3], gSesE[3];
color  gSesCol[3];
datetime gLastAlert = 0;
int    gSegCnt = 0;

//+------------------------------------------------------------------+
int MinDia(const string s)
  {
   int h = (int)StringToInteger(StringSubstr(s, 0, 2));
   int m = (int)StringToInteger(StringSubstr(s, 3, 2));
   return h * 60 + m;
  }

double WmaArr(const double &a[], const int t, const int len)
  {
   int sz = ArraySize(a);
   if(t < len - 1 || t >= sz || len <= 0) return (t >= 0 && t < sz) ? a[t] : 0.0;
   double s = 0.0, w = 0.0;
   for(int i = 0; i < len; i++)
     {
      double ww = (double)(len - i);
      s += a[t - i] * ww;
      w += ww;
     }
   return (w > 0.0) ? s / w : a[t];
  }

string Hms(int sec)
  {
   if(sec < 0) sec = 0;
   return StringFormat("%02d:%02d:%02d", sec / 3600, (sec % 3600) / 60, sec % 60);
  }

//--- helpers de objetos ---------------------------------------------
void Seg(const string nm, datetime t1, datetime t2, double pr, color c, ENUM_LINE_STYLE st = STYLE_SOLID, int w = 1)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_TREND, 0, t1, pr, t2, pr);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, pr);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 1, pr);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, st);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, w);
   ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void Txt(const string nm, datetime t, double pr, const string txt, color c, ENUM_ANCHOR_POINT an = ANCHOR_LEFT_LOWER, int fs = 8)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_TEXT, 0, t, pr);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, pr);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetString(0, nm, OBJPROP_FONT, "Segoe UI Bold");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, an);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void Rect(const string nm, datetime t1, double p1, datetime t2, double p2, color c, bool fill)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p1);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_FILL, fill);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void VLine(const string nm, datetime t, color c, ENUM_LINE_STYLE st)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_VLINE, 0, t, 0);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, st);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void Lbl(const string nm, const string txt, int y, color c)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

//--- forca compra/venda --------------------------------------------
void CalcForca(const int idx, const double &open[], const double &high[], const double &low[],
               const double &close[], const long &vol[], double &fc, double &fv, double &relVol)
  {
   double soma = 0.0;
   int cnt = 0;
   for(int k = idx - 1; k >= MathMax(0, idx - InpMediaVol); k--) { soma += (double)vol[k]; cnt++; }
   double med = (cnt > 0) ? soma / cnt : 1.0;
   relVol = (med > 0.0) ? (double)vol[idx] / med : 1.0;
   double rng = MathMax(_Point, high[idx] - low[idx]);
   double pc  = (close[idx] - open[idx]) / rng;
   double clv = ((close[idx] - low[idx]) - (high[idx] - close[idx])) / rng;
   double b = 50.0 + pc * 30.0 + clv * 20.0;
   if(relVol > 1.2)
     {
      if(pc > 0) b += MathMin(15.0, (relVol - 1.0) * 10.0);
      else if(pc < 0) b -= MathMin(15.0, (relVol - 1.0) * 10.0);
     }
   fc = MathMax(5.0, MathMin(95.0, b));
   fv = 100.0 - fc;
  }

//--- POC / VA (estimativa ponderada, igual ao Pine) -------------------
void CalcPOC(double h, double l, double c, double &poc, double &vah, double &val)
  {
   double r = h - l;
   if(r <= 0) { poc = c; vah = c; val = c; return; }
   double cp = (c - l) / r;
   if(c > (h + l) / 2) poc = l + r * (0.5 + cp * 0.25);
   else                poc = l + r * (0.25 + cp * 0.25);
   double va = r * InpVAPct / 100.0;
   vah = MathMin(poc + va / 2, h);
   val = MathMax(poc - va / 2, l);
  }

void DesenharCVP(const int last, const datetime &time[], const double &high[], const double &low[], const double &close[])
  {
   int ps = PeriodSeconds();
   for(int i = 0; i < InpCVPCandles; i++)
     {
      int k = last - i;
      if(k < 0) break;
      double poc, vah, val;
      CalcPOC(high[k], low[k], close[k], poc, vah, val);
      datetime t2 = time[k] + ps * InpCVPComp;
      string b = P + "CVP_" + IntegerToString(i);
      Seg(b + "_P", time[k], t2, poc, InpPOCCor, STYLE_SOLID, 1);
      Seg(b + "_H", time[k], t2, vah, InpVAHCor, STYLE_DOT, 1);
      Seg(b + "_L", time[k], t2, val, InpVALCor, STYLE_DOT, 1);
     }
  }

//--- sessoes ----------------------------------------------------------
void SesTimes(int s, datetime base, datetime &st, datetime &en)
  {
   st = base + (gSesS[s] + InpGMTServidor * 60) * 60;
   int dur = gSesE[s] - gSesS[s];
   if(dur <= 0) dur += 1440;
   en = st + dur * 60;
  }

void DesenharSessoes()
  {
   datetime now = TimeCurrent();
   int ps = PeriodSeconds();
   for(int s = 0; s < 3; s++)
     {
      if(!gSesOn[s]) continue;
      for(int d = 0; d < InpDiasSessao; d++)
        {
         datetime base = iTime(_Symbol, PERIOD_D1, d);
         if(base == 0) continue;
         MqlDateTime mt;
         TimeToStruct(base, mt);
         if(mt.day_of_week == 0 || mt.day_of_week == 6) continue;
         datetime st, en;
         SesTimes(s, base, st, en);
         if(st > now) continue;
         datetime efEnd = (en > now) ? now : en;
         int sIdx = iBarShift(_Symbol, _Period, st, false);
         int eIdx = iBarShift(_Symbol, _Period, efEnd, false);
         if(sIdx < 0 || eIdx < 0 || sIdx < eIdx) continue;
         int cnt = sIdx - eIdx + 1;
         int ih = iHighest(_Symbol, _Period, MODE_HIGH, cnt, eIdx);
         int il = iLowest(_Symbol, _Period, MODE_LOW, cnt, eIdx);
         if(ih < 0 || il < 0) continue;
         double hi = iHigh(_Symbol, _Period, ih);
         double lo = iLow(_Symbol, _Period, il);
         string k = P + "SES_" + IntegerToString(s) + "_" + IntegerToString(d);
         datetime ext = en + InpExtensaoH * 3600;
         if(d == 0 && ext < now + ps * 10) ext = now + ps * 10;

         Rect(k + "_R", st, hi, efEnd, lo, gSesCol[s], false);
         Seg(k + "_H", st, ext, hi, gSesCol[s], STYLE_SOLID, 2);
         Seg(k + "_L", st, ext, lo, gSesCol[s], STYLE_SOLID, 2);
         VLine(k + "_VO", st, gSesCol[s], STYLE_DOT);
         VLine(k + "_VC", en, gSesCol[s], STYLE_DASH);
         if(InpTextoSessao)
           {
            Txt(k + "_TO", st, hi, "▲ ABRE " + SN[s], gSesCol[s], ANCHOR_LEFT_LOWER, 8);
            Txt(k + "_TC", en, lo, "▼ FECHA " + SN[s], gSesCol[s], ANCHOR_LEFT_UPPER, 8);
           }
         Txt(k + "_TH", ext, hi, SN[s] + " H", gSesCol[s], ANCHOR_LEFT_LOWER, 7);
         Txt(k + "_TL", ext, lo, SN[s] + " L", gSesCol[s], ANCHOR_LEFT_UPPER, 7);
        }
     }
  }

// retorna texto de sessao ativa e proximo evento
void StatusSessoes(string &ativas, string &proximo)
  {
   datetime now = TimeCurrent();
   ativas = "";
   datetime best = 0;
   string bestTxt = "";
   datetime d0 = iTime(_Symbol, PERIOD_D1, 0);
   for(int s = 0; s < 3; s++)
     {
      if(!gSesOn[s]) continue;
      for(int d = -1; d <= 1; d++)
        {
         datetime st, en;
         SesTimes(s, d0 + d * 86400, st, en);
         MqlDateTime mt;
         TimeToStruct(st, mt);
         if(mt.day_of_week == 0 || mt.day_of_week == 6) continue;
         if(now >= st && now < en) ativas += (ativas == "" ? "" : " + ") + SN[s];
         if(st > now && (best == 0 || st < best)) { best = st; bestTxt = "ABRE " + SN[s]; }
         if(en > now && (best == 0 || en < best)) { best = en; bestTxt = "FECHA " + SN[s]; }
        }
     }
   if(ativas == "") ativas = "NENHUMA";
   proximo = (best > 0) ? bestTxt + " em " + Hms((int)(best - now)) : "-";
  }

//--- plano de trade ---------------------------------------------------
void PlanoTrade(const int rates_total, const datetime &time[], const double &open[], const double &high[],
                const double &low[], const double &close[], string &stPos, string &stEnt, string &stSL,
                string &stTP, string &stTrl)
  {
   ObjectsDeleteAll(0, P + "TRD_");
   stPos = "SEM SINAL"; stEnt = ""; stSL = ""; stTP = ""; stTrl = "";
   int last = rates_total - 1;
   int idx = -1;
   for(int k = last; k > 1 && k > last - 3000; k--)
      if(BufBuy[k] != EMPTY_VALUE || BufSell[k] != EMPTY_VALUE) { idx = k; break; }
   if(idx < 0) return;

   int dir = (BufBuy[idx] != EMPTY_VALUE) ? 1 : -1;
   int ps = PeriodSeconds();
   double entry = close[idx];
   double risk = MathMax(gAtr[idx] * InpSLAtr, _Point * 10);
   double sl = entry - dir * risk;
   double tp1 = entry + dir * risk * InpTP1R;
   double tp2 = entry + dir * risk * InpTP2R;
   double curSL = sl;
   bool tp1hit = false;
   int exitIdx = -1;
   double exitPx = 0;
   string reason = "";
   int segStart = idx;
   int nSeg = 0;

   for(int j = idx + 1; j < rates_total; j++)
     {
      bool hitSL = (dir > 0) ? (low[j] <= curSL) : (high[j] >= curSL);
      if(hitSL)
        {
         exitIdx = j; exitPx = curSL;
         reason = (curSL != sl) ? "TRAILING/BE" : "STOP";
         break;
        }
      bool hitTP2 = (dir > 0) ? (high[j] >= tp2) : (low[j] <= tp2);
      if(hitTP2) { exitIdx = j; exitPx = tp2; reason = "TP2"; break; }
      bool hitTP1 = (dir > 0) ? (high[j] >= tp1) : (low[j] <= tp1);
      if(hitTP1) tp1hit = true;

      double newSL = curSL;
      if(InpBreakEven && tp1hit && ((dir > 0 && entry > newSL) || (dir < 0 && entry < newSL))) newSL = entry;
      if(InpUsarTrail)
        {
         double fav = (dir > 0) ? high[j] - entry : entry - low[j];
         if(fav >= risk * InpTrailStartR)
           {
            double cand = close[j] - dir * gAtr[j] * InpTrailAtr;
            double step = gAtr[j] * InpTrailStep;
            if(dir > 0 && cand >= newSL + step) newSL = cand;
            if(dir < 0 && cand <= newSL - step) newSL = cand;
           }
        }
      if(newSL != curSL)
        {
         if(nSeg < 200)
           {
            Seg(P + "TRD_TRL_" + IntegerToString(nSeg), time[segStart], time[j], curSL, clrDodgerBlue, STYLE_SOLID, 2);
            nSeg++;
           }
         curSL = newSL;
         segStart = j;
        }
      if(InpSairOposto)
        {
         bool opp = (dir > 0) ? (BufSell[j] != EMPTY_VALUE) : (BufBuy[j] != EMPTY_VALUE);
         if(opp) { exitIdx = j; exitPx = close[j]; reason = "SINAL OPOSTO"; break; }
        }
     }

   datetime tEnd = (exitIdx >= 0) ? time[exitIdx] : time[last] + ps * 8;
   color cMain = (dir > 0) ? clrLime : clrRed;
   // zonas "entre comprado / entre vendido"
   Rect(P + "TRD_ZP", time[idx], entry, tEnd, tp2, (dir > 0 ? C'20,70,40' : C'70,25,25'), true);
   Rect(P + "TRD_ZR", time[idx], entry, tEnd, sl, C'60,60,60', true);
   Seg(P + "TRD_ENT", time[idx], tEnd, entry, clrWhite, STYLE_SOLID, 2);
   Seg(P + "TRD_SL", time[idx], tEnd, sl, clrRed, STYLE_DASH, 1);
   Seg(P + "TRD_TP1", time[idx], tEnd, tp1, clrAquamarine, STYLE_DASH, 1);
   Seg(P + "TRD_TP2", time[idx], tEnd, tp2, clrLime, STYLE_DASH, 2);
   Seg(P + "TRD_TRL_F", time[segStart], tEnd, curSL, clrDodgerBlue, STYLE_SOLID, 2);
   Txt(P + "TRD_TENT", tEnd, entry, (dir > 0 ? "ENTRADA COMPRA " : "ENTRADA VENDA ") + DoubleToString(entry, _Digits), clrWhite, ANCHOR_LEFT, 8);
   Txt(P + "TRD_TSL", tEnd, sl, "STOP " + DoubleToString(sl, _Digits), clrRed, ANCHOR_LEFT, 8);
   Txt(P + "TRD_TTP1", tEnd, tp1, "TP1 " + DoubleToString(tp1, _Digits), clrAquamarine, ANCHOR_LEFT, 8);
   Txt(P + "TRD_TTP2", tEnd, tp2, "TP2 " + DoubleToString(tp2, _Digits), clrLime, ANCHOR_LEFT, 8);
   if(curSL != sl)
      Txt(P + "TRD_TTRL", tEnd, curSL, "TRAIL " + DoubleToString(curSL, _Digits), clrDodgerBlue, ANCHOR_LEFT, 8);

   stEnt = StringFormat("Entrada: %s", DoubleToString(entry, _Digits));
   stSL  = StringFormat("Stop   : %s (R=%s)", DoubleToString(sl, _Digits), DoubleToString(risk / _Point, 0));
   stTP  = StringFormat("TP1/TP2: %s / %s", DoubleToString(tp1, _Digits), DoubleToString(tp2, _Digits));
   stTrl = StringFormat("Trail  : %s%s", DoubleToString(curSL, _Digits), tp1hit ? " (TP1 batido)" : "");

   if(exitIdx >= 0)
     {
      double rr = (exitPx - entry) * dir / risk;
      Txt(P + "TRD_TEX", time[exitIdx], exitPx,
          StringFormat("✖ SAIDA %s [%s] %+.2fR", (dir > 0 ? "COMPRA" : "VENDA"), reason, rr),
          clrGold, (dir > 0 ? ANCHOR_RIGHT_UPPER : ANCHOR_RIGHT_LOWER), 9);
      stPos = StringFormat("FECHADO (%s %s %+.2fR)", (dir > 0 ? "compra" : "venda"), reason, rr);
     }
   else
      stPos = (dir > 0) ? "COMPRADO" : "VENDIDO";
  }

//--- HUD --------------------------------------------------------------
void DesenharHUD(const int last, const datetime &time[], const double &open[], const double &high[],
                 const double &low[], const double &close[], const long &vol[])
  {
   if(InpTextoCandles)
     {
      ObjectsDeleteAll(0, P + "TXT_");
      int ini = MathMax(0, last - InpQtdTexto + 1);
      for(int i = ini; i <= last; i++)
        {
         double fc, fv, rv;
         CalcForca(i, open, high, low, close, vol, fc, fv, rv);
         bool domC = (fc >= fv);
         string txt = domC ? StringFormat("C%.0f%%", fc) : StringFormat("V%.0f%%", fv);
         double py = domC ? high[i] + gAtr[last] * 0.15 : low[i] - gAtr[last] * 0.15;
         Txt(P + "TXT_" + IntegerToString(i), time[i], py, txt, domC ? clrLime : clrTomato,
             domC ? ANCHOR_LOWER : ANCHOR_UPPER, 8);
        }
     }

   if(InpMostrarSR && last > InpSRLookback)
     {
      double maxH = high[last], minL = low[last];
      for(int k = last - InpSRLookback; k <= last; k++)
        {
         if(high[k] > maxH) maxH = high[k];
         if(low[k] < minL) minL = low[k];
        }
      string r = P + "RES", s = P + "SUP";
      if(ObjectFind(0, r) < 0) ObjectCreate(0, r, OBJ_HLINE, 0, 0, maxH);
      ObjectSetDouble(0, r, OBJPROP_PRICE, maxH);
      ObjectSetInteger(0, r, OBJPROP_COLOR, clrIndianRed);
      ObjectSetInteger(0, r, OBJPROP_STYLE, STYLE_DOT);
      if(ObjectFind(0, s) < 0) ObjectCreate(0, s, OBJ_HLINE, 0, 0, minL);
      ObjectSetDouble(0, s, OBJPROP_PRICE, minL);
      ObjectSetInteger(0, s, OBJPROP_COLOR, clrMediumSeaGreen);
      ObjectSetInteger(0, s, OBJPROP_STYLE, STYLE_DOT);
     }

   string stPos = "", stEnt = "", stSL = "", stTP = "", stTrl = "";
   if(InpMostrarPlano) PlanoTrade(last + 1, time, open, high, low, close, stPos, stEnt, stSL, stTP, stTrl);

   if(InpMostrarPainel)
     {
      double fc, fv, rv;
      CalcForca(last, open, high, low, close, vol, fc, fv, rv);
      int rest = (int)((time[last] + PeriodSeconds()) - TimeCurrent());
      string ativas, prox;
      StatusSessoes(ativas, prox);
      color cp = (StringFind(stPos, "COMPRADO") >= 0) ? clrLime : (StringFind(stPos, "VENDIDO") >= 0 ? clrTomato : clrSilver);
      int y = 20;
      Lbl(P + "H0", "BONECA RUSSA PRO | " + _Symbol, y, clrWhite); y += 16;
      Lbl(P + "H1", StringFormat("Compra %.0f%% | Venda %.0f%% | Vol %.1fx | ATR %.0f pts | Fecha %s",
                                 fc, fv, rv, gAtr[last] / _Point, Hms(rest)), y, fc >= fv ? clrLime : clrOrangeRed); y += 16;
      Lbl(P + "H2", "Posicao: " + stPos, y, cp); y += 16;
      if(stEnt != "") { Lbl(P + "H3", stEnt, y, clrWhite); y += 16; }
      if(stSL != "")  { Lbl(P + "H4", stSL, y, clrTomato); y += 16; }
      if(stTP != "")  { Lbl(P + "H5", stTP, y, clrAquamarine); y += 16; }
      if(stTrl != "") { Lbl(P + "H6", stTrl, y, clrDodgerBlue); y += 16; }
      Lbl(P + "H7", "Sessao ativa: " + ativas, y, clrKhaki); y += 16;
      Lbl(P + "H8", "Proximo: " + prox, y, clrKhaki);
     }
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0, BufHA_O, INDICATOR_DATA);
   SetIndexBuffer(1, BufHA_H, INDICATOR_DATA);
   SetIndexBuffer(2, BufHA_L, INDICATOR_DATA);
   SetIndexBuffer(3, BufHA_C, INDICATOR_DATA);
   SetIndexBuffer(4, BufHA_Col, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(5, BufBuy, INDICATOR_DATA);
   SetIndexBuffer(6, BufSell, INDICATOR_DATA);

   PlotIndexSetInteger(1, PLOT_ARROW, 233);
   PlotIndexSetInteger(2, PLOT_ARROW, 234);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   if(!InpMostrarHA) PlotIndexSetInteger(0, PLOT_DRAW_TYPE, DRAW_NONE);

   gSesOn[0] = InpMostrarSes && InpSesToquio;  gSesS[0] = MinDia(InpToquioIni);  gSesE[0] = MinDia(InpToquioFim);  gSesCol[0] = InpToquioCor;
   gSesOn[1] = InpMostrarSes && InpSesLondres; gSesS[1] = MinDia(InpLondresIni); gSesE[1] = MinDia(InpLondresFim); gSesCol[1] = InpLondresCor;
   gSesOn[2] = InpMostrarSes && InpSesNY;      gSesS[2] = MinDia(InpNYIni);      gSesE[2] = MinDia(InpNYFim);      gSesCol[2] = InpNYCor;

   EventSetMillisecondTimer(1000);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectsDeleteAll(0, P);
   ChartRedraw();
  }

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
  {
   if(rates_total < InpHmaPeriodo + 20) return 0;

   ArrayResize(gTrail, rates_total);
   ArrayResize(gDiff, rates_total);
   ArrayResize(gHma, rates_total);
   ArrayResize(gAtr, rates_total);

   int half = MathMax(1, (int)MathRound(InpHmaPeriodo / 2.0));
   int sqn  = MathMax(1, (int)MathRound(MathSqrt((double)InpHmaPeriodo)));
   int atrP = MathMax(1, InpPeriodoATR);
   int start = (prev_calculated > 1) ? prev_calculated - 1 : 0;

   for(int i = start; i < rates_total; i++)
     {
      if(i == 0)
        {
         BufHA_O[i] = (open[i] + close[i]) / 2.0;
         BufHA_C[i] = (open[i] + high[i] + low[i] + close[i]) / 4.0;
        }
      else
        {
         BufHA_O[i] = (BufHA_O[i - 1] + BufHA_C[i - 1]) / 2.0;
         BufHA_C[i] = (open[i] + high[i] + low[i] + close[i]) / 4.0;
        }
      BufHA_H[i]   = MathMax(high[i], MathMax(BufHA_O[i], BufHA_C[i]));
      BufHA_L[i]   = MathMin(low[i],  MathMin(BufHA_O[i], BufHA_C[i]));
      BufHA_Col[i] = (BufHA_C[i] >= BufHA_O[i]) ? 0 : 1;

      double tr = (i == 0) ? (high[i] - low[i])
                  : MathMax(high[i] - low[i], MathMax(MathAbs(high[i] - close[i - 1]), MathAbs(low[i] - close[i - 1])));
      gAtr[i] = (i == 0) ? tr : (gAtr[i - 1] * (atrP - 1) + tr) / atrP;

      double src = InpMostrarHA ? BufHA_C[i] : close[i];
      double nLoss = InpUtKey * gAtr[i];
      if(i == 0) gTrail[i] = src - nLoss;
      else
        {
         double tp = gTrail[i - 1];
         double sp = InpMostrarHA ? BufHA_C[i - 1] : close[i - 1];
         if(src > tp && sp > tp) gTrail[i] = MathMax(tp, src - nLoss);
         else if(src < tp && sp < tp) gTrail[i] = MathMin(tp, src + nLoss);
         else if(src > tp) gTrail[i] = src - nLoss;
         else gTrail[i] = src + nLoss;
        }
      gDiff[i] = 2.0 * WmaArr(close, i, half) - WmaArr(close, i, InpHmaPeriodo);
     }

   for(int i = start; i < rates_total; i++)
     {
      gHma[i] = WmaArr(gDiff, i, sqn);
      BufBuy[i]  = EMPTY_VALUE;
      BufSell[i] = EMPTY_VALUE;
      if(i > 1)
        {
         double s0 = InpMostrarHA ? BufHA_C[i] : close[i];
         double s1 = InpMostrarHA ? BufHA_C[i - 1] : close[i - 1];
         bool hmaUp = (gHma[i] > gHma[i - 1]);
         if(s1 < gTrail[i - 1] && s0 > gTrail[i] && hmaUp)
            BufBuy[i] = low[i] - gAtr[i] * 0.35;
         else if(s1 > gTrail[i - 1] && s0 < gTrail[i] && !hmaUp)
            BufSell[i] = high[i] + gAtr[i] * 0.35;
        }
     }

   int last = rates_total - 1;

   // alerta no candle fechado
   if(InpAlertas && last > 2 && time[last - 1] != gLastAlert)
     {
      if(BufBuy[last - 1] != EMPTY_VALUE || BufSell[last - 1] != EMPTY_VALUE)
        {
         gLastAlert = time[last - 1];
         string m = StringFormat("%s %s: SINAL DE %s", _Symbol, EnumToString(_Period),
                                 BufBuy[last - 1] != EMPTY_VALUE ? "COMPRA" : "VENDA");
         Alert(m);
         if(InpPush) SendNotification(m);
        }
     }

   DesenharHUD(last, time, open, high, low, close, tick_volume);
   if(InpMostrarSes) DesenharSessoes();
   if(InpMostrarCVP) DesenharCVP(last, time, high, low, close);
   ChartRedraw();
   return rates_total;
  }

void OnTimer()
  {
   ChartRedraw();
  }
//+------------------------------------------------------------------+