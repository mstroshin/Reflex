#if DEBUG
import Foundation
import Network

/// Debug builds only. Answers one NDJSON request per loopback TCP connection, on the main actor.
@MainActor
final class DebugServer {
    private static let limit = 65_536

    private let listener: NWListener

    init?(port: UInt16, reply: @escaping @MainActor (String) -> String) {
        do {
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
            parameters.allowLocalEndpointReuse = true
            listener = try NWListener(using: parameters)
        } catch {
            NSLog("Reflex debug server failed: %@", String(describing: error))
            return nil
        }
        listener.stateUpdateHandler = { state in
            if case .failed(let error) = state {
                NSLog("Reflex debug server failed: %@", String(describing: error))
            }
        }
        listener.newConnectionHandler = { connection in
            MainActor.assumeIsolated {
                connection.start(queue: .main)
                Self.read(connection, buffer: Data(), reply: reply)
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) { connection.cancel() }
            }
        }
        listener.start(queue: .main)
    }

    private static func read(_ connection: NWConnection, buffer: Data, reply: @escaping @MainActor (String) -> String) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4_096) { data, _, complete, error in
            MainActor.assumeIsolated {
                guard error == nil, let data else {
                    connection.cancel()
                    return
                }
                if let newline = data.firstIndex(of: 0x0A), buffer.count + newline - data.startIndex < limit {
                    let request = String(decoding: buffer + data[..<newline], as: UTF8.self)
                    let response = Data((reply(request) + "\n").utf8)
                    connection.send(content: response, completion: .contentProcessed { _ in connection.cancel() })
                } else if !complete, buffer.count + data.count < limit {
                    read(connection, buffer: buffer + data, reply: reply)
                } else {
                    connection.cancel()
                }
            }
        }
    }
}
#endif
