import SwiftUI

/// Four dots and our own number pad.
struct PinPad: View {
    let text: String
    let onEntered: (String) -> Void
    @State private var digits = ""

    private let columns = Array(repeating: GridItem(.fixed(72), spacing: 18), count: 3)

    var body: some View {
        VStack(spacing: 20) {
            Text(text)
                .font(.barlow(.body))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 18) {
                ForEach(0..<KidsPin.length, id: \.self) { index in
                    Circle()
                        .fill(index < digits.count ? .white : .white.opacity(0.2))
                        .frame(width: 14, height: 14)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Text("pin_digits \(digits.count)"))
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(1..<10) { key($0) }
                Color.clear.accessibilityHidden(true)
                key(0)
                Button { digits = String(digits.dropLast()) } label: { Image(systemName: "delete.left").frame(width: 36, height: 36) }
                    .roundButton(.extraLarge)
                    .accessibilityLabel(Text("delete"))
                    .disabled(digits.isEmpty)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func key(_ digit: Int) -> some View {
        Button {
            digits += String(digit)
            guard digits.count == KidsPin.length else { return }
            let entered = digits
            digits = ""
            onEntered(entered)
        } label: {
            Text(verbatim: "\(digit)").font(.barlow(.title2)).frame(width: 36, height: 36)
        }
        .roundButton(.extraLarge)
        .sensoryFeedback(.selection, trigger: digits)
        .accessibilityIdentifier("pin-\(digit)")
    }
}

/// Asks for the PIN. After too many wrong tries it only shows how long to wait.
struct PinEntry: View {
    @ObservedObject var pin: KidsPin
    /// Returns whether it was right.
    let onEntered: (String) -> Bool
    @State private var isWrong = false

    var body: some View {
        VStack(spacing: 20) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if !pin.isSet {
                    EmptyView()
                } else if let seconds = pin.secondsBlocked(now: context.date) {
                    PanelText(String(localized: "pin_blocked \(seconds)"))
                } else {
                    PinPad(text: String(localized: isWrong ? "pin_wrong" : "pin_needed")) { isWrong = !onEntered($0) }
                }
            }
            Text("pin_forgotten").font(.barlow(.footnote)).foregroundStyle(Color.zappSecondaryText).multilineTextAlignment(.center)
        }
    }
}

/// What has to happen with the PIN before a profile opens: enter it, or choose a new one if it is lost.
struct ProfilePin: View {
    @EnvironmentObject private var profiles: ProfileStore
    let profile: Profile
    @State private var hasFailed = false

    var body: some View {
        if hasFailed {
            PanelText(String(localized: "pin_not_saved"))
        } else if profiles.needsNewPin(toOpen: profile.id) {
            PinCreation { pin in
                hasFailed = !profiles.kidsPin.set(pin)
                if !hasFailed { profiles.activate(profile.id) }
            }
        } else {
            PinEntry(pin: profiles.kidsPin) { profiles.activate(profile.id, pin: $0) }
        }
    }
}

/// Has to be entered twice.
struct PinCreation: View {
    let onCreated: (String) -> Void
    @State private var first: String?
    @State private var isDifferent = false

    private var text: LocalizedStringResource {
        if first != nil { return "pin_repeat" }
        return isDifferent ? "pin_different" : "pin_create"
    }

    var body: some View {
        PinPad(text: String(localized: text)) { entered in
            guard let first else {
                first = entered
                return
            }
            isDifferent = first != entered
            self.first = nil
            if first == entered { onCreated(entered) }
        }
    }
}
