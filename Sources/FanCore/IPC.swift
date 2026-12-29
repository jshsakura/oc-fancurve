import Foundation

/// One JSON line in, one JSON line out, over a Unix socket.
public enum IPC {
    public static let socketPath = "/var/run/fancurve.sock"
    static let limit = 4096

    static func withAddress<T>(_ path: String, _ body: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T {
        var a = sockaddr_un()
        a.sun_family = sa_family_t(AF_UNIX)
        precondition(path.utf8.count < MemoryLayout.size(ofValue: a.sun_path))
        withUnsafeMutableBytes(of: &a.sun_path) { $0.copyBytes(from: path.utf8) }
        return withUnsafePointer(to: &a) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                body($0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }

    static func prepare(_ fd: Int32) {
        var tv = timeval(tv_sec: 2, tv_usec: 0), one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout.size(ofValue: tv)))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout.size(ofValue: tv)))
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, 4)
    }

    static func readLine(_ fd: Int32) -> Data? {
        var out = Data(), buf = [UInt8](repeating: 0, count: 1024)
        while out.count < limit {
            let n = read(fd, &buf, buf.count)
            if n <= 0 { return nil }
            out.append(contentsOf: buf[0..<n])
            if let i = out.firstIndex(of: 10) { return out[..<i] }
        }
        return nil
    }

    static func writeLine(_ fd: Int32, _ d: Data) {
        let line = d + [10]
        line.withUnsafeBytes { _ = write(fd, $0.baseAddress, $0.count) }
    }

    /// Returns nil when the daemon isn't reachable.
    public static func send(_ r: Request, path: String = socketPath) -> Status? {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        prepare(fd)
        guard withAddress(path, { connect(fd, $0, $1) }) == 0,
              let body = try? JSONEncoder().encode(r) else { return nil }
        writeLine(fd, body)
        return readLine(fd).flatMap { try? JSONDecoder().decode(Status.self, from: $0) }
    }

    /// Accept loop; never returns unless setup fails.
    public static func serve(path: String = socketPath, allow: (uid_t) -> Bool,
                             handle: (Request) -> Status) -> String {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        unlink(path)
        guard fd >= 0, withAddress(path, { bind(fd, $0, $1) }) == 0,
              chmod(path, 0o666) == 0, listen(fd, 8) == 0 else {
            return "socket \(path): \(String(cString: strerror(errno)))"
        }
        while true {
            let c = accept(fd, nil, nil)
            if c < 0 { usleep(100_000); continue }
            defer { close(c) }
            prepare(c)
            var uid: uid_t = 0, gid: gid_t = 0
            guard getpeereid(c, &uid, &gid) == 0, allow(uid),
                  let line = readLine(c),
                  let req = try? JSONDecoder().decode(Request.self, from: line),
                  let reply = try? JSONEncoder().encode(handle(req)) else { continue }
            writeLine(c, reply)
        }
    }
}
