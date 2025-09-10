//+------------------------------------------------------------------+
//|  EA_5_Signal.mq5  Expert Advisor v.6 call Indicator Signal5.mq5|
//|  https://www.mql5.com       di Claudio Gasparini                 |
//| View EMA Alligator ADX RSI angle                         |
//|  06/09/25 - Aggiunto ATR                                         |
//+------------------------------------------------------------------+
#property strict
#include <Trade/Trade.mqh>
CTrade trade;
bool gWaitIndicatorReady = false;
// ===== Indicator =====
input string IndicatorName = "Signal5";
input int    SignalBuffer      = 2;     // SignalBuffer  (+1/-1/0)
// (opz.) Pass-through parametri indicatore
input bool   PassIndicatorParams = true;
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
input int    SignalBarShift    = 1;
input int    BackfillBars      = 200;       // BackfillBars
input int    IndicatorBackfill = 200;       // IndicatorBackfill
// ===== EA behaviour =====
input bool   OnlyOnBarClose    = true;      // OnlyOnBarClose
input bool   DrawArrows        = true;      // dDrawArrows
input bool   ShowPanel         = true;      // ShowPanel
input bool   Debug             = true;      // Debug
input bool   AttachIndicatorToChart = true; // AttachIndicatorToChart

// ===== Filtri =====
// TEST FILTRI temporanei per pesting
input bool   UseSessionFilter= true;   // UseSessionFilter
input bool   UseSpreadFilter = true;   // UseSpreadFilter
input bool   EnableTrading   = false;  // EnableTrading

input int    SessionStartHour= 8;     // SessionStartHour
input int    SessionEndHour  = 23;    // SessionEndHour
input int    MaxSpreadPoints = 25;   // MaxSpreadPoints

// ===== Trading (opzionale) =====
input ulong  Magic           = 102;     // Magic
input bool   UseRiskMM       = false;   // UseRiskMM
input double RiskPercent     = 1.0;     // RiskPercent
input double FixedLots       = 0.10;    // FixedLots
input int    ATR_Period      = 14;
input double SL_ATR          = 1.5;     // SL = 1.5*ATR (prezzo)
input double TP_ATR          = 2.0;     // TP = 2.0*ATR (prezzo)

// ===== Panel =====
input ENUM_BASE_CORNER PanelCorner = CORNER_RIGHT_LOWER;
input int    PanelX = 260;
input int    PanelY = 90;
input int    PanelWidth  = 260;
input int    PanelHeight = 100;
input int    PanelFontSize = 9;
input color  PanelBgColor  = clrAliceBlue;
input color  PanelTextColor= clrBlue;
input color  PanelBorder   = clrSlateGray;

// --------- Handles & state ---------
int      hInd = INVALID_HANDLE;
int      hATR = INVALID_HANDLE;
datetime lastBar = 0;
datetime lastArrowBar = 0;
const string PANEL_OBJ_BG   = "SIGPANEL_BG";
const string PANEL_OBJ_TEXT = "SIGPANEL_TEXT";
const double offset = 6*_Point;  // era 2 valore per spostare la freccia
string gIndicatorNameUsed = ""; // nome realmente usato per iCustom

// ================= Utilities =================
void TrimBoth(string &s){ StringTrimLeft(s); StringTrimRight(s); }

// aggiunta 2
string CleanIndicatorName(string s){
  StringTrimLeft(s); StringTrimRight(s);
  if(StringLen(s)>=11 && StringSubstr(s,0,11)=="Indicators\\")
  s = StringSubstr(s,11);
  int p = StringFind(StringToLower(s), ".ex5");
  if(p>=0) s = StringSubstr(s,0,p);
  return s;
}

// fine 
string SanitizeIndicatorName(string s)


{
  int eq = StringFind(s, "=");
  if(eq >= 0) s = StringSubstr(s, eq+1);
  TrimBoth(s);
  int n = (int)StringLen(s);
  if(n>=2)
  {
    int c0 = (int)StringGetCharacter(s,0), c1 = (int)StringGetCharacter(s,n-1);
    if( (c0=='"' && c1=='"') || (c0=='\'' && c1=='\'') ) s = StringSubstr(s,1,n-2);
  }
  StringReplace(s,"/","\\"); TrimBoth(s);
  return s;
}

