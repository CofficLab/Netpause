import Foundation
import Network
import NetworkExtension
import os.log

class FilterDataProvider: NEFilterDataProvider, @unchecked Sendable {
    private var ipc = IPCConnection.shared

    private let trafficCounter = TrafficCounter()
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
        startTrafficReporting()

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

        let filterSettings = NEFilterSettings(rules: filterRules, defaultAction: .filterData)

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
        stopTrafficReporting()

        completionHandler()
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

        // Ask the app to prompt the user
        let prompted = self.ipc.promptUser(flow: flow) { (allow: Bool) in
            guard gate.claim() else { return }
            let userVerdict: NEFilterNewFlowVerdict = allow ? Self.allowedVerdict() : .drop()

            // 用户决策完毕，可能是恢复，也可能是拒绝
            self.resumeFlow(handle.flow, with: userVerdict)
        }

        guard prompted else {
            _ = gate.claim()
            ipc.log("调用promptUser失败，放行")
            return Self.allowedVerdict()
        }

        // 每条 pause 的流都必须恰好恢复一次：App 丢失请求或退出时按放行兜底，
        // 避免连接无限悬挂。
        Task { [weak self, gate, handle] in
            try? await Task.sleep(for: Self.decisionTimeout)
            guard !Task.isCancelled, gate.claim() else { return }
            os_log("⏱️ 等待 App 决策超时，放行")
            self?.resumeFlow(handle.flow, with: Self.allowedVerdict())
        }

        // 因为等待用户决策是异步的，所以这里先暂停，等待决策结果
        return .pause()
    }
}
