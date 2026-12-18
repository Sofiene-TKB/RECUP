import SwiftUI
import Combine

enum MeasureMethod: String, CaseIterable, Identifiable {
    case belt = "Ceinture", video = "Vidéo ralentie", manual = "Manuel"
    var id: String { rawValue }
}

/// Opens the right test screen
struct TestRunner: View {
    let kind: TestKind
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            switch kind {
            case .cmj, .sj, .approach, .dropJump: JumpRunView(kind: kind)
            case .fvJump: FVJumpRunView()
            case .sprint: SprintRunView()
            case .ruffier: RuffierRunView()
            case .cooper: CooperRunView()
            case .braking: BrakingRunView()
            }
        }
        .luxScreen()
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
        }
    }
}

// MARK: - Belt jump capture (200 Hz)

/// Listens to the belt and reports every detected jump while visible.
struct BeltJumpListener: View {
    @EnvironmentObject var polar: PolarService
    let onJump: (JumpDetector.Jump) -> Void
    @State private var detector = JumpDetector()

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: polar.accActive && polar.highRate ? "dot.radiowaves.left.and.right" : "hourglass")
                .foregroundStyle(polar.accActive && polar.highRate ? Theme.good : Theme.caution)
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: polar.accActive)
            Text(polar.state != .connected ? "Connecte la ceinture d'abord (Réglages)."
                 : (polar.accActive && polar.highRate ? "Prêt : saute ! Les sauts sont détectés automatiquement." : "Passage de la ceinture en mode 200 Hz…"))
                .font(.subheadline)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SmokedGlass(radius: 14))
        .onAppear {
            detector.reset()
            detector.onJump = { j in
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                onJump(j)
            }
            polar.accListener = { t, x, y, z in detector.add(t: t, x: x, y: y, z: z) }
            polar.setHighRate(true)
        }
        .onDisappear {
            polar.accListener = nil
            polar.setHighRate(false)
        }
    }
}

struct Attempt: Identifiable {
    let id = UUID()
    var height: Double          // m
    var flight: Double?         // s
    var contact: Double?        // s
    var speed: Double?          // m/s (approach)
    var rsi: Double? { contact.map { Biomech.rsi(height: height, contact: $0) } }
}

// MARK: - CMJ / SJ / approach / drop jump

struct JumpRunView: View {
    let kind: TestKind
    @EnvironmentObject var tests: TestStore
    @Environment(\.dismiss) private var dismiss

    @State private var method: MeasureMethod = .belt
    @State private var attempts: [Attempt] = []
    @State private var showVideo = false
    @State private var manualHeight: Double?
    @State private var manualContact: Double?
    @State private var manualSpeed: Double?
    @State private var boxHeight: Double = 35
    @State private var measureSpeed = true
    @State private var markerGap: Double = 3

    private var best: Attempt? {
        if kind == .dropJump {
            return attempts.filter { $0.rsi != nil }.max { ($0.rsi ?? 0) < ($1.rsi ?? 0) }
        }
        return attempts.max { $0.height < $1.height }
    }

    private var referenceCMJ: Double? {
        // Best CMJ of the last 60 days, in metres
        let recent = tests.history(.cmj).filter { $0.date > Date().addingTimeInterval(-60 * 86400) }
        return recent.compactMap { $0.values["h"] }.max().map { $0 / 100 }
    }

