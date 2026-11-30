import Foundation

enum NaturalSort {
    /// Compares two strings using localized natural number ordering (e.g., "2.mp3" < "10.mp3").
    static func compare(_ lhs: String, _ rhs: String) -> Bool {
        lhs.localizedStandardCompare(rhs) == .orderedAscending
    }
}
