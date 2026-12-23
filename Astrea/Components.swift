import CoreLocation
import SwiftUI

struct IconBtn: View {
    let icon: String, label: String
    var on = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 17, weight: .regular)).foregroundStyle(C.ink)
                .frame(width: 44, height: 44).glass(11, rim: 0.18, on: on)
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }
}

struct Pill: View {
    let text: String
    var icon: String? = nil
    var on = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon { Image(systemName: icon).font(.system(size: 15)) }
                Text(text).font(F.plex(15)).lineLimit(1)
            }
            .foregroundStyle(C.ink).padding(.horizontal, 14).frame(minHeight: 44).glass(11, rim: 0.18, on: on)
        }
        .buttonStyle(.plain)
    }
}

struct Stat: View {
    let label: String, value: String
    var sub: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).small()
            Text(value).font(F.plex(19, .medium)).foregroundStyle(C.ink).lineLimit(1).minimumScaleFactor(0.7)
            if let sub { Text(sub).small(12, C.dim).lineLimit(1) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Date and time controls at the bottom of the Moon and Sky screens.
struct TimeDock: View {
    @EnvironmentObject var vm: AppState
    @Environment(\.verticalSizeClass) private var vertical
    @State private var choosing = false

    var body: some View {
        // A phone held sideways has little height, so everything shares one row.
        let layout = vertical == .compact ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 6))
        layout {
            HStack(spacing: 6) {
                IconBtn(icon: "chevron.left", label: "วันก่อนหน้า") { vm.shiftDays(-1) }
                Button { choosing = true } label: {
                    Text(vm.shortDate).font(F.plex(15)).foregroundStyle(C.ink).lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).glass(11, rim: 0.18)
                }
                .buttonStyle(.plain).accessibilityLabel("เลือกวันที่ \(vm.fullDate)")
                IconBtn(icon: "chevron.right", label: "วันถัดไป") { vm.shiftDays(1) }
                Pill(text: "วันนี้") { vm.setDay(Date()) }
            }
            HStack(spacing: 10) {
                Text(vm.hm(vm.time)).font(F.plex(19, .medium)).foregroundStyle(C.ink).frame(width: 58, alignment: .leading).padding(.leading, 6)
                Slider(value: Binding(get: { vm.minutes }, set: { vm.minutes = $0.rounded() }), in: 0...1439).tint(Color(red: 0.56, green: 0.69, blue: 0.88))
                    .accessibilityLabel("เวลา")
                Pill(text: "ตอนนี้", on: vm.live) { vm.goNow() }
            }
        }
        .padding(8).glass(16)
        .sheet(isPresented: $choosing) {
            ScrollView {
                VStack(alignment: .trailing, spacing: 4) {
                    Pill(text: "เสร็จ") { choosing = false }
                    DatePicker("วันที่", selection: Binding(get: { vm.date(vm.time) }, set: { vm.setDay($0) }), displayedComponents: .date)
                        .datePickerStyle(.graphical).labelsHidden().environment(\.locale, Locale(identifier: "th_TH"))
                        .environment(\.calendar, Calendar(identifier: .buddhist)).environment(\.timeZone, vm.zone)
                }
                .padding(16)
            }
            .presentationDetents([.height(460), .large])
        }
    }
}

/// One-shot location request.
final class Locator: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let m = CLLocationManager()
    private var done: ((CLLocation?) -> Void)?
    override init() { super.init(); m.delegate = self; m.desiredAccuracy = kCLLocationAccuracyKilometer }
    func locate(_ cb: @escaping (CLLocation?) -> Void) {
        done = cb
        switch m.authorizationStatus {
        case .notDetermined: m.requestWhenInUseAuthorization()
        case .denied, .restricted: finish(nil)
        default: m.requestLocation()
        }
    }
    func locationManagerDidChangeAuthorization(_ mgr: CLLocationManager) {
        guard done != nil else { return }
        switch mgr.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: mgr.requestLocation()
        case .denied, .restricted: finish(nil)
        default: break
        }
    }
    func locationManager(_ mgr: CLLocationManager, didUpdateLocations l: [CLLocation]) { finish(l.last) }
    func locationManager(_ mgr: CLLocationManager, didFailWithError error: Error) { finish(nil) }
    private func finish(_ l: CLLocation?) { let d = done; done = nil; DispatchQueue.main.async { d?(l) } }
}

