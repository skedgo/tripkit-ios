//
//  TKUIAutocompletionResultView.swift
//  TripKitUI-iOS
//
//  Created by Adrian Schönig on 27/3/2024.
//  Copyright © 2024 SkedGo Pty Ltd. All rights reserved.
//

import SwiftUI

import Kingfisher

import TripKit

/// A search result, laid out like iOS's subtitle cell
/// (`UIListContentConfiguration.subtitleCell()`) with a detail button, but
/// with its icon in a circle and a little more space below the title.
///
/// Brings its own margins, so use it with `.margins(.all, 0)` on its
/// `UIHostingConfiguration`.
struct TKUIAutocompletionResultView: View {
  typealias Item = TKUIAutocompletionViewModel.Item
  
  let item: Item
  var onAccessoryTapped: ((Item) -> Void)? = nil
  
  /// The size of the leading icon's circle, which scales with the text
  @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 32
  
  /// TripGo's own glyph for a stop's or route's mode in its region, if it has one
  @State private var remoteModeGlyph: UIImage?
  
  /// The metrics of iOS's subtitle cell
  private enum Layout {
    static let verticalMargin: CGFloat = 15
    static let leadingMargin: CGFloat = 16
    static let trailingMargin: CGFloat = 16
    /// Where iOS puts the detail button
    static let trailingMarginWithAccessory: CGFloat = 22
    static let imageToText: CGFloat = 16
    static let accessorySize: CGFloat = 22
    /// A little more than iOS's subtitle cell, which is 2 here, as SwiftUI's
    /// `Text` sits tighter than UIKit's labels
    static let textToSubtitle: CGFloat = 4
    /// UIKit's labels leave a little more room around two lines of text than
    /// SwiftUI's `Text` does
    static let extraVerticalMarginWithSubtitle: CGFloat = 1
  }
  
  var body: some View {
    content
      .padding(.vertical, Layout.verticalMargin)
      .padding(.leading, Layout.leadingMargin)
      .padding(.trailing, hasAccessory ? Layout.trailingMarginWithAccessory : Layout.trailingMargin)
  }
  
  private var hasAccessory: Bool {
    guard case .autocompletion(let autocompletionItem) = item else { return false }
    return autocompletionItem.accessoryImage != nil && onAccessoryTapped != nil
  }
  
  /// The leading icon, in a circle, by default a grey one, i.e., tonal style.
  /// Set the icon's colour with `foregroundStyle`.
  private func icon(_ image: UIImage, background: UIColor = .tertiarySystemFill) -> some View {
    Group {
      if image.isSymbolImage {
        // Semibold, so the outlines hold up against the circle
        let configuration = UIImage.SymbolConfiguration(textStyle: .subheadline, scale: .medium)
          .applying(UIImage.SymbolConfiguration(weight: .semibold))
        Image(uiImage: image.applyingSymbolConfiguration(configuration) ?? image)
      } else {
        // Mode icons, e.g., for stops, have padding in their image, so draw
        // them a little bigger than symbols to look the same size
        let scale = image.renderingMode == .alwaysTemplate ? 0.6 : 0.55
        Image(uiImage: image)
          .resizable()
          .scaledToFit()
          .frame(width: iconSize * scale, height: iconSize * scale)
      }
    }
    .frame(width: iconSize, height: iconSize)
    .background(Circle().fill(Color(uiColor: background)))
  }
  
  /// Stops and routes show just their mode's glyph, on its colour as on the
  /// map, using TripGo's own glyph for the region where there is one. Places
  /// show a white pin on red, like in Apple Maps.
  @ViewBuilder
  private func leadingIcon(for result: TKAutocompletionResult) -> some View {
    let modeInfo = Self.modeInfo(of: result)
    Group {
      if let modeInfo {
        let colors = Self.iconColors(for: modeInfo)
        icon(remoteModeGlyph ?? result.image, background: colors.background)
          .foregroundStyle(Color(uiColor: colors.glyph))
      } else if result.image === TKAutocompletionResult.pinImage {
        icon(result.image, background: .systemRed)
          .foregroundStyle(.white)
      } else {
        icon(result.image)
          .foregroundStyle(Color(uiColor: .tkLabelPrimary))
      }
    }
    .task(id: modeInfo.flatMap(Self.remoteGlyphURL)) {
      await loadRemoteGlyph(for: modeInfo)
    }
  }
  
  /// Modes don't always have a colour. Those look like other icons, as a glyph
  /// in the background's colour would be invisible on the grey circle.
  static func iconColors(for modeInfo: TKModeInfo) -> (glyph: UIColor, background: UIColor) {
    if let color = modeInfo.glyphColor {
      return (.tkBackgroundNotClear, color)
    } else {
      return (.tkLabelPrimary, .tertiarySystemFill)
    }
  }
  
  private static func modeInfo(of result: TKAutocompletionResult) -> TKModeInfo? {
    if let coordinate = result.object as? TKModeCoordinate {
      return coordinate.stopModeInfo
    } else if let route = result.object as? TKAPI.Route {
      return route.modeInfo
    } else {
      return nil
    }
  }
  
  /// TripGo's own glyph for this mode, if it has one to tint. Complete remote
  /// icons, e.g., with their own circle, aren't used, as results show just the
  /// mode.
  private static func remoteGlyphURL(for modeInfo: TKModeInfo) -> URL? {
    guard modeInfo.imageURL != nil, modeInfo.remoteImageIsTemplate else { return nil }
    return modeInfo.imageURL(type: .listMainMode)
  }
  
