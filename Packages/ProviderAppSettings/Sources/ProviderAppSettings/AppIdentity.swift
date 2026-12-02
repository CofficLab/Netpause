import Foundation

/// 应用标识归一：把系统进程与 XPC 辅助进程折叠到用户直觉里的「应用」。
///
/// 纯函数，不依赖运行中应用表；调用方提供所属应用候选集。
public enum AppIdentity {
    /// 去掉系统进程的点前缀（无 Info.plist 标识的进程沿用 "." 前缀约定）。
    public static func canonical(_ appId: String) -> String {
        appId.hasPrefix(".") ? String(appId.dropFirst()) : appId
    }

    /// 把 `appId` 折叠到 `owners` 中以 "." 或 "-" 为边界的最长前缀应用。
    ///
    /// 点边界覆盖 XPC 子进程（`com.apple.Safari.PasswordBreachAgent`）；
    /// 连字符边界覆盖以签名标识上报的辅助进程，例如 Clash Verge 的特权
    /// helper 上报 `io.github.clash-verge-rev.clash-verge-rev-service-ipc`。
    /// 若该 id 本身是运行中的应用，精确匹配更长，不会被折叠。
    public static func owner(of appId: String, among owners: some Sequence<String>) -> String {
        let id = canonical(appId)
        guard !id.isEmpty else { return id }

        var best: String?
        for owner in owners where !owner.isEmpty {
            guard id == owner || id.hasPrefix(owner + ".") || id.hasPrefix(owner + "-") else { continue }
            if best.map({ owner.count > $0.count }) ?? true {
                best = owner
            }
        }
        return best ?? id
    }
}
