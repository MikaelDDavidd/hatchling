import Foundation

/// Telling Codex's processes apart. Ported from `wxtsky/CodeIsland` (MIT).
public enum CodexProcess {
    public enum BundleRole: Equatable {
        /// The app-server behind the desktop app.
        case desktop
        /// The same binary run from a terminal.
        case cli
        /// Helpers such as `exec-server`, which never write a session.
        case helper
    }

    /// Subcommands that never write a rollout.
    private static let helperSubcommands: Set<String> = [
        "exec-server", "login", "logout", "completion", "sandbox", "debug",
        "apply", "cloud", "features", "mcp", "responses-api-proxy", "stdio-to-uds",
    ]

    /// What a Codex binary inside an app bundle is being used for; nil outside one.
    /// The desktop app is `Codex.app` in old releases and `ChatGPT.app` since July 2026, where
    /// the binary is shared with the CLI, so there the arguments decide.
    public static func bundleRole(executablePath: String, arguments: [String]?) -> BundleRole? {
        let path = executablePath.lowercased()
        guard path.hasSuffix("/codex") else { return nil }
        if path.contains("codex.app/contents/") { return .desktop }
        guard path.contains("chatgpt.app/contents/") else { return nil }
        let subcommands = (arguments ?? []).dropFirst()
        if subcommands.contains("app-server") { return .desktop }
        return subcommands.contains(where: helperSubcommands.contains) ? .helper : .cli
    }

    /// The background server every terminal shares since Codex CLI 0.157. It runs their threads
    /// and fires their hooks, and outlives the terminal that started it, so it is never one
    /// session's process. An app-server on stdio has a single client and is not this.
    public static func isSharedDaemon(arguments: [String]) -> Bool {
        guard arguments.contains("app-server") else { return false }
        for (index, argument) in arguments.enumerated() {
            if argument == "--managed-daemon" || argument == "--remote-control" { return true }
            var listen: String?
            if argument == "--listen", arguments.indices.contains(index + 1) {
                listen = arguments[index + 1]
            } else if argument.hasPrefix("--listen=") {
                listen = String(argument.dropFirst("--listen=".count))
            }
            if let listen, !listen.lowercased().hasPrefix("stdio") { return true }
        }
        return false
    }
}
