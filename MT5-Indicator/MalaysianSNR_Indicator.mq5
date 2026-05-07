//+------------------------------------------------------------------+
//|                                     MalaysianSNR_Indicator.mq5   |
//|                       Malaysian SNR Price Action Strategy         |
//|                       Based on Price Action Traders Course        |
//+------------------------------------------------------------------+
#property copyright "Price Action Traders Strategy"
#property link      "https://github.com/shoplessme-ops/Algorithmic-Trading-Plugins"
#property version   "2.00"
#property indicator_chart_window
#property indicator_buffers 14
#property indicator_plots   8

//--- Plot definitions
#property indicator_label1  "Buy Signal"
#property indicator_type1   DRAW_ARROW
#property indicator_color1  clrLime
#property indicator_style1  STYLE_SOLID
#property indicator_width1  3

#property indicator_label2  "Sell Signal"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrRed
#property indicator_style2  STYLE_SOLID
#property indicator_width2  3

#property indicator_label3  "Stop Loss"
#property indicator_type3   DRAW_ARROW
#property indicator_color3  clrOrangeRed
#property indicator_style3  STYLE_SOLID
#property indicator_width3  1

#property indicator_label4  "Take Profit"
#property indicator_type4   DRAW_ARROW
#property indicator_color4  clrDodgerBlue
#property indicator_style4  STYLE_SOLID
#property indicator_width4  1

#property indicator_label5  "SNR Support"
#property indicator_type5   DRAW_ARROW
#property indicator_color5  clrGold
#property indicator_style5  STYLE_SOLID
#property indicator_width5  2

#property indicator_label6  "SNR Resistance"
#property indicator_type6   DRAW_ARROW
#property indicator_color6  clrMagenta
#property indicator_style6  STYLE_SOLID
#property indicator_width6  2

#property indicator_label7  "Trend Up"
#property indicator_type7   DRAW_ARROW
#property indicator_color7  clrLimeGreen
#property indicator_style7  STYLE_SOLID
#property indicator_width7  1

#property indicator_label8  "Trend Down"
#property indicator_type8   DRAW_ARROW
#property indicator_color8  clrCrimson
#property indicator_style8  STYLE_SOLID
#property indicator_width8  1

//+------------------------------------------------------------------+
//| Input Parameters                                                  |
//+------------------------------------------------------------------+
input group "=== SNR Detection Settings ==="
input int    InpSNR_Lookback       = 50;       // SNR Lookback Period
input double InpSNR_MinDistance    = 0.0005;   // Minimum SNR Distance (price units)
input int    InpSNR_MaxLevels      = 10;       // Maximum SNR Levels to Track
input bool   InpUseFreshSNR        = true;     // Prioritize Fresh SNR Levels

input group "=== SNR Validation Settings ==="
input bool   InpRequireWickTouch   = true;     // Require Wick Touch (not body)
input bool   InpRequireLiqSweep    = true;     // Require Liquidity Sweep
input int    InpLiqSweep_Bars      = 5;        // Liquidity Sweep Lookback Bars
input double InpSNR_TouchTolerance = 0.0003;   // SNR Touch Tolerance (price units)

input group "=== Engulfing Pattern Settings ==="
input bool   InpUseEngulfing       = true;     // Use Engulfing Pattern Confirmation
input double InpEngulfMinRatio     = 1.2;      // Minimum Engulfing Ratio (body coverage)

input group "=== Trendline Settings ==="
input bool   InpUseTrendline       = true;     // Use Trendline Confluence
input int    InpTL_MinTouches      = 2;        // Minimum Trendline Touches
input int    InpTL_Lookback        = 30;       // Trendline Lookback Bars

input group "=== Multi-Timeframe Settings ==="
input ENUM_TIMEFRAMES InpHTF_Period = PERIOD_D1;  // Higher Timeframe
input ENUM_TIMEFRAMES InpLTF_Period = PERIOD_H1;  // Lower Timeframe (Confirmation)
input bool   InpUseMTF             = true;        // Enable Multi-Timeframe Analysis

input group "=== Risk Management ==="
input double InpRiskRewardRatio    = 2.0;      // Risk:Reward Ratio
input double InpSL_BufferPips      = 5.0;      // SL Buffer (pips beyond SNR)
input double InpTP_BufferPips      = 5.0;      // TP Buffer (pips before target)

input group "=== Display Settings ==="
input bool   InpShowDashboard      = true;     // Show Dashboard Panel
input bool   InpShowSNR_Lines      = true;     // Show SNR Lines on Chart
input bool   InpShowZones          = true;     // Show Congestion Zones
input color  InpBuyColor           = clrLime;  // Buy Signal Color
input color  InpSellColor          = clrRed;   // Sell Signal Color
input color  InpSupportColor       = clrGold;  // Support Level Color
input color  InpResistanceColor    = clrMagenta; // Resistance Level Color

input group "=== Alert Settings ==="
input bool   InpAlertPopup         = true;     // Enable Popup Alerts
input bool   InpAlertSound         = true;     // Enable Sound Alerts
input bool   InpAlertPush          = false;    // Enable Push Notifications
input bool   InpAlertEmail         = false;    // Enable Email Alerts

//+------------------------------------------------------------------+
//| Global Variables                                                   |
//+------------------------------------------------------------------+
// Indicator buffers
double BuySignalBuffer[];
double SellSignalBuffer[];
double StopLossBuffer[];
double TakeProfitBuffer[];
double SupportBuffer[];
double ResistanceBuffer[];
double TrendUpBuffer[];
double TrendDownBuffer[];

