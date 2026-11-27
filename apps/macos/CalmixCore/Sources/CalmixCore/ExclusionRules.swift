import Foundation

/// A process that plays or records audio, as Core Audio reports it.
public struct AudioProcessInfo: Hashable, Sendable {
    public var pid: Int32
    public var bundleID: String
    public var isRunningInput: Bool
    public var isRunningOutput: Bool
    /// The Core Audio process object. A tap must list it: `CATapDescription.bundleIDs` does not match
    /// helper processes such as "Google Chrome Helper" (ADR-0015).
    public var objectID: UInt32

    public init(pid: Int32, bundleID: String, isRunningInput: Bool, isRunningOutput: Bool, objectID: UInt32 = 0) {
        self.pid = pid
        self.objectID = objectID
        self.bundleID = bundleID
        self.isRunningInput = isRunningInput
        self.isRunningOutput = isRunningOutput
    }
}

/// Rules for call safety (ADR-0004, spike 2).
public enum ExclusionRules {
    /// Call apps that Calmix never processes.
    public static let defaultCallApps = [
        "com.microsoft.teams2",
        "com.microsoft.teams",
        "us.zoom.xos",
        "com.apple.FaceTime",
        "com.cisco.webexmeetingsapp",
        "com.webex.meetingmanager",
        "com.tinyspeck.slackmacgap",
    ]

    /// Helper suffixes seen in spike 2. The tap gets them from the start, before the helper process exists.
    static let knownHelperSuffixes = [".helper", ".modulehost"]

    /// System services that keep audio input open all the time. They are not calls (spike 2).
    public static let ignoredInputPrefixes = [
        "com.apple.CoreSpeech", "com.apple.corespeech", "com.apple.MediaRemoteUIService",
        "com.apple.siri", "com.apple.assistant", "com.apple.accessibility",
    ]

    /// True when `bundleID` is the app or one of its helpers ("com.microsoft.teams2.helper").
    public static func matches(_ bundleID: String, root: String) -> Bool {
        bundleID == root || bundleID.hasPrefix(root + ".")
    }

    public static func isExcluded(_ bundleID: String, roots: [String]) -> Bool {
        roots.contains { matches(bundleID, root: $0) }
    }

    /// Exact bundle IDs for `CATapDescription.bundleIDs`: the roots, known helpers and every live process that matches.
    public static func tapExclusions(roots: [String], processes: [AudioProcessInfo]) -> [String] {
        var result = Set<String>()
        for root in roots where !root.isEmpty {
            result.insert(root)
            for suffix in knownHelperSuffixes { result.insert(root + suffix) }
        }
        for p in processes where !p.bundleID.isEmpty && isExcluded(p.bundleID, roots: roots) {
            result.insert(p.bundleID)
        }
        return result.sorted()
    }

    /// Processes that look like a call: they use audio input and are not a system service.
    public static func callProcesses(_ processes: [AudioProcessInfo], ownPID: Int32) -> [AudioProcessInfo] {
        processes.filter { p in
            p.pid != ownPID && p.isRunningInput && !ignoredInputPrefixes.contains { p.bundleID.hasPrefix($0) }
        }
    }
}
