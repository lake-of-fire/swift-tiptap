//
//  RichTextEditorSheet.swift
//  TipTapSwift
//
//  A ready-to-use sheet for editing HTML content with the TipTap editor.
//  Formatting toolbar appears as a native input accessory view above the keyboard.
//

import SwiftUI
import Combine
import Foundation

/// A sheet that wraps ``RichTextEditorView`` with Cancel / Done toolbar buttons.
///
/// A native formatting toolbar appears above the keyboard automatically via
/// the ``EditorContext`` input accessory view.
///
/// Works on a local copy of the content and only commits changes on "Done".
///
/// ```swift
/// .sheet(isPresented: $showEditor) {
///     RichTextEditorSheet(htmlContent: $description)
/// }
/// ```
public struct RichTextEditorSheet: View {
    @Binding var htmlContent: String
    @Environment(\.dismiss) private var dismiss

    @StateObject private var draftStore: RichTextEditorSheetDraftStore
    @State private var draftTitle: String
    @State private var isEditorReady = false
    @State private var editorAttempt = UUID()
    @State private var editorFailure: RichTextEditorFailure?
    @State private var isPresentingDiscardConfirmation = false
    @State private var isPresentingSaveError = false
    @StateObject private var editorContext = EditorContext()
    @State private var linkURL = ""
    @State private var imageURL = ""

    private let originalTitle: String
    private let navigationTitleBinding: Binding<String>?
    private let placeholder: String?
    private let normalizeOnSave: (String) -> String
    private let onCancel: (() -> Void)?
    private let onSave: ((String, String) -> Void)?

    /// Creates a rich text editor sheet.
    /// - Parameters:
    ///   - htmlContent: Binding to the HTML string to edit.
    ///   - title: Navigation bar title.
    ///   - placeholder: Placeholder shown when editor is empty.
    public init(
        htmlContent: Binding<String>,
        title: String = "Description",
        placeholder: String? = nil,
        normalizeOnSave: @escaping (String) -> String = { $0 },
        onCancel: (() -> Void)? = nil,
        onSave: ((String, String) -> Void)? = nil
    ) {
        self._htmlContent = htmlContent
        self._draftStore = StateObject(wrappedValue: RichTextEditorSheetDraftStore(htmlContent: htmlContent.wrappedValue))
        self._draftTitle = State(initialValue: title)
        self.originalTitle = title
        self.navigationTitleBinding = nil
        self.placeholder = placeholder
        self.normalizeOnSave = normalizeOnSave
        self.onCancel = onCancel
        self.onSave = onSave
    }

    /// Creates a rich text editor sheet with a bound navigation title.
    /// - Parameters:
    ///   - htmlContent: Binding to the HTML string to edit.
    ///   - title: Binding to the navigation bar title text.
    ///   - placeholder: Placeholder shown when editor is empty.
    public init(
        htmlContent: Binding<String>,
        title: Binding<String>,
        placeholder: String? = nil,
        normalizeOnSave: @escaping (String) -> String = { $0 },
        onCancel: (() -> Void)? = nil,
        onSave: ((String, String) -> Void)? = nil
    ) {
        self._htmlContent = htmlContent
        self._draftStore = StateObject(wrappedValue: RichTextEditorSheetDraftStore(htmlContent: htmlContent.wrappedValue))
        self._draftTitle = State(initialValue: title.wrappedValue)
        self.originalTitle = title.wrappedValue
        self.navigationTitleBinding = title
        self.placeholder = placeholder
        self.normalizeOnSave = normalizeOnSave
        self.onCancel = onCancel
        self.onSave = onSave
    }

    private var resolvedTitleForSave: String {
        Self.resolvedCommittedTitle(draftTitle: draftTitle, fallbackTitle: originalTitle)
    }

    static func resolvedCommittedTitle(draftTitle: String, fallbackTitle: String) -> String {
        let trimmedDraft = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedDraft.isEmpty {
            return trimmedDraft
        }
        let trimmedFallback = fallbackTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedFallback.isEmpty ? fallbackTitle : trimmedFallback
    }

    static func acceptedRename(
        _ newTitle: String, currentTitle: String, originalTitle: String, isSaving: Bool
    ) -> String? {
        guard !isSaving else { return nil }
        let fallback = currentTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? originalTitle
            : currentTitle
        return resolvedCommittedTitle(draftTitle: newTitle, fallbackTitle: fallback)
    }

    static func hasTitleEdits(draftTitle: String, originalTitle: String) -> Bool {
        resolvedCommittedTitle(draftTitle: draftTitle, fallbackTitle: originalTitle)
            != resolvedCommittedTitle(draftTitle: originalTitle, fallbackTitle: originalTitle)
    }

    private var hasEdits: Bool {
        draftStore.hasEdits || Self.hasTitleEdits(draftTitle: draftTitle, originalTitle: originalTitle)
    }

    public var body: some View {
        editorNavigationContainer {
            applyNavigationTitle(editorContent)
        }
    }

