import SwiftUI
import AudioToolbox

// MARK: - Orthostatic test

/// Card on the Heart page: last result and entry to the test
struct OrthostaticCard: View {
    @ObservedObject private var store = OrthoStore.shared
    @Environment(\.luxMetal) private var metal

    var body: some View {
        NavigationLink { OrthostaticTestView().themed(.heart) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Test orthostatique").luxLabel()
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(Theme.chrome.opacity(0.6))
                }
                if let last = store.results.last {
                    let v = store.verdict(for: last)
                    Text(v.title).font(.system(size: 18, weight: .light)).foregroundStyle(color(v.level))
                    Text(last.date.formatted(.dateTime.weekday(.wide).day().month().hour().minute()))
                        .font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.8))
                } else {
                    Text("4 minutes au réveil : allongé puis debout").font(.system(size: 16, weight: .light)).foregroundStyle(Theme.platinum)
                    Text("Révèle la fatigue nerveuse mieux que la nuit seule").font(.system(size: 12, weight: .light))
                        .foregroundStyle(Theme.chrome.opacity(0.8))
                }
            }
            .tintCard()
        }
        .buttonStyle(PressableStyle())
    }

    private func color(_ level: Int) -> Color {
        level == 0 ? metal.glowLight : (level == 1 ? Theme.caution : Theme.alert)
    }
}

struct OrthostaticTestView: View {
    @EnvironmentObject var polar: PolarService
    @ObservedObject private var store = OrthoStore.shared

    enum Phase { case ready, lying, standing, done }
    @State private var phase: Phase = .ready
    @State private var left = 0
    @State private var hrLying: [Double] = []
    @State private var rmLying: [Double] = []
    @State private var hrStanding: [Double] = []
    @State private var rmStanding: [Double] = []
    @State private var hrFirst30: [Double] = []
    @State private var task: Task<Void, Never>?
    @State private var result: OrthoResult?

