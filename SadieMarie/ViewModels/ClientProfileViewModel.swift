import Foundation
import Observation

@MainActor
@Observable
final class ClientProfileViewModel {
    let entry: ClientProfileEntry

    private(set) var client: Client?
    private(set) var history: [Appointment] = []
    private(set) var crmStats = ClientHistoryCrmStats()
    private(set) var notes: String = ""
    private(set) var savedNotes: String = ""
    private(set) var photos: [ClientPhoto] = []

    private(set) var isBootstrapping = false
    private(set) var isLoadingDossier = false
    private(set) var isLoadingPhotos = false
    private(set) var isUploadingPhoto = false
    private(set) var isSavingNotes = false
    private(set) var isSavingIdentity = false

    private(set) var bootstrapError: String?
    private(set) var dossierError: String?
    private(set) var notesError: String?
    private(set) var photosError: String?
    private(set) var identityError: String?

    /// Legacy flag — email is optional; kept false so bootstrap no longer blocks on email.
    private(set) var awaitingBootstrapEmail = false
    var bootstrapEmailDraft = ""
    var bootstrapEmailTouched = false

    var notesDirty: Bool { notes != savedNotes }

    var bootstrapEmailInvalid: Bool {
        bootstrapEmailTouched && !ClientEmail.isValidOptional(bootstrapEmailDraft)
    }

    var canSubmitBootstrapEmail: Bool {
        ClientEmail.isValidOptional(bootstrapEmailDraft)
    }

    var displayName: String {
        client?.displayName ?? "Client"
    }

    init(entry: ClientProfileEntry) {
        self.entry = entry
        if case .directory(let seed) = entry {
            client = seed
            crmStats = ClientHistoryCrmStats(
                totalBookings: seed.stats.bookingCount,
                lifetimeValue: seed.stats.ltv,
                hasVaultedCard: seed.hasVaultedCard,
                riskFlag: seed.riskFlag,
                lastBookedAt: seed.lastBookingAt,
                strikeCount: seed.strikeCount ?? 0,
                noShowCount: seed.noShowCount ?? 0,
                noShowAdminCount: seed.noShowAdminCount ?? 0,
                noShowAutoCancelCount: seed.noShowAutoCancelCount ?? 0,
                noShowAutoRescheduleCount: seed.noShowAutoRescheduleCount ?? 0,
                lateChangeCount: seed.lateChangeCount ?? 0,
                lateChangeCancelCount: seed.lateChangeCancelCount ?? 0,
                lateChangeRescheduleCount: seed.lateChangeRescheduleCount ?? 0,
                noShowFlag: seed.noShowFlag ?? false,
                noShowWaiveNext: seed.noShowWaiveNext ?? true,
                lateChangeWaiveNext: seed.lateChangeWaiveNext ?? true
            )
        }
    }

    func load() async {
        switch entry {
        case .directory:
            await loadDossier()
        case .fromAppointment(let appointment):
            let email = ClientEmail.validatedOptional(appointment.clientEmail ?? "")
            await bootstrapClient(from: appointment, email: email)
            if client != nil {
                await loadDossier()
            }
        }
    }

    func reloadDossier() async {
        await loadDossier()
    }

    func loadPhotosIfNeeded() async {
        guard photos.isEmpty, !isLoadingPhotos else { return }
        await reloadPhotos()
    }

