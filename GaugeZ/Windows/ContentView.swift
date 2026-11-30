import ApplicationServices
import Combine
import SwiftUI

private enum SettingsDestination: String, CaseIterable, Identifiable {
    case general = "General"
    case notifications = "Notifications"
    case providers = "Providers"
    case appearance = "Appearance"
    case gaugedock = "Gaugedock"
    case diagnostics = "Diagnostics"
    case updates = "Updates"

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .general: "General"
        case .notifications: "Notifications"
        case .providers: "Providers"
        case .appearance: "Appearance"
        // The feature's own name, the same in every language.
        case .gaugedock: LocalizedStringKey(stringLiteral: GaugedockController.name)
        case .diagnostics: "Diagnostics"
        case .updates: "Updates"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .notifications: "bell.badge.fill"
        case .providers: "square.stack.3d.up.fill"
        case .appearance: "paintbrush.pointed.fill"
        case .gaugedock: "dock.rectangle"
        case .diagnostics: "waveform.path.ecg"
        case .updates: "arrow.triangle.2.circlepath"
        }
    }
}

private enum SettingsPalette {
    static let background = Color(red: 0.048, green: 0.055, blue: 0.071)
    static let sidebar = Color(red: 0.034, green: 0.040, blue: 0.054)
    static let card = Color.white.opacity(0.052)
    static let cardStroke = Color.white.opacity(0.085)
    static let divider = Color.white.opacity(0.07)
    static let primary = Color.white.opacity(0.94)
    static let secondary = Color.white.opacity(0.56)
    static let tertiary = Color.white.opacity(0.34)
    static let accent = Color(red: 0.27, green: 0.58, blue: 1.00)
    /// Native `.switch` toggles are avoided here; see `RailToggleStyle`.
    static let toggle = RailToggleStyle(glass: false, onColor: accent, width: 38, height: 22)
    static let smallToggle = RailToggleStyle(glass: false, onColor: accent, width: 30, height: 18)
}

/// GaugeZ's standalone settings workspace.
struct SettingsView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var updateManager: UpdateManager
    @State private var destination = SettingsDestination(rawValue: ProcessInfo.processInfo.environment["GAUGEZ_DEBUG_SETTINGS"] ?? "") ?? .providers

    var body: some View {
        HStack(spacing: 0) {
            SettingsSidebar(selection: $destination, enabledCount: store.enabledProviders.count,
                            updatePending: updateManager.pendingUpdateVersion != nil)

            Rectangle()
                .fill(SettingsPalette.divider)
                .frame(width: 1)

            Group {
                switch destination {
                case .general:
                    GeneralSettingsPage(store: store)
                case .notifications:
                    NotificationsSettingsPage(store: store)
                case .providers:
                    ProvidersSettingsPage(store: store)
                case .appearance:
                    AppearanceSettingsPage(store: store)
                case .gaugedock:
                    GaugedockSettingsPage(store: store)
                case .diagnostics:
                    DiagnosticsSettingsPage(store: store)
                case .updates:
                    UpdatesSettingsPage(updateManager: updateManager)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack(alignment: .topTrailing) {
                    SettingsPalette.background
                    RadialGradient(
                        colors: [SettingsPalette.accent.opacity(0.08), .clear],
                        center: .topTrailing,
                        startRadius: 0,
                        endRadius: 390
                    )
                }
                .ignoresSafeArea()
            }
        }
        .environmentObject(store)
        .environment(\.locale, store.effectiveLocale)
        .preferredColorScheme(.dark)
        .tint(SettingsPalette.accent)
        .frame(minWidth: 948, idealWidth: 1028, minHeight: 560, idealHeight: 680)
    }
}

private struct UpdatesSettingsPage: View {
    @ObservedObject var updateManager: UpdateManager

    var body: some View {
        SettingsPageContainer {
            SettingsPageHeader(
                eyebrow: "SOFTWARE UPDATE",
                title: "Updates",
                subtitle: "Keep GaugeZ current with the latest improvements and fixes."
            )

            VStack(spacing: 0) {
                SettingsControlRow(
                    title: "Automatic checks",
                    subtitle: "Periodically check for new versions in the background"
                ) {
                    Toggle("", isOn: $updateManager.automaticallyChecksForUpdates)
                        .labelsHidden()
                        .toggleStyle(SettingsPalette.toggle)
                }

                SettingsRowDivider()

                SettingsControlRow(
                    title: "Current version",
                    subtitle: LocalizedStringKey(updateManager.currentVersion)
                ) {
                    if let version = updateManager.pendingUpdateVersion {
                        Button("Update to \(version)") {
                            updateManager.checkForUpdates()
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button("Check Now") {
                            updateManager.checkForUpdates()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!updateManager.canCheckForUpdates)
                    }
                }

                if let message = updateManager.outcome.message {
                    SettingsRowDivider()
                    Text(message)
                        .font(.system(size: 11))
                        .foregroundStyle(SettingsPalette.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
                }
            }
            .padding(.horizontal, 18)
            .settingsCard()

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "checkmark.shield.fill")
                    .foregroundStyle(SettingsPalette.accent)
                Text("Updates are verified with GaugeZ's signing key before they are installed.")
                    .font(.system(size: 11))
                    .foregroundStyle(SettingsPalette.secondary)
            }
            .padding(.horizontal, 4)
        }
    }
}

