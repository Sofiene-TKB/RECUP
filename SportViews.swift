import SwiftUI
import MapKit
import Charts

// MARK: - Sport picker

struct SportPickerView: View {
    @EnvironmentObject var sessions: SessionStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                LuxHeader(title: "Choisis ton sport")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(Sport.allCases) { sp in
                        NavigationLink { SportLiveView(sport: sp) } label: { SportTile(sport: sp) }
                            .buttonStyle(PressableStyle())
                    }
                }
                if !sessions.sessions.isEmpty {
                    LuxHeader(title: "Dernières séances")
                    ForEach(sessions.sessions.prefix(8)) { s in
                        NavigationLink { SportSummaryView(session: s) } label: { SessionRow(session: s) }
                            .buttonStyle(PressableStyle())
                    }
                    NavigationLink { SportHistoryView() } label: {
                        Text("Tout l'historique").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(ChromeButtonStyle())
                }
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle("Sports")
    }
}

struct SportTile: View {
    let sport: Sport
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ZStack {
                Circle().fill(Theme.chromeGradient).frame(width: 46, height: 46)
                    .shadow(color: .black.opacity(0.5), radius: 4, y: 3)
                Image(systemName: sport.icon).font(.title3).foregroundStyle(Color.black.opacity(0.75))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(sport.title).font(.system(size: 16, weight: .regular)).foregroundStyle(.white)
                Text(sport.usesGPS ? (sport.hasCourt ? "GPS · terrain · sauts" : "GPS · tracé") : (sport.countsJumps ? "Sauts · cardio" : "Cardio"))
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .tintCard(Theme.gold)
    }
}

struct SessionRow: View {
    let session: SportSession
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: session.sport.icon).font(.title3).foregroundStyle(Theme.goldGradient).frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.sport.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                Text(session.start.formatted(.dateTime.weekday(.wide).day().month().hour().minute()))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(Int(session.duration / 60)) min").font(.subheadline.monospacedDigit()).foregroundStyle(Theme.goldLight)
                if let b = session.bestJump {
                    Text("\(session.jumps.count) sauts · \(Int(b * 100)) cm").font(.caption2).foregroundStyle(.secondary)
                } else if session.distance > 50 {
                    Text(String(format: "%.2f km", session.distance / 1000)).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .tintCard(Theme.gold)
    }
}

