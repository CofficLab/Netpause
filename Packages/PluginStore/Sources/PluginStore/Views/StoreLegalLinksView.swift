import LumiUI
import SwiftUI

// MARK: - 法律链接

/// 商店底部的法律链接：隐私政策与许可协议。
///
/// App Store 审核要求订阅类商品在**购买前**可读到这两份文档，因此链接
/// 必须出现在商品列表所在的同一页。
struct StoreLegalLinksView: View {
    @LumiTheme private var theme

    static var privacyURL: URL? {
        URL(string: "https://coffic.cn/privacy")
    }

    static var licenseURL: URL? {
        URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
    }

    var body: some View {
        if let privacyURL = Self.privacyURL,
           let licenseURL = Self.licenseURL {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: AppUI.Spacing.md) {
                    link(privacyURL, title: String(localized: "Privacy Policy"), icon: "hand.raised.fill")
                    link(licenseURL, title: String(localized: "License Agreement"), icon: "doc.text.fill")
                }

                // 窄屏（iPhone）放不下时改为竖排，避免链接被截断。
                VStack(spacing: AppUI.Spacing.xs) {
                    link(privacyURL, title: String(localized: "Privacy Policy"), icon: "hand.raised.fill")
                    link(licenseURL, title: String(localized: "License Agreement"), icon: "doc.text.fill")
                }
            }
            .foregroundStyle(theme.primary)
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private func link(_ url: URL, title: String, icon: String) -> some View {
        Link(destination: url) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: icon)
            }
            .font(AppUI.Typography.footnote)
        }
    }
}
