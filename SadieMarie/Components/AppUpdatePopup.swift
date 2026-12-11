import SwiftUI

/// What's new in this build. Shown once after an update, over the tabs.
enum AppUpdateNotes {
    private static let seenKey = "appUpdateNotesSeenVersion"

    enum Side: String, CaseIterable, Identifiable {
        case app = "App"
        case website = "Website"

        var id: String { rawValue }
    }

    struct Bullet: Identifiable {
        let id: String
        let text: String
        var details: [String] = []
    }

    struct Release: Identifiable {
        let version: String
        var app: [Bullet]
        var website: [Bullet] = []
        var id: String { version }

        func notes(for side: Side) -> [Bullet] {
            side == .app ? app : website
        }
    }

    /// Newest first. The one-time card shows only the first release.
    /// Add the next version at the top. History lists every release, newest first.
    static let releases: [Release] = [
        Release(
            version: "2.1.18",
            app: [
                Bullet(
                    id: "flag",
                    text: "The no-show flag can lift on its own.",
                    details: [
                        "It lifts after 2 days in a row where they showed up. A day with two services still counts as one.",
                        "Marking them paid in cash, or a successful charge in the app, counts right away. A visit they already paid for online counts when that visit ends and you left it confirmed.",
                        "A no-show in between starts that count over. The lifetime no-show number does not go down.",
                        "When the flag lifts, it comes off every future visit already on the calendar.",
                    ]
                ),
                Bullet(
                    id: "tip",
                    text: "You can record a cash tip.",
                    details: [
                        "When you mark a visit paid in cash, it asks if they left a tip. You type the amount and confirm it.",
                        "You can change that tip later. That has to be confirmed too.",
                        "The tip is included in the week total and in what that client has spent.",
                    ]
                ),
                Bullet(
                    id: "color",
                    text: "You can change a service color from the Services tab.",
                    details: [
                        "It works the same way as on the website: pick a color, type the code, or clear it.",
                        "The calendar on the app and the website both use that color.",
                    ]
                ),
                Bullet(
                    id: "override",
                    text: "A new date override starts at 10:00am–8:00pm."
                ),
                Bullet(
                    id: "notifications",
                    text: "Swiping a notification away removes only that one.",
                    details: [
                        "An older alert no longer pops up after you swipe.",
                    ]
                ),
                Bullet(
                    id: "reschedule-crash",
                    text: "Moving several services at once no longer closes the app."
                ),
                Bullet(
                    id: "keyboard",
                    text: "Searching for a client dismisses the keyboard when you scroll or tap outside the search."
                ),
                Bullet(
                    id: "late-fee",
                    text: "When you reschedule, you can see a late fee before you confirm, and turn that fee off for this time."
                ),
            ],
            website: [
                Bullet(
                    id: "flag",
                    text: "The no-show flag can lift on its own.",
                    details: [
                        "It lifts after 2 days in a row where they showed up. A day with two services still counts as one.",
                        "Marking them paid in cash, or a successful charge in the app, counts right away. A visit they already paid for online counts when that visit ends and you left it confirmed.",
                        "When it lifts, future visits already on the calendar lose the flag too.",
                    ]
                ),
                Bullet(
                    id: "tip",
                    text: "You can record a cash tip.",
                    details: [
                        "When you mark a visit paid in cash, it asks if they left a tip. You type the amount and confirm it.",
                        "You can change that tip later. That has to be confirmed too.",
                        "The tip is included in the week total and in what that client has spent.",
                    ]
                ),
                Bullet(
                    id: "color",
                    text: "A color you set in the app shows on the website calendar too."
                ),
                Bullet(
                    id: "override",
                    text: "A new date override starts at 10:00am–8:00pm."
                ),
                Bullet(
                    id: "reviews",
                    text: "Google review texts go out in two messages.",
                    details: [
                        "The review ask is sent first. The text about booking again is sent a moment later.",
                        "They can reply REVIEWED to stop future review asks. Asking after every visit stays on until they do that, or you save a star rating.",
                    ]
                ),
                Bullet(
                    id: "late-fee",
                    text: "When you reschedule a visit yourself, you can see a late fee before you confirm, and turn that fee off for this time."
                ),
                Bullet(
                    id: "terms",
                    text: "Booking asks them to agree to the Terms & Conditions and Privacy Policy.",
                    details: [
                        "That box is required. The text opt-in stays optional and sits above it.",
                    ]
                ),
            ]
        ),
        Release(
            version: "2.1.17",
            app: [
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
            app: [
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

    static let emptyWebsiteNote = "Nothing listed for the website in this update."

    /// Every release, newest first, including the one on the current card.
    static var history: [Release] { releases }

    static var latest: Release? { releases.first }

    /// Short version on the card. Falls back to the newest written note.
    static var displayVersion: String {
        let short = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !short.isEmpty { return short }
        return latest?.version ?? ""
    }

    static var shouldShow: Bool {
        guard let latest, !displayVersion.isEmpty else { return false }
        guard !latest.app.isEmpty || !latest.website.isEmpty else { return false }
        return UserDefaults.standard.string(forKey: seenKey) != displayVersion
    }

    static func markSeen() {
        guard !displayVersion.isEmpty else { return }
        UserDefaults.standard.set(displayVersion, forKey: seenKey)
    }
}

struct AppUpdatePopup: View {
    var onClose: () -> Void

    @State private var side: AppUpdateNotes.Side = .app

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
                    hairline
                    sideSwitch
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    hairline
                    ScrollView {
                        noteList(AppUpdateNotes.latest?.notes(for: side) ?? [], emptyNote: true)
                    }
                    hairline
                    footer
                }
                .frame(width: maxWidth)
                .frame(maxHeight: geo.size.height - 48)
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

    private var sideSwitch: some View {
        Picker("Updates", selection: $side) {
            ForEach(AppUpdateNotes.Side.allCases) { side in
                Text(side.rawValue).tag(side)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityLabel("App or website updates")
    }

    private var hairline: some View {
        Rectangle()
            .fill(AdminTheme.stone200)
            .frame(height: 1)
    }

    private func noteList(_ bullets: [AppUpdateNotes.Bullet], emptyNote: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if bullets.isEmpty, emptyNote, side == .website {
                Text(AppUpdateNotes.emptyWebsiteNote)
                    .font(AdminTheme.fontAdminSans(size: 14))
                    .foregroundStyle(AdminTheme.stone600)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(bullets) { bullet in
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
    @State private var side: AppUpdateNotes.Side = .app

    var body: some View {
        VStack(spacing: 0) {
            Picker("Updates", selection: $side) {
                ForEach(AppUpdateNotes.Side.allCases) { side in
                    Text(side.rawValue).tag(side)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(AdminTheme.cream)
            .accessibilityLabel("App or website updates")

            List {
                ForEach(AppUpdateNotes.history) { release in
                    Section {
                        let notes = release.notes(for: side)
                        VStack(alignment: .leading, spacing: 8) {
                            if notes.isEmpty, side == .website {
                                Text(AppUpdateNotes.emptyWebsiteNote)
                                    .font(AdminTheme.fontAdminSans(size: 15))
                                    .foregroundStyle(AdminTheme.stone600)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            ForEach(notes) { bullet in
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
                            }
                        }
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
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
        }
        .background(AdminTheme.cream)
        .navigationTitle("Update history")
        .navigationBarTitleDisplayMode(.inline)
    }
}
