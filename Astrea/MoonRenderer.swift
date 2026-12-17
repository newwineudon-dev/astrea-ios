import UIKit

/// Lights a real full-Moon photograph for any phase: the photo gives the surface,
/// the phase angle and the direction of sunlight decide which part is lit.
final class MoonRenderer {
    static let shared: MoonRenderer? = {
        guard let u = resourceURL("moon_hi", "jpg"), let img = UIImage(contentsOfFile: u.path)?.cgImage else { return nil }
        return MoonRenderer(img)
    }()

    private let w: Int, h: Int
    private var tex: [UInt8]
    private var cx = 0.0, cy = 0.0, r = 1.0

    init(_ img: CGImage) {
        w = img.width; h = img.height
        tex = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        tex.withUnsafeMutableBytes { buf in
            let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            ctx?.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        // Find the lunar disk in the photo (it has a dark margin).
        var x0 = w, x1 = 0, y0 = h, y1 = 0
        for y in stride(from: 0, to: h, by: 2) {
            for x in stride(from: 0, to: w, by: 2) {
                let i = (y * w + x) * 4
                if Int(tex[i]) + Int(tex[i + 1]) + Int(tex[i + 2]) > 120 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) }
            }
        }
        cx = Double(x0 + x1) / 2; cy = Double(y0 + y1) / 2; r = Double(max(x1 - x0, y1 - y0)) / 2
    }

    /// - Parameters:
    ///   - phaseAngle: Sun–Moon–Earth angle in degrees (0 = full, 180 = new).
    ///   - limbAngle: direction of the bright limb on screen, degrees counter-clockwise from "up".
    ///   - rotation: rotation of the lunar surface on screen, degrees clockwise.
    func render(size: Int, phaseAngle: Double, limbAngle: Double, rotation: Double = 0) -> CGImage? {
        var out = [UInt8](repeating: 0, count: size * size * 4)
        let si = sin(phaseAngle * Astro.d2r), ci = cos(phaseAngle * Astro.d2r)
        let lx = -sin(limbAngle * Astro.d2r) * si, ly = -cos(limbAngle * Astro.d2r) * si, lz = ci
        let cq = cos(rotation * Astro.d2r), sq = sin(rotation * Astro.d2r)
        let half = Double(size) / 2, rad = half - 1
        let earthshine = phaseAngle > 100 ? 0.05 * ((phaseAngle - 100) / 80) : 0
        for py in 0..<size {
            let y = (Double(py) + 0.5 - half) / rad
            for px in 0..<size {
                let x = (Double(px) + 0.5 - half) / rad, rr = x * x + y * y
                if rr > 1 { continue }
                let z = (1 - rr).squareRoot()
                let tx = cq * x + sq * y, ty = -sq * x + cq * y
                let sx = min(w - 1, max(0, Int(cx + tx * r))), sy = min(h - 1, max(0, Int(cy + ty * r)))
                let ti = (sy * w + sx) * 4
                let d = x * lx + y * ly + z * lz
                let lit = min(1, smooth(-0.035, 0.09, d) * (0.9 + 0.1 * z) + earthshine) * 1.06
                let edge = min(1, (1 - rr.squareRoot()) * rad * 1.2)
                let o = (py * size + px) * 4
                // Premultiplied alpha.
                out[o] = UInt8(min(255, Double(tex[ti]) * lit * edge))
                out[o + 1] = UInt8(min(255, Double(tex[ti + 1]) * lit * 0.99 * edge))
                out[o + 2] = UInt8(min(255, Double(tex[ti + 2]) * lit * 0.95 * edge))
                out[o + 3] = UInt8(255 * edge)
            }
        }
        let data = Data(out) as CFData
        guard let prov = CGDataProvider(data: data) else { return nil }
        return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: prov, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Phase-only image (bright limb to the right while waxing), for lists and the calendar.
    private var thumbs: [Int: CGImage] = [:]
    private let lock = NSLock()
    func thumb(_ p: Double, size: Int = 96) -> CGImage? {
        let k = Int((((p.truncatingRemainder(dividingBy: 1)) + 1).truncatingRemainder(dividingBy: 1) * 60).rounded()) % 60
        lock.lock(); if let c = thumbs[k] { lock.unlock(); return c }; lock.unlock()
        let pp = Double(k) / 60, psi = pp <= 0.5 ? pp * 360 : (1 - pp) * 360
        let img = render(size: size, phaseAngle: 180 - psi, limbAngle: pp <= 0.5 ? 270 : 90)
        lock.lock(); thumbs[k] = img; lock.unlock()
        return img
    }

    private func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
}
