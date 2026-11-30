import AppKit
import Foundation
import OSLog
import ProviderAppSettings
import ProviderPersistence
import SwiftData

/// 应用设置存储 —— `AppSettingsProviding` 实现。
///
/// 规则是网络过滤热路径的输入（扩展每建立一条连接都会请求一次决策），
/// 因此启动时把全部规则载入内存：`shouldAllow` / `shouldAllowSync` /
/// `deniedApps` / 计数都是纯内存 O(1) 查询，决策路径不创建 `ModelContext`。
/// 写入仍走后台数据库，成功后更新缓存并广播。
///
/// 线程/actor：`@MainActor`（缓存与广播）；SwiftData 由 `AppSettingDatabase`
/// 在专用串行队列上执行。
@MainActor
public final class AppSettingsStore: AppSettingsProviding {
    private let database: AppSettingDatabase
    private let databaseURL: String
    private let logger = Logger(
        subsystem: "com.yueyi.Netpause.PluginAppSettings",
        category: "store"
    )

    /// appId → allowed；缺失即「无规则，默认允许」。
    private var rules: [String: Bool] = [:]
    private var isPrepared = false
    private var changeContinuations: [UUID: AsyncStream<AppSettingsChange>.Continuation] = [:]

    /// 使用共享容器初始化；启动后由插件调用 `prepare()`。
    public init(container: ModelContainer) {
        self.database = AppSettingDatabase(container: container)
        self.databaseURL = container.configurations.first?.url.path ?? "?"
    }

    /// 规则键归一化：`.com.apple.X` 与 `com.apple.X` 视为同一应用。
    ///
    /// 旧版本扩展只能拿 iOS-only 的 `sourceAppIdentifier`，系统进程与部分
    /// XPC 流会落到点前缀键；改成审计令牌解析后同一应用不再带点。载入与
    /// 查询两侧都必须归一，否则用户之前设置的规则会静默失效。
    private static func canonical(_ appId: String) -> String {
        appId.hasPrefix(".") ? String(appId.dropFirst()) : appId
    }

    /// 旧版本可能落库的点前缀键。
    private static func legacy(_ canonical: String) -> String {
        "." + canonical
    }

    /// 载入全部规则到内存。插件在 onReady 阶段等待完成后才允许开始决策。
    public func prepare() async throws {
        try await prepare(owners: NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }

    /// - Parameter owners: 用于把辅助进程规则折算到所属应用的运行中应用 id。
    func prepare(owners: [String]) async throws {
        logger.debug("规则库路径 \(self.databaseURL, privacy: .public)")
        let snapshots = try await database.fetchAll()
        var next: [String: Bool] = [:]
        next.reserveCapacity(snapshots.count)
        // 两轮载入：规范键（无点前缀）优先，点前缀旧键只在缺行时补位；
        // 同一应用两种键并存时以规范键为准。
        for snapshot in snapshots where !snapshot.appId.hasPrefix(".") {
            next[snapshot.appId] = snapshot.allowed
        }
        for snapshot in snapshots where snapshot.appId.hasPrefix(".") {
            let key = Self.canonical(snapshot.appId)
            if next[key] == nil {
                next[key] = snapshot.allowed
            }
        }

        // 辅助进程键折算到所属应用：旧版本按进程 id 存下的规则
        // （如 com.apple.Safari.SafeBrowsing）必须能匹配折叠后的决策 id。
        var folded: [String: Bool] = [:]
        var absorbedBy: Set<String> = []
        for (key, allowed) in next {
            let owner = AppIdentity.owner(of: key, among: owners)
            // 同一应用的多条规则合并：任一拒绝即拒绝。
            folded[owner] = (folded[owner] ?? true) && allowed
            if owner != key {
                absorbedBy.insert(owner)
            }
        }

        rules = folded
        isPrepared = true

        for owner in absorbedBy.sorted() {
            let absorbed = next.keys.filter { $0 != owner && AppIdentity.owner(of: $0, among: owners) == owner }
            for legacyKey in absorbed {
                try? await database.delete(id: legacyKey)
            }
            try? await database.upsert(id: owner, allowed: folded[owner] ?? false)
            logger.notice("规则迁移 \(absorbed.sorted().joined(separator: ","), privacy: .public) -> \(owner, privacy: .public)")
        }

        let denied = folded.filter { !$0.value }.count
        logger.notice("规则载入 \(folded.count) 条（拒绝 \(denied) 条）：\(folded.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: ","), privacy: .public)")
    }

    // MARK: - 查询（纯内存）

    public func fetchAll() async throws -> [AppSettingSnapshot] {
        rules
            .map { AppSettingSnapshot(appId: $0.key, allowed: $0.value) }
            .sorted { $0.appId < $1.appId }
    }

    public func find(_ appId: String) async throws -> AppSettingSnapshot? {
        let key = Self.canonical(appId)
        return rules[key].map { AppSettingSnapshot(appId: key, allowed: $0) }
    }

    public func deniedApps() async throws -> [AppSettingSnapshot] {
        rules
            .filter { !$0.value }
            .map { AppSettingSnapshot(appId: $0.key, allowed: false) }
            .sorted { $0.appId < $1.appId }
    }

    public func deniedAppsCount() async throws -> Int {
        rules.values.reduce(into: 0) { count, allowed in
            if !allowed { count += 1 }
        }
    }

    public func shouldAllow(_ appId: String) async -> Bool {
        rules[Self.canonical(appId)] ?? true
    }

    public func shouldAllowSync(_ appId: String) -> Bool {
        guard isPrepared else {
            logger.error("规则缓存尚未载入，决策回落到默认允许")
            return true
        }
        return rules[Self.canonical(appId)] ?? true
    }

    // MARK: - 写入（后台持久化 + 缓存同步）

    public func setAllow(_ appId: String) async throws {
        let key = Self.canonical(appId)
        try await database.upsert(id: key, allowed: true)
        rules[key] = true
        logger.notice("规则写入 \(key, privacy: .public) allow=true")
        notify(.didAllow(appId: appId))
    }

    public func setDeny(_ appId: String) async throws {
        let key = Self.canonical(appId)
        try await database.upsert(id: key, allowed: false)
        rules[key] = false
        logger.notice("规则写入 \(key, privacy: .public) allow=false")
        notify(.didDeny(appId: appId))
    }

    public func delete(_ appId: String) async throws {
        let key = Self.canonical(appId)
        // 旧点前缀行一并删除，否则重启载入时规则会「复活」。
        try await database.delete(id: key)
        try await database.delete(id: Self.legacy(key))
        rules[key] = nil
        // 规则被删除后等价于「允许」，观察者必须同步刷新。
        notify(.didAllow(appId: appId))
    }

    // MARK: - 观察

    public func observeChanges() -> AsyncStream<AppSettingsChange> {
        let id = UUID()
        return AsyncStream(bufferingPolicy: .bufferingNewest(16)) { continuation in
            changeContinuations[id] = continuation
            continuation.onTermination = { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.changeContinuations[id] = nil
                }
            }
        }
    }

    private func notify(_ change: AppSettingsChange) {
        changeContinuations.values.forEach { $0.yield(change) }
    }
}