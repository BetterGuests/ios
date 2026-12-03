import BetterGuestsUI
import PhotosUI
import SwiftUI
import UIKit

/// The ID check, start to finish: terms, photos, sending and the result.
/// `onFinish` reports whether the account ended up verified or already was.
struct IDVerificationView: View {
    @State private var model: IDVerificationModel
    let onFinish: (Bool) -> Void

    @Environment(\.dismiss) private var dismiss

    init(api: MemberAPI, updating: Bool = false, claiming token: String? = nil, onFinish: @escaping (Bool) -> Void = { _ in }) {
        _model = State(initialValue: IDVerificationModel(api: api, updating: updating))
        self.onFinish = onFinish
        self.token = token
    }

    private let token: String?

    var body: some View {
        VStack(spacing: 0) {
            BGTopBar(topTitle, isHeading: true, onBack: back, isClose: model.previous == nil)
                .padding(.horizontal, 16)
                .padding(.top, 16)
            ScrollView {
                VStack(alignment: .leading, spacing: BGSpace.control) {
                    content
                }
                .foregroundStyle(BGColor.ink)
                .frame(maxWidth: 560, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, BGSpace.control)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .background(BGColor.ground)
        .task {
            if let token { await model.claim(token: token) } else { await model.load() }
        }
        .onChange(of: model.phase) { _, phase in
            if phase == .alreadyVerified { finish(verified: true) }
        }
        .errorToast(model.phase == .capture ? model.message : nil)
    }

    private var topTitle: String {
        model.phase == .capture ? model.title : (model.replacing ? "Update your ID" : "Verify your ID")
    }

    private func back() {
        if model.phase == .capture, model.previous != nil { model.goBack() } else { finish(verified: false) }
    }

    private func finish(verified: Bool) {
        onFinish(verified)
        dismiss()
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading, .alreadyVerified:
            BGBrandLoader().frame(maxWidth: .infinity).padding(.top, 40)
        case .disclosure:
            IDDisclosureView(model: model)
        case .capture:
            IDCaptureView(model: model, onCancelled: { finish(verified: false) })
        case .result:
            if let session = model.session {
                IDResultView(
                    model: model,
                    session: session,
                    done: { finish(verified: session.state == .verified) }
                )
            }
        }
    }
}

// MARK: - Terms

private struct IDDisclosureView: View {
    @Bindable var model: IDVerificationModel

    var body: some View {
        if let items = model.disclosure, model.termsFailure == nil {
            Text("Before you start")
                .font(BGFont.sans(24, weight: .medium, relativeTo: .title2))
                .accessibilityAddTraits(.isHeader)
            if model.replacing {
                Text("Your current ID stays verified during review.")
                    .font(BGFont.sans(15))
                    .foregroundStyle(BGColor.ink2)
            }
            VStack(alignment: .leading, spacing: 14) {
                ForEach(items, id: \.heading) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.heading).font(BGFont.sans(15, weight: .semibold))
                        Text(item.body).font(BGFont.sans(15)).foregroundStyle(BGColor.ink2)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            BGDivider()
            BGCheckbox(isChecked: $model.consented) {
                Text(IDDisclosure.consentLabel)
            }
            if let message = model.message { BGBanner(.error, message: LocalizedStringKey(message)) }
            BGButton("Continue", variant: .accent, isLoading: model.starting, fullWidth: true) {
                Task { await model.start() }
            }
            .disabled(!model.consented)
            Text("Agreeing here is separate from our Terms. You can cancel at any time before sending.")
                .font(BGFont.sans(13))
                .foregroundStyle(BGColor.ink2)
        } else if let failure = model.termsFailure {
            BGBanner(.error, message: LocalizedStringKey(failure))
            BGButton("Try again", variant: .secondary, size: .md, fullWidth: true) {
                Task { await model.retry() }
            }
        }
    }
}

// MARK: - Capture

private struct IDCaptureView: View {
    @Bindable var model: IDVerificationModel
    let onCancelled: () -> Void

    @State private var camera: IDSide?
    @State private var library: PhotosPickerItem?
    @State private var confirmsCancel = false

    private var position: String {
        "Step \((model.steps.firstIndex(of: model.step) ?? 0) + 1) of \(model.steps.count)"
    }

    var body: some View {
        Text(position)
            .font(BGFont.sans(13))
            .foregroundStyle(BGColor.ink3)
        switch model.step {
        case .kind: kind
        case .issuer: issuer
        case .side(let side): shot(side)
        case .review: review
        }
    }

