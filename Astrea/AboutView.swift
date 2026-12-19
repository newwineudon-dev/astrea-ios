import SwiftUI

private struct Fold<Inner: View>: View {
    let title: String
    @State var open: Bool
    @ViewBuilder let content: () -> Inner
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.easeInOut(duration: 0.25)) { open.toggle() } } label: {
                HStack {
                    Text(title).font(F.plex(16, .medium)).foregroundStyle(C.ink)
                    Spacer()
                    Image(systemName: open ? "minus" : "plus").foregroundStyle(C.mute)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open { VStack(alignment: .leading, spacing: 8, content: content).transition(.opacity) }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).panel(18)
    }
}

private struct P: View {
    let t: String
    init(_ t: String) { self.t = t }
    var body: some View { Text(t).font(F.plex(14)).foregroundStyle(C.mute).lineSpacing(4).fixedSize(horizontal: false, vertical: true) }
}

struct AboutView: View {
    @EnvironmentObject var vm: AppState
    @Environment(\.openURL) private var openURL
    @State private var confirm = false
    @State private var wiped = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("ASTRÉA").font(F.plex(30, .semibold)).tracking(4).foregroundStyle(C.ink)
                P("ดูดวงจันทร์และท้องฟ้าของวันไหนก็ได้ จากที่ไหนก็ได้บนโลก คำนวณทั้งหมดในเครื่อง ใช้ได้แม้ไม่มีอินเทอร์เน็ต")
                Fold(title: "ความเป็นส่วนตัว", open: true) {
                    P("แอปนี้ไม่มีบัญชีผู้ใช้ ไม่มีโฆษณา ไม่มีตัวติดตาม และไม่ส่งข้อมูลใดออกจากเครื่อง")
                    P("• ตำแหน่ง: ใช้เฉพาะเมื่อคุณกด “ใช้ตำแหน่งของฉัน” เพื่อคำนวณท้องฟ้า ณ จุดนั้น แล้วเก็บไว้ในเครื่องนี้เท่านั้น")
                    P("• กล้อง: ภาพจากกล้องแสดงบนจอเพื่อซ้อนแผนที่ดาว ไม่มีการบันทึกหรือส่งออก")
                    P("• เซนเซอร์ทิศทาง: ใช้หมุนท้องฟ้าตามโทรศัพท์ ไม่มีการเก็บ")
                    P("ข้อมูลที่เก็บในเครื่อง: สถานที่ที่เลือก และค่าปรับเทียบกล้อง ลบได้ทุกเมื่อด้วยปุ่มด้านล่าง")
                }
                Fold(title: "ข้อกำหนดการใช้งาน", open: false) {
                    P("ใช้ได้ฟรีเพื่อการเรียนรู้และเพลิดเพลิน ค่าที่แสดงเป็นการคำนวณโดยประมาณ (ตำแหน่งคลาดได้ราว 1–2 ลิปดา เวลาขึ้น–ตกคลาดได้ไม่กี่นาที) วันทางจันทรคติเป็นค่าประมาณ ไม่ใช่ปฏิทินหลวง")
                    P("อย่าใช้เพื่อการเดินเรือ การบิน หรือเรื่องที่ต้องการความแม่นยำสูง และระวังรอบตัวเมื่อเดินพร้อมส่องกล้อง ห้ามส่องดวงอาทิตย์โดยตรง")
                    P("แอปให้มา “ตามสภาพ” โดยไม่มีการรับประกันใด ๆ เท่าที่กฎหมายอนุญาต")
                }
                Fold(title: "เครดิตและสัญญาอนุญาต", open: false) {
                    P("ดวงจันทร์ 3 มิติ: CGI Moon Kit และทางช้างเผือก: Deep Star Maps 2020 — NASA’s Scientific Visualization Studio (ข้อมูล LRO และ Gaia DR2: ESA/Gaia/DPAC) ย่อขนาดและปรับสี")
                    P("ภาพสถานที่บนดวงจันทร์ (ครอบตัดและย่อขนาด): NASA และ James Stuby (สาธารณสมบัติ / CC0) · ฉางเอ๋อ 4: CNSA/Siyu Zhang/Kevin M. Gill, CC BY 2.0 · จันทรายาน 3: ISRO, GODL-India · ลิงก์ต้นฉบับอยู่ในการ์ดของแต่ละแห่ง")
                    P("ภาพถ่ายดวงจันทร์ในการ์ดข้อมูล: Gregory H. Revera, CC BY-SA 3.0 (Wikimedia Commons)")
                    ForEach(vm.catalog.photos.values.filter { $0.key != "moon" }.sorted { $0.key < $1.key }, id: \.key) { ph in
                        Button { if let u = URL(string: ph.url) { openURL(u) } } label: {
                            Text("\(ph.caption) — \(ph.credit)").font(F.plex(13)).foregroundStyle(C.mute).multilineTextAlignment(.leading)
                        }
                        .buttonStyle(.plain)
                    }
                    P("ข้อมูลเมือง: GeoNames (CC BY 4.0) · ข้อมูลแผ่นดิน: Natural Earth (สาธารณสมบัติ)")
                    P("ดาวฤกษ์: HYG Database, CC BY-SA 4.0 (คัดเลือกและแปลงรูปแบบ ข้อมูลที่แปลงแล้วใช้สัญญาเดียวกัน) · เส้นกลุ่มดาว: d3-celestial © 2015 Olaf Frohn, BSD-3-Clause · วงโคจร: สูตรของ Paul Schlyter")
                    P("ฟอนต์: IBM Plex Sans Thai และ Trirong — SIL Open Font License 1.1")
                }
                HStack(spacing: 8) {
                    Pill(text: wiped ? "ลบแล้ว" : "ลบข้อมูลที่บันทึกไว้") { confirm = true }
                    Pill(text: "ติดต่อ / แจ้งปัญหา") { openURL(URL(string: "https://github.com/newwineudon-dev/astrea/issues")!) }
                }
                .padding(.top, 6)
                Text("ปรับปรุงล่าสุด 19 ธ.ค. 2569 · เวอร์ชัน 1.1").small(12, C.dim).padding(.vertical, 12)
            }
            .padding(16).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .confirmationDialog("ลบข้อมูลในเครื่อง?", isPresented: $confirm, titleVisibility: .visible) {
            Button("ลบ", role: .destructive) { vm.resetAll(); wiped = true }
            Button("ยกเลิก", role: .cancel) {}
        } message: { Text("สถานที่ที่เลือกและค่าปรับเทียบกล้องจะถูกลบ แล้วกลับไปใช้ค่าเริ่มต้น (กรุงเทพฯ)") }
    }
}
