//+------------------------------------------------------------------+
//|                                        GoldScalpingAdvanced.mqh |
//|                                       وظائف متقدمة للروبوت     |
//+------------------------------------------------------------------+

#property copyright "Gold Scalping Advanced Functions"
#property version   "1.00"

//--- فلاتر السوق المتقدمة
class CMarketFilter
{
private:
    double volatility_threshold;
    double spread_threshold;
    int news_filter_minutes;
    
public:
    CMarketFilter(double vol_threshold = 0.001, double spread_thresh = 3.0, int news_minutes = 15)
    {
        volatility_threshold = vol_threshold;
        spread_threshold = spread_thresh;
        news_filter_minutes = news_minutes;
    }
    
    //--- التحقق من جودة السوق
    bool IsMarketQualityGood()
    {
        // التحقق من السبريد
        if(!IsSpreadAcceptable()) return false;
        
        // التحقق من التقلبات
        if(!IsVolatilityNormal()) return false;
        
        // التحقق من فترة الأخبار
        if(IsNewsTime()) return false;
        
        return true;
    }
    
    //--- التحقق من السبريد
    bool IsSpreadAcceptable()
    {
        double spread = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / _Point;
        return spread <= spread_threshold;
    }
    
    //--- التحقق من التقلبات الطبيعية
    bool IsVolatilityNormal()
    {
        double high = iHigh(_Symbol, PERIOD_M1, 0);
        double low = iLow(_Symbol, PERIOD_M1, 0);
        double range = (high - low) / SymbolInfoDouble(_Symbol, SYMBOL_POINT);
        
        // تجنب التداول عند التقلبات المفرطة
        return range < (volatility_threshold * 1000);
    }
    
    //--- فلتر الأخبار (تجنب التداول قبل وبعد الأخبار المهمة)
    bool IsNewsTime()
    {
        MqlDateTime dt;
        TimeToStruct(TimeCurrent(), dt);
        
        // تجنب التداول في الساعات الأولى والأخيرة من الجلسة
        if(dt.hour < 9 || dt.hour > 20) return true;
        
        // يمكن إضافة تكامل مع تقويم الأخبار الاقتصادية هنا
        
        return false;
    }
};

//--- إدارة متقدمة للمخاطر
class CAdvancedRiskManager
{
private:
    double max_correlation_risk;
    double portfolio_heat;
    int max_consecutive_losses;
    int consecutive_losses_count;
    
public:
    CAdvancedRiskManager(double max_corr = 0.7, double max_heat = 0.05, int max_losses = 3)
    {
        max_correlation_risk = max_corr;
        portfolio_heat = max_heat;
        max_consecutive_losses = max_losses;
        consecutive_losses_count = 0;
    }
    
    //--- حساب حرارة المحفظة (نسبة المخاطرة الحالية)
    double CalculatePortfolioHeat()
    {
        double total_risk = 0.0;
        double account_balance = AccountInfoDouble(ACCOUNT_BALANCE);
        
        for(int i = 0; i < PositionsTotal(); i++)
        {
            if(PositionSelectByIndex(i))
            {
                double position_risk = MathAbs(PositionGetDouble(POSITION_PRICE_OPEN) - PositionGetDouble(POSITION_SL));
                position_risk *= PositionGetDouble(POSITION_VOLUME);
                position_risk *= SymbolInfoDouble(PositionGetString(POSITION_SYMBOL), SYMBOL_TRADE_TICK_VALUE);
                total_risk += position_risk;
            }
        }
        
        return total_risk / account_balance;
    }
    
    //--- التحقق من إمكانية فتح صفقة جديدة
    bool CanOpenNewPosition()
    {
        // التحقق من حرارة المحفظة
        if(CalculatePortfolioHeat() >= portfolio_heat) return false;
        
        // التحقق من الخسائر المتتالية
        if(consecutive_losses_count >= max_consecutive_losses) return false;
        
        return true;
    }
    
    //--- تحديث عداد الخسائر المتتالية
    void UpdateConsecutiveLosses(bool is_loss)
    {
        if(is_loss)
            consecutive_losses_count++;
        else
            consecutive_losses_count = 0;
    }
    
    //--- إعادة تعيين عداد الخسائر بعد فترة استراحة
    void ResetConsecutiveLossesAfterBreak(int hours_break = 4)
    {
        static datetime last_reset = 0;
        if(TimeCurrent() - last_reset > hours_break * 3600)
        {
            consecutive_losses_count = 0;
            last_reset = TimeCurrent();
        }
    }
};