    // Which ID

    private var kind: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            Text("Which ID are you using?").font(BGFont.sans(16, weight: .semibold))
            ForEach(IDDocumentType.allCases) { type in
                Button { model.chooseKind(type) } label: {
                    HStack {
                        Text(type.label).font(BGFont.sans(16))
                        Spacer()
                        BGCheckMark(isChecked: model.effectiveKind == type)
                    }
                    .padding(BGSpace.control)
                    .frame(maxWidth: .infinity)
                    .liftedCard(radius: BGRadius.chip)
                }
                .buttonStyle(BGPressStyle())
                .disabled(model.isLocked)
                .accessibilityAddTraits(model.effectiveKind == type ? .isSelected : [])
            }
            BGButton("Continue", variant: .accent, fullWidth: true) {
                model.go(model.askIssuer ? .issuer : IDFlow.nextOpenStep(sides: model.sides, uploaded: model.session?.sidesUploaded ?? []))
            }
        }
    }

    // Where it was issued

    private var issuer: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            Text("State that issued it").font(BGFont.sans(15, weight: .semibold))
            Picker("State that issued it", selection: $model.issuer) {
                Text("Choose a state").tag("")
                ForEach(IDFlow.issuers, id: \.code) { Text($0.name).tag($0.code) }
            }
            .pickerStyle(.menu)
            .tint(BGColor.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(BGSpace.control)
            .liftedCard(radius: BGRadius.chip)
            if model.needsPassport {
                BGBanner(.info, title: "Use your passport", message: LocalizedStringKey("\(model.issuerName) law limits recording driver’s licenses."))
                if !model.isLocked {
                    BGButton("Switch to passport", variant: .accent, fullWidth: true) { model.usePassport() }
                }
            } else {
                if !model.issuer.isEmpty {
                    if IDFlow.readsBarcode(issuer: model.issuer, skip: false) {
                        BGCheckbox(isChecked: $model.skipBarcode) {
                            Text("Don’t read my barcode. Review the front instead.")
                        }
                    } else {
                        Text("Front only. We don’t read \(model.issuerName) barcodes.")
                            .font(BGFont.sans(14))
                            .foregroundStyle(BGColor.ink2)
                    }
                }
                BGButton("Continue", variant: .accent, fullWidth: true) { model.advance() }
                    .disabled(model.issuerBlocks)
            }
        }
    }

    // One photo

    private func shot(_ side: IDSide) -> some View {
        let added = model.session?.sidesUploaded.contains(side) == true
        let sending = model.uploading == side
        return VStack(alignment: .leading, spacing: BGSpace.control) {
            frame(for: side)
                .overlay { if sending { ProgressView() } }
            Text(added ? "Added" : side.hint)
                .font(BGFont.sans(15))
                .foregroundStyle(BGColor.ink2)
            ForEach(model.tips[side] ?? [], id: \.self) { tip in
                Text(tip).font(BGFont.sans(14, weight: .medium)).foregroundStyle(BGColor.error)
            }
            if added {
                BGButton("Continue", variant: .accent, fullWidth: true) { model.advance() }
            }
            BGButton(
                added ? "Retake" : (side == .selfie ? "Take selfie" : "Take photo"),
                variant: added ? .secondary : .accent,
                isLoading: sending,
                fullWidth: true
            ) { openCamera(side) }
            .disabled(model.uploading != nil)
            PhotosPicker(selection: $library, matching: .images) {
                Text("Choose a photo instead")
                    .font(BGFont.sans(15, weight: .medium))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .disabled(model.uploading != nil)
            .accessibilityHint(Text("For when you can’t use the camera"))
        }
        .fullScreenCover(item: $camera) { side in
            CameraPicker(useFrontCamera: side == .selfie) { image in
                camera = nil
                if let image { Task { await model.upload(image, side: side) } }
            }
            .ignoresSafeArea()
        }
        .onChange(of: library) { _, item in
            guard let item else { return }
            library = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                    BGErrorToast.show("We couldn’t open that photo. Try another.")
                    return
                }
                await model.upload(image, side: side)
            }
        }
    }

    private func frame(for side: IDSide) -> some View {
        BGColor.sand
            .aspectRatio(side == .selfie ? 3 / 4 : 85.6 / 53.98, contentMode: .fit)
            .overlay {
                if let image = model.previews[side] {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .accessibilityLabel(Text("Your \(side.name.lowercased()) photo"))
                } else {
                    Image(systemName: side == .selfie ? "person.crop.circle" : "person.text.rectangle")
                        .font(.system(size: 56, weight: .light))
                        .foregroundStyle(BGColor.ink3)
                        .accessibilityHidden(true)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: BGRadius.photo, style: .continuous))
            .frame(maxHeight: 360)
    }

    private func openCamera(_ side: IDSide) {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            camera = side
        } else {
            BGErrorToast.show("Camera did not open. Choose a photo instead.")
        }
    }

    // Check and send

    private var review: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            ForEach(model.sides, id: \.self) { side in
                let added = model.session?.sidesUploaded.contains(side) == true
                HStack(spacing: 12) {
                    if let image = model.previews[side] {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 64, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(side.name).font(BGFont.sans(15, weight: .semibold))
                        Text(added ? "Added" : "Needed")
                            .font(BGFont.sans(13))
                            .foregroundStyle(added ? BGColor.ink2 : BGColor.error)
                    }
                    Spacer()
                    BGButton(added ? "Retake" : "Add", variant: .ghost, size: .sm) { model.go(.side(side)) }
                        .disabled(model.busy)
                        .accessibilityLabel(Text("\(added ? "Retake" : "Add") \(side.name.lowercased())"))
                }
                BGDivider()
            }
            if let message = model.message { BGBanner(.error, message: LocalizedStringKey(message)) }
            BGButton("Send for review", variant: .accent, isLoading: model.busy, fullWidth: true) {
                Task { await model.send() }
            }
            .disabled(!model.ready)
            BGButton("Cancel check", variant: .ghost, size: .md, fullWidth: true) { confirmsCancel = true }
                .disabled(model.busy)
            Text("Your photos are deleted after the check. We don’t keep your name, document number or birth date.")
                .font(BGFont.sans(13))
                .foregroundStyle(BGColor.ink2)
        }
        .confirmationDialog("Cancel this ID check?", isPresented: $confirmsCancel, titleVisibility: .visible) {
            Button("Cancel check", role: .destructive) {
                Task {
                    await model.cancel()
                    if model.session?.state == .cancelled { onCancelled() }
                }
            }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("Any photos you added are deleted.")
        }
    }
}

