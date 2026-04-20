import Foundation
import SwiftUI
import Combine

@MainActor
final class ChatViewModel: ObservableObject {
    @Published var sessions: [SessionSummary] = []
    @Published var sessionsByFolder: [String: [SessionSummary]] = [:]
    @Published var messages: [ChatMessage] = []
    @Published var currentSessionId: String? = nil
    @Published var currentFolder: String? = nil
    @Published var agents: [Agent] = []
    @Published var selectedAgent: String = "default"
    @Published var models: [ModelInfo] = []
    @Published var selectedModel: String? = nil
    @Published var draft: String = ""
    @Published var pendingAttachments: [PendingAttachment] = []
    @Published var isSending: Bool = false
    @Published var isLoadingSessions: Bool = false
    @Published var errorMessage: String? = nil
    @Published var serverOnline: Bool = false

    let api: TimAPI

    /// Defaults to `TimAPI.default` but accepts an override for tests. We
    /// resolve the default inside the init body (instead of using a default
    /// parameter value) so the MainActor-isolated `TimAPI.default` isn't
    /// referenced from the caller's synthesized context under strict Swift
    /// concurrency.
    init(api: TimAPI? = nil) {
        self.api = api ?? .default
    }

    var visibleMessages: [ChatMessage] {
        messages.filter { $0.isVisible }
    }

    var isEmptyChat: Bool {
        visibleMessages.isEmpty
    }

    func bootstrap() async {
        await refreshHealth()
        async let s: Void = refreshSessions()
        async let a: Void = refreshAgents()
        async let m: Void = refreshModels()
        _ = await (s, a, m)
    }

    func refreshModels() async {
        do {
            let resp = try await api.models()
            models = resp.catalog
            if selectedModel == nil {
                selectedModel = resp.current
            }
        } catch {
            // Non-fatal.
        }
    }

    var currentModelLabel: String {
        if let id = selectedModel, let info = models.first(where: { $0.id == id }) {
            return info.label
        }
        return selectedModel ?? "Default"
    }

    func refreshHealth() async {
        do {
            serverOnline = try await api.health()
        } catch {
            serverOnline = false
        }
    }

    func refreshSessions() async {
        isLoadingSessions = true
        defer { isLoadingSessions = false }
        do {
            let grouped = try await api.sessionsGrouped()
            sessionsByFolder = grouped
            sessions = grouped.values.flatMap { $0 }.sorted { $0.updatedAt > $1.updatedAt }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refreshAgents() async {
        do {
            let list = try await api.agents()
            agents = list
            if !list.contains(where: { $0.name == selectedAgent }), let first = list.first {
                selectedAgent = first.name
            }
        } catch {
            // Non-fatal: agents endpoint may be slow or unavailable.
        }
    }

    func newChat(folder: String? = nil) {
        currentSessionId = nil
        currentFolder = folder
        messages = []
        draft = ""
        pendingAttachments = []
        errorMessage = nil
    }

    func addAttachment(_ attachment: PendingAttachment) {
        pendingAttachments.append(attachment)
    }

    func removeAttachment(_ id: UUID) {
        pendingAttachments.removeAll { $0.id == id }
    }

    func setAgent(_ name: String) {
        selectedAgent = name
    }

    /// Chat = default-agent sessions in the general folder (plain conversations).
    var chatSessions: [SessionSummary] {
        sessions
            .filter { ($0.agent == nil || $0.agent == "default") && $0.folder == "general" }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Agents = sessions run by a non-default agent, grouped by agent name.
    var agentSessionsByName: [(agent: String, sessions: [SessionSummary])] {
        let nonDefault = sessions.filter { $0.agent != nil && $0.agent != "default" }
        let grouped = Dictionary(grouping: nonDefault) { $0.agent ?? "unknown" }
        return grouped
            .map { ($0.key, $0.value.sorted { $0.updatedAt > $1.updatedAt }) }
            .sorted { $0.0 < $1.0 }
    }

    /// Code = default-agent sessions in a repo folder, grouped by folder.
    var codeSessionsByFolder: [(folder: String, sessions: [SessionSummary])] {
        let code = sessions.filter { ($0.agent == nil || $0.agent == "default") && $0.folder != "general" }
        let grouped = Dictionary(grouping: code) { $0.folder }
        return grouped
            .map { ($0.key, $0.value.sorted { $0.updatedAt > $1.updatedAt }) }
            .sorted { $0.0 < $1.0 }
    }

    var chatCount: Int { chatSessions.count }
    var agentsCount: Int { agentSessionsByName.reduce(0) { $0 + $1.sessions.count } }
    var codeCount: Int { codeSessionsByFolder.reduce(0) { $0 + $1.sessions.count } }

    /// 5 most recent across all folders/agents.
    var recentSessions: [SessionSummary] {
        Array(sessions.prefix(5))
    }

    func deleteSession(_ summary: SessionSummary) async {
        errorMessage = nil
        do {
            try await api.deleteSession(id: summary.id)
            if currentSessionId == summary.id { newChat() }
            await refreshSessions()
        } catch {
            errorMessage = "Couldn't delete session: \(error.localizedDescription)"
        }
    }

    func openSession(_ summary: SessionSummary) async {
        errorMessage = nil
        currentSessionId = summary.id
        currentFolder = summary.folder
        messages = []
        do {
            let detail = try await api.session(id: summary.id)
            messages = detail.messages
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let atts = pendingAttachments
        guard (!text.isEmpty || !atts.isEmpty), !isSending else { return }

        isSending = true
        draft = ""
        pendingAttachments = []
        errorMessage = nil

        let previewText = atts.isEmpty
            ? text
            : text + (text.isEmpty ? "" : "\n") + "📎 " + atts.map(\.name).joined(separator: ", ")
        let userMsg = ChatMessage(role: "user", content: previewText, toolCalls: nil)
        messages.append(userMsg)

        do {
            let resp = try await api.chat(
                agent: selectedAgent,
                message: text,
                sessionId: currentSessionId,
                folder: currentFolder,
                model: selectedModel,
                attachments: atts
            )
            currentSessionId = resp.sessionId
            messages = resp.messages
            await refreshSessions()
        } catch {
            errorMessage = error.localizedDescription
        }

        isSending = false
    }
}
