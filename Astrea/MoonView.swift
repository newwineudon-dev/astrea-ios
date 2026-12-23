import SwiftUI

struct MoonThumb: View {
    let p: Double
    var size: CGFloat = 42
    var body: some View {
        Group {
            if let img = MoonRenderer.shared?.thumb(p) { Image(decorative: img, scale: 1).resizable() } else { Circle().fill(C.cream.opacity(0.3)) }
        }
        .frame(width: size, height: size)
    }
}

/// Where the Moon's area is on screen, so the 3D picture behind can follow the scrolling.
private struct HeroFrame: PreferenceKey {
    static let defaultValue = CGRect.zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { let n = nextValue(); if n != .zero { value = n } }
}

struct MoonView: View {
    @EnvironmentObject var vm: AppState
    @Environment(\.verticalSizeClass) private var vertical
    let onPlace: () -> Void
    let onSky: () -> Void
    @State private var realSky = true
    @State private var names = true
    @State private var picked: Feature?
    @State private var hero = CGRect.zero
    @State private var heroTop = 0.0
    @State private var lastDrag = CGSize.zero
    @State private var baseZoom: Double?
    @StateObject private var cam = MoonCam()

    private struct Calc {
        let rsM: Astro.RiseSet, rsS: Astro.RiseSet, lunar: String, next: [Astro.Quarter]
        let planets: [(Planet, Astro.RiseSet, Astro.AltAz)]
    }

    /// Keeps the slower numbers (rise, set, phases) while the Moon is being turned.
    private final class CalcCache { var key = "", value: Calc? }
    @State private var cache = CalcCache()

    private var calc: Calc {
        let t = vm.time, p = vm.place, key = "\(Int(t / 6e5))|\(p.lat)|\(p.lon)"
        if cache.key == key, let v = cache.value { return v }
        let v = Calc(rsM: vm.riseSet("moon"), rsS: vm.riseSet("sun"), lunar: vm.lunarDay(), next: Astro.phasesFrom(t, 4),
                     planets: vm.catalog.planets.map { ($0, vm.riseSet($0.id), Astro.altaz($0.id, t, p.lat, p.lon)) })
        cache.key = key; cache.value = v
        return v
    }

    private var radius: Double { Double(min(hero.width, hero.height)) / 2 * 0.88 }

    private var turn: some Gesture {
        SimultaneousGesture(
            DragGesture(minimumDistance: 4)
                .onChanged { v in
                    cam.drag(Double(v.translation.width - lastDrag.width), Double(v.translation.height - lastDrag.height), radius: radius)
                    lastDrag = v.translation
                }
                .onEnded { _ in lastDrag = .zero },
            MagnificationGesture()
                .onChanged { s in if baseZoom == nil { baseZoom = cam.zoom }; cam.zoom = min(8, max(1, (baseZoom ?? 1) * Double(s))) }
                .onEnded { _ in baseZoom = nil }
        )
    }

