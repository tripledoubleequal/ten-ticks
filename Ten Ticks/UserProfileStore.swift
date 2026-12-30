import SwiftUI
import Combine

// MARK: - 主题配色定义（浅色 / 深色两套）

struct ThemePalette: Identifiable {
    let id: Int
    let name: String
    let primary: Color
    let rest: Color
    let background: Color
    let card: Color
    let textPrimary: Color
    let textSecondary: Color
    let accent: Color
    let isDark: Bool
}

let themePalettes: [ThemePalette] = [
    ThemePalette(
        id: 0,
        name: "浅色版",
        primary: Color(hex: 0xC76B3C),
        rest: Color(hex: 0x6F8F5A),
        background: Color(hex: 0xF3EDE3),
        card: Color(hex: 0xFFFDF9).opacity(0.72),
        textPrimary: Color(hex: 0x3D3A36),
        textSecondary: Color(hex: 0x8A8177),
        accent: Color(hex: 0xE8E2D8),
        isDark: false
    ),
    ThemePalette(
        id: 1,
        name: "深色版",
        primary: Color(hex: 0xD8D1C5),
        rest: Color(hex: 0x7FA89A),
        background: Color(hex: 0x121614),
        card: Color(hex: 0x1E2622).opacity(0.78),
        textPrimary: Color(hex: 0xEAF2EE),
        textSecondary: Color(hex: 0x8B9A92),
        accent: Color(hex: 0x8E8A82),
        isDark: true
    )
]

extension Color {
    init(hex: UInt) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - 统一背景图视图（自动回退）

struct AppBackgroundView: View {
    var preferredName: String? = nil

    private var resolvedImageName: String? {
        let candidates = [preferredName, "bg_main", "bg_custom", "bg_profile", "bg_recommend"]
            .compactMap { $0 }
        for name in candidates {
            if UIImage(named: name) != nil {
                return name
            }
        }
        return nil
    }

    var body: some View {
        Group {
            if let name = resolvedImageName {
                Image(name)
                    .resizable()
                    .scaledToFill()
                    .ignoresSafeArea()
            } else {
                Color.clear
            }
        }
    }
}

// MARK: - 用户配置与统计

final class UserProfileStore: ObservableObject {
    @Published var nickname: String
    @Published var themeIndex: Int
    @Published var totalTrainingCount: Int
    @Published var totalTrainingSeconds: Int

    private let defaults = UserDefaults.standard

    init() {
        self.nickname = defaults.string(forKey: "user_nickname") ?? "训练者"
        let savedTheme = defaults.integer(forKey: "theme_index")
        self.themeIndex = min(max(savedTheme, 0), themePalettes.count - 1)
        self.totalTrainingCount = defaults.integer(forKey: "totalTrainingCount")
        self.totalTrainingSeconds = defaults.integer(forKey: "totalTrainingSeconds")

        if defaults.object(forKey: "firstLaunchDate") == nil {
            defaults.set(Date(), forKey: "firstLaunchDate")
        }
    }

    func updateNickname(_ newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "训练者" : trimmed
        nickname = finalName
        defaults.set(finalName, forKey: "user_nickname")
    }

    func updateTheme(_ index: Int) {
        themeIndex = min(max(index, 0), themePalettes.count - 1)
        defaults.set(themeIndex, forKey: "theme_index")
    }

    func addTrainingSession(elapsedSeconds: Int) {
        let seconds = max(0, elapsedSeconds)
        guard seconds > 10 else { return }
        totalTrainingSeconds += seconds
        totalTrainingCount += 1
        defaults.set(totalTrainingSeconds, forKey: "totalTrainingSeconds")
        defaults.set(totalTrainingCount, forKey: "totalTrainingCount")
    }

    var registeredDays: Int {
        guard let firstDate = defaults.object(forKey: "firstLaunchDate") as? Date else {
            return 1
        }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: firstDate)
        let today = calendar.startOfDay(for: Date())
        let diff = calendar.dateComponents([.day], from: start, to: today).day ?? 0
        return max(1, diff + 1)
    }

    var totalTT: Int {
        totalTrainingSeconds / 10
    }

    var currentTheme: ThemePalette {
        themePalettes[min(max(themeIndex, 0), themePalettes.count - 1)]
    }

    var currentThemeColor: Color {
        currentTheme.primary
    }
}
