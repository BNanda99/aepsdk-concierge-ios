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

import Foundation
import AEPBrandConcierge
import AEPServices
import Combine
import SwiftUI

/// App-owned F&B coordination across card instances. Which card is newest comes from the SDK's
/// `isLatest` context flag, never from display order: SwiftUI doesn't show transcript rows in
/// transcript order, so a card whose `onAppear` fires later can be older.
@MainActor
final class FnbOrderStore: ObservableObject {
    static let shared = FnbOrderStore()

    @Published private(set) var submittedMenuCardIds = Set<String>()
    /// Menus that checkout closed; menus displayed after checkout stay open.
    @Published private(set) var closedMenuCardIds = Set<String>()
    @Published private(set) var stateRevision = 0
    /// Carts whose snapshot claimed the current order when they were displayed as the newest cart.
    @Published private(set) var claimedCartCardIds = Set<String>()
    @Published private(set) var removals = Set<String>()
    private(set) var identityRevision = 0

    private(set) var currentOrderId: Int64?
    private var currentOrder: [String: Any]?
    private var pastOrders: [[String: Any]] = []
    private var seenCardIds = Set<String>()
    private var latestLocationCardId: String?
    private var shownMenuCardIds = Set<String>()
    private var retiredSessionIds = Set<String>()
    private var activeSessionId: String?
    private var removalTokens: [String: UUID] = [:]
    private let publish: ([String: Any]) -> Void

    init(publish: @escaping ([String: Any]) -> Void = { patch in
        do {
            try Concierge.updateXDMContext(patch)
        } catch {
            Log.warning(label: "FnbCards", "Kings order context could not be updated: \(error)")
        }
    }) {
        self.publish = publish
    }

    private func prepareCard(cardId: String, sessionId: String, stale: Bool) -> Bool {
        guard let cardId = PayloadRead.id(cardId),
              prepareSession(cardId: cardId, sessionId: sessionId, stale: stale),
              seenCardIds.insert(cardId).inserted else { return false }
        return true
    }

    private func prepareSession(cardId: String, sessionId: String, stale: Bool) -> Bool {
        guard !stale, PayloadRead.id(cardId) != nil, let sessionId = PayloadRead.id(sessionId),
              !retiredSessionIds.contains(sessionId) else { return false }
        if activeSessionId != sessionId {
            let hadActiveSession = activeSessionId != nil
            if let activeSessionId { retiredSessionIds.insert(activeSessionId) }
            activeSessionId = sessionId
            seenCardIds.removeAll()
            latestLocationCardId = nil
            shownMenuCardIds.removeAll()
            closedMenuCardIds.removeAll()
            submittedMenuCardIds.removeAll()
            currentOrderId = nil
            currentOrder = nil
            pastOrders.removeAll()
            clearPendingActions()
            identityRevision += 1
            stateRevision += 1
            if hadActiveSession {
                publish(["_sacramentokings": ["conciergeContext": ["fnbOrders": NSNull()]]])
            }
        }
        return true
    }

    private func clearPendingActions() {
        claimedCartCardIds.removeAll()
        removals.removeAll()
        removalTokens.removeAll()
    }

    /// Publishes the game once, and only from the newest locations card, so an older card that
    /// displays later can't overwrite it. Re-run when `isLatest` changes (rollback promotion).
    func locationsShown(cardId: String, sessionId: String, eventId: Any?, stale: Bool, isLatest: Bool) {
        guard isLatest, let cardId = PayloadRead.id(cardId),
              prepareSession(cardId: cardId, sessionId: sessionId, stale: stale),
              latestLocationCardId != cardId else { return }
        latestLocationCardId = cardId
        if let event = PayloadRead.integerId(eventId), event >= 0 {
            publishOrders(["eventId": event])
        } else {
            publishOrders(["eventId": NSNull()])
        }
    }

    /// Records a displayed menu so checkout can close it; it doesn't decide which menu is newest.
    func menuShown(cardId: String, sessionId: String, stale: Bool) {
        guard prepareCard(cardId: cardId, sessionId: sessionId, stale: stale) else { return }
        shownMenuCardIds.insert(cardId)
    }

    func isMenuActionable(cardId: String, sessionId: String, stale: Bool, isLatest: Bool) -> Bool {
        guard isLatest, !stale, let cardId = PayloadRead.id(cardId), let sessionId = PayloadRead.id(sessionId),
              activeSessionId == sessionId, !retiredSessionIds.contains(sessionId),
              !submittedMenuCardIds.contains(cardId) else { return false }
        return !closedMenuCardIds.contains(cardId)
    }

    func isSessionActive(_ sessionId: String, stale: Bool) -> Bool {
        !stale && PayloadRead.id(sessionId) == activeSessionId
    }