    @ViewBuilder
    private var editorContent: some View {
        let attempt = editorAttempt
        ZStack {
            RichTextEditorView(
                htmlContent: Binding(
                    get: { draftStore.draftHTMLContent },
                    set: { if editorAttempt == attempt { draftStore.syncFromEditor($0) } }
                ),
                placeholder: placeholder,
                editorContext: editorContext,
                onEditorFailure: { failure in
                    guard editorAttempt == attempt else { return }
                    draftStore.cancelPendingSave()
                    isEditorReady = false
                    editorFailure = failure
                },
                onEditorReady: {
                    guard editorAttempt == attempt else { return }
                    editorFailure = nil
                    draftStore.beginTrackingEdits()
                    withAnimation(.easeIn(duration: 0.2)) {
                        isEditorReady = true
                    }
                }
            )
            .id(attempt)
            .opacity(isEditorReady ? 1 : 0)
            .allowsHitTesting(isEditorReady && !draftStore.isSaving)

            if let editorFailure {
                VStack(spacing: 12) {
                    Text(editorFailure.localizedDescription)
                        .multilineTextAlignment(.center)
                    Button("Try Again") {
                        draftStore.cancelPendingSave()
                        editorAttempt = UUID()
                        self.editorFailure = nil
                    }
                    .accessibilityIdentifier("RichTextEditor.Retry")
                }
                .padding()
            } else if !isEditorReady {
                ProgressView()
                    .tint(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
#if canImport(UIKit)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .interactiveDismissDisabled(hasEdits || draftStore.isSaving)
        .onDisappear {
            draftStore.endSave()
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                cancelButton
                    .accessibilityIdentifier("RichTextEditor.Cancel")
            }
            ToolbarItem(placement: .principal) {
                if navigationTitleBinding != nil {
                    if #available(iOS 16.0, macOS 13.0, *) {
                        HStack(spacing: 6) {
                            Text(draftTitle)
                                .font(.headline)
                                .lineLimit(1)
                            RenameButton()
                                .disabled(draftStore.isSaving)
                                .accessibilityIdentifier("RichTextEditor.Rename")
                        }
                    }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                doneButton
                    .disabled(draftStore.isSaving)
                    .accessibilityIdentifier("RichTextEditor.Save")
            }
        }
        .confirmationDialog("Discard Changes?", isPresented: $isPresentingDiscardConfirmation, titleVisibility: .visible) {
            Button("Discard Changes", role: .destructive) {
                performCancel()
            }
            Button("Keep Editing", role: .cancel) { }
        } message: {
            Text("Your changes haven’t been saved.")
        }
        .alert("Couldn’t Save", isPresented: $isPresentingSaveError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("The editor’s latest changes couldn’t be read. Try saving again when the editor is ready.")
        }
        .alert("Add Link", isPresented: $editorContext.isLinkAlertPresented) {
            TextField("URL, email, or phone number", text: $linkURL)
#if canImport(UIKit)
                .textInputAutocapitalization(.never)
#endif
            Button("Add") {
                if !linkURL.isEmpty {
                    editorContext.setLink(url: linkURL.autoDetectedLink)
                }
                linkURL = ""
            }
            Button("Remove Link", role: .destructive) {
                editorContext.removeLink()
                linkURL = ""
            }
            Button("Cancel", role: .cancel) {
                linkURL = ""
            }
        } message: {
            Text("Auto-detects links, emails, and phone numbers")
        }
        .alert("Add Image", isPresented: $editorContext.isImageAlertPresented) {
            TextField("https://example.com/image.jpg", text: $imageURL)
#if canImport(UIKit)
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
#endif
            Button("Insert") {
                if !imageURL.isEmpty {
                    editorContext.insertImage(url: imageURL)
                }
                imageURL = ""
            }
            Button("Cancel", role: .cancel) {
                imageURL = ""
            }
        }
    }

    @ViewBuilder
    private var cancelButton: some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            Button(role: .cancel) {
                handleCancel()
            }
            .tint(.primary)
        } else {
            Button("Cancel") {
                handleCancel()
            }
        }
    }

