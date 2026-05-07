//+------------------------------------------------------------------+
//|                                              FiftyPipsADay.mq5   |
//|                        50 Pips A Day Forex Strategy Indicator     |
//|                        Based on Laurentiu Damir's Strategy        |
//+------------------------------------------------------------------+
#property copyright   "50 Pips A Day Strategy"
#property version     "1.00"
#property description "Detects buy/sell setups based on 200 EMA trend, S/R retests, and candlestick confirmation."
#property indicator_chart_window
#property indicator_buffers 14
#property indicator_plots   8

//--- Plot 0: 200 EMA line
#property indicator_label1  "EMA 200"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- Plot 1: Buy Arrow
#property indicator_label2  "Buy Signal"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrLime
#property indicator_width2  3

//--- Plot 2: Sell Arrow
#property indicator_label3  "Sell Signal"
#property indicator_type3   DRAW_ARROW
#property indicator_color3  clrRed
#property indicator_width3  3

//--- Plot 3: Stop Loss marker
#property indicator_label4  "Stop Loss"
#property indicator_type4   DRAW_ARROW
#property indicator_color4  clrOrangeRed
#property indicator_width4  2

//--- Plot 4: Take Profit marker
#property indicator_label5  "Take Profit"
#property indicator_type5   DRAW_ARROW
#property indicator_color5  clrGold
#property indicator_width5  2

//--- Plot 5: Trend Up coloring
#property indicator_label6  "Trend Up"
#property indicator_type6   DRAW_HISTOGRAM
#property indicator_color6  clrLimeGreen
#property indicator_style6  STYLE_SOLID
#property indicator_width6  1

//--- Plot 6: Trend Down coloring
#property indicator_label7  "Trend Down"
#property indicator_type7   DRAW_HISTOGRAM
#property indicator_color7  clrCrimson
#property indicator_style7  STYLE_SOLID
#property indicator_width7  1

//--- Plot 7: S/R Zone marker
#property indicator_label8  "S/R Zone"
#property indicator_type8   DRAW_ARROW
#property indicator_color8  clrDarkOrange
#property indicator_width8  1

//+------------------------------------------------------------------+
//| Input Parameters                                                  |
//+------------------------------------------------------------------+
input int      InpEMAPeriod          = 200;       // EMA Period
input int      InpSwingLookback      = 20;        // Swing Detection Lookback
input int      InpMinSwingPoints     = 2;         // Min Swing Points for S/R
input double   InpBodyRatioMin       = 0.60;      // Signal Candle Min Body Ratio (body/range)
input double   InpSizeMultiplier     = 1.5;       // Signal Candle Size Multiplier vs Avg
input int      InpRetestMinBars      = 3;         // Min Retest Bars
input int      InpRetestMaxBars      = 30;        // Max Retest Bars
input double   InpMinRiskReward      = 2.0;       // Min Risk:Reward Ratio
input int      InpSRLookback         = 100;       // S/R Detection Lookback Bars
input double   InpSRTouchTolerance   = 0.001;     // S/R Touch Tolerance (as fraction of price)
input int      InpEMASlopeLength     = 10;        // EMA Slope Calculation Bars
input bool     InpShowDashboard      = true;      // Show Dashboard Panel
input bool     InpAlertEnabled       = true;      // Enable Alerts
input bool     InpPushNotifications  = false;     // Enable Push Notifications
input bool     InpEmailAlerts        = false;     // Enable Email Alerts
input color    InpBuyColor           = clrLime;   // Buy Signal Color
input color    InpSellColor          = clrRed;    // Sell Signal Color
input color    InpSLColor            = clrOrangeRed; // Stop Loss Color
input color    InpTPColor            = clrGold;   // Take Profit Color

//+------------------------------------------------------------------+
//| Indicator Buffers                                                 |
//+------------------------------------------------------------------+
double EmaBuffer[];
double BuyBuffer[];
double SellBuffer[];
double SLBuffer[];
double TPBuffer[];
double TrendUpBuffer[];
double TrendDownBuffer[];
double SRZoneBuffer[];

// Internal buffers
double SwingHighBuffer[];
double SwingLowBuffer[];
double TrendDirectionBuffer[];  // 1=up, -1=down, 0=none
double SRLevelBuffer[];
double RetestBuffer[];
double SignalStrengthBuffer[];

