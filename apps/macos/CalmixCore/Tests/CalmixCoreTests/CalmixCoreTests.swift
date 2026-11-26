import Foundation
import Testing
@testable import CalmixCore

@Suite struct BiquadTests {
    @Test func bellBoostsAtCenterFrequency() {
        let c = BiquadCoefficients(band: EQBand(type: .bell, frequency: 1_000, gain: 6, q: 1), sampleRate: 48_000)
        #expect(abs(c.magnitudeDB(at: 1_000, sampleRate: 48_000) - 6) < 0.01)
        #expect(abs(c.magnitudeDB(at: 20, sampleRate: 48_000)) < 0.1)
    }

    @Test func shelvesReachTheirGain() {
        let low = BiquadCoefficients(band: EQBand(type: .lowShelf, frequency: 100, gain: 6, q: 0.707), sampleRate: 48_000)
        #expect(abs(low.magnitudeDB(at: 20, sampleRate: 48_000) - 6) < 0.3)
        #expect(abs(low.magnitudeDB(at: 10_000, sampleRate: 48_000)) < 0.1)
        let high = BiquadCoefficients(band: EQBand(type: .highShelf, frequency: 8_000, gain: -4, q: 0.707), sampleRate: 48_000)
        #expect(abs(high.magnitudeDB(at: 20_000, sampleRate: 48_000) + 4) < 0.5)
    }

    @Test func cutFiltersAreMinus3dBAtCutoffAndIgnoreGain() {
        for type in [FilterType.lowCut, .highCut] {
            let c = BiquadCoefficients(band: EQBand(type: type, frequency: 1_000, gain: 12, q: 0.7071), sampleRate: 48_000)
            #expect(abs(c.magnitudeDB(at: 1_000, sampleRate: 48_000) + 3.01) < 0.05)
        }
    }

    @Test func disabledBandIsIdentity() {
        let c = BiquadCoefficients(band: EQBand(frequency: 1_000, gain: 9, isEnabled: false), sampleRate: 48_000)
        #expect(c == .identity)
    }

    @Test func frequencyAboveNyquistStaysStable() {
        let c = BiquadCoefficients(band: EQBand(frequency: 20_000, gain: 6), sampleRate: 22_050)
        #expect(c.b0.isFinite && c.a1.isFinite && c.a2.isFinite)
    }

    @Test func automaticHeadroomCancelsTheHighestBoost() {
        let bands = [EQBand(type: .lowShelf, frequency: 100, gain: 6, q: 0.707), EQBand(frequency: 3_000, gain: -3)]
        let headroom = EQResponse.automaticHeadroom(bands: bands)
        #expect(headroom < -5.5 && headroom > -6.5)
        #expect(EQResponse.automaticHeadroom(bands: [EQBand(frequency: 1_000, gain: -6)]) == 0)
    }
}

@Suite struct LibraryTests {
    @Test func deviceUsesDraftThenLinkThenDefault() {
        var lib = CalmixLibrary()
        let bass = EQPreset.builtIn[1]
        #expect(lib.preset(forDevice: "usb").id == EQPreset.flatID)
        lib.linkDevice(uid: "usb", name: "Realtek", presetID: bass.id)
        #expect(lib.preset(forDevice: "usb").id == bass.id)
        var draft = bass
        draft.preamp = -2
        lib.drafts["usb"] = draft
        #expect(lib.preset(forDevice: "usb").preamp == -2)
        #expect(lib.preset(forDevice: "speakers").id == EQPreset.flatID)
    }

    @Test func savingABuiltInPresetMakesACopy() {
        var lib = CalmixLibrary()
        var p = EQPreset.builtIn[0]
        p.bands[0].gain = 3
        let saved = lib.save(p)
        #expect(saved.id != EQPreset.flatID)
        #expect(!saved.isBuiltIn)
        #expect(EQPreset.builtIn[0].bands[0].gain == 0)
    }

    @Test func deletingAPresetMovesLinksToFlat() {
        var lib = CalmixLibrary()
        let p = lib.save(EQPreset(name: "Edifier", bands: []))
        lib.linkDevice(uid: "usb", name: "Realtek", presetID: p.id)
        lib.deletePreset(id: p.id)
        #expect(lib.link(forDevice: "usb")?.presetID == EQPreset.flatID)
    }

    @Test func storeRoundTrip() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "calmix-\(UUID().uuidString)/library.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = LibraryStore(url: url)
        var lib = CalmixLibrary()
        lib.save(EQPreset(name: "Mine", bands: [EQBand(frequency: 500, gain: 2)]))
        try store.save(lib)
        #expect(store.load() == lib)
    }
}

