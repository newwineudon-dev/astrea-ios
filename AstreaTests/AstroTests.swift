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

    func testHorizonTransformAgreesWithAltAz() {
        let st = Astro.pos("sun", t), v = EqToHorizon(lst: Astro.lst(t, lon), lat: lat).apply(Astro.eqV(st.ra, st.dec))
        let h = Astro.horiz(st.ra, st.dec, Astro.lst(t, lon), lat), (az, alt) = azAlt(v)
        XCTAssertEqual(alt, h.alt, accuracy: 1e-9); XCTAssertEqual(az, h.az, accuracy: 1e-9)
    }

    func testCatalogAndCitiesLoad() {
        let c = Catalog()
        XCTAssertEqual(c.stars.count, 114); XCTAssertEqual(c.planets.count, 7); XCTAssertEqual(c.milkyWay.count, 850)
        let p = Places()
        XCTAssertGreaterThan(p.cities.count, 30000)
        XCTAssertEqual(p.search("Chiang Mai").first?.cc, "TH")
        XCTAssertNotNil(MoonRenderer.shared?.render(size: 64, phaseAngle: 90, limbAngle: 270))
    }
}
