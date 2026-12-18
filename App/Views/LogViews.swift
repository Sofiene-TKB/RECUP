import SwiftUI
import Combine

/// "Saisir" sheet: choose what to log
struct LogPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: LogType?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(LogType.allCases) { t in
                        Button { chosen = t } label: {
                            VStack(spacing: 8) {
                                Image(systemName: t.icon).font(.title2).foregroundStyle(Theme.speed)
                                Text(t.title).font(.caption.weight(.medium)).foregroundStyle(.primary).multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity, minHeight: 86)
                            .background(SmokedGlass(radius: 18))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding()
            }
            .luxScreen()
            .navigationTitle("Saisir")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
            .sheet(item: $chosen) { t in LogFormView(type: t) { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Form for one entry type
struct LogFormView: View {
    let type: LogType
    var onSaved: (() -> Void)? = nil
    @EnvironmentObject var logs: LogStore
    @Environment(\.dismiss) private var dismiss
    @State private var values: [String: Double] = [:]
    @State private var date = Date()
    @State private var note = ""

    private var canSave: Bool { type.fields.filter { $0.required }.allSatisfy { (values[$0.key] ?? 0) > 0 } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(type.fields, id: \.key) { f in
                        HStack {
                            Text(f.label)
                            Spacer()
                            TextField("0", value: Binding(get: { values[f.key] }, set: { values[f.key] = $0 }), format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 100)
                            Text(f.unit).foregroundStyle(.secondary)
                        }
                    }
                    if type == .water {
                        HStack {
                            ForEach([250.0, 330, 500], id: \.self) { ml in
                                Button("+\(Int(ml)) ml") { values["ml"] = (values["ml"] ?? 0) + ml }
                                    .buttonStyle(ChromeButtonStyle())
                            }
                        }
                    }
                    DatePicker("Date", selection: $date)
                    if type == .food || type == .activity {
                        TextField(type == .food ? "Quoi ? (facultatif)" : "Activité (facultatif)", text: $note)
                    }
                }
                if let last = logs.latest(type) {
                    Section("Dernière saisie") {
                        Text(type.fields.compactMap { f in last.values[f.key].map { "\(f.label) : \(Fmt.num($0)) \(f.unit)" } }.joined(separator: " · "))
                            .font(.subheadline)
                        Text(last.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .luxScreen()
            .navigationTitle(type.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        logs.add(LogEntry(type: type, date: date, values: values.filter { $0.value > 0 }, note: note))
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                        onSaved?()
                    }
                    .bold()
                    .disabled(!canSave)
                }
            }
            .onAppear {
                if type == .weight, values["kg"] == nil { values["kg"] = Prefs.massKg }
            }
        }
    }
}

/// "Démarrer" sheet
struct StartSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                NavigationLink { SportPickerView() } label: {
                    Label("Séance sport (basket, course, foot…)", systemImage: "figure.basketball")
                }
                NavigationLink { LiveWorkoutView() } label: {
                    Label("Séance cardio simple", systemImage: "figure.run")
                }
                NavigationLink { BreathingSessionView() } label: {
                    Label("Respiration guidée", systemImage: "lungs.fill")
                }
                NavigationLink { IntervalsView() } label: {
                    Label("Minuteur d'intervalles", systemImage: "timer")
                }
                NavigationLink { JournalView() } label: {
                    Label("Journal du jour", systemImage: "book.fill")
                }
                Section("Tests physiques") {
                    ForEach(TestKind.allCases) { k in
                        NavigationLink { TestDetailView(kind: k) } label: { Label(k.title, systemImage: k.icon) }
                    }
                }
            }
            .luxScreen()
            .navigationTitle("Démarrer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
    }
}

/// Live session: timer, heart rate, zone, calories, zone minutes
struct LiveWorkoutView: View {
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var logs: LogStore
    @Environment(\.dismiss) private var dismiss

