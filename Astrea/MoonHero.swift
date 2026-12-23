import SwiftUI
import simd

/// How the Moon is being looked at: dragged around, zoomed, and turned on screen.
@MainActor
final class MoonCam: ObservableObject {
    @Published var yaw = 0.0
    @Published var pitch = 0.0
    @Published var zoom = 1.0
    @Published var roll: Double?
    private var last: Date?
    private var resetting: Task<Void, Never>?
    /// Names on screen right now: the place, then x, y and half width in points from the centre of the disc.
    var labels: [(Feature, CGPoint, CGFloat)] = []

    var moved: Bool { zoom > 1.01 || abs(yaw) + abs(pitch) > 1 }

    func drag(_ dx: Double, _ dy: Double, radius: Double) {
        resetting?.cancel()
        let c = Astro.cosd(roll ?? 0), s = Astro.sind(roll ?? 0), k = Astro.r2d / (radius * zoom)
        yaw = Astro.n180(yaw + (c * dx + s * dy) * k); pitch = min(85, max(-85, pitch + (s * dx - c * dy) * k))
    }

    func reset() {
        resetting?.cancel()
        let y0 = yaw, p0 = pitch, z0 = zoom, t0 = Date()
        resetting = Task {
            while !Task.isCancelled {
                let e = 1 - pow(1 - min(1, Date().timeIntervalSince(t0) / 0.7), 3)
                yaw = y0 * (1 - e); pitch = p0 * (1 - e); zoom = z0 + (1 - z0) * e
                if e >= 1 { return }
                try? await Task.sleep(nanoseconds: 16_000_000)
            }
        }
    }

    /// Turns to the target by the shortest way and never faster than 0.22° per millisecond,
    /// so the Moon does not jump when it passes overhead.
    func ease(to target: Double) async {
        if roll == nil { roll = target; return }
        while !Task.isCancelled {
            let dr = Astro.n180(target - (roll ?? target))
            if abs(dr) < 0.05 { roll = target; last = nil; return }
            let now = Date(), dt = min(50, max(1, last.map { now.timeIntervalSince($0) * 1000 } ?? 16)), step = dt * 0.22
            last = now
            roll = Astro.n180((roll ?? target) + min(step, max(-step, dr * (1 - exp(-dt / 150)))))
            try? await Task.sleep(nanoseconds: 16_000_000)
        }
    }

    /// Where p, a unit vector on the Moon, is on screen relative to the disc's centre; z is towards the viewer.
    func project(_ g: Astro.MoonGeom, _ p: V3, _ radius: Double) -> V3 {
        let n = (g.body * M3.orbit(yaw, pitch)).t.apply(p), c = Astro.cosd(roll ?? 0), s = Astro.sind(roll ?? 0)
        return V3((c * n.x + s * n.y) * radius * zoom, (s * n.x - c * n.y) * radius * zoom, n.z)
    }

    /// The place meant by a tap (from the disc's centre): a name first, then a small place near the finger, then the sea under it.
    func feature(at q: CGPoint, _ g: Astro.MoonGeom, _ all: [Feature], radius: Double) -> Feature? {
        if let l = labels.filter({ abs(q.x - $0.1.x) < $0.2 + 4 && q.y > $0.1.y - 22 && q.y < $0.1.y + 8 })
            .min(by: { abs(q.y - $0.1.y + 8) < abs(q.y - $1.1.y + 8) }) { return l.0 }
        var best: Feature?, bd = Double.infinity
        let qx = Double(q.x), qy = Double(q.y)
        for f in all {
            let p = project(g, f.v, radius); if p.z < 0.1 { continue }
            let d = hypot((qx - p.x) / 1.5, qy - p.y + 5)
            if d < (f.kind == "m" ? 14 : 24) && d < bd { bd = d; best = f }
        }
        if let best { return best }
        let r = radius * zoom, c = Astro.cosd(roll ?? 0), s = Astro.sind(roll ?? 0), ux = qx / r, uy = -qy / r, z2 = 1 - ux * ux - uy * uy
        if z2 <= 0 { return nil }
        let b = (g.body * M3.orbit(yaw, pitch)).apply(V3(c * ux - s * uy, s * ux + c * uy, z2.squareRoot()))
        bd = 1
        for f in all { let d = Astro.acosd(simd_dot(b, f.v)) / f.size; if d < bd { bd = d; best = f } }
        return best
    }
}

/// The Moon in 3D in front of the real sky behind it. `center` and `radius` are in points.
struct MoonHero: View {
    let t: Double, g: Astro.MoonGeom
    @ObservedObject var cam: MoonCam
    let realSky: Bool, names: Bool
    let features: [Feature]
    let size: CGSize, center: CGPoint, radius: Double

