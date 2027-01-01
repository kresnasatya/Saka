// MARK: - ImagePlan

struct ImagePlan: Sendable {
    let load: ImageLoad
    let url: WebURL
    let timer: ResourceTimer?
}
