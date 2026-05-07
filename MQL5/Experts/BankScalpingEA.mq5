//+------------------------------------------------------------------+
//|                                              BankScalpingEA.mq5  |
//|                         Signal Executor Expert Advisor for MT5   |
//|                                                                  |
//|  This EA does NOT generate its own signals.                      |
//|  It reads Buy/Sell signals, Entry Price, SL, and TP directly     |
//|  from a custom indicator and executes trades accordingly.        |
//|  The indicator is the brain; this EA is the execution system.    |
//+------------------------------------------------------------------+
#property copyright   "BankScalpingEA"
#property link        ""
#property version     "1.00"
#property strict
#property description "Signal Executor EA - Reads and executes signals from a custom indicator."
#property description "The EA does NOT generate its own trading logic."
#property description "It follows indicator signals exactly as provided."

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\OrderInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//+------------------------------------------------------------------+
//| Enumerations                                                     |
//+------------------------------------------------------------------+
enum ENUM_SIGNAL_MODE
  {
   SIGNAL_MODE_BUFFER = 0,   // Non-zero buffer value = signal
   SIGNAL_MODE_ARROW  = 1    // Arrow value (EMPTY_VALUE = no signal)
  };

enum ENUM_LOT_MODE
  {
   LOT_MODE_FIXED   = 0,     // Fixed Lot Size
   LOT_MODE_RISK    = 1      // Risk % of Balance
  };

enum ENUM_SL_TP_MODE
  {
   SLTP_FROM_INDICATOR = 0,  // From Indicator Buffers
   SLTP_FIXED_PIPS     = 1,  // Fixed Pips
   SLTP_BOTH           = 2   // Indicator first, fallback to Fixed
  };

//+------------------------------------------------------------------+
//| Input Parameters - Indicator Settings                            |
//+------------------------------------------------------------------+
input group "=== Indicator Settings ==="
input string         InpIndicatorName       = "BankScalpingIndicator";  // Indicator Name (without .ex5)
input int            InpBuySignalBuffer     = 0;     // Buy Signal Buffer Index
input int            InpSellSignalBuffer    = 1;     // Sell Signal Buffer Index
input int            InpEntryPriceBuffer    = 2;     // Entry Price Buffer Index (-1 = use market price)
input int            InpSLBuffer            = 3;     // Stop Loss Buffer Index (-1 = disabled)
input int            InpTPBuffer            = 4;     // Take Profit Buffer Index (-1 = disabled)
input ENUM_SIGNAL_MODE InpSignalMode        = SIGNAL_MODE_ARROW; // Signal Detection Mode
input int            InpSignalBar           = 1;     // Bar Index to Read Signal (0=current, 1=last closed)
input ENUM_TIMEFRAMES InpIndicatorTimeframe = PERIOD_CURRENT; // Indicator Timeframe

//+------------------------------------------------------------------+
//| Input Parameters - Trade Settings                                |
//+------------------------------------------------------------------+
input group "=== Trade Settings ==="
input int            InpMagicNumber         = 123456;  // Magic Number
input int            InpSlippage            = 10;      // Max Slippage (points)
input string         InpTradeComment        = "BankScalpingEA"; // Trade Comment
input bool           InpCloseOnOpposite     = true;    // Close on Opposite Signal

//+------------------------------------------------------------------+
//| Input Parameters - Lot Size & Risk                               |
//+------------------------------------------------------------------+
input group "=== Lot Size & Risk Management ==="
input ENUM_LOT_MODE  InpLotMode            = LOT_MODE_FIXED; // Lot Size Mode
input double         InpFixedLot           = 0.01;    // Fixed Lot Size
input double         InpRiskPercent        = 1.0;     // Risk % of Balance (if Risk mode)
input double         InpMaxLot             = 10.0;    // Maximum Lot Size
input double         InpMinLot             = 0.01;    // Minimum Lot Size
input int            InpMaxOpenTrades      = 5;       // Max Open Trades (0 = unlimited)

