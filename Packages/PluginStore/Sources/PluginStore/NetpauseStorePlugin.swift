import Foundation
import KernelCore
import LumiPluginStore
import ProviderStore
import ProviderStoreKit
import SwiftUI

// MARK: - Netpause 商店插件

/// Netpause 的商店插件：共享商店插件的适配层。
///
/// 商店的逻辑与 UI 全部由 `LumiStorePlugin` 提供；本类型只做两件事：
/// 1. 以 Netpause 的配置挂载共享插件；
/// 2. 把 Netpause 的应用内契约 `StoreProviding` 桥接到共享插件，
///    让防火墙面板等旧消费方继续工作。
@MainActor
public final class NetpauseStorePlugin: SuperPlugin, StoreProviding {

    public let id = "store"
    public var order: Int { 40 }
    public var dependencies: [String] { [] }

    public let metadata = PluginMetadata(
        id: "store",
        name: "Store",
        description: String(localized: "StoreKit store: purchases, restore, subscriptions, and entitlement snapshots"),
        version: "1.0",
        policy: .enabledByDefault
    )

    /// 共享商店插件。
    private let shared: LumiStorePlugin

    /// 创建商店插件。
    ///
    /// - Parameter configuration: 商店装配参数；默认为 Netpause 的配置。
    public init(configuration: LumiStoreConfiguration = NetpauseStoreConfiguration.configuration) {
        self.shared = LumiStorePlugin(configuration: configuration)
    }

    // MARK: - SuperPlugin

    public func onBoot(kernel: KernelCoreContainer) throws {
        try shared.onBoot(kernel: kernel)
        try kernel.registerProvider(StoreProviding.self, self)
    }

    public func onEnable(kernel: KernelCoreContainer) async throws {
        try await shared.onEnable(kernel: kernel)
    }

    public func onDisable(kernel: KernelCoreContainer) async throws {
        try await shared.onDisable(kernel: kernel)
    }

    public func onShutdown(kernel: KernelCoreContainer) throws {
        try shared.onShutdown(kernel: kernel)
        kernel.unregisterProvider(StoreProviding.self)
    }

    // MARK: - StoreProviding

    public var entitlement: StoreEntitlementSnapshot {
        shared.sharedEntitlementProvider?.entitlement ?? .none
    }

    public func loadProducts() async throws -> [StoreProductSnapshot] {
        guard let viewModel = shared.storeViewModel else { return [] }

        await viewModel.loadProducts()
        if let error = viewModel.loadError {
            throw error
        }

        return viewModel.allProducts.map { product in
            StoreProductSnapshot(
                id: product.id,
                displayName: product.displayName,
                price: product.displayPrice,
                kind: product.isSubscription ? .autoRenewable : .nonConsumable,
                tier: product.tier,
                productDescription: product.productDescription
            )
        }
    }

    public func purchase(_ productID: String) async throws {
        guard let viewModel = shared.storeViewModel else { return }

        let succeeded = await viewModel.purchase(productID)
        if !succeeded, let error = viewModel.purchaseError {
            throw error
        }
    }

    public func restore() async throws {
        guard let viewModel = shared.storeViewModel else { return }

        await viewModel.restore()
        if viewModel.restoreState == .failed, let error = viewModel.restoreError {
            throw error
        }
    }

    public func observeEntitlement() -> AsyncStream<StoreEntitlementSnapshot> {
        AsyncStream { continuation in
            // 先推当前快照（订阅者立即可见），再订阅后续变更。
            continuation.yield(entitlement)

            guard let provider = shared.sharedEntitlementProvider else {
                continuation.finish()
                return
            }

            let box = EntitlementObserverBox()
            let task = Task { @MainActor in
                box.handle = provider.addObserver { _ in
                    continuation.yield(provider.entitlement)
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
                Task { @MainActor in box.cancel() }
            }
        }
    }
}

// MARK: - Observer Box

/// 监听句柄的持有盒。
///
/// `AsyncStream` 的 `onTermination` 是 `@Sendable` 的，而句柄是
/// `@MainActor` 隔离的类型；用一个主线程隔离的盒子持有它，清理动作
/// 再跳回主线程执行。
@MainActor
private final class EntitlementObserverBox {
    var handle: (any StoreEntitlementObserverHandle)?

    func cancel() {
        handle?.cancel()
        handle = nil
    }
}
