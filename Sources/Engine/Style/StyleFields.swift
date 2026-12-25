import Foundation

@MainActor
final class StyleFields {
    private var storage: StyleStorage = StyleStorage()
    private(set) var revision: UInt64 = 0
    private var invalidation: StyleInvalidationState = StyleInvalidationState()
    private var layoutChanges: Set<StyleProperty> = []
    private var inheritedText: [String: String] = [:]
    private var canReinheritText: Bool = false
    private(set) var dependencies: StyleDependencies = []

    var shared: SharedStyle { return storage.shared }
    var computed: ComputedStyle { return storage.shared.value }
    var unknown: [String: String] { return storage.unknown }

    var customProperties: CustomProperties {
        get { return storage.custom }
        set { storage.custom = newValue }
    }

    func takeLayoutChanges() -> Set<StyleProperty> {
        guard !layoutChanges.isEmpty else { return [] }
        let changes: Set<StyleProperty> = layoutChanges
        layoutChanges.removeAll(keepingCapacity: true)
        return changes
    }

    var hasLayoutChanges: Bool {
        return layoutChanges.contains(where: { $0.affectsLayout })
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
        inheritedText = textDeclarations ?? [:]
        canReinheritText = textDeclarations.map({ text in
            !newValues.contains(where: { text[$0.key] == nil && RelativeLengths.isFontRelative($0.value) })
        }) ?? false
        dependencies = StyleDependencies(declarations: newValues)

        invalidation.dirtyKeys.removeAll()
        invalidation.needsRestyle = false
        if !changed.isEmpty || parsed.unknown != oldUnknown {
            revision += 1
            StyleRevision.bump()
        }
        layoutChanges.formUnion(changed)
        recordInheritedChanges(changed)
        profiler.count("style.fields.set", by: StyleProperty.allCases.count)
        profiler.count("style.fields.changed", by: changed.count)
    }

    func reapplyInherited(parent: ComputedStyle?, document: DocumentMetrics) -> Bool? {
        guard canReinheritText else { return nil }
        let oldText: TextStyle = computed.text
        let newText: TextStyle
        if inheritedText.isEmpty {
            newText = ComputedStyle.inheritingText(from: parent)
        } else {
            newText = ComputedStyleParser.parseText(inheritedText, parent: parent, document: document)
        }
        guard oldText != newText else { return false }
        var changedCount: Int = 0
        for property in StyleProperty.inherited
        where !oldText.matches(newText, for: property) {
            changedCount += 1
            layoutChanges.insert(property)
            invalidation.dirtyKeys.remove(property)
        }
        guard changedCount > 0 else { return false }

        var style: ComputedStyle = computed
        style.text = newText
        storage.shared = StyleTable.shared.share(style)
        invalidation.needsRestyle = false
        revision += 1
        StyleRevision.bump()
        return true
    }

    private func recordInheritedChanges(_ changed: Set<StyleProperty>) {
        for property in changed where StyleProperty.inherited.contains(property) {
            profiler.count(named: "style.changed.\(property.cssName)")
        }
    }

    func set(_ value: AnimatedValue, for property: StyleProperty) {
        var style: ComputedStyle = computed
        guard style.set(value, for: property) else { return }
        storage.shared = SharedStyle(style)
        invalidation.dirtyKeys.remove(property)
        canReinheritText = false
        revision += 1
        StyleRevision.bump()
        layoutChanges.insert(property)
    }

    func mutate(_ body: (inout ComputedStyle) -> Void) {
        var style: ComputedStyle = computed
        body(&style)
        let changed: Set<StyleProperty> = style.changed(from: computed)
        guard !changed.isEmpty else { return }
        storage.shared = StyleTable.shared.share(style)
        canReinheritText = false
        invalidation.dirtyKeys.subtract(changed)
        revision += 1
        StyleRevision.bump()
        layoutChanges.formUnion(changed)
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
}

// MARK: - StyleInvalidationState

private struct StyleInvalidationState {
    var dirtyKeys: Set<StyleProperty> = []
    var needsRestyle: Bool = true
    var descendantsDirty: Bool = false
}
