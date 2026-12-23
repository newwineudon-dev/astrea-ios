import XCTest
@testable import Astrea

/// The Swift port must give the same answers as the ASTRÉA web page (values taken from it).
final class AstroTests: XCTestCase {
    let t = 1797465600000.0 // 2026-12-17 00:00 UTC
    let lat = 13.7563, lon = 100.5018

    func testPhaseMatchesWeb() {
        let ph = Astro.phase(t)
        XCTAssertEqual(ph.p, 0.24219376666677195, accuracy: 1e-9)
        XCTAssertEqual(ph.illum, 0.4755100290733778, accuracy: 1e-9)
        XCTAssertEqual(ph.distKm, 391083.6530034435, accuracy: 1e-3)
    }

    func testPositionsMatchWeb() {
        let m = Astro.altaz("moon", t, lat, lon), s = Astro.altaz("sun", t, lat, lon), j = Astro.altaz("jupiter", t, lat, lon)
        XCTAssertEqual(m.alt, -71.09808817538719, accuracy: 1e-7); XCTAssertEqual(m.az, 48.528718541461444, accuracy: 1e-7)
        XCTAssertEqual(s.alt, 4.824894252383744, accuracy: 1e-7); XCTAssertEqual(s.az, 115.47090986602484, accuracy: 1e-7)
        XCTAssertEqual(j.alt, 54.42129490001298, accuracy: 1e-7); XCTAssertEqual(j.az, 273.7685869734803, accuracy: 1e-7)
    }

    func testMoonGeometryMatchesWeb() {
        let g = Astro.moonGeom(t, lat, lon)
        XCTAssertEqual(g.chi, -113.33534520667358, accuracy: 1e-7)
        XCTAssertEqual(g.i, 92.8074672481728, accuracy: 1e-7)
        XCTAssertEqual(g.q, -46.706937603382016, accuracy: 1e-7)
        XCTAssertEqual(Astro.findPhase(180, t), 1798076076532.752, accuracy: 1)
    }

    /// Reference: JPL Horizons, geocentric, 2026-12-19 and 2027-05-16 00:00 UTC.
    func testLibrationMatchesJPL() {
        let a = Astro.moonGeom(1797638400000, lat, lon)
        XCTAssertEqual(a.libLon, -7.84, accuracy: 0.1); XCTAssertEqual(a.libLat, -5.48, accuracy: 0.1); XCTAssertEqual(a.pa, -21.72, accuracy: 0.1)
        let b = Astro.moonGeom(1810425600000, lat, lon)
        XCTAssertEqual(b.libLon, 4.54, accuracy: 0.1); XCTAssertEqual(b.libLat, 4.70, accuracy: 0.1); XCTAssertEqual(b.pa, 22.41, accuracy: 0.1)
    }

    /// Reference: JPL Horizons, Bangkok, 2026-12-19 11:43 UTC.
    func testPositionsMatchJPL() {
        for (n, alt, az) in [("moon", 73.158, 87.493), ("sun", -11.707, 248.463), ("saturn", 76.518, 162.632), ("jupiter", -46.097, 53.328)] {
            let h = Astro.altaz(n, 1797680580000, lat, lon)
            XCTAssertEqual(h.alt, alt, accuracy: 0.05, n); XCTAssertEqual(Astro.n180(az - h.az) * Astro.cosd(alt), 0, accuracy: 0.05, n)
        }
    }

    /// Tapping where a place is drawn opens that place, also after turning the Moon.
    @MainActor func testTapFindsPlace() throws {
        let c = Catalog(), g = Astro.moonGeom(t, lat, lon), cam = MoonCam()
        for turn in [0.0, 40] {
            cam.drag(turn, turn / 2, radius: 150)
            var n = 0
            for f in c.features where f.kind == "c" && f.size >= 1.3 {
                let p = cam.project(g, f.v, 150); if p.z < 0.4 { continue }
                n += 1; XCTAssertEqual(cam.feature(at: CGPoint(x: p.x, y: p.y), g, c.features, radius: 150)?.name, f.name)
            }
            XCTAssertGreaterThan(n, 2)
        }
    }

    func testMatrixAgreesWithHorizonTransform() {
        let e = EqToHorizon(lst: 123.4, lat: lat), v = Astro.eqV(40, 25), a = e.apply(v), b = e.matrix.apply(v)
        XCTAssertEqual(a.x, b.x, accuracy: 1e-12); XCTAssertEqual(a.y, b.y, accuracy: 1e-12); XCTAssertEqual(a.z, b.z, accuracy: 1e-12)
    }

    func testHorizonTransformAgreesWithAltAz() {
        let st = Astro.pos("sun", t), v = EqToHorizon(lst: Astro.lst(t, lon), lat: lat).apply(Astro.eqV(st.ra, st.dec))
        let h = Astro.horiz(st.ra, st.dec, Astro.lst(t, lon), lat), (az, alt) = azAlt(v)
        XCTAssertEqual(alt, h.alt, accuracy: 1e-9); XCTAssertEqual(az, h.az, accuracy: 1e-9)
    }

    func testCatalogAndCitiesLoad() {
        let c = Catalog()
        XCTAssertEqual(c.stars.count, 2841); XCTAssertEqual(c.planets.count, 7); XCTAssertEqual(c.constellations.count, 88)
        XCTAssertEqual(c.byId["Sirius"]?.conId, "CMa"); XCTAssertEqual(c.features.count, 31)
        for f in c.features { XCTAssertNotNil(c.placePhoto(f), f.name) }
        for n in ["moon_color", "moon_slope", "mw"] { XCTAssertNotNil(Pixels(n, "webp", scale: 8), n) }
        for (n, e) in [("quad", "vert"), ("moon", "frag"), ("sky", "frag"), ("stars", "vert"), ("stars", "frag"), ("stars", "bin")] { XCTAssertNotNil(resourceURL(n, e), n) }
        let p = Places()
        XCTAssertGreaterThan(p.cities.count, 30000)
        XCTAssertEqual(p.search("Chiang Mai").first?.cc, "TH")
        XCTAssertNotNil(MoonRenderer.shared?.render(size: 64, chi: 270, i: 90))
    }
}
