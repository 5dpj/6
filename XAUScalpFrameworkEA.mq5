#property copyright "2024"
#property link      "https://"
#property version   "1.00"
#property strict
#property description "Gold (XAUUSD) 1-Minute Scalping Framework – Dual EMA + Stochastic + ATR"
#property description "Implements risk-controlled, session-filtered, MTF-verified trading logic"
#property script_show_inputs

#include <Trade\Trade.mqh>
CTrade  trade;

//--- input parameters
input ENUM_TIMEFRAMES InpTradeTF     = PERIOD_M1;     // Trading timeframe (chart TF)
input ENUM_TIMEFRAMES InpFilterTF    = PERIOD_M15;    // Higher-TF filter (0=Off)

input int      InpEMAFast           = 50;             // Fast EMA period (trend)
input int      InpEMASlow           = 100;            // Slow EMA period (trend)
input double   InpEMASlopeMinPips   = 1.0;            // Min EMA100 slope (pips) to allow trading

input int      InpStochK            = 5;              // Stochastic %K period
input int      InpStochD            = 3;              // Stochastic %D period
input int      InpStochSlowing      = 3;              // Stochastic slowing
input int      InpStochBuyLevel     = 20;             // Buy re-entry level
input int      InpStochSellLevel    = 80;             // Sell re-entry level

input int      InpATRPeriod         = 14;             // ATR period
input double   InpATR_SL_Mult       = 2.0;            // StopLoss ATR multiple
input double   InpRR_Mult           = 1.5;            // Risk/Reward multiple (TP = SL*RR)

input double   InpRiskPercent       = 1.0;            // Risk % of balance per trade
input double   InpDailyLossPercent  = 3.0;            // Max daily loss % of balance

input string   InpSessionStart      = "12:00";       // Trading session start (server time, HH:MM)
input string   InpSessionEnd        = "16:00";       // Trading session end   (server time, HH:MM)

input bool     InpAllowBuy          = true;           // Allow Long trades
input bool     InpAllowSell         = true;           // Allow Short trades
input ulong    InpMagic             = 20240508;       // Magic number

//--- internal state
datetime       last_bar_time  = 0;
double         daily_pnl      = 0.0;
date           daily_date     = 0;

//--- helper: parse "HH:MM" to minutes from midnight
int TimeStrToMinutes(const string time_str)
{
   string parts[];
   int cnt=StringSplit(time_str,':',parts);
   if(cnt!=2) return -1;
   int h=(int)StringToInteger(parts[0]);
   int m=(int)StringToInteger(parts[1]);
   return h*60+m;
}

bool  InSession()
{
   int start_min=TimeStrToMinutes(InpSessionStart);
   int end_min  =TimeStrToMinutes(InpSessionEnd);
   datetime now=TimeCurrent();
   MqlDateTime tm; TimeToStruct(now,tm);
   int now_min=tm.hour*60+tm.min;
   if(start_min<end_min)
      return (now_min>=start_min && now_min<=end_min);
   // overnight sessions not expected
   return false;
}

void  ResetDailyPNL()
{
   daily_pnl=0.0;
   MqlDateTime tm; TimeToStruct(TimeCurrent(),tm);
   daily_date=tm.day;
}

void  UpdateDailyPNL()
{
   if(daily_date==0)
      ResetDailyPNL();
   else
   {
      MqlDateTime tm; TimeToStruct(TimeCurrent(),tm);
      if(tm.day!=daily_date)
         ResetDailyPNL();
   }
   // calculate closed deals PnL for today
   double pnl=0.0;
   int total=HistoryDealsTotal();
   for(int i=total-1;i>=0;--i)
   {
      ulong ticket=HistoryDealGetTicket(i);
      if(HistoryDealGetInteger(ticket,DEAL_MAGIC)!=InpMagic) continue;
      datetime dc=HistoryDealGetInteger(ticket,DEAL_TIME);
      MqlDateTime dct; TimeToStruct(dc,dct);
      if(dct.day!=daily_date) break; // deals are sorted chronologically descending
      pnl+=HistoryDealGetDouble(ticket,DEAL_PROFIT);
   }
   daily_pnl=pnl;
}

bool  DailyLossExceeded()
{
   double balance=AccountInfoDouble(ACCOUNT_BALANCE);
   if(balance==0.0) return false;
   return (MathAbs(daily_pnl)/balance*100.0)>=InpDailyLossPercent && daily_pnl<0;
}

//--- bar detection for trading TF
bool  IsNewBar()
{
   datetime t=iTime(_Symbol,InpTradeTF,0);
   if(t!=last_bar_time)
   {
      last_bar_time=t;
      return true;
   }
   return false;
}

//--- EMA value wrapper
inline double EMA(int period,int shift=0,ENUM_TIMEFRAMES tf=PERIOD_CURRENT)
{
   return iMA(_Symbol,tf,period,0,MODE_EMA,PRICE_CLOSE,shift);
}