//--- تحليل الأطر الزمنية المتعددة المتطور
class CMultiTimeframeAnalysis
{
private:
    ENUM_TIMEFRAMES higher_tf;
    ENUM_TIMEFRAMES lower_tf;
    int trend_strength_threshold;
    
public:
    CMultiTimeframeAnalysis(ENUM_TIMEFRAMES high_tf = PERIOD_H1, ENUM_TIMEFRAMES low_tf = PERIOD_M15)
    {
        higher_tf = high_tf;
        lower_tf = low_tf;
        trend_strength_threshold = 70;
    }
    
    //--- تحليل قوة الاتجاه على الإطار الأعلى
    int GetTrendStrength(ENUM_TIMEFRAMES timeframe)
    {
        int ema_fast_handle = iMA(_Symbol, timeframe, 21, 0, MODE_EMA, PRICE_CLOSE);
        int ema_slow_handle = iMA(_Symbol, timeframe, 50, 0, MODE_EMA, PRICE_CLOSE);
        int rsi_handle = iRSI(_Symbol, timeframe, 14, PRICE_CLOSE);
        
        double ema_fast[], ema_slow[], rsi[];
        ArraySetAsSeries(ema_fast, true);
        ArraySetAsSeries(ema_slow, true);
        ArraySetAsSeries(rsi, true);
        
        if(CopyBuffer(ema_fast_handle, 0, 0, 3, ema_fast) < 3) return 0;
        if(CopyBuffer(ema_slow_handle, 0, 0, 3, ema_slow) < 3) return 0;
        if(CopyBuffer(rsi_handle, 0, 0, 3, rsi) < 3) return 0;
        
        int strength = 0;
        
        // قوة الاتجاه بناء على المتوسطات المتحركة
        if(ema_fast[0] > ema_slow[0])
        {
            if(ema_fast[0] > ema_fast[1] && ema_slow[0] > ema_slow[1]) strength += 30;
            if(ema_fast[1] > ema_slow[1]) strength += 20;
        }
        else
        {
            if(ema_fast[0] < ema_fast[1] && ema_slow[0] < ema_slow[1]) strength -= 30;
            if(ema_fast[1] < ema_slow[1]) strength -= 20;
        }
        
        // قوة الاتجاه بناء على RSI
        if(rsi[0] > 50) strength += 25;
        else strength -= 25;
        
        // قوة الاتجاه بناء على الزخم
        if(rsi[0] > rsi[1]) strength += 25;
        else strength -= 25;
        
        IndicatorRelease(ema_fast_handle);
        IndicatorRelease(ema_slow_handle);
        IndicatorRelease(rsi_handle);
        
        return MathAbs(strength);
    }
    
    //--- التحقق من توافق الاتجاهات
    bool IsMultiTimeframeTrendAligned()
    {
        int higher_strength = GetTrendStrength(higher_tf);
        int lower_strength = GetTrendStrength(lower_tf);
        
        return (higher_strength >= trend_strength_threshold && 
                lower_strength >= trend_strength_threshold);
    }
};

//--- مدير الإحصائيات والأداء
class CPerformanceTracker
{
private:
    struct TradeStats
    {
        int total_trades;
        int winning_trades;
        int losing_trades;
        double total_profit;
        double total_loss;
        double largest_win;
        double largest_loss;
        double avg_win;
        double avg_loss;
        datetime last_trade_time;
    };
    
    TradeStats daily_stats;
    TradeStats weekly_stats;
    TradeStats monthly_stats;
    
public:
    CPerformanceTracker()
    {
        ResetStats(daily_stats);
        ResetStats(weekly_stats);
        ResetStats(monthly_stats);
    }
    
    //--- إعادة تعيين الإحصائيات
    void ResetStats(TradeStats &stats)
    {
        stats.total_trades = 0;
        stats.winning_trades = 0;
        stats.losing_trades = 0;
        stats.total_profit = 0.0;
        stats.total_loss = 0.0;
        stats.largest_win = 0.0;
        stats.largest_loss = 0.0;
        stats.avg_win = 0.0;
        stats.avg_loss = 0.0;
        stats.last_trade_time = 0;
    }
    
    //--- تحديث الإحصائيات بعد إغلاق صفقة
    void UpdateStats(double profit_loss)
    {
        UpdatePeriodStats(daily_stats, profit_loss);
        UpdatePeriodStats(weekly_stats, profit_loss);
        UpdatePeriodStats(monthly_stats, profit_loss);
    }
    
    //--- تحديث إحصائيات فترة معينة
    void UpdatePeriodStats(TradeStats &stats, double profit_loss)
    {
        stats.total_trades++;
        stats.last_trade_time = TimeCurrent();
        
        if(profit_loss > 0)
        {
            stats.winning_trades++;
            stats.total_profit += profit_loss;
            if(profit_loss > stats.largest_win)
                stats.largest_win = profit_loss;
        }
        else
        {
            stats.losing_trades++;
            stats.total_loss += MathAbs(profit_loss);
            if(MathAbs(profit_loss) > stats.largest_loss)
                stats.largest_loss = MathAbs(profit_loss);
        }
        
        // حساب المتوسطات
        if(stats.winning_trades > 0)
            stats.avg_win = stats.total_profit / stats.winning_trades;
        if(stats.losing_trades > 0)
            stats.avg_loss = stats.total_loss / stats.losing_trades;
    }
    
