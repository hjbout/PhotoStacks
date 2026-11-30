import Foundation

/// The kinds of sequences the camera records in the Drive Mode ("<mode>, Shot N").
public enum StackKind: String, CaseIterable, Sendable, Hashable {
    case focus, hdr, proCap, series

    /// Sony release modes (`ReleaseMode2`) that are a burst. Panorama, in-camera HDR, multi-frame NR and the like
    /// are left out: the camera makes one picture of them.
    static let sonyBurstModes: Set<String> = [
        "Continuous", "Continuous - Burst", "Continuous - Burst 2", "Continuous - Speed/Advance Priority",
        "Continuous Low", "Continuous - Tele-zoom Advance Priority",
    ]

    /// Recognises a Drive Mode without its ", Shot N" part, e.g. "AE Auto Bracketing" or "ProCap SH2", or a Sony
    /// release mode such as "Continuous - Exposure Bracketing". WB, FL, ISO, MF and DRO bracketing are not supported.
    public init?(mode: String) {
        if mode == "Focus Bracketing" {
            self = .focus
        } else if mode.hasSuffix("Bracketing"), mode.hasPrefix("AE") {
            self = .hdr
        } else if mode.hasSuffix("Exposure Bracketing") {
            self = .hdr
        } else if mode.hasPrefix("ProCap") {
            self = .proCap
        } else if mode.hasPrefix("Sequential") || Self.sonyBurstModes.contains(mode) {
            self = .series
        } else {
            return nil
        }
    }

    /// The folder next to the originals that holds the stack folders of this kind.
    public var outputFolderName: String {
        switch self {
        case .focus: "FocusStacks"
        case .hdr: "HDRStacks"
        case .proCap: "ProCap"
        case .series: "Series"
        }
    }

    public var title: String {
        switch self {
        case .focus: "Focus"
        case .hdr: "HDR"
        case .proCap: "ProCap"
        case .series: "Serie"
        }
    }

    public var systemImage: String {
        switch self {
        case .focus: "square.stack.3d.up"
        case .hdr: "plusminus.circle"
        case .proCap: "bolt.circle"
        case .series: "square.3.layers.3d.down.right"
        }
    }

    /// Comparing sharpness within the sequence makes sense (not for HDR: the exposure differs per frame).
    public var measuresSharpness: Bool { self != .hdr }

    /// Over- and underexposure is what matters for HDR; every kind measures either this or sharpness.
    public var measuresExposure: Bool { self == .hdr }

    /// Missing shot numbers mean deleted photos (bursts are usually thinned out, so there gaps are normal).
    public var reportsMissingShots: Bool { self == .focus || self == .hdr }
}

/// Metadata of one RAW file (.ORF or .ARW) in the scanned folder.
public struct PhotoInfo: Sendable, Equatable, Hashable, Identifiable {
    /// Extensions (lower case) of the RAW files that are scanned: Olympus/OM System and Sony.
    public static let rawExtensions: Set<String> = ["orf", "arw"]

    /// Whether `name` is a RAW file that is scanned.
    public static func isRaw(_ name: String) -> Bool {
        rawExtensions.contains((name as NSString).pathExtension.lowercased())
    }

    /// File name relative to the scanned folder, e.g. "OM1R5855.ORF" or, for a photo in a subfolder, "Sub/OM1R5855.ORF".
    public let fileName: String
    /// Drive Mode from the Olympus MakerNotes, e.g. "Focus Bracketing, Shot 5", or for Sony its release mode and
    /// sequence number in the same form ("Continuous - Exposure Bracketing, Shot 2").
    public let driveMode: String
    /// When the photo was taken as exiftool gives it ("2026:11:08 15:14:56", so text order is time order), nil if unknown.
    /// Whole seconds: several shots of a bracket share one value.
    public let captureTime: String?

    /// The camera numbers its files 1...9999 and then starts at 1 again (0 is skipped).
    public static let counterCycle = 9999

    /// How many file numbers `counter` lies after `base`, counting over the point where the numbering starts again.
    public static func counterSteps(from base: Int, to counter: Int) -> Int {
        ((counter - base) % counterCycle + counterCycle) % counterCycle
    }

    public init(fileName: String, driveMode: String, captureTime: String? = nil) {
        self.fileName = fileName
        self.driveMode = driveMode
        self.captureTime = captureTime
    }

    public var id: String { fileName }

    /// This photo under another (relative) file name.
    func renamed(to fileName: String) -> PhotoInfo {
        PhotoInfo(fileName: fileName, driveMode: driveMode, captureTime: captureTime)
    }

    /// Subfolder of the scanned folder this photo is in ("" for the scanned folder itself).
    public var directory: String {
        (fileName as NSString).deletingLastPathComponent
    }

    /// File name without its subfolder, e.g. "OM1R5855.ORF".
    public var baseName: String {
        (fileName as NSString).lastPathComponent
    }

    /// This photo as seen from its own folder (its file name without the subfolder).
    public var local: PhotoInfo {
        renamed(to: baseName)
    }

    /// File name without folder and extension, e.g. "OM1R5855".
    public var stem: String {
        (baseName as NSString).deletingPathExtension
    }

    /// Trailing number of the file name, e.g. 5855 for "OM1R5855.ORF".
    public var counter: Int? {
        guard let match = stem.firstMatch(of: #/(\d+)$/#) else { return nil }
        return Int(match.1)
    }

    /// The file name without extension and trailing number, e.g. "OM1R" for "OM1R5855.ORF".
    public var namePrefix: String {
        guard let match = stem.firstMatch(of: #/(\d+)$/#) else { return stem }
        return String(stem[..<match.range.lowerBound])
    }

    /// The sequence part of the Drive Mode, e.g. ("ProCap SH2", 7) for "ProCap SH2, Shot 7; Anti-shock".
    public var sequence: (mode: String, shot: Int)? {
        PhotoInfo.sequence(from: driveMode)
    }

    /// Mode of the sequence this photo belongs to, e.g. "AE Bracketing".
    public var sequenceMode: String? { sequence?.mode }

    /// Shot number within its sequence.
    public var shot: Int? { sequence?.shot }

    /// Kind of the sequence, nil for single shots and unsupported sequences.
    public var kind: StackKind? { sequenceMode.flatMap(StackKind.init(mode:)) }

    public static func sequence(from driveMode: String) -> (mode: String, shot: Int)? {
        guard let match = driveMode.firstMatch(of: #/^(.+?), Shot (\d+)/#), let shot = Int(match.2) else { return nil }
        return (String(match.1), shot)
    }
}
