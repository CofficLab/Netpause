import Foundation

/// 订阅组内的推荐档位与省幅。
struct StorePlanRecommendation: Equatable {
    /// 推荐档位的商品 ID；没有可比较的档位时为 nil。
    let recommendedProductID: String?
    /// 推荐档相对月付的节省比例（1–99）；无法比较或没有节省时为 nil。
    let savingsPercent: Int?
}

/// 订阅档位定价策略：找出组内「每月价格最低」的档位，并计算年付省幅。
///
/// 纯值计算，视图只消费结果；便于单元测试覆盖。
enum StorePlanPricing {
    /// 周期折算为「月」的倍数；天等无法稳定折算的周期返回 nil。
    static func months(for period: StoreSubscriptionPeriodDTO) -> Decimal? {
        switch period.unit {
        case "week":
            return Decimal(period.value) * 7 / 30
        case "month":
            return Decimal(period.value)
        case "year":
            return Decimal(period.value) * 12
        default:
            return nil
        }
    }

    /// 计算组内推荐档位。
    ///
    /// 至少有两个可换算月价的档位时才给推荐——只有一个档位时
    /// 「推荐」只是噪音。月价相同时优先推荐更长的周期（年付）。
    static func recommendation(for products: [ProductDTO]) -> StorePlanRecommendation {
        let priced = products.compactMap { product -> (product: ProductDTO, months: Decimal, monthlyPrice: Decimal)? in
            guard let period = product.subscription?.subscriptionPeriod,
                  let months = months(for: period),
                  months > 0,
                  product.price > 0 else { return nil }
            return (product, months, product.price / months)
        }

        guard priced.count >= 2,
              let best = priced.min(by: { lhs, rhs in
                  if lhs.monthlyPrice != rhs.monthlyPrice { return lhs.monthlyPrice < rhs.monthlyPrice }
                  if lhs.months != rhs.months { return lhs.months > rhs.months }
                  return lhs.product.id < rhs.product.id
              }) else {
            return StorePlanRecommendation(recommendedProductID: nil, savingsPercent: nil)
        }

        return StorePlanRecommendation(
            recommendedProductID: best.product.id,
            savingsPercent: savingsPercent(annual: best, in: priced)
        )
    }

    /// 年付档相对月付档的节省比例（四舍五入为整数百分比）。
    ///
    /// 只对「整年 vs 整月」给出省幅：其它组合（如周付与年付）折算后
    /// 未必等价，硬算比例会误导用户。
    private static func savingsPercent(
        annual: (product: ProductDTO, months: Decimal, monthlyPrice: Decimal),
        in priced: [(product: ProductDTO, months: Decimal, monthlyPrice: Decimal)]
    ) -> Int? {
        guard annual.months == 12,
              let monthly = priced.first(where: { $0.months == 1 }),
              monthly.monthlyPrice > 0,
              annual.monthlyPrice < monthly.monthlyPrice else {
            return nil
        }

        let ratio = (monthly.monthlyPrice - annual.monthlyPrice) / monthly.monthlyPrice * 100
        var raw = ratio
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 0, .plain)

        let percent = NSDecimalNumber(decimal: rounded).intValue
        guard percent > 0, percent < 100 else { return nil }
        return percent
    }
}

extension ProductDTO {
    /// 折算后的每月价格（如「¥2.33」）；周期不足一月或无货币信息时为 nil。
    var monthlyEquivalentPriceText: String? {
        guard let period = subscription?.subscriptionPeriod,
              let months = StorePlanPricing.months(for: period),
              months > 1,
              let currencyCode else {
            return nil
        }
        return (price / months).formatted(.currency(code: currencyCode))
    }
}