    private let lyingSec = 120
    private let standingSec = 120

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                switch phase {
                case .ready: ready
                case .lying, .standing: running
                case .done: done
                }
                if store.results.count >= 2 { history }
            }
            .padding()
        }
        .navigationTitle("Test orthostatique")
        .onDisappear { task?.cancel() }
    }

    private var ready: some View {
        VStack(spacing: 16) {
            Image(systemName: "bed.double").font(.system(size: 44, weight: .ultraLight)).foregroundStyle(ThemeKind.heart.metal.glowLight)
            Text("Le matin au réveil, avant le café et avant de bouger.").font(.system(size: 16, weight: .light))
                .foregroundStyle(Theme.platinum).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 8) {
                Label("Allonge-toi sur le dos, ceinture portée, téléphone posé à côté.", systemImage: "1.circle")
                Label("2 minutes allongé, sans bouger, respiration calme.", systemImage: "2.circle")
                Label("Au signal (vibration et son), lève-toi d'un coup et reste debout immobile 2 minutes.", systemImage: "3.circle")
            }
            .font(.system(size: 14, weight: .light)).foregroundStyle(Theme.chrome)
            .tintCard()
            HoldToConfirm(label: "Maintenir pour commencer", icon: "play.fill") { start() }
                .disabled(polar.currentHR == nil)
            if polar.currentHR == nil {
                Text("Connecte la ceinture d'abord").font(.system(size: 12, weight: .light)).foregroundStyle(Theme.caution)
            }
        }
    }

    private var running: some View {
        let total = phase == .lying ? lyingSec : standingSec
        return VStack(spacing: 16) {
            Text(phase == .lying ? "Reste allongé" : "Reste debout, immobile").font(.system(size: 22, weight: .light))
                .foregroundStyle(Theme.platinum)
            ZStack {
                DialGauge(value: Double(total - left), range: 0...Double(total), label: "", unit: "secondes", size: 220)
                VStack {
                    Spacer()
                    Text(polar.currentHR.map { "\($0) bpm" } ?? "—").font(Theme.numerals(20, .light))
                        .foregroundStyle(ThemeKind.heart.metal.glowLight)
                        .padding(.bottom, 8)
                }
                .frame(height: 260)
            }
            Text("\(left) s").font(Theme.numerals(40)).foregroundStyle(Theme.platinum).contentTransition(.numericText())
            Button("Annuler") { task?.cancel(); phase = .ready }.buttonStyle(ChromeButtonStyle())
        }
    }

    @ViewBuilder private var done: some View {
        if let r = result {
            let v = store.verdict(for: r)
            VStack(spacing: 14) {
                Text(v.title).font(.system(size: 24, weight: .light)).foregroundStyle(Theme.platinum).multilineTextAlignment(.center)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    StatPlate(title: "FC allongé", value: "\(Int(r.hrRest.rounded())) bpm")
                    StatPlate(title: "FC debout", value: "\(Int(r.hrStand.rounded())) bpm")
                    StatPlate(title: "Pic au lever", value: "\(Int(r.hrPeak.rounded())) bpm")
                    StatPlate(title: "VFC allongé", value: r.rmssdRest.map { "\(Int($0.rounded())) ms" } ?? "—")
                }
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(v.lines, id: \.self) { l in
                        Text("· " + l).font(.system(size: 13, weight: .light)).foregroundStyle(Theme.chrome)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .tintCard()
                Button("Refaire plus tard") { phase = .ready }.buttonStyle(ChromeButtonStyle())
            }
        } else {
            Text("Pas assez de battements valides : resserre la ceinture et recommence.")
                .font(.system(size: 15, weight: .light)).foregroundStyle(Theme.caution).multilineTextAlignment(.center)
            Button("Recommencer") { phase = .ready }.buttonStyle(ChromeButtonStyle())
        }
    }

    private var history: some View {
        let last = Array(store.results.suffix(14))
        return VStack(alignment: .leading, spacing: 8) {
            Text("Tes derniers tests").luxLabel()
            ForEach(last.reversed()) { r in
                HStack {
                    Text(r.date.formatted(.dateTime.day().month())).font(.system(size: 13, weight: .light)).foregroundStyle(Theme.chrome)
                    Spacer()
                    Text("\(Int(r.hrRest.rounded())) → \(Int(r.hrStand.rounded())) bpm").font(.system(size: 13, weight: .light).monospacedDigit())
                        .foregroundStyle(Theme.platinum)
                    Text(r.rmssdRest.map { "\(Int($0.rounded())) ms" } ?? "—").font(.system(size: 13, weight: .light).monospacedDigit())
                        .foregroundStyle(ThemeKind.heart.metal.glowLight).frame(width: 60, alignment: .trailing)
                }
            }
        }
        .tintCard()
    }

    private func start() {
        hrLying = []; rmLying = []; hrStanding = []; rmStanding = []; hrFirst30 = []
        result = nil
        phase = .lying
        left = lyingSec
        UIApplication.shared.isIdleTimerDisabled = true
        task = Task { @MainActor in
            while left > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                left -= 1
                if left < 60 {
                    if let hr = polar.currentHR { hrLying.append(Double(hr)) }
                    if let rm = polar.liveRMSSD { rmLying.append(rm) }
                }
            }
            guard !Task.isCancelled else { UIApplication.shared.isIdleTimerDisabled = false; return }
            // stand up now
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            AudioServicesPlaySystemSound(1005)
            phase = .standing
            left = standingSec
            while left > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                left -= 1
                let elapsed = standingSec - left
                if let hr = polar.currentHR {
                    if elapsed <= 30 { hrFirst30.append(Double(hr)) }
                    if left < 60 { hrStanding.append(Double(hr)) }
                }
                if left < 60, let rm = polar.liveRMSSD { rmStanding.append(rm) }
            }
            UIApplication.shared.isIdleTimerDisabled = false
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    private func finish() {
        func mean(_ a: [Double]) -> Double? { a.isEmpty ? nil : a.reduce(0, +) / Double(a.count) }
        if let rest = mean(hrLying), let stand = mean(hrStanding), let peak = hrFirst30.max(), hrLying.count >= 30, hrStanding.count >= 30 {
            let r = OrthoResult(date: Date(), hrRest: rest, rmssdRest: mean(rmLying), hrPeak: peak, hrStand: stand, rmssdStand: mean(rmStanding))
            store.add(r)
            result = r
        } else {
            result = nil
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        phase = .done
    }
}

// MARK: - Jump forecast

struct JumpForecastCard: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore
    let verify: () -> Void
    @Environment(\.luxMetal) private var metal

    var body: some View {
        let f = JumpForecast.compute(results: tests.results, charges: engine.chargeMap, lastNight: engine.lastNight)
        VStack(alignment: .leading, spacing: 10) {
            Text("Prévision de saut du jour").luxLabel()
            if let f = f {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(String(format: "%.1f", f.value)).font(Theme.numerals(48)).foregroundStyle(Theme.platinum)
                    Text(String(format: "± %.1f cm", f.band)).font(.system(size: 14, weight: .light)).foregroundStyle(metal.glowLight)
                }
                if let actual = f.todayActual {
                    let diff = actual - f.value
                    Text(String(format: "Mesuré aujourd'hui : %.1f cm (%+.1f par rapport à la prévision)", actual, diff))
                        .font(.system(size: 13, weight: .regular)).foregroundStyle(abs(diff) <= f.band ? metal.glowLight : Theme.caution)
                }
                ForEach(f.lines, id: \.self) { l in
                    Text("· " + l).font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome)
                }
                Button { verify() } label: { Text("Vérifier avec un saut").frame(maxWidth: .infinity) }
                    .buttonStyle(GoldButtonStyle())
                    .padding(.top, 4)
            } else {
                Text("Fais un premier test CMJ pour que l'app puisse prévoir ton saut chaque jour.")
                    .font(.system(size: 14, weight: .light)).foregroundStyle(Theme.platinum)
                Button { verify() } label: { Text("Faire un test CMJ").frame(maxWidth: .infinity) }
                    .buttonStyle(GoldButtonStyle())
            }
        }
        .tintCard()
    }
}
