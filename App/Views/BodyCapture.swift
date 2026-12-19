import SwiftUI
import RealityKit
import SceneKit

/// Where the scan of your body is kept
enum BodyModelStore {
    static var url: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Corps", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("corps.usdz")
    }
    static var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    /// Loads the scan, stands it up at 1.75 m, feet at 0, and paints each zone by its fatigue
    static func node(fatigue: BodyFatigue, colors: (Double) -> UIColor) -> SCNNode? {
        guard exists, let scene = try? SCNScene(url: url, options: [.checkConsistency: false]) else { return nil }
        let holder = SCNNode()
        for c in scene.rootNode.childNodes { holder.addChildNode(c) }
        let flat = holder.flattenedClone()
        guard let geo = flat.geometry, let src = geo.sources(for: .vertex).first else { return nil }
        let (minV, maxV) = flat.boundingBox
        let height = Double(maxV.y - minV.y)
        guard height > 0.01 else { return nil }
        let k = 1.75 / height
        // read the vertices to give each one the colour of its zone
        var cols: [Float] = []
        cols.reserveCapacity(src.vectorCount * 4)
        let cx = Double(minV.x + maxV.x) / 2, cz = Double(minV.z + maxV.z) / 2
        src.data.withUnsafeBytes { raw in
            for i in 0..<src.vectorCount {
                let base = src.dataOffset + i * src.dataStride
                let x = Double(raw.load(fromByteOffset: base, as: Float.self))
                let y = Double(raw.load(fromByteOffset: base + src.bytesPerComponent, as: Float.self))
                let z = Double(raw.load(fromByteOffset: base + 2 * src.bytesPerComponent, as: Float.self))
                let h = (y - Double(minV.y)) / height
                let side = hypot(x - cx, z - cz) / height
                let zone: String
                if h > 0.86 { zone = "Nerfs" }
                else if h > 0.45 && side > 0.12 { zone = "Bras" }
                else if h > 0.52 { zone = "Tronc" }
                else if h > 0.28 { zone = "Jambes" }
                else { zone = "Mollets" }
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                colors(fatigue.value(zone)).getRed(&r, green: &g, blue: &b, alpha: &a)
                cols.append(contentsOf: [Float(r), Float(g), Float(b), 1])
            }
        }
        let colorData = cols.withUnsafeBufferPointer { Data(buffer: $0) }
        let colorSrc = SCNGeometrySource(data: colorData, semantic: .color, vectorCount: src.vectorCount, usesFloatComponents: true,
                                         componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
        let others = geo.sources.filter { $0.semantic != .color }
        let painted = SCNGeometry(sources: others + [colorSrc], elements: geo.elements)
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor.white
        m.metalness.contents = 0.35
        m.roughness.contents = 0.25
        m.transparency = 0.95
        painted.materials = [m]
        let n = SCNNode(geometry: painted)
        n.name = "scan"
        n.scale = SCNVector3(Float(k), Float(k), Float(k))
        n.position = SCNVector3(Float(-cx * k), Float(-Double(minV.y) * k) - 0.12, Float(-cz * k))
        let pivot = SCNNode()
        pivot.addChildNode(n)
        return pivot
    }
}