    @ViewBuilder
    private var doneButton: some View {
        if hasEdits || draftStore.isSaving {
            if #available(iOS 26.0, macOS 26.0, *) {
                Button(role: .confirm) {
                    performSave()
                }
            } else {
                Button("Done") {
                    performSave()
                }
            }
        }
    }

    private func handleCancel() {
        guard !draftStore.didCompleteSave else { return }
        draftStore.cancelPendingSave()
        if hasEdits {
            isPresentingDiscardConfirmation = true
        } else {
            performCancel()
        }
    }

    private func performCancel() {
        draftStore.cancel()
        onCancel?()
        dismiss()
    }

    private func performSave() {
        isPresentingSaveError = false
        draftStore.save(title: resolvedTitleForSave, using: editorContext, normalizingWith: normalizeOnSave) { result in
            switch result {
            case let .ready(title, html):
                draftTitle = title
                htmlContent = html
                navigationTitleBinding?.wrappedValue = title
                onSave?(title, html)
                dismiss()
            case .editorUnavailable:
                isPresentingSaveError = true
            }
        }
    }

    @ViewBuilder
    private func editorNavigationContainer<Content: View>(@ViewBuilder content: @escaping () -> Content) -> some View {
        if #available(iOS 16.0, macOS 13.0, *) {
            NavigationStack {
                content()
            }
        } else {
            NavigationView {
                content()
            }
        }
    }

    @ViewBuilder
    private func applyNavigationTitle<Content: View>(_ content: Content) -> some View {
        if navigationTitleBinding != nil {
            if #available(iOS 16.0, macOS 13.0, *) {
                content
                    .navigationTitle(
                        Binding(
                            get: { draftTitle },
                            set: { newTitle in
                                guard let title = Self.acceptedRename(
                                    newTitle, currentTitle: draftTitle, originalTitle: originalTitle,
                                    isSaving: draftStore.isSaving
                                ) else { return }
                                draftTitle = title
                            }
                        )
                    )
            } else {
                content.navigationTitle(draftTitle)
            }
        } else {
            content.navigationTitle(draftTitle)
        }
    }
}

@MainActor
final class RichTextEditorSheetDraftStore: ObservableObject {
    enum SaveResult {
        case ready(title: String, html: String)
        case editorUnavailable
    }

    private struct SaveRequest {
        let id: UUID
        let editorContext: EditorContext
        var didComplete = false
    }

    private(set) var originalHTMLContent: String
    @Published var draftHTMLContent: String
    private var saveRequest: SaveRequest?
    private var isTrackingEdits = false
    private var editorBaselineHTMLContent: String?

    init(htmlContent: String) {
        self.originalHTMLContent = htmlContent
        self.draftHTMLContent = htmlContent
    }

    var hasEdits: Bool {
        hasEdits(in: draftHTMLContent)
    }

    var isSaving: Bool {
        saveRequest != nil
    }

    var didCompleteSave: Bool {
        saveRequest?.didComplete == true
    }

    private func hasEdits(in html: String) -> Bool {
        guard isTrackingEdits else { return false }
        return !RichTextEditorView.hasIdenticalHTMLBytes(html, editorBaselineHTMLContent ?? originalHTMLContent)
    }

    func syncFromEditor(_ htmlContent: String) {
        if !isTrackingEdits {
            editorBaselineHTMLContent = htmlContent
        }
        draftHTMLContent = htmlContent
    }

    func beginTrackingEdits() {
        guard !isTrackingEdits else { return }
        editorBaselineHTMLContent = draftHTMLContent
        isTrackingEdits = true
    }

    func beginTrackingEditsForTests() {
        beginTrackingEdits()
    }

    func commit(normalizingWith normalize: (String) -> String = { $0 }) -> String {
        commit(draftHTMLContent, normalizingWith: normalize)
    }

    private func commit(_ editorHTML: String, normalizingWith normalize: (String) -> String) -> String {
        normalize(hasEdits(in: editorHTML) ? editorHTML : originalHTMLContent)
    }

    func save(
        title: String,
        using editorContext: EditorContext,
        normalizingWith normalize: @escaping (String) -> String = { $0 },
        completion: @escaping (SaveResult) -> Void
    ) {
        guard !isSaving else { return }
        let requestID = UUID()
        saveRequest = SaveRequest(id: requestID, editorContext: editorContext)
        // Change ownership before notifying observers that can call back in.
        objectWillChange.send()
        guard saveRequest?.id == requestID else { return }

        let capturesEditor = isTrackingEdits
        let finish: @MainActor (String?) -> Void = { [weak self] snapshot in
            guard let self, self.saveRequest?.id == requestID else { return }
            guard let snapshot else {
                self.endSave { completion(.editorUnavailable) }
                return
            }
            // Do not replay the snapshot through the editor binding. If the
            // mirrored edit is still in flight, that could reload the document.
            let html = self.commit(snapshot, normalizingWith: normalize)
            guard self.saveRequest?.id == requestID else { return }
            guard !capturesEditor || editorContext.ownsSaveCapture(requestID) else {
                self.endSave { completion(.editorUnavailable) }
                return
            }
            // Keep input suspended until the successful sheet actually disappears.
            self.saveRequest?.didComplete = true
            completion(.ready(title: title, html: html))
        }
        if capturesEditor {
            editorContext.captureHTMLForSave(requestID, completion: finish)
        } else {
            // Before first readiness only the native title can be edited.
            finish(originalHTMLContent)
        }
    }

    func cancelPendingSave() {
        guard !didCompleteSave else { return }
        endSave()
    }

    func endSave(then completion: () -> Void = {}) {
        guard let saveRequest else { return }
        self.saveRequest = nil
        saveRequest.editorContext.releaseSaveCapture(saveRequest.id)
        completion()
        objectWillChange.send()
    }

    func cancel() {
        cancelPendingSave()
        draftHTMLContent = originalHTMLContent
        editorBaselineHTMLContent = originalHTMLContent
    }
}
