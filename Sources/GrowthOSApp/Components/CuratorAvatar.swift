import SwiftUI
import AppKit

enum CuratorDirectory {
    static let files: [String: String] = [
        "比尔·盖茨": "bill-gates.jpg",
        "Bill Gates": "bill-gates.jpg",
        "查理·芒格": "charlie-munger.jpg",
        "Charlie Munger": "charlie-munger.jpg",
        "沃伦·巴菲特": "warren-buffett.jpg",
        "Warren Buffett": "warren-buffett.jpg",
        "Naval Ravikant": "naval-ravikant.jpg",
        "纳瓦尔·拉维坎特": "naval-ravikant.jpg",
        "Paul Graham": "paul-graham.jpg",
        "保罗·格雷厄姆": "paul-graham.jpg",
        "霍华德·马克斯": "howard-marks.jpg",
        "Howard Marks": "howard-marks.jpg",
        "Shane Parrish": "shane-parrish.jpg",
        "Tim Ferriss": "tim-ferriss.jpg",
        "蒂姆·费里斯": "tim-ferriss.jpg",
        "本·霍洛维茨": "ben-horowitz.jpg",
        "Ben Horowitz": "ben-horowitz.jpg",
        "山姆·奥特曼": "sam-altman.jpg",
        "Sam Altman": "sam-altman.jpg",
        "黄仁勋": "jensen-huang.jpg",
        "Jensen Huang": "jensen-huang.jpg",
        "埃隆·马斯克": "elon-musk.jpg",
        "Elon Musk": "elon-musk.jpg",
        "杰夫·贝索斯": "jeff-bezos.jpg",
        "Jeff Bezos": "jeff-bezos.jpg",
        "马克·扎克伯格": "mark-zuckerberg.jpg",
        "Mark Zuckerberg": "mark-zuckerberg.jpg",
        "马克·安德森": "marc-andreessen.jpg",
        "Marc Andreessen": "marc-andreessen.jpg",
        "彼得·蒂尔": "peter-thiel.jpg",
        "Peter Thiel": "peter-thiel.jpg",
        "里德·霍夫曼": "reid-hoffman.jpg",
        "Reid Hoffman": "reid-hoffman.jpg",
        "史蒂夫·乔布斯": "steve-jobs.jpg",
        "Steve Jobs": "steve-jobs.jpg",
        "GrowthOS 编辑部": "growthos.png",
    ]

    private static let cache = NSCache<NSString, NSImage>()

    static func image(for name: String) -> NSImage? {
        guard let file = files[name] else { return nil }
        let key = file as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let base = Bundle.main.resourceURL else { return nil }
        let url = base.appendingPathComponent("Avatars", isDirectory: true).appendingPathComponent(file)
        guard let image = NSImage(contentsOf: url) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}

struct CuratorAvatar: View {
    let name: String
    var size: CGFloat = 36

    var body: some View {
        Group {
            if let image = CuratorDirectory.image(for: name) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Circle().fill(Theme.accent.opacity(0.14))
                    Text(initials)
                        .font(.system(size: size * 0.32, weight: .medium, design: .serif))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Theme.separator, lineWidth: 0.75))
    }

    private var initials: String {
        let parts = name.split(separator: " ")
        if parts.count >= 2, name.unicodeScalars.first.map({ $0.value < 0x4E00 }) == true {
            return parts.prefix(2).map { String($0.prefix(1)) }.joined().uppercased()
        }
        return String(name.prefix(1))
    }
}


struct CuratorAvatarStack: View {
    let curators: String
    var size: CGFloat = 34

    private var names: [String] {
        curators.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    var body: some View {
        HStack(spacing: -size * 0.28) {
            ForEach(Array(names.prefix(3).enumerated()), id: \.offset) { index, name in
                CuratorAvatar(name: name, size: size)
                    .overlay(Circle().stroke(Theme.surface, lineWidth: 2))
                    .zIndex(Double(index))
            }
            if names.count > 3 {
                Text("+\(names.count - 3)")
                    .font(.system(size: size * 0.26, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(width: size, height: size)
                    .background(Theme.surfaceAlt, in: Circle())
                    .overlay(Circle().stroke(Theme.surface, lineWidth: 2))
                    .padding(.leading, 2)
            }
        }
    }
}
