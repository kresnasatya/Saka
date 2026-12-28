import Foundation

struct ElementData {
    var tag: String
    var list: AttributeList
    // HTML §4.10.5 "dirty checkedness flag": unset means the checked attribute decides. HTML §4.10.10 "selectedness":
    // for an option the selected attribute decides. HTML §4.10.7: false on a select is a script's choice of no option.
    var checkedness: Bool? = nil
    var slots: ElementSlots = ElementSlots()

    var attributes: [String: String] { list.values }
    var isChecked: Bool { checkedness ?? (tag == "select" || attributes[tag == "option" ? "selected" : "checked"] != nil) }
}

extension ElementData {
    init(tag: String, attributes: [String: String], checkedness: Bool? = nil) {
        self.init(tag: tag, list: AttributeList(attributes), checkedness: checkedness)
    }
}

// MARK: - ElementSlots

struct ElementSlots {
    // HTML §2.5.6, the [[CryptographicNonce]] slot. Unset means the nonce attribute decides.
    var nonce: String? = nil
    // DOM §4.9 "shadow root"
    var shadowRoot: NodeID? = nil
    var isVisitedLink: Bool = false
    // HTML §4.12.3 "template contents"
    var templateContents: NodeID? = nil
}
