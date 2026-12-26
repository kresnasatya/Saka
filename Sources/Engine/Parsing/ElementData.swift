import Foundation

struct ElementData {
    var tag: String
    var attributes: [String: String]
    var isChecked: Bool
    var slots: ElementSlots = ElementSlots()
}

// MARK: - ElementSlots

struct ElementSlots {
    // HTML §2.5.6, the [[CryptographicNonce]] slot. Unset means the nonce attribute decides.
    var nonce: String? = nil
    // DOM §4.9 "shadow root"
    var shadowRoot: NodeID? = nil
    var isVisitedLink: Bool = false
}
