import Foundation

struct ElementData {
    var tag: String
    var list: AttributeList
    var isChecked: Bool
    var slots: ElementSlots = ElementSlots()

    var attributes: [String: String] { list.values }
}

extension ElementData {
    init(tag: String, attributes: [String: String], isChecked: Bool) {
        self.init(tag: tag, list: AttributeList(attributes), isChecked: isChecked)
    }
}

// MARK: - ElementSlots

struct ElementSlots {
    // HTML §2.5.6, the [[CryptographicNonce]] slot. Unset means the nonce attribute decides.
    var nonce: String? = nil
    // DOM §4.9 "shadow root"
    var shadowRoot: NodeID? = nil
    var isVisitedLink: Bool = false
}
