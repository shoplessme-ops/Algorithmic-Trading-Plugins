# 50 Pips A Day Forex Strategy - Automated Trading Tools

Based on **Laurentiu Damir's "50 Pips A Day Forex Strategy"** book. This package contains a complete set of automated trading tools that faithfully implement the strategy logic.

---

## Contents

| File | Description |
|------|-------------|
| `MT5-Indicator/FiftyPipsADay.mq5` | MetaTrader 5 custom indicator |
| `MT5-EA/FiftyPipsADay_EA.mq5` | MetaTrader 5 Expert Advisor (automated trading) |
| `TradingView/FiftyPipsADay.pine` | TradingView Pine Script v6 indicator |

---

## Strategy Logic Summary

### Core Components

1. **200 EMA (Exponential Moving Average)** — Determines the main trend direction on the 4H chart
2. **Support/Resistance Levels** — Diagonal trendlines (and horizontal pivotal levels) drawn from swing points
3. **Candlestick Confirmation** — Momentum candle that confirms trend resumption after S/R retest

### Step-by-Step Trading Logic

#### Step 1: Trend Identification
- Plot the **200 EMA** on the 4H chart
- **Uptrend**: Price is **above** the 200 EMA AND the EMA is **sloping upward** → Only take BUY trades
- **Downtrend**: Price is **below** the 200 EMA AND the EMA is **sloping downward** → Only take SELL trades
- If conditions are not met, no trades are taken

#### Step 2: Support/Resistance Detection
- **Diagonal S/R**: Connect 2 or more distinct swing points with a trendline
  - The trendline must slope **against** the main trend (upward-sloping line in a downtrend = resistance; downward-sloping line in an uptrend = support)
  - More swing point touches = stronger S/R level
  - Once broken, support becomes resistance and vice versa
- **Horizontal S/R**: Identify pivotal price levels where price has bounced multiple times from both sides

#### Step 3: Wait for Retest
- After the S/R level is broken, wait for price to **return and retest** it
- The retest must consist of at least **2-3 or more candles** (proportional to the significance of the S/R level)
- Price should approach or touch the broken S/R level during the retest

#### Step 4: Signal Candle Confirmation
The entry signal is a **momentum candle** that confirms the trend is resuming. It must:
- Be **larger** than the preceding 2-3 candles
- Have a **large body** relative to its total range (body ratio ≥ 60%)
- Close **at or near its high** (for bullish) or **at or near its low** (for bearish)
- Have minimal wick on the close side (≤ 20% of range)
- Match the trend direction (bullish candle for uptrend, bearish for downtrend)

**Entry**: At the **close** of the signal candle

#### Step 5: Stop Loss Placement
- **Initial SL**: Set at the extreme of the retest zone
  - For SELL: Above the highest high during the retest period
  - For BUY: Below the lowest low during the retest period
  - Plus a small buffer (configurable)

#### Step 6: Take Profit Determination
- **Method 1 (Primary)**: Draw a trendline from the first swing of the S/R to the start of the retest movement, extend it forward — where price would touch it is the TP
- **Method 2 (Alternative)**: Connect the last minor swing before the S/R break to the start of the retest
- **Fallback**: Use Risk:Reward ratio (minimum 1:2) applied to the SL distance

#### Step 7: Risk:Reward Filter
- The potential reward must be **at least 2x** the risk
- If R:R < 2:1, the trade is **rejected** regardless of how good it looks
- This is non-negotiable per the strategy rules

### Risk Management Rules
- Risk only **2-3% of equity** per trade
- Position sizing calculated from SL distance and risk percentage
- **Never** move SL further from entry
- **Never** cut profits short — let TP or trailing SL be hit
- **No revenge trading** — accept small losses and wait for next setup

---

## MT5 Indicator Settings

### Strategy Parameters
| Setting | Default | Description |
|---------|---------|-------------|
| EMA Period | 200 | Exponential Moving Average period |
| Swing Detection Lookback | 20 | Bars to look back/forward for swing detection |
| Min Swing Points | 2 | Minimum touches to form valid S/R trendline |
| Signal Candle Body Ratio | 0.60 | Minimum body-to-range ratio for signal candle |
| Signal Candle Size Multiplier | 1.5 | Signal candle must be this many times larger than avg |
| Retest Min Bars | 3 | Minimum bars for a valid retest |
| Retest Max Bars | 30 | Maximum bars to look back for retest start |
| Min Risk:Reward | 2.0 | Minimum reward-to-risk ratio |
| S/R Lookback | 100 | How many bars back to search for S/R swing points |
| S/R Touch Tolerance | 0.001 | Price tolerance for S/R touches (fraction of price) |
| EMA Slope Length | 10 | Bars used to calculate EMA slope direction |