int MakeHandle(const string name)
{
  if(PassIndicatorParams)
    return iCustom(_Symbol, PERIOD_CURRENT, name,
                   EMA_Fast, EMA_Slow, Price,
                   RSI_Period, RSI_Bull, RSI_Bear,
                   ADX_Period, ADX_Min, ADX_MustRise,
                   MinBarsBetweenSignals, SignalBarShift);
  return iCustom(_Symbol, PERIOD_CURRENT, name);
}

bool InSession()
{
  if(!UseSessionFilter) return true;
  MqlDateTime t; TimeToStruct(TimeCurrent(), t);
  if(SessionStartHour<=SessionEndHour) return (t.hour>=SessionStartHour && t.hour<SessionEndHour);
  return (t.hour>=SessionStartHour || t.hour<SessionEndHour); // attraversa mezzanotte
}

bool SpreadOk()
{
  if(!UseSpreadFilter) return true;
  long spr; if(!SymbolInfoInteger(_Symbol, SYMBOL_SPREAD, spr)) return true;
  return (spr <= MaxSpreadPoints);
}

double GetATR() // ATR su barra chiusa
{
  if(hATR==INVALID_HANDLE) return 0.0;
  double a[]; ArraySetAsSeries(a,true);
  if(CopyBuffer(hATR, 0, 0, 2, a) < 2) return 0.0;
  return a[1];
}

// Corretto: Ho aggiunto la stampa di debug inserito nella versione errata dentro OnTick

// AGGIUNTa per le doppie frecce
// variabile globale o static dentro a DrawSignalArrow

void DrawSignalArrow(datetime barTime, double s)
{
  if(!DrawArrows || MathAbs(s) < 0.5) return;

  // Previeni doppio disegno sulla stessa barra
  if(barTime == lastArrowBar)
      return;

  if(Debug) 
    PrintFormat("DrawSignalArrow chiamata | barTime=%s | s=%.2f", TimeToString(barTime), s);

  double hh[], ll[];
  ArraySetAsSeries(hh, true);
  ArraySetAsSeries(ll, true);

  int shift = iBarShift(_Symbol, PERIOD_CURRENT, barTime);
  if(shift < 0) return;

  if(CopyHigh(_Symbol, PERIOD_CURRENT, shift, 1, hh) < 1) return;
  if(CopyLow (_Symbol, PERIOD_CURRENT, shift, 1, ll) < 1) return;

  string name = StringFormat("EA_SIG_%s_%I64d", (s > 0 ? "BUY" : "SELL"), (long)barTime);

  if(ObjectFind(0, name) != -1)
  {
    lastArrowBar = barTime;
    return;
  }

  const double offset = 2 * _Point; // personalizza l'offset come vuoi

  if(s > 0)
  {
    ObjectCreate(0, name, OBJ_ARROW_UP, 0, barTime, ll[0] - offset);
    ObjectSetInteger(0, name, OBJPROP_COLOR, clrLime);
  }
  else
  {
    ObjectCreate(0, name, OBJ_ARROW_DOWN, 0, barTime, hh[0] + offset);
    ObjectSetInteger(0, name, OBJPROP_COLOR, clrRed);
  }
  ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);

  lastArrowBar = barTime;
}

// sostituito da 147 "void DrawSignalArrow" per le doppie frecce
//void DrawSignalArrow(datetime barTime, double s)
//{
//  if(!DrawArrows || MathAbs(s)<0.5) return;
//  // if(barTime==lastArrowBar) return; // Disabilitato TEMPORANEAMENTE  per essere sicuri che la funzione disegni
//
//  if(Debug) 
//  PrintFormat("DrawSignalArrow chiamata | barTime=%s | s=%.2f", TimeToString(barTime), s);
//
//  double hh[], ll[]; ArraySetAsSeries(hh,true); ArraySetAsSeries(ll,true);
//  
//  // Per disegnare sulla barra chiusa (shift 1), devo chiedere i dati a partire da quell'indice
//  int shift = iBarShift(_Symbol, PERIOD_CURRENT, barTime);
//  if(shift < 0) return; // Non è  possibile trovare la barra
//  
//  if(CopyHigh(_Symbol, PERIOD_CURRENT, shift, 1, hh) < 1) return;
//  if(CopyLow (_Symbol, PERIOD_CURRENT, shift, 1, ll) < 1) return;
//
//  string name = StringFormat("EA_SIG_%s_%I64d", (s>0?"BUY":"SELL"), (long)barTime);
//  if(ObjectFind(0,name)!=-1) { lastArrowBar = barTime; return; }
//
//  if(s>0)
//  // offset definisce posizione freccia sopra o sotto
//  {
//    ObjectCreate(0, name, OBJ_ARROW_UP, 0, barTime, ll[0]- offset); // Uso indice 0 perché ha copiato solo un valore
//    ObjectSetInteger(0, name, OBJPROP_COLOR, clrLime);
//  }
//  else
//  {
//    ObjectCreate(0, name, OBJ_ARROW_DOWN, 0, barTime, hh[0] + offset); // Uso indice 0 perché ha copiato solo un valore
//    ObjectSetInteger(0, name, OBJPROP_COLOR, clrRed);
//  }
//  ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
//  lastArrowBar = barTime;
//}


