import Foundation
import KernelCore
import PluginPersistence
import ProviderAppSettings
import SwiftData
import XCTest
@testable import PluginAppSettings

/// AppSettings 存储测试：CRUD、决策、计数、变更流、插件装配与缺依赖失败。
@MainActor
final class AppSettingsStoreTests: XCTestCase {

    private func makeStore() async throws -> (AppSettingsStore, ModelContainer) {
        let container = try PersistenceContainers.inMemoryAppSettings()
        let store = AppSettingsStore(container: container)
        // 测试用假 id：跳过真实系统的可管理判定，保持用例确定性。
        try await store.prepare(owners: [])
        return (store, container)
    }

    func testUpsertCreatesAndUpdates() async throws {
        let (store, _) = try await makeStore()
        try await store.setDeny("com.example")
        var snapshot = try await store.find("com.example")
        XCTAssertEqual(snapshot?.allowed, false)

        try await store.setAllow("com.example")
        snapshot = try await store.find("com.example")
        XCTAssertEqual(snapshot?.allowed, true)
    }

    func testShouldAllowDefaultsToTrueWhenNoRule() async throws {
        let (store, _) = try await makeStore()
        let allowed = await store.shouldAllow("unknown.app")
        XCTAssertTrue(allowed)
        XCTAssertTrue(store.shouldAllowSync("unknown.app"))
    }

    func testShouldAllowRespectsRule() async throws {
        let (store, _) = try await makeStore()
        try await store.setDeny("blocked.app")
        let allowed = await store.shouldAllow("blocked.app")
        XCTAssertFalse(allowed)
        XCTAssertFalse(store.shouldAllowSync("blocked.app"))
    }

    func testDeniedAppsAndCount() async throws {
        let (store, _) = try await makeStore()
        try await store.setDeny("a")
        try await store.setAllow("b")
        try await store.setDeny("c")

        let denied = try await store.deniedApps()
        XCTAssertEqual(Set(denied.map(\.appId)), ["a", "c"])
        let deniedCount = try await store.deniedAppsCount()
        XCTAssertEqual(deniedCount, 2)
        let all = try await store.fetchAll()
        XCTAssertEqual(Set(all.map(\.appId)), ["a", "b", "c"])
    }

    /// 旧版本按辅助进程 id 落库的规则在载入时折算到所属应用：
    /// 决策按折叠后的 id 查询，库里的规则也必须跟着迁移。
    func testPrepareFoldsHelperRulesIntoOwnerApp() async throws {
        let container = try PersistenceContainers.inMemoryAppSettings()
        let database = AppSettingDatabase(container: container)
        try await database.upsert(id: "com.apple.Safari.SafeBrowsing", allowed: false)
        try await database.upsert(id: "com.apple.Safari.SearchHelper", allowed: true)

        let store = AppSettingsStore(container: container)
        try await store.prepare(owners: ["com.apple.Safari"])

        // 任一辅助进程被拒绝，所属应用即拒绝。
        XCTAssertFalse(store.shouldAllowSync("com.apple.Safari"))

        let rows = try await database.fetchAll()
        XCTAssertEqual(rows.map(\.appId), ["com.apple.Safari"])
        XCTAssertEqual(rows.first?.allowed, false)

        // 重启后（辅助进程未运行）规则仍是折叠后的规范键。
        let reader = AppSettingsStore(container: container)
        try await reader.prepare(owners: [])
        XCTAssertFalse(reader.shouldAllowSync("com.apple.Safari"))
    }

    /// 系统核心进程（守护进程等）不可管理：旧规则不进入缓存（决策放行、
    /// 计数与列表都不再出现），但磁盘行保留，不做破坏性清理。
    func testPrepareSkipsUnmanageableRulesInMemory() async throws {
        let container = try PersistenceContainers.inMemoryAppSettings()
        let database = AppSettingDatabase(container: container)
        try await database.upsert(id: "com.apple.apsd", allowed: false)
        try await database.upsert(id: "com.example.app", allowed: false)

        let store = AppSettingsStore(container: container)
        try await store.prepare(owners: [], canManage: { $0 != "com.apple.apsd" })

        XCTAssertTrue(store.shouldAllowSync("com.apple.apsd"))
        XCTAssertFalse(store.shouldAllowSync("com.example.app"))

        let deniedCount = try await store.deniedAppsCount()
        XCTAssertEqual(deniedCount, 1)
        let rows = try await database.fetchAll()
        XCTAssertEqual(Set(rows.map(\.appId)), ["com.apple.apsd", "com.example.app"])
    }

