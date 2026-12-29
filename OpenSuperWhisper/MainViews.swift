import AppKit
import SwiftUI

// The main window's sidebar navigation (mockup: Typeless-style — white-first,
// generous whitespace, typography-led). Three destinations; Settings stays a
// separate window reached from the sidebar footer.

enum MainTab: String, CaseIterable, Identifiable {
    // History is its own tab again (2026-11-24): Home keeps a "This week" card and the
    // last 3 dictations; History has the full list; Stats has the charts and Wrapped.
    case home, history, stats, dictionary, snippets
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return String(localized: "Home")
        case .history: return String(localized: "History")
        case .stats: return String(localized: "Stats")
        case .dictionary: return String(localized: "Dictionary")
        case .snippets: return String(localized: "Snippets")
        }
    }

    /// Tabs that wear a "NEW" badge until first opened.
    var isNew: Bool { self == .history || self == .stats }

    var icon: String {
        switch self {
        case .home: return "house"
        case .history: return "clock"
        case .stats: return "chart.bar"
        case .dictionary: return "character.book.closed"
        case .snippets: return "text.quote"
        }
    }
}

struct MainSidebar: View {
    @Binding var selection: MainTab
    let openSettings: () -> Void
    let openReleaseNotes: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var transcriptionService = TranscriptionService.shared

