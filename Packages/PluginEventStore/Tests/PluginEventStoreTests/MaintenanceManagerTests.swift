import Foundation
import PluginPersistence
import ProviderFirewallEvents
import XCTest
@testable import PluginEventStore

/// 维护管理器：nil store 守卫、过期清理结果与初始维护任务。
@MainActor
final class MaintenanceManagerTests: XCTestCase {

    /// store 为 nil 时维护抛出明确错误。
    func testPerformMaintenanceWithoutStoreThrows() async {
        let manager = MaintenanceManager(store: nil)

        do {
            _ = try await manager.performMaintenance()
            XCTFail("无 store 时应抛出错误")
        } catch {
            XCTAssertFalse(error.localizedDescription.isEmpty)
        }
    }

    /// 正常维护清理 30 天前事件并报告健康结果。
    func testPerformMaintenanceCleansExpiredEventsAndReportsHealth() async throws {
        let container = try PersistenceContainers.inMemoryEventStore()
        let store = EventStore(container: container)
        let old = Date().addingTimeInterval(-40 * 24 * 3600)
        try await store.create(FirewallEventSnapshot(
            id: "old",
            time: old,
            address: "example.com",
            port: "443",
            sourceAppIdentifier: "com.old",
            status: .rejected,
            direction: .outbound,
            appId: "com.old"
        ))

        let manager = MaintenanceManager(store: store)
        let result = try await manager.performMaintenance()

        XCTAssertTrue(result.isSuccessful)
        XCTAssertTrue(result.isDatabaseHealthy)
        XCTAssertEqual(result.deletedEventCount, 1)
        XCTAssertGreaterThanOrEqual(result.executionTime, 0)
        let remaining = try await store.totalCount()
        XCTAssertEqual(remaining, 0)
    }

    /// nil store 的初始维护是安全空操作（不建任务、不崩溃）。
    func testRunInitialMaintenanceWithoutStoreIsNoOp() {
        let manager = MaintenanceManager(store: nil)

        manager.runInitialMaintenance()
        manager.stopPeriodicCleanup()
    }
}
