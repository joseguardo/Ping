import Foundation

/// Markdown por bloques. Lo de dentro de cada línea (negrita, enlaces…) lo interpreta AttributedString.
public indirect enum Block: Equatable {
    case heading(Int, String), para(String), item(depth: Int, marker: String, text: String)
    case code(String), quote([Block]), table([String], [[String]]), rule
}

public enum Markdown {
    public static func parse(_ s: String) -> [Block] {
        var out: [Block] = [], para: [String] = [], indents: [Int] = []
        let L = s.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\t", with: "    ").components(separatedBy: "\n")
        func flush() { if !para.isEmpty { out.append(.para(para.joined(separator: "\n"))); para = [] } }
        var i = 0
        while i < L.count {
            let raw = L[i], t = raw.trimmingCharacters(in: .whitespaces), ind = raw.prefix { $0 == " " }.count
            i += 1
            if let f = fence(t) {
                flush(); var body: [String] = []
                while i < L.count {
                    let l = L[i]; i += 1
                    let c = l.trimmingCharacters(in: .whitespaces)
                    if c.count >= f.count, c.allSatisfy({ $0 == f.first }) { break }
                    body.append(String(l.dropFirst(min(ind, l.prefix { $0 == " " }.count))))
                }
                out.append(.code(body.joined(separator: "\n"))); continue
            }
            if t.isEmpty { flush(); continue }
            if let m = t.wholeMatch(of: #/(#{1,6})\s+(.+?)(\s+#+)?/#) { flush(); indents = []; out.append(.heading(m.1.count, String(m.2))); continue }
            if t.wholeMatch(of: #/(\*\s*){3,}|(-\s*){3,}|(_\s*){3,}/#) != nil { flush(); indents = []; out.append(.rule); continue }
            if t.hasPrefix(">") {
                flush(); var q = [unquote(t)]
                while i < L.count, case let n = L[i].trimmingCharacters(in: .whitespaces), n.hasPrefix(">") { q.append(unquote(n)); i += 1 }
                out.append(.quote(parse(q.joined(separator: "\n")))); continue
            }
            if t.contains("|"), i < L.count, let n = columns(L[i]), case let head = cells(t), head.count == n {
                flush(); i += 1; var rows: [[String]] = []
                while i < L.count, L[i].contains("|"), !L[i].trimmingCharacters(in: .whitespaces).isEmpty {
                    let c = cells(L[i]); rows.append((0..<n).map { $0 < c.count ? c[$0] : "" }); i += 1
                }
                out.append(.table(head, rows)); continue
            }
            if let m = t.wholeMatch(of: #/([-*+]|\d{1,9}[.)])\s+(.*)/#) {
                flush()
                while let l = indents.last, l > ind { indents.removeLast() }
                if indents.last != ind { indents.append(ind) }
                var mark = m.1.first!.isNumber ? String(m.1) : "•", text = String(m.2)
                if let k = text.wholeMatch(of: #/\[([ xX])\]\s+(.*)/#) { mark = k.1 == " " ? "□" : "■"; text = String(k.2) }
                out.append(.item(depth: indents.count - 1, marker: mark, text: text)); continue
            }
            // Continuación de un punto de lista: misma línea lógica o párrafo sangrado.
            if para.isEmpty, case let .item(d, m, x)? = out.last {
                let blank = i >= 2 && L[i - 2].trimmingCharacters(in: .whitespaces).isEmpty
                if !blank || ind > (indents.last ?? 0) { out[out.count - 1] = .item(depth: d, marker: m, text: x + "\n" + t); continue }
            }
            if para.isEmpty { indents = [] }
            para.append(t)
        }
        flush(); return out
    }
    static func fence(_ t: String) -> String? {
        guard let c = t.first, c == "`" || c == "~" else { return nil }
        let f = String(t.prefix { $0 == c })
        return f.count >= 3 && !t.dropFirst(f.count).contains("`") ? f : nil
    }
    static func unquote(_ t: String) -> String { let d = t.dropFirst(); return String(d.first == " " ? d.dropFirst() : d) }
    static func columns(_ l: String) -> Int? {
        guard l.contains("-"), l.contains("|") else { return nil }
        let c = cells(l); return c.allSatisfy { $0.wholeMatch(of: #/:?-+:?/#) != nil } ? c.count : nil
    }
    /// Separa por «|» salvo si va escapado o dentro de código.
    static func cells(_ l: String) -> [String] {
        var t = l.trimmingCharacters(in: .whitespaces); if t.hasPrefix("|") { t.removeFirst() }
        var out: [String] = [], cur = "", code = false, esc = false
        for c in t {
            if esc { cur += c == "|" ? "|" : "\\" + String(c); esc = false; continue }
            if c == "\\" { esc = true; continue }
            if c == "`" { code.toggle() }
            if c == "|" && !code { out.append(cur); cur = "" } else { cur.append(c) }
        }
        if esc { cur += "\\" }
        if !cur.trimmingCharacters(in: .whitespaces).isEmpty { out.append(cur) }
        return out.map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
