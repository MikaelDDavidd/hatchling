import SwiftUI
import UniformTypeIdentifiers
import CodeIslandCore

// MARK: - Navigation Model

enum SettingsPage: String, Identifiable, Hashable {
    case general
    case behavior
    case appearance
    case mascots
    case buddy
    case profile
    case sound
    case shortcuts
    case remote
    case phone
    case hooks
    case about

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .general: return "gearshape.fill"
        case .behavior: return "slider.horizontal.3"
        case .appearance: return "paintbrush.fill"
        case .mascots: return "person.2.fill"
        case .buddy: return "pawprint.fill"
        case .profile: return "person.crop.circle.fill"
        case .sound: return "speaker.wave.2.fill"
        case .shortcuts: return "command.circle.fill"
        case .remote: return "network"
        case .phone: return "iphone"
        case .hooks: return "link.circle.fill"
        case .about: return "info.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .general: return .gray
        case .behavior: return .orange
        case .appearance: return .blue
        case .mascots: return .pink
        case .buddy: return .yellow
        case .profile: return .brown
        case .sound: return .green
        case .shortcuts: return .indigo
        case .remote: return .mint
        case .phone: return .teal
        case .hooks: return .purple
        case .about: return .cyan
        }
    }
}

private struct SidebarGroup: Hashable {
    let title: String?
    let pages: [SettingsPage]
}

private let sidebarGroups: [SidebarGroup] = [
    SidebarGroup(title: nil, pages: [.general, .behavior, .appearance, .mascots, .buddy, .profile, .sound, .shortcuts]),
    SidebarGroup(title: "Hatchling", pages: [.remote, .phone, .hooks, .about]),
]

// MARK: - Main View

struct SettingsView: View {
    @ObservedObject private var l10n = L10n.shared
    @State private var selectedPage: SettingsPage = Self.initialPage