private struct SettingsSidebar: View {
    @Binding var selection: SettingsDestination
    let enabledCount: Int
    var updatePending = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 42, height: 42)
                .shadow(color: SettingsPalette.accent.opacity(0.24), radius: 12, y: 5)

                VStack(alignment: .leading, spacing: 1) {
                    GaugeZWordmark(size: 18, primaryColor: SettingsPalette.primary)
                    Text("Settings")
                        .font(.caption)
                        .foregroundStyle(SettingsPalette.secondary)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 22)
            .padding(.bottom, 25)

            Text("PREFERENCES")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(SettingsPalette.tertiary)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)

            VStack(spacing: 5) {
                ForEach(SettingsDestination.allCases) { item in
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            selection = item
                        }
                    } label: {
                        HStack(spacing: 11) {
                            Image(systemName: item.symbol)
                                .font(.system(size: 13, weight: .semibold))
                                .frame(width: 17)
                            Text(item.title)
                                .font(.system(size: 13, weight: .medium))
                            Spacer(minLength: 4)
                            if item == .providers {
                                Text("\(enabledCount)")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(selection == item ? .white : SettingsPalette.secondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(
                                        Color.white.opacity(selection == item ? 0.15 : 0.07),
                                        in: Capsule()
                                    )
                            }
                            if item == .updates, updatePending {
                                Circle()
                                    .fill(Color(red: 1, green: 0.27, blue: 0.23))
                                    .frame(width: 8, height: 8)
                                    .accessibilityLabel("Update available")
                            }
                        }
                        .foregroundStyle(selection == item ? .white : SettingsPalette.secondary)
                        .padding(.horizontal, 12)
                        .frame(height: 38)
                        .background {
                            if selection == item {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(SettingsPalette.accent.opacity(0.18))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .strokeBorder(SettingsPalette.accent.opacity(0.22), lineWidth: 1)
                                    }
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.green.opacity(0.8))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Local by design")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(SettingsPalette.secondary)
                    Text("Credentials stay on this Mac")
                        .font(.system(size: 9.5))
                        .foregroundStyle(SettingsPalette.tertiary)
                }
            }
            .padding(16)
        }
        .frame(width: 236)
        .frame(maxHeight: .infinity)
        .background(SettingsPalette.sidebar.ignoresSafeArea())
    }
}

private struct ProvidersSettingsPage: View {
    @ObservedObject var store: UsageStore
    @AppStorage("hasSeenIntroduction") private var hasSeenIntroduction = false

    private var liveCount: Int {
        store.visibleProviders.filter { store.snapshot(for: $0).health == .live }.count
    }

    var body: some View {
        SettingsPageContainer {
            SettingsPageHeader(
                eyebrow: "INTEGRATIONS",
                title: "Connected providers",
                subtitle: "Choose which AI subscriptions appear in your edge rail."
            ) {
                Button(action: store.refresh) {
                    Label("Refresh all", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }

            if !hasSeenIntroduction {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Welcome to GaugeZ").font(.headline)
                    Text("Hover the screen-edge tab to see quota remaining. Select a provider for its windows and reset times. The rail shows your most constrained window unless you choose another.")
                    Text("GaugeZ uses the sign-in from each enabled provider. Disable any you do not want it to read. Activity monitoring is optional and stays on this Mac.")
                        .foregroundStyle(SettingsPalette.secondary)
                    Text("For keyboard access, choose Usage… in the GaugeZ menu bar menu.")
                    Button("Got it") { hasSeenIntroduction = true }.buttonStyle(.borderedProminent)
                }
                .font(.callout)
                .padding(16)
                .settingsCard()
            }

            HStack(spacing: 8) {
                SummaryPill(
                    text: "\(store.enabledProviders.count) enabled",
                    symbol: "checkmark.circle.fill",
                    color: SettingsPalette.accent
                )
                SummaryPill(
                    text: "\(liveCount) live",
                    symbol: "bolt.fill",
                    color: .green
                )
            }

            VStack(spacing: 10) {
                ForEach(store.providerOrder) { provider in
                    ProviderSettingsRow(
                        provider: provider,
                        snapshot: store.snapshot(for: provider),
                        enabled: Binding(
                            get: { store.enabledProviders.contains(provider) },
                            set: { store.setProvider(provider, enabled: $0) }
                        ),
                        alertsEnabled: Binding(
                            get: { !store.mutedAlertProviders.contains(provider.rawValue) },
                            set: { enabled in
                                if enabled { store.mutedAlertProviders.remove(provider.rawValue) }
                                else { store.mutedAlertProviders.insert(provider.rawValue) }
                            }
                        ),
                        claudeSource: $store.claudeSource,
                        canMoveUp: store.providerOrder.first != provider,
                        canMoveDown: store.providerOrder.last != provider,
                        move: { store.moveProvider(provider, by: $0) },
                        openProvider: { store.open(provider) }
                    )
                }
            }

            Label(
                "Disabling a provider removes it from the rail and clears its cached values.",
                systemImage: "info.circle"
            )
            .font(.system(size: 11.5))
            .foregroundStyle(SettingsPalette.tertiary)
            .padding(.top, 2)
        }
    }
}

private struct ProviderSettingsRow: View {
    let provider: ProviderID
    let snapshot: UsageSnapshot
    @Binding var enabled: Bool
    @Binding var alertsEnabled: Bool
    @Binding var claudeSource: ClaudeSource
    let canMoveUp: Bool
    let canMoveDown: Bool
    let move: (Int) -> Void
    let openProvider: () -> Void
    @EnvironmentObject private var store: UsageStore
    @State private var isRenaming = false
    @State private var draftName = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 10) {
            ProviderLogo(provider: provider, size: 20)
                .frame(width: 38, height: 38)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
                }

