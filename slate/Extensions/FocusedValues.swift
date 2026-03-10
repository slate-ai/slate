//
//  FocusedValues.swift
//  slate
//
//  Created by Kuldeep Kapade on 12/9/25.
//

import SwiftUI

// Focused value for BlankTabView context
struct BlankTabViewContext {
    var selectedTabType: Binding<TabType>
}

extension FocusedValues {
    var blankTabContext: BlankTabViewContext? {
        get { self[BlankTabContextKey.self] }
        set { self[BlankTabContextKey.self] = newValue }
    }
}

private struct BlankTabContextKey: FocusedValueKey {
    typealias Value = BlankTabViewContext
}

