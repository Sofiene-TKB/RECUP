import SwiftUI
import Charts

/// One-page report rendered on the iPhone as a PDF (for a coach, a doctor or your records)
struct ReportSheet: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore
    @Environment(\.dismiss) private var dismiss
    @State private var days = 30
    @State private var url: URL?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Picker("Période", selection: $days) {
                    Text("7 j").tag(7); Text("30 j").tag(30); Text("90 j").tag(90); Text("1 an").tag(365)
                }
                .pickerStyle(.segmented)
                ScrollView {
                    ReportPage(days: days, engine: engine, tests: tests)
                        .frame(width: 595)
                        .scaleEffect(0.6, anchor: .top)
                        .frame(height: 842 * 0.6)
                }
                if let url = url {
                    ShareLink(item: url) {
                        Label("Partager le PDF", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GoldButtonStyle()).controlSize(.large)
                } else {
                    Button { url = render() } label: {
                        Label("Créer le PDF", systemImage: "doc.richtext").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GoldButtonStyle()).controlSize(.large)
                }
            }
            .padding()
            .luxScreen()
            .navigationTitle("Rapport")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
            .onChange(of: days) { _, _ in url = nil }
        }
    }

    @MainActor
    private func render() -> URL? {
        let renderer = ImageRenderer(content: ReportPage(days: days, engine: engine, tests: tests).frame(width: 595, height: 842))
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("Recup-rapport-\(DayKey.key(Date())).pdf")
        var ok = false
        renderer.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let ctx = CGContext(out as CFURL, mediaBox: &box, nil) else { return }
            ctx.beginPDFPage(nil)
            draw(ctx)
            ctx.endPDFPage()
            ctx.closePDF()
            ok = true
        }
        return ok ? out : nil
    }
}

struct ReportPage: View {
    let days: Int
    let engine: AnalysisEngine
    let tests: TestStore

    var body: some View {
        let start = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let catalog = Metrics.catalog(engine: engine, tests: tests)
        let ids = ["charge", "hrv", "rhr", "sleep", "sleepScore", "respNight", "effort", "steps"]
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Récup — rapport").font(.system(size: 22, weight: .bold))
                    Text("\(start.formatted(date: .abbreviated, time: .omitted)) → \(Date().formatted(date: .abbreviated, time: .omitted))")
                        .font(.system(size: 11)).foregroundStyle(.gray)
                }
                Spacer()
                Text(String(format: "%d ans · %.0f kg · %.0f cm", Prefs.age, Prefs.massKg, Prefs.heightCm)).font(.system(size: 10)).foregroundStyle(.gray)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(ids, id: \.self) { id in
                    if let d = catalog.first(where: { $0.id == id }) {
                        let pts = d.points().filter { $0.date >= start }
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(d.title).font(.system(size: 10, weight: .semibold))
                                Spacer()
                                Text(pts.isEmpty ? "—" : "moy. \(d.format(Metrics.aggregate(pts.map { $0.value }, .mean))) \(d.unit)")
                                    .font(.system(size: 9)).foregroundStyle(.gray)
                            }
                            Chart(pts) { p in
                                LineMark(x: .value("Date", p.date), y: .value("V", p.value)).foregroundStyle(d.color)
                            }
                            .chartYScale(domain: .automatic(includesZero: false))
                            .chartXAxis(.hidden)
                            .frame(height: 70)
                        }
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.3)))
                    }
                }
            }
            let recentTests = tests.results.filter { $0.date >= start }
            if !recentTests.isEmpty {
                Text("Tests de la période").font(.system(size: 12, weight: .bold))
                ForEach(recentTests.suffix(8)) { r in
                    Text("\(Fmt.day(r.date)) · \(r.kind.title) : \(r.kind.format(r))").font(.system(size: 10))
                }
            }
            Spacer(minLength: 0)
            Text("Données mesurées par une ceinture Polar H10 et calculées sur l'iPhone par Récup. Indicateurs de bien-être et de sport, pas un document médical.")
                .font(.system(size: 8)).foregroundStyle(.gray)
        }
        .padding(28)
        .frame(width: 595, height: 842, alignment: .top)
        .background(Color.white)
        .foregroundStyle(.black)
        .environment(\.colorScheme, .light)
    }
}
