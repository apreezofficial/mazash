import SwiftUI

/// Accomplivo-inspired design tokens for Mazash.
enum MazashTheme {
    static let canvas = Color(white: 0.06)
    static let card = Color(white: 0.14)
    static let cardElevated = Color(white: 0.18)
    static let heroCard = Color(white: 0.92)
    static let accent = Color(red: 0.49, green: 0.29, blue: 0.98)

    static let categories = [
        "Faith", "Strength", "Peace", "Love",
        "Wisdom", "Hope", "Praise", "Guidance"
    ]

    static let verseGradients: [[Color]] = [
        [.purple, .indigo],
        [.teal, .blue],
        [.orange, .red],
        [.pink, .purple],
        [.green, .teal],
        [.yellow, .orange],
        [.indigo, .black],
        [.mint, .cyan]
    ]

    static func gradient(for index: Int) -> LinearGradient {
        let colors = verseGradients[abs(index) % verseGradients.count]
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
