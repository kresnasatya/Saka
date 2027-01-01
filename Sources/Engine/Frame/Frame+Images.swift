import Foundation

// MARK: - Images of the page

extension Frame {
    func imagesOfNewPage(_ elements: [ElementRef]) -> [ImageLoad] {
        return elements.compactMap({ (element: ElementRef) -> ImageLoad? in
            guard let load: ImageLoad = beginImage(element.id) else {
                showImage(nil, in: element)
                return nil
            }
            return waitsToBeNear(load) ? nil : load
        })
    }

    func planImages(_ loads: [ImageLoad]) -> (plans: [ImagePlan], blocked: [ImageLoad]) {
        var plans: [ImagePlan] = []
        var blocked: [ImageLoad] = []
        for load: ImageLoad in loads {
            guard let url: WebURL = load.request.url, allowedLoad(url, for: .image, by: load.element) else {
                blocked.append(load)
                continue
            }
            plans.append(ImagePlan(load: load, url: url, timer: ResourceTimer.make(for: url, initiator: "img")))
        }
        return (plans, blocked)
    }

    nonisolated static func decodeImages(_ plans: [ImagePlan]) async -> [DecodedImage] {
        var result: [DecodedImage] = []
        await withTaskGroup(of: DecodedImage.self) { group in
            for plan: ImagePlan in plans {
                group.addTask(operation: {
                    return DecodedImage(plan: plan, image: await decodeImage(url: plan.url, plan.load.content, referrer: plan.load.referrer, timer: plan.timer))
                })
            }
            for await decoded: DecodedImage in group { result.append(decoded) }
        }
        return result
    }

    func collectImages(_ decoded: [DecodedImage], blocked: [ImageLoad], _ runtime: JSRuntime?) -> [(load: ImageLoad, image: FetchedImage?)] {
        var result: [(load: ImageLoad, image: FetchedImage?)] = blocked.map({ (load: $0, image: nil) })
        for item: DecodedImage in decoded {
            report(item.plan.timer, to: runtime)
            result.append((item.plan.load, item.image))
        }
        return result
    }

    func showImages(_ images: [(load: ImageLoad, image: FetchedImage?)]) {
        for (load, image) in images where state.document.resources.images.requests.isLatest(load.request, of: load.element) {
            guard let element: ElementRef = dom.ref(load.element).element else { continue }
            state.document.resources.images.requests.setState(image == nil ? .broken : .complete, of: load.element)
            showImage(image, in: element)
            LayoutInvalidation.imageChanged(element.ref)
        }
    }

    func announceImage(_ load: ImageLoad) {
        guard let js, state.document.resources.images.requests.isLatest(load.request, of: load.element), dom.contains(load.element) else { return }
        switch state.document.resources.images.requests.pairs[load.element]?.current.state {
        case .complete: js.dispatchLoad(dom.ref(load.element))
        case .broken: js.dispatchError(dom.ref(load.element))
        default: break
        }
    }

    private func showImage(_ fetched: FetchedImage?, in element: ElementRef) {
        let shown: PageImage? = fetched.map({ PageImage(image: $0.image, isReadable: canRead(imageFrom: $0.addresses)) })
            ?? BrokenImage.replacement(for: element.attributes).map({ PageImage(image: $0, isReadable: false) })
        element.dom.setPageImage(shown, of: element.id)
    }
}

// MARK: - Images of scripts

extension Frame {
    // HTML §4.8.4.3.2 "relevant mutations"
    func imageSourceChanged(_ id: NodeID) {
        guard dom.ownerDocument(of: id) == nil, let element: ElementRef = dom.ref(id).element else { return }
        guard element.attributes["src"] != nil else {
            state.document.resources.images.requests.forget(id)
            showImage(nil, in: element)
            LayoutInvalidation.imageChanged(element.ref)
            setNeedsLayout()
            return
        }
        guard let load: ImageLoad = beginImage(id) else { return }
        // HTML §4.8.4.3.5: the rest waits for the script, which may still change the image.
        let runtime: JSRuntime? = js
        perform({ (frame: Frame) -> Void in
            guard frame.js === runtime, frame.state.document.resources.images.requests.isLatest(load.request, of: id) else { return }
            if load.request.url != nil, frame.waitsToBeNear(load) {
                frame.requestAnimationFrame()
                return
            }
            frame.loadImage(load)
        })
    }

    // HTML §2.5.7: an image that no longer waits is loaded at once.
    func imageLoadingChanged(_ id: NodeID) {
        guard let element: ElementRef = dom.ref(id).element, ImageLoading(attributes: element.attributes) == .eager,
            let request: ImageRequest = state.document.resources.images.requests.pairs[id]?.latest, request.state == .waitingToBeNear
        else { return }
        loadImage(imageLoad(request, for: id))
    }

    func imageState(of id: NodeID) -> [Double] {
        let pair: ImageRequests.Pair? = state.document.resources.images.requests.pairs[id]
        let isFinished: Bool = pair?.latest.state.isFinished ?? (dom.attribute("src", of: id) == nil)
        guard pair?.current.state == .complete, let image: any BrowserImage = dom.ref(id).element?.image else {
            return [isFinished ? 1 : 0, 0, 0]
        }
        return [isFinished ? 1 : 0, Double(image.width), Double(image.height)]
    }