//+------------------------------------------------------------------+
//| Input Parameters - SL/TP Settings                                |
//+------------------------------------------------------------------+
input group "=== Stop Loss / Take Profit ==="
input ENUM_SL_TP_MODE InpSLTPMode          = SLTP_BOTH; // SL/TP Source Mode
input int            InpFixedSLPips        = 50;      // Fixed SL (pips) - fallback or fixed mode
input int            InpFixedTPPips        = 100;     // Fixed TP (pips) - fallback or fixed mode
input int            InpMinSLPips          = 5;       // Minimum SL Distance (pips)

//+------------------------------------------------------------------+
//| Input Parameters - Trailing Stop                                 |
//+------------------------------------------------------------------+
input group "=== Trailing Stop ==="
input bool           InpUseTrailing        = false;   // Enable Trailing Stop
input int            InpTrailingStartPips  = 20;      // Trailing Start (pips in profit)
input int            InpTrailingStepPips   = 10;      // Trailing Step (pips)
input int            InpTrailingDistPips   = 15;      // Trailing Distance (pips)

//+------------------------------------------------------------------+
//| Input Parameters - Break Even                                    |
//+------------------------------------------------------------------+
input group "=== Break Even ==="
input bool           InpUseBreakEven       = false;   // Enable Break Even
input int            InpBreakEvenPips      = 20;      // Break Even Trigger (pips in profit)
input int            InpBreakEvenOffsetPips= 2;       // Break Even Offset (pips above entry)

//+------------------------------------------------------------------+
//| Input Parameters - Filters                                       |
//+------------------------------------------------------------------+
input group "=== Filters ==="
input int            InpMaxSpreadPips      = 0;       // Max Spread Filter (pips, 0 = disabled)
input bool           InpUseSessionFilter   = false;   // Enable Trading Session Filter
input int            InpSessionStartHour   = 8;       // Session Start Hour (server time)
input int            InpSessionStartMin    = 0;       // Session Start Minute
input int            InpSessionEndHour     = 17;      // Session End Hour (server time)
input int            InpSessionEndMin      = 0;       // Session End Minute

//+------------------------------------------------------------------+
//| Global Variables                                                 |
//+------------------------------------------------------------------+
CTrade         g_trade;
CPositionInfo  g_position;
CSymbolInfo    g_symbol;

int            g_indicatorHandle = INVALID_HANDLE;
datetime       g_lastBuySignalTime  = 0;
datetime       g_lastSellSignalTime = 0;
double         g_point = 0;
int            g_digits = 0;
double         g_pipValue = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(!g_symbol.Name(_Symbol))
     {
      Print("ERROR: Failed to initialize symbol info for ", _Symbol);
      return INIT_FAILED;
     }
   g_symbol.Refresh();

   g_point  = g_symbol.Point();
   g_digits = g_symbol.Digits();

   // Determine pip value based on digits
   if(g_digits == 3 || g_digits == 5)
      g_pipValue = g_point * 10;
   else
      g_pipValue = g_point;

   // Set up trade object
   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints(InpSlippage);
   g_trade.SetTypeFilling(ORDER_FILLING_FOK);
   g_trade.SetMarginMode();

   // Try alternative filling modes if FOK is not supported
   if(!IsFillingModeAllowed(ORDER_FILLING_FOK))
     {
      if(IsFillingModeAllowed(ORDER_FILLING_IOC))
         g_trade.SetTypeFilling(ORDER_FILLING_IOC);
      else
         g_trade.SetTypeFilling(ORDER_FILLING_RETURN);
     }

   // Load the custom indicator
   g_indicatorHandle = LoadIndicator();
   if(g_indicatorHandle == INVALID_HANDLE)
     {
      Print("ERROR: Failed to load indicator '", InpIndicatorName, "'. ",
            "Make sure the indicator is compiled and available in the Indicators folder.");
      return INIT_FAILED;
     }

   Print("BankScalpingEA initialized successfully.");
   Print("Indicator: ", InpIndicatorName,
         " | Magic: ", InpMagicNumber,
         " | Signal Bar: ", InpSignalBar);
   Print("Buy Buffer: ", InpBuySignalBuffer,
         " | Sell Buffer: ", InpSellSignalBuffer);
   Print("Pip Value: ", g_pipValue, " | Point: ", g_point, " | Digits: ", g_digits);

   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Expert deinitialization function                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(g_indicatorHandle != INVALID_HANDLE)
     {
      IndicatorRelease(g_indicatorHandle);
      g_indicatorHandle = INVALID_HANDLE;
     }
   Print("BankScalpingEA deinitialized. Reason: ", reason);
  }

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
  {
   // Refresh symbol data
   if(!g_symbol.RefreshRates())
      return;

   // Check spread filter
   if(!CheckSpreadFilter())
      return;

   // Check session filter
   if(!CheckSessionFilter())
      return;

   // Manage existing positions (trailing stop, break even)
   ManagePositions();

   // Check for new signals only on new bar
   static datetime lastBarTime = 0;
   datetime currentBarTime = iTime(_Symbol, InpIndicatorTimeframe, 0);
   if(currentBarTime == lastBarTime)
      return;

   // Read signals from the indicator
   double buySignal  = 0;
   double sellSignal = 0;

   if(!ReadIndicatorBuffer(InpBuySignalBuffer, InpSignalBar, buySignal))
     {
      Print("WARNING: Failed to read buy signal buffer.");
      return;
     }

   if(!ReadIndicatorBuffer(InpSellSignalBuffer, InpSignalBar, sellSignal))
     {
      Print("WARNING: Failed to read sell signal buffer.");
      return;
     }

   // Update bar time only after successful buffer reads
   lastBarTime = currentBarTime;

   bool hasBuySignal  = IsValidSignal(buySignal);
   bool hasSellSignal = IsValidSignal(sellSignal);

   // Process Buy Signal
   if(hasBuySignal && !hasSellSignal)
     {
      if(!IsDuplicateSignal(ORDER_TYPE_BUY, currentBarTime))
        {
         ProcessBuySignal(currentBarTime);
        }
     }

   // Process Sell Signal
   if(hasSellSignal && !hasBuySignal)
     {
      if(!IsDuplicateSignal(ORDER_TYPE_SELL, currentBarTime))
        {
         ProcessSellSignal(currentBarTime);
        }
     }
  }

