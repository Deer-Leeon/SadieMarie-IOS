import SwiftUI
import UIKit

/// Phone on a client's profile. The number stays visible; only the copy icon copies it.
/// Do not use this anywhere else.
struct CopyablePhoneButton: View {
    let phone: String
    var font: Font = AdminTheme.fontAdminSans(size: 13)
    var color: Color = AdminTheme.stone700
    var icon: String? = "phone"
    var iconPointSize: CGFloat = 11
    var spacing: CGFloat = 6

    @State private var didCopy = false
    @State private var copyGeneration = 0

    private var display: String {
        let formatted = Client(id: "clipboard", phone: phone).formattedPhone
        let trimmed = formatted.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return phone.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        HStack(spacing: spacing) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: iconPointSize, weight: .medium))
                    .foregroundStyle(AdminTheme.stone500)
                    .frame(width: max(14, iconPointSize + 3))
            }
            Text(display)
                .font(font)
                .foregroundStyle(color)
                .lineLimit(1)
            copyControl
        }
    }

    private var copyControl: some View {
        Button(action: copy) {
            HStack(spacing: 4) {
                Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                    .font(.system(size: iconPointSize, weight: .medium))
                if didCopy {
                    Text("Copied")
                        .font(AdminTheme.fontAdminSans(size: 12, weight: .medium))
                }
            }
            .foregroundStyle(didCopy ? AdminTheme.confirmedText : AdminTheme.stone500)
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(display.isEmpty)
        .accessibilityLabel(didCopy ? "Copied phone number" : "Copy phone number \(display)")
        .accessibilityHint("Copies the phone number")
    }

    private func copy() {
        guard !display.isEmpty else { return }
        UIPasteboard.general.string = display
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        copyGeneration += 1
        let generation = copyGeneration
        didCopy = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1200))
            if generation == copyGeneration {
                didCopy = false
            }
        }
    }
}