### Display & Alerts
| Setting | Default | Description |
|---------|---------|-------------|
| Show Dashboard | true | Display info panel on chart |
| Alert Enabled | true | Enable popup alerts |
| Push Notifications | false | Enable mobile push |
| Email Alerts | false | Enable email notifications |
| Buy/Sell/SL/TP Colors | Various | Customizable signal colors |

### What It Displays
- **200 EMA line** — Blue line showing trend reference
- **Buy arrows (▲)** — Green arrows below price for buy signals
- **Sell arrows (▼)** — Red arrows above price for sell signals
- **SL markers (✕)** — Orange-red markers at stop loss levels
- **TP markers (◆)** — Gold markers at take profit levels
- **S/R trendlines** — Dashed lines showing detected support/resistance
- **Trend histogram** — Green/red background coloring for trend direction
- **Dashboard panel** — Real-time info panel showing trend, price, signal status

---

## MT5 Expert Advisor Settings

### All Indicator Settings (same as above) plus:

### Risk Management
| Setting | Default | Description |
|---------|---------|-------------|
| Risk Per Trade | 2.0% | Percentage of equity risked per trade |
| Max Lot Size | 10.0 | Maximum position size |
| Min Lot Size | 0.01 | Minimum position size |
| Fixed Lot Size | 0 (auto) | Set > 0 to override auto-calculation |
| Max Open Trades | 1 | Maximum simultaneous positions |
| Max Trades Per Day | 3 | Daily trade limit |
| Slippage | 30 | Maximum allowed slippage in points |

### Trade Management
| Setting | Default | Description |
|---------|---------|-------------|
| Trailing Stop | Enabled | Trails SL behind price in profit |
| Trailing Distance | 30 pips | Distance of trailing stop from price |
| Trailing Step | 10 pips | Minimum step to move trailing stop |
| Break Even | Enabled | Moves SL to entry + offset when in profit |
| Break Even Activation | 25 pips | Profit required to activate break even |
| Break Even Offset | 5 pips | Pips above/below entry for break even SL |
| Close on Opposite | true | Close positions when opposite signal appears |
| SL Buffer | 1 pip | Extra buffer added to stop loss |

### Trading Hours
| Setting | Default | Description |
|---------|---------|-------------|
| Use Trading Hours | false | Enable time-based filter |
| Start Hour | 8 | Trading window start (server time) |
| End Hour | 20 | Trading window end (server time) |

### EA Features
- **Automatic lot sizing** based on risk percentage and SL distance
- **Trailing stop** that follows price in profit
- **Break-even protection** that secures entry once in profit
- **Daily trade limits** to prevent overtrading
- **Magic number** to distinguish from other EAs
- **Dashboard panel** showing equity, positions, and status

---

## TradingView Pine Script v6

### Features
- Identical logic to the MT5 indicator
- **Non-repainting** — signals only on confirmed (closed) bars
- Professional dashboard table (top-right corner)
- S/R trendlines drawn on chart
- Entry, SL, and TP levels with labels and lines
- Trend background coloring
- Built-in alerts for buy and sell signals

### How to Install
1. Open TradingView and go to the Pine Script editor
2. Click "New" → "Indicator"
3. Delete the default code and paste the full Pine Script code
4. Click "Add to chart"
5. Apply to a **4H timeframe** for best results

### Alert Setup
1. After adding the indicator, click the "..." menu → "Add alert"
2. Select "50 Pips A Day Strategy" as the condition
3. Choose your notification method (popup, email, webhook, etc.)

---

## Installation Guide

### MT5 Indicator
1. Copy `FiftyPipsADay.mq5` to your MT5 `MQL5/Indicators/` folder
2. In MT5, open Navigator → Indicators → right-click → Refresh
3. Drag the indicator onto a **4H chart**
4. Configure settings as needed

### MT5 Expert Advisor
1. Copy `FiftyPipsADay_EA.mq5` to your MT5 `MQL5/Experts/` folder
2. In MT5, open Navigator → Expert Advisors → right-click → Refresh
3. Drag the EA onto a **4H chart**
4. Enable "Allow Algo Trading" in MT5 options
5. Configure risk management settings
6. The EA will automatically execute trades based on the strategy

---

## Important Notes

- **Recommended timeframe**: 4H (as specified in the strategy)
- **Works on daily timeframe** as well for fewer but higher-quality signals
- **Non-repainting**: All signals are generated on bar close only
- **Test on demo account first** before using real money
- The strategy emphasizes **quality over quantity** — expect fewer but more reliable signals
- Always ensure proper **risk management** — never risk more than 2-3% per trade
- The tools follow the PDF strategy **exactly** — no random signals are generated

---

## Disclaimer

These tools are provided for educational purposes. Trading forex involves substantial risk of loss. Past performance does not guarantee future results. Always test on a demo account before live trading. The authors are not responsible for any financial losses incurred through the use of these tools.
