import SwiftUI

struct QuietSegmented<Option: Hashable>: View {
    let options: [(Option, String)]
    @Binding var selection: Option

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, item in
                Button {
                    withAnimation(.easeOut(duration: 0.12)) { selection = item.0 }
                } label: {
                    Text(item.1)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(selection == item.0 ? Theme.primaryText : Theme.secondaryText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity)
                        .background(selection == item.0 ? Theme.surface : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Theme.surfaceAlt.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
    }
}
