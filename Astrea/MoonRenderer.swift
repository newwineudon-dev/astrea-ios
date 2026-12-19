import UIKit

/// Draws small Moon pictures on the CPU from the real surface map (thumbnails, and the Moon on the sky map).
final class MoonRenderer {
    static let shared: MoonRenderer? = Pixels("moon_color", "webp", scale: 4).map { MoonRenderer($0) }

    private let tex: Pixels
    private let tone: [Double] = (0..<256).map { 255 * min(1, pow(Double($0) / 255, 1.9) * 1.45) }

    init(_ p: Pixels) { tex = p }

    /// - Parameters:
    ///   - chi: position angle of the bright limb; i: Sun–Moon–Earth angle (degrees).
    ///   - body: disc-to-Moon matrix from `Astro.moonGeom`; nil shows the mean near side, north up.
    ///   - roll: the position angle that points up on screen.
    func render(size: Int, chi: Double, i: Double, body: M3? = nil, roll: Double = 0) -> CGImage? {
        var out = [UInt8](repeating: 0, count: size * size * 4)
        let s = Astro.sunVec(chi, i), c = Astro.cosd(roll), n = Astro.sind(roll)
        let half = Double(size) / 2, rad = half - 1, w = tex.w, h = tex.h
        for py in 0..<size {
            let sy = (half - Double(py) - 0.5) / rad
            for px in 0..<size {
                let sx = (Double(px) + 0.5 - half) / rad, rr = sx * sx + sy * sy
                if rr > 1 { continue }
                let d = V3(c * sx - n * sy, n * sx + c * sy, (1 - rr).squareRoot())
                let m = body?.apply(d) ?? d
                let u = min(w - 1, max(0, Int((atan2(m.x, m.z) / (2 * .pi) + 0.5) * Double(w))))
                let v = min(h - 1, max(0, Int((0.5 - asin(min(1, max(-1, m.y))) / .pi) * Double(h))))
                let ti = (v * w + u) * 4, mu = d.x * s.x + d.y * s.y + d.z * s.z
                let k = mu > 0 ? min(1.3, 0.3 * mu + 1.4 * mu / (mu + d.z + 0.001)) : 0
                let edge = min(1, (1 - rr.squareRoot()) * rad * 1.2), o = (py * size + px) * 4
                for q in 0..<3 { out[o + q] = UInt8(min(255, max(0, (tone[Int(tex.data[ti + q])] * k + 5) * edge))) } // premultiplied
                out[o + 3] = UInt8(255 * edge)
            }
        }
        guard let prov = CGDataProvider(data: Data(out) as CFData) else { return nil }
        return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: prov, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Phase-only image (lit on the right while waxing), for lists and the calendar.
    private var thumbs: [Int: CGImage] = [:]
    private let lock = NSLock()
    func thumb(_ p: Double, size: Int = 96) -> CGImage? {
        let k = Int((((p.truncatingRemainder(dividingBy: 1)) + 1).truncatingRemainder(dividingBy: 1) * 60).rounded()) % 60
        lock.lock(); if let c = thumbs[k] { lock.unlock(); return c }; lock.unlock()
        let pp = Double(k) / 60, psi = pp <= 0.5 ? pp * 360 : (1 - pp) * 360
        let img = render(size: size, chi: pp <= 0.5 ? 270 : 90, i: 180 - psi)
        lock.lock(); thumbs[k] = img; lock.unlock()
        return img
    }
}
