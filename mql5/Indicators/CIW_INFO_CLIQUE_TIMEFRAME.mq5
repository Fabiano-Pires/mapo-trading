//+------------------------------------------------------------------+
//|                                    CIW_INFO_CLIQUE_TIMEFRAME.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//|                                    CIW_Info_Clique_Timeframe.mq5 |
//|                                    Copyright 2026, Fabiano Pires |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Fabiano Pires"
#property version   "1.00"
#property indicator_chart_window
#property indicator_plots 0

input int    InpATRPeriod     = 10;   // Periodo ATR (UT Bot)
input double InpATRMultiplier = 1.5;  // Multiplicador ATR
input int    InpStopMAPeriod  = 12;   // Periodo Media de Stop

string prefixoObj = "CIW_INFO_";

//+------------------------------------------------------------------+
//| Inicialização                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   // Habilita detecção de clique do mouse no gráfico
   ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, false);
   AtualizarPainelTopo();
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Deinicialização (Limpa objetos ao remover)                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, prefixoObj);
   Comment("");
}

//+------------------------------------------------------------------+
//| Cálculo Principal                                                |
//+------------------------------------------------------------------+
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
   AtualizarPainelTopo();
   return(rates_total);
}

//+------------------------------------------------------------------+
//| Evento de Clique no Gráfico                                      |
//+------------------------------------------------------------------+
void OnChartEvent(const int id,
                  const long &lparam,
                  const double &dparam,
                  const string &sparam)
{
   // Quando o usuário clica no gráfico
   if(id == CHARTEVENT_CLICK)
   {
      int x = (int)lparam;
      int y = (int)dparam;
      datetime tempoClicado;
      double precoClicado;
      int subJanela;

      // Converte o clique (X, Y) em Data/Hora e Preço do Candle
      if(ChartXYToTimePrice(0, x, y, subJanela, tempoClicado, precoClicado))
      {
         int barra = iBarShift(_Symbol, PERIOD_CURRENT, tempoClicado);
         if(barra >= 0)
         {
            MostrarInfoDoCandle(barra, tempoClicado, precoClicado);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Mostra os dados exatos do Candle Clicado + Timeframe             |
//+------------------------------------------------------------------+
void MostrarInfoDoCandle(int barra, datetime tempo, double preco)
{
   string tfNome = NomeTimeframe(_Period);
   double open   = iOpen(_Symbol, PERIOD_CURRENT, barra);
   double high   = iHigh(_Symbol, PERIOD_CURRENT, barra);
   double low    = iLow(_Symbol, PERIOD_CURRENT, barra);
   double close  = iClose(_Symbol, PERIOD_CURRENT, barra);
   
   // Calcula média de stop naquela barra
   int hMA = iMA(_Symbol, PERIOD_CURRENT, InpStopMAPeriod, 0, MODE_SMMA, PRICE_CLOSE);
   double maBuf[];
   ArraySetAsSeries(maBuf, true);
   double stopNivel = 0;
   if(CopyBuffer(hMA, 0, barra, 1, maBuf) > 0)
      stopNivel = maBuf[0];
   IndicatorRelease(hMA);

   string direcao = (close >= open) ? "ALTA (Comprador)" : "BAIXA (Vendedor)";
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   // Linha vertical marcando o candle clicado
   string linhaNome = prefixoObj + "LinhaClique";
   ObjectDelete(0, linhaNome);
   ObjectCreate(0, linhaNome, OBJ_VLINE, 0, tempo, 0);
   ObjectSetInteger(0, linhaNome, OBJPROP_COLOR, clrDodgerBlue);
   ObjectSetInteger(0, linhaNome, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, linhaNome, OBJPROP_WIDTH, 1);

   // Atualiza o texto na tela com o Timeframe e os dados daquela vela
   string info = "========================================\n" +
                 "  CANDLE SELECIONADO [" + _Symbol + " - " + tfNome + "]\n" +
                 "========================================\n" +
                 "Timeframe Visualizado: " + tfNome + "\n" +
                 "Data/Hora da Vela: " + TimeToString(tempo, TIME_DATE|TIME_MINUTES) + "\n" +
                 "Direcao da Vela: " + direcao + "\n" +
                 "Fechamento: " + DoubleToString(close, digits) + "\n" +
                 "Nivel Media Stop (SMMA " + IntegerToString(InpStopMAPeriod) + "): " + DoubleToString(stopNivel, digits) + "\n" +
                 "========================================";
   Comment(info);
}

//+------------------------------------------------------------------+
//| Atualiza Painel Fixo com Timeframe Atual                         |
//+------------------------------------------------------------------+
void AtualizarPainelTopo()
{
   string lblNome = prefixoObj + "TF_Atual";
   if(ObjectFind(0, lblNome) < 0)
   {
      ObjectCreate(0, lblNome, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, lblNome, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
      ObjectSetInteger(0, lblNome, OBJPROP_XDISTANCE, 20);
      ObjectSetInteger(0, lblNome, OBJPROP_YDISTANCE, 25);
      ObjectSetInteger(0, lblNome, OBJPROP_FONTSIZE, 12);
      ObjectSetString(0, lblNome, OBJPROP_FONT, "Arial Bold");
   }
   ObjectSetString(0, lblNome, OBJPROP_TEXT, "TIMEFRAME ATIVO: " + NomeTimeframe(_Period));
   ObjectSetInteger(0, lblNome, OBJPROP_COLOR, clrDarkBlue);
}

//+------------------------------------------------------------------+
//| Traduz o Enum de Timeframe para Texto Limpo                      |
//+------------------------------------------------------------------+
string NomeTimeframe(ENUM_TIMEFRAMES tf)
{
   switch(tf)
   {
      case PERIOD_M1:  return "M1 (1 Minuto)";
      case PERIOD_M5:  return "M5 (5 Minutos)";
      case PERIOD_M15: return "M15 (15 Minutos)";
      case PERIOD_M30: return "M30 (30 Minutos)";
      case PERIOD_H1:  return "H1 (1 Hora)";
      case PERIOD_H4:  return "H4 (4 Horas)";
      case PERIOD_D1:  return "D1 (Diario)";
      case PERIOD_W1:  return "W1 (Semanal)";
      default:         return EnumToString(tf);
   }
}