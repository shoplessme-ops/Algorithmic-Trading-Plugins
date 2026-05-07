# Malaysian SNR Strategy v2.0 - Logic Explanation & Settings Guide

## Strategy Overview

This trading strategy is based on the **Malaysian SNR (Support and Resistance) Method** as taught in the Price Action Traders course by Iyanu Adegboruwa. The core philosophy is that price moves from support to resistance and back, and institutional players manipulate price at these key levels.

The strategy focuses on **candlestick body** (open/close) rather than conventional wicks for identifying SNR levels, uses multi-timeframe analysis for confirmation, and requires strict validation before entering trades.

---

## Core Strategy Logic

### 1. SNR Level Identification (Malaysian Method)

Unlike conventional S&R which uses highs and lows, the Malaysian method focuses on where candlestick **bodies close and open**:

| Pattern | Shape on Line Chart | Identification |
|---------|-------------------|----------------|
| **Resistance** | "A" shape | Bullish candle's CLOSE → Next bearish candle's OPEN |
| **Support** | "V" shape | Bearish candle's CLOSE → Next bullish candle's OPEN |

The SNR price level is calculated as the **average** of the close and open at the transition point.

### 2. Types of SNR Levels

| Type | Description | How Detected |
|------|-------------|--------------|
| **Classical** | Standard bounce level | Direct V-shape or A-shape formation |
| **Breakout (Flipped)** | Support becomes resistance or vice versa | Body close breaks through existing level |
| **Gap (Open-Close)** | Significant gap between sessions | Gap between close[1] and open[0] > 50% avg body |

### 3. SNR Validation Rules (Entry Conditions)

A valid trade setup requires ALL of the following (configurable):

#### a) First Touch Must Be WICK (Not Body)
> "First touch of an SNR MUST be candle's WICK or SHADOW and not the body."

- For **Support**: The candle's low (wick) touches the level, but the body stays above
- For **Resistance**: The candle's high (wick) touches the level, but the body stays below

#### b) Liquidity Sweep
> "Grabbing or taking of previous candle's high or low at SNR touch"

- For **Buy**: Current bar's low sweeps below a previous bar's low, but closes above it
- For **Sell**: Current bar's high sweeps above a previous bar's high, but closes below it
- Lookback: Configurable (default 5 bars)

#### c) Engulfing Pattern Confirmation
> "The second candlestick completely engulfs or covers up the first candlestick"

- **Bullish Engulfing**: Previous bearish + Current bullish that covers previous body
- **Bearish Engulfing**: Previous bullish + Current bearish that covers previous body
- Minimum ratio: 1.2x (configurable)

### 4. Trendline Confluence (Marriage Concept)

> "Trendline validates or signifies an SNR level especially when they both intersect at the same point"

Rules:
- Connect at least 2 SNR points (body close/open, not wicks)
- Entry at point #3 where trendline meets SNR level
- No candlestick body should close above/below point #3
- Adds confluence strength to the signal

### 5. Multi-Timeframe (MTF) Analysis

| Setup Timeframe | Confirmation Timeframe |
|-----------------|----------------------|
| Weekly | H4 |
| Daily | H1 |
| H4 | M30/M15 |

The strategy checks the Higher Timeframe (HTF) trend to ensure alignment:
- Weekly = Main direction
- Daily = Retracement/roadblocks
- H4 = Confirmation level (Gap/Decision level)
- H1 = Price decides validity

### 6. Trend Determination

Market structure analysis using **Higher Highs/Higher Lows** (uptrend) or **Lower Highs/Lower Lows** (downtrend):
- 2+ Higher Highs AND 2+ Higher Lows = Uptrend
- 2+ Lower Highs AND 2+ Lower Lows = Downtrend
- Otherwise = Neutral/Ranging (falls back to HTF trend)

### 7. Signal Strength Scoring

Each validation adds to the signal strength score:

| Condition | Points |
|-----------|--------|
| Base (SNR touch detected) | 1.0 |
| Wick touch confirmed | +1.0 |
| Liquidity Sweep present | +2.0 |
| Engulfing pattern confirmed | +1.5 |
| Trendline confluence | +1.5 |
| Trend alignment | +1.0 |
| **Minimum required** | **3.0** |

### 8. Stop Loss Placement

- **Buy SL**: Below the SNR support level + buffer (default 5 pips)
- **Sell SL**: Above the SNR resistance level + buffer (default 5 pips)
- Min/Max SL distance enforced to prevent tiny or oversized stops

### 9. Take Profit Calculation

1. **Primary**: Next opposite SNR level minus buffer
   - Buy TP = Nearest resistance level - TP buffer
   - Sell TP = Nearest support level + TP buffer
2. **Fallback**: Risk:Reward ratio applied to SL distance
   - TP = Entry + (Entry - SL) × RR Ratio

---

## Non-Repainting Design

All signals are generated on **confirmed/closed bars only**:
- MT5: Signals plot on `i < rates_total - 1` (never on current bar)
- Pine Script: Signals use `barstate.isconfirmed`
- EA: Uses `IsNewBar()` check to process only on bar close