    /// A debug build can open on a page with `--settings-page <name>`.
    private static var initialPage: SettingsPage {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--settings-page"), i + 1 < args.count, let page = SettingsPage(rawValue: args[i + 1]) {
            return page
        }
        #endif
        return .general
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selectedPage) {
                ForEach(sidebarGroups, id: \.title) { group in
                    Section {
                        ForEach(group.pages) { page in
                            SidebarRow(page: page)
                                .tag(page)
                        }
                    } header: {
                        if let title = group.title {
                            Text(title)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(200)
        } detail: {
            Group {
                switch selectedPage {
                case .general: GeneralPage()
                case .behavior: BehaviorPage()
                case .appearance: AppearancePage()
                case .mascots: MascotsPage()
                case .buddy: BuddyPage()
                case .profile: ProfilePage()
                case .sound: SoundPage()
                case .shortcuts: ShortcutsPage()
                case .remote: RemoteHostsPage()
                case .phone: MobileSettingsPage()
                case .hooks: HooksPage()
                case .about: AboutPage()
                }
            }
        }
        .toolbar(removing: .sidebarToggle)
    }
}

// MARK: - Remote Page

private struct RemoteHostsPage: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var remoteManager = RemoteManager.shared

    @State private var name = ""
    @State private var host = ""
    @State private var user = ""
    @State private var port = ""
    @State private var identityFile = ""
    @State private var autoConnect = false

    /// Empty means "use the default", which is fine; anything else has to be a real port.
    /// A typo used to turn into nil and connect to 22 without a word.
    private var portError: String? {
        let trimmed = port.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let value = Int(trimmed), (1...65535).contains(value) else { return l10n["remote_port_invalid"] }
        return nil
    }

    var body: some View {
        Form {
            Section(l10n["remote_hosts"]) {
                if remoteManager.hosts.isEmpty {
                    Text(l10n["remote_hosts_empty"])
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(remoteManager.hosts) { remoteHost in
                        RemoteHostRow(host: remoteHost)
                    }
                }
            }

            Section(l10n["add_remote_host"]) {
                TextField(l10n["remote_name"], text: $name)
                TextField(l10n["remote_host"], text: $host)
                TextField(l10n["remote_user"], text: $user)
                TextField(l10n["remote_port"], text: $port)
                if let portError {
                    Text(portError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                TextField(l10n["remote_identity"], text: $identityFile)
                Toggle(l10n["remote_auto_connect"], isOn: $autoConnect)

                Button(l10n["remote_add_button"]) {
                    let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmedName.isEmpty, !trimmedHost.isEmpty else { return }

                    remoteManager.addHost(RemoteHost(
                        name: trimmedName,
                        host: trimmedHost,
                        user: user.trimmingCharacters(in: .whitespacesAndNewlines),
                        port: Int(port.trimmingCharacters(in: .whitespacesAndNewlines)),
                        identityFile: identityFile.trimmingCharacters(in: .whitespacesAndNewlines),
                        autoConnect: autoConnect
                    ))

                    name = ""
                    host = ""
                    user = ""
                    port = ""
                    identityFile = ""
                    autoConnect = false
                }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || portError != nil)
            }

            Section {
                Text(l10n["remote_hint"])
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct RemoteHostRow: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var remoteManager = RemoteManager.shared
    let host: RemoteHost
    @State private var confirmingRemove = false

    private var status: SSHForwarder.Status {
        remoteManager.connectionStatus[host.id] ?? .disconnected
    }

    private var statusText: String {
        switch status {
        case .connected:
            return l10n["remote_connected"]
        case .connecting:
            return l10n["remote_connecting"]
        case .disconnected:
            return l10n["remote_disconnected"]
        case .failed(let message):
            return message
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(host.name)
                    Text(host.displayAddress)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if remoteManager.installRunning[host.id] == true {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            Text(statusText)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            if let message = remoteManager.lastMessage[host.id], !message.isEmpty {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(2)
            }

            HStack(spacing: 8) {
                switch status {
                case .connected, .connecting:
                    Button(l10n["remote_disconnect"]) {
                        remoteManager.disconnect(id: host.id)
                    }
                default:
                    Button(l10n["remote_connect"]) {
                        remoteManager.connect(id: host.id)
                    }
                }

                Button(l10n["reinstall"]) {
                    remoteManager.reconnect(id: host.id)
                }

                Button(role: .destructive) {
                    confirmingRemove = true
                } label: {
                    Text(l10n["remote_remove"])
                }
                // Removing drops the host's address and settings along with the connection.
                .confirmationDialog(String(format: l10n["confirm_remove_host_title"], host.name), isPresented: $confirmingRemove) {
                    Button(l10n["confirm_remove_host_action"], role: .destructive) { remoteManager.removeHost(id: host.id) }
                    Button(l10n["confirm_cancel"], role: .cancel) {}
                } message: {
                    Text(l10n["confirm_remove_host_message"])
                }
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical, 4)
    }
}

private struct PageHeader: View {
    let title: String
    var body: some View {
        EmptyView()
    }
}

private struct SidebarRow: View {
    @ObservedObject private var l10n = L10n.shared
    let page: SettingsPage

    var body: some View {
        Label {
            Text(l10n[page.rawValue])
                .font(.system(size: 13))
                .padding(.leading, 2)
        } icon: {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(page.color.gradient)
                    .frame(width: 24, height: 24)
                Image(systemName: page.icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
            }
        }
    }
}

// MARK: - General Page

private struct GeneralPage: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(SettingsKey.displayChoice) private var displayChoice = SettingsDefaults.displayChoice
    @AppStorage(SettingsKey.allowHorizontalDrag) private var allowHorizontalDrag = SettingsDefaults.allowHorizontalDrag
    @State private var launchAtLogin: Bool

    init() {
        _launchAtLogin = State(initialValue: SettingsManager.shared.launchAtLogin)
    }

    var body: some View {
        Form {
            Section {
                Picker(l10n["language"], selection: $l10n.language) {
                    Text(l10n["system_language"]).tag("system")
                    Text("English").tag("en")
                    Text("Português").tag("pt")
                    Text("中文").tag("zh")
                    Text("Türkçe").tag("tr")
                }
                Toggle(l10n["launch_at_login"], isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, v in
                        SettingsManager.shared.launchAtLogin = v
                    }
                Toggle(l10n["allow_horizontal_drag"], isOn: $allowHorizontalDrag)
                    .onChange(of: allowHorizontalDrag) { _, enabled in
                        if !enabled {
                            SettingsManager.shared.panelHorizontalOffset = 0
                        }
                    }
                Text(l10n["allow_horizontal_drag_desc"])
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker(l10n["display"], selection: $displayChoice) {
                    Text(l10n["auto"]).tag("auto")
                    ForEach(Array(NSScreen.screens.enumerated()), id: \.offset) { index, screen in
                        let name = screen.localizedName
                        let isBuiltin = name.contains("Built-in") || name.contains("内置")
                        let label = isBuiltin ? l10n["builtin_display"] : name
                        Text(label).tag("screen_\(index)")
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Behavior Page

private struct BehaviorPage: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(SettingsKey.hideInFullscreen) private var hideInFullscreen = SettingsDefaults.hideInFullscreen
    @AppStorage(SettingsKey.hideWhenNoSession) private var hideWhenNoSession = SettingsDefaults.hideWhenNoSession
    @AppStorage(SettingsKey.smartSuppress) private var smartSuppress = SettingsDefaults.smartSuppress
    @AppStorage(SettingsKey.collapseOnMouseLeave) private var collapseOnMouseLeave = SettingsDefaults.collapseOnMouseLeave
    @AppStorage(SettingsKey.hapticOnHover) private var hapticOnHover = SettingsDefaults.hapticOnHover
    @AppStorage(SettingsKey.hapticIntensity) private var hapticIntensity = SettingsDefaults.hapticIntensity
    @AppStorage(SettingsKey.sessionTimeout) private var sessionTimeout = SettingsDefaults.sessionTimeout
    @AppStorage(SettingsKey.rotationInterval) private var rotationInterval = SettingsDefaults.rotationInterval
    @AppStorage(SettingsKey.maxToolHistory) private var maxToolHistory = SettingsDefaults.maxToolHistory
    @AppStorage(SettingsKey.autoAcceptPermissions) private var autoAcceptPermissions = SettingsDefaults.autoAcceptPermissions
    @AppStorage(SettingsKey.aiMomentSummary) private var aiMomentSummary = SettingsDefaults.aiMomentSummary
    @State private var apiKeyDraft = ""
    @State private var nvidiaKeyDraft = ""
    @AppStorage(SettingsKey.cardClickAction) private var cardClickAction = SettingsDefaults.cardClickAction
    @AppStorage(SettingsKey.aiProvider) private var aiProvider = AIProvider.auto.rawValue
    @State private var hasApiKey = KeychainSecret.anthropic.hasKey
    @State private var hasNvidiaKey = KeychainSecret.nvidia.hasKey
    @State private var confirmingYolo = false

    /// Turning YOLO on lets every tool call through unseen, so it asks first; turning it
    /// off is always safe and happens at once.
    private var yoloBinding: Binding<Bool> {
        Binding(
            get: { autoAcceptPermissions },
            set: { on in
                if on { confirmingYolo = true } else { autoAcceptPermissions = false }
            }
        )
    }

    /// A key field with Save and, once saved, Remove. The key goes straight to the Keychain.
    private func keyRow(title: String, placeholder: String, draft: Binding<String>, saved: Binding<Bool>,
                        secret: KeychainSecret) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .frame(width: 72, alignment: .leading)
            SecureField(saved.wrappedValue ? l10n["ai_key_saved"] : placeholder, text: draft)
                .textFieldStyle(.roundedBorder)
            Button(l10n["ai_key_save"]) {
                saved.wrappedValue = secret.save(draft.wrappedValue)
                draft.wrappedValue = ""
            }
            .disabled(draft.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty)
            if saved.wrappedValue {
                Button(l10n["ai_key_remove"], role: .destructive) {
                    secret.delete()
                    saved.wrappedValue = false
                }
            }
        }
    }

    var body: some View {
        Form {
            Section {
                Picker(l10n["card_click"], selection: $cardClickAction) {
                    Text(l10n["card_open_app"]).tag("app")
                    Text(l10n["card_open_chat"]).tag("chat")
                }
                Text(l10n["card_click_hint"])
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(l10n["ai_summary"], isOn: $aiMomentSummary)
                Picker(l10n["ai_provider"], selection: $aiProvider) {
                    Text(l10n["ai_provider_auto"]).tag(AIProvider.auto.rawValue)
                    Text("Anthropic (Claude Haiku)").tag(AIProvider.anthropic.rawValue)
                    Text("NVIDIA").tag(AIProvider.nvidia.rawValue)
                }
                // Keys are for people who want AI-written lines; the defaults work without
                // them, so they wait behind Advanced instead of greeting everyone.
                DisclosureGroup(l10n["advanced"]) {
                    VStack(alignment: .leading, spacing: 4) {
                        keyRow(title: "Anthropic", placeholder: "sk-ant-…", draft: $apiKeyDraft, saved: $hasApiKey, secret: .anthropic)
                        FieldHelp(l10n["adv_help_anthropic_key"])
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        keyRow(title: "NVIDIA", placeholder: "nvapi-…", draft: $nvidiaKeyDraft, saved: $hasNvidiaKey, secret: .nvidia)
                        FieldHelp(l10n["adv_help_nvidia_key"])
                    }
                }
                Text(l10n["ai_summary_hint"])
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text(l10n["ai_summary_section"])
            }

            Section {
                Toggle(isOn: yoloBinding) {
                    HStack(spacing: 10) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(autoAcceptPermissions
                                             ? Color(red: 1.0, green: 0.55, blue: 0.20)
                                             : .secondary)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(l10n["yolo_title"])
                                    .font(.system(size: 13, weight: .semibold))
                                if autoAcceptPermissions {
                                    Text(l10n["yolo_active"])
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(
                                            Capsule().fill(Color(red: 1.0, green: 0.45, blue: 0.20))
                                        )
                                }
                            }
                            Text(l10n["yolo_desc"])
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .confirmationDialog(l10n["confirm_yolo_title"], isPresented: $confirmingYolo) {
                    Button(l10n["confirm_yolo_action"], role: .destructive) { autoAcceptPermissions = true }
                    Button(l10n["confirm_cancel"], role: .cancel) {}
                } message: {
                    Text(l10n["confirm_yolo_message"])
                }
            } header: {
                Text(l10n["permissions_section"])
            }

            Section(l10n["display_section"]) {
                BehaviorToggleRow(
                    title: l10n["hide_in_fullscreen"],
                    desc: l10n["hide_in_fullscreen_desc"],
                    isOn: $hideInFullscreen,
                    animation: .hideFullscreen
                )
                BehaviorToggleRow(
                    title: l10n["hide_when_no_session"],
                    desc: l10n["hide_when_no_session_desc"],
                    isOn: $hideWhenNoSession,
                    animation: .hideNoSession
                )
                BehaviorToggleRow(
                    title: l10n["smart_suppress"],
                    desc: l10n["smart_suppress_desc"],
                    isOn: $smartSuppress,
                    animation: .smartSuppress
                )
                BehaviorToggleRow(
                    title: l10n["collapse_on_mouse_leave"],
                    desc: l10n["collapse_on_mouse_leave_desc"],
                    isOn: $collapseOnMouseLeave,
                    animation: .collapseMouseLeave
                )
                BehaviorToggleRow(
                    title: l10n["haptic_on_hover"],
                    desc: l10n["haptic_on_hover_desc"],
                    isOn: $hapticOnHover,
                    animation: .hapticHover
                )
                if hapticOnHover {
                    Picker(selection: $hapticIntensity) {
                        Text(l10n["haptic_light"]).tag(1)
                        Text(l10n["haptic_medium"]).tag(2)
                        Text(l10n["haptic_strong"]).tag(3)
                    } label: {
                        EmptyView()
                    }
                    .pickerStyle(.segmented)
                    .padding(.leading, 84)
                }
            }

            Section(l10n["sessions"]) {
                Picker(selection: $sessionTimeout) {
                    Text(l10n["no_cleanup"]).tag(0)
                    Text(l10n["10_minutes"]).tag(10)
                    Text(l10n["30_minutes"]).tag(30)
                    Text(l10n["1_hour"]).tag(60)
                    Text(l10n["2_hours"]).tag(120)
                } label: {
                    Text(l10n["session_cleanup"])
                    Text(l10n["session_cleanup_desc"])
                }
                Picker(selection: $rotationInterval) {
                    Text(l10n["3_seconds"]).tag(3)
                    Text(l10n["5_seconds"]).tag(5)
                    Text(l10n["8_seconds"]).tag(8)
                    Text(l10n["10_seconds"]).tag(10)
                } label: {
                    Text(l10n["rotation_interval"])
                    Text(l10n["rotation_interval_desc"])
                }
                Picker(selection: $maxToolHistory) {
                    Text("10").tag(10)
                    Text("20").tag(20)
                    Text("50").tag(50)
                    Text("100").tag(100)
                } label: {
                    Text(l10n["tool_history_limit"])
                    Text(l10n["tool_history_limit_desc"])
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Hooks Page

private struct HooksPage: View {
    @ObservedObject private var l10n = L10n.shared
    @State private var cliStatuses: [String: Bool] = [:]
    @State private var statusMessage = ""
    @State private var statusIsError = false
    @State private var refreshKey = 0
    @State private var customName = ""
    @State private var customSource = ""
    @State private var customConfigPath = ""
    @State private var customConfigKey = "hooks"
    @State private var customFormat: HookFormat = .claude
    @State private var confirmingUninstall = false

    /// Takes Hatchling out of every CLI's config. The agents keep running, but the notch goes
    /// blind to them until the hooks are installed again, so it is asked first.
    private func uninstallAllHooks() {
        // Disable all CLIs before uninstalling
        for cli in ConfigInstaller.allCLIs {
            UserDefaults.standard.set(false, forKey: "cli_enabled_\(cli.source)")
        }
        UserDefaults.standard.set(false, forKey: "cli_enabled_opencode")
        ConfigInstaller.uninstall()
        refreshCLIStatuses()
        refreshKey += 1
        statusMessage = l10n["hooks_uninstalled"]
        statusIsError = false
    }

    private func refreshCLIStatuses() {
        for cli in ConfigInstaller.allCLIs {
            cliStatuses[cli.source] = ConfigInstaller.isInstalled(source: cli.source)
        }
        cliStatuses["opencode"] = ConfigInstaller.isInstalled(source: "opencode")
    }

    private func statusText(installed: Bool, exists: Bool) -> String {
        installed ? l10n["activated"] : (exists ? l10n["not_installed"] : l10n["not_detected"])
    }

    var body: some View {
        Form {
            Section(l10n["cli_status"]) {
                ForEach(ConfigInstaller.allCLIs, id: \.source) { cli in
                    let installed = cliStatuses[cli.source] ?? false
                    let exists = ConfigInstaller.cliExists(source: cli.source)
                    CLIStatusRow(
                        name: cli.name,
                        source: cli.source,
                        configPath: cli.displayConfigPath,
                        fullPath: cli.fullPath,
                        installed: installed,
                        exists: exists
                    ) { _ in refreshCLIStatuses() }
                    .id("\(cli.source)-\(refreshKey)")
                }
                // OpenCode (plugin-based, not hooks)
                let ocInstalled = cliStatuses["opencode"] ?? false
                let ocExists = ConfigInstaller.cliExists(source: "opencode")
                CLIStatusRow(
                    name: "OpenCode",
                    source: "opencode",
                    configPath: "~/.config/opencode/config.json",
                    fullPath: NSHomeDirectory() + "/.config/opencode/config.json",
                    installed: ocInstalled,
                    exists: ocExists
                ) { _ in refreshCLIStatuses() }
                .id("opencode-\(refreshKey)")
            }

            Section(l10n["custom_cli_section"]) {
                let customItems = ConfigInstaller.customCLIConfigs()
                if customItems.isEmpty {
                    Text(l10n["custom_cli_empty"])
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(customItems) { item in
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                Text("\(item.source) · \(item.configPath)")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(role: .destructive) {
                                _ = ConfigInstaller.setEnabled(source: item.source, enabled: false)
                                _ = ConfigInstaller.removeCustomCLI(source: item.source)
                                refreshCLIStatuses()
                                refreshKey += 1
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }

                // Adding a CLI by hand needs to know how its config file is laid out; most
                // people never do it, so the form waits behind Advanced, each field explained.
                DisclosureGroup(l10n["advanced"]) {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField(l10n["custom_cli_name"], text: $customName)
                        FieldHelp(l10n["adv_help_cli_name"])
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        TextField(l10n["custom_cli_source"], text: $customSource)
                        FieldHelp(l10n["adv_help_cli_source"])
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        TextField(l10n["custom_cli_config_path"], text: $customConfigPath)
                        FieldHelp(l10n["adv_help_cli_path"])
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        TextField(l10n["custom_cli_config_key"], text: $customConfigKey)
                        FieldHelp(l10n["adv_help_cli_key"])
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Picker(l10n["custom_cli_template"], selection: $customFormat) {
                            Text("Claude").tag(HookFormat.claude)
                            Text("Codex/Gemini").tag(HookFormat.nested)
                            Text("Cursor").tag(HookFormat.flat)
                            Text("Copilot").tag(HookFormat.copilot)
                        }
                        FieldHelp(l10n["adv_help_cli_template"])
                    }

                    Button(l10n["custom_cli_add"]) {
                        let result = ConfigInstaller.addCustomCLI(
                            name: customName,
                            source: customSource,
                            configPath: customConfigPath,
                            format: customFormat,
                            configKey: customConfigKey
                        )
                        statusMessage = result.message
                        statusIsError = !result.ok
                        guard result.ok else { return }

                        let normalizedSource = customSource
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                            .lowercased()
                        _ = ConfigInstaller.setEnabled(source: normalizedSource, enabled: true)
                        customName = ""
                        customSource = ""
                        customConfigPath = ""
                        customConfigKey = "hooks"
                        customFormat = .claude
                        refreshCLIStatuses()
                        refreshKey += 1
                    }
                }
            }

            Section(l10n["management"]) {
                HStack(spacing: 8) {
                    Button {
                        // Enable all detected CLIs before reinstalling
                        for cli in ConfigInstaller.allCLIs where ConfigInstaller.cliExists(source: cli.source) {
                            UserDefaults.standard.set(true, forKey: "cli_enabled_\(cli.source)")
                        }
                        if ConfigInstaller.cliExists(source: "opencode") {
                            UserDefaults.standard.set(true, forKey: "cli_enabled_opencode")
                        }
                        if ConfigInstaller.install() {
                            refreshCLIStatuses()
                            refreshKey += 1
                            statusMessage = l10n["hooks_installed"]
                            statusIsError = false
                        } else {
                            statusMessage = l10n["install_failed"]
                            statusIsError = true
                        }
                    } label: {
                        Text(l10n["reinstall"])
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button(role: .destructive) {
                        confirmingUninstall = true
                    } label: {
                        Text(l10n["uninstall"])
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                    .confirmationDialog(l10n["confirm_uninstall_title"], isPresented: $confirmingUninstall) {
                        Button(l10n["confirm_uninstall_action"], role: .destructive) { uninstallAllHooks() }
                        Button(l10n["confirm_cancel"], role: .cancel) {}
                    } message: {
                        Text(l10n["confirm_uninstall_message"])
                    }
                }

                if !statusMessage.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: statusIsError ? "xmark.circle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(statusIsError ? .red : .green)
                        Text(statusMessage)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { refreshCLIStatuses() }
    }
}

private struct CLIStatusRow: View {
    @ObservedObject private var l10n = L10n.shared
    let name: String
    let source: String
    let configPath: String
    let fullPath: String
    let installed: Bool
    let exists: Bool
    var onToggle: ((Bool) -> Void)?

    @State private var enabled: Bool

    init(name: String, source: String, configPath: String, fullPath: String,
         installed: Bool, exists: Bool, onToggle: ((Bool) -> Void)? = nil) {
        self.name = name
        self.source = source
        self.configPath = configPath
        self.fullPath = fullPath
        self.installed = installed
        self.exists = exists
        self.onToggle = onToggle
        _enabled = State(initialValue: ConfigInstaller.isEnabled(source: source))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if let icon = cliIcon(source: source, size: 20) {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 20, height: 20)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(name)
                    if !exists {
                        Text(l10n["not_detected"])
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    } else if installed {
                        HStack(spacing: 2) {
                            Text(configPath)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.tertiary)
                            Button {
                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: fullPath)])
                            } label: {
                                Image(systemName: "arrow.right.circle")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.blue)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Spacer()
                if exists {
                    Toggle("", isOn: $enabled)
                        .labelsHidden()
                        .onChange(of: enabled) { _, newValue in
                            ConfigInstaller.setEnabled(source: source, enabled: newValue)
                            onToggle?(newValue)
                        }
                }
            }
        }
    }
}

// MARK: - Appearance Page

private struct AppearancePage: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(SettingsKey.maxVisibleSessions) private var maxVisibleSessions = SettingsDefaults.maxVisibleSessions
    @AppStorage(SettingsKey.contentFontSize) private var contentFontSize = SettingsDefaults.contentFontSize
    @AppStorage(SettingsKey.aiMessageLines) private var aiMessageLines = SettingsDefaults.aiMessageLines
    @AppStorage(SettingsKey.showAgentDetails) private var showAgentDetails = SettingsDefaults.showAgentDetails
    @AppStorage(SettingsKey.showToolStatus) private var showToolStatus = SettingsDefaults.showToolStatus
    @AppStorage(SettingsKey.questionFeatureEnabled) private var questionFeatureEnabled = SettingsDefaults.questionFeatureEnabled
    @AppStorage(SettingsKey.collapsedWidthScale) private var collapsedWidthScale = SettingsDefaults.collapsedWidthScale
    @AppStorage(SettingsKey.notchHeightMode) private var notchHeightModeRaw = SettingsDefaults.notchHeightMode
    @AppStorage(SettingsKey.customNotchHeight) private var customNotchHeight = SettingsDefaults.customNotchHeight
    /// Whether the panel is on a display with a real notch, which can be widened but not narrowed.
    @State private var panelOnNotch = ScreenDetector.screenHasNotch(PanelWindowController.currentScreen())

    private var widthScale: Int {
        ScreenDetector.effectiveWidthScale(collapsedWidthScale, hasNotch: panelOnNotch)
    }

    private var widthScaleRange: ClosedRange<Double> {
        let range = ScreenDetector.widthScaleRange(hasNotch: panelOnNotch)
        return Double(range.lowerBound)...Double(range.upperBound)
    }

    private var notchHeightMode: Binding<NotchHeightMode> {
        Binding(
            get: { NotchHeightMode(rawValue: notchHeightModeRaw) ?? .matchNotch },
            set: { notchHeightModeRaw = $0.rawValue }
        )
    }

    var body: some View {
        Form {
            Section(l10n["preview"]) {
                AppearancePreview(
                    fontSize: contentFontSize,
                    lineLimit: aiMessageLines,
                    showDetails: showAgentDetails
                )
            }

            Section(l10n["panel"]) {
                Picker(selection: $maxVisibleSessions) {
                    Text("3").tag(3)
                    Text("5").tag(5)
                    Text("8").tag(8)
                    Text("10").tag(10)
                    Text(l10n["unlimited"]).tag(99)
                } label: {
                    Text(l10n["max_visible_sessions"])
                    Text(l10n["max_visible_sessions_desc"])
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(l10n["collapsed_width_scale"])
                        Spacer()
                        Text("\(widthScale)%")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Slider(value: Binding(
                        get: { Double(widthScale) },
                        set: { collapsedWidthScale = Int($0) }
                    ), in: widthScaleRange, step: 10)
                    Text(l10n[panelOnNotch ? "collapsed_width_scale_notch_desc" : "collapsed_width_scale_desc"])
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Picker(selection: notchHeightMode) {
                        Text(l10n["notch_height_match_notch"]).tag(NotchHeightMode.matchNotch)
                        Text(l10n["notch_height_match_menubar"]).tag(NotchHeightMode.matchMenuBar)
                        Text(l10n["notch_height_custom"]).tag(NotchHeightMode.custom)
                    } label: {
                        Text(l10n["notch_height_mode"])
                        Text(l10n["notch_height_mode_desc"])
                    }

                    if notchHeightMode.wrappedValue == .custom {
                        HStack {
                            Text(l10n["custom_notch_height"])
                            Spacer()
                            Text("\(Int(customNotchHeight.rounded()))pt")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $customNotchHeight, in: 15...60, step: 1)
                    }
                }
            }

            Section(l10n["content"]) {
                Picker(l10n["content_font_size"], selection: $contentFontSize) {
                    Text("10pt").tag(10)
                    Text(l10n["11pt_default"]).tag(11)
                    Text("12pt").tag(12)
                    Text("13pt").tag(13)
                }
                Picker(l10n["ai_reply_lines"], selection: $aiMessageLines) {
                    Text(l10n["1_line_default"]).tag(1)
                    Text(l10n["2_lines"]).tag(2)
                    Text(l10n["3_lines"]).tag(3)
                    Text(l10n["5_lines"]).tag(5)
                    Text(l10n["unlimited"]).tag(0)
                }
                Toggle(l10n["show_agent_details"], isOn: $showAgentDetails)
                Toggle(l10n["show_tool_status"], isOn: $showToolStatus)
                Toggle(isOn: $questionFeatureEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n["question_feature"])
                        Text(l10n["question_feature_desc"])
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: refreshPanelScreen)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            refreshPanelScreen()
        }
    }

    private func refreshPanelScreen() {
        panelOnNotch = ScreenDetector.screenHasNotch(PanelWindowController.currentScreen())
    }
}

/// Live preview mimicking the real SessionCard layout.
private struct AppearancePreview: View {
    let fontSize: Int
    let lineLimit: Int
    let showDetails: Bool

    private var fs: CGFloat { CGFloat(fontSize) }
    private let green = Color(red: 0.3, green: 0.85, blue: 0.4)
    private let aiColor = Color(red: 0.85, green: 0.47, blue: 0.34)

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            // Column 1: Mascot
            VStack(spacing: 3) {
                MascotView(source: "claude", status: .processing, size: 32)
                if showDetails {
                    HStack(spacing: 1) {
                        MiniAgentIcon(active: true, size: 8)
                        MiniAgentIcon(active: false, size: 8)
                    }
                }
            }
            .frame(width: 36)

            // Column 2: Content
            VStack(alignment: .leading, spacing: 6) {
                // Header
                HStack(spacing: 6) {
                    Text("my-project")
                        .font(.system(size: fs + 2, weight: .bold, design: .monospaced))
                        .foregroundStyle(green)
                    Spacer()
                    Text("3m")
                        .font(.system(size: max(9, fs - 1.5), weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.08)))
                }

                // Chat
                VStack(alignment: .leading, spacing: 3) {
                    // User prompt
                    HStack(alignment: .top, spacing: 4) {
                        Text(">")
                            .font(.system(size: fs, weight: .bold, design: .monospaced))
                            .foregroundStyle(green)
                        Text("Fix the login bug")
                            .font(.system(size: fs, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(1)
                    }
                    // AI reply
                    HStack(alignment: .top, spacing: 4) {
                        Text("$")
                            .font(.system(size: fs, weight: .bold, design: .monospaced))
                            .foregroundStyle(aiColor)
                        Text("I've analyzed the codebase and found the issue in the authentication module. The token validation was skipping the expiry check when refreshing sessions.")
                            .font(.system(size: fs, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(lineLimit > 0 ? lineLimit : nil)
                            .truncationMode(.tail)
                    }
                    // Working indicator
                    HStack(spacing: 4) {
                        Text("$")
                            .font(.system(size: fs, weight: .bold, design: .monospaced))
                            .foregroundStyle(aiColor)
                        Text("Edit src/auth.ts")
                            .font(.system(size: fs, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                    }
                }
                .padding(.leading, 4)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(white: 0.05))
        )
        .animation(.easeInOut(duration: 0.25), value: fontSize)
        .animation(.easeInOut(duration: 0.25), value: lineLimit)
        .animation(.easeInOut(duration: 0.25), value: showDetails)
    }
}

// MARK: - About You Page

private struct ProfilePage: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var profile = HatchProfile.shared
    @AppStorage(SettingsKey.hatchLearns) private var learns = SettingsDefaults.hatchLearns
    @State private var newSlot: ProfileSlot = .club
    @State private var newValue = ""
    @State private var confirmForget = false

    private var pt: Bool { l10n.effectiveLanguage == "pt" }

    private var groups: [(key: String, slots: [ProfileSlot])] {[
        ("profile_group_you", [.name, .city, .country, .birthday, .fact]),
        ("profile_group_work", [.profession, .area, .technology]),
        ("profile_group_sports", [.club, .nationalTeam, .sport]),
        ("profile_group_likes", [.series, .film, .book, .game, .music, .hobby, .food]),
    ]}

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $learns) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n["hatch_learns"])
                        Text(l10n["hatch_learns_hint"])
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if learns && !AIText.isAvailable {
                    Text(l10n["profile_no_ai"])
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ForEach(groups, id: \.key) { group in
                Section(l10n[group.key]) {
                    ForEach(group.slots) { slot in
                        LabeledContent(slot.label(pt: pt)) {
                            let facts = profile.facts.filter { $0.slot == slot }
                                .sorted { ($0.source == .told ? 1 : 0, $0.seen) > ($1.source == .told ? 1 : 0, $1.seen) }
                            if facts.isEmpty {
                                Text(verbatim: "—").foregroundStyle(.tertiary)
                            } else {
                                ProfileFlow(spacing: 6) {
                                    ForEach(facts) { fact in
                                        ProfileChip(fact: fact, source: source(fact), removeLabel: l10n["profile_remove"]) {
                                            profile.remove(fact)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Section(l10n["profile_tell"]) {
                Picker(l10n["profile_kind"], selection: $newSlot) {
                    ForEach(ProfileSlot.allCases) { Text($0.label(pt: pt)).tag($0) }
                }
                HStack {
                    TextField(l10n["profile_value"], text: $newValue)
                        .onSubmit(add)
                    Button(l10n["profile_add"], action: add)
                        .disabled(newValue.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            Section {
                HStack(spacing: 8) {
                    Button(l10n["profile_reveal"]) { profile.revealFile() }
                    Button(l10n["profile_read_now"]) { profile.readAgain() }
                        .disabled(!learns || profile.learning)
                    if profile.learning { ProgressView().controlSize(.small) }
                    Spacer()
                    Button(l10n["profile_forget"], role: .destructive) { confirmForget = true }
                }
                Text(l10n["profile_file_hint"])
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(l10n["profile_forget_confirm"], isPresented: $confirmForget) {
            Button(l10n["profile_forget"], role: .destructive) { profile.forgetEverything() }
        }
    }

    private func add() {
        profile.tell(newSlot, newValue)
        newValue = ""
    }

    private func source(_ fact: ProfileFact) -> String {
        switch fact.source {
        case .guessed: return l10n["profile_source_guessed"]
        case .heard: return String(format: l10n["profile_source_heard"], fact.seen)
        case .told: return l10n["profile_source_told"]
        }
    }
}

private struct ProfileChip: View {
    let fact: ProfileFact
    let source: String
    let removeLabel: String
    let onRemove: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 4) {
            if fact.source == .told {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            Text(verbatim: fact.value)
                .font(.system(size: 12))
                .lineLimit(1)
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(hover ? .primary : .tertiary)
            }
            .buttonStyle(.plain)
            .help(removeLabel)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.primary.opacity(hover ? 0.1 : 0.06)))
        .opacity(fact.source == .guessed ? 0.8 : 1)
        .onHover { hover = $0 }
        .help(source)
    }
}

/// Lays chips out in rows, right-aligned, wrapping when a row is full.
private struct ProfileFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(for: subviews, width: proposal.width ?? 320)
        let height = rows.map { $0.height }.reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        let width = rows.map { $0.width }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(for: subviews, width: bounds.width) {
            var x = bounds.maxX - row.width
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func rows(for subviews: Subviews, width: CGFloat) -> [(indices: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(indices: [Int], width: CGFloat, height: CGFloat)] = []
        var current: (indices: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = ([index], size.width, size.height)
            } else {
                current = (current.indices + [index], needed, max(current.height, size.height))
            }
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}

// MARK: - Mascots Page

private struct MascotsPage: View {
    @ObservedObject private var l10n = L10n.shared
    @State private var previewStatus: AgentStatus = .processing
    @AppStorage(SettingsKey.animationsMode) private var animationsMode = SettingsDefaults.animationsMode
    @AppStorage(SettingsKey.hatchSpontaneous) private var hatchSpontaneous = SettingsDefaults.hatchSpontaneous
    @AppStorage(SettingsKey.autoUpdate) private var autoUpdate = SettingsDefaults.autoUpdate
    @AppStorage(SettingsKey.hatchCuriosities) private var hatchCuriosities = SettingsDefaults.hatchCuriosities

    private let mascotList: [(name: String, source: String, desc: String, color: Color)] = [
        ("Clawd", "claude", "Claude Code", Color(red: 0.871, green: 0.533, blue: 0.427)),
        ("Dex", "codex", "Codex (OpenAI)", Color(red: 0.92, green: 0.92, blue: 0.93)),
        ("Gemini", "gemini", "Gemini CLI", Color(red: 0.278, green: 0.588, blue: 0.894)),
        ("CursorBot", "cursor", "Cursor", Color(red: 0.96, green: 0.31, blue: 0.0)),
        ("TraeBot", "trae", "Trae", Color(red: 0.96, green: 0.31, blue: 0.0)),
        ("TraeCNBot", "traecn", "Trae CN", Color(red: 0.96, green: 0.31, blue: 0.0)),
        ("CopilotBot", "copilot", "GitHub Copilot", Color(red: 0.35, green: 0.75, blue: 0.95)),
        ("QoderBot", "qoder", "Qoder", Color(red: 0.165, green: 0.859, blue: 0.361)),
        ("Droid", "droid", "Factory", Color(red: 0.835, green: 0.416, blue: 0.149)),
        ("Buddy", "codebuddy", "CodeBuddy", Color(red: 0.424, green: 0.302, blue: 1.0)),
        ("BuddyCN", "codybuddycn", "CodyBuddyCN", Color(red: 0.424, green: 0.302, blue: 1.0)),
        ("StepFun", "stepfun", "StepFun", Color(red: 0.424, green: 0.302, blue: 1.0)),
        ("AntiGravity", "antigravity", "AntiGravity", Color(red: 0.424, green: 0.302, blue: 1.0)),
        ("WorkBuddy", "workbuddy", "WorkBuddy", Color(red: 0.475, green: 0.380, blue: 0.870)),
        ("Hermes", "hermes", "Hermes", Color(red: 0.424, green: 0.302, blue: 1.0)),
        ("QwenBot", "qwen", "Qwen Code", Color(red: 0.486, green: 0.228, blue: 0.929)),
        ("OpBot", "opencode", "OpenCode", Color(red: 0.55, green: 0.55, blue: 0.57)),
    ]

    var body: some View {
        Form {
            Section {
                Picker(l10n["preview_status"], selection: $previewStatus) {
                    Text(l10n["processing"]).tag(AgentStatus.processing)
                    Text(l10n["idle"]).tag(AgentStatus.idle)
                    Text(l10n["waiting_approval"]).tag(AgentStatus.waitingApproval)
                }
                .pickerStyle(.segmented)

                Picker(l10n["animations"], selection: $animationsMode) {
                    Text(l10n["animations_on"]).tag("on")
                    Text(l10n["animations_system"]).tag("system")
                }
                .pickerStyle(.segmented)

                Toggle(isOn: $hatchSpontaneous) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n["hatch_spontaneous"])
                        Text(l10n["hatch_spontaneous_hint"])
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: $hatchCuriosities) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n["hatch_curiosities"])
                        Text(l10n["hatch_curiosities_hint"])
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(!hatchSpontaneous)

                Toggle(isOn: $autoUpdate) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n["auto_update"])
                        Text(String(format: l10n["auto_update_hint"], AppVersion.current))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                ForEach(mascotList, id: \.source) { mascot in
                    MascotRow(
                        name: mascot.name,
                        source: mascot.source,
                        desc: mascot.desc,
                        color: mascot.color,
                        status: previewStatus
                    )
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct MascotRow: View {
    let name: String
    let source: String
    let desc: String
    let color: Color
    let status: AgentStatus

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black)
                    .frame(width: 56, height: 56)
                MascotView(source: source, status: status, size: 40)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                    if let icon = cliIcon(source: source, size: 16) {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 16, height: 16)
                    }
                }
                Text(desc)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Sound Page

private struct SoundPage: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(SettingsKey.soundEnabled) private var soundEnabled = SettingsDefaults.soundEnabled
    @AppStorage(SettingsKey.soundVolume) private var soundVolume = SettingsDefaults.soundVolume
    @AppStorage(SettingsKey.soundSessionStart) private var soundSessionStart = SettingsDefaults.soundSessionStart
    @AppStorage(SettingsKey.soundTaskComplete) private var soundTaskComplete = SettingsDefaults.soundTaskComplete
    @AppStorage(SettingsKey.soundTaskError) private var soundTaskError = SettingsDefaults.soundTaskError
    @AppStorage(SettingsKey.soundApprovalNeeded) private var soundApprovalNeeded = SettingsDefaults.soundApprovalNeeded
    @AppStorage(SettingsKey.soundPromptSubmit) private var soundPromptSubmit = SettingsDefaults.soundPromptSubmit
    @AppStorage(SettingsKey.soundBoot) private var soundBoot = SettingsDefaults.soundBoot
    @AppStorage(SettingsKey.soundMuteDuringCalls) private var soundMuteDuringCalls = SettingsDefaults.soundMuteDuringCalls
    @AppStorage(SettingsKey.quietHoursEnabled) private var quietHoursEnabled = SettingsDefaults.quietHoursEnabled
    @AppStorage(SettingsKey.quietHoursStart) private var quietHoursStart = SettingsDefaults.quietHoursStart
    @AppStorage(SettingsKey.quietHoursEnd) private var quietHoursEnd = SettingsDefaults.quietHoursEnd

    /// A time of day kept as minutes after midnight, as a date for the picker.
    private func timeOfDay(_ minutes: Binding<Int>) -> Binding<Date> {
        let midnight = Calendar.current.startOfDay(for: Date())
        return Binding(
            get: { Calendar.current.date(byAdding: .minute, value: minutes.wrappedValue, to: midnight) ?? midnight },
            set: {
                let time = Calendar.current.dateComponents([.hour, .minute], from: $0)
                minutes.wrappedValue = (time.hour ?? 0) * 60 + (time.minute ?? 0)
            }
        )
    }

    var body: some View {
        Form {
            Section {
                Toggle(l10n["enable_sound"], isOn: $soundEnabled)
                if soundEnabled {
                    HStack(spacing: 8) {
                        Text(l10n["volume"])
                        Image(systemName: "speaker.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        Slider(
                            value: Binding(
                                get: { Double(soundVolume) },
                                set: { soundVolume = Int($0) }
                            ),
                            in: 0...100,
                            step: 5
                        )
                        Image(systemName: "speaker.wave.3.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        Text("\(soundVolume)%")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(width: 36, alignment: .trailing)
                    }
                }
            }

            if soundEnabled {
                Section {
                    Toggle(isOn: $quietHoursEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l10n["quiet_hours"])
                            Text(l10n["quiet_hours_desc"])
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                    if quietHoursEnabled {
                        DatePicker(l10n["quiet_hours_start"], selection: timeOfDay($quietHoursStart), displayedComponents: .hourAndMinute)
                        DatePicker(l10n["quiet_hours_end"], selection: timeOfDay($quietHoursEnd), displayedComponents: .hourAndMinute)
                    }
                }

                Section(l10n["sessions"]) {
                    SoundEventRow(title: l10n["session_start"], subtitle: l10n["new_claude_session"], soundName: "chip_start", isOn: $soundSessionStart)
                    SoundEventRow(title: l10n["task_complete"], subtitle: l10n["ai_completed_reply"], soundName: "notchy_complete", isOn: $soundTaskComplete)
                    SoundEventRow(title: l10n["task_error"], subtitle: l10n["tool_or_api_error"], soundName: "chip_error", isOn: $soundTaskError)
                }

                Section(l10n["interaction"]) {
                    SoundEventRow(title: l10n["approval_needed"], subtitle: l10n["waiting_approval_desc"], soundName: "notchy_approval", isOn: $soundApprovalNeeded)
                    SoundEventRow(title: l10n["task_confirmation"], subtitle: l10n["you_sent_message"], soundName: "chip_submit", isOn: $soundPromptSubmit)
                }

                Section(l10n["system_section"]) {
                    SoundEventRow(title: l10n["boot_sound"], subtitle: l10n["boot_sound_desc"], soundName: "chip_boot", isOn: $soundBoot)
                    Toggle(isOn: $soundMuteDuringCalls) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l10n["mute_during_calls"])
                            Text(l10n["mute_during_calls_desc"])
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct SoundEventRow: View {
    @ObservedObject private var l10n = L10n.shared
    let title: String
    var subtitle: String? = nil
    let soundName: String
    @Binding var isOn: Bool
    @State private var customPath: String = ""

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if customPath.isEmpty {
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }
                } else {
                    Text(l10n["custom_sound_set"].replacingOccurrences(of: "%@", with: URL(fileURLWithPath: customPath).lastPathComponent))
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 16)
            // Choose custom sound
            Menu {
                Button {
                    chooseCustomSound()
                } label: {
                    Label(l10n["choose_sound_file"], systemImage: "folder")
                }
                if !customPath.isEmpty {
                    Button {
                        clearCustomSound()
                    } label: {
                        Label(l10n["reset_to_default"], systemImage: "arrow.counterclockwise")
                    }
                }
            } label: {
                Image(systemName: customPath.isEmpty ? "waveform" : "waveform.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(customPath.isEmpty ? .secondary : Color.orange)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
            Button {
                if !customPath.isEmpty {
                    SoundManager.shared.previewCustom(customPath)
                } else {
                    SoundManager.shared.preview(soundName)
                }
            } label: {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            Toggle("", isOn: $isOn)
                .labelsHidden()
        }
        .onAppear {
            customPath = UserDefaults.standard.string(forKey: SettingsKey.soundCustomPath(soundName)) ?? ""
        }
    }

    private func chooseCustomSound() {
        let panel = NSOpenPanel()
        panel.title = l10n["choose_sound_file"]
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            customPath = url.path
            UserDefaults.standard.set(url.path, forKey: SettingsKey.soundCustomPath(soundName))
        }
    }

    private func clearCustomSound() {
        customPath = ""
        UserDefaults.standard.removeObject(forKey: SettingsKey.soundCustomPath(soundName))
    }
}

// MARK: - Update status

/// Where the updater stands, on the About page. UpdateChecker checks every six hours and
/// installs on its own, but nothing showed its state: a failed download or a Homebrew copy
/// that can't replace itself went unnoticed. This only reads the state and calls the
/// checker's public entry points; the download and install logic stays in UpdateChecker.
private struct UpdateStatusCard: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var updater = UpdateChecker.shared
    @State private var copied = false

    private static let releasesURL = "https://github.com/MikaelDDavidd/hatchling/releases/latest"

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                statusLine
                Spacer(minLength: 8)
                actions
            }
            if case .available(let version, _, _) = updater.state, updater.isHomebrewInstall {
                homebrewCommand(version: version)
            }
        }
        .padding(14)
        .frame(maxWidth: 440)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.6))
        )
        .animation(.easeInOut(duration: 0.2), value: updater.state)
    }

    @ViewBuilder
    private var statusLine: some View {
        switch updater.state {
        case .idle:
            label(String(format: l10n["update_current_version"], AppVersion.current))
        case .checking:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                label(l10n["update_checking"])
            }
        case .upToDate:
            label(String(format: l10n["no_update_body"], AppVersion.current))
        case .available(let version, _, _):
            label(String(format: l10n["update_available_body_short"], version, AppVersion.current))
        case .downloading(let progress):
            VStack(alignment: .leading, spacing: 6) {
                label("\(l10n["update_downloading"]) \(Int(progress * 100))%")
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .frame(maxWidth: 200)
            }
        case .installing:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                label(l10n["update_installing"])
            }
        case .failed(let detail):
            // The raw error is for a bug report, not for reading: it goes in the tooltip.
            label(l10n["update_failed_title"], color: Color(red: 1.0, green: 0.45, blue: 0.4))
                .help(detail)
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch updater.state {
        case .idle, .upToDate:
            cardButton(l10n["update_check_now"], primary: false) { updater.checkForUpdates() }
        case .checking, .downloading, .installing:
            EmptyView()
        case .available:
            if !updater.isHomebrewInstall {
                cardButton(l10n["update_now"], primary: true) { updater.performUpdate() }
            }
        case .failed:
            HStack(spacing: 8) {
                cardButton(l10n["update_manual_download"], primary: false) {
                    if let url = URL(string: Self.releasesURL) { NSWorkspace.shared.open(url) }
                }
                cardButton(l10n["update_retry"], primary: true) { updater.checkForUpdates() }
            }
        }
    }

    /// A Homebrew copy lives in the Caskroom and must not overwrite itself, so it gets the
    /// command to run instead of an install button.
    private func homebrewCommand(version: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(String(format: l10n["update_homebrew_body"], version))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Text(l10n["update_homebrew_command"])
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.black.opacity(0.25))
                    )
                cardButton(copied ? l10n["update_copied"] : l10n["update_copy_command"], primary: true) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(l10n["update_homebrew_command"], forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                }
            }
        }
    }

    private func label(_ text: String, color: Color? = nil) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(color ?? Color.primary.opacity(0.85))
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Primary is the white button with black text, secondary the grey one, as in the panel.
    private func cardButton(_ title: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: primary ? .semibold : .medium))
                .foregroundStyle(primary ? Color.black : Color.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(primary ? Color(red: 0.925, green: 0.925, blue: 0.925) : Color(nsColor: .controlBackgroundColor))
                )
                .fixedSize()
        }
        .buttonStyle(.plain)
    }
}

// MARK: - About Page

private struct AboutPage: View {
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 12) {
                    AppLogoView(size: 96)
                    VStack(spacing: 4) {
                        Text("Hatchling")
                            .font(.system(size: 26, weight: .bold))
                        Text("v\(AppVersion.current) · \(l10n["about_version_tag"])")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 18)
                UpdateStatusCard()

                Text(l10n["about_tagline"])
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                // What changed: a fixed list here went stale with every release and still
                // described the app this one was forked from. The release notes on GitHub are
                // written per version, so the page points there instead.
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l10n["about_whats_new"])
                            .font(.system(size: 12, weight: .semibold))
                        Text(l10n["about_whats_new_hint"])
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    aboutLink(l10n["about_release_notes"], icon: "doc.text", url: "https://github.com/MikaelDDavidd/hatchling/releases")
                }
                .padding(16)
                .frame(maxWidth: 440)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor).opacity(0.6))
                )

                // Quick links
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        aboutLink(l10n["about_link_status"], icon: "circle.dotted", url: "https://status.claude.com")
                        aboutLink(l10n["about_link_usage"], icon: "chart.pie", url: "https://claude.ai/settings/usage")
                    }
                    HStack(spacing: 10) {
                        aboutLink("Claude Code", icon: "ant", url: "https://github.com/anthropics/claude-code")
                        Button {
                            DiagnosticsExporter.export()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "doc.zipper")
                                    .font(.system(size: 11))
                                Text(l10n["export_diagnostics"])
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(nsColor: .controlBackgroundColor))
                            )
                        }
                        .buttonStyle(.plain)
                        .onHover { h in
                            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                        }
                    }
                }

                // Credits
                VStack(spacing: 4) {
                    Text(l10n["about_credits"])
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.tertiary)
                    Text(l10n["about_credits_body"])
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func aboutButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
        }
        .buttonStyle(.plain)
        .onHover { h in
            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }

    private func aboutLink(_ title: String, icon: String, url: String) -> some View {
        aboutButton(title, icon: icon) {
            if let u = URL(string: url) { NSWorkspace.shared.open(u) }
        }
    }
}