struct SportHistoryView: View {
    @EnvironmentObject var sessions: SessionStore
    var body: some View {
        List {
            ForEach(sessions.sessions) { s in
                NavigationLink { SportSummaryView(session: s) } label: {
                    HStack {
                        Image(systemName: s.sport.icon).foregroundStyle(Theme.gold)
                        VStack(alignment: .leading) {
                            Text(s.sport.title)
                            Text(s.start.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(Int(s.duration / 60)) min").monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                .listRowBackground(Color.white.opacity(0.04))
            }
            .onDelete { idx in idx.map { sessions.sessions[$0] }.forEach(sessions.delete) }
        }
        .luxScreen()
        .navigationTitle("Historique")
    }
}

// MARK: - Live session

struct SportLiveView: View {
    let sport: Sport
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var store: SessionStore
    @StateObject private var rec = SportRecorder()
    @State private var finished: SportSession?
    @State private var skipCourt = false

    private var hrMax: Double { Prefs.hrMax }
    private var rhr: Double { Prefs.lastRHR }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let f = finished {
                    if let msg = store.beltStatus, f.belt == true {
                        Label(msg, systemImage: "memorychip").font(.caption).foregroundStyle(Theme.goldLight)
                            .tintCard(Theme.gold)
                    }
                    SportSummaryContent(session: store.sessions.first { $0.id == f.id } ?? f)
                } else if !rec.running {
                    setup
                } else {
                    live
                }
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle(sport.title)
        .navigationBarBackButtonHidden(rec.running)
        .onAppear { rec.sport = sport; rec.prepare() }
        .onDisappear { if !rec.running { rec.stopWarmup() } }
    }

    // MARK: before start

    @ViewBuilder private var setup: some View {
        VStack(spacing: 16) {
            Image(systemName: sport.icon).font(.system(size: 54, weight: .light)).foregroundStyle(Theme.goldGradient)
                .padding(.top, 8)
            beltStatus
            if sport.usesGPS { gpsStatus }
            if polar.beltRecordingReady {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle(isOn: $rec.useBelt) {
                        Label("Enregistrer aussi dans la ceinture", systemImage: "memorychip")
                    }
                    Text("La H10 garde ta fréquence cardiaque en mémoire, même loin du téléphone. À la fin, l'app récupère tout et comble les coupures. Les sauts, eux, demandent que le téléphone soit à portée.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .tintCard(Theme.gold)
            }
            if sport.hasCourt && !skipCourt { calibrationCard }
            if sport.usesGPS {
                Text("Le GPS du téléphone est précis à environ 3 à 10 m dehors, et ne marche pas en salle. Sur un terrain de 28 × 15 m, le tracé et la carte de chaleur montrent donc tes zones, pas chaque pas. En salle, les sauts, le cardio et les pas restent mesurés.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                    .tintCard(.gray)
            }
            Button { rec.start(polar: polar) } label: { Label("Démarrer la séance", systemImage: "play.fill") }
                .buttonStyle(GoldButtonStyle())
            if polar.currentHR == nil {
                Text("Sans la ceinture, seuls le GPS et les pas sont enregistrés.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var beltStatus: some View {
        HStack {
            BeatingHeart(bpm: polar.currentHR).foregroundStyle(Theme.heart)
            Text(polar.currentHR.map { "Ceinture connectée · \($0) bpm" } ?? "Ceinture non connectée")
                .font(.subheadline).foregroundStyle(.white)
            Spacer()
            if sport.countsJumps {
                Text("Sauts à 200 Hz").font(.caption2).foregroundStyle(Theme.goldLight)
            }
        }
        .tintCard(Theme.heart)
    }

    private var gpsStatus: some View {
        HStack {
            Image(systemName: "location.fill").foregroundStyle(gpsColor)
            if rec.locationDenied {
                Text("Localisation refusée : autorise-la dans Réglages > Récup.").font(.subheadline)
            } else if let a = rec.gpsAccuracy {
                Text(String(format: "GPS ± %.0f m", a)).font(.subheadline.monospacedDigit())
                Spacer()
                Text(a <= 6 ? "Excellent" : a <= 12 ? "Correct" : "Faible, attends un peu").font(.caption).foregroundStyle(gpsColor)
            } else {
                Text("Recherche du GPS…").font(.subheadline)
                Spacer()
                ProgressView()
            }
        }
        .foregroundStyle(.white)
        .tintCard(gpsColor)
    }

    private var gpsColor: Color {
        guard let a = rec.gpsAccuracy else { return .gray }
        return a <= 6 ? Theme.recovery : a <= 12 ? Theme.activity : Theme.heart
    }

    private var calibrationCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            LuxHeader(title: "Calibrer le terrain")
            Group {
                switch rec.calibStep {
                case 0: Text("1. Va dans un coin du terrain, sur la ligne de touche (le grand côté), et appuie.")
                case 1: Text("2. Longe cette ligne de touche jusqu'à l'autre coin (28 m) et appuie.")
                case 2: Text("3. Fais quelques pas vers l'intérieur du terrain et appuie : ça indique de quel côté il se trouve.")
                default: Text("Terrain calibré. Le tracé sera dessiné sur un terrain FIBA.")
                }
            }
            .font(.subheadline).foregroundStyle(.white)
            HStack {
                if rec.calibStep < 3 {
                    Button { rec.markCorner() } label: { Label("Point \(rec.calibStep + 1)", systemImage: "mappin.and.ellipse") }
                        .buttonStyle(GoldButtonStyle())
                        .disabled((rec.gpsAccuracy ?? 99) > 25)
                }
                if rec.calibStep > 0 {
                    Button("Recommencer") { rec.resetCalibration() }.buttonStyle(ChromeButtonStyle())
                }
            }
            if rec.calibStep == 0 {
                Button("Passer (pas de terrain dessiné)") { skipCourt = true }
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .tintCard(Theme.gold)
    }

    // MARK: running

    @ViewBuilder private var live: some View {
        Text(Fmt.clock(rec.elapsed))
            .font(.system(size: 58, weight: .ultraLight, design: .default))
            .monospacedDigit()
            .foregroundStyle(Theme.goldLight)
            .contentTransition(.numericText())
            .animation(.snappy, value: Int(rec.elapsed))
        DialGauge(value: Double(polar.currentHR ?? 0), range: 40...max(hrMax, 150), label: "FC", unit: "bpm", size: 210,
                  zones: zoneArcs)
        if let j = rec.lastJump {
            HStack {
                Image(systemName: "arrow.up").foregroundStyle(Theme.jump)
                Text("Dernier saut").foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(j.height * 100)) cm").font(.title2.weight(.light).monospacedDigit()).foregroundStyle(Theme.goldLight)
                    .contentTransition(.numericText())
            }
            .tintCard(Theme.jump)
            .animation(.spring, value: j.id)
        }
        let s = rec.session
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            LiveStat(title: "kcal", value: "\(Int(s?.kcal ?? 0))")
            LiveStat(title: "Zone active", value: "\(Int(s?.azm ?? 0)) min")
            LiveStat(title: "Pas", value: Fmt.thousands(s?.steps ?? 0))
            if sport.usesGPS || (s?.distance ?? 0) > 0 {
                LiveStat(title: "Distance", value: String(format: "%.2f km", (s?.distance ?? 0) / 1000))
                LiveStat(title: "Vitesse", value: String(format: "%.1f km/h", rec.speed * 3.6))
                LiveStat(title: "Sprints", value: "\(s?.sprints.count ?? 0)")
            }
            if sport.countsJumps {
                LiveStat(title: "Sauts", value: "\(s?.jumps.count ?? 0)")
                LiveStat(title: "Meilleur", value: s?.bestJump.map { "\(Int($0 * 100)) cm" } ?? "—")
                LiveStat(title: "Appuis forts", value: "\(s?.accelerations ?? 0)")
            }
        }
        HStack(spacing: 14) {
            if sport.usesGPS, let a = rec.gpsAccuracy {
                Text(String(format: "GPS ± %.0f m", a))
            }
            if rec.beltRecording {
                Label("Mémoire ceinture", systemImage: "memorychip")
            }
            if polar.state != .connected {
                Label("Ceinture hors de portée", systemImage: "antenna.radiowaves.left.and.right.slash").foregroundStyle(Theme.activity)
            }
        }
        .font(.caption2).foregroundStyle(.secondary)
        HStack(spacing: 12) {
            Button { rec.togglePause() } label: {
                Label(rec.paused ? "Reprendre" : "Pause", systemImage: rec.paused ? "play.fill" : "pause.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(ChromeButtonStyle())
            Button {
                let s = rec.stop(polar: polar)
                withAnimation(.spring) { finished = s }
            } label: { Label("Terminer", systemImage: "stop.fill") }
                .buttonStyle(GoldButtonStyle())
        }
        Text("L'écran reste allumé pendant la séance. Si tu le verrouilles, le GPS continue en arrière-plan.")
            .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
    }

    private var zoneArcs: [(Double, Color)] {
        let r = max(hrMax - rhr, 40)
        return [(rhr + 0.5 * r, Theme.chromeDark), (rhr + 0.6 * r, Theme.recovery), (rhr + 0.7 * r, Theme.jump),
                (rhr + 0.8 * r, Theme.activity), (max(hrMax, 150), Theme.heart)]
    }
}

struct LiveStat: View {
    let title: String
    let value: String
    var body: some View {
        VStack(spacing: 4) {
            Text(value).font(.system(.title3, design: .default).weight(.light)).monospacedDigit()
                .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Text(title).font(.caption2).tracking(1).textCase(.uppercase).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.05))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.hairline, lineWidth: 0.6)))
    }
}

// MARK: - Summary

struct SportSummaryView: View {
    let session: SportSession
    @EnvironmentObject var store: SessionStore
    var body: some View {
        ScrollView { SportSummaryContent(session: store.sessions.first { $0.id == session.id } ?? session).padding() }
            .luxScreen()
            .navigationTitle(session.sport.title)
    }
}

struct SportSummaryContent: View {
    let session: SportSession
    @EnvironmentObject var store: SessionStore
    @State private var showPath = true
    @State private var showHeat = true

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(session.start.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))
                    .font(.subheadline).foregroundStyle(.secondary)
                Text(Fmt.clock(session.duration))
                    .font(.system(size: 44, weight: .ultraLight, design: .default)).monospacedDigit()
                    .foregroundStyle(Theme.goldLight)
            }
            if session.beltImported == true {
                Label("Cardio complet, lu dans la mémoire de la ceinture", systemImage: "memorychip")
                    .font(.caption).foregroundStyle(Theme.goldLight)
            } else if session.belt == true {
                VStack(alignment: .leading, spacing: 8) {
                    Label("En attente de la ceinture : rapproche-la du téléphone pour compléter le cardio", systemImage: "memorychip")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Récupérer maintenant") { Task { await store.fetchPendingFromBelt() } }
                        .buttonStyle(ChromeButtonStyle())
                }
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                LiveStat(title: "kcal", value: "\(Int(session.kcal))")
                LiveStat(title: "FC moy.", value: session.avgHR.map { "\(Int($0))" } ?? "—")
                LiveStat(title: "FC max", value: session.maxHR.map { "\(Int($0))" } ?? "—")
                LiveStat(title: "Zone active", value: "\(Int(session.azm)) min")
                LiveStat(title: "Charge", value: String(format: "%.0f", session.trimp))
                LiveStat(title: "Pas", value: Fmt.thousands(session.steps))
                if session.distance > 0 {
                    LiveStat(title: "Distance", value: String(format: "%.2f km", session.distance / 1000))
                    LiveStat(title: "Vit. max", value: String(format: "%.1f km/h", session.maxSpeed * 3.6))
                    LiveStat(title: "Sprints", value: "\(session.sprints.count)")
                }
                if !session.jumps.isEmpty || session.sport.countsJumps {
                    LiveStat(title: "Sauts", value: "\(session.jumps.count)")
                    LiveStat(title: "Meilleur", value: session.bestJump.map { "\(Int($0 * 100)) cm" } ?? "—")
                    LiveStat(title: "Moyenne", value: session.avgJump.map { "\(Int($0 * 100)) cm" } ?? "—")
                }
            }

            if let court = session.court, !session.points.isEmpty {
                LuxHeader(title: "Terrain")
                CourtView(session: session, court: court, showPath: showPath, showHeat: showHeat)
                    .aspectRatio(28.0 / 15.0, contentMode: .fit)
                HStack {
                    Toggle("Tracé", isOn: $showPath)
                    Toggle("Chaleur", isOn: $showHeat).padding(.leading, 20)
                }
                .font(.subheadline)
                Text("Points dorés : tes sauts (plus gros = plus haut). Précision GPS : quelques mètres.")
                    .font(.caption2).foregroundStyle(.secondary)
            } else if session.points.count > 2 {
                LuxHeader(title: "Parcours")
                RouteMap(points: session.points)
                    .frame(height: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.hairline, lineWidth: 0.8))
                if session.sport == .course || session.sport == .marche || session.sport == .velo {
                    paceSection
                }
            }

            if session.hrSamples.contains(where: { $0 > 0 }) {
                LuxHeader(title: "Fréquence cardiaque")
                let hrLine = downsampled(session.hrSamples, to: 240)
                let step = session.duration / 60 / Double(max(hrLine.count, 1))
                Chart {
                    ForEach(Array(hrLine.enumerated()), id: \.offset) { i, v in
                        if v > 0 {
                            LineMark(x: .value("min", Double(i) * step), y: .value("bpm", v))
                                .foregroundStyle(Theme.heart)
                                .interpolationMethod(.catmullRom)
                        }
                    }
                }
                .chartXAxisLabel("minutes")
                .frame(height: 160)
                .tintCard(Theme.heart)
                LuxHeader(title: "Temps par zone")
                VStack(spacing: 8) {
                    ForEach(0..<5, id: \.self) { z in
                        let total = max(session.zoneSec.reduce(0, +), 1)
                        HStack {
                            Text(["Récup", "Échauffement", "Endurance", "Seuil", "Maximum"][z]).font(.caption).frame(width: 96, alignment: .leading)
                            GeometryReader { g in
                                Capsule().fill(zoneColor(z)).frame(width: g.size.width * session.zoneSec[z] / total)
                            }
                            .frame(height: 8)
                            Text("\(Int(session.zoneSec[z] / 60)) min").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                .frame(width: 50, alignment: .trailing)
                        }
                    }
                }
                .tintCard(.gray)
            }

            if !session.jumps.isEmpty {
                LuxHeader(title: "Sauts")
                Chart {
                    ForEach(Array(session.jumps.enumerated()), id: \.offset) { i, j in
                        BarMark(x: .value("Saut", i + 1), y: .value("cm", j.height * 100))
                            .foregroundStyle(Theme.goldGradient)
                    }
                    if let a = session.avgJump {
                        RuleMark(y: .value("Moyenne", a * 100)).foregroundStyle(Theme.chrome.opacity(0.6))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    }
                }
                .frame(height: 150)
                .tintCard(Theme.jump)
                fatigueNote
            }

            if !session.sprints.isEmpty {
                LuxHeader(title: "Sprints")
                VStack(spacing: 8) {
                    ForEach(Array(session.sprints.enumerated()), id: \.offset) { i, s in
                        HStack {
                            Text("#\(i + 1)").foregroundStyle(Theme.goldLight).frame(width: 30, alignment: .leading)
                            Text(Fmt.clock(s.t)).foregroundStyle(.secondary)
                            Spacer()
                            Text(String(format: "%.0f m · %.1f s · %.1f km/h", s.distance, s.duration, s.maxSpeed * 3.6))
                                .monospacedDigit()
                        }
                        .font(.caption)
                    }
                }
                .tintCard(Theme.speed)
            }
        }
    }

    @ViewBuilder private var fatigueNote: some View {
        if session.jumps.count >= 8 {
            let n = session.jumps.count / 3
            let first = session.jumps.prefix(n).map(\.height).reduce(0, +) / Double(n)
            let last = session.jumps.suffix(n).map(\.height).reduce(0, +) / Double(n)
            let drop = (first - last) / max(first, 0.01) * 100
            Text(drop > 8
                 ? String(format: "Tes derniers sauts sont %.0f %% plus bas que les premiers : signe de fatigue nerveuse. Pour progresser en détente, garde des séries courtes et de la récup.", drop)
                 : "Ta hauteur de saut est restée stable pendant la séance.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var paceSection: some View {
        if session.distance > 200 {
            let pace = session.duration / (session.distance / 1000)
            HStack {
                LiveStat(title: "Allure moy.", value: String(format: "%d:%02d /km", Int(pace) / 60, Int(pace) % 60))
                LiveStat(title: "Vitesse moy.", value: String(format: "%.1f km/h", session.distance / session.duration * 3.6))
            }
        }
    }

    private func zoneColor(_ z: Int) -> Color {
        [Theme.chromeDark, Theme.recovery, Theme.jump, Theme.activity, Theme.heart][z]
    }

    private func downsampled(_ v: [Double], to n: Int) -> [Double] {
        guard v.count > n else { return v }
        let k = Double(v.count) / Double(n)
        return (0..<n).map { i in
            let a = Int(Double(i) * k), b = min(v.count, Int(Double(i + 1) * k))
            let part = v[a..<max(b, a + 1)].filter { $0 > 0 }
            return part.isEmpty ? 0 : part.reduce(0, +) / Double(part.count)
        }
    }
}

// MARK: - FIBA court with heatmap, path and jumps

struct CourtView: View {
    let session: SportSession
    let court: CourtCalibration
    var showPath = true
    var showHeat = true

    var body: some View {
        Canvas { ctx, size in
            let L = 28.0, W = 15.0
            let s = min(size.width / L, size.height / W)
            func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * s, y: y * s) }
            let rect = CGRect(x: 0, y: 0, width: L * s, height: W * s)

            // wooden-black floor
            ctx.fill(Path(roundedRect: rect, cornerRadius: 6), with: .linearGradient(
                Gradient(colors: [Color(white: 0.11), Color(white: 0.06)]), startPoint: .zero, endPoint: CGPoint(x: rect.maxX, y: rect.maxY)))

            // heatmap: 1 m cells
            let projected = session.points.map { court.project(lat: $0.lat, lon: $0.lon) }
            if showHeat {
                var grid = Array(repeating: Array(repeating: 0.0, count: 15), count: 28)
                for p in projected {
                    // spread each point over neighbouring cells (GPS is not precise)
                    for dx in -1...1 { for dy in -1...1 {
                        let gx = Int(p.x) + dx, gy = Int(p.y) + dy
                        if gx >= 0, gx < 28, gy >= 0, gy < 15 { grid[gx][gy] += (dx == 0 && dy == 0) ? 1 : 0.4 }
                    } }
                }
                let mx = grid.flatMap { $0 }.max() ?? 0
                if mx > 0 {
                    for gx in 0..<28 { for gy in 0..<15 where grid[gx][gy] > 0 {
                        let a = pow(grid[gx][gy] / mx, 0.6)
                        let r = CGRect(x: Double(gx) * s, y: Double(gy) * s, width: s, height: s)
                        ctx.fill(Path(r), with: .color(Theme.gold.opacity(0.08 + 0.55 * a)))
                    } }
                }
            }

            // court lines (FIBA)
            var lines = Path()
            lines.addRect(rect)
            lines.move(to: pt(14, 0)); lines.addLine(to: pt(14, 15))
            lines.addEllipse(in: CGRect(x: (14 - 1.8) * s, y: (7.5 - 1.8) * s, width: 3.6 * s, height: 3.6 * s))
            for left in [true, false] {
                let bx = left ? 1.575 : L - 1.575
                let dir = left ? 1.0 : -1.0
                // paint
                let kx = left ? 0 : L - 5.8
                lines.addRect(CGRect(x: kx * s, y: (7.5 - 2.45) * s, width: 5.8 * s, height: 4.9 * s))
                // free-throw circle
                lines.addEllipse(in: CGRect(x: ((left ? 5.8 : L - 5.8) - 1.8) * s, y: (7.5 - 1.8) * s, width: 3.6 * s, height: 3.6 * s))
                // three-point line: straight parts 0.9 m from the side lines, then 6.75 m arc
                let yc = 7.5 - 0.9
                let xJoin = sqrt(max(0, 6.75 * 6.75 - yc * yc))
                let base = left ? 0.0 : L
                lines.move(to: pt(base, 0.9)); lines.addLine(to: pt(bx + dir * xJoin, 0.9))
                lines.move(to: pt(base, 15 - 0.9)); lines.addLine(to: pt(bx + dir * xJoin, 15 - 0.9))
                let a0 = atan2(0.9 - 7.5, dir * xJoin), a1 = atan2(15 - 0.9 - 7.5, dir * xJoin)
                lines.addArc(center: pt(bx, 7.5), radius: 6.75 * s, startAngle: .radians(a0), endAngle: .radians(a1), clockwise: !left)
                // hoop and backboard
                lines.addEllipse(in: CGRect(x: (bx - 0.225) * s, y: (7.5 - 0.225) * s, width: 0.45 * s, height: 0.45 * s))
                let bb = left ? 1.2 : L - 1.2
                lines.move(to: pt(bb, 6.6)); lines.addLine(to: pt(bb, 8.4))
            }
            ctx.stroke(lines, with: .color(Theme.chrome.opacity(0.55)), lineWidth: 1)

            // path
            if showPath, projected.count > 1 {
                var path = Path()
                path.move(to: pt(Double(projected[0].x), Double(projected[0].y)))
                for p in projected.dropFirst() { path.addLine(to: pt(Double(p.x), Double(p.y))) }
                ctx.stroke(path, with: .color(Theme.goldLight.opacity(0.55)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
            }

            // jumps
            for j in session.jumps {
                guard let la = j.lat, let lo = j.lon else { continue }
                let p = court.project(lat: la, lon: lo)
                guard p.x > -2, p.x < 30, p.y > -2, p.y < 17 else { continue }
                let r = 3 + j.height * 14
                let c = pt(Double(p.x), Double(p.y))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(Theme.gold.opacity(0.9)))
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(0.8)), lineWidth: 0.6)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.hairline, lineWidth: 1))
        .shadow(color: .black.opacity(0.6), radius: 14, y: 8)
    }
}

// MARK: - Outdoor route

struct RouteMap: View {
    let points: [GeoPoint]
    var body: some View {
        let coords = points.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
        Map(initialPosition: .automatic, interactionModes: [.pan, .zoom]) {
            MapPolyline(coordinates: coords)
                .stroke(Theme.gold, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            if let f = coords.first { Annotation("Départ", coordinate: f) { Circle().fill(Theme.recovery).frame(width: 10, height: 10) } }
            if let l = coords.last { Annotation("Arrivée", coordinate: l) { Circle().fill(Theme.heart).frame(width: 10, height: 10) } }
        }
        .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
        .environment(\.colorScheme, .dark)
    }
}
