import KeyboardShortcuts
import SwiftUI

struct SettingsScreen: View {
    @Environment(AppContainer.self) private var container
    @Environment(PopoverState.self) private var popover
    @Environment(WidgetDataStore.self) private var dataStore
    @Environment(LayoutStore.self) private var layout
    @AppStorage(AppearanceSetting.key) private var appearance = AppearanceSetting.system
    @AppStorage(TimeFormatSetting.key) private var timeFormat = TimeFormatSetting.auto
    @AppStorage(DashboardTab.defaultKey) private var defaultTab = DashboardTab.priority
    @AppStorage(PaceMilestone.critical.settingKey) private var criticalAlert = false
    @AppStorage(PaceMilestone.warning.settingKey) private var warningAlert = false
    @AppStorage(PaceMilestone.closeToRunningOut.settingKey) private var closeToRunningOut = false
    @AppStorage(PaceMilestone.useItOrLoseIt.settingKey) private var useItOrLoseIt = false
    @AppStorage(LogLevelSetting.key) private var logLevel = LogLevelSetting.info
    @AppStorage(BackdropStyle.key) private var backdrop = BackdropStyle.liquid
    @AppStorage(LocalUsageReader.enabledKey) private var useLocalUsage = true
    @AppStorage(LocalUsageReader.localOnlyKey) private var localOnly = ""
    @AppStorage(RefreshSetting.key) private var refreshMinutes = RefreshSetting.defaultMinutes
    @State private var claudeFeed = ClaudeFeedInstaller()
    @State private var launchAtLogin = LaunchAtLoginSetting()
    @State private var commandLineTool = CommandLineToolInstaller()
    @State private var notificationsDenied = false
    @State private var scrollPosition = ScrollPosition(edge: .top)

    /// How far a grouped `Form` already sets its cards in from every edge.
    private static let formRowInset: CGFloat = 20

