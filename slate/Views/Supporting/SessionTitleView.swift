//
//  SessionTitleView.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/10/25.
//

import Foundation
import SwiftUI

struct SessionTitleView: View {
    let session: Session
    let fontSize: CGFloat
    let fontWeight: Font.Weight
    
    init(session: Session, fontSize: CGFloat = 14, fontWeight: Font.Weight = .regular) {
        self.session = session
        self.fontSize = fontSize
        self.fontWeight = fontWeight
    }
    
    var displayTitle: String {
        // If session has a custom name, use it
        if !session.name.isEmpty {
            return session.name
        }
        
        // Otherwise, use the first tab's title or URL
        if let firstTab = session.tabs.first {
            if !firstTab.title.isEmpty && firstTab.title != "Untitled" {
                return firstTab.title
            } else if let url = firstTab.url, !url.isEmpty {
                return url
            }
        }
        
        // Fallback
        return "Untitled"
    }
    
    var body: some View {
        Text(displayTitle)
            .lineLimit(1)
            .font(.system(size: fontSize, weight: fontWeight, design: .rounded))
            .foregroundColor(Color("Primary"))
            .kerning(0.1)
            .allowsTightening(false)
            .truncationMode(.tail)
            .lineSpacing(0.5)
            .onChange(of: session.name) { oldValue, newValue in
                // This will trigger a view update when session name changes
            }
            .onChange(of: session.tabs.first?.title) { oldValue, newValue in
                // This will trigger a view update when first tab title changes
            }
    }
}

#Preview {
    VStack {
        // Session with custom name
        SessionTitleView(session: {
            let session = Session(name: "My Custom Session")
            let tab = Tab(url: "https://www.google.com", type: .web)
            session.tabs.append(tab)
            return session
        }())
        
        // Session without custom name (uses tab title)
        SessionTitleView(session: {
            let session = Session(name: "")
            let tab = Tab(url: "https://www.apple.com", title: "Apple", type: .web)
            session.tabs.append(tab)
            return session
        }())
        
        // Session with ask tab
        SessionTitleView(session: {
            let session = Session(name: "")
            let tab = Tab(initialQuery: "What is AI?", title: "What is AI?", type: .ask)
            session.tabs.append(tab)
            return session
        }())
    }
    .padding()
}
