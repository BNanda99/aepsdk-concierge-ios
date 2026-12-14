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

struct ParkingEventsCard: View {
    @Environment(\.conciergeTheme) private var theme
    let element: [String: Any]
    let context: [String: Any]
    let options: ParkingEventOptions
    @StateObject private var runtime: FnbActionRuntime

    init(element: [String: Any], context: [String: Any], saveState: @escaping ([String: Any]) -> Void,
         options: ParkingEventOptions) {
        self.element = element
        self.context = context
        self.options = options
        let state = context["state"] as? [String: Any] ?? [:]
        _runtime = StateObject(wrappedValue: FnbActionRuntime(state: state, save: saveState))
    }

    private var events: [ParkingEvent] { ParkingEventsMapper.map(element["entity_info"]) }
    private var gated: Bool {
        runtime.activeAction != nil ||
        context["isBusy"] as? Bool == true || context["isStale"] as? Bool == true
    }
    private var contextRevision: Int { (context["state"] as? [String: Any])?["rev"] as? Int ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let error = runtime.errorMessage {
                Text(error).font(.caption).foregroundColor(FnbStyle.errorColor(theme))
            }
            if events.isEmpty {
                Text("This content isn't available right now.")
                    .font(.subheadline)
                    .foregroundColor(FnbStyle.secondaryText(theme))
            } else {
                FnbCarousel(items: events, tileWidth: FnbStyle.locationTileWidth(theme),
                            spacing: theme.layout.productCardCarouselSpacing) { event in
                    let key = actionKey(event)
                    let isUnconfirmed = runtime.unconfirmed.contains(key)
                    FnbLocationTile(stand: event.tile, showsImage: false, closedLabel: "",
                                    actionLabel: runtime.activeActionKey == key
                                        ? options.pendingCtaLabel : options.ctaLabel,
                                    isUnconfirmed: isUnconfirmed,
                                    isActionDisabled: gated || isUnconfirmed ||
                                        ParkingEventsMapper.searchParking(eventId: event.id) == nil) {
                        select(event)
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { runtime.adopt(context["state"] as? [String: Any] ?? [:]) }
        .onChange(of: contextRevision) { _ in
            runtime.adopt(context["state"] as? [String: Any] ?? [:])
        }
    }

    private func actionKey(_ event: ParkingEvent) -> String { "parking:\(event.id)" }

    private func select(_ event: ParkingEvent) {
        guard !gated, let fields = ParkingEventsMapper.searchParking(eventId: event.id) else { return }
        runtime.perform(key: actionKey(event), hint: ParkingEventsMapper.searchParkingHint,
                        fields: { _ in fields }, copy: ParkingEventsMapper.selectEventMessage(event.title),
                        selected: event.id, canSend: !gated)
    }
}
