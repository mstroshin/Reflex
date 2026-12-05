#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Darwin)
import Darwin
#elseif os(Windows)
import WinSDK
#endif
import Dispatch
import Synchronization

/// Accepts one NDJSON request per loopback TCP connection and answers it on the main actor.
///
/// A background thread blocks on the socket. Each request line hops to the main actor through
/// Swift concurrency, so the UI toolkit sees the change on its own thread.
public final class DebugServer: Sendable {
    private static let limit = 65_536

    private let listener: Socket

    private init(listener: Socket) {
        self.listener = listener
    }

    public static func start(port: UInt16, reply: @escaping @MainActor (String) -> String) throws(DebugServerError) -> DebugServer {
        let listener = try Socket.listen(port: port)
        let server = DebugServer(listener: listener)
        // A dedicated serial queue: the loop blocks in accept and recv for the life of the app.
        DispatchQueue(label: "reflex.debug-server").async { server.acceptLoop(reply: reply) }
        return server
    }

    private func acceptLoop(reply: @escaping @MainActor (String) -> String) {
        while let client = listener.accept() {
            defer { client.close() }
            client.setTimeout(seconds: 5)
            guard let line = client.readLine(limit: Self.limit) else { continue }
            guard let response = Self.onMainActor(line, reply: reply) else { continue }
            client.write(response + "\n")
        }
    }

    private static func onMainActor(_ line: String, reply: @escaping @MainActor (String) -> String) -> String? {
        let result = Mutex<String?>(nil)
        let done = DispatchSemaphore(value: 0)
        Task { @MainActor in
            let response = reply(line)
            result.withLock { $0 = response }
            done.signal()
        }
        guard done.wait(timeout: .now() + 5) == .success else { return nil }
        return result.withLock { $0 }
    }
}

public struct DebugServerError: Error, CustomStringConvertible {
    public let description: String
}

/// The few socket calls the server needs, over POSIX sockets or Winsock.
private struct Socket: Sendable {
    #if os(Windows)
    typealias Handle = SOCKET
    #else
    typealias Handle = Int32
    #endif

    let handle: Handle

    static func listen(port: UInt16) throws(DebugServerError) -> Socket {
        #if os(Windows)
        var data = WSADATA()
        guard WSAStartup(0x0202, &data) == 0 else { throw DebugServerError(description: "WSAStartup failed") }
        let handle = WinSDK.socket(AF_INET, Int32(SOCK_STREAM), Int32(IPPROTO_TCP.rawValue))
        guard handle != INVALID_SOCKET else { throw DebugServerError(description: "socket failed") }
        #else
        #if canImport(Glibc)
        let handle = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #else
        let handle = socket(AF_INET, SOCK_STREAM, 0)
        #endif
        guard handle >= 0 else { throw DebugServerError(description: "socket failed") }
        var reuse: Int32 = 1
        setsockopt(handle, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
        #endif

        var address = sockaddr_in()
        address.sin_port = port.bigEndian
        #if os(Windows)
        address.sin_family = ADDRESS_FAMILY(AF_INET)
        address.sin_addr.S_un.S_addr = UInt32(0x7F00_0001).bigEndian
        #else
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = UInt32(0x7F00_0001).bigEndian
        #endif
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(handle, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        let listener = Socket(handle: handle)
        guard bound == 0, socketListen(handle, 8) == 0 else {
            listener.close()
            throw DebugServerError(description: "Could not listen on 127.0.0.1:\(port)")
        }
        return listener
    }

    func accept() -> Socket? {
        #if os(Windows)
        let client = WinSDK.accept(handle, nil, nil)
        return client == INVALID_SOCKET ? nil : Socket(handle: client)
        #else
        let client = socketAccept(handle)
        return client < 0 ? nil : Socket(handle: client)
        #endif
    }

    func setTimeout(seconds: Int) {
        #if os(Windows)
        var milliseconds = DWORD(seconds * 1000)
        _ = withUnsafeBytes(of: &milliseconds) { bytes in
            setsockopt(handle, SOL_SOCKET, SO_RCVTIMEO, bytes.baseAddress!.assumingMemoryBound(to: CChar.self), Int32(bytes.count))
        }
        #else
        var timeout = timeval(tv_sec: seconds, tv_usec: 0)
        setsockopt(handle, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        #endif
    }

    func readLine(limit: Int) -> String? {
        var line: [UInt8] = []
        var buffer = [UInt8](repeating: 0, count: 4096)
        while line.count < limit {
            let count = buffer.withUnsafeMutableBytes { bytes in
                #if os(Windows)
                Int(recv(handle, bytes.baseAddress!.assumingMemoryBound(to: CChar.self), Int32(bytes.count), 0))
                #else
                recv(handle, bytes.baseAddress!, bytes.count, 0)
                #endif
            }
            guard count > 0 else { return nil }
            if let newline = buffer[..<count].firstIndex(of: 0x0A) {
                line += buffer[..<newline]
                return line.count < limit ? String(decoding: line, as: UTF8.self) : nil
            }
            line += buffer[..<count]
        }
        return nil
    }

    func write(_ text: String) {
        var bytes = Array(text.utf8)[...]
        while !bytes.isEmpty {
            let sent = bytes.withUnsafeBytes { pointer in
                #if os(Windows)
                Int(send(handle, pointer.baseAddress!.assumingMemoryBound(to: CChar.self), Int32(pointer.count), 0))
                #else
                send(handle, pointer.baseAddress!, pointer.count, 0)
                #endif
            }
            guard sent > 0 else { return }
            bytes = bytes.dropFirst(sent)
        }
    }

    func close() {
        #if os(Windows)
        closesocket(handle)
        #else
        socketClose(handle)
        #endif
    }
}

// File-scope wrappers: inside `Socket`, these names would resolve to its own methods.
#if os(Windows)
private func socketListen(_ handle: SOCKET, _ backlog: Int32) -> Int32 { listen(handle, backlog) }
#else
private func socketListen(_ handle: Int32, _ backlog: Int32) -> Int32 { listen(handle, backlog) }
private func socketAccept(_ handle: Int32) -> Int32 { accept(handle, nil, nil) }
private func socketClose(_ handle: Int32) { _ = close(handle) }
#endif
