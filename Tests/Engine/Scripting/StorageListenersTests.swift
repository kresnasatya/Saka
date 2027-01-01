import Foundation
import Testing

@testable import Engine

struct StorageListenersTests {
    private final class Heard: @unchecked Sendable {
        private let lock: NSLock = NSLock()
        private var documents: [ObjectIdentifier] = []

        var count: Int { lock.withLock({ documents.count }) }

        func note(_ document: ObjectIdentifier) {
            lock.withLock({ documents.append(document) })
        }
    }

    private final class Document: Sendable {}

    private func message(from sender: Document) -> StorageMessage {
        let change: StorageChange = StorageChange(key: "k", oldValue: nil, newValue: "v", url: "https://a.example/")
        return StorageMessage(change: change, kind: .local, scope: StorageScope(origin: "https://a.example", tab: nil), sender: ObjectIdentifier(sender))
    }

    @Test func everyDocumentButTheWriterIsTold() {
        let listeners: StorageListeners = StorageListeners()
        let writer: Document = Document()
        let readers: [Document] = [Document(), Document()]
        let heard: Heard = Heard()
        for document: Document in [writer] + readers {
            listeners.add(ObjectIdentifier(document), { (_: StorageMessage) -> Void in heard.note(ObjectIdentifier(document)) })
        }
        listeners.broadcast(message(from: writer))
        #expect(heard.count == 2)
    }

    @Test func aRemovedDocumentHearsNothing() {
        let listeners: StorageListeners = StorageListeners()
        let writer: Document = Document()
        let gone: Document = Document()
        let heard: Heard = Heard()
        listeners.add(ObjectIdentifier(gone), { (_: StorageMessage) -> Void in heard.note(ObjectIdentifier(gone)) })
        listeners.remove(ObjectIdentifier(gone))
        listeners.broadcast(message(from: writer))
        #expect(heard.count == 0)
    }

    @Test func documentsComingAndGoingWhileOthersBroadcastAreAllHandled() {
        let listeners: StorageListeners = StorageListeners()
        let reader: Document = Document()
        let heard: Heard = Heard()
        listeners.add(ObjectIdentifier(reader), { (_: StorageMessage) -> Void in heard.note(ObjectIdentifier(reader)) })
        DispatchQueue.concurrentPerform(iterations: 4) { (thread: Int) -> Void in
            for _ in 0..<500 {
                if thread % 2 == 0 {
                    listeners.broadcast(message(from: Document()))
                } else {
                    let visitor: Document = Document()
                    listeners.add(ObjectIdentifier(visitor), { (_: StorageMessage) -> Void in })
                    listeners.remove(ObjectIdentifier(visitor))
                }
            }
        }
        #expect(heard.count == 1000)
    }

    @Test func storageIsSharedByOriginAndSessionStorageByTabToo() {
        let tab: Document = Document()
        let other: Document = Document()
        let here: StorageScope = StorageScope(origin: "https://a.example", tab: ObjectIdentifier(tab))
        let sameSite: StorageScope = StorageScope(origin: "https://a.example", tab: ObjectIdentifier(other))
        let otherSite: StorageScope = StorageScope(origin: "https://b.example", tab: ObjectIdentifier(tab))
        #expect(here.isShared(.local, with: sameSite))
        #expect(!here.isShared(.session, with: sameSite))
        #expect(here.isShared(.session, with: here))
        #expect(!here.isShared(.local, with: otherSite))
    }
}
