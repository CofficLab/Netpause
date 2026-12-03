import Foundation
import NetworkExtension
import XCTest
@testable import Netpause

/// Bridge IPC 连接的防御路径：重复注册幂等、未注册时静默降级。
///
/// 真实 XPC 链路依赖系统扩展与 mach service，不在单测范围内；
/// 这里用未 resume 的连接对象模拟「已注册」状态验证守卫分支。
final class NetpauseIPCConnectionTests: XCTestCase {

    // MARK: - register

    /// 已有连接时 register 立即返回成功，不替换现有连接。
    func testRegisterIsIdempotentWhenAlreadyConnected() {
        let ipc = IPCConnection()
        let existing = NSXPCConnection(machServiceName: "com.yueyi.Netpause.tests.dummy")
        ipc.currentConnection = existing
        let delegate = TestAppCommunication()

        let completion = expectation(description: "register completion")
        ipc.register(withExtension: .main, delegate: delegate) { success in
            XCTAssertTrue(success, "已注册的重复 register 应返回成功")
            completion.fulfill()
        }
        wait(for: [completion], timeout: 1)

        XCTAssertTrue(ipc.currentConnection === existing, "重复注册不应替换现有连接")
        XCTAssertTrue(ipc.delegate === delegate, "register 应记录调用方传入的 App 通信委托")
    }

    // MARK: - promptUser

    /// App 未注册时无法弹窗：返回 false（调用方按放行兜底）。
    func testPromptUserReturnsFalseWithoutConnection() {
        let ipc = IPCConnection()

        let prompted = ipc.promptUser(flow: NEFilterFlow(), responseHandler: { _ in })

        XCTAssertFalse(prompted)
    }

    // MARK: - 静默通道

    /// 未注册时扩展日志与流量上报静默丢弃（高频数据不应刷错误日志）。
    func testLogAndTrafficReportWithoutConnectionAreSilentNoOps() {
        let ipc = IPCConnection()

        ipc.log("unit-test message")
        ipc.reportNetworkTraffic([["appId": "app.a", "bytesIn": 1, "bytesOut": 2, "elapsed": 1.0]])

        XCTAssertNil(ipc.currentConnection)
    }

    // MARK: - Listener 退避重建

    /// 端点尚未接受连接时（绑定失败后 resume 不报错），退避重试会重建 listener。
    func testListenerRetryRecreatesListenerWhileNotConnected() {
        let ipc = IPCConnection()
        ipc.startListener(machServiceName: "Y6HZ9JJYV6.com.yueyi.Netpause.tests.listener")
        defer { ipc.cancelListenerRetries() }
        XCTAssertEqual(ipc.listenerStartCount, 1)

        ipc.retryListenerIfNeeded()

        XCTAssertEqual(ipc.listenerStartCount, 2)
    }

    /// 已有连接时不重建 listener。
    func testListenerRetryIsSkippedWhenConnected() {
        let ipc = IPCConnection()
        let name = "Y6HZ9JJYV6.com.yueyi.Netpause.tests.listener"
        ipc.startListener(machServiceName: name)
        defer { ipc.cancelListenerRetries() }

        ipc.currentConnection = NSXPCConnection(machServiceName: name)
        ipc.retryListenerIfNeeded()

        XCTAssertEqual(ipc.listenerStartCount, 1)
    }

    /// 连接被接受过之后，App 断连不应触发 listener 重建（监听本身是好的）。
    func testListenerRetryStopsAfterAnyConnectionWasAccepted() {
        let ipc = IPCConnection()
        let name = "Y6HZ9JJYV6.com.yueyi.Netpause.tests.listener"
        ipc.startListener(machServiceName: name)
        defer { ipc.cancelListenerRetries() }

        let listener = NSXPCListener(machServiceName: name)
        let accepted = NSXPCConnection(machServiceName: name)
        XCTAssertTrue(ipc.listener(listener, shouldAcceptNewConnection: accepted))

        ipc.currentConnection = nil
        ipc.retryListenerIfNeeded()

        XCTAssertEqual(ipc.listenerStartCount, 1)
    }
}

/// AppCommunication 契约的空实现（守卫路径不触达回调）。
final class TestAppCommunication: NSObject, AppCommunication {
    var promptCalls: [(id: String, hostname: String, port: String)] = []

    func promptUser(id: String, hostname: String, port: String, direction: NETrafficDirection, responseHandler: @escaping (Bool) -> Void) {
        promptCalls.append((id, hostname, port))
        responseHandler(true)
    }

    func needApproval() {}

    func extensionLog(_ words: String) {}

    func reportNetworkTraffic(_ samples: NSArray) {}
}
