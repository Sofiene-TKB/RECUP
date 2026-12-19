import Foundation
import SwiftUI
import CoreBluetooth
import PolarBleSdk

enum BeltState: Equatable {
    case none, connecting, connected, disconnected

    var text: String {
        switch self {
        case .none: return "Aucune ceinture"
        case .connecting: return "Connexion…"
        case .connected: return "Connectée"
        case .disconnected: return "Déconnectée"
        }
    }
}

enum SignalQuality {
    case good, poorContact, artifacts, disconnected, none

    var text: String {
        switch self {
        case .good: return "Signal bon"
        case .poorContact: return "Contact faible : ajuste la ceinture"
        case .artifacts: return "Signal perturbé"
        case .disconnected: return "Ceinture déconnectée"
        case .none: return "Aucune ceinture choisie"
        }
    }

    var color: Color {
        switch self {
        case .good: return Theme.good
        case .poorContact, .artifacts: return Theme.caution
        case .disconnected: return Theme.alert
        case .none: return .gray
        }
    }
}

struct FoundDevice: Identifiable, Equatable {
    let id: String
    let name: String
    let rssi: Int
}

/// Talks to the Polar H10 through the official Polar BLE SDK, and feeds the data
/// to the minute aggregator, the storage, the signal guard and the stress detector.
final class PolarService: ObservableObject {
    static let shared = PolarService()

    @Published var state: BeltState = .none
    @Published var deviceName: String = ""
    @Published var battery: Int?
    @Published var currentHR: Int?
    @Published var contactOK = false
    @Published var lastValidBeat: Date?
    @Published var lastMinute: MinuteRecord?
    @Published var found: [FoundDevice] = []
    @Published var searching = false
    @Published var accActive = false
    @Published var bluetoothOn = true
    @Published var lastError: String?
    @Published var beltRecordingReady = false   // H10 memory recording available
    @Published var liveRMSSD: Double?      // last ~30 s, for the breathing session

    var api: PolarBleApi
    private let store = DataStore.shared
    private let guardian = SignalGuard.shared
    private let aggregator = MinuteAggregator()
    private let stress = StressDetector()
    private let heartAlerts = HeartAlerts()
    private var filter = RRFilter()
    private var recentFlags: [Bool] = []
    private var lastBeatT: Double?
    private var liveBeats: [(t: Double, rr: Int, ok: Bool)] = []
    private var hrTask: Task<Void, Never>?
    private var accTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var timer: Timer?
    private(set) var highRate = false
    /// Receives every accelerometer sample (sensor time in s, x, y, z in mG) — used by the jump tests
    var accListener: ((Double, Double, Double, Double) -> Void)?

    private init() {
        api = PolarBleApiDefaultImpl.polarImplementation(
            DispatchQueue.main,
            features: [.feature_hr, .feature_polar_online_streaming, .feature_battery_info, .feature_device_info, .feature_polar_h10_exercise_recording],
            restoreIdentifier: "fr.recup.polar.central")
        api.polarFilter(true)
        api.observer = self
        api.deviceFeaturesObserver = self
        api.deviceInfoObserver = self
        api.powerStateObserver = self

        aggregator.onMinute = { [weak self] m in self?.minuteDone(m) }
        stress.onEpisode = { t, hr, notify in
            DataStore.shared.appendEpisode(t: t, hr: hr)
            TimelineStore.shared.add(.init(kind: .bodyResponse, date: Date(timeIntervalSince1970: t),
                                           title: "Réponse du corps", detail: "Cœur à \(Int(hr)) bpm sans effort physique"))
            if notify && Prefs.stressAlerts {
                SignalGuard.shared.schedule("reponse.\(Int(t))",
                                            title: "Réponse du corps détectée",
                                            body: "Ton cœur s'est accéléré (\(Int(hr)) bpm) sans effort physique. Comment tu te sens ?",
                                            after: 1,
                                            withActions: false)
            }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in self?.tick() }

        if let id = Prefs.deviceId {
            deviceName = Prefs.deviceName ?? "Polar H10"
            connect(id)
        }
    }

