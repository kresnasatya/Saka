// MARK: - HTMLVideoElement

// HTML §4.8.8: Saka loads no video, so none has a size.
["videoWidth", "videoHeight"].forEach(function (name) {
  __defineOn([HTMLVideoElement], name, { get: function () { __handleOf(this); return 0; } });
});
