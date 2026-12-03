/*
Abstract:
This file contains the implementation of the app <-> provider IPC connection
*/

import Foundation
import OSLog
import Network
import NetworkExtension

/// The IPCConnection class is used by both the app and the system extension to communicate with each other
class IPCConnection: NSObject, @unchecked Sendable {
    private static let logPrefix = "🤝 IPCConnection | "
    var listener: NSXPCListener?
    var currentConnection: NSXPCConnection?
    weak var delegate: AppCommunication?

    nonisolated(unsafe) static let shared = IPCConnection()

    /// App 推送的规则变更（由 FilterDataProvider 在 startFilter 时接管）。
    nonisolated(unsafe) var ruleUpdateHandler: (@Sendable (String, Bool) -> Void)?

    /// 首次连接被接受前，listener 绑定失败（端点仍被旧任务占用，`resume()`
    /// 不回报错误）时按退避重建的间隔；用尽后放弃，避免无限刷日志。
    private static let listenerRetryDelays: [TimeInterval] = [0.5, 1, 2, 4, 8, 8, 8, 8, 8, 8]

    /// 已创建 listener 的次数（测试据此断言退避重建策略）。
    private(set) var listenerStartCount = 0

    private var listenerMachServiceName: String?
    private var listenerRetryWorkItem: DispatchWorkItem?

    private let listenerStateLock = NSLock()
    private var acceptedConnectionFlag = false

    /// 是否已有 App 连接被接受；一旦为 true 就不再重建 listener，
    /// 避免把 App 断连误当成「监听未注册成功」反复重建。
    private var hasAcceptedConnection: Bool {
        get {
            listenerStateLock.lock()
            defer { listenerStateLock.unlock() }
            return acceptedConnectionFlag
        }
        set {
            listenerStateLock.lock()
            acceptedConnectionFlag = newValue
            listenerStateLock.unlock()
        }
    }
    
    /**
        The NetworkExtension framework registers a Mach service with the name in the system extension's NEMachServiceName Info.plist key.
        The Mach service name must be prefixed with one of the app groups in the system extension's com.apple.security.application-groups entitlement.
        Any process in the same app group can use the Mach service to communicate with the system extension.
     */
    private func extensionMachServiceName(from bundle: Bundle) -> String {
        guard let networkExtensionKeys = bundle.object(forInfoDictionaryKey: "NetworkExtension") as? [String: Any],
            let machServiceName = networkExtensionKeys["NEMachServiceName"] as? String else {
                fatalError("Mach service name is missing from the Info.plist")
        }

        return machServiceName
    }

    func startListener() {
        startListener(machServiceName: extensionMachServiceName(from: Bundle.main))
    }

    func startListener(machServiceName: String) {
        listenerMachServiceName = machServiceName
        listenerStartCount = 0
        hasAcceptedConnection = false
        activateListener(machServiceName: machServiceName)
        scheduleListenerRetry(attempt: 0)
    }