    func loadNewImages(in root: NodeID) {
        guard dom.ownerDocument(of: root) == nil else { return }
        let images: [NodeID] = (dom.tag(of: root) == "img" ? [root] : []) + dom.descendants(of: root, tag: "img")
        for id: NodeID in images where state.document.resources.images.requests.pairs[id] == nil && dom.attribute("src", of: id) != nil {
            imageSourceChanged(id)
        }
    }

    func adoptImage(_ new: NodeID, from old: NodeID, of source: Frame) {
        let request: ImageRequest? = source.state.document.resources.images.requests.pairs[old]?.latest
        source.state.document.resources.images.requests.forget(old)
        if let request: ImageRequest, request.state.isFinished {
            state.document.resources.images.requests.adopt(request, for: new)
        } else {
            loadNewImages(in: new)
        }
    }

    func loadLazyImages() {
        let region: ImageLoadingRegion = ImageLoadingRegion(scroll: scroll, viewportHeight: frameHeight, margin: frameHeight)
        var remaining: [NodeID] = []
        for id: NodeID in state.document.resources.images.lazy {
            guard let request: ImageRequest = state.document.resources.images.requests.pairs[id]?.latest, request.state == .waitingToBeNear else { continue }
            guard let tree: LayoutTree = dom.layout?.tree, let layoutID: LayoutID = dom.ref(id).layoutID,
                region.contains(CommittedGeometry.read({ tree.absoluteBounds(layoutID) }))
            else {
                remaining.append(id)
                continue
            }
            loadImage(imageLoad(request, for: id))
        }
        state.document.resources.images.lazy = remaining
    }

    private func beginImage(_ id: NodeID) -> ImageLoad? {
        guard let source: String = dom.attribute("src", of: id), let base: WebURL = baseURL else { return nil }
        let url: WebURL? = source.isEmpty ? nil : Self.imageAddress(source, on: base)
        return state.document.resources.images.requests.begin(url, for: id).map({ imageLoad($0, for: id) })
    }

    private func imageLoad(_ request: ImageRequest, for id: NodeID) -> ImageLoad {
        return ImageLoad(element: id, request: request, referrer: request.url.flatMap({ effectiveReferrer(for: $0) }), content: self.request(for: .image))
    }

    private func waitsToBeNear(_ load: ImageLoad) -> Bool {
        guard load.request.url != nil, ImageLoading(attributes: dom.attributes(of: load.element) ?? [:]) == .lazy else { return false }
        state.document.resources.images.requests.setState(.waitingToBeNear, of: load.element)
        if !state.document.resources.images.lazy.contains(load.element) { state.document.resources.images.lazy.append(load.element) }
        return true
    }

    private func loadImage(_ load: ImageLoad) {
        guard let tab else { return }
        state.document.resources.images.requests.setState(load.request.url == nil ? .broken : .loading, of: load.element)
        let runtime: JSRuntime? = js
        tab.loadStarted()
        let (plans, blocked): ([ImagePlan], [ImageLoad]) = planImages([load])
        let fetched: PageWork? = fetch({ await Self.decodeImages(plans) }, then: { (frame: Frame, decoded: [DecodedImage]) -> Void in
            let images: [(load: ImageLoad, image: FetchedImage?)] = frame.collectImages(decoded, blocked: blocked, runtime)
            guard frame.js === runtime, runtime?.isAttached == true else { return }
            frame.showImages(images)
            frame.setNeedsLayout()
            frame.announceImage(load)
        })
        fetched?.whenEnded({ [weak tab] in MainActor.assumeIsolated({ tab?.loadEnded() }) })
        if let fetched { state.document.resources.images.requests.track(fetched, of: load.element) }
    }
}

// MARK: - Fetching images

extension Frame {
    // URL Standard §4.4 "scheme state": a data URL stands for itself.
    static func imageAddress(_ source: String, on base: WebURL) -> WebURL {
        let source: String = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard source.prefix(5).lowercased() == "data:" else { return base.resolve(source) }
        return WebURL("data:\(source.dropFirst(5))")
    }

    nonisolated static func decodeImage(url: WebURL, _ content: RequestContent, referrer: WebURL?, timer: ResourceTimer?) async -> FetchedImage? {
        guard let (_, headers, data, addresses) = try? await url.requestRawBytes(content, referrer: referrer, timer: timer) else { return nil }
        return ImageFile.decode(data, contentType: headers["content-type"], path: url.path).map({ FetchedImage(image: $0, addresses: addresses) })
    }

    // HTML §4.12.5.6 and Fetch §2.2.6: one address of another origin on the way is enough.
    func canRead(imageFrom addresses: [WebURL]) -> Bool {
        return !addresses.isEmpty && addresses.allSatisfy({ (address: WebURL) -> Bool in
            address.scheme == "data" || origin.isOrigin(of: address) || address.blobEntry.map({ $0.origin.isSameOrigin(as: origin) }) == true
        })
    }
}