//+------------------------------------------------------------------+
//| Load the custom indicator                                        |
//+------------------------------------------------------------------+
int LoadIndicator()
  {
   int handle = iCustom(_Symbol, InpIndicatorTimeframe, InpIndicatorName);

   if(handle == INVALID_HANDLE)
     {
      int error = GetLastError();
      Print("ERROR: iCustom failed for '", InpIndicatorName,
            "', Error: ", error, " - ", ErrorDescription(error));
     }

   return handle;
  }

//+------------------------------------------------------------------+
//| Read a value from an indicator buffer                            |
//+------------------------------------------------------------------+
bool ReadIndicatorBuffer(int bufferIndex, int shift, double &value)
  {
   if(bufferIndex < 0)
     {
      value = EMPTY_VALUE;
      return true;
     }

   double buffer[];
   ArraySetAsSeries(buffer, true);

   if(CopyBuffer(g_indicatorHandle, bufferIndex, shift, 1, buffer) != 1)
     {
      int error = GetLastError();
      Print("ERROR: CopyBuffer failed for buffer ", bufferIndex,
            ", shift ", shift, ", Error: ", error);
      return false;
     }

   value = buffer[0];
   return true;
  }

//+------------------------------------------------------------------+
//| Check if a buffer value represents a valid signal                |
//+------------------------------------------------------------------+
bool IsValidSignal(double value)
  {
   if(InpSignalMode == SIGNAL_MODE_ARROW)
     {
      // Arrow mode: signal is valid if NOT EMPTY_VALUE and NOT zero
      return (value != EMPTY_VALUE && value != 0.0 && !MathIsValidNumber(value) == false);
     }
   else
     {
      // Buffer mode: any non-zero value is a signal
      return (value != 0.0);
     }
  }

//+------------------------------------------------------------------+
//| Check if this is a duplicate signal (already traded on this bar) |
//+------------------------------------------------------------------+
bool IsDuplicateSignal(ENUM_ORDER_TYPE type, datetime barTime)
  {
   if(type == ORDER_TYPE_BUY && barTime == g_lastBuySignalTime)
      return true;
   if(type == ORDER_TYPE_SELL && barTime == g_lastSellSignalTime)
      return true;
   return false;
  }

