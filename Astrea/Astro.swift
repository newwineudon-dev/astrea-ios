import Foundation
import simd

/// Positions of the Sun, Moon and planets (Paul Schlyter's method), ported from the ASTRÉA web page.
/// Accuracy is about 1–2 arcminutes; rise and set times within a few minutes.
/// Times are epoch milliseconds (UTC). Angles are degrees.
enum Astro {
    static let d2r = Double.pi / 180
    static let r2d = 180 / Double.pi
    static let day = 86_400_000.0
    static let syn = 29.530589

    static func sind(_ x: Double) -> Double { sin(x * d2r) }
    static func cosd(_ x: Double) -> Double { cos(x * d2r) }
    static func tand(_ x: Double) -> Double { tan(x * d2r) }
    static func asind(_ x: Double) -> Double { asin(min(1, max(-1, x))) * r2d }
    static func acosd(_ x: Double) -> Double { acos(min(1, max(-1, x))) * r2d }
    static func atan2d(_ y: Double, _ x: Double) -> Double { atan2(y, x) * r2d }
    static func norm(_ a: Double) -> Double { let b = a.truncatingRemainder(dividingBy: 360); return b < 0 ? b + 360 : b }
    static func n180(_ a: Double) -> Double { let b = norm(a); return b > 180 ? b - 360 : b }
    static func dayNum(_ t: Double) -> Double { t / day + 2440587.5 - 2451543.5 }

    private static let el: [String: [Double]] = [
        "mercury": [48.3313, 3.24587e-5, 7.0047, 5e-8, 29.1241, 1.01444e-5, 0.387098, 0, 0.205635, 5.59e-10, 168.6562, 4.0923344368],
        "venus": [76.6799, 2.4659e-5, 3.3946, 2.75e-8, 54.891, 1.38374e-5, 0.72333, 0, 0.006773, -1.302e-9, 48.0052, 1.6021302244],
        "mars": [49.5574, 2.11081e-5, 1.8497, -1.78e-8, 286.5016, 2.92961e-5, 1.523688, 0, 0.093405, 2.516e-9, 18.6021, 0.5240207766],
        "jupiter": [100.4542, 2.76854e-5, 1.303, -1.557e-7, 273.8777, 1.64505e-5, 5.20256, 0, 0.048498, 4.469e-9, 19.895, 0.0830853001],
        "saturn": [113.6634, 2.3898e-5, 2.4886, -1.081e-7, 339.3939, 2.97661e-5, 9.55475, 0, 0.055546, -9.499e-9, 316.967, 0.0334442282],
        "uranus": [74.0005, 1.3978e-5, 0.7733, 1.9e-8, 96.6612, 3.0565e-5, 19.18171, -1.55e-8, 0.047318, 7.45e-9, 142.5905, 0.011725806],
        "neptune": [131.7806, 3.0173e-5, 1.77, -2.55e-7, 272.8461, -6.027e-6, 30.05826, 3.313e-8, 0.008606, 2.15e-9, 260.2471, 0.005995147],
        "moon": [125.1228, -0.0529538083, 5.1454, 0, 318.0634, 0.1643573223, 60.2666, 0, 0.0549, 0, 115.3654, 13.0649929509],
    ]

    private static func kep(_ m: Double, _ e: Double) -> Double {
        var ea = m + r2d * e * sind(m) * (1 + e * cosd(m))
        for _ in 0..<6 { ea -= (ea - r2d * e * sind(ea) - m) / (1 - e * cosd(ea)) }
        return ea
    }

    private struct Orb { let x, y, z, m, n, w: Double }

    private static func orb(_ e: [Double], _ d: Double) -> Orb {
        let n = e[0] + e[1] * d, i = e[2] + e[3] * d, w = e[4] + e[5] * d
        let a = e[6] + e[7] * d, ec = e[8] + e[9] * d, m = norm(e[10] + e[11] * d)
        let ea = kep(m, ec)
        let xv = a * (cosd(ea) - ec), yv = a * (1 - ec * ec).squareRoot() * sind(ea)
        let v = atan2d(yv, xv), r = hypot(xv, yv), u = v + w
        return Orb(x: r * (cosd(n) * cosd(u) - sind(n) * sind(u) * cosd(i)),
                   y: r * (sind(n) * cosd(u) + cosd(n) * sind(u) * cosd(i)),
                   z: r * sind(u) * sind(i), m: m, n: n, w: w)
    }

    struct Pos { let lon, lat, r, ra, dec: Double }
    private struct SunRaw { let lon, r, m, l, x, y: Double }

