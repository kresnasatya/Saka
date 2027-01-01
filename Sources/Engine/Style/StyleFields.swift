import Foundation

// MARK: - StyleFields

struct StyleFields {
    private(set) var resolved: ResolvedStyle = ResolvedStyle()
    var customProperties: CustomProperties = .none
    private(set) var revision: UInt64 = 0

    init() {}

    var dependencies: StyleDependencies { return resolved.dependencies }
    var shared: SharedStyle { return resolved.shared }
    var computed: ComputedStyle { return resolved.shared.value }
    var unknown: [String: String] { return resolved.unknown }

    func unknownValue(_ key: String) -> String? {
        return resolved.unknown[key]
    }

    mutating func apply(_ newValues: [String: String], parent: ComputedStyle? = nil, marks: inout StyleMarks) {
        adopt(ResolvedStyle(newValues, parent: parent, textDeclarations: nil, in: StyleSurroundings()), marks: &marks)
    }

    init(adopting new: ResolvedStyle, custom: CustomProperties, over old: StyleFields, marks: inout StyleMarks) {
        let changed: StylePropertySet = new.shared === old.resolved.shared ? [] : new.shared.value.changed(from: old.resolved.shared.value)
        self.resolved = new
        self.customProperties = custom
        self.revision = old.revision

        marks.dirtyKeys = []
        marks.needsRestyle = false
        if !changed.isEmpty || new.unknown != old.resolved.unknown {
            revision &+= 1
        }
        noteLayoutChanges(changed, from: old.resolved.shared.value, marks: &marks)
        recordInheritedChanges(changed)
        profiler.count("style.fields.set", by: StyleProperty.allCases.count)
        profiler.count("style.fields.changed", by: changed.count)
    }

    mutating func adopt(_ new: ResolvedStyle, marks: inout StyleMarks) {
        self = StyleFields(adopting: new, custom: customProperties, over: self, marks: &marks)
    }

    mutating func reapplyInherited(parent: ComputedStyle?, in around: StyleSurroundings, marks: inout StyleMarks) -> Bool? {
        guard resolved.inherited.canReapply else { return nil }
        let oldText: TextStyle = computed.text
        let newText: TextStyle
        if resolved.inherited.declarations.isEmpty {
            newText = ComputedStyle.inheritingText(from: parent)
        } else {
            newText = ComputedStyleParser.parseText(resolved.inherited.declarations, parent: parent, document: around.document)
        }
        guard oldText != newText else { return false }
        var changedCount: Int = 0
        for property in StyleProperty.inherited
        where !oldText.matches(newText, for: property) {
            changedCount += 1
            marks.layoutChanges.insert(property)
            marks.dirtyKeys.remove(property)
        }
        guard changedCount > 0 else { return false }

        var style: ComputedStyle = computed
        style.text = newText
        resolved.shared = around.table.share(style)
        marks.needsRestyle = false
        revision &+= 1
        return true
    }

    // CSS Transforms 1 §2: a transform makes a box a containing block, as a position does. Saka
    // reports a transform that comes or goes as a change of the position.
    private func noteLayoutChanges(_ changed: StylePropertySet, from old: ComputedStyle, marks: inout StyleMarks) {
        marks.layoutChanges.formUnion(changed)
        if (old.visual.effects.translation == nil) != (computed.visual.effects.translation == nil) {
            marks.layoutChanges.insert(.position)
        }
    }

    private func recordInheritedChanges(_ changed: StylePropertySet) {
        for property in changed.intersection(StyleProperty.inherited) {
            profiler.count(named: "style.changed.\(property.cssName)")
        }
    }

    mutating func set(_ value: AnimatedValue, for property: StyleProperty, marks: inout StyleMarks) {
        let old: ComputedStyle = computed
        var style: ComputedStyle = old
        guard style.set(value, for: property) else { return }
        resolved.shared = SharedStyle(style)
        marks.dirtyKeys.remove(property)
        resolved.inherited.canReapply = false
        revision &+= 1
        noteLayoutChanges([property], from: old, marks: &marks)
    }

    mutating func noteParentDependency() {
        resolved.dependencies.insert(.parent)
    }

    mutating func raiseRevision(above other: UInt64) {
        if revision <= other { revision = other &+ 1 }
    }

    mutating func noteRepaint() {
        revision &+= 1
    }

    mutating func mutate(_ body: (inout ComputedStyle) -> Void, marks: inout StyleMarks) {
        let old: ComputedStyle = computed
        var style: ComputedStyle = old
        body(&style)
        let changed: StylePropertySet = style.changed(from: old)
        guard !changed.isEmpty else { return }
        resolved.shared = SharedStyle(style)
        resolved.inherited.canReapply = false
        marks.dirtyKeys.subtract(changed)
        revision &+= 1
        noteLayoutChanges(changed, from: old, marks: &marks)
    }
}
