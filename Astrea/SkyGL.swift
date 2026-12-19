import GLKit
import OpenGLES
import SwiftUI
import simd

/// 3×3 matrix stored as rows.
struct M3 {
    var a: V3, b: V3, c: V3
    init(_ a: V3, _ b: V3, _ c: V3) { self.a = a; self.b = b; self.c = c }
    var t: M3 { M3(V3(a.x, b.x, c.x), V3(a.y, b.y, c.y), V3(a.z, b.z, c.z)) }
    func apply(_ v: V3) -> V3 { V3(simd_dot(a, v), simd_dot(b, v), simd_dot(c, v)) }
    static func * (l: M3, r: M3) -> M3 {
        let q = r.t
        return M3(q.apply(l.a), q.apply(l.b), q.apply(l.c))
    }
    /// Column by column, as OpenGL wants it.
    var gl: [Float] { [a.x, b.x, c.x, a.y, b.y, c.y, a.z, b.z, c.z].map { Float($0) } }
    /// View turned around the Moon by dragging.
    static func orbit(_ yaw: Double, _ pitch: Double) -> M3 {
        let ca = Astro.cosd(-yaw), sa = Astro.sind(-yaw), cb = Astro.cosd(pitch), sb = Astro.sind(pitch)
        return M3(V3(ca, sa * sb, sa * cb), V3(0, cb, -sb), V3(-sa, ca * sb, ca * cb))
    }
}

extension SIMD3 where Scalar == Double { var f: [Float] { [Float(x), Float(y), Float(z)] } }

enum GLValue { case f(Double), v([Float]) }

/// One picture to draw: shader values for the sky, and for the Moon if it is the subject.
struct GLScene {
    var sky: [String: GLValue]
    var moon: [String: GLValue]?
    var faintOnly: Bool
}

/// Shader values for a sky seen through camera matrix c (rows: right, up, forward; equator of date). Sizes are in pixels.
func skyValues(t: Double, c: M3, w: Double, h: Double, center: CGPoint, scale: Double, stereo: Bool, dens: Double, limit: Double,
               milky: Double, sunAmount: Double, top: [Float], bottom: [Float], zenith: V3? = nil, north: V3? = nil,
               earth: V3? = nil, moonR: Double = 0, moonGlow: Double = 0) -> [String: GLValue] {
    let pm = Astro.precession(t), inv = pm.t, cj = c * pm, sun = Astro.pos("sun", t)
    func j(_ v: V3?) -> GLValue { .v((v.map { inv.apply($0) } ?? V3(0, 0, 1)).f) }
    let ctr: [Float] = [Float(center.x), Float(h - Double(center.y))]
    var o: [String: GLValue] = [:]
    o["C"] = .v(cj.gl); o["Ci"] = .v(cj.t.gl); o["res"] = .v([Float(w), Float(h)]); o["ctr"] = .v(ctr); o["mC"] = .v(ctr)
    o["sc"] = .f(scale); o["pxa"] = .f(1 / scale); o["proj"] = .f(stereo ? 1 : 0); o["zc"] = .v(top); o["hc"] = .v(bottom)
    o["sunD"] = j(Astro.eqV(sun.ra, sun.dec)); o["sunA"] = .f(sunAmount)
    o["space"] = .f(zenith == nil ? 1 : 0); o["gnd"] = .f(zenith == nil ? 0 : 1); o["zen"] = j(zenith); o["nrt"] = j(north)
    o["mwA"] = .f(milky); o["lim"] = .f(limit); o["dpr"] = .f(dens); o["tw"] = .f(0); o["tm"] = .f(0)
    o["earthD"] = j(earth); o["earthR"] = .f(earth == nil ? 0 : 4 * Astro.d2r); o["gmst"] = .f(Astro.lst(t, 0) * Astro.d2r)
    o["mR"] = .f(moonR); o["mG"] = .f(moonGlow)
    return o
}

/// The real sky (Milky Way map and 41,487 catalogue stars) and the Moon in 3D, with the same shaders and data as the web page.
final class SkyGLView: GLKView {
    /// Pixels per point used for drawing.
    static let density: CGFloat = min(UIScreen.main.scale, 2)

    var scene: GLScene? { didSet { setNeedsDisplay() } }
    private var sky: Prog?, pts: Prog?, moon: Prog?
    private var texMw: GLuint = 0, texMoon: GLuint = 0, texSlope: GLuint = 0
    private var quad: GLuint = 0, starBuf: GLuint = 0
    private var starCount = 0, faintFrom = 0

