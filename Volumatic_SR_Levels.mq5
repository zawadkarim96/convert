//+------------------------------------------------------------------+
//|                                                  Converted Script |
//|    Volumatic S/R Levels [BigBeluga] for MetaTrader 5             |
//|    Auto-converted from TradingView Pine Script by ChatGPT        |
//|    Notes: The indicator mirrors the volume-normalised S/R logic  |
//|    from Pine Script, re-creating line, box and label drawings     |
//|    with MetaTrader 5 chart objects. A few stylistic differences  |
//|    (font metrics, gradient rendering) are unavoidable.           |
//+------------------------------------------------------------------+
#property copyright "Converted from Pine Script by ChatGPT"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE

input double InpLevelStrength = 2.4;   // Levels Strength (normalized threshold)
input int    InpLevelsAmount  = 10;    // Levels Amount
input color  InpColorUp       = clrLimeGreen;
input color  InpColorDown     = clrTomato;
input color  InpNeutral       = clrGray;

//--- dummy buffer for compatibility with MT5 plotting requirements
double g_DummyBuffer[];

//--- helper structure to keep references to drawing objects
struct SLevelEntry
  {
   datetime time_anchor;
   double   price;
   double   volume;
   double   percent;
   double   box_height;
   color    base_color;
   bool     is_positive;
   string   line_name;
   string   box_name;
   string   label_name;
  };

SLevelEntry g_Levels[];
int         g_MaxLevels = 0;
string      g_Prefix;
datetime    g_LastBarTime = 0;
int         g_IdCounter = 0;

//--- helpers
void EnsureTrendLine(const string name,
                     datetime t1,double p1,
                     datetime t2,double p2,
                     color clr,int width);
void EnsureRectangleLabel(const string name,
                          datetime t1,double p1,
                          datetime t2,double p2,
                          color border,color bg,
                          const string text,color text_color);
void EnsureTextLabel(const string name,
                     datetime t,double price,
                     const string text,color clr);
color WithAlpha(color base,int alpha);
color Gradient(color from,color to,double factor);
void UpdateLevelObjects(const datetime &time_array[],const double &close[]);
void AddLevel(const datetime &time_array[],double price,double volume,bool positive,double box_height,color base_color);
void TrimLevelsToLimit();
string FormatPercent(double value);
string FormatVolume(double value);
datetime ShiftForward(datetime from,int bars);

//+------------------------------------------------------------------+
int OnInit()
  {
   IndicatorSetString(INDICATOR_SHORTNAME,"Volumatic S/R Levels");
   SetIndexBuffer(0,g_DummyBuffer,INDICATOR_DATA);
   ArraySetAsSeries(g_DummyBuffer,true);
   PlotIndexSetInteger(0,PLOT_DRAW_TYPE,DRAW_NONE);

   g_Prefix=StringFormat("BB_VSR_%d_",ChartID());
   g_MaxLevels=InpLevelsAmount;
   ArrayResize(g_Levels,0);
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0,g_Prefix);
   ArrayResize(g_Levels,0);
  }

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
   if(rates_total<210)
      return(rates_total);

   ArraySetAsSeries(time,true);
   ArraySetAsSeries(open,true);
   ArraySetAsSeries(close,true);
   ArraySetAsSeries(volume,true);

   int limit=rates_total-prev_calculated;
   if(prev_calculated>0)
      limit=1;
   for(int i=0;i<limit && i<rates_total;i++)
      g_DummyBuffer[i]=0.0;

   datetime current_time=time[0];
   bool is_new_bar = current_time!=g_LastBarTime;
   if(is_new_bar)
      g_LastBarTime=current_time;

   // calculate normalization for close-open difference
   int norm_period=200;
   int count=MathMin(norm_period,rates_total);
   double sum_diff=0.0,sum_sq_diff=0.0;
   double sum_signed_vol=0.0,sum_sq_signed_vol=0.0;

   for(int i=0;i<count;i++)
     {
      double diff=close[i]-open[i];
      sum_diff+=diff;
      sum_sq_diff+=diff*diff;

      double signed_vol = close[i]>=open[i] ? (double)volume[i] : -(double)volume[i];
      sum_signed_vol+=signed_vol;
      sum_sq_signed_vol+=signed_vol*signed_vol;
     }

   double mean_diff=sum_diff/count;
   double var_diff = sum_sq_diff/count - mean_diff*mean_diff;
   double stdev_diff = (var_diff>0.0) ? MathSqrt(var_diff) : 0.0;

   double mean_signed=sum_signed_vol/count;
   double var_signed = sum_sq_signed_vol/count - mean_signed*mean_signed;
   double stdev_signed = (var_signed>0.0) ? MathSqrt(var_signed) : 0.0;

   double diff_now = close[0]-open[0];
   double norm = (stdev_diff>0.0) ? (diff_now-mean_diff)/stdev_diff : 0.0;

   double signed_vol_now = close[0]>=open[0] ? (double)volume[0] : -(double)volume[0];
   double norm_vol = (stdev_signed>0.0) ? (signed_vol_now-mean_signed)/stdev_signed : 0.0;

   double atr = iATR(NULL,0,200,0);
   double half_height = MathMax(Point(),MathAbs(norm_vol*atr*0.1));

   color condition_color=clrNONE;
   bool  is_positive=false;

   if(norm>InpLevelStrength && norm_vol>InpLevelStrength)
     {
      condition_color=InpColorUp;
      is_positive=true;
     }
   else if(norm<-InpLevelStrength && norm_vol<-InpLevelStrength)
     {
      condition_color=InpColorDown;
      is_positive=false;
     }

   if(is_new_bar && condition_color!=clrNONE)
     {
      double price = (open[0]+close[0])*0.5;
      double vol_value = MathAbs((double)volume[0]);
      AddLevel(time,price,vol_value,is_positive,half_height,condition_color);
     }

   UpdateLevelObjects(time,close);

   return(rates_total);
  }