/// Two numbers: latitude and longitude.
private func coordinates(_ s: String) -> (Double, Double)? {
    let p = s.split(whereSeparator: { $0 == "," || $0 == " " }).map { Double($0) }
    guard p.count == 2, let la = p[0], let lo = p[1] else { return nil }
    return (la, lo)
}

/// Choose any place on Earth: search 34,400 cities, type coordinates, or use the phone's location.
struct PlaceSheet: View {
    @EnvironmentObject var vm: AppState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var locator = Locator()
    @State private var q = ""
    @State private var results: [(City, String?)] = []
    @State private var msg = ""
    @State private var loading = true

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(C.mute)
                        TextField("ค้นหาเมือง อำเภอ ประเทศ หรือพิกัด", text: $q).font(F.plex(16)).submitLabel(.search)
                            .autocorrectionDisabled().onSubmit(submit)
                    }
                    .padding(.horizontal, 12).frame(height: 46).glass(12, rim: 0.25)
                    IconBtn(icon: "location", label: "ใช้ตำแหน่งของฉัน", action: useMyLocation)
                }
                if !msg.isEmpty { Text(msg).font(F.plex(13.5)).foregroundStyle(Color(red: 0.95, green: 0.81, blue: 0.65)) }
                Text(loading ? "กำลังโหลดรายชื่อเมือง…" : q.isEmpty ? "เมืองใกล้ \(vm.place.name)" : results.isEmpty ? "ไม่พบสถานที่นี้" : "ผลการค้นหา").small()
                List(results, id: \.0.id) { c, dist in
                    Button { choose(vm.places.place(c)) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.title).font(F.plex(16, .medium)).foregroundStyle(C.ink)
                                Text((c.th.isEmpty || c.th == c.en ? "" : c.en + " · ") + vm.places.subtitle(c)).small().lineLimit(1)
                            }
                            Spacer()
                            if let dist { Text(dist).small() }
                        }
                    }
                    .listRowBackground(Color.clear)
                }
                .listStyle(.plain).scrollContentBackground(.hidden)
                Text("ข้อมูลเมืองจาก GeoNames (CC BY 4.0)").small(11.5, C.dim)
            }
            .padding(.horizontal, 16).padding(.top, 6)
            .background(C.bg.opacity(0.6))
            .navigationTitle("สถานที่สังเกตการณ์").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("ปิด") { dismiss() } } }
        }
        .task(id: q) { await refresh() }
        .presentationDetents([.large]).preferredColorScheme(.dark)
    }

    private func refresh() async {
        let places = vm.places, query = q, here = vm.place
        let r: [(City, String?)] = await Task.detached(priority: .userInitiated) {
            _ = places.cities.count
            func near(_ la: Double, _ lo: Double, _ n: Int) -> [(City, String?)] { places.nearest(la, lo, n).map { ($0.0, "\(Int($0.1)) กม.") } }
            if let (la, lo) = coordinates(query) {
                return (-90...90).contains(la) && (-180...180).contains(lo) ? near(la, lo, 8) : []
            }
            if query.trimmingCharacters(in: .whitespaces).isEmpty { return near(here.lat, here.lon, 12) }
            return places.search(query).map { ($0, nil) }
        }.value
        loading = false
        results = r
    }

    private func submit() {
        if let (la, lo) = coordinates(q), abs(la) <= 90, abs(lo) <= 180 { fromPoint(la, lo, nil) }
        else if let f = results.first { choose(vm.places.place(f.0)) }
    }

    private func useMyLocation() {
        msg = "กำลังหาตำแหน่ง…"
        locator.locate { l in
            if let l { fromPoint(l.coordinate.latitude, l.coordinate.longitude, "ตำแหน่งของฉัน") }
            else { msg = "ใช้ตำแหน่งไม่ได้ ลองเปิดสิทธิ์ตำแหน่งในการตั้งค่า หรือค้นหาชื่อเมืองแทน" }
        }
    }

    private func fromPoint(_ la: Double, _ lo: Double, _ label: String?) {
        let near = vm.places.nearest(la, lo, 1).first
        let name = label ?? near.map { $0.1 < 30 ? $0.0.title : "ใกล้ \($0.0.title)" } ?? "พิกัดที่เลือก"
        choose(Place(lat: la, lon: lo, name: name, sub: near.map { vm.places.subtitle($0.0) } ?? String(format: "%.2f, %.2f", la, lo),
                     tz: near?.0.tz ?? ""))
    }

    private func choose(_ p: Place) { vm.choosePlace(p); dismiss() }
}