/// Guided capture of your body with the camera and the LiDAR, then a 3D model made on the iPhone
struct BodyCaptureView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var session: ObjectCaptureSession?
    @State private var progress: Double?
    @State private var message = ""
    @State private var failed = false

    private var folder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("ScanCorps", isDirectory: true)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let p = progress {
                VStack(spacing: 18) {
                    Text("Modélisation de ton corps").font(.system(size: 24, weight: .thin, design: .serif)).foregroundStyle(.white)
                    ProgressView(value: p).tint(.white).padding(.horizontal, 40)
                    Text("\(Int(p * 100)) % · garde l'app ouverte").font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.7))
                }
            } else if let s = session {
                ObjectCaptureView(session: s).ignoresSafeArea()
                VStack {
                    Text(hint(s.state)).font(.system(size: 14, weight: .light)).foregroundStyle(.white)
                        .padding(12).background(Capsule().fill(.black.opacity(0.5))).padding(.top, 20)
                    Spacer()
                    controls(s)
                }
            } else {
                intro
            }
        }
        .preferredColorScheme(.dark)
        .alert("Le scan n'a pas abouti", isPresented: $failed) { Button("OK") { session = nil; progress = nil } } message: { Text(message) }
    }

    private var intro: some View {
        VStack(spacing: 18) {
            Image(systemName: "figure.stand").font(.system(size: 54, weight: .thin)).foregroundStyle(.white)
            Text("Scanner ton corps").font(.system(size: 28, weight: .thin, design: .serif)).foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 10) {
                Text("1. Demande à quelqu'un de tenir le téléphone.")
                Text("2. Tiens-toi debout, immobile, bras légèrement écartés, dans un endroit bien éclairé, sur un fond simple.")
                Text("3. La personne tourne lentement autour de toi, deux tours : un à hauteur de poitrine, un plus bas.")
                Text("4. Le modèle est calculé sur l'iPhone : compte quelques minutes.")
            }
            .font(.system(size: 14, weight: .light)).foregroundStyle(.white.opacity(0.85)).padding(.horizontal, 26)
            if ObjectCaptureSession.isSupported {
                Button { start() } label: {
                    Text("Commencer").font(.system(size: 16, weight: .medium)).foregroundStyle(.black)
                        .padding(.horizontal, 44).padding(.vertical, 14).background(Capsule().fill(.white))
                }
            } else {
                Text("Ce téléphone ne permet pas la capture 3D.").foregroundStyle(.white.opacity(0.7))
            }
            Button("Annuler") { dismiss() }.foregroundStyle(.white.opacity(0.7))
        }
    }

    private func hint(_ st: ObjectCaptureSession.CaptureState) -> String {
        switch st {
        case .ready: return "Vise le corps entier, puis touche Détecter"
        case .detecting: return "Ajuste le cadre autour du corps, puis Capturer"
        case .capturing: return "Tourne lentement autour, sans t'arrêter"
        case .finishing: return "Finalisation…"
        case .completed: return "Capture terminée"
        case .failed: return "Échec de la capture"
        default: return "Préparation…"
        }
    }

    @ViewBuilder
    private func controls(_ s: ObjectCaptureSession) -> some View {
        HStack(spacing: 14) {
            Button("Annuler") { s.cancel(); session = nil }.buttonStyle(.bordered).tint(.white)
            switch s.state {
            case .ready:
                Button("Détecter") { _ = s.startDetecting() }.buttonStyle(.borderedProminent)
            case .detecting:
                Button("Capturer") { s.startCapturing() }.buttonStyle(.borderedProminent)
            case .capturing:
                Button(s.userCompletedScanPass ? "Terminer" : "Terminer le tour") { s.finish() }.buttonStyle(.borderedProminent)
            default:
                EmptyView()
            }
        }
        .padding(.bottom, 30)
        .onChange(of: s.state) { _, st in
            if case .completed = st { reconstruct() }
            if case .failed(let e) = st { message = e.localizedDescription; failed = true }
        }
    }

    private func start() {
        try? FileManager.default.removeItem(at: folder)
        let images = folder.appendingPathComponent("Images", isDirectory: true)
        let check = folder.appendingPathComponent("Points", isDirectory: true)
        try? FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: check, withIntermediateDirectories: true)
        let s = ObjectCaptureSession()
        var cfg = ObjectCaptureSession.Configuration()
        cfg.checkpointDirectory = check
        cfg.isOverCaptureEnabled = true
        s.start(imagesDirectory: images, configuration: cfg)
        session = s
    }

    private func reconstruct() {
        progress = 0
        let images = folder.appendingPathComponent("Images", isDirectory: true)
        let out = BodyModelStore.url
        Task {
            do {
                var cfg = PhotogrammetrySession.Configuration()
                cfg.checkpointDirectory = folder.appendingPathComponent("Points", isDirectory: true)
                let ps = try PhotogrammetrySession(input: images, configuration: cfg)
                try? FileManager.default.removeItem(at: out)
                try ps.process(requests: [.modelFile(url: out, detail: .reduced)])
                for try await o in ps.outputs {
                    switch o {
                    case .requestProgress(_, let f): await MainActor.run { progress = f }
                    case .processingComplete: await MainActor.run { session = nil; progress = nil; dismiss() }
                    case .requestError(_, let e): await MainActor.run { message = e.localizedDescription; failed = true }
                    default: break
                    }
                }
            } catch {
                await MainActor.run { message = error.localizedDescription; failed = true }
            }
        }
    }
}
