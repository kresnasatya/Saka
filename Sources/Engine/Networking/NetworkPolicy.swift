import Foundation

struct NetworkPolicy {
    var contentSecurityPolicy: DocumentSecurityPolicy
    var referrerPolicy: String
    var sandbox: SandboxFlags

    init() {
        self.contentSecurityPolicy = DocumentSecurityPolicy()
        self.referrerPolicy = ""
        self.sandbox = []
    }
}
