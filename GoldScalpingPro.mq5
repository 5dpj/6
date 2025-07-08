//+------------------------------------------------------------------+
//|                                             GoldScalpingPro.mq5 |
//|                                  روبوت تداول الذهب الاحترافي  |
//|                                            النسخة المتقدمة     |
//+------------------------------------------------------------------+
#property copyright "Gold Scalping Pro Expert"
#property link      ""
#property version   "2.00"
#property description "استراتيجية تداول الذهب الاحترافية المتقدمة على إطار الدقيقة الواحدة"
#property description "تشمل فلاتر ذكية وإدارة متقدمة للمخاطر وتتبع الأداء"

#include "GoldScalpingAdvanced.mqh"

//--- المدخلات الأساسية
input group "====== إعدادات المتوسطات المتحركة ======="
input int               EMA_Fast_Period = 50;          // فترة المتوسط المتحرك السريع
input int               EMA_Slow_Period = 100;         // فترة المتوسط المتحرك البطيء

input group "====== إعدادات مؤشر Stochastic ======="
input int               Stoch_K_Period = 5;            // فترة %K
input int               Stoch_D_Period = 3;            // فترة %D
input int               Stoch_Slowing = 3;             // فترة التمهيد
input double            Stoch_OverBought = 80.0;       // مستوى التشبع الشرائي
input double            Stoch_OverSold = 20.0;         // مستوى التشبع البيعي

input group "====== إعدادات إدارة المخاطر ======="
input int               ATR_Period = 14;               // فترة مؤشر ATR
input double            ATR_StopLoss_Multiplier = 2.0; // مضاعف ATR لوقف الخسارة
input double            Risk_Reward_Ratio = 1.5;       // نسبة المخاطرة إلى العائد
input double            Risk_Percent = 1.0;            // نسبة المخاطرة من رأس المال %

input group "====== الفلاتر المتقدمة ======="
input bool              Use_Advanced_Filters = true;   // استخدام الفلاتر المتقدمة
input double            Max_Spread = 3.0;               // الحد الأقصى للسبريد بالنقاط
input double            Max_Volatility = 0.002;        // الحد الأقصى للتقلبات
input bool              Use_MTF_Analysis = true;       // استخدام تحليل الأطر المتعددة
input ENUM_TIMEFRAMES   MTF_Higher_TF = PERIOD_H1;     // الإطار الزمني الأعلى
input ENUM_TIMEFRAMES   MTF_Lower_TF = PERIOD_M15;     // الإطار الزمني الأوسط

input group "====== إدارة المخاطر المتقدمة ======="
input double            Portfolio_Heat_Limit = 0.05;   // حد حرارة المحفظة (5%)
input int               Max_Consecutive_Losses = 3;    // الحد الأقصى للخسائر المتتالية
input int               Daily_Loss_Break_Hours = 4;    // ساعات الراحة بعد الخسائر

input group "====== إعدادات التداول ======="
input bool              Trade_London_Session = true;   // التداول في جلسة لندن
input bool              Trade_NewYork_Session = true;  // التداول في جلسة نيويورك
input int               Max_Daily_Trades = 15;         // الحد الأقصى للصفقات اليومية
input double            Daily_Loss_Limit = 3.0;        // حد الخسارة اليومية %

input group "====== إعدادات متقدمة ======="
input int               Magic_Number = 54321;          // رقم السحر
input string            Trade_Comment = "GoldScalpingPro"; // تعليق الصفقة
input bool              Use_Trailing_Stop = true;      // استخدام وقف الخسارة المتحرك
input double            Trailing_Step = 5.0;           // خطوة الوقف المتحرك بالنقاط
input bool              Show_Performance_Report = true; // عرض تقرير الأداء
input bool              Enable_Diagnostics = true;     // تفعيل التشخيص

//--- متغيرات عامة
int ema_fast_handle, ema_slow_handle, stoch_handle, atr_handle;
double ema_fast[], ema_slow[], stoch_main[], stoch_signal[], atr[];