extension IDSide: Identifiable {
    var id: String { rawValue }
}

// MARK: - Result

private struct IDResultView: View {
    let model: IDVerificationModel
    let session: IDSession
    let done: () -> Void

    @State private var celebrating = false

    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            switch session.state {
            case .verified:
                BGCheckMark(isChecked: true)
                heading("ID reviewed")
                Text("Your photos have been deleted.")
                BGButton("Continue", fullWidth: true, action: done)
            case .manualReview, .processing:
                heading("Sent for review")
                Text("Usually reviewed within a day.")
                if model.replacing { Text("Your current ID stays verified while we check.") }
                BGButton("Done", variant: .secondary, fullWidth: true, action: done)
            case .rejected, .revoked:
                heading("ID not accepted")
                Text("\(IDFlow.decisionCopy[session.decisionReason] ?? "Your check wasn’t accepted.") Your photos have been or will shortly be deleted.")
                if model.replacing { Text("Your current ID is still verified.") }
                Text("Try a clearer photo or a different ID.")
                BGButton("Try again", fullWidth: true) { Task { await model.retry() } }
                BGButton("Close", variant: .ghost, size: .md, fullWidth: true, action: done)
            default:
                heading("This check has ended")
                Text("Any photos were deleted.")
                BGButton("Start again", fullWidth: true) { Task { await model.retry() } }
                BGButton("Close", variant: .ghost, size: .md, fullWidth: true, action: done)
            }
        }
        .font(BGFont.sans(16))
        .task(id: session.state) {
            if session.state == .verified { celebrating = true }
            guard session.state == .processing || session.state == .manualReview else { return }
            // Same pace as the web app's check: look again while it is being reviewed.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                await model.refreshResult()
            }
        }
        .fullScreenCover(isPresented: $celebrating) {
            VerifiedBadgeOverlay { celebrating = false }
                .presentationBackground(.clear)
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(BGFont.sans(22, weight: .medium, relativeTo: .title2))
            .accessibilityAddTraits(.isHeader)
    }
}
