import SwiftUI
import GrowthOSCore

extension EventCategory {
    var color: Color {
        switch self {
        case .work: return Color(nsColor: NSColor(hex: 0x3F6F9C))
        case .research: return Color(nsColor: NSColor(hex: 0x2F8D8A))
        case .course: return Color(nsColor: NSColor(hex: 0x566FA8))
        case .study: return Color(nsColor: NSColor(hex: 0xB9792F))
        case .health: return Color(nsColor: NSColor(hex: 0x4F8A63))
        case .personal: return Color(nsColor: NSColor(hex: 0x7C609E))
        case .social: return Color(nsColor: NSColor(hex: 0xB75D4E))
        case .errand: return Color(nsColor: NSColor(hex: 0x6E7B86))
        case .other: return Color(nsColor: NSColor(hex: 0x7E8781))
        }
    }
}