    //--- حساب معدل الربح
    double GetWinRate(TradeStats &stats)
    {
        if(stats.total_trades == 0) return 0.0;
        return (double)stats.winning_trades / stats.total_trades * 100.0;
    }
    
    //--- حساب عامل الربح
    double GetProfitFactor(TradeStats &stats)
    {
        if(stats.total_loss == 0) return 0.0;
        return stats.total_profit / stats.total_loss;
    }
    
    //--- عرض تقرير الأداء
    string GetPerformanceReport()
    {
        string report = "\n===== تقرير الأداء =====\n";
        
        report += "=== اليومي ===\n";
        report += "إجمالي الصفقات: " + IntegerToString(daily_stats.total_trades) + "\n";
        report += "معدل الربح: " + DoubleToString(GetWinRate(daily_stats), 1) + "%\n";
        report += "عامل الربح: " + DoubleToString(GetProfitFactor(daily_stats), 2) + "\n";
        report += "صافي الربح: " + DoubleToString(daily_stats.total_profit - daily_stats.total_loss, 2) + "\n";
        
        report += "\n=== الأسبوعي ===\n";
        report += "إجمالي الصفقات: " + IntegerToString(weekly_stats.total_trades) + "\n";
        report += "معدل الربح: " + DoubleToString(GetWinRate(weekly_stats), 1) + "%\n";
        report += "عامل الربح: " + DoubleToString(GetProfitFactor(weekly_stats), 2) + "\n";
        report += "صافي الربح: " + DoubleToString(weekly_stats.total_profit - weekly_stats.total_loss, 2) + "\n";
        
        return report;
    }
    
    //--- التحقق من ضرورة إعادة تعيين الإحصائيات
    void CheckAndResetStats()
    {
        MqlDateTime dt;
        TimeToStruct(TimeCurrent(), dt);
        
        static int last_day = -1;
        static int last_week = -1;
        static int last_month = -1;
        
        // إعادة تعيين الإحصائيات اليومية
        if(dt.day != last_day)
        {
            ResetStats(daily_stats);
            last_day = dt.day;
        }
        
        // إعادة تعيين الإحصائيات الأسبوعية
        int current_week = dt.day_of_week;
        if(current_week == 1 && last_week != 1) // يوم الاثنين
        {
            ResetStats(weekly_stats);
            last_week = current_week;
        }
        else
        {
            last_week = current_week;
        }
        
        // إعادة تعيين الإحصائيات الشهرية
        if(dt.mon != last_month)
        {
            ResetStats(monthly_stats);
            last_month = dt.mon;
        }
    }
};

//--- فئة التحقق من الصحة والتشخيص
class CDiagnostics
{
public:
    //--- التحقق من حالة الاتصال
    bool IsConnectionHealthy()
    {
        return TerminalInfoInteger(TERMINAL_CONNECTED) && 
               !TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) == false;
    }
    
    //--- التحقق من حالة الحساب
    bool IsAccountHealthy()
    {
        return AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) && 
               AccountInfoInteger(ACCOUNT_TRADE_EXPERT) &&
               AccountInfoDouble(ACCOUNT_BALANCE) > 0;
    }
    
    //--- التحقق من حالة السوق
    bool IsMarketOpen()
    {
        MqlDateTime dt;
        TimeToStruct(TimeCurrent(), dt);
        
        // تجنب عطلة نهاية الأسبوع
        if(dt.day_of_week == 0 || dt.day_of_week == 6) return false;
        
        // التحقق من حالة الرمز
        return SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_FULL;
    }
    
    //--- تشخيص شامل
    string GetSystemDiagnosis()
    {
        string diagnosis = "\n===== تشخيص النظام =====\n";
        
        diagnosis += "حالة الاتصال: " + (IsConnectionHealthy() ? "جيد" : "سيء") + "\n";
        diagnosis += "حالة الحساب: " + (IsAccountHealthy() ? "جيد" : "سيء") + "\n";
        diagnosis += "حالة السوق: " + (IsMarketOpen() ? "مفتوح" : "مغلق") + "\n";
        diagnosis += "رصيد الحساب: " + DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2) + "\n";
        diagnosis += "الهامش المستخدم: " + DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN), 2) + "\n";
        diagnosis += "الهامش الحر: " + DoubleToString(AccountInfoDouble(ACCOUNT_FREEMARGIN), 2) + "\n";
        
        return diagnosis;
    }
};