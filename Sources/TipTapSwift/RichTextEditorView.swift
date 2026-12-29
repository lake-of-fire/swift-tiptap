//
//  RichTextEditorView.swift
//  TipTapSwift
//
//  A SwiftUI view wrapping WKWebView with a full TipTap WYSIWYG editor.
//  Communicates bidirectionally with the TipTap JS bundle via WKScriptMessageHandler.
//

import SwiftUI
import WebKit
import Foundation

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public enum RichTextEditorFailure: LocalizedError, Equatable, Sendable {
    case editorResourceUnavailable
    case initializationFailed

    public var errorDescription: String? {
        switch self {
        case .editorResourceUnavailable: return "The rich text editor could not be loaded."
        case .initializationFailed: return "The rich text editor could not open this content."
        }
    }
}

/// A WYSIWYG rich text editor powered by TipTap, rendered inside a WKWebView.
///
/// Use this view when you need full rich text editing.
/// Content is stored as HTML.
///
/// ```swift
/// @State private var html = ""
/// @State private var context = EditorContext()
///
/// RichTextEditorView(htmlContent: $html, editorContext: context)
/// ```
@MainActor
public struct RichTextEditorView {
    @Binding var htmlContent: String
    var documentID: AnyHashable?
    var placeholder: String?
    var editorContext: EditorContext?
    var onEditorFailure: ((RichTextEditorFailure) -> Void)?
    internal static let ios15CompatibilityPolyfillScript = """
        if (!Array.prototype.findLast) {
          Object.defineProperty(Array.prototype, 'findLast', {
            configurable: true,
            writable: true,
            value: function(predicate, thisArg) {
              if (this == null) throw new TypeError('Array.prototype.findLast called on null or undefined');
              if (typeof predicate !== 'function') throw new TypeError('predicate must be a function');
              var list = Object(this);
              var length = list.length >>> 0;
              for (var i = length - 1; i >= 0; i--) {
                var value = list[i];
                if (predicate.call(thisArg, value, i, list)) return value;
              }
              return undefined;
            }
          });
        }
        if (!Array.prototype.at) {
          Object.defineProperty(Array.prototype, 'at', {
            configurable: true,
            writable: true,
            value: function(index) {
              if (this == null) throw new TypeError('Array.prototype.at called on null or undefined');
              var list = Object(this);
              var length = list.length >>> 0;
              var n = Math.trunc(Number(index)) || 0;
              if (n < 0) n += length;
              if (n < 0 || n >= length) return undefined;
              return list[n];
            }
          });
        }
        """

    var onEditorReady: (() -> Void)?

    @Environment(\.colorScheme) private var colorScheme

    /// Creates a rich text editor.
    /// - Parameters:
    ///   - htmlContent: Bidirectional binding to the HTML content string.
    ///     Assigning a new value loads a new baseline and clears undo/redo history.
    ///     Its getter and setter must capture a stable document or ID, rather
    ///     than redirecting through a selection that can change before a view update.
    ///   - documentID: Stable identity of the document being edited. Change this
    ///     when switching documents, including documents with identical HTML.
    ///   - placeholder: Placeholder text shown when the editor is empty.
    ///   - editorContext: Optional context for driving formatting from native controls.
    ///   - onEditorFailure: Called when the current page or its content cannot be loaded.
    ///   - onEditorReady: Called after each page has initialized, including recovery
    ///     after WebKit reloads or its content process terminates.
    ///     Editing and context commands remain disabled until initialization completes.
    public init(
        htmlContent: Binding<String>,
        documentID: AnyHashable? = nil,
        placeholder: String? = nil,
        editorContext: EditorContext? = nil,
        onEditorFailure: ((RichTextEditorFailure) -> Void)? = nil,
        onEditorReady: (() -> Void)? = nil
    ) {
        self._htmlContent = htmlContent
        self.documentID = documentID
        self.placeholder = placeholder
        self.editorContext = editorContext
        self.onEditorFailure = onEditorFailure
        self.onEditorReady = onEditorReady
    }

