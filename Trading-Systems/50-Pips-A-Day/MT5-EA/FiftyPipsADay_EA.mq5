//+------------------------------------------------------------------+
//|                                          FiftyPipsADay_EA.mq5    |
//|                     50 Pips A Day Forex Strategy Expert Advisor   |
//|                     Based on Laurentiu Damir's Strategy           |
//+------------------------------------------------------------------+
#property copyright   "50 Pips A Day Strategy"
#property version     "1.00"
#property description "Automated EA that follows the 50 Pips A Day indicator signals."
#property description "Executes trades based on 200 EMA trend, S/R retests, and candlestick confirmation."

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>
#include <Trade\AccountInfo.mqh>

//+------------------------------------------------------------------+
//| Input Parameters - Strategy                                       |
//+------------------------------------------------------------------+
input group "=== Strategy Settings ==="
input int      InpEMAPeriod          = 200;       // EMA Period
input int      InpSwingLookback      = 20;        // Swing Detection Lookback
input int      InpMinSwingPoints     = 2;         // Min Swing Points for S/R
input double   InpBodyRatioMin       = 0.60;      // Signal Candle Min Body Ratio
input double   InpSizeMultiplier     = 1.5;       // Signal Candle Size Multiplier vs Avg
input int      InpRetestMinBars      = 3;         // Min Retest Bars
input int      InpRetestMaxBars      = 30;        // Max Retest Bars
input double   InpMinRiskReward      = 2.0;       // Min Risk:Reward Ratio
input int      InpSRLookback         = 100;       // S/R Detection Lookback Bars
input double   InpSRTouchTolerance   = 0.001;     // S/R Touch Tolerance (fraction)
input int      InpEMASlopeLength     = 10;        // EMA Slope Calculation Bars

input group "=== Risk Management ==="
input double   InpRiskPercent        = 2.0;       // Risk Per Trade (% of equity)
input double   InpMaxLotSize         = 10.0;      // Maximum Lot Size
input double   InpMinLotSize         = 0.01;      // Minimum Lot Size
input double   InpFixedLotSize       = 0.0;       // Fixed Lot Size (0 = auto-calculate)
input int      InpMaxOpenTrades      = 1;         // Max Simultaneous Open Trades
input int      InpMaxTradesPerDay    = 3;         // Max Trades Per Day
input int      InpSlippagePoints     = 30;        // Max Slippage (points)

input group "=== Trade Management ==="
input bool     InpUseTrailingStop    = true;       // Enable Trailing Stop
input int      InpTrailingStopPips   = 30;         // Trailing Stop Distance (pips)
input int      InpTrailingStepPips   = 10;         // Trailing Step (pips)
input bool     InpUseBreakEven       = true;       // Enable Break Even
input int      InpBreakEvenPips      = 25;         // Break Even Activation (pips)
input int      InpBreakEvenOffset    = 5;          // Break Even Offset (pips)
input bool     InpCloseOnOpposite    = true;       // Close on Opposite Signal
input int      InpSLBufferPips       = 1;          // SL Buffer (pips above/below retest)

input group "=== Trading Hours ==="
input bool     InpUseTradingHours    = false;      // Enable Trading Hours Filter
input int      InpStartHour          = 8;          // Trading Start Hour (server time)
input int      InpEndHour            = 20;         // Trading End Hour (server time)

input group "=== Alerts & Notifications ==="
input bool     InpAlertEnabled       = true;       // Enable Alerts
input bool     InpPushNotifications  = false;      // Enable Push Notifications
input bool     InpEmailAlerts        = false;      // Enable Email Alerts

input group "=== Display ==="
input bool     InpShowDashboard      = true;       // Show Dashboard Panel
input int      InpMagicNumber        = 50501;      // EA Magic Number

//+------------------------------------------------------------------+
//| Global Variables                                                  |
//+------------------------------------------------------------------+
CTrade         trade;
CPositionInfo  posInfo;
CSymbolInfo    symInfo;
CAccountInfo   accInfo;

