//
//  SceneDelegate.swift
//  LitLoop
//
//  Created by Nebiyu Talefe on 2026/6/27.
//

import GoogleSignIn
import HotwireNative
import LineSDK
import TelegramLogin
import UIKit

let baseURL = URL(string: "https://litloop.club/")!

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    
    private let tabBarController = HotwireTabBarController()

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        configureTabBarAppearance()
        window?.rootViewController = tabBarController
        tabBarController.load(HotwireTab.all)
        // Hidden until the first page asks for it (TabBarComponent).
        TabBarComponent.hideWhileLoading(tabBarController)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(resetNavigation(_:)),
            name: .litLoopSessionChanged,
            object: nil
        )

        if let userActivity = connectionOptions.userActivities.first,
           userActivity.activityType == NSUserActivityTypeBrowsingWeb,
           let url = userActivity.webpageURL {
            handleIncomingURL(url)
        } else if let urlContext = connectionOptions.urlContexts.first {
            if !handleSocialLoginURL(urlContext.url) {
                handleIncomingURL(urlContext.url)
            }
        } else if let path = initialPathFromLaunchArguments() {
            let url = (path.hasPrefix("http://") || path.hasPrefix("https://"))
                ? (URL(string: path) ?? baseURL)
                : (URL(string: "litloop://" + path) ?? baseURL)
            handleIncomingURL(url)
        }
    }

    // Allows automated screenshots to open a route without the system's
    // "Open in LitLoop?" confirmation, e.g.:
    //   xcrun simctl launch <udid> et.netale.litloop -initialPath /book_clubs/1
    private func initialPathFromLaunchArguments() -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-initialPath"),
              arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        NotificationCenter.default.removeObserver(self, name: .litLoopSessionChanged, object: nil)
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        guard userActivity.activityType == NSUserActivityTypeBrowsingWeb,
              let url = userActivity.webpageURL else { return }
        handleIncomingURL(url)
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        guard let url = URLContexts.first?.url else { return }
        if GIDSignIn.sharedInstance.handle(url) { return }
        if handleSocialLoginURL(url) { return }
        handleIncomingURL(url)
    }

    // Social logins (https://core.telegram.org/bots/telegram-login#native-sdks,
    // https://developers.line.biz/en/docs/line-login-sdks/ios-sdk/): the web
    // buttons trigger litloop://telegram-login / litloop://line-login /
    // litloop://google-login, which the WebView hands to the system and back into
    // this app; the SDKs then take over. (Google blocks OAuth inside WebViews, so
    // Google Sign-In has to go through its SDK too.)
    private func handleSocialLoginURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "litloop" else { return false }

        switch url.host?.lowercased() {
        case "telegram-login":
            handleTelegramLoginURL(url)
            return true
        case "line-login":
            startLineLogin()
            return true
        case "google-login":
            let nonce = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "nonce" })?.value
            startGoogleLogin(nonce: nonce)
            return true
        default:
            return false
        }
    }

    private func handleTelegramLoginURL(_ url: URL) -> Bool {
        if url.query?.contains("code=") == true {
            TelegramLogin.handle(url)
            return true
        }

        TelegramLogin.login { [weak self] result in
            switch result {
            case .success(let loginData):
                self?.routeTelegramSignIn(idToken: loginData.idToken)
            case .failure(let error):
                NSLog("TelegramLogin failed: \(error.localizedDescription)")
            }
        }
        return true
    }

    private func startLineLogin() {
        let channelId = Bundle.main.object(forInfoDictionaryKey: "LineChannelID") as? String ?? ""
        guard !channelId.isEmpty else {
            NSLog("LineLogin: LineChannelID is not configured")
            return
        }

        DispatchQueue.main.async {
            LoginManager.shared.login(permissions: [.profile], in: self.window?.rootViewController) { [weak self] result in
                switch result {
                case .success(let loginResult):
                    self?.routeLineSignIn(accessToken: loginResult.accessToken.value)
                case .failure(let error):
                    NSLog("LineLogin failed: \(error.localizedDescription)")
                }
            }
        }
    }

    // GIDClientID / GIDServerClientID come from Info.plist. The nonce comes from
    // the login page (litloop://google-login?nonce=…); Google puts it in the
    // id_token so the server can tie the token to this session.
    private func startGoogleLogin(nonce: String?) {
        let clientId = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String ?? ""
        guard !clientId.isEmpty else {
            NSLog("GoogleLogin: GIDClientID is not configured")
            return
        }
        guard let nonce, !nonce.isEmpty else {
            NSLog("GoogleLogin: missing sign-in nonce")
            return
        }

        DispatchQueue.main.async {
            guard let presenter = self.topViewController() else { return }
            GIDSignIn.sharedInstance.signIn(
                withPresenting: presenter,
                hint: nil,
                additionalScopes: nil,
                nonce: nonce
            ) { [weak self] result, error in
                if let idToken = result?.user.idToken?.tokenString {
                    self?.routeNativeSignIn(path: "google_login/oidc", query: "id_token", token: idToken)
                } else if let error, (error as NSError).code == GIDSignInError.canceled.rawValue {
                    return
                } else {
                    NSLog("GoogleLogin failed: \(error?.localizedDescription ?? "no ID token")")
                    // The endpoint answers a request without a token by redirecting
                    // to the sign-in page with its (translated) failure message.
                    self?.routeNativeSignIn(path: "google_login/oidc", query: "error", token: "sdk")
                }
            }
        }
    }

    private func topViewController() -> UIViewController? {
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }

    private func routeTelegramSignIn(idToken: String) {
        routeNativeSignIn(path: "telegram_login/oidc", query: "id_token", token: idToken)
    }

    private func routeLineSignIn(accessToken: String) {
        routeNativeSignIn(path: "line_login/native", query: "access_token", token: accessToken)
    }

    // Complete the sign-in inside the app's own WebView, so the session cookie
    // lands in the app. The server verifies the token with the provider.
    private func routeNativeSignIn(path: String, query: String, token: String) {
        var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: query, value: token)]

        DispatchQueue.main.async {
            guard let url = components.url else { return }
            self.tabBarController.activeNavigator.route(url)
        }
    }

    private func handleIncomingURL(_ url: URL) {
        let webURL: URL
        if url.scheme?.lowercased() == "litloop" {
            let incomingComponents = URLComponents(url: url, resolvingAgainstBaseURL: false)!
            let host = incomingComponents.percentEncodedHost ?? ""
            let path = incomingComponents.percentEncodedPath
            let fullPath = (host + path).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: true)!
            components.percentEncodedPath = "/" + fullPath
            components.percentEncodedQuery = incomingComponents.percentEncodedQuery
            components.percentEncodedFragment = incomingComponents.percentEncodedFragment
            webURL = components.url ?? baseURL
        } else if url.scheme?.lowercased() == "https" || url.scheme?.lowercased() == "http" {
            webURL = url
        } else {
            return
        }

        tabBarController.selectedIndex = tabIndex(for: webURL)
        tabBarController.activeNavigator.route(webURL)
    }

    private func tabIndex(for url: URL) -> Int {
        let path = url.path.lowercased()
        if path.hasPrefix("/library") || path.hasPrefix("/books") {
            return 1
        } else if path.hasPrefix("/book_clubs") {
            return 2
        } else if path.hasPrefix("/profile") || path.hasPrefix("/users") {
            return 3
        } else {
            return 0
        }
    }

    // After a sign-in or sign-out every tab still holds pages from before it,
    // behind Back buttons (the sign-in page, or the signed-out profile).
    // Rebuild each tab from its start location, then show the page the change
    // landed on in the tab that owns it.
    @objc private func resetNavigation(_ notification: Notification) {
        // Only pages on this site; the message can come from web content.
        let landing = (notification.object as? URL).flatMap { isOnThisSite($0) ? $0 : nil }
        let tabs = HotwireTab.all
        let targetIndex = landing.map(tabIndex(for:)) ?? tabBarController.selectedIndex

        let rebuild = { [weak self] in
            guard let self else { return }
            self.tabBarController.load(tabs)
            // As at launch: hidden until the new pages ask for it.
            TabBarComponent.hideWhileLoading(self.tabBarController)
            self.tabBarController.selectedIndex = targetIndex
            if let landing, tabs.indices.contains(targetIndex),
               !self.isSamePage(landing, tabs[targetIndex].url) {
                self.tabBarController.activeNavigator.route(landing)
            }
        }

        // A modal sits above the tabs (e.g. Edit Profile, where the account
        // can be deleted); rebuilding them wouldn't close it.
        if tabBarController.presentedViewController != nil {
            tabBarController.dismiss(animated: false, completion: rebuild)
        } else {
            rebuild()
        }
    }

    private func isOnThisSite(_ url: URL) -> Bool {
        url.scheme == baseURL.scheme && url.host == baseURL.host && url.port == baseURL.port
    }

    // By path alone, matching tabIndex(for:): the server adds ?locale=xx
    // outside English, and a tab's start page reloaded as itself beats a
    // second copy behind a Back button. (Like every tab at launch, it then
    // shows the default language.)
    private func isSamePage(_ a: URL, _ b: URL) -> Bool {
        func trimmedPath(_ url: URL) -> String {
            url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        }
        return trimmedPath(a) == trimmedPath(b)
    }

    private func configureTabBarAppearance() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        tabBarController.tabBar.standardAppearance = appearance
        tabBarController.tabBar.scrollEdgeAppearance = appearance
        // An opaque appearance alone still lays pages out under the bar, which hides
        // fixed-bottom web elements (e.g. dialog button rows). Stop the WebView above it.
        tabBarController.tabBar.isTranslucent = false
    }
}
