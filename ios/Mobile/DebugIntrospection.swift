#if DEBUG && targetEnvironment(simulator)
import Foundation
import InventoryCore
import InventoryIntrospection
import Network

@MainActor
enum DebugIntrospection {
    private static let limit = 65_536

    static func start(app: InventoryApp) -> NWListener? {
        do {
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: 7331)
            parameters.allowLocalEndpointReuse = true
            let listener = try NWListener(using: parameters)
            let reply = app.introspectionReply()
            listener.stateUpdateHandler = { state in
                if case .failed(let error) = state {
                    NSLog("Reflex debug listener failed: %@", String(describing: error))
                }
            }
            listener.newConnectionHandler = { connection in
                Task { @MainActor in
                    connection.start(queue: .main)
                    read(connection, buffer: Data(), reply: reply)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 5) { connection.cancel() }
                }
            }
            listener.start(queue: .main)
            return listener
        } catch {
            NSLog("Reflex debug listener failed: %@", String(describing: error))
            return nil
        }
    }

    private static func read(
        _ connection: NWConnection, buffer: Data, reply: @escaping @MainActor (Data) -> Data
    ) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4_096) { data, _, complete, error in
            Task { @MainActor in
                guard error == nil, let data else {
                    connection.cancel()
                    return
                }
                if let newline = data.firstIndex(of: 0x0A), buffer.count + newline < limit {
                    let response = reply(buffer + data[..<newline]) + Data([0x0A])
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
