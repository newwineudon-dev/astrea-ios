import SwiftUI

/// A month of Moon phases; tap a day to see it on the Moon screen.
struct CalendarView: View {
    @EnvironmentObject var vm: AppState
    let onPick: () -> Void
    @State private var month: Date?
    private let wd = ["อา", "จ", "อ", "พ", "พฤ", "ศ", "ส"]

    var body: some View {
        let cal = vm.calendar
        let first = month ?? cal.date(from: cal.dateComponents([.year, .month], from: vm.date(vm.time)))!
        let days = cal.range(of: .day, in: .month, for: first)!.count
        let lead = cal.component(.weekday, from: first) - 1
        let next = cal.date(byAdding: .month, value: 1, to: first)!
        let s = first.timeIntervalSince1970 * 1000, e = next.timeIntervalSince1970 * 1000
        let quarters = Astro.phasesFrom(s - 1, 6).filter { $0.t < e }
        let qDays = Set(quarters.map { cal.component(.day, from: vm.date($0.t)) })
        let selDay = cal.isDate(vm.date(vm.time), equalTo: first, toGranularity: .month) ? cal.component(.day, from: vm.date(vm.time)) : -1
        let today = cal.isDate(Date(), equalTo: first, toGranularity: .month) ? cal.component(.day, from: Date()) : -1

        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("ปฏิทินดวงจันทร์").small()
                HStack {
                    Text(vm.dateText(s, "MMMM yyyy")).font(F.plex(26, .medium)).foregroundStyle(C.ink)
                    Spacer()
                    IconBtn(icon: "chevron.left", label: "เดือนก่อน") { month = cal.date(byAdding: .month, value: -1, to: first) }
                    IconBtn(icon: "chevron.right", label: "เดือนถัดไป") { month = next }
                }
                Text("แสดงที่ \(vm.place.name) · เวลา \(vm.tzLabel)").small().padding(.bottom, 6)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                    ForEach(wd, id: \.self) { Text($0).small(12).frame(maxWidth: .infinity) }
                    ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 10) }
                    ForEach(1...days, id: \.self) { d in
                        let date = cal.date(byAdding: .day, value: d - 1, to: first)!
                        let ph = Astro.phase(date.timeIntervalSince1970 * 1000 + Astro.day / 2)
                        Button { vm.setDay(date); onPick() } label: {
                            VStack(spacing: 4) {
                                Text("\(d)").font(F.plex(13, d == today ? .semibold : .regular)).foregroundStyle(d == today ? C.cream : C.ink)
                                MoonThumb(p: ph.p, size: 30)
                                Text("\(Int(ph.illum * 100))%").small(10, C.dim)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 6)
                            .background { if d == selDay { RoundedRectangle(cornerRadius: 12).fill(Color.clear).glass(12, rim: 0.9, on: true) } }
                            .overlay { if d == today && d != selDay { RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.33)) } }
                            .overlay(alignment: .topTrailing) { if qDays.contains(d) { Circle().fill(C.cream).frame(width: 6, height: 6).padding(5) } }
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("เฟสสำคัญเดือนนี้").font(F.plex(18, .medium)).foregroundStyle(C.ink).padding(.top, 14)
                VStack(spacing: 0) {
                    ForEach(quarters, id: \.self) { q in
                        Button { vm.setMoment(q.t); onPick() } label: {
                            HStack(spacing: 12) {
                                MoonThumb(p: Double(q.q) / 4, size: 30)
                                Text(Astro.quarterNames[q.q]).font(F.plex(15.5)).foregroundStyle(C.ink)
                                Spacer()
                                Text(vm.dateText(q.t, "EEE d MMM · HH:mm")).small()
                            }
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 6).panel()
                Text("จุดสีครีมมุมบนขวา = วันที่มีเฟสสำคัญ · แตะวันเพื่อดูดวงจันทร์วันนั้น").small(12, C.dim).padding(.vertical, 12)
            }
            .padding(16).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
    }
}
