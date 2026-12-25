import SwiftUI

struct ChannelRow<Logo: View>: View {
    let title: String
    /// Where the logo does not say which channel it is.
    var name: String?
    let endTime: Date?
    let progress: Double?
    @ViewBuilder let logo: Logo

    var body: some View {
        HStack(spacing: 16) {
            logo
                .padding(10)
                .frame(width: 92, height: 54)
                .background(Color.zappSurface, in: .rect(cornerRadius: Layout.coverCornerRadius))
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.barlow(.headline))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                let end = endTime.map { String(localized: "until_time \($0.formatted(date: .omitted, time: .shortened))") }
                if end != nil || name != nil {
                    Text([name, end].compactMap { $0 }.joined(separator: ", "))
                        .font(.barlow(.subheadline))
                        .foregroundStyle(Color.zappSecondaryText)
                        .padding(.top, 3)
                }
                if let progress {
                    WatchProgressBar(progress: progress).padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    VStack(spacing: 24) {
        ChannelRow(title: "Tagesthemen", endTime: .now, progress: 0.4) { Text(verbatim: "ARD") }
        ChannelRow(title: "Ein Film mit einem Titel, der über zwei ganze Zeilen geht", endTime: .now, progress: 0.8) { Text(verbatim: "ZDF") }
    }
    .padding(18)
    .background(.black)
}