void BackfillArrows(int bars)
{
  if(hInd==INVALID_HANDLE || !DrawArrows) return;
  
  int total = (int)Bars(_Symbol, PERIOD_CURRENT);
  if(total < 3) return;

  int cnt = MathMax(1, MathMin(bars, total-2)); 
  double sig[]; datetime tt[];
  ArraySetAsSeries(sig,true); ArraySetAsSeries(tt,true);

  if(CopyBuffer(hInd, SignalBuffer, 1, cnt, sig) < cnt) return; // Parto da shift 1 per cnt barre
  if(CopyTime  (_Symbol, PERIOD_CURRENT, 1, cnt, tt) < cnt) return;

  for(int i = cnt-1; i >= 0; --i) // Itero sull'array copiato
  {
    double s = sig[i];
    if(MathAbs(s) > 0.5)
      DrawSignalArrow(tt[i], s);
  }
}

void CloseOppositeIfAny(int wantDir /*+1 long / -1 short*/)
{
  if(!PositionSelect(_Symbol)) return;
  long type = (long)PositionGetInteger(POSITION_TYPE);
  if( (wantDir>0 && type==POSITION_TYPE_SELL) ||
      (wantDir<0 && type==POSITION_TYPE_BUY) )
  {
    trade.PositionClose(_Symbol);
  }
}

double NormalizeLots(double lots)
{
  double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
  double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
  double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
  if(step<=0) step=0.01;
  lots = MathMax(minLot, MathMin(maxLot, lots));
  return MathFloor(lots/step)*step;
}

double LotsFromRisk(double stopPoints)
{
  if(stopPoints<=0) return FixedLots;
  double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
  double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
  if(ts<=0) return FixedLots;
  double valuePerPointPerLot = tv * (_Point/ts);       // valore per punto per 1.00 lot
  double riskMoney = AccountInfoDouble(ACCOUNT_BALANCE) * (RiskPercent/100.0);
  double lots = riskMoney / (stopPoints * valuePerPointPerLot);
  return NormalizeLots(lots);
}

// Legge fino a N barre per trovare l'ultimo segnale valido
bool ReadLastSignal(int h, int bufIndex, double &signal, datetime &sigBarTime) {
  signal = 0.0;
  sigBarTime = 0;
  if(h == INVALID_HANDLE) return false;
  int n = 3;                                       // Esamina le ultime 3 barre
  double sigArr[];
  datetime timeArr[];
  ArraySetAsSeries(sigArr, true);
  ArraySetAsSeries(timeArr, true);
  if(CopyBuffer(h, bufIndex, 1, n, sigArr) < n) return false;   // se 1 = barra chiusa
  if(CopyTime(_Symbol, PERIOD_CURRENT, 1, n, timeArr) < n) return false;

  for(int i=0; i<n; i++) {
    if(MathAbs(sigArr[i]) > 0.5) {
      signal = sigArr[i];
      sigBarTime = timeArr[i];
      return true;
    }
  }
  return false;
}

