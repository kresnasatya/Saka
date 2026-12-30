import AppKit
import Engine

// MARK: - KeyModifiers from AppKit

extension KeyModifiers {
    init(_ flags: NSEvent.ModifierFlags) {
        let pairs: [(NSEvent.ModifierFlags, KeyModifiers)] = [(.shift, .shift), (.control, .control), (.option, .option), (.command, .command), (.capsLock, .capsLock)]
        self = pairs.reduce(into: [], { (result: inout KeyModifiers, pair: (NSEvent.ModifierFlags, KeyModifiers)) in
            if flags.contains(pair.0) { result.insert(pair.1) }
        })
    }
}