    @MainActor
    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    @MainActor
    private func configureWebView(_ webView: WKWebView, coordinator: Coordinator) {
        #if canImport(UIKit)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = true
        webView.scrollView.bounces = true
        #elseif canImport(AppKit)
        webView.setValue(false, forKey: "drawsBackground")
        #endif

        webView.navigationDelegate = coordinator
        coordinator.webView = webView

        #if canImport(UIKit)
        editorContext?.bind(to: webView, contentGeneration: nil)

        if let editorContext {
            let accessoryView = FormattingAccessoryView(context: editorContext)
            coordinator.accessoryView = accessoryView
            Self.installInputAccessoryView(coordinator, on: webView)
        }
        #else
        editorContext?.bind(to: webView, contentGeneration: nil)
        #endif

        coordinator.loadEditor(in: webView)
    }

    @MainActor
    private func applyContentIfNeeded(in webView: WKWebView, coordinator: Coordinator) {
        let documentChanged = coordinator.parent.documentID != documentID
        let contextChanged = coordinator.parent.editorContext !== editorContext
        if contextChanged {
            coordinator.parent.editorContext?.unbind(from: webView)
            editorContext?.bind(
                to: webView, contentGeneration: coordinator.isEditorReady ? coordinator.contentGeneration : nil
            )
            #if canImport(UIKit)
            coordinator.accessoryView = editorContext.map { FormattingAccessoryView(context: $0) }
            Self.installInputAccessoryView(coordinator, on: webView)
            #endif
        }
        coordinator.parent = self
        let theme = colorScheme == .dark ? "dark" : "light"
        if coordinator.currentTheme != theme {
            coordinator.currentTheme = theme
            webView.evaluateJavaScript("window.setTheme('\(theme)')") { _, _ in }
        }

        if coordinator.isEditorReady {
            coordinator.replaceContentIfNeeded(htmlContent, force: documentChanged || contextChanged)
        }
    }

    // MARK: - Helpers

    /// Source ownership compares encoded bytes, not Swift's canonical Unicode equality.
    /// Canonically equivalent text can have different UTF-16 offsets and digests.
    static func hasIdenticalHTMLBytes(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.elementsEqual(rhs.utf8)
    }

    static func escapeForJS(_ string: String) -> String {
        string
            .replacingOccurrences(of: "\\", with: "\\\\", options: .literal)
            .replacingOccurrences(of: "'", with: "\\'", options: .literal)
            .replacingOccurrences(of: "\n", with: "\\n", options: .literal)
            .replacingOccurrences(of: "\r", with: "\\r", options: .literal)
            .replacingOccurrences(of: "\u{2028}", with: "\\u2028", options: .literal)
            .replacingOccurrences(of: "\u{2029}", with: "\\u2029", options: .literal)
    }

    // MARK: - Input Accessory View Installation

    #if canImport(UIKit)
    /// Replaces WKWebView's default input accessory view by dynamically subclassing WKContentView.
    /// This is the standard approach used by production rich text editors on iOS.
    @MainActor
    private static func installInputAccessoryView(_ coordinator: Coordinator, on webView: WKWebView) {
        guard let contentView = webView.scrollView.subviews.first(where: {
            let name = NSStringFromClass(type(of: $0))
            return name.hasPrefix("WKContent") || name.hasPrefix("_TipTapContent_")
        }) else { return }

        let contentViewClass: AnyClass = type(of: contentView)
        let customClassName = "_TipTapContent_\(UInt(bitPattern: ObjectIdentifier(contentView)))"

        let selector = #selector(getter: UIResponder.inputAccessoryView)
        guard let method = class_getInstanceMethod(UIResponder.self, selector) else { return }
        let typeEncoding = method_getTypeEncoding(method)
        let block: @convention(block) (AnyObject) -> UIView? = { [weak coordinator] _ in
            MainActor.assumeIsolated { coordinator?.accessoryView }
        }
        let customClass: AnyClass
        if let existingClass = objc_lookUpClass(customClassName) {
            customClass = existingClass
            // Class names can survive a deallocated content view whose address
            // is reused. Refresh the weak coordinator as well as the accessory.
            let imp = imp_implementationWithBlock(block)
            if let previous = class_replaceMethod(customClass, selector, imp, typeEncoding) {
                imp_removeBlock(previous)
            }
        } else {
            guard let newClass = objc_allocateClassPair(contentViewClass, customClassName, 0) else { return }
            let imp = imp_implementationWithBlock(block)
            class_addMethod(newClass, selector, imp, typeEncoding)
            objc_registerClassPair(newClass)
            customClass = newClass
        }

        object_setClass(contentView, customClass)
        contentView.reloadInputViews()
    }
    #endif

