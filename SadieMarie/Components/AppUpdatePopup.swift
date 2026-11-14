import SwiftUI

/// What's new in this build. Shown once after an update, over the tabs.
enum AppUpdateNotes {
    private static let seenKey = "appUpdateNotesSeenVersion"

    struct Bullet: Identifiable {
        let id: String
        let text: String
        var details: [String] = []
    }

    struct Release: Identifiable {
        let version: String
        let bullets: [Bullet]
        var id: String { version }
    }

    /// Newest first. The one-time card shows the first release.
    /// History shows the releases after that. Right now that is only 2.1.16.
    static let releases: [Release] = [
        Release(
            version: "2.1.17",
            bullets: [
                Bullet(
                    id: "visit",
                    text: "A visit is one list. Each service shows its own time, length, price, and Unpaid or Paid.",
                    details: [
                        "Before, both services showed the whole chair, 12:30–3:15pm. The chair is still 12:30–3:15pm. Georgia’s lash lift is now 12:30–1:45pm, and the lamination is 1:45–3:15pm.",
                        "Before, only the extra said Unpaid. Now the lash lift and the lamination each say Unpaid or Paid.",
                        "Before, the charge counted $70 and $70 on top of the combined price, so it showed $210. The charge is $140.",
                        "Chair time changes with − 15 min and + 15 min. Before, those controls were only a plus and a minus.",
                    ]
                ),
            ]
        ),
        Release(
            version: "2.1.16",
            bullets: [
                Bullet(
                    id: "texts",
                    text: "Future booking texts name every service when several are booked together.",
                    details: [
                        "Samantha Lee booked a lash set, brow shape, and lip/chin wax. The text only named the lash set, so a visit like that will list all three and say to arrive at 12:00pm.",
                        "Nothing was changed in Samantha Lee’s texts, and no additional texts were sent to her.",
                    ]
                ),
                Bullet(
                    id: "copy",
                    text: "Copy a phone number from the icon beside it."
                ),
                Bullet(
                    id: "again",
                    text: "This card shows once after an update. Open it again from the gear at the top right of the calendar, then Updates."
                ),
            ]
        ),
    ]

    /// Prior releases only. The current card is not repeated here.
    static var history: [Release] { Array(releases.dropFirst()) }

    static var latest: Release? { releases.first }

    static var bullets: [Bullet] { latest?.bullets ?? [] }

    /// Short version on the card. Falls back to the newest written note.
    static var displayVersion: String {
        let short = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !short.isEmpty { return short }
        return latest?.version ?? ""
    }

    static var shouldShow: Bool {
        guard !bullets.isEmpty, !displayVersion.isEmpty else { return false }
        return UserDefaults.standard.string(forKey: seenKey) != displayVersion
    }

    static func markSeen() {
        guard !displayVersion.isEmpty else { return }
        UserDefaults.standard.set(displayVersion, forKey: seenKey)
    }
}

struct AppUpdatePopup: View {
    var onClose: () -> Void

    var body: some View {
        GeometryReader { geo in
            let maxWidth = min(geo.size.width - 40, 420)

            ZStack {
                ZStack {
                    AdminTheme.cream.opacity(0.72)
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .environment(\.colorScheme, .light)
                }
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: dismiss)
                .accessibilityLabel("Dismiss updates")

                VStack(spacing: 0) {
                    header
                    Rectangle()
                        .fill(AdminTheme.stone200)
                        .frame(height: 1)
                    bullets
                    Rectangle()
                        .fill(AdminTheme.stone200)
                        .frame(height: 1)
                    footer
                }
                .frame(width: maxWidth)
                .background(AdminTheme.cardFill)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("Updates")
                .font(AdminTheme.fontAdminSerif(size: 22))
                .foregroundStyle(AdminTheme.stone900)
            Spacer(minLength: 8)
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AdminTheme.stone700)
                    .frame(width: 28, height: 28)
                    .background(AdminTheme.stone100)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var bullets: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(AppUpdateNotes.bullets) { bullet in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•")
                            .font(AdminTheme.fontAdminSans(size: 14))
                            .foregroundStyle(AdminTheme.stone500)
                        Text(bullet.text)
                            .font(AdminTheme.fontAdminSans(size: 14))
                            .foregroundStyle(AdminTheme.stone700)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(bullet.details, id: \.self) { detail in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("•")
                                .font(AdminTheme.fontAdminSans(size: 13))
                                .foregroundStyle(AdminTheme.stone500)
                            Text(detail)
                                .font(AdminTheme.fontAdminSans(size: 13))
                                .foregroundStyle(AdminTheme.stone600)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.leading, 16)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var footer: some View {
        ZStack {
            Text(AppUpdateNotes.displayVersion)
                .font(AdminTheme.fontAdminSans(size: 13))
                .foregroundStyle(AdminTheme.stone500)
                .frame(maxWidth: .infinity)
            HStack {
                Spacer()
                Button(action: dismiss) {
                    Text("Got it")
                        .font(AdminTheme.fontAdminSans(size: 11, weight: .medium))
                        .tracking(1.2)
                        .textCase(.uppercase)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(AdminTheme.stone900)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func dismiss() {
        AppUpdateNotes.markSeen()
        onClose()
    }
}

/// Full note list, newest version first. Opened from Settings.
struct UpdateHistoryView: View {
    var body: some View {
        List {
            ForEach(AppUpdateNotes.history) { release in
                Section {
                    ForEach(release.bullets) { bullet in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(bullet.text)
                                .font(AdminTheme.fontAdminSans(size: 15))
                                .foregroundStyle(AdminTheme.stone900)
                                .fixedSize(horizontal: false, vertical: true)
                            ForEach(bullet.details, id: \.self) { detail in
                                Text(detail)
                                    .font(AdminTheme.fontAdminSans(size: 13))
                                    .foregroundStyle(AdminTheme.stone600)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.leading, 12)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text(release.version)
                        .font(AdminTheme.fontAdminSerif(size: 20))
                        .foregroundStyle(AdminTheme.stone900)
                        .textCase(nil)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(AdminTheme.cream)
        .navigationTitle("Update history")
        .navigationBarTitleDisplayMode(.inline)
    }
}
