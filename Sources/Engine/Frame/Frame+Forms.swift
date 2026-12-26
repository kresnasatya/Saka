import Foundation

// MARK: - Frame forms

extension Frame {
    // HTML §4.10.22.3, the part before the submit event
    func requestSubmit(_ form: ElementRef, by submitter: ElementRef?) {
        if js.dispatchSubmit(form.ref, submitter: submitter?.ref) { return }
        submit(form, by: submitter)
    }

    // HTML §4.10.22.3 "Form submission algorithm"
    func submit(_ form: ElementRef, by submitter: ElementRef?) {
        let method: String? = form.attributes["method"]?.lowercased()
        guard method != "dialog", dom.isConnected(form.id), let page: WebURL = baseURL else { return }
        let entries: String = FormEntries(form: form, submitter: submitter).urlEncoded
        let action: WebURL = page.resolve(form.attributes["action"].flatMap({ $0.isEmpty ? nil : $0 }) ?? url?.toString() ?? "")
        if method == "post" {
            tab?.load(action, payload: entries, in: self)
        } else {
            let address: Substring = action.toString().prefix(while: { $0 != "?" && $0 != "#" })
            tab?.load(WebURL("\(address)?\(entries)"), in: self)
        }
    }

    func form(around node: DOMRef) -> ElementRef? {
        return sequence(first: node, next: { $0.parent }).lazy.compactMap({ $0.element }).first(where: { $0.tag == "form" })
    }
}

// MARK: - FormEntries

@MainActor
struct FormEntries {
    private let entries: [(name: String, value: String)]

    // HTML §4.10.22.4 "Constructing the entry list"
    init(form: ElementRef, submitter: ElementRef?) {
        self.entries = treeToList(form.ref).compactMap({ $0.element }).compactMap({ (field: ElementRef) -> (name: String, value: String)? in
            guard let name: String = field.attributes["name"], !name.isEmpty, field.attributes["disabled"] == nil,
                let value: String = Self.value(of: field, isSubmitter: field.id == submitter?.id)
            else { return nil }
            return (name: name, value: value)
        })
    }

    private static func value(of field: ElementRef, isSubmitter: Bool) -> String? {
        switch field.tag {
        case "input":
            switch field.attributes["type"]?.lowercased() {
            case "checkbox", "radio": return field.isChecked ? field.attributes["value"] ?? "on" : nil
            case "submit", "button", "reset", "image": return isSubmitter ? field.attributes["value"] ?? "" : nil
            default: return field.attributes["value"] ?? ""
            }
        case "button": return isSubmitter ? field.attributes["value"] ?? "" : nil
        case "textarea": return text(of: field)
        case "select":
            let options: [ElementRef] = treeToList(field.ref).compactMap({ $0.element }).filter({ $0.tag == "option" })
            let chosen: ElementRef? = options.last(where: { $0.attributes["selected"] != nil }) ?? options.first
            return chosen.map({ $0.attributes["value"] ?? text(of: $0) })
        default: return nil
        }
    }

    private static func text(of element: ElementRef) -> String {
        return treeToList(element.ref).compactMap({ $0.text?.text }).joined()
    }

    // URL Standard §5.2 "application/x-www-form-urlencoded serializing"
    var urlEncoded: String {
        return entries.map({ "\(Self.encoded($0.name))=\(Self.encoded($0.value))" }).joined(separator: "&")
    }

    private static func encoded(_ text: String) -> String {
        var result: String = ""
        for byte: UInt8 in text.utf8 {
            switch byte {
            case UInt8(ascii: " "): result += "+"
            case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "0")...UInt8(ascii: "9"),
                UInt8(ascii: "*"), UInt8(ascii: "-"), UInt8(ascii: "."), UInt8(ascii: "_"):
                result.unicodeScalars.append(Unicode.Scalar(byte))
            default: result += String(format: "%%%02X", byte)
            }
        }
        return result
    }
}