bool trend_bullish = false, trend_bearish = false;
bool pullback_detected = false;
bool stoch_signal_buy = false, stoch_signal_sell = false;

datetime last_bar_time = 0;
int daily_trades = 0;
double daily_pnl = 0.0;
datetime last_reset_date = 0;

//--- الكائنات المتقدمة
CMarketFilter* market_filter;
CAdvancedRiskManager* risk_manager;
CMultiTimeframeAnalysis* mtf_analysis;
CPerformanceTracker* performance_tracker;
CDiagnostics* diagnostics;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    //--- إنشاء المؤشرات
    ema_fast_handle = iMA(_Symbol, PERIOD_CURRENT, EMA_Fast_Period, 0, MODE_EMA, PRICE_CLOSE);
    ema_slow_handle = iMA(_Symbol, PERIOD_CURRENT, EMA_Slow_Period, 0, MODE_EMA, PRICE_CLOSE);
    stoch_handle = iStochastic(_Symbol, PERIOD_CURRENT, Stoch_K_Period, Stoch_D_Period, Stoch_Slowing, MODE_SMA, STO_LOWHIGH);
    atr_handle = iATR(_Symbol, PERIOD_CURRENT, ATR_Period);
    
    //--- التحقق من صحة المؤشرات
    if(ema_fast_handle == INVALID_HANDLE || ema_slow_handle == INVALID_HANDLE || 
       stoch_handle == INVALID_HANDLE || atr_handle == INVALID_HANDLE)
    {
        Print("خطأ في إنشاء المؤشرات");
        return(INIT_FAILED);
    }
    
    //--- تحديد الأررايز
    ArraySetAsSeries(ema_fast, true);
    ArraySetAsSeries(ema_slow, true);
    ArraySetAsSeries(stoch_main, true);
    ArraySetAsSeries(stoch_signal, true);
    ArraySetAsSeries(atr, true);
    
    //--- إنشاء الكائنات المتقدمة
    market_filter = new CMarketFilter(Max_Volatility, Max_Spread);
    risk_manager = new CAdvancedRiskManager(0.7, Portfolio_Heat_Limit, Max_Consecutive_Losses);
    mtf_analysis = new CMultiTimeframeAnalysis(MTF_Higher_TF, MTF_Lower_TF);
    performance_tracker = new CPerformanceTracker();
    diagnostics = new CDiagnostics();
    
    //--- تفعيل التايمر لعرض المعلومات
    EventSetTimer(30); // كل 30 ثانية
    
    Print("تم تحميل روبوت تداول الذهب الاحترافي المتقدم بنجاح");
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    //--- تحرير المؤشرات
    if(ema_fast_handle != INVALID_HANDLE) IndicatorRelease(ema_fast_handle);
    if(ema_slow_handle != INVALID_HANDLE) IndicatorRelease(ema_slow_handle);
    if(stoch_handle != INVALID_HANDLE) IndicatorRelease(stoch_handle);
    if(atr_handle != INVALID_HANDLE) IndicatorRelease(atr_handle);
    
    //--- تحرير الكائنات
    if(market_filter != NULL) delete market_filter;
    if(risk_manager != NULL) delete risk_manager;
    if(mtf_analysis != NULL) delete mtf_analysis;
    if(performance_tracker != NULL) delete performance_tracker;
    if(diagnostics != NULL) delete diagnostics;
    
    //--- إيقاف التايمر
    EventKillTimer();
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    //--- التحقق من شمعة جديدة
    if(!IsNewBar()) return;
    
    //--- إعادة تعيين العدادات والإحصائيات
    ResetDailyCounters();
    performance_tracker.CheckAndResetStats();
    
    //--- التشخيص الأساسي
    if(!BasicSystemCheck()) return;
    
    //--- التحقق من حدود التداول اليومية
    if(!CheckDailyLimits()) return;
    
    //--- التحقق من جلسة التداول
    if(!IsValidTradingSession()) return;
    
    //--- الفلاتر المتقدمة
    if(Use_Advanced_Filters && !AdvancedMarketFilters()) return;
    
    //--- تحديث البيانات
    if(!UpdateIndicators()) return;
    
    //--- إدارة الصفقات المفتوحة
    ManageOpenPositions();
    
    //--- البحث عن إشارات التداول
    AnalyzeMarket();
    
    //--- تنفيذ الصفقات
    if(stoch_signal_buy && trend_bullish && pullback_detected && CanExecuteTrade())
        ExecuteBuyOrder();
    else if(stoch_signal_sell && trend_bearish && pullback_detected && CanExecuteTrade())
        ExecuteSellOrder();
    
    //--- تحديث إدارة المخاطر
    risk_manager.ResetConsecutiveLossesAfterBreak(Daily_Loss_Break_Hours);
}

