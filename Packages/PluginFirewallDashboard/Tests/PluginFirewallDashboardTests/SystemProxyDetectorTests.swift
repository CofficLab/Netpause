import Foundation
import Testing
@testable import PluginFirewallDashboard

/// 系统代理检测测试。
///
/// 只断言纯解析逻辑：`loopbackProxy(from:)` 与 `isLoopbackHost(_:)` 不依赖
/// 开发机当前的代理配置，结果确定；`current()` 读取真实系统设置，不做断言。
@Suite("系统代理检测")
struct SystemProxyDetectorTests {

    // MARK: - 解析

    @Test("HTTP 回环代理被识别")
    func detectsHTTPLoopback() {
        let settings: [String: Any] = [
            "HTTPEnable": NSNumber(value: 1),
            "HTTPProxy": "127.0.0.1",
            "HTTPPort": NSNumber(value: 7897),
        ]

        let proxy = SystemProxyDetector.loopbackProxy(from: settings)
        #expect(proxy == SystemProxyInfo(kind: .http, host: "127.0.0.1", port: 7897))
        #expect(proxy?.summary == "HTTP · 127.0.0.1:7897")
    }

    @Test("SOCKS 回环代理被识别")
    func detectsSOCKSLoopback() {
        let settings: [String: Any] = [
            "SOCKSEnable": NSNumber(value: 1),
            "SOCKSProxy": "localhost",
            "SOCKSPort": NSNumber(value: 7890),
        ]

        let proxy = SystemProxyDetector.loopbackProxy(from: settings)
        #expect(proxy == SystemProxyInfo(kind: .socks, host: "localhost", port: 7890))
    }

    @Test("HTTPS 优先于 HTTP 与 SOCKS")
    func prefersHTTPS() {
        let settings: [String: Any] = [
            "HTTPEnable": NSNumber(value: 1),
            "HTTPProxy": "127.0.0.1",
            "HTTPPort": NSNumber(value: 7897),
            "HTTPSEnable": NSNumber(value: 1),
            "HTTPSProxy": "127.0.0.1",
            "HTTPSPort": NSNumber(value: 7897),
            "SOCKSEnable": NSNumber(value: 1),
            "SOCKSProxy": "127.0.0.1",
            "SOCKSPort": NSNumber(value: 7897),
        ]

        #expect(SystemProxyDetector.loopbackProxy(from: settings)?.kind == .https)
    }

    @Test("禁用的代理被忽略")
    func ignoresDisabledProxy() {
        let settings: [String: Any] = [
            "HTTPEnable": NSNumber(value: 0),
            "HTTPProxy": "127.0.0.1",
            "HTTPPort": NSNumber(value: 7897),
        ]

        #expect(SystemProxyDetector.loopbackProxy(from: settings) == nil)
    }

    @Test("非回环代理被忽略")
    func ignoresRemoteProxy() {
        let settings: [String: Any] = [
            "HTTPEnable": NSNumber(value: 1),
            "HTTPProxy": "10.0.0.1",
            "HTTPPort": NSNumber(value: 8080),
        ]

        #expect(SystemProxyDetector.loopbackProxy(from: settings) == nil)
    }

    @Test("缺少端口时仍识别回环代理")
    func detectsLoopbackWithoutPort() {
        let settings: [String: Any] = [
            "HTTPSEnable": NSNumber(value: 1),
            "HTTPSProxy": "::1",
        ]

        let proxy = SystemProxyDetector.loopbackProxy(from: settings)
        #expect(proxy == SystemProxyInfo(kind: .https, host: "::1", port: nil))
        #expect(proxy?.summary == "HTTPS · [::1]")
    }

    // MARK: - 地址判断

    @Test("回环地址")
    func recognizesLoopbackHosts() {
        for host in [
            "127.0.0.1",
            "127.1.2.3",
            "127.255.255.255",
            "localhost",
            "LocalHost",
            "proxy.localhost",
            "::1",
            "0:0:0:0:0:0:0:1",
            "[::1]",
            " 127.0.0.1 ",
        ] {
            #expect(SystemProxyDetector.isLoopbackHost(host), "\(host) 应识别为回环地址")
        }
    }

    @Test("非回环地址")
    func rejectsNonLoopbackHosts() {
        for host in [
            "",
            "10.0.0.1",
            "192.168.1.1",
            "128.0.0.1",
            "127.0.0.999",
            "127.0.0",
            "localhost.example.com",
            "2001:db8::1",
        ] {
            #expect(!SystemProxyDetector.isLoopbackHost(host), "\(host) 不应识别为回环地址")
        }
    }
}
