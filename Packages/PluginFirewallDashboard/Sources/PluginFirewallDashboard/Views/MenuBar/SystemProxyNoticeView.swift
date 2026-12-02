import LumiUI
import SwiftUI

/// 菜单栏列表顶部的系统代理提示。
///
/// 只在本机回环系统代理生效时出现：这类代理把应用流量改写成回环连接，
/// 内容过滤器看不到，按应用拦截对它无效，需要明确告诉用户原因与出路。
struct SystemProxyNoticeView: View {
    let proxy: SystemProxyInfo

    @LumiTheme private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.appMicro)
                .foregroundStyle(theme.warning)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text("System Proxy Detected")
                        .font(.appCaptionEmphasized)
                        .foregroundStyle(theme.textPrimary)

                    Spacer(minLength: 0)

                    Text(proxy.summary)
                        .font(.appMicro)
                        .foregroundStyle(theme.textTertiary)
                        .lineLimit(1)
                }

                Text("Traffic through the system proxy (such as Clash) bypasses Netpause, so per-app blocking has no effect. Turn off the system proxy or switch the proxy app to TUN mode.")
                    .font(.appMicro)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
                .fill(theme.warning.opacity(0.12))
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("netpause.proxyNotice")
    }
}

#Preview {
    SystemProxyNoticeView(
        proxy: SystemProxyInfo(kind: .https, host: "127.0.0.1", port: 7897)
    )
    .padding()
    .frame(width: 360)
}
