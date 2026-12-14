/*
 Copyright 2026 Adobe. All rights reserved.
 This file is licensed to you under the Apache License, Version 2.0 (the "License");
 you may not use this file except in compliance with the License. You may obtain a copy
 of the License at http://www.apache.org/licenses/LICENSE-2.0

 Unless required by applicable law or agreed to in writing, software distributed under
 the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR REPRESENTATIONS
 OF ANY KIND, either express or implied. See the License for the specific language
 governing permissions and limitations under the License.
 */

import SwiftUI
import AEPBrandConcierge

@MainActor
final class ParkWhizBookingStore: ObservableObject {
    static let shared = ParkWhizBookingStore()
    @Published private(set) var identityRevision = 0
    @Published private(set) var handoffStatus = ParkWhizHandoffStatus.idle
    private(set) var bookingIds: [String] = []
    private let publish: ([String: Any]) throws -> Void
    private let send: (String, [String: Any],
                       @escaping @MainActor (Result<Void, ConciergeDataHandoffError>) -> Void) throws -> Void
    private var retryableBookingId: String?
    private var activeAttempt: UUID?

    init(publish: @escaping ([String: Any]) throws -> Void = { try Concierge.updateXDMContext($0) },
         send: @escaping (String, [String: Any],
                          @escaping @MainActor (Result<Void, ConciergeDataHandoffError>) -> Void) throws -> Void = {
             hint, fields, completion in
             Concierge.sendDataHandoff(routingHint: hint, xdmFields: fields, completion: completion)
         }) {
        self.publish = publish
        self.send = send
    }

    @discardableResult
    func receive(_ body: Any, origin: URL, identityRevision: Int) -> String? {
        guard identityRevision == self.identityRevision, ParkWhizPurchase.isAllowedURL(origin),
              let booking = ParkWhizPurchase.bookingId(body), !bookingIds.contains(booking) else { return nil }
        let updated = bookingIds + [booking]
        do {
            try publish(["_sacramentokings": ["conciergeContext": [
                "parkingBookings": ["pastBookings": updated.map { ["bookingId": $0] }]
            ]]])
        } catch {
            guard identityRevision == self.identityRevision else { return nil }
            handoffStatus = .recordingFailed
            return nil
        }
        guard identityRevision == self.identityRevision else { return nil }
        bookingIds = updated
        sendStatus(for: booking, identityRevision: identityRevision)
        return booking
    }

    func retryStatus() {
        guard handoffStatus == .rejected, let booking = retryableBookingId else { return }
        sendStatus(for: booking, identityRevision: identityRevision)
    }

    func identityDidReset() {
        identityRevision += 1
        bookingIds.removeAll()
        retryableBookingId = nil
        activeAttempt = nil
        handoffStatus = .idle
    }

    private func sendStatus(for booking: String, identityRevision: Int) {
        guard identityRevision == self.identityRevision else { return }
        let attempt = UUID()
        activeAttempt = attempt
        handoffStatus = .sending
        retryableBookingId = nil
        let fields: [String: Any] = ["_sacramentokings": [
            "conciergeAction": ["parkingHandoff": ["bookingId": booking]]
        ]]

        do {
            try send("parking-booking-status", fields) { [weak self] result in
                guard let self, self.identityRevision == identityRevision,
                      self.activeAttempt == attempt else { return }
                self.activeAttempt = nil
                switch result {
                case .success:
                    self.handoffStatus = .succeeded
                    self.retryableBookingId = nil
                case .failure(let error):
                    if Self.isKnownRejection(error) {
                        self.handoffStatus = .rejected
                        self.retryableBookingId = booking
                    } else {
                        self.handoffStatus = .uncertain
                        self.retryableBookingId = nil
                    }
                }
            }
        } catch {
            guard identityRevision == self.identityRevision, activeAttempt == attempt else { return }
            activeAttempt = nil
            handoffStatus = .uncertain
            retryableBookingId = nil
        }
    }

    private static func isKnownRejection(_ error: ConciergeDataHandoffError) -> Bool {
        switch error {
        case .missingEventData, .emptyXdmFields, .invalidXdmFieldValue, .reservedKeyCollision,
             .noActiveSession, .chatInProgress:
            return true
        case .deliveryFailed, .emptyResponse, .deliveryTimeout, .noResponse:
            return false
        }
    }
}