    /// 系统进程标识：Apple 自带守护进程与无点代码标识归类为系统进程；
    /// 第三方后台进程保持可管理，避免误伤已有规则。
    func testSystemProcessIdentifierClassification() {
        XCTAssertTrue(AppSettingsStore.isSystemProcessIdentifier("com.apple.apsd"))
        XCTAssertTrue(AppSettingsStore.isSystemProcessIdentifier("com.apple.cloudd"))
        XCTAssertTrue(AppSettingsStore.isSystemProcessIdentifier("netbiosd"))
        XCTAssertFalse(AppSettingsStore.isSystemProcessIdentifier("com.bot.pc.doubao.browser.helper"))
        XCTAssertFalse(AppSettingsStore.isSystemProcessIdentifier("com.google.keystone.daemon"))
    }

    /// LS 能解析的系统服务组件不算用户应用；系统自带面向用户的应用不受影响。
    func testSystemServiceLocationClassification() {
        XCTAssertFalse(AppSettingsStore.isSystemServiceLocation(nil))
        XCTAssertFalse(AppSettingsStore.isSystemServiceLocation(URL(fileURLWithPath: "/Applications/DingTalk.app")))
        XCTAssertFalse(AppSettingsStore.isSystemServiceLocation(URL(fileURLWithPath: "/System/Applications/Mail.app")))
        XCTAssertTrue(AppSettingsStore.isSystemServiceLocation(
            URL(fileURLWithPath: "/System/Library/PrivateFrameworks/IDS.framework/identityservicesd.app")
        ))
        XCTAssertTrue(AppSettingsStore.isSystemServiceLocation(
            URL(fileURLWithPath: "/Library/Developer/PrivateFrameworks/CoreSimulator.framework/Versions/A/XPCServices/SimulatorTrampoline.xpc")
        ))
    }

    func testDeleteRemovesRule() async throws {
        let (store, _) = try await makeStore()
        try await store.setDeny("x")
        try await store.delete("x")
        let removed = try await store.find("x")
        XCTAssertNil(removed)
        let allowed = await store.shouldAllow("x")
        XCTAssertTrue(allowed)
    }

    func testPrepareHydratesRulesFromDisk() async throws {
        let container = try PersistenceContainers.inMemoryAppSettings()
        let writer = AppSettingsStore(container: container)
        try await writer.prepare(owners: [])
        try await writer.setDeny("blocked.app")

        // 新实例模拟应用重启：prepare() 之后决策必须立刻命中规则。
        let reader = AppSettingsStore(container: container)
        try await reader.prepare(owners: [])
        XCTAssertFalse(reader.shouldAllowSync("blocked.app"))
        XCTAssertTrue(reader.shouldAllowSync("unknown.app"))
    }

    /// 旧版本落库的点前缀规则在载入时归一：新归属下同一应用不再带点，
    /// 决策、查询、写入都必须命中同一规则；删除要连旧行一起清掉。
    func testCanonicalRuleKeysUnifyDotPrefixedIds() async throws {
        let container = try PersistenceContainers.inMemoryAppSettings()
        let database = AppSettingDatabase(container: container)
        try await database.upsert(id: ".com.apple.legacy", allowed: false)

        let store = AppSettingsStore(container: container)
        try await store.prepare(owners: [])
        XCTAssertFalse(store.shouldAllowSync("com.apple.legacy"))
        XCTAssertFalse(store.shouldAllowSync(".com.apple.legacy"))
        let snapshot = try await store.find(".com.apple.legacy")
        XCTAssertEqual(snapshot, AppSettingSnapshot(appId: "com.apple.legacy", allowed: false))

        // 写入统一落规范键；旧点前缀行保持原样，由载入优先级保证规范键生效。
        try await store.setDeny(".com.apple.WebKit.Networking")
        let rows = try await database.fetchAll()
        XCTAssertEqual(Set(rows.map(\.appId)), [".com.apple.legacy", "com.apple.WebKit.Networking"])

        // 只删规范键会让旧点前缀行在下次载入时「复活」。
        try await store.delete(".com.apple.legacy")
        let remaining = try await database.fetchAll()
        XCTAssertEqual(remaining.map(\.appId), ["com.apple.WebKit.Networking"])
    }

    /// 同一应用两种键并存时以规范键（无点）为准。
    func testCanonicalRuleWinsOverLegacyDotRow() async throws {
        let container = try PersistenceContainers.inMemoryAppSettings()
        let database = AppSettingDatabase(container: container)
        try await database.upsert(id: ".com.apple.Safari", allowed: true)
        try await database.upsert(id: "com.apple.Safari", allowed: false)

        let store = AppSettingsStore(container: container)
        try await store.prepare(owners: [])
        XCTAssertFalse(store.shouldAllowSync("com.apple.Safari"))
        XCTAssertFalse(store.shouldAllowSync(".com.apple.Safari"))
    }