    @MainActor
    public final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, @unchecked Sendable {
        var parent: RichTextEditorView
        var webView: WKWebView?
        #if canImport(UIKit)
        var accessoryView: FormattingAccessoryView?
        #endif
        var lastContentFromJS: String = ""
        var isEditorReady = false
        var currentTheme: String?
        private enum Initialization {
            case idle
            case loading
            case enabling(latestEdit: String?)
        }
        private var initialization = Initialization.idle
        private var acceptsEditorReadiness = false
        private var activeNavigation: WKNavigation?
        private(set) var editorResourceURL: URL?
        let bridgeGeneration = UUID().uuidString
        private var editorPageGeneration: String?
        private(set) var contentGeneration = UUID().uuidString
        private var pendingContent: String?

        init(_ parent: RichTextEditorView) {
            self.parent = parent
        }

        func loadEditor(in webView: WKWebView, resourceURL: URL? = Bundle.module.url(
            forResource: "tiptap-editor", withExtension: "html", subdirectory: "RichTextEditor"
        )) {
            guard self.webView === webView else { return }
            editorResourceURL = resourceURL
            guard let resourceURL, let navigation = webView.loadFileURL(
                resourceURL, allowingReadAccessTo: resourceURL.deletingLastPathComponent()
            ) else {
                // makeUIView/makeNSView may still be updating SwiftUI.
                let generation = contentGeneration
                Task { @MainActor [weak self, weak webView] in
                    guard let self, let webView, self.webView === webView,
                          self.contentGeneration == generation else { return }
                    self.reportFailure(.editorResourceUnavailable, in: webView)
                }
                return
            }
            activeNavigation = navigation
        }

        private func reportFailure(_ failure: RichTextEditorFailure, in webView: WKWebView) {
            retireEditorPage(in: webView)
            parent.onEditorFailure?(failure)
        }

        public func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            guard let webView, message.webView === webView, message.frameInfo.isMainFrame else { return }
            switch message.name {
            case "contentChanged":
                // Native loads publish normalization through their completion.
                // Only edits arrive here, potentially while a load is in flight.
                guard let payload = message.body as? [String: Any],
                      payload["bridgeGeneration"] as? String == bridgeGeneration,
                      payload["contentGeneration"] as? String == contentGeneration,
                      let html = payload["html"] as? String else { return }
                if case .enabling = initialization {
                    // Input can start before WebKit returns the enablement result.
                    // Each edit is a full snapshot. Publish it after the baseline.
                    initialization = .enabling(latestEdit: html)
                } else if isEditorReady {
                    receiveEdit(html)
                }

            case "editorReady":
                guard acceptsEditorReadiness, !isEditorReady, case .idle = initialization,
                      let payload = message.body as? [String: Any],
                      payload["bridgeGeneration"] as? String == bridgeGeneration,
                      let pageGeneration = payload["pageGeneration"] as? String else { return }
                initializeEditor(pageGeneration: pageGeneration)

            case "editorHeightChanged":
                break

            default:
                break
            }
        }

