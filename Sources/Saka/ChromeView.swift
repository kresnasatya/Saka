import Engine
import SwiftUI

struct ChromeView<Page: View>: View {
    let model: BrowserModel
    let bookmarks: Bookmarks
    let addressFocus: AddressFocus
    let page: Page

    init(model: BrowserModel, bookmarks: Bookmarks, addressFocus: AddressFocus, @ViewBuilder page: () -> Page) {
        self.model = model
        self.bookmarks = bookmarks
        self.addressFocus = addressFocus
        self.page = page()
    }

    var body: some View {
        VStack(spacing: 0) {
            TabStrip(model: model)
            Divider()
            DidYouMeanBar(model: model)
            page
        }
        .toolbar {
            BrowserToolbar(model: model, bookmarks: bookmarks, addressFocus: addressFocus)
        }
    }
}
