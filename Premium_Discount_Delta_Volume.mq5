//+------------------------------------------------------------------+
//|                                                  Converted Script |
//|  Premium & Discount Delta Volume [BigBeluga] for MetaTrader 5    |
//|  Auto-generated from TradingView Pine Script by ChatGPT (gpt-5-codex) |
//|  Notes: the indicator recreates the core logic of the original   |
//|  Pine Script, translating drawing primitives to MetaTrader 5     |
//|  objects. Some visual nuances (text alignment, font sizing,      |
//|  update cadence) may differ because of platform limitations.     |
//+------------------------------------------------------------------+
#property copyright "Converted from Pine Script by ChatGPT"
#property link      "https://www.tradingview.com/"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE

#include <Math\Math.mqh>

input bool  InpShowSR          = true;                     // Show Support & Resistance Levels
input int   InpSRPeriod        = 50;                       // Premium & Discount Lookback Period
input bool  InpShowMacro       = true;                     // Show Macro Levels
input int   InpMacroPeriod     = 200;                      // Macro Lookback Period
input color InpDiscountColor   = clrDodgerBlue;            // Discount color (up)
input color InpPremiumColor    = clrTomato;                // Premium color (down)
input int   InpFutureBarsSR    = 50;                       // SR box extension (bars)
input int   InpFutureBarsMacro = 70;                       // Macro box extension (bars)

//--- dummy buffer required by MT5 even though we draw objects manually
double g_DummyBuffer[];

//--- prefixes to keep object names unique per indicator instance
string g_Prefix;

//--- cached last bar time to avoid duplicate heavy processing intra-bar
datetime g_LastProcessedBar = 0;

//--- helper forward declarations
void EnsureRectangle(const string name,
                     datetime time1,
                     double price1,
                     datetime time2,
                     double price2,
                     color border_color,
                     color bg_color,
                     const string text,
                     color text_color,
                     int text_size);
void EnsureHLine(const string name,
                 datetime time1,
                 double price1,
                 datetime time2,
                 double price2,
                 color clr,
                 ENUM_LINE_STYLE style);
void DeleteObjectIfExists(const string name);
datetime ShiftByBars(datetime anchor,int bars_forward);
string FormatVolume(double value);
color WithAlpha(color base,int alpha);

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
  {
   IndicatorSetString(INDICATOR_SHORTNAME,"Premium & Discount Delta Volume");
   SetIndexBuffer(0,g_DummyBuffer,INDICATOR_DATA);
   ArraySetAsSeries(g_DummyBuffer,true);
   PlotIndexSetInteger(0,PLOT_DRAW_TYPE,DRAW_NONE);

   // use a per-handle prefix to avoid clashes when indicator is attached multiple times
   g_Prefix = StringFormat("BB_PD_%d_",ChartID());
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0,g_Prefix);
  }

