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
final class FnbActionRuntime: ObservableObject {
    @Published private(set) var activeAction: String?
    @Published private(set) var activeActionKey: String?
    @Published private(set) var selected: String?
    @Published private(set) var errorMessage: String?
    @Published private(set) var pendingRemovals = Set<String>()
    @Published private(set) var unconfirmed = Set<String>()
    private(set) var retryIds: [String: String] = [:]
    private(set) var revision = 0
    private let save: ([String: Any]) -> Void
    private let send: FnbSend
    private let makeId: () -> String
    private var activeAttempt: UUID?
    private(set) var disposed = false

    func nativeCardDidDispose() { disposed = true }

    init(state: [String: Any], save: @escaping ([String: Any]) -> Void,
         send: @escaping FnbSend = { hint, fields, copy, completion in
             Concierge.sendDataHandoff(routingHint: hint, xdmFields: fields,
                                       localMessage: copy, completion: completion)
         },
         makeId: @escaping () -> String = { UUID().uuidString }) {
        self.save = save
        self.send = send
        self.makeId = makeId
        adopt(state)
    }

    func adopt(_ state: [String: Any]) {
        guard let incoming = PayloadRead.int(state["rev"], maximum: Int.max), incoming > revision else { return }
        revision = incoming
        selected = state["selected"] as? String
        activeAction = state["activeAction"] as? String
        activeActionKey = state["activeActionKey"] as? String
        pendingRemovals = Set(state["pendingRemovals"] as? [String] ?? [])
        unconfirmed = Set(state["unconfirmedActionKeys"] as? [String] ?? [])
        retryIds = state["retryActionIds"] as? [String: String] ?? [:]
    }

    private func persist() {
        revision += 1
        var snapshot: [String: Any] = [
            "rev": revision, "pendingRemovals": Array(pendingRemovals).sorted(),
            "unconfirmedActionKeys": Array(unconfirmed).sorted(), "retryActionIds": retryIds
        ]
        if let selected { snapshot["selected"] = selected }
        if let activeAction { snapshot["activeAction"] = activeAction }
        if let activeActionKey { snapshot["activeActionKey"] = activeActionKey }
        save(snapshot)
    }

    func perform(key: String, hint: String, fields: (String) -> [String: Any],
                 copy: String, selected: String? = nil, canSend: Bool,
                 completion: ((Result<Void, ConciergeDataHandoffError>) -> Void)? = nil) {
        guard !disposed, canSend, activeAction == nil, !unconfirmed.contains(key),
              !pendingRemovals.contains(key) else { return }
        // Lookups (view-menu, search-parking, show more) carry no action ID on the wire, but the
        // runtime still tracks one locally for duplicate-tap, retry and unconfirmed guards.
        let actionId = retryIds[key] ?? makeId()
        guard PayloadRead.id(actionId) != nil else { return }
        let payload = fields(actionId)
        guard !payload.isEmpty, JSONSerialization.isValidJSONObject(payload) else { return }
        guard payload["actionId"] == nil else { return }
        retryIds[key] = actionId
        let attempt = UUID()
        activeAttempt = attempt
        if let selected { self.selected = selected }
        activeAction = actionId
        activeActionKey = key
        errorMessage = nil
        persist()
        let finish: @MainActor (Result<Void, ConciergeDataHandoffError>) -> Void = { [self] result in
            guard !self.disposed, self.activeAction == actionId,
                  self.activeAttempt == attempt else { return }
            self.activeAttempt = nil
            completion?(result)
            self.activeAction = nil
            self.activeActionKey = nil
            switch result {
            case .success:
                self.errorMessage = nil
                self.retryIds.removeValue(forKey: key)
                if key.hasPrefix("remove:") { self.pendingRemovals.insert(key) }
            case .failure(let error) where FnbHandoff.neverStarted(error):
                self.errorMessage = FnbHandoff.retryMessage(error)
            case .failure:
                self.retryIds.removeValue(forKey: key)
                self.unconfirmed.insert(key)
                self.errorMessage = "We couldn't confirm the last action. Ask Concierge for the latest information."
            }
            self.persist()
        }
        do {
            try send(hint, payload, copy, finish)
        } catch {
            Log.warning(label: "FnbCards", "Action delivery is unconfirmed after the sender threw: \(error)")
            finish(.failure(.noResponse))
        }
    }
}