            VStack(alignment: .leading, spacing: 5) {
                nameField
                HealthBadge(health: snapshot.health)
            }
            .frame(width: 100, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                Text(statusTitle)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(enabled ? SettingsPalette.primary : SettingsPalette.secondary)
                Text(statusDetail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(SettingsPalette.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(width: 120, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                Text("SOURCE")
                    .font(.system(size: 8.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(SettingsPalette.tertiary)

                if provider == .claude, enabled {
                    Picker("Claude source", selection: $claudeSource) {
                        ForEach(ClaudeSource.allCases) { source in
                            Text(source.label).tag(source)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .help(claudeSource.summary)
                } else {
                    Text(enabled ? snapshot.source : String(localized: "Disabled", bundle: .language))
                        .font(.system(size: 10.5))
                        .foregroundStyle(SettingsPalette.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(enabled ? snapshot.source : String(localized: "Provider disabled", bundle: .language))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                Text("ALERTS")
                    .font(.system(size: 8.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(SettingsPalette.tertiary)
                Toggle("Usage alerts for \(provider.displayName)", isOn: $alertsEnabled)
                    .labelsHidden()
                    .toggleStyle(SettingsPalette.smallToggle)
                    .help("Notify at the warning and critical levels")
                    .disabled(!enabled)
            }
            .padding(.trailing, 6)

            reorderControls

            Button("Open", action: openProvider)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!enabled)

            Toggle("Enable \(provider.displayName)", isOn: $enabled)
                .labelsHidden()
                .toggleStyle(SettingsPalette.toggle)
                .controlSize(.small)
            }
            if enabled, provider.needsSetup {
                ProviderSetupRow(provider: provider, store: store)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .settingsCard()
        .opacity(enabled ? 1 : 0.62)
        .animation(.easeOut(duration: 0.18), value: enabled)
    }

    /// The account's name, renamed in place: click it, type, Return. A blank name goes back
    /// to the account's own.
    @ViewBuilder
    private var nameField: some View {
        if isRenaming {
            TextField(provider.defaultName, text: $draftName)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(SettingsPalette.primary)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .focused($nameFocused)
                .onSubmit(commitName)
                .onExitCommand { isRenaming = false }
                .onChange(of: nameFocused) { _, focused in if !focused { commitName() } }
                .onAppear { nameFocused = true }
        } else {
            Button {
                draftName = provider.displayName
                isRenaming = true
            } label: {
                Text(provider.displayName)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(SettingsPalette.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            .help(provider.sourceDescription + "\n\n" + String(localized: "Click to rename this account.", bundle: .language))
            .accessibilityHint(Text("Click to rename this account."))
        }
    }

    private func commitName() {
        guard isRenaming else { return }
        isRenaming = false
        store.rename(provider, to: draftName)
    }

    /// Stacked up/down chevrons that shift the provider's place in the rail.
    private var reorderControls: some View {
        VStack(spacing: 2) {
            reorderButton(systemImage: "chevron.up", enabled: canMoveUp, label: String(localized: "Move \(provider.displayName) up in the rail", bundle: .language)) { move(-1) }
            reorderButton(systemImage: "chevron.down", enabled: canMoveDown, label: String(localized: "Move \(provider.displayName) down in the rail", bundle: .language)) { move(1) }
        }
        .padding(.trailing, 2)
    }

    private func reorderButton(systemImage: String, enabled: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(enabled ? SettingsPalette.secondary : SettingsPalette.tertiary.opacity(0.5))
                .frame(width: 22, height: 16)
                .background(Color.white.opacity(enabled ? 0.07 : 0.03), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private var statusTitle: String {
        guard enabled else { return String(localized: "Not shown in rail", bundle: .language) }
        if let remaining = snapshot.remainingPercent {
            return String.localizedStringWithFormat(String(localized: "%@%% remaining", bundle: .language), PercentCopy.text(remaining))
        }
        return snapshot.health.shortLabel
    }

    private var statusDetail: String {
        guard enabled else { return String(localized: "Enable this provider to start tracking usage.", bundle: .language) }
        var details: [String] = []
        if let plan = snapshot.planName { details.append(plan) }
        if snapshot.health != .live, snapshot.remainingPercent != nil {
            details.append(snapshot.health.shortLabel)
        }
        if details.isEmpty { details.append(snapshot.source) }
        return details.joined(separator: " · ")
    }
}

private struct GeneralSettingsPage: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        SettingsPageContainer {
            SettingsPageHeader(
                eyebrow: "APPLICATION",
                title: "General",
                subtitle: "How GaugeZ starts, where it shows itself, and how it follows your sessions."
            )

            SettingsGroup("Startup") {
                SettingsControlRow(title: "Launch at login", subtitle: "Keep GaugeZ available after signing in") {
                    Toggle("Launch at login", isOn: Binding(get: { store.launchAtLogin }, set: { store.setLaunchAtLogin($0) }))
                        .labelsHidden().toggleStyle(SettingsPalette.toggle)
                }
                if let problem = store.loginProblem {
                    Text(problem).font(.caption).foregroundStyle(.orange).padding(12)
                }
                SettingsRowDivider()
                SettingsControlRow(title: "App presence", subtitle: store.appPresence.explanationKey) {
                    Picker("App presence", selection: $store.appPresence) {
                        ForEach(AppPresence.allCases) { presence in Text(presence.titleKey).tag(presence) }
                    }
                    .labelsHidden().frame(width: 130)
                }
                SettingsRowDivider()
                SettingsControlRow(title: "Language", subtitle: "Choose GaugeZ's display language") {
                    Picker("Language", selection: $store.appLanguage) {
                        ForEach(AppLanguage.allCases) { language in
                            Text(language.displayName).tag(language)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 170)
                }
            }

            SettingsGroup("Sessions") {
                SettingsControlRow(title: "Session activity", subtitle: "Show Claude Code, Cursor, Grok Build, Codex, and Antigravity session states from local data. Claude may read a bounded transcript tail when status is missing; transcript text stays on this Mac. Antigravity and the Codex desktop app are inferred from recent writes.") {
                    Toggle("Show session activity", isOn: $store.activityEnabled).labelsHidden().toggleStyle(SettingsPalette.toggle)
                }
                SettingsRowDivider()
                SettingsControlRow(title: "Session peek", subtitle: "Open the rail when work finishes or needs input. Click its provider to raise the owning app.") {
                    Toggle("Session peek", isOn: $store.sessionPeekEnabled).labelsHidden().toggleStyle(SettingsPalette.toggle).disabled(!store.activityEnabled)
                }
                if store.sessionPeekEnabled {
                    SettingsRowDivider()
                    SettingsControlRow(title: "Peek duration", subtitle: "How long the rail stays open") {
                        Picker("Peek duration", selection: $store.sessionPeekSeconds) {
                            ForEach([3.0, 5.0, 8.0, 12.0, 20.0], id: \.self) { seconds in
                                Text(String.localizedStringWithFormat(String(localized: "%lld seconds", bundle: .language), Int64(seconds))).tag(seconds)
                            }
                        }
                        .labelsHidden().frame(width: 130).disabled(!store.activityEnabled)
                    }
                    .padding(.leading, 16)
                }
                SettingsRowDivider()
                SettingsControlRow(title: "Session sounds", subtitle: "Chime when a session finishes or needs input. Only reported sessions chime; inferred activity never does.") {
                    Toggle("Session sounds", isOn: $store.sessionChimeEnabled).labelsHidden().toggleStyle(SettingsPalette.toggle).disabled(!store.activityEnabled)
                }
                if store.sessionChimeEnabled {
                    SettingsRowDivider()
                    ChimePickerRow(title: "Finished work", subtitle: "Plays when a session completes a turn", selection: $store.finishedChime, enabled: store.activityEnabled) {
                        store.previewChime(.finished)
                    }
                    SettingsRowDivider()
                    ChimePickerRow(title: "Needs input", subtitle: "Plays when a session is waiting on you", selection: $store.waitingChime, enabled: store.activityEnabled) {
                        store.previewChime(.blocked)
                    }
                }
            }
        }
    }
}

/// Gaugedock: the pill beside the Dock. Its switch, what it reads and does, and the two things
/// it needs from macOS and the editor, said plainly.
private struct GaugedockSettingsPage: View {
    @ObservedObject var store: UsageStore
    /// Accessibility is granted in System Settings, outside the app: asked again while this
    /// page is open, so "Allowed" appears without reopening Settings.
    @State private var trusted = AXIsProcessTrusted()
    private let trustPoll = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        SettingsPageContainer {
            SettingsPageHeader(
                eyebrow: "CLAUDE CODE",
                title: LocalizedStringKey(stringLiteral: GaugedockController.name),
                subtitle: "A pill beside the Dock that talks to your Claude Code sessions."
            )

            SettingsGroup("Sessions") {
                SettingsControlRow(title: "Show Gaugedock beside the Dock", subtitle: "The ring of the Claude session you are talking to, what it is doing, and a line to send it a message. Click its repository to step to the next session; the arrow lists them all.") {
                    Toggle("Show Gaugedock beside the Dock", isOn: $store.gaugedockEnabled).labelsHidden().toggleStyle(SettingsPalette.toggle)
                }
                SettingsRowDivider()
                Text("Gaugedock reads the session's transcript to show the conversation and what Claude is asking, and types what you send into the terminal it runs in. Nothing leaves this Mac.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(SettingsPalette.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
            }

            if store.gaugedockEnabled {
                SettingsGroup("Appearance") {
                    SettingsControlRow(title: "Look", subtitle: "Match the Dock uses the Dock's own frosted glass. Flat White and Flat Black are solid, with text to match.") {
                        Picker("Look", selection: $store.gaugedockLook) {
                            ForEach(DockTheme.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden().frame(width: 150)
                    }
                    SettingsRowDivider()
                    SettingsControlRow(title: "Side of the Dock", subtitle: "It moves to the other side when there is no room.") {
                        Picker("Side of the Dock", selection: $store.gaugedockOnLeft) {
                            Text("Left").tag(true)
                            Text("Right").tag(false)
                        }
                        .labelsHidden().frame(width: 150)
                    }
                }

                SettingsGroup("What it needs") {
                    SettingsControlRow(title: "Accessibility", subtitle: "To sit level with the Dock's icons, and to type into terminals other than Terminal and iTerm2.") {
                        if trusted {
                            Text("Allowed").font(.system(size: 12, weight: .medium)).foregroundStyle(SettingsPalette.secondary)
                        } else {
                            Button("Allow…") { DockFrame.requestTrust() }
                        }
                    }
                    SettingsRowDivider()
                    Text("Sessions in VS Code, Cursor or Windsurf are reached through a small extension GaugeZ installs there the first time you send to one. Reload the editor's window once after that.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(SettingsPalette.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                }
            }
        }
        .onReceive(trustPoll) { _ in
            let now = AXIsProcessTrusted()
            if now != trusted { trusted = now }
        }
    }
}

/// What GaugeZ says about limits: system threshold notifications, and the rail cards and
/// chimes for the two limit transitions — a window reaching zero, and one rolling over.
private struct NotificationsSettingsPage: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        SettingsPageContainer {
            SettingsPageHeader(
                eyebrow: "ALERTS",
                title: "Notifications",
                subtitle: "What GaugeZ tells you when limits move."
            )

            SettingsGroup("Threshold alerts") {
                SettingsControlRow(
                    title: "System notifications",
                    subtitle: "A notification when a provider crosses the warning level, and again at the critical one, once per crossing. Mute a provider from its row in Settings → Providers."
                ) {
                    Toggle("System notifications", isOn: $store.thresholdNotificationsEnabled)
                        .labelsHidden().toggleStyle(SettingsPalette.toggle)
                }
                if store.thresholdNotificationsEnabled {
                    SettingsRowDivider()
                    ThresholdSliderRow(title: "Warn at", value: $store.warnThreshold, range: 5...50)
                    SettingsRowDivider()
                    ThresholdSliderRow(title: "Critical at", value: $store.criticalThreshold, range: 0...min(15, store.warnThreshold))
                }
                SettingsRowDivider()
                SettingsControlRow(title: "Alert sound", subtitle: "Chime when a threshold notification is sent") {
                    Toggle("Alert sound", isOn: $store.alertChimeEnabled)
                        .labelsHidden().toggleStyle(SettingsPalette.toggle)
                }
                if store.alertChimeEnabled {
                    SettingsRowDivider()
                    ChimePickerRow(title: "Alert sound", subtitle: "Plays with every threshold notification", selection: $store.alertChime) {
                        SessionChime.play(named: store.alertChime)
                    }
                }
            }

            SettingsGroup("When a limit is reached") {
                SettingsControlRow(
                    title: "Show on the rail",
                    subtitle: "Open the rail for six seconds when a window reaches 0% remaining"
                ) {
                    Toggle("Show a card on the rail", isOn: $store.limitCardEnabled)
                        .labelsHidden().toggleStyle(SettingsPalette.toggle)
                }
                SettingsRowDivider()
                SettingsControlRow(title: "Play a sound", subtitle: "Chime when a limit is reached") {
                    Toggle("Limit reached sound", isOn: $store.limitChimeEnabled)
                        .labelsHidden().toggleStyle(SettingsPalette.toggle)
                }
                if store.limitChimeEnabled {
                    SettingsRowDivider()
                    ChimePickerRow(title: "Limit reached sound", subtitle: "Plays when a limit is reached", selection: $store.limitChime) {
                        SessionChime.play(named: store.limitChime)
                    }
                }
            }

            SettingsGroup("When a limit resets") {
                SettingsControlRow(
                    title: "Show on the rail",
                    subtitle: "Open the rail for six seconds when a window rolls over and quota is back"
                ) {
                    Toggle("Show a card on the rail", isOn: $store.resetCardEnabled)
                        .labelsHidden().toggleStyle(SettingsPalette.toggle)
                }
                SettingsRowDivider()
                SettingsControlRow(title: "Play a sound", subtitle: "Chime when a limit resets") {
                    Toggle("Limit reset sound", isOn: $store.resetChimeEnabled)
                        .labelsHidden().toggleStyle(SettingsPalette.toggle)
                }
                if store.resetChimeEnabled {
                    SettingsRowDivider()
                    ChimePickerRow(title: "Limit reset sound", subtitle: "Plays when a limit resets", selection: $store.resetChime) {
                        SessionChime.play(named: store.resetChime)
                    }
                }
            }

            SettingsGroup("Preview") {
                SettingsControlRow(
                    title: "Try it",
                    subtitle: "Shows the rail card and plays the chime exactly as the real event would"
                ) {
                    HStack(spacing: 8) {
                        Button("Limit reached") { store.previewUsageEvent(.limitReached) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        Button("Limit reset") { store.previewUsageEvent(.limitReset) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }
            }
        }
    }
}

/// The one thing GaugeZ cannot borrow for a provider: a pasted API key, or a budget to meter against.
private struct ProviderSetupRow: View {
    let provider: ProviderID
    @ObservedObject var store: UsageStore
    @State private var draft = ""

    var body: some View {
        HStack(spacing: 8) {
            switch provider.kind {
            case .gemini:
                Text("Monthly token budget")
                    .font(.system(size: 11)).foregroundStyle(SettingsPalette.secondary)
                TextField(value: $store.geminiMonthlyTokenBudget, format: .number.grouping(.never), prompt: Text(verbatim: "1000000")) { Text("Monthly token budget") }
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder).controlSize(.small).frame(width: 130)
            default:
                let saved = store.apiKeyRevision >= 0 && store.hasStoredAPIKey(for: provider)
                SecureField(saved ? String(localized: "Key saved in Keychain", bundle: .language) : String(localized: "Paste API key", bundle: .language), text: $draft)
                    .textFieldStyle(.roundedBorder).controlSize(.small).frame(maxWidth: 280)
                    .onSubmit(save)
                Button("Save", action: save)
                    .buttonStyle(.bordered).controlSize(.small)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if saved {
                    Button("Remove") { store.setAPIKey("", for: provider) }
                        .buttonStyle(.bordered).controlSize(.small)
                }
                if provider.kind == .minimax {
                    Picker("Region", selection: $store.minimaxRegion) {
                        ForEach(MiniMaxRegion.allCases) { region in Text(region.label).tag(region) }
                    }
                    .labelsHidden().controlSize(.small).frame(width: 110)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 48)
    }

    private func save() {
        guard store.setAPIKey(draft, for: provider) else { return }
        draft = ""
    }
}

/// A percent-remaining level, in steps of five.
private struct ThresholdSliderRow: View {
    let title: LocalizedStringKey
    @Binding var value: Double
    let range: ClosedRange<Double>

    var body: some View {
        SettingsControlRow(title: title, subtitle: "Percent of the limit remaining") {
            HStack(spacing: 10) {
                Slider(value: $value, in: range, step: 5).frame(width: 140)
                Text(String.localizedStringWithFormat(String(localized: "%lld%% left", bundle: .language), Int64(value)))
                    .font(.system(size: 11.5, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(SettingsPalette.primary)
                    .frame(width: 62, alignment: .trailing)
            }
        }
        .padding(.leading, 16)
    }
}

/// A system-sound menu with a play button beside it, so a pick can be heard before it fires for real.
private struct ChimePickerRow: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    @Binding var selection: String
    var enabled: Bool = true
    let preview: () -> Void

    var body: some View {
        SettingsControlRow(title: title, subtitle: subtitle) {
            HStack(spacing: 8) {
                Picker(title, selection: $selection) {
                    ForEach(SessionChime.availableSounds, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .frame(width: 130)

                Button(action: preview) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 14)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(Text("Play \(selection)"))
                .accessibilityLabel(String.localizedStringWithFormat(String(localized: "Play %@", bundle: .language), selection))
            }
            .disabled(!enabled)
        }
        .padding(.leading, 16)
    }
}

private struct AppearanceSettingsPage: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        SettingsPageContainer {
            SettingsPageHeader(
                eyebrow: "PERSONALIZATION",
                title: "Appearance",
                subtitle: "Where the rail lives on your screen and how it looks."
            )

            SettingsGroup("Placement") {
                SettingsControlRow(title: "Display", subtitle: "Returns to this display when it reconnects") {
                    Picker("Display", selection: $store.selectedDisplayID) {
                        ForEach(store.availableDisplays) { display in Text(display.name).tag(display.id) }
                        if !store.availableDisplays.contains(where: { $0.id == store.selectedDisplayID }) {
                            Text("Saved display (disconnected)").tag(store.selectedDisplayID)
                        }
                    }
                    .labelsHidden().frame(width: 170)
                }
                SettingsRowDivider()
                SettingsControlRow(title: "Rail visibility", subtitle: "When the edge rail appears") {
                    Picker("Rail visibility", selection: $store.displayMode) {
                        ForEach(DisplayMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 152)
                }
                SettingsRowDivider()
                SettingsControlRow(title: "Hide over full-screen apps", subtitle: "Step aside while a full-screen app owns the display") {
                    Toggle("Hide over full-screen apps", isOn: $store.hideOverFullScreen)
                        .labelsHidden().toggleStyle(SettingsPalette.toggle)
                }
                SettingsRowDivider()
                SettingsControlRow(title: "Screen edge", subtitle: "Anchor GaugeZ to any screen edge, or drag the rail's handle to one") {
                    Picker("Screen edge", selection: $store.edgeSide) {
                        ForEach(EdgeSide.allCases) { edge in
                            Text(edge.label).tag(edge)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    // Sized to its four segments; a fixed width sized for two overflowed the row.
                    .fixedSize()
                }
                SettingsRowDivider()
                SettingsControlRow(
                    title: store.edgeSide.isHorizontal ? "Horizontal position" : "Vertical position",
                    subtitle: "Position along the screen edge"
                ) {
                    HStack(spacing: 8) {
                        Slider(value: $store.verticalPosition, in: 0...1)
                            .frame(width: 120)
                            .controlSize(.small)

                        Button("Center") {
                            withAnimation(.spring(duration: 0.25, bounce: 0.15)) {
                                store.verticalPosition = 0.5
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(abs(store.verticalPosition - 0.5) < 0.005)
                    }
                }
            }

            SettingsGroup("Usage cards") {
                SettingsControlRow(title: "Usage pace", subtitle: "Compare what is used with how much of the window has passed") {
                    Toggle("Usage pace", isOn: $store.usagePaceEnabled)
                        .labelsHidden().toggleStyle(SettingsPalette.toggle)
                }
                SettingsRowDivider()
                SettingsControlRow(title: "Claude daily pace", subtitle: "Lead Claude with a daily budget: a seventh of the weekly limit per day") {
                    Toggle("Claude daily pace", isOn: $store.claudeDailyPaceEnabled)
                        .labelsHidden().toggleStyle(SettingsPalette.toggle)
                }
                SettingsRowDivider()
                SettingsControlRow(title: "Reset times", subtitle: "How a window's reset is written") {
                    Picker("Reset times", selection: $store.resetTimeStyle) {
                        ForEach(ResetTimeStyle.allCases) { style in Text(style.label).tag(style) }
                    }
                    .labelsHidden().frame(width: 170)
                }
            }

            SettingsGroup("Menu bar") {
                SettingsControlRow(title: "Readings in the menu bar", subtitle: "What is left and when it resets, for the accounts you pick") {
                    Menu {
                        ForEach(store.visibleProviders) { provider in
                            Toggle(provider.displayName, isOn: Binding(
                                get: { store.menuBarProviderIDs.contains(provider.rawValue) },
                                set: { store.setMenuBarReading(provider, shown: $0) }
                            ))
                        }
                    } label: {
                        Text(menuBarSummary)
                    }
                    .fixedSize()
                    .disabled(!store.appPresence.wantsStatusItem)
                }
            }

            SettingsGroup("Look") {
                SettingsControlRow(title: "Notch size", subtitle: "Use the slider or drag the notch's inner edge") {
                    HStack(spacing: 8) {
                        Slider(value: $store.railScale, in: 0.70...1.40, step: 0.05)
                            .frame(width: 120)
                            .controlSize(.small)

                        Text("\(Int(round(store.railScale * 100)))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(SettingsPalette.secondary)
                            .frame(width: 38, alignment: .trailing)

                        Button("Reset", action: store.resetRailScale)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(store.railScale == 1.0)
                    }
                }
                SettingsRowDivider()
                SettingsControlRow(title: "Color ramp", subtitle: "Rings shift color smoothly from empty to full instead of stepping") {
                    Toggle("Color ramp", isOn: $store.colorRampEnabled)
                        .labelsHidden().toggleStyle(SettingsPalette.toggle)
                }
                SettingsRowDivider()
                SettingsControlRow(title: "Rings beside the notch", subtitle: "On a MacBook's top edge, show small rings either side of the camera while the rail rests") {
                    Toggle("Rings beside the notch", isOn: $store.notchRingsEnabled)
                        .labelsHidden().toggleStyle(SettingsPalette.toggle)
                }
                SettingsRowDivider()
                SettingsControlRow(title: "Surface", subtitle: "Choose the rail material") {
                    Picker("Surface", selection: $store.glassEnabled) {
                        Text("Glass").tag(true)
                        Text("Solid").tag(false)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 142)
                }

                if store.glassEnabled {
                    SettingsRowDivider()

                    VStack(alignment: .leading, spacing: 11) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Glass transparency")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(SettingsPalette.primary)
                                Text("Balance clarity and depth")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(SettingsPalette.tertiary)
                            }
                            Spacer()
                            Text("\(transparencyPercent)%")
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(SettingsPalette.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { 1.0 - store.glassOpacity },
                                set: { store.glassOpacity = 1.0 - $0 }
                            ),
                            in: 0...1
                        )
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                }

                SettingsRowDivider()

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Indicator color")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(SettingsPalette.primary)
                            Text("Applied as a tonal spectrum")
                                .font(.system(size: 10.5))
                                .foregroundStyle(SettingsPalette.tertiary)
                        }
                        Spacer()
                        IndicatorSpectrum(colors: store.indicatorVariants)
                    }
                    IndicatorColorPaletteView()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
        }
    }

    private var menuBarSummary: String {
        guard store.appPresence.wantsStatusItem else { return String(localized: "No menu bar item", bundle: .language) }
        let chosen = store.menuBarProviders
        switch chosen.count {
        case 0: return String(localized: "Icon only", bundle: .language)
        case 1: return chosen[0].displayName
        default: return String.localizedStringWithFormat(String(localized: "%lld accounts", bundle: .language), Int64(chosen.count))
        }
    }

    private var transparencyPercent: Int {
        Int(round((1.0 - store.glassOpacity) * 100))
    }
}

/// A titled card of settings rows.
private struct SettingsGroup<Content: View>: View {
    let title: LocalizedStringKey
    let content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title)
                .textCase(.uppercase)
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(SettingsPalette.tertiary)
                .padding(.leading, 4)
            VStack(spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity)
            .settingsCard()
        }
    }
}

private struct IndicatorSpectrum: View {
    let colors: [Color]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(colors.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(colors[index])
                    .frame(width: 8, height: 8)
            }
        }
        .padding(5)
        .background(Color.black.opacity(0.26), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        }
    }
}

private struct DiagnosticsSettingsPage: View {
    @ObservedObject var store: UsageStore
    @State private var confirmsErase = false
    @State private var eraseError: String?

    var body: some View {
        SettingsPageContainer {
            SettingsPageHeader(
                eyebrow: "SYSTEM STATUS",
                title: "Diagnostics",
                subtitle: "See where each value came from and when it was last observed."
            ) {
                Button(action: store.refresh) {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
            }

            Button("Erase all data and quit…", role: .destructive) { confirmsErase = true }
                .confirmationDialog("Erase GaugeZ data and quit?", isPresented: $confirmsErase) {
                    Button("Erase all data and quit", role: .destructive) {
                        Task { do { try await store.eraseAllDataAndQuit() } catch { eraseError = error.localizedDescription } }
                    }
                } message: {
                    Text("Removes GaugeZ settings, cached readings, and launch-at-login registration. Your provider accounts and credentials stay in their own apps.")
                }
            if let eraseError { Text(eraseError).foregroundStyle(.red).font(.caption) }

            VStack(spacing: 0) {
                ForEach(Array(store.connectedProviders.enumerated()), id: \.element) { index, provider in
                    if index > 0 { SettingsRowDivider() }
                    DiagnosticsRow(snapshot: store.snapshot(for: provider))
                }
            }
            .frame(maxWidth: .infinity)
            .settingsCard()

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "hand.raised.fill")
                    .foregroundStyle(Color.green.opacity(0.8))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Privacy first")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SettingsPalette.primary)
                    Text("GaugeZ stores only normalized usage observations—never tokens, credentials, or raw responses.")
                        .font(.system(size: 11))
                        .foregroundStyle(SettingsPalette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.green.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.green.opacity(0.10), lineWidth: 1)
            }
        }
    }
}

/// One provider in the diagnostics list: identity and health on the first line, where the
/// reading came from on the second, and any note from the provider on a third.
private struct DiagnosticsRow: View {
    @EnvironmentObject private var store: UsageStore
    let snapshot: UsageSnapshot

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ProviderLogo(provider: snapshot.provider, size: 16)
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(snapshot.provider.displayName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SettingsPalette.primary)
                    HealthBadge(health: snapshot.health)
                }

                Text(details.joined(separator: "  ·  "))
                    .font(.system(size: 10.5))
                    .foregroundStyle(SettingsPalette.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let error = store.actionErrors[snapshot.provider] {
                    Text(error)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let message = snapshot.health.message {
                    Text(message)
                        .font(.system(size: 10.5))
                        .foregroundStyle(SettingsPalette.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 12)

            HStack(spacing: 12) {
                Button("Retry") { store.retry(snapshot.provider) }
                    .disabled(!store.enabledProviders.contains(snapshot.provider) || store.refreshing.contains(snapshot.provider) || store.nextRetry(for: snapshot.provider) != nil)
                Button("Open app") { store.open(snapshot.provider) }
                Button("Forget reading") { store.forget(snapshot.provider) }
                    .help("Clears GaugeZ’s cached reading. The enabled provider can refresh again later.")
            }
            .font(.caption)
            .buttonStyle(.borderless)
            .padding(.top, 7)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var details: [String] {
        var parts = [snapshot.source]
        if let window = snapshot.headlineWindow { parts.append(window.label) }
        if let plan = snapshot.planName { parts.append(plan) }
        if let retry = store.nextRetry(for: snapshot.provider) {
            parts.append(String.localizedStringWithFormat(String(localized: "Retry at %@", bundle: .language), retry.formatted(date: .omitted, time: .standard)))
        } else {
            parts.append(String.localizedStringWithFormat(String(localized: "Observed %@", bundle: .language), snapshot.observedAt.formatted(date: .abbreviated, time: .shortened)))
        }
        return parts
    }
}

private struct SettingsPageContainer<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .padding(.horizontal, 28)
            .padding(.top, 28)
            .padding(.bottom, 30)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollIndicators(.hidden)
    }
}

private struct SettingsPageHeader<Trailing: View>: View {
    let eyebrow: LocalizedStringKey
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let trailing: Trailing

    init(
        eyebrow: LocalizedStringKey,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(eyebrow)
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.35)
                    .foregroundStyle(SettingsPalette.accent)
                Text(title)
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundStyle(SettingsPalette.primary)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsPalette.secondary)
            }
            Spacer(minLength: 12)
            trailing
        }
    }
}

private extension SettingsPageHeader where Trailing == EmptyView {
    init(eyebrow: LocalizedStringKey, title: LocalizedStringKey, subtitle: LocalizedStringKey) {
        self.init(eyebrow: eyebrow, title: title, subtitle: subtitle) { EmptyView() }
    }
}

private struct SettingsControlRow<Control: View>: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let control: Control

    init(title: LocalizedStringKey, subtitle: LocalizedStringKey, @ViewBuilder control: () -> Control) {
        self.title = title
        self.subtitle = subtitle
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SettingsPalette.primary)
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(SettingsPalette.tertiary)
            }
            Spacer(minLength: 8)
            control
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }
}

private struct SettingsRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(SettingsPalette.divider)
            .frame(height: 1)
            .padding(.leading, 16)
    }
}

private struct SummaryPill: View {
    let text: LocalizedStringKey
    let symbol: String
    let color: Color

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(color.opacity(0.09), in: Capsule())
            .overlay {
                Capsule().strokeBorder(color.opacity(0.13), lineWidth: 1)
            }
    }
}

private struct HealthBadge: View {
    let health: ProviderHealth

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 5, height: 5)
            Text(health.shortLabel)
        }
        .font(.system(size: 9.5, weight: .semibold))
        .foregroundStyle(color)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(color.opacity(0.085), in: Capsule())
    }

    private var color: Color {
        switch health {
        case .live: .green
        case .loading: SettingsPalette.accent
        case .stale: .orange
        case .signedOut, .permissionRequired, .unavailable: Color.red.opacity(0.9)
        }
    }
}

private extension View {
    func settingsCard() -> some View {
        // The shadow sits on the background shape, not on the whole card: shadowing the card
        // rasterizes all of its content offscreen (~40 MB per card at Retina scale).
        background {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(SettingsPalette.card)
                .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(SettingsPalette.cardStroke, lineWidth: 1)
        }
    }
}
