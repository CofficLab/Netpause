import AppKit
import Foundation
import ProviderAppSettings

/// 运行中应用的标识归属解析：把 XPC 辅助进程折叠到所属应用。
///
/// 审计令牌给出真正发起连接的进程（如 Safari 的 PasswordBreachAgent），
/// 但用户只认「Safari」：决策、事件与网速都经这里归一，界面上同一应用
/// 只出现一行。结果按原始 id 缓存，应用启停时整体失效。
///
/// 线程/actor：`@MainActor`（NSWorkspace 与通知回调都在主线程）。
@MainActor
final class AppOwnerResolver {
    static let shared = AppOwnerResolver(registry: .shared)

    private let registry: AppMembershipRegistry?
    private var owners: [String]
    private var cache: [String: String] = [:]
    private var tokens: [NSObjectProtocol] = []

    init(
        owners: [String]? = nil,
        observesWorkspace: Bool = true,
        registry: AppMembershipRegistry? = nil
    ) {
        self.owners = owners ?? Self.runningOwners()
        self.registry = registry
        guard observesWorkspace else { return }

        let center = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
        ] {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.refresh()
                }
            })
        }
    }

    /// 归属到运行中的应用；无匹配时只做点前缀归一。
    func canonical(_ appId: String) -> String {
        if let cached = cache[appId] { return cached }
        let resolved = AppIdentity.owner(of: appId, among: owners)
        registry?.record(rawId: appId, owner: resolved)
        cache[appId] = resolved
        return resolved
    }

    private func refresh() {
        owners = Self.runningOwners()
        cache.removeAll(keepingCapacity: true)
    }

    private static func runningOwners() -> [String] {
        NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
    }
}
