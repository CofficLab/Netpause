import Foundation
import SwiftUI

extension SmartApp {
    /// 获取系统应用
    /// - Parameter id: 应用ID
    /// - Returns: 应用
    static func getSystemApp(_ id: String) -> SmartApp? {
        // 遍历系统应用，如果找到则返回
        for app in allSystemApps {
            if app.id == id {
                return app
            }
        }
        
        // 如果没找到与定义的系统应用，但ID以.开头，表示是系统应用，返回未知的系统应用
        if id.hasPrefix(".") {
            return SmartApp(
                id: id,
                name: String(localized: "Unknown System App"),
                isSystemApp: true,
                hidden: true
            )
        }
        
        return nil
    }

    
    static let allSystemApps: [SmartApp] = [
        // MARK: - 网络与连接
        
        SmartApp(
            id: ".com.apple.mDNSResponder",
            name: String(localized: "DNS Service"),
            summary: String(localized: "负责域名解析，将网址转换为 IP 地址"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.configd",
            name: String(localized: "Configuration Daemon"),
            summary: String(localized: "管理系统网络配置，包括 DNS、代理和接口状态"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.netbiosd",
            name: String(localized: "NetBIOS Daemon"),
            summary: String(localized: "支持 Windows 网络环境中的文件和打印机共享发现"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.apsd",
            name: String(localized: "Apple Push Service Daemon"),
            summary: String(localized: "接收 Apple 服务器的推送通知，为应用和系统传递消息"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.ssh",
            name: String(localized: "SSH Service"),
            summary: String(localized: "提供安全 Shell 远程登录服务"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.networkserviceproxy",
            name: String(localized: "Network Service Proxy"),
            summary: String(localized: "管理系统网络服务代理和 VPN 连接"),
            isSystemApp: true,
            hidden: true
        ),
        
        // MARK: - iCloud 与账户
        
        SmartApp(
            id: ".com.apple.cloudd",
            name: String(localized: "iCloud Daemon"),
            summary: String(localized: "管理 iCloud 数据同步，包括联系人、日历和备忘录"),
            isSystemApp: true,
            hidden: false
        ),
        
        SmartApp(
            id: ".com.apple.bird",
            name: String(localized: "iCloud Data Sync and File System Management"),
            summary: String(localized: "负责 iCloud Drive 文件同步和文档存储管理"),
            isSystemApp: true,
            hidden: false
        ),
        
        SmartApp(
            id: ".com.apple.appleaccountd",
            name: String(localized: "Apple Account Daemon"),
            summary: String(localized: "管理 Apple ID 登录状态和账户信息同步"),
            isSystemApp: true,
            hidden: true
        ),

        SmartApp(
            id: "com.apple.identityservicesd",
            name: "Identity Services Daemon",
            summary: String(localized: "提供 iMessage、FaceTime 与 Apple ID 的身份认证服务"),
            isSystemApp: true,
            hidden: true
        ),
        
        // MARK: - 设备发现与连接
        
        SmartApp(
            id: ".com.apple.AMPDeviceDiscoveryAgent",
            name: String(localized: "Device Discovery Agent"),
            summary: String(localized: "通过 Bonjour 发现局域网内的 Apple 设备"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.usbmuxd",
            name: String(localized: "USB Multiplexing Daemon"),
            summary: String(localized: "管理通过 USB 连接的 iPhone、iPad 等 iOS 设备通信"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.CoreDevice.remotepairingd",
            name: String(localized: "Remote Pairing Daemon"),
            summary: String(localized: "处理 Apple 设备间的远程配对，如 AirPlay 和接力"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.AirPlayXPCHelper",
            name: String(localized: "AirPlay Helper"),
            summary: String(localized: "支持 AirPlay 投屏和音频传输到 Apple TV 等接收器"),
            isSystemApp: true,
            hidden: true
        ),
        
        // MARK: - 位置服务
        
        SmartApp(
            id: ".com.apple.geod",
            name: String(localized: "Location Services"),
            summary: String(localized: "为应用提供 GPS、Wi-Fi 和基站定位服务"),
            isSystemApp: true,
            hidden: true
        ),
        
        // MARK: - 安全与隐私
        
        SmartApp(
            id: ".com.apple.syspolicyd",
            name: String(localized: "System Policy Daemon"),
            summary: String(localized: "负责 Gatekeeper 安全验证，检查应用是否被允许运行"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.tccd",
            name: String(localized: "Privacy Access Control"),
            summary: String(localized: "管理应用对相机、麦克风、通讯录等隐私资源的访问权限"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.securityd",
            name: String(localized: "Security Daemon"),
            summary: String(localized: "管理钥匙串、证书和安全相关的系统服务"),
            isSystemApp: true,
            hidden: true
        ),
        
        // MARK: - 系统核心
        
        SmartApp(
            id: ".com.apple.controlcenter",
            name: String(localized: "Control Center"),
            summary: String(localized: "macOS 菜单栏的控制中心进程，管理快捷设置"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.timed",
            name: String(localized: "Time Daemon"),
            summary: String(localized: "通过 NTP 同步系统时间，确保时钟准确"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.helpd",
            name: String(localized: "Help Daemon"),
            summary: String(localized: "提供应用内帮助文档的索引和搜索服务"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.finder",
            name: "Finder",
            summary: String(localized: "macOS 文件管理器，负责桌面、窗口和文件浏览"),
            isSystemApp: true,
            hidden: false
        ),
        
        SmartApp(
            id: ".com.apple.dock",
            name: "Dock",
            summary: String(localized: "屏幕底部的 Dock 栏，管理应用快捷方式和最小化窗口"),
            isSystemApp: true,
            hidden: false
        ),
        
        SmartApp(
            id: ".com.apple.finder.mds",
            name: String(localized: "Spotlight Indexer"),
            summary: String(localized: "Spotlight 搜索的索引服务，为文件内容建立搜索索引"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.loginwindow",
            name: String(localized: "Login Window"),
            summary: String(localized: "管理登录界面、用户切换和系统启动流程"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.WindowServer",
            name: "WindowServer",
            summary: String(localized: "macOS 窗口合成器，负责所有屏幕渲染和窗口显示"),
            isSystemApp: true,
            hidden: true
        ),
        
        // MARK: - 系统应用
        
        SmartApp(
            id: ".com.apple.Notes",
            name: String(localized: "Notes"),
            summary: String(localized: "Apple 备忘录应用，支持图文笔记和 iCloud 同步"),
            isSystemApp: true,
            hidden: false
        ),
        
        SmartApp(
            id: ".com.apple.shortcuts",
            name: String(localized: "Shortcuts"),
            summary: String(localized: "运行自动化快捷指令，可组合多个应用完成复杂任务"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.SoftwareUpdate",
            name: String(localized: "Software Update"),
            summary: String(localized: "检查并下载 macOS 和应用的系统更新"),
            isSystemApp: true,
            hidden: false
        ),
        
        SmartApp(
            id: ".com.apple.AddressBookSourceSync",
            name: String(localized: "Contacts Sync"),
            summary: String(localized: "同步 iCloud、Google 等账户的通讯录联系人数据"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.CalendarAgent",
            name: String(localized: "Calendar Agent"),
            summary: String(localized: "同步 iCloud、Google 等账户的日历事件和提醒事项"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.Safari",
            name: "Safari",
            summary: String(localized: "Apple 自带的网页浏览器"),
            isSystemApp: true,
            hidden: false
        ),
        
        SmartApp(
            id: ".com.apple.mail",
            name: String(localized: "Mail"),
            summary: String(localized: "Apple 自带的邮件客户端，管理邮箱账户"),
            isSystemApp: true,
            hidden: false
        ),
        
        SmartApp(
            id: ".com.apple.messages",
            name: String(localized: "Messages"),
            summary: String(localized: "iMessage 信息应用，发送短信和 iMessage 消息"),
            isSystemApp: true,
            hidden: false
        ),
        
        SmartApp(
            id: ".com.apple.AppStore",
            name: "App Store",
            summary: String(localized: "Apple 应用商店，下载和更新 macOS 应用"),
            isSystemApp: true,
            hidden: false
        ),
        
        SmartApp(
            id: ".com.apple.ScreenTimeWidgetApplication.ScreenTimeWidgetExtension",
            name: String(localized: "Screen Time (Widget)"),
            summary: String(localized: "屏幕使用时间小组件，显示在桌面或通知中心"),
            isSystemApp: true,
            hidden: true
        ),
        
        // MARK: - 系统服务扩展
        
        SmartApp(
            id: ".com.apple.appkit.xpc.openAndSavePanelService",
            name: String(localized: "AppKit XPC Open and Save Panel Service"),
            summary: String(localized: "提供应用打开和保存文件的系统对话框服务"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.coreduetd",
            name: String(localized: "Core Duet"),
            summary: String(localized: "协调设备间的数据同步和智能调度，优化电池和性能"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.routined",
            name: String(localized: "Routine Daemon"),
            summary: String(localized: "记录常用地点和出行模式，为地图和 Siri 提供上下文"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.notificationcenterui",
            name: String(localized: "Notification Center"),
            summary: String(localized: "管理通知中心的显示和通知推送"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.diagnosticd",
            name: String(localized: "Diagnostic Daemon"),
            summary: String(localized: "收集系统和应用的诊断日志，用于问题分析和反馈"),
            isSystemApp: true,
            hidden: true
        ),
        
        // MARK: - 开发工具
        
        SmartApp(
            id: "com.apple.CoreSimulator.SimulatorTrampoline",
            name: "Simulator Trampoline",
            summary: String(localized: "从宿主机启动并转接 iOS 模拟器内的 App 进程"),
            isSystemApp: true,
            hidden: true
        ),

        SmartApp(
            id: "com.apple.CoreSimulator.CoreSimulatorService",
            name: "CoreSimulator Service",
            summary: String(localized: "管理模拟器设备的后台服务"),
            isSystemApp: true,
            hidden: true
        ),

        SmartApp(
            id: "com.apple.CoreSimulator.SimLaunchHost-arm64",
            name: "Simulator Launch Host (arm64)",
            summary: String(localized: "在 arm64 上启动模拟器内的进程"),
            isSystemApp: true,
            hidden: true
        ),

        SmartApp(
            id: "com.apple.CoreSimulator.SimLaunchHost-x86",
            name: "Simulator Launch Host (x86)",
            summary: String(localized: "在 x86 上启动模拟器内的进程"),
            isSystemApp: true,
            hidden: true
        ),

        SmartApp(
            id: "com.apple.CoreSimulator.simdiskimaged",
            name: "Simulator Disk Image Daemon",
            summary: String(localized: "管理模拟器使用的磁盘镜像"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".com.apple.git-remote-http",
            name: String(localized: "Git Remote Helper"),
            summary: String(localized: "Git 版本控制的远程仓库 HTTP 传输辅助工具"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".git-remote-http",
            name: String(localized: "Git Remote HTTP"),
            summary: String(localized: "Git 远程仓库 HTTP 传输处理程序"),
            isSystemApp: true,
            hidden: true
        ),
        
        // MARK: - 其他
        
        SmartApp(
            id: ".ckg_server",
            name: String(localized: "CKG Server"),
            summary: String(localized: "CloudKit 图谱服务，管理联系人关系和社交数据"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".ai-agent",
            name: String(localized: "AI Agent"),
            summary: String(localized: "系统 AI 智能代理，处理智能建议和自动化任务"),
            isSystemApp: true,
            hidden: true
        ),
        
        SmartApp(
            id: ".node",
            name: String(localized: "Node.js Process"),
            summary: String(localized: "Node.js 运行时进程，可能由开发工具或第三方应用启动"),
            isSystemApp: true,
            hidden: true
        ),
    ]
}


extension SmartApp {
    /// 系统应用图标映射表
    /// - Parameter id: 系统应用ID
    /// - Returns: 对应的图标视图
    static func getSystemAppIcon(_ id: String) -> AnyView? {
        switch id {
         case ".com.apple.mDNSResponder":
             return AnyView(IconHelper.createSystemIcon(
                 iconName: "network",
                 gradientColors: [Color.blue.opacity(0.6), Color.cyan]
             ))
        case ".com.apple.configd":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "gearshape.2",
                gradientColors: [Color.gray.opacity(0.8), Color.secondary]
            ))
        case ".com.apple.netbiosd":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "network.badge.shield.half.filled",
                gradientColors: [Color.yellow.opacity(0.8), Color.green]
            ))
        case ".com.apple.apsd":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "bell.badge",
                gradientColors: [Color.green.opacity(0.8), Color.mint]
            ))
        case ".com.apple.ssh":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "terminal",
                gradientColors: [Color.black.opacity(0.8), Color.gray]
            ))
        case ".com.apple.networkserviceproxy":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "globe",
                gradientColors: [Color.blue.opacity(0.8), Color.indigo]
            ))
        case ".com.apple.cloudd":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "icloud",
                gradientColors: [Color.cyan.opacity(0.8), Color.blue]
            ))
        case ".com.apple.bird":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "bird",
                gradientColors: [Color.mint.opacity(0.8), Color.teal]
            ))
        case ".com.apple.appleaccountd":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "person.circle",
                gradientColors: [Color.mint.opacity(0.8), Color.green]
            ))
        case ".com.apple.AMPDeviceDiscoveryAgent":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "bonjour",
                gradientColors: [Color.orange.opacity(0.8), Color.orange]
            ))
        case ".com.apple.usbmuxd":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "cable.connector",
                gradientColors: [Color.gray.opacity(0.8), Color.gray]
            ))
        case ".com.apple.CoreDevice.remotepairingd":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "antenna.radiowaves.left.and.right",
                gradientColors: [Color.teal.opacity(0.8), Color.cyan]
            ))
        case ".com.apple.AirPlayXPCHelper":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "airplayvideo.circle",
                gradientColors: [Color.blue.opacity(0.8), Color.blue]
            ))
        case ".com.apple.geod":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "location",
                gradientColors: [Color.red.opacity(0.8), Color.red]
            ))
        case ".com.apple.syspolicyd":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "shield.checkered",
                gradientColors: [Color.red.opacity(0.8), Color.orange]
            ))
        case ".com.apple.tccd":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "hand.raised",
                gradientColors: [Color.orange.opacity(0.8), Color.red]
            ))
        case ".com.apple.securityd":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "lock.shield",
                gradientColors: [Color.indigo.opacity(0.8), Color.blue]
            ))
        case ".com.apple.controlcenter":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "switch.2",
                gradientColors: [Color.blue.opacity(0.8), Color.indigo]
            ))
        case ".com.apple.timed":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "clock",
                gradientColors: [Color.pink.opacity(0.8), Color.red]
            ))
        case ".com.apple.helpd":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "questionmark.circle",
                gradientColors: [Color.indigo.opacity(0.8), Color.purple]
            ))
        case ".com.apple.finder":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "finder",
                gradientColors: [Color.blue.opacity(0.8), Color.cyan]
            ))
        case ".com.apple.dock":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "rectangle.bottomthird.inset.filled",
                gradientColors: [Color.gray.opacity(0.8), Color.secondary]
            ))
        case ".com.apple.finder.mds":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "magnifyingglass",
                gradientColors: [Color.blue.opacity(0.8), Color.purple]
            ))
        case ".com.apple.loginwindow":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "rectangle.portrait.and.arrow.right",
                gradientColors: [Color.gray.opacity(0.8), Color.indigo]
            ))
        case ".com.apple.WindowServer":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "display",
                gradientColors: [Color.black.opacity(0.8), Color.gray]
            ))
        case ".com.apple.Notes":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "note.text",
                gradientColors: [Color.yellow.opacity(0.8), Color.orange]
            ))
        case ".com.apple.shortcuts":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "bolt.circle",
                gradientColors: [Color.yellow.opacity(0.8), Color.orange]
            ))
        case ".com.apple.SoftwareUpdate":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "arrow.down.circle",
                gradientColors: [Color.blue.opacity(0.8), Color.indigo]
            ))
        case ".com.apple.AddressBookSourceSync":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "person.2",
                gradientColors: [Color.orange.opacity(0.8), Color.red]
            ))
        case ".com.apple.CalendarAgent":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "calendar",
                gradientColors: [Color.red.opacity(0.8), Color.pink]
            ))
        case ".com.apple.Safari":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "safari",
                gradientColors: [Color.blue.opacity(0.8), Color.cyan]
            ))
        case ".com.apple.mail":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "envelope",
                gradientColors: [Color.blue.opacity(0.8), Color.cyan]
            ))
        case ".com.apple.messages":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "message",
                gradientColors: [Color.green.opacity(0.8), Color.mint]
            ))
        case ".com.apple.AppStore":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "bag",
                gradientColors: [Color.blue.opacity(0.8), Color.cyan]
            ))
        case ".com.apple.ScreenTimeWidgetApplication.ScreenTimeWidgetExtension":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "hourglass",
                gradientColors: [Color.purple.opacity(0.8), Color.indigo]
            ))
        case ".com.apple.appkit.xpc.openAndSavePanelService":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "folder.badge.plus",
                gradientColors: [Color.blue.opacity(0.8), Color.indigo]
            ))
        case ".com.apple.coreduetd":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "cpu",
                gradientColors: [Color.teal.opacity(0.8), Color.blue]
            ))
        case ".com.apple.routined":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "map",
                gradientColors: [Color.green.opacity(0.8), Color.teal]
            ))
        case ".com.apple.notificationcenterui":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "bell",
                gradientColors: [Color.red.opacity(0.8), Color.orange]
            ))
        case ".com.apple.diagnosticd":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "doc.text.magnifyingglass",
                gradientColors: [Color.gray.opacity(0.8), Color.blue]
            ))
        case ".com.apple.git-remote-http":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "network",
                gradientColors: [Color.green.opacity(0.8), Color.green]
            ))
        case ".git-remote-http":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "arrow.up.arrow.down.circle",
                gradientColors: [Color.brown.opacity(0.8), Color.orange]
            ))
        case ".ckg_server":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "server.rack",
                gradientColors: [Color.cyan.opacity(0.8), Color.blue]
            ))
        case ".ai-agent":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "brain.head.profile",
                gradientColors: [Color.purple.opacity(0.8), Color.purple]
            ))
        case ".node":
            return AnyView(IconHelper.createSystemIcon(
                iconName: "circle.hexagongrid",
                gradientColors: [Color.green.opacity(0.8), Color.mint]
            ))
        default:
            // 未知系统应用的默认图标
            if id.hasPrefix(".") {
                return AnyView(IconHelper.createSystemIcon(
                    iconName: "questionmark.circle",
                    gradientColors: [Color.indigo.opacity(0.8), Color.purple]
                ))
            }
            return nil
        }
    }
}

/// 系统应用网格视图，用于展示所有系统应用及其图标
struct SystemAppGridView: View {
    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 4), spacing: 16) {
                ForEach(SmartApp.allSystemApps) { app in
                    VStack {
                        if let iconView = SmartApp.getSystemAppIcon(app.id) {
                            iconView
                                .frame(width: 60, height: 60)
                        } else {
                            SmartApp.getDefaultIcon()
                                .frame(width: 60, height: 60)
                        }
                        
                        Text(app.name)
                            .font(.caption)
                            .foregroundColor(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.bottom, 8)
                }
            }
            .padding()
        }
        .background(Color(.windowBackgroundColor))
        .navigationTitle("System App List")
    }
}

#Preview("ContentView") {
    DashboardPreviewHost {
        ContentView()
    }
    .frame(height: 800)
}

#Preview("系统应用列表") {
    DashboardPreviewHost {
        SystemAppGridView()
    }
    .frame(width: 600, height: 800)
}
