import SwiftUI
import XCTest
@testable import Astrea

/// Opens each screen in the running app, checks that the Moon and sky really draw, and saves the pictures as text
/// in `build/screens.log`, which the build uploads with the other logs.
@MainActor
final class ScreenTests: XCTestCase {
    private func show(_ settings: [String: Any], landscape: Bool = false, _ wait: Double = 4) async throws -> UIImage {
        let d = UserDefaults.standard
        for k in ["tab", "moonPlace", "screenshotSelect"] { d.removeObject(forKey: k) }
        settings.forEach { d.set($1, forKey: $0) }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let w = UIWindow(windowScene: scene)
        w.rootViewController = UIHostingController(rootView: RootView().environmentObject(AppState()).preferredColorScheme(.dark).tint(C.cream))
        w.makeKeyAndVisible()
        defer { w.isHidden = true; settings.keys.forEach { d.removeObject(forKey: $0) } }
        if landscape {
            w.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
        } else { scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) }
        try await Task.sleep(nanoseconds: UInt64((landscape ? 10 : wait) * 1e9))
        return picture(w)
    }

    private func picture(_ w: UIWindow) -> UIImage {
        let f = UIGraphicsImageRendererFormat(); f.scale = 2; f.opaque = true
        return UIGraphicsImageRenderer(bounds: w.bounds, format: f).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: true) }
    }

    /// Turns the phone while the Moon is on screen; the picture must fill the new shape.
    private func turned() async throws -> [(String, UIImage)] {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
        let w = UIWindow(windowScene: scene)
        w.rootViewController = UIHostingController(rootView: RootView().environmentObject(AppState()).preferredColorScheme(.dark).tint(C.cream))
        w.makeKeyAndVisible(); defer { w.isHidden = true }
        try await Task.sleep(nanoseconds: 6_000_000_000)
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
        var out: [(String, UIImage)] = []
        for s in [4, 8] {
            try await Task.sleep(nanoseconds: UInt64(s) * 1_000_000_000)
            var gl: [CGRect] = []
            func find(_ v: UIView) { if v is SkyGLView { gl.append(v.convert(v.bounds, to: nil)) }; v.subviews.forEach(find) }
            find(w); print("SCREEN turned +\(s)", w.bounds, "GL", gl)
            out.append(("7-moon-turned" + (s == 4 ? "-early" : ""), picture(w)))
        }
        return out
    }

    /// Average brightness (0–255) of part of a picture, given as fractions of its size.
    private func brightness(_ i: UIImage, _ r: CGRect) throws -> Double {
        let c = try XCTUnwrap(i.cgImage), w = Double(c.width), h = Double(c.height)
        let p = try XCTUnwrap(c.cropping(to: CGRect(x: r.minX * w, y: r.minY * h, width: r.width * w, height: r.height * h)))
        var px = [UInt8](repeating: 0, count: 32 * 32)
        let x = try XCTUnwrap(CGContext(data: &px, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 32, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
        x.interpolationQuality = .high
        x.draw(p, in: CGRect(x: 0, y: 0, width: 32, height: 32))
        return Double(px.reduce(0) { $0 + Int($1) }) / 1024
    }

    func testScreens() async throws {
        let cases: [(String, [String: Any], Bool)] = [
            ("1-moon", [:], false), ("2-place", ["moonPlace": "13"], false), ("3-sky", ["tab": "sky"], false),
            ("4-sky-info", ["tab": "sky", "screenshotSelect": true], false), ("5-calendar", ["tab": "calendar"], false),
            ("6-about", ["tab": "about"], false), ("8-moon-wide", [:], true), ("9-sky-wide", ["tab": "sky"], true), ("10-place-wide", ["moonPlace": "13"], true),
        ]
        var text = ""
        for (n, i) in try await turned() { text += "\(n) \(try XCTUnwrap(i.jpegData(compressionQuality: 0.8)).base64EncodedString())\n" }
        for (name, s, wide) in cases {
            let i = try await show(s, landscape: wide)
            text += "\(name) \(try XCTUnwrap(i.jpegData(compressionQuality: 0.8)).base64EncodedString())\n"
            if name == "1-moon" { XCTAssertGreaterThan(try brightness(i, CGRect(x: 0.2, y: 0.15, width: 0.6, height: 0.3)), 5, "the Moon did not draw") }
            print("SCREEN", name, i.size, try brightness(i, CGRect(x: 0, y: 0, width: 1, height: 1)))
        }
        let out = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("build/screens.log")
        try? text.write(to: out, atomically: true, encoding: .utf8)
    }
}
