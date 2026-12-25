import SwiftUI
import PingCore

func inline(_ s: String, _ size: CGFloat) -> AttributedString {
    var a = (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible))) ?? AttributedString(s)
    for r in a.runs {
        if r.inlinePresentationIntent?.contains(.code) == true { a[r.range].font = mono(size - 1); a[r.range].foregroundColor = .strong; a[r.range].backgroundColor = .off }
        if r.link != nil { a[r.range].foregroundColor = .accent; a[r.range].underlineStyle = .single }
    }
    return a
}

struct MarkdownView: View {
    let blocks: [Block], size: CGFloat, cwd: String
    init(_ s: String, size: CGFloat = 13, cwd: String = "") { self.init(blocks: Markdown.parse(s), size: size, cwd: cwd) }
    init(blocks: [Block], size: CGFloat, cwd: String) { self.blocks = blocks; self.size = size; self.cwd = cwd }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { i, b in view(b).padding(.top, i == 0 ? 0 : gap(blocks[i - 1], b)) }
        }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            .environment(\.openURL, OpenURLAction { Jump.link($0, cwd: cwd); return .handled })
    }
    func gap(_ a: Block, _ b: Block) -> CGFloat {
        if case .item = a, case .item = b { return 4 }
        if case .heading = b { return 14 }
        if case .heading = a { return 6 }
        return 9
    }
    func text(_ s: String) -> some View { Text(inline(s, size)).font(ui(size)).lineSpacing(3).fixedSize(horizontal: false, vertical: true) }
    @ViewBuilder func view(_ b: Block) -> some View {
        switch b {
        case let .heading(n, s): Text(inline(s, size)).font(ui(size + (n == 1 ? 3 : n == 2 ? 1.5 : 0), .bold)).foregroundStyle(Color.strong).fixedSize(horizontal: false, vertical: true)
        case let .para(s): text(s)
        case let .item(d, m, s):
            HStack(alignment: .firstTextBaseline, spacing: 7) { Text(m).font(ui(size)).foregroundStyle(Color.accent); text(s) }.padding(.leading, CGFloat(min(d, 4)) * 14)
        case let .code(s):
            Text(s).font(mono(size - 1.5)).foregroundStyle(Color.strong).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 9).padding(.vertical, 7).frame(maxWidth: .infinity, alignment: .leading).background(Color.code).overlay(Rectangle().strokeBorder(Color.hair))
        case let .quote(q):
            AnyView(MarkdownView(blocks: q, size: size, cwd: cwd)).foregroundStyle(Color.quote).padding(.leading, 10)
                .overlay(alignment: .leading) { Color.dim.frame(width: 2) }
        case let .table(h, r):
            if h.count <= 3 { grid(h, r, wide: false) } else { ScrollView(.horizontal) { grid(h, r, wide: true) }.scrollIndicators(.visible) }
        case .rule: HLine()
        }
    }
    func grid(_ h: [String], _ rows: [[String]], wide: Bool) -> some View {
        Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 6) {
            GridRow { ForEach(0..<h.count, id: \.self) { cell(h[$0], wide).bold().foregroundStyle(Color.strong) } }
            HLine().gridCellUnsizedAxes(.horizontal)
            ForEach(0..<rows.count, id: \.self) { i in GridRow { ForEach(0..<h.count, id: \.self) { cell(rows[i][$0], wide) } } }
        }
    }
    @ViewBuilder func cell(_ s: String, _ wide: Bool) -> some View { if wide { Text(inline(s, size)).font(ui(size)).lineLimit(1).fixedSize() } else { text(s) } }
}
