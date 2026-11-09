import SwiftUI
import ClerkKit

/// Account settings screen. Surfaces the signed-in admin's email/name
/// and a Clerk-backed sign-out button. Booking alerts are always on
/// while signed in — there is no mute toggle.
///
/// Opened from the Bookings toolbar gear.
struct SettingsView: View {
    @Environment(Clerk.self) private var clerk
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var isSigningOut = false
    @State private var showingSignOutConfirmation = false
    @State private var signOutErrorMessage: String?
    @State private var showUpdates = false

    private var emailLabel: String {
        clerk.user?.primaryEmailAddress?.emailAddress ?? "—"
    }

    private var nameLabel: String? {
        let first = clerk.user?.firstName?.trimmingCharacters(in: .whitespaces) ?? ""
        let last = clerk.user?.lastName?.trimmingCharacters(in: .whitespaces) ?? ""
        let combined = [first, last].filter { !$0.isEmpty }.joined(separator: " ")
        return combined.isEmpty ? nil : combined
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Account") {
                    LabeledContent("Email", value: emailLabel)
                    if let nameLabel {
                        LabeledContent("Name", value: nameLabel)
                    }
                }

                Section {
                    Button {
                        showUpdates = true
                    } label: {
                        HStack {
                            Text("Updates")
                                .foregroundStyle(AdminTheme.stone900)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AdminTheme.stone500)
                        }
                    }
                }

                Section {
                    Text("You stay signed in on this iPhone until you tap Log Out. Booking alerts keep firing while the app is closed — they stop only after Log Out, or if iPhone Settings blocks notifications.")
                        .font(AdminTheme.fontAdminSans(size: 12))
                        .foregroundStyle(AdminTheme.stone500)
                        .listRowBackground(Color.clear)
                }

                Section {
                    Button(role: .destructive) {
                        showingSignOutConfirmation = true
                    } label: {
                        HStack {
                            Spacer()
                            if isSigningOut {
                                ProgressView().controlSize(.small)
                            }
                            Text("Log Out").fontWeight(.semibold)
                            Spacer()
                        }
                    }
                    .disabled(isSigningOut)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .confirmationDialog(
                "Are you sure you want to log out?",
                isPresented: $showingSignOutConfirmation,
                titleVisibility: .visible
            ) {
                Button("Log Out", role: .destructive) { performSignOut() }
                Button("Cancel", role: .cancel) { }
            }
            .alert(
                "Couldn’t sign out",
                isPresented: Binding(
                    get: { signOutErrorMessage != nil },
                    set: { if !$0 { signOutErrorMessage = nil } }
                ),
                presenting: signOutErrorMessage
            ) { _ in
                Button("OK") { signOutErrorMessage = nil }
            } message: { message in
                Text(message)
            }
        }
        .overlay {
            if showUpdates {
                AppUpdatePopup {
                    showUpdates = false
                }
            }
        }
    }

    private func performSignOut() {
        guard !isSigningOut else { return }
        isSigningOut = true
        Task { @MainActor in
            defer { isSigningOut = false }
            do {
                await PushRegistration.shared.unregisterOnLogout()
                try await clerk.auth.signOut()
                appState.resetForSignOut()
            } catch {
                AppLogger.authError("Clerk sign-out failed: \(error.localizedDescription)")
                signOutErrorMessage = error.localizedDescription
            }
        }
    }
}

#Preview {
    SettingsView()
        .environment(AppState())
}
