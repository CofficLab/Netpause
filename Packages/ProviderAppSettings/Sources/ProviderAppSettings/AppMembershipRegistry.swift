import Foundation

/// 会话内「规范应用 → 被折叠的原始 app id」映射。
///
/// 决策路径在折叠时就地登记，界面据此说明一行聚合了哪些进程；
/// 只记录与所属应用不同的 id，主应用自身不进成员列表。
@MainActor
public final class AppMembershipRegistry {
    public static let shared = AppMembershipRegistry()

    private var membersByOwner: [String: Set<String>] = [:]

    public init() {}

    /// 登记一条折叠关系；重复登记幂等。
    public func record(rawId: String, owner: String) {
        let canonicalRaw = AppIdentity.canonical(rawId)
        guard !canonicalRaw.isEmpty, !owner.isEmpty, canonicalRaw != owner else { return }
        membersByOwner[owner, default: []].insert(canonicalRaw)
    }

    /// 某个规范应用名下被折叠的原始 id（按字典序）。
    public func members(of owner: String) -> [String] {
        (membersByOwner[owner] ?? []).sorted()
    }

    public func removeAll() {
        membersByOwner.removeAll()
    }
}