    private static func sunP(_ d: Double) -> SunRaw {
        let w = 282.9404 + 4.70935e-5 * d, e = 0.016709 - 1.151e-9 * d, m = norm(356.047 + 0.9856002585 * d)
        let ea = kep(m, e)
        let xv = cosd(ea) - e, yv = (1 - e * e).squareRoot() * sind(ea)
        let v = atan2d(yv, xv), r = hypot(xv, yv), lon = norm(v + w)
        return SunRaw(lon: lon, r: r, m: m, l: norm(w + m), x: r * cosd(lon), y: r * sind(lon))
    }

    private static func moonP(_ d: Double) -> (Double, Double, Double) {
        let o = orb(el["moon"]!, d), s = sunP(d)
        var lon = atan2d(o.y, o.x), lat = atan2d(o.z, hypot(o.x, o.y)), r = (o.x * o.x + o.y * o.y + o.z * o.z).squareRoot()
        let mm = o.m, ms = s.m, lm = norm(o.n + o.w + o.m), dd = lm - s.l, f = lm - o.n
        var dl = -1.274 * sind(mm - 2 * dd) + 0.658 * sind(2 * dd) - 0.186 * sind(ms) - 0.059 * sind(2 * mm - 2 * dd)
        dl += -0.057 * sind(mm - 2 * dd + ms) + 0.053 * sind(mm + 2 * dd) + 0.046 * sind(2 * dd - ms) + 0.041 * sind(mm - ms)
        dl += -0.035 * sind(dd) - 0.031 * sind(mm + ms) - 0.015 * sind(2 * f - 2 * dd) + 0.011 * sind(mm - 4 * dd)
        lon += dl
        lat += -0.173 * sind(f - 2 * dd) - 0.055 * sind(mm - f - 2 * dd) - 0.046 * sind(mm + f - 2 * dd) + 0.033 * sind(f + 2 * dd) + 0.017 * sind(2 * mm + f)
        r += -0.58 * cosd(mm - 2 * dd) - 0.46 * cosd(2 * dd)
        return (norm(lon), lat, r)
    }

    private static func planetP(_ name: String, _ d: Double) -> (Double, Double, Double) {
        let o = orb(el[name]!, d)
        var x0 = o.x, y0 = o.y, z0 = o.z
        if name == "jupiter" || name == "saturn" || name == "uranus" {
            let mj = norm(19.895 + 0.0830853001 * d), ms = norm(316.967 + 0.0334442282 * d), mu = norm(142.5905 + 0.011725806 * d)
            var lon = atan2d(o.y, o.x), lat = atan2d(o.z, hypot(o.x, o.y))
            let r = (o.x * o.x + o.y * o.y + o.z * o.z).squareRoot()
            switch name {
            case "jupiter":
                lon += -0.332 * sind(2 * mj - 5 * ms - 67.6) - 0.056 * sind(2 * mj - 2 * ms + 21) + 0.042 * sind(3 * mj - 5 * ms + 21)
                lon += -0.036 * sind(mj - 2 * ms) + 0.022 * cosd(mj - ms) + 0.023 * sind(2 * mj - 3 * ms + 52) - 0.016 * sind(mj - 5 * ms - 69)
            case "saturn":
                lon += 0.812 * sind(2 * mj - 5 * ms - 67.6) - 0.229 * cosd(2 * mj - 4 * ms - 2) + 0.119 * sind(mj - 2 * ms - 3)
                lon += 0.046 * sind(2 * mj - 6 * ms - 69) + 0.014 * sind(mj - 3 * ms + 32)
                lat += -0.02 * cosd(2 * mj - 4 * ms - 2) + 0.018 * sind(2 * mj - 6 * ms - 49)
            default:
                lon += 0.04 * sind(ms - 2 * mu + 6) + 0.035 * sind(ms - 3 * mu + 33) - 0.015 * sind(mj - mu + 20)
            }
            x0 = r * cosd(lat) * cosd(lon); y0 = r * cosd(lat) * sind(lon); z0 = r * sind(lat)
        }
        let s = sunP(d)
        let x = x0 + s.x, y = y0 + s.y, z = z0
        return (norm(atan2d(y, x)), atan2d(z, hypot(x, y)), (x * x + y * y + z * z).squareRoot())
    }

    static func toEq(_ lon: Double, _ lat: Double, _ d: Double) -> (Double, Double) {
        let ec = 23.4393 - 3.563e-7 * d
        let x = cosd(lat) * cosd(lon), y = cosd(lat) * sind(lon), z = sind(lat)
        let ye = y * cosd(ec) - z * sind(ec), ze = y * sind(ec) + z * cosd(ec)
        return (norm(atan2d(ye, x)), atan2d(ze, hypot(x, ye)))
    }

