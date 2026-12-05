import SwiftUI
import GrowthOSCore

extension EventCategory {
    var color: Color {
        switch self {
        case .work: return Color(nsColor: NSColor(hex: 0x5F7890))
        case .study: return Color(nsColor: NSColor(hex: 0xA8815A))
        case .health: return Color(nsColor: NSColor(hex: 0x6F8F78))
        case .personal: return Color(nsColor: NSColor(hex: 0x8A7E9B))
        case .social: return Color(nsColor: NSColor(hex: 0xB07A6A))
        case .errand: return Color(nsColor: NSColor(hex: 0x8B918B))
        case .other: return Color(nsColor: NSColor(hex: 0x9EA39D))
        }
    }
}
