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

@MainActor
final class FnbMenuRuntime: ObservableObject {
    @Published private(set) var draft: [FnbLine] = []
    @Published private(set) var status = "draft"
    @Published private(set) var errorMessage: String?
    @Published private(set) var submitId: String?
    private(set) var revision = 0
    private let save: ([String: Any]) -> Void
    private let send: FnbSend
    private let makeId: () -> String
    private let quantityRule: FnbQuantityRule
    private var submissionAttempt: UUID?
    private(set) var disposed = false

    var estimatedTotal: Int? {
        var total = 0
        for line in draft {
            guard let unit = line.unitCents, (0...1_000_000_000).contains(unit) else { return nil }
            let (amount, multiplicationOverflow) = unit.multipliedReportingOverflow(by: line.quantity)
            let (sum, additionOverflow) = total.addingReportingOverflow(amount)
            guard !multiplicationOverflow, !additionOverflow, sum <= 1_000_000_000 else { return nil }
            total = sum
        }
        return total
    }

    func nativeCardDidDispose() { disposed = true }

    init(state: [String: Any], save: @escaping ([String: Any]) -> Void,
         quantityRule: FnbQuantityRule = FnbQuantityRule(),
         send: @escaping FnbSend = { hint, fields, copy, completion in
             Concierge.sendDataHandoff(routingHint: hint, xdmFields: fields,
                                       localMessage: copy, completion: completion)
         },
         makeId: @escaping () -> String = { UUID().uuidString }) {
        self.save = save
        self.send = send
        self.makeId = makeId
        self.quantityRule = quantityRule
        adopt(state)
    }

    func adopt(_ state: [String: Any]) {
        guard let incoming = PayloadRead.int(state["rev"], maximum: Int.max),
              incoming > revision || revision == 0 && incoming == 0 else { return }
        guard let status = state["status"] as? String,
              ["draft", "submitting", "added", "unconfirmed"].contains(status),
              let encoded = state["cart"] as? String, encoded.count <= 100_000,
              let data = encoded.data(using: .utf8),
              let lines = try? JSONDecoder().decode([FnbLine].self, from: data),
              lines.count <= 20,
              lines.allSatisfy({ (1...99).contains($0.quantity) &&
                  PayloadRead.id($0.id) != nil && PayloadRead.id($0.locationId) != nil }) else { return }
        revision = incoming
        draft = lines.map(\.sanitized)
        self.status = status
        submitId = state["submitId"] as? String
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(draft),
              let encoded = String(data: data, encoding: .utf8) else { return }
        revision += 1
        var snapshot: [String: Any] = ["cart": encoded, "status": status, "rev": revision]
        if let submitId { snapshot["submitId"] = submitId }
        save(snapshot)
    }

    func add(_ line: FnbLine) {
        let line = line.sanitized
        guard !disposed, status == "draft", PayloadRead.id(line.id) != nil,
              PayloadRead.id(line.locationId) != nil,
              (1...quantityRule.maximum).contains(line.quantity) else { return }
        if let index = draft.firstIndex(where: { $0.identity == line.identity }) {
            let (quantity, overflow) = draft[index].quantity.addingReportingOverflow(line.quantity)
            guard !overflow, quantity <= quantityRule.maximum else { return }
            draft[index].quantity = quantity
        } else {
            guard draft.count < 20 else { return }
            draft.append(line)
        }
        submitId = nil
        status = "draft"
        errorMessage = nil
        persist()
    }

    func decrement(productId: String) {
        guard !disposed, status == "draft" else { return }
        let index = draft.firstIndex { $0.id == productId && $0.selectedModifiers.isEmpty && $0.note == nil }
            ?? draft.lastIndex { $0.id == productId }
        guard let index else { return }
        if draft[index].quantity <= quantityRule.minimum { draft.remove(at: index) } else { draft[index].quantity = Swift.max(quantityRule.minimum,
                                                 draft[index].quantity - quantityRule.step) }
        submitId = nil
        status = "draft"
        errorMessage = nil
        persist()
    }

    func quantity(for productId: String) -> Int {
        draft.filter { $0.id == productId }.reduce(0) { $0 + $1.quantity }
    }

    func submit(locationId: String, venueId: String?, eventId: String?, orderId: String? = nil,
                locationName: String? = nil, menuItems: [String: FnbItem] = [:],
                orderNote: String? = nil, canSend: Bool) {
        guard !disposed, canSend, status == "draft", !draft.isEmpty,
              PayloadRead.id(locationId) != nil else { return }
        // Tracked locally to guard duplicate taps and restored submissions; never sent.
        let actionId = submitId ?? makeId()
        guard let fields = FnbHandoff.addToCart(lines: draft, menuItems: menuItems, orderNote: orderNote) else {
            errorMessage = "These items couldn't be added. Ask Concierge for an updated menu."
            Log.warning(label: "FnbCards", "Add to cart rejected: the draft could not form a valid handoff.")
            return
        }
        let submitted = draft
        let attempt = UUID()
        submissionAttempt = attempt
        submitId = actionId
        status = "submitting"
        errorMessage = nil
        persist()
        let summary = FnbHandoff.cartAddMessage(lines: submitted, locationName: locationName)
        let completion: @MainActor (Result<Void, ConciergeDataHandoffError>) -> Void = { [self] result in
            guard !self.disposed, self.status == "submitting",
                  self.submitId == actionId, self.submissionAttempt == attempt else { return }
            self.submissionAttempt = nil
            switch result {
            case .success:
                self.draft = []
                self.status = "added"
                self.errorMessage = nil
                self.submitId = nil
                self.persist()
            case .failure(let error) where FnbHandoff.neverStarted(error):
                self.status = "draft"
                self.errorMessage = FnbHandoff.retryMessage(error)
                self.persist()
            case .failure:
                self.draft = []
                self.status = "unconfirmed"
                self.errorMessage = "We couldn't confirm the last add. Ask Concierge before retrying those items."
                self.submitId = nil
                self.persist()
            }
        }
        do {
            try send(FnbHandoff.addToCartHint, fields, summary, completion)
        } catch {
            Log.warning(label: "FnbCards", "Add delivery is unconfirmed after the sender threw: \(error)")
            completion(.failure(.noResponse))
        }
    }
}
