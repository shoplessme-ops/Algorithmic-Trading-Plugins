//+------------------------------------------------------------------+
//|                                          MalaysianSNR_EA.mq5     |
//|                       Malaysian SNR Price Action Strategy EA      |
//|                       Based on Price Action Traders Course        |
//+------------------------------------------------------------------+
#property copyright "Price Action Traders Strategy"
#property link      "https://github.com/shoplessme-ops/Algorithmic-Trading-Plugins"
#property version   "2.00"
#property strict

//+------------------------------------------------------------------+
//| Include Libraries                                                  |
//+------------------------------------------------------------------+
#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\OrderInfo.mqh>
#include <Trade\AccountInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//+------------------------------------------------------------------+
//| Input Parameters                                                   |
//+------------------------------------------------------------------+
input group "=== Trade Settings ==="
input double InpLotSize            = 0.01;     // Fixed Lot Size (if risk mode off)
input double InpRiskPercent        = 1.0;      // Risk Per Trade (% of balance)
input bool   InpUseRiskManagement  = true;     // Use Risk-Based Position Sizing
input int    InpMaxOpenTrades      = 3;        // Maximum Simultaneous Open Trades
input int    InpMaxTradesPerDay    = 5;        // Maximum Trades Per Day
input int    InpMagicNumber        = 20240101; // Magic Number (unique EA ID)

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
input double InpEngulfMinRatio     = 1.2;      // Minimum Engulfing Ratio

input group "=== Trendline Settings ==="
input bool   InpUseTrendline       = true;     // Use Trendline Confluence
input int    InpTL_MinTouches      = 2;        // Minimum Trendline Touches
input int    InpTL_Lookback        = 30;       // Trendline Lookback Bars

input group "=== Multi-Timeframe Settings ==="
input ENUM_TIMEFRAMES InpHTF_Period = PERIOD_D1;  // Higher Timeframe
input ENUM_TIMEFRAMES InpLTF_Period = PERIOD_H1;  // Lower Timeframe (Confirmation)
input bool   InpUseMTF             = true;        // Enable Multi-Timeframe Analysis

input group "=== Stop Loss & Take Profit ==="
input double InpRiskRewardRatio    = 2.0;      // Risk:Reward Ratio
input double InpSL_BufferPips      = 5.0;      // SL Buffer (pips beyond SNR)
input double InpTP_BufferPips      = 5.0;      // TP Buffer (pips before target)
input double InpMinSL_Pips         = 10.0;     // Minimum SL Distance (pips)
input double InpMaxSL_Pips         = 100.0;    // Maximum SL Distance (pips)

input group "=== Trailing Stop & Break-Even ==="
input bool   InpUseTrailingStop    = true;     // Enable Trailing Stop
input double InpTrailStart_Pips    = 20.0;     // Trail Start (pips in profit)
input double InpTrailStep_Pips     = 10.0;     // Trail Step (pips)
input bool   InpUseBreakEven       = true;     // Enable Break-Even
input double InpBE_Trigger_Pips    = 15.0;     // Break-Even Trigger (pips in profit)
input double InpBE_Offset_Pips     = 2.0;      // Break-Even Offset (pips above entry)

input group "=== Time Filter ==="
input bool   InpUseTimeFilter      = false;    // Enable Trading Time Filter
input int    InpStartHour          = 8;        // Trading Start Hour (server time)
input int    InpEndHour            = 20;       // Trading End Hour (server time)
input bool   InpAvoidFriday        = false;    // Avoid Trading on Fridays

input group "=== Signal Filter ==="
input double InpMinSignalStrength  = 3.0;      // Minimum Signal Strength to Trade
input int    InpSignalExpiry_Bars  = 3;        // Signal Expiry (bars after signal)
input bool   InpRequireTrendAlign  = true;     // Require Trend Alignment

