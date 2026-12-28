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
        let vault: CryptoKeyVault = CryptoKeyVault()
        functions.define("_isSecureContext", { [isSecure] () -> Bool in isSecure() })
        functions.define("_forgetKey", { (id: Int) -> Void in vault.forget(id) })
        functions.define("_cryptoNow", { (request: String) -> [String: String] in CryptoTask(request, vault)?.answer() ?? [:] })

        functions.define("_cryptoStart", {
            [host] (id: Int, request: String) -> Void in
            let task: CryptoTask? = CryptoTask(request, vault)
            Task.detached(priority: .userInitiated, operation: {
                let answer: [String: String] = task?.answer() ?? [:]
                guard let owner: any ScriptRequestHost = host() else { return }
                owner.performRequestWork({ host()?.finishRequest("finishCrypto", id, answer) })
            })
        })
    }
}
