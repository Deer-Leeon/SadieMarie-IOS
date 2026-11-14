import SwiftUI

/// One list for the chair time and every service on the visit.
struct VisitExtrasCard: View {
    let parent: Appointment
    let extras: [Appointment]
    var chairMins: Int
    var timeRangeLabel: String?
    var canEdit: Bool
    var isBusy: Bool
    var errorMessage: String?
    var onAdd: () -> Void
    var onRemove: (String) -> Void
    var onStepDuration: (Int) -> Void

    private var services: [Appointment] {
        [parent] + extras
    }

    private var canShorten: Bool {
        chairMins - ChairDuration.stepMinutes >= ChairDuration.minMinutes
    }

    private var canLengthen: Bool {
        chairMins + ChairDuration.stepMinutes <= ChairDuration.maxMinutes
    }

    private var catalogueTotal: Int {
        services.reduce(0) { sum, service in
            sum + max(SameDayClientVisits.ownMinutes(service), 0)
        }
    }

    private var adjustedMins: Int {
        catalogueTotal == chairMins ? 0 : chairMins - catalogueTotal
    }

    var body: some View {
        AdminDetailCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Visit length")
                    .font(AdminTheme.fontAdminSans(size: 10, weight: .medium))
                    .tracking(2.2)
                    .textCase(.uppercase)
                    .foregroundStyle(AdminTheme.stone500)

                HStack(spacing: 10) {
                    if canEdit {
                        minuteButton(
                            title: "− \(ChairDuration.stepMinutes) min",
                            enabled: canShorten,
                            label: "Shorten visit by \(ChairDuration.stepMinutes) minutes"
                        ) {
                            onStepDuration(-ChairDuration.stepMinutes)
                        }
                    }

                    VStack(alignment: .center, spacing: 2) {
                        Text(ChairDuration.formatLabel(chairMins))
                            .font(AdminTheme.fontAdminSerif(size: 18))
                            .foregroundStyle(AdminTheme.stone900)
                        if let timeRangeLabel, !timeRangeLabel.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "clock")
                                    .font(.system(size: 11, weight: .medium))
                                Text(timeRangeLabel)
                                    .font(AdminTheme.fontAdminSans(size: 12))
                            }
                            .foregroundStyle(AdminTheme.stone500)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    if canEdit {
                        minuteButton(
                            title: "+ \(ChairDuration.stepMinutes) min",
                            enabled: canLengthen,
                            label: "Lengthen visit by \(ChairDuration.stepMinutes) minutes"
                        ) {
                            onStepDuration(ChairDuration.stepMinutes)
                        }
                    }
                }

                VStack(spacing: 10) {
                    ForEach(services) { service in
                        serviceRow(service)
                    }
                    if adjustedMins != 0 {
                        addUpRow(
                            adjustedMins > 0 ? "Added buffer" : "Finished early",
                            "\(adjustedMins > 0 ? "+" : "−")\(ChairDuration.formatLabel(abs(adjustedMins)))"
                        )
                    }
                    addUpRow("In the chair", ChairDuration.formatLabel(chairMins), emphasize: true)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(AdminTheme.stone50)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                if canEdit {
                    Button(action: onAdd) {
                        Label("Add extra", systemImage: "plus")
                            .font(AdminTheme.fontAdminSans(size: 12, weight: .medium))
                            .foregroundStyle(AdminTheme.stone900)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(AdminTheme.cardFill)
                            .overlay {
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(AdminTheme.stone200, lineWidth: 1)
                            }
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)
                }

                if let errorMessage, !errorMessage.isEmpty {
                    Text(errorMessage)
                        .font(AdminTheme.fontAdminSans(size: 12))
                        .foregroundStyle(Color.semanticRed)
                }
            }
        }
    }

    private func minuteButton(
        title: String,
        enabled: Bool,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(AdminTheme.fontAdminSans(size: 12, weight: .medium))
                .foregroundStyle(AdminTheme.stone900)
                .padding(.horizontal, 8)
                .frame(minWidth: 72, minHeight: 36)
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(AdminTheme.stone200, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .disabled(isBusy || !enabled)
        .opacity(isBusy || !enabled ? 0.4 : 1)
        .accessibilityLabel(label)
    }

    private func serviceRow(_ service: Appointment) -> some View {
        let isExtra = service.id != parent.id
        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(BookingDisplay.appointmentServiceLabel(service))
                    .font(AdminTheme.fontAdminSans(size: 14, weight: .medium))
                    .foregroundStyle(AdminTheme.stone900)
                Text(serviceMeta(service))
                    .font(AdminTheme.fontAdminSans(size: 12))
                    .foregroundStyle(AdminTheme.stone500)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if canEdit, isExtra, service.terminalPayment?.isSettled != true {
                Button {
                    onRemove(service.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AdminTheme.stone500)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .accessibilityLabel("Remove extra")
            }
        }
    }

    private func serviceMeta(_ service: Appointment) -> String {
        var parts = [
            SameDayClientVisits.detailTimeRange(for: service, among: services),
            ChairDuration.formatLabel(max(SameDayClientVisits.ownMinutes(service), 1)),
        ]
        if let price = BookingDisplay.formattedPrice(service.servicePrice) {
            parts.append(price)
        }
        parts.append(service.terminalPayment?.isSettled == true ? "Paid" : "Unpaid")
        return parts.joined(separator: " · ")
    }

    private func addUpRow(_ title: String, _ value: String, emphasize: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(AdminTheme.fontAdminSans(size: 12, weight: emphasize ? .medium : .regular))
                .foregroundStyle(emphasize ? AdminTheme.stone700 : AdminTheme.stone600)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(value)
                .font(AdminTheme.fontAdminSans(size: 12, weight: emphasize ? .medium : .regular))
                .foregroundStyle(AdminTheme.stone700)
                .monospacedDigit()
        }
    }
}
