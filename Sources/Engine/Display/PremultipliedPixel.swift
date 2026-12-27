// MARK: - PremultipliedPixel

// HTML §4.12.5.7: the bitmap holds colors multiplied by their alpha, and a script sees them without that.
enum PremultipliedPixel {
    static func straight(_ pixel: UInt32) -> UInt32 {
        let alpha: UInt32 = pixel >> 24
        guard alpha > 0, alpha < 255 else { return alpha == 0 ? 0 : pixel }
        return mapColors(of: pixel, { min(255, ($0 * 255 + alpha / 2) / alpha) })
    }

    static func premultiplied(_ pixel: UInt32) -> UInt32 {
        let alpha: UInt32 = pixel >> 24
        guard alpha < 255 else { return pixel }
        return mapColors(of: pixel, { ($0 * alpha + 127) / 255 })
    }

    private static func mapColors(of pixel: UInt32, _ change: (UInt32) -> UInt32) -> UInt32 {
        let red: UInt32 = change(pixel & 255)
        let green: UInt32 = change(pixel >> 8 & 255)
        let blue: UInt32 = change(pixel >> 16 & 255)
        return red | green << 8 | blue << 16 | pixel & 0xFF00_0000
    }
}
