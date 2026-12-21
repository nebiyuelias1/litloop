//
//  AppDelegate.swift
//  LitLoop
//
//  Created by Nebiyu Talefe on 2026/6/27.
//

import HotwireNative
import LineSDK
import Sentry
import TelegramLogin
import UIKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Better Stack error tracking, via the Sentry SDK. First, so launch crashes are caught too.
        SentrySDK.start { options in
            options.dsn = "https://xxCBuW5pehwfthpcp6y3Vpp1@s2912181.us-west-2a.betterstackdata.com/2912181"
            #if DEBUG
            options.environment = "development"
            #else
            options.environment = "production"
            #endif
        }

        // Tells the server which native features this build supports, so it only
        // shows buttons this build can handle (e.g. Google sign-in). Keep in sync
        // with NATIVE_GOOGLE_SIGN_IN_MARKER in the Rails ApplicationController.
        Hotwire.config.applicationUserAgentPrefix = "LitLoop google-sign-in;"

        // Before any web view loads, so the user agent lists them.
        Hotwire.registerBridgeComponents([
            TabBarComponent.self,
            NavigationBarComponent.self,
            SessionComponent.self,
            ShareComponent.self
        ])
        // Hotwire's defaults, after ours.
        Hotwire.registerRouteDecisionHandlers([
            SessionChangedRouteDecisionHandler(),
            InlineUriRouteDecisionHandler(),
            AppNavigationRouteDecisionHandler(),
            MapsRouteDecisionHandler(),
            SafariViewControllerRouteDecisionHandler(),
            SystemNavigationRouteDecisionHandler()
        ])

        Hotwire.loadPathConfiguration(from: [
            .server(baseURL.appending(path: "configurations/ios_v1.json"))
        ])

        // Telegram Login SDK (https://core.telegram.org/bots/telegram-login#native-sdks).
        // The client id is the bot's numeric id (the TELEGRAM_BOT_TOKEN prefix,
        // matching the Rails side), read from Info.plist `TelegramLoginClientID`.
        let clientId = Bundle.main.object(forInfoDictionaryKey: "TelegramLoginClientID") as? String ?? ""
        if !clientId.isEmpty {
            TelegramLogin.configure(
                clientId: clientId,
                redirectUri: "litloop://telegram-login",
                scopes: ["profile"]
            )
        }

        // LINE Login SDK (https://developers.line.biz/en/docs/line-login-sdks/ios-sdk/).
        // The channel id matches the Rails LINE_CHANNEL_ID, from Info.plist.
        let lineChannelId = Bundle.main.object(forInfoDictionaryKey: "LineChannelID") as? String ?? ""
        if !lineChannelId.isEmpty {
            LoginManager.shared.setup(channelID: lineChannelId, universalLinkURL: nil)
        }

        return true
    }

    // MARK: UISceneSession Lifecycle

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // Called when a new scene session is being created.
        // Use this method to select a configuration to create the new scene with.
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
        // Called when the user discards a scene session.
        // If any sessions were discarded while the application was not running, this will be called shortly after application:didFinishLaunchingWithOptions.
        // Use this method to release any resources that were specific to the discarded scenes, as they will not return.
    }


}

