import Foundation

public enum HostLookup {
    public static func exists(_ host: String) async -> Bool {
        guard !host.isEmpty else { return false }
        return await Task.detached(priority: .utility, operation: { () -> Bool in
            var hints: addrinfo = addrinfo()
            var results: UnsafeMutablePointer<addrinfo>? = nil
            let status: Int32 = getaddrinfo(host, nil, &hints, &results)
            if let results {
                freeaddrinfo(results)
            }
            return status == 0
        }).value
    }
}
