import LumiUI
import SwiftUI

// MARK: - 商店设置页

/// 商店设置页：订阅状态、版本权益、商品方案与恢复购买入口。
///
/// 与「通用」「外观」等设置页使用同一套 LumiUI 组件
/// （`AppSettingsContentScaffold` + `AppSettingSection` + `AppSettingRow`），
/// 侧栏、分组卡片与留白节奏与其他设置页一致。
///
/// ## 信息顺序
///
/// 先给状态（我现在是什么版本），再给差异（专业版多了什么），
/// 最后才是价格与方案。价格出现之前用户已经能判断值不值得买。
public struct StoreSettingsView: View {
    /// 用 `@ObservedObject` 订阅 ViewModel：商品加载完成改的是对象内的
    /// `@Published` 属性，只用 `@State` 存引用不会触发重绘。
    @ObservedObject private var viewModel: StoreViewModel

    public init(viewModel: StoreViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        StoreSettingsContent(viewModel: viewModel)
            .task {
                await viewModel.loadProducts()
            }
    }
}

// MARK: - 内容

private struct StoreSettingsContent: View {
    @LumiTheme private var theme

    @ObservedObject var viewModel: StoreViewModel

    @State private var isShowingRestore = false

    var body: some View {
        AppSettingsContentScaffold(maxContentWidth: nil) {
            VStack(alignment: .leading, spacing: AppUI.Spacing.lg) {
                subscriptionSection
                benefitsSection
                restoreSection
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sheet(isPresented: $isShowingRestore) {
            StoreRestoreView(
                state: viewModel.restoreState,
                error: viewModel.restoreError,
                onRestore: {
                    Task { await viewModel.restore() }
                },
                onReset: {
                    viewModel.resetRestoreState()
                }
            )
        }
    }

    // MARK: - 订阅信息

    /// 订阅信息：当前版本、状态与到期时间合并为一行。
    ///
    /// 旧实现把「当前方案 / 订阅状态 / 到期时间」拆成三行，同一件事说了
    /// 三遍。合并后一行读完，专业版用户在此直接进入系统订阅管理。
    private var subscriptionSection: some View {
        AppSettingSection(title: String(localized: "Subscription Info")) {
            AppSettingRow(
                title: String(localized: "Current Plan"),
                description: subscriptionDescription,
                icon: "star.fill"
            ) {
                HStack(spacing: AppUI.Spacing.sm) {
                    planBadge

                    if viewModel.isPro {
                        AppButton(
                            String(localized: "Manage Subscription"),
                            style: .secondary,
                            size: .small
                        ) {
                            StoreSubscriptionManagement.open()
                        }
                    }
                }
            }
        }
    }

    private var subscriptionDescription: String {
        guard viewModel.isPro else {
            return String(localized: "You are using the free plan")
        }
        if let expiresAt = viewModel.expiresAt {
            return String(
                format: String(localized: "Active until %@"),
                expiresAt.formatted(date: .abbreviated, time: .omitted)
            )
        }
        return String(localized: "Your subscription is active. Thank you for your support.")
    }

    private var planBadge: some View {
        HStack(spacing: 6) {
            Text(viewModel.tierDisplayName)
                .font(AppUI.Typography.footnote)
                .foregroundStyle(theme.textSecondary)

            Text(viewModel.isPro
                 ? String(localized: "Active")
                 : String(localized: "Free"))
                .font(AppUI.Typography.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(viewModel.isPro ? theme.success : theme.textSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule(style: .continuous)
                        .fill((viewModel.isPro ? theme.success : theme.textSecondary).opacity(0.14))
                )
        }
    }

    // MARK: - 权益与购买

    /// 权益矩阵、方案列表与订阅条款。
    ///
    /// 已订阅用户不再展示可购方案——重复叫卖既冗余，也容易让用户误以为
    /// 自己还没买。恢复入口保留在页面底部，用于换机找回权益。
    private var benefitsSection: some View {
        AppSettingSection(title: String(localized: "In-App Purchases")) {
            VStack(alignment: .leading, spacing: AppUI.Spacing.md) {
                StoreVersionComparisonView(isPro: viewModel.isPro)

                if !viewModel.isPro {
                    StoreProductListView(
                        state: viewModel.listState,
                        groups: viewModel.subscriptionGroups,
                        loadError: viewModel.loadError,
                        purchaseError: viewModel.purchaseError,
                        isPurchased: { viewModel.isPurchased($0) },
                        purchasingProductID: viewModel.purchasingProductID,
                        onPurchase: { productID in
                            Task { await viewModel.purchase(productID) }
                        },
                        onRetry: {
                            Task { await viewModel.loadProducts() }
                        }
                    )

                    if !viewModel.subscriptionGroups.isEmpty {
                        autoRenewDisclosure
                    }
                }

                StoreLegalLinksView()
            }
            .padding(.vertical, AppUI.Spacing.xs)
        }
    }

    /// 自动续订说明：App Store 审核要求订阅说明与实际扣费规则一致。
    private var autoRenewDisclosure: some View {
        Text(String(localized: "Subscriptions renew automatically unless canceled at least 24 hours before the end of the current period. You can manage or cancel your subscription anytime in your App Store account settings."))
            .font(AppUI.Typography.caption2)
            .foregroundStyle(theme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - 恢复购买

    /// 恢复购买入口。
    private var restoreSection: some View {
        AppSettingSection {
            AppSettingRow(
                title: String(localized: "Restore Purchases"),
                description: String(localized: "Recover purchases made on other devices"),
                icon: "arrow.clockwise"
            ) {
                AppButton(
                    String(localized: "Restore"),
                    systemImage: "arrow.clockwise",
                    style: .secondary,
                    size: .small
                ) {
                    isShowingRestore = true
                }
            }
        }
    }
}
