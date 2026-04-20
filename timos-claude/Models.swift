import Foundation

struct SessionSummary: Codable, Identifiable, Hashable {
    let id: String
    let folder: String
    let cwd: String?
    let agent: String?
    let title: String?
    let model: String?
    let updatedAt: Double
    let turns: Int

    var updatedDate: Date { Date(timeIntervalSince1970: updatedAt / 1000) }

    /// Best-effort display title: server-provided title → agent+folder → id.
    var displayTitle: String {
        if let title, !title.isEmpty { return title }
        if let agent, !agent.isEmpty { return "\(agent) — \(folder)" }
        return folder
    }

    /// "6 turns · 2 hr ago" subtitle.
    var subtitle: String {
        let turnPart = "\(turns) turn\(turns == 1 ? "" : "s")"
        return "\(turnPart) · \(shortTimestamp(updatedDate))"
    }
}

struct SessionListResponse: Codable {
    let sessions: [SessionSummary]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try c.decode([Lenient<SessionSummary>].self, forKey: .sessions)
        self.sessions = raw.compactMap(\.value)
    }

    enum CodingKeys: String, CodingKey { case sessions }
}

struct SessionGroupedResponse: Codable {
    let sessionsByFolder: [String: [SessionSummary]]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try c.decode([String: [Lenient<SessionSummary>]].self, forKey: .sessionsByFolder)
        self.sessionsByFolder = raw.mapValues { $0.compactMap(\.value) }
    }

    enum CodingKeys: String, CodingKey { case sessionsByFolder }
}

/// Wraps a Decodable so that a single malformed element silently becomes `nil`
/// instead of failing the whole array. Used for the sessions list, which may
/// contain orphaned entries (e.g., sessions saved before an `id` was assigned).
struct Lenient<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws {
        self.value = try? T(from: decoder)
    }
}

struct ChatMessage: Codable, Identifiable, Hashable {
    let role: String
    let content: String?
    let toolCalls: [ToolCall]?

    var id: String { "\(role)-\(content?.hashValue ?? 0)-\(toolCalls?.count ?? 0)" }

    enum CodingKeys: String, CodingKey {
        case role, content
        case toolCalls = "tool_calls"
    }

    var isVisible: Bool {
        guard let c = content, !c.isEmpty else { return false }
        return role == "user" || role == "assistant"
    }

    init(role: String, content: String?, toolCalls: [ToolCall]?) {
        self.role = role
        self.content = content
        self.toolCalls = toolCalls
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.role = try c.decode(String.self, forKey: .role)
        self.toolCalls = try c.decodeIfPresent([ToolCall].self, forKey: .toolCalls)

        if c.contains(.content), try c.decodeNil(forKey: .content) == false {
            if let s = try? c.decode(String.self, forKey: .content) {
                self.content = s
            } else if let parts = try? c.decode([ContentPart].self, forKey: .content) {
                let text = parts.compactMap { $0.text }.joined(separator: "\n")
                self.content = text.isEmpty ? nil : text
            } else {
                self.content = nil
            }
        } else {
            self.content = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(role, forKey: .role)
        try c.encodeIfPresent(content, forKey: .content)
        try c.encodeIfPresent(toolCalls, forKey: .toolCalls)
    }
}

/// A single block inside an assistant message's `content` array (text or tool_use).
struct ContentPart: Codable, Hashable {
    let type: String?
    let text: String?
}

struct ToolCall: Codable, Hashable {
    let id: String?
    let type: String?
}

struct SessionDetail: Codable {
    let id: String
    let folder: String?
    let messages: [ChatMessage]
}

struct ChatResponse: Codable {
    let response: String
    let sessionId: String
    let messages: [ChatMessage]
}

struct Agent: Codable, Identifiable, Hashable {
    let name: String
    let description: String?
    var id: String { name }
}

struct AgentListResponse: Codable {
    let agents: [Agent]
}

struct ModelInfo: Codable, Identifiable, Hashable {
    let id: String
    let label: String
    let provider: String?
}

struct ModelCatalogResponse: Codable {
    let current: String
    let catalog: [ModelInfo]
}

/// A file the user picked to attach to the next message.
struct PendingAttachment: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let mime: String
    let data: Data

    var isImage: Bool { mime.hasPrefix("image/") }
    var isPDF: Bool { mime == "application/pdf" }
}

/// Derives a display title from the first user message in a session, if loaded.
func sessionTitle(from messages: [ChatMessage], fallback id: String) -> String {
    if let first = messages.first(where: { $0.role == "user" })?.content, !first.isEmpty {
        let trimmed = first.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstLine = trimmed.split(separator: "\n").first.map(String.init) ?? trimmed
        return String(firstLine.prefix(60))
    }
    return id
}

private let relativeFormatter: RelativeDateTimeFormatter = {
    let f = RelativeDateTimeFormatter()
    f.unitsStyle = .short
    return f
}()

private let shortDateFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateStyle = .short
    f.timeStyle = .short
    return f
}()

/// "2h ago" for recent activity, "Apr 14, 3:22 PM" for older.
func shortTimestamp(_ date: Date, now: Date = Date()) -> String {
    let interval = now.timeIntervalSince(date)
    if interval < 60 * 60 * 24 * 2 {
        return relativeFormatter.localizedString(for: date, relativeTo: now)
    }
    return shortDateFormatter.string(from: date)
}