// MARK: - Field help

/// One sentence under a settings field saying what goes in it, for the fields behind
/// Advanced that most people never need to touch.
struct FieldHelp: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Behavior Animation Previews

private enum BehaviorAnim {
    case hideFullscreen, hideNoSession, smartSuppress, collapseMouseLeave, hapticHover
}

private struct BehaviorToggleRow: View {
    let title: String
    let desc: String
    @Binding var isOn: Bool
    let animation: BehaviorAnim

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 12) {
                NotchMiniAnim(animation: animation)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(desc)
                }
            }
        }
    }
}

/// Canvas-based notch animation with smooth interpolation.
private struct NotchMiniAnim: View {
    let animation: BehaviorAnim
    private let orange = Color(red: 0.96, green: 0.65, blue: 0.14)

    var body: some View {
        TimelineView(.periodic(from: .now, by: MascotTiming.tick)) { ctx in
            Canvas { c, sz in
                draw(c, sz: sz, t: ctx.date.timeIntervalSinceReferenceDate)
            }
        }
        .frame(width: 72, height: 48)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .stroke(Color.secondary.opacity(0.15), lineWidth: 0.5))
    }

    private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat {
        a + (b - a) * CGFloat(min(1, max(0, t)))
    }

    private func draw(_ c: GraphicsContext, sz: CGSize, t: Double) {
        switch animation {
        case .hideFullscreen:   drawFullscreen(c, sz: sz, t: t)
        case .hideNoSession:    drawNoSession(c, sz: sz, t: t)
        case .smartSuppress:    drawSuppress(c, sz: sz, t: t)
        case .collapseMouseLeave: drawMouseLeave(c, sz: sz, t: t)
        case .hapticHover:      drawHaptic(c, sz: sz, t: t)
        }
    }

    /// Draw a notch pill: smooth w/h/opacity, with orange eyes + content lines when expanded.
    private func drawPill(_ c: GraphicsContext, sz: CGSize,
                          w: CGFloat, h: CGFloat, op: Double,
                          flashColor: Color? = nil) {
        guard op > 0.01 else { return }
        let x = (sz.width - w) / 2
        let r = min(w, h) * 0.45
        let rect = CGRect(x: x, y: 0, width: w, height: h)
        let pill = Path(roundedRect: rect, cornerRadius: r, style: .continuous)
        c.fill(pill, with: .color(Color(white: 0.06).opacity(op)))

        // Eyes — always visible when notch is visible
        let eyeSize: CGFloat = h > 16 ? 3.5 : 2.5
        let eyeY: CGFloat = h > 16 ? 5 : max(2, (h - eyeSize) / 2)
        let eyeGap: CGFloat = h > 16 ? 5 : 3
        c.fill(Path(CGRect(x: sz.width / 2 - eyeGap - eyeSize / 2, y: eyeY,
                           width: eyeSize, height: eyeSize)),
               with: .color(orange.opacity(op)))
        c.fill(Path(CGRect(x: sz.width / 2 + eyeGap - eyeSize / 2, y: eyeY,
                           width: eyeSize, height: eyeSize)),
               with: .color(orange.opacity(op)))

        // Content lines — only when expanded
        if h > 16 {
            let contentOp = op * Double(min(1, (h - 16) / 10))
            let lx = x + 6
            let widths: [CGFloat] = [w * 0.6, w * 0.45, w * 0.55]
            for (i, lw) in widths.enumerated() {
                let ly = 12 + CGFloat(i) * 5
                if ly + 2 < h - 3 {
                    c.fill(Path(CGRect(x: lx, y: ly, width: lw, height: 2)),
                           with: .color(.white.opacity(0.3 * contentOp * (1 - Double(i) * 0.2))))
                }
            }
        }

        // Flash overlay
        if let color = flashColor {
            c.fill(pill, with: .color(color))
        }
    }

    // 1) Fullscreen: notch visible → screen dims → notch fades → restore
    private func drawFullscreen(_ c: GraphicsContext, sz: CGSize, t: Double) {
        let cycle = t.truncatingRemainder(dividingBy: 3.5) / 3.5
        let vis: Double = cycle < 0.3 ? 1.0 :
            cycle < 0.45 ? 1.0 - (cycle - 0.3) / 0.15 :
            cycle < 0.7 ? 0.0 :
            min(1, (cycle - 0.7) / 0.15)
        // Fullscreen dimming overlay
        if vis < 0.95 {
            c.fill(Path(CGRect(origin: .zero, size: sz)),
                   with: .color(Color(white: 0.08).opacity(0.85 * (1 - vis))))
            // Fullscreen icon
            let iconOp = cycle > 0.45 && cycle < 0.65 ?
                sin((cycle - 0.45) / 0.2 * .pi) * 0.5 : 0
            if iconOp > 0.01 {
                c.draw(Text("⛶").font(.system(size: 16)).foregroundColor(.white.opacity(iconOp)),
                       at: CGPoint(x: sz.width / 2, y: sz.height / 2 + 2))
            }
        }
        drawPill(c, sz: sz, w: 28, h: 10, op: vis)
    }

    // 2) No session: green dots vanish → notch fades
    private func drawNoSession(_ c: GraphicsContext, sz: CGSize, t: Double) {
        let cycle = t.truncatingRemainder(dividingBy: 3.5) / 3.5
        let dotOp: Double = cycle < 0.25 ? 1.0 :
            cycle < 0.4 ? 1.0 - (cycle - 0.25) / 0.15 :
            cycle < 0.7 ? 0.0 :
            min(1, (cycle - 0.7) / 0.15)
        let pillOp: Double = cycle < 0.35 ? 1.0 :
            cycle < 0.55 ? 1.0 - (cycle - 0.35) / 0.2 :
            cycle < 0.7 ? 0.0 :
            min(1, (cycle - 0.7) / 0.15)

        drawPill(c, sz: sz, w: 28, h: 10, op: pillOp)
        // Green session dots
        if dotOp > 0.01 {
            let cx = sz.width / 2
            for i in 0..<2 {
                let dx: CGFloat = CGFloat(i) * 6 - 3
                c.fill(Path(ellipseIn: CGRect(x: cx + dx - 1.5, y: 3, width: 3, height: 3)),
                       with: .color(.green.opacity(0.85 * dotOp * pillOp)))
            }
        }
    }

    // 3) Smart suppress: event flash → notch pulses but stays collapsed → × indicator
    private func drawSuppress(_ c: GraphicsContext, sz: CGSize, t: Double) {
        let cycle = t.truncatingRemainder(dividingBy: 3.0) / 3.0
        // Two event pulses
        let p1 = (cycle > 0.15 && cycle < 0.4) ? sin((cycle - 0.15) / 0.25 * .pi) : 0.0
        let p2 = (cycle > 0.55 && cycle < 0.75) ? sin((cycle - 0.55) / 0.2 * .pi) : 0.0
        let pulse = max(p1, p2)
        let pw = 28 + CGFloat(pulse) * 8
        let ph: CGFloat = 10 + CGFloat(pulse) * 3

        let flashColor: Color? = pulse > 0.05 ? .green.opacity(0.3 * pulse) : nil
        drawPill(c, sz: sz, w: pw, h: ph, op: 1.0, flashColor: flashColor)

        // × suppress indicator
        let xOp1 = (cycle > 0.3 && cycle < 0.48) ? sin((cycle - 0.3) / 0.18 * .pi) : 0.0
        let xOp2 = (cycle > 0.68 && cycle < 0.82) ? sin((cycle - 0.68) / 0.14 * .pi) : 0.0
        let xOp = max(xOp1, xOp2)
        if xOp > 0.01 {
            c.draw(Text("✕").font(.system(size: 9, weight: .bold))
                    .foregroundColor(.orange.opacity(0.7 * xOp)),
                   at: CGPoint(x: sz.width / 2, y: 18))
        }
    }

    // 4) Mouse leave: cursor enters → expand → cursor leaves → collapse
    private func drawMouseLeave(_ c: GraphicsContext, sz: CGSize, t: Double) {
        let cycle = t.truncatingRemainder(dividingBy: 3.5) / 3.5
        // Expand amount: 0→1→0
        let expand: Double = cycle < 0.12 ? 0 :
            cycle < 0.25 ? (cycle - 0.12) / 0.13 :
            cycle < 0.5 ? 1.0 :
            cycle < 0.65 ? 1.0 - (cycle - 0.5) / 0.15 : 0

        let pw = lerp(28, 64, expand)
        let ph = lerp(10, 34, expand)
        drawPill(c, sz: sz, w: pw, h: ph, op: 1.0)

        // Mouse cursor
        let cursorPhase = cycle
        let cursorVis = cursorPhase > 0.05 && cursorPhase < 0.68
        if cursorVis {
            let cx: CGFloat, cy: CGFloat
            if cursorPhase < 0.12 {
                // Moving toward notch
                let t = (cursorPhase - 0.05) / 0.07
                cx = lerp(sz.width / 2 + 15, sz.width / 2 + 2, t)
                cy = lerp(sz.height - 5, 8, t)
            } else if cursorPhase < 0.5 {
                // Hovering near notch
                cx = sz.width / 2 + 2
                cy = lerp(8, 6, expand)
            } else {
                // Moving away
                let t = (cursorPhase - 0.5) / 0.18
                cx = lerp(sz.width / 2 + 2, sz.width - 2, min(1, t))
                cy = lerp(6, sz.height - 2, min(1, t))
            }
            // Draw cursor arrow
            var arrow = Path()
            arrow.move(to: CGPoint(x: cx, y: cy))
            arrow.addLine(to: CGPoint(x: cx, y: cy + 8))
            arrow.addLine(to: CGPoint(x: cx + 2.5, y: cy + 6))
            arrow.addLine(to: CGPoint(x: cx + 5.5, y: cy + 6))
            arrow.closeSubpath()
            c.fill(arrow, with: .color(.white.opacity(0.9)))
            c.stroke(arrow, with: .color(.black.opacity(0.4)), lineWidth: 0.5)
        }
    }

    // 5) Haptic: cursor enters → notch shakes briefly (vibration effect)
    private func drawHaptic(_ c: GraphicsContext, sz: CGSize, t: Double) {
        let cycle = t.truncatingRemainder(dividingBy: 2.5) / 2.5

        // Cursor approaches and hovers
        let cursorIn = cycle > 0.05 && cycle < 0.55
        // Shake phase: short burst when cursor first arrives
        let shakePhase = (cycle > 0.15 && cycle < 0.35)
        let shakeOffset: CGFloat = shakePhase
            ? CGFloat(sin(cycle * 180)) * 2.5
            : 0

        drawPill(c, sz: CGSize(width: sz.width + shakeOffset, height: sz.height),
                 w: 28, h: 10, op: 1.0)

        // Vibration lines (radiating from notch during shake)
        if shakePhase {
            let lineOp = sin((cycle - 0.15) / 0.2 * .pi)
            let cx = sz.width / 2
            for dx: CGFloat in [-10, -6, 6, 10] {
                let x = cx + dx + shakeOffset / 2
                c.fill(Path(CGRect(x: x, y: 13, width: 0.8, height: 3)),
                       with: .color(orange.opacity(0.6 * lineOp)))
            }
        }

        // Mouse cursor
        if cursorIn {
            let cx: CGFloat, cy: CGFloat
            if cycle < 0.15 {
                let p = (cycle - 0.05) / 0.1
                cx = lerp(sz.width / 2 + 15, sz.width / 2 + 2, p)
                cy = lerp(sz.height - 5, 8, p)
            } else {
                cx = sz.width / 2 + 2
                cy = 8
            }
            var arrow = Path()
            arrow.move(to: CGPoint(x: cx, y: cy))
            arrow.addLine(to: CGPoint(x: cx, y: cy + 8))
            arrow.addLine(to: CGPoint(x: cx + 2.5, y: cy + 6))
            arrow.addLine(to: CGPoint(x: cx + 5.5, y: cy + 6))
            arrow.closeSubpath()
            c.fill(arrow, with: .color(.white.opacity(0.9)))
            c.stroke(arrow, with: .color(.black.opacity(0.4)), lineWidth: 0.5)
        }
    }
}

