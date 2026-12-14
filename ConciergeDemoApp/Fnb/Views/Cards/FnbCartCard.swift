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

struct FnbCartCard: View {
    @Environment(\.conciergeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var orders = FnbCardRegistration.orders
    let element: [String: Any]
    let context: [String: Any]
    let checkoutBase: String
    let checkoutVenueId: String?
    let allowedCheckoutHosts: Set<String>
    let openCheckout: ((URL) -> Bool)?
    let currencyCode: String
    let checkoutLabel: String
    private let summary: FnbOrderSummary?
    @Environment(\.openURL) private var openURL
    @State private var checkoutFailed = false
    @State private var checkoutOpening = false
    @StateObject private var runtime: FnbActionRuntime

    init(element: [String: Any], context: [String: Any], saveState: @escaping ([String: Any]) -> Void,
         options: FnbCartOptions, openCheckout: ((URL) -> Bool)?) {
        self.element = element
        self.context = context
        self.checkoutBase = options.checkoutBase
        self.checkoutVenueId = options.checkoutVenueId
        self.allowedCheckoutHosts = options.allowedCheckoutHosts
        self.openCheckout = openCheckout
        self.currencyCode = options.currencyCode
        self.checkoutLabel = options.checkoutLabel
        self.summary = FnbOrderSummary.map(element["entity_info"], fallbackId: element["entityId"])
        let state = context["state"] as? [String: Any] ?? [:]
        _runtime = StateObject(wrappedValue: FnbActionRuntime(state: state, save: saveState))
    }

    private var order: [String: Any] { PayloadRead.object(element["entity_info"]) ?? [:] }
    private var lines: [FnbOrderLine] { summary?.lines ?? [] }
    private var linesComplete: Bool { summary?.linesComplete == true }
    private var orderId: String? { summary?.id }
    private var paid: Bool { summary?.paid == true }
    var showsPaidBanner: Bool { paid && !isEmptyCart }
    private var isEmptyCart: Bool { linesComplete && lines.isEmpty }
    private var cardId: String { context["cardId"] as? String ?? "" }
    private var sessionId: String { context["sessionId"] as? String ?? "" }
    private var stale: Bool { context["isStale"] as? Bool == true }
    private var isLatest: Bool { context["isLatest"] as? Bool == true }
    private var archived: Bool { orders.isSessionActive(sessionId, stale: stale) && orders.isOrderArchived(orderId) }
    private var actionable: Bool {
        orders.isCartActionable(cardId: cardId, sessionId: sessionId, orderId: orderId, stale: stale,
                                isLatest: isLatest)
    }
    private var blocked: Bool {
        (actionable && runtime.activeAction != nil) ||
        context["isBusy"] as? Bool == true || !orders.isSessionActive(sessionId, stale: stale)
    }
    private var unresolvedOrder: Bool {
        actionable && (!runtime.unconfirmed.isEmpty || !runtime.pendingRemovals.isEmpty)
    }
    private var checkoutAllowed: Bool {
        orders.canOpenCheckout(cardId: cardId, sessionId: sessionId, orderId: orderId,
                               stale: stale, isLatest: isLatest, unresolved: unresolvedOrder)
    }
    private var checkout: URL? {
        guard let venue = checkoutVenueId ?? PayloadRead.id(order["venueId"]), let event = PayloadRead.id(order["eventId"]),
              let guid = summary?.guid else { return nil }
        return FnbHandoff.checkoutURL(base: checkoutBase, venueId: venue, eventId: event,
                                      guid: guid, allowedHosts: allowedCheckoutHosts)
    }

    var emptyStateMessage: String? {
        if orderId == nil { return "This content isn't available right now." }
        return isEmptyCart ? "Your cart is empty." : nil
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: FnbStyle.cardRadius(theme), style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            header
            if let emptyStateMessage {
                Text(emptyStateMessage)
                    .font(.subheadline)
                    .foregroundColor(FnbStyle.secondaryText(theme))
            } else if !lines.isEmpty {
                ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                    if index > 0 { divider }
                    lineRow(line)
                }
                if linesComplete {
                    divider
                    totals
                }
            }
            notices
            if showsPaidBanner {
                Text("Paid. Your order is being prepared.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(FnbStyle.secondaryText(theme))
            } else if let checkout, !lines.isEmpty || !linesComplete || archived {
                Button(checkoutLabel) { open(checkout) }
                    .buttonStyle(FnbPrimaryButtonStyle())
                    .disabled(blocked || !checkoutAllowed || checkoutOpening)
            }
        }
        .padding(FnbStyle.contentPadding(theme))
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundColor(FnbStyle.primaryText(theme))
        .background(FnbStyle.cardBackground(theme), in: shape)
        .clipShape(shape)
        .overlay(shape.stroke(FnbStyle.border(theme), lineWidth: 1))
        .onAppear {
            FnbCardRegistration.receive(rendererId: "kings.fnbcart", element: element, context: context)
            runtime.adopt(context["state"] as? [String: Any] ?? [:])
        }
        .onChange(of: contextRevision) { _ in
            runtime.adopt(context["state"] as? [String: Any] ?? [:])
        }
        // A rolled-back newer card promotes this one; let it claim what only the newest may.
        .onChange(of: context["isLatest"] as? Bool == true) { isLatest in
            if isLatest { FnbCardRegistration.receive(rendererId: "kings.fnbcart", element: element, context: context) }
        }
    }

    private var contextRevision: Int { (context["state"] as? [String: Any])?["rev"] as? Int ?? 0 }

