import Darwin
import Foundation
import Observation

/// CPU use of the Calmix process, in percent of one core. The footer samples it once per second
/// while the popover is open. One `getrusage` call per sample, so the cost is close to zero.
@MainActor
@Observable
final class CPUMeter {
    private(set) var percent: Double?
    @ObservationIgnored private var last: (cpu: Double, wall: Double)?

    func sample() {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return }
        let cpu = Self.seconds(usage.ru_utime) + Self.seconds(usage.ru_stime)
        let wall = ProcessInfo.processInfo.systemUptime
        if let last, wall > last.wall {
            percent = max(0, (cpu - last.cpu) / (wall - last.wall) * 100)
        }
        last = (cpu, wall)
    }

    func reset() {
        last = nil
        percent = nil
    }

    private static func seconds(_ t: timeval) -> Double { Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000 }
}