@Suite struct ExclusionTests {
    @Test func helpersMatchTheirApp() {
        #expect(ExclusionRules.matches("com.microsoft.teams2.helper", root: "com.microsoft.teams2"))
        #expect(ExclusionRules.matches("com.microsoft.teams2", root: "com.microsoft.teams2"))
        #expect(!ExclusionRules.matches("com.microsoft.teams2x", root: "com.microsoft.teams2"))
    }

    @Test func tapExclusionsContainLiveHelpers() {
        let processes = [
            AudioProcessInfo(pid: 1, bundleID: "com.microsoft.teams2.helper (Renderer)", isRunningInput: false, isRunningOutput: true),
            AudioProcessInfo(pid: 2, bundleID: "com.google.Chrome.helper", isRunningInput: false, isRunningOutput: true),
        ]
        let ids = ExclusionRules.tapExclusions(roots: ["com.microsoft.teams2"], processes: processes)
        #expect(ids.contains("com.microsoft.teams2.helper (Renderer)"))
        #expect(ids.contains("com.microsoft.teams2.modulehost"))
        #expect(!ids.contains("com.google.Chrome.helper"))
    }

    @Test func systemInputIsNotACall() {
        let processes = [
            AudioProcessInfo(pid: 10, bundleID: "com.apple.CoreSpeech", isRunningInput: true, isRunningOutput: false),
            AudioProcessInfo(pid: 11, bundleID: "com.apple.MediaRemoteUIService", isRunningInput: true, isRunningOutput: false),
            AudioProcessInfo(pid: 12, bundleID: "com.microsoft.teams2.helper", isRunningInput: true, isRunningOutput: true),
            AudioProcessInfo(pid: 99, bundleID: "sk.softverse.Calmix", isRunningInput: true, isRunningOutput: true),
        ]
        #expect(ExclusionRules.callProcesses(processes, ownPID: 99).map(\.pid) == [12])
    }
}

@Suite struct TripleBufferTests {
    @Test func readerAlwaysGetsTheNewestPublishedSlot() {
        let tb = TripleBufferIndex()
        var values = [0, 0, 0]
        let first = tb.acquireReadSlot()
        for v in 1...10 {
            values[tb.writeSlot] = v
            tb.publish()
            let r = tb.acquireReadSlot()
            #expect(values[r] == v)
            #expect(tb.writeSlot != r)
        }
        _ = first
    }
}

@Suite struct CutSlopeTests {
    @Test func steeperCutRemovesMore() {
        let one = EQBand(type: .lowCut, frequency: 1_000, q: 0.7071, cutStages: 1)
        let four = EQBand(type: .lowCut, frequency: 1_000, q: 0.7071, cutStages: 4)
        let at500One = EQResponse.magnitudeDB(bands: [one], at: [500])[0]
        let at500Four = EQResponse.magnitudeDB(bands: [four], at: [500])[0]
        #expect(abs(at500One + 12.3) < 1)        // 12 dB/oct, one octave below: about −12 dB
        #expect(abs(at500Four + 48) < 2)         // 48 dB/oct: about −48 dB
        #expect(abs(EQResponse.magnitudeDB(bands: [four], at: [1_000])[0] + 3.01) < 0.1)  // Butterworth: −3 dB at fc
        #expect(BiquadCoefficients.stages(for: four, sampleRate: 48_000).count == 4)
    }

    @Test func oldLibrariesWithoutCutStagesStillLoad() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","type":"bell","frequency":100,"gain":2,"q":1,"isEnabled":true}"#
        let band = try JSONDecoder().decode(EQBand.self, from: Data(json.utf8))
        #expect(band.cutStages == 1)
    }
}

@Suite struct AutoEQTests {
    @Test func parsesParametricEQText() throws {
        let text = """
        Preamp: -6.2 dB
        Filter 1: ON LSC Fc 105 Hz Gain 2.6 dB Q 0.70
        Filter 2: ON PK Fc 180 Hz Gain -3.1 dB Q 0.53
        Filter 3: OFF PK Fc 3000 Hz Gain 1.0 dB Q 2.00
        Filter 4: ON HSC Fc 10000 Hz Gain -2.4 dB Q 0.70
        Filter 5: ON HP Fc 20 Hz
        """
        let p = try AutoEQImport.preset(from: text, name: "HD 650")
        #expect(p.preamp == -6.2)
        #expect(p.bands.map(\.type) == [.lowShelf, .bell, .bell, .highShelf, .lowCut])
        #expect(p.bands[1].gain == -3.1 && p.bands[1].q == 0.53)
        #expect(p.bands[2].isEnabled == false)
        #expect(p.bands[0].frequency == 105)
    }

    @Test func rejectsTextWithoutFilters() {
        #expect(throws: AutoEQImport.Failure.noFilters) { try AutoEQImport.preset(from: "hello", name: "x") }
    }
}