    @State private var versionHovered = false
    /// Raw values of the new tabs already opened (their "NEW" badge is gone).
    @AppStorage("mainTabsSeen", store: DefaultsStore.current) private var seenTabs = ""

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Rhino")
                .scaledFont(size: 19, weight: .bold)
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 14)

            ForEach(MainTab.allCases) { tab in
                Button {
                    selection = tab
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: tab.icon)
                            .frame(width: 18)
                        Text(tab.title)
                            .scaledFont(size: 13, weight: .medium)
                        Spacer(minLength: 0)
                        if tab.isNew && !seenTabs.split(separator: ",").contains(Substring(tab.rawValue)) {
                            Text("NEW")
                                .scaledFont(size: 9, weight: .bold)
                                .foregroundColor(StatsPalette(scheme: colorScheme).link)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(StatsPalette(scheme: colorScheme).tint))
                                .overlay(Capsule().stroke(StatsPalette(scheme: colorScheme).tintBorder, lineWidth: 1))
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .foregroundColor(selection == tab ? .primary : .secondary)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selection == tab ? Color.primary.opacity(0.06) : .clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Spacer()

            InviteSidebarCard()

            // Quiet warm-up pill: the engine preloads at launch so the first
            // dictation is instant; this is the only place that says so.
            if transcriptionService.isLoading {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("Warming up…")
                        .scaledFont(size: 11)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
            }

            HStack {
                Button(action: openSettings) {
                    Image(systemName: "gear")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Settings")

                // Feedback sits next to Settings so it's one click from the main
                // window, not just the menu bar. Same window as "Send Feedback…".
                Button {
                    NotificationCenter.default.post(name: .openFeedback, object: nil)
                } label: {
                    // A hair smaller than the gear: the envelope glyph reads
                    // wider at the same point size.
                    Image(systemName: "envelope")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Send feedback")

                Spacer()
                // The version is the handle people reach for when they wonder what
                // changed — clicking it opens the release notes it names.
                Button(action: openReleaseNotes) {
                    Text("v\(version)")
                        .scaledFont(size: 10.5, design: .monospaced)
                        .foregroundColor(.secondary.opacity(versionHovered ? 1 : 0.7))
                        .underline(versionHovered)
                }
                .buttonStyle(.plain)
                .help("What's new in v\(version)")
                .onHover { inside in
                    versionHovered = inside
                    if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 6)
        .frame(width: 168)
        .onChange(of: selection) { _, tab in
            guard tab.isNew else { return }
            var seen = Set(seenTabs.split(separator: ",").map(String.init))
            if seen.insert(tab.rawValue).inserted { seenTabs = seen.sorted().joined(separator: ",") }
        }
        .background(ThemePalette.panelSurface(colorScheme).opacity(0.5))
    }
}

// MARK: - Home (stats)

/// Lifetime dictation stats computed from the local history DB. All of this
/// exists BECAUSE everything stores to this Mac — the stats page is the
/// visible payoff of local history.
@MainActor
final class DictationStats: ObservableObject {
    @Published var totalSeconds: Double = 0
    @Published var totalWords: Int = 0
    @Published var dictations: Int = 0

    /// Words-per-minute while actually speaking (words / recorded time).
    var averageWPM: Int {
        totalSeconds > 5 ? Int((Double(totalWords) / (totalSeconds / 60)).rounded()) : 0
    }

    /// Typing the same words at 40 WPM, minus the time spent dictating.
    var secondsSaved: Double {
        max(0, Double(totalWords) / 40.0 * 60.0 - totalSeconds)
    }

    func reload() {
        Task {
            // History is capped by retention settings; 20k rows ≈ years of use.
            let rows = (try? await RecordingStore.shared.fetchRecordings(limit: 20000, offset: 0)) ?? []
            let done = rows.filter { $0.status == .completed }
            totalSeconds = done.reduce(0) { $0 + max($1.duration, 0) }
            totalWords = done.reduce(0) { $0 + $1.transcription.split(whereSeparator: \.isWhitespace).count }
            dictations = done.count
        }
    }

    static func format(seconds: Double) -> (String, String) {
        let total = Int(seconds)
        if total >= 3600 { return ("\(total / 3600)", "hr \((total % 3600) / 60) min") }
        if total >= 60 { return ("\(total / 60)", "min") }
        return ("\(total)", "sec")
    }
}

/// The Home tab: title, stats strip, the shortcut + active-model row, then the
/// "This week" card (locked Wrapped under 10 dictations) and the last 3 dictations.
struct HomeHeaderView: View {
    /// Switches the main window's tab ("See your stats →", "All history →").
    var openTab: (MainTab) -> Void = { _ in }
    @StateObject private var stats = DictationStats()
    @Environment(\.colorScheme) private var colorScheme
    @State private var modelMissing = false
    @State private var cleanupOffer = CleanupOffer.shouldShow
    @State private var shortcutDescription = "—"
    @State private var modelInfo: (name: String, description: String)? = Self.activeModelInfo()

    /// Name + one-line description of the model that will transcribe the next
    /// dictation. Shown on Home so quality tradeoffs are attributable to the model
    /// choice ("I picked the fast model") instead of reading as the app being bad.
    private static func activeModelInfo() -> (name: String, description: String)? {
        guard let option = ModelCatalog.activeOption() else { return nil }
        switch option.engine {
        case "fluidaudio":
            let match = SettingsFluidAudioModels.availableModels
                .first { $0.version == option.identifier }
            return (match?.name ?? "Parakeet \(option.identifier)",
                    match?.description ?? "Fast, on-device")
        case "cohere":
            let match = SettingsFluidAudioModels.cohereModels.first
            return (match?.name ?? "Cohere Nano", match?.description ?? "14 languages · auto-detect")
        default:
            let filename = URL(fileURLWithPath: option.identifier).lastPathComponent
            let match = SettingsDownloadableModels.allModels
                .first { $0.filename == filename }
            return (match?.name ?? option.displayName,
                    match?.description ?? "Whisper, on-device")
        }
    }

    /// True when the first dictation would fail before it starts: the active engine is
    /// Whisper and no model file is on disk (never picked one, or the pref points at a
    /// file that's gone — migrated installs and pre-0.1.0 test builds land here). The
    /// onboarding gate can't catch these, so Home says it instead of the first
    /// dictation failing. Parakeet fetches its model on first use, so it never trips.
    private static func isModelMissing() -> Bool {
        let prefs = AppPreferences.shared
        guard prefs.selectedEngine == "whisper" else { return false }
        guard let path = prefs.selectedWhisperModelPath ?? prefs.selectedModelPath,
              FileManager.default.fileExists(atPath: path) else {
            // Any downloaded model on disk still counts — the engine can't use it until
            // it's selected, so the banner stays until the user picks one in Settings.
            return true
        }
        return false
    }

    private func reloadShortcutDescription() {
        shortcutDescription = RecordingTriggerSet
            .load(from: AppPreferences.shared.recordingTriggers)
            .primaryDescription
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Speak, don't type")
                    .scaledFont(size: 26, weight: .bold)
                HStack(spacing: 6) {
                    Image(systemName: "lock")
                        .imageScale(.small)
                    Text("Everything stays on this Mac.")
                }
                .scaledFont(size: 12.5)
                .foregroundColor(.secondary)
            }
            .padding(.top, 22)

            if modelMissing {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("No speech model installed")
                            .scaledFont(size: 13, weight: .semibold)
                        Text("Dictation won't work until a model is downloaded to this Mac.")
                            .scaledFont(size: 12)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Get a model") {
                        NotificationCenter.default.post(name: .openSettingsModelsTab, object: nil)
                    }
                    .controlSize(.regular)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.10)))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.orange.opacity(0.35), lineWidth: 1))
            } else if cleanupOffer {
                CleanupOfferCard { cleanupOffer = false }
            }

            // One-row stats strip (Willow-style) — label above, value below.
            let time = DictationStats.format(seconds: stats.totalSeconds)
            let saved = DictationStats.format(seconds: stats.secondsSaved)
            HStack(alignment: .top, spacing: 0) {
                statColumn(label: "Dictated words", big: compact(stats.totalWords), small: "words")
                statColumn(label: "Time saved", big: saved.0, small: saved.1)
                statColumn(label: "Dictation time", big: time.0, small: time.1)
                statColumn(label: "Average speed",
                           big: stats.averageWPM > 0 ? "\(stats.averageWPM)" : "—", small: "wpm")
            }
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(ThemePalette.panelSurface(colorScheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(ThemePalette.panelBorder(colorScheme), lineWidth: 1)
            )

            HStack(spacing: 10) {
                Text("Dictate")
                    .scaledFont(size: 12.5)
                    .foregroundColor(.secondary)
                Text(shortcutDescription)
                    .scaledFont(size: 12.5, weight: .semibold, design: .monospaced)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(ThemePalette.panelSurface(colorScheme))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(ThemePalette.panelBorder(colorScheme), lineWidth: 1)
                    )
                Text("anywhere, in any app")
                    .scaledFont(size: 12.5)
                    .foregroundColor(.secondary)
                Spacer()

                // The active model, always visible — so "transcription felt off" can be
                // traced to "ah, I picked the fast model" without opening Settings.
                if let modelInfo {
                    Button {
                        NotificationCenter.default.post(name: .openSettingsModelsTab, object: nil)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "cpu")
                                .imageScale(.small)
                                .foregroundColor(.secondary)
                            Text(LocalizedStringKey(modelInfo.name))
                                .scaledFont(size: 12, weight: .semibold)
                            Text(LocalizedStringKey(modelInfo.description))
                                .scaledFont(size: 12)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .scaledFont(size: 9, weight: .semibold)
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(ThemePalette.panelSurface(colorScheme)))
                        .overlay(Capsule().stroke(ThemePalette.panelBorder(colorScheme), lineWidth: 1))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Change the dictation model")
                }
            }

            // Below the Dictate row (Noah: odd above it). Locked Wrapped with progress
            // until 10 dictations, then this week's summary; a click opens Stats.
            HomeWeekSection(shortcut: shortcutDescription) { openTab(.stats) }

            HomeRecentSection { openTab(.history) }
                .padding(.top, 6)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
        .onAppear {
            stats.reload()
            RhinoStatsModel.shared.refresh()
            modelMissing = Self.isModelMissing()
            reloadShortcutDescription()
        }
        .onReceive(NotificationCenter.default.publisher(for: .hotkeySettingsChanged)) { _ in
            reloadShortcutDescription()
        }
        .onReceive(NotificationCenter.default.publisher(for: .cleanupOfferChanged)) { _ in
            refreshCleanupOffer()
        }
        .onReceive(NotificationCenter.default.publisher(
            for: RecordingStore.recordingsDidUpdateNotification)) { _ in
            stats.reload()
            RhinoStatsModel.shared.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: .modelSelectionDidChange)) { _ in
            modelMissing = Self.isModelMissing()
            modelInfo = Self.activeModelInfo()
        }
        // Re-check when the main window comes back to front — the user typically fixes
        // this in Settings and returns here expecting the banner gone.
        .onReceive(NotificationCenter.default.publisher(
            for: NSWindow.didBecomeKeyNotification)) { _ in
            modelMissing = Self.isModelMissing()
            modelInfo = Self.activeModelInfo()
            refreshCleanupOffer()
        }
    }

    /// A card already on screen stays once the model lands, until its Done is clicked, so
    /// the "AI cleanup is on" confirmation isn't pulled the moment the window regains focus.
    private func refreshCleanupOffer() {
        cleanupOffer = CleanupOffer.shouldShow
            || (cleanupOffer && AppPreferences.shared.aiPostProcessingEnabled
                && LLMModelManager.shared.isDefaultModelDownloaded())
    }

    private func compact(_ n: Int) -> String {
        n >= 10_000 ? String(format: "%.1fK", Double(n) / 1000) : "\(n)"
    }

    /// One column of the stats strip: small gray label above, value + unit below.
    private func statColumn(label: LocalizedStringKey, big: String, small: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .scaledFont(size: 11.5)
                .foregroundColor(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(big)
                    .scaledFont(size: 22, weight: .bold)
                Text(LocalizedStringKey(small))
                    .scaledFont(size: 12, weight: .medium)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
    }
}

