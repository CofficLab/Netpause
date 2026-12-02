import ProviderAppSettings
import XCTest
@testable import PluginFirewall

@MainActor
final class AppOwnerResolverMembershipTests: XCTestCase {

    func testCanonicalRecordsFoldedHelper() {
        let registry = AppMembershipRegistry()
        let resolver = AppOwnerResolver(
            owners: ["com.foo"],
            observesWorkspace: false,
            registry: registry
        )

        XCTAssertEqual(resolver.canonical("com.foo-service-ipc"), "com.foo")
        XCTAssertEqual(registry.members(of: "com.foo"), ["com.foo-service-ipc"])
    }

    func testUnfoldedIDIsNotRecorded() {
        let registry = AppMembershipRegistry()
        let resolver = AppOwnerResolver(
            owners: ["com.foo"],
            observesWorkspace: false,
            registry: registry
        )

        XCTAssertEqual(resolver.canonical("com.other"), "com.other")
        XCTAssertEqual(registry.members(of: "com.other"), [])
        XCTAssertEqual(registry.members(of: "com.foo"), [])
    }
}