int emaHandle;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                          |
//+------------------------------------------------------------------+
int OnInit()
{
   // Set indicator buffers
   SetIndexBuffer(0, EmaBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, BuyBuffer, INDICATOR_DATA);
   SetIndexBuffer(2, SellBuffer, INDICATOR_DATA);
   SetIndexBuffer(3, SLBuffer, INDICATOR_DATA);
   SetIndexBuffer(4, TPBuffer, INDICATOR_DATA);
   SetIndexBuffer(5, TrendUpBuffer, INDICATOR_DATA);
   SetIndexBuffer(6, TrendDownBuffer, INDICATOR_DATA);
   SetIndexBuffer(7, SRZoneBuffer, INDICATOR_DATA);

   // Internal buffers
   SetIndexBuffer(8, SwingHighBuffer, INDICATOR_CALCULATIONS);
   SetIndexBuffer(9, SwingLowBuffer, INDICATOR_CALCULATIONS);
   SetIndexBuffer(10, TrendDirectionBuffer, INDICATOR_CALCULATIONS);
   SetIndexBuffer(11, SRLevelBuffer, INDICATOR_CALCULATIONS);
   SetIndexBuffer(12, RetestBuffer, INDICATOR_CALCULATIONS);
   SetIndexBuffer(13, SignalStrengthBuffer, INDICATOR_CALCULATIONS);

   // Arrow codes
   PlotIndexSetInteger(1, PLOT_ARROW, 233);  // Up arrow for buy
   PlotIndexSetInteger(2, PLOT_ARROW, 234);  // Down arrow for sell
   PlotIndexSetInteger(3, PLOT_ARROW, 251);  // X for SL
   PlotIndexSetInteger(4, PLOT_ARROW, 174);  // Diamond for TP
   PlotIndexSetInteger(7, PLOT_ARROW, 167);  // Dot for S/R

   // Colors
   PlotIndexSetInteger(1, PLOT_LINE_COLOR, InpBuyColor);
   PlotIndexSetInteger(2, PLOT_LINE_COLOR, InpSellColor);
   PlotIndexSetInteger(3, PLOT_LINE_COLOR, InpSLColor);
   PlotIndexSetInteger(4, PLOT_LINE_COLOR, InpTPColor);

   // Empty values
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(3, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(4, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(7, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   // Initialize EMA handle
   emaHandle = iMA(_Symbol, PERIOD_CURRENT, InpEMAPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(emaHandle == INVALID_HANDLE)
   {
      Print("Failed to create EMA handle");
      return(INIT_FAILED);
   }

   IndicatorSetString(INDICATOR_SHORTNAME, "50 Pips A Day (" + IntegerToString(InpEMAPeriod) + ")");
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                        |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(emaHandle != INVALID_HANDLE)
      IndicatorRelease(emaHandle);

   ObjectsDeleteAll(0, "FPAD_");
   Comment("");
}

//+------------------------------------------------------------------+
//| Detect swing highs                                                |
//+------------------------------------------------------------------+
bool IsSwingHigh(const double &high[], int index, int lookback, int total)
{
   if(index - lookback < 0 || index + lookback >= total)
      return false;

   double val = high[index];
   for(int i = 1; i <= lookback; i++)
   {
      if(high[index - i] >= val || high[index + i] >= val)
         return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| Detect swing lows                                                 |
//+------------------------------------------------------------------+
bool IsSwingLow(const double &low[], int index, int lookback, int total)
{
   if(index - lookback < 0 || index + lookback >= total)
      return false;

   double val = low[index];
   for(int i = 1; i <= lookback; i++)
   {
      if(low[index - i] <= val || low[index + i] <= val)
         return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| Calculate EMA slope direction                                     |
//+------------------------------------------------------------------+
int GetEMASlope(const double &ema[], int index, int length)
{
   if(index < length)
      return 0;

   double slopeSum = 0;
   for(int i = 0; i < length; i++)
   {
      slopeSum += (ema[index - i] - ema[index - i - 1]);
   }

   if(slopeSum > 0)
      return 1;   // Sloping up
   if(slopeSum < 0)
      return -1;  // Sloping down
   return 0;       // Flat
}

//+------------------------------------------------------------------+
//| Get candle body size                                              |
//+------------------------------------------------------------------+
double CandleBody(const double &open[], const double &close[], int i)
{
   return MathAbs(close[i] - open[i]);
}

//+------------------------------------------------------------------+
//| Get candle range                                                  |
//+------------------------------------------------------------------+
double CandleRange(const double &high[], const double &low[], int i)
{
   return high[i] - low[i];
}

//+------------------------------------------------------------------+
//| Check if candle is bullish                                        |
//+------------------------------------------------------------------+
bool IsBullish(const double &open[], const double &close[], int i)
{
   return close[i] > open[i];
}

//+------------------------------------------------------------------+
//| Check if candle is bearish                                        |
//+------------------------------------------------------------------+
bool IsBearish(const double &open[], const double &close[], int i)
{
   return close[i] < open[i];
}

//+------------------------------------------------------------------+
//| Get average candle size over N bars                               |
//+------------------------------------------------------------------+
double AvgCandleSize(const double &high[], const double &low[], int index, int count)
{
   if(index < count)
      return 0;

   double sum = 0;
   for(int i = 1; i <= count; i++)
   {
      sum += CandleRange(high, low, index - i);
   }
   return sum / count;
}

//+------------------------------------------------------------------+
//| Check if signal candle is valid (momentum candle)                 |
//+------------------------------------------------------------------+
bool IsValidSignalCandle(const double &open[], const double &high[],
                         const double &low[], const double &close[],
                         int index, int direction)
{
   double body = CandleBody(open, close, index);
   double range = CandleRange(high, low, index);

   if(range <= 0) return false;

   double bodyRatio = body / range;
   if(bodyRatio < InpBodyRatioMin) return false;

   // Check candle direction matches trade direction
   if(direction > 0 && !IsBullish(open, close, index)) return false;
   if(direction < 0 && !IsBearish(open, close, index)) return false;

   // Check close near high (bull) or low (bear)
   if(direction > 0)
   {
      double upperWick = high[index] - close[index];
      if(upperWick > range * 0.20) return false;
   }
   else
   {
      double lowerWick = close[index] - low[index];
      if(lowerWick > range * 0.20) return false;
   }

   // Signal candle must be bigger than preceding 2-3 candles
   double avgPreceding = AvgCandleSize(high, low, index, 3);
   if(avgPreceding <= 0) return false;

   if(range < avgPreceding * InpSizeMultiplier) return false;

   // Check that each of the preceding candles is smaller
   for(int i = 1; i <= 3 && (index - i) >= 0; i++)
   {
      if(CandleRange(high, low, index - i) >= range)
         return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| Find diagonal S/R trendline and check retest                     |
//+------------------------------------------------------------------+
struct SRLevel
{
   double priceStart;
   double priceEnd;
   int    barStart;
   int    barEnd;
   int    type;        // 1=support-turned-resistance, -1=resistance-turned-support
   double slope;
   int    touchCount;
};

//+------------------------------------------------------------------+
//| Collect swing points for S/R analysis                            |
//+------------------------------------------------------------------+
void CollectSwings(const double &high[], const double &low[],
                   int startIdx, int endIdx, int total,
                   int &swingHighBars[], double &swingHighPrices[],
                   int &swingLowBars[], double &swingLowPrices[])
{
   int shCount = 0, slCount = 0;
   ArrayResize(swingHighBars, 0);
   ArrayResize(swingHighPrices, 0);
   ArrayResize(swingLowBars, 0);
   ArrayResize(swingLowPrices, 0);

   int lb = MathMin(InpSwingLookback, 5);

   for(int i = startIdx; i <= endIdx; i++)
   {
      if(IsSwingHigh(high, i, lb, total))
      {
         shCount++;
         ArrayResize(swingHighBars, shCount);
         ArrayResize(swingHighPrices, shCount);
         swingHighBars[shCount - 1] = i;
         swingHighPrices[shCount - 1] = high[i];
      }
      if(IsSwingLow(low, i, lb, total))
      {
         slCount++;
         ArrayResize(swingLowBars, slCount);
         ArrayResize(swingLowPrices, slCount);
         swingLowBars[slCount - 1] = i;
         swingLowPrices[slCount - 1] = low[i];
      }
   }
}

//+------------------------------------------------------------------+
//| Find best S/R level near current price                           |
//+------------------------------------------------------------------+
bool FindSRLevel(const double &high[], const double &low[], const double &close[],
                 int index, int trendDir, int total, SRLevel &level)
{
   int lookStart = MathMax(0, index - InpSRLookback);

   int shBars[], slBars[];
   double shPrices[], slPrices[];
   CollectSwings(high, low, lookStart, index - 1, total, shBars, shPrices, slBars, slPrices);

   double tolerance = close[index] * InpSRTouchTolerance;
   double bestScore = 0;
   bool found = false;

   // For downtrend: look for resistance levels (swing highs forming a line sloping against trend = upward)
   // For uptrend: look for support levels (swing lows forming a line sloping against trend = downward)

   if(trendDir < 0) // Downtrend - find resistance from swing highs
   {
      int cnt = ArraySize(shBars);
      for(int i = 0; i < cnt - 1; i++)
      {
         for(int j = i + 1; j < cnt; j++)
         {
            if(shBars[j] == shBars[i]) continue;

            double slope = (shPrices[j] - shPrices[i]) / (double)(shBars[j] - shBars[i]);

            // Trendline must slope against the trend (upward for downtrend)
            if(slope <= 0) continue;

            // Count touches
            int touches = 0;
            for(int k = 0; k < cnt; k++)
            {
               double expectedPrice = shPrices[i] + slope * (shBars[k] - shBars[i]);
               if(MathAbs(shPrices[k] - expectedPrice) <= tolerance)
                  touches++;
            }

            if(touches >= InpMinSwingPoints)
            {
               double score = touches * 10.0;
               // Prefer levels closer to current price
               double projectedLevel = shPrices[i] + slope * (index - shBars[i]);
               double dist = MathAbs(close[index] - projectedLevel);
               if(dist < tolerance * 5)
                  score += 20.0;

               if(score > bestScore)
               {
                  bestScore = score;
                  level.priceStart = shPrices[i];
                  level.priceEnd = shPrices[j];
                  level.barStart = shBars[i];
                  level.barEnd = shBars[j];
                  level.type = 1; // resistance
                  level.slope = slope;
                  level.touchCount = touches;
                  found = true;
               }
            }
         }
      }
   }
   else if(trendDir > 0) // Uptrend - find support from swing lows
   {
      int cnt = ArraySize(slBars);
      for(int i = 0; i < cnt - 1; i++)
      {
         for(int j = i + 1; j < cnt; j++)
         {
            if(slBars[j] == slBars[i]) continue;

            double slope = (slPrices[j] - slPrices[i]) / (double)(slBars[j] - slBars[i]);

            // Trendline must slope against the trend (downward for uptrend)
            if(slope >= 0) continue;

            int touches = 0;
            for(int k = 0; k < cnt; k++)
            {
               double expectedPrice = slPrices[i] + slope * (slBars[k] - slBars[i]);
               if(MathAbs(slPrices[k] - expectedPrice) <= tolerance)
                  touches++;
            }

            if(touches >= InpMinSwingPoints)
            {
               double score = touches * 10.0;
               double projectedLevel = slPrices[i] + slope * (index - slBars[i]);
               double dist = MathAbs(close[index] - projectedLevel);
               if(dist < tolerance * 5)
                  score += 20.0;

               if(score > bestScore)
               {
                  bestScore = score;
                  level.priceStart = slPrices[i];
                  level.priceEnd = slPrices[j];
                  level.barStart = slBars[i];
                  level.barEnd = slBars[j];
                  level.type = -1; // support
                  level.slope = slope;
                  level.touchCount = touches;
                  found = true;
               }
            }
         }
      }
   }

   return found;
}

//+------------------------------------------------------------------+
//| Check if we are in a retest of the S/R level                     |
//+------------------------------------------------------------------+
bool IsRetesting(const double &high[], const double &low[], const double &close[],
                 int index, const SRLevel &level, int trendDir, int &retestStart)
{
   double projectedLevel = level.priceStart + level.slope * (index - level.barStart);
   double tolerance = close[index] * InpSRTouchTolerance * 2;

   // Find where the retest started (price approached S/R level)
   retestStart = -1;

   for(int lookback = InpRetestMinBars; lookback <= InpRetestMaxBars; lookback++)
   {
      int checkBar = index - lookback;
      if(checkBar < 0) break;

      double projAtCheck = level.priceStart + level.slope * (checkBar - level.barStart);

      if(trendDir < 0) // Downtrend - retest of resistance (price comes up to it)
      {
         if(high[checkBar] >= projAtCheck - tolerance)
         {
            retestStart = checkBar;
            break;
         }
      }
      else // Uptrend - retest of support (price comes down to it)
      {
         if(low[checkBar] <= projAtCheck + tolerance)
         {
            retestStart = checkBar;
            break;
         }
      }
   }

   if(retestStart < 0) return false;

   int retestBars = index - retestStart;
   if(retestBars < InpRetestMinBars) return false;

   // Price should be near the S/R level during the retest period
   bool touched = false;
   for(int i = retestStart; i <= index; i++)
   {
      double projAtI = level.priceStart + level.slope * (i - level.barStart);

      if(trendDir < 0)
      {
         if(MathAbs(high[i] - projAtI) <= tolerance * 2)
            touched = true;
      }
      else
      {
         if(MathAbs(low[i] - projAtI) <= tolerance * 2)
            touched = true;
      }
   }

   return touched;
}

//+------------------------------------------------------------------+
//| Calculate stop loss level                                         |
//+------------------------------------------------------------------+
double CalculateSL(const double &high[], const double &low[],
                   int retestStart, int index, int trendDir)
{
   double sl = 0;

   if(trendDir < 0) // Sell - SL above retest high
   {
      sl = high[retestStart];
      for(int i = retestStart; i <= index; i++)
      {
         if(high[i] > sl)
            sl = high[i];
      }
      sl += 10 * _Point; // Small buffer above
   }
   else // Buy - SL below retest low
   {
      sl = low[retestStart];
      for(int i = retestStart; i <= index; i++)
      {
         if(low[i] < sl)
            sl = low[i];
      }
      sl -= 10 * _Point; // Small buffer below
   }

   return sl;
}

//+------------------------------------------------------------------+
//| Calculate take profit level using trendline projection            |
//+------------------------------------------------------------------+
double CalculateTP(const double &close[], int index,
                   const SRLevel &level, int retestStart, int trendDir)
{
   // Method 1: Project trendline from first swing of S/R to start of retest
   double tpSlope = (close[retestStart] - level.priceStart) / (double)(retestStart - level.barStart);

   // Project forward - estimate TP 50 bars ahead as target
   int projectionBars = 50;
   double tp = close[retestStart] + tpSlope * projectionBars;

   // Ensure TP is in the correct direction
   if(trendDir < 0 && tp >= close[index])
   {
      // Alternative: use fixed R:R
      tp = close[index] - MathAbs(close[index] - CalculateSL(NULL, NULL, 0, 0, 0)) * InpMinRiskReward;
      // Fallback: simple pip target
      tp = close[index] - 500 * _Point;
   }
   else if(trendDir > 0 && tp <= close[index])
   {
      tp = close[index] + 500 * _Point;
   }

   return tp;
}

//+------------------------------------------------------------------+
//| Draw dashboard panel                                              |
//+------------------------------------------------------------------+
void DrawDashboard(int index, const double &close[], int trendDir, string signalText)
{
   if(!InpShowDashboard) return;

   string prefix = "FPAD_DASH_";
   ObjectsDeleteAll(0, prefix);

   int x = 20, y = 30;
   int lineHeight = 20;

   // Background
   string bgName = prefix + "BG";
   ObjectCreate(0, bgName, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bgName, OBJPROP_XDISTANCE, x - 5);
   ObjectSetInteger(0, bgName, OBJPROP_YDISTANCE, y - 5);
   ObjectSetInteger(0, bgName, OBJPROP_XSIZE, 250);
   ObjectSetInteger(0, bgName, OBJPROP_YSIZE, 160);
   ObjectSetInteger(0, bgName, OBJPROP_BGCOLOR, clrBlack);
   ObjectSetInteger(0, bgName, OBJPROP_COLOR, clrDodgerBlue);
   ObjectSetInteger(0, bgName, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bgName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, bgName, OBJPROP_BACK, false);

   // Title
   CreateLabel(prefix + "TITLE", x, y, "50 Pips A Day Strategy", clrDodgerBlue, 10);
   y += lineHeight + 5;

   // Trend
   string trendText = (trendDir > 0) ? "UPTREND (Buy Only)" :
                      (trendDir < 0) ? "DOWNTREND (Sell Only)" : "NO TREND";
   color trendColor = (trendDir > 0) ? clrLime :
                      (trendDir < 0) ? clrRed : clrGray;
   CreateLabel(prefix + "TREND", x, y, "Trend: " + trendText, trendColor, 9);
   y += lineHeight;

   // Price vs EMA
   CreateLabel(prefix + "PRICE", x, y, "Price: " + DoubleToString(close[index], _Digits), clrWhite, 9);
   y += lineHeight;

   // Signal
   color sigColor = (signalText == "BUY SIGNAL") ? clrLime :
                    (signalText == "SELL SIGNAL") ? clrRed : clrYellow;
   CreateLabel(prefix + "SIGNAL", x, y, "Signal: " + signalText, sigColor, 9);
   y += lineHeight;

   // Symbol and timeframe
   CreateLabel(prefix + "SYMTF", x, y,
      "Symbol: " + _Symbol + " | TF: " + EnumToString(Period()), clrSilver, 8);
   y += lineHeight;

   // Strategy info
   CreateLabel(prefix + "INFO", x, y,
      "EMA: " + IntegerToString(InpEMAPeriod) + " | Min R:R: " + DoubleToString(InpMinRiskReward, 1), clrSilver, 8);
}

//+------------------------------------------------------------------+
//| Create text label helper                                          |
//+------------------------------------------------------------------+
void CreateLabel(string name, int x, int y, string text, color clr, int fontSize)
{
   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
}

//+------------------------------------------------------------------+
//| Draw S/R trendline on chart                                       |
//+------------------------------------------------------------------+
void DrawSRLine(int index, const SRLevel &level, datetime &time[])
{
   string name = "FPAD_SR_" + IntegerToString(index);
   ObjectDelete(0, name);

   if(level.barStart >= ArraySize(time) || level.barEnd >= ArraySize(time))
      return;

   double price1 = level.priceStart;
   double price2 = level.priceEnd;

   ObjectCreate(0, name, OBJ_TREND, 0,
      time[level.barStart], price1,
      time[level.barEnd], price2);

   color lineColor = (level.type == 1) ? clrOrangeRed : clrDodgerBlue;
   ObjectSetInteger(0, name, OBJPROP_COLOR, lineColor);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DASH);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
}

//+------------------------------------------------------------------+
//| Send alert                                                        |
//+------------------------------------------------------------------+
void SendSignalAlert(string signalType, double entry, double sl, double tp)
{
   if(!InpAlertEnabled) return;

   string msg = "50 Pips A Day | " + _Symbol + " " + EnumToString(Period()) +
                " | " + signalType +
                " | Entry: " + DoubleToString(entry, _Digits) +
                " | SL: " + DoubleToString(sl, _Digits) +
                " | TP: " + DoubleToString(tp, _Digits);

   Alert(msg);

   if(InpPushNotifications)
      SendNotification(msg);

   if(InpEmailAlerts)
      SendMail("50 Pips A Day Signal", msg);
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function                               |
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
   if(rates_total < InpEMAPeriod + InpSRLookback)
      return(0);

   // Copy EMA values
   int copied = CopyBuffer(emaHandle, 0, 0, rates_total, EmaBuffer);
   if(copied <= 0) return(0);

   int start = (prev_calculated > 0) ? prev_calculated - 1 : InpEMAPeriod + InpSRLookback;

   for(int i = start; i < rates_total; i++)
   {
      // Initialize buffers
      BuyBuffer[i]       = EMPTY_VALUE;
      SellBuffer[i]      = EMPTY_VALUE;
      SLBuffer[i]        = EMPTY_VALUE;
      TPBuffer[i]        = EMPTY_VALUE;
      TrendUpBuffer[i]   = 0;
      TrendDownBuffer[i] = 0;
      SRZoneBuffer[i]    = EMPTY_VALUE;
      SwingHighBuffer[i] = 0;
      SwingLowBuffer[i]  = 0;
      TrendDirectionBuffer[i] = 0;
      SRLevelBuffer[i]   = 0;
      RetestBuffer[i]    = 0;
      SignalStrengthBuffer[i] = 0;

      // Step 1: Determine trend using 200 EMA
      int emaSlope = GetEMASlope(EmaBuffer, i, InpEMASlopeLength);
      int trendDir = 0;

      if(close[i] > EmaBuffer[i] && emaSlope > 0)
         trendDir = 1;  // Uptrend
      else if(close[i] < EmaBuffer[i] && emaSlope < 0)
         trendDir = -1; // Downtrend

      TrendDirectionBuffer[i] = trendDir;

      // Trend histogram
      if(trendDir > 0)
         TrendUpBuffer[i] = low[i];
      else if(trendDir < 0)
         TrendDownBuffer[i] = high[i];

      // Mark swing points
      if(IsSwingHigh(high, i, MathMin(InpSwingLookback, 5), rates_total))
         SwingHighBuffer[i] = high[i];
      if(IsSwingLow(low, i, MathMin(InpSwingLookback, 5), rates_total))
         SwingLowBuffer[i] = low[i];

      // No trend = no signal
      if(trendDir == 0) continue;

      // Step 2: Find S/R level
      SRLevel srLevel;
      if(!FindSRLevel(high, low, close, i, trendDir, rates_total, srLevel))
         continue;

      SRLevelBuffer[i] = srLevel.priceStart;

      // Step 3: Check for retest
      int retestStart = -1;
      if(!IsRetesting(high, low, close, i, srLevel, trendDir, retestStart))
         continue;

      RetestBuffer[i] = 1;

      // Mark S/R zone
      double projectedSR = srLevel.priceStart + srLevel.slope * (i - srLevel.barStart);
      SRZoneBuffer[i] = projectedSR;

      // Step 4: Check for signal candle
      if(!IsValidSignalCandle(open, high, low, close, i, trendDir))
         continue;

      // Step 5: Calculate SL and TP
      double entryPrice = close[i];
      double sl = CalculateSL(high, low, retestStart, i, trendDir);

      // Calculate TP using trendline projection method
      double riskPips = MathAbs(entryPrice - sl);
      double tp;

      if(trendDir < 0) // Sell
         tp = entryPrice - riskPips * InpMinRiskReward;
      else              // Buy
         tp = entryPrice + riskPips * InpMinRiskReward;

      // Step 6: Check Risk:Reward
      double reward = MathAbs(tp - entryPrice);
      double risk = MathAbs(sl - entryPrice);

      if(risk <= 0 || reward / risk < InpMinRiskReward)
         continue;

      // Valid signal found
      SignalStrengthBuffer[i] = reward / risk;
      string signalText = "";

      if(trendDir > 0)
      {
         BuyBuffer[i] = low[i] - CandleRange(high, low, i) * 0.5;
         SLBuffer[i] = sl;
         TPBuffer[i] = tp;
         signalText = "BUY SIGNAL";

         // Draw S/R line
         DrawSRLine(i, srLevel, time);

         // Alert on latest bar only
         if(i == rates_total - 1)
            SendSignalAlert("BUY", entryPrice, sl, tp);
      }
      else
      {
         SellBuffer[i] = high[i] + CandleRange(high, low, i) * 0.5;
         SLBuffer[i] = sl;
         TPBuffer[i] = tp;
         signalText = "SELL SIGNAL";

         DrawSRLine(i, srLevel, time);

         if(i == rates_total - 1)
            SendSignalAlert("SELL", entryPrice, sl, tp);
      }

      // Dashboard for latest bar
      if(i >= rates_total - 2)
         DrawDashboard(i, close, trendDir, signalText);
   }

   // Update dashboard if no signal on latest bar
   if(rates_total > 0)
   {
      int last = rates_total - 1;
      int tDir = (int)TrendDirectionBuffer[last];
      if(BuyBuffer[last] == EMPTY_VALUE && SellBuffer[last] == EMPTY_VALUE)
         DrawDashboard(last, close, tDir, "Scanning...");
   }

   return(rates_total);
}
//+------------------------------------------------------------------+
