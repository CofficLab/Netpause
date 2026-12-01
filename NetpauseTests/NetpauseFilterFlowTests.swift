import NetworkExtension
import XCTest
@testable import Netpause

/// NEFilterFlow 便捷取值的空态守卫。
///
/// `NEFilterFlow` 只能由系统在过滤数据面构造，端点属性只读；单测用空壳
/// 实例覆盖「非 socket 流」「端点缺失」分支，正向取值由真机数据面验证。
final class NetpauseFilterFlowTests: XCTestCase {

    /// 非 socket 流没有端点：端口与主机名返回空串。
    func testNonSocketFlowReturnsEmptyHostAndPort() {
        let flow = NEFilterFlow()

        XCTAssertEqual(flow.getRemotePort(), "")
        XCTAssertEqual(flow.getHostname(), "")
    }

    /// socket 流但无对端端点：端口与主机名返回空串。
    func testSocketFlowWithoutEndpointReturnsEmptyHostAndPort() {
        let flow = NEFilterSocketFlow()

        XCTAssertEqual(flow.getRemotePort(), "")
        XCTAssertEqual(flow.getHostname(), "")
    }

    /// 系统未提供应用标识（sourceAppIdentifier 为 nil）时返回空串。
    func testAppIdFallsBackToEmptyString() {
        XCTAssertEqual(NEFilterFlow().getAppId(), "")
        XCTAssertEqual(NEFilterSocketFlow().getAppId(), "")
    }

    /// 应用唯一标识当前实现恒为空串（占位语义）。
    func testAppUniqueIdIsPlaceholder() {
        XCTAssertEqual(NEFilterFlow().getAppUniqueId(), "")
    }
}
