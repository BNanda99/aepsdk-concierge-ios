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
import WebKit

struct ParkWhizWebView: UIViewRepresentable {
    let checkout: ParkWhizCheckout

    func makeCoordinator() -> Coordinator { Coordinator(identityRevision: checkout.identityRevision) }

    func makeUIView(context: Context) -> WKWebView {
        let content = WKUserContentController()
        content.add(context.coordinator, name: "ParkWhizBridge")
        content.addUserScript(WKUserScript(source: Self.listener, injectionTime: .atDocumentStart,
                                          forMainFrameOnly: false))
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = content
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        if checkout.identityRevision == ParkWhizBookingStore.shared.identityRevision,
           ParkWhizPurchase.isAllowedURL(checkout.url) {
            view.load(URLRequest(url: checkout.url))
        }
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.stopLoading()
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "ParkWhizBridge")
        uiView.configuration.userContentController.removeAllUserScripts()
        uiView.navigationDelegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        let identityRevision: Int
        init(identityRevision: Int) { self.identityRevision = identityRevision }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            let origin = message.frameInfo.securityOrigin
            var parts = URLComponents()
            parts.scheme = origin.protocol
            parts.host = origin.host
            if origin.port != 0 { parts.port = origin.port }
            guard isCurrentIdentity, message.name == "ParkWhizBridge", let url = parts.url,
                  ParkWhizPurchase.isAllowedURL(url) else { return }
            ParkWhizBookingStore.shared.receive(message.body, origin: url, identityRevision: identityRevision)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard isCurrentIdentity, let url = navigationAction.request.url, url.scheme?.lowercased() == "https",
                  url.user == nil, url.password == nil else {
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        private var isCurrentIdentity: Bool {
            identityRevision == ParkWhizBookingStore.shared.identityRevision
        }
    }

    // Both the sending frame and postMessage origin are checked; a payment iframe cannot forge
    // a ParkWhiz success message by posting into its parent.
    private static let listener = """
    (function () {
      function allowed(raw) {
        try {
          var u = new URL(raw);
          return u.protocol === 'https:' && (!u.port || u.port === '443') &&
            (u.hostname === 'parkwhiz.com' || u.hostname.endsWith('.parkwhiz.com'));
        } catch (_) { return false; }
      }
      if (!allowed(window.location.href) || window.__pwBridgeInstalled) return;
      window.__pwBridgeInstalled = true;
      window.addEventListener('message', function (event) {
        if (!allowed(event.origin)) return;
        var data = event.data;
        if (typeof data === 'string') {
          if (data.length > 16384) return;
          try { data = JSON.parse(data); } catch (_) { return; }
        }
        if (data && data.source === 'ParkWhiz' && data.action === 'purchase' &&
            data.value && data.value.status === 'success') {
          window.webkit.messageHandlers.ParkWhizBridge.postMessage({
            source: data.source, action: data.action,
            value: { status: data.value.status, bookingId: data.value.bookingId }
          });
        }
      });
    })();
    """
}