//+------------------------------------------------------------------+
//| Process a Buy signal                                             |
//+------------------------------------------------------------------+
void ProcessBuySignal(datetime barTime)
  {
   // Close opposite positions if enabled
   if(InpCloseOnOpposite)
      ClosePositionsByType(POSITION_TYPE_SELL);

   // Check max open trades
   if(!CheckMaxTrades())
     {
      Print("INFO: Max open trades reached. Skipping buy signal.");
      return;
     }

   // Get entry price
   double entryPrice = GetEntryPrice(ORDER_TYPE_BUY);
   if(entryPrice <= 0)
     {
      Print("ERROR: Invalid entry price for buy signal.");
      return;
     }

   // Get SL and TP
   double sl = GetStopLoss(ORDER_TYPE_BUY, entryPrice);
   double tp = GetTakeProfit(ORDER_TYPE_BUY, entryPrice);

   // Validate SL distance
   if(sl > 0 && !ValidateSLDistance(ORDER_TYPE_BUY, entryPrice, sl))
     {
      Print("WARNING: SL too close to entry. Adjusting to minimum.");
      sl = NormalizeDouble(entryPrice - InpMinSLPips * g_pipValue, g_digits);
     }

   // Calculate lot size
   double lots = CalculateLotSize(entryPrice, sl);
   if(lots <= 0)
     {
      Print("ERROR: Invalid lot size calculated.");
      return;
     }

   // Execute buy trade
   if(ExecuteTrade(ORDER_TYPE_BUY, entryPrice, sl, tp, lots))
     {
      g_lastBuySignalTime = barTime;
      Print("BUY trade executed. Entry: ", entryPrice,
            " SL: ", sl, " TP: ", tp, " Lots: ", lots);
     }
  }

//+------------------------------------------------------------------+
//| Process a Sell signal                                            |
//+------------------------------------------------------------------+
void ProcessSellSignal(datetime barTime)
  {
   // Close opposite positions if enabled
   if(InpCloseOnOpposite)
      ClosePositionsByType(POSITION_TYPE_BUY);

   // Check max open trades
   if(!CheckMaxTrades())
     {
      Print("INFO: Max open trades reached. Skipping sell signal.");
      return;
     }

   // Get entry price
   double entryPrice = GetEntryPrice(ORDER_TYPE_SELL);
   if(entryPrice <= 0)
     {
      Print("ERROR: Invalid entry price for sell signal.");
      return;
     }

   // Get SL and TP
   double sl = GetStopLoss(ORDER_TYPE_SELL, entryPrice);
   double tp = GetTakeProfit(ORDER_TYPE_SELL, entryPrice);

   // Validate SL distance
   if(sl > 0 && !ValidateSLDistance(ORDER_TYPE_SELL, entryPrice, sl))
     {
      Print("WARNING: SL too close to entry. Adjusting to minimum.");
      sl = NormalizeDouble(entryPrice + InpMinSLPips * g_pipValue, g_digits);
     }

   // Calculate lot size
   double lots = CalculateLotSize(entryPrice, sl);
   if(lots <= 0)
     {
      Print("ERROR: Invalid lot size calculated.");
      return;
     }

   // Execute sell trade
   if(ExecuteTrade(ORDER_TYPE_SELL, entryPrice, sl, tp, lots))
     {
      g_lastSellSignalTime = barTime;
      Print("SELL trade executed. Entry: ", entryPrice,
            " SL: ", sl, " TP: ", tp, " Lots: ", lots);
     }
  }

//+------------------------------------------------------------------+
//| Get entry price from indicator or market                         |
//+------------------------------------------------------------------+
double GetEntryPrice(ENUM_ORDER_TYPE type)
  {
   double indicatorEntry = 0;

   // Try reading entry price from indicator buffer
   if(InpEntryPriceBuffer >= 0)
     {
      if(ReadIndicatorBuffer(InpEntryPriceBuffer, InpSignalBar, indicatorEntry))
        {
         if(indicatorEntry != EMPTY_VALUE && indicatorEntry > 0)
            return NormalizeDouble(indicatorEntry, g_digits);
        }
     }

   // Fallback to market price
   g_symbol.RefreshRates();
   if(type == ORDER_TYPE_BUY)
      return g_symbol.Ask();
   else
      return g_symbol.Bid();
  }

