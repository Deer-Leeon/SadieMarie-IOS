import Foundation

/// One client's services on a single studio day, in start order.
enum SameDayClientVisits {
    static func list(anchored: Appointment, among: [Appointment]) -> [Appointment] {
        var byId: [String: Appointment] = [:]

        func consider(_ item: Appointment) {
            if item.id == anchored.id {
                byId[item.id] = anchored
            } else if byId[item.id] == nil {
                byId[item.id] = item
            }
            for extra in item.extras {
                consider(extra)
            }
        }

        for item in among {
            consider(item)
        }
        consider(anchored)

        let day = dayKey(anchored)
        let rows = byId.values.filter { item in
            if item.id == anchored.id { return true }
            if BookingDisplay.isCanceled(item) || BookingDisplay.isNoShow(item) { return false }
            guard sameClient(anchored, item) else { return false }
            guard let day, dayKey(item) == day else { return false }
            return true
        }
        return rows.sorted(by: startThenId)
    }

    static func ordered(_ services: [Appointment], selectedIds: Set<String>) -> [Appointment] {
        listKeepingOrder(services).filter { selectedIds.contains($0.id) }
    }

    static func listKeepingOrder(_ services: [Appointment]) -> [Appointment] {
        services.sorted(by: startThenId)
    }

    static func ownMinutes(_ appointment: Appointment) -> Int {
        if let catalogue = appointment.catalogueDurationMins, catalogue > 0 {
            return catalogue
        }
        let extraMinutes = appointment.extras.reduce(0) { $0 + ownMinutes($1) }
        if let chair = appointment.chairDurationMins, chair > extraMinutes {
            return chair - extraMinutes
        }
        if appointment.extras.isEmpty, let span = spanMinutes(appointment), span > 0 {
            return span
        }
        return 30
    }

    static func totalMinutes(_ services: [Appointment]) -> Int {
        services.reduce(0) { $0 + ownMinutes($1) }
    }

    static func totalPrice(_ services: [Appointment]) -> Double? {
        let prices = services.compactMap(\.servicePrice)
        guard !prices.isEmpty else { return nil }
        return prices.reduce(0, +)
    }

    /// Clock slice for one service inside a shared chair block.
    /// A lone service keeps its stored start and end. Extras share that
    /// stored window, so a visit with add-ons is split by catalogue length.
    static func detailTimeRange(
        for service: Appointment,
        among services: [Appointment]
    ) -> String {
        let group = services.filter { visitKey($0) == visitKey(service) }
        guard group.count > 1 else {
            return BookingDisplay.formattedDetailTimeRange(for: service)
        }
        let ordered = group.sorted { a, b in
            let aIsParent = (a.attachedToAppointmentId ?? "").isEmpty
            let bIsParent = (b.attachedToAppointmentId ?? "").isEmpty
            if aIsParent != bIsParent { return aIsParent }
            return a.id < b.id
        }
        let starts = ordered.compactMap {
            $0.bookingTime.flatMap(BookingDisplay.iso8601Date(from:))
        }
        guard let visitStart = starts.min() else {
            return BookingDisplay.formattedDetailTimeRange(for: service)
        }
        var cursor = visitStart
        for item in ordered {
            let minutes = max(ownMinutes(item), 1)
            let end = cursor.addingTimeInterval(TimeInterval(minutes * 60))
            if item.id == service.id {
                return BookingDisplay.formattedDetailClockRange(from: cursor, to: end)
            }
            cursor = end
        }
        return BookingDisplay.formattedDetailTimeRange(for: service)
    }

    private static func visitKey(_ appointment: Appointment) -> String {
        if let parent = appointment.attachedToAppointmentId, !parent.isEmpty {
            return parent
        }
        return appointment.id
    }

    /// "Color, then Gloss" in the order given.
    static func thenLine(_ names: [String]) -> String {
        let clean = names
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if clean.isEmpty { return "these services" }
        if clean.count == 1 { return clean[0] }
        if clean.count == 2 { return "\(clean[0]), then \(clean[1])" }
        return "\(clean.dropLast().joined(separator: ", ")), then \(clean[clean.count - 1])"
    }

    private static func startThenId(_ a: Appointment, _ b: Appointment) -> Bool {
        let left = a.bookingTime.flatMap(BookingDisplay.iso8601Date(from:)) ?? .distantFuture
        let right = b.bookingTime.flatMap(BookingDisplay.iso8601Date(from:)) ?? .distantFuture
        if left != right { return left < right }
        return a.id < b.id
    }

    private static func dayKey(_ appointment: Appointment) -> String? {
        guard let iso = appointment.bookingTime else { return nil }
        return StudioTime.yyyyMMdd(fromIsoUtc: iso)
    }

    private static func spanMinutes(_ appointment: Appointment) -> Int? {
        guard
            let startISO = appointment.bookingTime,
            let endISO = appointment.endTime,
            let start = BookingDisplay.iso8601Date(from: startISO),
            let end = BookingDisplay.iso8601Date(from: endISO)
        else { return nil }
        let minutes = Int(end.timeIntervalSince(start) / 60)
        return minutes > 0 ? minutes : nil
    }

    private static func sameClient(_ a: Appointment, _ b: Appointment) -> Bool {
        if a.belongsToClient(phone: b.clientPhone, email: b.clientEmail) { return true }
        if b.belongsToClient(phone: a.clientPhone, email: a.clientEmail) { return true }
        let left = displayName(a)
        let right = displayName(b)
        return !left.isEmpty && left == right
    }

    private static func displayName(_ appointment: Appointment) -> String {
        let first = (appointment.clientFirstName ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let last = (appointment.clientLastName ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return "\(first) \(last)".trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