    func testChangeStreamEmitsAllowDeny() async throws {
        let (store, _) = try await makeStore()
        let task = Task {
            var changes: [AppSettingsChange] = []
            for await change in store.observeChanges() {
                changes.append(change)
                if changes.count == 2 { return changes }
            }
            return changes
        }
        try? await Task.sleep(for: .milliseconds(100))
        try await store.setDeny("a")
        try await store.setAllow("a")
        let received = await task.value
        XCTAssertEqual(received, [.didDeny(appId: "a"), .didAllow(appId: "a")])
    }

    func testMultipleObserversAllReceiveChanges() async throws {
        let (store, _) = try await makeStore()
        let first = Task { await self.firstChange(in: store.observeChanges()) }
        let second = Task { await self.firstChange(in: store.observeChanges()) }
        try? await Task.sleep(for: .milliseconds(100))
        try await store.setDeny("a")
        let firstChange = await first.value
        let secondChange = await second.value
        // 多个订阅者必须同时收到变更：新订阅不能顶掉旧订阅。
        XCTAssertEqual(firstChange, .didDeny(appId: "a"))
        XCTAssertEqual(secondChange, .didDeny(appId: "a"))
    }

    /// 未 prepared 时同步决策回落到默认允许：即使缓存里已有规则也不生效。
    ///
    /// setDeny 会同步更新缓存，但 `isPrepared` 守卫保证扩展在规则载入
    /// 完成前不会基于半途状态做拒绝决策。
    func testShouldAllowSyncFallsBackToAllowBeforePrepare() async throws {
        let container = try PersistenceContainers.inMemoryAppSettings()
        let store = AppSettingsStore(container: container)
        try await store.setDeny("blocked.app")

        let asyncAllowed = await store.shouldAllow("blocked.app")
        XCTAssertFalse(asyncAllowed, "异步决策读缓存：规则已生效")
        XCTAssertTrue(store.shouldAllowSync("blocked.app"), "同步决策未 prepared 前回落默认允许")

        try await store.prepare(owners: [])
        XCTAssertFalse(store.shouldAllowSync("blocked.app"), "prepared 后同步决策命中规则")
    }

    /// 订阅取消后清理续流：旧订阅不再收到变更，新订阅不受影响。
    func testCancelledObserverStopsReceivingChanges() async throws {
        let (store, _) = try await makeStore()
        let task = Task { await self.firstChange(in: store.observeChanges()) }
        try? await Task.sleep(for: .milliseconds(100))
        task.cancel()
        try? await Task.sleep(for: .milliseconds(100))

        // 旧订阅已终止：新变更不应挂起或泄漏；新订阅者正常收到。
        let replacement = Task { await self.firstChange(in: store.observeChanges()) }
        try? await Task.sleep(for: .milliseconds(100))
        try await store.setDeny("late.app")
        let change = await replacement.value
        XCTAssertEqual(change, .didDeny(appId: "late.app"))
    }

    /// 等待变更流的首个事件（超时返回 nil，避免用例挂死）。
    private func firstChange(
        in stream: AsyncStream<AppSettingsChange>,
        timeout: Duration = .seconds(3)
    ) async -> AppSettingsChange? {
        await withTaskGroup(of: AppSettingsChange?.self) { group in
            group.addTask {
                for await change in stream {
                    return change
                }
                return nil
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let result = await group.next() ?? nil
            group.cancelAll()
            return result
        }
    }

    func testPluginRegistersProvider() async throws {
        let kernel = KernelCoreContainer()
        // 注入内存容器：生产模式会从 StorageProviding 解析插件目录并写盘。
        let persistence = PersistencePlugin(
            eventStoreContainer: try PersistenceContainers.inMemoryEventStore(),
            appSettingsContainer: try PersistenceContainers.inMemoryAppSettings()
        )
        try await kernel.startAsync(plugins: [persistence, PluginAppSettings()])
        XCTAssertNotNil(kernel.resolveProvider(AppSettingsProviding.self))
        let store = kernel.resolveProvider(AppSettingsProviding.self)
        XCTAssertNotNil(store)
        try await kernel.stopAsync()
        XCTAssertNil(kernel.resolveProvider(AppSettingsProviding.self))
    }

    func testPluginFailsWithoutPersistence() {
        let kernel = KernelCoreContainer()
        XCTAssertThrowsError(try kernel.start(plugins: [PluginAppSettings()])) { error in
            // 缺失硬依赖 → 明确错误，不做强制解包。
            XCTAssertNotNil(error)
        }
        // 依赖校验失败发生在状态机进入 starting 之前，内核保持 stopped。
        XCTAssertEqual(kernel.lifecycleState, .stopped)
        XCTAssertEqual(kernel.registeredPluginCount, 0)
    }
}
