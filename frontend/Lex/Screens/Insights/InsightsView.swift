import SwiftUI

struct InsightsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppStore.self) private var store
    @State private var selectedWord: WordItem?
    @State private var reveal = false

    var body: some View {
        NavigationStack {
            ZStack {
                AtmosphericBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 28) {
                        header

                        if let message = store.errorMessage {
                            LexNotice(message: message) {
                                store.errorMessage = nil
                            }
                        }

                        if totalWords > 0 {
                            memoryRing
                            if !attention.isEmpty {
                                attentionRow
                            }
                            weekChart
                            weekFigures
                        } else if store.hasLoaded {
                            emptyInsights
                        }
                    }
                    .padding(.horizontal, LexTheme.horizontalPadding)
                    .padding(.bottom, 110)
                    .lexReadableColumn()
                }
            }
            .lexScreenChrome()
            .refreshable { await store.load() }
            .onAppear {
                Task { await store.refreshIfStale() }
                guard !reveal else { return }
                if reduceMotion {
                    reveal = true
                } else {
                    withAnimation(.easeOut(duration: 0.8)) {
                        reveal = true
                    }
                }
            }
            .navigationDestination(item: $selectedWord) { word in
                WordDetailView(word: word)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("INSIGHTS")
                .lexFont(LexTypography.section(11))
                .tracking(1.1)
                .foregroundStyle(secondary)
            Text("Your memory")
                .lexFont(LexTypography.pageTitle(32))
                .foregroundStyle(ink)
            Text(reading)
                .lexFont(LexTypography.editorial(19))
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 8)
    }

    private var memoryRing: some View {
        VStack(alignment: .leading, spacing: 22) {
            sectionLabel("WORDS REMEMBERED")
            ZStack {
                Circle()
                    .stroke(LexColors.quietFill(for: colorScheme, contrast: contrast), lineWidth: 16)
                ForEach(ringSegments) { segment in
                    Circle()
                        .trim(from: segment.from, to: segment.to)
                        .stroke(segment.color, style: StrokeStyle(lineWidth: 16, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                }
                VStack(spacing: 2) {
                    Text("\(remembered)")
                        .lexFont(LexTypography.body(36))
                        .foregroundStyle(ink)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(totalWords == 1 ? "of 1" : "of \(totalWords)")
                        .lexFont(LexTypography.caption(13))
                        .foregroundStyle(secondary)
                }
            }
            .frame(width: 168, height: 168)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(remembered) of \(totalWords) words remembered")

            if !mix.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(mix) { slice in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(slice.color)
                                .frame(width: 10, height: 10)
                                .accessibilityHidden(true)
                            Text(slice.title.capitalized)
                                .lexFont(LexTypography.body(17))
                                .foregroundStyle(ink)
                            Spacer(minLength: 12)
                            Text("\(slice.count)")
                                .lexFont(LexTypography.body(17))
                                .foregroundStyle(secondary)
                                .monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private var weekChart: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionLabel("THIS WEEK")
            HStack(alignment: .firstTextBaseline) {
                Text("Words kept")
                    .lexFont(LexTypography.body(17))
                    .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                Spacer(minLength: 12)
                Text("\(addedThisWeek)")
                    .lexFont(LexTypography.body(22))
                    .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                    .monospacedDigit()
            }

            HStack(alignment: .bottom, spacing: 8) {
                ForEach(weekDays) { day in
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(barColor(for: day))
                            .frame(height: barHeight(for: day))
                        Text(day.letter)
                            .lexFont(LexTypography.caption(11))
                            .fontWeight(day.isToday ? .bold : .medium)
                            .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                        Circle()
                            .fill(day.isToday ? LexColors.primaryText(for: colorScheme, contrast: contrast) : Color.clear)
                            .frame(width: 4, height: 4)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spokenDay(day))
                }
            }
            .frame(minHeight: 92, alignment: .bottom)
        }
    }

    private var weekFigures: some View {
        HStack(alignment: .firstTextBaseline, spacing: 28) {
            figure("Quizzes this week", value: quizzesThisWeek)
            figure("Reminders this week", value: remindersThisWeek)
        }
        .padding(.top, 4)
    }

    private func figure(_ label: String, value: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(value)")
                .lexFont(LexTypography.body(28))
                .foregroundStyle(ink)
                .monospacedDigit()
            Text(label)
                .lexFont(LexTypography.body(15))
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var attentionRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionLabel("WORTH ANOTHER LOOK")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(attention) { item in
                        let match = word(id: item.id, name: item.name)
                        Button {
                            guard let match else { return }
                            LexHaptics.soft()
                            selectedWord = match
                        } label: {
                            Text(item.name)
                                .lexFont(LexTypography.display(20))
                                .foregroundStyle(ink)
                                .lineLimit(1)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 44)
                                .background {
                                    Capsule(style: .continuous)
                                        .fill(InsightPalette.slipping(for: colorScheme, contrast: contrast).opacity(0.18))
                                }
                        }
                        .buttonStyle(LexPressStyle())
                        .disabled(match == nil)
                        .accessibilityLabel("\(item.name) is slipping")
                    }
                }
            }
        }
    }

    private var emptyInsights: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your first word starts the story.")
                .lexFont(LexTypography.headline(24))
                .foregroundStyle(ink)
            Text("As you revisit words, you’ll see what’s settling in and what could use another look.")
                .lexFont(LexTypography.body(16))
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                LexHaptics.tap()
                store.selectedTab = .library
            } label: {
                Label("Go to your words", systemImage: "arrow.right")
                    .lexFont(LexTypography.body(16, weight: .semibold))
                    .foregroundStyle(ink)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 4)
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .lexFont(LexTypography.section(11))
            .tracking(1)
            .foregroundStyle(secondary)
    }

    private var reading: String {
        let total = totalWords
        if !store.hasLoaded && total == 0 {
            return "Looking back at what you’ve kept."
        }
        if total == 0 {
            return "Save a few words from what you’re reading. Memory takes its time."
        }
        let fragile = attention.count
        let settled = store.insights?.stableWords ?? settledCount
        if fragile > 0 && settled == 0 {
            return "These words are still arriving. They’ll return more gently."
        }
        if fragile > 0 {
            return "Most of what you’ve kept is forming. A few still need a quieter pass."
        }
        if settled == total {
            return "The words you’ve kept have settled in."
        }
        if settled > 0 {
            return "Memory is settling, quietly."
        }
        return "You’re building a path back to these words."
    }

    private var totalWords: Int {
        store.insights?.totalWords ?? store.words.count
    }

    private var settledCount: Int {
        store.words.filter { $0.state == .stable }.count
    }

    private var mix: [MemorySlice] {
        let counts = stateCounts
        return [
            MemorySlice(id: "arriving", title: "arriving", count: counts["new", default: 0], color: InsightPalette.arriving(for: colorScheme, contrast: contrast)),
            MemorySlice(
                id: "forming",
                title: "forming",
                count: (counts["reinforcing"] ?? 0) + (counts["validating"] ?? 0),
                color: InsightPalette.forming(for: colorScheme, contrast: contrast)
            ),
            MemorySlice(id: "settled", title: "settled", count: counts["stable", default: 0], color: InsightPalette.settled(for: colorScheme, contrast: contrast)),
            MemorySlice(
                id: "slipping",
                title: "slipping",
                count: (counts["fragile"] ?? 0) + (counts["recovery"] ?? 0),
                color: InsightPalette.slipping(for: colorScheme, contrast: contrast)
            )
        ].filter { $0.count > 0 }
    }

    private var addedThisWeek: Int {
        weekDays.reduce(0) { $0 + $1.count }
    }

    private var ringSegments: [RingSegment] {
        let total = CGFloat(max(mix.reduce(0) { $0 + $1.count }, 1))
        var cursor: CGFloat = 0
        return mix.map { slice in
            let share = CGFloat(slice.count) / total
            let from = cursor
            cursor += share
            return RingSegment(id: slice.id, color: slice.color, from: from, to: reveal ? cursor : from)
        }
    }

    private var stateCounts: [String: Int] {
        if let byState = store.insights?.wordsByState, !byState.isEmpty {
            return byState
        }
        var counts: [String: Int] = [:]
        for word in store.words {
            counts[word.state.rawValue, default: 0] += 1
        }
        return counts
    }

    private var weekDays: [DayMark] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return (0..<7).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let count = store.words.filter { word in
                guard let createdAt = word.createdAt else { return false }
                return calendar.isDate(createdAt, inSameDayAs: day)
            }.count
            let letter = day.formatted(.dateTime.weekday(.narrow))
            return DayMark(id: day, letter: letter, count: count, isToday: calendar.isDateInToday(day))
        }
    }

    private func barHeight(for day: DayMark) -> CGFloat {
        let peak = max(weekDays.map(\.count).max() ?? 0, 1)
        let full: CGFloat = 64
        let stub: CGFloat = 4
        guard day.count > 0 else { return stub }
        let grown = stub + (full - stub) * CGFloat(day.count) / CGFloat(peak)
        return reveal ? grown : stub
    }

    private func spokenDay(_ day: DayMark) -> String {
        let name = day.id.formatted(.dateTime.weekday(.wide))
        let count = day.count == 1 ? "1 word" : "\(day.count) words"
        return day.isToday ? "\(name), today, \(count)" : "\(name), \(count)"
    }

    private func barColor(for day: DayMark) -> Color {
        guard day.count > 0 else { return LexColors.quietFill(for: colorScheme, contrast: contrast) }
        if day.isToday { return ink }
        return InsightPalette.settled(for: colorScheme, contrast: contrast)
    }

    private var ink: Color { LexColors.primaryText(for: colorScheme, contrast: contrast) }
    private var secondary: Color { LexColors.secondaryText(for: colorScheme, contrast: contrast) }

    private var quizzesThisWeek: Int { store.insights?.quizzesCompletedWeek ?? 0 }
    private var remindersThisWeek: Int { store.insights?.remindersOpenedWeek ?? 0 }

    private var remembered: Int {
        store.insights?.stableWords ?? settledCount
    }

    private var attention: [AttentionWord] {
        if let listed = store.insights?.fragileWords, !listed.isEmpty {
            return listed.map { AttentionWord(id: $0.id, name: $0.word) }
        }
        return store.words
            .filter { $0.state == .fragile || $0.state == .recovery }
            .sorted { $0.memoryScore < $1.memoryScore }
            .map { AttentionWord(id: $0.id, name: $0.word) }
    }

    private func word(id: String, name: String) -> WordItem? {
        store.words.first { $0.id == id }
            ?? store.words.first { $0.word.caseInsensitiveCompare(name) == .orderedSame }
    }
}