    private var videoLabels: [String] {
        switch kind {
        case .dropJump: return ["Premier contact au sol", "Décollage", "Atterrissage"]
        case .approach: return measureSpeed ? ["Buste au repère 1", "Buste au repère 2", "Décollage (dernier contact)", "Atterrissage"]
                                            : ["Décollage (dernier contact)", "Atterrissage"]
        default: return ["Décollage (dernier contact)", "Atterrissage (premier contact)"]
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Méthode", selection: $method) {
                    ForEach(MeasureMethod.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                if kind == .dropJump {
                    Stepper("Hauteur de la marche : \(Int(boxHeight)) cm", value: $boxHeight, in: 10...80, step: 5)
                }
                if kind == .approach && method == .video {
                    Toggle("Mesurer la vitesse d'élan", isOn: $measureSpeed)
                    if measureSpeed {
                        Stepper(String(format: "Écart entre les repères : %.1f m", markerGap), value: $markerGap, in: 1...10, step: 0.5)
                    }
                }

                switch method {
                case .belt:
                    BeltJumpListener { j in
                        withAnimation(.spring) {
                            attempts.append(Attempt(height: j.height, flight: j.flight, contact: j.contact))
                        }
                    }
                    if kind == .dropJump {
                        Text("La ceinture détecte la chute puis le rebond : seul le rebond (avec temps de contact) compte.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                case .video:
                    Button { showVideo = true } label: {
                        Label("Filmer un essai au ralenti", systemImage: "video.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GoldButtonStyle())
                    .controlSize(.large)
                    Text("Téléphone posé au sol ou sur un support, à 2–3 m, cadré sur tes pieds.")
                        .font(.caption).foregroundStyle(.secondary)
                case .manual:
                    manualInputs
                }

                if !attempts.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Essais").font(.system(size: 16, weight: .regular))
                        ForEach(Array(attempts.enumerated()), id: \.element.id) { i, a in
                            HStack {
                                Text("#\(i + 1)").foregroundStyle(.secondary)
                                Text(String(format: "%.1f cm", a.height * 100)).font(.system(size: 16, weight: .regular))
                                if let c = a.contact { Text(String(format: "· contact %.0f ms", c * 1000)).font(.caption) }
                                if let r = a.rsi { Text(String(format: "· RSI %.2f", r)).font(.caption.weight(.medium)) }
                                if let s = a.speed { Text(String(format: "· %.2f m/s", s)).font(.caption) }
                                Spacer()
                                if a.id == best?.id { Image(systemName: "star.fill").foregroundStyle(Theme.jump) }
                            }
                            .transition(.move(edge: .top).combined(with: .opacity))
                        }
                    }
                    .tintCard(kind.group.color)

                    if kind == .approach, let b = best {
                        approachSummary(b)
                    }

                    Button {
                        save()
                    } label: {
                        Label("Enregistrer le meilleur essai", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GoldButtonStyle())
                    .tint(Theme.good)
                    .controlSize(.large)
                    .disabled(best == nil)
                }
            }
            .padding()
        }
        .sheet(isPresented: $showVideo) {
            NavigationStack {
                ScrollView {
                    SlowMoCaptureView(labels: videoLabels,
                                      instructions: "Filme l'essai, puis avance image par image et marque chaque instant.") { marks in
                        addFromVideo(marks)
                        showVideo = false
                    }
                    .padding()
                }
                .luxScreen()
                .navigationTitle("Vidéo ralentie")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showVideo = false } } }
            }
        }
    }