//--- ATR value wrapper
inline double ATR(int period,int shift=0)
{
   return iATR(_Symbol,InpTradeTF,period,shift);
}

//--- Stochastic values (returns %K and %D)
void  GetStoch(double &K,double &D,int shift=0)
{
   K=iStochastic(_Symbol,InpTradeTF,InpStochK,InpStochD,InpStochSlowing,MODE_SMA,STO_LOWHIGH,MODE_MAIN,shift);
   D=iStochastic(_Symbol,InpTradeTF,InpStochK,InpStochD,InpStochSlowing,MODE_SMA,STO_LOWHIGH,MODE_SIGNAL,shift);
}

//--- higher TF Trend filter
bool  HTF_OK(bool wantLong)
{
   if(InpFilterTF==0) return true;
   double ema50=iMA(_Symbol,InpFilterTF,InpEMAFast,0,MODE_EMA,PRICE_CLOSE,0);
   double price=iClose(_Symbol,InpFilterTF,0);
   if(wantLong)  return price>=ema50;
   else          return price<=ema50;
}

//--- slope filter: returns true if slope magnitude >= threshold (in pips) and direction matches trend
bool  EMASlopeOK(bool wantLong)
{
   double ema_now = EMA(InpEMASlow,0);
   double ema_prev= EMA(InpEMASlow,1);
   double diff    = (ema_now - ema_prev)/_Point; // in points
   if(wantLong) return (diff>=InpEMASlopeMinPips*_Point/_Point);
   else         return (diff<=-InpEMASlopeMinPips*_Point/_Point);
}

//--- calculate lot size based on SL distance (in price)
double CalculateLot(double risk_pct,double sl_distance_points)
{
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double risk    = balance * risk_pct / 100.0;
   double tick_value = SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE);
   double tick_size  = SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(tick_size<=0.0 || tick_value<=0.0) return 0.0;
   double value_per_point = tick_value / tick_size;
   if(value_per_point<=0.0) return 0.0;
   double lots = risk / (sl_distance_points * value_per_point);
   double minlot=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double maxlot=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double lotstep=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   lots = MathMax(minlot,lots);
   lots = MathMin(maxlot,lots);
   lots = MathFloor(lots/lotstep)*lotstep;
   lots = NormalizeDouble(lots,2);
   return lots;
}

//--- check/trade
void  CheckSignals()
{
   if(!IsNewBar()) return;
   if(!InSession()) return;
   UpdateDailyPNL();
   if(DailyLossExceeded()) return;
   //--- only one position at a time
   if(PositionSelect(_Symbol)) return;

   //--- current indicators
   double emaFast=EMA(InpEMAFast);
   double emaSlow=EMA(InpEMASlow);
   double price   = Close[0];

   //--- slope filter
   bool slope_long = EMASlopeOK(true);
   bool slope_short= EMASlopeOK(false);

   //--- stochastic values current and previous
   double K_cur,D_cur,K_prev,D_prev;
   GetStoch(K_cur,D_cur,0);
   GetStoch(K_prev,D_prev,1);

   double atr=ATR(InpATRPeriod,1);
   if(atr<=0) return;
   
   //--- LONG setup
   if(InpAllowBuy && emaFast>emaSlow && slope_long && HTF_OK(true))
   {
      // pullback condition: price near ema zone
      if(price <= emaFast+atr && price>=emaSlow-atr)
      {
         bool stoch_trigger = (K_prev<InpStochBuyLevel && K_cur>InpStochBuyLevel && K_cur>D_cur);
         if(stoch_trigger)
         {
            // parameters
            double sl_price = price - InpATR_SL_Mult*atr;
            double tp_price = price + (InpATR_SL_Mult*atr*InpRR_Mult);
            double sl_points = (price - sl_price)/_Point;
            double lot       = CalculateLot(InpRiskPercent,sl_points);
            if(lot>=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN))
            {
               trade.SetExpertMagicNumber(InpMagic);
               trade.Buy(lot,NULL,price,sl_price,tp_price,"Long");
            }
         }
      }
   }

   //--- SHORT setup
   if(InpAllowSell && emaFast<emaSlow && slope_short && HTF_OK(false))
   {
      // pullback condition: price near ema zone
      if(price >= emaFast-atr && price<=emaSlow+atr)
      {
         bool stoch_trigger = (K_prev>InpStochSellLevel && K_cur<InpStochSellLevel && K_cur<D_cur);
         if(stoch_trigger)
         {
            // parameters
            double sl_price = price + InpATR_SL_Mult*atr;
            double tp_price = price - (InpATR_SL_Mult*atr*InpRR_Mult);
            double sl_points = (sl_price - price)/_Point;
            double lot       = CalculateLot(InpRiskPercent,sl_points);
            if(lot>=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN))
            {
               trade.SetExpertMagicNumber(InpMagic);
               trade.Sell(lot,NULL,price,sl_price,tp_price,"Short");
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   ResetDailyPNL();
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   CheckSignals();
}

//+------------------------------------------------------------------+