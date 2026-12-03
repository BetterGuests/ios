import BetterGuestsUI
import SwiftUI

struct ReportSheet: View {
    let name: String
    let target: String
    let conversationID: String
    let api: MemberAPI
    let done: () -> Void

    @State private var reason: ReportReason?
    @State private var details = ""
    @State private var isSending = false
    @State private var failure: String?
    @State private var sent = false

    private static let limit = 4000

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.card) {
                Text(sent ? "Thanks for telling us" : "Report \(name)")
                    .font(BGFont.sans(24, weight: .semibold, relativeTo: .title2))
                    .tracking(-0.5)
                    .accessibilityAddTraits(.isHeader)
                if sent {
                    Text("We will look at this. We do not tell \(name) who reported them.")
                        .font(BGFont.sans(16))
                    BGButton("Done", fullWidth: true) { done() }
                } else {
                    form
                }
            }
            .foregroundStyle(BGColor.ink)
            .padding(20)
        }
        .background(BGColor.ground)
    }

    @ViewBuilder
    private var form: some View {
        VStack(spacing: 0) {
            ForEach(ReportReason.allCases) { option in
                Button { reason = option } label: {
                    HStack {
                        Text(option.label).font(BGFont.sans(16))
                        Spacer()
                        Image(systemName: reason == option ? "largecircle.fill.circle" : "circle")
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(reason == option ? .isSelected : [])
            }
        }
        TextField("Tell us more (optional)", text: $details, axis: .vertical)
            .lineLimit(3...8)
            .font(BGFont.sans(16))
            .padding(12)
            .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .onChange(of: details) { _, value in
                if value.count > Self.limit { details = String(value.prefix(Self.limit)) }
            }
        if let failure { BGBanner(.error, message: failure) }
        BGButton("Send report", isLoading: isSending, fullWidth: true) { Task { await send() } }
            .disabled(reason == nil)
    }

    private func send() async {
        guard let reason else { return }
        isSending = true
        failure = nil
        defer { isSending = false }
        do {
            try await api.report(ReportSubmission(
                target: target,
                reason: reason.rawValue,
                details: details.trimmingCharacters(in: .whitespacesAndNewlines),
                conversationId: conversationID
            ))
            sent = true
        } catch {
            failure = ProfileImage.describe(error)
        }
    }
}
