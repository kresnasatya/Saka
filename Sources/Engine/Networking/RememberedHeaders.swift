import Foundation

// MARK: - RememberedHeaders

enum RememberedHeaders {
    static func record(_ headers: HTTPHeaders, from address: URL, for content: RequestContent) async {
        let sender: WebURL = WebURL(address.absoluteString)
        if let rule: String = headers["Strict-Transport-Security"] {
            await HSTSStore.shared.note(rule, from: sender)
        }
        if content.credentials.allows(sender), let setCookie: String = headers["Set-Cookie"] {
            await CookieJar.shared.receive(setCookie, from: sender, by: content.modes.initiator)
        }
    }
}