    var quality: SignalQuality {
        if Prefs.deviceId == nil { return .none }
        if state != .connected { return .disconnected }
        if !contactOK { return .poorContact }
        if let lv = lastValidBeat, Date().timeIntervalSince(lv) < 15 { return .good }
        return .artifacts
    }

    // MARK: Connection

    func connect(_ id: String) {
        state = .connecting
        do { try api.connectToDevice(id) } catch { lastError = "Connexion : \(error.localizedDescription)" }
    }

    func startSearch() {
        found = []
        searching = true
        searchTask?.cancel()
        searchTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            do {
                for try await d in self.api.searchForDevice() {
                    if !self.found.contains(where: { $0.id == d.deviceId }) {
                        self.found.append(FoundDevice(id: d.deviceId, name: d.name, rssi: d.rssi))
                    }
                }
            } catch {
                self.lastError = "Recherche : \(error.localizedDescription)"
            }
            self.searching = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in self?.stopSearch() }
    }

    func stopSearch() {
        searchTask?.cancel()
        searchTask = nil
        searching = false
    }

    func choose(_ d: FoundDevice) {
        stopSearch()
        if let old = Prefs.deviceId, old != d.id { try? api.disconnectFromDevice(old) }
        Prefs.deviceId = d.id
        Prefs.deviceName = d.name
        deviceName = d.name
        connect(d.id)
    }

    func forget() {
        if let id = Prefs.deviceId { try? api.disconnectFromDevice(id) }
        guardian.stopAll()
        Prefs.deviceId = nil
        Prefs.deviceName = nil
        stopStreams()
        deviceName = ""
        state = .none
        battery = nil
    }

    func setAcc(_ enabled: Bool) {
        Prefs.accEnabled = enabled
        if enabled {
            if state == .connected, let id = Prefs.deviceId { startAcc(id) }
        } else {
            accTask?.cancel()
            accTask = nil
            accActive = false
        }
    }

    private func stopStreams() {
        hrTask?.cancel(); hrTask = nil
        accTask?.cancel(); accTask = nil
        accActive = false
        contactOK = false
        currentHR = nil
    }

    // MARK: Streams

    private func startHr(_ id: String) {
        hrTask?.cancel()
        hrTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            do {
                for try await batch in self.api.startHrStreaming(id) {
                    for s in batch {
                        self.handleHr(hr: Int(s.hr), rrs: s.rrsMs, contact: s.contactStatus, contactSupported: s.contactStatusSupported)
                    }
                }
            } catch {
                if !Task.isCancelled { self.lastError = "Flux cardiaque : \(error.localizedDescription)" }
            }
        }
    }

    /// 200 Hz / ±8 g for jump tests, back to 25 Hz afterwards to save the battery.
    func setHighRate(_ on: Bool) {
        guard highRate != on else { return }
        highRate = on
        accTask?.cancel()
        accTask = nil
        accActive = false
        // Give the belt a moment to stop the previous stream before restarting it
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self = self, self.state == .connected, let id = Prefs.deviceId else { return }
            if Prefs.accEnabled || self.highRate { self.startAcc(id) }
        }
    }

    private func startAcc(_ id: String) {
        accTask?.cancel()
        let fast = highRate
        accTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            do {
                let available = try await self.api.requestStreamSettings(id, feature: .acc)
                var chosen: [PolarSensorSetting.SettingType: UInt32] = [:]
                for (key, values) in available.settings {
                    switch key {
                    case .sampleRate: chosen[key] = fast ? values.max() : (values.filter { $0 >= 50 }.min() ?? values.max())   // 50 Hz: small packets, breath shown without delay
                    case .range: chosen[key] = fast ? values.max() : (values.contains(4) ? 4 : values.min())
                    default: chosen[key] = values.max()
                    }
                }
                let settings = try PolarSensorSetting(chosen)
                self.accActive = true
                for try await batch in self.api.startAccStreaming(id, settings: settings) {
                    let now = Date().timeIntervalSince1970
                    for s in batch {
                        let x = Double(s.x), y = Double(s.y), z = Double(s.z)
                        self.aggregator.addAcc(t: now, x: x, y: y, z: z)
                        self.accListener?(Double(s.timeStamp) / 1_000_000_000, x, y, z)
                        LiveBody.shared.acc(t: Double(s.timeStamp) / 1_000_000_000, x: x, y: y, z: z)
                    }
                }
                self.accActive = false
            } catch {
                self.accActive = false
                if !Task.isCancelled { self.lastError = "Accéléromètre : \(error.localizedDescription)" }
            }
        }
    }

    private func handleHr(hr: Int, rrs: [Int], contact: Bool, contactSupported: Bool) {
        let now = Date().timeIntervalSince1970
        let hasContact = !contactSupported || contact
        // each assignment of a published value redraws the screens that watch the belt: only when it changes
        if contactOK != hasContact { contactOK = hasContact }
        if hasContact { LiveBody.shared.beat(hr: hr, rrs: rrs) }
        let newHR: Int? = (hasContact && hr > 0) ? hr : nil
        if currentHR != newHR { currentHR = newHR }
        guardian.alive()

        var anyValid = false
        if !rrs.isEmpty {
            // Give each beat its own timestamp, continuing from the previous beat when possible.
            let total = Double(rrs.reduce(0, +)) / 1000.0
            var t: Double
            if let last = lastBeatT, abs(last + total - now) < 3 { t = last } else { t = now - total }
            for rr in rrs {
                t += Double(rr) / 1000.0
                let ok = hasContact && filter.check(rr)
                aggregator.addBeat(t: t, rr: rr, valid: ok)
                store.appendBeat(t: t, rr: rr, valid: ok)
                recentFlags.append(ok)
                liveBeats.append((t, rr, ok))
                if ok { anyValid = true }
            }
            if recentFlags.count > 20 { recentFlags.removeFirst(recentFlags.count - 20) }
            lastBeatT = t
            liveBeats.removeAll { $0.t < t - 30 }
            var ssd = 0.0, nd = 0
            for i in 1..<max(liveBeats.count, 1) where liveBeats[i].ok && liveBeats[i - 1].ok {
                let d = Double(liveBeats[i].rr - liveBeats[i - 1].rr)
                ssd += d * d; nd += 1
            }
            let newRMSSD: Double? = nd >= 10 ? ((ssd / Double(nd)).squareRoot()).rounded() : nil
            if liveRMSSD != newRMSSD { liveRMSSD = newRMSSD }
        } else if !hasContact {
            recentFlags.append(false)
            if recentFlags.count > 20 { recentFlags.removeFirst(recentFlags.count - 20) }
        }

        let ratio = recentFlags.isEmpty ? 0 : Double(recentFlags.filter { $0 }.count) / Double(recentFlags.count)
        if anyValid && ratio >= 0.6 {
            // refreshed every 3 s at most: enough for the signal indicator
            if lastValidBeat.map({ Date().timeIntervalSince($0) > 3 }) ?? true { lastValidBeat = Date() }
            guardian.valid()
        } else {
            guardian.invalidPacket()
        }
    }

    private func minuteDone(_ m: MinuteRecord) {
        store.appendMinute(m)
        lastMinute = m
        stress.evaluate(m)
        heartAlerts.evaluate(m)
    }

    private func tick() {
        aggregator.tick(now: Date().timeIntervalSince1970)
    }
}

