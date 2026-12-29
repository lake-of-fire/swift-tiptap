import Foundation
import Testing
import WebKit
@testable import TipTapSwift

struct Wave7TipTapRegressionTests {
    // T2: HTMLPreviewView restricts navigation via WKNavigationDelegate
    @Test @MainActor func htmlPreviewNavigationPolicyBlocksExternalAndLinkNavigations() {
        #expect(HTMLPreviewView.navigationPolicy(navigationType: .other, url: nil) == .allow)
        #expect(HTMLPreviewView.navigationPolicy(navigationType: .other, url: URL(string: "about:blank")) == .allow)
        #expect(HTMLPreviewView.navigationPolicy(navigationType: .other, url: URL(string: "https://evil.example/")) == .cancel)
        #expect(HTMLPreviewView.navigationPolicy(navigationType: .other, url: URL(string: "file:///etc/hosts")) == .cancel)
        #expect(HTMLPreviewView.navigationPolicy(navigationType: .linkActivated, url: URL(string: "https://evil.example/")) == .cancel)
        #expect(HTMLPreviewView.navigationPolicy(navigationType: .linkActivated, url: URL(string: "file:///etc/hosts")) == .cancel)
        #expect(HTMLPreviewView.navigationPolicy(navigationType: .reload, url: URL(string: "about:blank")) == .cancel)
        #expect(HTMLPreviewView.navigationPolicy(navigationType: .formSubmitted, url: URL(string: "https://evil.example/")) == .cancel)
    }

    // T3: RichTextEditorView allows only .other to nil, about:blank, or the active editor file URL
    @Test @MainActor func richTextEditorNavigationPolicyRestrictsFileAndExternalNavigations() {
        let editorURL = URL(fileURLWithPath: "/tmp/RichTextEditor/tiptap-editor.html")
        #expect(RichTextEditorView.navigationPolicy(navigationType: .other, url: nil, allowedFileURL: editorURL) == .allow)
        #expect(RichTextEditorView.navigationPolicy(navigationType: .other, url: URL(string: "about:blank"), allowedFileURL: editorURL) == .allow)
        #expect(RichTextEditorView.navigationPolicy(navigationType: .other, url: editorURL, allowedFileURL: editorURL) == .allow)
        #expect(RichTextEditorView.navigationPolicy(navigationType: .linkActivated, url: URL(string: "file:///etc/hosts"), allowedFileURL: editorURL) == .cancel)
        #expect(RichTextEditorView.navigationPolicy(navigationType: .other, url: URL(string: "file:///etc/hosts"), allowedFileURL: editorURL) == .cancel)
        #expect(RichTextEditorView.navigationPolicy(navigationType: .other, url: URL(string: "https://evil.example/"), allowedFileURL: editorURL) == .cancel)
        #expect(RichTextEditorView.navigationPolicy(navigationType: .linkActivated, url: URL(string: "https://example.com"), allowedFileURL: editorURL) == .cancel)
        #expect(RichTextEditorView.navigationPolicy(navigationType: .formSubmitted, url: editorURL, allowedFileURL: editorURL) == .cancel)
    }

    // T4: autoDetectedLink checks leading scheme and strict email syntax; strippingHTMLTags keeps literal `<`/`>`
    @Test func autoDetectedLinkAndStrippingHTMLTagsHandleEdgeCases() {
        #expect("example.com/redirect?next=https://other.com".autoDetectedLink == "https://example.com/redirect?next=https://other.com")
        #expect("medium.com/@author.name".autoDetectedLink == "https://medium.com/@author.name")
        #expect("example.com/contact?email=a@b.com".autoDetectedLink == "https://example.com/contact?email=a@b.com")
        #expect("@author.name".autoDetectedLink == "https://@author.name")
        #expect("MAILTO:User@Example.com".autoDetectedLink == "MAILTO:User@Example.com")
        #expect("TEL:+1234567890".autoDetectedLink == "TEL:+1234567890")
        #expect("<p>1 < 2 and 3 > 2</p>".strippingHTMLTags() == "1 < 2 and 3 > 2")
        #expect("<p>Hello <!-- comment --> world</p>".strippingHTMLTags() == "Hello world")
    }
}