    var body: some View {
        let ph = Astro.phase(vm.time), c = calc
        let g = Astro.moonGeom(vm.time, vm.place.lat, vm.place.lon)
        VStack(spacing: 0) {
            GeometryReader { geo in
                let top = geo.safeAreaInsets.top
                ZStack(alignment: .top) {
                    MoonHero(t: vm.time, g: g, cam: cam, realSky: realSky, names: names && hero.minY > -hero.height / 3, features: vm.catalog.features,
                             size: CGSize(width: geo.size.width, height: geo.size.height + top), center: CGPoint(x: hero.midX, y: hero.midY + top), radius: radius)
                        .frame(height: geo.size.height, alignment: .bottom)
                        .transaction { $0.animation = nil } // turning the phone must not stretch the picture
                    C.bg.opacity(min(0.86, max(0, (heroTop - Double(hero.minY)) / Double(max(1, geo.size.height)) * 2))).ignoresSafeArea(edges: .top).allowsHitTesting(false)
                    ScrollView { content(ph, c, g, heroHeight(geo.size.height)) }
                    if let f = picked {
                        VStack {
                            Spacer()
                            FeatureCard(f: f, maxHeight: geo.size.height * 0.8) { withAnimation(.easeOut(duration: 0.2)) { picked = nil } }
                                .id(f.id).padding(.horizontal, 12).frame(maxWidth: 560)
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .coordinateSpace(name: "moon")
                .onPreferenceChange(HeroFrame.self) { r in if heroTop == 0 { heroTop = Double(r.minY) }; hero = r }
            }
            TimeDock().padding(10).frame(maxWidth: vertical == .compact ? 1000 : 640)
        }
        .onAppear {
            // Lets automated screenshots open a place: launch with `-moonPlace 13`.
            if let i = UserDefaults.standard.string(forKey: "moonPlace"), let k = Int(i), k < vm.catalog.features.count { picked = vm.catalog.features[k] }
        }
    }

    /// Leaves room for the date and the name of the phase below the Moon.
    private func heroHeight(_ h: CGFloat) -> CGFloat { vertical == .compact ? max(120, h - 90) : max(200, min(h * 0.62, h - 225)) }

    private func content(_ ph: Astro.Phase, _ c: Calc, _ g: Astro.MoonGeom, _ heroH: CGFloat) -> some View {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("ASTRÉA").font(F.plex(17, .semibold)).tracking(2).foregroundStyle(C.ink)
                        Spacer(minLength: 16)
                        Pill(text: vm.place.name, icon: "mappin.and.ellipse", action: onPlace)
                    }
                    moonArea(ph, g).frame(height: heroH).padding(.horizontal, -20)
                    Text("แตะจุดเพื่อดูภาพจริง · ลากเพื่อหมุน · บีบเพื่อซูม").small(12)
                    Text("\(vm.fullDate) · \(vm.hm(vm.time)) น.").small().padding(.top, 12)
                    (Text(vm.live ? "คืนนี้ " : "วันนั้น ").font(F.trirong(38)).foregroundColor(Color(red: 0.7, green: 0.82, blue: 1))
                        + Text("ดวงจันทร์\n\(Astro.phaseName(ph.p))").font(F.plex(36, .medium)).foregroundColor(C.ink))
                        .lineSpacing(2).padding(.top, 4)

                    VStack(spacing: 16) {
                        HStack { Stat(label: "ความสว่าง", value: "\(Int((ph.illum * 100).rounded()))%"); Stat(label: "ตามจันทรคติ", value: c.lunar, sub: "โดยประมาณ") }
                        HStack { Stat(label: "ดวงจันทร์ขึ้น · ตก", value: "\(vm.hm(c.rsM.rise)) · \(vm.hm(c.rsM.set))"); Stat(label: "ระยะห่าง", value: "\(ph.distKm.grouped) กม.") }
                        HStack { Stat(label: "อายุดวงจันทร์", value: String(format: "%.1f วัน", ph.age)); Stat(label: "ดวงอาทิตย์ขึ้น · ตก", value: "\(vm.hm(c.rsS.rise)) · \(vm.hm(c.rsS.set))") }
                        HStack {
                            Stat(label: "ตอนนี้อยู่", value: g.alt > 0 ? "สูง \(Int(g.alt.rounded()))°" : "ใต้ขอบฟ้า")
                            Button(action: onPlace) { Stat(label: "สถานที่", value: vm.place.name, sub: vm.place.sub) }.buttonStyle(.plain)
                        }
                    }
                    .padding(18).panel().padding(.top, 18)

                    Text("เฟสถัดไป").font(F.plex(18, .medium)).foregroundStyle(C.ink).padding(.top, 22).padding(.bottom, 8)
                    HStack(spacing: 8) {
                        ForEach(c.next, id: \.self) { q in
                            VStack(spacing: 3) {
                                MoonThumb(p: Double(q.q) / 4)
                                Text(Astro.quarterNames[q.q]).font(F.plex(13)).foregroundStyle(C.ink).lineLimit(1).minimumScaleFactor(0.8)
                                Text(vm.dateText(q.t)).small(12)
                            }
                            .frame(maxWidth: .infinity).padding(10).panel(16)
                        }
                    }

                    Text("ดาวเคราะห์วันนี้").font(F.plex(18, .medium)).foregroundStyle(C.ink).padding(.top, 22).padding(.bottom, 8)
                    VStack(spacing: 0) {
                        ForEach(c.planets, id: \.0.id) { p, rs, h in
                            HStack(spacing: 10) {
                                Circle().fill(p.color).frame(width: 9, height: 9).shadow(color: p.color, radius: 4)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(p.th).font(F.plex(15.5, .medium)).foregroundStyle(C.ink)
                                    Text("ขึ้น \(vm.hm(rs.rise)) · ตก \(vm.hm(rs.set))").small()
                                }
                                Spacer()
                                Text(h.alt > 0 ? "สูง \(Int(h.alt.rounded()))° \(Astro.dirName(h.az))" : "ใต้ขอบฟ้า").small(13, h.alt > 0 ? C.ink : C.dim)
                            }
                            .padding(.vertical, 9)
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 6).panel()

                    Pill(text: "ดูท้องฟ้าจำลอง", icon: "sparkles", action: onSky).padding(.top, 16)
                    Text("พื้นผิวและความสูงจริงจากยาน LRO ของ NASA · แสงเงาและการเอียงแกนคำนวณตามเวลาจริง").small(11.5, C.dim).padding(.top, 18)
                }
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 20)
                .frame(maxWidth: 680).frame(maxWidth: .infinity)
    }

    private func moonArea(_ ph: Astro.Phase, _ g: Astro.MoonGeom) -> some View {
        Color.clear.contentShape(Rectangle())
            .background(GeometryReader { Color.clear.preference(key: HeroFrame.self, value: $0.frame(in: .named("moon"))) })
            .gesture(TapGesture(count: 2).onEnded { cam.reset() }.exclusively(before: SpatialTapGesture().onEnded { v in
                let q = CGPoint(x: v.location.x - hero.width / 2, y: v.location.y - hero.height / 2)
                let f = cam.feature(at: q, g, vm.catalog.features, radius: radius)
                withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) { picked = f }
            }))
            .highPriorityGesture(turn)
            .accessibilityElement()
            .accessibilityLabel("ดวงจันทร์\(Astro.phaseName(ph.p)) สว่าง \(Int((ph.illum * 100).rounded()))% ลากเพื่อหมุน บีบเพื่อซูม")
            .overlay(alignment: .bottomTrailing) {
                (vertical == .compact ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 8))) {
                    if cam.moved { IconBtn(icon: "arrow.counterclockwise", label: "กลับมุมเดิม") { cam.reset() } }
                    IconBtn(icon: "tag", label: "ชื่อบนดวงจันทร์", on: names) { names.toggle() }
                    IconBtn(icon: "location.north.line", label: realSky ? "หันตามที่เห็นบนฟ้าจริง" : "ทิศเหนืออยู่ด้านบน", on: realSky) { realSky.toggle() }
                }
                .padding(.trailing, 14)
            }
    }
}
