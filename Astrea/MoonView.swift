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

struct MoonView: View {
    @EnvironmentObject var vm: AppState
    let onPlace: () -> Void
    let onSky: () -> Void
    @State private var realSky = true
    @State private var moonImg: CGImage?

    private struct Calc {
        let g: Astro.MoonGeom, rsM: Astro.RiseSet, rsS: Astro.RiseSet, lunar: String, next: [Astro.Quarter]
        let planets: [(Planet, Astro.RiseSet, Astro.AltAz)]
    }

    private var calc: Calc {
        let t = vm.time, p = vm.place
        return Calc(g: Astro.moonGeom(t, p.lat, p.lon), rsM: vm.riseSet("moon"), rsS: vm.riseSet("sun"), lunar: vm.lunarDay(),
                    next: Astro.phasesFrom(t, 4),
                    planets: vm.catalog.planets.map { ($0, vm.riseSet($0.id), Astro.altaz($0.id, t, p.lat, p.lon)) })
    }

    var body: some View {
        let ph = Astro.phase(vm.time)
        let c = calc
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("ASTRÉA").font(F.plex(17, .semibold)).tracking(2).foregroundStyle(C.ink)
                        Spacer()
                        Text(vm.tzLabel).small()
                    }
                    Button { withAnimation(.easeInOut(duration: 0.4)) { realSky.toggle() } } label: {
                        ZStack {
                            Circle().fill(RadialGradient(colors: [C.cream.opacity(0.12), .clear], center: .center, startRadius: 60, endRadius: 230))
                            if let moonImg {
                                Image(decorative: moonImg, scale: 1).resizable().scaledToFit().padding(14)
                                    .transition(.opacity)
                            }
                        }
                        .frame(maxWidth: 440).aspectRatio(1, contentMode: .fit).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("ดวงจันทร์\(Astro.phaseName(ph.p)) สว่าง \(Int((ph.illum * 100).rounded()))%")
                    Text(realSky ? "แตะดวงจันทร์: ตอนนี้หันตามที่เห็นบนฟ้าจริงจาก\(vm.place.name)" : "แตะดวงจันทร์: ตอนนี้ทิศเหนือของดวงจันทร์อยู่ด้านบน")
                        .small(12, C.dim).frame(maxWidth: .infinity)
                    Text("\(vm.fullDate) · \(vm.hm(vm.time)) น.").small().padding(.top, 18)
                    (Text(vm.live ? "คืนนี้ " : "วันนั้น ").font(F.trirong(38)).foregroundColor(Color(red: 0.7, green: 0.82, blue: 1))
                        + Text("ดวงจันทร์\n\(Astro.phaseName(ph.p))").font(F.plex(36, .medium)).foregroundColor(C.ink))
                        .lineSpacing(2).padding(.top, 4)

                    VStack(spacing: 16) {
                        HStack { Stat(label: "ความสว่าง", value: "\(Int((ph.illum * 100).rounded()))%"); Stat(label: "ตามจันทรคติ", value: c.lunar, sub: "โดยประมาณ") }
                        HStack { Stat(label: "ดวงจันทร์ขึ้น · ตก", value: "\(vm.hm(c.rsM.rise)) · \(vm.hm(c.rsM.set))"); Stat(label: "ระยะห่าง", value: "\(ph.distKm.grouped) กม.") }
                        HStack { Stat(label: "อายุดวงจันทร์", value: String(format: "%.1f วัน", ph.age)); Stat(label: "ดวงอาทิตย์ขึ้น · ตก", value: "\(vm.hm(c.rsS.rise)) · \(vm.hm(c.rsS.set))") }
                        HStack {
                            Stat(label: "ตอนนี้อยู่", value: c.g.alt > 0 ? "สูง \(Int(c.g.alt.rounded()))°" : "ใต้ขอบฟ้า")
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
                    Text("ภาพพื้นผิวดวงจันทร์: Gregory H. Revera, CC BY-SA 3.0 · แสงเงาคำนวณตามเฟสจริง").small(11.5, C.dim).padding(.top, 18)
                }
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 170)
                .frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            TimeDock(onPlace: onPlace).padding(10).frame(maxWidth: 640)
        }
        .task(id: "\(Int(vm.time / 6e5))|\(vm.place.lat)|\(vm.place.lon)|\(realSky)") {
            let g = c.g, rs = realSky
            let img = await Task.detached(priority: .userInitiated) {
                MoonRenderer.shared?.render(size: 720, phaseAngle: g.i, limbAngle: rs ? g.chi - g.q : g.chi, rotation: rs ? g.q : 0)
            }.value
            withAnimation(.easeInOut(duration: 0.35)) { moonImg = img }
        }
    }
}
