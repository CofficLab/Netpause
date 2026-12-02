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

    /// appId → 是否可管理；应用启停后整体失效（新装应用需要重新判定）。
    private var manageableCache: [String: Bool] = [:]
    private var workspaceTokens: [NSObjectProtocol] = []

    /// 使用共享容器初始化；启动后由插件调用 `prepare()`。
    public init(container: ModelContainer) {
        self.database = AppSettingDatabase(container: container)
        self.databaseURL = container.configurations.first?.url.path ?? "?"

        let center = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
        ] {
            workspaceTokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.manageableCache.removeAll(keepingCapacity: true)
                }
            })
        }
    }

    // MARK: - 可管理判定

    /// 是否为用户可管理的应用。
    ///
    /// 系统核心进程（如 com.apple.apsd 这类守护进程、程序坞/控制中心等
    /// 系统后台代理）不属于用户认知里的「应用」；禁止它们会让系统网络、
    /// 推送、iCloud 等功能异常。第三方后台进程保持可管理，避免误伤。
    public func isManageable(_ appId: String) -> Bool {
        let key = Self.canonical(appId)
        guard !key.isEmpty else { return false }
        if let cached = manageableCache[key] { return cached }
        let value = Self.liveManageable(key)
        manageableCache[key] = value
        return value
    }

    private static func liveManageable(_ id: String) -> Bool {
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == id }) {
            return app.activationPolicy == .regular || isUserLocation(app.bundleURL)
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            return !isSystemServiceLocation(url)
        }
        return !isSystemProcessIdentifier(id)
    }

    /// 系统服务位置：LS 能解析但位于系统框架或开发者目录的组件（如
    /// `identityservicesd`、CoreSimulator 辅助服务）不属于用户应用；
    /// `/System/Applications` 下是面向用户的系统应用，不算系统服务。
    static func isSystemServiceLocation(_ url: URL?) -> Bool {
        guard let path = url?.path else { return false }
        if path.hasPrefix("/System/Applications/") { return false }
        return path.hasPrefix("/System/")
            || path.hasPrefix("/usr/")
            || path.hasPrefix("/Library/Apple/")
            || path.hasPrefix("/Library/Developer/")
    }

    /// LaunchServices 查不到应用实体时的兜底归类：`com.apple.*` 或无点
    /// 代码标识（如 `netbiosd`、`ssh` 这类只有签名标识、没有 Bundle 的进程）
    /// 视为系统进程。用户应用会先被运行表/LS 命中，不会走到这里。
    static func isSystemProcessIdentifier(_ id: String) -> Bool {
        id.hasPrefix("com.apple.") || !id.contains(".")
    }

    /// 位于系统路径内的后台代理（含系统内置）不算用户应用；
    /// `/Applications`、`~/Applications` 等第三方位置的应用可管理。
    private static func isUserLocation(_ url: URL?) -> Bool {
        guard let path = url?.path else { return true }
        return !(path.hasPrefix("/System/") || path.hasPrefix("/usr/") || path.hasPrefix("/Library/Apple/"))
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
        try await prepare(
            owners: NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier),
            canManage: { self.isManageable($0) }
        )
    }

    /// - Parameters:
    ///   - owners: 用于把辅助进程规则折算到所属应用的运行中应用 id。
    ///   - canManage: 可管理判定；不可管理进程的规则不进入缓存（决策侧强制放行）。
    func prepare(owners: [String], canManage: (String) -> Bool = { _ in true }) async throws {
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

        // 系统核心进程的规则永远不会生效（决策侧强制放行），不进入缓存：
        // 列表与「已禁止」计数因此都不会再出现这些不可管理的进程。
        // 磁盘行保留，避免误删用户数据。
        let unmanaged = folded.keys.filter { !canManage($0) }
        for key in unmanaged {
            folded.removeValue(forKey: key)
            absorbedBy.remove(key)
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
        if !unmanaged.isEmpty {
            logger.notice("规则忽略（系统进程不可拦截）：\(unmanaged.sorted().joined(separator: ","), privacy: .public)")
        }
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