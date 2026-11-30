//
//  NavigationBarComponent.swift
//  LitLoop
//

import HotwireNative
import UIKit

// Navigation bar visibility per page (bridge--navigation-bar):
//   "show"  normal pages
//   "hide"  the onboarding tour, unless it was pushed: then it keeps Back and swipe-back
// The bar is shared by the stack, so it's restored when the page disappears.
// The same screen can show a new page (refresh), so the latest message wins.
final class NavigationBarComponent: BridgeComponent {
    override class var name: String { "navigation-bar" }

    /// Whether the page now in this screen asked to hide the bar.
    private var pageHidesBar = false

    override func onReceive(message: Message) {
        let wasHidden = shouldHide
        pageHidesBar = message.event == "hide"
        if shouldHide {
            setNavigationBarHidden(true)
        } else if wasHidden {
            setNavigationBarHidden(false)
        }
    }

    override func onViewWillAppear() {
        if shouldHide { setNavigationBarHidden(true) }
    }

    override func onViewWillDisappear() {
        setNavigationBarHidden(false)
    }

    private var shouldHide: Bool {
        guard pageHidesBar,
              let viewController,
              let stack = viewController.navigationController?.viewControllers else { return false }
        return stack.first === viewController
    }

    private func setNavigationBarHidden(_ hidden: Bool) {
        viewController?.navigationController?.setNavigationBarHidden(hidden, animated: true)
    }

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }
}
