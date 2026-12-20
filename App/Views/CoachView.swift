import SwiftUI

struct CoachView: View {
    @State private var mode = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $mode) {
                Text("Discussion").tag(0)
                Text("Récaps").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.bottom, 8)
            if mode == 0 { ChatView() } else { RecapsView() }
        }
        .luxScreen()
        .navigationTitle("Coach")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Chat with the AI coach, which knows your whole history
struct ChatView: View {
    @EnvironmentObject var chat: ChatEngine
    @State private var input = ""
    @State private var showKey = false
    @FocusState private var focused: Bool

    private let suggestions = [
        "Comment était ma nuit ?",
        "Suis-je en forme pour une séance de détente aujourd'hui ?",
        "Que dois-je travailler en priorité pour sauter plus haut ?",
        "Résume mon mois en 5 points.",
        "Ma respiration et ma VFC évoluent comment ?",
    ]

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if !GeminiClient.shared.anyKey {
                            keyCard
                        }
                        if chat.messages.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Label("Pose-moi n'importe quelle question sur tes données", systemImage: "sparkles")
                                    .font(.system(size: 16, weight: .regular))
                                Text("Je connais tout ton historique : nuits, VFC, FC au repos, respiration, charge, pas, calories, tests de détente, profil force-vitesse, saisies…")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            .tintCard(Theme.speed)
                        }
                        ForEach(chat.messages) { m in
                            Bubble(message: m).id(m.id)
                        }
                        if chat.thinking {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text(chat.status.isEmpty ? "Réflexion…" : chat.status).font(.subheadline).foregroundStyle(.secondary)
                            }
                            .padding(12)
                            .background(SmokedGlass(radius: 18))
                            .id("thinking")
                        }
                    }
                    .padding()
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: chat.messages.count) { _, _ in
                    if let id = chat.messages.last?.id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } }
                }
                .onChange(of: chat.thinking) { _, t in
                    if t { withAnimation { proxy.scrollTo("thinking", anchor: .bottom) } }
                }
                .onAppear { if let id = chat.messages.last?.id { proxy.scrollTo(id, anchor: .bottom) } }
            }

            if chat.messages.isEmpty || !focused {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(suggestions, id: \.self) { s in
                            Button { chat.send(s) } label: {
                                Text(s).font(.footnote)
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                                    .background(RecessedWell(shape: Capsule()))
                            }
                            .buttonStyle(PressableStyle())
                            .disabled(chat.thinking || !GeminiClient.shared.anyKey)
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.bottom, 6)
            }

            HStack(alignment: .bottom, spacing: 8) {
                TextField("Écris au coach…", text: $input, axis: .vertical)
                    .lineLimit(1...5)
                    .focused($focused)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(SmokedGlass(radius: 22))
                Button {
                    let t = input
                    input = ""
                    chat.send(t)
                } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 36))
                        .foregroundStyle(input.trimmingCharacters(in: .whitespaces).isEmpty ? Color.secondary : Theme.speed)
                }
                .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || chat.thinking)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Clé Gemini", systemImage: "key.fill") { showKey = true }
                    Button("Effacer la discussion", systemImage: "trash", role: .destructive) { chat.clear() }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .sheet(isPresented: $showKey) { GeminiKeyView() }
    }

    private var keyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Connecte l'IA (gratuit)", systemImage: "key.fill").font(.system(size: 16, weight: .regular))
            Text("Le coach utilise Gemini de Google. Il faut une clé gratuite à créer en 1 minute.")
                .font(.subheadline).foregroundStyle(.secondary)
            Button("Ajouter ma clé") { showKey = true }.buttonStyle(GoldButtonStyle())
        }
        .tintCard(Theme.caution)
    }
}

struct Bubble: View {
    let message: ChatMessage

    var body: some View {
        HStack {
            if message.fromUser { Spacer(minLength: 40) }
            VStack(alignment: message.fromUser ? .trailing : .leading, spacing: 4) {
                Text(LocalizedStringKey(message.text))
                    .font(.body)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(message.fromUser ? Theme.speed.opacity(0.85) : (message.isError ? Theme.caution.opacity(0.2) : Theme.card))
                    )
                    .foregroundStyle(message.fromUser ? Color.white : Color.primary)
                Text(message.date.formatted(date: .omitted, time: .shortened)).font(.caption2).foregroundStyle(.secondary)
            }
            if !message.fromUser { Spacer(minLength: 40) }
        }
    }
}

