//
//  CustomMarkdownTheme.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/26/25.
//

import SwiftUI
import MarkdownUI

// For now, we'll use the built-in themes that are definitely available
// We can add custom theming later once we confirm the API

// MARK: - Extension to make it easier to use
extension Markdown {
    func customTheme() -> some View {
        // Use the built-in GitHub theme for now
        self.markdownTheme(.gitHub)
    }
} 