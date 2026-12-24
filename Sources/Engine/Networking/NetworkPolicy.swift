import Foundation

struct NetworkPolicy {
    var contentSecurityPolicy: ContentSecurityPolicyList
    var referrerPolicy: String

    init() {
        self.contentSecurityPolicy = ContentSecurityPolicyList()
        self.referrerPolicy = ""
    }
}
