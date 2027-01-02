import Testing
@testable import TipTapSwift

@MainActor
@Test func htmlSourceIdentityUsesExactUTF8RatherThanCanonicalEquality() {
    let composed = "<p>\u{304C}</p>"
    let decomposed = "<p>\u{304B}\u{3099}</p>"
    #expect(composed == decomposed)
    #expect(composed.utf16.count != decomposed.utf16.count)
    #expect(!RichTextEditorView.hasIdenticalHTMLBytes(composed, decomposed))
    #expect(RichTextEditorView.hasIdenticalHTMLBytes(composed, composed))
}


@MainActor
@Test func canonicalEquivalentDraftEditCommitsItsExactBytes() {
    let original = "<p>\u{304C}</p>"
    let edited = "<p>\u{304B}\u{3099}</p>"
    let store = RichTextEditorSheetDraftStore(htmlContent: original)
    store.syncFromEditor(original)
    store.beginTrackingEdits()
    store.syncFromEditor(edited)

    #expect(store.hasEdits)
    #expect(store.commit().utf8.elementsEqual(edited.utf8))
    #expect(!store.commit().utf8.elementsEqual(original.utf8))

    store.syncFromEditor(original)
    #expect(!store.hasEdits)
    #expect(store.commit().utf8.elementsEqual(original.utf8))
}

@MainActor
@Test func initialCanonicalNormalizationStillPreservesOriginalSourceOnCommit() {
    let original = "<p>\u{304C}</p>"
    let normalized = "<p>\u{304B}\u{3099}</p>"
    let store = RichTextEditorSheetDraftStore(htmlContent: original)
    store.syncFromEditor(normalized)
    store.beginTrackingEdits()

    #expect(!store.hasEdits)
    #expect(store.commit().utf8.elementsEqual(original.utf8))
}

@MainActor
@Test func draftStoreStartsWithOriginalHTML() {
    let original = "<p>Start</p>"
    let store = RichTextEditorSheetDraftStore(htmlContent: original)

    #expect(store.originalHTMLContent == original)
    #expect(store.draftHTMLContent == original)
    #expect(store.hasEdits == false)
}

@MainActor
@Test func cancelRestoresOriginalHTMLAfterEdits() {
    let original = "<p>Original</p>"
    let store = RichTextEditorSheetDraftStore(htmlContent: original)

    store.draftHTMLContent = "<p>Edited</p>"
    store.cancel()

    #expect(store.draftHTMLContent == original)
    #expect(store.originalHTMLContent == original)
    #expect(store.hasEdits == false)
}

@MainActor
@Test func commitReturnsLatestDraftWithoutChangingOriginal() {
    let original = "<p>Original</p>"
    let store = RichTextEditorSheetDraftStore(htmlContent: original)

    store.beginTrackingEditsForTests()
    store.draftHTMLContent = "<p>First edit</p>"
    store.draftHTMLContent = "<p>Final edit</p>"

    let committed = store.commit()

    #expect(committed == "<p>Final edit</p>")
    #expect(store.originalHTMLContent == original)
    #expect(store.draftHTMLContent == "<p>Final edit</p>")
    #expect(store.hasEdits == true)
}

@MainActor
@Test func resolvedCommittedTitleTrimsAndRejectsBlankTitles() {
    #expect(
        RichTextEditorSheet.resolvedCommittedTitle(
            draftTitle: "  Renamed Title  ",
            fallbackTitle: "Original Title"
        ) == "Renamed Title"
    )
    #expect(
        RichTextEditorSheet.resolvedCommittedTitle(
            draftTitle: "",
            fallbackTitle: "Original Title"
        ) == "Original Title"
    )
    #expect(
        RichTextEditorSheet.resolvedCommittedTitle(
            draftTitle: "   \n\t  ",
            fallbackTitle: "  Original Title  "
        ) == "Original Title"
    )
}

@MainActor
@Test func whitespacePaddedOriginalTitleDoesNotMarkHasTitleEdits() {
    #expect(
        RichTextEditorSheet.hasTitleEdits(
            draftTitle: "  Original Title  ",
            originalTitle: "  Original Title  "
        ) == false
    )
    #expect(
        RichTextEditorSheet.hasTitleEdits(
            draftTitle: "Original Title",
            originalTitle: "  Original Title  "
        ) == false
    )
    #expect(
        RichTextEditorSheet.hasTitleEdits(
            draftTitle: "   \n\t  ",
            originalTitle: "  Original Title  "
        ) == false
    )
    #expect(
        RichTextEditorSheet.hasTitleEdits(
            draftTitle: "  Renamed Title  ",
            originalTitle: "  Original Title  "
        ) == true
    )
}

@MainActor
@Test func escapeForJSEscapesLineAndParagraphSeparatorsAndQuotesLiterally() {
    let raw = "a\\b'c\nd\re\u{2028}f\u{2029}g"
    let escaped = RichTextEditorView.escapeForJS(raw)
    #expect(escaped == "a\\\\b\\'c\\nd\\re\\u2028f\\u2029g")
}

@MainActor
@Test func commitCanNormalizeEditorBoilerplateHTMLForPlainTextFields() {
    let store = RichTextEditorSheetDraftStore(htmlContent: "plain definition")

    store.syncFromEditor("<p>plain definition</p>")

    let committed = store.commit(normalizingWith: { html in
        html == "<p>plain definition</p>" ? "plain definition" : html
    })

    #expect(committed == "plain definition")
    #expect(store.draftHTMLContent == "<p>plain definition</p>")
}

@MainActor
@Test func firstEditorSyncBecomesBaselineWithoutCountingAsAnEdit() {
    let source = "<ruby>漢<rt>かん</rt></ruby>"
    let normalized = "<p><ruby>漢<rt>かん</rt></ruby></p>"
    let store = RichTextEditorSheetDraftStore(htmlContent: source)

    store.syncFromEditor(normalized)

    #expect(store.originalHTMLContent == source)
    #expect(store.draftHTMLContent == normalized)
    #expect(store.hasEdits == false)
}

@MainActor
@Test func unchangedBodyCommitsExactSourceAfterEditorNormalization() {
    let source = "<ruby>漢<rt>かん</rt></ruby>"
    let store = RichTextEditorSheetDraftStore(htmlContent: source)

    store.syncFromEditor("<p><ruby>漢<rt>かん</rt></ruby></p>")
    store.beginTrackingEdits()

    #expect(store.hasEdits == false)
    #expect(store.commit() == source)
}

@MainActor
@Test func cancelRestoresExactSourceAndClearsNormalizedDraftEdit() {
    let source = "<ruby>漢<rt>かん</rt></ruby>"
    let store = RichTextEditorSheetDraftStore(htmlContent: source)

    store.syncFromEditor("<p><ruby>漢<rt>かん</rt></ruby></p>")
    store.beginTrackingEdits()
    store.syncFromEditor("<p><ruby>漢<rt>かん</rt></ruby>語</p>")
    #expect(store.hasEdits)

    store.cancel()

    #expect(store.draftHTMLContent == source)
    #expect(store.commit() == source)
    #expect(store.hasEdits == false)
}

@MainActor
@Test func subsequentEditorSyncsStillCountAsEdits() {
    let store = RichTextEditorSheetDraftStore(htmlContent: "")

    store.syncFromEditor("<p></p>")
    store.beginTrackingEditsForTests()
    store.syncFromEditor("<p>Hello</p>")

    #expect(store.originalHTMLContent == "")
    #expect(store.draftHTMLContent == "<p>Hello</p>")
    #expect(store.hasEdits == true)
}

@MainActor
@Test func firstInteractiveEditIsTrackedImmediately() {
    let store = RichTextEditorSheetDraftStore(htmlContent: "<p>Original</p>")
    store.beginTrackingEdits()
    store.syncFromEditor("<p>Quick edit</p>")
    store.beginTrackingEdits() // A repeated readiness event cannot absorb the edit.
    #expect(store.hasEdits)
    #expect(store.originalHTMLContent == "<p>Original</p>")
    #expect(store.commit() == "<p>Quick edit</p>")
}

#if os(macOS) || os(iOS)
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import WebKit
import XCTest

final class RichTextEditorReadinessTests: XCTestCase {

    @MainActor
    func testRenamePreservesLastTitleAndIgnoresLateEditsDuringSave() {
        func rename(_ newTitle: String, current: String = "Renamed", saving: Bool = false) -> String? {
            RichTextEditorSheet.acceptedRename(
                newTitle, currentTitle: current, originalTitle: "Original", isSaving: saving
            )
        }
        XCTAssertEqual(rename("  Changed  "), "Changed")
        XCTAssertEqual(rename("  "), "Renamed")
        XCTAssertEqual(rename("", current: "  "), "Original")
        XCTAssertNil(rename("Too late", saving: true))
        XCTAssertNil(rename("", saving: true))
    }

    @MainActor
    func testMissingResourceReportsOnlyForTheCurrentLoad() async {
        let failed = expectation(description: "Current resource lookup failed")
        var failures: [RichTextEditorFailure] = []
        let coordinator = RichTextEditorView(
            htmlContent: .constant("<p>Draft</p>"),
            onEditorFailure: {
                failures.append($0)
                failed.fulfill()
            }
        ).makeCoordinator()
        let webView = WKWebView(frame: .zero)
        coordinator.webView = webView
        coordinator.loadEditor(in: webView, resourceURL: nil)
        coordinator.webView(webView, didStartProvisionalNavigation: nil)
        let currentGeneration = coordinator.contentGeneration
        await Task.yield()
        XCTAssertTrue(failures.isEmpty)
        XCTAssertEqual(coordinator.contentGeneration, currentGeneration)
        coordinator.loadEditor(in: webView, resourceURL: nil)
        await fulfillment(of: [failed], timeout: 2)
        XCTAssertEqual(failures, [.editorResourceUnavailable])
        XCTAssertNotEqual(coordinator.contentGeneration, currentGeneration)
        XCTAssertFalse(coordinator.isEditorReady)
    }

