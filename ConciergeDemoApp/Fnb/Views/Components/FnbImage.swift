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

struct FnbImage: View {
    let url: URL?
    let showsPlaceholder: Bool
    let badge: String?
    let height: CGFloat?
    let aspectRatio: CGFloat?
    let cornerRadius: CGFloat?
    @Environment(\.conciergeTheme) private var theme

    init(url: URL?, showsPlaceholder: Bool = false, badge: String? = nil, height: CGFloat? = nil,
         aspectRatio: CGFloat? = nil, cornerRadius: CGFloat? = nil) {
        self.url = url
        self.showsPlaceholder = showsPlaceholder
        self.badge = badge
        self.height = height
        self.aspectRatio = aspectRatio
        self.cornerRadius = cornerRadius
    }

    @ViewBuilder
    private var frame: some View {
        if let aspectRatio {
            Color.clear.aspectRatio(aspectRatio, contentMode: .fit).frame(maxWidth: .infinity)
        } else {
            Color.clear.frame(maxWidth: .infinity).frame(height: height ?? FnbStyle.tileImageHeight(theme))
        }
    }

    @ViewBuilder
    var body: some View {
        if url != nil || showsPlaceholder || badge != nil {
            frame
                .overlay { artwork }
                .overlay(alignment: .topLeading) {
                    if let badge { FnbTag(text: badge).padding(6) }
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius ?? FnbStyle.imageRadius(theme),
                                            style: .continuous))
                .accessibilityElement(children: badge == nil ? .ignore : .combine)
                .accessibilityHidden(badge == nil)
        }
    }

    @ViewBuilder
    private var artwork: some View {
        if let url {
            AsyncImage(url: url) { phase in
                if case .success(let image) = phase {
                    image.resizable().scaledToFill()
                } else {
                    placeholder
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        FnbStyle.imagePlaceholder(theme)
    }
}