    func reloadPhotos() async {
        guard let clientId = client?.id else { return }

        isLoadingPhotos = true
        photosError = nil
        defer { isLoadingPhotos = false }

        do {
            photos = try await AdminAPIClient.shared.fetchClientPhotos(id: clientId)
        } catch {
            photosError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func uploadPhoto(data: Data, filename: String, mimeType: String) async -> Bool {
        guard let clientId = client?.id else { return false }

        isUploadingPhoto = true
        photosError = nil
        defer { isUploadingPhoto = false }

        do {
            let photo = try await AdminAPIClient.shared.uploadClientPhoto(
                id: clientId,
                imageData: data,
                filename: filename,
                mimeType: mimeType
            )
            photos.insert(photo, at: 0)
            return true
        } catch {
            photosError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return false
        }
    }

    func deletePhoto(_ photo: ClientPhoto) async -> Bool {
        guard let clientId = client?.id else { return false }

        photosError = nil
        do {
            try await AdminAPIClient.shared.deleteClientPhoto(
                id: clientId,
                photoId: photo.id,
                blobUrl: photo.blobUrl
            )
            photos.removeAll { $0.id == photo.id }
            return true
        } catch {
            photosError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return false
        }
    }

    func saveNotes() async -> Bool {
        guard let clientId = client?.id else { return false }
        guard notesDirty else { return true }

        isSavingNotes = true
        notesError = nil
        defer { isSavingNotes = false }

        do {
            try await AdminAPIClient.shared.updateClientNotes(id: clientId, notes: notes)
            savedNotes = notes
            return true
        } catch {
            notesError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return false
        }
    }

    func updateNotesDraft(_ text: String) {
        notes = text
    }

    func submitBootstrapEmail() async -> Bool {
        bootstrapEmailTouched = true
        guard ClientEmail.isValidOptional(bootstrapEmailDraft) else {
            bootstrapError = ClientEmail.validationMessage
            return false
        }
        guard case .fromAppointment(let appointment) = entry else { return false }

        await bootstrapClient(
            from: appointment,
            email: ClientEmail.validatedOptional(bootstrapEmailDraft)
        )
        guard client != nil else { return false }

        awaitingBootstrapEmail = false
        await loadDossier()
        return true
    }

    func saveIdentity(firstName: String?, lastName: String?, email: String?) async -> Bool {
        guard let clientId = client?.id else { return false }

        if let email, !ClientEmail.isValidOptional(email) {
            identityError = ClientEmail.validationMessage
            return false
        }
        let validatedEmail = email.flatMap { ClientEmail.validatedOptional($0) }

        isSavingIdentity = true
        identityError = nil
        defer { isSavingIdentity = false }

        do {
            let updated = try await AdminAPIClient.shared.updateClientIdentity(
                id: clientId,
                payload: ClientIdentityPayload(
                    firstName: firstName,
                    lastName: lastName,
                    email: validatedEmail
                )
            )
            client = mergeClient(updated)
            return true
        } catch let error as AdminAPIError {
            identityError = AdminAPIResponseParser.clientEmailErrorMessage(from: error)
            return false
        } catch {
            identityError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return false
        }
    }

    private(set) var isClearingNoShowFlag = false
    private(set) var noShowFlagError: String?

    var showsNoShowFlag: Bool {
        crmStats.noShowFlag || client?.noShowFlag == true
    }

    func clearNoShowFlag() async -> Bool {
        guard let clientId = client?.id else { return false }

        isClearingNoShowFlag = true
        noShowFlagError = nil
        defer { isClearingNoShowFlag = false }

        do {
            let updated = try await AdminAPIClient.shared.clearClientNoShowFlag(id: clientId)
            client = mergeClient(updated)
            crmStats = ClientHistoryCrmStats(
                totalBookings: crmStats.totalBookings,
                lifetimeValue: crmStats.lifetimeValue,
                hasVaultedCard: crmStats.hasVaultedCard,
                riskFlag: crmStats.riskFlag,
                lastBookedAt: crmStats.lastBookedAt,
                strikeCount: crmStats.strikeCount,
                noShowCount: updated.noShowCount ?? crmStats.noShowCount,
                noShowAdminCount: crmStats.noShowAdminCount,
                noShowAutoCancelCount: crmStats.noShowAutoCancelCount,
                noShowAutoRescheduleCount: crmStats.noShowAutoRescheduleCount,
                lateChangeCount: crmStats.lateChangeCount,
                lateChangeCancelCount: crmStats.lateChangeCancelCount,
                lateChangeRescheduleCount: crmStats.lateChangeRescheduleCount,
                noShowFlag: false,
                noShowWaiveNext: updated.noShowWaiveNext ?? crmStats.noShowWaiveNext,
                lateChangeWaiveNext: updated.lateChangeWaiveNext ?? crmStats.lateChangeWaiveNext
            )
            return true
        } catch {
            noShowFlagError =
                (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return false
        }
    }

    private(set) var isGrantingFeeWaive = false
    private(set) var feeWaiveError: String?

    func grantFeeWaive(kind: GrantClientFeeWaivePayload.Kind) async -> Bool {
        await setFeeWaive(kind: kind, waiveNext: true)
    }

    func revokeFeeWaive(kind: GrantClientFeeWaivePayload.Kind) async -> Bool {
        await setFeeWaive(kind: kind, waiveNext: false)
    }

    private func setFeeWaive(kind: GrantClientFeeWaivePayload.Kind, waiveNext: Bool) async -> Bool {
        guard let clientId = client?.id else { return false }

        isGrantingFeeWaive = true
        feeWaiveError = nil
        defer { isGrantingFeeWaive = false }

        do {
            let updated = try await AdminAPIClient.shared.grantClientFeeWaive(
                id: clientId,
                kind: kind,
                waiveNext: waiveNext
            )
            client = mergeClient(updated)
            crmStats = ClientHistoryCrmStats(
                totalBookings: crmStats.totalBookings,
                lifetimeValue: crmStats.lifetimeValue,
                hasVaultedCard: crmStats.hasVaultedCard,
                riskFlag: crmStats.riskFlag,
                lastBookedAt: crmStats.lastBookedAt,
                strikeCount: crmStats.strikeCount,
                noShowCount: updated.noShowCount ?? crmStats.noShowCount,
                noShowAdminCount: updated.noShowAdminCount ?? crmStats.noShowAdminCount,
                noShowAutoCancelCount: updated.noShowAutoCancelCount ?? crmStats.noShowAutoCancelCount,
                noShowAutoRescheduleCount: updated.noShowAutoRescheduleCount ?? crmStats.noShowAutoRescheduleCount,
                lateChangeCount: updated.lateChangeCount ?? crmStats.lateChangeCount,
                lateChangeCancelCount: updated.lateChangeCancelCount ?? crmStats.lateChangeCancelCount,
                lateChangeRescheduleCount: updated.lateChangeRescheduleCount ?? crmStats.lateChangeRescheduleCount,
                noShowFlag: updated.noShowFlag ?? crmStats.noShowFlag,
                noShowWaiveNext: updated.noShowWaiveNext ?? (kind == .noShow ? waiveNext : crmStats.noShowWaiveNext),
                lateChangeWaiveNext: updated.lateChangeWaiveNext ?? (kind == .lateChange ? waiveNext : crmStats.lateChangeWaiveNext)
            )
            return true
        } catch {
            feeWaiveError =
                (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return false
        }
    }

    private(set) var isPatchingReviewFlags = false
    private(set) var reviewFlagsError: String?
    private var reviewFlagsSaveGeneration = 0

    func applyReviewFlagChange(
        reviewRequestPending: Bool? = nil,
        googleReviewStars: Int? = nil,
        clearStars: Bool = false,
        onUpdated: ((Client) -> Void)? = nil
    ) {
        guard let current = client else { return }

        reviewFlagsError = nil
        let snapshot = current
        let optimistic = current.withReviewFlags(
            pending: reviewRequestPending,
            stars: googleReviewStars,
            clearStars: clearStars
        )
        client = optimistic
        onUpdated?(optimistic)

        reviewFlagsSaveGeneration += 1
        let generation = reviewFlagsSaveGeneration
        Task {
            await persistReviewFlags(
                reviewRequestPending: reviewRequestPending,
                googleReviewStars: googleReviewStars,
                clearStars: clearStars,
                generation: generation,
                snapshot: snapshot,
                onUpdated: onUpdated
            )
        }
    }

    private func persistReviewFlags(
        reviewRequestPending: Bool?,
        googleReviewStars: Int?,
        clearStars: Bool,
        generation: Int,
        snapshot: Client,
        onUpdated: ((Client) -> Void)?
    ) async {
        let clientId = snapshot.id
        isPatchingReviewFlags = true
        defer {
            if generation == reviewFlagsSaveGeneration {
                isPatchingReviewFlags = false
            }
        }

        do {
            let updated = try await AdminAPIClient.shared.patchClientReviewFlags(
                id: clientId,
                reviewRequestPending: reviewRequestPending,
                googleReviewStars: googleReviewStars,
                clearGoogleReviewStars: clearStars
            )
            guard generation == reviewFlagsSaveGeneration else { return }
            let merged = mergeClient(updated)
            client = merged
            onUpdated?(merged)
        } catch {
            guard generation == reviewFlagsSaveGeneration else { return }
            client = snapshot
            onUpdated?(snapshot)
            reviewFlagsError =
                (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func noteManualReviewSmsSent(onUpdated: ((Client) -> Void)? = nil) {
        guard let current = client else { return }
        let next = current.withReviewFlags(pending: false)
        client = next
        onUpdated?(next)
    }

    private(set) var isMarkingConsentReviewed = false
    private(set) var consentReviewError: String?

    func clearConsentReviewError() {
        consentReviewError = nil
    }

    func markConsentTechnicianReviewed() async -> Bool {
        guard let clientId = client?.id else { return false }

        isMarkingConsentReviewed = true
        consentReviewError = nil
        defer { isMarkingConsentReviewed = false }

        do {
            let updated = try await AdminAPIClient.shared.markConsentTechnicianReviewed(id: clientId)
            client = mergeClient(updated)
            return true
        } catch {
            consentReviewError = AdminAPIResponseParser.userFacingMessage(
                from: error,
                fallback: "Couldn’t stamp the consent PDF. Try again."
            )
            return false
        }
    }

    // MARK: - Private

    private func bootstrapClient(from appointment: Appointment, email: String?) async {
        guard client == nil else { return }

        let phone = appointment.clientPhone?.filter(\.isNumber) ?? ""
        guard !phone.isEmpty else {
            bootstrapError = "This booking has no phone number, so a client profile cannot be opened."
            return
        }

        isBootstrapping = true
        bootstrapError = nil
        defer { isBootstrapping = false }

        do {
            client = try await AdminAPIClient.shared.bootstrapClient(
                phone: phone,
                firstName: appointment.clientFirstName,
                lastName: appointment.clientLastName,
                email: email
            )
        } catch let error as AdminAPIError {
            bootstrapError = AdminAPIResponseParser.clientEmailErrorMessage(from: error)
        } catch {
            bootstrapError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func applyClientNoShowFlag(phone: String?, email: String?, flag: Bool) {
        guard clientMatches(phone: phone, email: email) else { return }
        history = history.map { $0.withClientNoShowFlag(flag) }
        if let current = client {
            client = current.withNoShowFlag(flag)
        }
        crmStats = ClientHistoryCrmStats(
            totalBookings: crmStats.totalBookings,
            lifetimeValue: crmStats.lifetimeValue,
            hasVaultedCard: crmStats.hasVaultedCard,
            riskFlag: crmStats.riskFlag,
            lastBookedAt: crmStats.lastBookedAt,
            strikeCount: crmStats.strikeCount,
            noShowCount: crmStats.noShowCount,
            noShowAdminCount: crmStats.noShowAdminCount,
            noShowAutoCancelCount: crmStats.noShowAutoCancelCount,
            noShowAutoRescheduleCount: crmStats.noShowAutoRescheduleCount,
            lateChangeCount: crmStats.lateChangeCount,
            lateChangeCancelCount: crmStats.lateChangeCancelCount,
            lateChangeRescheduleCount: crmStats.lateChangeRescheduleCount,
            noShowFlag: flag,
            noShowWaiveNext: crmStats.noShowWaiveNext,
            lateChangeWaiveNext: crmStats.lateChangeWaiveNext
        )
    }

    private func clientMatches(phone: String?, email: String?) -> Bool {
        guard let client else { return false }
        let clientDigits = (client.phone ?? "").filter(\.isNumber)
        let patchDigits = (phone ?? "").filter(\.isNumber)
        if !clientDigits.isEmpty, !patchDigits.isEmpty,
           clientDigits == patchDigits
            || clientDigits.hasSuffix(patchDigits)
            || patchDigits.hasSuffix(clientDigits)
        {
            return true
        }
        let clientEmail = (client.email ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let patchEmail = (email ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return !clientEmail.isEmpty && clientEmail == patchEmail
    }

    func applyPayment(appointmentId: String, payment: AppointmentPaymentSummary?) {
        applyPayment(appointmentIds: [appointmentId], payment: payment)
    }

    func applyPayment(
        appointmentIds: [String],
        payment: AppointmentPaymentSummary?,
        payments: [AppointmentPaymentSummary]? = nil
    ) {
        let ids = appointmentIds
        guard !ids.isEmpty || payments?.isEmpty == false else { return }
        history = history.map { appointment in
            appointment.withPatchedPayments(ids: ids, payment: payment, payments: payments)
        }
    }

    func replaceAppointment(_ visit: Appointment) {
        history = history.map { appointment in
            appointment.id == visit.id ? appointment.mergingVisit(visit) : appointment
        }
    }

    private func loadDossier() async {
        guard let clientId = client?.id else { return }

        isLoadingDossier = true
        dossierError = nil
        defer { isLoadingDossier = false }

        async let historyTask = AdminAPIClient.shared.fetchClientHistory(id: clientId)
        async let notesTask = AdminAPIClient.shared.fetchClientNotes(id: clientId)

        do {
            let historyResponse = try await historyTask
            history = Appointment.nestAttachedExtras(historyResponse.appointments)
                .filter { !$0.isAttachedExtra }
            crmStats = historyResponse.crmStats
            if let existing = client {
                client = Client(
                    id: existing.id,
                    firstName: existing.firstName,
                    lastName: existing.lastName,
                    email: existing.email,
                    phone: existing.phone,
                    riskFlag: historyResponse.crmStats.riskFlag || existing.riskFlag,
                    hasVaultedCard: historyResponse.crmStats.hasVaultedCard || existing.hasVaultedCard,
                    lastBookingAt: existing.lastBookingAt,
                    stats: ClientCrmStats(
                        bookingCount: historyResponse.crmStats.totalBookings,
                        ltv: historyResponse.crmStats.lifetimeValue
                    ),
                    strikeCount: existing.strikeCount,
                    noShowCount: historyResponse.crmStats.noShowCount,
                    noShowAdminCount: historyResponse.crmStats.noShowAdminCount,
                    noShowAutoCancelCount: historyResponse.crmStats.noShowAutoCancelCount,
                    noShowAutoRescheduleCount: historyResponse.crmStats.noShowAutoRescheduleCount,
                    lateChangeCount: historyResponse.crmStats.lateChangeCount,
                    lateChangeCancelCount: historyResponse.crmStats.lateChangeCancelCount,
                    lateChangeRescheduleCount: historyResponse.crmStats.lateChangeRescheduleCount,
                    noShowFlag: historyResponse.crmStats.noShowFlag,
                    noShowWaiveNext: historyResponse.crmStats.noShowWaiveNext,
                    lateChangeWaiveNext: historyResponse.crmStats.lateChangeWaiveNext,
                    hasConsented: existing.hasConsented,
                    consentFormUrl: existing.consentFormUrl,
                    consentTechnicianReviewedAt: existing.consentTechnicianReviewedAt,
                    reviewRequestPending: existing.reviewRequestPending,
                    googleReviewNoted: existing.googleReviewNoted,
                    googleReviewStars: existing.googleReviewStars,
                    googleReviewNotedAt: existing.googleReviewNotedAt,
                    reviewRequestLastSentAt: existing.reviewRequestLastSentAt
                )
            }
        } catch {
            dossierError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }

        do {
            let loadedNotes = try await notesTask
            notes = loadedNotes
            savedNotes = loadedNotes
        } catch {
            if notesError == nil {
                notesError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    private func mergeClient(_ updated: Client) -> Client {
        Client(
            id: updated.id,
            firstName: updated.firstName,
            lastName: updated.lastName,
            email: updated.email,
            phone: updated.phone,
            riskFlag: crmStats.riskFlag || updated.riskFlag,
            hasVaultedCard: crmStats.hasVaultedCard || updated.hasVaultedCard,
            lastBookingAt: updated.lastBookingAt ?? client?.lastBookingAt,
            stats: ClientCrmStats(
                bookingCount: crmStats.totalBookings,
                ltv: crmStats.lifetimeValue
            ),
            strikeCount: updated.strikeCount ?? client?.strikeCount,
            noShowCount: updated.noShowCount ?? client?.noShowCount,
            noShowAdminCount: updated.noShowAdminCount ?? client?.noShowAdminCount ?? crmStats.noShowAdminCount,
            noShowAutoCancelCount: updated.noShowAutoCancelCount ?? client?.noShowAutoCancelCount ?? crmStats.noShowAutoCancelCount,
            noShowAutoRescheduleCount: updated.noShowAutoRescheduleCount ?? client?.noShowAutoRescheduleCount ?? crmStats.noShowAutoRescheduleCount,
            lateChangeCount: updated.lateChangeCount ?? client?.lateChangeCount ?? crmStats.lateChangeCount,
            lateChangeCancelCount: updated.lateChangeCancelCount ?? client?.lateChangeCancelCount ?? crmStats.lateChangeCancelCount,
            lateChangeRescheduleCount: updated.lateChangeRescheduleCount ?? client?.lateChangeRescheduleCount ?? crmStats.lateChangeRescheduleCount,
            noShowFlag: updated.noShowFlag ?? client?.noShowFlag,
            noShowWaiveNext: updated.noShowWaiveNext ?? client?.noShowWaiveNext ?? crmStats.noShowWaiveNext,
            lateChangeWaiveNext: updated.lateChangeWaiveNext ?? client?.lateChangeWaiveNext ?? crmStats.lateChangeWaiveNext,
            hasConsented: updated.hasConsented ?? client?.hasConsented,
            consentFormUrl: updated.consentFormUrl ?? client?.consentFormUrl,
            consentTechnicianReviewedAt: updated.consentTechnicianReviewedAt
                ?? client?.consentTechnicianReviewedAt,
            reviewRequestPending: updated.reviewRequestPending ?? client?.reviewRequestPending,
            googleReviewNoted: updated.googleReviewNoted ?? (updated.googleReviewStars != nil),
            googleReviewStars: updated.googleReviewStars,
            googleReviewNotedAt: updated.googleReviewStars != nil
                ? (updated.googleReviewNotedAt ?? client?.googleReviewNotedAt)
                : updated.googleReviewNotedAt,
            reviewRequestLastSentAt: updated.reviewRequestLastSentAt
                ?? client?.reviewRequestLastSentAt
        )
    }
}