int            emaHandle;
double         emaBuffer[];
datetime       lastBarTime;
int            dailyTradeCount;
datetime       lastTradeDate;
double         pipValue;
int            pipDigits;

//+------------------------------------------------------------------+
//| S/R Level Structure                                               |
//+------------------------------------------------------------------+
struct SRLevel
{
   double priceStart;
   double priceEnd;
   int    barStart;
   int    barEnd;
   int    type;
   double slope;
   int    touchCount;
};

//+------------------------------------------------------------------+
//| Expert initialization function                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   // Initialize trade object
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpSlippagePoints);
   trade.SetTypeFilling(ORDER_FILLING_IOC);

   // Initialize symbol info
   if(!symInfo.Name(_Symbol))
   {
      Print("Failed to initialize symbol info for ", _Symbol);
      return(INIT_FAILED);
   }

   // Create EMA handle
   emaHandle = iMA(_Symbol, PERIOD_CURRENT, InpEMAPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(emaHandle == INVALID_HANDLE)
   {
      Print("Failed to create EMA handle");
      return(INIT_FAILED);
   }

   // Pip calculation
   pipDigits = (_Digits == 3 || _Digits == 5) ? 1 : 0;
   pipValue = (_Digits == 3 || _Digits == 5) ? _Point * 10 : _Point;

   lastBarTime = 0;
   dailyTradeCount = 0;
   lastTradeDate = 0;

   ArraySetAsSeries(emaBuffer, false);

   Print("50 Pips A Day EA initialized on ", _Symbol, " ", EnumToString(Period()));
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                   |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(emaHandle != INVALID_HANDLE)
      IndicatorRelease(emaHandle);

   ObjectsDeleteAll(0, "FPAD_EA_");
   Comment("");
   Print("50 Pips A Day EA deinitialized. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick()
{
   // Only process on new bar
   datetime currentBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(currentBarTime == lastBarTime) 
   {
      // Still manage open positions on every tick
      ManageOpenPositions();
      if(InpShowDashboard)
         UpdateDashboard();
      return;
   }
   lastBarTime = currentBarTime;

   // Reset daily trade count at new day
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   datetime today = StringToTime(IntegerToString(dt.year) + "." + IntegerToString(dt.mon) + "." + IntegerToString(dt.day));
   if(today != lastTradeDate)
   {
      dailyTradeCount = 0;
      lastTradeDate = today;
   }

   // Trading hours filter
   if(InpUseTradingHours)
   {
      if(dt.hour < InpStartHour || dt.hour >= InpEndHour)
         return;
   }

   // Check max trades limits
   if(dailyTradeCount >= InpMaxTradesPerDay)
      return;

   if(CountOpenPositions() >= InpMaxOpenTrades)
      return;

   // Get price data
   int barsNeeded = InpEMAPeriod + InpSRLookback + 50;
   double open[], high[], low[], close[];
   datetime time[];
   ArraySetAsSeries(open, false);
   ArraySetAsSeries(high, false);
   ArraySetAsSeries(low, false);
   ArraySetAsSeries(close, false);
   ArraySetAsSeries(time, false);

   int copied = CopyOpen(_Symbol, PERIOD_CURRENT, 0, barsNeeded, open);
   if(copied < barsNeeded) return;
   CopyHigh(_Symbol, PERIOD_CURRENT, 0, barsNeeded, high);
   CopyLow(_Symbol, PERIOD_CURRENT, 0, barsNeeded, low);
   CopyClose(_Symbol, PERIOD_CURRENT, 0, barsNeeded, close);
   CopyTime(_Symbol, PERIOD_CURRENT, 0, barsNeeded, time);

   // Get EMA values
   ArrayResize(emaBuffer, barsNeeded);
   if(CopyBuffer(emaHandle, 0, 0, barsNeeded, emaBuffer) <= 0)
      return;

   // Analyze the PREVIOUS completed bar (index = barsNeeded - 2)
   int idx = barsNeeded - 2;

   // Step 1: Trend determination
   int trendDir = GetTrendDirection(close, idx);
   if(trendDir == 0) return;

   // Step 2: Find S/R level
   SRLevel srLevel;
   if(!FindSRLevel(high, low, close, idx, trendDir, barsNeeded, srLevel))
      return;

   // Step 3: Check for retest
   int retestStart = -1;
   if(!IsRetesting(high, low, close, idx, srLevel, trendDir, retestStart))
      return;

   // Step 4: Check signal candle
   if(!IsValidSignalCandle(open, high, low, close, idx, trendDir))
      return;

   // Step 5: Calculate SL and TP
   double entryPrice = close[idx];
   double sl = CalculateSL(high, low, retestStart, idx, trendDir);
   double riskPips = MathAbs(entryPrice - sl);
   double tp;

   if(trendDir < 0)
      tp = entryPrice - riskPips * InpMinRiskReward;
   else
      tp = entryPrice + riskPips * InpMinRiskReward;

   // Step 6: Check R:R
   double reward = MathAbs(tp - entryPrice);
   double risk = MathAbs(sl - entryPrice);
   if(risk <= 0 || reward / risk < InpMinRiskReward)
      return;

   // Step 7: Close opposite positions if configured
   if(InpCloseOnOpposite)
      CloseOppositePositions(trendDir);

   // Step 8: Execute trade
   ExecuteTrade(trendDir, entryPrice, sl, tp, risk);
}

//+------------------------------------------------------------------+
//| Get trend direction using 200 EMA                                |
//+------------------------------------------------------------------+
int GetTrendDirection(const double &close[], int index)
{
   if(index < InpEMASlopeLength + 1 || index >= ArraySize(emaBuffer))
      return 0;

   // Check EMA slope
   double slopeSum = 0;
   for(int i = 0; i < InpEMASlopeLength; i++)
   {
      if(index - i < 1) break;
      slopeSum += (emaBuffer[index - i] - emaBuffer[index - i - 1]);
   }

   int emaSlope = 0;
   if(slopeSum > 0) emaSlope = 1;
   else if(slopeSum < 0) emaSlope = -1;

   // Price above EMA + slope up = uptrend
   if(close[index] > emaBuffer[index] && emaSlope > 0)
      return 1;
   // Price below EMA + slope down = downtrend
   if(close[index] < emaBuffer[index] && emaSlope < 0)
      return -1;

   return 0;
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
//| Candle helper functions                                           |
//+------------------------------------------------------------------+
double CandleBody(const double &open[], const double &close[], int i)
{ return MathAbs(close[i] - open[i]); }

double CandleRange(const double &high[], const double &low[], int i)
{ return high[i] - low[i]; }

bool IsBullish(const double &open[], const double &close[], int i)
{ return close[i] > open[i]; }

bool IsBearish(const double &open[], const double &close[], int i)
{ return close[i] < open[i]; }

double AvgCandleSize(const double &high[], const double &low[], int index, int count)
{
   if(index < count) return 0;
   double sum = 0;
   for(int i = 1; i <= count; i++)
      sum += CandleRange(high, low, index - i);
   return sum / count;
}

//+------------------------------------------------------------------+
//| Check if signal candle is valid                                   |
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

   if(direction > 0 && !IsBullish(open, close, index)) return false;
   if(direction < 0 && !IsBearish(open, close, index)) return false;

   // Close near high (bull) or low (bear)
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

   for(int i = 1; i <= 3 && (index - i) >= 0; i++)
   {
      if(CandleRange(high, low, index - i) >= range)
         return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| Collect swing points                                              |
//+------------------------------------------------------------------+
void CollectSwings(const double &high[], const double &low[],
                   int startIdx, int endIdx, int total,
                   int &shBars[], double &shPrices[],
                   int &slBars[], double &slPrices[])
{
   int shCount = 0, slCount = 0;
   ArrayResize(shBars, 0);
   ArrayResize(shPrices, 0);
   ArrayResize(slBars, 0);
   ArrayResize(slPrices, 0);

   int lb = MathMin(InpSwingLookback, 5);

   for(int i = startIdx; i <= endIdx; i++)
   {
      if(IsSwingHigh(high, i, lb, total))
      {
         shCount++;
         ArrayResize(shBars, shCount);
         ArrayResize(shPrices, shCount);
         shBars[shCount - 1] = i;
         shPrices[shCount - 1] = high[i];
      }
      if(IsSwingLow(low, i, lb, total))
      {
         slCount++;
         ArrayResize(slBars, slCount);
         ArrayResize(slPrices, slCount);
         slBars[slCount - 1] = i;
         slPrices[slCount - 1] = low[i];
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

   if(trendDir < 0) // Downtrend - find resistance from swing highs
   {
      int cnt = ArraySize(shBars);
      for(int i = 0; i < cnt - 1; i++)
      {
         for(int j = i + 1; j < cnt; j++)
         {
            if(shBars[j] == shBars[i]) continue;
            double slope = (shPrices[j] - shPrices[i]) / (double)(shBars[j] - shBars[i]);
            if(slope <= 0) continue; // Must slope against trend

            int touches = 0;
            for(int k = 0; k < cnt; k++)
            {
               double expected = shPrices[i] + slope * (shBars[k] - shBars[i]);
               if(MathAbs(shPrices[k] - expected) <= tolerance)
                  touches++;
            }

            if(touches >= InpMinSwingPoints)
            {
               double score = touches * 10.0;
               double projected = shPrices[i] + slope * (index - shBars[i]);
               double dist = MathAbs(close[index] - projected);
               if(dist < tolerance * 5) score += 20.0;

               if(score > bestScore)
               {
                  bestScore = score;
                  level.priceStart = shPrices[i];
                  level.priceEnd = shPrices[j];
                  level.barStart = shBars[i];
                  level.barEnd = shBars[j];
                  level.type = 1;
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
            if(slope >= 0) continue; // Must slope against trend

            int touches = 0;
            for(int k = 0; k < cnt; k++)
            {
               double expected = slPrices[i] + slope * (slBars[k] - slBars[i]);
               if(MathAbs(slPrices[k] - expected) <= tolerance)
                  touches++;
            }

            if(touches >= InpMinSwingPoints)
            {
               double score = touches * 10.0;
               double projected = slPrices[i] + slope * (index - slBars[i]);
               double dist = MathAbs(close[index] - projected);
               if(dist < tolerance * 5) score += 20.0;

               if(score > bestScore)
               {
                  bestScore = score;
                  level.priceStart = slPrices[i];
                  level.priceEnd = slPrices[j];
                  level.barStart = slBars[i];
                  level.barEnd = slBars[j];
                  level.type = -1;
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
//| Check if price is retesting the S/R level                        |
//+------------------------------------------------------------------+
bool IsRetesting(const double &high[], const double &low[], const double &close[],
                 int index, const SRLevel &level, int trendDir, int &retestStart)
{
   double tolerance = close[index] * InpSRTouchTolerance * 2;
   retestStart = -1;

   for(int lookback = InpRetestMinBars; lookback <= InpRetestMaxBars; lookback++)
   {
      int checkBar = index - lookback;
      if(checkBar < 0) break;

      double projAtCheck = level.priceStart + level.slope * (checkBar - level.barStart);

      if(trendDir < 0)
      {
         if(high[checkBar] >= projAtCheck - tolerance)
         {
            retestStart = checkBar;
            break;
         }
      }
      else
      {
         if(low[checkBar] <= projAtCheck + tolerance)
         {
            retestStart = checkBar;
            break;
         }
      }
   }

   if(retestStart < 0) return false;
   if(index - retestStart < InpRetestMinBars) return false;

   bool touched = false;
   for(int i = retestStart; i <= index; i++)
   {
      double projAtI = level.priceStart + level.slope * (i - level.barStart);
      if(trendDir < 0)
      {
         if(MathAbs(high[i] - projAtI) <= tolerance * 2) touched = true;
      }
      else
      {
         if(MathAbs(low[i] - projAtI) <= tolerance * 2) touched = true;
      }
   }

   return touched;
}

//+------------------------------------------------------------------+
//| Calculate stop loss                                               |
//+------------------------------------------------------------------+
double CalculateSL(const double &high[], const double &low[],
                   int retestStart, int index, int trendDir)
{
   double sl = 0;
   double buffer = InpSLBufferPips * pipValue;

   if(trendDir < 0) // Sell
   {
      sl = high[retestStart];
      for(int i = retestStart; i <= index; i++)
         if(high[i] > sl) sl = high[i];
      sl += buffer;
   }
   else // Buy
   {
      sl = low[retestStart];
      for(int i = retestStart; i <= index; i++)
         if(low[i] < sl) sl = low[i];
      sl -= buffer;
   }

   return NormalizeDouble(sl, _Digits);
}

//+------------------------------------------------------------------+
//| Calculate lot size based on risk percentage                      |
//+------------------------------------------------------------------+
double CalculateLotSize(double riskDistance)
{
   if(InpFixedLotSize > 0)
      return NormalizeDouble(InpFixedLotSize, 2);

   double equity = accInfo.Equity();
   double riskAmount = equity * InpRiskPercent / 100.0;

   symInfo.RefreshRates();
   double tickValue = symInfo.TickValue();
   double tickSize = symInfo.TickSize();

   if(tickValue <= 0 || tickSize <= 0 || riskDistance <= 0)
      return InpMinLotSize;

   double riskTicks = riskDistance / tickSize;
   double lotSize = riskAmount / (riskTicks * tickValue);

   // Normalize to lot step
   double lotStep = symInfo.LotsStep();
   lotSize = MathFloor(lotSize / lotStep) * lotStep;

   // Apply limits
   lotSize = MathMax(lotSize, InpMinLotSize);
   lotSize = MathMin(lotSize, InpMaxLotSize);
   lotSize = MathMin(lotSize, symInfo.LotsMax());
   lotSize = MathMax(lotSize, symInfo.LotsMin());

   return NormalizeDouble(lotSize, 2);
}

//+------------------------------------------------------------------+
//| Count open positions for this EA                                 |
//+------------------------------------------------------------------+
int CountOpenPositions()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(posInfo.SelectByIndex(i))
      {
         if(posInfo.Magic() == InpMagicNumber && posInfo.Symbol() == _Symbol)
            count++;
      }
   }
   return count;
}

//+------------------------------------------------------------------+
//| Close opposite positions                                         |
//+------------------------------------------------------------------+
void CloseOppositePositions(int trendDir)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(posInfo.SelectByIndex(i))
      {
         if(posInfo.Magic() != InpMagicNumber || posInfo.Symbol() != _Symbol)
            continue;

         bool shouldClose = false;
         if(trendDir > 0 && posInfo.PositionType() == POSITION_TYPE_SELL)
            shouldClose = true;
         if(trendDir < 0 && posInfo.PositionType() == POSITION_TYPE_BUY)
            shouldClose = true;

         if(shouldClose)
         {
            trade.PositionClose(posInfo.Ticket());
            Print("Closed opposite position #", posInfo.Ticket());
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Execute trade                                                     |
//+------------------------------------------------------------------+
void ExecuteTrade(int direction, double entryPrice, double sl, double tp, double risk)
{
   double lotSize = CalculateLotSize(risk);

   symInfo.RefreshRates();

   string comment = "FPAD_" + (direction > 0 ? "BUY" : "SELL") +
                    "_RR" + DoubleToString(MathAbs(tp - entryPrice) / risk, 1);

   bool result = false;

   if(direction > 0)
   {
      double askPrice = symInfo.Ask();
      sl = NormalizeDouble(sl, _Digits);
      tp = NormalizeDouble(tp, _Digits);

      result = trade.Buy(lotSize, _Symbol, askPrice, sl, tp, comment);

      if(result)
      {
         Print("BUY order opened: Lots=", lotSize,
               " Entry=", askPrice,
               " SL=", sl, " TP=", tp);
         dailyTradeCount++;
         SendTradeAlert("BUY", askPrice, sl, tp, lotSize);
      }
      else
      {
         Print("BUY order failed: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
      }
   }
   else
   {
      double bidPrice = symInfo.Bid();
      sl = NormalizeDouble(sl, _Digits);
      tp = NormalizeDouble(tp, _Digits);

      result = trade.Sell(lotSize, _Symbol, bidPrice, sl, tp, comment);

      if(result)
      {
         Print("SELL order opened: Lots=", lotSize,
               " Entry=", bidPrice,
               " SL=", sl, " TP=", tp);
         dailyTradeCount++;
         SendTradeAlert("SELL", bidPrice, sl, tp, lotSize);
      }
      else
      {
         Print("SELL order failed: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
      }
   }
}

//+------------------------------------------------------------------+
//| Manage open positions - trailing stop & break even               |
//+------------------------------------------------------------------+
void ManageOpenPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!posInfo.SelectByIndex(i))
         continue;

      if(posInfo.Magic() != InpMagicNumber || posInfo.Symbol() != _Symbol)
         continue;

      double currentSL = posInfo.StopLoss();
      double openPrice = posInfo.PriceOpen();
      double currentTP = posInfo.TakeProfit();

      symInfo.RefreshRates();

      if(posInfo.PositionType() == POSITION_TYPE_BUY)
      {
         double currentPrice = symInfo.Bid();
         double profitPips = (currentPrice - openPrice) / pipValue;

         // Break Even
         if(InpUseBreakEven && profitPips >= InpBreakEvenPips)
         {
            double beSL = NormalizeDouble(openPrice + InpBreakEvenOffset * pipValue, _Digits);
            if(currentSL < beSL)
            {
               trade.PositionModify(posInfo.Ticket(), beSL, currentTP);
            }
         }

         // Trailing Stop
         if(InpUseTrailingStop && profitPips >= InpTrailingStopPips)
         {
            double trailSL = NormalizeDouble(currentPrice - InpTrailingStopPips * pipValue, _Digits);
            if(trailSL > currentSL + InpTrailingStepPips * pipValue)
            {
               trade.PositionModify(posInfo.Ticket(), trailSL, currentTP);
            }
         }
      }
      else if(posInfo.PositionType() == POSITION_TYPE_SELL)
      {
         double currentPrice = symInfo.Ask();
         double profitPips = (openPrice - currentPrice) / pipValue;

         // Break Even
         if(InpUseBreakEven && profitPips >= InpBreakEvenPips)
         {
            double beSL = NormalizeDouble(openPrice - InpBreakEvenOffset * pipValue, _Digits);
            if(currentSL > beSL || currentSL == 0)
            {
               trade.PositionModify(posInfo.Ticket(), beSL, currentTP);
            }
         }

         // Trailing Stop
         if(InpUseTrailingStop && profitPips >= InpTrailingStopPips)
         {
            double trailSL = NormalizeDouble(currentPrice + InpTrailingStopPips * pipValue, _Digits);
            if(trailSL < currentSL - InpTrailingStepPips * pipValue || currentSL == 0)
            {
               trade.PositionModify(posInfo.Ticket(), trailSL, currentTP);
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Send trade alert                                                  |
//+------------------------------------------------------------------+
void SendTradeAlert(string type, double entry, double sl, double tp, double lots)
{
   if(!InpAlertEnabled) return;

   string msg = "50 Pips EA | " + _Symbol + " " + EnumToString(Period()) +
                " | " + type +
                " | Lots: " + DoubleToString(lots, 2) +
                " | Entry: " + DoubleToString(entry, _Digits) +
                " | SL: " + DoubleToString(sl, _Digits) +
                " | TP: " + DoubleToString(tp, _Digits);

   Alert(msg);

   if(InpPushNotifications)
      SendNotification(msg);

   if(InpEmailAlerts)
      SendMail("50 Pips A Day EA Trade", msg);
}

//+------------------------------------------------------------------+
//| Update dashboard                                                  |
//+------------------------------------------------------------------+
void UpdateDashboard()
{
   string prefix = "FPAD_EA_";
   ObjectsDeleteAll(0, prefix);

   int x = 20, y = 30;
   int lineH = 18;

   // Background
   string bg = prefix + "BG";
   ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, x - 5);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, y - 5);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, 280);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, 200);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, C'15,15,25');
   ObjectSetInteger(0, bg, OBJPROP_COLOR, clrDodgerBlue);
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);

   // Title
   CreateEALabel(prefix + "T", x, y, "50 Pips A Day EA v1.0", clrDodgerBlue, 10);
   y += lineH + 5;

   // Account info
   CreateEALabel(prefix + "EQ", x, y,
      "Equity: " + DoubleToString(accInfo.Equity(), 2) + " " + accInfo.Currency(), clrWhite, 9);
   y += lineH;

   // Risk
   CreateEALabel(prefix + "RISK", x, y,
      "Risk/Trade: " + DoubleToString(InpRiskPercent, 1) + "% | R:R Min: 1:" + DoubleToString(InpMinRiskReward, 1), clrSilver, 8);
   y += lineH;

   // Open positions
   int openPos = CountOpenPositions();
   CreateEALabel(prefix + "POS", x, y,
      "Open Positions: " + IntegerToString(openPos) + "/" + IntegerToString(InpMaxOpenTrades), clrWhite, 9);
   y += lineH;

   // Daily trades
   CreateEALabel(prefix + "DAILY", x, y,
      "Trades Today: " + IntegerToString(dailyTradeCount) + "/" + IntegerToString(InpMaxTradesPerDay), clrWhite, 9);
   y += lineH;

   // Trailing / BE status
   string mgmt = "";
   if(InpUseTrailingStop) mgmt += "Trail:" + IntegerToString(InpTrailingStopPips) + "p ";
   if(InpUseBreakEven) mgmt += "BE:" + IntegerToString(InpBreakEvenPips) + "p";
   CreateEALabel(prefix + "MGMT", x, y, mgmt, clrSilver, 8);
   y += lineH;

   // Symbol & TF
   CreateEALabel(prefix + "SYM", x, y,
      _Symbol + " | " + EnumToString(Period()) + " | Magic: " + IntegerToString(InpMagicNumber), clrGray, 8);
   y += lineH;

   // Status
   string status = "Scanning for signals...";
   color statusClr = clrYellow;
   if(openPos > 0)
   {
      status = "Managing " + IntegerToString(openPos) + " position(s)";
      statusClr = clrLime;
   }
   if(dailyTradeCount >= InpMaxTradesPerDay)
   {
      status = "Daily limit reached";
      statusClr = clrOrangeRed;
   }
   CreateEALabel(prefix + "STATUS", x, y, status, statusClr, 9);
}

//+------------------------------------------------------------------+
//| Create label helper for EA dashboard                              |
//+------------------------------------------------------------------+
void CreateEALabel(string name, int x, int y, string text, color clr, int sz)
{
   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, sz);
   ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
}
//+------------------------------------------------------------------+
