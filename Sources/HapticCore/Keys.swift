import Foundation

public enum KeyGroup: String, CaseIterable, Sendable {
    case leftLetter, rightLetter, space, enter, delete, modifier, other

    /// Bigger keys land harder and modifiers stay in the background, unless a preset gives the key its own feel.
    public var weight: Double {
        switch self {
        case .leftLetter, .rightLetter: 1
        case .space: 1.15
        case .enter: 1.25
        case .delete: 0.9
        case .modifier: 0.65
        case .other: 0.85
        }
    }
}

/// Where a key sits. It picks the key's feel and is forgotten when the key comes back up.
public struct KeyInfo: Hashable, Sendable {
    public var group: KeyGroup
    /// 0 is the number row, 4 is the space bar row, nearest the trackpad.
    public var row: Int
    /// Counted from the left edge of the keyboard.
    public var column: Int
    public init(_ group: KeyGroup, row: Int = 2, column: Int = 0) {
        self.group = group
        self.row = row
        self.column = column
    }

    /// Character keys by row, left to right, each with the number of keys the left hand covers.
    private static let rows: [(codes: [Int], left: Int, firstColumn: Int)] = [
        ([50, 18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24], 7, 0),
        ([12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30, 42], 5, 1),
        ([0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39], 5, 1),
        ([6, 7, 8, 9, 11, 45, 46, 43, 47, 44], 5, 1),
    ]
    private static let table: [Int: KeyInfo] = {
        var t: [Int: KeyInfo] = [10: KeyInfo(.leftLetter, row: 3, column: 0)]   // the extra key on ISO keyboards
        for (row, line) in rows.enumerated() {
            for (i, code) in line.codes.enumerated() {
                t[code] = KeyInfo(i < line.left ? .leftLetter : .rightLetter, row: row, column: line.firstColumn + i)
            }
        }
        t[49] = KeyInfo(.space, row: 4)
        t[36] = KeyInfo(.enter, row: 2)
        t[76] = KeyInfo(.enter, row: 3)
        t[51] = KeyInfo(.delete, row: 0)
        t[117] = KeyInfo(.delete, row: 0)
        for c in [56, 60] { t[c] = KeyInfo(.modifier, row: 3, column: c) }
        t[57] = KeyInfo(.modifier, row: 2, column: 57)
        for c in [54, 55, 58, 59, 61, 62, 63] { t[c] = KeyInfo(.modifier, row: 4, column: c) }
        for c in 123...126 { t[c] = KeyInfo(.other, row: 4, column: c) }
        return t
    }()

    public static func from(keyCode: Int) -> KeyInfo { table[keyCode] ?? KeyInfo(.other, row: 1, column: keyCode) }
}

public struct KeyEvent: Sendable {
    public enum Phase: Sendable { case press, hold, release }
    public var key: KeyInfo
    public var phase: Phase
    /// Seconds, from any steady clock.
    public var time: TimeInterval
    public init(_ key: KeyInfo, _ phase: Phase, time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        self.key = key
        self.phase = phase
        self.time = time
    }
}
