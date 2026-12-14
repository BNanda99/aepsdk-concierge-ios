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
import SwiftUI

struct FnbLocationOptions {
    let ctaLabel: String
    let pendingCtaLabel: String
    let closedLabel: String
    let sectionLabelPrefix: String

    init(ctaLabel: String = "View menu", pendingCtaLabel: String = "Opening menu…",
         closedLabel: String = "Closed", sectionLabelPrefix: String = "Section ") {
        self.ctaLabel = PayloadRead.label(ctaLabel, fallback: "View menu")
        self.pendingCtaLabel = PayloadRead.label(pendingCtaLabel, fallback: "Opening menu…")
        self.closedLabel = PayloadRead.label(closedLabel, fallback: "Closed")
        self.sectionLabelPrefix = PayloadRead.text(sectionLabelPrefix)
    }
}

struct FnbQuantityRule {
    let minimum: Int
    let maximum: Int
    let defaultValue: Int
    let step: Int

    init(minimum: Int = 1, maximum: Int = 20, defaultValue: Int = 1, step: Int = 1) {
        let minimum = Swift.min(Swift.max(minimum, 1), 99)
        let maximum = Swift.min(Swift.max(maximum, minimum), 99)
        self.minimum = minimum
        self.maximum = maximum
        self.defaultValue = Swift.min(Swift.max(defaultValue, minimum), maximum)
        self.step = Swift.min(Swift.max(step, 1), maximum)
    }
}

/// Item-note ("special instructions") field in the Customize sheet. Sent as `products[].note`.
struct FnbInstructionsConfig {
    let label: String
    let placeholder: String
    let maxLength: Int

    init(label: String = "Optional instructions",
         placeholder: String = "e.g. no ice, light ice…", maxLength: Int = FnbNote.maxLength) {
        self.label = PayloadRead.label(label, fallback: "Optional instructions")
        self.placeholder = PayloadRead.label(placeholder, fallback: "Special instructions")
        self.maxLength = Swift.min(Swift.max(maxLength, 1), FnbNote.maxLength)
    }

    static let notesEnabled = FnbInstructionsConfig()
}

struct FnbCartBarConfig {
    let label: String
    let showCount: Bool
    let hideWhenEmpty: Bool
    let enabled: Bool

    init(label: String = "Add to cart", showCount: Bool = true,
         hideWhenEmpty: Bool = false, enabled: Bool = true) {
        self.label = PayloadRead.label(label, fallback: "Add to cart")
        self.showCount = showCount
        self.hideWhenEmpty = hideWhenEmpty
        self.enabled = enabled
    }
}

struct FnbMenuOptions {
    let currencyCode: String
    let quantity: FnbQuantityRule
    let instructions: FnbInstructionsConfig?
    let addToCartLabel: String
    let cartBar: FnbCartBarConfig
    let orderNote: @MainActor @Sendable () -> String?

    /// - Parameters:
    ///   - instructions: Item-note field in the Customize sheet; off by default, pass `.notesEnabled` to show it.
    ///   - orderNote: Programmatic order-level note sent as `addToCart.note`; there is no UI for it.
    ///     Read at submit time; blank results are omitted.
    init(currencyCode: String = "USD", quantity: FnbQuantityRule = FnbQuantityRule(),
         instructions: FnbInstructionsConfig? = nil, addToCartLabel: String = "Add to order",
         cartBar: FnbCartBarConfig = FnbCartBarConfig(),
         orderNote: @escaping @MainActor @Sendable () -> String? = { nil }) {
        self.currencyCode = FnbCurrency.validated(currencyCode)
        self.quantity = quantity
        self.instructions = instructions
        self.addToCartLabel = PayloadRead.label(addToCartLabel, fallback: "Add to order")
        self.cartBar = cartBar
        self.orderNote = orderNote
    }
}

struct FnbCartOptions {
    let checkoutBase: String
    let checkoutVenueId: String?
    let allowedCheckoutHosts: Set<String>
    let currencyCode: String
    let checkoutLabel: String

    init(checkoutBase: String = "https://mobile.tapin2.co", checkoutVenueId: String? = nil,
         allowedCheckoutHosts: Set<String> = ["tapin2.co"],
         currencyCode: String = "USD",
         checkoutLabel: String = "Proceed to checkout") {
        self.checkoutBase = checkoutBase
        self.checkoutVenueId = checkoutVenueId
        self.allowedCheckoutHosts = allowedCheckoutHosts
        self.currencyCode = FnbCurrency.validated(currencyCode)
        self.checkoutLabel = PayloadRead.label(checkoutLabel, fallback: "Proceed to checkout")
    }

    static let stage = FnbCartOptions(checkoutBase: "https://mobile-stg.tapin2.co", checkoutVenueId: "1000010528")
}
