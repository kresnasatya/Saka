// MARK: - DecodedImage

struct DecodedImage: Sendable {
    let plan: ImagePlan
    let image: FetchedImage?
}
