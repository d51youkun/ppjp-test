import SwiftUI
import AVFoundation
import Photos
import ImageIO
import UniformTypeIdentifiers

@main
struct SilentCameraApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

// MARK: - カメラ管理（動画フレーム切り取り方式・シャッター音なし）
final class CameraManager: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "silentcamera.session")
    private var input: AVCaptureDeviceInput?
    private let output = AVCaptureVideoDataOutput()
    private var latestBuffer: CVPixelBuffer?
    private let bufferLock = NSLock()

    @Published var authorized = false
    @Published var denied = false
    @Published var isFront = false
    @Published var resolutionText = ""
    @Published var lastThumbnail: UIImage?
    @Published var savedCount = 0
    @Published var statusText = ""
    @Published var zoom: CGFloat = 1.0

    private var device: AVCaptureDevice?

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            authorized = true; configure(position: .back)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] ok in
                DispatchQueue.main.async {
                    self?.authorized = ok
                    self?.denied = !ok
                    if ok { self?.configure(position: .back) }
                }
            }
        default:
            denied = true
        }
    }

    private func configure(position: AVCaptureDevice.Position) {
        queue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            self.session.sessionPreset = .inputPriority
            if let old = self.input { self.session.removeInput(old); self.input = nil }
            guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
                  let inp = try? AVCaptureDeviceInput(device: dev),
                  self.session.canAddInput(inp) else {
                self.session.commitConfiguration()
                DispatchQueue.main.async { self.statusText = "カメラが見つかりません" }
                return
            }
            self.session.addInput(inp)
            self.input = inp
            self.device = dev
            // 最大ビデオ解像度フォーマットを選択（30fps以上優先）
            let formats = dev.formats.filter { fmt in
                fmt.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 24 }
            }
            if let best = formats.max(by: {
                let a = CMVideoFormatDescriptionGetDimensions($0.formatDescription)
                let b = CMVideoFormatDescriptionGetDimensions($1.formatDescription)
                return Int64(a.width) * Int64(a.height) < Int64(b.width) * Int64(b.height)
            }) {
                try? dev.lockForConfiguration()
                dev.activeFormat = best
                if dev.isFocusModeSupported(.continuousAutoFocus) { dev.focusMode = .continuousAutoFocus }
                if dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
                dev.videoZoomFactor = 1.0
                dev.unlockForConfiguration()
                let d = CMVideoFormatDescriptionGetDimensions(best.formatDescription)
                DispatchQueue.main.async {
                    self.resolutionText = "\(d.width)×\(d.height)"
                    self.zoom = 1.0
                }
            }
            if !self.session.outputs.contains(self.output) {
                self.output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
                self.output.alwaysDiscardsLateVideoFrames = true
                self.output.setSampleBufferDelegate(self, queue: DispatchQueue(label: "silentcamera.frames"))
                if self.session.canAddOutput(self.output) { self.session.addOutput(self.output) }
            }
            if let conn = self.output.connection(with: .video) {
                conn.videoRotationAngle = 90
                conn.isVideoMirrored = (position == .front)
            }
            self.session.commitConfiguration()
            if !self.session.isRunning { self.session.startRunning() }
            DispatchQueue.main.async { self.isFront = (position == .front) }
        }
    }

    func switchCamera() { configure(position: isFront ? .back : .front) }

    func setZoom(_ factor: CGFloat) {
        guard let dev = device else { return }
        let clamped = min(max(factor, 1.0), min(dev.maxAvailableVideoZoomFactor, 10.0))
        queue.async {
            try? dev.lockForConfiguration()
            dev.videoZoomFactor = clamped
            dev.unlockForConfiguration()
            DispatchQueue.main.async { self.zoom = clamped }
        }
    }

    func focus(at point: CGPoint) {
        guard let dev = device else { return }
        queue.async {
            try? dev.lockForConfiguration()
            if dev.isFocusPointOfInterestSupported {
                dev.focusPointOfInterest = point
                if dev.isFocusModeSupported(.autoFocus) { dev.focusMode = .autoFocus }
            }
            if dev.isExposurePointOfInterestSupported {
                dev.exposurePointOfInterest = point
                if dev.isExposureModeSupported(.autoExpose) { dev.exposureMode = .autoExpose }
            }
            dev.unlockForConfiguration()
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let buf = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        bufferLock.lock(); latestBuffer = buf; bufferLock.unlock()
    }

    // 最新フレームをJPEG化して写真アプリへ保存（音・バイブなし）
    func capture() {
        bufferLock.lock(); let buf = latestBuffer; bufferLock.unlock()
        guard let buf else {
            DispatchQueue.main.async { self.statusText = "フレーム取得待ちです" }
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let ci = CIImage(cvPixelBuffer: buf)
            let ctx = CIContext()
            guard let cg = ctx.createCGImage(ci, from: ci.extent) else { return }
            let data = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return }
            let now = Date()
            let fmt = DateFormatter(); fmt.dateFormat = "yyyy:MM:dd HH:mm:ss"
            let exif: [String: Any] = [
                kCGImagePropertyExifDateTimeOriginal as String: fmt.string(from: now),
                kCGImagePropertyExifDateTimeDigitized as String: fmt.string(from: now),
            ]
            let props: [String: Any] = [
                kCGImageDestinationLossyCompressionQuality as String: 1.0,
                kCGImagePropertyExifDictionary as String: exif,
                kCGImagePropertyTIFFDictionary as String: [kCGImagePropertyTIFFSoftware as String: "無音カメラ 1.0.0"],
            ]
            CGImageDestinationAddImage(dest, cg, props as CFDictionary)
            guard CGImageDestinationFinalize(dest) else { return }
            let thumb = UIImage(cgImage: cg)
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                guard status == .authorized || status == .limited else {
                    DispatchQueue.main.async { self?.statusText = "写真への保存が許可されていません" }
                    return
                }
                PHPhotoLibrary.shared().performChanges {
                    let req = PHAssetCreationRequest.forAsset()
                    req.addResource(with: .photo, data: data as Data, options: nil)
                } completionHandler: { ok, _ in
                    DispatchQueue.main.async {
                        if ok {
                            self?.lastThumbnail = thumb
                            self?.savedCount += 1
                            self?.statusText = "保存しました（無音）"
                        } else {
                            self?.statusText = "保存に失敗しました"
                        }
                    }
                }
            }
        }
    }
}