//+------------------------------------------------------------------+
//| Get stop loss from indicator or fixed pips                       |
//+------------------------------------------------------------------+
double GetStopLoss(ENUM_ORDER_TYPE type, double entryPrice)
  {
   double indicatorSL = 0;

   // Try reading SL from indicator buffer
   if(InpSLTPMode == SLTP_FROM_INDICATOR || InpSLTPMode == SLTP_BOTH)
     {
      if(InpSLBuffer >= 0)
        {
         if(ReadIndicatorBuffer(InpSLBuffer, InpSignalBar, indicatorSL))
           {
            if(indicatorSL != EMPTY_VALUE && indicatorSL > 0)
               return NormalizeDouble(indicatorSL, g_digits);
           }
        }
     }

   // Use fixed pips if indicator SL not available or in fixed mode
   if(InpSLTPMode == SLTP_FIXED_PIPS || InpSLTPMode == SLTP_BOTH)
     {
      if(InpFixedSLPips > 0)
        {
         if(type == ORDER_TYPE_BUY)
            return NormalizeDouble(entryPrice - InpFixedSLPips * g_pipValue, g_digits);
         else
            return NormalizeDouble(entryPrice + InpFixedSLPips * g_pipValue, g_digits);
        }
     }

   return 0; // No SL
  }

//+------------------------------------------------------------------+
//| Get take profit from indicator or fixed pips                     |
//+------------------------------------------------------------------+
double GetTakeProfit(ENUM_ORDER_TYPE type, double entryPrice)
  {
   double indicatorTP = 0;

   // Try reading TP from indicator buffer
   if(InpSLTPMode == SLTP_FROM_INDICATOR || InpSLTPMode == SLTP_BOTH)
     {
      if(InpTPBuffer >= 0)
        {
         if(ReadIndicatorBuffer(InpTPBuffer, InpSignalBar, indicatorTP))
           {
            if(indicatorTP != EMPTY_VALUE && indicatorTP > 0)
               return NormalizeDouble(indicatorTP, g_digits);
           }
        }
     }

   // Use fixed pips if indicator TP not available or in fixed mode
   if(InpSLTPMode == SLTP_FIXED_PIPS || InpSLTPMode == SLTP_BOTH)
     {
      if(InpFixedTPPips > 0)
        {
         if(type == ORDER_TYPE_BUY)
            return NormalizeDouble(entryPrice + InpFixedTPPips * g_pipValue, g_digits);
         else
            return NormalizeDouble(entryPrice - InpFixedTPPips * g_pipValue, g_digits);
        }
     }

   return 0; // No TP
  }

//+------------------------------------------------------------------+
//| Validate that SL is far enough from entry                        |
//+------------------------------------------------------------------+
bool ValidateSLDistance(ENUM_ORDER_TYPE type, double entryPrice, double sl)
  {
   double distance = MathAbs(entryPrice - sl);
   double minDistance = InpMinSLPips * g_pipValue;

   return (distance >= minDistance);
  }

//+------------------------------------------------------------------+
//| Calculate lot size based on mode                                 |
//+------------------------------------------------------------------+
double CalculateLotSize(double entryPrice, double sl)
  {
   double lots = InpFixedLot;

   if(InpLotMode == LOT_MODE_RISK && sl > 0 && InpRiskPercent > 0)
     {
      double balance    = AccountInfoDouble(ACCOUNT_BALANCE);
      double riskAmount = balance * InpRiskPercent / 100.0;
      double slDistance  = MathAbs(entryPrice - sl) / g_pipValue;

      if(slDistance > 0)
        {
         double tickValue = g_symbol.TickValue();
         double tickSize  = g_symbol.TickSize();

         if(tickValue > 0 && tickSize > 0)
           {
            double pipValuePerLot = tickValue * (g_pipValue / tickSize);
            if(pipValuePerLot > 0)
               lots = NormalizeDouble(riskAmount / (slDistance * pipValuePerLot), 2);
           }
        }
     }

   // Apply lot size limits
   double lotStep = g_symbol.LotsStep();
   double minLot  = MathMax(g_symbol.LotsMin(), InpMinLot);
   double maxLot  = MathMin(g_symbol.LotsMax(), InpMaxLot);

   lots = MathFloor(lots / lotStep) * lotStep;
   lots = MathMax(lots, minLot);
   lots = MathMin(lots, maxLot);

   return NormalizeDouble(lots, 2);
  }

