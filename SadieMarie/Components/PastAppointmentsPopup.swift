import SwiftUI

/// Centered past-history overlay. The latest visit is at the top, below the bar.
struct PastAppointmentsPopup: View {
    let appointments: [Appointment]
    var onSelectAppointment: ((Appointment) -> Void)?
    var onClose: () -> Void

    var body: some View {
        GeometryReader { geo in
            let maxWidth = min(geo.size.width - 40, 520)
            // The profile already sits under the navigation bar. Drop the
            // card a little more so the first date is fully on screen.
            let topReserve = geo.safeAreaInsets.top + 16
            let bottomReserve = geo.safeAreaInsets.bottom + AdminTheme.Spacing.tabBarClearance
            let maxHeight = max(geo.size.height - topReserve - bottomReserve, 220)

            ZStack {
                ZStack {
                    AdminTheme.cream.opacity(0.72)
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .environment(\.colorScheme, .light)
                }
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onClose)
                .accessibilityLabel("Dismiss past appointments")

                VStack(spacing: 0) {
                    header

                    Rectangle()
                        .fill(AdminTheme.stone200)
                        .frame(height: 1)

                    PastAppointmentsPopupList(
                        appointments: appointments,
                        maxHeight: max(maxHeight - 56, 80),
                        onSelectAppointment: onSelectAppointment
                    )
                }
                .frame(width: maxWidth)
                .frame(maxHeight: maxHeight, alignment: .top)
                .background(AdminTheme.cardFill)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.top, topReserve)
                .padding(.bottom, bottomReserve)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("Past appointments")
                .font(AdminTheme.fontAdminSans(size: 12, weight: .medium))
                .foregroundStyle(AdminTheme.stone700)
            Spacer(minLength: 8)
            Button(action: onClose) {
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
}

private struct PastAppointmentsPopupList: View {
    let appointments: [Appointment]
    let maxHeight: CGFloat
    var onSelectAppointment: ((Appointment) -> Void)?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AdminTheme.Spacing.cardStack, pinnedViews: [.sectionHeaders]) {
                pinnedDaySections(
                    appointments: appointments,
                    newestFirst: true,
                    headerSurface: AdminTheme.cardFill,
                    onSelectAppointment: onSelectAppointment
                )
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 16)
        }
        .frame(maxHeight: maxHeight)
    }
}
