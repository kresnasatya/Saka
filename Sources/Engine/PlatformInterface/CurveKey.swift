import Foundation

// MARK: - CurveKey

package struct CurveKey: Sendable {
    package let bytes: Data
    package let curve: CurveName
}

// MARK: - CurveName

// Web Cryptography Level 2 §23.4
package enum CurveName: String, Sendable {
    case p256 = "P-256"
    case p384 = "P-384"
    case p521 = "P-521"
}

// MARK: - CurveKeyFormat

// Web Cryptography Level 2 §14.1
package enum CurveKeyFormat: String, Sendable {
    case raw
    case spki
    case pkcs8
}
