import Foundation

// MARK: - CryptoBridge

struct CryptoBridge {
    private let host: @Sendable () -> (any ScriptRequestHost)?
    private let isSecure: () -> Bool

    init(host: @escaping @Sendable () -> (any ScriptRequestHost)?, isSecure: @escaping () -> Bool) {
        self.host = host
        self.isSecure = isSecure
    }

    func register(on functions: any ScriptFunctions) {
        functions.define("_isSecureContext", { [isSecure] () -> Bool in isSecure() })

        functions.define("_cryptoStart", {
            [host] (id: Int, request: String) -> Void in
            Task.detached(priority: .userInitiated, operation: {
                let result: Data? = CryptoTask(request)?.run()
                let answer: [String: String] = result.map({ ["data": $0.base64EncodedString()] }) ?? [:]
                guard let owner: any ScriptRequestHost = host() else { return }
                owner.performRequestWork({ host()?.finishRequest("finishCrypto", id, answer) })
            })
        })
    }
}
