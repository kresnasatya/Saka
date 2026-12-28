import Foundation
import Testing

@testable import Engine

struct DataURLTests {
    // Fetch §6 "data: URL processor"
    @Test(arguments: [
        ("data:text/html,a%20b", "text/html", "a b"), ("data:,x", "text/plain;charset=US-ASCII", "x"), ("data:;charset=utf-8,x", "text/plain;charset=utf-8", "x"), ("data:a/b;base64,aGk=", "a/b", "hi"),
        ("data:a/b; BASE64,aG%6B", "a/b", "hi"), ("data:a/b;base64,a G k", "a/b", "hi"), ("data:a/b,100%", "a/b", "100%"),
    ])
    func theTypeAndTheBytesAreRead(address: String, type: String, text: String) throws {
        let found: DataURL = try #require(DataURL(WebURL(address)))
        #expect(found.type == type)
        #expect(String(decoding: found.body, as: UTF8.self) == text)
    }

    @Test(arguments: ["data:a/b;base64,!!!", "https://a.example/"])
    func whatIsNotADataAddressIsRefused(address: String) {
        #expect(DataURL(WebURL(address)) == nil)
    }
}
