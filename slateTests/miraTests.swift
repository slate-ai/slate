//
//  slateTests.swift
//  slateTests
//
//  Created by Kuldeep Kapade on 6/9/25.
//

import Testing
import Foundation
import XCTest
@testable import slate

final class slateTests: XCTestCase {

    @Test func testMessageCreation() async throws {
        let message = Message(role: "user", content: "Hello")
        
        #expect(message.role == "user")
        #expect(message.content == "Hello")
    }
    
    @Test func testStreamingRequestCreation() async throws {
        let messages = [Message(role: "user", content: "Test message")]
        let request = StreamingRequest(messages: messages, type: "ask", delayMs: 50)
        
        #expect(request.messages.count == 1)
        #expect(request.messages[0].role == "user")
        #expect(request.messages[0].content == "Test message")
        #expect(request.type == "ask")
        #expect(request.delayMs == 50)
    }
    
    @Test func testAlternativeStreamingResponseTextProperty() async throws {
        let responseWithContent = AlternativeStreamingResponse(content: "content text", delta: nil, message: nil)
        #expect(responseWithContent.text == "content text")
        
        let responseWithDelta = AlternativeStreamingResponse(content: nil, delta: "delta text", message: nil)
        #expect(responseWithDelta.text == "delta text")
        
        let responseWithMessage = AlternativeStreamingResponse(content: nil, delta: nil, message: "message text")
        #expect(responseWithMessage.text == "message text")
        
        let responseWithAll = AlternativeStreamingResponse(content: "content", delta: "delta", message: "message")
        #expect(responseWithAll.text == "content")
        
        let responseWithNone = AlternativeStreamingResponse(content: nil, delta: nil, message: nil)
        #expect(responseWithNone.text == "")
    }
    
    @Test func testTabTypeDisplayName() async throws {
        #expect(TabType.web.displayName == "Web")
        #expect(TabType.ask.displayName == "Ask")
        #expect(TabType.auto.displayName == "Auto")
        #expect(TabType.shopping.displayName == "Shopping")
        #expect(TabType.research.displayName == "Research")
        #expect(TabType.image.displayName == "Image")
        #expect(TabType.search.displayName == "Search")
    }
    
    @Test func testTabTypeInstance() async throws {
        let autoTab = TabType.auto.instance
        #expect(autoTab.title == "Auto")
        #expect(autoTab.icon == "sparkles")
        #expect(autoTab.hidden == false)
        
        let webTab = TabType.web.instance
        #expect(webTab.title == "Web")
        #expect(webTab.icon == "globe.americas.fill")
        #expect(webTab.hidden == true)
    }
    
    @Test func testAnyCodableWithDifferentTypes() async throws {
        let stringValue = AnyCodable("test string")
        let intValue = AnyCodable(42)
        let boolValue = AnyCodable(true)
        let doubleValue = AnyCodable(3.14)
        
        #expect(stringValue.value as! String == "test string")
        #expect(intValue.value as! Int == 42)
        #expect(boolValue.value as! Bool == true)
        #expect(doubleValue.value as! Double == 3.14)
    }

}