//+------------------------------------------------------------------+
//| Execute a trade                                                  |
//+------------------------------------------------------------------+
bool ExecuteTrade(ENUM_ORDER_TYPE type, double entryPrice, double sl, double tp, double lots)
  {
   g_symbol.RefreshRates();

   double price;
   if(type == ORDER_TYPE_BUY)
      price = g_symbol.Ask();
   else
      price = g_symbol.Bid();

   // Check if entry price differs significantly from market price
   double priceDiff = MathAbs(price - entryPrice) / g_pipValue;

   // If the indicator entry price is close to market, use market order
   if(priceDiff <= InpSlippage * g_point / g_pipValue + 2)
     {
      bool result = false;
      if(type == ORDER_TYPE_BUY)
         result = g_trade.Buy(lots, _Symbol, price, sl, tp, InpTradeComment);
      else
         result = g_trade.Sell(lots, _Symbol, price, sl, tp, InpTradeComment);

      if(!result)
        {
         int error = GetLastError();
         Print("ERROR: Trade execution failed. Error: ", error,
               " - ", ErrorDescription(error));
         Print("  Price: ", price, " SL: ", sl, " TP: ", tp, " Lots: ", lots);
         return false;
        }

      uint retcode = g_trade.ResultRetcode();
      if(retcode != TRADE_RETCODE_DONE && retcode != TRADE_RETCODE_PLACED)
        {
         Print("ERROR: Trade retcode: ", retcode,
               " - ", g_trade.ResultRetcodeDescription());
         return false;
        }

      return true;
     }
   else
     {
      // Price is too far from market, use pending order
      ENUM_ORDER_TYPE pendingType;
      if(type == ORDER_TYPE_BUY)
        {
         if(entryPrice > price)
            pendingType = ORDER_TYPE_BUY_STOP;
         else
            pendingType = ORDER_TYPE_BUY_LIMIT;
        }
      else
        {
         if(entryPrice < price)
            pendingType = ORDER_TYPE_SELL_STOP;
         else
            pendingType = ORDER_TYPE_SELL_LIMIT;
        }

      datetime expiration = TimeCurrent() + PeriodSeconds(InpIndicatorTimeframe) * 5;

      bool result = g_trade.OrderOpen(_Symbol, pendingType, lots,
                                       0, entryPrice, sl, tp,
                                       ORDER_TIME_GTC, 0,
                                       InpTradeComment);

      if(!result)
        {
         int error = GetLastError();
         Print("ERROR: Pending order failed. Error: ", error,
               " - ", ErrorDescription(error));
         return false;
        }

      uint retcode = g_trade.ResultRetcode();
      if(retcode != TRADE_RETCODE_DONE && retcode != TRADE_RETCODE_PLACED)
        {
         Print("ERROR: Pending order retcode: ", retcode,
               " - ", g_trade.ResultRetcodeDescription());
         return false;
        }

      Print("Pending order placed. Type: ", EnumToString(pendingType),
            " Price: ", entryPrice);
      return true;
     }
  }

//+------------------------------------------------------------------+
//| Manage existing positions (trailing stop, break even)            |
//+------------------------------------------------------------------+
void ManagePositions()
  {
   if(!InpUseTrailing && !InpUseBreakEven)
      return;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!g_position.SelectByIndex(i))
         continue;

      if(g_position.Symbol() != _Symbol)
         continue;

      if(g_position.Magic() != InpMagicNumber)
         continue;

      // Apply break even first
      if(InpUseBreakEven)
         ApplyBreakEven();

      // Then apply trailing stop
      if(InpUseTrailing)
         ApplyTrailingStop();
     }
  }