//+------------------------------------------------------------------+
void AddLevel(const datetime &time_array[],double price,double volume,bool positive,double box_height,color base_color)
  {
   TrimLevelsToLimit();

   SLevelEntry entry;
   entry.time_anchor=time_array[0];
   entry.price=price;
   entry.volume=volume;
   entry.percent=0.0;
   entry.box_height=box_height;
   entry.base_color=base_color;
   entry.is_positive=positive;
   entry.line_name = g_Prefix+"LINE_"+IntegerToString(g_IdCounter);
   entry.box_name  = g_Prefix+"BOX_"+IntegerToString(g_IdCounter);
   entry.label_name= g_Prefix+"LABEL_"+IntegerToString(g_IdCounter);
   g_IdCounter++;

   int current=ArraySize(g_Levels);
   ArrayResize(g_Levels,current+1);
   for(int i=current;i>0;i--)
      g_Levels[i]=g_Levels[i-1];
   g_Levels[0]=entry;
  }

//+------------------------------------------------------------------+
void TrimLevelsToLimit()
  {
   int current=ArraySize(g_Levels);
   if(current<g_MaxLevels)
      return;

   // delete the oldest record (last index)
   SLevelEntry &last=g_Levels[current-1];
   ObjectDelete(0,last.line_name);
   ObjectDelete(0,last.box_name);
   ObjectDelete(0,last.label_name);
   ArrayResize(g_Levels,current-1);
  }

//+------------------------------------------------------------------+
void UpdateLevelObjects(const datetime &time_array[],const double &close[])
  {
   int count=ArraySize(g_Levels);
   if(count==0)
      return;

   double sum_volume=0.0;
   for(int i=0;i<count;i++)
      sum_volume+=g_Levels[i].volume;
   if(sum_volume<=0.0)
      sum_volume=1.0;

   double max_perc=-DBL_MAX,min_perc=DBL_MAX;
   for(int i=0;i<count;i++)
     {
      g_Levels[i].percent = g_Levels[i].volume/sum_volume*100.0;
      if(g_Levels[i].percent>max_perc) max_perc=g_Levels[i].percent;
      if(g_Levels[i].percent<min_perc) min_perc=g_Levels[i].percent;
     }

   datetime extend_time = ShiftForward(time_array[0],20);
   datetime label_time  = ShiftForward(time_array[0],25);

   for(int i=0;i<count;i++)
     {
      SLevelEntry &entry=g_Levels[i];
      color line_color=entry.base_color;

      // Price cross recoloring similar to Pine behaviour
      if(close[0]>entry.price && close[1]<=entry.price)
         line_color=InpColorUp;
      else if(close[0]<entry.price && close[1]>=entry.price)
         line_color=InpColorDown;

      EnsureTrendLine(entry.line_name,entry.time_anchor,entry.price,extend_time,entry.price,line_color,2);

      double top=entry.price+MathMax(Point(),entry.box_height);
      double bottom=entry.price-MathMax(Point(),entry.box_height);
      string volume_text=FormatVolume(entry.volume);
      EnsureRectangleLabel(entry.box_name,entry.time_anchor,top,extend_time,bottom,InpNeutral,WithAlpha(InpNeutral,90),volume_text,line_color);

      color text_color=line_color;
      if(MathAbs(entry.percent-max_perc)<1e-6)
         text_color=clrDodgerBlue;
      else if(MathAbs(entry.percent-min_perc)<1e-6)
         text_color=InpColorDown;
      else
         text_color=Gradient(InpColorDown,InpColorUp,MathMin(1.0,MathMax(0.0,entry.percent/100.0)));

      string label_text = FormatPercent(entry.percent);
      EnsureTextLabel(entry.label_name,label_time,entry.price,label_text,text_color);
     }
  }

