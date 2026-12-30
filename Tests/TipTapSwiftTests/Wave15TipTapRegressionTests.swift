import SwiftUI
import Testing
import WebKit
#if canImport(AppKit)
import AppKit
#endif
@testable import TipTapSwift

struct Wave15TipTapRegressionTests {
    #if canImport(AppKit)
    @Test @MainActor func htmlPreviewViewDisablesHitTestingAndFirstResponderOnMacOS() throws {
        let host = NSHostingView(
            rootView: HTMLPreviewView(htmlContent: "<p>Tap me</p>").frame(width: 200, height: 80)
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 80),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        host.layoutSubtreeIfNeeded()

        func findWebView(in view: NSView) -> WKWebView? {
            if let webView = view as? WKWebView { return webView }
            for subview in view.subviews {
                if let found = findWebView(in: subview) { return found }
            }
            return nil
        }

        let webView = try #require(findWebView(in: host))
        #expect(webView.hitTest(NSPoint(x: 100, y: 40)) == nil)
        #expect(webView.acceptsFirstResponder == false)
    }
    #endif

    @Test func autoDetectedLinkTreatsIPv4AsHTTPSNotPhone() {
        #expect("192.168.1.1".autoDetectedLink == "https://192.168.1.1")
        #expect("127.0.0.1/8080".autoDetectedLink == "https://127.0.0.1/8080")
        #expect("555.123.4567".autoDetectedLink == "tel:555.123.4567")
        #expect("123-456-7890".autoDetectedLink == "tel:123-456-7890")
    }

    @Test func strippingHTMLTagsHandlesCommentsEntitiesAndQuotedAngleBrackets() {
        #expect("<!-- secret -->Hello".strippingHTMLTags() == "Hello")
        #expect(
            "<p>Tom &amp; Jerry &lt;3 &quot;hi&quot;&#39;s&nbsp;end &#x2605; &amp;lt;</p>".strippingHTMLTags()
                == "Tom & Jerry <3 \"hi\"'s end ★ &lt;"
        )
        #expect("<a title=\"a > b\" href=\"https://example.com\">Link</a>".strippingHTMLTags() == "Link")
        #expect("No tags here".strippingHTMLTags() == "No tags here")
        #expect("1 < 2 and 3 > 2".strippingHTMLTags() == "1 < 2 and 3 > 2")
    }
}
