import Foundation
import ProviderStore

// MARK: - Netpause 商品表

/// Netpause 的商品表：商品 ID → 订阅档位。
///
/// 商品 ID 属于 Netpause 商店后台的配置，共享层只定义映射的形状
/// （`StoreProductCatalog`），由本类型提供具体取值。
public struct NetpauseStoreCatalog: StoreProductCatalog {
    public let productTiers: [String: StoreTier]

    public init(productTiers: [String: StoreTier]) {
        self.productTiers = productTiers
    }

    /// 商品表本体。
    public static let shared = NetpauseStoreCatalog(productTiers: [
        // Consumables
        "consumable.fuel.octane87": .none,
        "consumable.fuel.octane89": .none,
        "consumable.fuel.octane91": .none,

        // Non-consumables
        "nonconsumable.car": .none,
        "nonconsumable.utilityvehicle": .none,
        "nonconsumable.racecar": .none,

        // subscription
        "com.coffic.netto.monthly": .pro,
        "com.coffic.netto.annual": .pro,
    ])
}