    private var divider: some View {
        Rectangle().fill(FnbStyle.border(theme)).frame(height: 1).accessibilityHidden(true)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(FnbStyle.statusColor(online: true, theme: theme))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(summary?.venueName ?? "Your order")
                .font(.headline.weight(.bold))
                .foregroundColor(FnbStyle.primaryText(theme))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
        }
    }

    private func lineRow(_ line: FnbOrderLine) -> some View {
        let removing = actionable && linesComplete && runtime.pendingRemovals.contains("remove:\(line.id)")
        let textColor = removing ? FnbStyle.secondaryText(theme) : FnbStyle.primaryText(theme)
        let detail = [line.modifiers, line.note.map { "note: \($0)" }, line.standName]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(line.title) × \(line.quantity)")
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let amount = line.subtotal {
                    Text(FnbStyle.price(cents: amount, currencyCode: currencyCode))
                }
            }
            .font(.subheadline.weight(.bold))
            .foregroundColor(textColor)
            HStack(spacing: 8) {
                Text(detail)
                    .font(.caption)
                    .foregroundColor(FnbStyle.secondaryText(theme))
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if removing {
                    Text("Removing…")
                        .font(.caption)
                        .foregroundColor(FnbStyle.secondaryText(theme))
                } else if !paid {
                    let enabled = !blocked && actionable && linesComplete && orderId != nil &&
                        !runtime.unconfirmed.contains("remove:\(line.id)") &&
                        !orders.removals.contains(FnbOrderStore.removalKey(orderId: orderId ?? "", line: line))
                    Button("Remove") { remove(line) }
                        .font(.caption.weight(.bold))
                        .foregroundColor(enabled ? FnbStyle.primaryText(theme) : FnbStyle.secondaryText(theme))
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                        .disabled(!enabled)
                        .accessibilityLabel("Remove \(line.title)")
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var totals: some View {
        VStack(spacing: 4) {
            totalRow("Subtotal", cents: summary?.subtotal)
            if let discount = summary?.discount, discount > 0 { totalRow("Discount", cents: -discount) }
            if let fees = summary?.fees, fees > 0 { totalRow("Fees", cents: fees) }
            if let tip = summary?.tip, tip > 0 { totalRow("Tip", cents: tip) }
            totalRow("Tax", cents: summary?.tax)
            HStack(alignment: .firstTextBaseline) {
                Text("Total")
                Spacer(minLength: 8)
                if let total = summary?.total {
                    Text(FnbStyle.price(cents: total, currencyCode: currencyCode))
                } else {
                    Text("Unavailable").foregroundColor(FnbStyle.secondaryText(theme))
                }
            }
            .font(.subheadline.weight(.bold))
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private func totalRow(_ title: String, cents: Int?) -> some View {
        if let cents {
            let amount = FnbStyle.price(cents: abs(cents), currencyCode: currencyCode)
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                Spacer(minLength: 8)
                Text(cents < 0 ? "−\(amount)" : amount)
            }
            .font(.footnote)
            .foregroundColor(FnbStyle.secondaryText(theme))
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var notices: some View {
        if summary != nil, !linesComplete {
            noticeText("Some cart items couldn't be displayed. Review the full order in checkout.")
        }
        if archived {
            noticeText("Checkout opened. New items will start a new order.")
        }
        if checkoutFailed, isLatest, actionable || archived {
            errorText("Checkout could not be opened. Please try again.")
        }
        if actionable {
            if let error = runtime.errorMessage { errorText(error) }
            if !runtime.unconfirmed.isEmpty {
                noticeText("We couldn't confirm the last action. Ask Concierge for the latest cart.")
            }
            if linesComplete, !runtime.pendingRemovals.isEmpty {
                noticeText("Waiting for an updated order from the restaurant.")
            }
        }
    }

    private func errorText(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundColor(FnbStyle.errorColor(theme))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func noticeText(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundColor(FnbStyle.secondaryText(theme))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func open(_ checkout: URL) {
        guard !blocked, checkoutAllowed, !checkoutOpening else { return }
        let identityRevision = orders.identityRevision
        checkoutOpening = true
        if let openCheckout {
            checkoutFailed = !openCheckout(checkout)
            if !checkoutFailed, orders.identityRevision == identityRevision {
                orders.checkoutDidOpen(orderId: orderId, sessionId: sessionId, identityRevision: identityRevision)
            }
            checkoutOpening = false
        } else {
            openURL(checkout) { accepted in
                guard orders.identityRevision == identityRevision,
                      orders.isSessionActive(sessionId, stale: stale) else { return }
                checkoutFailed = !accepted
                if accepted {
                    orders.checkoutDidOpen(orderId: orderId, sessionId: sessionId, identityRevision: identityRevision)
                }
                checkoutOpening = false
            }
        }
    }

    private func remove(_ line: FnbOrderLine) {
        guard !blocked, !paid, actionable, linesComplete, let orderId,
              !runtime.unconfirmed.contains("remove:\(line.id)"),
              !runtime.pendingRemovals.contains("remove:\(line.id)") else { return }
        guard let fields = FnbHandoff.removeFromCart(locationId: line.locationId,
                                                     productId: line.productId,
                                                     modifiers: line.modifiers) else { return }
        let key = FnbOrderStore.removalKey(orderId: orderId, line: line)
        guard let token = orders.beginRemoval(key: key, cardId: cardId, sessionId: sessionId,
                                              orderId: orderId, stale: stale, isLatest: isLatest) else { return }
        runtime.perform(key: "remove:\(line.id)", hint: "remove-from-cart",
                        fields: { _ in fields }, copy: "Removing \(PayloadRead.text(line.title)) from your order.",
                        canSend: !blocked) { result in
            let neverStarted: Bool
            if case .failure(let error) = result {
                neverStarted = FnbHandoff.neverStarted(error)
            } else {
                neverStarted = false
            }
            orders.finishRemoval(key: key, token: token, neverStarted: neverStarted)
        }
    }
}
