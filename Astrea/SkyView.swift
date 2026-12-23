import SwiftUI
import simd

/// Everything in the sky for one moment, as horizon-frame unit vectors.
private struct SkyFrame {
    let stars: [V3], lines: [[[V3]]], centers: [V3], planets: [V3]
    let sun: V3, moon: V3, sunAlt: Double, moonGeom: Astro.MoonGeom, moonAltAz: Astro.AltAz
    let toHorizon: M3

    init(_ c: Catalog, _ p: Place, _ t: Double) {
        toHorizon = EqToHorizon(lst: Astro.lst(t, p.lon), lat: p.lat).matrix
        let m = toHorizon * Astro.precession(t)
        stars = c.stars.map { m.apply($0.v) }
        lines = c.constellations.map { $0.lines.map { $0.map { m.apply($0) } } }
        centers = c.constellations.map { m.apply($0.center) }
        planets = c.planets.map { let h = Astro.altaz($0.id, t, p.lat, p.lon); return Astro.dirV(h.az, h.alt) }
        let s = Astro.altaz("sun", t, p.lat, p.lon); sun = Astro.dirV(s.az, s.alt); sunAlt = s.alt
        let mo = Astro.altaz("moon", t, p.lat, p.lon); moon = Astro.dirV(mo.az, mo.alt); moonAltAz = mo
        moonGeom = Astro.moonGeom(t, p.lat, p.lon)
    }
}

/// Keeps the last frame, so dragging the view does not recalculate the sky.
private final class FrameCache {
    private var t = Double.nan, place: Place?, frame: SkyFrame?
    func get(_ c: Catalog, _ p: Place, _ t: Double) -> SkyFrame {
        if let frame, t == self.t, p == place { return frame }
        let f = SkyFrame(c, p, t); self.t = t; place = p; frame = f
        return f
    }
}

/// Faintest star visible for this Sun altitude and zoom.
private func starLimit(_ sunAlt: Double, _ p: Projector, _ cam: Bool) -> Double {
    if cam { return 4.3 }
    let base: Double
    if sunAlt >= 0 { base = -1.2 } else if sunAlt > -6 { base = -1.2 - sunAlt / 6 * 2.7 }
    else if sunAlt > -12 { base = 1.5 + (-sunAlt - 6) / 6 * 2.6 } else { base = min(6.2, 4.1 + (-sunAlt - 12) / 6 * 2.1) }
    return base + (sunAlt < -6 ? max(0, log2(p.focal / (p.w * 0.48))) * 0.8 : 0)
}

private let skyColors: [(Double, [Float])] = [
    (-18, [4, 6, 15, 14, 21, 48]), (-12, [11, 17, 44, 38, 46, 92]), (-6, [24, 36, 80, 176, 104, 88]),
    (0, [42, 78, 140, 236, 170, 124]), (10, [46, 104, 178, 160, 200, 236]),
]

private struct Target: Equatable {
    let kind: String, id: String, name: String, v: V3
}

/// Caches small Moon images by lighting direction, so the sky map stays smooth.
private final class MoonSprites {
    private var cache: [Int: CGImage] = [:]
    func get(i: Double, limb: Double, g: Astro.MoonGeom) -> CGImage? {
        let key = Int((Astro.norm(limb) / 6).rounded()) * 1000 + Int((i / 3).rounded())
        if let c = cache[key] { return c }
        if cache.count > 120 { cache.removeAll() }
        let img = MoonRenderer.shared?.render(size: 128, chi: g.chi, i: g.i, body: g.body, roll: g.chi - limb)
        cache[key] = img
        return img
    }
}

private let cardinals: [(Double, String)] = [(0, "เหนือ"), (90, "ตะวันออก"), (180, "ใต้"), (270, "ตะวันตก")]

struct SkyView: View {
    @Environment(\.verticalSizeClass) private var vertical
    @EnvironmentObject var vm: AppState
    let onPlace: () -> Void
    @Binding var immersive: Bool

    @StateObject private var motion = Motion()
    @StateObject private var camera = Camera()
    @State private var az0 = 180.0
    @State private var alt0 = 40.0
    @State private var fov = 110.0
    @State private var ar = false
    @State private var cam = false
    @State private var sel: Target?
    @State private var calH = Prefs.camHeading
    @State private var calS = Prefs.camScale
    @State private var tip = false
    @State private var note: String?
    @State private var lastDrag = CGSize.zero
    @State private var baseFov: Double?
    @State private var size = CGSize(width: 1, height: 1)
    @State private var sprites = MoonSprites()
    @State private var frames = FrameCache()