// Internal buffers
double SNR_Levels[];
double SNR_Types[];       // 1=Support, -1=Resistance
double SNR_Fresh[];       // 1=Fresh, 0=Unfresh
double SNR_Strength[];    // Validation strength score
double TrendDirection[];  // 1=Up, -1=Down, 0=Neutral
double SignalStrength[];  // Combined signal strength

// SNR Level structure
struct SNRLevel
{
   double price;
   int    type;           // 1=Support(V-shape), -1=Resistance(A-shape)
   int    snr_type;       // 0=Classical, 1=Breakout/Flipped, 2=Gap
   bool   is_fresh;
   int    touch_count;
   int    bar_formed;
   double strength;
   bool   has_liq_sweep;
   bool   has_congestion;
};

SNRLevel g_SNR_Levels[];
int      g_SNR_Count = 0;

// Trend state
int g_HTF_Trend = 0;     // Higher timeframe trend direction
int g_CurrentTrend = 0;  // Current timeframe trend

// Last signal tracking (prevent repainting)
int g_LastBuyBar = -1;
int g_LastSellBar = -1;
datetime g_LastAlertTime = 0;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                          |
//+------------------------------------------------------------------+
int OnInit()
{
   // Set indicator buffers
   SetIndexBuffer(0, BuySignalBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, SellSignalBuffer, INDICATOR_DATA);
   SetIndexBuffer(2, StopLossBuffer, INDICATOR_DATA);
   SetIndexBuffer(3, TakeProfitBuffer, INDICATOR_DATA);
   SetIndexBuffer(4, SupportBuffer, INDICATOR_DATA);
   SetIndexBuffer(5, ResistanceBuffer, INDICATOR_DATA);
   SetIndexBuffer(6, TrendUpBuffer, INDICATOR_DATA);
   SetIndexBuffer(7, TrendDownBuffer, INDICATOR_DATA);
   SetIndexBuffer(8, SNR_Levels, INDICATOR_CALCULATIONS);
   SetIndexBuffer(9, SNR_Types, INDICATOR_CALCULATIONS);
   SetIndexBuffer(10, SNR_Fresh, INDICATOR_CALCULATIONS);
   SetIndexBuffer(11, SNR_Strength, INDICATOR_CALCULATIONS);
   SetIndexBuffer(12, TrendDirection, INDICATOR_CALCULATIONS);
   SetIndexBuffer(13, SignalStrength, INDICATOR_CALCULATIONS);

   // Arrow codes
   PlotIndexSetInteger(0, PLOT_ARROW, 233);   // Buy arrow (up)
   PlotIndexSetInteger(1, PLOT_ARROW, 234);   // Sell arrow (down)
   PlotIndexSetInteger(2, PLOT_ARROW, 251);   // SL marker
   PlotIndexSetInteger(3, PLOT_ARROW, 251);   // TP marker
   PlotIndexSetInteger(4, PLOT_ARROW, 159);   // Support diamond
   PlotIndexSetInteger(5, PLOT_ARROW, 159);   // Resistance diamond
   PlotIndexSetInteger(6, PLOT_ARROW, 233);   // Trend up
   PlotIndexSetInteger(7, PLOT_ARROW, 234);   // Trend down

   // Empty values
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(3, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(4, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(5, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(6, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(7, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   // Initialize SNR array
   ArrayResize(g_SNR_Levels, InpSNR_MaxLevels);
   g_SNR_Count = 0;

   IndicatorSetString(INDICATOR_SHORTNAME, "Malaysian SNR Strategy v2.0");
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, "MSNR_");
   if(InpShowDashboard)
      DeleteDashboard();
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
   if(rates_total < InpSNR_Lookback + 10)
      return(0);

   int start = (prev_calculated > 0) ? prev_calculated - 1 : InpSNR_Lookback;

   // Initialize buffers for new bars
   if(prev_calculated == 0)
   {
      ArrayInitialize(BuySignalBuffer, EMPTY_VALUE);
      ArrayInitialize(SellSignalBuffer, EMPTY_VALUE);
      ArrayInitialize(StopLossBuffer, EMPTY_VALUE);
      ArrayInitialize(TakeProfitBuffer, EMPTY_VALUE);
      ArrayInitialize(SupportBuffer, EMPTY_VALUE);
      ArrayInitialize(ResistanceBuffer, EMPTY_VALUE);
      ArrayInitialize(TrendUpBuffer, EMPTY_VALUE);
      ArrayInitialize(TrendDownBuffer, EMPTY_VALUE);
      ArrayInitialize(TrendDirection, 0);
      ArrayInitialize(SignalStrength, 0);
   }

   for(int i = start; i < rates_total - 1; i++)
   {
      // Reset signal buffers for this bar
      BuySignalBuffer[i] = EMPTY_VALUE;
      SellSignalBuffer[i] = EMPTY_VALUE;
      StopLossBuffer[i] = EMPTY_VALUE;
      TakeProfitBuffer[i] = EMPTY_VALUE;
      SupportBuffer[i] = EMPTY_VALUE;
      ResistanceBuffer[i] = EMPTY_VALUE;
      TrendUpBuffer[i] = EMPTY_VALUE;
      TrendDownBuffer[i] = EMPTY_VALUE;

      // Step 1: Detect SNR Levels (Malaysian method - body close/open)
      DetectSNR_Levels(i, open, high, low, close, rates_total);

      // Step 2: Determine Trend Direction
      int trend = DetermineTrend(i, open, high, low, close, rates_total);
      TrendDirection[i] = trend;

      if(trend == 1)
         TrendUpBuffer[i] = low[i] - GetPipValue() * 2;
      else if(trend == -1)
         TrendDownBuffer[i] = high[i] + GetPipValue() * 2;

      // Step 3: Check for valid trade setups
      double sl_price = 0, tp_price = 0;
      int signal = CheckTradeSetup(i, open, high, low, close, rates_total, sl_price, tp_price);

      // Step 4: Plot signals (only on confirmed, closed bars to avoid repainting)
      if(signal == 1 && i != rates_total - 1)  // Buy signal, not on current bar
      {
         BuySignalBuffer[i] = low[i] - GetPipValue() * 5;
         StopLossBuffer[i] = sl_price;
         TakeProfitBuffer[i] = tp_price;
         SignalStrength[i] = 1;

         // Alert handling
         if(i == rates_total - 2 && InpAlertPopup)
            SendAlert("BUY", close[i], sl_price, tp_price, time[i]);
      }
      else if(signal == -1 && i != rates_total - 1)  // Sell signal, not on current bar
      {
         SellSignalBuffer[i] = high[i] + GetPipValue() * 5;
         StopLossBuffer[i] = sl_price;
         TakeProfitBuffer[i] = tp_price;
         SignalStrength[i] = -1;

         // Alert handling
         if(i == rates_total - 2 && InpAlertPopup)
            SendAlert("SELL", close[i], sl_price, tp_price, time[i]);
      }

      // Step 5: Mark SNR levels on chart
      MarkSNR_OnChart(i, open, high, low, close, time, rates_total);
   }

   // Update dashboard
   if(InpShowDashboard)
      UpdateDashboard(rates_total, open, high, low, close, time);

   return(rates_total);
}

//+------------------------------------------------------------------+
//| Detect Malaysian SNR Levels                                       |
//| V-shape = Support (bearish close -> bullish open)                 |
//| A-shape = Resistance (bullish close -> bearish open)              |
//+------------------------------------------------------------------+
void DetectSNR_Levels(int bar, const double &open[], const double &high[],
                      const double &low[], const double &close[], int rates_total)
{
   if(bar < 2) return;

   // Malaysian SNR: Focus on body (close/open), ignore wicks
   // Resistance (A-shape): Bullish candle close -> Next bearish candle open
   bool isBullish_prev = (close[bar-1] > open[bar-1]);
   bool isBearish_curr = (close[bar] < open[bar]);
   bool isBullish_curr = (close[bar] > open[bar]);
   bool isBearish_prev = (close[bar-1] < open[bar-1]);

   // A-shape Resistance: Previous bullish close meets current bearish open
   if(isBullish_prev && isBearish_curr)
   {
      double snr_price = (close[bar-1] + open[bar]) / 2.0;
      AddSNR_Level(snr_price, -1, 0, bar);  // Resistance, Classical
   }

   // V-shape Support: Previous bearish close meets current bullish open
   if(isBearish_prev && isBullish_curr)
   {
      double snr_price = (close[bar-1] + open[bar]) / 2.0;
      AddSNR_Level(snr_price, 1, 0, bar);   // Support, Classical
   }

   // Gap SNR Detection (Open-Close gap between sessions)
   double gap = MathAbs(open[bar] - close[bar-1]);
   double avg_body = GetAverageBody(bar, open, close, 10);

   if(gap > avg_body * 0.5)
   {
      double gap_price = (open[bar] + close[bar-1]) / 2.0;
      int gap_type = (open[bar] > close[bar-1]) ? 1 : -1;  // Gap up = Support, Gap down = Resistance
      AddSNR_Level(gap_price, gap_type, 2, bar);  // Gap type SNR
   }

   // Breakout (Flipped) SNR Detection
   DetectFlippedSNR(bar, open, high, low, close, rates_total);
}

//+------------------------------------------------------------------+
//| Detect Breakout/Flipped SNR levels                                |
//+------------------------------------------------------------------+
void DetectFlippedSNR(int bar, const double &open[], const double &high[],
                      const double &low[], const double &close[], int rates_total)
{
   if(bar < InpSNR_Lookback) return;

   // Check if any existing support has been broken (becomes resistance)
   // or any resistance has been broken (becomes support)
   for(int j = 0; j < g_SNR_Count; j++)
   {
      double level = g_SNR_Levels[j].price;
      int level_type = g_SNR_Levels[j].type;

      // Support broken by body close below -> becomes Resistance
      if(level_type == 1 && close[bar] < level && close[bar-1] >= level)
      {
         // Flip to resistance
         g_SNR_Levels[j].type = -1;
         g_SNR_Levels[j].snr_type = 1;  // Breakout/Flipped
         g_SNR_Levels[j].is_fresh = true;
         g_SNR_Levels[j].bar_formed = bar;
      }
      // Resistance broken by body close above -> becomes Support
      else if(level_type == -1 && close[bar] > level && close[bar-1] <= level)
      {
         // Flip to support
         g_SNR_Levels[j].type = 1;
         g_SNR_Levels[j].snr_type = 1;  // Breakout/Flipped
         g_SNR_Levels[j].is_fresh = true;
         g_SNR_Levels[j].bar_formed = bar;
      }
   }
}

//+------------------------------------------------------------------+
//| Add new SNR level to tracking array                               |
//+------------------------------------------------------------------+
void AddSNR_Level(double price, int type, int snr_type, int bar)
{
   // Check if level already exists within tolerance
   for(int i = 0; i < g_SNR_Count; i++)
   {
      if(MathAbs(g_SNR_Levels[i].price - price) < InpSNR_TouchTolerance)
      {
         // Update existing level - increment touch count
         g_SNR_Levels[i].touch_count++;
         g_SNR_Levels[i].is_fresh = false;  // No longer fresh after re-touch
         g_SNR_Levels[i].strength += 0.5;
         return;
      }
   }

   // Add new level
   if(g_SNR_Count >= InpSNR_MaxLevels)
   {
      // Remove oldest/weakest level
      RemoveWeakestSNR();
   }

   if(g_SNR_Count < ArraySize(g_SNR_Levels))
   {
      g_SNR_Levels[g_SNR_Count].price = price;
      g_SNR_Levels[g_SNR_Count].type = type;
      g_SNR_Levels[g_SNR_Count].snr_type = snr_type;
      g_SNR_Levels[g_SNR_Count].is_fresh = true;
      g_SNR_Levels[g_SNR_Count].touch_count = 1;
      g_SNR_Levels[g_SNR_Count].bar_formed = bar;
      g_SNR_Levels[g_SNR_Count].strength = 1.0;
      g_SNR_Levels[g_SNR_Count].has_liq_sweep = false;
      g_SNR_Levels[g_SNR_Count].has_congestion = false;
      g_SNR_Count++;
   }
}

//+------------------------------------------------------------------+
//| Remove weakest SNR level                                          |
//+------------------------------------------------------------------+
void RemoveWeakestSNR()
{
   if(g_SNR_Count == 0) return;

   int weakest = 0;
   double min_strength = g_SNR_Levels[0].strength;

   for(int i = 1; i < g_SNR_Count; i++)
   {
      if(g_SNR_Levels[i].strength < min_strength)
      {
         min_strength = g_SNR_Levels[i].strength;
         weakest = i;
      }
   }

   // Shift array
   for(int i = weakest; i < g_SNR_Count - 1; i++)
      g_SNR_Levels[i] = g_SNR_Levels[i+1];

   g_SNR_Count--;
}

//+------------------------------------------------------------------+
//| Determine Market Trend Direction                                   |
//| Using structure analysis (higher highs/lows)                      |
//+------------------------------------------------------------------+
int DetermineTrend(int bar, const double &open[], const double &high[],
                   const double &low[], const double &close[], int rates_total)
{
   if(bar < 20) return 0;

   // Structure-based trend detection
   // Look for Higher Highs + Higher Lows (uptrend)
   // or Lower Highs + Lower Lows (downtrend)
   int hh_count = 0, hl_count = 0;
   int lh_count = 0, ll_count = 0;
   int lookback = MathMin(20, bar);

   double prev_high = high[bar - lookback];
   double prev_low = low[bar - lookback];

   for(int i = bar - lookback + 1; i <= bar; i++)
   {
      // Check swing highs
      if(i >= 2 && i < rates_total - 1)
      {
         if(high[i] > high[i-1] && high[i] > high[i-2])
         {
            if(high[i] > prev_high) hh_count++;
            else lh_count++;
            prev_high = high[i];
         }
         if(low[i] < low[i-1] && low[i] < low[i-2])
         {
            if(low[i] > prev_low) hl_count++;
            else ll_count++;
            prev_low = low[i];
         }
      }
   }

   // Determine trend
   if(hh_count >= 2 && hl_count >= 2)
      return 1;   // Uptrend
   else if(lh_count >= 2 && ll_count >= 2)
      return -1;  // Downtrend

   // Use HTF trend as fallback
   if(InpUseMTF)
      return GetHTF_Trend();

   return 0;  // Neutral/Ranging
}

//+------------------------------------------------------------------+
//| Get Higher Timeframe Trend                                        |
//+------------------------------------------------------------------+
int GetHTF_Trend()
{
   double htf_close[];
   double htf_open[];
   ArraySetAsSeries(htf_close, true);
   ArraySetAsSeries(htf_open, true);

   int copied = CopyClose(_Symbol, InpHTF_Period, 0, 10, htf_close);
   int copied2 = CopyOpen(_Symbol, InpHTF_Period, 0, 10, htf_open);

   if(copied < 10 || copied2 < 10) return 0;

   // Simple HTF trend: Compare recent closes
   int bullish = 0, bearish = 0;
   for(int i = 0; i < 5; i++)
   {
      if(htf_close[i] > htf_open[i]) bullish++;
      else bearish++;
   }

   if(bullish >= 3) return 1;
   if(bearish >= 3) return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| Check for Valid Trade Setup                                        |
//| Combines: SNR Touch + Validation + Confirmation                   |
//+------------------------------------------------------------------+
int CheckTradeSetup(int bar, const double &open[], const double &high[],
                    const double &low[], const double &close[], int rates_total,
                    double &sl_price, double &tp_price)
{
   if(bar < InpSNR_Lookback || bar >= rates_total - 1) return 0;

   int signal = 0;
   double pip = GetPipValue();

   // Check each SNR level for valid setup
   for(int j = 0; j < g_SNR_Count; j++)
   {
      double level = g_SNR_Levels[j].price;
      int level_type = g_SNR_Levels[j].type;

      // Skip if not fresh and fresh is required
      if(InpUseFreshSNR && !g_SNR_Levels[j].is_fresh) continue;

      // === BUY SETUP: Price touches Support level ===
      if(level_type == 1)  // Support
      {
         if(!ValidateSNR_Touch(bar, level, 1, open, high, low, close, rates_total))
            continue;

         // Check validation conditions
         bool valid = true;
         double strength = 1.0;

         // 1. Wick touch validation (first touch must be wick, not body)
         if(InpRequireWickTouch)
         {
            if(!IsWickTouch(bar, level, 1, open, high, low, close))
            {
               valid = false;
               continue;
            }
            strength += 1.0;
         }

         // 2. Liquidity Sweep validation
         if(InpRequireLiqSweep)
         {
            if(HasLiquiditySweep(bar, 1, open, high, low, close, rates_total))
            {
               strength += 2.0;
               g_SNR_Levels[j].has_liq_sweep = true;
            }
            else if(InpRequireLiqSweep)
            {
               valid = false;
               continue;
            }
         }

         // 3. Engulfing pattern confirmation
         if(InpUseEngulfing)
         {
            if(IsBullishEngulfing(bar, open, high, low, close))
               strength += 1.5;
            else
               valid = false;
         }

         // 4. Trendline confluence (optional boost)
         if(InpUseTrendline && HasTrendlineConfluence(bar, level, 1, open, high, low, close, rates_total))
            strength += 1.5;

         // 5. Trend direction alignment
         int trend = (int)TrendDirection[bar];
         if(trend == 1) strength += 1.0;  // Aligned with uptrend
         else if(trend == -1) strength -= 1.0;  // Against trend

         if(valid && strength >= 3.0)
         {
            // Calculate SL and TP
            sl_price = level - (InpSL_BufferPips * pip);

            // TP at next resistance or by RR ratio
            double nearest_resistance = FindNearestSNR(level, -1);
            if(nearest_resistance > 0)
               tp_price = nearest_resistance - (InpTP_BufferPips * pip);
            else
               tp_price = close[bar] + (close[bar] - sl_price) * InpRiskRewardRatio;

            signal = 1;
            g_SNR_Levels[j].is_fresh = false;
            break;
         }
      }
      // === SELL SETUP: Price touches Resistance level ===
      else if(level_type == -1)  // Resistance
      {
         if(!ValidateSNR_Touch(bar, level, -1, open, high, low, close, rates_total))
            continue;

         bool valid = true;
         double strength = 1.0;

         // 1. Wick touch validation
         if(InpRequireWickTouch)
         {
            if(!IsWickTouch(bar, level, -1, open, high, low, close))
            {
               valid = false;
               continue;
            }
            strength += 1.0;
         }

         // 2. Liquidity Sweep validation
         if(InpRequireLiqSweep)
         {
            if(HasLiquiditySweep(bar, -1, open, high, low, close, rates_total))
            {
               strength += 2.0;
               g_SNR_Levels[j].has_liq_sweep = true;
            }
            else if(InpRequireLiqSweep)
            {
               valid = false;
               continue;
            }
         }

         // 3. Engulfing pattern confirmation
         if(InpUseEngulfing)
         {
            if(IsBearishEngulfing(bar, open, high, low, close))
               strength += 1.5;
            else
               valid = false;
         }

         // 4. Trendline confluence
         if(InpUseTrendline && HasTrendlineConfluence(bar, level, -1, open, high, low, close, rates_total))
            strength += 1.5;

         // 5. Trend direction alignment
         int trend = (int)TrendDirection[bar];
         if(trend == -1) strength += 1.0;
         else if(trend == 1) strength -= 1.0;

         if(valid && strength >= 3.0)
         {
            sl_price = level + (InpSL_BufferPips * pip);

            double nearest_support = FindNearestSNR(level, 1);
            if(nearest_support > 0)
               tp_price = nearest_support + (InpTP_BufferPips * pip);
            else
               tp_price = close[bar] - (sl_price - close[bar]) * InpRiskRewardRatio;

            signal = -1;
            g_SNR_Levels[j].is_fresh = false;
            break;
         }
      }
   }

   return signal;
}

//+------------------------------------------------------------------+
//| Validate SNR Touch (price is near the level)                      |
//+------------------------------------------------------------------+
bool ValidateSNR_Touch(int bar, double level, int direction,
                       const double &open[], const double &high[],
                       const double &low[], const double &close[], int rates_total)
{
   double tolerance = InpSNR_TouchTolerance;

   if(direction == 1)  // Support - low should touch level
   {
      return (low[bar] <= level + tolerance && low[bar] >= level - tolerance * 3);
   }
   else  // Resistance - high should touch level
   {
      return (high[bar] >= level - tolerance && high[bar] <= level + tolerance * 3);
   }
}

//+------------------------------------------------------------------+
//| Check if touch is wick (not body) - Malaysian rule                |
//| "First touch of an SNR MUST be candle's WICK or SHADOW"          |
//+------------------------------------------------------------------+
bool IsWickTouch(int bar, double level, int direction,
                 const double &open[], const double &high[],
                 const double &low[], const double &close[])
{
   double body_top = MathMax(open[bar], close[bar]);
   double body_bot = MathMin(open[bar], close[bar]);
   double tolerance = InpSNR_TouchTolerance;

   if(direction == 1)  // Support - wick should touch, body should be above
   {
      // The low (wick) touches the level but body stays above
      return (low[bar] <= level + tolerance && body_bot > level + tolerance);
   }
   else  // Resistance - wick should touch, body should be below
   {
      // The high (wick) touches the level but body stays below
      return (high[bar] >= level - tolerance && body_top < level - tolerance);
   }
}

//+------------------------------------------------------------------+
//| Check for Liquidity Sweep                                         |
//| "Grabbing previous candle's high or low at SNR touch"             |
//+------------------------------------------------------------------+
bool HasLiquiditySweep(int bar, int direction,
                       const double &open[], const double &high[],
                       const double &low[], const double &close[], int rates_total)
{
   if(bar < InpLiqSweep_Bars + 1) return false;

   if(direction == 1)  // Buy setup - look for sweep of previous lows
   {
      // Current bar's low takes out previous bars' lows (liquidity grab)
      for(int i = 1; i <= InpLiqSweep_Bars; i++)
      {
         if(bar - i < 0) break;
         if(low[bar] < low[bar-i] && close[bar] > low[bar-i])
         {
            return true;  // Swept below previous low but closed above
         }
      }
   }
   else  // Sell setup - look for sweep of previous highs
   {
      for(int i = 1; i <= InpLiqSweep_Bars; i++)
      {
         if(bar - i < 0) break;
         if(high[bar] > high[bar-i] && close[bar] < high[bar-i])
         {
            return true;  // Swept above previous high but closed below
         }
      }
   }

   return false;
}

//+------------------------------------------------------------------+
//| Check for Bullish Engulfing Pattern                               |
//+------------------------------------------------------------------+
bool IsBullishEngulfing(int bar, const double &open[], const double &high[],
                        const double &low[], const double &close[])
{
   if(bar < 1) return false;

   // Previous candle must be bearish
   bool prev_bearish = (close[bar-1] < open[bar-1]);
   // Current candle must be bullish
   bool curr_bullish = (close[bar] > open[bar]);

   if(!prev_bearish || !curr_bullish) return false;

   // Current body must engulf previous body
   double prev_body = MathAbs(close[bar-1] - open[bar-1]);
   double curr_body = MathAbs(close[bar] - open[bar]);

   // Body must be at least InpEngulfMinRatio times the previous body
   if(curr_body < prev_body * InpEngulfMinRatio) return false;

   // Current open must be at or below previous close
   // Current close must be at or above previous open
   if(open[bar] <= close[bar-1] && close[bar] >= open[bar-1])
      return true;

   return false;
}

//+------------------------------------------------------------------+
//| Check for Bearish Engulfing Pattern                               |
//+------------------------------------------------------------------+
bool IsBearishEngulfing(int bar, const double &open[], const double &high[],
                        const double &low[], const double &close[])
{
   if(bar < 1) return false;

   bool prev_bullish = (close[bar-1] > open[bar-1]);
   bool curr_bearish = (close[bar] < open[bar]);

   if(!prev_bullish || !curr_bearish) return false;

   double prev_body = MathAbs(close[bar-1] - open[bar-1]);
   double curr_body = MathAbs(close[bar] - open[bar]);

   if(curr_body < prev_body * InpEngulfMinRatio) return false;

   if(open[bar] >= close[bar-1] && close[bar] <= open[bar-1])
      return true;

   return false;
}

//+------------------------------------------------------------------+
//| Check for Trendline Confluence                                    |
//| Marriage Concept: TL intersects with SNR at same point            |
//+------------------------------------------------------------------+
bool HasTrendlineConfluence(int bar, double snr_level, int direction,
                            const double &open[], const double &high[],
                            const double &low[], const double &close[], int rates_total)
{
   if(bar < InpTL_Lookback) return false;

   // Find SNR points to connect trendline (at least 2 SNRs)
   double tl_points[];
   int tl_bars[];
   ArrayResize(tl_points, 0);
   ArrayResize(tl_bars, 0);

   int lookback = MathMin(InpTL_Lookback, bar);

   if(direction == 1)  // Upward trendline (connecting lows/supports)
   {
      // Find swing lows that form ascending trendline
      for(int i = bar - lookback; i < bar - 2; i++)
      {
         if(i < 2) continue;
         // Swing low detection
         if(low[i] < low[i-1] && low[i] < low[i-2] &&
            low[i] < low[i+1] && low[i] < low[i+2])
         {
            int size = ArraySize(tl_points);
            ArrayResize(tl_points, size + 1);
            ArrayResize(tl_bars, size + 1);
            tl_points[size] = (open[i] + close[i]) / 2.0;  // Use body midpoint
            tl_bars[size] = i;
         }
      }
   }
   else  // Downward trendline (connecting highs/resistances)
   {
      for(int i = bar - lookback; i < bar - 2; i++)
      {
         if(i < 2) continue;
         if(high[i] > high[i-1] && high[i] > high[i-2] &&
            high[i] > high[i+1] && high[i] > high[i+2])
         {
            int size = ArraySize(tl_points);
            ArrayResize(tl_points, size + 1);
            ArrayResize(tl_bars, size + 1);
            tl_points[size] = (open[i] + close[i]) / 2.0;
            tl_bars[size] = i;
         }
      }
   }

   // Need at least 2 points to form trendline
   if(ArraySize(tl_points) < InpTL_MinTouches) return false;

   // Calculate trendline value at current bar using last 2 points
   int n = ArraySize(tl_points);
   double slope = (tl_points[n-1] - tl_points[n-2]) / (double)(tl_bars[n-1] - tl_bars[n-2]);
   double tl_value_at_bar = tl_points[n-1] + slope * (bar - tl_bars[n-1]);

   // Check if trendline intersects near the SNR level
   double tolerance = InpSNR_TouchTolerance * 3;
   if(MathAbs(tl_value_at_bar - snr_level) < tolerance)
      return true;

   return false;
}

//+------------------------------------------------------------------+
//| Find nearest SNR level of specified type                          |
//+------------------------------------------------------------------+
double FindNearestSNR(double from_price, int type)
{
   double nearest = 0;
   double min_dist = DBL_MAX;

   for(int i = 0; i < g_SNR_Count; i++)
   {
      if(g_SNR_Levels[i].type != type) continue;

      double dist = MathAbs(g_SNR_Levels[i].price - from_price);
      if(dist < min_dist && dist > InpSNR_TouchTolerance)
      {
         if(type == 1 && g_SNR_Levels[i].price < from_price)
         {
            min_dist = dist;
            nearest = g_SNR_Levels[i].price;
         }
         else if(type == -1 && g_SNR_Levels[i].price > from_price)
         {
            min_dist = dist;
            nearest = g_SNR_Levels[i].price;
         }
      }
   }

   return nearest;
}

//+------------------------------------------------------------------+
//| Mark SNR levels on chart                                          |
//+------------------------------------------------------------------+
void MarkSNR_OnChart(int bar, const double &open[], const double &high[],
                     const double &low[], const double &close[],
                     const datetime &time[], int rates_total)
{
   if(!InpShowSNR_Lines) return;
   if(bar != rates_total - 2) return;  // Only update on most recent closed bar

   // Draw horizontal lines for active SNR levels
   ObjectsDeleteAll(0, "MSNR_Line_");

   for(int i = 0; i < g_SNR_Count; i++)
   {
      string name = "MSNR_Line_" + IntegerToString(i);
      double level = g_SNR_Levels[i].price;
      color line_color = (g_SNR_Levels[i].type == 1) ? InpSupportColor : InpResistanceColor;
      ENUM_LINE_STYLE line_style = g_SNR_Levels[i].is_fresh ? STYLE_SOLID : STYLE_DOT;
      int line_width = g_SNR_Levels[i].is_fresh ? 2 : 1;

      if(ObjectFind(0, name) < 0)
         ObjectCreate(0, name, OBJ_HLINE, 0, 0, level);

      ObjectSetDouble(0, name, OBJPROP_PRICE, level);
      ObjectSetInteger(0, name, OBJPROP_COLOR, line_color);
      ObjectSetInteger(0, name, OBJPROP_STYLE, line_style);
      ObjectSetInteger(0, name, OBJPROP_WIDTH, line_width);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);

      // Add label
      string label_name = "MSNR_Label_" + IntegerToString(i);
      string label_text = "";

      switch(g_SNR_Levels[i].snr_type)
      {
         case 0: label_text = "Classical"; break;
         case 1: label_text = "Flipped"; break;
         case 2: label_text = "Gap"; break;
      }

      label_text += (g_SNR_Levels[i].type == 1) ? " S" : " R";
      if(g_SNR_Levels[i].is_fresh) label_text += " [Fresh]";
      if(g_SNR_Levels[i].has_liq_sweep) label_text += " +LS";

      ObjectCreate(0, label_name, OBJ_TEXT, 0, time[bar], level);
      ObjectSetString(0, label_name, OBJPROP_TEXT, label_text);
      ObjectSetInteger(0, label_name, OBJPROP_COLOR, line_color);
      ObjectSetInteger(0, label_name, OBJPROP_FONTSIZE, 8);
   }

   // Draw congestion zones
   if(InpShowZones)
      DrawCongestionZones(bar, open, high, low, close, time, rates_total);
}

//+------------------------------------------------------------------+
//| Draw Congestion Zones                                             |
//+------------------------------------------------------------------+
void DrawCongestionZones(int bar, const double &open[], const double &high[],
                         const double &low[], const double &close[],
                         const datetime &time[], int rates_total)
{
   ObjectsDeleteAll(0, "MSNR_Zone_");

   for(int i = 0; i < g_SNR_Count; i++)
   {
      if(g_SNR_Levels[i].touch_count < 3) continue;  // Need 3+ touches for congestion

      string name = "MSNR_Zone_" + IntegerToString(i);
      double level = g_SNR_Levels[i].price;
      double zone_size = InpSNR_TouchTolerance * 3;

      ObjectCreate(0, name, OBJ_RECTANGLE, 0,
                   time[MathMax(0, bar - 20)], level - zone_size,
                   time[bar], level + zone_size);

      color zone_color = (g_SNR_Levels[i].type == 1) ? clrDarkGreen : clrDarkRed;
      ObjectSetInteger(0, name, OBJPROP_COLOR, zone_color);
      ObjectSetInteger(0, name, OBJPROP_FILL, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   }
}

//+------------------------------------------------------------------+
//| Dashboard Panel Functions                                          |
//+------------------------------------------------------------------+
void UpdateDashboard(int rates_total, const double &open[], const double &high[],
                     const double &low[], const double &close[], const datetime &time[])
{
   int x = 10, y = 30;
   int line_height = 18;
   color text_color = clrWhite;
   color bg_color = C'32,32,32';

   // Background
   CreateLabel("MSNR_DB_BG", x-5, y-5, 260, 220, bg_color);

   // Title
   CreateText("MSNR_DB_Title", x, y, "Malaysian SNR Strategy v2.0", clrGold, 10);
   y += line_height + 5;

   // Trend Direction
   int trend = (rates_total > 1) ? (int)TrendDirection[rates_total-2] : 0;
   string trend_text = (trend == 1) ? "BULLISH" : (trend == -1) ? "BEARISH" : "NEUTRAL";
   color trend_color = (trend == 1) ? clrLime : (trend == -1) ? clrRed : clrGray;
   CreateText("MSNR_DB_Trend", x, y, "Trend: " + trend_text, trend_color, 9);
   y += line_height;

   // HTF Trend
   int htf_trend = GetHTF_Trend();
   string htf_text = (htf_trend == 1) ? "BULLISH" : (htf_trend == -1) ? "BEARISH" : "NEUTRAL";
   color htf_color = (htf_trend == 1) ? clrLime : (htf_trend == -1) ? clrRed : clrGray;
   CreateText("MSNR_DB_HTF", x, y, "HTF Trend: " + htf_text, htf_color, 9);
   y += line_height;

   // Active SNR Levels
   CreateText("MSNR_DB_SNR", x, y, "Active SNR Levels: " + IntegerToString(g_SNR_Count), text_color, 9);
   y += line_height;

   // Fresh Levels Count
   int fresh_count = 0;
   for(int i = 0; i < g_SNR_Count; i++)
      if(g_SNR_Levels[i].is_fresh) fresh_count++;
   CreateText("MSNR_DB_Fresh", x, y, "Fresh Levels: " + IntegerToString(fresh_count), clrYellow, 9);
   y += line_height;

   // Last Signal
   string last_signal = "None";
   color sig_color = clrGray;
   for(int i = rates_total - 2; i >= MathMax(0, rates_total - 50); i--)
   {
      if(SignalStrength[i] > 0)
      {
         last_signal = "BUY @ " + DoubleToString(close[i], _Digits);
         sig_color = clrLime;
         break;
      }
      else if(SignalStrength[i] < 0)
      {
         last_signal = "SELL @ " + DoubleToString(close[i], _Digits);
         sig_color = clrRed;
         break;
      }
   }
   CreateText("MSNR_DB_Signal", x, y, "Last Signal: " + last_signal, sig_color, 9);
   y += line_height;

   // Symbol and Timeframe
   CreateText("MSNR_DB_Symbol", x, y, "Symbol: " + _Symbol, text_color, 9);
   y += line_height;
   CreateText("MSNR_DB_TF", x, y, "Timeframe: " + GetTimeframeString(Period()), text_color, 9);
   y += line_height;

   // Spread
   double spread_val = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point;
   CreateText("MSNR_DB_Spread", x, y, "Spread: " + DoubleToString(spread_val, _Digits), text_color, 9);
   y += line_height;

   // Status
   CreateText("MSNR_DB_Status", x, y, "Status: Active | Non-Repainting", clrLime, 9);
}

//+------------------------------------------------------------------+
//| Create dashboard background label                                  |
//+------------------------------------------------------------------+
void CreateLabel(string name, int x, int y, int width, int height, color bg_color)
{
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   }
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, width);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, height);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg_color);
   ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, clrGray);
}

