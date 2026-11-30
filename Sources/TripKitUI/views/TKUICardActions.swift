//
//  TKUICardActions.swift
//  TripKitUI-iOS
//
//  Created by Adrian Schönig on 17/4/2023.
//  Copyright © 2023 SkedGo Pty Ltd. All rights reserved.
//

import SwiftUI
import Combine

import TGCardViewController

public enum TKUICardActionNormalStyle {
  /// Uses the `tkLabelPrimary` as the foreground colour, and `.tertiarySystemFill` as the background colour
  case monochrome
  
  /// Uses `.tkLabelPrimary` as the foreground colour, `.clear` as the background colour and adds
  /// an outline around the button of `.tkLabelPrimary` with 0.1 opacity
  case outline

  /// Uses the accent colour (`.tkAppTintColor` in cards) as the foreground colour, and also as the
  /// background colour with an opacity of 0.15
  case fadedTint
}

extension TKUICardActionNormalStyle {
  var foregroundColor: Color {
    switch self {
    case .monochrome, .outline: Color(uiColor: .tkLabelPrimary)
    case .fadedTint: .accentColor
    }
  }

  var backgroundColor: Color {
    switch self {
    case .monochrome: Color(uiColor: .tertiarySystemFill)
    case .outline: .clear
    case .fadedTint: Color.accentColor.opacity(0.15)
    }
  }
}

class TKUICardActionHandlerInfo<C, M> where C: TGCard {
  init(card: C, model: M, container: UIView) {
    self.card = card
    self.model = model
    self.container = container
  }
  
  weak var card: C!
  let model: M
  weak var container: UIView!
}

struct TKUIScrollingCardActions<C, M>: View where C: TGCard {
  let actions: [TKUICardAction<C, M>]
  let normalStyle: TKUICardActionNormalStyle
  let handler: (TKUICardAction<C, M>) -> Void

  var body: some View {
    ZStack {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack {
          ForEach(actions, id: \.title) { action in
            TKUICardActionButton(action: action, normalStyle: normalStyle, handler: handler)
          }

          Spacer()
        }
        .padding(.horizontal)
      }
      .layoutPriority(1)

      HStack {
        Spacer()
        
        LinearGradient(gradient: Gradient(colors: [.clear, Color(.tkBackground)]), startPoint: .leading, endPoint: .trailing)
          .frame(width: 60)
      }
    }
  }
}

/// Leaves out the plain actions while the card controller shows them in a
/// vertical bar instead.
struct TKUIVerticalBarAwareCardActions<C, M>: View where C: TGCard {
  let actions: [TKUICardAction<C, M>]
  let normalStyle: TKUICardActionNormalStyle
  @ObservedObject var visibility: TKUICardActionsVisibility
  let handler: (TKUICardAction<C, M>) -> Void
  
  var body: some View {
    let shown = visibility.hidesPlainActions ? actions.filter { !$0.isPlain } : actions
    if !shown.isEmpty {
      TKUIAdaptiveCardActions(actions: shown, normalStyle: normalStyle, handler: handler)
    }
  }
}

struct TKUIAdaptiveCardActions<C, M>: View where C: TGCard {
  let actions: [TKUICardAction<C, M>]
  let normalStyle: TKUICardActionNormalStyle
  let handler: (TKUICardAction<C, M>) -> Void
  
  var body: some View {
    ViewThatFits {
      HStack {
        ForEach(actions, id: \.title) { action in
          TKUICardActionButton(action: action, normalStyle: normalStyle, handler: handler)
        }
        
        Spacer()
      }
      .padding(.horizontal)
      
      TKUIScrollingCardActions(actions: actions, normalStyle: normalStyle, handler: handler)
    }
  }
}

struct TKUICardActionButton<C, M>: View where C: TGCard {
  init(action: TKUICardAction<C, M>, includeText: Bool = true, normalStyle: TKUICardActionNormalStyle, handler: @escaping (TKUICardAction<C, M>) -> Void) {
    self.action = action
    self.includeText = includeText
    self.normalStyle = normalStyle
    self.handler = handler
  }
  
  @ObservedObject var action: TKUICardAction<C, M>
  
  var includeText: Bool = true
  let normalStyle: TKUICardActionNormalStyle
  let handler: (TKUICardAction<C, M>) -> Void
  