//+------------------------------------------------------------------+
void EnsureTrendLine(const string name,
                     datetime t1,double p1,
                     datetime t2,double p2,
                     color clr,int width)
  {
   if(!ObjectFind(0,name))
     {
      ObjectCreate(0,name,OBJ_TREND,0,t1,p1,t2,p2);
      ObjectSetInteger(0,name,OBJPROP_RAY_RIGHT,false);
      ObjectSetInteger(0,name,OBJPROP_RAY_LEFT,false);
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
     }
   ObjectSetInteger(0,name,OBJPROP_TIME,0,t1);
   ObjectSetDouble(0,name,OBJPROP_PRICE,0,p1);
   ObjectSetInteger(0,name,OBJPROP_TIME,1,t2);
   ObjectSetDouble(0,name,OBJPROP_PRICE,1,p2);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,width);
  }

//+------------------------------------------------------------------+
void EnsureRectangleLabel(const string name,
                          datetime t1,double p1,
                          datetime t2,double p2,
                          color border,color bg,
                          const string text,color text_color)
  {
   if(!ObjectFind(0,name))
     {
      ObjectCreate(0,name,OBJ_RECTANGLE_LABEL,0,t1,p1,t2,p2);
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
     }
   ObjectSetInteger(0,name,OBJPROP_TIME,0,t1);
   ObjectSetDouble(0,name,OBJPROP_PRICE,0,p1);
   ObjectSetInteger(0,name,OBJPROP_TIME,1,t2);
   ObjectSetDouble(0,name,OBJPROP_PRICE,1,p2);
   ObjectSetInteger(0,name,OBJPROP_COLOR,border);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,bg);
   ObjectSetString(0,name,OBJPROP_TEXT,text);
   ObjectSetInteger(0,name,OBJPROP_TEXTCOLOR,text_color);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,8);
   ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_CENTER);
  }

//+------------------------------------------------------------------+
void EnsureTextLabel(const string name,
                     datetime t,double price,
                     const string text,color clr)
  {
   if(!ObjectFind(0,name))
     {
      ObjectCreate(0,name,OBJ_TEXT,0,t,price);
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
     }
   ObjectSetInteger(0,name,OBJPROP_TIME,0,t);
   ObjectSetDouble(0,name,OBJPROP_PRICE,0,price);
   ObjectSetString(0,name,OBJPROP_TEXT,text);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,8);
   ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_LEFT);
  }

//+------------------------------------------------------------------+
color WithAlpha(color base,int alpha)
  {
   alpha=MathMax(0,MathMin(255,alpha));
   return((color)(((uint)alpha<<24) | (uint)base));
  }

//+------------------------------------------------------------------+
color Gradient(color from,color to,double factor)
  {
   factor=MathMax(0.0,MathMin(1.0,factor));
   uchar fr = GetRValue(from);
   uchar fg = GetGValue(from);
   uchar fb = GetBValue(from);
   uchar tr = GetRValue(to);
   uchar tg = GetGValue(to);
   uchar tb = GetBValue(to);
   uchar r = (uchar)MathRound(fr + (tr-fr)*factor);
   uchar g = (uchar)MathRound(fg + (tg-fg)*factor);
   uchar b = (uchar)MathRound(fb + (tb-fb)*factor);
   return((color)RGB(r,g,b));
  }

//+------------------------------------------------------------------+
string FormatPercent(double value)
  {
   return(StringFormat("%.2f%%",value));
  }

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
datetime ShiftForward(datetime from,int bars)
  {
   return(from + (datetime)PeriodSeconds()*bars);
  }
//+------------------------------------------------------------------+