//+------------------------------------------------------------------+
//| التحقق من شمعة جديدة                                           |
//+------------------------------------------------------------------+
bool IsNewBar()
{
    datetime current_time = iTime(_Symbol, PERIOD_CURRENT, 0);
    if(current_time != last_bar_time)
    {
        last_bar_time = current_time;
        return true;
    }
    return false;
}

//+------------------------------------------------------------------+
//| التحقق الأساسي من النظام                                       |
//+------------------------------------------------------------------+
bool BasicSystemCheck()
{
    if(Enable_Diagnostics)
    {
        if(!diagnostics.IsConnectionHealthy())
        {
            Comment("تحذير: مشكلة في الاتصال");
            return false;
        }
        
        if(!diagnostics.IsAccountHealthy())
        {
            Comment("تحذير: مشكلة في الحساب");
            return false;
        }
        
        if(!diagnostics.IsMarketOpen())
        {
            Comment("السوق مغلق حالياً");
            return false;
        }
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| الفلاتر المتقدمة للسوق                                         |
//+------------------------------------------------------------------+
bool AdvancedMarketFilters()
{
    //--- فلتر جودة السوق
    if(!market_filter.IsMarketQualityGood())
    {
        Comment("فشل في فلتر جودة السوق");
        return false;
    }
    
    //--- فلتر تحليل الأطر المتعددة
    if(Use_MTF_Analysis && !mtf_analysis.IsMultiTimeframeTrendAligned())
    {
        Comment("عدم توافق الاتجاهات في الأطر المتعددة");
        return false;
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| التحقق من إمكانية تنفيذ الصفقة                                 |
//+------------------------------------------------------------------+
bool CanExecuteTrade()
{
    //--- التحقق من إدارة المخاطر المتقدمة
    if(!risk_manager.CanOpenNewPosition())
    {
        Comment("منع فتح صفقة جديدة - إدارة المخاطر");
        return false;
    }
    
    //--- التحقق من وجود صفقة مفتوحة بالفعل
    if(PositionsTotal() > 0) return false;
    
    return true;
}

//+------------------------------------------------------------------+
//| إعادة تعيين العدادات اليومية                                   |
//+------------------------------------------------------------------+
void ResetDailyCounters()
{
    MqlDateTime dt;
    TimeToStruct(TimeCurrent(), dt);
    datetime current_date = StringToTime(IntegerToString(dt.year) + "." + 
                                        IntegerToString(dt.mon) + "." + 
                                        IntegerToString(dt.day));
    
    if(current_date != last_reset_date)
    {
        daily_trades = 0;
        daily_pnl = CalculateDailyPnL();
        last_reset_date = current_date;
        Print("إعادة تعيين العدادات اليومية - الربح/الخسارة أمس: ", daily_pnl);
    }
}

//+------------------------------------------------------------------+
//| التحقق من حدود التداول اليومية                                 |
//+------------------------------------------------------------------+
bool CheckDailyLimits()
{
    //--- التحقق من عدد الصفقات
    if(daily_trades >= Max_Daily_Trades)
    {
        Comment("تم الوصول للحد الأقصى من الصفقات اليومية: ", daily_trades);
        return false;
    }
    
    //--- التحقق من حد الخسارة اليومية
    double account_balance = AccountInfoDouble(ACCOUNT_BALANCE);
    double max_daily_loss = account_balance * Daily_Loss_Limit / 100.0;
    
    if(daily_pnl < -max_daily_loss)
    {
        Comment("تم الوصول لحد الخسارة اليومية: ", daily_pnl, " / ", -max_daily_loss);
        return false;
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| التحقق من جلسة التداول الصحيحة                                |
//+------------------------------------------------------------------+
bool IsValidTradingSession()
{
    MqlDateTime dt;
    TimeToStruct(TimeCurrent(), dt);
    int current_hour = dt.hour;
    
    //--- جلسة لندن (8:00 - 16:00 GMT)
    bool london_session = (current_hour >= 8 && current_hour < 16);
    
    //--- جلسة نيويورك (13:00 - 21:00 GMT)
    bool newyork_session = (current_hour >= 13 && current_hour < 21);
    
    //--- فترة التداخل (13:00 - 16:00 GMT) - الأفضل
    bool overlap_session = (current_hour >= 13 && current_hour < 16);
    
    if(overlap_session) return true;
    if(Trade_London_Session && london_session) return true;
    if(Trade_NewYork_Session && newyork_session) return true;
    
    return false;
}

//+------------------------------------------------------------------+
//| تحديث بيانات المؤشرات                                          |
//+------------------------------------------------------------------+
bool UpdateIndicators()
{
    //--- نسخ بيانات المؤشرات
    if(CopyBuffer(ema_fast_handle, 0, 0, 3, ema_fast) < 3) return false;
    if(CopyBuffer(ema_slow_handle, 0, 0, 3, ema_slow) < 3) return false;
    if(CopyBuffer(stoch_handle, 0, 0, 3, stoch_main) < 3) return false;
    if(CopyBuffer(stoch_handle, 1, 0, 3, stoch_signal) < 3) return false;
    if(CopyBuffer(atr_handle, 0, 0, 3, atr) < 3) return false;
    
    return true;
}

//+------------------------------------------------------------------+
//| تحليل السوق واكتشاف الإشارات                                   |
//+------------------------------------------------------------------+
void AnalyzeMarket()
{
    //--- إعادة تعيين الإشارات
    trend_bullish = false;
    trend_bearish = false;
    pullback_detected = false;
    stoch_signal_buy = false;
    stoch_signal_sell = false;
    
    //--- تحديد الاتجاه الرئيسي
    bool ema_cross_up = (ema_fast[0] > ema_slow[0] && ema_fast[1] <= ema_slow[1]);
    bool ema_cross_down = (ema_fast[0] < ema_slow[0] && ema_fast[1] >= ema_slow[1]);
    
    //--- التحقق من ميل المتوسطات
    bool ema_fast_rising = (ema_fast[0] > ema_fast[1] && ema_fast[1] > ema_fast[2]);
    bool ema_slow_rising = (ema_slow[0] > ema_slow[1] && ema_slow[1] > ema_slow[2]);
    bool ema_fast_falling = (ema_fast[0] < ema_fast[1] && ema_fast[1] < ema_fast[2]);
    bool ema_slow_falling = (ema_slow[0] < ema_slow[1] && ema_slow[1] < ema_slow[2]);
    
    //--- تحديد الاتجاه
    if(ema_fast[0] > ema_slow[0] && ema_fast_rising && ema_slow_rising)
        trend_bullish = true;
    else if(ema_fast[0] < ema_slow[0] && ema_fast_falling && ema_slow_falling)
        trend_bearish = true;
    
    //--- اكتشاف التصحيح (Pullback)
    double current_price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    double ema_zone_upper = MathMax(ema_fast[0], ema_slow[0]);
    double ema_zone_lower = MathMin(ema_fast[0], ema_slow[0]);
    double ema_zone_range = ema_zone_upper - ema_zone_lower;
    
    if(trend_bullish && current_price <= (ema_zone_upper + ema_zone_range * 0.5))
        pullback_detected = true;
    else if(trend_bearish && current_price >= (ema_zone_lower - ema_zone_range * 0.5))
        pullback_detected = true;
    
    //--- إشارات Stochastic
    // إشارة شراء: Stochastic كان تحت 20 وعبر صعوداً
    if(stoch_main[1] <= Stoch_OverSold && stoch_main[0] > Stoch_OverSold && 
       stoch_main[0] > stoch_signal[0])
        stoch_signal_buy = true;
    
    // إشارة بيع: Stochastic كان فوق 80 وعبر هبوطاً
    if(stoch_main[1] >= Stoch_OverBought && stoch_main[0] < Stoch_OverBought && 
       stoch_main[0] < stoch_signal[0])
        stoch_signal_sell = true;
}

//+------------------------------------------------------------------+
//| تنفيذ أمر الشراء                                               |
//+------------------------------------------------------------------+
void ExecuteBuyOrder()
{
    double price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    double sl = CalculateStopLoss(ORDER_TYPE_BUY, price);
    double tp = CalculateTakeProfit(ORDER_TYPE_BUY, price, sl);
    double lot_size = CalculateLotSize(price, sl);
    
    if(lot_size <= 0) return;
    
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    request.action = TRADE_ACTION_DEAL;
    request.symbol = _Symbol;
    request.volume = lot_size;
    request.type = ORDER_TYPE_BUY;
    request.price = price;
    request.sl = sl;
    request.tp = tp;
    request.magic = Magic_Number;
    request.comment = Trade_Comment + " BUY";
    request.type_filling = ORDER_FILLING_IOC;
    
    if(OrderSend(request, result))
    {
        daily_trades++;
        Print("تم فتح صفقة شراء - السعر: ", price, " وقف الخسارة: ", sl, " جني الأرباح: ", tp);
    }
    else
    {
        Print("خطأ في فتح صفقة الشراء: ", GetLastError());
    }
}

//+------------------------------------------------------------------+
//| تنفيذ أمر البيع                                                |
//+------------------------------------------------------------------+
void ExecuteSellOrder()
{
    double price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    double sl = CalculateStopLoss(ORDER_TYPE_SELL, price);
    double tp = CalculateTakeProfit(ORDER_TYPE_SELL, price, sl);
    double lot_size = CalculateLotSize(price, sl);
    
    if(lot_size <= 0) return;
    
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    request.action = TRADE_ACTION_DEAL;
    request.symbol = _Symbol;
    request.volume = lot_size;
    request.type = ORDER_TYPE_SELL;
    request.price = price;
    request.sl = sl;
    request.tp = tp;
    request.magic = Magic_Number;
    request.comment = Trade_Comment + " SELL";
    request.type_filling = ORDER_FILLING_IOC;
    
    if(OrderSend(request, result))
    {
        daily_trades++;
        Print("تم فتح صفقة بيع - السعر: ", price, " وقف الخسارة: ", sl, " جني الأرباح: ", tp);
    }
    else
    {
        Print("خطأ في فتح صفقة البيع: ", GetLastError());
    }
}

//+------------------------------------------------------------------+
//| حساب وقف الخسارة باستخدام ATR                                 |
//+------------------------------------------------------------------+
double CalculateStopLoss(ENUM_ORDER_TYPE order_type, double entry_price)
{
    double atr_value = atr[0];
    double sl_distance = atr_value * ATR_StopLoss_Multiplier;
    
    double stop_loss;
    if(order_type == ORDER_TYPE_BUY)
        stop_loss = entry_price - sl_distance;
    else
        stop_loss = entry_price + sl_distance;
    
    return NormalizeDouble(stop_loss, _Digits);
}

//+------------------------------------------------------------------+
//| حساب جني الأرباح                                              |
//+------------------------------------------------------------------+
double CalculateTakeProfit(ENUM_ORDER_TYPE order_type, double entry_price, double stop_loss)
{
    double sl_distance = MathAbs(entry_price - stop_loss);
    double tp_distance = sl_distance * Risk_Reward_Ratio;
    
    double take_profit;
    if(order_type == ORDER_TYPE_BUY)
        take_profit = entry_price + tp_distance;
    else
        take_profit = entry_price - tp_distance;
    
    return NormalizeDouble(take_profit, _Digits);
}

//+------------------------------------------------------------------+
//| حساب حجم العقد بناء على نسبة المخاطرة                         |
//+------------------------------------------------------------------+
double CalculateLotSize(double entry_price, double stop_loss)
{
    double account_balance = AccountInfoDouble(ACCOUNT_BALANCE);
    double risk_amount = account_balance * Risk_Percent / 100.0;
    
    double sl_distance = MathAbs(entry_price - stop_loss);
    double tick_value = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
    double tick_size = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
    
    double lot_size = risk_amount / (sl_distance / tick_size * tick_value);
    
    double min_lot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
    double max_lot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
    double lot_step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
    
    lot_size = MathMax(lot_size, min_lot);
    lot_size = MathMin(lot_size, max_lot);
    lot_size = NormalizeDouble(lot_size / lot_step, 0) * lot_step;
    
    return lot_size;
}

//+------------------------------------------------------------------+
//| إدارة الصفقات المفتوحة                                        |
//+------------------------------------------------------------------+
void ManageOpenPositions()
{
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(PositionSelectByIndex(i))
        {
            if(PositionGetString(POSITION_SYMBOL) == _Symbol && 
               PositionGetInteger(POSITION_MAGIC) == Magic_Number)
            {
                if(Use_Trailing_Stop)
                    UpdateTrailingStop(i);
            }
        }
    }
}

//+------------------------------------------------------------------+
//| تحديث وقف الخسارة المتحرك                                      |
//+------------------------------------------------------------------+
void UpdateTrailingStop(int position_index)
{
    if(!PositionSelectByIndex(position_index)) return;
    
    double current_price;
    double current_sl = PositionGetDouble(POSITION_SL);
    double open_price = PositionGetDouble(POSITION_PRICE_OPEN);
    ENUM_POSITION_TYPE pos_type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
    
    if(pos_type == POSITION_TYPE_BUY)
    {
        current_price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
        double new_sl = current_price - Trailing_Step * _Point;
        
        if(new_sl > current_sl && new_sl > open_price)
        {
            MqlTradeRequest request = {};
            MqlTradeResult result = {};
            
            request.action = TRADE_ACTION_SLTP;
            request.symbol = _Symbol;
            request.sl = NormalizeDouble(new_sl, _Digits);
            request.tp = PositionGetDouble(POSITION_TP);
            request.position = PositionGetInteger(POSITION_TICKET);
            
            OrderSend(request, result);
        }
    }
    else if(pos_type == POSITION_TYPE_SELL)
    {
        current_price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
        double new_sl = current_price + Trailing_Step * _Point;
        
        if(new_sl < current_sl && new_sl < open_price)
        {
            MqlTradeRequest request = {};
            MqlTradeResult result = {};
            
            request.action = TRADE_ACTION_SLTP;
            request.symbol = _Symbol;
            request.sl = NormalizeDouble(new_sl, _Digits);
            request.tp = PositionGetDouble(POSITION_TP);
            request.position = PositionGetInteger(POSITION_TICKET);
            
            OrderSend(request, result);
        }
    }
}

//+------------------------------------------------------------------+
//| حساب الربح والخسارة اليومية                                   |
//+------------------------------------------------------------------+
double CalculateDailyPnL()
{
    double daily_pnl = 0.0;
    datetime today_start = StringToTime(TimeToString(TimeCurrent(), TIME_DATE));
    
    // حساب من تاريخ التداول
    HistorySelect(today_start, TimeCurrent());
    
    for(int i = 0; i < HistoryDealsTotal(); i++)
    {
        ulong deal_ticket = HistoryDealGetTicket(i);
        if(deal_ticket > 0)
        {
            if(HistoryDealGetString(deal_ticket, DEAL_SYMBOL) == _Symbol &&
               HistoryDealGetInteger(deal_ticket, DEAL_MAGIC) == Magic_Number)
            {
                daily_pnl += HistoryDealGetDouble(deal_ticket, DEAL_PROFIT);
            }
        }
    }
    
    return daily_pnl;
}

//+------------------------------------------------------------------+
//| Timer function                                                   |
//+------------------------------------------------------------------+
void OnTimer()
{
    DisplayAdvancedInfo();
}

//+------------------------------------------------------------------+
//| عرض المعلومات المتقدمة على الشاشة                             |
//+------------------------------------------------------------------+
void DisplayAdvancedInfo()
{
    string info = "\n===== روبوت تداول الذهب الاحترافي المتقدم =====\n";
    info += "النسخة: 2.00 Pro\n\n";
    
    //--- معلومات الاستراتيجية
    info += "=== حالة الاستراتيجية ===\n";
    info += "الاتجاه الصاعد: " + (trend_bullish ? "نعم" : "لا") + "\n";
    info += "الاتجاه الهابط: " + (trend_bearish ? "نعم" : "لا") + "\n";
    info += "تصحيح محتمل: " + (pullback_detected ? "نعم" : "لا") + "\n";
    info += "إشارة شراء Stoch: " + (stoch_signal_buy ? "نعم" : "لا") + "\n";
    info += "إشارة بيع Stoch: " + (stoch_signal_sell ? "نعم" : "لا") + "\n\n";
    
    //--- معلومات التداول
    info += "=== معلومات التداول ===\n";
    info += "الصفقات اليومية: " + IntegerToString(daily_trades) + "/" + IntegerToString(Max_Daily_Trades) + "\n";
    info += "الربح/الخسارة اليومية: " + DoubleToString(daily_pnl, 2) + "\n";
    info += "ATR الحالي: " + DoubleToString(atr[0], 5) + "\n";
    
    //--- معلومات إدارة المخاطر
    if(risk_manager != NULL)
    {
        info += "حرارة المحفظة: " + DoubleToString(risk_manager.CalculatePortfolioHeat() * 100, 2) + "%\n";
    }
    
    //--- معلومات السوق
    if(market_filter != NULL)
    {
        info += "جودة السوق: " + (market_filter.IsMarketQualityGood() ? "جيدة" : "سيئة") + "\n";
        info += "السبريد مقبول: " + (market_filter.IsSpreadAcceptable() ? "نعم" : "لا") + "\n";
    }
    
    //--- تقرير الأداء
    if(Show_Performance_Report && performance_tracker != NULL)
    {
        info += performance_tracker.GetPerformanceReport();
    }
    
    //--- التشخيص
    if(Enable_Diagnostics && diagnostics != NULL)
    {
        info += diagnostics.GetSystemDiagnosis();
    }
    
    Comment(info);
}

//+------------------------------------------------------------------+
//| Trade transaction function                                       |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction& trans,
                        const MqlTradeRequest& request,
                        const MqlTradeResult& result)
{
    //--- إذا كانت الصفقة مكتملة
    if(trans.type == TRADE_TRANSACTION_DEAL_ADD)
    {
        //--- تحديث الإحصائيات
        if(performance_tracker != NULL)
        {
            double profit = 0.0;
            if(HistoryDealSelect(trans.deal))
            {
                profit = HistoryDealGetDouble(trans.deal, DEAL_PROFIT);
                performance_tracker.UpdateStats(profit);
                
                //--- تحديث إدارة المخاطر
                if(risk_manager != NULL)
                {
                    risk_manager.UpdateConsecutiveLosses(profit < 0);
                }
            }
        }
    }
}