    var body: some View {
        let frame = frames.get(vm.catalog, vm.place, vm.time)
        ZStack {
            if cam { CameraPreview(session: camera.session).ignoresSafeArea() }
            GeometryReader { geo in
                if !cam { SkyGL(scene: background(projector(geo.size), frame)) }
                Canvas { ctx, sz in
                    draw(&ctx, projector(sz), frame)
                }
                .onAppear { size = geo.size }
                .onChange(of: geo.size) { size = $0 }
                .gesture(ar ? nil : dragZoom)
                .simultaneousGesture(SpatialTapGesture().onEnded { pick($0.location, frame) })
            }
            .ignoresSafeArea()
            overlay(frame)
        }
        .background(cam ? Color.black : C.bg)
        .onAppear {
            if frame.moonAltAz.alt > 0 { az0 = frame.moonAltAz.az }
            if ProcessInfo.processInfo.arguments.contains("-screenshotSelect") || UserDefaults.standard.bool(forKey: "screenshotSelect") { sel = Target(kind: "moon", id: "moon", name: "ดวงจันทร์", v: frame.moon) }
        }
        .onChange(of: ar) { on in on ? motion.start() : motion.stop() }
        .onChange(of: cam) { on in immersive = on; on ? camera.start() : camera.stop() }
        .onDisappear { motion.stop(); camera.stop(); cam = false; ar = false; immersive = false }
    }

    // MARK: - Interaction

    private var dragZoom: some Gesture {
        SimultaneousGesture(
            DragGesture(minimumDistance: 2)
                .onChanged { g in
                    let d = CGSize(width: g.translation.width - lastDrag.width, height: g.translation.height - lastDrag.height)
                    lastDrag = g.translation
                    let degPerPt = 180 / Double.pi / Projector.focal(w: size.width, fov: fov, gnomonic: false) / 1.7
                    az0 = Astro.norm(az0 - d.width * degPerPt)
                    alt0 = min(88, max(-70, alt0 + d.height * degPerPt))
                }
                .onEnded { _ in lastDrag = .zero },
            MagnificationGesture()
                .onChanged { s in if baseFov == nil { baseFov = fov }; fov = min(150, max(6, (baseFov ?? fov) / Double(s))) }
                .onEnded { _ in baseFov = nil }
        )
    }

    private func startAr() -> Bool {
        guard motion.available else { note = "เครื่องนี้ไม่มีเซนเซอร์ทิศทาง ใช้นิ้วลากท้องฟ้าแทนได้"; return false }
        ar = true; vm.goNow(); return true
    }

    private func toggleCam() {
        if cam { cam = false; return }
        Camera.requestAccess { ok in
            guard ok else { note = "ไม่ได้รับอนุญาตให้ใช้กล้อง เปิดได้ในแอปการตั้งค่า"; return }
            if startAr() { cam = true; if !Prefs.camTipShown { tip = true } }
        }
    }

    private func projector(_ sz: CGSize) -> Projector {
        if ar, let f = motion.f, let u = motion.u {
            let ff = rotZ(f, calH), uu = rotZ(u, calH)
            if cam {
                let long = max(sz.width, sz.height), short = min(sz.width, sz.height)
                let shown = max(long, short * 4 / 3) // 4:3 picture, centre-cropped to fill
                return Projector(f: ff, u: uu, w: sz.width, h: sz.height, focal: shown / 2 / tan(camera.longFov / 2 * Astro.d2r) * calS, gnomonic: true)
            }
            return Projector(f: ff, u: uu, w: sz.width, h: sz.height, focal: Projector.focal(w: sz.width, fov: fov, gnomonic: false), gnomonic: false)
        }
        let (f, u) = Projector.look(az: az0, alt: alt0)
        return Projector(f: f, u: u, w: sz.width, h: sz.height, focal: Projector.focal(w: sz.width, fov: fov, gnomonic: false), gnomonic: false)
    }