void CreateOrUpdatePanel()
{
  if(!ShowPanel) { Comment(""); return; }

  if(ObjectFind(0, PANEL_OBJ_BG)==-1)
  {
    ObjectCreate(0, PANEL_OBJ_BG, OBJ_RECTANGLE_LABEL, 0, 0, 0);
    ObjectSetInteger(0, PANEL_OBJ_BG, OBJPROP_CORNER, PanelCorner);
    ObjectSetInteger(0, PANEL_OBJ_BG, OBJPROP_XDISTANCE, PanelX);
    ObjectSetInteger(0, PANEL_OBJ_BG, OBJPROP_YDISTANCE, PanelY);
    ObjectSetInteger(0, PANEL_OBJ_BG, OBJPROP_XSIZE, PanelWidth);
    ObjectSetInteger(0, PANEL_OBJ_BG, OBJPROP_YSIZE, PanelHeight);
    ObjectSetInteger(0, PANEL_OBJ_BG, OBJPROP_COLOR, PanelBorder);
    ObjectSetInteger(0, PANEL_OBJ_BG, OBJPROP_BACK, true);
    ObjectSetInteger(0, PANEL_OBJ_BG, OBJPROP_STYLE, STYLE_SOLID);
    ObjectSetInteger(0, PANEL_OBJ_BG, OBJPROP_WIDTH, 1);
    ObjectSetInteger(0, PANEL_OBJ_BG, OBJPROP_SELECTABLE, false);
    ObjectSetInteger(0, PANEL_OBJ_BG, OBJPROP_HIDDEN, true);
  }
  if(ObjectFind(0, PANEL_OBJ_TEXT)==-1)
  {
    ObjectCreate(0, PANEL_OBJ_TEXT, OBJ_LABEL, 0, 0, 0);
    ObjectSetInteger(0, PANEL_OBJ_TEXT, OBJPROP_CORNER, PanelCorner);
    ObjectSetInteger(0, PANEL_OBJ_TEXT, OBJPROP_XDISTANCE, PanelX+6);
    ObjectSetInteger(0, PANEL_OBJ_TEXT, OBJPROP_YDISTANCE, PanelY+6);
    ObjectSetInteger(0, PANEL_OBJ_TEXT, OBJPROP_SELECTABLE, false);
    ObjectSetInteger(0, PANEL_OBJ_TEXT, OBJPROP_HIDDEN, true);
    ObjectSetInteger(0, PANEL_OBJ_TEXT, OBJPROP_BACK, true);
    ObjectSetInteger(0, PANEL_OBJ_TEXT, OBJPROP_BGCOLOR, PanelBgColor);
    ObjectSetInteger(0, PANEL_OBJ_TEXT, OBJPROP_COLOR,   PanelTextColor);
    ObjectSetInteger(0, PANEL_OBJ_TEXT, OBJPROP_FONTSIZE, PanelFontSize);
    ObjectSetString (0, PANEL_OBJ_TEXT, OBJPROP_FONT, "Consolas");
  }
}

void UpdatePanel(double lastSignal, int got, bool inSess, bool spreadOk, double atrVal)
{
  if(!ShowPanel) { if(!Debug) Comment(""); return; }
  string tf   = EnumToString((ENUM_TIMEFRAMES)_Period);
  string sdir = (lastSignal>0.5 ? "BUY" : (lastSignal<-0.5 ? "SELL" : "NEUTRAL"));
  long   spr  = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
  bool   conn = (bool)TerminalInfoInteger(TERMINAL_CONNECTED);
  string sprStatus   = (UseSpreadFilter ? (spr<=MaxSpreadPoints?"OK":"HIGH") : "OFF");
  string sessStatus  = (UseSessionFilter ? (inSess?"OK":"OUT") : "OFF");
  string tradeStatus = (EnableTrading ? "ON" : "OFF");
  string obcStatus   = (OnlyOnBarClose ? "true" : "false");

  string txt = StringFormat(
    "EA: Signal EMA/ADX/RSI\n"
    "Sym/TF : %s / %s\n"
    "Conn   : %s\n"
    "Spread : %ld (max %d) %s\n"
    "Session: %s  (%02d-%02d)\n"
    "Sig buf: %d  last=%.0f (%s)\n"
    "ATR(%d): %.5f\n"
    "Trading: %s  OnlyOnBarClose=%s",
    _Symbol, tf,
    (conn ? "OK" : "NO"),
    spr, MaxSpreadPoints, sprStatus,
    sessStatus, SessionStartHour, SessionEndHour,
    got, lastSignal, sdir,
    ATR_Period, atrVal,
    tradeStatus, obcStatus
  );

  ObjectSetString(0, PANEL_OBJ_TEXT, OBJPROP_TEXT, txt);
  if(Debug) Comment(txt);
}
  int hIndi=INVALID_HANDLE;
// ================= Lifecycle =================
string CleanIndicatorNamePreserveCase(string s){
   StringTrimLeft(s); StringTrimRight(s);
   StringReplace(s, "/", "\\");
   // toglie virgolette eventualmente
   int n = StringLen(s);
   if(n>=2){
      int c0 = StringGetCharacter(s,0), c1 = StringGetCharacter(s,n-1);
      if( (c0=='"' && c1=='"') || (c0=='\'' && c1=='\'') ) s = StringSubstr(s,1,n-2);
   }
   // rimuove prefisso "Indicators\" se presente (senza toccare il case del resto)
   
  return s;
}

