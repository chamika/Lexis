import Foundation

struct DiffSegment: Equatable, Sendable {
    enum Kind: Sendable { case equal, insert, delete }
    let kind: Kind
    let text: String
}

/// Word-level diff. Text is split into words, whitespace runs, and single punctuation marks,
/// so "teh," → "the," highlights only the word and a changed space still shows up.
enum WordDiff {
    static func tokenize(_ text: String) -> [String] {
        enum Class { case word, space, other }
        func cls(_ c: Character) -> Class {
            if c.isWhitespace { return .space }
            if c.isLetter || c.isNumber || c == "'" || c == "’" || c == "_" { return .word }
            return .other
        }
        var tokens: [String] = []
        var current = ""
        var currentClass: Class?
        for c in text {
            let k = cls(c)
            if k == .other {
                if !current.isEmpty { tokens.append(current); current = "" }
                tokens.append(String(c))
                currentClass = nil
            } else if k == currentClass {
                current.append(c)
            } else {
                if !current.isEmpty { tokens.append(current) }
                current = String(c)
                currentClass = k
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }

    static func diff(_ old: String, _ new: String) -> [DiffSegment] {
        let a = tokenize(old)
        let b = tokenize(new)
        let changes = b.difference(from: a)
        var removed = Set<Int>()
        var inserted = Set<Int>()
        for change in changes {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }

        var raw: [DiffSegment] = []
        var i = 0, j = 0
        while i < a.count || j < b.count {
            if i < a.count, removed.contains(i) {
                raw.append(.init(kind: .delete, text: a[i])); i += 1
            } else if j < b.count, inserted.contains(j) {
                raw.append(.init(kind: .insert, text: b[j])); j += 1
            } else {
                // Both sides agree here.
                raw.append(.init(kind: .equal, text: a[i])); i += 1; j += 1
            }
        }
        return tidy(raw)
    }

    /// Merges adjacent segments of the same kind and, within each run of changes,
    /// puts all deletions before all insertions ("~~teh~~the").
    static func tidy(_ s: [DiffSegment]) -> [DiffSegment] {
        var out: [DiffSegment] = []
        var del = "", ins = ""
        func flush() {
            if !del.isEmpty { out.append(.init(kind: .delete, text: del)) }
            if !ins.isEmpty { out.append(.init(kind: .insert, text: ins)) }
            del = ""; ins = ""
        }
        for seg in s {
            switch seg.kind {
            case .delete: del += seg.text
            case .insert: ins += seg.text
            case .equal:
                flush()
                if let last = out.last, last.kind == .equal {
                    out[out.count - 1] = .init(kind: .equal, text: last.text + seg.text)
                } else {
                    out.append(seg)
                }
            }
        }
        flush()
        return out
    }

    static func changeCount(_ segments: [DiffSegment]) -> Int {
        // Count hunks: a delete immediately followed by an insert is one change.
        var count = 0
        var prev: DiffSegment.Kind = .equal
        for seg in segments {
            if seg.kind == .delete || (seg.kind == .insert && prev != .delete) { count += 1 }
            prev = seg.kind
        }
        return count
    }
}