  private func loadRemoteGlyph(for modeInfo: TKModeInfo?) async {
    guard let url = modeInfo.flatMap(Self.remoteGlyphURL) else {
      remoteModeGlyph = nil
      return
    }
    
    var options: KingfisherOptionsInfo = [
      .imageModifier(RenderingModeImageModifier(renderingMode: .alwaysTemplate))
    ]
    if url.path.contains("@2x") {
      options.append(.scaleFactor(2))
    } else if url.path.contains("@3x") {
      options.append(.scaleFactor(3))
    }
    
    // Keeps the bundled glyph if it fails
    guard let result = try? await KingfisherManager.shared.retrieveImage(with: url, options: options) else { return }
    remoteModeGlyph = result.image
  }
  
  @ViewBuilder
  private var content: some View {
    switch item {
    case .autocompletion(let autocompletionItem):
      let result = autocompletionItem.completion

      HStack(spacing: Layout.imageToText) {
        leadingIcon(for: result)
          .accessibilityHidden(true)
        
        let subtitle = result.subtitle.flatMap { $0.isEmpty ? nil : $0 }
        VStack(alignment: .leading, spacing: subtitle != nil ? Layout.textToSubtitle : 0) {
          Text.build(result.title, highlightRanges: result.titleHighlightRanges, textColor: .tkLabelPrimary, textStyle: .body)
          
          if let subtitle {
            Text.build(subtitle, highlightRanges: result.subtitleHighlightRanges, textColor: .tkLabelSecondary, textStyle: .subheadline)
          }
        }
        .padding(.vertical, subtitle != nil ? Layout.extraVerticalMarginWithSubtitle : 0)
        .accessibilityElement()
        .accessibilityLabel("\(result.title), \(result.subtitle ?? "")")
        .accessibilityHint(Loc.TapToSelectAddress)
        .accessibilityAddTraits(.isButton)
        
        Spacer(minLength: 0)
        
        if let accessory = autocompletionItem.accessoryImage, let onAccessoryTapped {
          Button {
            onAccessoryTapped(item)
            
          } label: {
            // Symbols, e.g., the timetable one, at the same size as the info button
            let image = accessory.isSymbolImage
              ? accessory.applyingSymbolConfiguration(.init(textStyle: .body, scale: .large)) ?? accessory
              : accessory
            Image(uiImage: image)
              .resizable()
              .scaledToFit()
              .frame(width: min(image.size.width, Layout.accessorySize)) // no stretching
              .foregroundStyle(Color(uiColor: .tkLabelSecondary))
              // A provider's own label, e.g., "Show timetable", or the info button's
              .accessibilityLabel(result.accessoryAccessibilityLabel ?? Loc.MoreLocationInfo(result.title))
              .accessibilityHint(result.accessoryAccessibilityLabel == nil ? Loc.TapToLearnLocationInfo : "")
          }
        }
      }
      .opacity(autocompletionItem.showFaded ? 0.33 : 1)

    case .action(let action):
      HStack(spacing: Layout.imageToText) {
        Color.clear
          .frame(width: iconSize, height: 0)
        
        Text(verbatim: action.title)
          .font(Font(TKStyleManager.boldCustomFont(forTextStyle: .body)))
        
        Spacer(minLength: 0)
      }
      
    case .currentLocation:
      HStack(spacing: Layout.imageToText) {
        icon(TKAutocompletionResult.image(for: .currentLocation), background: .tkAppTintColor)
          .foregroundStyle(.white)
        
        Text(verbatim: Loc.CurrentLocation)
          .font(Font(TKStyleManager.mediumCustomFont(forTextStyle: .body)))
        
        Spacer(minLength: 0)
      }
      .accessibilityElement(children: .combine)
      .accessibilityLabel(Loc.CurrentLocation)
      .accessibilityHint(Loc.TapToSelectCurrentLocation)
      .accessibilityAddTraits(.isButton)
      
    }
  }
}

extension Text {
  @ViewBuilder
  static func build(_ text: String, highlightRanges: [NSRange], textColor: UIColor, textStyle: UIFont.TextStyle) -> some View {
    if highlightRanges.isEmpty {
      Text(verbatim: text)
        .font(Font(TKStyleManager.customFont(forTextStyle: textStyle)))
        .foregroundStyle(Color(uiColor: textColor))
    } else {
      let attributed: NSAttributedString = {
        let attributed = NSMutableAttributedString(string: text, attributes: [
          .foregroundColor: textColor,
          .font: TKStyleManager.customFont(forTextStyle: textStyle),
        ])
        for range in highlightRanges {
          attributed.addAttribute(.font, value: TKStyleManager.semiboldCustomFont(forTextStyle: textStyle), range: range)
        }
        return attributed
      }()
      
      Text(AttributedString(attributed))
    }
  }
}

#Preview {
  TKUIAutocompletionResultView(
    item: .autocompletion(.init(
      index: 0,
      completion: TKAutocompletionResult(
        object: "",
        title: "Alfred Deaking High School",
        titleHighlightRanges: [
          .init(location: 0, length: 3)
        ],
        subtitle: "Near some street in Canberra",
        image: TKStyleManager.image(systemName: "graduationcap.fill")!
      ),
      includeAccessory: true
    )),
    onAccessoryTapped: { _ in }
  )
}