    private func pick(_ pt: CGPoint, _ fr: SkyFrame) {
        let p = projector(size)
        var best: Target?, bd = 34.0
        func test(_ t: Target) {
            if let o = p.project(t.v) { let d = hypot(o.x - pt.x, o.y - pt.y); if d < bd { bd = d; best = t } }
        }
        test(Target(kind: "moon", id: "moon", name: "ดวงจันทร์", v: fr.moon))
        test(Target(kind: "sun", id: "sun", name: "ดวงอาทิตย์", v: fr.sun))
        for (i, pl) in vm.catalog.planets.enumerated() { test(Target(kind: "planet", id: pl.id, name: pl.th, v: fr.planets[i])) }
        let lim = starLimit(fr.sunAlt, p, cam) + 0.3
        if best == nil { for (i, s) in vm.catalog.stars.enumerated() where s.mag < lim { test(Target(kind: "star", id: s.id, name: s.name, v: fr.stars[i])) } }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { sel = best }
    }

    // MARK: - Drawing

    private func draw(_ ctx: inout GraphicsContext, _ p: Projector, _ fr: SkyFrame) {
        let c = vm.catalog
        let lim = starLimit(fr.sunAlt, p, cam)
        let vis = cam ? 1 : 1 - min(0.93, max(0, (fr.sunAlt + 14) / 12))
        let zoomB = min(2.2, max(0.8, p.focal / (p.w / 2.2)))
        let degW = 2 * atan(p.w / 2 / p.focal) * Astro.r2d * (p.gnomonic ? 1 : 2) // visible width
        var labelCtx = ctx
        if cam { labelCtx.addFilter(.shadow(color: .black.opacity(0.85), radius: 3, x: 0, y: 1)) }
        // Constellation figures.
        for (i, con) in c.constellations.enumerated() {
            var up = Path(), down = Path()
            for seg in fr.lines[i] where seg.count > 1 {
                for k in 1..<seg.count {
                    guard let a = p.project(seg[k - 1]), let b = p.project(seg[k]) else { continue }
                    if seg[k - 1].z < 0 && seg[k].z < 0 && !cam { down.move(to: a); down.addLine(to: b) } else { up.move(to: a); up.addLine(to: b) }
                }
            }
            let dim = (con.rank == 1 ? 1 : con.rank == 2 ? 0.75 : 0.5) * max(vis, 0.25)
            let style = StrokeStyle(lineWidth: cam ? 1.2 : 0.9, lineCap: .round)
            ctx.stroke(up, with: .color(Color(red: 0.6, green: 0.76, blue: 1, opacity: (cam ? 0.55 : 0.34) * dim)), style: style)
            ctx.stroke(down, with: .color(Color(red: 0.6, green: 0.76, blue: 1, opacity: 0.14 * dim)), style: style)
            let named = con.rank == 1 && degW < 130 || con.rank == 2 && degW < 85 || degW < 55
            if vis > 0.3, named, let o = p.project(fr.centers[i]) {
                labelCtx.draw(Text(con.name).font(F.plex(12)).foregroundColor(Color(red: 0.6, green: 0.78, blue: 1, opacity: fr.centers[i].z < 0 ? 0.4 : 0.8)), at: o)
            }
        }
        // Catalogue stars down to magnitude 5.5 (fainter ones are drawn by OpenGL). The list is sorted by brightness.
        let nameLim = 1.5 + log2(110 / min(150, degW)) * 1.5
        for (i, s) in c.stars.enumerated() {
            if s.mag > lim { break }
            guard let o = p.project(fr.stars[i]), o.x > -20, o.x < p.w + 20, o.y > -20, o.y < p.h + 20 else { continue }
            let below = fr.stars[i].z < -0.01 && !cam
            let r = min(4.4, max(0.55, 2.7 - 0.44 * s.mag)) * zoomB * 0.75
            let a = min(1, max(0.2, (lim - s.mag) / 1.2 + 0.25)) * (below ? 0.4 : 1)
            if s.mag < 1.6 { glow(&ctx, o, r * 4, s.color.opacity(0.35 * a)) }
            ctx.fill(Path(ellipseIn: CGRect(x: o.x - r, y: o.y - r, width: 2 * r, height: 2 * r)), with: .color(s.color.opacity(a)))
            if s.named && s.mag < nameLim || s.mag < nameLim - 3 {
                label(&labelCtx, s.name, CGPoint(x: o.x + r + 4, y: o.y), Color(red: 0.86, green: 0.9, blue: 0.96, opacity: below ? 0.4 : 0.85))
            }
        }
        // Planets.
        for (i, pl) in c.planets.enumerated() {
            guard let o = p.project(fr.planets[i]) else { continue }
            let r = min(4.8, max(1.6, 3.2 - 0.38 * pl.mag))
            glow(&ctx, o, r * 3.5, pl.color.opacity(0.4))
            ctx.fill(Path(ellipseIn: CGRect(x: o.x - r, y: o.y - r, width: 2 * r, height: 2 * r)), with: .color(pl.color))
            label(&labelCtx, pl.th, CGPoint(x: o.x + r + 5, y: o.y), Color(red: 0.95, green: 0.89, blue: 0.77))
        }
        // Sun.
        if let o = p.project(fr.sun) {
            glow(&ctx, o, 54, Color(red: 1, green: 0.9, blue: 0.66, opacity: 0.6))
            ctx.fill(Path(ellipseIn: CGRect(x: o.x - 9, y: o.y - 9, width: 18, height: 18)), with: .color(Color(red: 1, green: 0.96, blue: 0.84)))
            label(&labelCtx, "ดวงอาทิตย์", CGPoint(x: o.x + 15, y: o.y), Color(red: 1, green: 0.9, blue: 0.66))
        }
        // Moon, lit from the real direction of the Sun.
        if let o = p.project(fr.moon) {
            let toward = (fr.moon + (fr.sun - fr.moon) * 0.02).unit
            var limb = 0.0
            if let o2 = p.project(toward) { limb = Astro.atan2d(-(o2.x - o.x), -(o2.y - o.y)) }
            let sz = max(26, 0.52 * Astro.d2r * p.focal * 2)
            glow(&ctx, o, sz * 1.6, C.cream.opacity(0.25))
            if let img = sprites.get(i: fr.moonGeom.i, limb: limb, g: fr.moonGeom) {
                ctx.draw(Image(decorative: img, scale: 1), in: CGRect(x: o.x - sz / 2, y: o.y - sz / 2, width: sz, height: sz))
            }
            label(&labelCtx, "ดวงจันทร์", CGPoint(x: o.x + sz / 2 + 6, y: o.y), C.cream)
        }
        // Horizon and compass points.
        var hz = Path(), pen = false
        for a in stride(from: 0.0, through: 360, by: 3) {
            if let o = p.project(Astro.dirV(a, 0)) { pen ? hz.addLine(to: o) : hz.move(to: o); pen = true } else { pen = false }
        }
        ctx.stroke(hz, with: .color(Color(red: 0.78, green: 0.82, blue: 1, opacity: 0.4)), lineWidth: 1.2)
        for (a, n) in cardinals {
            if let o = p.project(Astro.dirV(a, 1.5)) {
                labelCtx.draw(Text(n).font(F.plex(13, .medium)).foregroundColor(Color(red: 0.95, green: 0.81, blue: 0.65)), at: o, anchor: .bottom)
            }
        }
        if let s = sel, let o = p.project(s.v) {
            ctx.stroke(Path(ellipseIn: CGRect(x: o.x - 16, y: o.y - 16, width: 32, height: 32)), with: .color(.white.opacity(0.8)), lineWidth: 1.4)
        }
    }

