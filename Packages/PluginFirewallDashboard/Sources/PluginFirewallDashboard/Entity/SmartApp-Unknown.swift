import SwiftUI

extension SmartApp {
    static func unknownApp(_ id: String) -> SmartApp {
        SmartApp(id: id, name: String(localized: "Unknown"))
    }
    
    static func getDefaultIcon() -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(LinearGradient(
                    gradient: Gradient(colors: [Color.blue.opacity(0.6), Color.cyan]),
                    startPoint: .top,
                    endPoint: .bottom
                ))
                .shadow(color: .black.opacity(0.2), radius: 2, x: 0, y: 1)
            
            Image(systemName: "app.fill")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .padding(6)
                .foregroundColor(.white)
        }
        // 与 createSystemIcon 保持一致：padding 留出内边距，避免比普通应用图标大。
        .aspectRatio(1, contentMode: .fit)
        .padding(3)
        .clipped()
    }
}

#Preview {
    DashboardPreviewHost {
        ContentView()
    }
    .frame(height: 800)
}
