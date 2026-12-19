//+------------------------------------------------------------------+
//|                                          BRV6_GUARDIAN_SEXTA.mq5 |
//|  GUARDIAO DA SEMANA: fecha tudo na sexta na hora combinada e       |
//|  mantem a conta travada ate a abertura da segunda.                 |
//|  NAO abre ordem nenhuma. So fecha e vigia.                         |
//|                                                                    |
//|  Regra do dono da conta: operar ate sexta ao meio-dia e encerrar.  |
//|  Horario usado = horario do SERVIDOR (local = servidor - 5h).      |
//+------------------------------------------------------------------+
#property copyright "BRV6"
#property version   "1.00"
#property description "Fecha todas as posicoes na sexta na hora configurada e bloqueia ate segunda. Nao abre ordens."

#include <Trade/Trade.mqh>
CTrade trade;

input group "=== LIGA / DESLIGA ==="
input bool   InpAtivo            = false;  // ATIVO? (false = nao faz nada, so mostra o painel)
input group "=== REGRA DA SEMANA ==="
input int    InpSextaHr          = 12;     // Sexta: hora do servidor para fechar tudo
input int    InpSegAbrirHr       = 0;      // Segunda: hora do servidor para liberar
input bool   InpFecharTudo       = true;   // Fechar TODAS as posicoes no horario
input bool   InpBloquearNovas    = true;   // Se aparecer posicao nova no periodo fechado, fecha
input bool   InpIgnorarManuais   = false;  // Ignorar posicoes sem magic (manuais)
input string InpMagics           = "";     // Magics a fechar (vazio = todos). Separar por ;
input group "=== PAINEL ==="
input bool   InpMostrarPainel    = true;
input int    InpPainelX          = 12;
input int    InpPainelY          = 12;
input color  InpCorAberto        = C'30,120,60';
input color  InpCorFechado       = C'140,40,40';
input color  InpCorFundo         = C'22,22,26';

#define GRD_PFX "GRD_SEM_"

//+------------------------------------------------------------------+
//| Estado da semana pelo horario do servidor                        |
//+------------------------------------------------------------------+
bool SemanaFechada(const datetime t)
{
   MqlDateTime dt;
   TimeToStruct(t, dt);
   int dow = dt.day_of_week;           // 0=domingo ... 5=sexta, 6=sabado

   if(dow == 5 && dt.hour >= InpSextaHr)  return true;   // sexta, depois da hora
   if(dow == 6)                            return true;   // sabado
   if(dow == 0)                            return true;   // domingo
   if(dow == 1 && dt.hour < InpSegAbrirHr) return true;   // segunda, antes de abrir

   return false;
}

string NomeEstado(const bool fechada)
{
   if(!InpAtivo)
      return "GUARDIAN DESLIGADO";
   if(fechada)
      return StringFormat("SEMANA ENCERRADA - reabre segunda %02dh", InpSegAbrirHr);
   return StringFormat("SEMANA ABERTA - fecha sexta %02dh", InpSextaHr);
}

//+------------------------------------------------------------------+
bool MagicNaLista(const long mg)
{
   if(InpMagics == "")
      return true;
   string lista[];
   int n = StringSplit(InpMagics, ';', lista);
   for(int i = 0; i < n; i++)
   {
      string s = lista[i];
      StringTrimLeft(s);
      StringTrimRight(s);
      if(s == "")
         continue;
      if((long)StringToInteger(s) == mg)
         return true;
   }
   return false;
}

//+------------------------------------------------------------------+
int FechaPosicoes(const string motivo)
{
   int fechadas = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk))
         continue;

      long   mg  = (long)PositionGetInteger(POSITION_MAGIC);
      string sym = PositionGetString(POSITION_SYMBOL);

      if(InpIgnorarManuais && mg == 0)
         continue;
      if(!MagicNaLista(mg))
         continue;

      double vol = PositionGetDouble(POSITION_VOLUME);
      double lucro = PositionGetDouble(POSITION_PROFIT);

      if(trade.PositionClose(tk))
      {
         fechadas++;
         PrintFormat("GUARDIAN: fechou %s %.2f magic %I64d | motivos=%s | lucro=%.2f",
                     sym, vol, mg, motivo, lucro);
      }
      else
      {
         PrintFormat("GUARDIAN: FALHOU ao fechar %s #%I64u | ret=%d %s",
                     sym, tk, trade.ResultRetcode(), trade.ResultComment());
      }
   }
   return fechadas;
}

