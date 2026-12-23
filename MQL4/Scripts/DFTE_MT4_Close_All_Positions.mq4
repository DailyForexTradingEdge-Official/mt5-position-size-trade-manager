//+------------------------------------------------------------------+
//|                               DFTE_MT4_Close_All_Positions.mq4   |
//|        Copyright 2026, Daily Forex Trading Edge (Dr. Yue Wang)   |
//|              https://dailyforextradingedge.com/fifo-adaptive-ea/ |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, Daily Forex Trading Edge (Dr. Yue Wang)"
#property link        "https://dailyforextradingedge.com/fifo-adaptive-ea/"
#property version     "1.92"
#property strict
#property show_inputs
#property description "Instant MT4 Close-All Positions & Pending Orders Script."
#property description "Supports US NFA Rule 2-43(b) Chronological Oldest-First FIFO Closing."

input bool   InpCurrentSymbolOnly = false; // False = Close Account-Wide | True = Chart Symbol Only
input int    InpMagicFilter       = -1;    // -1 = All Orders | >= 0 = Specific Magic Number
input bool   InpDeletePendings    = true;  // Also Delete Pending Limit/Stop Orders
input bool   InpFIFOOldestFirst   = true;  // US NFA Rule 2-43(b) Oldest-Ticket-First Order
input int    InpSlippagePoints    = 30;    // Maximum Allowed Slippage (Points)

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
  {
   int total = OrdersTotal();
   if(total <= 0)
     {
      Print("[DFTE CloseAll] Zero active orders found.");
      return;
     }

   int      tickets[];
   datetime open_times[];
   int      types[];
   int      count = 0;

   for(int i = 0; i < total; i++)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(InpCurrentSymbolOnly && OrderSymbol() != Symbol())
         continue;
      if(InpMagicFilter >= 0 && OrderMagicNumber() != InpMagicFilter)
         continue;

      ArrayResize(tickets, count + 1);
      ArrayResize(open_times, count + 1);
      ArrayResize(types, count + 1);

      tickets[count]    = OrderTicket();
      open_times[count] = OrderOpenTime();
      types[count]      = OrderType();
      count++;
     }

   //--- Sort oldest-first for strict US NFA Rule 2-43(b) FIFO compliance (Oanda US / Forex.com)
   if(InpFIFOOldestFirst && count > 1)
     {
      for(int a = 0; a < count - 1; a++)
        {
         for(int b = a + 1; b < count; b++)
           {
            if(open_times[b] < open_times[a] ||
               (open_times[b] == open_times[a] && tickets[b] < tickets[a]))
              {
               datetime tmp_dt = open_times[a]; open_times[a] = open_times[b]; open_times[b] = tmp_dt;
               int      tmp_tk = tickets[a];    tickets[a]    = tickets[b];    tickets[b]    = tmp_tk;
               int      tmp_tp = types[a];      types[a]      = types[b];      types[b]      = tmp_tp;
              }
           }
        }
     }

   int closed_count = 0;
   for(int k = 0; k < count; k++)
     {
      if(!OrderSelect(tickets[k], SELECT_BY_TICKET, MODE_TRADES))
         continue;

      RefreshRates();
      string sym = OrderSymbol();
      int    cmd = OrderType();
      bool   res = false;

      if(cmd == OP_BUY)
         res = OrderClose(OrderTicket(), OrderLots(), MarketInfo(sym, MODE_BID), InpSlippagePoints, clrEmerald);
      else if(cmd == OP_SELL)
         res = OrderClose(OrderTicket(), OrderLots(), MarketInfo(sym, MODE_ASK), InpSlippagePoints, clrCrimson);
      else if(InpDeletePendings)
         res = OrderDelete(OrderTicket());

      if(res)
         closed_count++;
      else
         PrintFormat("[DFTE CloseAll] Ticket #%d error code: %d", tickets[k], GetLastError());
     }

   PrintFormat("[DFTE CloseAll] Completed: %d/%d orders processed. Engineered by https://dailyforextradingedge.com/",
               closed_count, count);
  }
//+------------------------------------------------------------------+