    var body: some View {
        Form {
            switch popover.settingsTab {
            case .general: generalTab
            case .display: displayTab
            case .alerts: alertsTab
            case .advanced: advancedTab
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.never)
        .contentMargins(.horizontal, PanelMetrics.margin - Self.formRowInset, for: .scrollContent)
        .contentMargins(.top, DashboardContentView.barGap - Self.formRowInset, for: .scrollContent)
        .contentMargins(.bottom, PanelMetrics.margin - Self.formRowInset, for: .scrollContent)
        .scrollPosition($scrollPosition)
        .onChange(of: popover.settingsTab) { scrollPosition.scrollTo(edge: .top) }
        .onChange(of: popover.screen, initial: true) { _, screen in
            if screen == .settings {
                scrollPosition.scrollTo(edge: .top)
                launchAtLogin.refreshStatus()
                claudeFeed.refreshStatus()
                commandLineTool.refreshStatus()
                if criticalAlert || warningAlert || closeToRunningOut || useItOrLoseIt { checkNotificationPermission() }
            }
        }
    }

    @ViewBuilder
    private var generalTab: some View {
        Section {
            Toggle("Launch at Login", isOn: Binding(
                get: { launchAtLogin.isEnabled },
                set: { launchAtLogin.update(to: $0) }
            ))
            picker("Default Tab", selection: $defaultTab, options: DashboardTab.allCases.map { ($0, $0.label) })
            LabeledContent("Global Shortcut") {
                KeyboardShortcuts.Recorder(for: .togglePopover)
                    .disabled(popover.screen != .settings)
            }
        } footer: {
            if let errorMessage = launchAtLogin.errorMessage {
                SettingsNote(errorMessage, isWarning: true)
            }
        }
        .onChange(of: defaultTab) { _, newValue in popover.dashboardTab = newValue }
        Section("Look") {
            picker("Background", selection: $backdrop, options: BackdropStyle.allCases.map { ($0, $0.label) })
        }
        Section("Refresh") {
            picker(
                "Refresh Every",
                selection: $refreshMinutes,
                options: RefreshSetting.minuteOptions.map { ($0, $0 == 60 ? "1 Hour" : $0 == 1 ? "1 Minute" : "\($0) Minutes") }
            )
            Toggle("Claude Code Live Feed", isOn: Binding(
                get: { claudeFeed.isInstalled },
                set: { claudeFeed.update(to: $0) }
            ))
            SettingsNote("Reads Claude limits from Claude Code with no request to Anthropic, so they can't get blocked. Adds a status line to Claude Code. Use it when one Claude login is added here and Claude Code uses it too. Without it, Claude asks Anthropic at most every 5 minutes.")
            if let error = claudeFeed.errorMessage { SettingsNote(error, isWarning: true) }
        }
        .onChange(of: refreshMinutes) { container.restartRefreshing() }
        Section("Local Tracking") {
            Toggle("Use Local Logs", isOn: $useLocalUsage)
            ForEach(LocalUsageReader.kinds, id: \.self) { kind in
                Toggle("\(kind.displayName) Local Only", isOn: localOnlyBinding(kind))
                    .disabled(!useLocalUsage)
            }
            SettingsNote("Local logs show usage for a provider you haven't signed in to, and step in when a signed-in read fails. Local Only reads just this Mac's logs for that provider, and keeps any signed-in account saved but unused. Costs marked est. are those logs at public API rates.")
        }
        .onChange(of: useLocalUsage) { container.localUsageSettingChanged() }
        .onChange(of: localOnly) { container.localUsageSettingChanged() }
        Section {
            ForEach(dataStore.accounts(in: layout.displayGroups)) { account in
                let lines = account.lines.filter(\.isVisible)
                if !lines.isEmpty {
                    DisclosureGroup {
                        ForEach(lines) { line in
                            Toggle(line.data.title, isOn: Binding(
                                get: { dataStore.menuBarMetricIDs.contains(line.id) },
                                set: { dataStore.setMetric(line.id, inMenuBar: $0) }
                            ))
                        }
                    } label: {
                        let shown = lines.filter { dataStore.menuBarMetricIDs.contains($0.id) }.count
                        LabeledContent(account.provider.fullName, value: shown == 0 ? "None" : "\(shown) Shown")
                    }
                }
            }
        } header: {
            Text("Menu Bar Items")
        } footer: {
            SettingsNote("With none chosen, the menu bar shows the limits closest to running out.")
        }
    }

    private func localOnlyBinding(_ kind: ProviderKind) -> Binding<Bool> {
        Binding(
            get: { LocalUsageReader.localOnlyKinds(in: .standard).contains(kind) },
            set: { isOn in
                var kinds = LocalUsageReader.localOnlyKinds(in: .standard)
                if isOn { kinds.insert(kind) } else { kinds.remove(kind) }
                if isOn { LocalUsageReader.setRemoved(false, kind, in: .standard) }
                localOnly = kinds.map(\.rawValue).sorted().joined(separator: ",")
            }
        )
    }

    @ViewBuilder
    private var displayTab: some View {
        @Bindable var dataStore = dataStore
        Section {
            PriorityIconsPreview()
            picker("Show In Menu Bar", selection: $dataStore.menuBarLimit, options: MenuBarLimit.allCases.map { ($0, $0.label) })
        } header: {
            Text("Priority")
        }
        Section {
            levelPicker("Warning", info: "When a limit turns into a priority", severity: .warning,
                        selection: $dataStore.priorityLimits.warning, options: PriorityLimits.warningOptions)
            levelPicker("Critical", info: "When a limit turns critically low", severity: .critical,
                        selection: $dataStore.priorityLimits.critical, options: PriorityLimits.criticalOptions)
            Toggle(isOn: $dataStore.showsBurningFast) {
                limitLabel("Burning Fast", info: "Will run out before it resets") {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.severityColor(.warning))
                }
            }
            Toggle(isOn: $dataStore.showsUseItOrLoseIt) {
                limitLabel("Use It or Lose It", info: PaceMilestone.useItOrLoseIt.settingSubtitle) {
                    Image(systemName: "hourglass.tophalf.filled")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.severityColor(.normal))
                }
            }
        }
        Section("Appearance") {
            picker("Theme", selection: $appearance, options: AppearanceSetting.allCases.map { ($0, $0.label) })
                .onChange(of: appearance) { AppearanceSetting.applyCurrent() }
            picker("Time Format", selection: $timeFormat, options: TimeFormatSetting.allCases.map { ($0, $0.label) })
        }
        Section("Usage") {
            picker("Show Usage As", selection: $dataStore.meterStyle, options: WidgetDisplayMode.allCases.map { ($0, $0.label) })
            picker("Reset Times", selection: $dataStore.resetDisplayMode, options: ResetDisplayMode.allCases.map { ($0, $0.label) })
            Toggle(isOn: $dataStore.showsPaceMarks) {
                titled("Pace Marks", info: "Where usage would be at an even pace")
            }
        }
    }

    private var alertsTab: some View {
        Section {
            notificationToggle(.critical, isOn: $criticalAlert)
            notificationToggle(.warning, isOn: $warningAlert)
            notificationToggle(.closeToRunningOut, isOn: $closeToRunningOut)
            notificationToggle(.useItOrLoseIt, isOn: $useItOrLoseIt)
        } header: {
            Text("Notifications")
        } footer: {
            if notificationsDenied {
                Text("Notifications are off for Brim in [System Settings](x-apple.systempreferences:com.apple.Notifications-Settings.extension).")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.notice)
            }
        }
    }

    @ViewBuilder
    private var advancedTab: some View {
        @Bindable var hideFromScreenShare = container.hideFromScreenShare
        Section {
            Toggle("Hide From Screen Share", isOn: $hideFromScreenShare.isEnabled)
        } header: {
            Text("Privacy")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                SettingsNote("While your screen is shared or recorded, the menu bar shows the app icon instead of your usage.")
            }
        }
        Section {
            LabeledContent("Terminal Helper") {
                switch commandLineTool.status {
                case .installed:
                    Button("Uninstall") { commandLineTool.uninstall() }
                case .notInstalled, .linkedToAnotherCopy:
                    Button("Install…") { commandLineTool.install() }
                case .conflict:
                    Text("Unavailable")
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Command Line")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                SettingsNote("Adds a global `brim` command that prints the usage the app last fetched.")
                if commandLineTool.status == .conflict {
                    SettingsNote("\(commandLineTool.destinationPath) already exists and wasn't installed by Brim.", isWarning: true)
                } else if let errorMessage = commandLineTool.errorMessage {
                    SettingsNote(errorMessage, isWarning: true)
                } else if case .linkedToAnotherCopy = commandLineTool.status {
                    SettingsNote("\(commandLineTool.destinationPath) points at another copy of Brim. Install points it at this one.")
                }
            }
        }
        Section {
            picker("Log Level", selection: $logLevel, options: LogLevelSetting.allCases.map { ($0, $0.label) })
        } header: {
            Text("Debug")
        } footer: {
            SettingsNote("How much detail Brim writes to the macOS log. Choose Debug while you reproduce a problem.")
        }
    }

    private func picker<Value: Hashable>(_ label: String, selection: Binding<Value>, options: [(Value, String)]) -> some View {
        Picker(label, selection: selection) {
            ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
        }
    }

    private func levelPicker(
        _ title: String, info: String, severity: WidgetData.MeterSeverity, selection: Binding<Int>, options: [Int]
    ) -> some View {
        Picker(selection: selection) {
            ForEach(options, id: \.self) { Text("\($0)% left").tag($0) }
        } label: {
            limitLabel(title, info: info) {
                Circle().fill(Theme.severityColor(severity)).frame(width: 8, height: 8)
            }
        }
    }

    /// A Priority limit row's label: its mark, then its title with what it does behind an info icon.
    private func limitLabel(_ title: String, info: String, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: 8) {
            mark().frame(width: 8)
            titled(title, info: info)
        }
    }

    /// A row's title followed by an info icon that shows what the row does on hover.
    private func titled(_ title: String, info: String) -> some View {
        HStack(spacing: 4) {
            Text(title)
            Image(systemName: "info.circle")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .hoverTooltip(info)
        }
    }

    private func notificationToggle(_ milestone: PaceMilestone, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            titled(milestone.notificationTitle, info: milestone.settingSubtitle)
        }
        .onChange(of: isOn.wrappedValue) { _, enabled in
            if enabled { checkNotificationPermission() }
        }
    }

    private func checkNotificationPermission() {
        Task { notificationsDenied = await !AppNotifications.shared.requestAuthorization() }
    }
}

