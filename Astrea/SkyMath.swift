import CoreGraphics
import simd

typealias V3 = SIMD3<Double>

extension SIMD3 where Scalar == Double {
    var unit: V3 { let l = simd_length(self); return l > 1e-12 ? self / l : self }
}

/// Turns equatorial unit vectors into horizon vectors (x east, y north, z up) for one moment and place.
struct EqToHorizon {
    let cL, sL, cP, sP: Double
    init(lst: Double, lat: Double) {
        cL = cos(lst * Astro.d2r); sL = sin(lst * Astro.d2r); cP = cos(lat * Astro.d2r); sP = sin(lat * Astro.d2r)
    }
    func apply(_ v: V3) -> V3 {
        let cosH = cL * v.x + sL * v.y, sinH = sL * v.x - cL * v.y   // cos(dec)·cos(H), cos(dec)·sin(H)
        return V3(-sinH, v.z * cP - cosH * sP, v.z * sP + cosH * cP)
    }
}

/// A camera looking along f with screen-up u. Stereographic for the map, gnomonic for camera mode.
struct Projector {
    let f, r, u: V3
    let w, h: Double
    let focal: Double
    let gnomonic: Bool

    init(f f0: V3, u u0: V3, w: Double, h: Double, focal: Double, gnomonic: Bool) {
        f = f0.unit
        let rr = simd_cross(f, u0).unit
        r = rr; u = simd_cross(rr, f)
        self.w = w; self.h = h; self.focal = focal; self.gnomonic = gnomonic
    }

    func project(_ v: V3) -> CGPoint? {
        let d = simd_dot(v, f)
        let k: Double
        if gnomonic { if d < 0.05 { return nil }; k = 1 / d } else { if d < -0.94 { return nil }; k = 2 / (1 + d) }
        let x = w / 2 + focal * k * simd_dot(v, r), y = h / 2 - focal * k * simd_dot(v, u)
        guard x > -200, x < w + 200, y > -200, y < h + 200 else { return nil }
        return CGPoint(x: x, y: y)
    }

    /// Stereographic projection without clipping, for the horizon circle.
    func raw(_ v: V3) -> CGPoint? {
        let d = simd_dot(v, f); if d < -0.999 { return nil }
        let k = 2 / (1 + d)
        return CGPoint(x: w / 2 + focal * k * simd_dot(v, r), y: h / 2 - focal * k * simd_dot(v, u))
    }

    /// Focal length (points) giving a horizontal field of view of fovDeg.
    static func focal(w: Double, fov: Double, gnomonic: Bool) -> Double {
        gnomonic ? (w / 2) / tan(fov / 2 * Astro.d2r) : (w / 2) / (2 * tan(fov / 4 * Astro.d2r))
    }

    static func look(az: Double, alt: Double) -> (V3, V3) { (Astro.dirV(az, alt), Astro.dirV(az, alt + 90)) }
}

/// Rotates a vector about the vertical by deg (clockwise seen from above), e.g. to correct a compass heading.
func rotZ(_ v: V3, _ deg: Double) -> V3 {
    let c = cos(deg * Astro.d2r), s = sin(deg * Astro.d2r)
    return V3(v.x * c + v.y * s, v.y * c - v.x * s, v.z)
}

func azAlt(_ v: V3) -> (az: Double, alt: Double) { (Astro.norm(Astro.atan2d(v.x, v.y)), Astro.asind(v.z)) }
