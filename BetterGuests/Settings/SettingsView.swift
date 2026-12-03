import BetterGuestsUI
import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

struct SettingsView: View {
    let user: SessionUser
    let api: MemberAPI
    let signOut: () -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage("bg.theme") private var theme = AppTheme.system.rawValue
    @State private var status: ComplianceStatus?
    @State private var picks = true
    @State private var picksLoaded = false
    @State private var sheet: Sheet?
    @State private var problem: String?

    private enum Sheet: Identifiable {
        case age, consent, delete
        var id: Self { self }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.card) {
                HStack {
                    Text("Settings")
                        .font(BGFont.sans(26, weight: .semibold, relativeTo: .title))
                        .tracking(-0.5)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    BGCloseButton { dismiss() }
                }
                if let problem { BGBanner(.error, message: problem) }
                group("Account") {
                    BGRow("Name", value: user.name)
                    if status?.adultConfirmed == false {
                        BGRow("Age confirmation", sub: "Needed to book, host or verify", action: { sheet = .age }) {
                            Image(systemName: "calendar")
                        }
                    } else {
                        BGRow("Age confirmation", value: status == nil ? "…" : "Confirmed")
                    }
                }
                group("Notifications") {
                    BGToggle("Picks for you", sub: "Email suggestions for places to stay", isOn: picksBinding)
                        .disabled(!picksLoaded)
                }
                group("ID verification") {
                    if status?.biometricConsent == false {
                        BGRow("Face match consent", sub: "Needed before ID verification", action: { sheet = .consent }) {
                            Image(systemName: "faceid")
                        }
                    } else {
                        BGRow("Face match consent", value: status == nil ? "…" : "Given")
                    }
                }
                group("Appearance") {
                    Picker("Theme", selection: $theme) {
                        ForEach(AppTheme.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                }
                group("Session") {
                    BGRow("Log out", action: { dismiss(); signOut() }) {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                    }
                    BGRow("Delete account", action: { sheet = .delete }) {
                        Image(systemName: "trash")
                    }
                }
            }
            .foregroundStyle(BGColor.ink)
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, BGSpace.card)
        }
        .background(BGColor.ground)
        .presentationBackground(BGColor.ground)
        .presentationCornerRadius(BGRadius.sheet)
        .task { await load() }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .age:
                AgeConfirmSheet(api: api) { Task { await load() } }
            case .consent:
                if status?.adultConfirmed == true {
                    BiometricConsentSheet(api: api) { Task { await load() } }
                } else {
                    AgeConfirmSheet(api: api) { Task { await load() } }
                }
            case .delete:
                DeleteAccountSheet(api: api) { signOut(); dismiss() }
            }
        }
    }

    private var picksBinding: Binding<Bool> {
        Binding(
            get: { picks },
            set: { value in
                let previous = picks
                picks = value
                Task {
                    do { try await api.saveEmailPreferences(EmailPreferences(picks: value)) } catch {
                        picks = previous
                        problem = APIError.reason(for: error)
                    }
                }
            }
        )
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(BGFont.sans(18, weight: .semibold, relativeTo: .title3))
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func load() async {
        problem = nil
        do { status = try await api.complianceStatus() } catch { problem = APIError.reason(for: error) }
        if let prefs = try? await api.emailPreferences() {
            picks = prefs.picks
            picksLoaded = true
        }
    }
}
