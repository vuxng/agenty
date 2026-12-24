import SwiftUI
import UsageCore

enum ProviderLogo {
    static func image(_ provider: ProviderID) -> Image {
        switch provider {
        case .claude: Image("ClaudeBrandLogo")
        case .codex: Image("CodexBrandLogo")
        case .grok: Image("GrokLogo")
        case .opencode: Image("OpenCodeBrandLogo")
        }
    }
}

extension UsageLevel {
    var tint: Color {
        switch self {
        case .normal: .primary
        case .warning: .orange
        case .critical: .red
        }
    }
}
