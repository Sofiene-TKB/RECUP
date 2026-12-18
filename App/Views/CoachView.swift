import SwiftUI

struct CoachView: View {
    @EnvironmentObject var recaps: RecapEngine
    @State private var period: RecapPeriod = .day

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    Image(systemName: recaps.aiAvailable ? "sparkles" : "exclamationmark.triangle")
                        .foregroundStyle(recaps.aiAvailable ? Theme.speed : .orange)
                    Text(recaps.aiStatus).font(.footnote).foregroundStyle(.secondary)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(RecapPeriod.allCases) { p in
                            Button {
                                withAnimation(.snappy) { period = p }
                            } label: {
                                Text(p.rawValue)
                                    .font(.subheadline.bold())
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
                        Text("Récap \(period.label)").font(.title3.bold())
                        Spacer()
                        if recaps.generating.contains(period) {
                            ProgressView()
                        } else {
                            Button {
                                recaps.generate(period, force: true)
                            } label: {
                                Image(systemName: "arrow.clockwise")
                            }
                        }
                    }
                    if let r = recaps.latest(period) {
                        Text(r.text)
                            .font(.body)
                            .textSelection(.enabled)
                            .transition(.opacity)
                        Text("Généré le \(r.created.formatted(date: .abbreviated, time: .shortened))\(r.byAI ? " par l'IA Apple" : "")")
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
                        Button {
                            recaps.generate(period)
                        } label: {
                            Label("Générer le récap", systemImage: "sparkles").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                }
                .tintCard(Theme.speed)
                .animation(.easeInOut, value: recaps.latest(period)?.created)
            }
            .padding()
        }
        .navigationTitle("Coach")
        .onAppear { recaps.generate(period) }
        .onChange(of: period) { _, p in recaps.generate(p) }
    }
}