//+------------------------------------------------------------------+
//| Global Variables                                                   |
//+------------------------------------------------------------------+
CTrade         trade;
CPositionInfo  posInfo;
COrderInfo     orderInfo;
CAccountInfo   accountInfo;
CSymbolInfo    symbolInfo;

// SNR Level structure
struct SNRLevel
{
   double price;
   int    type;           // 1=Support, -1=Resistance
   int    snr_type;       // 0=Classical, 1=Breakout/Flipped, 2=Gap
   bool   is_fresh;
   int    touch_count;
   int    bar_formed;
   double strength;
   bool   has_liq_sweep;
};

SNRLevel g_SNR_Levels[];
int      g_SNR_Count = 0;

// Trade tracking
int      g_TradesToday = 0;
datetime g_LastTradeDate = 0;
datetime g_LastBarTime = 0;
int      g_LastSignalBar = -1;
int      g_LastSignalType = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                     |
//+------------------------------------------------------------------+
int OnInit()
{
   // Validate inputs
   if(InpLotSize <= 0)
   {
      Print("ERROR: Lot size must be positive");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpRiskPercent <= 0 || InpRiskPercent > 10)
   {
      Print("ERROR: Risk percent must be between 0.1 and 10");
      return(INIT_PARAMETERS_INCORRECT);
   }

   // Initialize trade object
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(10);
   trade.SetTypeFilling(ORDER_FILLING_FOK);
   trade.SetMarginMode();

   // Initialize symbol info
   symbolInfo.Name(_Symbol);
   symbolInfo.Refresh();

   // Initialize SNR array
   ArrayResize(g_SNR_Levels, InpSNR_MaxLevels);
   g_SNR_Count = 0;

   Print("Malaysian SNR EA v2.0 initialized on ", _Symbol, " ", EnumToString(Period()));
   Print("Risk: ", InpRiskPercent, "% | RR: 1:", InpRiskRewardRatio,
         " | Max Trades/Day: ", InpMaxTradesPerDay);

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                    |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   Print("Malaysian SNR EA deinitialized. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                               |
//+------------------------------------------------------------------+
void OnTick()
{
   // Check for new bar (only process on bar close to avoid repainting)
   if(!IsNewBar()) return;

   // Refresh symbol info
   symbolInfo.Refresh();
   symbolInfo.RefreshRates();

   // Reset daily trade counter
   ResetDailyCounter();

   // Check trading conditions
   if(!IsTradingAllowed()) return;

   // Get price data
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   int copied = CopyRates(_Symbol, Period(), 0, InpSNR_Lookback + 20, rates);
   if(copied < InpSNR_Lookback + 10)
   {
      Print("Insufficient data: ", copied, " bars");
      return;
   }

   // Step 1: Update SNR Levels
   UpdateSNR_Levels(rates, copied);

   // Step 2: Manage existing positions (trailing stop, break-even)
   ManageOpenPositions();

   // Step 3: Check for new trade signals
   CheckForSignals(rates, copied);
}

//+------------------------------------------------------------------+
//| Check if new bar has formed                                        |
//+------------------------------------------------------------------+
bool IsNewBar()
{
   datetime current_bar_time = iTime(_Symbol, Period(), 0);
   if(current_bar_time == g_LastBarTime) return false;
   g_LastBarTime = current_bar_time;
   return true;
}

//+------------------------------------------------------------------+
//| Check if trading is allowed                                        |
//+------------------------------------------------------------------+
bool IsTradingAllowed()
{
   // Check if terminal allows trading
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return false;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) return false;

   // Check max trades per day
   if(g_TradesToday >= InpMaxTradesPerDay)
   {
      return false;
   }

   // Check max open trades
   int open_trades = CountOpenTrades();
   if(open_trades >= InpMaxOpenTrades)
   {
      return false;
   }

   // Time filter
   if(InpUseTimeFilter)
   {
      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);

      if(dt.hour < InpStartHour || dt.hour >= InpEndHour)
         return false;

      if(InpAvoidFriday && dt.day_of_week == 5)
         return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| Count open trades for this EA                                      |
//+------------------------------------------------------------------+
int CountOpenTrades()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(posInfo.SelectByIndex(i))
      {
         if(posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber)
            count++;
      }
   }
   return count;
}

