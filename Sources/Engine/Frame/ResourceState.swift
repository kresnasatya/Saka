import Foundation

struct ResourceState {
    var network: NetworkPolicy
    var scripts: ScriptResources
    var stylesheets: StylesheetResources
    var images: ImageResourceState

    init() {
        self.network = NetworkPolicy()
        self.scripts = ScriptResources()
        self.stylesheets = StylesheetResources()
        self.images = ImageResourceState()
    }
}