    private final class Prog {
        let id = glCreateProgram()
        private var loc: [String: GLint] = [:]
        init(_ vs: String, _ fs: String) {
            for (type, src) in [(GLenum(GL_VERTEX_SHADER), vs), (GLenum(GL_FRAGMENT_SHADER), fs)] {
                let s = glCreateShader(type)
                src.withCString { p in var q: UnsafePointer<GLchar>? = p; glShaderSource(s, 1, &q, nil) }
                glCompileShader(s)
                var ok: GLint = 0; glGetShaderiv(s, GLenum(GL_COMPILE_STATUS), &ok)
                if ok == 0 {
                    var log = [GLchar](repeating: 0, count: 2048); glGetShaderInfoLog(s, 2048, nil, &log)
                    NSLog("ASTREA shader error: %@", String(cString: log))
                }
                glAttachShader(id, s)
            }
            glLinkProgram(id)
            var ok: GLint = 0; glGetProgramiv(id, GLenum(GL_LINK_STATUS), &ok)
            if ok == 0 { NSLog("ASTREA shader link error") }
        }
        func u(_ n: String) -> GLint {
            if let l = loc[n] { return l }
            let l = glGetUniformLocation(id, n); loc[n] = l; return l
        }
        func set(_ values: [String: GLValue]) {
            for (k, v) in values {
                let l = u(k); if l < 0 { continue }
                switch v {
                case .f(let x): glUniform1f(l, GLfloat(x))
                case .v(let a):
                    if a.count == 2 { glUniform2fv(l, 1, a) } else if a.count == 3 { glUniform3fv(l, 1, a) } else { glUniformMatrix3fv(l, 1, GLboolean(GL_FALSE), a) }
                }
            }
        }
    }

    init() {
        let ctx = EAGLContext(api: .openGLES3) ?? EAGLContext(api: .openGLES2)!
        super.init(frame: .zero, context: ctx)
        contentScaleFactor = Self.density
        enableSetNeedsDisplay = true
        isUserInteractionEnabled = false
        EAGLContext.setCurrent(ctx)
        setUp()
    }
    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() { super.layoutSubviews(); setNeedsDisplay() }

    private func text(_ n: String, _ e: String) -> String { resourceURL(n, e).flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "" }