/// Enter the Gemini API key (stored in the keychain)
struct GeminiKeyView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var status = ""
    @State private var testing = false
    @State private var groqKey = ""
    @State private var groqStatus = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("1. Ouvre **aistudio.google.com** dans Safari et connecte-toi avec un compte Google.\n2. Touche **Get API key** puis **Create API key**.\n3. Copie la clé et colle-la ci-dessous.")
                        .font(.subheadline)
                    Link("Ouvrir Google AI Studio", destination: URL(string: "https://aistudio.google.com/apikey")!)
                } header: { Text("Obtenir une clé gratuite") }

                Section {
                    SecureField("Colle ta clé ici", text: $key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(testing ? "Vérification…" : "Enregistrer et tester") { save() }
                        .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty || testing)
                    if !status.isEmpty { Text(status).font(.footnote) }
                    if GeminiClient.shared.hasKey {
                        Button("Supprimer la clé", role: .destructive) {
                            Keychain.set(nil, for: "gemini")
                            GeminiClient.shared.model = ""
                            status = "Clé supprimée."
                        }
                    }
                } header: { Text("Ta clé") } footer: {
                    Text("La clé reste dans le trousseau sécurisé de ton iPhone. Tes questions et un résumé de tes données sont envoyés à Google pour générer les réponses. En Europe, Google applique à l'offre gratuite les règles de l'offre payante : ces données ne servent pas à améliorer ses produits. Les conditions de Google demandent d'avoir 18 ans ou plus.")
                }
                Section {
                    Text("Groq fait tourner l'IA sur des puces spéciales : les réponses arrivent en une à deux secondes. Gratuit, sans carte bancaire.\n1. Ouvre **console.groq.com** et crée un compte.\n2. Va dans **API Keys** puis **Create API Key**.\n3. Colle la clé ci-dessous. Elle devient prioritaire ; Gemini reste en secours.")
                        .font(.subheadline)
                    Link("Ouvrir la console Groq", destination: URL(string: "https://console.groq.com/keys")!)
                    SecureField("Colle ta clé Groq ici", text: $groqKey)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button(testing ? "Vérification…" : "Enregistrer et tester Groq") { saveGroq() }
                        .disabled(groqKey.trimmingCharacters(in: .whitespaces).isEmpty || testing)
                    if !groqStatus.isEmpty { Text(groqStatus).font(.footnote) }
                    if GroqClient.shared.hasKey {
                        Text("Modèles : " + GroqClient.shared.modelsText).font(.footnote.monospaced())
                        Button("Supprimer la clé Groq", role: .destructive) { Keychain.set(nil, for: "groq"); groqStatus = "Clé Groq supprimée." }
                    }
                } header: { Text("IA ultra-rapide (recommandé)") }
                if !GeminiClient.shared.model.isEmpty {
                    Section("Modèle utilisé") {
                        Text(GeminiClient.shared.model.replacingOccurrences(of: "models/", with: "")).font(.footnote.monospaced())
                    }
                }
            }
            .luxScreen()
            .navigationTitle("Coach IA")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() }.bold() } }
        }
    }

    private func saveGroq() {
        Keychain.set(groqKey.trimmingCharacters(in: .whitespacesAndNewlines), for: "groq")
        testing = true
        groqStatus = ""
        Task { @MainActor in
            do {
                let m = try await GroqClient.shared.pickModels()
                groqStatus = "✅ Connecté (\(m))."
                groqKey = ""
            } catch {
                groqStatus = "❌ " + error.localizedDescription
                Keychain.set(nil, for: "groq")
            }
            testing = false
        }
    }

    private func save() {
        Keychain.set(key.trimmingCharacters(in: .whitespacesAndNewlines), for: "gemini")
        GeminiClient.shared.model = ""
        testing = true
        status = ""
        Task { @MainActor in
            do {
                let m = try await GeminiClient.shared.pickModel()
                status = "✅ Connecté (\(m.replacingOccurrences(of: "models/", with: "")))."
                key = ""
            } catch {
                status = "❌ " + error.localizedDescription
            }
            testing = false
        }
    }
}

/// Daily → yearly recaps
struct RecapsView: View {
    @EnvironmentObject var recaps: RecapEngine
    @State private var period: RecapPeriod = .day

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(RecapPeriod.allCases) { p in
                            Button {
                                withAnimation(.snappy) { period = p }
                            } label: {
                                Text(p.rawValue)
                                    .font(.subheadline.weight(.medium))
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(Capsule().fill(period == p ? Theme.speed : Theme.card))
                                    .foregroundStyle(period == p ? Color.white : Color.primary)
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                }
                .sensoryFeedback(.selection, trigger: period)

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Récap \(period.label)").font(.title3.weight(.medium))
                        Spacer()
                        if recaps.generating.contains(period) {
                            ProgressView()
                        } else {
                            Button { recaps.generate(period, force: true) } label: { Image(systemName: "arrow.clockwise") }
                        }
                    }
                    if let r = recaps.latest(period) {
                        Text(LocalizedStringKey(r.text)).font(.body).textSelection(.enabled)
                        Text("Généré le \(r.created.formatted(date: .abbreviated, time: .shortened))\(r.byAI ? " par l'IA" : "")")
                            .font(.caption2).foregroundStyle(.secondary)
                        DisclosureGroup("Données utilisées") {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(r.facts, id: \.self) { f in
                                    Text("• " + f).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .font(.footnote)
                    } else if !recaps.generating.contains(period) {
                        Button { recaps.generate(period) } label: {
                            Label("Générer le récap", systemImage: "sparkles").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GoldButtonStyle()).controlSize(.large)
                    }
                }
                .tintCard(Theme.speed)

                Text(GeminiClient.shared.anyKey ? "Récaps rédigés par Gemini." : recaps.aiStatus)
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
        .onAppear { recaps.generate(period) }
        .onChange(of: period) { _, p in recaps.generate(p) }
    }
}
