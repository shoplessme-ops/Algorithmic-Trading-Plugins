# BankScalpingEA - Signal Executor Expert Advisor for MT5

A pure signal-execution Expert Advisor for MetaTrader 5. This EA does **not** generate its own trading signals. It reads Buy/Sell signals, Entry Price, Stop Loss, and Take Profit directly from a custom indicator and executes trades accordingly.

> **The indicator is the brain; the EA is only the execution system.**

---

## Installation

1. Copy `BankScalpingEA.mq5` to your MT5 `Experts` folder:
   ```
   [MT5 Data Folder]\MQL5\Experts\BankScalpingEA.mq5
   ```
2. Make sure your custom indicator (e.g. `BankScalpingIndicator.ex5`) is compiled and placed in:
   ```
   [MT5 Data Folder]\MQL5\Indicators\
   ```
3. Open MetaEditor, compile `BankScalpingEA.mq5` (press F7).
4. In MT5, drag the EA onto the chart where your indicator is running.
5. Enable **AutoTrading** in MT5.

---

## Configuration

### Indicator Settings

| Parameter | Default | Description |
|---|---|---|
| Indicator Name | `BankScalpingIndicator` | Name of your custom indicator (without `.ex5`) |
| Buy Signal Buffer | `0` | Buffer index for buy signals |
| Sell Signal Buffer | `1` | Buffer index for sell signals |
| Entry Price Buffer | `2` | Buffer index for entry price (`-1` = use market price) |
| SL Buffer | `3` | Buffer index for stop loss (`-1` = disabled) |
| TP Buffer | `4` | Buffer index for take profit (`-1` = disabled) |
| Signal Detection Mode | `Arrow` | `Arrow` (EMPTY_VALUE = no signal) or `Buffer` (0 = no signal) |
| Signal Bar | `1` | Bar to read signals from (`0` = current, `1` = last closed) |
| Indicator Timeframe | `Current` | Timeframe to read the indicator on |

### Trade Settings

| Parameter | Default | Description |
|---|---|---|
| Magic Number | `123456` | Unique ID for EA trades |
| Max Slippage | `10` | Maximum slippage in points |
| Trade Comment | `BankScalpingEA` | Comment attached to trades |
| Close on Opposite | `true` | Close open trades when opposite signal appears |

### Lot Size & Risk

| Parameter | Default | Description |
|---|---|---|
| Lot Mode | `Fixed` | `Fixed Lot Size` or `Risk % of Balance` |
| Fixed Lot | `0.01` | Lot size when using fixed mode |
| Risk % | `1.0` | Percentage of balance to risk per trade |
| Max Lot | `10.0` | Maximum lot size cap |
| Min Lot | `0.01` | Minimum lot size floor |
| Max Open Trades | `5` | Limit on concurrent positions (`0` = unlimited) |

### Stop Loss / Take Profit

| Parameter | Default | Description |
|---|---|---|
| SL/TP Mode | `Both` | `From Indicator`, `Fixed Pips`, or `Both` (indicator first, fixed fallback) |
| Fixed SL | `50` pips | Fallback SL distance |
| Fixed TP | `100` pips | Fallback TP distance |
| Min SL | `5` pips | Minimum allowed SL distance |

### Trailing Stop

| Parameter | Default | Description |
|---|---|---|
| Enable Trailing | `false` | Turn trailing stop on/off |
| Trailing Start | `20` pips | Profit threshold to activate trailing |
| Trailing Step | `10` pips | Minimum step between SL adjustments |
| Trailing Distance | `15` pips | Distance behind current price |

### Break Even

| Parameter | Default | Description |
|---|---|---|
| Enable Break Even | `false` | Turn break-even on/off |
| Break Even Trigger | `20` pips | Profit threshold to move SL to entry |
| Break Even Offset | `2` pips | Extra pips above entry for the new SL |

### Filters

| Parameter | Default | Description |
|---|---|---|
| Max Spread | `0` pips | Skip signals if spread exceeds this (`0` = disabled) |
| Session Filter | `false` | Restrict trading to specific hours |
| Session Start | `08:00` | Server-time start of trading window |
| Session End | `17:00` | Server-time end of trading window |

---

## How It Works

1. **Signal Detection**: On each new bar, the EA reads the buy and sell signal buffers from your custom indicator.
2. **Duplicate Prevention**: Each signal is only traded once per bar (tracked by bar open time).
3. **Entry Price**: Reads from the indicator's entry price buffer; falls back to current market price if unavailable.
4. **SL/TP**: Reads from indicator buffers first (in `Both` mode), then falls back to fixed pip values.
5. **Order Type**: If the indicator's entry price is close to current market price, a market order is placed. Otherwise, a pending order (limit/stop) is used.
6. **Trade Management**: After entry, trailing stop and break-even are applied on every tick.
7. **Opposite Signal**: Optionally closes all positions in the opposite direction when a new signal appears.

---

## Connecting Your Indicator

To connect the EA to your indicator, you need to know the **buffer indices** your indicator uses. Open your indicator's source code (`.mq5`) and look for `SetIndexBuffer()` calls:

```mql5
// Example indicator buffer setup:
SetIndexBuffer(0, BuySignalBuffer);    // Buffer 0 = Buy signals
SetIndexBuffer(1, SellSignalBuffer);   // Buffer 1 = Sell signals
SetIndexBuffer(2, EntryPriceBuffer);   // Buffer 2 = Entry price
SetIndexBuffer(3, StopLossBuffer);     // Buffer 3 = Stop loss
SetIndexBuffer(4, TakeProfitBuffer);   // Buffer 4 = Take profit
```

Then set the EA's buffer index inputs to match.

If your indicator only provides buy/sell arrows (no SL/TP buffers), set `SL Buffer` and `TP Buffer` to `-1` and use `Fixed Pips` mode for SL/TP.

---

## Notes

- Always test on a **demo account** first.
- Make sure AutoTrading is enabled in MT5.
- The EA only manages trades it created (identified by Magic Number).
- Logs are written to MT5's Experts tab for debugging.
