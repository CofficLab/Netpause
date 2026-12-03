import Foundation
import NetpauseIPCContracts
import NetworkExtension
import SystemExtensions
import XCTest
@testable import PluginFirewall

/// 构造测试用的假系统扩展 Bundle（带 Info.plist）。
///
/// 生产环境由 `FirewallExtensionBundle.load()` 从 App bundle 里定位扩展；
/// 单测进程没有 App bundle，这里手工造一个最小 bundle 覆盖
/// 「扩展存在」时的分支。
enum FakeExtensionBundleFactory {

    struct Descriptor {
        var bundleIdentifier: String
        var version: String
        var shortVersion: String
        var machServiceName: String?
        /// 是否写入 CFBundleVersion（缺失时 `currentExtensionVersion` 应为 nil）。
        var includesVersion: Bool = true
        var includesShortVersion: Bool = true
    }

    static func make(_ descriptor: Descriptor) -> Bundle? {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FakeExtension-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            return nil
        }

        var info: [String: Any] = [
            "CFBundleIdentifier": descriptor.bundleIdentifier,
            "CFBundleName": "FakeExtension",
            "CFBundlePackageType": "XPC!",
        ]
        if descriptor.includesVersion {
            info["CFBundleVersion"] = descriptor.version
        }
        if descriptor.includesShortVersion {
            info["CFBundleShortVersionString"] = descriptor.shortVersion
        }
        if let machServiceName = descriptor.machServiceName {
            info["NetworkExtension"] = ["NEMachServiceName": machServiceName]
        }

        guard let data = try? PropertyListSerialization.data(
            fromPropertyList: info,
            format: .xml,
            options: 0
        ) else {
            return nil
        }
        let plistURL = directory.appendingPathComponent("Info.plist")
        guard (try? data.write(to: plistURL)) != nil else {
            return nil
        }
        return Bundle(url: directory)
    }
}

/// `SystemFirewallAdapter` 在「扩展存在」时的版本信息分支。
@MainActor
final class SystemFirewallAdapterBundleTests: XCTestCase {

    func testCurrentExtensionVersionReadsBundleInfo() {
        let bundle = FakeExtensionBundleFactory.make(.init(
            bundleIdentifier: "com.coffic.test.extension",
            version: "2.3",
            shortVersion: "2.3.1",
            machServiceName: nil
        ))
        guard let bundle else {
            return XCTFail("无法构造测试用扩展 bundle")
        }

        let adapter = SystemFirewallAdapter(extensionBundle: bundle)
        let version = adapter.currentExtensionVersion

        XCTAssertEqual(version?.version, "2.3")
        XCTAssertEqual(version?.shortVersion, "2.3.1")
        XCTAssertEqual(version?.identifier, "com.coffic.test.extension")
    }

    func testCurrentExtensionVersionIsNilWhenBundleLacksVersion() {
        let bundle = FakeExtensionBundleFactory.make(.init(
            bundleIdentifier: "com.coffic.test.extension",
            version: "",
            shortVersion: "",
            machServiceName: nil,
            includesVersion: false,
            includesShortVersion: false
        ))
        guard let bundle else {
            return XCTFail("无法构造测试用扩展 bundle")
        }

        let adapter = SystemFirewallAdapter(extensionBundle: bundle)

        XCTAssertNil(adapter.currentExtensionVersion)
    }
}

/// 过滤器配置观察者对系统通知的响应。
@MainActor
final class FilterConfigurationObserverTests: XCTestCase {

    func testObserverHandlerReceivesCurrentFilterEnabledState() async {
        let adapter = SystemFirewallAdapter(extensionBundle: nil)
        let box = FilterEnabledBox()
        let received = expectation(description: "observerHandler")

        adapter.addFilterConfigurationObserver {
            box.value = true
            received.fulfill()
        }

        NotificationCenter.default.post(name: .NEFilterConfigurationDidChange, object: nil)

        await fulfillment(of: [received], timeout: 5)
        // 观察者只发信号，不自己读 NEFilterManager（会拿到陈旧副本）。
        XCTAssertEqual(box.value, true)
    }
}

/// 跨闭包传递观察结果的可变盒子。
@MainActor
final class FilterEnabledBox {
    var value: Bool?
}

/// NSXPC 适配器在「扩展存在」时的注册路径。
@MainActor
final class NSXPCAdapterWithBundleTests: XCTestCase {

    func testRegisterWithFakeBundleFailsGracefully() async {
        let bundle = FakeExtensionBundleFactory.make(.init(
            bundleIdentifier: "com.coffic.test.extension",
            version: "1.0",
            shortVersion: "1.0",
            machServiceName: "com.coffic.test.mockservice"
        ))
        guard let bundle else {
            return XCTFail("无法构造测试用扩展 bundle")
        }

        // 用独立的 defaults 域隔离「上次成功端点」记忆，避免测试互相影响。
        let suiteName = "NetpauseTests.IPC.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let adapter = NSXPCFirewallIPCAdapter(extensionBundle: bundle, defaults: defaults)
        // exportedAppCommunication 是弱引用，必须由测试持有强引用。
        let communication = StubAppCommunication()
        adapter.exportedAppCommunication = communication
        defer { _ = communication }

        // 测试用的 Mach service 并不存在，注册必然失败；
        // 这里验证的是「失败被收敛为 false，而不是崩溃或挂起」。
        let registered = await adapter.register()

        XCTAssertFalse(registered)

        // 失败后连接已清理，重复注销是安全的。
        adapter.unregister()
    }
}

/// 端点名候选：新端点优先，旧端点兜底。
final class FirewallMachServiceNamesTests: XCTestCase {

    func testCandidatesPreferCurrentNameOnlyWithoutLastKnown() {
        XCTAssertEqual(
            FirewallMachServiceNames.candidates(current: "ext.142", lastKnown: nil),
            ["ext.142"]
        )
    }

    func testCandidatesFallBackToLastKnownName() {
        XCTAssertEqual(
            FirewallMachServiceNames.candidates(current: "ext.142", lastKnown: "ext.141"),
            ["ext.142", "ext.141"]
        )
    }

    func testCandidatesDeduplicateSameName() {
        XCTAssertEqual(
            FirewallMachServiceNames.candidates(current: "ext.142", lastKnown: "ext.142"),
            ["ext.142"]
        )
        XCTAssertEqual(
            FirewallMachServiceNames.candidates(current: "ext.142", lastKnown: ""),
            ["ext.142"]
        )
    }
}

/// 系统扩展请求提交路径。
@MainActor
final class SystemExtensionRequestSubmissionTests: XCTestCase {

    func testSubmitRequestWithFakeBundleDoesNotCrash() {
        let bundle = FakeExtensionBundleFactory.make(.init(
            bundleIdentifier: "com.coffic.test.extension",
            version: "1.0",
            shortVersion: "1.0",
            machServiceName: nil
        ))
        guard let bundle else {
            return XCTFail("无法构造测试用扩展 bundle")
        }

        let adapter = SystemFirewallAdapter(extensionBundle: bundle)

        // 扩展标识并不存在，提交后由系统异步回调失败；
        // 这里验证的是「请求能构造并提交，且不会让进程崩溃」。
        adapter.submitSystemExtensionRequest(.properties)
        adapter.submitSystemExtensionRequest(.activate)
    }
}
