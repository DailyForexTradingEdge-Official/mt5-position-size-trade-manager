//+------------------------------------------------------------------+
//|                             DFTE_Position_Size_Trade_Manager.mq5 |
//|        Copyright 2026, Daily Forex Trading Edge (Dr. Yue Wang)   |
//|            https://dailyforextradingedge.com/prop-firm-legend-ea/|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, Daily Forex Trading Edge (Dr. Yue Wang)"
#property link        "https://dailyforextradingedge.com/"
#property version     "1.92"
#property description "Open-Source MT5 Position Size Calculator, Daily Loss Limit Circuit Breaker,"
#property description "ATR Volatility Trailing Stop & FIFO Close-All Panel by DailyForexTradingEdge.com"

#include <Trade\Trade.mqh>

//--- Input Parameters
input group "=== [1] Position Sizing & Hard Stop-Loss ==="
input double   InpRiskPercent         = 1.00;   // Risk Per Trade (% of Account Equity)
input double   InpStopLossPips        = 25.0;   // Broker Hard Stop-Loss (Standard Pips)
input double   InpTakeProfitPips      = 25.0;   // Broker Hard Take-Profit (Pips, 0 = Disabled)
input ulong    InpDeviationPoints     = 20;     // Max Slippage Deviation (Points)

input group "=== [2] Prop-Firm Intraday Daily Loss Circuit Breaker ==="
input bool     InpEnableDailyLossLock = true;   // Enable Intraday Daily Loss Equity Lock
input double   InpMaxDailyLossPercent = 3.50;   // Daily Loss Limit (% from Day Reference Balance)
input bool     InpLockAllSymbols      = true;   // Liquidate Account-Wide When Daily Lock Triggers

input group "=== [3] ATR Volatility Trailing Stop ==="
input bool     InpEnableATRTrail      = false;  // Enable ATR Volatility Trailing Stop
input int      InpATRPeriod           = 14;     // ATR Period
input double   InpATRMultiplier       = 2.00;   // ATR Stop Multiplier
input double   InpMinTrailStepPips    = 2.0;    // Minimum Modification Step (Pips, Low Server Load)

input group "=== [4] Order Hygiene & US FIFO Compliance ==="
input long     InpMagicNumber         = 0;      // Order Magic Number (0 = Clean Ticket Hygiene)
input bool     InpFIFOOldestFirst     = false;  // Close Oldest Tickets First (US NFA Rule 2-43(b))
input string   InpOrderComment        = "DFTE-RiskMgr"; // Order Comment

//--- Global Variables
CTrade         ExtTrade;
int            ExtATRHandle    = INVALID_HANDLE;
datetime       ExtLockedDay    = 0;
const string   PANEL_PREFIX    = "DFTE_PM_";

//+------------------------------------------------------------------+
//| Helper: Determine standard pip size across FX (5/3) & Gold       |
//+------------------------------------------------------------------+
double GetStandardPipSize(const string sym)
  {
   int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   double pt  = SymbolInfoDouble(sym, SYMBOL_POINT);
   if(digits == 5 || digits == 3)
      return(pt * 10.0);
   if(digits == 2)
      return(pt * 10.0); // e.g., XAUUSD 0.10 = 1 standard pip
   return(pt);
  }

//+------------------------------------------------------------------+
//| Calculate Risk-Normalized Lot Size                               |
//+------------------------------------------------------------------+
double CalculateRiskLotSize(const string sym, double risk_pct, double sl_pips, double &out_risk_cash)
  {
   double equity     = AccountInfoDouble(ACCOUNT_EQUITY);
   out_risk_cash     = equity * (risk_pct / 100.0);
   if(sl_pips <= 0.0 || out_risk_cash <= 0.0)
      return(SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN));

   double pip_size   = GetStandardPipSize(sym);
   double sl_dist    = sl_pips * pip_size;
   double tick_size  = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   double tick_val   = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);

   if(tick_size <= 0.0 || tick_val <= 0.0)
      return(SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN));

   double loss_1lot  = (sl_dist / tick_size) * tick_val;
   if(loss_1lot <= 0.0)
      return(SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN));

   double raw_lots   = out_risk_cash / loss_1lot;
   double vol_min    = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
   double vol_max    = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
   double vol_step   = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);

   if(vol_step > 0.0)
      raw_lots = MathFloor(raw_lots / vol_step) * vol_step;

   raw_lots = MathMax(vol_min, MathMin(vol_max, raw_lots));
   return(NormalizeDouble(raw_lots, 2));
  }

