import Foundation

extension AdminAPIClient {

    /// `GET /api/admin/manual-booking/services` — Cal event-type map for the wizard.
    func fetchManualBookingServices() async throws -> ManualBookingServicesMaps {
        try await fetch(
            "manual-booking/services",
            as: ManualBookingServicesMaps.self,
            cachePolicy: .reloadIgnoringLocalCacheData
        )
    }

    /// `GET /api/admin/manual-booking/slots` — Cal.com availability proxy.
    func fetchManualBookingSlots(
        eventTypeId: Int,
        date: String,
        end: String? = nil,
        durationMins: Int? = nil,
        excludeAppointmentIds: [String] = []
    ) async throws -> Data {
        var queryItems = [
            URLQueryItem(name: "eventTypeId", value: String(eventTypeId)),
            URLQueryItem(name: "date", value: date),
        ]
        if let end, end != date {
            queryItems.append(URLQueryItem(name: "end", value: end))
        }
        if let durationMins, durationMins > 0 {
            queryItems.append(URLQueryItem(name: "durationMins", value: String(durationMins)))
        }
        if !excludeAppointmentIds.isEmpty {
            queryItems.append(
                URLQueryItem(name: "exclude", value: excludeAppointmentIds.joined(separator: ","))
            )
        }
        return try await fetchData(
            "manual-booking/slots",
            queryItems: queryItems,
            cachePolicy: .reloadIgnoringLocalCacheData
        )
    }

    /// `POST /api/admin/manual-booking/create` — Cal.com booking (step 1 of 2).
    func createManualBooking(_ payload: ManualBookingCreatePayload) async throws -> Data {
        try await fetchData(
            "manual-booking/create",
            method: .post,
            body: try payload.encodedJSON(),
            cachePolicy: .reloadIgnoringLocalCacheData
        )
    }

    /// `POST /api/admin/manual-booking/complete` — local DB sync + SMS (step 2 of 2).
    func completeManualBooking(_ payload: ManualBookingCompletePayload) async throws {
        _ = try await fetchData(
            "manual-booking/complete",
            method: .post,
            body: try payload.encodedJSON(),
            cachePolicy: .reloadIgnoringLocalCacheData
        )
    }
}
