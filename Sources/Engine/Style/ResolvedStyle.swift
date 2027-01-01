// MARK: - ResolvedStyle

struct ResolvedStyle {
    var shared: SharedStyle = .initial
    var unknown: [String: String] = [:]
    var inherited: InheritedText = InheritedText()
    var dependencies: StyleDependencies = []
}

extension ResolvedStyle {
    init(
        _ declarations: [String: String],
        parent: ComputedStyle?,
        textDeclarations: [String: String]?,
        in around: StyleSurroundings
    ) {
        let parsed: (style: ComputedStyle, unknown: [String: String]) =
            ComputedStyleParser.parse(declarations, parent: parent, document: around.document)
        self.shared = profiler.measure("style.table.share", { around.table.share(parsed.style) })
        self.unknown = parsed.unknown
        self.inherited = InheritedText(
            declarations: textDeclarations ?? [:],
            canReapply: textDeclarations.map({ text in
                !declarations.contains(where: { text[$0.key] == nil && RelativeLengths.isFontRelative($0.value) })
            }) ?? false
        )
        self.dependencies = StyleDependencies(declarations: declarations)
    }
}

// MARK: - InheritedText

struct InheritedText {
    var declarations: [String: String] = [:]
    var canReapply: Bool = false
}