//+------------------------------------------------------------------+
//| Reset daily trade counter                                          |
//+------------------------------------------------------------------+
void ResetDailyCounter()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   datetime today = StringToTime(IntegerToString(dt.year) + "." +
                                 IntegerToString(dt.mon) + "." +
                                 IntegerToString(dt.day));

   if(today != g_LastTradeDate)
   {
      g_TradesToday = 0;
      g_LastTradeDate = today;
   }
}

//+------------------------------------------------------------------+
//| Update SNR Levels from price action                                |
//+------------------------------------------------------------------+
void UpdateSNR_Levels(MqlRates &rates[], int count)
{
   // Process last few closed bars for new SNR formations
   for(int i = 2; i < MathMin(10, count - 1); i++)
   {
      // Malaysian SNR Detection (body close/open focus)
      bool isBullish_prev = (rates[i].close > rates[i].open);
      bool isBearish_curr = (rates[i-1].close < rates[i-1].open);
      bool isBearish_prev = (rates[i].close < rates[i].open);
      bool isBullish_curr = (rates[i-1].close > rates[i-1].open);

      // A-shape Resistance: Previous bullish close + current bearish open
      if(isBullish_prev && isBearish_curr)
      {
         double snr_price = (rates[i].close + rates[i-1].open) / 2.0;
         AddSNR_Level(snr_price, -1, 0, i);
      }

      // V-shape Support: Previous bearish close + current bullish open
      if(isBearish_prev && isBullish_curr)
      {
         double snr_price = (rates[i].close + rates[i-1].open) / 2.0;
         AddSNR_Level(snr_price, 1, 0, i);
      }

      // Gap SNR Detection
      double gap = MathAbs(rates[i-1].open - rates[i].close);
      double avg_body = GetAverageBody(rates, i, 10);

      if(gap > avg_body * 0.5)
      {
         double gap_price = (rates[i-1].open + rates[i].close) / 2.0;
         int gap_type = (rates[i-1].open > rates[i].close) ? 1 : -1;
         AddSNR_Level(gap_price, gap_type, 2, i);
      }
   }

   // Check for breakout/flipped SNR
   DetectFlippedSNR(rates, count);
}

//+------------------------------------------------------------------+
//| Add SNR level to array                                             |
//+------------------------------------------------------------------+
void AddSNR_Level(double price, int type, int snr_type, int bar)
{
   // Check for existing level within tolerance
   for(int i = 0; i < g_SNR_Count; i++)
   {
      if(MathAbs(g_SNR_Levels[i].price - price) < InpSNR_TouchTolerance)
      {
         g_SNR_Levels[i].touch_count++;
         g_SNR_Levels[i].is_fresh = false;
         g_SNR_Levels[i].strength += 0.5;
         return;
      }
   }

   // Add new level
   if(g_SNR_Count >= InpSNR_MaxLevels)
      RemoveWeakestSNR();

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
      g_SNR_Count++;
   }
}

//+------------------------------------------------------------------+
//| Detect Flipped SNR                                                 |
//+------------------------------------------------------------------+
void DetectFlippedSNR(MqlRates &rates[], int count)
{
   if(count < 3) return;

   for(int j = 0; j < g_SNR_Count; j++)
   {
      double level = g_SNR_Levels[j].price;
      int level_type = g_SNR_Levels[j].type;

      // Support broken -> Resistance
      if(level_type == 1 && rates[1].close < level && rates[2].close >= level)
      {
         g_SNR_Levels[j].type = -1;
         g_SNR_Levels[j].snr_type = 1;
         g_SNR_Levels[j].is_fresh = true;
      }
      // Resistance broken -> Support
      else if(level_type == -1 && rates[1].close > level && rates[2].close <= level)
      {
         g_SNR_Levels[j].type = 1;
         g_SNR_Levels[j].snr_type = 1;
         g_SNR_Levels[j].is_fresh = true;
      }
   }
}

