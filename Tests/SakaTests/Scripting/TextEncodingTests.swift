import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TextEncodingTests {
    private static let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
    private static let js: JSRuntime = JSRuntime(frame: page.frame)

    // MARK: - TextEncoder

    @Test(arguments: [
        ("''", ""), ("", ""), ("undefined", ""), ("null", "110,117,108,108"), ("'a\\u0000'", "97,0"), ("'\\u007f\\u0080\\u07ff'", "127,194,128,223,191"),
        ("'\\u0800\\uffff'", "224,160,128,239,191,191"), ("'\\ud83d\\udc4d'", "240,159,145,141"), ("'\\ud83dx'", "239,191,189,120"),
        ("'x\\udc4d'", "120,239,191,189"), ("'\\ud83d'", "239,191,189"),
    ])
    func textBecomesUTF8(argument: String, expected: String) {
        #expect(result("var bytes = new TextEncoder().encode(\(argument)); (bytes instanceof Uint8Array) + ':' + bytes.join()") == "true:" + expected)
    }

    @Test(arguments: [
        ("'abc'", 2, "2,2|97,98"), ("'a\\u20ac'", 3, "1,1|97,0,0"), ("'a\\u20ac'", 4, "2,4|97,226,130,172"),
        ("'\\ud83d\\udc4d!'", 4, "2,4|240,159,145,141"), ("''", 1, "0,0|0"),
    ])
    func encodingIntoAnArrayStopsAtAWholeCharacter(text: String, size: Int, expected: String) {
        #expect(result("var into = new Uint8Array(\(size)), r = new TextEncoder().encodeInto(\(text), into); r.read + ',' + r.written + '|' + into.join()") == expected)
    }

    @Test func aLongTextComesBackTheSame() {
        #expect(result("""
            var text = ''; for (var i = 0; i < 40000; i++) text += String.fromCodePoint(32 + i * 27 % 55000) + '\\ud83d\\udc4d';
            new TextDecoder().decode(new TextEncoder().encode(text)) === text ? 'same' : 'different'
        """) == "same")
    }

    // MARK: - TextDecoder

    @Test(arguments: [
        ("[]", ""), ("[97, 0xc3, 0xa9]", "61,e9"), ("[0xf0, 0x9f, 0x91, 0x8d]", "d83d,dc4d"), ("[0xef, 0xbb, 0xbf, 97]", "61"),
        ("[97, 0xef, 0xbb, 0xbf]", "61,feff"), ("[0xc0, 0x80]", "fffd,fffd"), ("[0xe0, 0x80, 97]", "fffd,fffd,61"), ("[0xe2, 0x82, 97]", "fffd,61"),
        ("[0xed, 0xa0, 0x80]", "fffd,fffd,fffd"), ("[0xf4, 0x90, 0x80, 0x80]", "fffd,fffd,fffd,fffd"), ("[0xe2, 0x82]", "fffd"), ("[0xff, 97]", "fffd,61"),
    ])
    func brokenUTF8GivesReplacementCharacters(bytes: String, expected: String) {
        #expect(result(units("new TextDecoder().decode(new Uint8Array(\(bytes)))")) == expected)
    }

    @Test(arguments: [
        ("'utf-16le'", "[0x61, 0, 0x3d, 0xd8, 0x4d, 0xdc]", "61,d83d,dc4d"), ("'utf-16'", "[0xff, 0xfe, 0x61, 0]", "61"),
        ("'utf-16be'", "[0, 0x61, 0xd8, 0x3d]", "61,fffd"), ("'utf-16le'", "[0x3d, 0xd8, 0x61, 0]", "fffd,61"), ("'utf-16le'", "[0x4d, 0xdc, 0x61]", "fffd,fffd"),
        ("'latin1'", "[0x41, 0x80, 0x81, 0x9f, 0xe9]", "41,20ac,81,178,e9"), ("' UTF8\\n'", "[0xc3, 0xa9]", "e9"),
    ])
    func otherEncodingsAreRead(label: String, bytes: String, expected: String) {
        #expect(result(units("new TextDecoder(\(label)).decode(new Uint8Array(\(bytes)))")) == expected)
    }

    @Test func piecesAreJoinedAcrossCalls() {
        #expect(result("""
            var d = new TextDecoder(), log = [];
            log.push(d.decode(new Uint8Array([0xef, 0xbb]), { stream: true }), d.decode(new Uint8Array([0xbf, 97, 0xe2, 0x82]), { stream: true }));
            log.push(d.decode(new Uint8Array([0xac]), { stream: true }), d.decode(new Uint8Array([0xe2]), { stream: true }), d.decode());
            log.push(d.decode(new Uint8Array([98])));
            log.join('|')
        """) == "|a|\u{20ac}||\u{fffd}|b")
    }

    @Test func fatalRefusesBrokenBytesAndStartsAgain() {
        #expect(result(IframePage.errorName + """
            ; var d = new TextDecoder('utf-8', { fatal: true });
            [nameOf(function () { d.decode(new Uint8Array([97, 0xff]), { stream: true }); }), d.decode(new Uint8Array([98])),
             nameOf(function () { d.decode(new Uint8Array([0xe2])); }), d.decode(new Uint8Array([99])), d.fatal, d.ignoreBOM, d.encoding].join()
        """) == "TypeError,b,TypeError,c,true,false,utf-8")
    }

    @Test(arguments: [
        ("new Uint8Array([97, 98]).buffer", "61,62"), ("new Uint8Array([97, 98, 99]).subarray(1)", "62,63"), ("new DataView(new Uint8Array([97, 98]).buffer, 1)", "62"),
        ("undefined", ""),
    ])
    func everyKindOfBufferIsRead(input: String, expected: String) {
        #expect(result(units("new TextDecoder().decode(\(input))")) == expected)
    }

    @Test(arguments: [
        ("new TextDecoder('nonsense')", "RangeError"), ("new TextDecoder('utf-7')", "RangeError"), ("new TextDecoder().decode('text')", "TypeError"),
        ("new TextDecoder().decode({})", "TypeError"), ("new TextDecoder().decode(null)", "TypeError"), ("TextDecoder()", "TypeError"), ("TextEncoder()", "TypeError"),
        ("new TextEncoder().encodeInto('a', [])", "TypeError"), ("TextDecoder.prototype.decode.call({})", "TypeError"),
    ])
    func misuseIsRefused(code: String, expected: String) {
        #expect(result(IframePage.errorName + "; nameOf(function () { \(code); })") == expected)
    }

    @Test func theMarkIsKeptWhenAsked() {
        #expect(result(units("new TextDecoder('utf-8', { ignoreBOM: true }).decode(new Uint8Array([0xef, 0xbb, 0xbf, 97]))")) == "feff,61")
    }

    // MARK: - Helpers

    private func units(_ text: String) -> String {
        return "\(text).split('').map(function (c) { return c.charCodeAt(0).toString(16); }).join()"
    }

    private func result(_ code: String) -> String? {
        return Self.js.evaluate(code)
    }
}