    func markMenuSubmitted(cardId: String, sessionId: String) {
        guard activeSessionId == sessionId, shownMenuCardIds.contains(cardId) else { return }
        submittedMenuCardIds.insert(cardId)
        stateRevision += 1
    }

    /// Only the newest cart claims the current order, so an older cart that displays later can't.
    /// Re-run when `isLatest` changes (rollback promotion).
    func cartShown(cardId: String, sessionId: String, orderId: Any?, paid: Bool, stale: Bool, isLatest: Bool) {
        guard isLatest, prepareCard(cardId: cardId, sessionId: sessionId, stale: stale) else { return }
        // A fresh authoritative snapshot settles the preceding snapshot's removal reservations.
        removals.removeAll()
        removalTokens.removeAll()
        guard !paid, let id = PayloadRead.integerId(orderId), id >= 0,
              !pastOrders.contains(where: { PayloadRead.integerId($0["orderId"]) == id }),
              currentOrderId == nil || currentOrderId == id else { return }
        claimedCartCardIds.insert(cardId)
        guard currentOrderId == nil else { return }
        let order: [String: Any] = ["orderId": id]
        currentOrderId = id
        currentOrder = order
        stateRevision += 1
        publishOrders(["currentOrder": order])
    }

    func isOrderArchived(_ orderId: String?) -> Bool {
        guard let orderId, let id = PayloadRead.integerId(orderId) else { return false }
        return pastOrders.contains { PayloadRead.integerId($0["orderId"]) == id }
    }

    func isCartActionable(cardId: String, sessionId: String, orderId: String?, stale: Bool, isLatest: Bool) -> Bool {
        guard isLatest, isSessionActive(sessionId, stale: stale), claimedCartCardIds.contains(cardId),
              let orderId, let id = PayloadRead.integerId(orderId),
              currentOrderId == id, !isOrderArchived(orderId) else { return false }
        return true
    }

    static func removalKey(orderId: String, line: FnbOrderLine) -> String {
        // The wire cannot distinguish lines with the same product/location/modifier tuple.
        let parts = [orderId, line.locationId ?? "", line.productId ?? "", line.modifiers]
        return parts.map { "\($0.utf8.count):\($0)" }.joined()
    }

    func beginRemoval(key: String, cardId: String, sessionId: String, orderId: String?, stale: Bool,
                      isLatest: Bool) -> UUID? {
        guard isCartActionable(cardId: cardId, sessionId: sessionId, orderId: orderId, stale: stale,
                               isLatest: isLatest),
              removals.insert(key).inserted else { return nil }
        let token = UUID()
        removalTokens[key] = token
        return token
    }

    func finishRemoval(key: String, token: UUID, neverStarted: Bool) {
        guard removalTokens[key] == token else { return }
        if neverStarted {
            removalTokens.removeValue(forKey: key)
            removals.remove(key)
        }
    }

    func canOpenCheckout(cardId: String, sessionId: String, orderId: String?, stale: Bool, isLatest: Bool,
                         unresolved: Bool) -> Bool {
        isLatest && isSessionActive(sessionId, stale: stale) &&
            (isOrderArchived(orderId) || (!unresolved &&
                isCartActionable(cardId: cardId, sessionId: sessionId, orderId: orderId, stale: stale,
                                 isLatest: isLatest)))
    }

    func checkoutDidOpen(orderId: String?, sessionId: String, identityRevision: Int? = nil) {
        guard identityRevision == nil || identityRevision == self.identityRevision else { return }
        guard let orderId, let id = PayloadRead.integerId(orderId), id >= 0,
              activeSessionId == sessionId, id == currentOrderId, let currentOrder else { return }
        pastOrders.append(currentOrder)
        self.currentOrder = nil
        currentOrderId = nil
        // Closes every menu displayed so far; a menu that arrives later is a new card and stays open.
        closedMenuCardIds.formUnion(shownMenuCardIds)
        clearPendingActions()
        stateRevision += 1
        publishOrders(["currentOrder": NSNull(), "pastOrders": pastOrders])
    }

    func identityDidReset() {
        if let activeSessionId { retiredSessionIds.insert(activeSessionId) }
        activeSessionId = nil
        seenCardIds.removeAll()
        latestLocationCardId = nil
        shownMenuCardIds.removeAll()
        closedMenuCardIds.removeAll()
        submittedMenuCardIds.removeAll()
        currentOrderId = nil
        currentOrder = nil
        pastOrders.removeAll()
        clearPendingActions()
        identityRevision += 1
        stateRevision += 1
        publish(["_sacramentokings": ["conciergeContext": ["fnbOrders": NSNull()]]])
    }

    private func publishOrders(_ fields: [String: Any]) {
        publish(["_sacramentokings": ["conciergeContext": ["fnbOrders": fields]]])
    }
}
