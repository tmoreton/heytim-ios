import Foundation

enum TimAPIError: LocalizedError {
    case badURL
    case http(Int, String)
    case decoding(String)
    case offline(String)

    var errorDescription: String? {
        switch self {
        case .badURL: return "Bad URL"
        case .http(let code, let body): return "HTTP \(code): \(body)"
        case .decoding(let msg): return "Decoding error: \(msg)"
        case .offline(let msg): return "Can't reach tim server: \(msg)"
        }
    }
}

struct TimAPI {
    /// Resolves the current server URL at call time so settings changes take
    /// effect without re-creating the API client.
    var baseURLProvider: () -> URL

    static let `default` = TimAPI(baseURLProvider: { ServerSettings.shared.baseURL })

    var baseURL: URL { baseURLProvider() }

    private func request(_ path: String, method: String = "GET", body: Data? = nil) -> URLRequest {
        let base = baseURL.absoluteString.hasSuffix("/") ? baseURL.absoluteString : baseURL.absoluteString + "/"
        let url = URL(string: path, relativeTo: URL(string: base)!)!.absoluteURL
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 120
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return req
    }

    /// Fire a request and ignore the body; throws on non-2xx.
    private func sendNoContent(_ req: URLRequest) async throws {
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw TimAPIError.offline(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw TimAPIError.offline("no response")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw TimAPIError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
    }

    private func send<T: Decodable>(_ req: URLRequest, as: T.Type) async throws -> T {
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw TimAPIError.offline(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw TimAPIError.offline("no response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw TimAPIError.http(http.statusCode, body)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw TimAPIError.decoding(String(describing: error))
        }
    }

    func health() async throws -> Bool {
        struct Health: Codable { let status: String }
        let h: Health = try await send(request("health"), as: Health.self)
        return h.status == "ok"
    }

    func sessionsGrouped() async throws -> [String: [SessionSummary]] {
        let resp: SessionGroupedResponse = try await send(
            request("sessions?group=folder"),
            as: SessionGroupedResponse.self
        )
        return resp.sessionsByFolder
    }

    func session(id: String) async throws -> SessionDetail {
        try await send(request("sessions/\(id)"), as: SessionDetail.self)
    }

    func deleteSession(id: String) async throws {
        try await sendNoContent(request("sessions/\(id)", method: "DELETE"))
    }

    func agents() async throws -> [Agent] {
        let resp: AgentListResponse = try await send(request("agents"), as: AgentListResponse.self)
        return resp.agents
    }

    func models() async throws -> ModelCatalogResponse {
        try await send(request("models"), as: ModelCatalogResponse.self)
    }

    func chat(
        agent: String,
        message: String,
        sessionId: String? = nil,
        folder: String? = nil,
        model: String? = nil,
        attachments: [PendingAttachment] = []
    ) async throws -> ChatResponse {
        var payload: [String: Any] = ["agent": agent, "message": message]
        if let sessionId { payload["sessionId"] = sessionId }
        if let folder { payload["folder"] = folder }
        if let model { payload["model"] = model }
        if !attachments.isEmpty {
            payload["attachments"] = attachments.map { att in
                [
                    "name": att.name,
                    "mime": att.mime,
                    "data": att.data.base64EncodedString(),
                ]
            }
        }
        let body = try JSONSerialization.data(withJSONObject: payload)
        return try await send(request("chat", method: "POST", body: body), as: ChatResponse.self)
    }
}