// MARK: - AI cleanup offer

/// Home's one-click offer to fetch the AI-cleanup model, shown while `CleanupOffer` says
/// so. The click is the consent the download needs; "Not now" hides it for good
/// (Settings → Output keeps the same download). Progress comes from `LLMModelManager`,
/// not this view: Home is rebuilt on every tab switch, mid-download included.
struct CleanupOfferCard: View {
    let close: () -> Void
    @ObservedObject private var models = LLMModelManager.shared
    @State private var error: String?
    @Environment(\.colorScheme) private var colorScheme

    private var finished: Bool {
        models.defaultModelProgress == nil && models.isDefaultModelDownloaded()
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: finished ? "checkmark.circle.fill" : "wand.and.stars")
                .foregroundColor(finished ? STheme.ok : STheme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(finished ? "AI cleanup is on" : "Want lists and emails formatted for you?")
                    .scaledFont(size: 13, weight: .semibold)
                Text(finished
                     ? String(localized: "Lists and emails you dictate will come out laid out.")
                     : error ?? String(localized: "Rhino can do it on this Mac. One-time 1 GB download; your words never leave."))
                    .scaledFont(size: 12)
                    .foregroundColor(error == nil ? .secondary : .red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if finished {
                Button("Done", action: close)
            } else if let progress = models.defaultModelProgress {
                ProgressView(value: progress).frame(width: 110).controlSize(.small)
            } else {
                Button("Not now") {
                    AppPreferences.shared.cleanupOfferDismissed = true
                    close()
                }
                .buttonStyle(.borderless)
                .foregroundColor(.secondary)
                Button(error == nil ? "Download" : "Try again", action: download)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(ThemePalette.panelSurface(colorScheme)))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .stroke(ThemePalette.panelBorder(colorScheme), lineWidth: 1))
    }