    private func glow(_ ctx: inout GraphicsContext, _ o: CGPoint, _ r: Double, _ c: Color) {
        ctx.fill(Path(ellipseIn: CGRect(x: o.x - r, y: o.y - r, width: 2 * r, height: 2 * r)),
                 with: .radialGradient(Gradient(colors: [c, c.opacity(0)]), center: o, startRadius: 0, endRadius: r))
    }

    private func label(_ ctx: inout GraphicsContext, _ s: String, _ at: CGPoint, _ c: Color) {
        ctx.draw(Text(s).font(F.plex(11.5)).foregroundColor(c), at: at, anchor: .leading)
    }

    /// Sky colour, Milky Way, faint stars and see-through ground.
    private func background(_ p: Projector, _ fr: SkyFrame) -> GLScene? {
        guard p.w > 2, p.h > 2 else { return nil }
        let sa = fr.sunAlt, k = min(skyColors.count - 2, max(0, skyColors.lastIndex { $0.0 <= sa } ?? 0))
        let (a0, c0) = skyColors[k], (a1, c1) = skyColors[k + 1], e = Float(min(1, max(0, (sa - a0) / (a1 - a0))))
        let col = zip(c0, c1).map { ($0 + ($1 - $0) * e) / 255 }
        let d = Double(SkyGLView.density)
        let sky = skyValues(t: vm.time, c: M3(p.r, p.u, p.f) * fr.toHorizon, w: p.w * d, h: p.h * d, center: CGPoint(x: p.w * d / 2, y: p.h * d / 2),
                            scale: p.focal * d, stereo: true, dens: d, limit: starLimit(sa, p, false), milky: min(1, max(0, (-10 - sa) / 8)) * 0.8,
                            sunAmount: sa > 0 ? 0.9 : max(0, 0.8 * (1 + sa / 18)), top: Array(col[0..<3]), bottom: Array(col[3..<6]),
                            zenith: fr.toHorizon.c, north: fr.toHorizon.b)
        return GLScene(sky: sky, moon: nil, faintOnly: true)
    }

