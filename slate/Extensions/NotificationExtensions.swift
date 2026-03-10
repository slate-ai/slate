//
//  NotificationExtensions.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/26/25.
//

import Foundation

extension Notification.Name {
    static let showFindBar = Notification.Name("showFindBar")
    static let findNext = Notification.Name("findNext")
    static let findPrevious = Notification.Name("findPrevious")
    static let zoomIn = Notification.Name("zoomIn")
    static let zoomOut = Notification.Name("zoomOut")
    static let zoomReset = Notification.Name("zoomReset")
    static let refreshWebView = Notification.Name("refreshWebView")
    static let goBackWebView = Notification.Name("goBackWebView")
    static let goForwardWebView = Notification.Name("goForwardWebView")
}