//+------------------------------------------------------------------+
//| Compute Start-of-Day Reference Balance & Intraday Drawdown %     |
//+------------------------------------------------------------------+
double GetIntradayDrawdownPercent(double &out_day_ref_bal, double &out_intraday_pnl)
  {
   MqlDateTime dt;
   TimeCurrent(dt);
   dt.hour = 0;
   dt.min  = 0;
   dt.sec  = 0;
   datetime day_start = StructToTime(dt);

   double closed_today = 0.0;
   if(HistorySelect(day_start, TimeCurrent()))
     {
      int total = HistoryDealsTotal();
      for(int i = 0; i < total; i++)
        {
         ulong tk = HistoryDealGetTicket(i);
         if(tk == 0)
            continue;
         ENUM_DEAL_TYPE dtype = (ENUM_DEAL_TYPE)HistoryDealGetInteger(tk, DEAL_TYPE);
         if(dtype == DEAL_TYPE_BUY || dtype == DEAL_TYPE_SELL)
           {
            closed_today += HistoryDealGetDouble(tk, DEAL_PROFIT)
                          + HistoryDealGetDouble(tk, DEAL_COMMISSION)
                          + HistoryDealGetDouble(tk, DEAL_SWAP)
                          + HistoryDealGetDouble(tk, DEAL_FEE);
           }
        }
     }

   double cur_balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double cur_equity  = AccountInfoDouble(ACCOUNT_EQUITY);

   out_day_ref_bal    = cur_balance - closed_today;
   if(out_day_ref_bal <= 0.0)
      out_day_ref_bal = cur_balance;

   out_intraday_pnl   = cur_equity - out_day_ref_bal;
   if(out_intraday_pnl >= 0.0 || out_day_ref_bal <= 0.0)
      return(0.0);

   return((MathAbs(out_intraday_pnl) / out_day_ref_bal) * 100.0);
  }

//+------------------------------------------------------------------+
//| Close Open Positions (Supports Chronological US FIFO Order)      |
//+------------------------------------------------------------------+
void LiquidatePositions(bool all_symbols)
  {
   int total = PositionsTotal();
   if(total <= 0)
      return;

   ulong  tickets[];
   long   open_times[];
   int    count = 0;

   for(int i = 0; i < total; i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0)
         continue;
      string sym = PositionGetString(POSITION_SYMBOL);
      if(!all_symbols && sym != _Symbol)
         continue;

      ArrayResize(tickets, count + 1);
      ArrayResize(open_times, count + 1);
      tickets[count]    = tk;
      open_times[count] = PositionGetInteger(POSITION_TIME_MSC);
      count++;
     }

   //--- Sort oldest-first if US NFA Rule 2-43(b) FIFO mode is enabled
   if(InpFIFOOldestFirst && count > 1)
     {
      for(int a = 0; a < count - 1; a++)
        {
         for(int b = a + 1; b < count; b++)
           {
            if(open_times[b] < open_times[a])
              {
               long  tmp_t  = open_times[a];
               open_times[a] = open_times[b];
               open_times[b] = tmp_t;

               ulong tmp_tk = tickets[a];
               tickets[a]   = tickets[b];
               tickets[b]   = tmp_tk;
              }
           }
        }
     }

   for(int k = 0; k < count; k++)
      ExtTrade.PositionClose(tickets[k], InpDeviationPoints);
  }

//+------------------------------------------------------------------+
//| Manage ATR Volatility Trailing Stop                              |
//+------------------------------------------------------------------+
void UpdateATRTrailingStops()
  {
   if(!InpEnableATRTrail || ExtATRHandle == INVALID_HANDLE)
      return;

   double atr_buf[1];
   if(CopyBuffer(ExtATRHandle, 0, 1, 1, atr_buf) != 1 || atr_buf[0] <= 0.0)
      return;

   double trail_dist = atr_buf[0] * InpATRMultiplier;
   double min_step   = InpMinTrailStepPips * GetStandardPipSize(_Symbol);
   int    digits     = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double bid        = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask        = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      ENUM_POSITION_TYPE ptype = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      double open_p = PositionGetDouble(POSITION_PRICE_OPEN);
      double cur_sl = PositionGetDouble(POSITION_SL);
      double cur_tp = PositionGetDouble(POSITION_TP);

      if(ptype == POSITION_TYPE_BUY && bid > open_p + trail_dist)
        {
         double new_sl = NormalizeDouble(bid - trail_dist, digits);
         if(cur_sl == 0.0 || new_sl >= cur_sl + min_step)
            ExtTrade.PositionModify(tk, new_sl, cur_tp);
        }
      else if(ptype == POSITION_TYPE_SELL && ask < open_p - trail_dist)
        {
         double new_sl = NormalizeDouble(ask + trail_dist, digits);
         if(cur_sl == 0.0 || new_sl <= cur_sl - min_step)
            ExtTrade.PositionModify(tk, new_sl, cur_tp);
        }
     }
  }

