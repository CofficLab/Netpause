import XCTest
@testable import ProviderAppSettings

@MainActor
final class AppMembershipRegistryTests: XCTestCase {

    func testRecordsOnlyFoldedIDs() {
        let registry = AppMembershipRegistry()
        registry.record(rawId: "com.foo-service-ipc", owner: "com.foo")
        registry.record(rawId: ".com.foo.helper", owner: "com.foo")
        registry.record(rawId: "com.foo", owner: "com.foo")

        XCTAssertEqual(
            registry.members(of: "com.foo"),
            ["com.foo-service-ipc", "com.foo.helper"]
        )
    }

    func testRepeatedRecordsAreIdempotent() {
        let registry = AppMembershipRegistry()
        registry.record(rawId: "com.foo-service-ipc", owner: "com.foo")
        registry.record(rawId: "com.foo-service-ipc", owner: "com.foo")

        XCTAssertEqual(registry.members(of: "com.foo"), ["com.foo-service-ipc"])
    }

    func testOwnersAreTrackedSeparately() {
        let registry = AppMembershipRegistry()
        registry.record(rawId: "com.foo.helper", owner: "com.foo")
        registry.record(rawId: "com.bar.helper", owner: "com.bar")

        XCTAssertEqual(registry.members(of: "com.foo"), ["com.foo.helper"])
        XCTAssertEqual(registry.members(of: "com.bar"), ["com.bar.helper"])
        XCTAssertEqual(registry.members(of: "com.baz"), [])
    }
}
