import Foundation

public enum FanMode: String, Codable, CaseIterable, Sendable {
    case auto, quiet, balanced, cool, max

    /// (°C, share of the fan's min...max range)
    public var curve: [(Double, Double)]? {
        switch self {
        case .auto: return nil
        case .quiet: return [(60, 0), (75, 0.25), (85, 0.6), (93, 1)]
        case .balanced: return [(50, 0), (60, 0.2), (70, 0.45), (80, 0.75), (88, 1)]
        case .cool: return [(45, 0.1), (55, 0.3), (65, 0.55), (75, 0.8), (83, 1)]
        case .max: return [(0, 1)]
        }
    }

    public func level(at t: Double) -> Double? {
        guard let c = curve else { return nil }
        if t <= c[0].0 { return c[0].1 }
        for (a, b) in zip(c, c.dropFirst()) where t <= b.0 {
            return a.1 + (b.1 - a.1) * (t - a.0) / (b.0 - a.0)
        }
        return c[c.count - 1].1
    }
}

/// Turns a jumpy die temperature into fan movement you don't notice. Call once a second.
///  1. drop 1-2s spikes (median of 5), then smooth (faster up than down)
///  2. ignore dips smaller than `band`, so it doesn't hunt around a steady load
///  3. ease towards the curve with a speed limit: brisk up, slow down
/// A genuinely hot die (`urgent`) skips the gentle ramp.
public struct Governor {
    static let band = 3.0, urgent = 92.0
    private var recent: [Double] = []
    private var smoothed: Double?
    private var held: Double?
    public private(set) var level: Double?
    public init() {}

    /// `current` is the level the fan is at now, so taking over doesn't make it jump.
    public mutating func step(temperature raw: Double, mode: FanMode, current: Double = 0) -> Double? {
        recent = recent.suffix(4) + [raw]
        let t = recent.sorted()[(recent.count - 1) / 2]
        let s = smoothed.map { $0 + (t - $0) * (t > $0 ? 0.2 : 0.08) } ?? t
        smoothed = s
        let h = min(max(held ?? s, s), s + Self.band)
        held = h
        guard let want = mode.level(at: t >= Self.urgent ? max(t, h) : h) else { level = nil; return nil }
        let now = level ?? min(max(current, 0), 1)
        let up = t >= Self.urgent || mode == .max ? 0.12 : 0.03
        let next = now + min(max((want - now) * 0.3, -0.01), up)
        level = abs(want - next) < 0.002 ? want : next
        return level
    }
}

public struct Status: Codable, Sendable {
    public var ok = true
    public var error: String?
    public var mode: FanMode
    public var temperature: Double?
    public var rpm: [Double]
    public var target: Double?
    public init(mode: FanMode, temperature: Double?, rpm: [Double], target: Double?, error: String? = nil) {
        self.mode = mode; self.temperature = temperature; self.rpm = rpm; self.target = target
        self.error = error; ok = error == nil
    }
}

/// The only things a client can ask the root daemon for. No mode means "just tell me the status".
public struct Request: Codable, Sendable {
    public var mode: FanMode?
    /// The app is quitting: hand the fans back now.
    public var release: Bool?
    public init(mode: FanMode? = nil, release: Bool? = nil) {
        self.mode = mode; self.release = release
    }
}
