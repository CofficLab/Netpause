import XCTest
@testable import Netpause

/// Bridge 流量计数器：按流做差累计、关流补尾、启停重置、并发安全。
///
/// 原实现内嵌在 FilterDataProvider（Extension target），迁移到 Bridge 后
/// 以值类型 `TrafficReport` 解耦 NEFilterReport，可在宿主单测中完整验证。
final class NetpauseTrafficCounterTests: XCTestCase {

    private func report(
        _ flow: UUID = UUID(),
        inbound: Int64,
        outbound: Int64,
        appId: String,
        closed: Bool = false
    ) -> TrafficReport {
        TrafficReport(
            flowID: flow,
            isClosed: closed,
            bytesInbound: inbound,
            bytesOutbound: outbound,
            appId: appId
        )
    }

    // MARK: - 按流做差累计

    /// 同一条流的连续统计报告按累计值做差，只把增量记到应用名下。
    func testAccumulatesOnlyDeltaAcrossReportsOfSameFlow() {
        let counter = TrafficCounter()
        let flow = UUID()

        counter.record(report(flow, inbound: 100, outbound: 10, appId: "com.apple.Safari"))
        counter.record(report(flow, inbound: 150, outbound: 10, appId: "com.apple.Safari"))
        counter.record(report(flow, inbound: 160, outbound: 25, appId: "com.apple.Safari"))

        let flushed = counter.flush()
        XCTAssertEqual(flushed.count, 1)
        XCTAssertEqual(flushed[0]["appId"] as? String, "com.apple.Safari")
        // 100 + (150-100) + (160-150) = 160，而不是把三份累计值重复相加。
        XCTAssertEqual(flushed[0]["bytesIn"] as? Int64, 160)
        XCTAssertEqual(flushed[0]["bytesOut"] as? Int64, 25)
    }

    /// 不同应用 / 不同流各自累计。
    func testAccumulatesPerAppAcrossFlows() {
        let counter = TrafficCounter()

        counter.record(report(inbound: 100, outbound: 0, appId: "app.a"))
        counter.record(report(inbound: 50, outbound: 5, appId: "app.b"))
        counter.record(report(inbound: 200, outbound: 0, appId: "app.a"))

        let byApp = Dictionary(uniqueKeysWithValues: counter.flush().map {
            ($0["appId"] as? String, ($0["bytesIn"] as? Int64, $0["bytesOut"] as? Int64))
        })
        XCTAssertEqual(byApp["app.a"]?.0, 300)
        XCTAssertEqual(byApp["app.a"]?.1, 0)
        XCTAssertEqual(byApp["app.b"]?.0, 50)
        XCTAssertEqual(byApp["app.b"]?.1, 5)
    }

    /// 同一 appId 的两条流合并到同一桶。
    func testMergesTwoFlowsOfSameApp() {
        let counter = TrafficCounter()

        counter.record(report(inbound: 10, outbound: 0, appId: "app.a"))
        counter.record(report(inbound: 20, outbound: 3, appId: "app.a"))

        let flushed = counter.flush()
        XCTAssertEqual(flushed.count, 1)
        XCTAssertEqual(flushed[0]["bytesIn"] as? Int64, 30)
        XCTAssertEqual(flushed[0]["bytesOut"] as? Int64, 3)
    }

    // MARK: - 异常报告

    /// 累计值回退（重建连接等）按 0 增量处理，不产生负数。
    func testCountsRegressionAsZeroDelta() {
        let counter = TrafficCounter()
        let flow = UUID()

        counter.record(report(flow, inbound: 500, outbound: 0, appId: "app.a"))
        counter.record(report(flow, inbound: 100, outbound: 0, appId: "app.a"))

        let flushed = counter.flush()
        XCTAssertEqual(flushed.count, 1)
        XCTAssertEqual(flushed[0]["bytesIn"] as? Int64, 500)
        XCTAssertEqual(flushed[0]["bytesOut"] as? Int64, 0)
    }

