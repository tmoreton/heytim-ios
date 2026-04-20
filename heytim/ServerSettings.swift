import Foundation
import Combine

/// Persisted server address for the tim backend. Defaults to localhost:8080
/// (suits simulator + same-Mac setups). For remote use (e.g. phone on
/// Tailscale hitting a Mac on Tailscale), the user enters their Mac's
/// Tailscale hostname (`mymac.tail-xxxx.ts.net`) or 100.x.y.z IP.
final class ServerSettings: ObservableObject {
    static let shared = ServerSettings()

    private let defaults = UserDefaults.standard
    private let hostKey = "tim.serverHost"
    private let portKey = "tim.serverPort"

    @Published var host: String {
        didSet { defaults.set(host, forKey: hostKey) }
    }
    @Published var port: Int {
        didSet { defaults.set(port, forKey: portKey) }
    }

    init() {
        self.host = (defaults.string(forKey: hostKey) ?? "localhost")
        let savedPort = defaults.integer(forKey: portKey)
        self.port = savedPort > 0 ? savedPort : 8080
    }

    var baseURL: URL {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized: String
        if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") {
            normalized = trimmed
        } else {
            normalized = "http://\(trimmed)"
        }
        return URL(string: "\(normalized):\(port)") ?? URL(string: "http://localhost:8080")!
    }

    func resetToLocalhost() {
        host = "localhost"
        port = 8080
    }

    /// Apply a URL (e.g. from a scanned QR code). Accepts full URLs with or
    /// without a scheme; derives scheme/host/port. Returns true on success.
    @discardableResult
    func apply(urlString: String) -> Bool {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        // URL(string:) needs a scheme; add http:// if missing.
        let candidate = (trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://"))
            ? trimmed
            : "http://\(trimmed)"
        guard let comps = URLComponents(string: candidate), let h = comps.host, !h.isEmpty else {
            return false
        }

        let scheme = comps.scheme?.lowercased() ?? "http"
        let resolvedPort = comps.port ?? (scheme == "https" ? 443 : 8080)

        // Store the scheme + host in `host` so baseURL reconstructs it.
        host = "\(scheme)://\(h)"
        port = resolvedPort
        return true
    }
}