    private var scene: GLScene? {
        guard size.width > 2, size.height > 2, radius > 2 else { return nil }
        let k = Double(SkyGLView.density), w = Double(size.width) * k, h = Double(size.height) * k, r = radius * k * cam.zoom
        let roll = cam.roll ?? (realSky ? g.q : g.pa), orbit = M3.orbit(cam.yaw, cam.pitch), mo = g.moon
        let f = max(w, h) * 0.55 * cam.zoom
        let back = -Astro.eqV(mo.ra, mo.dec)
        let n = V3(-Astro.sind(mo.dec) * Astro.cosd(mo.ra), -Astro.sind(mo.dec) * Astro.sind(mo.ra), Astro.cosd(mo.dec))
        let west = V3(Astro.sind(mo.ra), -Astro.cosd(mo.ra), 0)
        let c = Astro.cosd(roll), s = Astro.sind(roll)
        let look = M3(V3(c, s, 0), V3(-s, c, 0), V3(0, 0, -1)) * orbit.t * M3(west, n, back)
        let sun = Astro.sunVec(g.chi, g.i), lit = (1 + simd_dot(orbit.t.c, sun)) / 2
        let ctr = CGPoint(x: Double(center.x) * k, y: Double(center.y) * k)
        let sky = skyValues(t: t, c: look, w: w, h: h, center: ctr, scale: f, stereo: false, dens: k, limit: 6.7, milky: 1, sunAmount: 1,
                            top: [0.01, 0.013, 0.024], bottom: [0.002, 0.003, 0.005], earth: back, moonR: r, moonGlow: 0.25 + 0.75 * lit)
        return GLScene(sky: sky, moon: [
            "ctr": .v([Float(ctr.x), Float(h - Double(ctr.y))]), "rad": .f(r), "roll": .f(roll * Astro.d2r),
            "sun": .v(g.body.apply(sun).f), "R": .v((g.body * orbit).gl), "es": .f(0.045 * pow((1 - Astro.cosd(g.i)) / 2, 1.5)),
        ], faintOnly: false)
    }

    var body: some View {
        ZStack {
            SkyGL(scene: scene)
            Canvas { ctx, _ in
                var shown: [(Feature, CGPoint, CGFloat)] = []
                if names {
                    ctx.addFilter(.shadow(color: .black.opacity(0.95), radius: 2.5, x: 0, y: 1))
                    for f in features {
                        if f.kind == "c" && f.size < 1.3 && cam.zoom < 1.5 { continue }
                        let p = cam.project(g, f.v, radius); if p.z < 0.15 { continue }
                        let px = CGFloat(p.x), py = CGFloat(p.y), x = center.x + px, y = center.y + py
                        let color = f.kind == "m" ? Color(red: 0.95, green: 0.87, blue: 0.71) : f.kind == "c" ? Color.white : Color(red: 0.62, green: 0.83, blue: 1)
                        let txt = ctx.resolve(Text(f.name).font(F.plex(12, .medium)).foregroundColor(color))
                        let hw = txt.measure(in: CGSize(width: 400, height: 60)).width / 2 + 3
                        if shown.contains(where: { abs($0.1.x - px) < $0.2 + hw && abs($0.1.y - py) < 16 }) { continue }
                        shown.append((f, CGPoint(x: px, y: py), hw))
                        ctx.fill(Path(ellipseIn: CGRect(x: x - 1.6, y: y - 1.6, width: 3.2, height: 3.2)), with: .color(.white.opacity(0.8)))
                        ctx.draw(txt, at: CGPoint(x: x, y: y - 2), anchor: .bottom)
                    }
                }
                cam.labels = shown
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
        .frame(width: size.width, height: size.height)
        .task(id: realSky ? g.q : g.pa) { await cam.ease(to: realSky ? g.q : g.pa) }
    }
}

/// A place on the Moon with a real photograph of it. Tap the photo to see all of it.
struct FeatureCard: View {
    @EnvironmentObject var vm: AppState
    @Environment(\.openURL) private var openURL
    let f: Feature, maxHeight: CGFloat
    let onClose: () -> Void
    @State private var whole = false
    private var photoHeight: CGFloat { min(210, max(100, maxHeight * 0.42)) }

    private var kind: String { f.kind == "m" ? "ทะเล (ที่ราบลาวา)" : f.kind == "c" ? "หลุมอุกกาบาต" : "จุดลงจอดยานอวกาศ" }
    private var place: String {
        String(format: "%.1f°", abs(f.lat)) + (f.lat >= 0 ? "เหนือ " : "ใต้ ") + String(format: "%.1f°", abs(f.lon)) + (f.lon >= 0 ? "ตะวันออก" : "ตะวันตก")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if let img = vm.catalog.placePhoto(f) {
                    Group {
                        if whole { Image(uiImage: img).resizable().scaledToFit() } else {
                            Color.clear.frame(height: photoHeight).overlay(Image(uiImage: img).resizable().scaledToFill()).clipped()
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 13)).contentShape(Rectangle())
                    .onTapGesture { withAnimation(.easeInOut(duration: 0.3)) { whole.toggle() } }
                    .accessibilityLabel("ภาพถ่ายจริงของ\(f.name): \(f.photo?.caption ?? "")").accessibilityAddTraits(.isImage)
                    Text(f.photo?.caption ?? "").small()
                }
                Text(f.name).font(F.plex(22, .medium)).foregroundStyle(C.ink)
                Text("\(kind) · \(place)").small()
                Text(f.about).font(F.plex(15)).foregroundStyle(C.ink).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                if let p = f.photo {
                    Button { if let u = URL(string: p.url) { openURL(u) } } label: {
                        Text("ภาพ: \(p.credit) · ดูต้นฉบับ").small(12, C.dim).multilineTextAlignment(.leading).padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
        }
        .frame(maxHeight: maxHeight).fixedSize(horizontal: false, vertical: true)
        .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .glass(20)
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image(systemName: "xmark").foregroundStyle(C.ink).frame(width: 40, height: 40).background(Color.black.opacity(0.7), in: Circle())
            }
            .buttonStyle(.plain).padding(20).accessibilityLabel("ปิด")
        }
    }
}
