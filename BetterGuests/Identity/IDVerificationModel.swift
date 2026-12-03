import Foundation
import Observation
import UIKit

/// Drives the ID check: terms, photos of the document, sending, and the result.
/// The phone is always the capture device, so the web app's desktop hand-off (QR code) is
/// not shown here; `claim(token:)` lets this phone finish a check started on a computer.
@MainActor
@Observable
final class IDVerificationModel {
    enum Phase: Equatable {
        case loading
        case disclosure
        case capture
        case result
        /// The account is already verified: nothing to do.
        case alreadyVerified
    }

    let api: MemberAPI
    let updating: Bool

    private(set) var phase = Phase.loading
    private(set) var requirements: IDRequirements?
    private(set) var termsFailure: String?
    private(set) var session: IDSession?
    private(set) var replacing = false
    private(set) var starting = false
    private(set) var busy = false
    private(set) var uploading: IDSide?
    private(set) var previews: [IDSide: UIImage] = [:]
    private(set) var tips: [IDSide: [String]] = [:]
    var consented = false
    var message: String?

    var kind = IDDocumentType.driversLicense
    var issuer = ""
    var skipBarcode = false
    private var wanted = IDFlow.Step.kind

    init(api: MemberAPI, updating: Bool = false) {
        self.api = api
        self.updating = updating
    }

    // MARK: Derived state

    var effectiveKind: IDDocumentType { session?.documentType ?? kind }
    var isLocked: Bool { session?.documentType != nil }
    var askIssuer: Bool { effectiveKind.needsIssuer }
    var frontOnly: Bool { askIssuer && !IDFlow.readsBarcode(issuer: issuer, skip: skipBarcode) }
    var needsPassport: Bool { askIssuer && IDFlow.passportOnly(issuer) }
    var issuerBlocks: Bool { askIssuer && (issuer.isEmpty || needsPassport) }
    var issuerName: String { IDFlow.issuers.first { $0.code == issuer }?.name ?? "" }
    var sides: [IDSide] {
        IDFlow.sides(for: effectiveKind, selfieRequired: session?.selfieRequired ?? false, frontOnly: frontOnly)
    }
    var steps: [IDFlow.Step] { IDFlow.steps(askIssuer: askIssuer, sides: sides) }
    var disclosure: [IDDisclosure.Item]? { requirements.flatMap { IDDisclosure.items(for: $0.policyVersion) } }
    var ready: Bool { session.map { IDFlow.readyToSend($0, frontOnly: frontOnly) } == true && !issuerBlocks }

    /// The step on screen. A license needs an issuing state before any photo is taken.
    var step: IDFlow.Step {
        if issuerBlocks && wanted != .kind { return .issuer }
        return steps.contains(wanted) ? wanted : .review
    }

    var previous: IDFlow.Step? {
        guard let before = IDFlow.stepBefore(steps, step) else { return nil }
        return isLocked && before == .kind ? nil : before
    }

    var title: String {
        switch step {
        case .side(let side): side.title
        case .kind: "Choose your ID"
        case .issuer: "Where was it issued?"
        case .review: "Check and send"
        }
    }

    // MARK: Opening

    func load() async {
        phase = .loading
        async let standing = try? api.verificationStanding()
        async let latest = try? api.latestIDStatus()
        let (found, last) = await (standing, latest)
        replacing = updating && found?.verified == true
        switch IDFlow.opening(standing: found, latest: last, updating: updating) {
        case .leave:
            phase = .alreadyVerified
        case .result(let existing):
            session = existing
            phase = .result
        case .disclosure:
            await showDisclosure()
        }
    }

    func showDisclosure() async {
        consented = false
        termsFailure = nil
        do {
            requirements = try await api.idRequirements()
            if requirements?.askState == true {
                // Only with the selfie comparison, which the server keeps off everywhere.
                termsFailure = "This ID check isn’t available in the app right now."
            } else if disclosure == nil {
                termsFailure = "Update the app to see the latest ID check terms."
            }
        } catch {
            requirements = nil
            termsFailure = APIError.reason(for: error)
        }
        phase = .disclosure
    }

