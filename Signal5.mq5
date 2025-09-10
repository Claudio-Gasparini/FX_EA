//+------------------------------------------------------------------+
//| Signal5.mq5 from previous Signal_Indicator_EMA_ADX_RSI.mq5(v1.4) |
//| called by EA_5_Signal.mq5                                           |
//| Display EMA ADX RSI crossover + angle filter                     |
//| di Claudio Gasparini                                             |
//+------------------------------------------------------------------+
#property indicator_chart_window
#property indicator_buffers 3 
#property indicator_plots   3
#property indicator_label1  "BUY"
#property indicator_type1   DRAW_ARROW
#property indicator_color1  clrLime
#property indicator_width1  1
#property indicator_label2  "SELL"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrRed
#property indicator_width2  1
#property indicator_label3  "Signal"
#property indicator_type3   DRAW_NONE
#property indicator_color3  clrGold
#property indicator_width3  1

//==== INPUTS ====
input int    EMA_Fast          = 9;
input int    EMA_Slow          = 21;
input ENUM_APPLIED_PRICE Price = PRICE_CLOSE;
input int    RSI_Period        = 14;
input double RSI_Bull          = 55.0;
input double RSI_Bear          = 45.0;
input int    ADX_Period        = 14;
input double ADX_Min           = 20.0;
input bool   ADX_MustRise      = true;
input int    MinBarsBetweenSignals = 3;
input int    SignalBarShift        = 1;
input bool Debug = true;
//Nuovo: filtro angolo
input bool   UseAngleFilter    = true;
input double MinAngleDeg       = 60.0;

//==== BUFFERS =======
double bufBuy[];
double bufSell[];
double bufSignal[];

//==== HANDLES =======
int hMA_fast = INVALID_HANDLE;
int hMA_slow = INVALID_HANDLE;
int hRSI     = INVALID_HANDLE;
int hADX     = INVALID_HANDLE;

int OnInit()
{
   SetIndexBuffer(0, bufBuy,    INDICATOR_DATA);
   SetIndexBuffer(1, bufSell,   INDICATOR_DATA);
   SetIndexBuffer(2, bufSignal, INDICATOR_DATA);
   ArraySetAsSeries(bufBuy, true);
   ArraySetAsSeries(bufSell, true);
   ArraySetAsSeries(bufSignal, true);

   PlotIndexSetInteger(0, PLOT_ARROW, 233);
   PlotIndexSetInteger(1, PLOT_ARROW, 234);

   hMA_fast = iMA(_Symbol, PERIOD_CURRENT, EMA_Fast, 0, MODE_EMA, Price);
   hMA_slow = iMA(_Symbol, PERIOD_CURRENT, EMA_Slow, 0, MODE_EMA, Price);
   hRSI     = iRSI(_Symbol, PERIOD_CURRENT, RSI_Period, Price);
   hADX     = iADX(_Symbol, PERIOD_CURRENT, ADX_Period);

   if(hMA_fast == INVALID_HANDLE || hMA_slow == INVALID_HANDLE || hRSI == INVALID_HANDLE || hADX == INVALID_HANDLE)
   {
      Print("Handle error: ", GetLastError());
      return INIT_FAILED;
   }

   IndicatorSetString(INDICATOR_SHORTNAME,
                      StringFormat("SIG EMA(%d/%d)+ADX+RSI+Angolo",
                                   EMA_Fast, EMA_Slow));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(hMA_fast != INVALID_HANDLE) IndicatorRelease(hMA_fast);
   if(hMA_slow != INVALID_HANDLE) IndicatorRelease(hMA_slow);
   if(hRSI     != INVALID_HANDLE) IndicatorRelease(hRSI);
   if(hADX     != INVALID_HANDLE) IndicatorRelease(hADX);
}

