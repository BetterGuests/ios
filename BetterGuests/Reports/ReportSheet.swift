import BetterGuestsUI
import SwiftUI

struct ReportSheet: View {
    let subject: ReportSubject
    let api: MemberAPI
    let close: () -> Void

    @State private var reason: ReportReason?
    @State private var details = ""
    @State private var isSending = false
    @State private var sent = false
    @State private var problem: String?
    @FocusState private var isWriting: Bool

    private var canSend: Bool {
        reason != nil && !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.control) {
                BGTopBar(LocalizedStringKey(subject.target.title), isHeading: true, onBack: close, isClose: true)
                if sent { thanks } else { form }
            }
            .foregroundStyle(BGColor.ink)
            .padding(BGSpace.card)
        }
        .presentationDetents([.large])
        .presentationBackground(BGColor.ground)
        .presentationCornerRadius(BGRadius.sheet)
        .presentationDragIndicator(.visible)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            Text("What is the problem?").font(BGFont.sans(15, weight: .medium))
            VStack(spacing: 0) {
                ForEach(subject.target.reasons) { option in
                    Button { reason = option } label: {
                        HStack(spacing: 12) {
                            Text(option.label).font(BGFont.sans(16)).multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Image(systemName: reason == option ? "largecircle.fill.circle" : "circle")
                        }
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(reason == option ? .isSelected : [])
                    .overlay(alignment: .bottom) { BGColor.hairline.frame(height: 1) }
                }
            }
            Text("Tell us what happened").font(BGFont.sans(15, weight: .medium))
            TextEditor(text: $details)
                .focused($isWriting)
                .font(BGFont.sans(16))
                .scrollContentBackground(.hidden)
                .frame(height: 140)
                .padding(10)
                .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: BGRadius.input, style: .continuous))
                .accessibilityLabel(Text("Tell us what happened"))
                .onChange(of: details) {
                    if details.count > ReportLimits.maximumDetails {
                        details = String(details.prefix(ReportLimits.maximumDetails))
                    }
                }
            if let problem {
                Text(problem).font(BGFont.sans(14)).foregroundStyle(BGColor.ink2)
            }
            BGButton("Send report", isLoading: isSending, fullWidth: true) { Task { await send() } }
                .disabled(!canSend)
        }
    }

    private var thanks: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            Text("Thanks. We got your report.").font(BGFont.sans(19, weight: .medium))
            Text("Our team will take a look. We will not tell them it was you.")
                .font(BGFont.sans(15))
                .foregroundStyle(BGColor.ink2)
            BGButton("Done", variant: .secondary, fullWidth: true) { close() }
        }
        .onAppear { AccessibilityNotification.Announcement("Report sent").post() }
    }

    private func send() async {
        guard let reason else { return }
        isSending = true
        problem = nil
        defer { isSending = false }
        do {
            try await api.fileReport(ReportRequest(subject: subject, reason: reason, details: details))
            sent = true
        } catch let error as APIError where error.status == 409 {
            problem = "You already reported this. We are looking into it."
        } catch {
            problem = APIError.reason(for: error)
        }
    }
}
