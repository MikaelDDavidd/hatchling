import AppKit
import CodeIslandCore

/// Plays 8-bit sound effects in response to hook events
@MainActor
class SoundManager {
    static let shared = SoundManager()

    private let defaults = UserDefaults.standard

    /// Map event names to 8-bit WAV file names (without extension)
    static let eventSounds: [(event: String, sound: String, key: String, label: String)] = [
        ("SessionStart",      "chip_start",     SettingsKey.soundSessionStart,   "会话开始"),
        ("Stop",              "notchy_complete", SettingsKey.soundTaskComplete,  "任务完成"),
        ("PostToolUseFailure","chip_error",     SettingsKey.soundTaskError,      "任务错误"),
        ("PermissionRequest", "notchy_approval", SettingsKey.soundApprovalNeeded, "需要审批"),
        ("UserPromptSubmit",  "chip_submit",    SettingsKey.soundPromptSubmit,   "任务确认"),
    ]

    private var soundCache: [String: NSSound] = [:]

    /// Last time each sound played. Debounced per sound rather than globally:
    /// several sessions finishing at once should collapse into one chime, but a
    /// permission prompt right after a submit is two distinct things to hear.
    private var lastPlayedAt: [String: Date] = [:]
    private let debounceInterval: TimeInterval = 1.0

    private init() {
        // Pre-load all sounds into cache
        for entry in Self.eventSounds {
            if let sound = loadSound(entry.sound) {
                soundCache[entry.sound] = sound
            }
        }
    }

    /// Called from AppState.handleEvent() to trigger appropriate sounds
    func handleEvent(_ eventName: String) {
        guard defaults.bool(forKey: SettingsKey.soundEnabled) else { return }
        // A turn that dies on an API error sounds like a failure, not like a finished task.
        let name = eventName == "StopFailure" ? "PostToolUseFailure" : eventName
        guard let entry = Self.eventSounds.first(where: { $0.event == name }) else { return }
        guard defaults.bool(forKey: entry.key) else { return }
        play(entry.sound)
    }

    /// Play boot sound on app launch
    func playBoot() {
        guard defaults.bool(forKey: SettingsKey.soundEnabled) else { return }
        guard defaults.bool(forKey: SettingsKey.soundBoot) else { return }
        play("chip_boot")
    }

    /// Preview a specific sound (used by settings UI play buttons)
    func preview(_ soundName: String) {
        play(soundName, isPreview: true)
    }

    /// Preview a custom sound file by path (used by settings UI)
    func previewCustom(_ path: String) {
        guard let sound = NSSound(contentsOfFile: path, byReference: false) else {
            NSSound.beep()
            return
        }
        if sound.isPlaying { sound.stop() }
        let volume = defaults.integer(forKey: SettingsKey.soundVolume)
        sound.volume = Float(volume) / 100.0
        sound.play()
    }

    private var isQuietTime: Bool {
        guard defaults.bool(forKey: SettingsKey.quietHoursEnabled) else { return false }
        let now = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return QuietHours.contains(
            minute: (now.hour ?? 0) * 60 + (now.minute ?? 0),
            start: defaults.integer(forKey: SettingsKey.quietHoursStart),
            end: defaults.integer(forKey: SettingsKey.quietHoursEnd)
        )
    }

    /// Play a named WAV with volume control, checking for custom sound first.
    ///
    /// `previews` bypass the call/debounce guards — the user explicitly asked to
    /// hear that sound in Settings.
    private func play(_ name: String, isPreview: Bool = false) {
        if !isPreview {
            if isQuietTime { return }
            if defaults.bool(forKey: SettingsKey.soundMuteDuringCalls),
               MicrophoneActivityMonitor.isInputDeviceActive {
                return
            }
            let now = Date()
            if let last = lastPlayedAt[name], now.timeIntervalSince(last) < debounceInterval {
                return
            }
            lastPlayedAt[name] = now
        }

        let sound: NSSound? = loadCustomSound(name) ?? soundCache[name] ?? loadSound(name)
        guard let sound else {
            NSSound.beep()
            return
        }
        if sound.isPlaying { sound.stop() }
        let volume = defaults.integer(forKey: SettingsKey.soundVolume)
        sound.volume = Float(volume) / 100.0
        sound.play()
    }

    /// Load a custom sound from user-specified path
    private func loadCustomSound(_ name: String) -> NSSound? {
        guard let path = defaults.string(forKey: SettingsKey.soundCustomPath(name)),
              !path.isEmpty,
              FileManager.default.fileExists(atPath: path) else { return nil }
        return NSSound(contentsOfFile: path, byReference: false)
    }

    /// Load a WAV from the SPM resource bundle
    private func loadSound(_ name: String) -> NSSound? {
        // SPM generates Bundle.appModule for resource bundles
        // Resources are inside CodeIsland_CodeIsland.bundle/Resources/
        if let url = Bundle.appModule.url(forResource: name, withExtension: "wav", subdirectory: "Resources") {
            return NSSound(contentsOf: url, byReference: false)
        }
        // Fallback: try without subdirectory
        if let url = Bundle.appModule.url(forResource: name, withExtension: "wav") {
            return NSSound(contentsOf: url, byReference: false)
        }
        return nil
    }
}