// Calcolo angolo in gradi tra due prezzi
double GetAngleDeg(double fast, double slow, int bars)
{
   double rise = (fast-slow) / _Point;
   double run = (double)bars;
   if(run == 0.0) return 0.0;
   double angleRad = atan(rise / run); // CORRETTO
   return MathAbs(angleRad * 180.0 / M_PI);
}
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double   &open[],
                const double   &high[],
                const double   &low[],
                const double   &close[],
                const long     &tick_volume[],
                const long     &volume[],
                const int      &spread[])
{
   int limit = rates_total - prev_calculated;
   if(prev_calculated > 0)
      limit++;

   for(int b = limit - 1; b >= 0; b--)
   {
      double maF[2], maS[2], rsi[2], adx[2], diPlus[2], diMinus[2];
      if(CopyBuffer(hMA_fast, 0, b, 2, maF)     < 2) continue;
      if(CopyBuffer(hMA_slow, 0, b, 2, maS)     < 2) continue;
      if(CopyBuffer(hRSI,     0, b, 2, rsi)     < 2) continue;
      if(CopyBuffer(hADX,     0, b, 2, adx)     < 2) continue;
      if(CopyBuffer(hADX,     1, b, 2, diPlus)  < 2) continue;
      if(CopyBuffer(hADX,     2, b, 2, diMinus) < 2) continue;

      int s = b - SignalBarShift;
      if(s < 0) continue;

      bufBuy[s] = EMPTY_VALUE;
      bufSell[s] = EMPTY_VALUE;
      bufSignal[s] = 0.0;

      bool crossUp   = (maF[0] > maS[0]) && (maF[1] <= maS[1]);
      bool crossDown = (maF[0] < maS[0]) && (maF[1] >= maS[1]);

      bool rsiBull = (rsi[0] >= RSI_Bull);
      bool rsiBear = (rsi[0] <= RSI_Bear);
      bool adxOk   = (adx[0] >= ADX_Min);
      bool diBull  = (diPlus[0] > diMinus[0]);
      bool diBear  = (diMinus[0] > diPlus[0]);
      bool adxRising = (!ADX_MustRise) || (adx[0] >= adx[1]);

      bool canSignal = true;
      if(MinBarsBetweenSignals > 0)
      {
         for(int i = 1; i <= MinBarsBetweenSignals; i++)
         {
            if(s+i < rates_total && bufSignal[s+i] != 0.0)
            {
               canSignal = false;
               break;
            }
         }
      }

      // ✅ Filtro angolo
      bool angleOK = true;
      if(UseAngleFilter)
      {
         double angle = GetAngleDeg(maF[0], maS[0], 1);
         angleOK = (angle >= MinAngleDeg);
      }

      double off = 2.0 * _Point;

      if(crossUp && rsiBull && adxOk && diBull && adxRising && angleOK && canSignal)
      {
         bufBuy[s] = low[b] - off;
         bufSignal[s] = +1.0;
      }
// SOSTITUITO PERCHè frecce solo UP 
//      else if(crossDown && rsiBear && adxOk && diBear && adxRising && angleOK && canSignal)
//      {
//         bufSell[s] = high[b] + off;
//         bufSignal[s] = -1.0;
//      }
// FINE sostituito

else if(crossDown && rsiBear && adxOk && diBear && adxRising && angleOK && canSignal)
{
   PrintFormat("SELL CONDIZIONI OK @ %s | RSI=%.2f ADX=%.2f DI+=%.2f DI-=%.2f", TimeToString(time[b]), rsi[0], adx[0], diPlus[0], diMinus[0]);
   bufSell[s] = high[b] + off;
   bufSignal[s] = -1.0;
}
else
{
   // log condizioni fallite per SELL
   if(Debug && b < 10) // solo prime 10 barre per evitare spam
      PrintFormat("NO SELL @ %s | crossDown=%s rsiBear=%s adxOk=%s diBear=%s adxRising=%s angleOK=%s",
         TimeToString(time[b]),
         (crossDown?"OK":"no"),
         (rsiBear?"OK":"no"),
         (adxOk?"OK":"no"),
         (diBear?"OK":"no"),
         (adxRising?"OK":"no"),
         (angleOK?"OK":"no"));
}

   
///// AGGIUNTA TEMPORANEA LOG di caontrollo per le frecce DOWN
//     if(bufSignal[s] != 0.0)
//      PrintFormat("SIGNAL %s @ %s | RSI=%.2f ADX=%.2f DI+=%.2f DI-=%.2f",
//               (bufSignal[s]>0 ? "BUY" : "SELL"), TimeToString(time[b]),
//               rsi[0], adx[0], diPlus[0], diMinus[0]);
//
//// FINE AGGIUNTA
  }
   return rates_total;
}
