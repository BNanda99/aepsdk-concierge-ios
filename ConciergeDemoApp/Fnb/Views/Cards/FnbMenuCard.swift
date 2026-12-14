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

struct FnbMenuCard: View {
    @Environment(\.conciergeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var orders = FnbCardRegistration.orders
    let element: [String: Any]
    let context: [String: Any]
    let options: FnbMenuOptions
    @StateObject private var runtime: FnbMenuRuntime
    @State private var customization: FnbItem?
    @State private var selectedCategory: String?
    @State private var scrollTargets = FnbScrollTargets()

    init(element: [String: Any], context: [String: Any], saveState: @escaping ([String: Any]) -> Void,
         options: FnbMenuOptions) {
        self.element = element
        self.context = context
        self.options = options
        let state = context["state"] as? [String: Any] ?? [:]
        _runtime = StateObject(wrappedValue: FnbMenuRuntime(state: state, save: saveState, quantityRule: options.quantity))
    }

    private var currencyCode: String { options.currencyCode }
    private var payload: [String: Any] {
        PayloadRead.object(element["entity_info"]) ?? [:]
    }
    private var firstEntry: [String: Any] {
        PayloadRead.rows(element["entity_info"], limit: 2_000).first ?? [:]
    }
    private var menuInfo: [String: Any] {
        PayloadRead.object(firstEntry["location"]) ?? payload
    }
    private var items: [FnbItem] { FnbItem.map(element["entity_info"]) }
    private var itemsById: [String: FnbItem] {
        Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }
    private var categories: [String] {
        items.reduce(into: [String]()) { values, item in
            if !values.contains(item.categoryId) { values.append(item.categoryId) }
        }
    }
    private var locationId: String? {
        return PayloadRead.id(menuInfo["id"] ?? menuInfo["locationId"] ?? firstEntry["locationId"])
    }
    private var state: [String: Any] { context["state"] as? [String: Any] ?? [:] }
    private var status: String { runtime.status }
    private var cardId: String { context["cardId"] as? String ?? "" }
    private var sessionId: String { context["sessionId"] as? String ?? "" }
    private var stale: Bool { context["isStale"] as? Bool == true }
    private var busy: Bool { context["isBusy"] as? Bool == true }
    private var orderingAvailable: Bool {
        PayloadRead.bool(menuInfo["orderingEnabled"]) != false &&
            PayloadRead.bool(menuInfo["isPaused"]) != true &&
            PayloadRead.bool(menuInfo["isActive"]) != false
    }
    private var isLatest: Bool { context["isLatest"] as? Bool == true }
    private var actionable: Bool {
        orders.isMenuActionable(cardId: cardId, sessionId: sessionId, stale: stale, isLatest: isLatest)
    }
    private var editable: Bool {
        actionable && status == "draft"
    }

    private var categoryList: [FnbCategory] {
        categories.map { categoryId in
            FnbCategory(id: categoryId,
                        title: items.first(where: { $0.categoryId == categoryId })?.category ?? "Menu")
        }
    }
    private var activeCategory: FnbCategory? {
        categoryList.first { $0.id == selectedCategory } ?? categoryList.first
    }
    private var draftCount: Int { runtime.draft.reduce(0) { $0 + $1.quantity } }

    var body: some View {
        let padding = FnbStyle.contentPadding(theme)
        let spacing = FnbStyle.dimension("--fnb-grid-spacing", theme: theme, fallback: 12)
        let shape = RoundedRectangle(cornerRadius: FnbStyle.cardRadius(theme), style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            header.padding(padding)
            if items.isEmpty {
                Text("This content isn't available right now.")
                    .font(.subheadline)
                    .foregroundColor(FnbStyle.secondaryText(theme))
                    .padding(.horizontal, padding)
            }
            if categoryList.count > 1 {
                FnbCategoryChips(categories: categoryList, selection: activeCategory?.id,
                                 contentInset: padding) { categoryId in
                    selectedCategory = categoryId
                    scrollTargets.scroll(to: categoryId)
                }
                .padding(.bottom, 8)
            }
            ForEach(categoryList) { category in
                categoryRow(category, padding: padding, spacing: spacing)
                    .padding(.vertical, spacing / 2)
                    .background(FnbScrollAnchor(id: category.id, targets: scrollTargets))
            }
            cartFooter.padding(padding)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundColor(FnbStyle.primaryText(theme))
        .background(FnbStyle.cardBackground(theme), in: shape)
        .clipShape(shape)
        .overlay(shape.stroke(FnbStyle.border(theme), lineWidth: 1))
        .sheet(item: $customization) { item in
            sheet(for: item)
        }
        .onAppear {
            FnbCardRegistration.receive(rendererId: "kings.menu", element: element, context: context)
            runtime.adopt(state)
            if runtime.status == "added" || runtime.status == "unconfirmed" {
                orders.markMenuSubmitted(cardId: cardId, sessionId: sessionId)
            }
        }
        .onChange(of: contextRevision) { _ in runtime.adopt(state) }
        .onChange(of: status) { newStatus in
            if newStatus == "added" || newStatus == "unconfirmed" {
                orders.markMenuSubmitted(cardId: cardId, sessionId: sessionId)
            }
        }
    }

    private func categoryRow(_ category: FnbCategory, padding: CGFloat, spacing: CGFloat) -> some View {
        let categoryItems = items.filter { $0.categoryId == category.id }
        let reservesDetailLine = categoryItems.contains { !$0.detail.isEmpty }
        return VStack(alignment: .leading, spacing: 8) {
            Text(category.title)
                .font(.callout.weight(.bold))
                .padding(.horizontal, padding)
                .accessibilityAddTraits(.isHeader)
            FnbCarousel(items: categoryItems, tileWidth: FnbStyle.tileWidth(theme), spacing: spacing,
                        contentInset: padding) { item in
                FnbMenuItemCard(item: item, currencyCode: currencyCode,
                                quantity: runtime.quantity(for: item.id),
                                maximumQuantity: options.quantity.maximum,
                                isEditable: editable && orderingAvailable,
                                reservesDetailLine: reservesDetailLine,
                                open: { customization = item }) {
                    if item.modifierGroups.isEmpty { add(item, modifiers: []) } else { customization = item }
                } decrement: {
                    runtime.decrement(productId: item.id)
                }
            }
        }
    }

    private var header: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    headerTitle
                    headerStatus
                }
            } else {
                HStack(spacing: 8) {
                    headerTitle
                    headerStatus
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var headerTitle: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(FnbStyle.statusColor(online: orderingAvailable, theme: theme))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(PayloadRead.text(menuInfo["title"] ?? menuInfo["name"] ?? menuInfo["locationLabel"],
                              fallback: "Menu"))
                .font(.headline.weight(.semibold))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }

    @ViewBuilder
    private var headerStatus: some View {
        if !orderingAvailable {
            Text("Ordering unavailable").font(.caption).foregroundColor(FnbStyle.secondaryText(theme))
        } else if let waitTime = PayloadRead.string(menuInfo["waitTime"]) {
            Text(String(PayloadRead.text(waitTime).prefix(40)))
                .font(.caption)
                .foregroundColor(FnbStyle.secondaryText(theme))
        }
    }

    @ViewBuilder
    private var statusMessage: some View {
        let message: String? = {
            switch status {
            case "added": return "Your order request was sent. Check the cart to confirm."
            case "unconfirmed": return "We couldn't confirm the last add. Ask Concierge before retrying those items."
            case "submitting": return "Adding your items…"
            default: return actionable ? runtime.errorMessage : "This menu is no longer active."
            }
        }()
        if let message {
            Text(message)
                .font(.caption)
                .foregroundColor(status == "draft" ? FnbStyle.errorColor(theme) : FnbStyle.primaryText(theme))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var cartFooter: some View {
        let cartBar = options.cartBar
        VStack(alignment: .leading, spacing: 8) {
            statusMessage
            if !(cartBar.hideWhenEmpty && runtime.draft.isEmpty && status != "submitting") {
                Button {
                    guard let locationId else { return }
                    runtime.submit(locationId: locationId,
                                   venueId: PayloadRead.id(firstEntry["venueId"] ?? menuInfo["venueId"]),
                                   eventId: PayloadRead.id(firstEntry["eventId"] ?? menuInfo["eventId"]),
                                   locationName: PayloadRead.text(menuInfo["title"] ?? menuInfo["name"]),
                                   menuItems: itemsById,
                                   orderNote: options.orderNote(),
                                   canSend: !busy && actionable && orderingAvailable)
                } label: {
                    HStack(spacing: 8) {
                        if status == "submitting" { ProgressView().tint(FnbStyle.onAccent(theme)) }
                        Text(status == "submitting" ? "SENDING…" :
                            (cartBar.showCount ? "\(cartBar.label.uppercased()) (\(draftCount))"
                                : cartBar.label.uppercased()))
                    }
                }
                .buttonStyle(FnbPrimaryButtonStyle())
                .disabled(!editable || !orderingAvailable || busy || locationId == nil ||
                          runtime.draft.isEmpty || !cartBar.enabled)
            }
        }
    }

    private func sheet(for item: FnbItem) -> some View {
        FnbCustomizeSheet(item: item, quantityRule: options.quantity,
                          instructions: options.instructions, currencyCode: currencyCode,
                          addToCartLabel: options.addToCartLabel) { modifiers, quantity, note in
            add(item, modifiers: modifiers, quantity: quantity, note: note)
            customization = nil
        }
        .conciergeTheme(theme)
    }

    private var contextRevision: Int { state["rev"] as? Int ?? 0 }

    private func add(_ item: FnbItem, modifiers: [FnbModifierSelection],
                     quantity: Int = 1, note: String? = nil) {
        guard editable, orderingAvailable, item.isAvailable, let locationId else { return }
        var modifierCents = 0
        for group in modifiers {
            let matching = item.modifierGroups.first { PayloadRead.id($0["id"]) == group.groupId }
            let options = PayloadRead.rows(matching?["modifiers"], limit: 50)
            for option in options where group.modifiers.contains(PayloadRead.id(option["id"]) ?? "") {
                let cents = PayloadRead.cents(option["price"]) ?? 0
                guard cents <= 1_000_000_000 - modifierCents else { return }
                modifierCents += cents
            }
        }
        let unit = item.cents <= 1_000_000_000 - modifierCents ? item.cents + modifierCents : nil
        let next = FnbLine(id: item.id, name: item.name, quantity: quantity, locationId: locationId,
                           note: note, selectedModifiers: modifiers, unitCents: unit)
        runtime.add(next)
    }
}