// MARK: - App Logo

struct AppLogoView: View {
    var size: CGFloat = 100
    var showBackground: Bool = true

    var body: some View {
        Group {
            if let appIcon = NSApp.applicationIconImage {
                Image(nsImage: appIcon)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
            } else {
                // Fallback if icon hasn't been set yet (e.g. very early launch)
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                        .fill(Color(red: 0.10, green: 0.12, blue: 0.16))
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: size * 0.45))
                        .foregroundStyle(Color(red: 1.0, green: 0.55, blue: 0.20))
                }
            }
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(showBackground ? 0.15 : 0), radius: size * 0.12, y: size * 0.04)
    }
}

// MARK: - Shortcuts Page

private struct ShortcutsPage: View {
    @ObservedObject private var l10n = L10n.shared
    @State private var recordingAction: ShortcutAction?
    @State private var eventMonitor: Any?
    @State private var refreshKey = 0
    /// Set when a key without ⌘, ⌃ or ⌥ was pressed while recording: a global shortcut
    /// needs one, or it would fire while typing in any app.
    @State private var needsModifier = false

    var body: some View {
        Form {
            Section {
                ForEach(ShortcutAction.allCases) { action in
                    ShortcutRow(
                        action: action,
                        isRecording: recordingAction == action,
                        needsModifier: recordingAction == action && needsModifier,
                        onStartRecording: { startRecording(action) },
                        onClear: { clearBinding(action) }
                    )
                    .id("\(action.rawValue)-\(refreshKey)")
                }
            }
        }
        .formStyle(.grouped)
        .onDisappear { stopRecording() }
    }