private enum InsightPalette {
    static func settled(for scheme: ColorScheme, contrast: ColorSchemeContrast) -> Color {
        switch (scheme, contrast) {
        case (.dark, .increased): Color(hex: 0xD2E8C3)
        case (.dark, _): Color(hex: 0x9FB994)
        case (_, .increased): Color(hex: 0x25452D)
        default: Color(hex: 0x58745B)
        }
    }

    static func forming(for scheme: ColorScheme, contrast: ColorSchemeContrast) -> Color {
        switch (scheme, contrast) {
        case (.dark, .increased): Color(hex: 0xE4E9FF)
        case (.dark, _): Color(hex: 0xA7B3C9)
        case (_, .increased): Color(hex: 0x1A237E)
        default: Color(hex: 0x65768E)
        }
    }

    static func arriving(for scheme: ColorScheme, contrast: ColorSchemeContrast) -> Color {
        switch (scheme, contrast) {
        case (.dark, .increased): Color(hex: 0xF3E8FF)
        case (.dark, _): Color(hex: 0xD1B58C)
        case (_, .increased): Color(hex: 0x4A2470)
        default: Color(hex: 0x94734E)
        }
    }

    static func slipping(for scheme: ColorScheme, contrast: ColorSchemeContrast) -> Color {
        LexColors.slipping(for: scheme, contrast: contrast)
    }
}

private struct RingSegment: Identifiable {
    let id: String
    let color: Color
    let from: CGFloat
    let to: CGFloat
}

private struct AttentionWord: Identifiable {
    let id: String
    let name: String
}

private struct MemorySlice: Identifiable {
    let id: String
    let title: String
    let count: Int
    let color: Color
}

private struct DayMark: Identifiable {
    let id: Date
    let letter: String
    let count: Int
    let isToday: Bool
}

#Preview {
    InsightsView()
        .environment(AppStore())
        .environment(AuthSession())
}
