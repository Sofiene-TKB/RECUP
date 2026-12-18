import Foundation
import SwiftUI
import AVFoundation
import AVKit

/// Records video at the highest frame rate of the back camera (240 fps on recent iPhones).
/// The file keeps real timestamps, so every frame gives the exact time.
final class SlowMoRecorder: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate {
    @Published var isRecording = false
    @Published var fps: Double = 0
    @Published var recordedURL: URL?
    @Published var error: String?

    let session = AVCaptureSession()
    private let output = AVCaptureMovieFileOutput()
    private let queue = DispatchQueue(label: "slowmo.session")
    private var configured = false

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { ok in
            guard ok else {
                DispatchQueue.main.async { self.error = "Autorise la caméra dans Réglages › Récup." }
                return
            }
            self.queue.async {
                if !self.configured { self.configure() }
                if !self.session.isRunning { self.session.startRunning() }
            }
        }
    }

    func stop() {
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    private func configure() {
        session.beginConfiguration()
        session.sessionPreset = .inputPriority
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            DispatchQueue.main.async { self.error = "Caméra indisponible." }
            return
        }
        session.addInput(input)
        if session.canAddOutput(output) { session.addOutput(output) }

        var best: AVCaptureDevice.Format?
        var bestRate = 0.0
        var bestWidth: Int32 = 0
        for f in device.formats {
            let dims = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            guard dims.height <= 1080 else { continue }
            for r in f.videoSupportedFrameRateRanges {
                if r.maxFrameRate > bestRate || (r.maxFrameRate == bestRate && dims.width > bestWidth) {
                    bestRate = r.maxFrameRate
                    bestWidth = dims.width
                    best = f
                }
            }
        }
        if let best = best, (try? device.lockForConfiguration()) != nil {
            device.activeFormat = best
            let d = CMTime(value: 1, timescale: CMTimeScale(bestRate))
            device.activeVideoMinFrameDuration = d
            device.activeVideoMaxFrameDuration = d
            device.unlockForConfiguration()
        }
        session.commitConfiguration()
        configured = true
        DispatchQueue.main.async { self.fps = bestRate }
    }

    func toggleRecording() {
        if output.isRecording {
            output.stopRecording()
        } else {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("test-\(UUID().uuidString).mov")
            recordedURL = nil
            output.startRecording(to: url, recordingDelegate: self)
            isRecording = true
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        DispatchQueue.main.async {
            self.isRecording = false
            self.recordedURL = outputFileURL
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}

struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeUIView(context: Context) -> PlayerView {
        let v = PlayerView()
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspect
        v.backgroundColor = .black
        return v
    }

    func updateUIView(_ uiView: PlayerView, context: Context) {}
}

/// Frame-by-frame viewer: you move to the exact frame of each event and tap to mark it.
struct VideoMarkerView: View {
    let url: URL
    let labels: [String]
    let onDone: ([Double]) -> Void

    @State private var player: AVPlayer
    @State private var duration: Double = 1
    @State private var current: Double = 0
    @State private var marks: [Double] = []
    @State private var fps: Double = 240
    @State private var observer: Any?

    init(url: URL, labels: [String], onDone: @escaping ([Double]) -> Void) {
        self.url = url
        self.labels = labels
        self.onDone = onDone
        _player = State(initialValue: AVPlayer(url: url))
    }

    private var nextLabel: String? { marks.count < labels.count ? labels[marks.count] : nil }

    var body: some View {
        VStack(spacing: 12) {
            PlayerLayerView(player: player)
                .frame(maxWidth: .infinity)
                .frame(height: 380)
                .clipShape(RoundedRectangle(cornerRadius: 18))

            Text(String(format: "%.3f s  ·  image %d", current, Int((current * fps).rounded())))
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(.secondary)

            Slider(value: Binding(get: { current }, set: { v in
                current = v
                player.seek(to: CMTime(seconds: v, preferredTimescale: 6000), toleranceBefore: .zero, toleranceAfter: .zero)
            }), in: 0...max(duration, 0.1))

            HStack(spacing: 10) {
                stepButton("-10", -10)
                stepButton("-1", -1)
                stepButton("+1", 1)
                stepButton("+10", 10)
            }

            if let label = nextLabel {
                Button {
                    marks.append(current)
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                } label: {
                    Label("Marquer : \(label)", systemImage: "flag.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(GoldButtonStyle())
                .controlSize(.large)
            } else {
                Button {
                    onDone(marks)
                } label: {
                    Label("Valider", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(GoldButtonStyle())
                .tint(Theme.good)
                .controlSize(.large)
            }

            ForEach(Array(marks.enumerated()), id: \.offset) { i, t in
                HStack {
                    Text(labels[i]).foregroundStyle(.secondary)
                    Spacer()
                    Text(String(format: "%.3f s", t)).monospacedDigit()
                }
                .font(.subheadline)
            }
            if !marks.isEmpty {
                Button("Annuler le dernier repère", role: .destructive) { marks.removeLast() }
                    .font(.footnote)
            }
        }
        .task { await setup() }
        .onDisappear {
            if let o = observer { player.removeTimeObserver(o) }
        }
    }

    private func stepButton(_ title: String, _ n: Int) -> some View {
        Button(title) {
            player.pause()
            player.currentItem?.step(byCount: n)
            UISelectionFeedbackGenerator().selectionChanged()
        }
        .buttonStyle(ChromeButtonStyle())
        .frame(maxWidth: .infinity)
    }

    private func setup() async {
        let asset = AVURLAsset(url: url)
        if let d = try? await asset.load(.duration) { duration = d.seconds }
        if let track = try? await asset.loadTracks(withMediaType: .video).first,
           let rate = try? await track.load(.nominalFrameRate), rate > 0 {
            fps = Double(rate)
        }
        player.pause()
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 600), queue: .main) { t in
            current = t.seconds
        }
    }
}

/// Full flow: film in slow motion, then mark the events.
struct SlowMoCaptureView: View {
    let labels: [String]
    let instructions: String
    let onDone: ([Double]) -> Void

    @StateObject private var recorder = SlowMoRecorder()

    var body: some View {
        VStack(spacing: 14) {
            if let url = recorder.recordedURL {
                VideoMarkerView(url: url, labels: labels, onDone: onDone)
                Button("Refilmer") { recorder.recordedURL = nil }
                    .font(.footnote)
            } else {
                ZStack(alignment: .bottom) {
                    CameraPreview(session: recorder.session)
                        .frame(height: 440)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                    Button {
                        recorder.toggleRecording()
                        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                    } label: {
                        ZStack {
                            Circle().stroke(.white, lineWidth: 4).frame(width: 74, height: 74)
                            RoundedRectangle(cornerRadius: recorder.isRecording ? 6 : 30)
                                .fill(Theme.alert)
                                .frame(width: recorder.isRecording ? 30 : 60, height: recorder.isRecording ? 30 : 60)
                        }
                        .animation(.spring(duration: 0.3), value: recorder.isRecording)
                    }
                    .padding(.bottom, 16)
                }
                Text(recorder.fps > 0 ? "Ralenti \(Int(recorder.fps)) images/s" : "Préparation de la caméra…")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(instructions).font(.footnote).foregroundStyle(.secondary)
                if let e = recorder.error { Text(e).foregroundStyle(Theme.alert).font(.footnote) }
            }
        }
        .onAppear { recorder.start() }
        .onDisappear { recorder.stop() }
    }
}