//+------------------------------------------------------------------+
void Painel(const bool fechada, const int posicoes, const int fechadasHoje)
{
   if(!InpMostrarPainel)
      return;

   string bg = GRD_PFX + "BG";
   int    linhas = 3;
   int    larg = 330;
   int    alt  = 16 + linhas * 14;

   if(ObjectFind(0, bg) < 0)
   {
      ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, InpPainelX - 6);
      ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, InpPainelY - 6);
      ObjectSetInteger(0, bg, OBJPROP_XSIZE, larg);
      ObjectSetInteger(0, bg, OBJPROP_YSIZE, alt);
      ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, bg, OBJPROP_COLOR, InpCorAberto);
      ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, InpCorFundo);
      ObjectSetInteger(0, bg, OBJPROP_BACK, false);
      ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, bg, OBJPROP_ZORDER, 0);
   }
   ObjectSetInteger(0, bg, OBJPROP_COLOR, fechada ? InpCorFechado : InpCorAberto);

   string txt[3];
   color  cl[3];
   txt[0] = NomeEstado(fechada);
   cl[0]  = fechada ? InpCorFechado : InpCorAberto;
   txt[1] = StringFormat("Agora servidor: %s | posicoes abertas: %d",
                         TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES), posicoes);
   cl[1]  = clrSilver;
   txt[2] = StringFormat("Fechadas por mim hoje: %d | Fechar=%s Bloquear=%s",
                         fechadasHoje, (InpFecharTudo ? "ON" : "OFF"),
                         (InpBloquearNovas ? "ON" : "OFF"));
   cl[2]  = clrGray;

   for(int i = 0; i < 3; i++)
   {
      string nm = GRD_PFX + "L" + IntegerToString(i);
      if(ObjectFind(0, nm) < 0)
      {
         ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nm, OBJPROP_ZORDER, 10);
         ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
         ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
      }
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, InpPainelX);
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, InpPainelY + i * 14);
      ObjectSetString(0, nm, OBJPROP_TEXT, txt[i]);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, cl[i]);
   }
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
int  gFechadasHoje = 0;
datetime gDiaControle = 0;

void OnTimer()
{
   datetime agora = TimeCurrent();
   MqlDateTime dt;
   TimeToStruct(agora, dt);
   datetime inicioDia = StringToTime(StringFormat("%04d.%02d.%02d 00:00",
                                                  dt.year, dt.mon, dt.day));
   if(inicioDia != gDiaControle)
   {
      gDiaControle  = inicioDia;
      gFechadasHoje = 0;
   }

   bool fechada = SemanaFechada(agora);

   if(InpAtivo && fechada)
   {
      if(InpFecharTudo || InpBloquearNovas)
      {
         int n = FechaPosicoes(InpFecharTudo ? "sexta/semana" : "posicao nova no periodo fechado");
         gFechadasHoje += n;
      }
   }

   Painel(fechada, PositionsTotal(), gFechadasHoje);
}

void OnTick()
{
   // Trabalho fica no timer; OnTick mantem o EA vivo para o painel.
}

//+------------------------------------------------------------------+
int OnInit()
{
   if(InpSextaHr < 0 || InpSextaHr > 23)
   {
      Print("GUARDIAN: InpSextaHr invalido (0..23).");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpSegAbrirHr < 0 || InpSegAbrirHr > 23)
   {
      Print("GUARDIAN: InpSegAbrirHr invalido (0..23).");
      return INIT_PARAMETERS_INCORRECT;
   }

   trade.SetDeviationInPoints(30);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetExpertMagicNumber(0);   // nao abre; usado so para fechar por ticket

   EventSetTimer(3);
   PrintFormat("GUARDIAN iniciado. Ativo=%s | fecha sexta %02dh | reabre segunda %02dh | fechar=%s | bloquear=%s | magics=[%s]",
               (InpAtivo ? "SIM" : "NAO"), InpSextaHr, InpSegAbrirHr,
               (InpFecharTudo ? "ON" : "OFF"), (InpBloquearNovas ? "ON" : "OFF"), InpMagics);
   if(!InpAtivo)
      Print("GUARDIAN: DESLIGADO. Marque InpAtivo=true para ele agir.");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, GRD_PFX);
   ChartRedraw(0);
}
//+------------------------------------------------------------------+