        private func receiveEdit(_ html: String) {
            // A binding can change before SwiftUI delivers its next
            // representable update. Adopt that native target first,
            // instead of overwriting it with an already queued edit.
            guard RichTextEditorView.hasIdenticalHTMLBytes(parent.htmlContent, pendingContent ?? lastContentFromJS) else {
                replaceContentIfNeeded(parent.htmlContent, force: false)
                return
            }
            pendingContent = nil
            lastContentFromJS = html
            parent.htmlContent = html
        }

        func replaceContentIfNeeded(_ content: String, force: Bool) {
            // Compare with the pending native target too: A → B → A must retire
            // B even when A still equals the last delivered JavaScript value.
            guard let webView, let pageGeneration = editorPageGeneration,
                  force || !RichTextEditorView.hasIdenticalHTMLBytes(content, pendingContent ?? lastContentFromJS) else { return }
            let generation = beginContentReplacement(content, in: webView)
            let escaped = RichTextEditorView.escapeForJS(content)
            let escapedPage = RichTextEditorView.escapeForJS(pageGeneration)
            let script = """
                (() => {
                    if (!window.isEditorPageGeneration?.('\(escapedPage)')) return null
                    window.loadContent('\(escaped)', '\(generation)')
                    return window.getContent()
                })()
                """
            webView.evaluateJavaScript(script) { [weak self, weak webView] result, error in
                guard let self, let webView, self.webView === webView,
                      self.contentGeneration == generation else { return }
                // Loading is silent. Publish normalization only while its binding remains
                // current; a later native value or user edit owns its own result.
                guard self.pendingContent != nil else { return }
                guard RichTextEditorView.hasIdenticalHTMLBytes(self.parent.htmlContent, content) else {
                    self.replaceContentIfNeeded(self.parent.htmlContent, force: false)
                    return
                }
                guard error == nil, let html = result as? String else {
                    self.reportFailure(.initializationFailed, in: webView)
                    return
                }
                self.pendingContent = nil
                self.lastContentFromJS = html
                if !RichTextEditorView.hasIdenticalHTMLBytes(self.parent.htmlContent, html) { self.parent.htmlContent = html }
            }
        }

        private func beginContentReplacement(_ content: String, in webView: WKWebView) -> String {
            // Retire queued edits before submitting the asynchronous replacement.
            contentGeneration = UUID().uuidString
            pendingContent = content
            if isEditorReady {
                parent.editorContext?.bind(to: webView, contentGeneration: contentGeneration)
            }
            return contentGeneration
        }

        private func initializeEditor(pageGeneration: String) {
            guard let webView else { return }
            initialization = .loading
            editorPageGeneration = pageGeneration
            let theme = parent.colorScheme == .dark ? "dark" : "light"
            currentTheme = theme
            let content = parent.htmlContent
            let documentID = parent.documentID
            let editorContext = parent.editorContext
            let generation = beginContentReplacement(content, in: webView)
            let escaped = RichTextEditorView.escapeForJS(content)
            let escapedPage = RichTextEditorView.escapeForJS(pageGeneration)
            let script = """
                (() => {
                    if (!window.isEditorPageGeneration('\(escapedPage)')) return { retired: true }
                    // Retrying initialization on the same page can reuse an enabled editor.
                    if (document.querySelector('#editor .ProseMirror')?.isContentEditable) window.setEditable(false)
                    window.setTheme('\(theme)')
                    window.loadContent('\(escaped)', '\(generation)')
                    return window.getContent()
                })()
                """
            webView.evaluateJavaScript(script) { [weak self, weak webView] result, error in
                guard let self, let webView, self.webView === webView,
                      self.contentGeneration == generation else { return }
                self.pendingContent = nil
                if (result as? [String: Bool])?["retired"] == true {
                    // A retired page's readiness can arrive after navigation.
                    // Ask the current page to announce itself again if its
                    // original announcement raced this stale initialization.
                    self.initialization = .idle
                    self.editorPageGeneration = nil
                    self.requestEditorReady(in: webView)
                    return
                }
                // The binding may change while WebKit initializes. Never replace its
                // newer value with the normalization of the previous content.
                guard self.parent.documentID == documentID,
                      self.parent.editorContext === editorContext,
                      RichTextEditorView.hasIdenticalHTMLBytes(self.parent.htmlContent, content) else {
                    self.initializeEditor(pageGeneration: pageGeneration)
                    return
                }
                guard error == nil, let html = result as? String else {
                    self.reportFailure(.initializationFailed, in: webView)
                    return
                }
                self.enableEditing(in: webView, pageGeneration: pageGeneration, content: content, normalizedHTML: html)
            }
        }

