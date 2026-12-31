import Foundation

// MARK: - FieldKey

struct FieldKey: Hashable {
    enum Target: Equatable {
        case layout(LayoutID, LayoutField)
        case style(NodeID, StyleProperty)
    }

    let raw: UInt32

    private static let styleBit: UInt32 = 1 << 31
    private static let fieldBits: UInt32 = 4
    private static let propertyBits: UInt32 = 7

    static func layout(_ id: LayoutID, _ field: LayoutField) -> FieldKey {
        precondition(id.raw < 1 << (31 - fieldBits), "Too many layout boxes for a FieldKey")
        return FieldKey(raw: id.raw << fieldBits | UInt32(field.rawValue))
    }

    static func style(_ id: NodeID, _ property: StyleProperty) -> FieldKey {
        precondition(id.raw < 1 << (31 - propertyBits), "Too many nodes for a FieldKey")
        return FieldKey(raw: styleBit | id.raw << propertyBits | UInt32(property.rawValue))
    }

    var target: Target {
        guard raw & Self.styleBit == 0 else {
            let id: NodeID = NodeID(raw: (raw & ~Self.styleBit) >> Self.propertyBits)
            return .style(id, StyleProperty(rawValue: UInt8(raw & (1 << Self.propertyBits - 1)))!)
        }
        return .layout(LayoutID(raw: raw >> Self.fieldBits), LayoutField(rawValue: UInt8(raw & (1 << Self.fieldBits - 1)))!)
    }
}

extension FieldKey {
    var description: String {
        switch target {
        case .layout(_, let field):
            return field.name
        case .style(_, let key):
            return "style.\(key.cssName)"
        }
    }
}
