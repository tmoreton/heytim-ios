import Foundation
import Combine
import UIKit

/// Manages a WebSocket connection for streaming chat responses.
///
/// Protocol (server at /ws):
///   → connect with ?agent=&session=&folder=
///   ← {type: "connected", sessionId, agent, folder}
///   → {type: "message", content: "<user text>"}
///   ← {type: "token", content: "<chunk>"} (repeated)
///   ← {type: "done"} or {type: "error", error}
@MainActor
final class WebSocketChat: ObservableObject {
    @Published var isConnected = false
    @Published var lastError: String? = nil

    private var webSocketTask: URLSessionWebSocketTask?
    private var messageHandler: ((StreamingChatMessage) -> Void)?
    private var completionHandler: (() -> Void)?
    private var pendingUserMessage: String?
    private var wasConnectedBeforeBackground = false

    nonisolated init() {}

    // No deinit cleanup needed: NotificationCenter.addObserver(_:selector:name:object:)
    // stores observers as zeroing weak references on iOS 9+, and the webSocket
    // task is released (and cancelled by URLSession) when this instance deallocates.

    /// Connect to the WebSocket endpoint and stream a single turn.
    func connect(
        baseURL: URL,
        agent: String,
        message: String,
        sessionId: String? = nil,
        folder: String? = nil,
        onMessage: @escaping (StreamingChatMessage) -> Void,
        onComplete: @escaping () -> Void
    ) {
        disconnect()
        setupLifecycleObservers()

        messageHandler = onMessage
        completionHandler = onComplete
        pendingUserMessage = message
        lastError = nil

        let wsURL = websocketURL(from: baseURL)
        var components = URLComponents(url: wsURL, resolvingAgainstBaseURL: true)!
        components.path = "/ws"

        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "agent", value: agent)
        ]
        if let sessionId {
            queryItems.append(URLQueryItem(name: "session", value: sessionId))
        }
        if let folder {
            queryItems.append(URLQueryItem(name: "folder", value: folder))
        }
        components.queryItems = queryItems

        guard let url = components.url else {
            lastError = "Invalid WebSocket URL"
            onComplete()
            return
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 120

        let session = URLSession(configuration: .default)
        webSocketTask = session.webSocketTask(with: request)

        listenForMessages()
        webSocketTask?.resume()
        isConnected = true
    }

    /// Send the user's message as a WebSocket frame. Called after the server
    /// emits the `connected` event so we know the agent is ready.
    private func sendUserMessage(_ text: String) {
        let payload: [String: Any] = ["type": "message", "content": text]
        do {
            let data = try JSONSerialization.data(withJSONObject: payload)
            guard let string = String(data: data, encoding: .utf8) else { return }
            webSocketTask?.send(.string(string)) { [weak self] error in
                guard let error else { return }
                Task { @MainActor [weak self] in
                    self?.lastError = "Failed to send message: \(error.localizedDescription)"
                    self?.completionHandler?()
                    self?.disconnect()
                }
            }
        } catch {
            lastError = "Failed to encode message: \(error.localizedDescription)"
            completionHandler?()
            disconnect()
        }
    }

    private func setupLifecycleObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWillResignActive),
            name: UIApplication.willResignActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    private func removeLifecycleObservers() {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func handleWillResignActive() {
        wasConnectedBeforeBackground = isConnected
    }

    @objc private func handleDidBecomeActive() {
        if wasConnectedBeforeBackground && !isConnected {
            completionHandler?()
        }
        wasConnectedBeforeBackground = false
    }

    private func listenForMessages() {
        webSocketTask?.receive { [weak self] result in
            Task { @MainActor [weak self] in
                self?.handleReceiveResult(result)
            }
        }
    }

    func disconnect() {
        webSocketTask?.cancel(with: .normalClosure, reason: nil)
        webSocketTask = nil
        isConnected = false
        messageHandler = nil
        completionHandler = nil
        pendingUserMessage = nil
    }

    private func websocketURL(from url: URL) -> URL {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: true)!
        switch components.scheme?.lowercased() {
        case "https":
            components.scheme = "wss"
        case "http", nil:
            components.scheme = "ws"
        default:
            break
        }
        return components.url!
    }

    private func handleReceiveResult(_ result: Result<URLSessionWebSocketTask.Message, Error>) {
        switch result {
        case .success(let message):
            switch message {
            case .string(let text):
                handleTextMessage(text)
            case .data(let data):
                if let text = String(data: data, encoding: .utf8) {
                    handleTextMessage(text)
                }
            @unknown default:
                break
            }
            listenForMessages()

        case .failure(let error):
            lastError = error.localizedDescription
            isConnected = false
            completionHandler?()
        }
    }

    private func handleTextMessage(_ text: String) {
        guard let data = text.data(using: .utf8) else { return }

        do {
            let msg = try JSONDecoder().decode(StreamingChatMessage.self, from: data)
            messageHandler?(msg)

            switch msg.type {
            case .connected:
                if let pending = pendingUserMessage {
                    pendingUserMessage = nil
                    sendUserMessage(pending)
                }
            case .done, .error:
                isConnected = false
                completionHandler?()
                webSocketTask?.cancel(with: .normalClosure, reason: nil)
            case .token:
                break
            }
        } catch {
            print("Failed to decode streaming message: \(error) — raw: \(text)")
        }
    }
}

/// A message received during streaming chat. Mirrors the server protocol.
struct StreamingChatMessage: Codable {
    enum MessageType: String, Codable {
        case connected
        case token
        case done
        case error
    }

    let type: MessageType
    let content: String?
    let sessionId: String?
    let agent: String?
    let folder: String?
    let error: String?

    init(
        type: MessageType,
        content: String? = nil,
        sessionId: String? = nil,
        agent: String? = nil,
        folder: String? = nil,
        error: String? = nil
    ) {
        self.type = type
        self.content = content
        self.sessionId = sessionId
        self.agent = agent
        self.folder = folder
        self.error = error
    }
}
