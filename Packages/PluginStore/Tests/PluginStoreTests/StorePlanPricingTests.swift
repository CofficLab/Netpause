import Foundation
import Testing
@testable import PluginStore

@Suite("StorePlanPricing")
struct StorePlanPricingTests {

    private func product(
        id: String,
        price: String,
        value: Int,
        unit: String,
        currencyCode: String? = "CNY"
    ) -> ProductDTO {
        let subscription = SubscriptionInfoDTO(
            subscriptionPeriod: StoreSubscriptionPeriodDTO(value: value, unit: unit),
            hasIntroductoryOffer: false,
            promotionalOffersCount: 0,
            introductoryOffer: nil,
            groupDisplayName: "Pro",
            groupID: "20000001"
        )
        return ProductDTO(
            id: id,
            displayName: id,
            displayPrice: price,
            price: Decimal(string: price) ?? 0,
            kind: .autoRenewable,
            subscription: subscription,
            currencyCode: currencyCode,
            description: ""
        )
    }

    @Test("年付比月付便宜时推荐年付并给出省幅")
    func recommendsAnnualWithSavings() {
        let monthly = product(id: "monthly", price: "3.00", value: 1, unit: "month")
        let annual = product(id: "annual", price: "28.00", value: 1, unit: "year")

        let result = StorePlanPricing.recommendation(for: [monthly, annual])

        #expect(result.recommendedProductID == "annual")
        #expect(result.savingsPercent == 22)
    }

    @Test("只有一个月付档位时不推荐")
    func singlePlanHasNoRecommendation() {
        let monthly = product(id: "monthly", price: "3.00", value: 1, unit: "month")

        let result = StorePlanPricing.recommendation(for: [monthly])

        #expect(result.recommendedProductID == nil)
        #expect(result.savingsPercent == nil)
    }

    @Test("月价相同推荐更长周期，且不虚构省幅")
    func equalMonthlyPricePrefersLongerPeriod() {
        let monthly = product(id: "monthly", price: "3.00", value: 1, unit: "month")
        let annual = product(id: "annual", price: "36.00", value: 1, unit: "year")

        let result = StorePlanPricing.recommendation(for: [monthly, annual])

        #expect(result.recommendedProductID == "annual")
        #expect(result.savingsPercent == nil)
    }

    @Test("月付月价更低时推荐月付且不计算省幅")
    func cheaperMonthlyIsRecommendedWithoutSavings() {
        let monthly = product(id: "monthly", price: "2.00", value: 1, unit: "month")
        let annual = product(id: "annual", price: "30.00", value: 1, unit: "year")

        let result = StorePlanPricing.recommendation(for: [monthly, annual])

        #expect(result.recommendedProductID == "monthly")
        #expect(result.savingsPercent == nil)
    }

    @Test("周期无法折算月价时不参与推荐")
    func unknownPeriodIsIgnored() {
        let monthly = product(id: "monthly", price: "3.00", value: 1, unit: "month")
        let weekly = product(id: "weekly", price: "0.50", value: 1, unit: "week")
        let unknown = product(id: "unknown", price: "1.00", value: 1, unit: "fortnight")

        let result = StorePlanPricing.recommendation(for: [monthly, weekly, unknown])

        #expect(result.recommendedProductID != "unknown")
        #expect(result.recommendedProductID != nil)
    }

    @Test("年付折算月价文案使用商品货币")
    func monthlyEquivalentText() {
        let annual = product(id: "annual", price: "28.00", value: 1, unit: "year")

        let text = annual.monthlyEquivalentPriceText

        #expect(text != nil)
        #expect(text?.contains("2.33") == true)
    }

    @Test("月付没有折算月价")
    func monthlyPlanHasNoEquivalentText() {
        let monthly = product(id: "monthly", price: "3.00", value: 1, unit: "month")

        #expect(monthly.monthlyEquivalentPriceText == nil)
    }
}