    /// 无应用标识的报告跳过字节累计，但保留流状态供后续报告沿用。
    func testSkipsBytesWithoutAppIdButKeepsFlowState() {
        let counter = TrafficCounter()
        let flow = UUID()

        counter.record(report(flow, inbound: 100, outbound: 0, appId: ""))
        XCTAssertEqual(counter.flush().count, 0, "空 appId 的首份报告不应产生字节")

        // 应用标识随后可用：沿用流状态后增量按「上次累计 100」做差。
        counter.record(report(flow, inbound: 150, outbound: 0, appId: "app.a"))
        let flushed = counter.flush()
        XCTAssertEqual(flushed.count, 1)
        XCTAssertEqual(flushed[0]["appId"] as? String, "app.a")
        XCTAssertEqual(flushed[0]["bytesIn"] as? Int64, 50, "应按已缓存的 100 做差而不是从零累计")
    }

    // MARK: - 关流补尾

    /// flowClosed 报告补齐最后一段字节并释放流状态。
    func testFlowCloseFlushesTailAndReleasesState() {
        let counter = TrafficCounter()
        let flow = UUID()

        counter.record(report(flow, inbound: 100, outbound: 0, appId: "app.a"))
        counter.record(report(flow, inbound: 180, outbound: 8, appId: "app.a", closed: true))

        let flushed = counter.flush()
        XCTAssertEqual(flushed.count, 1)
        XCTAssertEqual(flushed[0]["bytesIn"] as? Int64, 180)
        XCTAssertEqual(flushed[0]["bytesOut"] as? Int64, 8)

        // 流状态已释放：同 id 的新报告视为全新流（系统会分配新 UUID，这里是防御性语义）。
        counter.record(report(flow, inbound: 50, outbound: 0, appId: "app.a"))
        let second = counter.flush()
        XCTAssertEqual(second[0]["bytesIn"] as? Int64, 50)
    }

    // MARK: - flush / reset 语义

    /// flush 取走累计值并清零；elapsed 为正数。
    func testFlushClearsAccumulatedBytes() {
        let counter = TrafficCounter()

        counter.record(report(inbound: 1, outbound: 2, appId: "app.a"))
        let first = counter.flush()
        XCTAssertEqual(first.count, 1)
        XCTAssertGreaterThan(first[0]["elapsed"] as? Double ?? -1, 0)

        XCTAssertTrue(counter.flush().isEmpty, "flush 后再次 flush 应为空")
    }

    /// 无任何记录时 flush 返回空数组（App 侧据此把无流量应用衰减为 0）。
    func testFlushWithoutRecordsReturnsEmptyArray() {
        XCTAssertTrue(TrafficCounter().flush().isEmpty)
    }

    /// reset 清空字节与流状态（过滤器启停时调用）。
    func testResetClearsBytesAndFlowStates() {
        let counter = TrafficCounter()
        let flow = UUID()

        counter.record(report(flow, inbound: 100, outbound: 0, appId: "app.a"))
        counter.reset()

        XCTAssertTrue(counter.flush().isEmpty)
        // 流状态也一并清空：reset 后同流报告从零开始做差。
        counter.record(report(flow, inbound: 40, outbound: 0, appId: "app.a"))
        XCTAssertEqual(counter.flush()[0]["bytesIn"] as? Int64, 40)
    }

    // MARK: - 并发

    /// 多线程并发 record 不丢增量（内部锁保护）。
    func testConcurrentRecordsDoNotLoseBytes() {
        let counter = TrafficCounter()
        let total = 4
        let perThread = 250

        DispatchQueue.concurrentPerform(iterations: total) { _ in
            for _ in 0..<perThread {
                counter.record(report(inbound: 1, outbound: 0, appId: "app.a"))
            }
        }

        let flushed = counter.flush()
        XCTAssertEqual(flushed.count, 1)
        XCTAssertEqual(flushed[0]["bytesIn"] as? Int64, Int64(total * perThread))
    }
}

/// 流决策门闩：App 回复与超时兜底只有一方能恢复流。
final class NetpauseFlowDecisionGateTests: XCTestCase {

    func testFirstClaimWinsAndSecondClaimLoses() {
        let gate = FlowDecisionGate()

        XCTAssertTrue(gate.claim(), "第一次回复应获得恢复权")
        XCTAssertFalse(gate.claim(), "超时兜底不应覆盖已做出的决策")
    }

    func testClaimsAreThreadSafe() {
        let gate = FlowDecisionGate()
        let lock = NSLock()
        var claims: [Bool] = []

        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            let won = gate.claim()
            lock.lock()
            claims.append(won)
            lock.unlock()
        }

        XCTAssertEqual(claims.filter { $0 }.count, 1, "并发 claim 只应有一方胜出")
    }
}