    @ViewBuilder
    private var manualInputs: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Hauteur (cm)")
                TextField("ex. 45", value: $manualHeight, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            }
            if kind == .dropJump {
                HStack {
                    Text("Temps de contact (ms)")
                    TextField("ex. 220", value: $manualContact, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
            }
            if kind == .approach {
                HStack {
                    Text("Vitesse d'élan (m/s, facultatif)")
                    TextField("ex. 5.5", value: $manualSpeed, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
            }
            Button("Ajouter l'essai") {
                guard let h = manualHeight, h > 0 else { return }
                withAnimation(.spring) {
                    attempts.append(Attempt(height: h / 100, flight: nil, contact: manualContact.map { $0 / 1000 }, speed: manualSpeed))
                }
                manualHeight = nil
            }
            .buttonStyle(ChromeButtonStyle())
        }
        .tintCard(kind.group.color)
    }

    private func approachSummary(_ b: Attempt) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Conversion élan → hauteur").font(.system(size: 16, weight: .regular))
            if let ref = referenceCMJ {
                StatRow(label: "Gain vs ton CMJ", value: String(format: "× %.2f", b.height / ref))
                if let s = b.speed, let c = Biomech.conversion(approachHeight: b.height, standingHeight: ref, approachSpeed: s) {
                    StatRow(label: "Vitesse d'élan convertie", value: String(format: "%.0f %%", c))
                    Text("Une partie de l'énergie est toujours perdue (amortissement, frottements) : le but est de faire monter ce pourcentage, pas d'atteindre 100 %.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text("Fais un test CMJ pour comparer.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .tintCard(Theme.decel)
    }

    private func addFromVideo(_ m: [Double]) {
        var a: Attempt?
        switch kind {
        case .dropJump where m.count >= 3:
            let flight = m[2] - m[1]
            a = Attempt(height: Biomech.heightFromFlight(flight), flight: flight, contact: m[1] - m[0])
        case .approach where measureSpeed && m.count >= 4:
            let flight = m[3] - m[2]
            let dt = m[1] - m[0]
            a = Attempt(height: Biomech.heightFromFlight(flight), flight: flight, contact: nil,
                        speed: dt > 0 ? markerGap / dt : nil)
        default:
            if m.count >= 2 {
                let flight = m[m.count - 1] - m[m.count - 2]
                a = Attempt(height: Biomech.heightFromFlight(flight), flight: flight, contact: nil)
            }
        }
        if let a = a, a.height > 0 { withAnimation(.spring) { attempts.append(a) } }
    }

    private func save() {
        guard let b = best else { return }
        var v: [String: Double] = ["h": b.height * 100, "attempts": Double(attempts.count)]
        if let f = b.flight { v["flight"] = f * 1000 }
        if kind == .dropJump {
            if let c = b.contact { v["contact"] = c * 1000 }
            if let r = b.rsi { v["rsi"] = r }
            v["box"] = boxHeight
        }
        if kind == .approach {
            if let s = b.speed { v["vh"] = s }
            if let ref = referenceCMJ {
                v["ratio"] = b.height / ref
                if let s = b.speed, let c = Biomech.conversion(approachHeight: b.height, standingHeight: ref, approachSpeed: s) { v["conv"] = c }
            }
        }
        let series = attempts.map { [$0.height * 100, ($0.contact ?? 0) * 1000] }
        tests.add(TestResult(kind: kind, date: Date(), method: method.rawValue, values: v, series: series))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

// MARK: - Force-velocity profile (loaded squat jumps)

struct FVJumpRunView: View {
    @EnvironmentObject var tests: TestStore
    @Environment(\.dismiss) private var dismiss

    struct Row: Identifiable {
        let id = UUID()
        var load: Double
        var height: Double?     // cm
    }

    @State private var method: MeasureMethod = .belt
    @State private var rows: [Row] = [Row(load: 0), Row(load: 10), Row(load: 20), Row(load: 30)]
    @State private var listeningRow: UUID?
    @State private var videoRow: UUID?

    private var profile: Biomech.FVProfile? {
        Biomech.jumpProfile(jumps: rows.compactMap { r in r.height.map { (load: r.load, height: $0 / 100) } },
                            mass: Prefs.massKg, hPO: Prefs.hPO)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(String(format: "Poids %.0f kg · poussée %.0f cm", Prefs.massKg, Prefs.hPO * 100))
                        .font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                    Text("Réglages › Corps").font(.caption).foregroundStyle(.secondary)
                }

                Picker("Méthode", selection: $method) {
                    ForEach(MeasureMethod.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                if method == .belt && listeningRow != nil {
                    BeltJumpListener { j in
                        guard let id = listeningRow, let i = rows.firstIndex(where: { $0.id == id }) else { return }
                        let h = j.height * 100
                        withAnimation(.spring) { rows[i].height = max(rows[i].height ?? 0, h) }
                    }
                }

                ForEach($rows) { $row in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading) {
                            Text("Sac").font(.caption2).foregroundStyle(.secondary)
                            HStack(spacing: 2) {
                                Text("+")
                                TextField("kg", value: $row.load, format: .number)
                                    .keyboardType(.decimalPad).frame(width: 44)
                                Text("kg")
                            }
                        }
                        Spacer()
                        if method == .manual {
                            TextField("cm", value: $row.height, format: .number)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 70)
                            Text("cm")
                        } else {
                            Text(row.height.map { String(format: "%.1f cm", $0) } ?? "--").font(.system(size: 16, weight: .regular))
                            Button {
                                if method == .belt {
                                    listeningRow = listeningRow == row.id ? nil : row.id
                                } else {
                                    videoRow = row.id
                                }
                            } label: {
                                Image(systemName: method == .belt
                                      ? (listeningRow == row.id ? "stop.circle.fill" : "dot.radiowaves.left.and.right")
                                      : "video.fill")
                            }
                            .buttonStyle(ChromeButtonStyle())
                            .tint(listeningRow == row.id ? Theme.alert : Theme.power)
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(listeningRow == row.id ? Theme.power.opacity(0.15) : Theme.card))
                }
                HStack {
                    Button("Ajouter une charge") { rows.append(Row(load: (rows.last?.load ?? 0) + 10)) }
                    Spacer()
                    if rows.count > 2 { Button("Retirer", role: .destructive) { rows.removeLast() } }
                }
                .font(.footnote)

                if let p = profile {
                    VStack(alignment: .leading, spacing: 10) {
                        FVChart(profile: p).frame(height: 240)
                        StatRow(label: "F0", value: String(format: "%.1f N/kg", p.F0))
                        StatRow(label: "V0", value: String(format: "%.2f m/s", p.V0))
                        StatRow(label: "Pmax", value: String(format: "%.1f W/kg", p.Pmax))
                        StatRow(label: "Profil / optimal", value: String(format: "%.0f %%", p.ratio))
                        StatRow(label: "Déficit (FVimb)", value: String(format: "%.0f %%", p.imbalance))
                        Text(p.orientation).font(.system(size: 16, weight: .regular))
                        Text(p.advice).font(.subheadline).foregroundStyle(.secondary)
                        if p.r2 < 0.9 {
                            Text("R² faible : refais un essai sur la charge qui semble fausse.").font(.caption).foregroundStyle(Theme.caution)
                        }
                    }
                    .tintCard(Theme.power)

                    Button { save(p) } label: {
                        Label("Enregistrer le profil", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GoldButtonStyle())
                    .tint(Theme.good)
                    .controlSize(.large)
                } else {
                    Text("Mesure au moins 2 charges différentes pour calculer ton profil.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .sheet(item: Binding(get: { videoRow.map { IdentifiedUUID(id: $0) } }, set: { videoRow = $0?.id })) { item in
            NavigationStack {
                ScrollView {
                    SlowMoCaptureView(labels: ["Décollage", "Atterrissage"],
                                      instructions: "Squat jump avec le sac : marque le décollage puis l'atterrissage.") { m in
                        if m.count >= 2, let i = rows.firstIndex(where: { $0.id == item.id }) {
                            let h = Biomech.heightFromFlight(m[1] - m[0]) * 100
                            rows[i].height = max(rows[i].height ?? 0, h)
                        }
                        videoRow = nil
                    }
                    .padding()
                }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { videoRow = nil } } }
            }
        }
    }

    private func save(_ p: Biomech.FVProfile) {
        let v: [String: Double] = ["F0": p.F0, "V0": p.V0, "Pmax": p.Pmax, "Sfv": p.Sfv, "SfvOpt": p.SfvOpt,
                                   "ratio": p.ratio, "FVimb": p.imbalance, "r2": p.r2,
                                   "mass": Prefs.massKg, "hPO": Prefs.hPO]
        let series = rows.compactMap { r in r.height.map { [r.load, $0 / 100] } }
        tests.add(TestResult(kind: .fvJump, date: Date(), method: method.rawValue, values: v, series: series))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

struct IdentifiedUUID: Identifiable { let id: UUID }

// MARK: - Sprint 30 m

struct SprintRunView: View {
    @EnvironmentObject var tests: TestStore
    @Environment(\.dismiss) private var dismiss

    @State private var method: MeasureMethod = .video
    @State private var times: [Double?] = [nil, nil, nil, nil]
    @State private var showVideo = false
    private let distances: [Double] = [5, 10, 20, 30]

    private var profile: Biomech.SprintProfile? {
        let splits = zip(distances, times).compactMap { d, t in t.map { (d: d, t: $0) } }
        return Biomech.sprintProfile(splits: splits, mass: Prefs.massKg, heightM: Prefs.heightCm / 100)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Méthode", selection: $method) {
                    Text("Vidéo ralentie").tag(MeasureMethod.video)
                    Text("Manuel").tag(MeasureMethod.manual)
                }
                .pickerStyle(.segmented)

                if method == .video {
                    Button { showVideo = true } label: {
                        Label("Filmer le sprint", systemImage: "video.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GoldButtonStyle())
                    .controlSize(.large)
                }

                VStack(spacing: 10) {
                    ForEach(distances.indices, id: \.self) { i in
                        HStack {
                            Text("\(Int(distances[i])) m")
                            Spacer()
                            TextField("s", value: $times[i], format: .number.precision(.fractionLength(2)))
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                            Text("s").foregroundStyle(.secondary)
                        }
                    }
                }
                .tintCard(Theme.speed)

                if let p = profile {
                    VStack(alignment: .leading, spacing: 8) {
                        StatRow(label: "30 m (modèle)", value: String(format: "%.2f s", p.t30))
                        StatRow(label: "10 m (modèle)", value: String(format: "%.2f s", p.t10))
                        StatRow(label: "Vitesse max", value: String(format: "%.2f m/s (%.1f km/h)", p.vmax, p.vmax * 3.6))
                        StatRow(label: "F0 horizontale", value: String(format: "%.1f N/kg", p.F0))
                        StatRow(label: "V0", value: String(format: "%.2f m/s", p.V0))
                        StatRow(label: "Pmax", value: String(format: "%.1f W/kg", p.Pmax))
                    }
                    .tintCard(Theme.speed)

                    Button { save(p) } label: {
                        Label("Enregistrer", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GoldButtonStyle())
                    .tint(Theme.good)
                    .controlSize(.large)
                }
            }
            .padding()
        }
        .sheet(isPresented: $showVideo) {
            NavigationStack {
                ScrollView {
                    SlowMoCaptureView(labels: ["Premier mouvement", "Buste à 5 m", "Buste à 10 m", "Buste à 20 m", "Buste à 30 m"],
                                      instructions: "iPhone fixe sur le côté, assez loin pour voir tous les plots.") { m in
                        if m.count >= 5 {
                            for i in 0..<4 { times[i] = m[i + 1] - m[0] }
                        }
                        showVideo = false
                    }
                    .padding()
                }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showVideo = false } } }
            }
        }
    }

    private func save(_ p: Biomech.SprintProfile) {
        var v: [String: Double] = ["t30": p.t30, "t10": p.t10, "vmax": p.vmax, "tau": p.tau,
                                   "F0": p.F0, "V0": p.V0, "Pmax": p.Pmax, "Sfv": p.Sfv]
        if let t = times[3] { v["t30"] = t }
        if let t = times[1] { v["t10"] = t }
        let series = zip(distances, times).compactMap { d, t in t.map { [d, $0] } }
        tests.add(TestResult(kind: .sprint, date: Date(), method: method.rawValue, values: v, series: series))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

// MARK: - Ruffier (guided, automatic with the belt)

struct RuffierRunView: View {
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore
    @Environment(\.dismiss) private var dismiss

    enum Phase { case ready, rest, squats, recovery, done }

    @State private var phase: Phase = .ready
    @State private var phaseStart = Date()
    @State private var now = Date()
    @State private var restHR: [Double] = []
    @State private var p1HR: [Double] = []
    @State private var p2HR: [Double] = []
    @State private var squatCount = 0
    private let timer = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    private var elapsed: Double { now.timeIntervalSince(phaseStart) }
    private func mean(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }

    private var result: (ruffier: Double, dickson: Double, p0: Double, p1: Double, p2: Double)? {
        guard let p0 = mean(restHR), let p1 = mean(p1HR), let p2 = mean(p2HR) else { return nil }
        let r = Biomech.ruffier(p0: p0, p1: p1, p2: p2)
        return (r.ruffier, r.dickson, p0, p1, p2)
    }

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                BeatingHeart(bpm: polar.currentHR)
                Text(polar.currentHR.map { "\($0) bpm" } ?? "Ceinture non connectée")
                    .font(.title3.weight(.medium)).contentTransition(.numericText())
            }

            Spacer()
            switch phase {
            case .ready:
                Text("Assieds-toi ou allonge-toi, au calme.").font(.title3).multilineTextAlignment(.center)
                Button { start(.rest) } label: { Label("Commencer", systemImage: "play.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(GoldButtonStyle()).controlSize(.large)
                    .disabled(polar.currentHR == nil)
            case .rest:
                countdown(total: 60, title: "Repos", subtitle: "Ne bouge pas")
            case .squats:
                countdown(total: 45, title: "Squats : \(squatCount)/30", subtitle: "Un squat à chaque vibration")
            case .recovery:
                countdown(total: 75, title: "Allonge-toi", subtitle: elapsed < 15 ? "Mesure juste après l'effort…" : (elapsed < 60 ? "Récupère…" : "Mesure à 1 minute…"))
            case .done:
                if let r = result {
                    VStack(spacing: 10) {
                        Text(String(format: "%.1f", r.ruffier))
                            .font(.system(size: 72, weight: .light, design: .default))
                            .foregroundStyle(Theme.heart)
                        Text("Indice de Ruffier · \(Biomech.ruffierLabel(r.ruffier))").font(.system(size: 16, weight: .regular))
                        Text(String(format: "P0 %.0f · P1 %.0f · P2 %.0f bpm · Dickson %.1f", r.p0, r.p1, r.p2, r.dickson))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Button { save() } label: { Label("Enregistrer", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(GoldButtonStyle()).tint(Theme.good).controlSize(.large)
                } else {
                    Text("Pas assez de mesures de FC : vérifie la ceinture et recommence.").multilineTextAlignment(.center)
                    Button("Recommencer") { reset() }.buttonStyle(ChromeButtonStyle())
                }
            }
            Spacer()
        }
        .padding()
        .onReceive(timer) { t in tick(t) }
    }

    private func countdown(total: Double, title: String, subtitle: String) -> some View {
        VStack(spacing: 16) {
            ZStack {
                Circle().stroke(Theme.heart.opacity(0.2), lineWidth: 14)
                Circle().trim(from: 0, to: min(1, elapsed / total))
                    .stroke(Theme.heart, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(max(0, Int(ceil(total - elapsed))))")
                    .font(.system(size: 64, weight: .light, design: .default))
                    .contentTransition(.numericText())
            }
            .frame(width: 220, height: 220)
            Text(title).font(.system(size: 22, weight: .light))
            Text(subtitle).foregroundStyle(.secondary)
        }
    }

    private func start(_ p: Phase) {
        phase = p
        phaseStart = Date()
        now = phaseStart
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    private func reset() {
        restHR = []; p1HR = []; p2HR = []; squatCount = 0
        phase = .ready
    }

    private func tick(_ t: Date) {
        let prev = elapsed
        now = t
        let e = elapsed
        let crossedSecond = Int(e) != Int(prev)
        let hr = polar.currentHR.map { Double($0) }
        switch phase {
        case .rest:
            if e >= 45, crossedSecond, let h = hr { restHR.append(h) }
            if e >= 60 { start(.squats) }
        case .squats:
            let n = Int(e / 1.5)
            if n > squatCount && n <= 30 {
                squatCount = n
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            }
            if e >= 45 { start(.recovery) }
        case .recovery:
            if e < 15, crossedSecond, let h = hr { p1HR.append(h) }
            if e >= 60 && e < 75, crossedSecond, let h = hr { p2HR.append(h) }
            if e >= 75 {
                phase = .done
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        default:
            break
        }
    }

    private func save() {
        guard let r = result else { return }
        tests.add(TestResult(kind: .ruffier, date: Date(), method: "Ceinture",
                             values: ["ruffier": r.ruffier, "dickson": r.dickson, "p0": r.p0, "p1": r.p1, "p2": r.p2]))
        dismiss()
    }
}

// MARK: - Cooper 12 minutes

struct CooperRunView: View {
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore
    @Environment(\.dismiss) private var dismiss

    @State private var started: Date?
    @State private var finished = false
    @State private var now = Date()
    @State private var hrs: [Double] = []
    @State private var distance: Double?
    @State private var useAsHRMax = true
    @AppStorage("hrMaxManualOn") private var hrMaxManualOn = false
    @AppStorage("hrMaxManual") private var hrMaxManual = 190
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var remaining: Double { max(0, 720 - (started.map { now.timeIntervalSince($0) } ?? 0)) }
    private var maxHR: Double? { hrs.max() }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if !finished {
                    Text(String(format: "%02d:%02d", Int(remaining) / 60, Int(remaining) % 60))
                        .font(.system(size: 80, weight: .light, design: .default))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    HStack {
                        BeatingHeart(bpm: polar.currentHR)
                        Text(polar.currentHR.map { "\($0) bpm" } ?? "--")
                        if let m = maxHR { Text("· max \(Int(m))").foregroundStyle(.secondary) }
                    }
                    if started == nil {
                        Button { started = Date(); UINotificationFeedbackGenerator().notificationOccurred(.warning) } label: {
                            Label("Départ", systemImage: "play.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GoldButtonStyle()).controlSize(.large)
                    } else {
                        Button("Terminer maintenant") { finished = true }.buttonStyle(ChromeButtonStyle())
                    }
                    Text("L'iPhone vibre à la fin. Laisse l'app ouverte pendant la course.").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Distance parcourue").font(.system(size: 16, weight: .regular))
                    HStack {
                        TextField("mètres", value: $distance, format: .number)
                            .keyboardType(.numberPad).font(.title).multilineTextAlignment(.center)
                        Text("m")
                    }
                    if let d = distance, d > 600 {
                        Text(String(format: "%.1f", Biomech.cooperVO2(distance: d)))
                            .font(.system(size: 64, weight: .light, design: .default)).foregroundStyle(Theme.heart)
                        Text("VO2max (ml/kg/min)").foregroundStyle(.secondary)
                    }
                    if let m = maxHR, m > Prefs.hrMax {
                        Toggle("Utiliser \(Int(m)) bpm comme FC max", isOn: $useAsHRMax)
                    }
                    Button { save() } label: { Label("Enregistrer", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(GoldButtonStyle()).tint(Theme.good).controlSize(.large)
                        .disabled((distance ?? 0) <= 600)
                }
            }
            .padding()
        }
        .onReceive(timer) { t in
            now = t
            guard started != nil, !finished else { return }
            if let h = polar.currentHR { hrs.append(Double(h)) }
            if remaining <= 0 {
                finished = true
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }
    }

    private func save() {
        guard let d = distance else { return }
        var v: [String: Double] = ["dist": d, "vo2": Biomech.cooperVO2(distance: d)]
        if let m = maxHR { v["hrMax"] = m }
        if !hrs.isEmpty { v["hrAvg"] = hrs.reduce(0, +) / Double(hrs.count) }
        if useAsHRMax, let m = maxHR, m > Prefs.hrMax {
            hrMaxManualOn = true
            hrMaxManual = Int(m)
        }
        tests.add(TestResult(kind: .cooper, date: Date(), method: "Ceinture + distance", values: v))
        dismiss()
    }
}

// MARK: - Braking / deceleration

struct BrakingRunView: View {
    @EnvironmentObject var tests: TestStore
    @Environment(\.dismiss) private var dismiss

    @State private var method: MeasureMethod = .video
    @State private var gap: Double = 3
    @State private var speed: Double?
    @State private var stopTime: Double?
    @State private var stopDist: Double?
    @State private var showVideo = false

    private var decel: Double? {
        if let v = speed, let t = stopTime, t > 0 { return v / t }
        if let v = speed, let d = stopDist, d > 0 { return Biomech.deceleration(speed: v, distance: d) }
        return nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Méthode", selection: $method) {
                    Text("Vidéo ralentie").tag(MeasureMethod.video)
                    Text("Manuel").tag(MeasureMethod.manual)
                }
                .pickerStyle(.segmented)

                if method == .video {
                    Stepper(String(format: "Écart A–B : %.1f m", gap), value: $gap, in: 1...10, step: 0.5)
                    Button { showVideo = true } label: {
                        Label("Filmer le freinage", systemImage: "video.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GoldButtonStyle()).controlSize(.large)
                }

                VStack(spacing: 10) {
                    HStack {
                        Text("Vitesse d'entrée (m/s)")
                        TextField("ex. 6.5", value: $speed, format: .number.precision(.fractionLength(2)))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Temps d'arrêt (s)")
                        TextField("vidéo", value: $stopTime, format: .number.precision(.fractionLength(2)))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Distance d'arrêt (m, facultatif)")
                        TextField("mètre ruban", value: $stopDist, format: .number.precision(.fractionLength(2)))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                }
                .tintCard(Theme.decel)

                if let a = decel {
                    VStack(spacing: 6) {
                        Text(String(format: "%.1f m/s²", a))
                            .font(.system(size: 56, weight: .light, design: .default)).foregroundStyle(Theme.decel)
                        Text(String(format: "soit %.2f g de freinage moyen", a / Biomech.g)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)

                    Button { save(a) } label: { Label("Enregistrer", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(GoldButtonStyle()).tint(Theme.good).controlSize(.large)
                }
            }
            .padding()
        }
        .sheet(isPresented: $showVideo) {
            NavigationStack {
                ScrollView {
                    SlowMoCaptureView(labels: ["Buste au repère A", "Buste au repère B (freinage)", "Arrêt complet"],
                                      instructions: "Filme de profil, assez loin pour voir A, B et la zone d'arrêt.") { m in
                        if m.count >= 3, m[1] > m[0] {
                            speed = gap / (m[1] - m[0])
                            stopTime = m[2] - m[1]
                        }
                        showVideo = false
                    }
                    .padding()
                }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showVideo = false } } }
            }
        }
    }

    private func save(_ a: Double) {
        var v: [String: Double] = ["decel": a, "g": a / Biomech.g]
        if let s = speed { v["v"] = s }
        if let t = stopTime { v["stopTime"] = t }
        if let d = stopDist { v["stopDist"] = d }
        tests.add(TestResult(kind: .braking, date: Date(), method: method.rawValue, values: v))
        dismiss()
    }
}
