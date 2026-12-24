import Foundation

struct ElementData {
    var tag: String
    var attributes: [String: String]
    var isChecked: Bool
    // HTML §2.5.6, the [[CryptographicNonce]] slot. Unset means the nonce attribute decides.
    var nonce: String? = nil
}
