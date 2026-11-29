import Foundation
import ProviderStore
import Testing
@testable import PluginStore

/// Netpause 商店装配参数的测试。
@Suite("Netpause 商店装配")
struct NetpauseStoreConfigurationTests {

    @Test("只请求授予权益的商品")
    func requestsOnlyEntitledProducts() {
        let commerce = NetpauseStoreConfiguration.configuration.commerce

        #expect(commerce.productIDs == ["com.coffic.netto.annual", "com.coffic.netto.monthly"])
        #expect(!commerce.productIDs.contains("nonconsumable.car"))
    }

    @Test("订阅商品映射到 Pro 档")
    func subscriptionProductsMapToPro() {
        let commerce = NetpauseStoreConfiguration.configuration.commerce

        for id in commerce.productIDs {
            #expect(commerce.catalog.tier(for: id) == .pro)
        }
    }

    @Test("样例商品不授予权益")
    func samplesGrantNoTier() {
        #expect(NetpauseStoreCatalog.shared.tier(for: "nonconsumable.car") == .none)
        #expect(NetpauseStoreCatalog.shared.tier(for: "consumable.fuel.octane87") == .none)
    }

    @Test("插件身份与设置入口保持稳定")
    func pluginIdentity() {
        let configuration = NetpauseStoreConfiguration.configuration

        #expect(configuration.identity.pluginID == "store")
        #expect(configuration.identity.pluginOrder == 40)
        #expect(configuration.settingsEntry.id == "store")
        #expect(configuration.settingsEntry.systemImage == "storefront")
        #expect(configuration.presentation.featureRows.count == 3)
        #expect(configuration.presentation.mountPurchaseOverlay)
    }
}
