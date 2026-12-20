import SwiftUI

struct MainTabView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(AppStore.self) private var store
    @State private var showCapture = false
    @State private var sharedPhrase = ""

    var body: some View {
        @Bindable var store = store
        TabView(selection: $store.selectedTab) {
            Tab("Today", systemImage: "book.closed.fill", value: LexTab.today) {
                TodayView(showCapture: $showCapture)
            }
            .badge(store.dueCount)

            Tab("Library", systemImage: "books.vertical.fill", value: LexTab.library) {
                LibraryView(showCapture: $showCapture)
            }

            Tab("Insights", systemImage: "chart.bar.fill", value: LexTab.insights) {
                InsightsView()
            }
        }
        .tint(LexColors.action(for: colorScheme, contrast: contrast))
        .modifier(LexTabMinimize())
        .onAppear { openCaptureIfRequested() }
        .onChange(of: store.captureRequested) { _, _ in
            openCaptureIfRequested()
        }
        .onChange(of: store.captureSignal) { _, _ in
            openCaptureIfRequested()
        }
        .sheet(isPresented: $showCapture, onDismiss: { sharedPhrase = "" }) {
            CaptureWordSheet(initialPhrase: sharedPhrase) { word in
                store.presentCapturedWord(word)
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(32)
        }
    }
}

private extension MainTabView {
    func openCaptureIfRequested() {
        let phrase = store.pendingCapturePhrase ?? SharedCapture.peek()
        LexLog.log("openCapture requested=\(store.captureRequested) phraseChars=\(phrase?.count ?? 0)")
        guard store.captureRequested || phrase?.isEmpty == false else { return }
        store.captureRequested = false
        store.pendingCapturePhrase = nil
        SharedCapture.clear()
        if let phrase, !phrase.isEmpty {
            let current = sharedPhrase.trimmingCharacters(in: .whitespacesAndNewlines)
            // The open URL may repeat a clipped copy of a passage already taken from the App Group.
            let shorterCopy = !current.isEmpty && current.hasPrefix(phrase) && phrase.count < current.count
            if !shorterCopy {
                sharedPhrase = phrase
            }
        }
        showCapture = true
    }
}

private struct LexTabMinimize: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content
        }
    }
}

#Preview {
    MainTabView()
        .environment(AppStore())
        .environment(AuthSession())
}
