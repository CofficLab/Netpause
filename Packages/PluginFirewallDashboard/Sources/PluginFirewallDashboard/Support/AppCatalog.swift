import AppKit
import Observation
import ProviderAppSettings
import SwiftUI

/// 应用解析能力：列表模型只依赖这一层，测试可注入替身。
@MainActor
protocol AppResolving: AnyObject {
    func app(for id: String) -> SmartApp
    func icon(for id: String) -> NSImage?
    /// 把辅助进程标识折叠到所属应用；测试替身直接原样返回。
    func canonicalId(for id: String) -> String
    /// 应用集合变化（启动/退出）；订阅时立即推送一次当前版本。
    func observeChanges() -> AsyncStream<Void>
}

extension AppResolving {
    func canonicalId(for id: String) -> String { id }
}

private struct AppCatalogEnvironmentKey: EnvironmentKey {
    static let defaultValue: AppCatalog? = nil
}

extension EnvironmentValues {
    /// 由界面根视图注入的应用目录；缺失时图标回退默认图标。
    var appCatalog: AppCatalog? {
        get { self[AppCatalogEnvironmentKey.self] }
        set { self[AppCatalogEnvironmentKey.self] = newValue }
    }
}

/// 运行中应用与图标的进程级缓存。
///
/// `NSWorkspace.runningApplications` 扫描与 `NSRunningApplication.icon` 获取
/// 都在主线程执行；应用列表每次重绘都重新解析，会把「悬停」这类交互拖成
/// 秒级卡顿。这里只在启动/退出通知驱动下重建字典，视图侧退化为 O(1) 查表。
@MainActor
@Observable
final class AppCatalog: AppResolving {
    /// 目录版本号；应用启动/退出后递增。
    private(set) var revision = 0

    private var knownSystemApps: [String: SmartApp]
    private var runningByID: [String: NSRunningApplication] = [:]
    private var appsByID: [String: SmartApp] = [:]
    private var iconsByID: [String: NSImage] = [:]
    private var missingIconIDs: Set<String> = []
    private var changeContinuations: [UUID: AsyncStream<Void>.Continuation] = [:]

    init(systemApps: [SmartApp] = SmartApp.allSystemApps) {
        self.knownSystemApps = Dictionary(
            systemApps.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        rebuildRunningApplications()

        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            // 启动可能是升级后的新版本，丢弃旧图标以便重新读取。
            let launched = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleID = launched?.bundleIdentifier
            MainActor.assumeIsolated {
                self?.invalidateRunningApplications(refreshingIconFor: bundleID)
            }
        }
        center.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.invalidateRunningApplications()
            }
        }
    }

    // MARK: - 查询

    /// 解析应用信息；同一 id 只解析一次，应用启停时整体失效。
    func app(for id: String) -> SmartApp {
        if let cached = appsByID[id] { return cached }

        let app: SmartApp
        if let running = runningApplication(for: id) {
            app = SmartApp(
                id: id,
                name: running.localizedName ?? "",
                isProxy: SmartApp.isProxyApp(running),
                bundleURL: running.bundleURL
            )
        } else if let system = knownSystemApps[id] ?? SmartApp.getSystemApp(id) {
            app = system
        } else if let installed = Self.installedApp(id) {
            app = installed
        } else {
            app = SmartApp.unknownApp(id)
        }
        appsByID[id] = app
        return app
    }

    /// 运行中应用作为归属表，把 XPC 辅助进程折叠到所属应用。
    ///
    /// 与决策路径（`AppOwnerResolver`）同一规则，界面因此只出现一行。
    func canonicalId(for id: String) -> String {
        AppIdentity.owner(of: id, among: runningByID.keys)
    }

    /// 应用图标：优先取运行中进程，未运行时回退到已安装 bundle 的图标，
    /// 因此应用退出后仍能显示真实图标；一次解析后进入缓存。
    func icon(for id: String) -> NSImage? {
        if let icon = iconsByID[id] { return icon }
        if missingIconIDs.contains(id) { return nil }
        guard let icon = runningApplication(for: id)?.icon ?? Self.installedIcon(for: id) else {
            missingIconIDs.insert(id)
            return nil
        }
        iconsByID[id] = icon
        return icon
    }

    /// 应用集合变化（启动/退出）通知；订阅时立即推送一次当前版本。
    func observeChanges() -> AsyncStream<Void> {
        let id = UUID()
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            changeContinuations[id] = continuation
            continuation.yield()
            continuation.onTermination = { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.changeContinuations[id] = nil
                }
            }
        }
    }

    // MARK: - 失效

    /// 应用启停后重建运行态；已解析的图标保留，只有刚启动的应用需要重新读取。
    private func invalidateRunningApplications(refreshingIconFor bundleID: String? = nil) {
        rebuildRunningApplications()
        appsByID.removeAll(keepingCapacity: true)
        missingIconIDs.removeAll(keepingCapacity: true)
        if let bundleID {
            iconsByID[bundleID] = nil
        }
        revision += 1
        changeContinuations.values.forEach { $0.yield() }
    }

    /// 已安装应用的图标，从 bundle 读取；应用未运行时唯一来源。
    private static func installedIcon(for id: String) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
            return nil
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    private func rebuildRunningApplications() {
        var next: [String: NSRunningApplication] = [:]
        for app in NSWorkspace.shared.runningApplications {
            guard let bundleID = app.bundleIdentifier, next[bundleID] == nil else { continue }
            next[bundleID] = app
        }
        runningByID = next
    }

    /// 已安装但未运行的应用：让退出后仍在会话里的应用保持真实名称，
    /// 避免「被禁止过、退出后显示未知、无法恢复」。
    private static func installedApp(_ id: String) -> SmartApp? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id),
              let bundle = Bundle(url: url) else { return nil }
        let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent
        return SmartApp(id: id, name: name, bundleURL: url)
    }

    /// 精确保留旧 `SmartApp.getApp(_:)` 语义：先全等匹配，再允许
    /// 事件里的扩展 id（如 `com.foo.helper`）命中其主进程。
    private func runningApplication(for id: String) -> NSRunningApplication? {
        if let exact = runningByID[id] { return exact }
        for (bundleID, app) in runningByID where id.contains(bundleID) {
            return app
        }
        return nil
    }
}