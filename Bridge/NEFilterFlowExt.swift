import Foundation
import Network
import NetworkExtension
import OSLog
import Security
import SwiftUI

/// 责任进程映射：把 XPC 网络服务（如 com.apple.WebKit.Networking）归属到
/// 发起它的应用（如 Safari）。
///
/// NetworkExtension 的审计令牌指向持有 socket 的进程；Safari 的网页连接由
/// WebKit 网络 XPC 服务建立，直接解析只能得到 `com.apple.WebKit.Networking`。
/// 内核导出的私有接口 `responsibility_get_pid_responsible_for_pid` 返回其
/// 责任进程 pid（`launchctl procinfo` 里同名的 responsible pid）。符号或调用
/// 不可用时返回 nil，调用方回退到原始 pid，行为与旧版一致。
final class ProcessResponsibility: @unchecked Sendable {
    static let shared = ProcessResponsibility()

    private typealias Fn = @convention(c) (Int32) -> Int32

    private let resolve: Fn?
    private let lock = NSLock()
    private var cache: [pid_t: pid_t] = [:]

    private init() {
        let handle = dlopen("/usr/lib/system/libsystem_kernel.dylib", RTLD_NOW)
            ?? dlopen(nil, RTLD_NOW)
        if let handle,
           let symbol = dlsym(handle, "responsibility_get_pid_responsible_for_pid") {
            resolve = unsafeBitCast(symbol, to: Fn.self)
        } else {
            resolve = nil
        }
    }

    /// - Returns: 与 `pid` 不同的责任进程 pid；无法解析或指向自身时 nil。
    func responsiblePid(of pid: pid_t) -> pid_t? {
        lock.lock()
        if let cached = cache[pid] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let resolve else { return nil }
        let result = pid_t(resolve(Int32(pid)))
        // launchd 是系统守护进程的默认责任方，不代表真实应用，按无映射处理。
        guard result > 0, result != pid, result != 1 else { return nil }

        lock.lock()
        cache[pid] = result
        lock.unlock()
        os_log(.debug, "🧭 responsible pid=\(pid, privacy: .public) -> \(result, privacy: .public)")
        return result
    }
}

/// 按审计令牌解析流的「源应用」标识。
///
/// `sourceAppAuditToken` 指向对流量负责的应用（WebKit.Networking 之类的
/// XPC 进程会把责任方指向 Safari），比 iOS-only 的 `sourceAppIdentifier`
/// 更能代表用户的直觉「谁在联网」。解析走 SecCode 签名信息：
/// 有 Info.plist 用 CFBundleIdentifier；纯系统进程没有 Bundle，沿用旧约定
/// 加 "." 前缀（如 ".com.apple.mDNSResponder"）。
final class AppIdentifierResolver: @unchecked Sendable {
    static let shared = AppIdentifierResolver()

    private let lock = NSLock()
    private var cache: [pid_t: String] = [:]
    private var order: [pid_t] = []
    private var orderHead = 0
    private static let capacity = 512

    /// 解析失败不缓存：失败的 pid 多半是权限/时序问题，下次流还会重试。
    func identifier(forPid pid: pid_t) -> String? {
        lock.lock()
        if let cached = cache[pid] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let resolved = Self.resolve(pid: pid) else { return nil }

        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[pid] {
            return cached
        }
        evictIfNeededLocked()
        cache[pid] = resolved
        order.append(pid)
        return resolved
    }

    private func evictIfNeededLocked() {
        guard cache.count >= Self.capacity else { return }
        while orderHead < order.count, cache.count >= Self.capacity {
            cache.removeValue(forKey: order[orderHead])
            orderHead += 1
        }
        if orderHead > Self.capacity {
            order.removeFirst(orderHead)
            orderHead = 0
        }
    }

    private static func resolve(pid: pid_t) -> String? {
        var code: SecCode?
        let attributes = [kSecGuestAttributePid as String: NSNumber(value: pid)] as CFDictionary
        guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &code) == errSecSuccess,
              let code else { return nil }

        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess,
              let staticCode else { return nil }

        var signingInfo: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &signingInfo) == errSecSuccess,
              let info = signingInfo as? [String: Any] else { return nil }

        if let plist = info[kSecCodeInfoPList as String] as? [String: Any],
           let bundleID = plist["CFBundleIdentifier"] as? String,
           !bundleID.isEmpty {
            return bundleID
        }
        if let identifier = info[kSecCodeInfoIdentifier as String] as? String,
           !identifier.isEmpty {
            return "." + identifier
        }
        return nil
    }
}

extension NEFilterFlow {
    /// 获取对端端口号（事件与决策里的 `port` 描述的是对端）。
    /// - Returns: 对端端口号字符串，如果无法获取则返回空字符串
    func getRemotePort() -> String {
        guard let socketFlow = self as? NEFilterSocketFlow else {
            return ""
        }

        guard let endpoint = socketFlow.remoteFlowEndpoint else { return "" }
        switch endpoint {
        case let .hostPort(_, port):
            return String(describing: port)
        default:
            return ""
        }
    }

    /// 获取对端主机名（localFlowEndpoint 是本机地址，不能作为连接目标记录）。
    /// - Returns: 对端主机字符串，如果无法获取则返回空字符串
    func getHostname() -> String {
        guard let socketFlow = self as? NEFilterSocketFlow else {
            return ""
        }

        guard let endpoint = socketFlow.remoteFlowEndpoint else { return "" }
        switch endpoint {
        case let .hostPort(host, _):
            return String(describing: host)
        default:
            return ""
        }
    }

    /// 获取应用程序标识符（优先用审计令牌解析源应用，KVC 作兜底）
    /// - Returns: 应用程序标识符字符串，如果无法获取则返回空字符串
    func getAppId() -> String {
        for pid in sourceAppPids() {
            // XPC 网络服务把 socket 记在自己名下：先按责任进程归属到发起应用。
            if let responsible = ProcessResponsibility.shared.responsiblePid(of: pid),
               let identifier = AppIdentifierResolver.shared.identifier(forPid: responsible) {
                return identifier
            }
            if let identifier = AppIdentifierResolver.shared.identifier(forPid: pid) {
                return identifier
            }
        }
        return self.value(forKey: "sourceAppIdentifier") as? String ?? ""
    }

    /// 源应用 pid，退到建流进程（XPC 服务）pid；两者都可能为空。
    private func sourceAppPids() -> [pid_t] {
        var pids: [pid_t] = []
        if let pid = Self.pid(from: sourceAppAuditToken) { pids.append(pid) }
        if let pid = Self.pid(from: sourceProcessAuditToken), !pids.contains(pid) { pids.append(pid) }
        return pids
    }

    /// `audit_token_t` 是 8 个 uint32 的结构体（mach_types.defs），pid 在第 6 个
    /// 分量；`audit_token_to_pid` 未导出，直接按偏移解析。
    private static func pid(from token: Data?) -> pid_t? {
        guard let token,
              token.count >= MemoryLayout<audit_token_t>.size else { return nil }
        let pid = token.withUnsafeBytes { raw -> pid_t in
            pid_t(bitPattern: raw.loadUnaligned(
                fromByteOffset: MemoryLayout<UInt32>.size * 5,
                as: UInt32.self
            ))
        }
        return pid > 0 ? pid : nil
    }

    /// 获取应用程序唯一标识符
    /// - Returns: 应用程序唯一标识符字符串，当前实现返回空字符串
    func getAppUniqueId() -> String {
        return ""
    }
}
