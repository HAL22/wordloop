import SwiftUI

struct LibraryView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(AppStore.self) private var store
    @Binding var showCapture: Bool
    @State private var selectedWord: WordItem?
    @State private var searchText = ""
    @State private var filter: WordFilter = .all

    private var shelf: [WordItem] {
        store.words
            .filter { filter.includes($0.state) && matches($0, search: searchText) }
            .sorted { $0.word.localizedStandardCompare($1.word) == .orderedAscending }
    }

    private var sections: [LibrarySection] {
        let groups = Dictionary(grouping: shelf, by: sectionLetter(for:))
        let letters = groups.keys.sorted { lhs, rhs in
            if lhs == "#" { return false }
            if rhs == "#" { return true }
            return lhs.localizedStandardCompare(rhs) == .orderedAscending
        }
        return letters.map { LibrarySection(letter: $0, words: groups[$0] ?? []) }
    }

    private var filterCounts: [WordFilter: Int] {
        Dictionary(uniqueKeysWithValues: WordFilter.allCases.map { filter in
            (filter, store.words.filter { filter.includes($0.state) }.count)
        })
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AtmosphericBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        header
                            .padding(.horizontal, LexTheme.horizontalPadding)
                        if let message = store.errorMessage {
                            LexNotice(message: message) {
                                store.errorMessage = nil
                            }
                            .padding(.horizontal, LexTheme.horizontalPadding)
                        }
                        if !store.words.isEmpty {
                            FilterPillBar(selection: $filter, counts: filterCounts)
                        }
                        wordList
                            .padding(.horizontal, LexTheme.horizontalPadding)
                    }
                    .padding(.bottom, 110)
                    .lexReadableColumn()
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .lexScreenChrome()
            .searchable(text: $searchText, prompt: "Word, line, or definition")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        LexHaptics.tap()
                        showCapture = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.body.weight(.medium))
                            .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Keep a word")
                }
            }
            .refreshable { await store.load() }
            .onChange(of: store.words) { _, _ in
                if filter != .all, filterCounts[filter] == 0 {
                    filter = .all
                }
            }
            .navigationDestination(item: $selectedWord) { word in
                WordDetailView(word: word)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("YOUR COLLECTION")
                .lexFont(LexTypography.section(11))
                .tracking(1.1)
                .foregroundStyle(secondary)
            Text("Your words")
                .lexFont(LexTypography.pageTitle(32))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
            if store.words.count > 0 {
                Text("\(store.words.count) words kept from your reading")
                    .lexFont(LexTypography.body(16))
                    .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var wordList: some View {
        if !store.hasLoaded && store.words.isEmpty {
            LexStatusLine(
                title: "Opening your shelf",
                message: "Lex is gathering the words you’ve kept."
            )
        } else if shelf.isEmpty {
            emptyShelf
        } else {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                ForEach(sections) { section in
                    Section {
                        ForEach(Array(section.words.enumerated()), id: \.element.id) { index, word in
                            wordRow(word)
                            if index < section.words.count - 1 {
                                Rectangle()
                                    .fill(LexColors.hairline(for: colorScheme, contrast: contrast))
                                    .frame(height: 0.5)
                            }
                        }
                    } header: {
                        Text(section.letter)
                            .lexFont(LexTypography.caption(13))
                            .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 16)
                            .padding(.bottom, 4)
                            .background(LexColors.background(for: colorScheme, contrast: contrast))
                            .accessibilityAddTraits(.isHeader)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var emptyShelf: some View {
        let searching = !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        VStack(alignment: .leading, spacing: 12) {
            if searching {
                LexStatusLine(
                    title: "Nothing matches",
                    message: "No word or line matches “\(searchText)”."
                )
                Button("Clear Search") {
                    LexHaptics.tap()
                    searchText = ""
                }
                .lexFont(LexTypography.body(16))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                .buttonStyle(.plain)
            } else if store.words.isEmpty {
                LexStatusLine(
                    title: "Your shelf is empty",
                    message: "Save a sentence from a book, then tap the word you want to keep."
                )
                LexPrimaryButton(title: "Keep a Word", compact: true) {
                    LexHaptics.tap()
                    showCapture = true
                }
            } else {
                LexStatusLine(
                    title: emptyFilterTitle,
                    message: emptyFilterMessage
                )
            }
        }
    }

    private var emptyFilterTitle: String {
        switch filter {
        case .all: "Your shelf is empty"
        case .new: "Nothing is new"
        case .forming: "Nothing is forming"
        case .slipping: "Nothing is slipping"
        case .settled: "Nothing has settled"
        }
    }

    private var emptyFilterMessage: String {
        switch filter {
        case .all:
            "Save a sentence from a book, then tap the word you want to keep."
        case .new:
            "Words you just kept will show up here."
        case .forming:
            "Words you’re still meeting will show up here."
        case .slipping:
            "Words that need a gentler pass will show up here."
        case .settled:
            "Words that have settled in will show up here."
        }
    }

    private var ink: Color { LexColors.primaryText(for: colorScheme, contrast: contrast) }
    private var secondary: Color { LexColors.secondaryText(for: colorScheme, contrast: contrast) }
    private var slipping: Color { LexColors.slipping(for: colorScheme, contrast: contrast) }

    private func wordRow(_ word: WordItem) -> some View {
        let fading = word.state == .fragile || word.state == .recovery
        let gloss = gloss(for: word)
        return Button {
            LexHaptics.soft()
            selectedWord = word
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(word.word)
                        .lexFont(LexTypography.body(17, weight: .semibold))
                        .foregroundStyle(fading ? slipping : ink)
                        .underline(fading, color: slipping)
                        .lexLineLimit(1)
                    if !gloss.isEmpty {
                        Text(gloss)
                            .lexFont(LexTypography.body(15))
                            .foregroundStyle(secondary)
                            .lexLineLimit(1)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(secondary.opacity(0.65))
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(LexPressStyle())
        .accessibilityLabel(spoken(word, gloss: gloss, fading: fading))
    }

    private func gloss(for word: WordItem) -> String {
        let simple = word.simplifiedMeaning.trimmingCharacters(in: .whitespacesAndNewlines)
        if !simple.isEmpty { return simple }
        return word.definition.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func spoken(_ word: WordItem, gloss: String, fading: Bool) -> String {
        var parts = [word.word]
        if fading { parts.append("slipping") }
        if !gloss.isEmpty { parts.append(gloss) }
        return parts.joined(separator: ", ")
    }

    private func sectionLetter(for word: WordItem) -> String {
        let trimmed = word.word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "#" }
        let folded = String(first).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        guard let letter = folded.first, letter.isLetter else { return "#" }
        return String(letter).uppercased(with: .current)
    }

    private func matches(_ word: WordItem, search: String) -> Bool {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        let haystack = [
            word.word,
            word.context ?? "",
            word.definition,
            word.simplifiedMeaning,
            word.exampleUsage
        ].joined(separator: " ")
        return haystack.localizedCaseInsensitiveContains(query)
    }
}

private struct LibrarySection: Identifiable {
    let letter: String
    let words: [WordItem]

    var id: String { letter }
}

#Preview {
    let store = AppStore()
    store.hasLoaded = true
    return LibraryView(showCapture: .constant(false))
        .environment(store)
        .environment(AuthSession())
}
