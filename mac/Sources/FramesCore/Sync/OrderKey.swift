import Foundation

/// Order keys for lists that several devices edit at once. Each element of a synced list carries a
/// string that sorts it among the others, so moving an element changes only its own key and two moves
/// made on different devices never mix the list up. The Windows app (order.ts) makes the very same
/// keys; docs/sync.md describes them.
public enum OrderKey {
    static let digits = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
    private static let base = digits.count

    private static func digit(_ c: Character?) -> Int {
        guard let c else { return 0 }
        return digits.firstIndex(of: c) ?? 0
    }

    /// A key strictly between `a` and `b` ("" = before everything, nil = after everything). Keys never end in "0".
    public static func between(_ a: String, _ b: String?) -> String {
        let a = Array(a)
        return String(between(a, b.map(Array.init)))
    }

    private static func between(_ a: [Character], _ b: [Character]?) -> [Character] {
        if let b {
            assert(String(a) < String(b), "order keys out of order")
            var n = 0
            while n < b.count && (n < a.count ? a[n] : "0") == b[n] { n += 1 }
            if n > 0 { return Array(b[..<n]) + between(Array(a.dropFirst(n)), Array(b.dropFirst(n))) }
        }
        let da = digit(a.first)
        let db = b.map { digit($0.first) } ?? base
        if b == nil && !a.isEmpty && da < base - 1 { return [digits[da + 1]] }  // appending: grow slowly
        if db - da > 1 { return [digits[(da + db + 1) / 2]] }
        if let b, b.count > 1 { return [b[0]] }
        return [digits[da]] + between(Array(a.dropFirst()), nil)
    }

    /// `count` increasing keys between `a` and `b`, kept short by splitting the gap in halves.
    public static func spread(_ a: String, _ b: String?, count: Int) -> [String] {
        guard count > 0 else { return [] }
        if b == nil && a.isEmpty {
            // A fresh list: evenly spaced keys of one length.
            var width = 1
            while power(width) - 1 < count * 2 { width += 1 }
            let step = (power(width) - 1) / (count + 1)
            return (1...count).map { trimZeros(base62($0 * step, width: width)) }
        }
        let mid = between(a, b)
        let left = (count - 1) / 2
        return spread(a, mid, count: left) + [mid] + spread(mid, b, count: count - 1 - left)
    }

    private static func power(_ width: Int) -> Int { (0..<width).reduce(1) { r, _ in r * base } }

    private static func base62(_ value: Int, width: Int) -> String {
        var value = value, out: [Character] = []
        for _ in 0..<width {
            out.insert(digits[value % base], at: 0)
            value /= base
        }
        return String(out)
    }

    private static func trimZeros(_ key: String) -> String {
        var key = key
        while key.count > 1 && key.hasSuffix("0") { key.removeLast() }
        return key
    }

    /// Keys for `ids` in this order, keeping every key in `previous` that is still in order (the longest
    /// run of them that already sorts correctly) and making new keys only for the rest.
    public static func assign(_ ids: [String], previous: [String: String]) -> [String] {
        let known = ids.map { previous[$0] }
        let keep = longestIncreasing(known)
        var result: [String?] = ids.indices.map { keep.contains($0) ? known[$0] : nil }
        var i = 0
        while i < ids.count {
            if result[i] != nil { i += 1; continue }
            var j = i
            while j < ids.count && result[j] == nil { j += 1 }
            let keys = spread(i > 0 ? result[i - 1]! : "", j < ids.count ? result[j] : nil, count: j - i)
            for k in i..<j { result[k] = keys[k - i] }
            i = j
        }
        return result.map { $0! }
    }

    /// Indices of the longest strictly increasing run of known keys (earliest one on ties).
    private static func longestIncreasing(_ keys: [String?]) -> Set<Int> {
        var tails: [Int] = []
        var back = Array(repeating: -1, count: keys.count)
        for (i, key) in keys.enumerated() {
            guard let key else { continue }
            var lo = 0, hi = tails.count
            while lo < hi {
                let m = (lo + hi) / 2
                if keys[tails[m]]! < key { lo = m + 1 } else { hi = m }
            }
            back[i] = lo > 0 ? tails[lo - 1] : -1
            if lo == tails.count { tails.append(i) } else { tails[lo] = i }
        }
        var out: Set<Int> = []
        var at = tails.last ?? -1
        while at >= 0 { out.insert(at); at = back[at] }
        return out
    }
}