    private func startRecording(_ action: ShortcutAction) {
        stopRecording()
        recordingAction = action
        needsModifier = false
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Escape — cancel
                self.stopRecording()
                return nil
            }
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard mods.contains(.command) || mods.contains(.control) || mods.contains(.option) else {
                self.needsModifier = true
                return nil
            }
            action.setBinding(keyCode: event.keyCode, modifiers: mods)
            if !action.isEnabled { action.setEnabled(true) }
            self.stopRecording()
            self.refreshKey += 1
            self.notifyChange()
            return nil
        }
    }

    private func clearBinding(_ action: ShortcutAction) {
        action.setEnabled(false)
        refreshKey += 1
        notifyChange()
    }

    private func stopRecording() {
        if let m = eventMonitor {
            NSEvent.removeMonitor(m)
            eventMonitor = nil
        }
        recordingAction = nil
        needsModifier = false
    }

    private func notifyChange() {
        if let delegate = NSApp.delegate as? AppDelegate {
            delegate.setupGlobalShortcut()
        }
    }
}

private struct ShortcutRow: View {
    let action: ShortcutAction
    let isRecording: Bool
    var needsModifier: Bool = false
    let onStartRecording: () -> Void
    let onClear: () -> Void
    @ObservedObject private var l10n = L10n.shared

