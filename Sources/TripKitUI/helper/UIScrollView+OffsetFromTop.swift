//
//  UIScrollView+OffsetFromTop.swift
//  TripKitUI-iOS
//
//  Created by Claude Code on 30/12/2026.
//  Copyright © 2026 SkedGo Pty Ltd. All rights reserved.
//

import UIKit

extension UIScrollView {
  
  /// How far the content is scrolled from its top, which is at a negative
  /// offset when the content scrolls under a card's title
  var offsetFromTop: CGFloat {
    contentOffset.y + adjustedContentInset.top
  }
  
}
