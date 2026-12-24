import Foundation

// MARK: - RememberedHeaders

enum RememberedHeaders {
    static func record(_ headers: HTTPHeaders, from address: URL) async {
        let sender: WebURL = WebURL(address.absoluteString)
        if let rule: String = headers["Strict-Transport-Security"] {
            await HSTSStore.shared.note(rule, from: sender)
        }
        if let setCookie: String = headers["Set-Cookie"] {
            await CookieJar.shared.receive(setCookie, from: sender)
        }
    }
}
