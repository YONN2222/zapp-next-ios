import Combine
import SwiftUI

/// What all channels show on one day of the week, one row per channel.
struct ProgramView: View {
    @Environment(\.pageMargin) private var pageMargin
    @EnvironmentObject private var channels: ChannelRepository
    @EnvironmentObject private var guide: ProgramGuide

    private struct Request: Equatable {
        var day: Date
        var attempt = 0
    }

    private let days: [Date]
    private let clock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()
    @State private var request: Request
    @State private var shows: [String: [Broadcast]] = [:]
    @State private var isLoading = true
    @State private var now = Date()

    init() {
        let days = ProgramDays.next()
        self.days = days
        _request = State(initialValue: Request(day: days.first ?? Date()))
    }

    var body: some View {
        // ZDF and a few others publish no programme
        let listed = channels.channels.filter { shows[$0.id]?.isEmpty == false }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                dayChips
                if isLoading {
                    PagePlaceholder()
                } else if listed.isEmpty {
                    PageErrorView { load(request.day) }
                }
                ForEach(listed) { channel in
                    ProgramRow(channel: channel, shows: shows[channel.id] ?? [], now: now)
                        // Another day starts at its beginning again
                        .id("\(request.day.timeIntervalSince1970) \(channel.id)")
                }
            }
            .padding(.bottom, Layout.pageBottomSpacing)
        }
        .background(Color.zappBackground)
        .navigationTitle("program")
        .onReceive(clock) { now = $0 }
        .task(id: request) {
            let loaded = await guide.programme(of: channels.ids, on: request.day)
            if Task.isCancelled { return }
            shows = loaded
            isLoading = false
        }
    }

    private var dayChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassGroup {
                HStack(spacing: 8) {
                    ForEach(days, id: \.self) { day in
                        let isSelected = day == request.day
                        Button(name(of: day)) { load(day) }
                            .chipButton(isSelected: isSelected)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                            .accessibilityIdentifier("program-day")
                    }
                }
            }
            .padding(.horizontal, pageMargin)
        }
        .sensoryFeedback(.selection, trigger: request.day)
    }

    private func name(of day: Date) -> String {
        switch days.firstIndex(of: day) {
        case 0: String(localized: "today")
        case 1: String(localized: "tomorrow")
        default: day.formatted(.dateTime.weekday(.abbreviated).day(.twoDigits).month(.twoDigits))
        }
    }

    private func load(_ day: Date) {
        shows = [:]
        isLoading = true
        request = Request(day: day, attempt: request.attempt + 1)
    }
}

/// Starts with what is on now, everything before is a swipe away.
struct ProgramRow: View {
    @Environment(\.pageMargin) private var pageMargin
    @Environment(\.cardSize) private var cardSize
    @EnvironmentObject private var reminders: ReminderStore
    @EnvironmentObject private var playback: PlaybackStarter
    let channel: Channel
    let shows: [Broadcast]
    let now: Date
    @State private var firstStart: Date?
    @State private var openShow: Broadcast?
    @State private var isPanelOpen = false
    /// The panel was closed to watch the channel.
    @State private var wantsToWatch = false

    init(channel: Channel, shows: [Broadcast], now: Date) {
        self.channel = channel
        self.shows = shows
        self.now = now
        _firstStart = State(initialValue: shows.first { $0.end > now }?.start)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.rowTitleSpacing) {
            Button { playback.play(channel) } label: {
                HStack(spacing: 12) {
                    ChannelLogoView(channel: channel).frame(width: 44, height: 24).accessibilityHidden(true)
                    Text(channel.name).font(.barlow(.title3)).foregroundStyle(.white)
                }
                .contentShape(.rect)
            }
            .buttonStyle(CardButtonStyle())
            .disabled(channel.streamUrl == nil)
            .padding(.horizontal, pageMargin)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("program-channel")
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Layout.itemSpacing) {
                    ForEach(shows) { show in
                        Button {
                            openShow = show
                            isPanelOpen = true
                        } label: {
                            card(show).frame(width: LandscapeCardSize.width * cardSize.scale)
                        }
                        .buttonStyle(CardButtonStyle())
                        .accessibilityIdentifier("program-show")
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, pageMargin, for: .scrollContent)
            .scrollPosition(id: $firstStart, anchor: .leading)
            // Another margin, after a turn for example, would leave the cards beside the title
            .id(pageMargin)
        }
        .padding(.top, Layout.rowTopSpacing)
        .titledSheet(LocalizedStringKey(channel.name), isPresented: $isPanelOpen, onDismiss: watch) { [openShow] in
            // Without the capture the sheet can still see the state from before the tap and stay empty
            if let openShow {
                ProgramShowPanel(show: openShow, channel: channel, now: now) {
                    wantsToWatch = true
                    isPanelOpen = false
                }
            }
        }
    }

    private func watch() {
        guard wantsToWatch else { return }
        wantsToWatch = false
        playback.play(channel)
    }

    private func card(_ show: Broadcast) -> some View {
        let isOn = show.isOn(at: now)
        let start = show.start.formatted(date: .omitted, time: .shortened)
        let hasReminder = reminders.contains(ProgramReminder(show, on: channel))
        return LandscapeCard(
            title: show.title,
            subtitle: isOn ? String(localized: "program_now \(start)") : String(localized: "program_starts \(start)"),
            imageURL: show.pictureUrl,
            progress: isOn ? show.progress(at: now) : nil
        )
        .overlay(alignment: .topTrailing) {
            if hasReminder {
                Image(systemName: "bell.fill")
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .glassSurface(in: .circle)
                    .padding(8)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityValue(hasReminder ? Text("reminder_set") : Text(verbatim: ""))
        .opacity(show.end <= now ? 0.45 : 1)
    }
}
