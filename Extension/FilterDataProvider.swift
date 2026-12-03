import Foundation
import Network
import NetworkExtension
import os.log

/// 已放行流的登记表：规则变更为拒绝时按 appId 找到存量流并强制丢弃。
///
/// 只保留 socket 流（`updateFlow` 只接受 `NEFilterSocketFlow`）。容量有上限，
/// 丢最旧记录兜底；`flowClosed` 报告负责及时移除，避免长跑进程无限累积。
final class TrackedFlowTable: @unchecked Sendable {
    private struct Entry {
        let flow: NEFilterSocketFlow
        let appId: String
    }

    private let lock = NSLock()
    private var entries: [UUID: Entry] = [:]
    private var insertionOrder: [UUID] = []
    private var orderHead = 0
    private static let capacity = 8192

    /// 规则键与应用标识可能带 "." 前缀（纯系统进程约定），比较前归一化。
    private static func canonical(_ appId: String) -> String {
        appId.hasPrefix(".") ? String(appId.dropFirst()) : appId
    }

    func track(_ flow: NEFilterSocketFlow, appId: String) {
        guard !appId.isEmpty else { return }
        let id = flow.identifier

        lock.lock()
        defer { lock.unlock() }
        guard entries[id] == nil else { return }

        if entries.count >= Self.capacity {
            while orderHead < insertionOrder.count, entries.count >= Self.capacity {
                entries.removeValue(forKey: insertionOrder[orderHead])
                orderHead += 1
            }
            if orderHead > Self.capacity {
                insertionOrder.removeFirst(orderHead)
                orderHead = 0
            }
        }

        entries[id] = Entry(flow: flow, appId: appId)
        insertionOrder.append(id)
    }

    func untrack(_ id: UUID) {
        lock.lock()
        defer { lock.unlock() }
        entries.removeValue(forKey: id)
    }

    /// 取出某应用的全部存量流并从表中移除。
    ///
    /// 规则按「所属应用」落键（如 com.apple.Safari），而流的 appId 可能是
    /// 其 XPC 辅助进程（com.apple.Safari.PasswordBreachAgent）；以 "." 为边界
    /// 的子进程一并视为同一应用。
    func removeFlows(forAppId appId: String) -> [NEFilterSocketFlow] {
        let key = Self.canonical(appId)

        lock.lock()
        defer { lock.unlock() }
        let matchedIDs = entries
            .filter { Self.belongs(to: key, flowAppId: $0.value.appId) }
            .map(\.key)
        return matchedIDs.compactMap { entries.removeValue(forKey: $0)?.flow }
    }

    private static func belongs(to appId: String, flowAppId: String) -> Bool {
        let id = canonical(flowAppId)
        return id == appId || id.hasPrefix(appId + ".")
    }

    func removeAll() {
        lock.lock()
        defer { lock.unlock() }
        entries.removeAll()
        insertionOrder.removeAll()
        orderHead = 0
    }
}

class FilterDataProvider: NEFilterDataProvider, @unchecked Sendable {
    private var ipc = IPCConnection.shared

    private let trafficCounter = TrafficCounter()
    private let trackedFlows = TrackedFlowTable()
    private let trafficQueue = DispatchQueue(label: "com.coffic.netpause.traffic", qos: .utility)
    private var trafficTimer: DispatchSourceTimer?

    /// 网速上报周期；与菜单栏 UI 的刷新节奏一致。
    private static let trafficInterval: TimeInterval = 1.0

    /// 等待 App 决策的上限；超时按放行兜底（与 prompt 不可用时的 fail-open 一致）。
    private static let decisionTimeout: Duration = .seconds(5)

    /**
     * 启动网络过滤器
     * 配置过滤规则并启动网络数据过滤功能
     */
    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        ipc.log("🚀 startFilter")
        // 新会话给监听一次重新绑定的机会：上次绑定失败且重试已用尽时，
        // 会话重启是最后一个自愈窗口。
        IPCConnection.shared.retryListenerIfNeeded()
        startTrafficReporting()

        // 规则变更推送只在会话期间生效；App 未注册时单例仍在，
        // 停用过滤器后必须清掉，避免持有已失效的 Provider。
        IPCConnection.shared.ruleUpdateHandler = { [weak self] appId, allowed in
            self?.applyRuleChange(appId: appId, allowed: allowed)
        }

