import SwiftUI
import AudioToolbox

// MARK: - Atelier: customizable tool collection

enum AtelierTool: String, CaseIterable, Identifiable {
    case zones, flight, oneRM, pace, converter, cooper, water, stopwatch, metronome
    var id: String { rawValue }
    var title: String {
        switch self {
        case .zones: return "Zones cardio"
        case .flight: return "Temps de vol ↔ hauteur"
        case .oneRM: return "Charge maximale (1RM)"
        case .pace: return "Allure ↔ vitesse"
        case .converter: return "Convertisseur"
        case .cooper: return "VO2max (Cooper)"
        case .water: return "Besoin en eau"
        case .stopwatch: return "Chronomètre"
        case .metronome: return "Métronome de cadence"
        }
    }
    var subtitle: String {
        switch self {
        case .zones: return "Tes 5 zones selon ta FC de repos"
        case .flight: return "Hauteur et vitesse de décollage"
        case .oneRM: return "Estimation et pourcentages"
        case .pace: return "min/km, km/h, temps au 30 m"
        case .converter: return "kg, cm, km, allure"
        case .cooper: return "Distance en 12 minutes"
        case .water: return "Selon ton poids et l'entraînement"
        case .stopwatch: return "Au centième, avec tours"
        case .metronome: return "Pas, pliométrie, respiration"
        }
    }
    var icon: String {
        switch self {
        case .zones: return "heart.circle"
        case .flight: return "arrow.up.to.line"
        case .oneRM: return "scalemass"
        case .pace: return "speedometer"
        case .converter: return "arrow.left.arrow.right"
        case .cooper: return "lungs"
        case .water: return "drop"
        case .stopwatch: return "stopwatch"
        case .metronome: return "metronome"
        }
    }
}

struct AtelierView: View {
    @AppStorage("atelierOrder") private var orderRaw = AtelierTool.allCases.map(\.rawValue).joined(separator: ",")
    @AppStorage("atelierHidden") private var hiddenRaw = ""
    @State private var editing = false

    private var order: [AtelierTool] {
        var list = orderRaw.split(separator: ",").compactMap { AtelierTool(rawValue: String($0)) }
        for t in AtelierTool.allCases where !list.contains(t) { list.append(t) }
        return list
    }
    private var hidden: Set<String> { Set(hiddenRaw.split(separator: ",").map(String.init)) }

