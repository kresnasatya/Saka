import Foundation

struct NetworkPolicy {
    var contentSecurityPolicy: DocumentSecurityPolicy
    var referrerPolicy: String

    init() {
        self.contentSecurityPolicy = DocumentSecurityPolicy()
        self.referrerPolicy = ""
    }
}
