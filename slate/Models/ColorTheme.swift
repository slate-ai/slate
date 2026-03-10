//
//  ColorTheme.swift
//  slate
//
//  Created by Assistant on 11/15/25.
//

import SwiftUI

enum ColorTheme: String, CaseIterable, Identifiable {
    case purple = "Purple"
    case blue = "Blue"
    case green = "Green"
    case yellow = "Yellow"
    case orange = "Orange"
    case red = "Red"
    case macDefault = "Mac Default"
    
    var id: String { rawValue }
    
    // Main colors for the gradient
    var gradientColors: [Color] {
        switch self {
        case .purple:
            return [
                Color(red: 0.321, green: 0.060, blue: 0.772, opacity: 0.25), // GradientBackground
                Color(red: 0.200, green: 0.400, blue: 1.000, opacity: 0.25), // GradientBlue
                Color(red: 0.500, green: 0.200, blue: 0.600, opacity: 0.20)  // GradientPurpleLight
            ]
        case .blue:
            return [
                Color(red: 0.1, green: 0.3, blue: 0.8, opacity: 0.25),
                Color(red: 0.2, green: 0.5, blue: 0.9, opacity: 0.25),
                Color(red: 0.3, green: 0.6, blue: 1.0, opacity: 0.20)
            ]
        case .green:
            return [
                Color(red: 0.1, green: 0.6, blue: 0.4, opacity: 0.25),
                Color(red: 0.2, green: 0.7, blue: 0.5, opacity: 0.25),
                Color(red: 0.3, green: 0.8, blue: 0.6, opacity: 0.20)
            ]
        case .yellow:
            return [
                Color(red: 0.9, green: 0.7, blue: 0.2, opacity: 0.25),
                Color(red: 0.95, green: 0.8, blue: 0.3, opacity: 0.25),
                Color(red: 1.0, green: 0.85, blue: 0.4, opacity: 0.20)
            ]
        case .orange:
            return [
                Color(red: 0.9, green: 0.4, blue: 0.1, opacity: 0.25),
                Color(red: 0.95, green: 0.5, blue: 0.2, opacity: 0.25),
                Color(red: 1.0, green: 0.6, blue: 0.3, opacity: 0.20)
            ]
        case .red:
            return [
                Color(red: 0.8, green: 0.1, blue: 0.2, opacity: 0.25),
                Color(red: 0.9, green: 0.2, blue: 0.3, opacity: 0.25),
                Color(red: 1.0, green: 0.3, blue: 0.4, opacity: 0.20)
            ]
        case .macDefault:
            return []
        }
    }
    
    // Preview color for the settings selector circle
    var previewColor: Color {
        switch self {
        case .purple:
            return Color(red: 0.5, green: 0.2, blue: 0.7)
        case .blue:
            return Color(red: 0.2, green: 0.5, blue: 0.9)
        case .green:
            return Color(red: 0.2, green: 0.7, blue: 0.5)
        case .yellow:
            return Color(red: 0.95, green: 0.8, blue: 0.3)
        case .orange:
            return Color(red: 0.95, green: 0.5, blue: 0.2)
        case .red:
            return Color(red: 0.9, green: 0.2, blue: 0.3)
        case .macDefault:
            return Color.gray.opacity(0.3)
        }
    }
    
    // User defaults key for storing selected theme
    static let userDefaultsKey = "ColorTheme"
    
    // Get the current theme from UserDefaults
    static var current: ColorTheme {
        if let themeString = UserDefaults.standard.string(forKey: userDefaultsKey),
           let theme = ColorTheme(rawValue: themeString) {
            return theme
        }
        return .purple // Default theme
    }
    
    // Save theme to UserDefaults
    func save() {
        UserDefaults.standard.set(self.rawValue, forKey: ColorTheme.userDefaultsKey)
    }
}