        private func enableEditing(
            in webView: WKWebView, pageGeneration: String, content: String, normalizedHTML: String
        ) {
            let generation = contentGeneration
            let documentID = parent.documentID
            let editorContext = parent.editorContext
            let escapedPage = RichTextEditorView.escapeForJS(pageGeneration)
            initialization = .enabling(latestEdit: nil)
            // The bundled setter returns undefined. Verify the actual editor
            // before publishing normalization or opening the command channel.
            webView.evaluateJavaScript("""
                (() => {
                    if (!window.isEditorPageGeneration('\(escapedPage)') ||
                        !window.isEditorContentGeneration('\(generation)')) return false
                    window.setEditable(true)
                    return document.querySelector('#editor .ProseMirror')?.isContentEditable === true
                })()
                """) { [weak self, weak webView] result, error in
                guard let self, let webView, self.webView === webView,
                      self.contentGeneration == generation,
                      case let .enabling(latestEdit) = self.initialization else { return }
                guard self.parent.documentID == documentID,
                      self.parent.editorContext === editorContext,
                      RichTextEditorView.hasIdenticalHTMLBytes(self.parent.htmlContent, content) else {
                    self.initializeEditor(pageGeneration: pageGeneration)
                    return
                }
                guard error == nil, result as? Bool == true else {
                    self.reportFailure(.initializationFailed, in: webView)
                    return
                }
                self.lastContentFromJS = normalizedHTML
                self.parent.htmlContent = normalizedHTML
                guard self.webView === webView, self.contentGeneration == generation else { return }
                self.initialization = .idle
                self.parent.editorContext?.bind(to: webView, contentGeneration: generation)
                self.isEditorReady = true
                self.parent.onEditorReady?()
                guard let latestEdit, self.webView === webView, self.contentGeneration == generation else { return }
                self.receiveEdit(latestEdit)
            }
        }

        func installBridge(in controller: WKUserContentController) {
            var source = RichTextEditorView.ios15CompatibilityPolyfillScript
            source += "\nwindow.__tipTapBridgeGeneration = '\(bridgeGeneration)';"
            if let placeholder = parent.placeholder {
                source += "\nwindow.__tipTapPlaceholder = '\(RichTextEditorView.escapeForJS(placeholder))';"
            }
            controller.addUserScript(WKUserScript(
                source: source,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            ))
        }

        private func retireEditorPage(in webView: WKWebView) {
            acceptsEditorReadiness = false
            activeNavigation = nil
            isEditorReady = false
            initialization = .idle
            editorPageGeneration = nil
            contentGeneration = UUID().uuidString
            pendingContent = nil
            currentTheme = nil
            parent.editorContext?.bind(to: webView, contentGeneration: nil)
        }

