import Foundation
import StoreKit

#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

/// 打开系统的订阅管理界面。
///
/// StoreKit 只在 iOS 提供 `showManageSubscriptions(in:)`；macOS 没有对应
/// API，只能打开 App Store 账户页的订阅区。两平台都交给系统处理，
/// 应用内不复制支付信息。
enum StoreSubscriptionManagement {
    static let appStoreSubscriptionsURL = URL(string: "https://apps.apple.com/account/subscriptions")!

    @MainActor
    static func open() {
        #if os(iOS)
        if let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) {
            Task {
                try? await AppStore.showManageSubscriptions(in: scene)
            }
        } else {
            UIApplication.shared.open(appStoreSubscriptionsURL)
        }
        #else
        NSWorkspace.shared.open(appStoreSubscriptionsURL)
        #endif
    }
}
