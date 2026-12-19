//+------------------------------------------------------------------+ 

//|                                                 TESTEBOLT2.mq5   | 

//|                                Copyright 2024, MetaQuotes Ltd.   | 

//|                                           https://www.mql5.com   | 

//+------------------------------------------------------------------+ 

#property copyright "Copyright 2024, MetaQuotes Ltd." 

#property link      "https://www.mql5.com" 

#property version   "1.03" 

 

#define SAR_DATA_INDEX 1  // Índice para obter dados do Parabolic SAR 

#define MIN_GAIN_PERCENTAGE 20 // Percentual mínimo de ganho por operação 

 

//--- Parâmetros de entrada 

input ENUM_TIMEFRAMES   InpTimeframeSAR = PERIOD_CURRENT;   // Timeframe do Parabolic SAR 

input double            InpStepSAR      = 0.01;             // Passo do Parabolic SAR 

input double            InpMaximumSAR   = 0.5;              // Máximo do Parabolic SAR 

input int               TrailingStopDistance = 200;        // Distância do trailing stop em pontos 

input int               StochPeriodK    = 14;               // Período K do Oscilador Estocástico 

input int               StochPeriodD    = 3;                // Período D do Oscilador Estocástico 

input int               StochSlowing    = 3;                // Suavização do Oscilador Estocástico 

input int               fastPeriod      = 12;               // Período da média rápida 

input int               slowPeriod      = 26;               // Período da média lenta 

 

//--- Variáveis globais 

int      ExtHandleSAR   = INVALID_HANDLE; // Handle do indicador Parabolic SAR 

double   ExtStepSAR     = 0;              // Passo do Parabolic SAR 

double   ExtMaximumSAR  = 0;              // Máximo do Parabolic SAR 

int      fastHandle     = INVALID_HANDLE; // Handle para média móvel rápida 

int      slowHandle     = INVALID_HANDLE; // Handle para média móvel lenta 

 

//+------------------------------------------------------------------+ 

//| Função OnInit - Inicialização do robô                             | 

//+------------------------------------------------------------------+ 

int OnInit() 

{ 

   // Definir parâmetros do Parabolic SAR dentro dos limites aceitáveis 

   ExtStepSAR   = (InpStepSAR < 0.0001 ? 0.0001 : InpStepSAR); 

   ExtMaximumSAR = (InpMaximumSAR < 0.0001 ? 0.0001 : InpMaximumSAR); 

 

   // Criar o indicador Parabolic SAR 

   ExtHandleSAR = iSAR(Symbol(), InpTimeframeSAR, ExtStepSAR, ExtMaximumSAR); 

   if (ExtHandleSAR == INVALID_HANDLE) 

   { 

      PrintFormat("Erro ao criar iSAR(%s, %.3f, %.2f). Erro %d", Symbol(), ExtStepSAR, ExtMaximumSAR, GetLastError()); 

      return (INIT_FAILED); 

   } 

 

   // Criar os indicadores de médias móveis 

   fastHandle = iMA(Symbol(), PERIOD_CURRENT, fastPeriod, 0, MODE_SMA, PRICE_CLOSE); 

   slowHandle = iMA(Symbol(), PERIOD_CURRENT, slowPeriod, 0, MODE_SMA, PRICE_CLOSE); 

    

   if (fastHandle == INVALID_HANDLE || slowHandle == INVALID_HANDLE) 

   { 

      PrintFormat("Erro ao criar médias móveis. Erro %d", GetLastError()); 

      return (INIT_FAILED); 

   } 

 

   return (INIT_SUCCEEDED); 

} 

 

//+------------------------------------------------------------------+ 

//| Função OnTick - lógica principal do robô                         | 

//+------------------------------------------------------------------+ 

void OnTick() 