// ================= Lifecycle =================

int OnInit()
{
    trade.SetExpertMagicNumber((int)Magic);
    
    // Questa parte del codice tenta di trovare l'indicatore
    string nm = CleanIndicatorNamePreserveCase(IndicatorName); 
    
    // rimuove eventuale prefisso Residuo "Indicators\"
    if(StringLen(nm)>=11 && StringSubstr(nm,0,11)=="Indicators\\")
        nm = StringSubstr(nm,11);
     // toglie warnings   
   int len = StringLen(nm);
 if(len >= 4 && StringToLower(StringSubstr(nm, len-4, 4)) == ".ex5")
  
     nm = StringSubstr(nm, 0, len-4);
   
    // rimuove .ex5 se presente
    int p = StringFind(StringToLower(nm), ".ex5"); 
    if(p>=0) nm = StringSubstr(nm,0,p);

    // 4 candidati per il nome dell'indicatore
    string cand[4];
    cand[0] = nm;           // es. "Signal4"
    cand[1] = nm + ".ex5";  // es. "Signal4.ex5"
    cand[2] = StringToUpper(nm);
    cand[3] = StringToUpper(nm)+".ex5";
    
    hInd = INVALID_HANDLE;
    for(int i=0; i<4; i++)
    {
        ResetLastError();
        int h = MakeHandle(cand[i]); // iCustom(..., cand[i], [parametri])
        int e = GetLastError();
        PrintFormat("TRY '%s' -> h=%d err=%d", cand[i], h, e);
        if(h != INVALID_HANDLE)
        { 
            hInd = h; 
            gIndicatorNameUsed = cand[i]; 
            break; 
        }
    }
    
    // Questo controllo ora funziona
    if(hInd == INVALID_HANDLE)
    {
        PrintFormat("FATAL: iCustom cannot load indicator '%s'. LastError=%d", IndicatorName, GetLastError());
        return INIT_FAILED;
    }

    if(AttachIndicatorToChart)
    {
        bool ok = ChartIndicatorAdd(0, 0, hInd);
         PrintFormat("ChartIndicatorAdd: %s hInd=%d name=%s", (ok ? "OK" : "FAIL"), hInd, gIndicatorNameUsed);

    }

    hATR = iATR(_Symbol, PERIOD_CURRENT, ATR_Period);
    if(hATR == INVALID_HANDLE)
    { 
        PrintFormat("iATR failed: err=%d", GetLastError()); 
        return INIT_FAILED; 
    }

    CreateOrUpdatePanel();

    if(Debug)
        PrintFormat("EA init OK: %s %s | hInd=%d BarsCalc=%d Name=%s",
                  _Symbol,
                  EnumToString((ENUM_TIMEFRAMES)_Period),
                  hInd,
                  (hInd==INVALID_HANDLE ? -1 : BarsCalculated(hInd)),
                  gIndicatorNameUsed);
    
    EventSetTimer(1); // Uso un timer per attendere che l'indicatore si carichi

    return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
  PrintFormat("EA deinit reason=%d", reason);
  if(hInd!=INVALID_HANDLE) IndicatorRelease(hInd);
  if(hATR!=INVALID_HANDLE) IndicatorRelease(hATR);
  if(ShowPanel)
  {
    ObjectDelete(0, PANEL_OBJ_BG);
    ObjectDelete(0, PANEL_OBJ_TEXT);
  }
  EventKillTimer();
}

void OnTimer()
{

  // Il timer serve solo a dare tempo all'indicatore di calcolare le barre iniziali
  int bc = (hInd==INVALID_HANDLE ? -1 : BarsCalculated(hInd));
  if(bc > 2)
  {
     if(Debug) PrintFormat("Indicator ready (BarsCalculated=%d). Drawing backfill arrows...", bc);
     BackfillArrows(BackfillBars);
     EventKillTimer(); // Elimino il timer dopo aver disegnato le frecce
  }
  else
  {
     if(Debug) PrintFormat("Warm-up timer: BarsCalculated=%d. Waiting...", bc);
  }
}


void OnTick()