    // MARK: - Overlay

    @ViewBuilder private func overlay(_ fr: SkyFrame) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button(action: onPlace) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(cam ? "ส่องผ่านกล้อง" : ar ? "หมุนตามโทรศัพท์" : "ท้องฟ้าจำลอง").font(F.plex(19, .medium)).foregroundStyle(C.ink)
                        Text("\(vm.place.name) · \(vm.hm(vm.time)) น.").small()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                IconBtn(icon: "iphone.gen3", label: ar ? "หยุดหมุนตามโทรศัพท์" : "หมุนตามโทรศัพท์", on: ar && !cam) {
                    if ar { ar = false; cam = false } else { _ = startAr() }
                }
                IconBtn(icon: "camera", label: cam ? "ปิดกล้อง" : "ส่องผ่านกล้อง", on: cam, action: toggleCam)
            }
            if let note {
                Text(note).font(F.plex(13.5)).foregroundStyle(C.ink).padding(10).glass(12)
                    .onTapGesture { self.note = nil }
                    .task { try? await Task.sleep(nanoseconds: 4_000_000_000); self.note = nil }
            }
            Spacer()
            if let s = sel {
                InfoCard(target: s) { withAnimation { sel = nil } }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if cam {
                HStack(spacing: 6) {
                    Text("ทิศ").small().padding(.leading, 6)
                    IconBtn(icon: "chevron.left", label: "หมุนแผนที่ดาวไปซ้าย") { calH -= 1; Prefs.camHeading = calH }
                    Text(String(format: "%+.0f°", calH)).font(F.plex(13)).foregroundStyle(C.ink).frame(width: 38)
                    IconBtn(icon: "chevron.right", label: "หมุนแผนที่ดาวไปขวา") { calH += 1; Prefs.camHeading = calH }
                    Spacer(minLength: 0)
                    IconBtn(icon: "minus", label: "ย่อแผนที่ดาว") { calS = max(0.6, calS - 0.02); Prefs.camScale = calS }
                    Text(String(format: "%.2f×", calS)).font(F.plex(13)).foregroundStyle(C.ink)
                    IconBtn(icon: "plus", label: "ขยายแผนที่ดาว") { calS = min(1.6, calS + 0.02); Prefs.camScale = calS }
                    IconBtn(icon: "arrow.counterclockwise", label: "รีเซ็ตการปรับเทียบ") { calH = 0; calS = 1; Prefs.camHeading = 0; Prefs.camScale = 1 }
                }
                .padding(6).glass(14)
                Text(motion.trueNorth ? "ถ้าดาวไม่ตรงกับภาพจริง ใช้ปุ่มทิศหรือขนาดปรับ แล้วโบกโทรศัพท์เป็นเลข 8 เพื่อปรับเข็มทิศ"
                                      : "ยังไม่ได้ใช้ทิศเหนือจริง (ต้องอนุญาตตำแหน่ง) อาจคลาดไปไม่กี่องศา ปรับด้วยปุ่มทิศได้")
                    .small(12, C.ink.opacity(0.85)).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                if !ar { Text("ลากเพื่อมองรอบ · บีบเพื่อซูม · แตะดาวเพื่อดูข้อมูล").small(12).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 6) }
                TimeDock()
            }
        }
        .padding(10).frame(maxWidth: vertical == .compact ? 1000 : 640)
        .overlay {
            if tip {
                ZStack {
                    Color.black.opacity(0.45).ignoresSafeArea()
                    VStack(alignment: .leading, spacing: 10) {
                        Text("ก่อนส่องกล้อง").font(F.plex(19, .medium)).foregroundStyle(C.ink)
                        Text("• ระวังรอบตัว อย่าเดินขณะมองจอ\n• ห้ามเล็งกล้องไปที่ดวงอาทิตย์\n• ภาพจากกล้องแสดงบนจอเท่านั้น ไม่มีการบันทึกหรือส่งออก")
                            .font(F.plex(14)).foregroundStyle(C.mute).lineSpacing(4)
                        Pill(text: "เข้าใจแล้ว", on: true) { tip = false; Prefs.camTipShown = true }
                    }
                    .padding(20).glass(18).padding(28)
                }
            }
        }
    }
}

