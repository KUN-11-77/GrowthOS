import SwiftUI
import GrowthOSCore

/// 小时步进：上箭头更早，下箭头更晚。
/// 与系统 DatePicker 的默认方向相反，按产品约定让「向下」沿着一天往后走。
struct TimeStepper: View {
    @Binding var date: Date
    var body: some View {
        HStack(spacing: 3) {
            Text(DateUtils.format(date, format: "HH:mm"))
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .frame(width: 44, alignment: .trailing)
            VStack(spacing: 0) {
                Button {
                    date = date.addingTimeInterval(-3600)
                } label: {
                    Image(systemName: "chevron.up").font(.system(size: 7, weight: .semibold))
                }
                .buttonStyle(.plain)
                .help("早 1 小时")
                Button {
                    date = date.addingTimeInterval(3600)
                } label: {
                    Image(systemName: "chevron.down").font(.system(size: 7, weight: .semibold))
                }
                .buttonStyle(.plain)
                .help("晚 1 小时")
            }
            .foregroundStyle(Theme.secondaryText)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Theme.surfaceAlt, in: RoundedRectangle(cornerRadius: 6))
        .help("上箭头更早，下箭头更晚")
    }
}
