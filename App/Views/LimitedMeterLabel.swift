import SwiftUI

struct LimitedMeterLabel: View {
    let title: Text

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                title
                status
            }
            VStack(alignment: .leading, spacing: 4) {
                title
                status
            }
        }
    }

    private var status: some View {
        Label("Limit reached", systemImage: "exclamationmark.octagon.fill")
            .font(.callout.weight(.semibold))
            .foregroundStyle(.red)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.fill.secondary, in: .capsule)
    }
}
