// MARK: - DocumentMode

// HTML §13.2.6.4.1: an old page, or one without a doctype, is laid out like in the first browsers.
enum DocumentMode: String {
    case standards
    case limitedQuirks
    case quirks
}

extension DOMTree {
    var mode: DocumentMode {
        return links.documents.pageDoctype.flatMap({ self.doctype($0) })?.mode ?? .quirks
    }

    var isQuirky: Bool { mode == .quirks }
}

extension DOMDoctypeData {
    var mode: DocumentMode {
        if isQuirky { return .quirks }
        let publicID: String = publicID.lowercased()
        return Self.limitedPrefixes.contains(where: { publicID.hasPrefix($0) }) ? .limitedQuirks : .standards
    }

    private static let limitedPrefixes: [String] = [
        "-//w3c//dtd xhtml 1.0 frameset//", "-//w3c//dtd xhtml 1.0 transitional//", "-//w3c//dtd html 4.01 frameset//", "-//w3c//dtd html 4.01 transitional//",
    ]
}

// MARK: - Quirks mode

private extension DOMDoctypeData {
    static let quirkyPrefixes: [String] = [
        "+//silmaril//", "-//as//", "-//advasoft ltd//", "-//ietf//", "-//metrius//", "-//microsoft//", "-//netscape comm. corp.//", "-//o'reilly and associates//",
        "-//sq//", "-//softquad", "-//spyglass//", "-//sun microsystems corp.//", "-//w3c//dtd html 3", "-//w3c//dtd html 4.0 frameset//", "-//w3c//dtd html 4.0 transitional//",
        "-//w3c//dtd html experimental", "-//w3c//dtd w3 html//", "-//w3o//dtd w3 html", "-//webtechs//",
    ]

    var isQuirky: Bool {
        let publicID: String = publicID.lowercased()
        if name != "html" || ["-//w3o//dtd w3 html strict 3.0//en//", "-/w3c/dtd html 4.0 transitional/en", "html"].contains(publicID) { return true }
        if systemID.lowercased() == "http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd" { return true }
        if systemID.isEmpty, publicID.hasPrefix("-//w3c//dtd html 4.01 frameset//") || publicID.hasPrefix("-//w3c//dtd html 4.01 transitional//") { return true }
        return Self.quirkyPrefixes.contains(where: { publicID.hasPrefix($0) })
    }
}