//+------------------------------------------------------------------+
//| Execute Risk-Sized Order with Immediate Broker-Server Hard SL    |
//+------------------------------------------------------------------+
void ExecuteRiskSizedOrder(bool is_buy)
  {
   MqlDateTime dt;
   TimeCurrent(dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   if(InpEnableDailyLossLock && ExtLockedDay == StructToTime(dt))
     {
      Alert("[DFTE Circuit Breaker] Intraday Daily Loss Lock is ACTIVE today. New entries blocked.");
      return;
     }

   double risk_cash = 0.0;
   double lots      = CalculateRiskLotSize(_Symbol, InpRiskPercent, InpStopLossPips, risk_cash);
   double pip_size  = GetStandardPipSize(_Symbol);
   int    digits    = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   double price = is_buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl    = 0.0;
   double tp    = 0.0;

   if(InpStopLossPips > 0.0)
      sl = NormalizeDouble(is_buy ? (price - InpStopLossPips * pip_size) : (price + InpStopLossPips * pip_size), digits);
   if(InpTakeProfitPips > 0.0)
      tp = NormalizeDouble(is_buy ? (price + InpTakeProfitPips * pip_size) : (price - InpTakeProfitPips * pip_size), digits);

   if(is_buy)
      ExtTrade.Buy(lots, _Symbol, price, sl, tp, InpOrderComment);
   else
      ExtTrade.Sell(lots, _Symbol, price, sl, tp, InpOrderComment);
  }

//+------------------------------------------------------------------+
//| UI Helper Functions                                              |
//+------------------------------------------------------------------+
void CreateRectLabel(const string name, int x, int y, int w, int h, color bg, color border)
  {
   ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, border);
   ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
  }

void CreateTextLabel(const string name, int x, int y, const string text, int font_size, color clr, bool bold = false)
  {
   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, font_size);
   ObjectSetString(0, name, OBJPROP_FONT, bold ? "Arial Bold" : "Consolas");
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
  }

void CreateButton(const string name, int x, int y, int w, int h, const string text, color bg, color fg)
  {
   ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetString(0, name, OBJPROP_TEXT, text);
  }

void DrawDashboard()
  {
   CreateRectLabel(PANEL_PREFIX + "BG",     16, 24, 310, 232, C'15,23,42', C'5,150,105');
   CreateRectLabel(PANEL_PREFIX + "HEADER", 16, 24, 310, 30,  C'6,78,59',  C'5,150,105');
   CreateTextLabel(PANEL_PREFIX + "TITLE",  26, 31, "DFTE POSITION & RISK MANAGER v1.92", 9, clrWhite, true);

   CreateTextLabel(PANEL_PREFIX + "L_SYM",  26, 64,  "", 9, C'226,232,240');
   CreateTextLabel(PANEL_PREFIX + "L_LOT",  26, 84,  "", 9, C'52,211,153');
   CreateTextLabel(PANEL_PREFIX + "L_SL",   26, 104, "", 9, C'226,232,240');
   CreateTextLabel(PANEL_PREFIX + "L_DD",   26, 124, "", 9, C'252,211,77');
   CreateTextLabel(PANEL_PREFIX + "L_STAT", 26, 144, "", 9, C'167,243,208');

   CreateButton(PANEL_PREFIX + "BTN_BUY",   26,  168, 140, 28, "BUY + HARD SL",      C'5,150,105',  clrWhite);
   CreateButton(PANEL_PREFIX + "BTN_SELL",  174, 168, 140, 28, "SELL + HARD SL",     C'185,28,28',  clrWhite);
   CreateButton(PANEL_PREFIX + "BTN_CLOSE", 26,  202, 288, 26, "CLOSE ALL POSITIONS", C'51,65,85',   clrWhite);

   CreateTextLabel(PANEL_PREFIX + "FOOTER", 26, 235, "DailyForexTradingEdge.com | Seagull EA Risk Core", 8, C'148,163,184');
   ChartRedraw(0);
  }