// MARK: - SDK callbacks (delivered on the main queue)

extension PolarService: PolarBleApiObserver {
    func deviceConnecting(_ identifier: PolarDeviceInfo) {
        state = .connecting
    }

    func deviceConnected(_ identifier: PolarDeviceInfo) {
        state = .connected
        if !identifier.name.isEmpty {
            deviceName = identifier.name
            Prefs.deviceName = identifier.name
        }
        filter.reset()
        recentFlags.removeAll()
        lastBeatT = nil
        lastError = nil
        guardian.connected()
    }

    func deviceDisconnected(_ identifier: PolarDeviceInfo, info: PolarBleDisconnectInfo) {
        stopStreams()
        state = Prefs.deviceId == nil ? .none : .disconnected
    }
}

extension PolarService: PolarBleApiDeviceFeaturesObserver {
    func bleSdkFeatureReady(_ identifier: String, feature: PolarBleSdkFeature) {
        switch feature {
        case .feature_hr:
            startHr(identifier)
        case .feature_polar_online_streaming:
            if Prefs.accEnabled || highRate { startAcc(identifier) }
        case .feature_polar_h10_exercise_recording:
            beltRecordingReady = true
            Task { await SessionStore.shared.fetchPendingFromBelt() }
        default:
            break
        }
    }
}