//+------------------------------------------------------------------+
//| Create dashboard text label                                        |
//+------------------------------------------------------------------+
void CreateText(string name, int x, int y, string text, color text_color, int font_size)
{
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   }
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, text_color);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, font_size);
   ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
}

//+------------------------------------------------------------------+
//| Delete Dashboard                                                   |
//+------------------------------------------------------------------+
void DeleteDashboard()
{
   ObjectsDeleteAll(0, "MSNR_DB_");
}

//+------------------------------------------------------------------+
//| Send Alert                                                         |
//+------------------------------------------------------------------+
void SendAlert(string signal_type, double price, double sl, double tp, datetime signal_time)
{
   if(signal_time <= g_LastAlertTime) return;
   g_LastAlertTime = signal_time;

   string msg = "Malaysian SNR | " + _Symbol + " " + GetTimeframeString(Period()) +
                " | " + signal_type + " Signal" +
                " | Entry: " + DoubleToString(price, _Digits) +
                " | SL: " + DoubleToString(sl, _Digits) +
                " | TP: " + DoubleToString(tp, _Digits);

   if(InpAlertPopup)
      Alert(msg);

   if(InpAlertSound)
      PlaySound("alert.wav");

   if(InpAlertPush)
      SendNotification(msg);

   if(InpAlertEmail)
      SendMail("Malaysian SNR Signal - " + signal_type, msg);
}

