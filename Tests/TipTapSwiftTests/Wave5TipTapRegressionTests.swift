import Foundation
import JavaScriptCore
import SwiftUI
import Testing
import WebKit
@testable import TipTapSwift

@Test @MainActor func htmlContentViewHardensWebViewConfigurationAndMarkup() {
    var height: CGFloat = 0
    let view = HTMLContentView(htmlContent: "<p>Hello</p>", contentHeight: Binding(get: { height }, set: { height = $0 }))
    let coordinator = view.makeCoordinator()
    let config = HTMLContentView.makeWebViewConfiguration(coordinator: coordinator)
    #expect(config.defaultWebpagePreferences.allowsContentJavaScript == false)

    let script = HTMLContentView.makeHeightReportingUserScript(generation: "gen-1")
    #expect(script.injectionTime == .atDocumentEnd)
    #expect(script.isForMainFrameOnly == true)

    let wrapped = HTMLContentView.wrapHTML("<p>Hello</p>", theme: "dark")
    #expect(wrapped.contains("Content-Security-Policy"))
    #expect(wrapped.contains("script-src 'none'"))
    #expect(!wrapped.contains("<script"))
}

@Test @MainActor func htmlContentViewNavigationPolicyFiltersSchemesAndRedirects() {
    for allowed in ["https://example.com/a", "http://example.com", "mailto:a@b.com", "tel:+1234567890"] {
        let url = URL(string: allowed)!
        let decision = HTMLContentView.navigationPolicy(navigationType: .linkActivated, url: url)
        #expect(decision.policy == .cancel)
        #expect(decision.externalURL == url)
    }

    for blocked in ["javascript:alert(1)", "file:///etc/passwd", "custom://open"] {
        let url = URL(string: blocked)!
        let decision = HTMLContentView.navigationPolicy(navigationType: .linkActivated, url: url)
        #expect(decision.policy == .cancel)
        #expect(decision.externalURL == nil)
    }

    #expect(HTMLContentView.navigationPolicy(navigationType: .other, url: nil).policy == .allow)
    #expect(HTMLContentView.navigationPolicy(navigationType: .other, url: URL(string: "about:blank")).policy == .allow)
    #expect(HTMLContentView.navigationPolicy(navigationType: .other, url: URL(string: "https://evil.example/")).policy == .cancel)
    #expect(HTMLContentView.navigationPolicy(navigationType: .reload, url: URL(string: "about:blank")).policy == .cancel)
    #expect(HTMLContentView.navigationPolicy(navigationType: .formSubmitted, url: URL(string: "https://example.com/")).policy == .cancel)
}

@Test @MainActor func ios15PolyfillRestoresFindLastAndAt() {
    let context = JSContext()!
    context.evaluateScript("delete Array.prototype.findLast; delete Array.prototype.at;")
    #expect(context.evaluateScript("typeof Array.prototype.findLast")?.toString() == "undefined")
    #expect(context.evaluateScript("typeof Array.prototype.at")?.toString() == "undefined")

    context.evaluateScript(RichTextEditorView.ios15CompatibilityPolyfillScript)
    #expect(context.exception == nil)

    #expect(context.evaluateScript("[1, 2, 3, 2, 5].findLast(function(v) { return v === 2; })")?.toInt32() == 2)
    #expect(context.evaluateScript("[1, 2, 3].findLast(function(v, i) { return i === 0; })")?.toInt32() == 1)
    #expect(context.evaluateScript("[1, 2, 3].findLast(function(v) { return v === 9; }) === undefined")?.toBool() == true)
    #expect(context.evaluateScript("[10, 20, 30].at(-1)")?.toInt32() == 30)
    #expect(context.evaluateScript("[10, 20, 30].at(0)")?.toInt32() == 10)
    #expect(context.evaluateScript("[10, 20, 30].at(-4) === undefined")?.toBool() == true)
    #expect(context.evaluateScript("[10, 20, 30].at(3) === undefined")?.toBool() == true)
}
