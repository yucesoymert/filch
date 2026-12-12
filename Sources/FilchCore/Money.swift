import Foundation

public enum Money {
    /// TRY value of `amount` at `rate` (TRY per 1 unit), rounded to kuruş.
    /// Each entry is rounded once; totals are sums of the rounded entries.
    public static func tryValue(_ amount: Decimal, rate: Decimal) -> Decimal {
        round(amount * rate, scale: 2)
    }

    /// Half away from zero (`.plain`): 0.005 → 0.01, -0.005 → -0.01.
    public static func round(_ value: Decimal, scale: Int) -> Decimal {
        var input = value, result = Decimal()
        NSDecimalRound(&result, &input, scale, .plain)
        return result
    }
}
