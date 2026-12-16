//
//  Tabs.swift
//  LitLoop
//
//  Created by Nebiyu Talefe on 2026/7/18.
//

import HotwireNative
import UIKit

// Tab icons live in Assets.xcassets/Icons (generated from the root icons/ directory
// by `cd backend && bundle exec rake theme:generate`).

// The tabs, in bar order. `key` is the tab's name in the server's tab-bar
// message (ApplicationHelper#main_navigation_items), `title` its English name.
private let tabSpecs: [(key: String, title: String, icon: String, path: String)] = [
    (key: "home", title: "Home", icon: "Home", path: ""),
    (key: "library", title: "Library", icon: "Library", path: "library"),
    (key: "clubs", title: "Clubs", icon: "Clubs", path: "book_clubs"),
    (key: "profile", title: "Profile", icon: "Profile", path: "profile"),
]

// What the tab bar calls its tabs. The app carries no translations of its own:
// every page sends the tab names in its language with its tab-bar message
// (TabBarComponent), the same strings the website's menu shows, so a language
// change reaches the tab bar the way it reaches the pages. The English names
// stand in until the first page has loaded, or if none does (e.g. offline).
enum TabTitles {
    private static let fallback = Dictionary(uniqueKeysWithValues: tabSpecs.map { ($0.key, $0.title) })

    private(set) static var current = fallback

    static func title(for key: String) -> String {
        current[key] ?? fallback[key] ?? key
    }

    /// Takes the names the server sent, ignoring any it left out or sent blank.
    /// Returns whether any title changed.
    @discardableResult
    static func update(_ titles: [String: String]) -> Bool {
        var updated = current
        for key in fallback.keys {
            if let title = titles[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
                updated[key] = title
            }
        }
        guard updated != current else { return false }
        current = updated
        return true
    }

    /// Relabels the tabs already on screen; the tab bar keeps its items when pages load.
    static func apply(to tabBarController: UITabBarController) {
        guard let controllers = tabBarController.viewControllers else { return }
        for (spec, controller) in zip(tabSpecs, controllers) {
            controller.tabBarItem.title = title(for: spec.key)
        }
    }
}

extension HotwireTab {
    // Built on each use, so a tab bar rebuilt after a language change
    // (SceneDelegate.resetNavigation) is labelled in the current language.
    static var all: [HotwireTab] {
        tabSpecs.map { spec in
            HotwireTab(
                title: TabTitles.title(for: spec.key),
                image: UIImage(named: "Icons/\(spec.icon)")!,
                selectedImage: UIImage(named: "Icons/\(spec.icon)Solid"),
                url: baseURL.appending(path: spec.path)
            )
        }
    }
}