//+------------------------------------------------------------------+
//| Utility: Get pip value                                             |
//+------------------------------------------------------------------+
double GetPipValue()
{
   if(_Digits == 3 || _Digits == 5)
      return _Point * 10;
   return _Point;
}

//+------------------------------------------------------------------+
//| Utility: Get average body size                                     |
//+------------------------------------------------------------------+
double GetAverageBody(int bar, const double &open[], const double &close[], int period)
{
   double sum = 0;
   int count = 0;
   for(int i = MathMax(0, bar - period); i < bar; i++)
   {
      sum += MathAbs(close[i] - open[i]);
      count++;
   }
   return (count > 0) ? sum / count : _Point;
}

//+------------------------------------------------------------------+
//| Utility: Get timeframe as string                                   |
//+------------------------------------------------------------------+
string GetTimeframeString(ENUM_TIMEFRAMES tf)
{
   switch(tf)
   {
      case PERIOD_M1:  return "M1";
      case PERIOD_M5:  return "M5";
      case PERIOD_M15: return "M15";
      case PERIOD_M30: return "M30";
      case PERIOD_H1:  return "H1";
      case PERIOD_H4:  return "H4";
      case PERIOD_D1:  return "D1";
      case PERIOD_W1:  return "W1";
      case PERIOD_MN1: return "MN1";
      default:         return "Unknown";
   }
}
//+------------------------------------------------------------------+