    var body: some View {
        NavigationStack {
            Group {
                if editing {
                    List {
                        ForEach(order) { t in
                            HStack {
                                Image(systemName: t.icon).foregroundStyle(Theme.gold).frame(width: 28)
                                Text(t.title)
                                Spacer()
                                Button {
                                    var h = hidden
                                    if h.contains(t.rawValue) { h.remove(t.rawValue) } else { h.insert(t.rawValue) }
                                    hiddenRaw = h.joined(separator: ",")
                                } label: {
                                    Image(systemName: hidden.contains(t.rawValue) ? "eye.slash" : "eye")
                                        .foregroundStyle(hidden.contains(t.rawValue) ? Color.secondary : Theme.goldLight)
                                }
                                .buttonStyle(.plain)
                            }
                            .listRowBackground(Color.white.opacity(0.04))
                        }
                        .onMove { from, to in
                            var l = order
                            l.move(fromOffsets: from, toOffset: to)
                            orderRaw = l.map(\.rawValue).joined(separator: ",")
                        }
                    }
                    .environment(\.editMode, .constant(.active))
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Des instruments de précision pour calculer, convertir et chronométrer.")
                                .font(.subheadline).foregroundStyle(.secondary)
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                                ForEach(order.filter { !hidden.contains($0.rawValue) }) { t in
                                    NavigationLink { toolView(t) } label: { toolTile(t) }
                                        .buttonStyle(PressableStyle())
                                }
                            }
                        }
                        .padding()
                    }
                }
            }
            .luxScreen()
            .navigationTitle("Atelier")
            .toolbar {
                Button(editing ? "OK" : "Modifier") { withAnimation(.spring) { editing.toggle() } }
                    .foregroundStyle(Theme.gold)
            }
        }
    }

    private func toolTile(_ t: AtelierTool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                Circle().fill(Theme.chromeGradient).frame(width: 42, height: 42)
                    .shadow(color: .black.opacity(0.5), radius: 4, y: 3)
                Image(systemName: t.icon).foregroundStyle(Color.black.opacity(0.75))
            }
            Text(t.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white).multilineTextAlignment(.leading)
                .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            Text(t.subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
        }
        .frame(minHeight: 130, alignment: .topLeading)
        .tintCard(Theme.gold)
    }

    @ViewBuilder private func toolView(_ t: AtelierTool) -> some View {
        Group {
            switch t {
            case .zones: ZonesTool()
            case .flight: FlightTool()
            case .oneRM: OneRMTool()
            case .pace: PaceTool()
            case .converter: ConverterTool()
            case .cooper: CooperTool()
            case .water: WaterTool()
            case .stopwatch: StopwatchTool()
            case .metronome: MetronomeTool()
            }
        }
        .luxScreen()
        .navigationTitle(t.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Engraved result line
struct ResultRow: View {
    let label: String
    let value: String
    var color: Color = Theme.goldLight
    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.system(.body, design: .default).weight(.light)).monospacedDigit().foregroundStyle(color)
                .contentTransition(.numericText())
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Tools

struct ZonesTool: View {
    @State private var age = Double(Prefs.age)
    @State private var rhr = Prefs.lastRHR
    var body: some View {
        let hrMax = 208 - 0.7 * age
        let r = hrMax - rhr
        ScrollView {
            VStack(spacing: 20) {
                HStack {
                    RotaryKnob(value: $age, range: 12...90, step: 1, label: "Âge", unit: "ans", size: 100)
                    RotaryKnob(value: $rhr, range: 35...100, step: 1, label: "FC repos", unit: "bpm", size: 100)
                }
                VStack(spacing: 6) {
                    ResultRow(label: "FC max estimée", value: "\(Int(hrMax)) bpm")
                    Rectangle().fill(Theme.hairline).frame(height: 0.6)
                    ForEach(0..<5, id: \.self) { z in
                        let lo = rhr + (0.5 + 0.1 * Double(z)) * r
                        let hi = rhr + (0.6 + 0.1 * Double(z)) * r
                        ResultRow(label: ["Z1 Récupération", "Z2 Endurance", "Z3 Tempo", "Z4 Seuil", "Z5 Maximum"][z],
                                  value: "\(Int(lo))–\(Int(hi)) bpm",
                                  color: [Theme.chrome, Theme.recovery, Theme.jump, Theme.activity, Theme.heart][z])
                    }
                }
                .tintCard(.gray)
                Text("Méthode de Karvonen (réserve cardiaque), FC max selon Tanaka. Ta FC max réelle peut différer de ±10 bpm.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
    }
}

struct FlightTool: View {
    @State private var flight = 550.0      // ms
    var body: some View {
        let t = flight / 1000
        let h = Biomech.heightFromFlight(t)
        let v = Biomech.takeoffVelocity(h)
        let mass = Prefs.massKg
        ScrollView {
            VStack(spacing: 20) {
                RotaryKnob(value: $flight, range: 200...1000, step: 5, label: "Temps de vol", unit: "ms", size: 160, degreesPerStep: 6)
                DialGauge(value: h * 100, range: 0...120, label: "hauteur", unit: "cm", size: 180)
                VStack(spacing: 6) {
                    ResultRow(label: "Hauteur", value: String(format: "%.1f cm", h * 100))
                    ResultRow(label: "Vitesse de décollage", value: String(format: "%.2f m/s", v))
                    ResultRow(label: "Énergie au décollage", value: String(format: "%.0f J", 0.5 * mass * v * v))
                    ResultRow(label: "+5 cm demanderait", value: String(format: "%.0f ms de vol", (8 * (h + 0.05) / Biomech.g).squareRoot() * 1000))
                }
                .tintCard(Theme.jump)
                Text("h = g·t²/8 : la hauteur dépend du carré du temps de vol. Atterris jambes tendues comme au décollage, sinon le temps de vol surestime le saut.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
    }
}

struct OneRMTool: View {
    @State private var load = 80.0
    @State private var reps = 5.0
    var body: some View {
        let oneRM = reps <= 1 ? load : load * (1 + reps / 30)
        ScrollView {
            VStack(spacing: 20) {
                HStack {
                    RotaryKnob(value: $load, range: 5...300, step: 2.5, label: "Charge", unit: "kg", digits: 1, size: 100)
                    RotaryKnob(value: $reps, range: 1...15, step: 1, label: "Répétitions", size: 100)
                }
                Text(String(format: "%.1f kg", oneRM))
                    .font(.system(size: 52, weight: .ultraLight, design: .default)).monospacedDigit()
                    .foregroundStyle(Theme.goldGradient)
                    .contentTransition(.numericText())
                Text("1RM estimé").luxLabel()
                VStack(spacing: 4) {
                    ForEach([95, 90, 85, 80, 75, 70, 60, 50], id: \.self) { p in
                        ResultRow(label: "\(p) %  ·  \(repsFor(p)) reps", value: String(format: "%.1f kg", oneRM * Double(p) / 100))
                    }
                }
                .tintCard(.gray)
                Text("Formule d'Epley, fiable jusqu'à environ 10 répétitions. Pour la détente, la puissance se travaille surtout entre 30 et 60 % du 1RM, à vitesse maximale.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
    }
    private func repsFor(_ p: Int) -> Int { max(1, Int(((100.0 / Double(p)) - 1) * 30)) }
}

struct PaceTool: View {
    @State private var kmh = 12.0
    var body: some View {
        let pace = 3600 / max(kmh, 0.1)
        let ms = kmh / 3.6
        ScrollView {
            VStack(spacing: 20) {
                RotaryKnob(value: $kmh, range: 3...40, step: 0.1, label: "Vitesse", unit: "km/h", digits: 1, size: 160, degreesPerStep: 4)
                VStack(spacing: 6) {
                    ResultRow(label: "Allure", value: String(format: "%d:%02d /km", Int(pace) / 60, Int(pace) % 60))
                    ResultRow(label: "Vitesse", value: String(format: "%.2f m/s", ms))
                    ResultRow(label: "30 m lancé", value: String(format: "%.2f s", 30 / ms))
                    ResultRow(label: "100 m", value: String(format: "%.1f s", 100 / ms))
                    ResultRow(label: "5 km", value: Fmt.clock(5000 / ms))
                    ResultRow(label: "10 km", value: Fmt.clock(10000 / ms))
                    ResultRow(label: "Semi-marathon", value: Fmt.clock(21097.5 / ms))
                }
                .tintCard(Theme.speed)
            }
            .padding()
        }
    }
}

struct ConverterTool: View {
    enum Kind: String, CaseIterable, Identifiable {
        case mass = "Masse", length = "Taille", distance = "Distance", temp = "Température"
        var id: String { rawValue }
    }
    @State private var kind: Kind = .mass
    @State private var value = 75.0
    @State private var reversed = false

    var body: some View {
        let c = config
        let out = reversed ? c.back(value) : c.forward(value)
        ScrollView {
            VStack(spacing: 20) {
                Picker("Type", selection: $kind) {
                    ForEach(Kind.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: kind) { _, _ in value = config.start }
                LuxSlider(value: $value, range: c.range, step: c.step, label: reversed ? c.unitB : c.unitA,
                          unit: reversed ? c.unitB : c.unitA, digits: c.digits)
                    .tintCard(.gray)
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                        value = min(c.range.upperBound, max(c.range.lowerBound, (out / c.step).rounded() * c.step))
                        reversed.toggle()
                    }
                } label: { Image(systemName: "arrow.up.arrow.down").font(.title3) }
                    .buttonStyle(ChromeButtonStyle())
                Text(String(format: "%.\(c.digits + 1)f %@", out, reversed ? c.unitA : c.unitB))
                    .font(.system(size: 44, weight: .ultraLight, design: .default)).monospacedDigit()
                    .foregroundStyle(Theme.goldGradient)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: out)
            }
            .padding()
        }
    }

    private struct Config {
        let unitA: String, unitB: String
        let range: ClosedRange<Double>, step: Double, digits: Int, start: Double
        let forward: (Double) -> Double, back: (Double) -> Double
    }
    private var config: Config {
        switch kind {
        case .mass: return Config(unitA: "kg", unitB: "lb", range: 0...300, step: 0.5, digits: 1, start: 75,
                                  forward: { $0 * 2.20462 }, back: { $0 / 2.20462 })
        case .length: return Config(unitA: "cm", unitB: "in", range: 0...250, step: 0.5, digits: 1, start: 180,
                                    forward: { $0 / 2.54 }, back: { $0 * 2.54 })
        case .distance: return Config(unitA: "km", unitB: "mi", range: 0...100, step: 0.1, digits: 1, start: 5,
                                      forward: { $0 / 1.60934 }, back: { $0 * 1.60934 })
        case .temp: return Config(unitA: "°C", unitB: "°F", range: -20...50, step: 0.5, digits: 1, start: 20,
                                  forward: { $0 * 9 / 5 + 32 }, back: { ($0 - 32) * 5 / 9 })
        }
    }
}

struct CooperTool: View {
    @State private var distance = 2600.0
    var body: some View {
        let vo2 = (distance - 504.9) / 44.73
        ScrollView {
            VStack(spacing: 20) {
                LuxSlider(value: $distance, range: 1000...4500, step: 25, label: "Distance en 12 min", unit: "m")
                    .tintCard(.gray)
                DialGauge(value: max(vo2, 0), range: 20...80, label: "VO2max", unit: "ml/kg/min", digits: 1, size: 200,
                          zones: [(35, Theme.heart), (42, Theme.activity), (50, Theme.jump), (58, Theme.recovery), (80, Theme.speed)])
                Text(level(vo2)).font(.system(size: 16, weight: .regular)).foregroundStyle(Theme.goldLight)
                Text("Formule de Cooper. Pour un vrai test, utilise l'onglet Tests : ta FC est enregistrée pendant la course.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
    }
    private func level(_ v: Double) -> String {
        switch v {
        case ..<35: return "À développer"
        case ..<42: return "Moyen"
        case ..<50: return "Bon"
        case ..<58: return "Très bon"
        default: return "Excellent"
        }
    }
}

struct WaterTool: View {
    @State private var mass = Prefs.massKg
    @State private var minutes = 60.0
    @State private var hot = false
    var body: some View {
        let base = mass * 33
        let sport = minutes / 60 * (hot ? 900 : 600)
        ScrollView {
            VStack(spacing: 20) {
                LuxSlider(value: $mass, range: 35...150, step: 0.5, label: "Poids", unit: "kg", digits: 1)
                LuxSlider(value: $minutes, range: 0...240, step: 5, label: "Entraînement", unit: "min")
                Toggle("Il fait chaud (> 27 °C)", isOn: $hot)
                Text(String(format: "%.1f L", (base + sport) / 1000))
                    .font(.system(size: 56, weight: .ultraLight, design: .default)).monospacedDigit()
                    .foregroundStyle(Theme.goldGradient)
                    .contentTransition(.numericText())
                VStack(spacing: 4) {
                    ResultRow(label: "Base (33 ml/kg)", value: "\(Int(base)) ml")
                    ResultRow(label: "Pertes à l'effort", value: "\(Int(sport)) ml")
                    ResultRow(label: "Pendant la séance", value: "\(Int(sport / max(minutes / 15, 1))) ml / 15 min")
                }
                .tintCard(Theme.speed)
                Text("Ordre de grandeur : la sueur varie beaucoup d'une personne à l'autre. Une urine claire est un bon repère.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
    }
}

struct StopwatchTool: View {
    @State private var start: Date?
    @State private var accumulated: Double = 0
    @State private var laps: [Double] = []

    private func current(_ now: Date) -> Double { accumulated + (start.map { now.timeIntervalSince($0) } ?? 0) }

    var body: some View {
        VStack(spacing: 24) {
            TimelineView(.animation(minimumInterval: 1 / 120, paused: start == nil)) { ctx in
                let t = current(ctx.date)
                ZStack {
                    Circle().fill(RadialGradient(colors: [Color(white: 0.12), Color(white: 0.03)], center: .center, startRadius: 4, endRadius: 140))
                    Circle().stroke(Theme.chromeGradient, lineWidth: 4)
                    ForEach(0..<60, id: \.self) { i in
                        Capsule().fill(i % 5 == 0 ? Theme.gold : Color.white.opacity(0.3))
                            .frame(width: i % 5 == 0 ? 2 : 1, height: i % 5 == 0 ? 12 : 6)
                            .offset(y: -118)
                            .rotationEffect(.degrees(Double(i) * 6))
                    }
                    Capsule().fill(Theme.goldGradient).frame(width: 2.5, height: 110).offset(y: -55)
                        .rotationEffect(.degrees(t.truncatingRemainder(dividingBy: 60) * 6))
                        .shadow(color: Theme.gold.opacity(0.5), radius: 3)
                    Circle().fill(Theme.chromeGradient).frame(width: 12, height: 12)
                    VStack {
                        Spacer()
                        Text(format(t)).font(.system(size: 34, weight: .ultraLight, design: .default)).monospacedDigit()
                            .foregroundStyle(Theme.goldLight)
                            .padding(.bottom, 50)
                    }
                }
                .frame(width: 260, height: 260)
            }
            HStack(spacing: 14) {
                Button(start == nil ? (accumulated == 0 ? "Réinitialiser" : "Réinitialiser") : "Tour") {
                    if start != nil { laps.insert(current(Date()), at: 0) } else { accumulated = 0; laps = [] }
                }
                .buttonStyle(ChromeButtonStyle())
                Button(start == nil ? "Démarrer" : "Arrêter") {
                    if let s = start { accumulated += Date().timeIntervalSince(s); start = nil } else { start = Date() }
                }
                .buttonStyle(GoldButtonStyle())
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: start)
            List {
                ForEach(Array(laps.enumerated()), id: \.offset) { i, l in
                    let prev = i + 1 < laps.count ? laps[i + 1] : 0
                    HStack {
                        Text("Tour \(laps.count - i)").foregroundStyle(.secondary)
                        Spacer()
                        Text(format(l - prev)).monospacedDigit().foregroundStyle(Theme.goldLight)
                        Text(format(l)).monospacedDigit().foregroundStyle(.secondary).frame(width: 100, alignment: .trailing)
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
        }
        .padding()
    }

    private func format(_ t: Double) -> String {
        String(format: "%02d:%02d.%02d", Int(t) / 60, Int(t) % 60, Int((t * 100).truncatingRemainder(dividingBy: 100)))
    }
}

struct MetronomeTool: View {
    @State private var bpm = 170.0
    @State private var running = false
    @State private var beat = 0
    @State private var task: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                RotaryKnob(value: $bpm, range: 20...240, step: 1, label: "Battements par minute", unit: "bpm", size: 170, degreesPerStep: 5)
                Circle()
                    .fill(Theme.goldGradient)
                    .frame(width: 26, height: 26)
                    .scaleEffect(running && beat % 2 == 0 ? 1.25 : 0.85)
                    .opacity(running ? 1 : 0.3)
                    .animation(.spring(response: 0.12, dampingFraction: 0.5), value: beat)
                HStack {
                    ForEach([(60.0, "Respiration"), (120.0, "Pliométrie"), (170.0, "Course"), (180.0, "Sprint")], id: \.0) { p in
                        Button(p.1) { bpm = p.0 }.buttonStyle(ChromeButtonStyle()).font(.caption)
                    }
                }
                Button(running ? "Arrêter" : "Démarrer") { running ? stop() : start() }
                    .buttonStyle(GoldButtonStyle())
                Text("Une vibration et un clic à chaque battement. Autour de 170–180 pas/min en course, la foulée est plus économique et réactive.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
        .onDisappear { stop() }
    }

    private func start() {
        running = true
        task = Task { @MainActor in
            let gen = UIImpactFeedbackGenerator(style: .rigid)
            gen.prepare()
            var next = Date()
            while !Task.isCancelled {
                gen.impactOccurred()
                AudioServicesPlaySystemSound(1104)
                beat += 1
                next = next.addingTimeInterval(60 / bpm)
                let wait = max(0.01, next.timeIntervalSinceNow)
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            }
        }
    }

    private func stop() {
        task?.cancel()
        task = nil
        running = false
    }
}
