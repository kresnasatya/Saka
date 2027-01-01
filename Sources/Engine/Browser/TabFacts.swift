// MARK: - TabFacts

struct TabFacts: Sendable, Equatable {
    var url: WebURL? = nil
    var title: String = ""
    var isSecure: Bool = false
    var isNotSecure: Bool = false
    var isLoaded: Bool = false
    var isLoading: Bool = false
    var didYouMean: WebURL? = nil
    var canGoBack: Bool = false
    var canGoForward: Bool = false

    static func == (left: TabFacts, right: TabFacts) -> Bool {
        return left.url?.toString() == right.url?.toString() && left.title == right.title && left.isSecure == right.isSecure
            && left.isNotSecure == right.isNotSecure && left.isLoaded == right.isLoaded && left.isLoading == right.isLoading
            && left.didYouMean?.toString() == right.didYouMean?.toString() && left.canGoBack == right.canGoBack
            && left.canGoForward == right.canGoForward
    }
}