// MARK: - プレビュー
struct PreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    var onTap: (CGPoint) -> Void
    func makeUIView(context: Context) -> PreviewUIView {
        let v = PreviewUIView()
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspectFill
        v.onTap = onTap
        return v
    }
    func updateUIView(_ uiView: PreviewUIView, context: Context) { uiView.onTap = onTap }
}

final class PreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    var onTap: ((CGPoint) -> Void)?
    override init(frame: CGRect) {
        super.init(frame: frame)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped(_:))))
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func tapped(_ g: UITapGestureRecognizer) {
        let p = g.location(in: self)
        onTap?(previewLayer.captureDevicePointConverted(fromLayerPoint: p))
    }
}

// MARK: - 画面
struct ContentView: View {
    @StateObject private var cam = CameraManager()
    @State private var burstTimer: Timer?
    @State private var pinchBase: CGFloat = 1.0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if cam.denied {
                VStack(spacing: 16) {
                    Text("カメラの許可が必要です").font(.title2).foregroundColor(.white)
                    Text("設定アプリで「無音カメラ」のカメラを許可してください。").foregroundColor(.gray)
                }.padding()
            } else {
                PreviewView(session: cam.session) { cam.focus(at: $0) }
                    .ignoresSafeArea()
                    .gesture(MagnificationGesture()
                        .onChanged { v in cam.setZoom(pinchBase * v) }
                        .onEnded { _ in pinchBase = cam.zoom })

                VStack {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("無音カメラ").font(.headline).foregroundColor(.white)
                            Text(cam.resolutionText.isEmpty ? "動画フレーム切り取り方式" : "\(cam.resolutionText)・動画フレーム切り取り")
                                .font(.caption).foregroundColor(.white.opacity(0.8))
                            Text("画質は純正カメラの写真より落ちます。シャッター音は鳴りません。")
                                .font(.caption2).foregroundColor(.white.opacity(0.7))
                        }
                        Spacer()
                        if cam.zoom > 1.01 {
                            Text(String(format: "%.1f×", cam.zoom))
                                .font(.caption).bold().foregroundColor(.white)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Color.blue.opacity(0.8)).cornerRadius(8)
                        }
                    }
                    .padding()
                    .background(LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom))

                    Spacer()

                    if !cam.statusText.isEmpty {
                        Text(cam.statusText).font(.caption).foregroundColor(.white)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Color.black.opacity(0.55)).cornerRadius(8)
                    }

                    HStack(alignment: .center) {
                        // サムネイル
                        Group {
                            if let t = cam.lastThumbnail {
                                Image(uiImage: t).resizable().scaledToFill()
                            } else {
                                Color.white.opacity(0.15)
                            }
                        }
                        .frame(width: 56, height: 56).cornerRadius(10).clipped()
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.6), lineWidth: 1))

                        Spacer()

                        // シャッター（タップ=1枚、長押し=連写）
                        Circle()
                            .fill(Color.white)
                            .frame(width: 84, height: 84)
                            .overlay(Circle().stroke(Color.blue, lineWidth: 5).frame(width: 96, height: 96))
                            .gesture(
                                LongPressGesture(minimumDuration: 0.35)
                                    .onEnded { _ in
                                        burstTimer?.invalidate()
                                        burstTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { _ in cam.capture() }
                                    }
                            )
                            .simultaneousGesture(TapGesture().onEnded {
                                if burstTimer != nil { burstTimer?.invalidate(); burstTimer = nil }
                                cam.capture()
                            })

                        Spacer()

                        Button { cam.switchCamera() } label: {
                            Image(systemName: "arrow.triangle.2.circlepath.camera")
                                .font(.system(size: 26)).foregroundColor(.white)
                                .frame(width: 56, height: 56)
                                .background(Color.blue.opacity(0.85)).clipShape(Circle())
                        }
                    }
                    .padding(.horizontal, 28).padding(.bottom, 28).padding(.top, 10)
                    .background(LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom))
                }
            }
        }
        .onAppear { cam.start() }
        .onDisappear { burstTimer?.invalidate(); burstTimer = nil }
    }
}