{ 

   // Obter os valores do Oscilador Estocástico 

   double stochK[], stochD[]; 

   int stochHandle = iStochastic(_Symbol, PERIOD_CURRENT, StochPeriodK, StochPeriodD, StochSlowing, MODE_SMA, STO_LOWHIGH); 

 

   if (stochHandle != INVALID_HANDLE) 

   { 

      if (CopyBuffer(stochHandle, 0, 0, 1, stochK) > 0 && CopyBuffer(stochHandle, 1, 0, 1, stochD) > 0) 

      { 

         // Sinal de compra quando cruzar a linha de 20 de baixo para cima 

         bool buySignal = (stochK[0] < 20 && stochD[0] < 80 && stochK[0] > stochD[0]); 

 

         // Sinal de venda quando cruzar a linha de 80 de cima para baixo 

         bool sellSignal = (stochK[0] > 80 && stochD[0] > 20 && stochK[0] < stochD[0]); 

 

         // Verificar cruzamento de médias móveis 

         double maFast[2], maSlow[2];  // Armazenar os valores mais recentes das médias móveis 

         if (CopyBuffer(fastHandle, 0, 0, 2, maFast) > 0 && CopyBuffer(slowHandle, 0, 0, 2, maSlow) > 0) 

         { 

            double lastFast = maFast[1];  // Média rápida anterior 

            double lastSlow = maSlow[1];  // Média lenta anterior 

            double currentFast = maFast[0]; // Média rápida atual 

            double currentSlow = maSlow[0]; // Média lenta atual 

 

            // Adicionar a verificação do cruzamento das médias ao sinal de compra e venda 

            if (buySignal && lastFast < lastSlow && currentFast > currentSlow) 

            { 

               buySignal = true; 

            } 

            else 

            { 

               buySignal = false; 

            } 

 

            if (sellSignal && lastFast > lastSlow && currentFast < currentSlow) 

            { 

               sellSignal = true; 

            } 

            else 

            { 

               sellSignal = false; 

            } 

         } 

 

         // Gerenciamento das ordens 

         ManageOrders(buySignal, sellSignal); 

      } 

   } 

 

   // Gerenciar o trailing stop baseado no Parabolic SAR 

   TrailingStopBySAR(); 

} 

 

//+------------------------------------------------------------------+ 

//| Função para gerenciar ordens                                      | 

//+------------------------------------------------------------------+ 

void ManageOrders(bool buySignal, bool sellSignal) 

{ 

   double lotSize = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);  // Usar sempre o lote mínimo permitido 

 

   // Verifica se já existe uma posição aberta 

   bool positionExists = PositionSelect(_Symbol); 

 

   if (!positionExists) // Se não há posição aberta, enviar uma ordem 

   { 

      if (buySignal) 

      { 

         SendOrder(ORDER_TYPE_BUY, lotSize); 

      } 

      else if (sellSignal) 

      { 

         SendOrder(ORDER_TYPE_SELL, lotSize); 

      } 

   } 

} 

 

//+------------------------------------------------------------------+ 

//| Função para envio de ordens                                      | 

//+------------------------------------------------------------------+ 

void SendOrder(int orderType, double lotSize) 

{ 

   double price = 0, sl = 0, stopLossValue = 0; 

   double minGain = AccountInfoDouble(ACCOUNT_BALANCE) * (MIN_GAIN_PERCENTAGE / 100.0);  // 1.47% do saldo 

 

   // Obter o Stop Level mínimo permitido pela corretora 

   int stopLevel = StopLevel(2); // Multiplicador 2 usado para aumentar a segurança 

   if (stopLevel < 0) 

      stopLevel = 0; 

 

   // Definir preço e Stop Loss baseado no tipo de ordem 

   if (orderType == ORDER_TYPE_BUY) 

   { 

      price = SymbolInfoDouble(_Symbol, SYMBOL_ASK); 

      stopLossValue = lotSize * price;  // Stop Loss será 100% do valor da posição 

      sl = NormalizeDouble(price - (stopLossValue / price), _Digits);  // Ajustar o SL para o preço equivalente 

   } 

   else if (orderType == ORDER_TYPE_SELL) 

   { 

      price = SymbolInfoDouble(_Symbol, SYMBOL_BID); 

      stopLossValue = lotSize * price;  // Stop Loss será 100% do valor da posição 

      sl = NormalizeDouble(price + (stopLossValue / price), _Digits);  // Ajustar o SL para o preço equivalente 

   } 

 

   // Verificar se o Stop Loss é válido (distância mínima do preço atual) 

   if (MathAbs(price - sl) < stopLevel * _Point) 

   { 

      Print("Erro: Stop Loss inválido, deve estar a pelo menos ", stopLevel, " pontos do preço."); 

      return; 

   } 

 

   // Envio da ordem 

   MqlTradeRequest request = {}; 

   MqlTradeResult result = {}; 

 

   request.action = TRADE_ACTION_DEAL; 

   request.symbol = _Symbol; 

   request.volume = lotSize; 

   request.price = price; 

   request.sl = sl; 

   request.tp = NormalizeDouble(price + (minGain / lotSize), _Digits);  // Ajusta o Take Profit para garantir 1.47% de ganho 

   request.deviation = 20; 

   request.type = (ENUM_ORDER_TYPE) orderType; 

   request.type_filling = ORDER_FILLING_IOC; 

 

   if (OrderSend(request, result)) 

   { 

      Print("Ordem enviada com sucesso! Ticket: ", result.order); 

   } 

   else 

   { 

      Print("Erro ao enviar ordem: ", result.retcode); 

   } 

} 

 

