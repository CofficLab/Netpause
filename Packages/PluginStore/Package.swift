// swift-tools-version: 6.0
// PluginStore：Netpause 的商店装配层。
//
// 商店的逻辑与 UI 来自共享的 LumiPluginStore；本包提供 Netpause 的商品表、
// 装配配置，以及把共享插件桥接到应用内契约 `StoreProviding` 的适配层。
import PackageDescription

let package = Package(
    name: "PluginStore",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "PluginStore", targets: ["PluginStore"])
    ],
    dependencies: [
        .package(url: "https://github.com/lumi-softworks/LumiKernel.git", from: "1.1.0"),
        .package(url: "https://github.com/lumi-softworks/LumiPluginStore.git", from: "1.0.1"),
        .package(url: "https://github.com/lumi-softworks/LumiProviders.git", from: "1.21.0"),
        // LumiStoreConfiguration.Commerce.init 的跨模块默认参数会把
        // KitStoreKit.StoreKitSubscriptionAggregator 的符号物化进调用方
        // （本包 .o），Xcode 的包产品框架独立链接必须直接带上 KitStoreKit。
        .package(url: "https://github.com/lumi-softworks/LumiStoreKit.git", from: "1.0.4"),
        .package(name: "ProviderStoreKit", path: "../ProviderStoreKit"),
    ],
    targets: [
        .target(
            name: "PluginStore",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiPluginStore", package: "LumiPluginStore"),
                .product(name: "KitStoreKit", package: "LumiStoreKit"),
                .product(name: "ProviderStore", package: "LumiProviders"),
                "ProviderStoreKit",
            ],
            path: "Sources/PluginStore",
            resources: [.process("Resources/Localizable.xcstrings")]
        ),
        .testTarget(
            name: "PluginStoreTests",
            dependencies: [
                "PluginStore",
                .product(name: "ProviderStore", package: "LumiProviders"),
                "ProviderStoreKit",
            ],
            path: "Tests/PluginStoreTests"
        ),
    ]
)