//+------------------------------------------------------------------+
//| Remove weakest SNR level                                           |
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

   for(int i = weakest; i < g_SNR_Count - 1; i++)
      g_SNR_Levels[i] = g_SNR_Levels[i+1];

   g_SNR_Count--;
}

//+------------------------------------------------------------------+
//| Check for trade signals                                            |
//+------------------------------------------------------------------+
void CheckForSignals(MqlRates &rates[], int count)
{
   if(count < InpSNR_Lookback) return;

   // Analyze bar index 1 (last closed bar) for signals
   int bar = 1;

   // Get trend direction
   int trend = DetermineTrend(rates, count);

   // Check each SNR level
   for(int j = 0; j < g_SNR_Count; j++)
   {
      double level = g_SNR_Levels[j].price;
      int level_type = g_SNR_Levels[j].type;

      if(InpUseFreshSNR && !g_SNR_Levels[j].is_fresh) continue;

      // === BUY SETUP ===
      if(level_type == 1)
      {
         if(!ValidateSNR_Touch(rates, bar, level, 1)) continue;

         double strength = 1.0;
         bool valid = true;

         // 1. Wick touch validation
         if(InpRequireWickTouch)
         {
            if(!IsWickTouch(rates, bar, level, 1))
            {
               valid = false;
               continue;
            }
            strength += 1.0;
         }

         // 2. Liquidity Sweep
         if(InpRequireLiqSweep)
         {
            if(HasLiquiditySweep(rates, bar, 1, count))
            {
               strength += 2.0;
               g_SNR_Levels[j].has_liq_sweep = true;
            }
            else
            {
               valid = false;
               continue;
            }
         }

         // 3. Engulfing confirmation
         if(InpUseEngulfing)
         {
            if(IsBullishEngulfing(rates, bar))
               strength += 1.5;
            else
               valid = false;
         }

         // 4. Trendline confluence
         if(InpUseTrendline && HasTrendlineConfluence(rates, bar, level, 1, count))
            strength += 1.5;

         // 5. Trend alignment
         if(trend == 1) strength += 1.0;
         else if(trend == -1 && InpRequireTrendAlign)
         {
            valid = false;
            continue;
         }

         // Execute Buy
         if(valid && strength >= InpMinSignalStrength)
         {
            double sl = level - InpSL_BufferPips * GetPipValue();
            double entry = symbolInfo.Ask();

            // Validate SL distance
            double sl_dist_pips = (entry - sl) / GetPipValue();
            if(sl_dist_pips < InpMinSL_Pips || sl_dist_pips > InpMaxSL_Pips)
               continue;

            // Calculate TP
            double tp = CalculateTP(entry, sl, 1);

            // Execute trade
            ExecuteBuyTrade(entry, sl, tp, strength);
            g_SNR_Levels[j].is_fresh = false;
            break;
         }
      }
      // === SELL SETUP ===
      else if(level_type == -1)
      {
         if(!ValidateSNR_Touch(rates, bar, level, -1)) continue;

         double strength = 1.0;
         bool valid = true;

         // 1. Wick touch validation
         if(InpRequireWickTouch)
         {
            if(!IsWickTouch(rates, bar, level, -1))
            {
               valid = false;
               continue;
            }
            strength += 1.0;
         }

         // 2. Liquidity Sweep
         if(InpRequireLiqSweep)
         {
            if(HasLiquiditySweep(rates, bar, -1, count))
            {
               strength += 2.0;
               g_SNR_Levels[j].has_liq_sweep = true;
            }
            else
            {
               valid = false;
               continue;
            }
         }

         // 3. Engulfing confirmation
         if(InpUseEngulfing)
         {
            if(IsBearishEngulfing(rates, bar))
               strength += 1.5;
            else
               valid = false;
         }

         // 4. Trendline confluence
         if(InpUseTrendline && HasTrendlineConfluence(rates, bar, level, -1, count))
            strength += 1.5;

         // 5. Trend alignment
         if(trend == -1) strength += 1.0;
         else if(trend == 1 && InpRequireTrendAlign)
         {
            valid = false;
            continue;
         }

         // Execute Sell
         if(valid && strength >= InpMinSignalStrength)
         {
            double sl = level + InpSL_BufferPips * GetPipValue();
            double entry = symbolInfo.Bid();

            double sl_dist_pips = (sl - entry) / GetPipValue();
            if(sl_dist_pips < InpMinSL_Pips || sl_dist_pips > InpMaxSL_Pips)
               continue;

            double tp = CalculateTP(entry, sl, -1);

            ExecuteSellTrade(entry, sl, tp, strength);
            g_SNR_Levels[j].is_fresh = false;
            break;
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Determine Trend Direction                                          |
//+------------------------------------------------------------------+
int DetermineTrend(MqlRates &rates[], int count)
{
   if(count < 20) return 0;

   int hh_count = 0, hl_count = 0;
   int lh_count = 0, ll_count = 0;

   double prev_high = rates[20].high;
   double prev_low = rates[20].low;

   for(int i = 19; i >= 2; i--)
   {
      if(rates[i].high > rates[i+1].high && rates[i].high > rates[i+2].high)
      {
         if(rates[i].high > prev_high) hh_count++;
         else lh_count++;
         prev_high = rates[i].high;
      }
      if(rates[i].low < rates[i+1].low && rates[i].low < rates[i+2].low)
      {
         if(rates[i].low > prev_low) hl_count++;
         else ll_count++;
         prev_low = rates[i].low;
      }
   }

   if(hh_count >= 2 && hl_count >= 2) return 1;
   if(lh_count >= 2 && ll_count >= 2) return -1;

   // HTF fallback
   if(InpUseMTF) return GetHTF_Trend();

   return 0;
}

//+------------------------------------------------------------------+
//| Get Higher Timeframe Trend                                         |
//+------------------------------------------------------------------+
int GetHTF_Trend()
{
   MqlRates htf_rates[];
   ArraySetAsSeries(htf_rates, true);
   int copied = CopyRates(_Symbol, InpHTF_Period, 0, 10, htf_rates);
   if(copied < 10) return 0;

   int bullish = 0, bearish = 0;
   for(int i = 0; i < 5; i++)
   {
      if(htf_rates[i].close > htf_rates[i].open) bullish++;
      else bearish++;
   }

   if(bullish >= 3) return 1;
   if(bearish >= 3) return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| Validate SNR Touch                                                 |
//+------------------------------------------------------------------+
bool ValidateSNR_Touch(MqlRates &rates[], int bar, double level, int direction)
{
   double tolerance = InpSNR_TouchTolerance;

   if(direction == 1)
      return (rates[bar].low <= level + tolerance && rates[bar].low >= level - tolerance * 3);
   else
      return (rates[bar].high >= level - tolerance && rates[bar].high <= level + tolerance * 3);
}

//+------------------------------------------------------------------+
//| Check Wick Touch (Malaysian rule: first touch must be wick)        |
//+------------------------------------------------------------------+
bool IsWickTouch(MqlRates &rates[], int bar, double level, int direction)
{
   double body_top = MathMax(rates[bar].open, rates[bar].close);
   double body_bot = MathMin(rates[bar].open, rates[bar].close);
   double tolerance = InpSNR_TouchTolerance;

   if(direction == 1)
      return (rates[bar].low <= level + tolerance && body_bot > level + tolerance);
   else
      return (rates[bar].high >= level - tolerance && body_top < level - tolerance);
}

//+------------------------------------------------------------------+
//| Check Liquidity Sweep                                              |
//+------------------------------------------------------------------+
bool HasLiquiditySweep(MqlRates &rates[], int bar, int direction, int count)
{
   if(bar + InpLiqSweep_Bars >= count) return false;

   if(direction == 1)
   {
      for(int i = 1; i <= InpLiqSweep_Bars; i++)
      {
         if(bar + i >= count) break;
         if(rates[bar].low < rates[bar+i].low && rates[bar].close > rates[bar+i].low)
            return true;
      }
   }
   else
   {
      for(int i = 1; i <= InpLiqSweep_Bars; i++)
      {
         if(bar + i >= count) break;
         if(rates[bar].high > rates[bar+i].high && rates[bar].close < rates[bar+i].high)
            return true;
      }
   }

   return false;
}

//+------------------------------------------------------------------+
//| Check Bullish Engulfing                                            |
//+------------------------------------------------------------------+
bool IsBullishEngulfing(MqlRates &rates[], int bar)
{
   if(bar + 1 >= ArraySize(rates)) return false;

   bool prev_bearish = (rates[bar+1].close < rates[bar+1].open);
   bool curr_bullish = (rates[bar].close > rates[bar].open);

   if(!prev_bearish || !curr_bullish) return false;

   double prev_body = MathAbs(rates[bar+1].close - rates[bar+1].open);
   double curr_body = MathAbs(rates[bar].close - rates[bar].open);

   if(curr_body < prev_body * InpEngulfMinRatio) return false;

   return (rates[bar].open <= rates[bar+1].close && rates[bar].close >= rates[bar+1].open);
}

//+------------------------------------------------------------------+
//| Check Bearish Engulfing                                            |
//+------------------------------------------------------------------+
bool IsBearishEngulfing(MqlRates &rates[], int bar)
{
   if(bar + 1 >= ArraySize(rates)) return false;

   bool prev_bullish = (rates[bar+1].close > rates[bar+1].open);
   bool curr_bearish = (rates[bar].close < rates[bar].open);

   if(!prev_bullish || !curr_bearish) return false;

   double prev_body = MathAbs(rates[bar+1].close - rates[bar+1].open);
   double curr_body = MathAbs(rates[bar].close - rates[bar].open);

   if(curr_body < prev_body * InpEngulfMinRatio) return false;

   return (rates[bar].open >= rates[bar+1].close && rates[bar].close <= rates[bar+1].open);
}

//+------------------------------------------------------------------+
//| Check Trendline Confluence                                         |
//+------------------------------------------------------------------+
bool HasTrendlineConfluence(MqlRates &rates[], int bar, double snr_level,
                            int direction, int count)
{
   int lookback = MathMin(InpTL_Lookback, count - bar - 3);
   if(lookback < 5) return false;

   double tl_points[];
   int tl_bars[];
   ArrayResize(tl_points, 0);
   ArrayResize(tl_bars, 0);

   if(direction == 1)
   {
      for(int i = bar + 2; i < bar + lookback; i++)
      {
         if(i + 2 >= count) break;
         if(rates[i].low < rates[i+1].low && rates[i].low < rates[i+2].low &&
            rates[i].low < rates[i-1].low && rates[i].low < rates[i-2].low)
         {
            int size = ArraySize(tl_points);
            ArrayResize(tl_points, size + 1);
            ArrayResize(tl_bars, size + 1);
            tl_points[size] = (rates[i].open + rates[i].close) / 2.0;
            tl_bars[size] = i;
         }
      }
   }
   else
   {
      for(int i = bar + 2; i < bar + lookback; i++)
      {
         if(i + 2 >= count) break;
         if(rates[i].high > rates[i+1].high && rates[i].high > rates[i+2].high &&
            rates[i].high > rates[i-1].high && rates[i].high > rates[i-2].high)
         {
            int size = ArraySize(tl_points);
            ArrayResize(tl_points, size + 1);
            ArrayResize(tl_bars, size + 1);
            tl_points[size] = (rates[i].open + rates[i].close) / 2.0;
            tl_bars[size] = i;
         }
      }
   }

   if(ArraySize(tl_points) < InpTL_MinTouches) return false;

   int n = ArraySize(tl_points);
   double slope = (tl_points[0] - tl_points[n-1]) / (double)(tl_bars[n-1] - tl_bars[0]);
   double tl_value = tl_points[0] + slope * (tl_bars[0] - bar);

   double tolerance = InpSNR_TouchTolerance * 3;
   return (MathAbs(tl_value - snr_level) < tolerance);
}

//+------------------------------------------------------------------+
//| Calculate Take Profit                                              |
//+------------------------------------------------------------------+
double CalculateTP(double entry, double sl, int direction)
{
   double risk = MathAbs(entry - sl);
   double tp = 0;

   if(direction == 1)
   {
      // Look for nearest resistance as TP target
      double nearest_resistance = FindNearestSNR(entry, -1);
      if(nearest_resistance > 0 && nearest_resistance > entry)
      {
         double potential_tp = nearest_resistance - InpTP_BufferPips * GetPipValue();
         double rr = (potential_tp - entry) / risk;
         if(rr >= InpRiskRewardRatio)
            tp = potential_tp;
      }

      // Default: Use RR ratio
      if(tp == 0)
         tp = entry + risk * InpRiskRewardRatio;
   }
   else
   {
      double nearest_support = FindNearestSNR(entry, 1);
      if(nearest_support > 0 && nearest_support < entry)
      {
         double potential_tp = nearest_support + InpTP_BufferPips * GetPipValue();
         double rr = (entry - potential_tp) / risk;
         if(rr >= InpRiskRewardRatio)
            tp = potential_tp;
      }

      if(tp == 0)
         tp = entry - risk * InpRiskRewardRatio;
   }

   return NormalizeDouble(tp, _Digits);
}

//+------------------------------------------------------------------+
//| Find nearest SNR of specified type                                 |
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
//| Execute Buy Trade                                                  |
//+------------------------------------------------------------------+
void ExecuteBuyTrade(double entry, double sl, double tp, double strength)
{
   double lot = CalculateLotSize(entry, sl);
   if(lot <= 0) return;

   // Normalize prices
   sl = NormalizeDouble(sl, _Digits);
   tp = NormalizeDouble(tp, _Digits);

   string comment = StringFormat("MSNR Buy|Str:%.1f", strength);

   if(trade.Buy(lot, _Symbol, entry, sl, tp, comment))
   {
      g_TradesToday++;
      Print("BUY executed: Lot=", lot, " Entry=", entry,
            " SL=", sl, " TP=", tp, " Strength=", strength);
   }
   else
   {
      Print("BUY failed: Error=", GetLastError(),
            " Lot=", lot, " Entry=", entry, " SL=", sl, " TP=", tp);
   }
}

//+------------------------------------------------------------------+
//| Execute Sell Trade                                                  |
//+------------------------------------------------------------------+
void ExecuteSellTrade(double entry, double sl, double tp, double strength)
{
   double lot = CalculateLotSize(entry, sl);
   if(lot <= 0) return;

   sl = NormalizeDouble(sl, _Digits);
   tp = NormalizeDouble(tp, _Digits);

   string comment = StringFormat("MSNR Sell|Str:%.1f", strength);

   if(trade.Sell(lot, _Symbol, entry, sl, tp, comment))
   {
      g_TradesToday++;
      Print("SELL executed: Lot=", lot, " Entry=", entry,
            " SL=", sl, " TP=", tp, " Strength=", strength);
   }
   else
   {
      Print("SELL failed: Error=", GetLastError(),
            " Lot=", lot, " Entry=", entry, " SL=", sl, " TP=", tp);
   }
}

//+------------------------------------------------------------------+
//| Calculate Lot Size based on risk management                        |
//+------------------------------------------------------------------+
double CalculateLotSize(double entry, double sl)
{
   if(!InpUseRiskManagement)
      return InpLotSize;

   double balance = accountInfo.Balance();
   double risk_amount = balance * InpRiskPercent / 100.0;
   double sl_distance = MathAbs(entry - sl);

   if(sl_distance <= 0) return InpLotSize;

   double tick_value = symbolInfo.TickValue();
   double tick_size = symbolInfo.TickSize();

   if(tick_value <= 0 || tick_size <= 0) return InpLotSize;

   double lot = risk_amount / (sl_distance / tick_size * tick_value);

   // Normalize lot size
   double min_lot = symbolInfo.LotsMin();
   double max_lot = symbolInfo.LotsMax();
   double lot_step = symbolInfo.LotsStep();

   lot = MathFloor(lot / lot_step) * lot_step;
   lot = MathMax(min_lot, MathMin(max_lot, lot));

   return NormalizeDouble(lot, 2);
}

//+------------------------------------------------------------------+
//| Manage Open Positions (Trailing Stop & Break-Even)                 |
//+------------------------------------------------------------------+
void ManageOpenPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!posInfo.SelectByIndex(i)) continue;
      if(posInfo.Symbol() != _Symbol) continue;
      if(posInfo.Magic() != InpMagicNumber) continue;

      double entry = posInfo.PriceOpen();
      double current_sl = posInfo.StopLoss();
      double current_tp = posInfo.TakeProfit();
      double pip = GetPipValue();

      if(posInfo.PositionType() == POSITION_TYPE_BUY)
      {
         double current_price = symbolInfo.Bid();
         double profit_pips = (current_price - entry) / pip;

         // Break-Even
         if(InpUseBreakEven && profit_pips >= InpBE_Trigger_Pips)
         {
            double be_level = entry + InpBE_Offset_Pips * pip;
            if(current_sl < be_level)
            {
               trade.PositionModify(posInfo.Ticket(),
                                    NormalizeDouble(be_level, _Digits),
                                    current_tp);
            }
         }

         // Trailing Stop
         if(InpUseTrailingStop && profit_pips >= InpTrailStart_Pips)
         {
            double trail_level = current_price - InpTrailStep_Pips * pip;
            if(trail_level > current_sl && trail_level > entry)
            {
               trade.PositionModify(posInfo.Ticket(),
                                    NormalizeDouble(trail_level, _Digits),
                                    current_tp);
            }
         }
      }
      else if(posInfo.PositionType() == POSITION_TYPE_SELL)
      {
         double current_price = symbolInfo.Ask();
         double profit_pips = (entry - current_price) / pip;

         // Break-Even
         if(InpUseBreakEven && profit_pips >= InpBE_Trigger_Pips)
         {
            double be_level = entry - InpBE_Offset_Pips * pip;
            if(current_sl > be_level || current_sl == 0)
            {
               trade.PositionModify(posInfo.Ticket(),
                                    NormalizeDouble(be_level, _Digits),
                                    current_tp);
            }
         }

         // Trailing Stop
         if(InpUseTrailingStop && profit_pips >= InpTrailStart_Pips)
         {
            double trail_level = current_price + InpTrailStep_Pips * pip;
            if(trail_level < current_sl || current_sl == 0)
            {
               if(trail_level < entry)
               {
                  trade.PositionModify(posInfo.Ticket(),
                                       NormalizeDouble(trail_level, _Digits),
                                       current_tp);
               }
            }
         }
      }
   }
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
double GetAverageBody(MqlRates &rates[], int start, int period)
{
   double sum = 0;
   int count = 0;
   for(int i = start; i < MathMin(start + period, ArraySize(rates)); i++)
   {
      sum += MathAbs(rates[i].close - rates[i].open);
      count++;
   }
   return (count > 0) ? sum / count : _Point;
}
//+------------------------------------------------------------------+
