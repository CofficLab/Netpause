import LumiUI
import SwiftUI

// MARK: - 商品卡片

/// 商品卡片：单个订阅档位的价格、周期与购买入口。
///
/// ## 推荐档位的呈现
///
/// 组内月价最低的档位带「推荐」徽标、省幅与主按钮，其余档位用次按钮
/// 降权。用户不需要自己换算年付与月付哪个划算。
///
/// ## 已购商品保留原位
///
/// 已购档位不隐藏，而是标记「已订阅」——隐藏会让用户以为订阅丢了，
/// 转而去做恢复购买。
struct StoreProductCard: View {
    @LumiTheme private var theme

    let product: ProductDTO
    let isPurchased: Bool
    let isPurchasing: Bool
    let isRecommended: Bool
    let savingsPercent: Int?
    let onPurchase: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppUI.Spacing.sm) {
            titleRow
            priceRow

            if !isPurchased, let equivalent = product.monthlyEquivalentPriceText {
                Text(String(localized: "Equivalent to \(equivalent) per month"))
                    .font(AppUI.Typography.caption1)
                    .foregroundStyle(theme.textTertiary)
            }

            if let offer = product.subscription?.introductoryOffer {
                trialLabel(offer)
            }

            purchaseButton
                .padding(.top, 2)
        }
        .padding(AppUI.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
                .fill(backgroundColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
                .stroke(borderColor, lineWidth: 1)
        )
    }

    // MARK: - Subviews

    private var titleRow: some View {
        HStack(spacing: AppUI.Spacing.xs) {
            Text(product.displayName)
                .font(AppUI.Typography.bodyEmphasized)
                .foregroundStyle(theme.textPrimary)

            if isRecommended, !isPurchased {
                recommendedBadge
            }

            Spacer(minLength: 0)
        }
    }

    private var priceRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(product.displayPrice)
                .font(AppUI.Typography.title3)
                .foregroundStyle(theme.primary)

            if let period = periodLabel {
                Text(period)
                    .font(AppUI.Typography.caption1)
                    .foregroundStyle(theme.textSecondary)
            }

            Spacer(minLength: 0)

            if !isPurchased, let savingsPercent {
                savingsBadge(percent: savingsPercent)
            }
        }
    }

    private var recommendedBadge: some View {
        Text(String(localized: "Recommended"))
            .font(AppUI.Typography.caption2)
            .fontWeight(.semibold)
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(theme.primary)
            )
    }

    private func savingsBadge(percent: Int) -> some View {
        Text(String(format: String(localized: "Save %lld%%"), percent))
            .font(AppUI.Typography.caption2)
            .fontWeight(.semibold)
            .foregroundStyle(theme.success)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(theme.success.opacity(0.14))
            )
    }

    private func trialLabel(_ offer: IntroductoryOfferDTO) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "gift.fill")
                .font(.system(size: 10))
                .accessibilityHidden(true)

            Text(offer.paymentMode == "FreeTrial"
                 ? String(localized: "Free trial included")
                 : String(localized: "Introductory offer \(offer.displayPrice)"))
                .font(AppUI.Typography.caption1)
        }
        .foregroundStyle(theme.primary)
    }

    @ViewBuilder
    private var purchaseButton: some View {
        if isPurchasing {
            HStack {
                Spacer()
                ProgressView()
                    .controlSize(.small)
                Spacer()
            }
            .frame(height: 26)
        } else if isPurchased {
            Text(String(localized: "Subscribed"))
                .font(AppUI.Typography.bodyEmphasized)
                .foregroundStyle(theme.success)
                .frame(maxWidth: .infinity, minHeight: 26)
        } else {
            AppButton(subscribeTitle, style: isRecommended ? .primary : .secondary, fillsWidth: true) {
                onPurchase()
            }
        }
    }

    // MARK: - Styling

    private var backgroundColor: Color {
        if isPurchased { return theme.success.opacity(0.06) }
        if isRecommended { return theme.primary.opacity(0.06) }
        return theme.appListRowBackground
    }

    private var borderColor: Color {
        if isPurchased { return theme.success.opacity(0.35) }
        if isRecommended { return theme.primary.opacity(0.35) }
        return theme.appSubtleBorder
    }

    private var subscribeTitle: String {
        switch product.subscription?.subscriptionPeriod.unit {
        case "year": return String(localized: "Subscribe Annually")
        case "month": return String(localized: "Subscribe Monthly")
        default: return String(localized: "Subscribe")
        }
    }

    /// 订阅周期文案（「每月」「每 3 个月」）。
    private var periodLabel: String? {
        guard let period = product.subscription?.subscriptionPeriod else { return nil }

        switch period.unit {
        case "day":
            return period.value > 1 ? String(localized: "Every \(period.value) days") : String(localized: "Per day")
        case "week":
            return period.value > 1 ? String(localized: "Every \(period.value) weeks") : String(localized: "Per week")
        case "month":
            return period.value > 1 ? String(localized: "Every \(period.value) months") : String(localized: "Per month")
        case "year":
            return period.value > 1 ? String(localized: "Every \(period.value) years") : String(localized: "Per year")
        default:
            return nil
        }
    }
}

// MARK: - 订阅组区块

/// 订阅组区块：组内档位依次列出，并标出推荐档位。
struct StoreProductGroupSection: View {
    @LumiTheme private var theme

    let group: SubscriptionGroupDTO
    let isPurchased: (String) -> Bool
    let purchasingProductID: String?
    let onPurchase: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppUI.Spacing.sm) {
            Text(group.displayName)
                .font(AppUI.Typography.caption1)
                .fontWeight(.semibold)
                .foregroundStyle(theme.textSecondary)
                .textCase(.uppercase)

            VStack(spacing: AppUI.Spacing.sm) {
                ForEach(group.subscriptions) { product in
                    StoreProductCard(
                        product: product,
                        isPurchased: isPurchased(product.id),
                        isPurchasing: purchasingProductID == product.id,
                        isRecommended: recommendation.recommendedProductID == product.id,
                        savingsPercent: recommendation.recommendedProductID == product.id
                            ? recommendation.savingsPercent
                            : nil,
                        onPurchase: { onPurchase(product.id) }
                    )
                }
            }
        }
    }

    private var recommendation: StorePlanRecommendation {
        StorePlanPricing.recommendation(for: group.subscriptions)
    }
}

private extension SubscriptionGroupDTO {
    /// 组名：StoreKit 未给出显示名时回退为「订阅」，避免中文界面冒出组 ID。
    var displayName: String {
        name.isEmpty || name == id ? String(localized: "Subscription") : name
    }
}