void RefreshDashboardMetrics()
  {
   double risk_cash = 0.0;
   double calc_lots = CalculateRiskLotSize(_Symbol, InpRiskPercent, InpStopLossPips, risk_cash);
   double ref_bal   = 0.0;
   double day_pnl   = 0.0;
   double dd_pct    = GetIntradayDrawdownPercent(ref_bal, day_pnl);
   double spread_pt = (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);

   MqlDateTime dt;
   TimeCurrent(dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   bool is_locked = (InpEnableDailyLossLock && ExtLockedDay == StructToTime(dt));

   ObjectSetString(0, PANEL_PREFIX + "L_SYM",  OBJPROP_TEXT,
                   StringFormat("Symbol: %s | Spread: %.0f pts", _Symbol, spread_pt));
   ObjectSetString(0, PANEL_PREFIX + "L_LOT",  OBJPROP_TEXT,
                   StringFormat("Calc Size: %.2f Lots (Risk %.2f%% = $%.2f)", calc_lots, InpRiskPercent, risk_cash));
   ObjectSetString(0, PANEL_PREFIX + "L_SL",   OBJPROP_TEXT,
                   StringFormat("Server Hard SL: %.1f pips | TP: %.1f pips", InpStopLossPips, InpTakeProfitPips));
   ObjectSetString(0, PANEL_PREFIX + "L_DD",   OBJPROP_TEXT,
                   StringFormat("Intraday PnL: $%.2f (DD: %.2f%% / %.2f%%)", day_pnl, dd_pct, InpMaxDailyLossPercent));
   ObjectSetString(0, PANEL_PREFIX + "L_STAT", OBJPROP_TEXT,
                   is_locked ? "Circuit Breaker: LOCKED UNTIL TOMORROW" : "Circuit Breaker: ARMED & MONITORING");
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Expert initialization & lifecycle                                |
//+------------------------------------------------------------------+
int OnInit()
  {
   ExtTrade.SetExpertMagicNumber((ulong)MathMax((long)0, InpMagicNumber));
   ExtTrade.SetDeviationInPoints(InpDeviationPoints);
   ExtTrade.SetTypeFillingBySymbol(_Symbol);

   if(InpEnableATRTrail)
      ExtATRHandle = iATR(_Symbol, PERIOD_CURRENT, InpATRPeriod);

   DrawDashboard();
   RefreshDashboardMetrics();
   EventSetTimer(1);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(ExtATRHandle != INVALID_HANDLE)
      IndicatorRelease(ExtATRHandle);
   ObjectsDeleteAll(0, PANEL_PREFIX);
  }

void OnTimer()
  {
   OnTick();
  }

void OnTick()
  {
   //--- Sub-second Intraday Daily Loss Circuit Breaker Check
   if(InpEnableDailyLossLock)
     {
      double ref_bal = 0.0, day_pnl = 0.0;
      double dd_pct  = GetIntradayDrawdownPercent(ref_bal, day_pnl);
      if(dd_pct >= InpMaxDailyLossPercent)
        {
         MqlDateTime dt;
         TimeCurrent(dt);
         dt.hour = 0; dt.min = 0; dt.sec = 0;
         datetime today_stamp = StructToTime(dt);
         if(ExtLockedDay != today_stamp)
           {
            ExtLockedDay = today_stamp;
            LiquidatePositions(InpLockAllSymbols);
            PrintFormat("[DFTE Circuit Breaker] Intraday DD %.2f%% reached cap %.2f%%. Positions liquidated.",
                        dd_pct, InpMaxDailyLossPercent);
           }
        }
     }

   UpdateATRTrailingStops();
   RefreshDashboardMetrics();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK)
      return;

   if(sparam == PANEL_PREFIX + "BTN_BUY")
     {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      ExecuteRiskSizedOrder(true);
      RefreshDashboardMetrics();
     }
   else if(sparam == PANEL_PREFIX + "BTN_SELL")
     {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      ExecuteRiskSizedOrder(false);
      RefreshDashboardMetrics();
     }
   else if(sparam == PANEL_PREFIX + "BTN_CLOSE")
     {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      LiquidatePositions(false);
      RefreshDashboardMetrics();
     }
  }
//+------------------------------------------------------------------+
