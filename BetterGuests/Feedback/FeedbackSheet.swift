import BetterGuestsUI
import PhotosUI
import SwiftUI

struct FeedbackSheet: View {
    let api: MemberAPI
    let kind: FeedbackKind
    let page: String
    let close: () -> Void

    @State private var chosenKind: FeedbackKind
    @State private var step = FeedbackStep.general
    @State private var message = ""
    @State private var photo: PhotosPickerItem?
    @State private var screenshot: Data?
    @State private var screenshotPreview: UIImage?
    @State private var isSending = false
    @State private var sent = false
    @State private var problem: String?
    @FocusState private var isWriting: Bool

    init(api: MemberAPI, kind: FeedbackKind = .bug, page: String = "/app", close: @escaping () -> Void) {
        self.api = api
        self.kind = kind
        self.page = page
        self.close = close
        self._chosenKind = State(initialValue: kind)
    }

    private var canSend: Bool {
        !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.control) {
                BGTopBar("Send feedback", isHeading: true, onBack: close, isClose: true)
                if sent { thanks } else { form }
            }
            .foregroundStyle(BGColor.ink)
            .padding(BGSpace.card)
        }
        .presentationDetents([.large])
        .presentationBackground(BGColor.ground)
        .presentationCornerRadius(BGRadius.sheet)
        .presentationDragIndicator(.visible)
        .onChange(of: photo) { Task { await loadPhoto() } }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            Picker("Kind", selection: $chosenKind) {
                ForEach(FeedbackKind.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            HStack {
                Text("Where did it happen?").font(BGFont.sans(15, weight: .medium))
                Spacer()
                Picker("Where did it happen?", selection: $step) {
                    ForEach(FeedbackStep.allCases) { Text($0.label).tag($0) }
                }
                .tint(BGColor.ink)
            }
            Text(chosenKind == .bug ? "What went wrong?" : "What is your idea?")
                .font(BGFont.sans(15, weight: .medium))
            TextEditor(text: $message)
                .focused($isWriting)
                .font(BGFont.sans(16))
                .scrollContentBackground(.hidden)
                .frame(height: 140)
                .padding(10)
                .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: BGRadius.input, style: .continuous))
                .accessibilityLabel(Text(chosenKind == .bug ? "What went wrong?" : "What is your idea?"))
                .onChange(of: message) {
                    if message.count > FeedbackLimits.maximumMessage {
                        message = String(message.prefix(FeedbackLimits.maximumMessage))
                    }
                }
            screenshotPicker
            if let problem {
                Text(problem).font(BGFont.sans(14)).foregroundStyle(BGColor.ink2)
            }
            BGButton("Send", isLoading: isSending, fullWidth: true) { Task { await send() } }
                .disabled(!canSend)
        }
    }

    @ViewBuilder
    private var screenshotPicker: some View {
        if let screenshotPreview {
            HStack(spacing: 12) {
                Image(uiImage: screenshotPreview)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: BGRadius.input, style: .continuous))
                    .accessibilityLabel(Text("Screenshot attached"))
                Spacer()
                BGButton("Remove", variant: .ghost, size: .sm) {
                    photo = nil
                    screenshot = nil
                    self.screenshotPreview = nil
                }
            }
        } else {
            PhotosPicker(selection: $photo, matching: .images) {
                Label("Add a screenshot (optional)", systemImage: "photo")
                    .font(BGFont.sans(15, weight: .medium))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .overlay {
                        RoundedRectangle(cornerRadius: BGRadius.input, style: .continuous)
                            .strokeBorder(BGColor.hairline, lineWidth: 1)
                    }
            }
        }
    }

    private var thanks: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            Text("Thank you. We read every note.").font(BGFont.sans(19, weight: .medium))
            BGButton("Done", variant: .secondary, fullWidth: true) { close() }
        }
        .onAppear { AccessibilityNotification.Announcement("Feedback sent").post() }
    }

    private func loadPhoto() async {
        guard let photo else { return }
        problem = nil
        guard let data = try? await photo.loadTransferable(type: Data.self),
              let image = UIImage(data: data),
              let shrunk = FeedbackLimits.screenshotData(from: image) else {
            self.photo = nil
            problem = "That picture could not be attached. Try another one."
            return
        }
        screenshot = shrunk
        screenshotPreview = image
    }

    private func send() async {
        isSending = true
        problem = nil
        defer { isSending = false }
        do {
            try await api.sendFeedback(
                FeedbackRequest(kind: chosenKind, step: step, message: message, page: page, screenshot: screenshot)
            )
            sent = true
        } catch {
            problem = APIError.reason(for: error)
        }
    }
}