    @State private var start: Date?
    @State private var now = Date()
    @State private var kcal = 0.0
    @State private var azm = 0.0
    @State private var hrs: [Double] = []
    @State private var saved = false
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var elapsed: Double { start.map { now.timeIntervalSince($0) } ?? 0 }
    private var reserveRatio: Double? {
        guard let hr = polar.currentHR else { return nil }
        return (Double(hr) - Prefs.lastRHR) / max(Prefs.hrMax - Prefs.lastRHR, 40)
    }
    private var zone: (name: String, color: Color) {
        guard let r = reserveRatio else { return ("—", .gray) }
        if r >= 0.85 { return ("Pic", Theme.alert) }
        if r >= 0.6 { return ("Cardio", Theme.caution) }
        if r >= 0.4 { return ("Brûle-graisses", Theme.goldLight) }
        return ("Repos / échauffement", Theme.recovery)
    }

    var body: some View {
        VStack(spacing: 22) {
            Text(String(format: "%02d:%02d:%02d", Int(elapsed) / 3600, Int(elapsed) % 3600 / 60, Int(elapsed) % 60))
                .font(.system(size: 54, weight: .light, design: .default))
                .monospacedDigit()
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                BeatingHeart(bpm: polar.currentHR).font(.title)
                Text(polar.currentHR.map { "\($0)" } ?? "--")
                    .font(.system(size: 80, weight: .light, design: .default))
                    .foregroundStyle(zone.color)
                    .contentTransition(.numericText())
                Text("bpm").foregroundStyle(.secondary)
            }
            Text(zone.name).font(.title3.weight(.medium)).foregroundStyle(zone.color)
            ZoneBar(ratio: reserveRatio)
            HStack(spacing: 30) {
                stat("kcal", "\(Int(kcal))")
                stat("min en zone", "\(Int(azm))")
                stat("FC moy.", hrs.isEmpty ? "--" : "\(Int(hrs.reduce(0, +) / Double(hrs.count)))")
            }
            Spacer()
            if start == nil {
                Button { start = Date(); UINotificationFeedbackGenerator().notificationOccurred(.success) } label: {
                    Label("Démarrer", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(GoldButtonStyle()).controlSize(.large)
                .disabled(polar.currentHR == nil)
                if polar.currentHR == nil { Text("Mets la ceinture pour commencer.").font(.caption).foregroundStyle(.secondary) }
            } else if !saved {
                Button { finish() } label: {
                    Label("Terminer et enregistrer", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(GoldButtonStyle()).tint(Theme.alert).controlSize(.large)
            } else {
                Label("Séance enregistrée", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.good)
            }
        }
        .padding()
        .luxScreen()
        .navigationTitle("Séance")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(timer) { t in
            now = t
            guard start != nil, !saved, let hr = polar.currentHR else { return }
            let h = Double(hr)
            hrs.append(h)
            let r = reserveRatio ?? 0
            kcal += max(Analysis.keytel(hr: h, mass: Prefs.massKg, age: Double(Prefs.age), female: Prefs.female), Prefs.bmr / 1440) / 60
            azm += (r >= 0.6 ? 2 : (r >= 0.4 ? 1 : 0)) / 60
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 22, weight: .light)).contentTransition(.numericText())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func finish() {
        saved = true
        let minutes = (elapsed / 60).rounded()
        if minutes >= 1 {
            logs.add(LogEntry(type: .activity, date: start ?? Date(), values: ["min": minutes, "kcal": kcal.rounded()], note: "Séance en direct"))
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

struct ZoneBar: View {
    let ratio: Double?
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                HStack(spacing: 2) {
                    Rectangle().fill(Theme.recovery.opacity(0.6)).frame(width: w * 0.4)
                    Rectangle().fill(Theme.goldLight.opacity(0.7)).frame(width: w * 0.2)
                    Rectangle().fill(Theme.caution.opacity(0.8)).frame(width: w * 0.25)
                    Rectangle().fill(Theme.alert.opacity(0.8))
                }
                .clipShape(Capsule())
                if let r = ratio {
                    Circle().fill(.white).frame(width: 22, height: 22).shadow(radius: 3)
                        .offset(x: max(0, min(w - 22, w * CGFloat(min(max(r, 0), 1)) - 11)))
                        .animation(.spring, value: r)
                }
            }
        }
        .frame(height: 22)
    }
}
