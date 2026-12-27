import Foundation

@MainActor
final class StyleFields {
    private var storage: StyleStorage = StyleStorage()
    private var changes: StyleRevision
    private var invalidation: StyleInvalidationState = StyleInvalidationState()
    private var inherited: InheritedText = InheritedText()

    init(epoch: StyleEpoch) {
        self.changes = StyleRevision(epoch: epoch)
    }

    var revision: UInt64 { return changes.value }
    var epoch: StyleEpoch { return changes.epoch }
    var dependencies: StyleDependencies { return storage.dependencies }
    var shared: SharedStyle { return storage.shared }
    var computed: ComputedStyle { return storage.shared.value }
    var unknown: [String: String] { return storage.unknown }

    var customProperties: CustomProperties {
        get { return storage.custom }
        set { storage.custom = newValue }
    }

    func takeLayoutChanges() -> Set<StyleProperty> {
        guard !invalidation.layoutChanges.isEmpty else { return [] }
        let taken: Set<StyleProperty> = invalidation.layoutChanges
        invalidation.layoutChanges.removeAll(keepingCapacity: true)
        return taken
    }

    var hasLayoutChanges: Bool {
        return invalidation.layoutChanges.contains(where: { $0.affectsLayout })
    }

    func unknownValue(_ key: String) -> String? {
        return storage.unknown[key]
    }

    func markAll() {
        invalidation.needsRestyle = true
        invalidation.dirtyKeys = Set(StyleProperty.allCases)
    }

    var hasDirtyDescendant: Bool {
        return invalidation.descendantsDirty
    }

    func markDirtyDescendants() {
        invalidation.descendantsDirty = true
    }

    func clearDirtyDescendants() {
        invalidation.descendantsDirty = false
    }

    func apply(_ newValues: [String: String], parent: ComputedStyle? = nil) {
        applyValues(newValues, parent: parent, textDeclarations: nil, document: .initial)
    }

    func apply(
        _ newValues: [String: String],
        parent: ComputedStyle?,
        textDeclarations: [String: String]?,
        document: DocumentMetrics
    ) {
        applyValues(newValues, parent: parent, textDeclarations: textDeclarations, document: document)
    }

    private func applyValues(
        _ newValues: [String: String],
        parent: ComputedStyle?,
        textDeclarations: [String: String]?,
        document: DocumentMetrics
    ) {
        let old: SharedStyle = storage.shared
        let oldUnknown: [String: String] = storage.unknown
        let parsed: (style: ComputedStyle, unknown: [String: String]) =
            ComputedStyleParser.parse(newValues, parent: parent, document: document)
        let new: SharedStyle = profiler.measure("style.table.share", { StyleTable.shared.share(parsed.style) })
        let changed: Set<StyleProperty> = new === old ? [] : new.value.changed(from: old.value)

        storage.shared = new
        storage.unknown = parsed.unknown
        inherited.declarations = textDeclarations ?? [:]
        inherited.canReapply = textDeclarations.map({ text in
            !newValues.contains(where: { text[$0.key] == nil && RelativeLengths.isFontRelative($0.value) })
        }) ?? false
        storage.dependencies = StyleDependencies(declarations: newValues)

        invalidation.dirtyKeys.removeAll()
        invalidation.needsRestyle = false
        if !changed.isEmpty || parsed.unknown != oldUnknown {
            changes.bump()
        }
        noteLayoutChanges(changed, from: old.value)
        recordInheritedChanges(changed)
        profiler.count("style.fields.set", by: StyleProperty.allCases.count)
        profiler.count("style.fields.changed", by: changed.count)
    }

    func reapplyInherited(parent: ComputedStyle?, document: DocumentMetrics) -> Bool? {
        guard inherited.canReapply else { return nil }
        let oldText: TextStyle = computed.text
        let newText: TextStyle
        if inherited.declarations.isEmpty {
            newText = ComputedStyle.inheritingText(from: parent)
        } else {
            newText = ComputedStyleParser.parseText(inherited.declarations, parent: parent, document: document)
        }
        guard oldText != newText else { return false }
        var changedCount: Int = 0
        for property in StyleProperty.inherited
        where !oldText.matches(newText, for: property) {
            changedCount += 1
            invalidation.layoutChanges.insert(property)
            invalidation.dirtyKeys.remove(property)
        }
        guard changedCount > 0 else { return false }

        var style: ComputedStyle = computed
        style.text = newText
        storage.shared = StyleTable.shared.share(style)
        invalidation.needsRestyle = false
        changes.bump()
        return true
    }

    // CSS Transforms 1 §2: a transform makes a box a containing block, as a position does. Saka
    // reports a transform that comes or goes as a change of the position.
    private func noteLayoutChanges(_ changed: Set<StyleProperty>, from old: ComputedStyle) {
        invalidation.layoutChanges.formUnion(changed)
        if (old.visual.effects.translation == nil) != (computed.visual.effects.translation == nil) {
            invalidation.layoutChanges.insert(.position)
        }
    }

    private func recordInheritedChanges(_ changed: Set<StyleProperty>) {
        for property in changed where StyleProperty.inherited.contains(property) {
            profiler.count(named: "style.changed.\(property.cssName)")
        }
    }

    func set(_ value: AnimatedValue, for property: StyleProperty) {
        let old: ComputedStyle = computed
        var style: ComputedStyle = old
        guard style.set(value, for: property) else { return }
        storage.shared = SharedStyle(style)
        invalidation.dirtyKeys.remove(property)
        inherited.canReapply = false
        changes.bump()
        noteLayoutChanges([property], from: old)
    }

    func noteParentDependency() {
        storage.dependencies.insert(.parent)
    }

    func noteRepaint() {
        changes.bump()
    }

    func mutate(_ body: (inout ComputedStyle) -> Void) {
        let old: ComputedStyle = computed
        var style: ComputedStyle = old
        body(&style)
        let changed: Set<StyleProperty> = style.changed(from: old)
        guard !changed.isEmpty else { return }
        storage.shared = StyleTable.shared.share(style)
        inherited.canReapply = false
        invalidation.dirtyKeys.subtract(changed)
        changes.bump()
        noteLayoutChanges(changed, from: old)
    }

    var isDirty: Bool {
        if invalidation.needsRestyle { return true }
        return !invalidation.dirtyKeys.isEmpty
    }
}

// MARK: - StyleStorage

private struct StyleStorage {
    var shared: SharedStyle = .initial
    var unknown: [String: String] = [:]
    var custom: CustomProperties = .none
    var dependencies: StyleDependencies = []
}

// MARK: - StyleInvalidationState

private struct StyleInvalidationState {
    var dirtyKeys: Set<StyleProperty> = []
    var needsRestyle: Bool = true
    var descendantsDirty: Bool = false
    var layoutChanges: Set<StyleProperty> = []
}

// MARK: - InheritedText

private struct InheritedText {
    var declarations: [String: String] = [:]
    var canReapply: Bool = false
}