  var body: some View {
    Button {
      withAnimation {
        handler(action)
      }
    } label: {
      HStack(spacing: 4) {
        if action.content.isInProgress {
          ProgressView()
            .frame(width: 20, height: 20)
        } else {
          Image(uiImage: action.content.icon)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: 20, height: 20)
        }
        
        if includeText {
          Text(action.content.title)
            .font(.subheadline.weight(.semibold))
        }
      }
      .accessibility(label: Text(action.content.accessibilityLabel ?? action.content.title))
      .padding(.horizontal, includeText ? 14 : 7)
      .padding(.vertical, 7)
      .frame(minHeight: 40)
    }
    .disabled(action.content.isInProgress)
    .foregroundColor(
      action.content.style == .bold
        ? (UIColor.tkAppTintColor.isDark ? .white : .black)
        : normalStyle.foregroundColor
    )
    .background(
      action.content.style == .bold
        ? Color.accentColor
        : normalStyle.backgroundColor
    )
    .clipShape(Capsule())
    .background(
      Capsule().stroke(
        Color(.tkLabelPrimary).opacity(0.1),
        lineWidth: action.content.style == .normal && normalStyle == .outline ? 2 : 0
      )
    )
    .opacity(action.content.isInProgress ? 0.3 : 1)
  }
}

#if DEBUG

@MainActor
class PreviewData: ObservableObject {
  static let shared = PreviewData()

  init() {
    self.card = TGNoCard(title: "Card", mapManager: TKUIMapManager())
    self.container = UIView()
    self.context = TKUICardActionHandlerInfo(card: card, model: "", container: container)
  }
  
  @Published var isFavorite: Bool = false
  
  let card: TGNoCard
  let container: UIView
  let context: TKUICardActionHandlerInfo<TGNoCard, String>
  
  var content: AnyPublisher<TKUICardActionContent, Never> {
    _isFavorite.projectedValue
      .map { newValue in
        TKUICardActionContent(
          title: newValue ? "Remove Favourite" : "Add Favourite",
          icon: UIImage(systemName: newValue ? "star.slash.fill" : "star.fill")!.withRenderingMode(.alwaysTemplate)
        )
      }
      .eraseToAnyPublisher()
  }
}

struct TKUICardActions_Previews: PreviewProvider {
  
  static var previews: some View {
    Group {
      VStack {
        TKUIAdaptiveCardActions<TGNoCard, String>(actions: [
          .init(
            title: "Go",
            icon: .iconCompass,
            style: .bold,
            handler: { _, _, _, _ in false }
          ),
          .init(content: PreviewData.shared.content) { _, _, _, _ in
            PreviewData.shared.isFavorite.toggle()
          },
          .init(
            title: "Share",
            icon: .iconShare,
            handler: { _, _, _, _ in false }
          ),
          .init(
            title: "Alternatives",
            icon: UIImage(systemName: "arrow.triangle.branch")!.withRenderingMode(.alwaysTemplate),
            handler: { _, _, _, _ in false }
          ),
        ], normalStyle: .monochrome) { _ in }
        
        TKUIAdaptiveCardActions<TGNoCard, String>(actions: [
          .init(
            title: "Go",
            icon: .iconCompass,
            style: .bold,
            handler: { _, _, _, _ in false }
          ),
          .init(content: PreviewData.shared.content) { _, _, _, _ in
            PreviewData.shared.isFavorite.toggle()
          },
          .init(
            title: "Share",
            icon: .iconShare,
            handler: { _, _, _, _ in false }
          ),
        ], normalStyle: .outline) { _ in }
        
        TKUIAdaptiveCardActions<TGNoCard, String>(actions: [
          .init(
            title: "Share",
            icon: .iconShare,
            handler: { _, _, _, _ in false }
          ),
        ], normalStyle: .monochrome) { _ in }
      }
      
      TKUIScrollingCardActions<TGNoCard, String>(actions: [
        .init(
          title: "Share",
          icon: .iconShare,
          handler: { _, _, _, _ in false }
        ),
      ], normalStyle: .outline) { _ in }

      TKUIScrollingCardActions<TGNoCard, String>(actions: [
        .init(
          title: "Go",
          icon: .iconCompass,
          style: .bold,
          handler: { _, _, _, _ in false }
        ),
        .init(content: PreviewData.shared.content) { _, _, _, _ in
          PreviewData.shared.isFavorite.toggle()
        },
        .init(
          title: "Share",
          icon: .iconShare,
          handler: { _, _, _, _ in false }
        ),
        .init(
          title: "Alternatives",
          icon: UIImage(systemName: "arrow.triangle.branch")!.withRenderingMode(.alwaysTemplate),
          handler: { _, _, _, _ in false }
        ),
      ], normalStyle: .monochrome) { _ in }
      
      
    }
    .accentColor(Color(.tkAppTintColor))
    .previewLayout(.fixed(width: 420, height: 200))
    .preferredColorScheme(.dark)
  }
}
#endif