extension PolarService: PolarBleApiDeviceInfoObserver {
    func batteryLevelReceived(_ identifier: String, batteryLevel: UInt) {
        battery = Int(batteryLevel)
    }
    func batteryChargingStatusReceived(_ identifier: String, chargingStatus: BleBasClient.ChargeState) {}
    func disInformationReceived(_ identifier: String, uuid: CBUUID, value: String) {}
    func disInformationReceivedWithKeysAsStrings(_ identifier: String, key: String, value: String) {}
}

extension PolarService: PolarBleApiPowerStateObserver {
    func blePowerOn() {
        bluetoothOn = true
        if state != .connected, let id = Prefs.deviceId { connect(id) }
    }
    func blePowerOff() { bluetoothOn = false }
}

// MARK: - H10 memory recording (works even when the phone is out of range)

extension PolarService {
    /// Starts recording heart rate every second inside the belt memory. Stops any previous recording first.
    func startBeltRecording(exerciseId: String) async -> Bool {
        guard let id = Prefs.deviceId, beltRecordingReady else { return false }
        do {
            let status = try await api.requestRecordingStatus(id)
            if status.ongoing { try? await api.stopRecording(id) }
            // the belt keeps a single exercise: clear old ones (already imported or abandoned)
            for try await e in api.listExercises(id) { try? await api.removeExercise(id, entry: e) }
            try await api.startRecording(id, exerciseId: exerciseId, interval: .interval_1s, sampleType: .hr)
            return true
        } catch {
            lastError = "Enregistrement ceinture : \(error.localizedDescription)"
            return false
        }
    }

    /// Stops the recording if the belt is in range (otherwise it stops when fetched later)
    func stopBeltRecording() async -> Bool {
        guard let id = Prefs.deviceId, state == .connected else { return false }
        do { try await api.stopRecording(id); return true } catch { return false }
    }

    /// Reads the recorded exercise: one heart rate value per `interval` seconds. Removes it from the belt afterwards.
    func fetchBeltRecording() async -> (interval: Double, hr: [Double], start: Date?)? {
        guard let id = Prefs.deviceId, state == .connected, beltRecordingReady else { return nil }
        do {
            if let st = try? await api.requestRecordingStatus(id), st.ongoing { try await api.stopRecording(id) }
            var entries: [PolarExerciseEntry] = []
            for try await e in api.listExercises(id) { entries.append(e) }
            guard let last = entries.max(by: { $0.date < $1.date }) else { return nil }
            let data = try await api.fetchExercise(id, entry: last)
            try? await api.removeExercise(id, entry: last)
            return (Double(max(data.interval, 1)), data.samples.map { Double($0) }, last.date)
        } catch {
            lastError = "Lecture ceinture : \(error.localizedDescription)"
            return nil
        }
    }
}

// MARK: - Live breathing needs the chest accelerometer

extension PolarService {
    /// Starts the accelerometer stream if it is not running (even when switched off in the settings),
    /// so the Breath theme can follow the chest live.
    func ensureAccelerometer() {
        guard state == .connected, !accActive, let id = Prefs.deviceId else { return }
        startAcc(id)
    }
}