        public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            guard self.webView === webView else { return }
            retireEditorPage(in: webView)
            activeNavigation = navigation
        }

        private func resumeEditorPage(in webView: WKWebView, navigation: WKNavigation?) {
            guard self.webView === webView, let navigation, activeNavigation === navigation else { return }
            activeNavigation = nil
            acceptsEditorReadiness = true
            // Old JavaScript can remain executable during provisional loading.
            // Wait for navigation to finish before accepting any page's readiness,
            // then request a fresh announcement in case onCreate ran earlier.
            requestEditorReady(in: webView)
        }

        private func requestEditorReady(in webView: WKWebView) {
            let generation = contentGeneration
            // The bundle may be missing or the constructor may have thrown.
            // In the latter case requestEditorReady exists but silently does nothing.
            webView.evaluateJavaScript("""
                window.requestEditorReady()
                Boolean(document.querySelector('#editor [contenteditable]'))
                """) { [weak self, weak webView] result, error in
                    guard let self, let webView, self.webView === webView,
                          self.contentGeneration == generation, self.acceptsEditorReadiness else { return }
                    if error != nil || result as? Bool != true {
                        self.reportFailure(.initializationFailed, in: webView)
                    }
                }
        }

        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            resumeEditorPage(in: webView, navigation: navigation)
        }

        public func webView(
            _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error
        ) {
            // A failed provisional navigation may leave the previous document
            // alive. Reinitialize that page from the latest native binding.
            resumeEditorPage(in: webView, navigation: navigation)
        }

        public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            resumeEditorPage(in: webView, navigation: navigation)
        }

        public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            guard self.webView === webView else { return }
            // Keep the latest native binding; JavaScript history died with the
            // page. Reload the bundled editor even if the first load never committed.
            retireEditorPage(in: webView)
            loadEditor(in: webView)
        }

        @MainActor
        public func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            decisionHandler(
                RichTextEditorView.navigationPolicy(
                    navigationType: navigationAction.navigationType,
                    url: navigationAction.request.url,
                    allowedFileURL: editorResourceURL
                )
            )
        }
    }

    internal static func navigationPolicy(
        navigationType: WKNavigationType,
        url: URL?,
        allowedFileURL: URL?
    ) -> WKNavigationActionPolicy {
        guard navigationType == .other else { return .cancel }
        guard let url else { return .allow }
        if url.absoluteString == "about:blank" { return .allow }
        if let allowedFileURL, url.isFileURL,
           url.standardizedFileURL == allowedFileURL.standardizedFileURL {
            return .allow
        }
        return .cancel
    }
}

#if canImport(UIKit)
extension RichTextEditorView: UIViewRepresentable {
    public func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let contentController = WKUserContentController()

        contentController.add(context.coordinator, name: "contentChanged")
        contentController.add(context.coordinator, name: "editorReady")
        contentController.add(context.coordinator, name: "editorHeightChanged")
        context.coordinator.installBridge(in: contentController)

        config.userContentController = contentController

        let webView = WKWebView(frame: .zero, configuration: config)
        configureWebView(webView, coordinator: context.coordinator)
        return webView
    }

    public func updateUIView(_ webView: WKWebView, context: Context) {
        applyContentIfNeeded(in: webView, coordinator: context.coordinator)
    }

    public static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "contentChanged")
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "editorReady")
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "editorHeightChanged")
        coordinator.parent.editorContext?.unbind(from: webView)
        coordinator.webView = nil
        coordinator.accessoryView = nil
    }
}

#elseif canImport(AppKit)
extension RichTextEditorView: NSViewRepresentable {
    public func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let contentController = WKUserContentController()

        contentController.add(context.coordinator, name: "contentChanged")
        contentController.add(context.coordinator, name: "editorReady")
        contentController.add(context.coordinator, name: "editorHeightChanged")
        context.coordinator.installBridge(in: contentController)

        config.userContentController = contentController

        let webView = WKWebView(frame: .zero, configuration: config)
        configureWebView(webView, coordinator: context.coordinator)
        return webView
    }

    public func updateNSView(_ webView: WKWebView, context: Context) {
        applyContentIfNeeded(in: webView, coordinator: context.coordinator)
    }

    public static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "contentChanged")
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "editorReady")
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "editorHeightChanged")
        coordinator.parent.editorContext?.unbind(from: webView)
        coordinator.webView = nil
    }
}
#endif
