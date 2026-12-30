// MARK: - Names in a class attribute

extension String {
    // HTML §3.2.6: the value is a set of tokens separated by ASCII whitespace.
    var classNames: [Substring] {
        return Substring(self).utf8
            .split(whereSeparator: { $0 == 0x20 || $0 == 0x0A || $0 == 0x09 || $0 == 0x0C || $0 == 0x0D })
            .map({ Substring($0) })
    }
}