//+------------------------------------------------------------------+ 

//| Função Trailing Stop baseado no Parabolic SAR                    | 

//+------------------------------------------------------------------+ 

void TrailingStopBySAR(const long magic=-1, const int trailing_step_pt=0, const int trailing_start_pt=0) 

{ 

   double sar = GetSARData(SAR_DATA_INDEX); 

 

   if (sar == EMPTY_VALUE) 

      return; 

 

   TrailingStopByValue(sar, magic, trailing_step_pt, trailing_start_pt); 

} 

 

//+------------------------------------------------------------------+ 

//| Função para obter dados do Parabolic SAR                         | 

//+------------------------------------------------------------------+ 

double GetSARData(const int index) 

{ 

   double array[1]; 

   ResetLastError(); 

   if (CopyBuffer(ExtHandleSAR, 0, index, 1, array) != 1) 

   { 

      PrintFormat("%s: Falha ao copiar dados do SAR. Erro %d", __FUNCTION__, GetLastError()); 

      return (EMPTY_VALUE); 

   } 

   return (array[0]); 

} 

 

//+------------------------------------------------------------------+ 

//| Função para verificar critérios de modificação de StopLoss       | 

//+------------------------------------------------------------------+ 

bool CheckCriterion(ENUM_POSITION_TYPE pos_type, double pos_open, double pos_sl, double value_sl, 

                    int trailing_step_pt, int trailing_start_pt, MqlTick &tick) 

{ 

   if (NormalizeDouble(pos_sl - value_sl, Digits()) == 0) 

      return false; 

 

   double trailing_step = trailing_step_pt * Point(); 

   double stop_level = StopLevel() * _Point; 

   int pos_profit_pt = 0; 

 

   switch (pos_type) 

   { 

      case POSITION_TYPE_BUY: 

         pos_profit_pt = int((tick.bid - pos_open) / Point()); 

         if (tick.bid - stop_level > value_sl && 

             pos_sl + trailing_step < value_sl && 

             (trailing_start_pt == 0 || pos_profit_pt > trailing_start_pt)) 

            return true; 

         break; 

 

      case POSITION_TYPE_SELL: 

         pos_profit_pt = int((pos_open - tick.ask) / Point()); 

         if (tick.ask + stop_level < value_sl && 

             (pos_sl - trailing_step > value_sl || pos_sl == 0) && 

             (trailing_start_pt == 0 || pos_profit_pt > trailing_start_pt)) 

            return true; 

         break; 

 

      default: break; 

   } 

 

   return false; 

} 

 

//+------------------------------------------------------------------+ 

//| Função para modificar o StopLoss                                 | 

//+------------------------------------------------------------------+ 

bool ModifySL(const ulong ticket, const double stop_loss) 

{ 

   ResetLastError(); 

   if (!PositionSelectByTicket(ticket)) 

   { 

      PrintFormat("%s: Falha ao selecionar posição pelo ticket %I64u. Erro %d", __FUNCTION__, ticket, GetLastError()); 

      return false; 

   } 

 

   MqlTradeRequest request = {}; 

   MqlTradeResult result = {}; 

 

   request.action = TRADE_ACTION_SLTP; 

   request.symbol = PositionGetString(POSITION_SYMBOL); 

   request.magic = PositionGetInteger(POSITION_MAGIC); 

   request.tp = PositionGetDouble(POSITION_TP); 

   request.position = ticket; 

   request.sl = NormalizeDouble(stop_loss, (int) SymbolInfoInteger(Symbol(), SYMBOL_DIGITS)); 

 

   if (!OrderSend(request, result)) 

   { 

      PrintFormat("%s: OrderSend() falhou ao modificar posição #%I64u. Erro %d", __FUNCTION__, ticket, GetLastError()); 

      return false; 

   } 

 

   return true; 

} 

 