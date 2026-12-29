import CSMC
import Foundation

public struct SMCError: Error, CustomStringConvertible {
    public let key: String, code: Int32
    public var description: String { "SMC \(key): 0x\(String(UInt32(bitPattern: code), radix: 16))" }
}

/// Not thread-safe: use one instance per queue.
public final class SMC {
    private var conn: io_connect_t = 0
    private var infos: [String: smc_info_t] = [:]

    public init() throws {
        let kr = smc_open(&conn)
        if kr != 0 { throw SMCError(key: "open", code: kr) }
    }
    deinit { smc_close(conn) }

    static func code(_ k: String) -> UInt32 { k.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
    static func name(_ c: UInt32) -> String {
        String(decoding: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: c >> $0) }, as: UTF8.self)
    }

    private func info(_ key: String) throws -> smc_info_t {
        if let i = infos[key] { return i }
        var i = smc_info_t()
        let r = smc_info(conn, Self.code(key), &i)
        if r != 0 { throw SMCError(key: key, code: r) }
        infos[key] = i
        return i
    }

    private func bytes(_ key: String) throws -> [UInt8] {
        var i = try info(key)
        var buf = [UInt8](repeating: 0, count: 32)
        let r = smc_read(conn, Self.code(key), &i, &buf)
        if r != 0 { throw SMCError(key: key, code: r) }
        return buf
    }

    private func write(_ key: String, _ value: [UInt8], type: String) throws {
        var i = try info(key)
        // Never write a key whose layout differs from the one we were built for.
        guard Self.name(i.type) == type, Int(i.size) == value.count else {
            throw SMCError(key: key, code: -1)
        }
        let r = smc_write(conn, Self.code(key), &i, value + [UInt8](repeating: 0, count: 32 - value.count))
        if r != 0 { throw SMCError(key: key, code: r) }
    }

    public func float(_ key: String) throws -> Double {
        guard Self.name(try info(key).type) == "flt " else { throw SMCError(key: key, code: -1) }
        let b = try bytes(key)
        return Double(b.withUnsafeBytes { $0.loadUnaligned(as: Float.self) })
    }
    public func byte(_ key: String) throws -> UInt8 { try bytes(key)[0] }

    public func setFloat(_ key: String, _ v: Double) throws {
        try write(key, withUnsafeBytes(of: Float(v)) { Array($0) }, type: "flt ")
    }
    public func setByte(_ key: String, _ v: UInt8) throws { try write(key, [v], type: "ui8 ") }

    public func allKeys() throws -> [String] {
        let n = try bytes("#KEY").prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        return (0..<n).compactMap { i in
            var k: UInt32 = 0
            return smc_key_at(conn, i, &k) == 0 ? Self.name(k) : nil
        }
    }
}

/// Fans and the die temperature that drives the curve.
public final class Hardware {
    public let smc: SMC
    public let fanCount: Int
    public let sensors: [String]

    public init() throws {
        smc = try SMC()
        fanCount = Int(try smc.byte("FNum"))
        // On this SMC each die sensor group has a/b/x/z variants; x tracks the group's
        // peak and z adds a safety offset (inferred from live values, not documented).
        let die = try smc.allKeys().filter { $0.hasPrefix("Tp") || $0.hasPrefix("Tc") }
        let peaks = die.filter { $0.hasSuffix("x") }
        sensors = peaks.isEmpty ? die : peaks
    }

    /// Hottest plausible die sensor, or nil when none can be read.
    public func temperature() -> Double? {
        sensors.compactMap { try? smc.float($0) }.filter { $0 > 10 && $0 < 125 }.max()
    }
    public func rpm(_ f: Int) -> Double? { try? smc.float("F\(f)Ac") }
    public func range(_ f: Int) throws -> ClosedRange<Double> {
        let lo = try smc.float("F\(f)Mn"), hi = try smc.float("F\(f)Mx")
        guard lo >= 0, hi > lo, hi < 15000 else { throw SMCError(key: "F\(f)Mx", code: -1) }
        return lo...hi
    }
    public func isManual(_ f: Int) throws -> Bool { try smc.byte("F\(f)Md") == 1 }
    public func setManual(_ f: Int, _ on: Bool) throws { try smc.setByte("F\(f)Md", on ? 1 : 0) }
    public func setTarget(_ f: Int, rpm: Double) throws {
        let r = try range(f)
        try smc.setFloat("F\(f)Tg", min(max(rpm, r.lowerBound), r.upperBound))
    }
}