{
datetime t[];
//
//// --- TEST VERIFICA: disegna freccia rossa sulla penultima barra ---
//ArraySetAsSeries(t, true);
//if (CopyTime(_Symbol, PERIOD_CURRENT, 0, 2, t) == 2)
//{
//    // usa la barra chiusa (shift 1)
//    DrawSignalArrow(t[1], -1.0);
//}
//
//// FINE TEST VERIFICA

  // === Gestione tempo e filtri ===
  ArraySetAsSeries(t, true);
  if(CopyTime(_Symbol, PERIOD_CURRENT, 0, 2, t) < 2) return;
  if(OnlyOnBarClose) {
    if(t[0] == lastBar) return;  // esce se NON è una NUOVA barra
  }
  lastBar = t[0];

  bool inSess = InSession();
  bool sprOK = SpreadOk();

  // === Lettura del segnale ===
  double s = 0.0;
  datetime sigBarTime = 0;
  bool ok = ReadLastSignal(hInd, SignalBuffer, s, sigBarTime);

  // Fallback su buffer BUY/SELL se necessario
  if(!ok) {
    double b=0.0, se=0.0;
    datetime bb=0, sb=0;
    bool okBuy  = ReadLastSignal(hInd, 0, b, bb);    // BUY
    bool okSell = ReadLastSignal(hInd, 1, se, sb);   // SELL
    if(okBuy  && b > 0.5) { s = +1.0; sigBarTime = bb; ok = true; }
    else if(okSell && se < -0.5) { s = -1.0; sigBarTime = sb; ok = true; }
  }

  // === Debug e pannello ===
  if(Debug)
    PrintFormat("Segnale su barra %s : s=%.2f ok=%s", TimeToString(sigBarTime), s, (ok ? "true" : "false"));
  UpdatePanel(s, ok ? 1 : 0, inSess, sprOK, GetATR());
  if(!ok) return;

  // === Disegna freccia SE segnale valido ===
  DrawSignalArrow(sigBarTime, s);

// === Trading automatico ===
    if(EnableTrading && MathAbs(s) > 0.5 && inSess && sprOK)
{
    double atr = GetATR();
// aggiunta per ATR < 5 pip - Devi verificare se è utile!!
   if(atr < 5 * _Point * 10)  // 5 pip
   {
      PrintFormat("Trade BLOCCATO: ATR=%.5f (<5 pip)", atr);
      return;
    }


    double atrPip = atr / _Point / 10.0;
   PrintFormat("ATR attuale = %.5f (circa %.2f pip)", atr, atrPip);
    if(atr <= 0) return;

    MqlTick tk;
    if(!SymbolInfoTick(_Symbol, tk)) return;

    double slDist = SL_ATR * atr;
    double tpDist = TP_ATR * atr;

    // Verifica StopLevel minimo richiesto dal broker
    long stopLevel;
    if(!SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL, stopLevel))
        stopLevel = 0;

    double minStop = stopLevel * _Point;

    if(slDist < minStop || tpDist < minStop)
    {
        PrintFormat("Trade BLOCCATO: SL/TP troppo vicini | SL=%.5f TP=%.5f MinStop=%.5f", slDist, tpDist, minStop);
        return;
    }
    double lots = FixedLots;
// AGGIUNTA 5 
// Calcolo margine richiesto e confronto con margine disponibile
double margin_required = 0.0;
ENUM_ORDER_TYPE orderType = (s > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
double price = (s > 0 ? tk.ask : tk.bid);

if(!OrderCalcMargin(orderType, _Symbol, lots, price, margin_required))
{
    Print("Errore nel calcolo del margine richiesto.");
    return;
}

double free_margin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
if(margin_required > free_margin)
{
    PrintFormat("Trade SKIPPED: margine richiesto %.2f > disponibile %.2f", margin_required, free_margin);
    return;
}
// fine aggiunta 5 

    if(UseRiskMM)
    {
        double stopPoints = slDist / _Point;
        lots = LotsFromRisk(stopPoints);
        if(lots <= 0) return;
    }

    if(s > 0) // BUY
    {
        CloseOppositeIfAny(+1);
        double sl = NormalizeDouble(tk.bid - slDist, _Digits); // SL sotto il prezzo BID
        double tp = NormalizeDouble(tk.bid + tpDist, _Digits); // TP sopra il prezzo BID
        trade.Buy(lots, _Symbol, tk.ask, sl, tp);
    }
    else // SELL
    {
        CloseOppositeIfAny(-1);
        double sl = NormalizeDouble(tk.ask + slDist, _Digits); // SL sopra il prezzo ASK
        double tp = NormalizeDouble(tk.ask - tpDist, _Digits); // TP sotto il prezzo ASK
        trade.Sell(lots, _Symbol, tk.bid, sl, tp);
    }
}
}
 