//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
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
   if(rates_total<2)
      return(rates_total);

   ArraySetAsSeries(time,true);
   ArraySetAsSeries(open,true);
   ArraySetAsSeries(high,true);
   ArraySetAsSeries(low,true);
   ArraySetAsSeries(close,true);
   ArraySetAsSeries(volume,true);

   int limit=rates_total-prev_calculated;
   if(prev_calculated>0)
      limit=1;

   for(int i=0;i<limit && i<rates_total;i++)
      g_DummyBuffer[i]=0.0;

   // only process heavy drawing logic on a new completed bar
   datetime currentBarTime=time[0];
   if(currentBarTime==g_LastProcessedBar)
      return(rates_total);
   g_LastProcessedBar=currentBarTime;

   int srCount = MathMin(InpSRPeriod,rates_total);
   int macroCount = MathMin(InpMacroPeriod,rates_total);

   double atr = iATR(NULL,0,200,0)*0.8;

   double srHighMax=-DBL_MAX,srHighMin=DBL_MAX,srLowMax=-DBL_MAX,srLowMin=DBL_MAX;
   double srPosVol=0.0,srNegVol=0.0;

   if(InpShowSR && srCount>0)
     {
      for(int i=0;i<srCount;i++)
        {
         double hi=high[i];
         double lo=low[i];
         if(hi>srHighMax) srHighMax=hi;
         if(hi<srHighMin) srHighMin=hi;
         if(lo>srLowMax) srLowMax=lo;
         if(lo<srLowMin) srLowMin=lo;

         double vol=(double)volume[i];
         if(close[i]>open[i])
            srPosVol+=vol;
         else if(close[i]<open[i])
            srNegVol+=vol;
        }
     }

   double srDelta=0.0;
   if(srPosVol>0.0)
      srDelta=(srNegVol/srPosVol+1.0)*100.0;
   srDelta=MathMax(-100.0,MathMin(100.0,srDelta));

   double macroHighMax=-DBL_MAX,macroHighMin=DBL_MAX,macroLowMax=-DBL_MAX,macroLowMin=DBL_MAX;
   double macroPosVol=0.0,macroNegVol=0.0;

   if(InpShowMacro && macroCount>0)
     {
      for(int i=0;i<macroCount;i++)
        {
         double hi=high[i];
         double lo=low[i];
         if(hi>macroHighMax) macroHighMax=hi;
         if(hi<macroHighMin) macroHighMin=hi;
         if(lo>macroLowMax) macroLowMax=lo;
         if(lo<macroLowMin) macroLowMin=lo;

         double vol=(double)volume[i];
         if(close[i]>open[i])
            macroPosVol+=vol;
         else if(close[i]<open[i])
            macroNegVol+=vol;
        }
     }

   double macroDelta=0.0;
   if(macroPosVol>0.0)
      macroDelta=(macroNegVol/macroPosVol+1.0)*100.0;
   macroDelta=MathMax(-100.0,MathMin(100.0,macroDelta));

   datetime srStartTime = srCount>0 ? time[MathMin(srCount-1,rates_total-1)] : time[0];
   datetime macroStartTime = macroCount>0 ? time[MathMin(macroCount-1,rates_total-1)] : time[0];

   datetime srEndTime = ShiftByBars(time[0],InpFutureBarsSR);
   datetime macroEndTime = ShiftByBars(time[0],InpFutureBarsMacro);

   if(InpShowSR && srCount>0)
     {
      double srUpperTop   = srHighMax + atr;
      double srUpperBottom= srHighMax;
      double srLowerTop   = srLowMin;
      double srLowerBottom= srLowMin - atr;

      EnsureRectangle(g_Prefix+"SR_UPPER",srStartTime,srUpperTop,srEndTime,srUpperBottom,
                      InpPremiumColor,WithAlpha(InpPremiumColor,100),
                      "PREMIUM: "+FormatVolume(srNegVol),
                      (color)ChartGetInteger(0,CHART_COLOR_FOREGROUND),8);
      EnsureRectangle(g_Prefix+"SR_LOWER",srStartTime,srLowerTop,srEndTime,srLowerBottom,
                      InpDiscountColor,WithAlpha(InpDiscountColor,100),
                      "DISCOUNT: "+FormatVolume(srPosVol),
                      (color)ChartGetInteger(0,CHART_COLOR_FOREGROUND),8);

      double mid = (srLowerTop + srUpperBottom)/2.0;
      EnsureHLine(g_Prefix+"SR_EQ",srStartTime,mid,srEndTime,mid,ChartGetInteger(0,CHART_COLOR_FOREGROUND),STYLE_DASH);

      color midColor = srDelta>=0 ? InpDiscountColor : InpPremiumColor;
      string midText = StringFormat("Delta Volume\n%.2f%%",srDelta);
      EnsureRectangle(g_Prefix+"SR_MID",srStartTime,srUpperBottom,srEndTime,srLowerTop,
                      clrNONE,WithAlpha(midColor,93),midText,midColor,10);
     }
   else
     {
      DeleteObjectIfExists(g_Prefix+"SR_UPPER");
      DeleteObjectIfExists(g_Prefix+"SR_LOWER");
      DeleteObjectIfExists(g_Prefix+"SR_EQ");
      DeleteObjectIfExists(g_Prefix+"SR_MID");
     }

   if(InpShowMacro && macroCount>0)
     {
      double macroUpperTop   = macroHighMax + atr;
      double macroUpperBottom= macroHighMax;
      double macroLowerTop   = macroLowMin;
      double macroLowerBottom= macroLowMin - atr;

      EnsureRectangle(g_Prefix+"MACRO_UPPER",macroStartTime,macroUpperTop,macroEndTime,macroUpperBottom,
                      InpPremiumColor,WithAlpha(InpPremiumColor,60),
                      FormatVolume(macroNegVol),
                      (color)ChartGetInteger(0,CHART_COLOR_FOREGROUND),8);
      EnsureRectangle(g_Prefix+"MACRO_LOWER",macroStartTime,macroLowerTop,macroEndTime,macroLowerBottom,
                      InpDiscountColor,WithAlpha(InpDiscountColor,60),
                      FormatVolume(macroPosVol),
                      (color)ChartGetInteger(0,CHART_COLOR_FOREGROUND),8);
     }
   else
     {
      DeleteObjectIfExists(g_Prefix+"MACRO_UPPER");
      DeleteObjectIfExists(g_Prefix+"MACRO_LOWER");
     }

   // ensure we clear macro-only mid box if SR disabled
   if(!InpShowSR)
      DeleteObjectIfExists(g_Prefix+"SR_EQ"),DeleteObjectIfExists(g_Prefix+"SR_MID");

   return(rates_total);
  }

