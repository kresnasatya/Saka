// MARK: - StyleWork

struct StyleWork {
    var styles: [StyleFields]
    var marks: [StyleMarks]
    var cascade: StyleRun?
}

// MARK: - StyleRun

struct StyleRun {
    let snapshot: StyleSnapshot
    let cascade: StyleCascade
    let watches: StyleWatches
}
