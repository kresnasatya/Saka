import Foundation

@MainActor
final class StyleFields {
    private var storage: StyleStorage = StyleStorage()
    private var changes: StyleRevision
    private var invalidation: StyleInvalidationState = StyleInvalidationState()

    init(epoch: StyleEpoch) {
        self.changes = StyleRevision(epoch: epoch)
    }

    var revision: UInt64 { return changes.value }
    var epoch: StyleEpoch { return changes.epoch }
    var dependencies: StyleDependencies { return storage.resolved.dependencies }
    var resolved: ResolvedStyle { return storage.resolved }
    var shared: SharedStyle { return storage.resolved.shared }
    var computed: ComputedStyle { return storage.resolved.shared.value }
    var unknown: [String: String] { return storage.resolved.unknown }

    var customProperties: CustomProperties {
        get { return storage.custom }
        set { storage.custom = newValue }
    }

    func takeLayoutChanges() -> StylePropertySet {
        guard !invalidation.layoutChanges.isEmpty else { return [] }
        let taken: StylePropertySet = invalidation.layoutChanges
        invalidation.layoutChanges = []
        return taken
    }

    var hasLayoutChanges: Bool {
        return !invalidation.layoutChanges.subtracting(StyleProperty.paintOnly).isEmpty
    }

    func unknownValue(_ key: String) -> String? {
        return storage.resolved.unknown[key]
    }

    func markAll() {
        invalidation.needsRestyle = true
        invalidation.dirtyKeys = StyleProperty.all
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
        adopt(ResolvedStyle(newValues, parent: parent, textDeclarations: textDeclarations, document: document))
    }

    func adopt(_ new: ResolvedStyle) {
        let old: ResolvedStyle = storage.resolved
        let changed: StylePropertySet = new.shared === old.shared ? [] : new.shared.value.changed(from: old.shared.value)
        storage.resolved = new

        invalidation.dirtyKeys = []
        invalidation.needsRestyle = false
        if !changed.isEmpty || new.unknown != old.unknown {
            changes.bump()
        }
        noteLayoutChanges(changed, from: old.shared.value)
        recordInheritedChanges(changed)
        profiler.count("style.fields.set", by: StyleProperty.allCases.count)
        profiler.count("style.fields.changed", by: changed.count)
    }

    func reapplyInherited(parent: ComputedStyle?, document: DocumentMetrics) -> Bool? {
        guard storage.resolved.inherited.canReapply else { return nil }
        let oldText: TextStyle = computed.text
        let newText: TextStyle
        if storage.resolved.inherited.declarations.isEmpty {
            newText = ComputedStyle.inheritingText(from: parent)
        } else {
            newText = ComputedStyleParser.parseText(storage.resolved.inherited.declarations, parent: parent, document: document)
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
        storage.resolved.shared = StyleTable.shared.share(style)
        invalidation.needsRestyle = false
        changes.bump()
        return true
    }

    // CSS Transforms 1 §2: a transform makes a box a containing block, as a position does. Saka
    // reports a transform that comes or goes as a change of the position.
    private func noteLayoutChanges(_ changed: StylePropertySet, from old: ComputedStyle) {
        invalidation.layoutChanges.formUnion(changed)
        if (old.visual.effects.translation == nil) != (computed.visual.effects.translation == nil) {
            invalidation.layoutChanges.insert(.position)
        }
    }

    private func recordInheritedChanges(_ changed: StylePropertySet) {
        for property in changed.intersection(StyleProperty.inherited) {
            profiler.count(named: "style.changed.\(property.cssName)")
        }
    }

    func set(_ value: AnimatedValue, for property: StyleProperty) {
        let old: ComputedStyle = computed
        var style: ComputedStyle = old
        guard style.set(value, for: property) else { return }
        storage.resolved.shared = SharedStyle(style)
        invalidation.dirtyKeys.remove(property)
        storage.resolved.inherited.canReapply = false
        changes.bump()
        noteLayoutChanges([property], from: old)
    }

    func noteParentDependency() {
        storage.resolved.dependencies.insert(.parent)
    }

    func noteRepaint() {
        changes.bump()
    }

    func mutate(_ body: (inout ComputedStyle) -> Void) {
        let old: ComputedStyle = computed
        var style: ComputedStyle = old
        body(&style)
        let changed: StylePropertySet = style.changed(from: old)
        guard !changed.isEmpty else { return }
        storage.resolved.shared = StyleTable.shared.share(style)
        storage.resolved.inherited.canReapply = false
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
    var resolved: ResolvedStyle = ResolvedStyle()
    var custom: CustomProperties = .none
}

// MARK: - StyleInvalidationState

private struct StyleInvalidationState {
    var dirtyKeys: StylePropertySet = []
    var needsRestyle: Bool = true
    var descendantsDirty: Bool = false
    var layoutChanges: StylePropertySet = []
}