private struct InfoCard: View {
    @EnvironmentObject var vm: AppState
    @Environment(\.openURL) private var openURL
    let target: Target
    let onClose: () -> Void
    @State private var big = false

    private var rows: [(String, String)] {
        let t = vm.time, (az, alt) = azAlt(target.v)
        var out = [("ตำแหน่ง", alt > 0 ? "สูง \(Int(alt.rounded()))° ทิศ\(Astro.dirName(az))" : "อยู่ใต้ขอบฟ้า")]
        switch target.kind {
        case "star":
            if let s = vm.catalog.byId[target.id] {
                out.append(("ความสว่าง", String(format: "โชติมาตร %.2f", s.mag)))
                out.append(("สี", s.colorName))
                if s.ly > 0 { out.append(("ระยะทาง", "≈ \(s.ly < 100 ? String(format: "%.1f", s.ly) : s.ly.grouped) ปีแสง")) }
                if let c = vm.catalog.conName[s.conId] { out.append(("กลุ่มดาว", c)) }
            }
        case "planet":
            let rs = vm.riseSet(target.id)
            out.append(("ขึ้น · ตก", "\(vm.hm(rs.rise)) · \(vm.hm(rs.set))"))
            out.append(("ระยะจากโลก", String(format: "%.2f หน่วยดาราศาสตร์", Astro.pos(target.id, t).r)))
        case "moon":
            let ph = Astro.phase(t), rs = vm.riseSet("moon")
            out.append(("เฟส", "\(Astro.phaseName(ph.p)) · \(Int((ph.illum * 100).rounded()))%"))
            out.append(("ขึ้น · ตก", "\(vm.hm(rs.rise)) · \(vm.hm(rs.set))"))
            out.append(("ระยะห่าง", "\(ph.distKm.grouped) กม."))
        default:
            let rs = vm.riseSet("sun")
            out.append(("ขึ้น · ตก", "\(vm.hm(rs.rise)) · \(vm.hm(rs.set))"))
            out.append(("คำเตือน", "ห้ามมองหรือส่องกล้องตรงไปที่ดวงอาทิตย์"))
        }
        return out
    }

    var body: some View {
        let photo = vm.catalog.photos[target.id]
        let img = photo != nil ? vm.catalog.photo(target.id) : nil
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    if let img, !big {
                        Image(uiImage: img).resizable().scaledToFill().frame(width: 76, height: 76).clipShape(Circle())
                            .onTapGesture { withAnimation { big = true } }.accessibilityLabel(photo?.caption ?? "")
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(["star": "ดาวฤกษ์", "planet": "ดาวเคราะห์", "moon": "บริวารของโลก"][target.kind] ?? "ดาวฤกษ์ของเรา").small()
                        Text(target.name).font(F.plex(21, .medium)).foregroundStyle(C.ink)
                        if target.kind == "star", let s = vm.catalog.byId[target.id] {
                            Text([s.proper, s.desig].filter { !$0.isEmpty && $0 != s.name }.joined(separator: " · ")).small()
                        }
                    }
                    Spacer()
                    Button(action: onClose) { Image(systemName: "xmark").foregroundStyle(C.mute).frame(width: 36, height: 36) }
                        .buttonStyle(.plain).accessibilityLabel("ปิด")
                }
                if let img, big {
                    Image(uiImage: img).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12))
                        .onTapGesture { withAnimation { big = false } }
                }
                ForEach(rows, id: \.0) { k, v in
                    HStack(alignment: .top) { Text(k).small().frame(width: 96, alignment: .leading); Text(v).font(F.plex(14.5)).foregroundStyle(C.ink) }
                }
                if let photo {
                    Button { if let u = URL(string: photo.url) { openURL(u) } } label: {
                        Text("ภาพ: \(photo.caption) — \(photo.credit)").small(11.5, C.dim).multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
        }
        .frame(maxHeight: 380).fixedSize(horizontal: false, vertical: true)
        .glass(18)
    }
}
