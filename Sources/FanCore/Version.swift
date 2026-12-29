/// "v1.2.3" or "1.2.3-4-gabc": compared by the leading numbers only.
public struct Version: Comparable, CustomStringConvertible {
    public let parts: [Int]
    public init?(_ s: String) {
        let core = (s.hasPrefix("v") ? s.dropFirst() : s[...]).split(separator: "-").first ?? ""
        let p = core.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard p.count == 3, !p.contains(nil) else { return nil }
        parts = p.compactMap { $0 }
    }
    public static func < (a: Version, b: Version) -> Bool { a.parts.lexicographicallyPrecedes(b.parts) }
    public var description: String { parts.map(String.init).joined(separator: ".") }
}
