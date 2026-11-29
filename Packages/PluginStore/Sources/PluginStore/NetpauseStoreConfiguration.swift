import Foundation
import LumiPluginStore

// MARK: - Netpause 商店装配

/// Netpause 的商店参数：商品表、功能清单与插件身份。
///
/// 商店的逻辑与 UI 全部来自共享的 `LumiPluginStore`；这里只提供 Netpause
/// 自己的取值。
public enum NetpauseStoreConfiguration {

    /// 商店装配参数。
    public static var configuration: LumiStoreConfiguration {
        LumiStoreConfiguration(
            // 保持插件 id 为 `store`：内核的启用状态按 id 持久化，
            // 改 id 会让老用户的启用状态失效。
            identity: .init(
                pluginID: "store",
                pluginOrder: 40,
                pluginName: localized("Store"),
                pluginDescription: localized("StoreKit store: purchases, restore, subscriptions, and entitlement snapshots")
            ),
            settingsEntry: .init(
                title: localized("Store"),
                systemImage: "storefront",
                order: 30
            ),
            commerce: .init(
                catalog: NetpauseStoreCatalog.shared,
                // 只请求授予权益的商品：样例商品在 App Store 后台不存在。
                productIDs: NetpauseStoreCatalog.shared.subscriptionProductIds,
                entitlementStorageKey: "store.purchase",
                lastCheckedAtStorageKey: "store.lastCheckedAt"
            ),
            presentation: .init(
                featureRows: featureRows,
                legal: .coffic
            )
        )
    }

    // MARK: - Feature Rows

    private static var featureRows: [LumiStoreFeatureRow] {
        [
            LumiStoreFeatureRow(
                id: "per-app-control",
                title: localized("Per-app network control"),
                free: .check,
                pro: .check
            ),
            LumiStoreFeatureRow(
                id: "blocked-apps",
                title: localized("Apps you can block"),
                free: .text(String(format: localized("Up to %d"), 5)),
                pro: .text(localized("Unlimited"))
            ),
            LumiStoreFeatureRow(
                id: "support",
                title: localized("Support ongoing development"),
                free: .none,
                pro: .check
            ),
        ]
    }

    private static func localized(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), bundle: .module)
    }
}