    func retry() async {
        session = nil
        message = nil
        clearPhotos()
        wanted = .kind
        issuer = ""
        skipBarcode = false
        await load()
    }

    // MARK: Consent and start

    func start() async {
        guard consented, !starting, let policy = requirements?.policyVersion else { return }
        starting = true
        message = nil
        defer { starting = false }
        do {
            let started = try await api.startIDSession(policyVersion: policy)
            apply(started.session)
            wanted = .kind
            phase = .capture
        } catch {
            if let latest = try? await api.idRequirements(), latest.policyVersion != policy {
                await showDisclosure()
                message = "The ID check terms changed. Review them again."
                return
            }
            message = Self.reason(error, fallback: "We couldn’t start the check. Try again.")
        }
    }

    /// Continues a check that was started on another device and shown as a QR code.
    func claim(token: String) async {
        phase = .loading
        do {
            apply(try await api.claimIDSession(token: token))
            wanted = IDFlow.nextOpenStep(sides: sides, uploaded: session?.sidesUploaded ?? [])
            phase = IDFlow.isCapturing(session?.state ?? .expired) ? .capture : .result
        } catch {
            message = Self.reason(error, fallback: "That code didn’t work. Scan it again.")
            termsFailure = message
            phase = .disclosure
        }
    }

    // MARK: Capture

    func go(_ target: IDFlow.Step) {
        message = nil
        wanted = target
    }

    func goBack() {
        if let previous { go(previous) }
    }

    func advance() {
        go(IDFlow.nextOpenStep(sides: sides, uploaded: session?.sidesUploaded ?? []))
    }

    func usePassport() {
        kind = .passport
        issuer = ""
        go(.side(.passport))
    }

    func chooseKind(_ chosen: IDDocumentType) {
        kind = chosen
        if !chosen.needsIssuer { issuer = "" }
    }

    func upload(_ image: UIImage, side: IDSide) async {
        guard let session, uploading == nil else { return }
        guard let jpeg = image.uploadJPEG() else {
            message = "That photo is too large. Take another."
            return
        }
        uploading = side
        message = nil
        defer { uploading = nil }
        do {
            let result = try await api.uploadIDPhoto(
                sessionID: session.id,
                kind: effectiveKind,
                side: side,
                issuer: askIssuer ? issuer : "",
                skipBarcode: skipBarcode,
                jpeg: jpeg
            )
            previews[side] = image
            tips[side] = IDFlow.tips(for: result.quality?.problems ?? [], side: side)
            apply(result.session)
            advance()
        } catch {
            message = Self.reason(error, fallback: "We couldn’t send that photo. Try again.")
        }
    }

    func send() async {
        guard let session, !busy else { return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            apply(try await api.submitIDSession(id: session.id, issuer: askIssuer ? issuer : "", skipBarcode: skipBarcode))
        } catch {
            // The request may have gone through: ask before showing a failure.
            if let found = try? await api.idSessionStatus(id: session.id),
               found.state == .processing || found.state == .manualReview {
                apply(found)
            } else {
                message = Self.reason(error, fallback: "We couldn’t send your ID. Try again.")
            }
        }
    }

    func cancel() async {
        guard let session, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            apply(try await api.cancelIDSession(id: session.id))
        } catch {
            message = Self.reason(error, fallback: "We couldn’t cancel the check. Try again.")
        }
    }

    /// Re-reads the check, for a result that is still being reviewed.
    func refreshResult() async {
        guard let id = session?.id, !id.isEmpty, let found = try? await api.idSessionStatus(id: id) else { return }
        apply(found)
    }

    // MARK: Private

    private func apply(_ changed: IDSession) {
        session = changed
        if let type = changed.documentType { kind = type }
        if !IDFlow.isCapturing(changed.state) {
            clearPhotos()
            phase = .result
        }
    }

    private func clearPhotos() {
        previews = [:]
        tips = [:]
    }

    private static func reason(_ error: any Error, fallback: String) -> String {
        guard let error = error as? APIError, error.serverMessage != nil || error == .offline else { return fallback }
        return APIError.reason(for: error)
    }
}
