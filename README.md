# # MT5 Position Size Calculator & Trade Manager — Free MQL5 / MQL4 Source Code (`.mq5`) + Web App

[![Live Web Calculator](https://img.shields.io/badge/Launch_Web_App-Forex_&_XAUUSD_Position_Size_Calculator-059669?style=for-the-badge)](https://dailyforextradingedge-official.github.io/mt5-position-size-trade-manager/)
[![Official Desk](https://img.shields.io/badge/Engineered_By-DailyForexTradingEdge.com-047857?style=for-the-badge)](https://dailyforextradingedge.com/)
[![Prop Firm Edition](https://img.shields.io/badge/Prop_Firm_Edition-Prop_Firm_Legend_EA-D97706?style=for-the-badge)](https://dailyforextradingedge.com/prop-firm-legend-ea/)
[![License: MIT](https://img.shields.io/badge/License-MIT_Open_Source-blue?style=for-the-badge)](LICENSE)

Clean, zero-ad, institutional-grade **MetaTrader 5 Position Size Calculator & On-Chart Trade Manager (`MQL5`)**, **FIFO-Compliant Close-All Script (`MQL4`)**, and **Browser-Based Forex / Gold (`XAUUSD`) & Prop-Firm Lot Size Calculator**—engineered and open-sourced by the quantitative trading desk at **[Daily Forex Trading Edge](https://dailyforextradingedge.com/)** (creators of **[Seagull EA](https://dailyforextradingedge.com/seagull-ea/)**, **[Prop Firm Legend EA](https://dailyforextradingedge.com/prop-firm-legend-ea/)**, and **[FIFO Adaptive EA](https://dailyforextradingedge.com/fifo-adaptive-ea/)**).

---

## Try the Instant Web Forex & Prop-Firm Lot Size Calculator

Need to calculate exact lot sizing, `1:20` / `1:30` retail margin requirements, or FTMO/FundedNext daily loss buffers right in your browser?

👉 **[Open the Live Forex, AUDCAD & XAUUSD Position Size Calculator (GitHub Pages) →](https://dailyforextradingedge-official.github.io/mt5-position-size-trade-manager/)**

---

## Included Open-Source Utilities

### 1. `DFTE_Position_Size_Trade_Manager.mq5` (Native 64-Bit MetaTrader 5 EA)
A lightweight, zero-DLL on-chart risk execution panel and automated trade manager for **MetaTrader 5**:
* **Exact Tick-Value Position Sizing (`mt5 position size calculator`):** Dynamically computes normalized lot volume from your `Risk %` and `Hard Stop-Loss (Pips)` using real-time broker `SYMBOL_TRADE_TICK_VALUE` and `SYMBOL_TRADE_TICK_SIZE` across G10 FX (`AUDCAD`, `EURUSD`, `GBPUSD`, `USDJPY`) and Metals (`XAUUSD`).
* **Broker-Server Hard Stop-Loss Enforcement:** One-click `[BUY MKT + HARD SL]` and `[SELL MKT + HARD SL]` chart buttons register physical Stop-Loss and Take-Profit anchors directly on the broker matching server at order entry.
* **Sub-Second Intraday Daily Loss Limit Circuit Breaker (`daily loss limit`):** Continuously monitors closed + floating intraday drawdown against your Start-of-Day balance. If equity drawdown breaches your configured cap (e.g., `3.5%` buffer ahead of a `4.0%` or `5.0%` Prop Firm rule), it automatically liquidates open positions and locks new chart entries until the next server trading day.
* **Optional ATR Volatility Trailing Stop (`trailing stop mt5` / `atr stop loss`):** Trails profitable positions dynamically behind an `N * ATR(14)` volatility cushion without spamming broker servers.
* **Chronological FIFO Liquidation Option (`US NFA Rule 2-43(b)`):** Optional oldest-ticket-first position closing sequence for US-regulated brokerage environments.

### 2. `DFTE_MT4_Close_All_Positions.mq4` (MetaTrader 4 Emergency & FIFO Script)
A fast, single-drag script to **close all open positions and delete pending orders in MetaTrader 4** (`metatrader 4 close all positions`)—supporting symbol filtering, Magic Number filtering, and strict **oldest-first chronological FIFO execution** for Oanda US / NFA-regulated accounts.

---

## Installation Guide

### MetaTrader 5 (`DFTE_Position_Size_Trade_Manager.mq5`)
1. Download [`MQL5/Experts/DFTE_Position_Size_Trade_Manager.mq5`](MQL5/Experts/DFTE_Position_Size_Trade_Manager.mq5).
2. In MT5, click `File -> Open Data Folder`, open `MQL5/Experts/`, and paste the `.mq5` file.
3. Open **MetaEditor** (`F4`) and press **Compile** (`F7` — compiles cleanly with `0 errors, 0 warnings`), or right-click **Expert Advisors** in the MT5 Navigator and click **Refresh**.
4. Enable **Algo Trading** on the top MT5 toolbar and drag `DFTE_Position_Size_Trade_Manager` onto your chart.

### MetaTrader 4 (`DFTE_MT4_Close_All_Positions.mq4`)
1. Download [`MQL4/Scripts/DFTE_MT4_Close_All_Positions.mq4`](MQL4/Scripts/DFTE_MT4_Close_All_Positions.mq4).
2. In MT4, click `File -> Open Data Folder`, open `MQL4/Scripts/`, paste the file, refresh Navigator, and drag onto any chart when instant liquidation is needed.

---

## Looking for Fully Autonomous Institutional Execution?

Manual risk panels protect discretionary trades, but human fatigue, emotional hesitation, and unexpected macro shocks still erode manual edge. Our quantitative desk led by **Dr. Yue Wang** (*UK Society of Technical Analysts [STA] Market Technician*, Issue 90, March 2021) publishes three fully autonomous **AUDCAD** systems built on a strict **Zero Counter-Trend Grid, Zero Martingale (`2^n`), Server-Side Hard Stop-Loss** mandate:

1. **[Seagull EA (`v1.92` Flagship MT5)](https://dailyforextradingedge.com/seagull-ea/):** Multi-timeframe `AUDCAD` (M1, M15 & M30 from one M1 chart) paired with our **Server-Side Python D1 Macro & Holiday Filter**. Tracked publicly on 3rd-party verified Myfxbook Rank #1 (`#11305553`, **+4,000+ net winning pips**) and Rank #4 (`#11975016`, **+1,000+ net winning pips**).
2. **[Prop Firm Legend EA (`FTMO` / `FundedNext` / 160+ MT5 Prop Platforms)](https://dailyforextradingedge.com/prop-firm-legend-ea/):** Dedicated `AUDCAD M1` evaluation & funded build featuring sub-second intraday daily-loss equity locks (`<4.0%` historical tested DD), clean `Magic = 0` ticket hygiene, and `<50` server requests/day.
3. **[FIFO Adaptive EA (`US NFA Rule 2-43(b)` & `1:20–1:50` Margin)](https://dailyforextradingedge.com/fifo-adaptive-ea/):** Chronological oldest-first FIFO queue & dynamic no-hedging engineered for US brokers (`Oanda`, `Forex.com`, `IG US / Tastyfx`, `Trading.com`) in Native 64-Bit MT5 + Dedicated Oanda US MT4.

📊 **Inspect 100 Sampled M1 Execution Charts & Full 8-Point Audit Ledger:** **[Official Seagull EA Review & Audit Hub →](https://dailyforextradingedge.com/seagull-ea-review/)**

---
*Copyright © 2026 Daily Forex Trading Edge (Dr. Yue Wang). Open-source utilities released under the MIT License. Trading foreign exchange and CFDs carries a high level of risk; no stop-loss or circuit breaker can eliminate extreme market gap slippage during liquidity vacuums.*
