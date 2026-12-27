import Foundation

// MARK: - CounterMode

// Web Cryptography Level 2 §27.7.1: only the last bits of the block count, the rest stays as it is.
struct CounterMode {
    let key: Data
    let counter: Data
    let bits: Int

    func run(_ data: Data, with provider: any CryptoProvider) -> Data? {
        let blocks: Int = (data.count + 15) / 16
        guard bits >= 62 || blocks <= 1 << bits else { return nil }
        return blocks > blocksLeft ? joined(data, with: provider) : provider.applyCTR(data, key: key, counter: counter)
    }

    private func joined(_ data: Data, with provider: any CryptoProvider) -> Data? {
        let split: Int = blocksLeft * 16
        guard let first: Data = provider.applyCTR(Data(data.prefix(split)), key: key, counter: counter),
            let rest: Data = provider.applyCTR(Data(data.dropFirst(split)), key: key, counter: restarted)
        else { return nil }
        return first + rest
    }

    private var blocksLeft: Int {
        var left: Int = 1
        for index in 0..<bits where !isSet(index) {
            guard index < 61 else { return .max }
            left += 1 << index
        }
        return left
    }

    private func isSet(_ index: Int) -> Bool {
        return counter[counter.startIndex + 15 - index / 8] & (1 << UInt8(index % 8)) != 0
    }

    private var restarted: Data {
        var block: Data = counter
        for index in 0..<bits { block[block.startIndex + 15 - index / 8] &= ~(1 << UInt8(index % 8)) }
        return block
    }
}
