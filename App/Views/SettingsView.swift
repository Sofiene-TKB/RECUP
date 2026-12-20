import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var engine: AnalysisEngine

    @AppStorage("accEnabled") private var accEnabled = true
    @AppStorage("monitoring") private var monitoring = true
    @AppStorage("lostDelay") private var lostDelay: Double = 60
    @AppStorage("stressAlerts") private var stressAlerts = true
    @AppStorage("age") private var age = 25
    @AppStorage("sex") private var sex = "m"
    @AppStorage("hrMaxManualOn") private var hrMaxManualOn = false
    @AppStorage("hrMaxManual") private var hrMaxManual = 190
    @AppStorage("sleepTarget") private var sleepTarget: Double = 8
    @AppStorage("lastBackup") private var lastBackup: Double = 0
    @AppStorage("massKg") private var massKg: Double = 70
    @AppStorage("heightCm") private var heightCm: Double = 178
    @AppStorage("legCm") private var legCm: Double = 100
    @AppStorage("squatCm") private var squatCm: Double = 58

    @State private var pickFolder = false
    @State private var backupMessage: String?
    @State private var showKey = false
    @Environment(\.dismiss) private var dismiss
    @AppStorage("stepGoal") private var stepGoal = 10000
    @AppStorage("azmGoal") private var azmGoal = 150
    @AppStorage("exerciseDaysGoal") private var exerciseDaysGoal = 5
    @AppStorage("waterGoal") private var waterGoal: Double = 2000
    @AppStorage("bedtime") private var bedtime: Double = 22 * 60 + 30
    @AppStorage("wakeTime") private var wakeTime: Double = 7 * 60

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    StatRow(label: "Ceinture", value: polar.deviceName.isEmpty ? "Aucune" : polar.deviceName)
                    StatRow(label: "État", value: polar.state.text)
                    if polar.accActive { StatRow(label: "Accéléromètre", value: "Actif") }
                    Button(polar.searching ? "Recherche en cours…" : "Rechercher une ceinture") {
                        polar.startSearch()
                    }
                    .disabled(polar.searching)
                    ForEach(polar.found) { d in
                        Button {
                            polar.choose(d)
                        } label: {
                            HStack {
                                Text(d.name)
                                Spacer()
                                Text("\(d.rssi) dBm").font(.caption).foregroundColor(.secondary)
                            }
                        }
                    }
                    Toggle("Accéléromètre (sommeil, posture, activité)", isOn: $accEnabled)
                        .onChange(of: accEnabled) { _, on in polar.setAcc(on) }
                    if !polar.deviceName.isEmpty {
                        Button("Oublier cette ceinture", role: .destructive) { polar.forget() }
                    }
                    if let e = polar.lastError {
                        Text(e).font(.caption).foregroundColor(Theme.alert)
                    }
                } header: {
                    Text("Polar H10")
                } footer: {
                    Text("Mouille les électrodes de la sangle, mets-la, puis lance la recherche. La ceinture se reconnecte ensuite toute seule.")
                }

                Section {
                    Toggle("Alertes de coupure de signal", isOn: $monitoring)
                        .onChange(of: monitoring) { _, on in if !on { SignalGuard.shared.stopAll() } }
                    Stepper("Alerte après \(Int(lostDelay)) s sans signal", value: $lostDelay, in: 30...300, step: 30)
                    Toggle("Alertes « réponse du corps »", isOn: $stressAlerts)
                    Button("Tester une notification") { SignalGuard.shared.test() }
                } header: {
                    Text("Surveillance")
                } footer: {
                    Text("Pour être réveillé la nuit : Réglages iPhone › Concentration › Sommeil › Apps autorisées › ajoute Récup. Si l'app est fermée ou la ceinture déconnectée, une alerte arrive après 5 minutes.")
                }

                Section {
                    RotaryKnob(value: $age.asDouble, range: 12...90, step: 1, label: "Âge", unit: "ans", size: 96)
                        .frame(maxWidth: .infinity)
                    Picker("Sexe", selection: $sex) {
                        Text("Homme").tag("m")
                        Text("Femme").tag("f")
                    }
                    Toggle("FC max mesurée", isOn: $hrMaxManualOn)
                    if hrMaxManualOn {
                        Stepper("FC max : \(hrMaxManual) bpm", value: $hrMaxManual, in: 150...230)
                    } else {
                        StatRow(label: "FC max estimée", value: "\(Int(Prefs.hrMax)) bpm")
                    }
                    LuxSlider(value: $sleepTarget, range: 6...10, step: 0.25, label: "Objectif de sommeil", unit: "h", digits: 2)
                } header: {
                    Text("Profil")
                } footer: {
                    Text("Sert au calcul de la charge d'entraînement et du score de sommeil.")
                }

                Section {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 18) {
                        RotaryKnob(value: $massKg, range: 35...150, step: 0.5, label: "Poids", unit: "kg", digits: 1, size: 88)
                        RotaryKnob(value: $heightCm, range: 130...220, step: 1, label: "Taille", unit: "cm", size: 88)
                        RotaryKnob(value: $legCm, range: 60...140, step: 1, label: "Jambe", unit: "cm", size: 88)
                        RotaryKnob(value: $squatCm, range: 30...100, step: 1, label: "Accroupi 90°", unit: "cm", size: 88)
                    }
                    .padding(.vertical, 8)
                    StatRow(label: "Distance de poussée", value: "\(Int(legCm - squatCm)) cm")
                } header: {
                    Text("Corps")
                } footer: {
                    Text("Longueur de jambe : du haut de l'os de la hanche (grand trochanter) au bout des orteils, allongé pied tendu. Hauteur accroupi : même point de la hanche jusqu'au sol, en position de squat à 90°. Indispensable pour le profil force-vitesse.")
                }

                Section {
                    Button {
                        showKey = true
                    } label: {
                        HStack {
                            Label("Clé Gemini", systemImage: "key.fill")
                            Spacer()
                            Text(GeminiClient.shared.anyKey ? "Connectée" : "À ajouter")
                                .foregroundStyle(GeminiClient.shared.anyKey ? Theme.recovery : Theme.caution)
                        }
                    }
                } header: {
                    Text("Coach IA")
                } footer: {
                    Text("Le coach (discussion et récaps) utilise Gemini avec ta clé gratuite. Sans clé, les récaps restent en mode simple.")
                }

                Section {
                    LuxSlider(value: $stepGoal.asDouble, range: 2000...30000, step: 500, label: "Pas par jour", unit: "pas")
                    LuxSlider(value: $azmGoal.asDouble, range: 30...600, step: 10, label: "Zone active / semaine", unit: "min")
                    Stepper("Jours d'exercice : \(exerciseDaysGoal) / semaine", value: $exerciseDaysGoal, in: 1...7)
                    LuxSlider(value: $waterGoal, range: 500...5000, step: 250, label: "Eau par jour", unit: "ml")
                    DatePicker("Heure du coucher", selection: minutesBinding($bedtime), displayedComponents: .hourAndMinute)
                    DatePicker("Heure du réveil", selection: minutesBinding($wakeTime), displayedComponents: .hourAndMinute)
                } header: {
                    Text("Objectifs")
                } footer: {
                    Text("Ton objectif de durée de sommeil se règle dans Profil.")
                }

                Section {
                    StatRow(label: "Dossier", value: Backup.folderName ?? "Aucun")
                    if lastBackup > 0 {
                        StatRow(label: "Dernière sauvegarde",
                                value: Date(timeIntervalSince1970: lastBackup).formatted(date: .abbreviated, time: .shortened))
                    }
                    Button("Choisir le dossier (ex. iCloud Drive)") { pickFolder = true }
                    Button("Sauvegarder maintenant") {
                        backupMessage = "Sauvegarde en cours…"
                        Backup.runNow { ok in backupMessage = ok ? "Sauvegarde terminée." : "Échec : choisis à nouveau le dossier." }
                    }
                    .disabled(Prefs.backupBookmark == nil)
                    if let m = backupMessage { Text(m).font(.caption) }
                } header: {
                    Text("Sauvegarde automatique")
                } footer: {
                    Text("Copie tes données chaque jour dans ce dossier. Elles restent aussi visibles dans l'app Fichiers › Sur mon iPhone › Récup.")
                }

                Section {
                    if let exp = Provisioning.expiration {
                        StatRow(label: "Signature valable jusqu'au",
                                value: exp.formatted(date: .abbreviated, time: .shortened))
                    }
                    StatRow(label: "Nuits analysées", value: "\(engine.nights.count)")
                    Text(RecapEngine.shared.aiStatus).font(.caption).foregroundStyle(.secondary)
                    StatRow(label: "Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")
                } header: {
                    Text("App")
                }
            }
            .luxScreen()
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() }.bold() } }
            .sheet(isPresented: $showKey) { GeminiKeyView() }
            .fileImporter(isPresented: $pickFolder, allowedContentTypes: [.folder]) { result in
                if case .success(let url) = result {
                    if Backup.setFolder(url) {
                        backupMessage = "Dossier enregistré."
                        Backup.runNow { ok in backupMessage = ok ? "Sauvegarde terminée." : "Échec de la sauvegarde." }
                    } else {
                        backupMessage = "Impossible d'utiliser ce dossier."
                    }
                }
            }
        }
    }

    private func minutesBinding(_ b: Binding<Double>) -> Binding<Date> {
        Binding(get: {
            Calendar.current.startOfDay(for: Date()).addingTimeInterval(b.wrappedValue * 60)
        }, set: { d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            b.wrappedValue = Double((c.hour ?? 0) * 60 + (c.minute ?? 0))
        })
    }
}
