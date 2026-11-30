import Foundation
import PluginPersistence
import ProviderFirewallEvents
import ProviderPersistence
import SwiftData
import XCTest
@testable import PluginEventStore

/// EventDatabase 写后合并缓冲：未提交事件在库内立即可见，持久化时机由
/// 显式 flush / 200 条阈值 / 1 秒延迟任务触发；删除、清理与分页先提交缓冲。
@MainActor
final class EventDatabaseWriteBufferTests: XCTestCase {

    private func makeDatabase() throws -> (EventDatabase, ModelContainer) {
        let container = try PersistenceContainers.inMemoryEventStore()
        return (EventDatabase(container: container), container)
    }

    private func makeEvent(id: String, appId: String, time: Date = Date()) -> FirewallEventSnapshot {
        FirewallEventSnapshot(
            id: id,
            time: time,
            address: "example.com",
            port: "443",
            sourceAppIdentifier: appId,
            status: .rejected,
            direction: .outbound,
            appId: appId
        )
    }

    /// 独立 context 读取已持久化行数：缓冲未提交的行不可见。
    private func persistedCount(_ container: ModelContainer) throws -> Int {
        let context = ModelContext(container)
        return try context.fetchCount(FetchDescriptor<FirewallEventModel>())
    }

    // MARK: - 缓冲与显式 flush

    /// 插入后事件在库内立即可见，但只有显式 flush 才落到持久化层。
    func testInsertStaysBufferedUntilExplicitFlush() async throws {
        let (database, container) = try makeDatabase()

        try await database.insert(makeEvent(id: "a", appId: "com.a"))
        try await database.insert(makeEvent(id: "b", appId: "com.a"))

        let visibleBeforeFlush = try await database.totalCount()
        XCTAssertEqual(visibleBeforeFlush, 2, "同库查询应立即看到未提交事件")
        XCTAssertEqual(try persistedCount(container), 0, "未 flush 前不应落盘")

        try await database.flush()

        XCTAssertEqual(try persistedCount(container), 2, "flush 后事件持久化")
    }

    /// flush 无待写事件时是安全空操作。
    func testFlushWithoutPendingIsNoOp() async throws {
        let (database, container) = try makeDatabase()

        try await database.flush()

        XCTAssertEqual(try persistedCount(container), 0)
    }

    // MARK: - 提交时机

    /// 分页前先提交缓冲：页查询落库后，独立 context 也能看到事件。
    func testFetchPageCommitsPendingBeforePaging() async throws {
        let (database, container) = try makeDatabase()
        try await database.insert(makeEvent(id: "a", appId: "com.a"))
        try await database.insert(makeEvent(id: "b", appId: "com.b"))

        let page = try await database.fetchPage(FirewallEventQuery(page: 0, pageSize: 10))

        XCTAssertEqual(page.totalCount, 2)
        XCTAssertEqual(try persistedCount(container), 2, "分页查询应先提交缓冲")
    }

    /// 累计达到 200 条阈值时立即提交，不等延迟任务。
    func testReachingFlushThresholdCommitsImmediately() async throws {
        let (database, container) = try makeDatabase()

        for i in 0..<200 {
            try await database.insert(makeEvent(id: "e\(i)", appId: "com.a"))
        }

        XCTAssertEqual(try persistedCount(container), 200, "达到阈值后应已自动提交")
        let total = try await database.totalCount()
        XCTAssertEqual(total, 200)
    }

    /// 无显式 flush 时，1 秒延迟任务会提交缓冲。
    func testScheduledFlushCommitsAfterDelay() async throws {
        let (database, container) = try makeDatabase()

        try await database.insert(makeEvent(id: "lazy", appId: "com.a"))
        XCTAssertEqual(try persistedCount(container), 0)

        // flushDelay 为 1 秒，留出调度余量。
        try await Task.sleep(for: .milliseconds(1500))

        XCTAssertEqual(try persistedCount(container), 1, "延迟任务应提交缓冲")
    }

    // MARK: - 删除 / 清理先提交

    /// 删除前先提交缓冲，再按应用删除全部行。
    func testDeleteByAppIdCommitsPendingAndRemovesRows() async throws {
        let (database, container) = try makeDatabase()
        try await database.insert(makeEvent(id: "a1", appId: "com.a"))
        try await database.insert(makeEvent(id: "a2", appId: "com.a"))
        try await database.insert(makeEvent(id: "b1", appId: "com.b"))

        try await database.deleteByAppId("com.a")

        XCTAssertEqual(try persistedCount(container), 1)
        let total = try await database.totalCount()
        XCTAssertEqual(total, 1)
    }

    /// 全量删除返回计数并清空（含缓冲未提交部分）。
    func testDeleteAllCommitsPendingAndClears() async throws {
        let (database, container) = try makeDatabase()
        try await database.insert(makeEvent(id: "a", appId: "com.a"))
        try await database.insert(makeEvent(id: "b", appId: "com.b"))

        let removed = try await database.deleteAll()

        XCTAssertEqual(removed, 2)
        XCTAssertEqual(try persistedCount(container), 0)
    }

    /// 过期清理先提交缓冲，只删除 cutoff 之前的行。
    func testCleanupCommitsPendingAndRemovesOnlyExpired() async throws {
        let (database, container) = try makeDatabase()
        let old = Date().addingTimeInterval(-40 * 24 * 3600)
        try await database.insert(makeEvent(id: "old", appId: "com.a", time: old))
        try await database.insert(makeEvent(id: "new", appId: "com.b"))

        let removed = try await database.cleanup(olderThan: Date().addingTimeInterval(-30 * 24 * 3600))

        XCTAssertEqual(removed, 1)
        XCTAssertEqual(try persistedCount(container), 1)
        let remaining = try await database.fetchByTimeRange(
            from: Date().addingTimeInterval(-3600),
            to: Date(),
            appIdentifier: nil
        )
        XCTAssertEqual(remaining.map(\.appId), ["com.b"])
    }

    // MARK: - 并发

    /// 多任务并发插入不丢事件，缓冲计数与库内行数一致。
    func testConcurrentInsertsKeepCountsConsistent() async throws {
        let (database, container) = try makeDatabase()
        let events = (0..<100).map { makeEvent(id: "c\($0)", appId: "com.concurrent") }

        await withTaskGroup(of: Void.self) { group in
            for start in stride(from: 0, to: events.count, by: 25) {
                let batch = Array(events[start..<min(start + 25, events.count)])
                group.addTask {
                    for event in batch {
                        try? await database.insert(event)
                    }
                }
            }
        }

        let total = try await database.totalCount()
        XCTAssertEqual(total, 100)
        try await database.flush()
        XCTAssertEqual(try persistedCount(container), 100)
    }
}