        // Filter incoming TCP connections on port 8888
        let filterRules = ["0.0.0.0", "::"].map { address -> NEFilterRule in
            let inboundNetworkRule: NENetworkRule

            // Use new NWEndpoint-based initializers for macOS 15.0+
            let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(address), port: NWEndpoint.Port("8888")!)
            inboundNetworkRule = NENetworkRule(remoteNetworkEndpoint: nil,
                                               remotePrefix: 0,
                                               localNetworkEndpoint: endpoint,
                                               localPrefix: 0,
                                               protocol: .TCP,
                                               direction: .inbound)

            return NEFilterRule(networkRule: inboundNetworkRule, action: .filterData)
        }

        // NENetworkRule 文档要求：回环流量必须显式声明规则才可能投递。
        // 但实测 macOS 27.2 即使声明了仍不投递，系统代理（127.0.0.1:port）
        // 的流量依旧不可见；保留规则以便系统修复后无需再改代码。
        let loopbackRules = ["127.0.0.1", "::1"].map { address -> NEFilterRule in
            let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(address), port: .any)
            let loopbackNetworkRule = NENetworkRule(remoteNetworkEndpoint: endpoint,
                                                    remotePrefix: 0,
                                                    localNetworkEndpoint: endpoint,
                                                    localPrefix: 0,
                                                    protocol: .any,
                                                    direction: .any)
            return NEFilterRule(networkRule: loopbackNetworkRule, action: .filterData)
        }

        let filterSettings = NEFilterSettings(rules: filterRules + loopbackRules, defaultAction: .filterData)

        apply(filterSettings) { error in
            if let applyError = error {
                os_log("Failed to apply filter settings: %@", applyError.localizedDescription)

                IPCConnection.shared.log("⚠️ Failed to apply filter settings: \(applyError.localizedDescription)")

            } else {
                IPCConnection.shared.log("🎉 Success to apply filter settings")
            }

            completionHandler(error)
        }
    }

    /**
     * 处理过滤报告
     * 当系统生成过滤报告时调用
     */
    override func handle(_ report: NEFilterReport) {
        // 只消费统计/关流报告里的字节数；其余报告（新流、数据决策）无需处理。
        guard report.event == .statistics || report.event == .flowClosed,
              let flow = report.flow else { return }
        if report.event == .flowClosed {
            trackedFlows.untrack(flow.identifier)
        }
        trafficCounter.record(TrafficReport(
            flowID: flow.identifier,
            isClosed: report.event == .flowClosed,
            bytesInbound: Int64(report.bytesInboundCount),
            bytesOutbound: Int64(report.bytesOutboundCount),
            appId: flow.getAppId()
        ))
    }

    /**
     * 停止过滤器
     * 当系统要求停止过滤器时调用
     */
    override func stopFilter(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        ipc.log("🤚 stopFilter with reason -> \(reason)")
        IPCConnection.shared.ruleUpdateHandler = nil
        IPCConnection.shared.cancelListenerRetries()
        trackedFlows.removeAll()
        stopTrafficReporting()

        completionHandler()
    }

    // MARK: - 规则变更断流

    /// 规则变更为拒绝时，立刻断开该应用已放行的存量连接。
    ///
    /// 新流会被 prompt 决策拦住；但已建立的连接（HTTP/2、QUIC 等长连接复用）
    /// 不会再走决策，必须显式 `updateFlow` 丢弃。
    private func applyRuleChange(appId: String, allowed: Bool) {
        guard !allowed else { return }
        let flows = trackedFlows.removeFlows(forAppId: appId)
        guard !flows.isEmpty else { return }

        ipc.log("🔌 规则变更：断开 \(appId) 的 \(flows.count) 条存量连接")
        for flow in flows {
            update(flow, using: NEFilterDataVerdict.drop(), for: .any)
        }
    }

    /// 记录已放行的流，供后续规则变更时断流。
    private func trackAllowedFlow(_ flow: NEFilterFlow, appId: String) {
        guard let socketFlow = flow as? NEFilterSocketFlow else { return }
        trackedFlows.track(socketFlow, appId: appId)
    }

    // MARK: - 网速上报

    /// 放行新流并订阅周期统计报告。
    ///
    /// 不能使用 `filterDataVerdict`：那会把所有放行流量拖进数据面，回调
    /// 处理不及时会挂起整机网络。`allowVerdict` 让流量直接通过，
    /// `statisticsReportFrequency` 只旁路上报每个流的累计字节。
    private static func allowedVerdict() -> NEFilterNewFlowVerdict {
        let verdict = NEFilterNewFlowVerdict.allow()
        verdict.shouldReport = true
        verdict.statisticsReportFrequency = .medium
        return verdict
    }

    private func startTrafficReporting() {
        guard trafficTimer == nil else { return }

        trafficCounter.reset()

        let timer = DispatchSource.makeTimerSource(queue: trafficQueue)
        timer.schedule(
            deadline: .now() + Self.trafficInterval,
            repeating: Self.trafficInterval,
            leeway: .milliseconds(100)
        )
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            // 空闲 tick 也上报空数组：App 侧据此把无流量应用衰减为 0。
            self.ipc.reportNetworkTraffic(self.trafficCounter.flush())
        }
        timer.resume()
        trafficTimer = timer
    }

    private func stopTrafficReporting() {
        trafficTimer?.cancel()
        trafficTimer = nil
        trafficCounter.reset()
    }

    /**
     * 处理入站数据
     * 当有入站数据需要过滤时调用
     */
    override func handleInboundData(from flow: NEFilterFlow, readBytesStartOffset offset: Int, readBytes: Data) -> NEFilterDataVerdict {
        return .allow()
    }

    /**
     * 处理出站数据
     * 当有出站数据需要过滤时调用
     */
    override func handleOutboundData(from flow: NEFilterFlow, readBytesStartOffset offset: Int, readBytes: Data) -> NEFilterDataVerdict {
        return .allow()
    }

    /**
     * 处理入站数据完成
     * 当入站数据传输完成时调用
     */
    override func handleInboundDataComplete(for flow: NEFilterFlow) -> NEFilterDataVerdict {
        return .allow()
    }

    /**
     * 处理出站数据完成
     * 当出站数据传输完成时调用
     */
    override func handleOutboundDataComplete(for flow: NEFilterFlow) -> NEFilterDataVerdict {
        return .allow()
    }

    /**
     * 处理新的网络流连接
     * 当有新的网络连接时，此方法会被调用来决定是否允许该连接
     *
     * @param flow 新的网络流对象
     * @return 过滤决策结果
     */
    override func handleNewFlow(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        let gate = FlowDecisionGate()
        let handle = FlowHandle(flow: flow)
        let appId = flow.getAppId()

        os_log(.debug, "🛡️ newFlow app=\(appId, privacy: .public) host=\(flow.getHostname(), privacy: .public)")

        // Ask the app to prompt the user
        let prompted = self.ipc.promptUser(flow: flow) { (allow: Bool) in
            guard gate.claim() else { return }
            os_log(.debug, "🛡️ verdict app=\(appId, privacy: .public) allow=\(allow, privacy: .public)")

            if allow {
                self.trackAllowedFlow(handle.flow, appId: appId)
                self.resumeFlow(handle.flow, with: Self.allowedVerdict())
            } else {
                // 用户决策完毕，拒绝
                self.resumeFlow(handle.flow, with: NEFilterNewFlowVerdict.drop())
            }
        }

        guard prompted else {
            _ = gate.claim()
            ipc.log("调用promptUser失败，放行")
            trackAllowedFlow(flow, appId: appId)
            return Self.allowedVerdict()
        }

        // 每条 pause 的流都必须恰好恢复一次：App 丢失请求或退出时按放行兜底，
        // 避免连接无限悬挂。
        Task { [weak self, gate, handle, appId] in
            try? await Task.sleep(for: Self.decisionTimeout)
            guard !Task.isCancelled, gate.claim() else { return }
            os_log("⏱️ 等待 App 决策超时，放行")
            self?.trackAllowedFlow(handle.flow, appId: appId)
            self?.resumeFlow(handle.flow, with: Self.allowedVerdict())
        }

        // 因为等待用户决策是异步的，所以这里先暂停，等待决策结果
        return .pause()
    }
}
