// MARK: - Quirks mode

extension DOMTree {
    // HTML §13.2.6.4.1: an old page, or one without a doctype, is laid out like in the first browsers.
    var isQuirky: Bool {
        guard let doctype: DOMDoctypeData = links.documents.pageDoctype.flatMap({ self.doctype($0) }) else { return true }
        return doctype.isQuirky
    }
}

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