    static func pos(_ name: String, _ t: Double) -> Pos {
        let d = dayNum(t)
        let p: (Double, Double, Double)
        switch name {
        case "sun": let s = sunP(d); p = (s.lon, 0, s.r)
        case "moon": p = moonP(d)
        default: p = planetP(name, d)
        }
        let (ra, dec) = toEq(p.0, p.1, d)
        return Pos(lon: p.0, lat: p.1, r: p.2, ra: ra, dec: dec)
    }

    static func lst(_ t: Double, _ lon: Double) -> Double { norm(280.46061837 + 360.98564736629 * (t / day + 2440587.5 - 2451545) + lon) }

    struct AltAz { var alt, az: Double }

    static func horiz(_ ra: Double, _ dec: Double, _ lst: Double, _ lat: Double) -> AltAz {
        let h = lst - ra
        let alt = asind(sind(lat) * sind(dec) + cosd(lat) * cosd(dec) * cosd(h))
        let az = norm(atan2d(sind(h), cosd(h) * sind(lat) - tand(dec) * cosd(lat)) + 180)
        return AltAz(alt: alt, az: az)
    }

    static func altaz(_ name: String, _ t: Double, _ lat: Double, _ lon: Double) -> AltAz {
        let p = pos(name, t)
        var h = horiz(p.ra, p.dec, lst(t, lon), lat)
        if name == "moon" { h.alt -= asind(1 / p.r) * cosd(h.alt) }
        return h
    }

    struct RiseSet { let rise: Double?, set: Double? }

    static func riseSet(_ name: String, _ t0: Double, _ t1: Double, _ lat: Double, _ lon: Double) -> RiseSet {
        let h0 = (name == "sun" || name == "moon") ? -0.833 : -0.5667
        let n = Int(((t1 - t0) / 6e5).rounded()), st = (t1 - t0) / Double(n)
        var pv = altaz(name, t0, lat, lon).alt - h0
        var rise: Double? = nil, set: Double? = nil
        for k in 1...n {
            let t = t0 + Double(k) * st, c = altaz(name, t, lat, lon).alt - h0
            if pv < 0 && c >= 0 && rise == nil { rise = t - st + st * (-pv / (c - pv)) }
            if pv >= 0 && c < 0 && set == nil { set = t - st + st * (pv / (pv - c)) }
            pv = c
        }
        return RiseSet(rise: rise, set: set)
    }

    struct Phase { let p, illum, age, distKm: Double }

    static func phase(_ t: Double) -> Phase {
        let d = dayNum(t), s = sunP(d), (mlon, mlat, mr) = moonP(d)
        let elong = acosd(cosd(mlat) * cosd(mlon - s.lon))
        let p = norm(mlon - s.lon) / 360
        return Phase(p: p, illum: (1 - cosd(elong)) / 2, age: p * syn, distKm: mr * 6378.14)
    }

    static func findPhase(_ target: Double, _ start: Double) -> Double {
        var t = start
        for _ in 0..<12 {
            let d = dayNum(t), f = n180(moonP(d).0 - sunP(d).lon - target)
            t -= f / 12.1907 * day
            if abs(f) < 1e-4 { break }
        }
        return t
    }

    struct Quarter: Hashable { let t: Double; let q: Int }

    static func phasesFrom(_ t: Double, _ n: Int) -> [Quarter] {
        let p = phase(t).p
        var out: [Quarter] = [], k = Int(floor(p * 4)) + 1
        while out.count < n && k < n * 4 + 8 {
            let tt = findPhase(Double(k % 4) * 90, t + (Double(k) / 4 - p) * syn * day)
            if tt > t { out.append(Quarter(t: tt, q: k % 4)) }
            k += 1
        }
        return out
    }

    struct MoonGeom {
        /// Bright-limb position angle (from celestial north through east), phase angle and parallactic angle.
        let chi, i, q, alt, illum: Double
        /// Position angle of the Moon's north pole, and the sub-Earth point (optical libration).
        let pa, libLon, libLat: Double
        /// Turns a vector on the visible disc (x west, y north, z towards Earth) into lunar coordinates.
        let body: M3
        let moon: Pos, sun: Pos
    }

    /// Precession from J2000 to the equator and equinox of date (IAU 1976).
    static func precession(_ t: Double) -> M3 {
        let c = (t / day + 2440587.5 - 2451545) / 36525, c2 = c * c, c3 = c2 * c
        let a = (2306.2181 * c + 0.30188 * c2 + 0.017998 * c3) / 3600
        let z = (2306.2181 * c + 1.09468 * c2 + 0.018203 * c3) / 3600
        let h = (2004.3109 * c - 0.42665 * c2 - 0.041833 * c3) / 3600
        let ca = cosd(a), sa = sind(a), cz = cosd(z), sz = sind(z), ch = cosd(h), sh = sind(h)
        return M3(V3(ca * ch * cz - sa * sz, -sa * ch * cz - ca * sz, -sh * cz),
                  V3(ca * ch * sz + sa * cz, -sa * ch * sz + ca * cz, -sh * sz),
                  V3(ca * sh, -sa * sh, ch))
    }

