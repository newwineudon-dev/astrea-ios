import AVFoundation
import CoreMotion
import SwiftUI
import UIKit

/// Phone orientation from Core Motion, as forward and screen-up vectors in the horizon frame (x east, y north, z up).
final class Motion: ObservableObject {
    private let m = CMMotionManager()
    @Published private(set) var f: V3?
    @Published private(set) var u: V3?
    private(set) var trueNorth = true
    var available: Bool { m.isDeviceMotionAvailable }

    func start() {
        guard available, !m.isDeviceMotionActive else { return }
        m.deviceMotionUpdateInterval = 1 / 60
        let frames = CMMotionManager.availableAttitudeReferenceFrames()
        let ref: CMAttitudeReferenceFrame = frames.contains(.xTrueNorthZVertical) ? .xTrueNorthZVertical : .xMagneticNorthZVertical
        trueNorth = ref == .xTrueNorthZVertical
        m.startDeviceMotionUpdates(using: ref, to: .main) { [weak self] dm, err in
            guard let self else { return }
            if err != nil, ref == .xTrueNorthZVertical {
                // True north needs location services; fall back to the magnetic compass.
                self.m.stopDeviceMotionUpdates(); self.trueNorth = false
                self.m.startDeviceMotionUpdates(using: .xMagneticNorthZVertical, to: .main) { [weak self] dm, _ in if let dm { self?.update(dm) } }
                return
            }
            if let dm { self.update(dm) }
        }
    }

    func stop() { m.stopDeviceMotionUpdates(); f = nil; u = nil }

    private func update(_ dm: CMDeviceMotion) {
        let R = dm.attitude.rotationMatrix
        // Rows of R are the device axes in the reference frame (x north, y west, z up). Convert to (east, north, up).
        func enu(_ a: Double, _ b: Double, _ c: Double) -> V3 { V3(-b, a, c) }
        let dx = enu(R.m11, R.m12, R.m13), dy = enu(R.m21, R.m22, R.m23), dz = enu(R.m31, R.m32, R.m33)
        let nf = -dz
        let nu: V3
        switch MainActor.assumeIsolated({ Motion.interfaceOrientation }) {
        case .landscapeRight: nu = dx
        case .landscapeLeft: nu = -dx
        case .portraitUpsideDown: nu = -dy
        default: nu = dy
        }
        // Light smoothing to calm sensor jitter without lag.
        f = f.map { ($0 + (nf - $0) * 0.3).unit } ?? nf
        u = u.map { ($0 + (nu - $0) * 0.3).unit } ?? nu
    }

    @MainActor static var interfaceOrientation: UIInterfaceOrientation {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.interfaceOrientation ?? .portrait
    }
}

/// Back camera preview. The picture is only shown on screen, never recorded.
final class Camera: ObservableObject {
    let session = AVCaptureSession()
    /// Horizontal field of view across the sensor's long side, in degrees.
    @Published private(set) var longFov: Double = 67
    @Published private(set) var running = false
    private let queue = DispatchQueue(label: "astrea.camera")
    private var configured = false

    static func requestAccess(_ done: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: done(true)
        case .notDetermined: AVCaptureDevice.requestAccess(for: .video) { ok in DispatchQueue.main.async { done(ok) } }
        default: done(false)
        }
    }

    func start() {
        queue.async { [self] in
            if !configured {
                session.beginConfiguration()
                session.sessionPreset = .photo // 4:3, like the sensor
                if let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                   let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input) {
                    session.addInput(input)
                    let fov = Double(dev.activeFormat.videoFieldOfView)
                    DispatchQueue.main.async { if fov > 10 { self.longFov = fov } }
                }
                session.commitConfiguration()
                configured = true
            }
            if !session.isRunning { session.startRunning() }
            let r = session.isRunning
            DispatchQueue.main.async { self.running = r }
        }
    }

    func stop() {
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
            DispatchQueue.main.async { self.running = false }
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        override func layoutSubviews() {
            super.layoutSubviews()
            guard let c = preview.connection else { return }
            let o = Motion.interfaceOrientation
            if #available(iOS 17.0, *) {
                let angle: CGFloat = switch o { case .landscapeRight: 0; case .landscapeLeft: 180; case .portraitUpsideDown: 270; default: 90 }
                if c.isVideoRotationAngleSupported(angle) { c.videoRotationAngle = angle }
            } else {
                let v: AVCaptureVideoOrientation = switch o { case .landscapeRight: .landscapeRight; case .landscapeLeft: .landscapeLeft; case .portraitUpsideDown: .portraitUpsideDown; default: .portrait }
                if c.isVideoOrientationSupported { c.videoOrientation = v }
            }
        }
    }

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.preview.session = session
        v.preview.videoGravity = .resizeAspectFill
        v.backgroundColor = .black
        return v
    }

    func updateUIView(_ v: PreviewView, context: Context) { v.setNeedsLayout() }
}