    private var conflict: ShortcutAction? { action.conflictingAction() }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(l10n["shortcut_\(action.rawValue)"])
                Text(l10n["shortcut_\(action.rawValue)_desc"])
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let conflict {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                        Text("\(l10n["shortcut_conflict"]) \(l10n["shortcut_\(conflict.rawValue)"])")
                            .font(.caption)
                    }
                    .foregroundStyle(.orange)
                }
            }
            Spacer()
            if isRecording {
                HStack(spacing: 8) {
                    if needsModifier {
                        Text(l10n["shortcut_needs_modifier"])
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    Text(l10n["shortcut_recording"])
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 6).stroke(.orange, lineWidth: 1))
                }
            } else if action.isEnabled {
                HStack(spacing: 6) {
                    // Buttons rather than tap gestures, so a shortcut can be re-recorded
                    // without a mouse.
                    Button(action: onStartRecording) {
                        Text(action.binding.displayString)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(l10n["a11y_record_shortcut"])

                    Button(action: onClear) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .font(.system(size: 14))
                    }
                    .buttonStyle(.plain)
                    .help(l10n["a11y_clear_shortcut"])
                    .accessibilityLabel(l10n["a11y_clear_shortcut"])
                }
            } else {
                Button(action: onStartRecording) {
                    Text(l10n["shortcut_none"])
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
                }
                .buttonStyle(.plain)
                .accessibilityHint(l10n["a11y_record_shortcut"])
            }
        }
        .contentShape(Rectangle())
    }
}
