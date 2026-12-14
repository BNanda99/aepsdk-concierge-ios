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
import SwiftUI

enum FnbStyle {
    static func color(_ key: String, theme: ConciergeTheme, fallback: Color) -> Color {
        FnbThemeValue.color(theme.cssVariables[key]) ?? fallback
    }

    static func dimension(_ key: String, theme: ConciergeTheme, fallback: CGFloat,
                          range: ClosedRange<CGFloat> = 0...1000) -> CGFloat {
        FnbThemeValue.dimension(theme.cssVariables[key], fallback: fallback, range: range)
    }

    static func cardBackground(_ theme: ConciergeTheme) -> Color {
        color("--fnb-card-background-color", theme: theme,
              fallback: theme.colors.productCard.backgroundColor?.color ??
                theme.colors.primary.container?.color ?? Color(UIColor.secondarySystemBackground))
    }

    static func border(_ theme: ConciergeTheme) -> Color {
        color("--fnb-card-border-color", theme: theme,
              fallback: theme.colors.productCard.outlineColor.color)
    }

    static func primaryText(_ theme: ConciergeTheme) -> Color {
        color("--fnb-text-primary-color", theme: theme,
              fallback: theme.colors.productCard.titleColor.color)
    }

    static func secondaryText(_ theme: ConciergeTheme) -> Color {
        color("--fnb-text-secondary-color", theme: theme,
              fallback: theme.colors.productCard.subtitleColor.color)
    }

    static func accent(_ theme: ConciergeTheme) -> Color {
        color("--fnb-accent-color", theme: theme,
              fallback: theme.colors.productCardCtaButton.background.color)
    }

    static func textAccent(_ theme: ConciergeTheme) -> Color {
        color("--fnb-text-accent-color", theme: theme, fallback: primaryText(theme))
    }

    static func onAccent(_ theme: ConciergeTheme) -> Color {
        color("--fnb-on-accent-color", theme: theme,
              fallback: theme.colors.productCardCtaButton.text.color)
    }

    static func disabled(_ theme: ConciergeTheme) -> Color {
        color("--fnb-disabled-color", theme: theme,
              fallback: theme.colors.button.disabledBackground.color)
    }

    static func imagePlaceholder(_ theme: ConciergeTheme) -> Color {
        color("--fnb-tile-image-placeholder-color", theme: theme,
              fallback: color("--simple-card-image-placeholder-color", theme: theme,
                              fallback: theme.colors.primary.secondary.color))
    }

    static func tileBackground(_ theme: ConciergeTheme) -> Color {
        color("--fnb-tile-background-color", theme: theme,
              fallback: theme.colors.productCard.backgroundColor?.color ?? cardBackground(theme))
    }

    static func tabText(_ theme: ConciergeTheme) -> Color {
        color("--fnb-tab-text-color", theme: theme, fallback: primaryText(theme))
    }

    static func cardRadius(_ theme: ConciergeTheme) -> CGFloat {
        dimension("--fnb-card-corner-radius", theme: theme, fallback: 16)
    }

    static func contentPadding(_ theme: ConciergeTheme) -> CGFloat {
        dimension("--fnb-content-padding", theme: theme, fallback: 12)
    }

    static func tileWidth(_ theme: ConciergeTheme) -> CGFloat {
        let width = dimension("--fnb-tile-width", theme: theme, fallback: 132)
        return min(max(width, 96), 320)
    }

    static func tileImageHeight(_ theme: ConciergeTheme) -> CGFloat {
        dimension("--fnb-tile-image-height", theme: theme, fallback: 112)
    }

    static func tileRadius(_ theme: ConciergeTheme) -> CGFloat {
        dimension("--fnb-tile-corner-radius", theme: theme, fallback: 12)
    }

    static func imageRadius(_ theme: ConciergeTheme) -> CGFloat {
        dimension("--simple-card-image-border-radius", theme: theme, fallback: 10)
    }

    static func buttonRadius(_ theme: ConciergeTheme) -> CGFloat {
        dimension("--fnb-button-corner-radius", theme: theme, fallback: 999)
    }

    static func locationTileWidth(_ theme: ConciergeTheme) -> CGFloat {
        let width = dimension("--fnb-location-tile-width", theme: theme, fallback: theme.layout.productCardWidth)
        return min(max(width, 160), 320)
    }

    static func tabBackground(_ theme: ConciergeTheme) -> Color {
        color("--fnb-tab-background-color", theme: theme,
              fallback: theme.colors.primary.container?.color ?? tileBackground(theme))
    }

    static func tabRadius(_ theme: ConciergeTheme) -> CGFloat {
        dimension("--fnb-tab-corner-radius", theme: theme, fallback: 20)
    }

    static func statusColor(online: Bool, theme: ConciergeTheme) -> Color {
        online ? color("--fnb-status-online-color", theme: theme, fallback: Color(red: 0.18, green: 0.49, blue: 0.2))
            : color("--fnb-status-offline-color", theme: theme, fallback: secondaryText(theme))
    }

    static func stepperBackground(_ theme: ConciergeTheme) -> Color {
        color("--fnb-stepper-background-color", theme: theme, fallback: cardBackground(theme))
    }

    static func stepperContent(_ theme: ConciergeTheme) -> Color {
        color("--fnb-stepper-content-color", theme: theme, fallback: accent(theme))
    }

    static func stepperSize(_ theme: ConciergeTheme) -> CGFloat {
        dimension("--fnb-stepper-size", theme: theme, fallback: 30, range: 24...44)
    }

    static func errorColor(_ theme: ConciergeTheme) -> Color {
        color("--fnb-error-color", theme: theme, fallback: .red)
    }

    static func sheetBackground(_ theme: ConciergeTheme) -> Color {
        color("--fnb-sheet-background-color", theme: theme, fallback: cardBackground(theme))
    }

    static func tagBackground(_ theme: ConciergeTheme) -> Color {
        color("--fnb-tag-background-color", theme: theme, fallback: Color.black.opacity(0.7))
    }

    static func tagText(_ theme: ConciergeTheme) -> Color {
        color("--fnb-tag-text-color", theme: theme, fallback: .white)
    }

    /// Full currency format, e.g. "$8.00", used for item and line prices.
    static func price(cents: Int, currencyCode: String) -> String {
        (Decimal(cents) / 100).formatted(Decimal.FormatStyle.Currency(code: currencyCode))
    }

    /// Drops a zero fraction, e.g. "$3" or "$1.50", used for option surcharges.
    static func priceText(cents: Int, currencyCode: String) -> String {
        let amount = Decimal(cents) / 100
        let style = Decimal.FormatStyle.Currency(code: currencyCode)
        return cents % 100 == 0 ? amount.formatted(style.precision(.fractionLength(0))) : amount.formatted(style)
    }

    static func buttonHeight(_ theme: ConciergeTheme) -> CGFloat {
        dimension("--fnb-button-height", theme: theme, fallback: 48)
    }
}
