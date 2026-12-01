import BetterGuestsUI
import SwiftUI

struct CancellationSection: View {
    let model: TripModel

    @State private var confirms = false
    @State private var reports = LaunchOptions.flag("reporting")

    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            if model.cancellationFailed {
                BGButton("Load cancel and refund details", variant: .secondary, size: .md, fullWidth: true) {
                    Task { await model.retryCancellation() }
                }
            }
            if let options = model.cancellation { sections(options) }
        }
        .onChange(of: model.cancellation == nil, initial: true) {
            if LaunchOptions.flag("cancelbooking"), model.cancellation?.canCancel == true {
                Transaction.still { confirms = true }
            }
        }
    }

    @ViewBuilder
    private func sections(_ options: CancellationOptions) -> some View {
        if let headline = options.cancelledHeadline, let summary = options.cancelledSummary {
            TripPart(title: headline) {
                Text(summary).font(BGFont.sans(15))
            }
        }
        if let report = options.report, let summary = options.reportSummary {
            TripPart(title: report.isResolved ? "Report reviewed" : "Problem reported") {
                Text(report.details).font(BGFont.sans(15))
                Text(summary).font(BGFont.sans(15))
            }
        }
        if options.canReport, let closes = options.reportClosesAt {
            TripPart(title: "Something wrong?") {
                Text("Report entry or listing problems by \(Dates.moment(closes, timeZone: timeZone)).")
                    .font(BGFont.sans(15))
                BGButton("Report a problem", variant: .secondary, size: .md, fullWidth: true) { reports = true }
                    .padding(.top, 4)
            }
            .sheet(isPresented: $reports) {
                ProblemSheet(model: model) { reports = false }
            }
        }
        if options.canCancel {
            BGButton("Cancel booking", variant: .ghost, size: .md, fullWidth: true) {
                Transaction.still { confirms = true }
            }
            .modifier(PlainConfirmation(
                isPresented: $confirms,
                title: "Cancel this booking?",
                message: options.warning(timeZone: timeZone),
                confirmLabel: "Cancel booking",
                cancelLabel: "Keep booking",
                busyLabel: "Cancelling…",
                isBusy: model.isCancelling
            ) {
                Task {
                    _ = await model.cancelStay()
                    Transaction.still { confirms = false }
                }
            })
        }
    }

    private var timeZone: String { model.stay?.timeZone ?? TimeZone.current.identifier }
}

private struct ProblemSheet: View {
    let model: TripModel
    let close: () -> Void

    @State private var details = ""
    @FocusState private var isWriting: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.control) {
                BGTopBar("Report a problem", isHeading: true, onBack: close, isClose: true)
                Text("What happened?").font(BGFont.sans(15, weight: .medium))
                TextEditor(text: $details)
                    .focused($isWriting)
                    .font(BGFont.sans(16))
                    .scrollContentBackground(.hidden)
                    .frame(height: 140)
                    .padding(10)
                    .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: BGRadius.input, style: .continuous))
                    .accessibilityLabel(Text("What happened?"))
                    .onChange(of: details) {
                        if details.count > TripNotice.maximumReport {
                            details = String(details.prefix(TripNotice.maximumReport))
                        }
                    }
                BGButton("Send report", isLoading: model.isCancelling, fullWidth: true) {
                    Task {
                        if await model.report(details) { close() }
                    }
                }
                .disabled(details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .foregroundStyle(BGColor.ink)
            .padding(BGSpace.card)
        }
        .onAppear { isWriting = true }
        .presentationDetents([.medium, .large])
        .presentationBackground(BGColor.ground)
        .presentationCornerRadius(BGRadius.sheet)
        .presentationDragIndicator(.visible)
    }
}
