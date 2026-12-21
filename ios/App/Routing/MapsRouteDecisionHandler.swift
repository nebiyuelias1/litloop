//
//  MapsRouteDecisionHandler.swift
//  LitLoop
//

import Foundation
import HotwireNative
import UIKit

// Opens map links (the meetup "Open in Maps" link) with the system instead of
// SafariViewControllerRouteDecisionHandler: UIApplication.open hands Google Maps
// links to the Google Maps app when it is installed (falling back to Safari),
// while an in-app Safari view would only ever show the map website.
final class MapsRouteDecisionHandler: RouteDecisionHandler {
    let name = "maps"

    func matches(location: URL, configuration: Navigator.Configuration) -> Bool {
        Self.isMapURL(location)
    }

    func handle(location: URL, configuration: Navigator.Configuration, navigator: Navigator) -> Router.Decision {
        UIApplication.shared.open(location)
        return .cancel
    }

    static func isMapURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host?.lowercased() else { return false }

        if host == "maps.apple.com" || host == "maps.google.com" { return true }
        return (host == "google.com" || host == "www.google.com") &&
            (url.path == "/maps" || url.path.hasPrefix("/maps/"))
    }
}
