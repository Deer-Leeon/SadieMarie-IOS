import SwiftUI
import UIKit

/// Payment box for the appointment detail sheet.
/// Unsettled: three side-by-side Charge / Cash / Comp actions.
/// Settled: emerald banner matching web `PaymentBox` (replaces the box).
struct AppointmentPaymentCard: View {
    let appointment: Appointment
    @Binding var payment: AppointmentPaymentSummary?
    var knownAppointments: [Appointment] = []
    var onPaymentChanged: (AppointmentPaymentSummary?, [String], [AppointmentPaymentSummary]?) -> Void

    @Environment(AppState.self) private var appState
    @State private var showTerminal = false
    @State private var settlementMethod: AppointmentSettlementMethod?
    @State private var note = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var undoTarget: SettlementUndo?
    @State private var pendingApply: PendingSettlementApply?
    @State private var siblings: [SameDayUnsettledVisit] = []
    @State private var selectedExtraIds: Set<String> = []
    @State private var leftTip = false
    @State private var tipDollars = ""
    @State private var editingTip = false
    @State private var editingTipAppointmentId: String?
    @State private var editTipDollars = ""
    @FocusState private var noteFocused: Bool
    @State private var pinCashTipKeyboard = false

    private var succeededPayment: AppointmentPaymentSummary? {
        guard payment?.isSettled == true else { return nil }
        return payment
    }

    private var isConfirmed: Bool {
        BookingDisplay.isConfirmed(appointment)
    }

    private var chargeAppointment: Appointment {
        appointment.withTerminalPayment(payment)
    }

    private var chargeLines: [ChargeLine] {
        AppointmentChargePlan.lines(for: chargeAppointment)
    }

    private var chargeTotalCents: Int {
        chargeLines.reduce(0) { $0 + $1.cents }
    }

    private var canCharge: Bool {
        isConfirmed && !chargeLines.isEmpty && chargeLines.contains { $0.cents > 0 }
    }

    private var showsUnsettledBox: Bool {
        payment?.isSettled != true || !chargeAppointment.unpaidExtras.isEmpty
    }