    private func download() {
        error = nil
        Task { @MainActor in
            do {
                try await LLMModelManager.shared.downloadDefaultModel()
                // Load it now so the first formatted dictation doesn't wait for it.
                BuiltInLlamaBackend.shared.preload()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

// MARK: - Dictionary tab

struct DictionaryTabView: View {
    @State private var entries: [CustomDictionaryEntry] =
        CustomDictionary.merged(AppPreferences.shared.customDictionaryEntries)
    @State private var enabled = AppPreferences.shared.customDictionaryEnabled
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("Dictionary")
                        .scaledFont(size: 34, weight: .bold)
                    Spacer()
                    Toggle("", isOn: $enabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .onChange(of: enabled) { _, on in
                            AppPreferences.shared.customDictionaryEnabled = on
                        }
                }
                .padding(.top, 26)

                Text("Your names and jargon, spelled right every time. Add the correct spelling and Rhino fixes close misspellings of it; add how it's misheard for anything it still misses. Stored only on this Mac.")
                    .scaledFont(size: 12.5)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                DictionaryBadgeEditor(entries: $entries)
                    .onChange(of: entries) { _, new in
                        AppPreferences.shared.customDictionaryEntries = new
                    }
                    .opacity(enabled ? 1 : 0.4)
                    .disabled(!enabled)

                Spacer(minLength: 20)
            }
            .padding(.horizontal, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(ThemePalette.windowBackground(colorScheme))
        .onReceive(NotificationCenter.default.publisher(for: .customDictionaryDidChange)) { _ in
            // Another editor (a history row's "Fix a word") changed the rules; refresh our copy.
            entries = CustomDictionary.merged(AppPreferences.shared.customDictionaryEntries)
            enabled = AppPreferences.shared.customDictionaryEnabled
        }
    }
}

extension Notification.Name {
    static let customDictionaryDidChange = Notification.Name("customDictionaryDidChange")
}

// MARK: - Permissions banner

/// Slim banner shown at the top of the main window while microphone or Accessibility is missing.
struct PermissionsBanner: View {
    @ObservedObject var permissionsManager: PermissionsManager

    private var message: LocalizedStringKey {
        let mic = permissionsManager.isMicrophonePermissionGranted
        let ax = permissionsManager.isAccessibilityPermissionGranted
        switch (mic, ax) {
        case (false, true):
            return "Rhino needs Microphone access to hear you."
        case (true, false):
            return "Rhino needs Accessibility to paste text into other apps. Already on? The grant went stale — remove Rhino from the list and re-add it."
        default:
            return "Rhino needs Microphone and Accessibility permissions."
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
            Text(message)
                .scaledFont(size: 12, weight: .medium)
            Spacer()
            Button("Open System Settings") {
                // Microphone first, then Accessibility. The accessibility path also asks macOS to
                // register this binary in the list (see PermissionsManager) so the user doesn't
                // add the wrong copy by hand.
                if !permissionsManager.isMicrophonePermissionGranted {
                    permissionsManager.requestMicrophonePermissionOrOpenSystemPreferences()
                } else {
                    permissionsManager.requestAccessibilityPermissionOrOpenSystemPreferences()
                }
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.12))
    }
}

// (HistoryKeepBar was retired when History merged into Home — the keep-history
// toggle lives in Settings → History & Privacy.)