//+------------------------------------------------------------------+
//| Apply trailing stop to current selected position                 |
//+------------------------------------------------------------------+
void ApplyTrailingStop()
  {
   double openPrice   = g_position.PriceOpen();
   double currentSL   = g_position.StopLoss();
   double currentTP   = g_position.TakeProfit();
   ulong  ticket      = g_position.Ticket();

   double trailingStart = InpTrailingStartPips * g_pipValue;
   double trailingStep  = InpTrailingStepPips  * g_pipValue;
   double trailingDist  = InpTrailingDistPips  * g_pipValue;

   g_symbol.RefreshRates();

   if(g_position.PositionType() == POSITION_TYPE_BUY)
     {
      double currentPrice = g_symbol.Bid();
      double profit = currentPrice - openPrice;

      if(profit >= trailingStart)
        {
         double newSL = NormalizeDouble(currentPrice - trailingDist, g_digits);

         if(newSL > currentSL + trailingStep || currentSL == 0)
           {
            if(!g_trade.PositionModify(ticket, newSL, currentTP))
              {
               Print("WARNING: Failed to modify trailing SL for ticket ", ticket);
              }
           }
        }
     }
   else if(g_position.PositionType() == POSITION_TYPE_SELL)
     {
      double currentPrice = g_symbol.Ask();
      double profit = openPrice - currentPrice;

      if(profit >= trailingStart)
        {
         double newSL = NormalizeDouble(currentPrice + trailingDist, g_digits);

         if(newSL < currentSL - trailingStep || currentSL == 0)
           {
            if(!g_trade.PositionModify(ticket, newSL, currentTP))
              {
               Print("WARNING: Failed to modify trailing SL for ticket ", ticket);
              }
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| Apply break even to current selected position                    |
//+------------------------------------------------------------------+
void ApplyBreakEven()
  {
   double openPrice   = g_position.PriceOpen();
   double currentSL   = g_position.StopLoss();
   double currentTP   = g_position.TakeProfit();
   ulong  ticket      = g_position.Ticket();

   double beTrigger   = InpBreakEvenPips * g_pipValue;
   double beOffset    = InpBreakEvenOffsetPips * g_pipValue;

   g_symbol.RefreshRates();

   if(g_position.PositionType() == POSITION_TYPE_BUY)
     {
      double currentPrice = g_symbol.Bid();
      double profit = currentPrice - openPrice;
      double beSL = NormalizeDouble(openPrice + beOffset, g_digits);

      if(profit >= beTrigger && (currentSL < beSL || currentSL == 0))
        {
         if(!g_trade.PositionModify(ticket, beSL, currentTP))
           {
            Print("WARNING: Failed to set break even for ticket ", ticket);
           }
         else
           {
            Print("Break even set for BUY ticket ", ticket, " at ", beSL);
           }
        }
     }
   else if(g_position.PositionType() == POSITION_TYPE_SELL)
     {
      double currentPrice = g_symbol.Ask();
      double profit = openPrice - currentPrice;
      double beSL = NormalizeDouble(openPrice - beOffset, g_digits);

      if(profit >= beTrigger && (currentSL > beSL || currentSL == 0))
        {
         if(!g_trade.PositionModify(ticket, beSL, currentTP))
           {
            Print("WARNING: Failed to set break even for ticket ", ticket);
           }
         else
           {
            Print("Break even set for SELL ticket ", ticket, " at ", beSL);
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| Close all positions of a specific type                           |
//+------------------------------------------------------------------+
void ClosePositionsByType(ENUM_POSITION_TYPE type)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!g_position.SelectByIndex(i))
         continue;

      if(g_position.Symbol() != _Symbol)
         continue;

      if(g_position.Magic() != InpMagicNumber)
         continue;

      if(g_position.PositionType() == type)
        {
         ulong ticket = g_position.Ticket();
         if(!g_trade.PositionClose(ticket))
           {
            Print("WARNING: Failed to close position ", ticket,
                  ". Error: ", GetLastError());
           }
         else
           {
            Print("Closed ", EnumToString(type), " position ", ticket,
                  " (opposite signal).");
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| Check max open trades limit                                      |
//+------------------------------------------------------------------+
bool CheckMaxTrades()
  {
   if(InpMaxOpenTrades <= 0)
      return true;

   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!g_position.SelectByIndex(i))
         continue;
      if(g_position.Symbol() != _Symbol)
         continue;
      if(g_position.Magic() != InpMagicNumber)
         continue;
      count++;
     }

   return (count < InpMaxOpenTrades);
  }

//+------------------------------------------------------------------+
//| Check spread filter                                              |
//+------------------------------------------------------------------+
bool CheckSpreadFilter()
  {
   if(InpMaxSpreadPips <= 0)
      return true;

   double spread = g_symbol.Spread() * g_point / g_pipValue;

   if(spread > InpMaxSpreadPips)
     {
      return false;
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Check trading session filter                                     |
//+------------------------------------------------------------------+
bool CheckSessionFilter()
  {
   if(!InpUseSessionFilter)
      return true;

   MqlDateTime dt;
   TimeCurrent(dt);

   int currentMinutes = dt.hour * 60 + dt.min;
   int startMinutes   = InpSessionStartHour * 60 + InpSessionStartMin;
   int endMinutes     = InpSessionEndHour * 60 + InpSessionEndMin;

   // Handle overnight sessions (e.g., 22:00 - 06:00)
   if(startMinutes < endMinutes)
     {
      return (currentMinutes >= startMinutes && currentMinutes < endMinutes);
     }
   else
     {
      return (currentMinutes >= startMinutes || currentMinutes < endMinutes);
     }
  }

//+------------------------------------------------------------------+
//| Check if a filling mode is allowed for the symbol                |
//+------------------------------------------------------------------+
bool IsFillingModeAllowed(ENUM_ORDER_TYPE_FILLING fillMode)
  {
   int fillingModes = (int)SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);

   switch(fillMode)
     {
      case ORDER_FILLING_FOK:
         return ((fillingModes & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK);
      case ORDER_FILLING_IOC:
         return ((fillingModes & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC);
      default:
         return true; // RETURN is always available
     }
  }

//+------------------------------------------------------------------+
//| Return error description for common MT5 errors                   |
//+------------------------------------------------------------------+
string ErrorDescription(int errorCode)
  {
   switch(errorCode)
     {
      case 0:     return "No error";
      case 4301:  return "Unknown symbol";
      case 4302:  return "Symbol not selected in MarketWatch";
      case 4303:  return "Invalid symbol parameter";
      case 10004: return "Requote";
      case 10006: return "Request rejected";
      case 10007: return "Request canceled by trader";
      case 10010: return "Only part of the request was completed";
      case 10011: return "Request processing error";
      case 10012: return "Request canceled by timeout";
      case 10013: return "Invalid request";
      case 10014: return "Invalid volume in the request";
      case 10015: return "Invalid price in the request";
      case 10016: return "Invalid stops in the request";
      case 10017: return "Trade is disabled";
      case 10018: return "Market is closed";
      case 10019: return "Not enough money to complete the request";
      case 10020: return "Prices changed";
      case 10021: return "There are no quotes to process the request";
      case 10022: return "Invalid order expiration date in the request";
      case 10023: return "Order state changed";
      case 10024: return "Too frequent requests";
      case 10025: return "No changes in request";
      case 10026: return "Autotrading disabled by server";
      case 10027: return "Autotrading disabled by client terminal";
      case 10028: return "Request locked for processing";
      case 10029: return "Order or position frozen";
      case 10030: return "Invalid order filling type";
      case 10031: return "No connection with the trade server";
      case 10032: return "Operation only allowed for live accounts";
      case 10033: return "Pending orders limit reached";
      case 10034: return "Volume of orders and positions for the symbol has reached the limit";
      case 10035: return "Incorrect or prohibited order type";
      case 10036: return "Position with the specified ID has already been closed";
      case 10038: return "Close volume exceeds the current position volume";
      case 10039: return "Close order already exists for the position";
      case 10040: return "Maximum number of open positions reached";
      case 10041: return "Pending order activation request rejected, order canceled";
      case 10042: return "Only long positions allowed";
      case 10043: return "Only short positions allowed";
      case 10044: return "Only position close operations allowed";
      case 4802:  return "Indicator cannot be created";
      case 4803:  return "Not enough memory for indicator";
      case 4806:  return "Indicator buffer not found";
      default:    return "Unknown error (" + IntegerToString(errorCode) + ")";
     }
  }
//+------------------------------------------------------------------+