    private var settledExtras: [Appointment] {
        chargeAppointment.extras.filter { $0.terminalPayment?.isSettled == true }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let succeededPayment {
                settlementBanner(succeededPayment, undoAppointmentId: appointment.id)
                ForEach(settledExtras) { extra in
                    if let extraPayment = extra.terminalPayment, extraPayment.isSettled {
                        settlementBanner(
                            extraPayment,
                            heading: "\(BookingDisplay.appointmentServiceLabel(extra)) · done during this visit",
                            undoAppointmentId: extra.id
                        )
                    }
                }
            }

            if showsUnsettledBox {
                unsettledBox
            }
        }
        .fullScreenCover(isPresented: $showTerminal) {
            TerminalChargeView(
                appointment: appointment.withTerminalPayment(payment),
                initialPayment: payment,
                knownAppointments: knownAppointments,
                chargeAppointmentId: AppointmentChargePlan.chargeTargetId(for: chargeAppointment),
                includedVisitIds: AppointmentChargePlan.forcedAdditionalIds(for: chargeAppointment),
                chargeLines: chargeLines,
                onPaymentChanged: { updated, ids in
                    commitPayment(updated, relatedIds: ids, payments: nil)
                },
                onClose: { showTerminal = false }
            )
        }
        .sheet(item: $settlementMethod, onDismiss: flushPendingPaymentApply) { method in
            settlementSheet(method)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(AdminTheme.cream)
                .scrollDismissesKeyboard(.never)
                .onChange(of: leftTip) { _, on in
                    pinCashTipKeyboard = on
                }
                .onChange(of: noteFocused) { _, on in
                    if on { pinCashTipKeyboard = false }
                }
        }
        .sheet(isPresented: $editingTip) {
            tipEditSheet
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(AdminTheme.cream)
                .scrollDismissesKeyboard(.never)
        }
        .confirmationDialog(
            "Undo settlement?",
            isPresented: Binding(
                get: { undoTarget != nil },
                set: { if !$0 { undoTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(
                "Undo \(BookingDisplay.settlementLabel(for: undoTarget?.payment) ?? "settlement")",
                role: .destructive
            ) {
                if let undoTarget {
                    Task { await undoSettlement(undoTarget) }
                }
            }
            Button("Keep settlement", role: .cancel) {}
        } message: {
            Text("This charge returns to unpaid. Other charges on the visit stay as they are. Card payments can only be refunded in Stripe.")
        }
    }

    // MARK: - Unsettled box

    private var unsettledBox: some View {
        AdminDetailCard {
            VStack(alignment: .leading, spacing: 14) {
                Text("Payment")
                    .font(AdminTheme.fontAdminSans(size: 12, weight: .medium))
                    .foregroundStyle(AdminTheme.stone700)

                Text(
                    isConfirmed
                        ? (payment?.isSettled == true
                            ? "New extra · done during this visit"
                            : "Choose how this appointment was settled.")
                        : "Only confirmed appointments can be settled."
                )
                .font(AdminTheme.fontAdminSans(size: 13))
                .foregroundStyle(AdminTheme.stone700)

                ChargeBreakdownView(
                    lines: chargeLines,
                    totalCents: chargeTotalCents
                )

                HStack(spacing: 8) {
                    paymentAction("Charge", icon: "creditcard") {
                        showTerminal = true
                    }
                    .disabled(!canCharge || isSubmitting)

                    paymentAction("Cash", icon: "dollarsign") {
                        prepareSettlement(.cash)
                    }
                    .disabled(!canCharge || isSubmitting)

                    paymentAction("Comp", icon: "heart") {
                        prepareSettlement(.complimentary)
                    }
                    .disabled(!isConfirmed || isSubmitting)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(AdminTheme.fontAdminSans(size: 12))
                        .foregroundStyle(Color.semanticRed)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func paymentAction(
        _ title: String,
        icon: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                Text(title.uppercased())
                    .font(AdminTheme.fontAdminSans(size: 10, weight: .semibold))
                    .tracking(1)
            }
            .foregroundStyle(AdminTheme.stone900)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(AdminTheme.stone50)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(AdminTheme.stone200, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Settled banner (web PaymentBox)

    private func settlementBanner(
        _ payment: AppointmentPaymentSummary,
        heading: String? = nil,
        undoAppointmentId: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(AdminTheme.confirmedText)
                        .frame(width: 32, height: 32)
                        .background(Color(red: 209 / 255, green: 250 / 255, blue: 229 / 255))
                        .clipShape(Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text((heading ?? BookingDisplay.settlementBannerEyebrow(for: payment)).uppercased())
                            .font(AdminTheme.fontAdminSans(size: 10, weight: .medium))
                            .tracking(2.2)
                            .foregroundStyle(AdminTheme.confirmedText)

                        Text(BookingDisplay.settlementBannerSubtitle(for: payment))
                            .font(AdminTheme.fontAdminSans(size: 14))
                            .foregroundStyle(Color(red: 2 / 255, green: 44 / 255, blue: 34 / 255))

                        if let note = payment.note, !note.isEmpty {
                            Text(note)
                                .font(AdminTheme.fontAdminSans(size: 12))
                                .foregroundStyle(AdminTheme.confirmedText.opacity(0.8))
                                .padding(.top, 2)
                        }
                    }
                }

                Spacer(minLength: 8)

                Text(BookingDisplay.settlementBannerAmount(for: payment))
                    .font(AdminTheme.fontAdminSerif(size: 22))
                    .foregroundStyle(Color(red: 2 / 255, green: 44 / 255, blue: 34 / 255))
            }

            if payment.paymentKind == .cash || BookingDisplay.canUndoSettlement(payment) {
                HStack(spacing: 16) {
                    if payment.paymentKind == .cash {
                        Button {
                            editTipDollars = payment.tipAmountCents > 0
                                ? TerminalDiscount.formatCentsAsDollarInput(payment.tipAmountCents)
                                : ""
                            editingTipAppointmentId = undoAppointmentId
                            editingTip = true
                        } label: {
                            Text("EDIT TIP")
                                .font(AdminTheme.fontAdminSans(size: 11, weight: .medium))
                                .tracking(1.6)
                                .foregroundStyle(AdminTheme.confirmedText.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                        .disabled(isSubmitting)
                    }
                    if BookingDisplay.canUndoSettlement(payment) {
                        Button {
                            undoTarget = SettlementUndo(
                                appointmentId: undoAppointmentId,
                                payment: payment
                            )
                        } label: {
                            Text(isSubmitting ? "UNDOING…" : "UNDO SETTLEMENT")
                                .font(AdminTheme.fontAdminSans(size: 11, weight: .medium))
                                .tracking(1.6)
                                .foregroundStyle(AdminTheme.confirmedText.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                        .disabled(isSubmitting)
                    }
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(AdminTheme.fontAdminSans(size: 12))
                    .foregroundStyle(Color.semanticRed)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AdminTheme.confirmedBackground.opacity(0.7))
        .overlay(
            RoundedRectangle(cornerRadius: AdminTheme.Radius.card)
                .stroke(AdminTheme.confirmedBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: AdminTheme.Radius.card))
    }

    // MARK: - Settlement confirm sheet

    private func settlementSheet(_ method: AppointmentSettlementMethod) -> some View {
        NavigationStack {
            ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(method == .cash ? "Mark paid cash" : "Mark complimentary")
                        .font(AdminTheme.fontAdminSerif(size: 23))
                        .foregroundStyle(AdminTheme.stone900)
                    Text(settlementExplanation(method))
                        .font(AdminTheme.fontAdminSans(size: 13))
                        .foregroundStyle(AdminTheme.stone700)
                }

                if method == .cash {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(isOn: $leftTip) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("They left a tip")
                                    .font(AdminTheme.fontAdminSans(size: 14, weight: .medium))
                                    .foregroundStyle(AdminTheme.stone900)
                                Text("Add the amount they gave you. It is saved with this cash payment.")
                                    .font(AdminTheme.fontAdminSans(size: 12))
                                    .foregroundStyle(AdminTheme.stone700)
                            }
                        }
                        .tint(AdminTheme.stone900)
                        .disabled(isSubmitting)
                        if leftTip {
                            StickyDecimalField(
                                text: $tipDollars,
                                placeholder: "0.00",
                                isEnabled: !isSubmitting,
                                pin: pinCashTipKeyboard
                            )
                            if cashTipFieldInvalid {
                                Text("Enter a tip greater than $0, up to $10,000.")
                                    .font(AdminTheme.fontAdminSans(size: 12))
                                    .foregroundStyle(Color.semanticRed)
                            } else if cashTipCents > 0 {
                                Text("Tip \(BookingDisplay.formattedCents(cashTipCents)) · Cash total \(BookingDisplay.formattedCents(selectedCashTotalCents + cashTipCents))")
                                    .font(AdminTheme.fontAdminSans(size: 13, weight: .medium))
                                    .foregroundStyle(AdminTheme.stone900)
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Note (optional)")
                        .font(AdminTheme.fontAdminSans(size: 12, weight: .medium))
                        .foregroundStyle(AdminTheme.stone700)
                    TextField("Add context for your records", text: $note)
                        .textFieldStyle(.roundedBorder)
                        .focused($noteFocused)
                        .disabled(isSubmitting)
                }

                ChargeBreakdownView(
                    lines: chargeLines,
                    totalCents: chargeTotalCents,
                    heading: "This visit"
                )

                if !otherVisits.isEmpty {
                    SameDayVisitChecklist(
                        siblings: otherVisits,
                        selectedExtraIds: selectedExtraIds,
                        disabled: isSubmitting
                    ) { id in
                        if selectedExtraIds.contains(id) {
                            selectedExtraIds.remove(id)
                        } else {
                            selectedExtraIds.insert(id)
                        }
                    }
                }

                if !selectedExtraIds.isEmpty {
                    HStack {
                        Text("Charge")
                        Spacer()
                        Text(BookingDisplay.formattedCents(selectedCashTotalCents))
                    }
                    .font(AdminTheme.fontAdminSans(size: 14, weight: .semibold))
                    .foregroundStyle(AdminTheme.stone900)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(AdminTheme.stone50)
                    .clipShape(RoundedRectangle(cornerRadius: AdminTheme.Radius.card))
                    .overlay(
                        RoundedRectangle(cornerRadius: AdminTheme.Radius.card)
                            .stroke(AdminTheme.stone200, lineWidth: 1)
                    )
                }

            }
            .padding(AdminTheme.Spacing.listHorizontal)
            .padding(.bottom, 8)
            }
            .scrollDismissesKeyboard(.never)
            .background(AdminTheme.cream)
            .safeAreaInset(edge: .bottom) {
                Button {
                    Task { await settle(method) }
                } label: {
                    Text(isSubmitting ? "Saving…" : confirmationTitle(method))
                        .font(AdminTheme.fontAdminSans(size: 14, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(AdminTheme.stone900)
                        .clipShape(Capsule())
                }
                .disabled(isSubmitting || (method == .cash && cashTipBlocksSave))
                .padding(.horizontal, AdminTheme.Spacing.listHorizontal)
                .padding(.top, 8)
                .padding(.bottom, 12)
                .background(AdminTheme.cream)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") {
                        pinCashTipKeyboard = false
                        settlementMethod = nil
                    }
                        .disabled(isSubmitting)
                }
            }
        }
    }

    // MARK: - Actions

    private var otherVisits: [SameDayUnsettledVisit] {
        let locked = Set(chargeLines.map(\.id))
        return siblings.filter { !locked.contains($0.id) }
    }

    private var selectedCashTotalCents: Int {
        let extra = otherVisits
            .filter { selectedExtraIds.contains($0.id) }
            .reduce(0) { $0 + $1.quotedCents }
        return chargeTotalCents + extra
    }

    private var selectedSiblingCount: Int {
        selectedExtraIds.count
    }

    private func settlementExplanation(_ method: AppointmentSettlementMethod) -> String {
        switch method {
        case .cash:
            if selectedSiblingCount > 0 {
                return "Record \(BookingDisplay.formattedCents(selectedCashTotalCents)) for this visit plus \(selectedSiblingCount) other \(selectedSiblingCount == 1 ? "appointment" : "appointments") as paid outside Stripe."
            }
            return "Record \(BookingDisplay.formattedCents(chargeTotalCents)) as paid outside Stripe."
        case .complimentary:
            if selectedSiblingCount > 0 {
                return "Record this visit plus \(selectedSiblingCount) other \(selectedSiblingCount == 1 ? "appointment" : "appointments") as settled with no payment collected."
            }
            return "Record this service as settled with no payment collected."
        }
    }

    private func confirmationTitle(_ method: AppointmentSettlementMethod) -> String {
        method == .cash ? "Mark paid cash" : "Mark complimentary"
    }

    private func prepareSettlement(_ method: AppointmentSettlementMethod) {
        errorMessage = nil
        note = ""
        leftTip = false
        pinCashTipKeyboard = false
        tipDollars = ""
        selectedExtraIds = []
        settlementMethod = method
        Task { await loadSiblings() }
    }

    private var cashTipCents: Int {
        guard leftTip else { return 0 }
        return TerminalDiscount.parseDollarsToCents(tipDollars) ?? -1
    }

    /// Red text only after they type something that is not a real tip.
    /// An empty field stays quiet so the placeholder is not treated as $10.
    private var cashTipFieldInvalid: Bool {
        let trimmed = tipDollars.trimmingCharacters(in: .whitespaces)
        guard leftTip, !trimmed.isEmpty else { return false }
        return cashTipCents <= 0 || cashTipCents > 1_000_000
    }

    private var cashTipBlocksSave: Bool {
        leftTip && (cashTipCents <= 0 || cashTipCents > 1_000_000)
    }

    private var tipEditSheet: some View {
        let parsed = TerminalDiscount.parseDollarsToCents(editTipDollars)
        let invalid = !editTipDollars.trimmingCharacters(in: .whitespaces).isEmpty
            && (parsed == nil || (parsed ?? 0) < 0 || (parsed ?? 0) > 1_000_000)
        return NavigationStack {
            ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Change the tip?")
                    .font(AdminTheme.fontAdminSerif(size: 23))
                    .foregroundStyle(AdminTheme.stone900)
                Text("The service amount stays the same. Leave this blank, or enter $0, to clear the tip.")
                    .font(AdminTheme.fontAdminSans(size: 13))
                    .foregroundStyle(AdminTheme.stone700)
                StickyDecimalField(
                    text: $editTipDollars,
                    placeholder: "0.00",
                    isEnabled: !isSubmitting,
                    pin: editingTip && !isSubmitting
                )
                if invalid {
                    Text("Enter a tip from $0 to $10,000.")
                        .font(AdminTheme.fontAdminSans(size: 12))
                        .foregroundStyle(Color.semanticRed)
                }
                if let errorMessage {
                    Text(errorMessage)
                        .font(AdminTheme.fontAdminSans(size: 12))
                        .foregroundStyle(Color.semanticRed)
                }
            }
            .padding(AdminTheme.Spacing.listHorizontal)
            }
            .scrollDismissesKeyboard(.never)
            .background(AdminTheme.cream)
            .safeAreaInset(edge: .bottom) {
                Button {
                    Task { await saveTipEdit(parsed ?? 0) }
                } label: {
                    Text(isSubmitting ? "Saving…" : "Save tip")
                        .font(AdminTheme.fontAdminSans(size: 14, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(AdminTheme.stone900)
                        .clipShape(Capsule())
                }
                .disabled(isSubmitting || invalid)
                .padding(.horizontal, AdminTheme.Spacing.listHorizontal)
                .padding(.top, 8)
                .padding(.bottom, 12)
                .background(AdminTheme.cream)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { editingTip = false }
                        .disabled(isSubmitting)
                }
            }
        }
    }

    @MainActor
    private func loadSiblings() async {
        let local = SameDayUnsettledMatching.visits(
            of: appointment,
            among: knownAppointments
        )
        siblings = local
        do {
            let remote = try await AdminAPIClient.shared.fetchSameDayUnsettled(
                appointmentId: appointment.id
            )
            siblings = SameDayUnsettledMatching.preferRemote(remote, local: local)
        } catch {
            siblings = local
        }
    }

    @MainActor
    private func settle(_ method: AppointmentSettlementMethod) async {
        guard !isSubmitting else { return }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        let snapshot = chargeAppointment
        let extras = AppointmentChargePlan.forcedAdditionalIds(for: snapshot) + Array(selectedExtraIds)
        let chargeId = AppointmentChargePlan.chargeTargetId(for: snapshot)
        do {
            let result = try await AdminAPIClient.shared.settleAppointment(
                appointmentId: chargeId,
                method: method,
                note: note,
                additionalAppointmentIds: extras,
                tipAmountCents: method == .cash ? max(0, cashTipCents) : nil
            )
            if result.succeeded {
                if result.response.clientNoShowFlag == false {
                    appState.noteClientNoShowFlag(
                        phone: appointment.clientPhone,
                        email: appointment.clientEmail,
                        flag: false
                    )
                }
                let settled = settledPayments(from: result.response, chargeId: chargeId)
                if !settled.isEmpty {
                    pendingApply = PendingSettlementApply(
                        payments: settled,
                        parentPayment: settled.first { $0.appointmentId == appointment.id }
                    )
                    settlementMethod = nil
                    return
                }
            }
            errorMessage = result.response.message ?? "Could not save this settlement."
            settlementMethod = nil
        } catch {
            errorMessage = error.localizedDescription
            settlementMethod = nil
        }
    }

    /// Rows the server actually settled. A lone summary applies only to its
    /// own appointment, never to every extra or sibling that was requested.
    private func settledPayments(
        from response: SettlementAPIResponse,
        chargeId: String
    ) -> [AppointmentPaymentSummary] {
        let rows = (response.payments?.isEmpty == false ? response.payments : nil) ?? {
            guard let payment = response.payment else { return [] }
            return [payment]
        }()
        return rows.compactMap { row in
            guard row.isSettled else { return nil }
            if row.appointmentId?.isEmpty == false { return row }
            return AppointmentPaymentSummary(
                id: row.id,
                appointmentId: chargeId,
                paymentKind: row.paymentKind,
                paymentIntentId: row.paymentIntentId,
                readerId: row.readerId,
                status: row.status,
                currency: row.currency,
                baseAmountCents: row.baseAmountCents,
                tipAmountCents: row.tipAmountCents,
                totalAmountCents: row.totalAmountCents,
                failureCode: row.failureCode,
                failureMessage: row.failureMessage,
                note: row.note,
                settledByEmail: row.settledByEmail,
                paidAt: row.paidAt
            )
        }
    }

    @MainActor
    private func saveTipEdit(_ cents: Int) async {
        guard !isSubmitting else { return }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }
        let targetId = editingTipAppointmentId
            ?? AppointmentChargePlan.chargeTargetId(for: chargeAppointment)
        do {
            let result = try await AdminAPIClient.shared.updateCashTip(
                appointmentId: targetId,
                tipAmountCents: cents
            )
            if result.succeeded, let updated = result.response.payment {
                commitPayment(updated, relatedIds: [targetId], payments: nil)
                editingTip = false
            } else {
                errorMessage = result.response.message ?? "Could not save this tip."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func undoSettlement(_ target: SettlementUndo) async {
        guard !isSubmitting else { return }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            let result = try await AdminAPIClient.shared.undoAppointmentSettlement(
                appointmentId: target.appointmentId
            )
            if result.succeeded {
                commitPayment(nil, relatedIds: [target.appointmentId], payments: nil)
            } else if let updated = result.response.payment {
                commitPayment(
                    updated.isSettled ? updated : nil,
                    relatedIds: [target.appointmentId],
                    payments: nil
                )
                errorMessage = result.response.message
            } else {
                errorMessage = result.response.message ?? "Could not undo this settlement."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func flushPendingPaymentApply() {
        guard let pending = pendingApply else { return }
        pendingApply = nil
        let ids = pending.payments.compactMap(\.appointmentId)
        commitPayment(pending.parentPayment, relatedIds: ids, payments: pending.payments)
    }

    private func commitPayment(
        _ updated: AppointmentPaymentSummary?,
        relatedIds: [String],
        payments: [AppointmentPaymentSummary]?
    ) {
        if relatedIds.contains(appointment.id) {
            if payments == nil || updated != nil {
                payment = updated
            }
        }
        onPaymentChanged(updated, relatedIds, payments)
    }
}

private struct PendingSettlementApply {
    let payments: [AppointmentPaymentSummary]
    let parentPayment: AppointmentPaymentSummary?
}

private struct SettlementUndo {
    let appointmentId: String
    let payment: AppointmentPaymentSummary
}

extension AppointmentSettlementMethod: Identifiable {
    var id: String { rawValue }
}

/// Decimal pad that stays up inside a sheet opened from another sheet.
/// A SwiftUI `TextField` there shows the keyboard and then drops it.
private struct StickyDecimalField: UIViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var isEnabled: Bool
    var pin: Bool

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.keyboardType = .decimalPad
        field.borderStyle = .roundedRect
        field.placeholder = placeholder
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.font = UIFont.preferredFont(forTextStyle: .body)
        field.delegate = context.coordinator
        field.addTarget(
            context.coordinator,
            action: #selector(Coordinator.changed(_:)),
            for: .editingChanged
        )
        field.setContentHuggingPriority(.required, for: .vertical)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        if pin, !context.coordinator.wasPinned {
            context.coordinator.reclaims = 0
        }
        context.coordinator.wasPinned = pin
        context.coordinator.parent = self
        if field.text != text {
            field.text = text
        }
        field.isEnabled = isEnabled
        guard pin, isEnabled, field.window != nil, !field.isFirstResponder else { return }
        guard context.coordinator.reclaims < 4 else { return }
        context.coordinator.reclaims += 1
        DispatchQueue.main.async {
            guard context.coordinator.parent.pin, context.coordinator.parent.isEnabled else { return }
            guard field.window != nil, !field.isFirstResponder else { return }
            if let window = field.window,
               let other = Self.firstResponder(in: window),
               other !== field {
                return
            }
            field.becomeFirstResponder()
        }
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: UITextField,
        context: Context
    ) -> CGSize? {
        CGSize(width: proposal.width ?? 280, height: 36)
    }

    private static func firstResponder(in view: UIView) -> UIView? {
        if view.isFirstResponder { return view }
        for child in view.subviews {
            if let found = firstResponder(in: child) { return found }
        }
        return nil
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: StickyDecimalField
        var wasPinned = false
        var reclaims = 0

        init(_ parent: StickyDecimalField) {
            self.parent = parent
        }

        @objc func changed(_ field: UITextField) {
            let next = field.text ?? ""
            if parent.text != next {
                parent.text = next
            }
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            guard parent.pin, parent.isEnabled, reclaims < 4 else { return }
            reclaims += 1
            DispatchQueue.main.async {
                guard self.parent.pin, self.parent.isEnabled else { return }
                guard textField.window != nil, !textField.isFirstResponder else { return }
                if let window = textField.window,
                   let other = StickyDecimalField.firstResponder(in: window),
                   other !== textField {
                    return
                }
                textField.becomeFirstResponder()
            }
        }
    }
}
