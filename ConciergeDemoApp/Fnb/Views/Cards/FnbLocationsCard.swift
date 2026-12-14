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

struct FnbLocationsCard: View {
    @Environment(\.conciergeTheme) private var theme
    @ObservedObject private var orders = FnbCardRegistration.orders
    let element: [String: Any]
    let context: [String: Any]
    let options: FnbLocationOptions
    @StateObject private var runtime: FnbActionRuntime

    init(element: [String: Any], context: [String: Any], saveState: @escaping ([String: Any]) -> Void,
         options: FnbLocationOptions) {
        self.element = element
        self.context = context
        self.options = options
        let state = context["state"] as? [String: Any] ?? [:]
        _runtime = StateObject(wrappedValue: FnbActionRuntime(state: state, save: saveState))
    }

    private var stands: [FnbStand] { FnbStand.map(element["entity_info"], options: options) }
    private var cardId: String { context["cardId"] as? String ?? "" }
    private var sessionId: String { context["sessionId"] as? String ?? "" }
    private var stale: Bool { context["isStale"] as? Bool == true }
    private var gated: Bool {
        runtime.activeAction != nil ||
        context["isBusy"] as? Bool == true || !orders.isSessionActive(sessionId, stale: stale)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let error = runtime.errorMessage {
                Text(error).font(.caption).foregroundColor(FnbStyle.errorColor(theme))
            }
            if stands.isEmpty {
                Text("This content isn't available right now.")
                    .font(.subheadline)
                    .foregroundColor(FnbStyle.secondaryText(theme))
            } else {
                let showsImages = stands.contains { $0.image != nil }
                FnbCarousel(items: stands, tileWidth: FnbStyle.locationTileWidth(theme),
                            spacing: theme.layout.productCardCarouselSpacing) { stand in
                    let actionKey = "location:\(stand.id)"
                    let isUnconfirmed = runtime.unconfirmed.contains(actionKey)
                    FnbLocationTile(stand: stand, showsImage: showsImages, closedLabel: options.closedLabel,
                                    actionLabel: runtime.activeActionKey == actionKey
                                        ? options.pendingCtaLabel : options.ctaLabel,
                                    isUnconfirmed: isUnconfirmed,
                                    isActionDisabled: gated || !stand.isOpen || isUnconfirmed) {
                        select(stand)
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            FnbCardRegistration.receive(rendererId: "kings.fnblocation", element: element, context: context)
            runtime.adopt(context["state"] as? [String: Any] ?? [:])
        }
        .onChange(of: contextRevision) { _ in
            runtime.adopt(context["state"] as? [String: Any] ?? [:])
        }
        // A rolled-back newer card promotes this one; let it claim what only the newest may.
        .onChange(of: context["isLatest"] as? Bool == true) { isLatest in
            if isLatest { FnbCardRegistration.receive(rendererId: "kings.fnblocation", element: element, context: context) }
        }
    }

    private var contextRevision: Int { (context["state"] as? [String: Any])?["rev"] as? Int ?? 0 }

    private func select(_ stand: FnbStand) {
        guard !gated, stand.isOpen else { return }
        runtime.perform(key: "location:\(stand.id)", hint: FnbHandoff.viewMenuHint,
                        fields: { _ in FnbHandoff.viewMenu(locationId: stand.id) },
                        copy: FnbHandoff.viewMenuCopy(stand.title), selected: stand.id,
                        canSend: !gated)
    }
}