    private func texture(_ unit: Int32, _ name: String, mip: Bool) -> GLuint {
        var id: GLuint = 0; glGenTextures(1, &id)
        glActiveTexture(GLenum(GL_TEXTURE0 + unit)); glBindTexture(GLenum(GL_TEXTURE_2D), id)
        if let px = Pixels(name, "webp") {
            px.data.withUnsafeBytes {
                glTexImage2D(GLenum(GL_TEXTURE_2D), 0, GL_RGBA, GLsizei(px.w), GLsizei(px.h), 0, GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), $0.baseAddress)
            }
        }
        let t = GLenum(GL_TEXTURE_2D)
        glTexParameteri(t, GLenum(GL_TEXTURE_WRAP_S), GL_REPEAT); glTexParameteri(t, GLenum(GL_TEXTURE_WRAP_T), GL_CLAMP_TO_EDGE)
        glTexParameteri(t, GLenum(GL_TEXTURE_MAG_FILTER), GL_LINEAR)
        glTexParameteri(t, GLenum(GL_TEXTURE_MIN_FILTER), mip ? GL_LINEAR_MIPMAP_LINEAR : GL_LINEAR)
        if mip { glGenerateMipmap(t); glTexParameterf(t, GLenum(0x84FE), 8) } // anisotropic filtering
        return id
    }

    private func buffer(_ d: [Float]) -> GLuint {
        var id: GLuint = 0; glGenBuffers(1, &id); glBindBuffer(GLenum(GL_ARRAY_BUFFER), id)
        glBufferData(GLenum(GL_ARRAY_BUFFER), d.count * 4, d, GLenum(GL_STATIC_DRAW))
        return id
    }

    private func setUp() {
        sky = Prog(text("quad", "vert"), text("sky", "frag")); pts = Prog(text("stars", "vert"), text("stars", "frag"))
        texMw = texture(1, "mw", mip: false)
        quad = buffer([-1, -1, 1, -1, -1, 1, 1, 1])
        guard let u = resourceURL("stars", "bin"), let raw = try? Data(contentsOf: u) else { return }
        let b = [UInt8](raw); starCount = b.count / 6; faintFrom = starCount
        var d = [Float](); d.reserveCapacity(starCount * 5)
        for i in 0..<starCount {
            let o = i * 6
            let ra = Double(UInt16(b[o]) | UInt16(b[o + 1]) << 8) / 65536 * 360
            let dec = Double(Int16(bitPattern: UInt16(b[o + 2]) | UInt16(b[o + 3]) << 8)) / 32767 * 90
            let mag = Float(b[o + 4]) / 25 - 2, bv = Float(b[o + 5]) / 80 - 0.5
            d += Astro.eqV(ra, dec).f; d.append(mag); d.append(bv)
            if mag > 5.5 && faintFrom == starCount { faintFrom = i }
        }
        starBuf = buffer(d)
    }

    private func drawQuad(_ p: Prog) {
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), quad)
        let a = GLuint(bitPattern: glGetAttribLocation(p.id, "a"))
        glEnableVertexAttribArray(a); glVertexAttribPointer(a, 2, GLenum(GL_FLOAT), GLboolean(GL_FALSE), 0, nil)
        glDrawArrays(GLenum(GL_TRIANGLE_STRIP), 0, 4); glDisableVertexAttribArray(a)
    }

    override func draw(_ rect: CGRect) {
        glClearColor(0.008, 0.012, 0.02, 1); glClear(GLbitfield(GL_COLOR_BUFFER_BIT))
        guard let s = scene, let ps = sky, let pp = pts else { return }
        glDisable(GLenum(GL_BLEND)); glUseProgram(ps.id)
        glActiveTexture(GLenum(GL_TEXTURE1)); glBindTexture(GLenum(GL_TEXTURE_2D), texMw); glUniform1i(ps.u("MW"), 1)
        ps.set(s.sky); drawQuad(ps)
        glEnable(GLenum(GL_BLEND)); glBlendFunc(GLenum(GL_ONE), GLenum(GL_ONE)); glUseProgram(pp.id); pp.set(s.sky)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), starBuf)
        let ap = GLuint(bitPattern: glGetAttribLocation(pp.id, "p")), am = GLuint(bitPattern: glGetAttribLocation(pp.id, "m"))
        glEnableVertexAttribArray(ap); glVertexAttribPointer(ap, 3, GLenum(GL_FLOAT), GLboolean(GL_FALSE), 20, nil)
        glEnableVertexAttribArray(am); glVertexAttribPointer(am, 2, GLenum(GL_FLOAT), GLboolean(GL_FALSE), 20, UnsafeRawPointer(bitPattern: 12))
        let from = s.faintOnly ? faintFrom : 0
        glDrawArrays(GLenum(GL_POINTS), GLint(from), GLsizei(starCount - from))
        glDisableVertexAttribArray(ap); glDisableVertexAttribArray(am)
        guard let m = s.moon else { return }
        if moon == nil {
            texMoon = texture(0, "moon_color", mip: true); texSlope = texture(2, "moon_slope", mip: true)
            moon = Prog(text("quad", "vert"), text("moon", "frag"))
        }
        guard let pm = moon else { return }
        glBlendFunc(GLenum(GL_ONE), GLenum(GL_ONE_MINUS_SRC_ALPHA)); glUseProgram(pm.id)
        glActiveTexture(GLenum(GL_TEXTURE0)); glBindTexture(GLenum(GL_TEXTURE_2D), texMoon); glUniform1i(pm.u("T"), 0)
        glActiveTexture(GLenum(GL_TEXTURE2)); glBindTexture(GLenum(GL_TEXTURE_2D), texSlope); glUniform1i(pm.u("S"), 2)
        pm.set(m); drawQuad(pm)
    }
}

struct SkyGL: UIViewRepresentable {
    let scene: GLScene?
    func makeUIView(context: Context) -> SkyGLView { SkyGLView() }
    func updateUIView(_ v: SkyGLView, context: Context) { if let scene { v.scene = scene } }
}

/// An image from the app's resources as RGBA bytes, first row at the top.
struct Pixels {
    let w: Int, h: Int
    var data: [UInt8]
    init?(_ name: String, _ ext: String, scale: Int = 1) {
        guard let u = resourceURL(name, ext), let img = UIImage(contentsOfFile: u.path)?.cgImage else { return nil }
        let w = img.width / scale, h = img.height / scale
        var d = [UInt8](repeating: 255, count: w * h * 4)
        // Keep the stored values: they are read by the shaders, not shown directly.
        let cs = img.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpaceCreateDeviceRGB()
        let ok = d.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        self.w = w; self.h = h; data = d
    }
}
