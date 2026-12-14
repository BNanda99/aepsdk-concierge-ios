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
import AEPCore

/// Registers the Kings F&B and parking renderers (`kings.fnblocation`, `kings.menu`,
/// `kings.fnbcart`, `kings.parkingevents`) and the identity-reset cleanup. Call once on the
/// main actor after MobileCore initialization and before opening chat.
@MainActor
func registerKingsCardRenderers(cartOptions: FnbCartOptions = .stage,
                                locationOptions: FnbLocationOptions = FnbLocationOptions(),
                                menuOptions: FnbMenuOptions = FnbMenuOptions(),
                                parkingOptions: ParkingEventOptions = ParkingEventOptions(),
                                openCheckout: ((URL) -> Bool)? = nil) {
    if !FnbCardRegistration.observingIdentity {
        FnbCardRegistration.observingIdentity = true
        MobileCore.registerEventListener(type: EventType.genericIdentity, source: EventSource.requestReset) { _ in
            Task { @MainActor in
                FnbCardRegistration.orders.identityDidReset()
                ParkWhizBookingStore.shared.identityDidReset()
            }
        }
    }
    Concierge.registerCardRenderer(rendererId: "kings.fnblocation") { element, context, saveState in
        AnyView(FnbLocationsCard(element: element, context: context, saveState: saveState,
                                 options: locationOptions))
    }
    Concierge.registerCardRenderer(rendererId: "kings.menu") { element, context, saveState in
        AnyView(FnbMenuCard(element: element, context: context, saveState: saveState, options: menuOptions))
    }
    Concierge.registerCardRenderer(rendererId: "kings.fnbcart") { element, context, saveState in
        AnyView(FnbCartCard(element: element, context: context, saveState: saveState,
                            options: cartOptions, openCheckout: openCheckout))
    }
    Concierge.registerCardRenderer(rendererId: ParkingCardTypes.events) { element, context, saveState in
        AnyView(ParkingEventsCard(element: element, context: context, saveState: saveState,
                                  options: parkingOptions))
    }
}

@MainActor
enum FnbCardRegistration {
    static let orders = FnbOrderStore.shared
    fileprivate static var observingIdentity = false

    static func receive(rendererId: String, element: [String: Any], context: [String: Any],
                        orderStore: FnbOrderStore = FnbCardRegistration.orders) {
        guard let cardId = context["cardId"] as? String,
              let sessionId = context["sessionId"] as? String else { return }
        let stale = context["isStale"] as? Bool == true
        let isLatest = context["isLatest"] as? Bool == true
        switch rendererId {
        case "kings.fnblocation":
            guard !FnbStand.map(element["entity_info"]).isEmpty else { return }
            let eventId = (element["rendererContext"] as? [String: Any])?["eventId"]
            orderStore.locationsShown(cardId: cardId, sessionId: sessionId, eventId: eventId,
                                      stale: stale, isLatest: isLatest)
        case "kings.menu":
            orderStore.menuShown(cardId: cardId, sessionId: sessionId, stale: stale)
        case "kings.fnbcart":
            let summary = FnbOrderSummary.map(element["entity_info"], fallbackId: element["entityId"])
            orderStore.cartShown(cardId: cardId, sessionId: sessionId, orderId: summary?.id ?? element["entityId"],
                                 paid: summary?.paid == true, stale: stale, isLatest: isLatest)
        default: break
        }
    }
}