    /// Direction of the Sun seen from the Moon, in the disc frame.
    static func sunVec(_ chi: Double, _ i: Double) -> V3 { V3(-sind(chi) * sind(i), cosd(chi) * sind(i), cosd(i)) }

    static func moonGeom(_ t: Double, _ lat: Double, _ lon: Double) -> MoonGeom {
        let s = pos("sun", t), m = pos("moon", t), da = s.ra - m.ra
        let chi = atan2d(cosd(s.dec) * sind(da), sind(s.dec) * cosd(m.dec) - cosd(s.dec) * sind(m.dec) * cosd(da))
        let psi = acosd(sind(s.dec) * sind(m.dec) + cosd(s.dec) * cosd(m.dec) * cosd(da)), i = 180 - psi
        let h = lst(t, lon) - m.ra
        let q = atan2d(sind(h), tand(lat) * cosd(m.dec) - sind(m.dec) * cosd(h))
        let alt = asind(sind(lat) * sind(m.dec) + cosd(lat) * cosd(m.dec) * cosd(h))
        // Optical libration and axis angle: Meeus, Astronomical Algorithms, ch. 53.
        let d = dayNum(t), c = (d - 1.5) / 36525, inc = 1.54242
        let om = 125.0445479 - 1934.1362891 * c + 0.0020754 * c * c
        let ff = 93.272095 + 483202.0175233 * c - 0.0036539 * c * c
        let w = m.lon - om, ec = 23.4393 - 3.563e-7 * d
        let a = atan2d(sind(w) * cosd(m.lat) * cosd(inc) - sind(m.lat) * sind(inc), cosd(w) * cosd(m.lat))
        let ll = n180(a - ff), lb = asind(-sind(w) * cosd(m.lat) * sind(inc) - sind(m.lat) * cosd(inc))
        let x = sind(inc) * sind(om), y = sind(inc) * cosd(om) * cosd(ec) - cosd(inc) * sind(ec)
        let pa = asind(hypot(x, y) * cosd(m.ra - atan2d(x, y)) / cosd(lb))
        let o = V3(sind(ll) * cosd(lb), sind(lb), cosd(ll) * cosd(lb)), k = (1 - o.y * o.y).squareRoot()
        let n = V3(-o.y * o.x / k, k, -o.y * o.z / k), e = simd_cross(n, o)
        let cp = cosd(pa), sp = sind(pa)
        let body = M3(e * cp - n * sp, e * sp + n * cp, o).t
        return MoonGeom(chi: chi, i: i, q: q, alt: alt, illum: (1 + cosd(i)) / 2, pa: pa, libLon: ll, libLat: lb, body: body, moon: m, sun: s)
    }

    static func phaseName(_ p: Double) -> String {
        switch p {
        case ..<0.03, 0.97...: return "จันทร์ดับ"
        case ..<0.22: return "เสี้ยวข้างขึ้น"
        case ..<0.28: return "ข้างขึ้นครึ่งดวง"
        case ..<0.47: return "ข้างขึ้นค่อนดวง"
        case ..<0.53: return "จันทร์เต็มดวง"
        case ..<0.72: return "ข้างแรมค่อนดวง"
        case ..<0.78: return "ข้างแรมครึ่งดวง"
        default: return "เสี้ยวข้างแรม"
        }
    }

    static let quarterNames = ["จันทร์ดับ", "ขึ้นครึ่งดวง", "เต็มดวง", "แรมครึ่งดวง"]
    private static let dirs = ["เหนือ", "ตะวันออกเฉียงเหนือ", "ตะวันออก", "ตะวันออกเฉียงใต้", "ใต้", "ตะวันตกเฉียงใต้", "ตะวันตก", "ตะวันตกเฉียงเหนือ"]
    static func dirName(_ az: Double) -> String { dirs[Int((norm(az) / 45).rounded()) % 8] }

    /// Unit vectors. Equatorial: x toward RA 0, z toward the celestial pole. Horizon: x east, y north, z up.
    static func eqV(_ ra: Double, _ dec: Double) -> SIMD3<Double> { SIMD3(cosd(dec) * cosd(ra), cosd(dec) * sind(ra), sind(dec)) }
    static func dirV(_ az: Double, _ alt: Double) -> SIMD3<Double> { SIMD3(cosd(alt) * sind(az), cosd(alt) * cosd(az), sind(alt)) }
}
