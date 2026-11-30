import Foundation
import NetworkExtension

/// 单流决策的一次性回复门闩：App 回复与超时兜底只有一方能恢复该流。
final class FlowDecisionGate: @unchecked Sendable {
    private let lock = NSLock()
    private var didRespond = false

    /// - Returns: 是否是第一次回复（true 时由调用方负责恢复流）。
    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !didRespond else { return false }
        didRespond = true
        return true
    }
}

/// 超时兜底需要跨并发域持有非 Sendable 的 `NEFilterFlow`；仅在门闩胜出时使用一次。
struct FlowHandle: @unchecked Sendable {
    let flow: NEFilterFlow
}

/// 一条过滤报告的值类型快照：把 `NEFilterReport` 解耦成可单测的输入。
///
/// `appId` 为流的应用标识（KVC 获取，可能为空串）；计数器内部沿用
/// 「流状态缓存优先，空串回退本次报告」的语义。
struct TrafficReport: Equatable {
    let flowID: UUID
    let isClosed: Bool
    let bytesInbound: Int64
    let bytesOutbound: Int64
    let appId: String
}

/// 按应用累计统计报告里的字节增量，每秒由定时器取走并上报。
///
/// 放行流不再进入数据面：新流 verdict 设置 `statisticsReportFrequency`
/// 后，系统通过 `NEFilterReport` 周期上报每个流的累计字节。报告可能来自
/// 多个队列，因此按流记录上一次的累计值并在锁内做差；`flowClosed` 报告
/// 用于补齐短连接的尾量并释放流状态。
final class TrafficCounter: @unchecked Sendable {
    private struct FlowState {
        var appId: String
        var inbound: Int64
        var outbound: Int64
        var lastSeen: UInt64
    }

    private let lock = NSLock()
    private var bytes: [String: (inbound: Int64, outbound: Int64)] = [:]
    private var flows: [UUID: FlowState] = [:]
    private var lastFlush = DispatchTime.now()

    /// 流状态在无报告后保留的上限，防止丢失 close 报告时无限累积。
    private static let flowStateLifetime: UInt64 = 60 * 1_000_000_000

    func record(_ report: TrafficReport) {
        let flowID = report.flowID
        let currentIn = report.bytesInbound
        let currentOut = report.bytesOutbound
        let now = DispatchTime.now().uptimeNanoseconds

        lock.lock()
        defer { lock.unlock() }

        let state = flows[flowID]
        var appId = state?.appId ?? ""
        if appId.isEmpty {
            appId = report.appId
        }

        let deltaIn = max(currentIn - (state?.inbound ?? 0), 0)
        let deltaOut = max(currentOut - (state?.outbound ?? 0), 0)
        if !appId.isEmpty {
            addLocked(deltaIn, deltaOut, appId: appId)
        }

        if report.isClosed {
            flows.removeValue(forKey: flowID)
        } else {
            flows[flowID] = FlowState(
                appId: appId,
                inbound: currentIn,
                outbound: currentOut,
                lastSeen: now
            )
        }
    }

    /// 调用方必须持有锁。
    private func addLocked(_ inbound: Int64, _ outbound: Int64, appId: String) {
        guard inbound > 0 || outbound > 0 else { return }
        var entry = bytes[appId] ?? (0, 0)
        entry.inbound += inbound
        entry.outbound += outbound
        bytes[appId] = entry
    }

    /// 过滤器启停时清空残留字节并重置计时起点，避免启停间隙的旧数据被算进首秒。
    func reset() {
        lock.lock()
        defer { lock.unlock() }
        bytes.removeAll(keepingCapacity: true)
        flows.removeAll(keepingCapacity: true)
        lastFlush = DispatchTime.now()
    }

    /// 取走累计值并清零；返回 `appId / bytesIn / bytesOut / elapsed` 字典数组。
    func flush() -> [[String: Any]] {
        lock.lock()
        defer { lock.unlock() }

        let now = DispatchTime.now()
        let uptime = now.uptimeNanoseconds
        let elapsed = Double(uptime - lastFlush.uptimeNanoseconds) / 1_000_000_000
        lastFlush = now

        flows = flows.filter { uptime - $0.value.lastSeen < Self.flowStateLifetime }

        let snapshot = bytes
        bytes.removeAll(keepingCapacity: true)

        return snapshot.map { appId, value in
            [
                "appId": appId,
                "bytesIn": value.inbound,
                "bytesOut": value.outbound,
                "elapsed": elapsed,
            ]
        }
    }
}
