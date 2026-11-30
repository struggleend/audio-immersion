import Foundation
import SwiftUI

enum TimeFormatter {
    static func formatTrackTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    static func formatDurationSummary(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite && seconds > 0 else { return "0 分钟" }
        let totalMinutes = Int(seconds / 60)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 && minutes > 0 {
            return "\(hours) 小时 \(minutes) 分钟"
        } else if hours > 0 {
            return "\(hours) 小时"
        } else if totalMinutes > 0 {
            return "\(totalMinutes) 分钟"
        } else {
            return "\(Int(seconds)) 秒"
        }
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (242, 125, 79)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }

    static let albumPaletteHexes: [String] = [
        "F27D4F", // Warm Coral
        "4E9AF1", // Sky Blue
        "58B368", // Fresh Green
        "9B72CF", // Soft Lavender
        "E8A838", // Honey Amber
        "E06D94", // Berry Rose
        "3AAFA9"  // Ocean Teal
    ]
}