    /// 端点尚未被本进程接受连接时重建 listener；供退避重试与测试调用。
    ///
    /// `startFilter` 可能不在主线程调用，而重试链在主队列上读写状态，
    /// 不在主线程时切回主队列执行，避免与退避链竞争。
    func retryListenerIfNeeded() {
        if Thread.isMainThread {
            performListenerRetryIfNeeded()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.performListenerRetryIfNeeded()
            }
        }
    }

    /// 停止退避重建（过滤器停止、扩展即将退出时调用）。
    func cancelListenerRetries() {
        if Thread.isMainThread {
            cancelListenerRetriesNow()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.cancelListenerRetriesNow()
            }
        }
    }

    private func cancelListenerRetriesNow() {
        listenerRetryWorkItem?.cancel()
        listenerRetryWorkItem = nil
    }

    private func performListenerRetryIfNeeded() {
        guard shouldRetryListener, let machServiceName = listenerMachServiceName else { return }
        activateListener(machServiceName: machServiceName)
    }

    private var shouldRetryListener: Bool {
        currentConnection == nil && !hasAcceptedConnection && listenerMachServiceName != nil
    }

    private func activateListener(machServiceName: String) {
        os_log("\(Self.logPrefix)🚀 Starting XPC listener for mach service \(machServiceName)")
        listenerStartCount += 1

        let newListener = NSXPCListener(machServiceName: machServiceName)
        newListener.delegate = self
        newListener.resume()
        listener = newListener
    }

    private func scheduleListenerRetry(attempt: Int) {
        guard attempt < Self.listenerRetryDelays.count else {
            os_log("\(Self.logPrefix)⚠️ XPC listener 多次未能接受连接，停止重试")
            return
        }

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.listenerRetryWorkItem = nil
            guard self.shouldRetryListener else { return }
            self.retryListenerIfNeeded()
            self.scheduleListenerRetry(attempt: attempt + 1)
        }
        listenerRetryWorkItem?.cancel()
        listenerRetryWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.listenerRetryDelays[attempt], execute: work)
    }

    /// This method is called by the app to register with the provider running in the system extension.
    func register(withExtension bundle: Bundle, delegate: AppCommunication, completionHandler: @escaping (Bool) -> Void) {
        self.delegate = delegate

        guard currentConnection == nil else {
            os_log("\(Self.logPrefix)⚠️ IPC.register: Already registered with the provider")
            completionHandler(true)
            return
        }
        
        os_log("\(Self.logPrefix)🛫 IPC.register")

        let machServiceName = extensionMachServiceName(from: bundle)
        let newConnection = NSXPCConnection(machServiceName: machServiceName, options: [])

        // The exported object is the delegate.
        newConnection.exportedInterface = NSXPCInterface(with: AppCommunication.self)
        newConnection.exportedObject = delegate

        // The remote object is the provider's IPCConnection instance.
        newConnection.remoteObjectInterface = NSXPCInterface(with: ProviderCommunication.self)

        currentConnection = newConnection
        newConnection.resume()

        guard let providerProxy = newConnection.remoteObjectProxyWithErrorHandler({ [weak self, weak newConnection] registerError in
            os_log(.error, "\(Self.logPrefix)Failed to register with the provider: \(registerError)")
            // 只有当前连接仍是这个连接时才清理，避免旧连接的迟到错误清掉新连接。
            if let self, self.currentConnection === newConnection {
                self.currentConnection?.invalidate()
                self.currentConnection = nil
            }
            completionHandler(false)
        }) as? ProviderCommunication else {
            fatalError("Failed to create a remote object proxy for the provider")
        }

        os_log("\(Self.logPrefix)🛫 providerProxy.register")
        providerProxy.register(completionHandler)
    }

    /**
        This method is called by the provider to cause the app (if it is registered) to display a prompt to the user asking
        for a decision about a connection.
    */
    func promptUser(flow: NEFilterFlow, responseHandler:@escaping (Bool) -> Void) -> Bool {
        os_log("\(Self.logPrefix)🍋 promptUser")
        
        guard let connection = currentConnection else {
            os_log("Cannot prompt user because the app isn't registered")
            return false
        }

        guard let appProxy = connection.remoteObjectProxyWithErrorHandler({ [weak self] promptError in
            os_log("Failed to prompt the user: %@", promptError.localizedDescription)
            // 失败时放行（fail-open）；只清理出错的那个连接。
            if self?.currentConnection === connection {
                self?.currentConnection = nil
            }
            responseHandler(true)
        }) as? AppCommunication else {
            fatalError("Failed to create a remote object proxy for the app")
        }

        appProxy.promptUser(id: flow.getAppId(), hostname:flow.getHostname(), port: flow.getRemotePort(), direction: flow.direction, responseHandler: responseHandler)

        return true
    }
    
    func log(_ message: String) {
        os_log("🧩 IPC.providerSay")
        guard let connection = currentConnection else {
            os_log("🧩 Cannot prompt user because the app isn't registered")
            return
        }
        
        guard let appProxy = connection.remoteObjectProxyWithErrorHandler({ promptError in
            os_log("🧩 Failed to prompt the user: %@", promptError.localizedDescription)
        }) as? AppCommunication else {
            fatalError("🧩 Failed to create a remote object proxy for the app")
        }
        appProxy.extensionLog(message)
    }

    /// 把扩展侧按应用累计的字节增量上报给 App。
    ///
    /// 静默失败：每秒一次的高频数据不应在 App 未注册时刷错误日志。
    func reportNetworkTraffic(_ samples: [[String: Any]]) {
        guard let connection = currentConnection else { return }

        guard let appProxy = connection.remoteObjectProxyWithErrorHandler({ _ in
        }) as? AppCommunication else {
            return
        }
        appProxy.reportNetworkTraffic(samples as NSArray)
    }
}

extension IPCConnection: NSXPCListenerDelegate {

    // MARK: NSXPCListenerDelegate

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        // 已有连接被接受：监听注册成功，停止退避重建。
        hasAcceptedConnection = true
        cancelListenerRetries()

        log("IPCConnection.shouldAcceptNewConnection")
        // The exported object is this IPCConnection instance.
        newConnection.exportedInterface = NSXPCInterface(with: ProviderCommunication.self)
        newConnection.exportedObject = self

        // The remote object is the delegate of the app's IPCConnection instance.
        newConnection.remoteObjectInterface = NSXPCInterface(with: AppCommunication.self)

        // 失效/中断可能晚于新连接到达（App 重注册时），只在当前连接仍是
        // 被失效的那个对象时清理，否则会把新连接一并丢掉并静默放行。
        newConnection.invalidationHandler = { [weak self, weak newConnection] in
            guard let self, let newConnection, self.currentConnection === newConnection else { return }
            self.currentConnection = nil
        }

        newConnection.interruptionHandler = { [weak self, weak newConnection] in
            guard let self, let newConnection, self.currentConnection === newConnection else { return }
            self.currentConnection = nil
        }

        currentConnection = newConnection
        newConnection.resume()

        return true
    }
}

extension IPCConnection: ProviderCommunication {
    // MARK: ProviderCommunication

    func register(_ completionHandler: @escaping (Bool) -> Void) {
        os_log("IPC.App registered")
        completionHandler(true)
    }

    func updateRule(appId: String, allowed: Bool) {
        os_log("\(Self.logPrefix)🔁 updateRule \(appId, privacy: .public) allowed=\(allowed, privacy: .public)")
        ruleUpdateHandler?(appId, allowed)
    }
}