This ensures no signal once plotted will ever disappear or change.

---

## Settings Explanation

### SNR Detection Settings

| Setting | Default | Description |
|---------|---------|-------------|
| SNR Lookback | 50 | How many bars to look back for SNR levels |
| SNR Max Levels | 10 | Maximum concurrent SNR levels tracked |
| SNR Touch Tolerance | 0.0003 | Price distance tolerance for SNR proximity |
| Use Fresh SNR | true | Only trade fresh (untouched) levels |

### SNR Validation Settings

| Setting | Default | Description |
|---------|---------|-------------|
| Require Wick Touch | true | First touch must be wick, not body |
| Require Liquidity Sweep | true | Must have liquidity grab at level |
| Liquidity Sweep Bars | 5 | How many previous bars to check for sweep |

### Engulfing Settings

| Setting | Default | Description |
|---------|---------|-------------|
| Use Engulfing | true | Require engulfing pattern confirmation |
| Engulfing Min Ratio | 1.2 | Current body must be 1.2x previous body |

### Trendline Settings

| Setting | Default | Description |
|---------|---------|-------------|
| Use Trendline | true | Check for trendline confluence |
| TL Min Touches | 2 | Minimum swing points to form trendline |
| TL Lookback | 30 | Bars to look back for swing points |

### Multi-Timeframe Settings

| Setting | Default | Description |
|---------|---------|-------------|
| HTF Period | D1 | Higher timeframe for trend direction |
| LTF Period | H1 | Lower timeframe for confirmation |
| Use MTF | true | Enable multi-timeframe analysis |

### Risk Management (EA Only)

| Setting | Default | Description |
|---------|---------|-------------|
| Lot Size | 0.01 | Fixed lot size (when risk mode off) |
| Risk Percent | 1.0% | Percentage of balance to risk per trade |
| Use Risk Management | true | Use dynamic position sizing |
| Max Open Trades | 3 | Maximum concurrent positions |
| Max Trades/Day | 5 | Daily trade limit |
| Risk:Reward Ratio | 2.0 | Minimum RR ratio |
| SL Buffer (pips) | 5.0 | Buffer beyond SNR for stop loss |
| TP Buffer (pips) | 5.0 | Buffer before target for take profit |
| Min SL (pips) | 10.0 | Minimum allowed SL distance |
| Max SL (pips) | 100.0 | Maximum allowed SL distance |

### Trailing Stop & Break-Even (EA Only)

| Setting | Default | Description |
|---------|---------|-------------|
| Use Trailing Stop | true | Enable trailing stop |
| Trail Start (pips) | 20.0 | Profit required to start trailing |
| Trail Step (pips) | 10.0 | Distance behind price for trail |
| Use Break-Even | true | Enable break-even functionality |
| BE Trigger (pips) | 15.0 | Profit to trigger break-even |
| BE Offset (pips) | 2.0 | Offset above entry for BE level |

### Time Filter (EA Only)

| Setting | Default | Description |
|---------|---------|-------------|
| Use Time Filter | false | Enable trading hours restriction |
| Start Hour | 8 | Trading start (server time) |
| End Hour | 20 | Trading end (server time) |
| Avoid Friday | false | Skip trading on Fridays |

---

## Installation Guide

### MT5 Indicator
1. Copy `MalaysianSNR_Indicator.mq5` to `MQL5/Indicators/` folder
2. Compile in MetaEditor (F7)
3. Attach to chart from Navigator panel
4. Configure settings in the Properties dialog

### MT5 Expert Advisor
1. Copy `MalaysianSNR_EA.mq5` to `MQL5/Experts/` folder
2. Compile in MetaEditor (F7)
3. Attach to chart and enable AutoTrading
4. Configure risk settings before live trading
5. **Test on demo account first**

### TradingView Pine Script
1. Open TradingView chart
2. Click "Pine Editor" at bottom
3. Paste the entire script content
4. Click "Add to Chart"
5. Configure settings via the gear icon

---

## Recommended Timeframe Combinations

| Style | Setup TF | Entry TF | HTF Direction |
|-------|----------|----------|---------------|
| Swing | Daily | H4/H1 | Weekly |
| Intraday | H4 | H1/M30 | Daily |
| Scalp | H1/M30 | M15/M5 | H4 |

---

## Important Notes

1. **No random signals** - Every signal requires full validation chain
2. **Quality over quantity** - Better to miss trades than take invalid ones
3. **Always use demo first** - Test thoroughly before live trading
4. **Fresh levels are stronger** - Prioritize untouched SNR levels
5. **Confluence is key** - More validation = higher probability trade
6. **"NO VALIDATION, NO TRADE!"** - The golden rule from the course

---

## File Structure

```
├── MT5-Indicator/
│   └── MalaysianSNR_Indicator.mq5    # MT5 Chart Indicator
├── MT5-EA/
│   └── MalaysianSNR_EA.mq5           # MT5 Expert Advisor (Auto-Trading)
├── TradingView-PineScript/
│   └── MalaysianSNR_Indicator.pine   # TradingView Pine Script v6
└── Documentation/
    └── STRATEGY_LOGIC.md              # This file
```
