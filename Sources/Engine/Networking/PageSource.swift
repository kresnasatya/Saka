// MARK: - PageSource

public typealias PageSource = @Sendable (_ address: WebURL) async -> (status: Int, headers: [String: String], content: String)?
