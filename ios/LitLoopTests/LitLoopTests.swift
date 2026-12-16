//
//  LitLoopTests.swift
//  LitLoopTests
//
//  Created by Nebiyu Talefe on 2026/6/27.
//

import HotwireNative
import Testing
import UIKit
@testable import LitLoop

// TabTitles is shared state, as the tab bar is: run these one at a time.
@Suite(.serialized)
struct TabTitlesTests {
    private let english = ["home": "Home", "library": "Library", "clubs": "Clubs", "profile": "Profile"]
    private let amharic = ["home": "መነሻ ገጽ", "library": "ቤተ መፃህፍት", "clubs": "ክለቦች", "profile": "መገለጫ"]

    @Test func tabsStartInEnglishUntilAPageNamesThem() {
        TabTitles.update(english)

        #expect(HotwireTab.all.map(\.title) == ["Home", "Library", "Clubs", "Profile"])
    }

    @Test func aRebuiltTabBarUsesTheLatestNames() {
        TabTitles.update(amharic)
        defer { TabTitles.update(english) }

        #expect(HotwireTab.all.map(\.title) == ["መነሻ ገጽ", "ቤተ መፃህፍት", "ክለቦች", "መገለጫ"])
    }

    @Test func updateReportsWhetherAnythingChanged() {
        TabTitles.update(english)
        defer { TabTitles.update(english) }

        #expect(TabTitles.update(english) == false)
        #expect(TabTitles.update(amharic) == true)
        #expect(TabTitles.update(amharic) == false)
    }

    @Test func missingOrBlankNamesKeepWhatTheTabHad() {
        TabTitles.update(amharic)
        defer { TabTitles.update(english) }

        TabTitles.update(["home": "   ", "library": "", "unknown": "Elsewhere"])

        #expect(TabTitles.title(for: "home") == "መነሻ ገጽ")
        #expect(TabTitles.title(for: "library") == "ቤተ መፃህፍት")
        #expect(TabTitles.title(for: "clubs") == "ክለቦች")
    }

    // UIKit: the main thread, as the bridge's messages are.
    @MainActor @Test func applyRelabelsTheTabsOnScreen() {
        let controller = UITabBarController()
        controller.viewControllers = HotwireTab.all.map { tab in
            let page = UIViewController()
            page.tabBarItem = UITabBarItem(title: tab.title, image: tab.image, selectedImage: tab.selectedImage)
            return page
        }
        TabTitles.update(amharic)
        defer { TabTitles.update(english) }

        TabTitles.apply(to: controller)

        #expect(controller.viewControllers?.map { $0.tabBarItem.title } == ["መነሻ ገጽ", "ቤተ መፃህፍት", "ክለቦች", "መገለጫ"])
    }
}
