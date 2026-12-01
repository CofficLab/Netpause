import LumiUI
import ProviderFirewall
import SwiftUI

/// 弹窗头部右侧配件：防火墙状态指示 + 启停按钮。
///
/// 由 `HostStatusBarConfiguration.headerAccessory` 挂到品牌名 / 版本号一行的
/// 最右侧，替代原先面板内独立的状态行，省下一块纵向空间。状态与启停动作和
/// `FirewallMenuBarPopoverView` 共用同一个 `FirewallProviding` 契约；
/// 启动 / 停止失败时，错误信息以小字显示在按钮下方。
@MainActor
public struct FirewallHeaderAccessory: View {
    private let firewall: (any FirewallProviding)?

    @State private var snapshot: FirewallSnapshot
    @State private var isBusy = false
    @State private var errorMessage: String?

    @LumiTheme private var theme

    public init(firewall: (any FirewallProviding)?) {
        self.firewall = firewall
        _snapshot = State(initialValue: firewall?.snapshot ?? FirewallSnapshot(state: .unknown))
    }

    private var presentation: FirewallStatusPresentation {
        FirewallStatusPresentation(
            state: snapshot.state,
            isFilterResponding: snapshot.isFilterResponding,
            isIPCConnected: snapshot.isIPCConnected
        )
    }

    public var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(presentation.color)
                        .frame(width: 8, height: 8)
                    Text(presentation.title)
                        .font(.appCaption)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                }

                actionButton
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.appMicro)
                    .foregroundStyle(theme.error)
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
            }
        }
        .task { await observeState() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("netpause.menubar.firewall.header")
    }

    @ViewBuilder
    private var actionButton: some View {
        if snapshot.state.isRunning() {
            AppButton(String(localized: "Stop"), style: .secondary, size: .small, action: stop)
                .disabled(isBusy || !snapshot.canStop)
                .accessibilityIdentifier("netpause.menubar.firewall.stop")
        } else {
            AppButton(String(localized: "Start"), style: .primary, size: .small, action: start)
                .disabled(isBusy || !snapshot.canStart)
                .accessibilityIdentifier("netpause.menubar.firewall.start")
        }
    }

    private func observeState() async {
        guard let firewall else { return }
        snapshot = firewall.snapshot
        for await update in firewall.observe() {
            snapshot = update
        }
    }

    private func start() {
        guard let firewall else { return }
        isBusy = true
        errorMessage = nil
        Task {
            do {
                try await firewall.start()
            } catch {
                errorMessage = error.localizedDescription
            }
            isBusy = false
        }
    }

    private func stop() {
        guard let firewall else { return }
        isBusy = true
        errorMessage = nil
        Task {
            do {
                try await firewall.stop()
            } catch {
                errorMessage = error.localizedDescription
            }
            isBusy = false
        }
    }
}
