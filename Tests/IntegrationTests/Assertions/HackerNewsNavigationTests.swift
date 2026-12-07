/*
 * Copyright The OpenTelemetry Authors
 * SPDX-License-Identifier: Apache-2.0
 */

import InstrumentationSemanticConventions
import ScreenInstrumentation
import XCTest

/// The navigation the screen instrumentation reports for the `hn-browse` launch, which goes
/// through the real Hacker News screens. Keep in sync with `HackerNewsBrowseScenario`.
final class HackerNewsNavigationTests: XCTestCase {
  private struct Navigation: Equatable, CustomStringConvertible {
    let destination: String?
    let type: String?
    let screenType: String?

    var description: String {
      "\(destination ?? "nil") \(type ?? "-") (\(screenType ?? "nil"))"
    }
  }

  private static let uikit = ScreenType.uikit.attributeValue
  private static let swiftui = ScreenType.swiftui.attributeValue
  private static let comments = "CommentsViewController"
  private static let storyInfo = "Story Info"
  // The carousel in the comments screen and its cards, which are part of that screen.
  private static let carouselScreens: Set = ["StoryCarouselViewController", "CarouselCardViewController"]

  /// One event per step, in sequence order. The carousel swipes and the feed changes report none.
  private static let expected: [Navigation] = [
    Navigation(destination: "HackerNewsViewController", type: "initial", screenType: uikit),
    Navigation(destination: comments, type: "push", screenType: uikit),
    // A SwiftUI sheet the UIKit comments screen presents, then closes.
    Navigation(destination: storyInfo, type: "modal", screenType: swiftui),
    Navigation(destination: comments, type: "dismiss", screenType: uikit),
    Navigation(destination: "ArticleViewController", type: "push", screenType: uikit),
    Navigation(destination: comments, type: "pop", screenType: uikit),
    Navigation(destination: "UserViewController", type: "push", screenType: uikit),
    Navigation(destination: "HackerNewsViewController", type: "pop_to", screenType: uikit),
  ]

  private var observed: [Navigation] {
    let app = FederatedSemanticConventions.App.self
    return OTLPOutput.launch(.hnBrowse).logs
      .filter { $0.record.eventName == FederatedSemanticConventions.EventName.appNavigationComplete.rawValue }
      .sorted { ($0.record.attributes.int(app.navigationSequence.rawValue) ?? 0) < ($1.record.attributes.int(app.navigationSequence.rawValue) ?? 0) }
      .map {
        Navigation(destination: $0.record.attributes.string(app.navigationDestinationName.rawValue),
                   type: $0.record.attributes.string(app.navigationType.rawValue),
                   screenType: $0.record.attributes.string(app.screenType.rawValue))
      }
  }

  func testEachStepReportsItsDestinationAndType() {
    let observed = observed
    XCTAssertEqual(observed, Self.expected, "observed:\n" + observed.map(\.description).joined(separator: "\n"))
  }

  /// The carousel's pages belong to the comments screen (#1321).
  func testCarouselPagesAreNotScreens() {
    let carousel = observed.filter { $0.destination.map(Self.carouselScreens.contains) == true }
    XCTAssertTrue(carousel.isEmpty, "carousel pages reported as screens: \(carousel)")
  }

  /// Closing the SwiftUI sheet makes the UIKit screen that presented it current again (#1321).
  func testThePresenterIsCurrentAfterTheSheetCloses() throws {
    let observed = observed
    let sheet = try XCTUnwrap(observed.firstIndex { $0.destination == Self.storyInfo }, "the sheet")
    XCTAssertEqual(observed.dropFirst(sheet + 1).first, Navigation(destination: Self.comments, type: "dismiss", screenType: Self.uikit))
  }
}
