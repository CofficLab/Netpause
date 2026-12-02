import Foundation
import XCTest
@testable import ProviderAppSettings

/// 应用标识归一：点前缀与 XPC 子进程折叠到所属应用。
final class AppIdentityTests: XCTestCase {

    func testCanonicalStripsDotPrefix() {
        XCTAssertEqual(AppIdentity.canonical(".com.apple.Safari"), "com.apple.Safari")
        XCTAssertEqual(AppIdentity.canonical("com.apple.Safari"), "com.apple.Safari")
        XCTAssertEqual(AppIdentity.canonical(""), "")
    }

    func testOwnerMatchesExactBundleId() {
        let owners = ["com.apple.Safari", "com.google.Chrome"]
        XCTAssertEqual(
            AppIdentity.owner(of: "com.apple.Safari", among: owners),
            "com.apple.Safari"
        )
    }

    func testOwnerFoldsXPCChildToRunningOwner() {
        let owners = ["com.apple.Safari", "com.google.Chrome"]
        for child in [
            "com.apple.Safari.PasswordBreachAgent",
            "com.apple.Safari.SearchHelper",
            ".com.apple.Safari",
        ] {
            XCTAssertEqual(
                AppIdentity.owner(of: child, among: owners),
                "com.apple.Safari",
                "child \(child) 应归到 Safari"
            )
        }
    }

    func testOwnerRequiresDotBoundary() {
        let owners = ["com.apple.Safari"]
        XCTAssertEqual(
            AppIdentity.owner(of: "com.apple.SafariTechnologyPreview", among: owners),
            "com.apple.SafariTechnologyPreview"
        )
    }

    func testOwnerFoldsHyphenSignedHelperToRunningOwner() {
        let owners = ["io.github.clash-verge-rev.clash-verge-rev"]
        XCTAssertEqual(
            AppIdentity.owner(
                of: "io.github.clash-verge-rev.clash-verge-rev-service-ipc",
                among: owners
            ),
            "io.github.clash-verge-rev.clash-verge-rev"
        )
    }

    func testOwnerPrefersExactRunningAppOverHyphenPrefix() {
        let owners = ["com.foo", "com.foo-bar"]
        XCTAssertEqual(
            AppIdentity.owner(of: "com.foo-bar", among: owners),
            "com.foo-bar"
        )
        XCTAssertEqual(
            AppIdentity.owner(of: "com.foo-bar.helper", among: owners),
            "com.foo-bar"
        )
    }

    func testOwnerRequiresSeparatorBeforeSuffix() {
        let owners = ["com.alpha"]
        XCTAssertEqual(
            AppIdentity.owner(of: "com.alphabet", among: owners),
            "com.alphabet"
        )
    }

    func testOwnerPrefersLongestMatch() {
        let owners = ["com.foo", "com.foo.bar"]
        XCTAssertEqual(
            AppIdentity.owner(of: "com.foo.bar.helper", among: owners),
            "com.foo.bar"
        )
    }

    func testOwnerWithoutMatchKeepsCanonicalId() {
        XCTAssertEqual(
            AppIdentity.owner(of: ".com.apple.mDNSResponder", among: []),
            "com.apple.mDNSResponder"
        )
    }
}
