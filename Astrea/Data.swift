import Foundation
import SwiftUI
import UIKit

func resourceURL(_ name: String, _ ext: String) -> URL? { Bundle.main.url(forResource: name, withExtension: ext) }

func hexColor(_ s: String) -> Color {
    let v = UInt32(s.replacingOccurrences(of: "#", with: ""), radix: 16) ?? 0xFFFFFF
    return Color(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
}

struct Star: Identifiable {
    let id: String, th: String, raH: Double, dec: Double, mag: Double
    let color: Color, ly: Double?, con: String?
    let v: SIMD3<Double>
    var name: String { th.isEmpty ? id : th }
}

struct Constellation { let name: String; let lines: [(String, String)] }
struct Planet: Identifiable { let id: String, th: String, color: Color, mag: Double }
struct Photo { let key: String, caption: String, credit: String, url: String }

/// Star catalogue, constellation figures, planets and photos, shared with the web and Android versions.
final class Catalog {
    let stars: [Star]
    let byId: [String: Star]
    let index: [String: Int]
    let constellations: [Constellation]
    let planets: [Planet]
    let photos: [String: Photo]
    /// Milky Way glow sprites: (unit vector, radius in radians, alpha).
    let milkyWay: [(SIMD3<Double>, Double, Double)]
    /// Faint background stars: (unit vector, alpha).
    let faint: [(SIMD3<Double>, Double)]

    init() {
        let j = (try? JSONSerialization.jsonObject(with: Data(contentsOf: resourceURL("sky", "json")!))) as? [String: Any] ?? [:]
        let scol = j["SCOL"] as? [String: String] ?? [:], ly = j["LY"] as? [String: Double] ?? [:], scon = j["SCON"] as? [String: String] ?? [:]
        stars = (j["STARS"] as? [[Any]] ?? []).map { s in
            let id = s[0] as! String, ra = (s[2] as! NSNumber).doubleValue, dec = (s[3] as! NSNumber).doubleValue
            return Star(id: id, th: s[1] as! String, raH: ra, dec: dec, mag: (s[4] as! NSNumber).doubleValue,
                        color: scol[id].map(hexColor) ?? .white, ly: ly[id], con: scon[id], v: Astro.eqV(ra * 15, dec))
        }
        byId = Dictionary(uniqueKeysWithValues: stars.map { ($0.id, $0) })
        index = Dictionary(uniqueKeysWithValues: stars.enumerated().map { ($1.id, $0) })
        constellations = (j["CONS"] as? [[String: Any]] ?? []).map { c in
            Constellation(name: c["n"] as! String, lines: (c["l"] as! [[String]]).map { ($0[0], $0[1]) })
        }
        planets = (j["PL"] as? [[Any]] ?? []).map { p in
            Planet(id: p[0] as! String, th: p[1] as! String, color: hexColor(p[2] as! String), mag: (p[3] as! NSNumber).doubleValue)
        }
        let pj = (try? JSONSerialization.jsonObject(with: Data(contentsOf: resourceURL("photos", "json")!))) as? [String: [String: String]] ?? [:]
        photos = pj.reduce(into: [:]) { acc, kv in
            acc[kv.key] = Photo(key: kv.key, caption: kv.value["cap"] ?? "", credit: kv.value["credit"] ?? "", url: kv.value["url"] ?? "")
        }
        // Same seeded generator as the web page, so the sky looks the same.
        var seed: Int64 = 99
        func rnd() -> Double { seed = (seed * 16807) % 2147483647; return Double(seed) / 2147483647 }
        var fa: [(SIMD3<Double>, Double)] = []
        for _ in 0..<1600 {
            let z = 2 * rnd() - 1, t = rnd() * .pi * 2, q = (1 - z * z).squareRoot()
            fa.append((SIMD3(q * cos(t), q * sin(t), z), 0.15 + pow(rnd(), 2) * 0.45))
        }
        faint = fa
        var mw: [(SIMD3<Double>, Double, Double)] = []
        for _ in 0..<850 {
            let l = rnd() * 360, core = exp(-pow(Astro.n180(l) / 55, 2))
            let b = (rnd() + rnd() + rnd() - 1.5) * (3 + 4 * core) * 1.6
            let aG = 192.85948, dG = 27.12825, lN = 122.93192
            let dec = Astro.asind(Astro.sind(b) * Astro.sind(dG) + Astro.cosd(b) * Astro.cosd(dG) * Astro.cosd(lN - l))
            let ra = aG + Astro.atan2d(Astro.cosd(b) * Astro.sind(lN - l), Astro.sind(b) * Astro.cosd(dG) - Astro.cosd(b) * Astro.sind(dG) * Astro.cosd(lN - l))
            let rad = (2.5 + rnd() * 4.5) * Astro.d2r
            mw.append((Astro.eqV(ra, dec), rad, 0.012 + 0.03 * core * rnd() + 0.008))
        }
        milkyWay = mw
    }

    private var cache: [String: UIImage] = [:]
    private let lock = NSLock()
    func photo(_ key: String) -> UIImage? {
        lock.lock(); defer { lock.unlock() }
        if let c = cache[key] { return c }
        guard let u = resourceURL(key, "jpg"), let img = UIImage(contentsOfFile: u.path) else { return nil }
        cache[key] = img
        return img
    }
}

struct Place: Codable, Equatable {
    var lat: Double, lon: Double, name: String, sub: String, tz: String
    static let bangkok = Place(lat: 13.7563, lon: 100.5018, name: "กรุงเทพฯ", sub: "ประเทศไทย", tz: "Asia/Bangkok")
}

struct City: Identifiable {
    let id: Int
    let en: String, th: String, lat: Double, lon: Double, cc: String, admin: String, adminTh: String, tz: String, pop: Int, key: String
    var title: String { th.isEmpty ? en : th }
}

/// 34,400 cities from GeoNames (CC BY 4.0), the same data as the web version.
final class Places {
    private(set) lazy var cities: [City] = load()
    private let th = Locale(identifier: "th_TH")
    private var countryCache: [String: String] = [:]

    func country(_ cc: String) -> String {
        if let c = countryCache[cc] { return c }
        let n = th.localizedString(forRegionCode: cc) ?? cc
        countryCache[cc] = n
        return n
    }

    private func load() -> [City] {
        guard let u = resourceURL("geo", "json"), let d = try? Data(contentsOf: u),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [] }
        let tz = j["tz"] as? [String] ?? [], a1 = j["a1"] as? [String] ?? [], a1t = j["a1t"] as? [String: String] ?? [:]
        let rows = (j["c"] as? String ?? "").split(separator: "\n", omittingEmptySubsequences: true)
        var out: [City] = []; out.reserveCapacity(rows.count)
        for (i, line) in rows.enumerated() {
            let p = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard p.count >= 9, let la = Double(p[3]), let lo = Double(p[4]), let ti = Int(p[7]), ti < tz.count else { continue }
            let ai = Int(p[6])
            out.append(City(id: i, en: p[0], th: p[2], lat: la, lon: lo, cc: p[5],
                            admin: ai.map { $0 < a1.count ? a1[$0] : "" } ?? "", adminTh: ai.flatMap { a1t[String($0)] } ?? "",
                            tz: tz[ti], pop: Int(p[8]) ?? 0, key: Places.fold(p[0] + " " + p[1] + " " + p[2])))
        }
        return out
    }

    func subtitle(_ c: City) -> String {
        var parts: [String] = []
        let a = c.adminTh.isEmpty ? c.admin : c.adminTh
        if !a.isEmpty { parts.append(a) }
        let co = country(c.cc)
        if !co.isEmpty && co != a { parts.append(co) }
        return parts.joined(separator: " · ")
    }

    func place(_ c: City) -> Place { Place(lat: c.lat, lon: c.lon, name: c.title, sub: subtitle(c), tz: c.tz) }

    func search(_ q0: String, limit: Int = 40) -> [City] {
        let q = Places.fold(q0.trimmingCharacters(in: .whitespaces))
        guard !q.isEmpty else { return [] }
        let thai = q0.unicodeScalars.contains { (0x0E00...0x0E7F).contains($0.value) }
        var scored: [(Double, City)] = []
        for c in cities {
            var s: Double
            if c.key.hasPrefix(q) || Places.fold(c.th).hasPrefix(q) { s = 100 }
            else if c.key.contains(" " + q) { s = 70 }
            else if c.key.contains(q) { s = 50 }
            else if Places.fold(c.admin + " " + c.adminTh + " " + country(c.cc)).contains(q) { s = 20 }
            else { continue }
            s += log(1 + Double(c.pop)) * 3
            if thai && c.cc == "TH" { s += 10 }
            scored.append((s, c))
        }
        return scored.sorted { $0.0 > $1.0 }.prefix(limit).map { $0.1 }
    }

    func nearest(_ lat: Double, _ lon: Double, _ n: Int = 8) -> [(City, Double)] {
        cities.map { ($0, Places.distKm(lat, lon, $0.lat, $0.lon)) }.sorted { $0.1 < $1.1 }.prefix(n).map { $0 }
    }

    static func fold(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")) }

    static func distKm(_ a1: Double, _ o1: Double, _ a2: Double, _ o2: Double) -> Double {
        let r = Double.pi / 180
        let h = pow(sin((a2 - a1) * r / 2), 2) + cos(a1 * r) * cos(a2 * r) * pow(sin((o2 - o1) * r / 2), 2)
        return 2 * 6371 * asin(h.squareRoot())
    }
}

/// Settings kept only on this device.
enum Prefs {
    private static let d = UserDefaults.standard
    static var place: Place {
        get { (d.data(forKey: "place")).flatMap { try? JSONDecoder().decode(Place.self, from: $0) } ?? .bangkok }
        set { d.set(try? JSONEncoder().encode(newValue), forKey: "place") }
    }
    static var camHeading: Double { get { d.double(forKey: "camH") } set { d.set(newValue, forKey: "camH") } }
    static var camScale: Double { get { d.object(forKey: "camS") as? Double ?? 1 } set { d.set(newValue, forKey: "camS") } }
    static var camTipShown: Bool { get { d.bool(forKey: "camTip") } set { d.set(newValue, forKey: "camTip") } }
    static func wipe() { ["place", "camH", "camS", "camTip"].forEach { d.removeObject(forKey: $0) } }
}

/// Everything the screens share: where you are and the moment being shown.
@MainActor
final class AppState: ObservableObject {
    let catalog = Catalog()
    let places = Places()
    @Published private(set) var place: Place = Prefs.place
    @Published var time: Double = Date().timeIntervalSince1970 * 1000
    @Published var live = true

    var zone: TimeZone { TimeZone(identifier: place.tz) ?? TimeZone(secondsFromGMT: Int((place.lon / 15).rounded()) * 3600)! }

    var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; return c }

    func choosePlace(_ p: Place) {
        let old = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date(time))
        place = p; Prefs.place = p
        if live { time = nowMs() } else if let d = calendar.date(from: old) { time = d.timeIntervalSince1970 * 1000 }
    }

    func resetAll() { Prefs.wipe(); place = Prefs.place; goNow() }
    func tick() { if live { time = nowMs() } }
    func goNow() { live = true; time = nowMs() }
    func setMoment(_ t: Double) { live = false; time = t }
    func nowMs() -> Double { Date().timeIntervalSince1970 * 1000 }
    func date(_ t: Double) -> Date { Date(timeIntervalSince1970: t / 1000) }

    func startOfDay(_ d: Date) -> Double { calendar.startOfDay(for: d).timeIntervalSince1970 * 1000 }
    var dayStart: Double { startOfDay(date(time)) }

    func setDay(_ d: Date) {
        let c = calendar, hm = c.dateComponents([.hour, .minute], from: date(time))
        var dc = c.dateComponents([.year, .month, .day], from: d); dc.hour = hm.hour; dc.minute = hm.minute
        if let n = c.date(from: dc) { setMoment(n.timeIntervalSince1970 * 1000) }
    }
    func shiftDays(_ n: Int) { if let d = calendar.date(byAdding: .day, value: n, to: date(time)) { setDay(d) } }
    var minutes: Double {
        get { let c = calendar.dateComponents([.hour, .minute], from: date(time)); return Double((c.hour ?? 0) * 60 + (c.minute ?? 0)) }
        set { setMoment(dayStart + newValue * 60000) }
    }

    private func fmt(_ pattern: String, buddhist: Bool = true) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: buddhist ? .buddhist : .gregorian)
        f.locale = Locale(identifier: "th_TH"); f.timeZone = zone; f.dateFormat = pattern
        return f
    }
    func hm(_ t: Double?) -> String { t.map { fmt("HH:mm").string(from: date($0)) } ?? "—" }
    func dateText(_ t: Double, _ pattern: String = "d MMM") -> String { fmt(pattern).string(from: date(t)) }
    var fullDate: String { fmt("EEEEที่ d MMMM yyyy").string(from: date(time)) }
    var tzLabel: String {
        let s = zone.secondsFromGMT(for: date(time)) / 60, a = abs(s)
        return "UTC" + (s < 0 ? "−" : "+") + "\(a / 60)" + (a % 60 != 0 ? String(format: ":%02d", a % 60) : "")
    }

    func riseSet(_ name: String, day: Date? = nil) -> Astro.RiseSet {
        let d = day ?? date(time)
        let s = startOfDay(d)
        let e = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: d))!.timeIntervalSince1970 * 1000
        return Astro.riseSet(name, s, e, place.lat, place.lon)
    }

    /// Thai lunar day (ขึ้น/แรม … ค่ำ), counted from the full moon as on the web page.
    func lunarDay(_ d: Date? = nil) -> String {
        let c = calendar, day = c.startOfDay(for: d ?? date(time))
        let end = c.date(byAdding: .day, value: 1, to: day)!.timeIntervalSince1970 * 1000
        let pe = Astro.phase(end).p
        var tn = Astro.findPhase(0, end - pe * Astro.syn * Astro.day)
        if tn > end { tn = Astro.findPhase(0, tn - Astro.syn * Astro.day) }
        let tf = Astro.findPhase(180, tn + Astro.syn / 2 * Astro.day)
        let nOff = c.dateComponents([.day], from: day, to: c.startOfDay(for: date(tn))).day ?? 0
        let fOff = c.dateComponents([.day], from: day, to: c.startOfDay(for: date(tf))).day ?? 0
        if nOff == 0 { return "วันเดือนดับ" }
        return fOff >= 0 ? "ขึ้น \(max(1, 15 - fOff)) ค่ำ" : "แรม \(min(15, -fOff)) ค่ำ"
    }
}
