import SwiftUI

/// 翻页时钟：深墨卡片 + 米色衬线数字，分钟变化时上下翻动。
struct FlipClock: View {
    var cardWidth: CGFloat = 32
    var cardHeight: CGFloat = 46

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let comps = Calendar.current.dateComponents([.hour, .minute, .second], from: context.date)
            let hour = comps.hour ?? 0
            let minute = comps.minute ?? 0
            let second = comps.second ?? 0
            let hourDigits = Array(String(format: "%02d", hour))
            let minuteDigits = Array(String(format: "%02d", minute))
            let fraction = Double(second) / 60.0

            VStack(alignment: .trailing, spacing: 7) {
                HStack(spacing: 4) {
                    FlipDigit(value: String(hourDigits[0]), width: cardWidth, height: cardHeight)
                    FlipDigit(value: String(hourDigits[1]), width: cardWidth, height: cardHeight)
                    colon(second: second)
                    FlipDigit(value: String(minuteDigits[0]), width: cardWidth, height: cardHeight)
                    FlipDigit(value: String(minuteDigits[1]), width: cardWidth, height: cardHeight)
                }
                HStack(spacing: 8) {
                    Text(hour < 6 || hour >= 18 ? "夜" : "日")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Theme.tertiaryText)
                    Text(TimeZone.current.identifier)
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.tertiaryText)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.separator.opacity(0.5)).frame(height: 1)
                        Capsule().fill(Theme.warning.opacity(0.65))
                            .frame(width: max(1, geo.size.width * fraction), height: 1)
                    }
                }
                .frame(width: cardWidth * 4 + 20, height: 1)
            }
        }
    }

    private func colon(second: Int) -> some View {
        VStack(spacing: 5) {
            Circle().fill(Theme.primaryText.opacity(second % 2 == 0 ? 0.85 : 0.3))
                .frame(width: 3.2, height: 3.2)
            Circle().fill(Theme.primaryText.opacity(second % 2 == 0 ? 0.85 : 0.3))
                .frame(width: 3.2, height: 3.2)
        }
        .frame(width: 8)
    }
}

private struct FlipDigit: View {
    let value: String
    var width: CGFloat
    var height: CGFloat

    private let ink = Color(nsColor: NSColor(hex: 0x1C2024))
    private let paper = Color(nsColor: NSColor(hex: 0xF4EFE4))

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(ink)

            Text(value)
                .font(.system(size: height * 0.6, weight: .regular, design: .serif))
                .foregroundStyle(paper)
                .monospacedDigit()
                .id(value)
                .transition(.asymmetric(
                    insertion: .offset(y: -height * 0.72).combined(with: .opacity),
                    removal: .offset(y: height * 0.72).combined(with: .opacity)
                ))
                .animation(.easeInOut(duration: 0.34), value: value)

            // 纸面光影
            LinearGradient(colors: [.white.opacity(0.05), .clear, .black.opacity(0.10)],
                           startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)

            // 翻页中缝
            Rectangle()
                .fill(Color.black.opacity(0.35))
                .frame(height: 0.8)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
    }
}
