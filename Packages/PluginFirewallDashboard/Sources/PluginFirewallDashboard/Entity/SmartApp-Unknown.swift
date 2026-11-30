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
                .aspectRatio(1, contentMode: .fit)
                .shadow(color: .black.opacity(0.2), radius: 2, x: 0, y: 1)
            
            Image(systemName: "app.fill")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .padding(6)
                .foregroundColor(.white)
        }
        // 尺寸交给外层 `.frame`，避免默认图标固定 30pt 撑破调用方槽位。
        .aspectRatio(1, contentMode: .fit)
        .clipped()
    }
}

#Preview {
    DashboardPreviewHost {
        ContentView()
    }
    .frame(height: 800)
}