    @MainActor
    func testBrokenEditorScriptAndInvalidNormalizationKeepDraftForRetry() async throws {
        let store = RichTextEditorSheetDraftStore(htmlContent: "<p>Original</p>")
        let context = EditorContext()
        let ready = expectation(description: "Bundled editor loaded")
        let edited = expectation(description: "Unsaved edit reached the draft")
        let missingBundle = expectation(description: "Missing JavaScript bundle")
        let invalidHTML = expectation(description: "Invalid HTML returned by initialization")
        let throwingSetter = expectation(description: "Enabling input threw")
        let ignoredSetter = expectation(description: "Editor stayed read-only")
        let recovered = expectation(description: "Bundled editor recovered the draft")
        var readinessCount = 0
        var writes: [String] = []
        var failures: [RichTextEditorFailure] = []
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: Binding(get: { store.draftHTMLContent }, set: { html in
                writes.append(html)
                let wasEdited = store.hasEdits
                store.syncFromEditor(html)
                if !wasEdited && store.hasEdits { edited.fulfill() }
            }),
            editorContext: context,
            onEditorFailure: {
                failures.append($0)
                switch failures.count {
                case 1: missingBundle.fulfill()
                case 2: invalidHTML.fulfill()
                case 3: throwingSetter.fulfill()
                case 4: ignoredSetter.fulfill()
                default: XCTFail("Unexpected additional failure")
                }
            },
            onEditorReady: {
                store.beginTrackingEdits()
                readinessCount += 1
                switch readinessCount {
                case 1: ready.fulfill()
                case 2: recovered.fulfill()
                default: XCTFail("Unexpected additional readiness event")
                }
            }
        ))
        defer { mounted.close() }
        await fulfillment(of: [ready], timeout: 15)
        let webView = try XCTUnwrap(context.webView)
        let coordinator = try XCTUnwrap(webView.navigationDelegate as? RichTextEditorView.Coordinator)
        XCTAssertFalse(store.hasEdits)
        context.replaceContent(with: "<p>Unsaved</p>")
        await fulfillment(of: [edited], timeout: 5)
        XCTAssertEqual(store.commit(), "<p>Unsaved</p>")
        let writesBeforeFailures = writes

        webView.loadHTMLString("<div id='editor'></div>", baseURL: nil)
        await fulfillment(of: [missingBundle], timeout: 15)
        XCTAssertFalse(coordinator.isEditorReady)
        XCTAssertEqual(failures, [.initializationFailed])
        XCTAssertEqual(readinessCount, 1)
        XCTAssertEqual(store.commit(), "<p>Unsaved</p>")

        webView.loadHTMLString("""
            <div id="editor"><div contenteditable="false"></div></div>
            <script>
            window.requestEditorReady = () => window.webkit.messageHandlers.editorReady.postMessage({
                bridgeGeneration: window.__tipTapBridgeGeneration, pageGeneration: 'invalid-content'
            })
            window.isEditorPageGeneration = () => true
            window.setTheme = window.loadContent = () => {}
            window.getContent = () => {
                window.normalizationAttempted = true
                return null
            }
            </script>
            """, baseURL: nil)
        await fulfillment(of: [invalidHTML], timeout: 15)
        let attempted = try await webView.evaluateJavaScript("window.normalizationAttempted") as? Bool
        XCTAssertEqual(attempted, true)
        XCTAssertEqual(failures, [.initializationFailed, .initializationFailed])
        XCTAssertEqual(readinessCount, 1)
        XCTAssertFalse(coordinator.isEditorReady)
        XCTAssertEqual(store.commit(), "<p>Unsaved</p>")

        for (setter, failed) in [("throw new Error('Cannot edit')", throwingSetter), ("return", ignoredSetter)] {
            webView.loadHTMLString("""
                <div id="editor"><div class="ProseMirror" contenteditable="false"></div></div>
                <script>
                window.requestEditorReady = () => window.webkit.messageHandlers.editorReady.postMessage({
                    bridgeGeneration: window.__tipTapBridgeGeneration, pageGeneration: 'read-only'
                })
                window.isEditorPageGeneration = () => true
                window.setTheme = () => {}
                window.loadContent = (_, generation) => { window.generation = generation }
                window.isEditorContentGeneration = value => value === window.generation
                window.getContent = () => '<p>Failed normalization</p>'
                window.setEditable = () => {
                    window.enableAttempted = true
                    window.webkit.messageHandlers.contentChanged.postMessage({
                        bridgeGeneration: window.__tipTapBridgeGeneration,
                        contentGeneration: window.generation, html: '<p>Failed edit</p>'
                    })
                    \(setter)
                }
                </script>
                """, baseURL: nil)
            await fulfillment(of: [failed], timeout: 15)
            let attempted = try await webView.evaluateJavaScript("window.enableAttempted") as? Bool
            XCTAssertEqual(attempted, true)
            XCTAssertEqual(failures.last, .initializationFailed)
            XCTAssertFalse(coordinator.isEditorReady)
            XCTAssertEqual(readinessCount, 1)
            XCTAssertEqual(writes, writesBeforeFailures)
            XCTAssertEqual(store.commit(), "<p>Unsaved</p>")
        }

        coordinator.loadEditor(in: webView)
        await fulfillment(of: [recovered], timeout: 15)
        XCTAssertEqual(readinessCount, 2)
        XCTAssertEqual(failures.count, 4)
        XCTAssertTrue(coordinator.isEditorReady)
        XCTAssertTrue(store.hasEdits)
        XCTAssertEqual(store.commit(), "<p>Unsaved</p>")
        let rendered = try await webView.evaluateJavaScript("window.getContent()") as? String
        XCTAssertEqual(rendered, "<p>Unsaved</p>")
        let editable = try await webView.evaluateJavaScript("document.querySelector('.tiptap').isContentEditable")
        XCTAssertEqual(editable as? Bool, true)
    }

    @MainActor
    func testHostedEditorKeepsEarlyEditOnlyForCurrentBinding() async throws {
        let store = RichTextEditorSheetDraftStore(htmlContent: "<p>Original</p>")
        let context = EditorContext()
        let ready = expectation(description: "Only the latest baseline reaches readiness")
        let edited = expectation(description: "The immediate edit follows the baseline")
        var writes: [String] = []
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: Binding(get: { store.draftHTMLContent }, set: { html in
                writes.append(html)
                store.syncFromEditor(html)
                if store.hasEdits { edited.fulfill() }
            }),
            editorContext: context,
            onEditorFailure: { XCTFail("Unexpected initialization failure \($0)") },
            onEditorReady: {
                XCTAssertEqual(store.draftHTMLContent, "<p>Replacement</p>")
                store.beginTrackingEdits()
                ready.fulfill()
            }
        ))
        defer { mounted.close() }
        let webView = try XCTUnwrap(context.webView)
        let coordinator = try XCTUnwrap(webView.navigationDelegate as? RichTextEditorView.Coordinator)
        let controller = webView.configuration.userContentController
        // Have the real editor publish an edit synchronously as input is enabled,
        // before WebKit delivers the evaluateJavaScript completion to native code.
        let readinessRelay = EditorMessageRelay { controller, message in
            webView.evaluateJavaScript("""
                (() => {
                    if (window.editProbeInstalled) return true
                    window.editProbeInstalled = true
                    const setEditable = window.setEditable
                    window.setEditable = value => {
                        setEditable(value)
                        if (value) window.setContent(window.getContent() === '<p>Original</p>'
                            ? '<p>Superseded edit</p>' : '<p>First edit</p>')
                    }
                    return true
                })()
                """) { _, error in
                XCTAssertNil(error)
                coordinator.userContentController(controller, didReceive: message)
            }
        }
        let editRelay = EditorMessageRelay { controller, message in
            XCTAssertFalse(coordinator.isEditorReady)
            coordinator.userContentController(controller, didReceive: message)
            XCTAssertTrue(writes.isEmpty)
            if (message.body as? [String: Any])?["html"] as? String == "<p>Superseded edit</p>" {
                store.syncFromEditor("Replacement")
            }
        }
        controller.removeScriptMessageHandler(forName: "editorReady")
        controller.add(readinessRelay, name: "editorReady")
        controller.removeScriptMessageHandler(forName: "contentChanged")
        controller.add(editRelay, name: "contentChanged")
        defer {
            controller.removeScriptMessageHandler(forName: "editorReady")
            controller.removeScriptMessageHandler(forName: "contentChanged")
        }
        await fulfillment(of: [ready, edited], timeout: 15, enforceOrder: true)
        XCTAssertEqual(writes, ["<p>Replacement</p>", "<p>First edit</p>"])
        XCTAssertTrue(store.hasEdits)
        XCTAssertEqual(store.commit(), "<p>First edit</p>")
        let rendered = try await webView.evaluateJavaScript("window.getContent()") as? String
        XCTAssertEqual(rendered, store.commit())
    }

    @MainActor
    func testHostedSaveCapturesHeldEditAndPreservesUndoAndOriginalSource() async throws {
        let ready = expectation(description: "Editor initialized its normalized baseline")
        let firstEditReachedDraft = expectation(description: "First edit enabled Done")
        let original = "<p><b>\u{304C}</b></p>"
        let baseline = "<p><strong>\u{304C}</strong></p>"
        let firstEdit = "<p>First edit</p>"
        let latestEdit = "<p><strong>\u{304B}\u{3099}</strong></p>"
        let store = RichTextEditorSheetDraftStore(htmlContent: original)
        let context = EditorContext()
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: Binding(get: { store.draftHTMLContent }, set: { html in
                store.syncFromEditor(html)
                if html == firstEdit { firstEditReachedDraft.fulfill() }
            }),
            editorContext: context,
            onEditorReady: {
                store.beginTrackingEdits()
                ready.fulfill()
            }
        ))
        defer { mounted.close() }
        await fulfillment(of: [ready], timeout: 15)
        XCTAssertEqual(store.draftHTMLContent, baseline)

        context.replaceContent(with: firstEdit)
        await fulfillment(of: [firstEditReachedDraft], timeout: 5)
        XCTAssertTrue(store.hasEdits)
        let webView = try XCTUnwrap(context.webView)
        let controller = webView.configuration.userContentController
        let heldEdit = expectation(description: "Latest edit held before reaching the draft")
        heldEdit.assertForOverFulfill = false
        let relay = BridgeMessageCapture(heldEdit) { message in
            guard let payload = message.body as? [String: Any],
                  let html = payload["html"] as? String else { return false }
            return html.utf8.elementsEqual(latestEdit.utf8)
        }
        controller.removeScriptMessageHandler(forName: "contentChanged")
        controller.add(relay, name: "contentChanged")
        defer { controller.removeScriptMessageHandler(forName: "contentChanged") }

        let saved = expectation(description: "Save captured the queued WebKit edit")
        context.replaceContent(with: latestEdit)
        store.save(title: "Title at Save", using: context) { result in
            defer { saved.fulfill() }
            guard case let .ready(title, html) = result else { return XCTFail("Capture failed") }
            XCTAssertEqual(title, "Title at Save")
            XCTAssertTrue(html.utf8.elementsEqual(latestEdit.utf8))
        }
        XCTAssertTrue(store.isSaving)
        context.replaceContent(with: "<p>Command during Save must not edit the document</p>")
        store.save(title: "Duplicate Save", using: context) { _ in
            XCTFail("A pending Save must admit only one request")
        }
        await fulfillment(of: [heldEdit, saved], timeout: 5)
        XCTAssertEqual(store.draftHTMLContent, firstEdit)
        XCTAssertTrue(store.didCompleteSave)
        try await assertEditorEditability(false, in: webView)
        store.endSave()
        XCTAssertFalse(store.isSaving)
        try await assertEditorEditability(true, in: webView)

        let history = try await webView.evaluateJavaScript("""
            (() => {
                window.undo()
                const firstUndo = window.getContent()
                window.redo()
                const redo = window.getContent()
                window.undo()
                window.undo()
                return [firstUndo, redo, window.getContent()]
            })()
            """)
        let contents = try XCTUnwrap(history as? [String])
        XCTAssertEqual(contents.first, firstEdit)
        XCTAssertTrue(try XCTUnwrap(contents.dropFirst().first).utf8.elementsEqual(latestEdit.utf8))
        XCTAssertEqual(contents.last, baseline)

        let titleOnly = expectation(description: "Title-only Save preserved the original body bytes")
        store.save(title: "Renamed", using: context) { result in
            defer { titleOnly.fulfill() }
            guard case let .ready(title, html) = result else { return XCTFail("Capture failed") }
            XCTAssertEqual(title, "Renamed")
            XCTAssertTrue(html.utf8.elementsEqual(original.utf8))
        }
        await fulfillment(of: [titleOnly], timeout: 5)
        store.endSave()
    }

    @MainActor
    func testHostedSaveRejectsUnownedRepliesAndCanRetry() async throws {
        let ready = expectation(description: "Editor ready for Save")
        let original = "<p>Original</p>"
        let store = RichTextEditorSheetDraftStore(htmlContent: original)
        let context = EditorContext()
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: Binding(get: { store.draftHTMLContent }, set: { store.syncFromEditor($0) }),
            editorContext: context,
            onEditorReady: {
                store.beginTrackingEdits()
                ready.fulfill()
            }
        ))
        defer { mounted.close() }
        await fulfillment(of: [ready], timeout: 15)
        let webView = try XCTUnwrap(context.webView)
        let coordinator = try XCTUnwrap(webView.navigationDelegate as? RichTextEditorView.Coordinator)
        let generation = coordinator.contentGeneration

        let rebound = expectation(description: "Old binding reply was rejected")
        store.save(title: "Retired binding", using: context) { result in
            defer { rebound.fulfill() }
            guard case .editorUnavailable = result else { return XCTFail("Accepted a retired binding") }
        }
        XCTAssertTrue(store.isSaving)
        context.unbind(from: webView)
        context.bind(to: webView, contentGeneration: generation)
        await fulfillment(of: [rebound], timeout: 5)
        XCTAssertFalse(store.isSaving)

        let normalizedOnRetiredBinding = expectation(description: "Rebind during normalization rejected the snapshot")
        store.save(title: "Retired during normalization", using: context, normalizingWith: { html in
            context.unbind(from: webView)
            context.bind(to: webView, contentGeneration: generation)
            return html
        }) { result in
            defer { normalizedOnRetiredBinding.fulfill() }
            guard case .editorUnavailable = result else { return XCTFail("Accepted a snapshot after rebinding") }
        }
        await fulfillment(of: [normalizedOnRetiredBinding], timeout: 5)
        try await assertEditorEditability(true, in: webView)

        let wrongGeneration = expectation(description: "Reply from a different JavaScript document was rejected")
        context.bind(to: webView, contentGeneration: UUID().uuidString)
        store.save(title: "Wrong document", using: context) { result in
            defer { wrongGeneration.fulfill() }
            guard case .editorUnavailable = result else { return XCTFail("Accepted a different document") }
        }
        await fulfillment(of: [wrongGeneration], timeout: 5)
        XCTAssertFalse(store.isSaving)
        XCTAssertEqual(store.draftHTMLContent, original)

        context.bind(to: webView, contentGeneration: generation)
        _ = try await webView.evaluateJavaScript("""
            window.originalGetContentForSaveTest = window.getContent
            window.getContent = () => { throw new Error('Capture failed after suspending input') }
            true
            """)
        let failed = expectation(description: "Capture failure retired Save and restored input")
        store.save(title: "Broken script", using: context) { result in
            defer { failed.fulfill() }
            guard case .editorUnavailable = result else { return XCTFail("Capture should have failed") }
            XCTAssertFalse(store.isSaving)
        }
        await fulfillment(of: [failed], timeout: 5)
        try await assertEditorEditability(true, in: webView)
        _ = try await webView.evaluateJavaScript("""
            window.getContent = window.originalGetContentForSaveTest
            delete window.originalGetContentForSaveTest
            """)

        store.save(title: "Keep Editing", using: context) { _ in
            XCTFail("A canceled Save must not complete")
        }
        store.cancelPendingSave()
        try await assertEditorEditability(true, in: webView)

        store.save(title: "Canceled", using: context) { _ in
            XCTFail("A canceled Save must not complete")
        }
        XCTAssertTrue(store.isSaving)
        store.cancelPendingSave()
        let retry = expectation(description: "A fresh Save completed")
        store.save(title: "Retry", using: context) { result in
            defer { retry.fulfill() }
            guard case let .ready(title, html) = result else { return XCTFail("Retry failed") }
            XCTAssertEqual(title, "Retry")
            XCTAssertEqual(html, original)
        }
        await fulfillment(of: [retry], timeout: 5)
        XCTAssertTrue(store.didCompleteSave)
        try await assertEditorEditability(false, in: webView)
        store.endSave()
        try await assertEditorEditability(true, in: webView)
        XCTAssertFalse(store.isSaving)
    }

    @MainActor
    private func assertEditorEditability(
        _ expected: Bool, in webView: WKWebView, file: StaticString = #filePath, line: UInt = #line
    ) async throws {
        let editable = try await webView.evaluateJavaScript("document.querySelector('.tiptap').isContentEditable")
        XCTAssertEqual(editable as? Bool, expected, file: file, line: line)
    }

    @MainActor
    func testTitleOnlySaveBeforeReadinessHonorsCancellationDuringNormalization() {
        let original = "<p><b>Original</b></p>"
        let store = RichTextEditorSheetDraftStore(htmlContent: original)
        let context = EditorContext()
        var didNormalize = false
        store.save(title: "Canceled", using: context, normalizingWith: { html in
            didNormalize = true
            store.cancelPendingSave()
            return html
        }) { _ in
            XCTFail("Normalization retired this Save")
        }
        XCTAssertTrue(didNormalize)
        XCTAssertFalse(store.isSaving)

        var didSave = false
        store.save(title: "Renamed", using: context) { result in
            didSave = true
            guard case let .ready(title, html) = result else { return XCTFail("Title-only Save failed") }
            XCTAssertEqual(title, "Renamed")
            XCTAssertEqual(html, original)
        }
        XCTAssertTrue(didSave)
        store.endSave()
    }

    @MainActor
    func testHostedEditorLoadsCanonicalEquivalentButByteDistinctNativeBaseline() async throws {
        let ready = expectation(description: "Composed baseline loaded")
        let composed = "<p>\u{304C}</p>"
        let decomposed = "<p>\u{304B}\u{3099}</p>"
        var content = composed
        let context = EditorContext()
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: Binding(get: { content }, set: { content = $0 }),
            documentID: "same-document", editorContext: context,
            onEditorReady: { ready.fulfill() }
        ))
        defer { mounted.close() }
        await fulfillment(of: [ready], timeout: 15)
        let webView = try XCTUnwrap(context.webView)
        let coordinator = try XCTUnwrap(webView.navigationDelegate as? RichTextEditorView.Coordinator)
        let oldGeneration = coordinator.contentGeneration

        content = decomposed
        coordinator.replaceContentIfNeeded(content, force: false)

        XCTAssertNotEqual(coordinator.contentGeneration, oldGeneration)
        let loadResult = try await webView.evaluateJavaScript("window.getContent()")
        let loaded = try XCTUnwrap(loadResult as? String)
        XCTAssertTrue(loaded.utf8.elementsEqual(decomposed.utf8))
        XCTAssertTrue(content.utf8.elementsEqual(decomposed.utf8))
        let canUndo = try await webView.evaluateJavaScript("window.undo()") as? Bool
        XCTAssertEqual(canUndo, false)
    }

    @MainActor
    func testHostedEditorReplacesCanonicallyEquivalentURLBytes() async throws {
        let ready = expectation(description: "Editor initialized")
        let replaced = expectation(description: "Exact URL replacement reaches binding")
        let original = "<p><a href=\"https://example.com/caf\u{00e9}\">Link</a></p>"
        let replacement = "<p><a href=\"https://example.com/cafe\u{0301}\">Link</a></p>"
        var content = original
        var didReplace = false
        let context = EditorContext()
        let binding = Binding(get: { content }, set: { html in
            content = html
            if !didReplace, html.utf8.contains(0xCC) {
                didReplace = true
                replaced.fulfill()
            }
        })
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: binding, editorContext: context, onEditorReady: { ready.fulfill() }
        ))
        defer { mounted.close() }
        await fulfillment(of: [ready], timeout: 15)
        let webView = try XCTUnwrap(context.webView)
        content = replacement
        mounted.replace(RichTextEditorView(htmlContent: binding, editorContext: context))
        await fulfillment(of: [replaced], timeout: 5)
        let href = try await webView.evaluateJavaScript("document.querySelector('.tiptap a').href") as? String
        XCTAssertEqual(href, "https://example.com/cafe%CC%81")
        let renderedHTML = try await webView.evaluateJavaScript("window.getContent()") as? String
        let rendered = try XCTUnwrap(renderedHTML)
        XCTAssertEqual(Array(content.utf8), Array(rendered.utf8))
    }

    @MainActor
    func testQueuedEditCannotOverwriteByteDistinctNativeChangeBeforeViewUpdate() async throws {
        let ready = expectation(description: "Composed baseline loaded")
        let held = expectation(description: "Old edit intercepted")
        let composed = "<p>\u{304C}</p>"
        let decomposed = "<p>\u{304B}\u{3099}</p>"
        var content = composed
        let context = EditorContext()
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: Binding(get: { content }, set: { content = $0 }),
            documentID: "same-document", editorContext: context,
            onEditorReady: { ready.fulfill() }
        ))
        defer { mounted.close() }
        await fulfillment(of: [ready], timeout: 15)
        let webView = try XCTUnwrap(context.webView)
        let coordinator = try XCTUnwrap(webView.navigationDelegate as? RichTextEditorView.Coordinator)
        let controller = webView.configuration.userContentController
        let oldGeneration = coordinator.contentGeneration
        var heldMessage: WKScriptMessage?
        let relay = EditorMessageRelay { _, message in
            if heldMessage == nil {
                heldMessage = message
                held.fulfill()
            }
        }
        controller.removeScriptMessageHandler(forName: "contentChanged")
        controller.add(relay, name: "contentChanged")
        defer { controller.removeScriptMessageHandler(forName: "contentChanged") }
        context.replaceContent(with: "<p>Queued old edit</p>")
        await fulfillment(of: [held], timeout: 5)

        content = decomposed
        coordinator.userContentController(controller, didReceive: try XCTUnwrap(heldMessage))

        XCTAssertTrue(content.utf8.elementsEqual(decomposed.utf8))
        XCTAssertNotEqual(coordinator.contentGeneration, oldGeneration)
        let loadResult = try await webView.evaluateJavaScript("window.getContent()")
        let loaded = try XCTUnwrap(loadResult as? String)
        XCTAssertTrue(loaded.utf8.elementsEqual(decomposed.utf8))
    }

    @MainActor
    func testHostedEditorLoadsBaselineWithoutUpdatesOrUndoAndSeparatesReplacementEdits() async throws {
        let ready = expectation(description: "Baseline loaded")
        var content = "<p>Baseline</p>"
        let context = EditorContext()
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: Binding(get: { content }, set: { content = $0 }),
            documentID: "document", editorContext: context,
            onEditorReady: { ready.fulfill() }
        ))
        defer { mounted.close() }
        let webView = try XCTUnwrap(context.webView)
        let coordinator = try XCTUnwrap(webView.navigationDelegate as? RichTextEditorView.Coordinator)
        var updateCount = 0
        let relay = EditorMessageRelay { controller, message in
            updateCount += 1
            coordinator.userContentController(controller, didReceive: message)
        }
        let controller = webView.configuration.userContentController
        controller.removeScriptMessageHandler(forName: "contentChanged")
        controller.add(relay, name: "contentChanged")
        defer { controller.removeScriptMessageHandler(forName: "contentChanged") }
        await fulfillment(of: [ready], timeout: 15)

        XCTAssertEqual(content, "<p>Baseline</p>")
        XCTAssertEqual(updateCount, 0, "Loading must not publish an edit event")
        let canUndoLoad = try await webView.evaluateJavaScript("window.undo()") as? Bool
        XCTAssertEqual(canUndoLoad, false)

        // These edits occur without an intervening typing-history timeout.
        let history = try await webView.evaluateJavaScript("""
            (() => {
                window.setContent('<p>First rewrite</p>')
                window.setContent('<p>Second rewrite</p>')
                const values = []
                window.undo()
                values.push(window.getContent())
                window.undo()
                values.push(window.getContent())
                values.push(window.undo())
                window.redo()
                values.push(window.getContent())
                window.redo()
                values.push(window.getContent())
                return values
            })()
            """) as? [Any]
        let values = try XCTUnwrap(history)
        XCTAssertEqual(values[0] as? String, "<p>First rewrite</p>")
        XCTAssertEqual(values[1] as? String, "<p>Baseline</p>")
        XCTAssertEqual(values[2] as? Bool, false)
        XCTAssertEqual(values[3] as? String, "<p>First rewrite</p>")
        XCTAssertEqual(values[4] as? String, "<p>Second rewrite</p>")
    }

    @MainActor
    func testHostedEditorPreservesRedoForEquivalentProgrammaticReplacement() async throws {
        let ready = expectation(description: "Baseline loaded")
        var content = "<p><strong>Baseline</strong></p>"
        let context = EditorContext()
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: Binding(get: { content }, set: { content = $0 }),
            editorContext: context, onEditorReady: { ready.fulfill() }
        ))
        defer { mounted.close() }
        await fulfillment(of: [ready], timeout: 15)
        let webView = try XCTUnwrap(context.webView)

        context.replaceContent(with: "<p>Rewrite</p>")
        context.undo()
        // Equivalent HTML must behave like an exact no-op, including preserving
        // the redo branch and avoiding a phantom undo step with unchanged text.
        context.replaceContent(with: "<p><b>Baseline</b></p>")
        let history = try await webView.evaluateJavaScript("""
            (() => {
                const values = [window.redo(), window.getContent()]
                values.push(window.undo(), window.getContent(), window.undo())
                return values
            })()
            """) as? [Any]
        let values = try XCTUnwrap(history)
        XCTAssertEqual(values[0] as? Bool, true)
        XCTAssertEqual(values[1] as? String, "<p>Rewrite</p>")
        XCTAssertEqual(values[2] as? Bool, true)
        XCTAssertEqual(values[3] as? String, "<p><strong>Baseline</strong></p>")
        XCTAssertEqual(values[4] as? Bool, false)
    }

    @MainActor
    func testHostedEditorSwitchesEqualHTMLDocumentWithSharedContextAndRejectsRetainedEdits() async throws {
        let ready = expectation(description: "First document initialized")
        let edited = expectation(description: "First document edit retained")
        let undone = expectation(description: "First document returned to shared HTML")
        var first = "<p>Shared</p>"
        var second = "<p>Shared</p>"
        var secondWrites: [String] = []
        let context = EditorContext()
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: Binding(get: { first }, set: { first = $0 }),
            documentID: "first", editorContext: context,
            onEditorReady: { ready.fulfill() }
        ))
        defer { mounted.close() }
        await fulfillment(of: [ready], timeout: 15)
        let webView = try XCTUnwrap(context.webView)
        let coordinator = try XCTUnwrap(webView.navigationDelegate as? RichTextEditorView.Coordinator)
        let oldGeneration = coordinator.contentGeneration
        let queuedContext = EditorContext()
        queuedContext.bind(to: webView, contentGeneration: oldGeneration)
        var retainedEdit: WKScriptMessage?
        let relay = EditorMessageRelay { controller, message in
            coordinator.userContentController(controller, didReceive: message)
            let html = (message.body as? [String: Any])?["html"] as? String
            if retainedEdit == nil, html == "<p>First document edit</p>" {
                retainedEdit = message
                edited.fulfill()
            } else if html == "<p>Shared</p>" {
                undone.fulfill()
            }
        }
        let controller = webView.configuration.userContentController
        controller.removeScriptMessageHandler(forName: "contentChanged")
        controller.add(relay, name: "contentChanged")
        defer { controller.removeScriptMessageHandler(forName: "contentChanged") }
        context.replaceContent(with: "<p>First document edit</p>")
        await fulfillment(of: [edited], timeout: 5)
        context.undo()
        await fulfillment(of: [undone], timeout: 5)
        XCTAssertEqual(first, second)

        mounted.replace(RichTextEditorView(
            htmlContent: Binding(get: { second }, set: { second = $0; secondWrites.append($0) }),
            documentID: "second", editorContext: context
        ))
        let deadline = Date().addingTimeInterval(5)
        while coordinator.contentGeneration == oldGeneration, Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNotEqual(coordinator.contentGeneration, oldGeneration)
        XCTAssertTrue(mounted.webView === webView)
        let installed = try await webView.evaluateJavaScript(
            "window.isEditorContentGeneration('\(coordinator.contentGeneration)')"
        ) as? Bool
        XCTAssertEqual(installed, true)

        coordinator.userContentController(controller, didReceive: try XCTUnwrap(retainedEdit))
        queuedContext.replaceContent(with: "<p>Retired command</p>")
        let history = try await webView.evaluateJavaScript("[window.undo(), window.redo(), window.getContent()]") as? [Any]
        let values = try XCTUnwrap(history)
        XCTAssertEqual(values[0] as? Bool, false)
        XCTAssertEqual(values[1] as? Bool, false, "The first document's redo must be retired")
        XCTAssertEqual(values[2] as? String, "<p>Shared</p>")
        XCTAssertEqual(second, "<p>Shared</p>")
        XCTAssertTrue(secondWrites.isEmpty, "A document switch must not replay an old edit or an unchanged load")
    }

    // Race tests deliberately inject an edit-shaped message after a silent load,
    // before its evaluation completion. Production loads never emit this probe.
    private var nativeLoadProbe: String {
        """
        (() => {
            const loadContent = window.loadContent
            window.loadContent = (html, generation) => {
                loadContent(html, generation)
                window.webkit.messageHandlers.contentChanged.postMessage({
                    bridgeGeneration: window.__tipTapBridgeGeneration,
                    contentGeneration: generation,
                    html: window.getContent()
                })
            }
            return true
        })()
        """
    }

    @MainActor
    func testHostedEditorRecoversLatestBindingAfterPageLossAndRejectsRetiredReadiness() async throws {
        let ready = expectation(description: "Initial page initialized")
        let edited = expectation(description: "Last edit acknowledged by the binding")
        let replacementPage = expectation(description: "Replacement page announces readiness")
        let recovered = expectation(description: "Replacement page restored the current binding")
        let resumedEdit = expectation(description: "Context works after recovery")
        var content = "<p>Original</p>"
        var readinessCount = 0
        let context = EditorContext()
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: Binding(get: { content }, set: { html in
                content = html
                if html == "<p>Acknowledged edit</p>" { edited.fulfill() }
                if html == "<p>Editing after recovery</p>" { resumedEdit.fulfill() }
            }),
            documentID: "document", editorContext: context,
            onEditorReady: {
                readinessCount += 1
                if readinessCount == 1 { ready.fulfill() }
                else if readinessCount == 2 { recovered.fulfill() }
            }
        ))
        defer { mounted.close() }
        let webView = try XCTUnwrap(context.webView)
        let coordinator = try XCTUnwrap(webView.navigationDelegate as? RichTextEditorView.Coordinator)
        let controller = webView.configuration.userContentController
        var firstReady: WKScriptMessage?
        var lastEdit: WKScriptMessage?
        var holdReplacementReadiness = false
        var sawReplacementReadiness = false
        let readinessRelay = EditorMessageRelay { controller, message in
            if firstReady == nil { firstReady = message }
            if holdReplacementReadiness {
                if !sawReplacementReadiness {
                    sawReplacementReadiness = true
                    replacementPage.fulfill()
                }
                return
            }
            coordinator.userContentController(controller, didReceive: message)
        }
        let editRelay = EditorMessageRelay { controller, message in
            lastEdit = message
            if !coordinator.isEditorReady {
                context.replaceContent(with: "<p>Command before native readiness</p>")
            }
            coordinator.userContentController(controller, didReceive: message)
        }
        controller.removeScriptMessageHandler(forName: "editorReady")
        controller.add(readinessRelay, name: "editorReady")
        controller.removeScriptMessageHandler(forName: "contentChanged")
        controller.add(editRelay, name: "contentChanged")
        defer {
            controller.removeScriptMessageHandler(forName: "editorReady")
            controller.removeScriptMessageHandler(forName: "contentChanged")
        }
        await fulfillment(of: [ready], timeout: 15)
        let oldReady = try XCTUnwrap(firstReady)
        let oldPage = try XCTUnwrap((oldReady.body as? [String: Any])?["pageGeneration"] as? String)
        let oldGeneration = coordinator.contentGeneration
        let retainedContext = EditorContext()
        retainedContext.bind(to: webView, contentGeneration: oldGeneration)
        context.replaceContent(with: "<p>Acknowledged edit</p>")
        await fulfillment(of: [edited], timeout: 5)
        let oldEdit = try XCTUnwrap(lastEdit)

        holdReplacementReadiness = true
        // Exercise the public delegate recovery path without killing another
        // WebKit process in the test runner. It must load a new editor page.
        coordinator.webViewWebContentProcessDidTerminate(webView)
        XCTAssertFalse(coordinator.isEditorReady)
        XCTAssertNotEqual(coordinator.contentGeneration, oldGeneration)
        // The previous JS document can still be executable while navigation is
        // provisional. Its readiness must not rearm the retired native page.
        coordinator.userContentController(controller, didReceive: oldReady)
        coordinator.userContentController(controller, didReceive: oldEdit)
        XCTAssertNil(coordinator.currentTheme)
        await fulfillment(of: [replacementPage], timeout: 15)
        let awaitingBaseline = try await webView.evaluateJavaScript(
            "document.querySelector('.tiptap').getAttribute('contenteditable')"
        ) as? String
        XCTAssertEqual(awaitingBaseline, "false", "Input must remain disabled until native initialization finishes")
        XCTAssertEqual(content, "<p>Acknowledged edit</p>")
        try await webView.evaluateJavaScript(nativeLoadProbe)

        // A newer native value wins even if it arrived while WebKit was down.
        content = "<p>Latest native value</p>"
        holdReplacementReadiness = false
        coordinator.userContentController(controller, didReceive: oldReady)
        coordinator.userContentController(controller, didReceive: oldEdit)
        await fulfillment(of: [recovered], timeout: 15)
        retainedContext.replaceContent(with: "<p>Retired command</p>")
        let result = try await webView.evaluateJavaScript("""
            (() => {
                if (window.isEditorPageGeneration('\(oldPage)')) {
                    window.loadContent('<p>Retired load</p>', '\(oldGeneration)')
                }
                return [window.getContent(), window.undo(), window.redo(),
                    document.querySelector('.tiptap').getAttribute('contenteditable')]
            })()
            """) as? [Any]
        let values = try XCTUnwrap(result)
        XCTAssertEqual(values[0] as? String, "<p>Latest native value</p>")
        XCTAssertEqual(values[1] as? Bool, false)
        XCTAssertEqual(values[2] as? Bool, false)
        XCTAssertEqual(values[3] as? String, "true")
        XCTAssertEqual(content, "<p>Latest native value</p>")
        XCTAssertEqual(readinessCount, 2)
        XCTAssertTrue(context.webView === webView)
        context.replaceContent(with: "<p>Editing after recovery</p>")
        await fulfillment(of: [resumedEdit], timeout: 5)
    }

    @MainActor
    func testEmptyEditorRendersLiteralPlaceholderFromSwift() async throws {
        let placeholder = "Reader's \\notes\n日本語\u{2028}'; window.unexpectedCode = true; //"
        let ready = expectation(description: "Empty editor initialized")
        let context = EditorContext()
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: .constant(""),
            placeholder: placeholder,
            editorContext: context,
            onEditorReady: { ready.fulfill() }
        ))
        defer { mounted.close() }
        await fulfillment(of: [ready], timeout: 15)
        let webView = try XCTUnwrap(context.webView)
        let rendered = try await webView.evaluateJavaScript(
            "document.querySelector('.tiptap [data-placeholder]')?.getAttribute('data-placeholder')"
        ) as? String
        XCTAssertEqual(rendered, placeholder)
        let unexpected = try await webView.evaluateJavaScript("window.unexpectedCode === true") as? Bool
        XCTAssertEqual(unexpected, false)
    }

    @MainActor
    func testHostedEditorInsertsImageWithMultilineQuotedAltThroughContext() async throws {
        let ready = expectation(description: "Editor initialized")
        let inserted = expectation(description: "Image insertion reaches the binding")
        var content = "<p>Before image</p><p>After image</p>"
        var didInsert = false
        let context = EditorContext()
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: Binding(get: { content }, set: { html in
                content = html
                if !didInsert, html.contains("<img ") {
                    didInsert = true
                    inserted.fulfill()
                }
            }),
            editorContext: context,
            onEditorReady: { ready.fulfill() }
        ))
        defer { mounted.close() }
        await fulfillment(of: [ready], timeout: 15)
        let webView = try XCTUnwrap(context.webView)
        let url = "data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw=="
        let alt = "First line\nSecond line\rThird line 'single' \"double\" \\path"

        context.insertImage(url: url, alt: alt)
        await fulfillment(of: [inserted], timeout: 5)

        let image = try await webView.evaluateJavaScript("""
            (() => {
                const images = document.querySelectorAll('.tiptap img');
                return {
                    count: images.length,
                    src: images[0]?.getAttribute('src'),
                    alt: images[0]?.getAttribute('alt'),
                    paragraphs: Array.from(document.querySelectorAll('.tiptap p'))
                        .map(element => element.textContent).filter(Boolean)
                };
            })()
            """) as? [String: Any]
        let result = try XCTUnwrap(image)
        XCTAssertEqual(result["count"] as? Int, 1)
        XCTAssertEqual(result["src"] as? String, url)
        XCTAssertEqual(result["alt"] as? String, alt)
        XCTAssertEqual(result["paragraphs"] as? [String], ["Before image", "After image"])
        let rendered = try await webView.evaluateJavaScript("window.getContent()") as? String
        XCTAssertEqual(content, rendered)
    }

    @MainActor
    func testHostedEditorUsesLatestBindingValueBeforeReadiness() async throws {
        let ready = expectation(description: "Latest content initialized")
        var content = "<p>Original</p>"
        let context = EditorContext()
        let editor = RichTextEditorView(
            htmlContent: Binding(get: { content }, set: { content = $0 }),
            editorContext: context,
            onEditorReady: { ready.fulfill() }
        )
        let mounted = MountedEditorView(editor)
        defer { mounted.close() }
        let webView = try XCTUnwrap(context.webView)

        // The coordinator exists, but the main actor has not yielded to WebKit.
        content = "<p>Changed before readiness</p>"
        await fulfillment(of: [ready], timeout: 15)

        let rendered = try await webView.evaluateJavaScript("window.getContent()") as? String
        XCTAssertEqual(rendered, "<p>Changed before readiness</p>")
        XCTAssertEqual(content, "<p>Changed before readiness</p>")
    }

    @MainActor
    func testHostedEditorWritesReplacementBindingAfterSwiftUIUpdate() async throws {
        let ready = expectation(description: "Original editor initialized")
        let edited = expectation(description: "Formatting reaches replacement binding")
        var original = "<p>Original</p>"
        var replacement = "<p>Replacement</p>"
        let context = EditorContext()
        let replacementContext = EditorContext()
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: Binding(get: { original }, set: { original = $0 }),
            editorContext: context,
            onEditorReady: { ready.fulfill() }
        ))
        defer { mounted.close() }
        await fulfillment(of: [ready], timeout: 15)
        let webView = try XCTUnwrap(context.webView)
        #if os(iOS)
        let contentView = try XCTUnwrap(webView.scrollView.subviews.first {
            let name = NSStringFromClass(type(of: $0))
            return name.hasPrefix("WKContent") || name.hasPrefix("_TipTapContent_")
        })
        let originalAccessory = try XCTUnwrap(contentView.inputAccessoryView)
        #endif

        mounted.replace(RichTextEditorView(
            htmlContent: Binding(
                get: { replacement },
                set: { html in
                    replacement = html
                    if html == "<h2>Replacement</h2><p></p>" { edited.fulfill() }
                }
            ),
            editorContext: replacementContext
        ))
        // Await the actual document update, not an assumed SwiftUI/render deadline.
        let deadline = Date().addingTimeInterval(5)
        var rendered: String?
        repeat {
            rendered = try await webView.evaluateJavaScript("window.getContent()") as? String
            if rendered == "<p>Replacement</p>" { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        } while Date() < deadline
        XCTAssertEqual(rendered, "<p>Replacement</p>")
        XCTAssertNil(context.webView, "The previous command context must lose its editor")
        XCTAssertTrue(replacementContext.webView === webView, "The new context must reuse the original editor")
        #if os(iOS)
        let accessory = try XCTUnwrap(contentView.inputAccessoryView)
        XCTAssertTrue(accessory is FormattingAccessoryView)
        XCTAssertFalse(accessory === originalAccessory)
        #endif

        replacementContext.toggleHeading(level: 2)
        await fulfillment(of: [edited], timeout: 2)
        XCTAssertEqual(original, "<p>Original</p>")
        XCTAssertEqual(replacement, "<h2>Replacement</h2><p></p>")
        let coordinator = try XCTUnwrap(webView.navigationDelegate as? RichTextEditorView.Coordinator)
        #if os(macOS)
        RichTextEditorView.dismantleNSView(webView, coordinator: coordinator)
        #else
        RichTextEditorView.dismantleUIView(webView, coordinator: coordinator)
        #endif
        XCTAssertNil(replacementContext.webView)
    }

    @MainActor
    func testHostedEditorRejectsQueuedContentDuringBindingReplacement() async throws {
        let ready = expectation(description: "Original editor initialized")
        let originalEdited = expectation(description: "Actual original content callback retained")
        let replacementReceived = expectation(description: "Replacement callback intercepted before publication")
        let currentEdited = expectation(description: "Current formatting reaches replacement binding")
        var original = "<p>Original</p>"
        var replacement = "<p>Replacement</p>"
        var replacementWrites: [String] = []
        let originalContext = EditorContext()
        let replacementContext = EditorContext()
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: Binding(get: { original }, set: { original = $0 }),
            editorContext: originalContext,
            onEditorReady: { ready.fulfill() }
        ))
        defer { mounted.close() }
        await fulfillment(of: [ready], timeout: 15)
        let webView = try XCTUnwrap(originalContext.webView)
        let coordinator = try XCTUnwrap(webView.navigationDelegate as? RichTextEditorView.Coordinator)
        // A queued command has already captured this owner even if its original
        // EditorContext is detached before WebKit executes the command.
        let queuedCommandContext = EditorContext()
        queuedCommandContext.bind(to: webView, contentGeneration: coordinator.contentGeneration)
        try await webView.evaluateJavaScript(nativeLoadProbe)
        var retainedOriginal: WKScriptMessage?
        var interceptReplacement = false
        let relay = EditorMessageRelay { controller, message in
            if retainedOriginal == nil {
                coordinator.userContentController(controller, didReceive: message)
                if (message.body as? [String: Any])?["html"] as? String == "<h1>Original</h1><p></p>" {
                    retainedOriginal = message
                    originalEdited.fulfill()
                }
                return
            }
            if interceptReplacement, let retainedOriginal,
               (message.body as? [String: Any])?["contentGeneration"] as? String
                != (retainedOriginal.body as? [String: Any])?["contentGeneration"] as? String {
                interceptReplacement = false
                XCTAssertTrue(coordinator.parent.editorContext === replacementContext)
                XCTAssertEqual(replacement, "<p>Replacement</p>")
                XCTAssertTrue(replacementWrites.isEmpty)
                // B's load probe runs before its native completion. Deliver A
                // on the same live WebView/main frame before B can publish.
                coordinator.userContentController(controller, didReceive: retainedOriginal)
                XCTAssertEqual(replacement, "<p>Replacement</p>")
                XCTAssertTrue(replacementWrites.isEmpty, "A must never transiently overwrite B")
                replacementReceived.fulfill()
            }
            coordinator.userContentController(controller, didReceive: message)
        }
        let controller = webView.configuration.userContentController
        controller.removeScriptMessageHandler(forName: "contentChanged")
        controller.add(relay, name: "contentChanged")
        defer { controller.removeScriptMessageHandler(forName: "contentChanged") }
        originalContext.toggleHeading(level: 1)
        await fulfillment(of: [originalEdited], timeout: 5)
        let oldMessage = try XCTUnwrap(retainedOriginal)
        XCTAssertTrue(oldMessage.webView === webView && oldMessage.frameInfo.isMainFrame)
        let oldHTML = try XCTUnwrap((oldMessage.body as? [String: Any])?["html"] as? String)
        XCTAssertEqual(original, oldHTML)

        interceptReplacement = true
        mounted.replace(RichTextEditorView(
            htmlContent: Binding(get: { replacement }, set: {
                replacement = $0
                replacementWrites.append($0)
                if $0 == "<h2>Replacement</h2><p></p>" { currentEdited.fulfill() }
            }),
            editorContext: replacementContext
        ))
        await fulfillment(of: [replacementReceived], timeout: 5)
        XCTAssertTrue(mounted.webView === webView)
        XCTAssertNil(originalContext.webView)
        XCTAssertTrue(replacementContext.webView === webView)
        coordinator.userContentController(controller, didReceive: oldMessage)
        queuedCommandContext.toggleHeading(level: 3)
        originalContext.toggleHeading(level: 3)
        let rendered = try await webView.evaluateJavaScript("window.getContent()") as? String
        XCTAssertEqual(rendered, "<p>Replacement</p>")
        XCTAssertEqual(replacement, "<p>Replacement</p>")
        XCTAssertFalse(replacementWrites.contains(oldHTML))

        replacementContext.toggleHeading(level: 2)
        await fulfillment(of: [currentEdited], timeout: 5)
        XCTAssertEqual(replacement, "<h2>Replacement</h2><p></p>")
        XCTAssertEqual(original, oldHTML)
    }

    @MainActor
    func testHostedEditorCanRevertAPendingReplacementToItsPreviousValue() async throws {
        let ready = expectation(description: "Original editor initialized")
        let reverted = expectation(description: "Pending replacement retired by the original value")
        var content = "<p>Original</p>"
        let binding = Binding(get: { content }, set: { content = $0 })
        let context = EditorContext()
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: binding, editorContext: context, onEditorReady: { ready.fulfill() }
        ))
        defer { mounted.close() }
        await fulfillment(of: [ready], timeout: 15)
        let webView = try XCTUnwrap(context.webView)
        let coordinator = try XCTUnwrap(webView.navigationDelegate as? RichTextEditorView.Coordinator)
        var didRevert = false
        try await webView.evaluateJavaScript(nativeLoadProbe)
        let relay = EditorMessageRelay { controller, message in
            if !didRevert, (message.body as? [String: Any])?["html"] as? String == "<p>Temporary</p>" {
                didRevert = true
                content = "<p>Original</p>"
                // The binding has changed before the next SwiftUI update.
                // Keep the same context and deliver B now: it must yield to A,
                // even though A equals the last accepted JavaScript content.
                coordinator.userContentController(controller, didReceive: message)
                XCTAssertEqual(content, "<p>Original</p>")
                reverted.fulfill()
                return
            }
            coordinator.userContentController(controller, didReceive: message)
        }
        let controller = webView.configuration.userContentController
        controller.removeScriptMessageHandler(forName: "contentChanged")
        controller.add(relay, name: "contentChanged")
        defer { controller.removeScriptMessageHandler(forName: "contentChanged") }
        content = "<p>Temporary</p>"
        mounted.replace(RichTextEditorView(htmlContent: binding, editorContext: context))
        await fulfillment(of: [reverted], timeout: 5)
        let rendered = try await webView.evaluateJavaScript("window.getContent()") as? String
        XCTAssertEqual(rendered, "<p>Original</p>")
        XCTAssertEqual(content, "<p>Original</p>")
        XCTAssertTrue(mounted.webView === webView)
    }

    @MainActor
    func testHostedEditorRejectsContentFromSupersededInitialization() async throws {
        let ready = expectation(description: "Latest initialization completes once")
        var content = "<p>Original</p>"
        let context = EditorContext()
        let mounted = MountedEditorView(RichTextEditorView(
            htmlContent: Binding(get: { content }, set: { content = $0 }),
            editorContext: context,
            onEditorReady: { ready.fulfill() }
        ))
        defer { mounted.close() }
        let webView = try XCTUnwrap(context.webView)
        let coordinator = try XCTUnwrap(webView.navigationDelegate as? RichTextEditorView.Coordinator)
        let probe = nativeLoadProbe
        let readinessRelay = EditorMessageRelay { controller, message in
            // Install the probe before forwarding readiness, so initialization
            // cannot race a user script added to an already loading web view.
            webView.evaluateJavaScript(probe) { _, error in
                XCTAssertNil(error)
                coordinator.userContentController(controller, didReceive: message)
            }
        }
        var retainedOriginal: WKScriptMessage?
        let relay = EditorMessageRelay { controller, message in
            if retainedOriginal == nil,
               (message.body as? [String: Any])?["html"] as? String == "<p>Original</p>",
               (message.body as? [String: Any])?["contentGeneration"] as? String == coordinator.contentGeneration {
                XCTAssertFalse(coordinator.isEditorReady)
                retainedOriginal = message
                // The initial load has executed, but its normalization
                // completion has not published readiness or a binding value.
                content = "<p>Replacement during initialization</p>"
            }
            coordinator.userContentController(controller, didReceive: message)
        }
        let controller = webView.configuration.userContentController
        controller.removeScriptMessageHandler(forName: "editorReady")
        controller.add(readinessRelay, name: "editorReady")
        controller.removeScriptMessageHandler(forName: "contentChanged")
        controller.add(relay, name: "contentChanged")
        defer {
            controller.removeScriptMessageHandler(forName: "editorReady")
            controller.removeScriptMessageHandler(forName: "contentChanged")
        }
        await fulfillment(of: [ready], timeout: 15)
        let oldMessage = try XCTUnwrap(retainedOriginal)
        XCTAssertEqual(content, "<p>Replacement during initialization</p>")
        coordinator.userContentController(controller, didReceive: oldMessage)
        XCTAssertEqual(content, "<p>Replacement during initialization</p>")
        let rendered = try await webView.evaluateJavaScript("window.getContent()") as? String
        XCTAssertEqual(rendered, content)
    }

    @MainActor
    func testHostedHTMLContentReloadsCanonicallyEquivalentURLBytes() async throws {
        let firstHeight = expectation(description: "Original document measured")
        let replacementHeight = expectation(description: "Replacement document measured")
        let original = "<p><a href=\"https://example.com/caf\u{00e9}\">Link</a></p>"
        let replacement = "<p><a href=\"https://example.com/cafe\u{0301}\">Link</a></p>"
        var height: CGFloat = 0
        var awaitingReplacement = false
        var didMeasureReplacement = false
        let binding = Binding(get: { height }, set: { value in
            if height == 0 && value > 0 { firstHeight.fulfill() }
            height = value
            if awaitingReplacement && !didMeasureReplacement {
                didMeasureReplacement = true
                replacementHeight.fulfill()
            }
        })
        let mounted = MountedEditorView(HTMLContentView(htmlContent: original, contentHeight: binding)
            .environment(\.colorScheme, .light))
        defer { mounted.close() }
        await fulfillment(of: [firstHeight], timeout: 15)
        let webView = try XCTUnwrap(mounted.webView)
        let coordinator = try XCTUnwrap(webView.navigationDelegate as? HTMLContentView.Coordinator)
        awaitingReplacement = true
        coordinator.loadContentIfNeeded(replacement, theme: "light", in: webView)
        await fulfillment(of: [replacementHeight], timeout: 15)
        let href = try await webView.evaluateJavaScript("document.querySelector('a').href") as? String
        XCTAssertEqual(href, "https://example.com/cafe%CC%81")
        XCTAssertTrue(mounted.webView === webView)
    }

    @MainActor
    func testHostedHTMLContentWritesReplacementHeightBinding() async throws {
        let firstHeight = expectation(description: "Original HTML measured")
        let replacementHeight = expectation(description: "Replacement HTML measured")
        var original: CGFloat = 0
        var replacement: CGFloat = 0
        let mounted = MountedEditorView(HTMLContentView(
            htmlContent: "<p>Original</p>",
            contentHeight: Binding(get: { original }, set: { height in
                if original == 0 && height > 0 { firstHeight.fulfill() }
                original = height
            })
        ))
        defer { mounted.close() }
        await fulfillment(of: [firstHeight], timeout: 15)
        let webView = try XCTUnwrap(mounted.webView)
        let measuredOriginal = original

        mounted.replace(HTMLContentView(
            htmlContent: "<p style='height: 600px'>Replacement</p>",
            contentHeight: Binding(get: { replacement }, set: { height in
                if replacement < 600 && height >= 600 { replacementHeight.fulfill() }
                replacement = height
            })
        ))
        await fulfillment(of: [replacementHeight], timeout: 15)
        XCTAssertTrue(mounted.webView === webView)
        XCTAssertGreaterThanOrEqual(replacement, 600)
        XCTAssertEqual(original, measuredOriginal)
    }

    @MainActor
    func testEditorRejectsMessagesFromAnotherWebView() async throws {
        let owner = WKWebView(frame: .zero)
        var content = "<p>Current</p>"
        let unexpectedWrite = expectation(description: "Retired editor binding is untouched")
        unexpectedWrite.isInverted = true
        let coordinator = RichTextEditorView(
            htmlContent: Binding(get: { content }, set: {
                content = $0
                unexpectedWrite.fulfill()
            })
        ).makeCoordinator()
        let (source, messages) = try await captureBridgeMessages(for: coordinator)
        defer { source.stopLoading() }
        coordinator.webView = owner
        coordinator.lastContentFromJS = content
        coordinator.isEditorReady = true
        coordinator.userContentController(source.configuration.userContentController,
            didReceive: try XCTUnwrap(messages.first { $0.name == "contentChanged" }))
        await fulfillment(of: [unexpectedWrite], timeout: 0.1)
        XCTAssertEqual(content, "<p>Current</p>")

        coordinator.isEditorReady = false
        coordinator.userContentController(source.configuration.userContentController,
            didReceive: try XCTUnwrap(messages.first { $0.name == "editorReady" }))
        XCTAssertNil(coordinator.currentTheme, "A foreign readiness message cannot start initialization")
        XCTAssertFalse(coordinator.isEditorReady)
    }

    @MainActor
    func testEditorRejectsRetainedMessagesAfterDismantle() async throws {
        var content = "<p>Current</p>"
        let unexpectedWrite = expectation(description: "Retired editor binding is untouched")
        unexpectedWrite.isInverted = true
        let coordinator = RichTextEditorView(
            htmlContent: Binding(get: { content }, set: {
                content = $0
                unexpectedWrite.fulfill()
            })
        ).makeCoordinator()
        let (webView, messages) = try await captureBridgeMessages(for: coordinator)
        defer { webView.stopLoading() }
        coordinator.webView = webView
        coordinator.lastContentFromJS = content
        coordinator.isEditorReady = true
        #if os(macOS)
        RichTextEditorView.dismantleNSView(webView, coordinator: coordinator)
        #else
        RichTextEditorView.dismantleUIView(webView, coordinator: coordinator)
        #endif
        for message in messages where message.name != "heightChanged" {
            coordinator.userContentController(webView.configuration.userContentController, didReceive: message)
        }
        await fulfillment(of: [unexpectedWrite], timeout: 0.1)
        XCTAssertEqual(content, "<p>Current</p>")
        XCTAssertNil(coordinator.webView)
        XCTAssertNil(coordinator.currentTheme)
    }

    @MainActor
    func testHTMLContentRejectsForeignAndRetainedHeightMessages() async throws {
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 500, height: 300))
        defer { webView.stopLoading() }
        var height: CGFloat = 10
        var heightDelivery: (() -> Void)?
        let coordinator = HTMLContentView(htmlContent: "<p>Current</p>",
            contentHeight: Binding(get: { height }, set: {
                height = $0
                heightDelivery?()
            })
        ).makeCoordinator()
        coordinator.webView = webView
        let message = try await captureRenderedHeight(in: webView, coordinator: coordinator, height: 400)
        let owner = WKWebView(frame: .zero)
        coordinator.webView = owner
        let foreignWrite = expectation(description: "Foreign height is ignored")
        foreignWrite.isInverted = true
        heightDelivery = { foreignWrite.fulfill() }
        coordinator.userContentController(webView.configuration.userContentController, didReceive: message)
        await fulfillment(of: [foreignWrite], timeout: 0.1)
        XCTAssertEqual(height, 10, "A different WebView cannot publish a height")

        coordinator.webView = webView
        let liveWrite = expectation(description: "Live height is delivered")
        heightDelivery = { liveWrite.fulfill() }
        coordinator.userContentController(webView.configuration.userContentController, didReceive: message)
        await fulfillment(of: [liveWrite], timeout: 2)
        XCTAssertEqual(height, 400, "The live original WebView still publishes its height")
        #if os(macOS)
        HTMLContentView.dismantleNSView(webView, coordinator: coordinator)
        #else
        HTMLContentView.dismantleUIView(webView, coordinator: coordinator)
        #endif
        height = 20
        let retiredWrite = expectation(description: "Retired height is ignored")
        retiredWrite.isInverted = true
        heightDelivery = { retiredWrite.fulfill() }
        coordinator.userContentController(webView.configuration.userContentController, didReceive: message)
        await fulfillment(of: [retiredWrite], timeout: 0.1)
        XCTAssertEqual(height, 20, "A retained callback cannot update a dismantled view")
    }

    @MainActor
    func testCoordinatorsRejectChildFrameMessagesInTheirOwnWebView() async throws {
        let unexpectedWrite = expectation(description: "Child frame cannot write editor or height bindings")
        unexpectedWrite.isInverted = true
        var content = "<p>Current</p>"
        var height: CGFloat = 10
        let editor = RichTextEditorView(
            htmlContent: Binding(get: { content }, set: {
                content = $0
                unexpectedWrite.fulfill()
            })
        ).makeCoordinator()
        let renderer = HTMLContentView(htmlContent: content,
            contentHeight: Binding(get: { height }, set: {
                height = $0
                unexpectedWrite.fulfill()
            })
        ).makeCoordinator()
        let (webView, messages) = try await captureBridgeMessages(for: editor, childFrame: true)
        defer { webView.stopLoading() }
        XCTAssertTrue(messages.allSatisfy { !$0.frameInfo.isMainFrame })
        XCTAssertTrue(messages.allSatisfy { $0.webView === webView })
        editor.webView = webView
        renderer.webView = webView
        let currentHeight = try await captureRenderedHeight(in: webView, coordinator: renderer, height: 400)
        let childHeight = try await captureChildFrameHeight(currentHeight.body, in: webView)
        XCTAssertFalse(childHeight.frameInfo.isMainFrame)
        XCTAssertTrue(childHeight.webView === webView)
        editor.lastContentFromJS = content
        editor.isEditorReady = true
        editor.userContentController(webView.configuration.userContentController,
            didReceive: try XCTUnwrap(messages.first { $0.name == "contentChanged" }))
        renderer.userContentController(webView.configuration.userContentController, didReceive: childHeight)
        editor.isEditorReady = false
        editor.userContentController(webView.configuration.userContentController,
            didReceive: try XCTUnwrap(messages.first { $0.name == "editorReady" }))
        await fulfillment(of: [unexpectedWrite], timeout: 0.1)
        XCTAssertEqual(content, "<p>Current</p>")
        XCTAssertEqual(height, 10)
        XCTAssertFalse(editor.isEditorReady)
        XCTAssertNil(editor.currentTheme)
    }

    @MainActor
    func testHTMLContentRejectsPreviousDocumentHeightInReusedWebView() async throws {
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 500, height: 300))
        defer { webView.stopLoading() }
        var original: CGFloat = 0
        var replacement: CGFloat = 0
        let coordinator = HTMLContentView(htmlContent: "",
            contentHeight: Binding(get: { original }, set: { original = $0 })
        ).makeCoordinator()
        coordinator.webView = webView
        let first = try await captureRenderedHeight(in: webView, coordinator: coordinator, height: 400)
        coordinator.userContentController(webView.configuration.userContentController, didReceive: first)
        XCTAssertEqual(original, 400)
        let firstGeneration = try XCTUnwrap((first.body as? [String: Any])?["generation"] as? String)

        coordinator.parent = HTMLContentView(htmlContent: "",
            contentHeight: Binding(get: { replacement }, set: { replacement = $0 }))
        let second = try await captureRenderedHeight(in: webView, coordinator: coordinator,
            height: 600, excludingGeneration: firstGeneration, afterLoad: {
                coordinator.userContentController(webView.configuration.userContentController, didReceive: first)
                XCTAssertEqual(replacement, 0, "Reload must retire the old generation before WebKit completes")
            })
        XCTAssertTrue(first.webView === second.webView)
        XCTAssertTrue(first.frameInfo.isMainFrame && second.frameInfo.isMainFrame)
        coordinator.userContentController(webView.configuration.userContentController, didReceive: first)
        XCTAssertEqual(replacement, 0, "A queued height from the previous document cannot reach the new binding")
        coordinator.userContentController(webView.configuration.userContentController, didReceive: second)
        XCTAssertEqual(replacement, 600)
        XCTAssertEqual(original, 400)

        // A theme-only reload also replaces the document and its height generation.
        let secondGeneration = try XCTUnwrap((second.body as? [String: Any])?["generation"] as? String)
        let third = try await captureRenderedHeight(in: webView, coordinator: coordinator,
            height: 600, theme: "dark", excludingGeneration: secondGeneration)
        replacement = 0
        coordinator.userContentController(webView.configuration.userContentController, didReceive: second)
        XCTAssertEqual(replacement, 0)
        coordinator.userContentController(webView.configuration.userContentController, didReceive: third)
        XCTAssertEqual(replacement, 600)

        replacement = 0
        coordinator.loadContentIfNeeded("<p style='height: 600px'>Measured</p>", theme: "dark", in: webView)
        coordinator.userContentController(webView.configuration.userContentController, didReceive: third)
        XCTAssertEqual(replacement, 600, "An identical render must retain its valid generation")
        coordinator.retireRender()
        replacement = 0
        coordinator.userContentController(webView.configuration.userContentController, didReceive: third)
        XCTAssertEqual(replacement, 0, "Retirement invalidates the envelope even while the WebView is retained")
    }

    @MainActor
    func testHostedHTMLContentKeepsDocumentAcrossHeightOnlyUpdates() async throws {
        let ready = expectation(description: "Initial rendered height")
        var height: CGFloat = 0
        let html = "<p style='height: 400px'>Measured</p>"
        let binding = Binding(get: { height }, set: { value in
            if height == 0 && value > 0 { ready.fulfill() }
            height = value
        })
        let mounted = MountedEditorView(HTMLContentView(htmlContent: html, contentHeight: binding))
        defer { mounted.close() }
        await fulfillment(of: [ready], timeout: 15)
        let webView = try XCTUnwrap(mounted.webView)
        _ = try await webView.evaluateJavaScript("window.heightDocumentMarker = 'original'; true")
        let delivered = expectation(description: "Existing document reports to replacement height binding")
        var replacement: CGFloat = 0
        var didDeliver = false
        mounted.replace(HTMLContentView(htmlContent: html,
            contentHeight: Binding(get: { replacement }, set: {
                replacement = $0
                if !didDeliver {
                    didDeliver = true
                    delivered.fulfill()
                }
            })))
        // Production must request a measurement for the new binding; the test
        // never calls reportHeight or changes the unchanged document's layout.
        await fulfillment(of: [delivered], timeout: 5)
        let marker = try await webView.evaluateJavaScript("window.heightDocumentMarker") as? String
        XCTAssertEqual(marker, "original", "Identical HTML/theme must retain the current document")
        XCTAssertEqual(replacement, 400)
        XCTAssertTrue(mounted.webView === webView)
    }

    @MainActor
    private func captureRenderedHeight(in webView: WKWebView, coordinator: HTMLContentView.Coordinator,
        height: Int, theme: String = "light", excludingGeneration: String? = nil,
        afterLoad: (() -> Void)? = nil) async throws -> WKScriptMessage {
        let captured = expectation(description: "Production height envelope captured")
        captured.assertForOverFulfill = false
        let receiver = BridgeMessageCapture(captured) { message in
            guard message.frameInfo.isMainFrame,
                  let payload = message.body as? [String: Any],
                  let generation = payload["generation"] as? String else { return false }
            return generation != excludingGeneration
        }
        webView.configuration.userContentController.add(receiver, contentWorld: .defaultClient, name: "heightChanged")
        defer { webView.configuration.userContentController.removeScriptMessageHandler(forName: "heightChanged", contentWorld: .defaultClient) }
        coordinator.loadContentIfNeeded("<p style='height: \(height)px'>Measured</p>", theme: theme, in: webView)
        afterLoad?()
        await fulfillment(of: [captured], timeout: 15)
        return try XCTUnwrap(receiver.messages.first)
    }

    @MainActor
    private func captureChildFrameHeight(_ payload: Any, in webView: WKWebView) async throws -> WKScriptMessage {
        let captured = expectation(description: "Child-frame height envelope captured")
        let receiver = BridgeMessageCapture(captured) { !$0.frameInfo.isMainFrame }
        let contentController = webView.configuration.userContentController
        contentController.add(receiver, contentWorld: .defaultClient, name: "heightChanged")
        defer { contentController.removeScriptMessageHandler(forName: "heightChanged", contentWorld: .defaultClient) }
        let encodedPayload = String(decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self)
        let script = WKUserScript(
            source: "if (window !== window.top) { window.webkit.messageHandlers.heightChanged.postMessage(\(encodedPayload)); }",
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false,
            in: .defaultClient
        )
        contentController.addUserScript(script)
        _ = try await webView.evaluateJavaScript("""
            (() => {
                const frame = document.createElement('iframe');
                frame.srcdoc = '<p>Child</p>';
                document.body.appendChild(frame);
                return true;
            })()
            """)
        await fulfillment(of: [captured], timeout: 15)
        return try XCTUnwrap(receiver.messages.first)
    }

    @MainActor
    private func captureBridgeMessages(for coordinator: RichTextEditorView.Coordinator,
        childFrame: Bool = false) async throws -> (WKWebView, [WKScriptMessage]) {
        let captured = expectation(description: "Real WebKit bridge messages captured")
        captured.expectedFulfillmentCount = 3
        let receiver = BridgeMessageCapture(captured)
        let configuration = WKWebViewConfiguration()
        let names = ["contentChanged", "editorReady", "heightChanged"]
        for name in names { configuration.userContentController.add(receiver, name: name) }
        let webView = WKWebView(frame: .zero, configuration: configuration)
        defer {
            for name in names { configuration.userContentController.removeScriptMessageHandler(forName: name) }
        }
        let script = """
            <script>
            window.webkit.messageHandlers.contentChanged.postMessage({
                bridgeGeneration: '\(coordinator.bridgeGeneration)',
                contentGeneration: '\(coordinator.contentGeneration)', html: '<p>Retired</p>'
            });
            window.webkit.messageHandlers.editorReady.postMessage({
                bridgeGeneration: '\(coordinator.bridgeGeneration)', pageGeneration: 'captured-page'
            });
            window.webkit.messageHandlers.heightChanged.postMessage(123);
            </script>
            """
        let html = childFrame ? "<iframe srcdoc=\"\(script)\"></iframe>" : script
        webView.loadHTMLString(html, baseURL: nil)
        await fulfillment(of: [captured], timeout: 15)
        XCTAssertEqual(receiver.messages.count, 3)
        return (webView, receiver.messages)
    }

    @MainActor
    private final class EditorMessageRelay: NSObject, WKScriptMessageHandler, @unchecked Sendable {
        let receive: (WKUserContentController, WKScriptMessage) -> Void

        init(_ receive: @escaping (WKUserContentController, WKScriptMessage) -> Void) {
            self.receive = receive
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            receive(controller, message)
        }
    }

    @MainActor
    private final class BridgeMessageCapture: NSObject, WKScriptMessageHandler, @unchecked Sendable {
        let captured: XCTestExpectation
        let acceptsMessage: (WKScriptMessage) -> Bool
        var messages: [WKScriptMessage] = []

        init(_ captured: XCTestExpectation, acceptsMessage: @escaping (WKScriptMessage) -> Bool = { _ in true }) {
            self.captured = captured
            self.acceptsMessage = acceptsMessage
        }

        func userContentController(_ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage) {
            guard acceptsMessage(message) else { return }
            messages.append(message)
            captured.fulfill()
        }
    }

    @MainActor
    private final class MountedEditorView<Content: View> {
        #if os(macOS)
        let host: NSHostingView<Content>
        let window: NSWindow
        #else
        let host: UIHostingController<Content>
        let window: UIWindow
        weak var previousKeyWindow: UIWindow?
        #endif

        init(_ editor: Content) {
            #if os(macOS)
            host = NSHostingView(rootView: editor)
            window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 300),
                styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            #else
            host = UIHostingController(rootView: editor)
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            previousKeyWindow = scene?.windows.first(where: \.isKeyWindow)
            if let scene {
                window = UIWindow(windowScene: scene)
                window.frame = scene.coordinateSpace.bounds
            } else {
                window = UIWindow(frame: CGRect(x: 0, y: 0, width: 500, height: 300))
            }
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.layoutIfNeeded()
            #endif
        }

        func replace(_ editor: Content) {
            host.rootView = editor
            #if os(macOS)
            host.layoutSubtreeIfNeeded()
            #else
            host.view.layoutIfNeeded()
            #endif
        }

        var webView: WKWebView? {
            #if os(macOS)
            var pending: [NSView] = [host]
            #else
            var pending: [UIView] = [host.view]
            #endif
            while let view = pending.popLast() {
                if let webView = view as? WKWebView { return webView }
                pending.append(contentsOf: view.subviews)
            }
            return nil
        }

        func close() {
            #if os(macOS)
            window.contentView = nil
            window.close()
            #else
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
            #endif
        }
    }

    @MainActor
    func testHostedEditorNormalizesBeforeReadinessAndTracksImmediateEdit() async throws {
        let ready = expectation(description: "Editor ready after content initialization")
        let edited = expectation(description: "Immediate editor change reaches draft")
        let store = RichTextEditorSheetDraftStore(htmlContent: "<p>Original</p>")
        let context = EditorContext()
        let editor = RichTextEditorView(
            htmlContent: Binding(
                get: { store.draftHTMLContent },
                set: { html in
                    store.syncFromEditor(html)
                    if html == "<h2>Original</h2><p></p>" { edited.fulfill() }
                }
            ),
            editorContext: context,
            onEditorReady: {
                store.beginTrackingEdits()
                ready.fulfill()
            }
        )
        #if os(macOS)
        let host = NSHostingView(rootView: editor)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 300),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        defer { window.contentView = nil; window.close() }
        #else
        // Package-shaped XCTest runners do not install a scene delegate. Their
        // UIKit window still mounts the real hosting controller and WKWebView.
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let previousKeyWindow = scene?.windows.first(where: \.isKeyWindow)
        let window: UIWindow
        if let scene {
            window = UIWindow(windowScene: scene)
            window.frame = scene.coordinateSpace.bounds
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 500, height: 300))
        }
        let host = UIHostingController(rootView: editor)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }
        #endif
        await fulfillment(of: [ready], timeout: 15)
        XCTAssertEqual(store.originalHTMLContent, "<p>Original</p>")
        XCTAssertFalse(store.hasEdits)
        let webView = try XCTUnwrap(context.webView)
        webView.evaluateJavaScript("window.toggleHeading(2); true") { _, error in
            XCTAssertNil(error)
        }
        await fulfillment(of: [edited], timeout: 2)
        XCTAssertTrue(store.hasEdits)
        XCTAssertEqual(store.commit(), "<h2>Original</h2><p></p>")
    }

    @MainActor
    func testHostedEditorRoundTripsRubyAndKeepsAdjacentText() async throws {
        let ready = expectation(description: "Editor ready")
        let store = RichTextEditorSheetDraftStore(
            htmlContent: "<p><ruby>漢<rt>かん</rt><rp>(</rp><rp>)</rp></ruby>語</p>"
        )
        let context = EditorContext()
        let editor = RichTextEditorView(
            htmlContent: Binding(
                get: { store.draftHTMLContent },
                set: { store.syncFromEditor($0) }
            ),
            editorContext: context,
            onEditorReady: {
                store.beginTrackingEdits()
                ready.fulfill()
            }
        )
        #if os(macOS)
        let host = NSHostingView(rootView: editor)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 300),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        defer { window.contentView = nil; window.close() }
        #else
        // Package-shaped XCTest runners do not install a scene delegate. Their
        // UIKit window still mounts the real hosting controller and WKWebView.
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let previousKeyWindow = scene?.windows.first(where: \.isKeyWindow)
        let window: UIWindow
        if let scene {
            window = UIWindow(windowScene: scene)
            window.frame = scene.coordinateSpace.bounds
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 500, height: 300))
        }
        let host = UIHostingController(rootView: editor)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }
        #endif
        await fulfillment(of: [ready], timeout: 15)

        let content = try await context.webView?.evaluateJavaScript("window.getContent()") as? String
        XCTAssertEqual(content, "<p><ruby>漢<rt>かん</rt><rp>(</rp><rp>)</rp></ruby>語</p>")

        let adjacentText = expectation(description: "Adjacent text survives ruby edit")
        context.webView?.evaluateJavaScript(
            "window.setContent('<p><ruby>漢<rt>かん</rt></ruby>語</p>'); window.getContent();"
        ) { result, error in
            XCTAssertNil(error)
            XCTAssertEqual(result as? String, "<p><ruby>漢<rt>かん</rt></ruby>語</p>")
            adjacentText.fulfill()
        }
        await fulfillment(of: [adjacentText], timeout: 2)
    }
}
#endif
