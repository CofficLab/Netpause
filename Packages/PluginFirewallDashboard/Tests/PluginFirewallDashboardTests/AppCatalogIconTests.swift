import AppKit
import Testing
@testable import PluginFirewallDashboard

/// 应用退出后图标仍可解析：未运行的应用回退到已安装 bundle 的图标。
@MainActor
@Suite("应用目录图标")
struct AppCatalogIconTests {

    @Test("未运行但已安装的应用从 bundle 取图标")
    func resolvesIconForInstalledApp() throws {
        let id = try #require(installedNotRunningAppId())
        let catalog = AppCatalog()

        #expect(catalog.icon(for: id) != nil)
    }

    @Test("无法解析的应用不返回图标")
    func unknownAppHasNoIcon() {
        let catalog = AppCatalog()

        #expect(catalog.icon(for: "netpause.test.\(UUID().uuidString)") == nil)
    }

    /// 找一个已安装但当前未运行、且 LaunchServices 能解析的应用。
    private func installedNotRunningAppId() -> String? {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let directories = [
            "/System/Applications",
            "/System/Applications/Utilities",
            "/Applications",
        ]
        for directory in directories {
            let urls = (try? FileManager.default.contentsOfDirectory(
                at: URL(fileURLWithPath: directory),
                includingPropertiesForKeys: nil
            )) ?? []
            for url in urls where url.pathExtension == "app" {
                guard let id = Bundle(url: url)?.bundleIdentifier,
                      !running.contains(id),
                      NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil
                else { continue }
                return id
            }
        }
        return nil
    }
}
