import CFNetwork
import Foundation
import SystemConfiguration

/// 指向本机的系统代理。
struct SystemProxyInfo: Equatable, Sendable {
    enum Kind: String, Sendable {
        case http = "HTTP"
        case https = "HTTPS"
        case socks = "SOCKS"
    }

    let kind: Kind
    let host: String
    let port: Int?

    /// 形如 `127.0.0.1:7897`；IPv6 地址加方括号。
    var address: String {
        let displayHost = host.contains(":") ? "[\(host)]" : host
        guard let port else { return displayHost }
        return "\(displayHost):\(port)"
    }

    /// 形如 `HTTPS · 127.0.0.1:7897`。
    var summary: String { "\(kind.rawValue) · \(address)" }
}

/// 检测本机回环系统代理（Clash 等代理应用的「系统代理」模式）。
///
/// 内容过滤器收不到回环流量（macOS 27.2 实测，显式回环规则也不投递），
/// 应用流量被系统代理改写成到 127.0.0.1 的连接后，按应用拦截对它不再
/// 生效。界面据此提示用户关闭系统代理或改用 TUN 模式。
///
/// 解析逻辑与系统 API 分离，`loopbackProxy(from:)` 可直接单测。
enum SystemProxyDetector {
    /// 从代理设置字典中取第一个启用的回环代理。
    ///
    /// 顺序为 HTTPS、HTTP、SOCKS：代理应用通常三者都指向同一地址，
    /// 展示其一即可。
    static func loopbackProxy(from settings: [String: Any]) -> SystemProxyInfo? {
        let candidates: [(SystemProxyInfo.Kind, String, String, String)] = [
            (.https, "HTTPSEnable", "HTTPSProxy", "HTTPSPort"),
            (.http, "HTTPEnable", "HTTPProxy", "HTTPPort"),
            (.socks, "SOCKSEnable", "SOCKSProxy", "SOCKSPort"),
        ]

        for (kind, enableKey, hostKey, portKey) in candidates {
            guard isEnabled(settings[enableKey]),
                  let host = settings[hostKey] as? String,
                  isLoopbackHost(host)
            else { continue }

            let port = (settings[portKey] as? NSNumber)?.intValue
            return SystemProxyInfo(kind: kind, host: host, port: port)
        }
        return nil
    }

    /// 读取当前系统代理；非回环代理（如公司代理）不影响按应用拦截，忽略。
    static func current() -> SystemProxyInfo? {
        if let unmanaged = CFNetworkCopySystemProxySettings() {
            let settings = unmanaged.takeRetainedValue() as? [String: Any]
            if let settings, let proxy = loopbackProxy(from: settings) {
                return proxy
            }
        }

        guard let store = SCDynamicStoreCreate(
            nil,
            "NetpauseSystemProxyDetector" as CFString,
            nil,
            nil
        ), let settings = SCDynamicStoreCopyProxies(store) as? [String: Any] else {
            return nil
        }
        return loopbackProxy(from: settings)
    }

    /// 回环地址：127.0.0.0/8、::1、localhost。
    static func isLoopbackHost(_ host: String) -> Bool {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalized = trimmed.hasPrefix("[") && trimmed.hasSuffix("]")
            ? String(trimmed.dropFirst().dropLast())
            : trimmed

        if normalized == "localhost" || normalized.hasSuffix(".localhost") {
            return true
        }
        if normalized == "::1" || normalized == "0:0:0:0:0:0:0:1" {
            return true
        }

        let octets = normalized.split(separator: ".", omittingEmptySubsequences: false)
        guard octets.count == 4, octets[0] == "127" else { return false }
        return octets.allSatisfy { UInt8($0) != nil }
    }

    private static func isEnabled(_ value: Any?) -> Bool {
        switch value {
        case let number as NSNumber:
            return number.boolValue
        case let bool as Bool:
            return bool
        default:
            return false
        }
    }
}