//+------------------------------------------------------------------+
//| Helper: ensure rectangle label exists and is updated             |
//+------------------------------------------------------------------+
void EnsureRectangle(const string name,
                     datetime time1,
                     double price1,
                     datetime time2,
                     double price2,
                     color border_color,
                     color bg_color,
                     const string text,
                     color text_color,
                     int text_size)
  {
   if(!ObjectFind(0,name))
     {
      ObjectCreate(0,name,OBJ_RECTANGLE_LABEL,0,time1,price1,time2,price2);
      ObjectSetInteger(0,name,OBJPROP_BACK,true);
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
     }
   ObjectSetInteger(0,name,OBJPROP_TIME,0,time1);
   ObjectSetDouble(0,name,OBJPROP_PRICE,0,price1);
   ObjectSetInteger(0,name,OBJPROP_TIME,1,time2);
   ObjectSetDouble(0,name,OBJPROP_PRICE,1,price2);
   ObjectSetInteger(0,name,OBJPROP_COLOR,border_color);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,bg_color);
   ObjectSetString(0,name,OBJPROP_TEXT,text);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,text_size);
   ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_CENTER);
   ObjectSetInteger(0,name,OBJPROP_TEXTCOLOR,text_color);
  }

//+------------------------------------------------------------------+
//| Helper: ensure horizontal line                                   |
//+------------------------------------------------------------------+
void EnsureHLine(const string name,
                 datetime time1,
                 double price1,
                 datetime time2,
                 double price2,
                 color clr,
                 ENUM_LINE_STYLE style)
  {
   if(!ObjectFind(0,name))
     {
      ObjectCreate(0,name,OBJ_TREND,0,time1,price1,time2,price2);
      ObjectSetInteger(0,name,OBJPROP_RAY_RIGHT,false);
      ObjectSetInteger(0,name,OBJPROP_RAY_LEFT,false);
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
     }
   ObjectSetInteger(0,name,OBJPROP_TIME,0,time1);
   ObjectSetDouble(0,name,OBJPROP_PRICE,0,price1);
   ObjectSetInteger(0,name,OBJPROP_TIME,1,time2);
   ObjectSetDouble(0,name,OBJPROP_PRICE,1,price2);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_STYLE,style);
  }

//+------------------------------------------------------------------+
//| Helper: delete object if exists                                   |
//+------------------------------------------------------------------+
void DeleteObjectIfExists(const string name)
  {
   if(ObjectFind(0,name))
      ObjectDelete(0,name);
  }

//+------------------------------------------------------------------+
//| Helper: shift time by a number of bars                            |
//+------------------------------------------------------------------+
datetime ShiftByBars(datetime anchor,int bars_forward)
  {
   int periodSeconds=(int)PeriodSeconds();
   return(anchor + (datetime)bars_forward*periodSeconds);
  }

//+------------------------------------------------------------------+
//| Helper: format volume in a friendly way                          |
//+------------------------------------------------------------------+
string FormatVolume(double value)
  {
   double abs_value=MathAbs(value);
   if(abs_value>=1e9)
      return(StringFormat("%.2fB",value/1e9));
   if(abs_value>=1e6)
      return(StringFormat("%.2fM",value/1e6));
   if(abs_value>=1e3)
      return(StringFormat("%.2fk",value/1e3));
   return(StringFormat("%.0f",value));
  }

//+------------------------------------------------------------------+
//| Helper: apply transparency to a color                            |
//+------------------------------------------------------------------+
color WithAlpha(color base,int alpha)
  {
   alpha=MathMax(0,MathMin(255,alpha));
   return((color)(((uint)alpha<<24) | (uint)base));
  }

//+------------------------------------------------------------------+