/// Sample icons at the number the setting picks, so every choice looks different whatever is running
/// out right now. Shrunk to sit in a row however many it holds.
struct PriorityIconsPreview: View {
    @Environment(WidgetDataStore.self) private var dataStore

    private static let height: CGFloat = 30
    private static let largestScale: CGFloat = 0.85
    private static let samples: [(kind: ProviderKind, badge: String?, label: String, value: String)] = [
        (.claude, "P", "Weekly", "38%"), (.claude, "A1", "Session", "26%"), (.codex, nil, "Weekly", "31%"),
        (.cursor, nil, "Extra", "$310"), (.antigravity, nil, "Gemini", "12%"), (.grok, nil, "Weekly", "9%"),
        (.copilot, nil, "Credits", "7%"),
    ]

    static func sample(limit: MenuBarLimit) -> MenuBarContent {
        guard limit != .iconOnly else { return MenuBarContent(items: []) }
        let shown = samples.prefix(limit.count).enumerated().map { index, sample in
            MenuBarContent.Item(
                id: "sample.\(index)",
                provider: Provider(id: "sample.\(index)", kind: sample.kind, badge: sample.badge),
                label: sample.label,
                shortLabel: sample.label,
                value: sample.value
            )
        }
        return MenuBarContent(items: shown, overflow: samples.count - shown.count)
    }

    static func fittedSize(of strip: NSSize, in width: CGFloat) -> NSSize {
        let scale = min(largestScale, width / strip.width)
        return NSSize(width: strip.width * scale, height: strip.height * scale)
    }

    var body: some View {
        let content = Self.sample(limit: dataStore.menuBarLimit)
        let strip = MenuBarStripRenderer.image(for: content) ?? MenuBarStripRenderer.appIcon
        GeometryReader { proxy in
            let size = Self.fittedSize(of: strip.size, in: proxy.size.width)
            Image(nsImage: strip)
                .renderingMode(.template)
                .resizable()
                .frame(width: size.width, height: size.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: Self.height)
        .accessibilityLabel("Menu Bar Preview")
    }
}

private struct SettingsNote: View {
    let text: LocalizedStringKey
    var isWarning = false

    init(_ text: String, isWarning: Bool = false) {
        self.text = LocalizedStringKey(text)
        self.isWarning = isWarning
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(isWarning ? AnyShapeStyle(Theme.notice) : AnyShapeStyle(.secondary))
            .fixedSize(horizontal: false, vertical: true)
    }
}
