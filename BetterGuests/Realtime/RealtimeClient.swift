import Foundation
import Observation

@MainActor
@Observable
final class RealtimeClient {
    private(set) var isConnected = false

    @ObservationIgnored private var listeners: [UUID: AsyncStream<RealtimeEvent>.Continuation] = [:]
    @ObservationIgnored private var api: MemberAPI?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var socket: URLSessionWebSocketTask?
    @ObservationIgnored private var attempts = 0

    private static let readyTimeout = Duration.seconds(15)
    private static let idleGrace = Duration.seconds(1)

    nonisolated static func socketURL(for base: URL) -> URL? {
        var components = URLComponents(url: base.appending(path: "api/v1/realtime"), resolvingAgainstBaseURL: false)
        components?.scheme = base.scheme == "http" ? "ws" : "wss"
        return components?.url
    }

    func events(_ api: MemberAPI) -> AsyncStream<RealtimeEvent> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: RealtimeEvent.self)
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.remove(id) }
        }
        self.api = api
        if api.isSample {
            isConnected = !LaunchOptions.flag("reconnecting")
        } else {
            start()
        }
        return stream
    }

    @discardableResult
    func send(_ frame: RealtimeFrame) -> Bool {
        guard isConnected, let socket else { return false }
        socket.send(.string(frame.text)) { _ in }
        return true
    }

    func suspend() {
        loop?.cancel()
        loop = nil
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        if api?.isSample != true { isConnected = false }
    }

    func resume() {
        attempts = 0
        if api?.isSample != true { start() }
    }

    func reset() {
        suspend()
        api = nil
        isConnected = false
    }

    private func remove(_ id: UUID) {
        listeners[id] = nil
        guard listeners.isEmpty else { return }
        Task {
            try? await Task.sleep(for: Self.idleGrace)
            if listeners.isEmpty { suspend() }
        }
    }

    private func start() {
        guard loop == nil, !listeners.isEmpty, let api, case .remote(let base) = api.client.source,
              let url = Self.socketURL(for: base) else { return }
        let urlSession = api.client.urlSession
        loop = Task {
            while !Task.isCancelled, !listeners.isEmpty {
                await connect(url, session: urlSession, provider: api.session)
                if Task.isCancelled { return }
                isConnected = false
                let delay = Backoff.seconds(attempt: attempts, roll: .random(in: 0...1))
                attempts += 1
                try? await Task.sleep(for: .seconds(delay))
            }
            if !Task.isCancelled { loop = nil }
        }
    }

    private func connect(_ url: URL, session: URLSession, provider: any SessionProvider) async {
        guard let token = await provider.token(), !Task.isCancelled else { return }
        let opened = session.webSocketTask(with: url)
        socket = opened
        opened.resume()
        let watchdog = Task {
            try? await Task.sleep(for: Self.readyTimeout)
            if !Task.isCancelled, socket === opened, !isConnected { opened.cancel() }
        }
        defer {
            watchdog.cancel()
            if socket === opened { socket = nil }
            opened.cancel()
        }
        do {
            try await opened.send(.string(RealtimeFrame.auth(token: token).text))
            while !Task.isCancelled {
                let received = try await opened.receive()
                guard socket === opened, case .string(let text) = received,
                      let event = RealtimeEvent.parse(Data(text.utf8)) else { continue }
                if event == .ready {
                    watchdog.cancel()
                    attempts = 0
                    isConnected = true
                }
                for listener in listeners.values { listener.yield(event) }
            }
        } catch {
            return
        }
    }
}
