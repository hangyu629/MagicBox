import Foundation

struct DiffRow: Equatable, Sendable {
    enum Kind: Sendable { case same, changed, removed, added }
    let left, right: Int?
    let kind: Kind
}

struct DiffResult: Equatable, Sendable {
    var rows: [DiffRow] = []
    /// 连续差异行在 rows 中的范围。
    var hunks: [Range<Int>] = []
    var added = 0, removed = 0, changed = 0
    /// 差异太大，没有逐行匹配。
    var truncated = false
}

/// 按行对比。逐字节比较，不做 Unicode 归一化。
enum DiffEngine {
    /// 两侧待匹配行数之积超过它就不再逐行匹配。
    private static let costLimit = 25_000_000
    private static let inlineLimit = 3_000

    static func compare(_ left: String, _ right: String, ignoreWhitespace: Bool) -> DiffResult {
        func keys(_ text: String) -> [[UInt8]] {
            // 按字节切行：String 把 \r\n 当成一个字符
            if text.isEmpty { return [] }
            return text.utf8.split(separator: 0x0A, omittingEmptySubsequences: false).map { line in
                var bytes = Array(line)
                if bytes.last == 0x0D { bytes.removeLast() }
                guard ignoreWhitespace else { return bytes }
                let blank: (UInt8) -> Bool = { $0 == 0x20 || $0 == 0x09 }
                return Array(bytes.drop(while: blank).reversed().drop(while: blank).reversed())
            }
        }
        let a = keys(left), b = keys(right)
        var prefix = 0
        while prefix < a.count, prefix < b.count, a[prefix] == b[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < a.count - prefix, suffix < b.count - prefix, a[a.count - 1 - suffix] == b[b.count - 1 - suffix] {
            suffix += 1
        }
        let midA = Array(a[prefix..<a.count - suffix]), midB = Array(b[prefix..<b.count - suffix])

        var result = DiffResult()
        var removed = Set<Int>(), inserted = Set<Int>()
        if midA.count * midB.count > costLimit {
            result.truncated = true
            removed = Set(0..<midA.count)
            inserted = Set(0..<midB.count)
        } else {
            for change in midB.difference(from: midA) {
                switch change {
                case .remove(let offset, _, _): removed.insert(offset)
                case .insert(let offset, _, _): inserted.insert(offset)
                }
            }
        }

        func append(_ l: Int?, _ r: Int?, _ kind: DiffRow.Kind) {
            result.rows.append(DiffRow(left: l, right: r, kind: kind))
        }
        for k in 0..<prefix { append(k, k, .same) }
        var i = 0, j = 0
        while i < midA.count || j < midB.count {
            var gone: [Int] = [], new: [Int] = []
            while i < midA.count, removed.contains(i) { gone.append(prefix + i); i += 1 }
            while j < midB.count, inserted.contains(j) { new.append(prefix + j); j += 1 }
            if gone.isEmpty, new.isEmpty {
                append(prefix + i, prefix + j, .same)
                i += 1
                j += 1
                continue
            }
            // 成对的删除和插入算作“修改”
            for k in 0..<max(gone.count, new.count) {
                let l = k < gone.count ? gone[k] : nil, r = k < new.count ? new[k] : nil
                if l != nil, r != nil { result.changed += 1; append(l, r, .changed) }
                else if l != nil { result.removed += 1; append(l, nil, .removed) }
                else { result.added += 1; append(nil, r, .added) }
            }
        }
        for k in 0..<suffix { append(a.count - suffix + k, b.count - suffix + k, .same) }

        var start: Int?
        for (n, row) in result.rows.enumerated() {
            if row.kind != .same {
                if start == nil { start = n }
            } else if let from = start {
                result.hunks.append(from..<n)
                start = nil
            }
        }
        if let start { result.hunks.append(start..<result.rows.count) }
        return result
    }

    /// 一对改动行里不同字符的范围（UTF-16）。
    static func inline(_ left: String, _ right: String) -> (left: [Range<Int>], right: [Range<Int>]) {
        let a = left.map { Array(String($0).utf8) }, b = right.map { Array(String($0).utf8) }
        var removed = Set<Int>(), inserted = Set<Int>()
        if max(a.count, b.count) > inlineLimit {
            var prefix = 0
            while prefix < a.count, prefix < b.count, a[prefix] == b[prefix] { prefix += 1 }
            var suffix = 0
            while suffix < min(a.count, b.count) - prefix, a[a.count - 1 - suffix] == b[b.count - 1 - suffix] { suffix += 1 }
            removed = Set(prefix..<a.count - suffix)
            inserted = Set(prefix..<b.count - suffix)
        } else {
            for change in b.difference(from: a) {
                switch change {
                case .remove(let offset, _, _): removed.insert(offset)
                case .insert(let offset, _, _): inserted.insert(offset)
                }
            }
        }
        func ranges(_ text: String, _ marked: Set<Int>) -> [Range<Int>] {
            var out: [Range<Int>] = []
            var offset = 0
            for (n, character) in text.enumerated() {
                let length = character.utf16.count
                if marked.contains(n) {
                    if let last = out.last, last.upperBound == offset {
                        out[out.count - 1] = last.lowerBound..<offset + length
                    } else {
                        out.append(offset..<offset + length)
                    }
                }
                offset += length
            }
            return out
        }
        return (ranges(left, removed), ranges(right, inserted))
    }
}
