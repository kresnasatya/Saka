import Foundation

struct ResourceState {
    var network: NetworkPolicy
    var loadedScripts: Set<String>
    var stylesheets: StylesheetResources
    var images: ImageResourceState

    init() {
        self.network = NetworkPolicy()
        self.loadedScripts = []
        self.stylesheets = StylesheetResources()
        self.images = ImageResourceState()
    }
}
