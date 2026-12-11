import UIKit
import UserNotifications
import BackgroundTasks

/// UIKit bridge for APNs token callbacks and notification presentation.
/// Wired via `UIApplicationDelegateAdaptor` on `SadieMarieApp`.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().setNotificationCategories([])
        SessionKeepAlive.registerBackgroundTask()
        Self.applyLightTabBarAppearance()
        Self.applyLaunchWindowBackground()
        // Ask Apple for a token on every launch so rotations are never missed,
        // even before Clerk finishes hydrating the cached session.
        application.registerForRemoteNotifications()
        return true
    }

    /// Launch screens cannot read asset-catalog colors (they fall back to
    /// white). Paint every window with the logo cream so the handoff matches.
    private static func applyLaunchWindowBackground() {
        let cream = UIColor(red: 244 / 255, green: 243 / 255, blue: 239 / 255, alpha: 1)
        UIWindow.appearance().backgroundColor = cream
    }

    /// Keep the floating tab bar in light mode without a reserved
    /// opaque strip under the pill (that gap made every tab look truncated).
    private static func applyLightTabBarAppearance() {
        let stone900 = UIColor(red: 28 / 255, green: 25 / 255, blue: 23 / 255, alpha: 1)
        let stone500 = UIColor(red: 120 / 255, green: 113 / 255, blue: 108 / 255, alpha: 1)

        let appearance = UITabBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.backgroundColor = .clear
        appearance.shadowColor = .clear

        let itemAppearances = [
            appearance.stackedLayoutAppearance,
            appearance.inlineLayoutAppearance,
            appearance.compactInlineLayoutAppearance,
        ]
        for item in itemAppearances {
            item.normal.iconColor = stone500
            item.normal.titleTextAttributes = [.foregroundColor: stone500]
            item.selected.iconColor = stone900
            item.selected.titleTextAttributes = [.foregroundColor: stone900]
        }

        let tabBar = UITabBar.appearance()
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
        tabBar.overrideUserInterfaceStyle = .light
        tabBar.isTranslucent = true
        tabBar.tintColor = stone900
        tabBar.unselectedItemTintColor = stone500
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        Task { @MainActor in
            await PushRegistration.shared.didReceiveDeviceToken(deviceToken)
        }
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        Task { @MainActor in
            PushRegistration.shared.didFailToRegister(error: error)
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // A banner iOS is reviving after a swipe is already seconds old.
        // A push that just arrived is not. Refuse the old one.
        if Date().timeIntervalSince(notification.date) > 15 {
            center.removeDeliveredNotifications(
                withIdentifiers: [notification.request.identifier]
            )
            return []
        }
        // Drop every older delivered alert before this banner appears.
        // Otherwise iOS keeps them in one stack and reveals the next
        // one as soon as this banner is swiped away.
        await Self.dropQueuedNotifications(in: center, except: notification.request.identifier)
        let userInfo = notification.request.content.userInfo
        await MainActor.run {
            PushRegistration.shared.handleIncomingBookingPush(userInfo: userInfo)
        }
        return [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        if response.actionIdentifier == UNNotificationDismissActionIdentifier {
            // Remove this alert and anything older still in the stack.
            // A newer alert that arrived after it is left alone.
            let cutoff = response.notification.date
            let dismissedId = response.notification.request.identifier
            let delivered = await center.deliveredNotifications()
            let stale = delivered.filter {
                $0.request.identifier == dismissedId || $0.date <= cutoff
            }.map(\.request.identifier)
            if !stale.isEmpty {
                center.removeDeliveredNotifications(withIdentifiers: stale)
            }
            return
        }

        let userInfo = response.notification.request.content.userInfo
        await MainActor.run {
            PushRegistration.shared.handleNotificationTap(userInfo: userInfo)
        }
    }

    /// Remove every delivered alert except the one about to be shown.
    private static func dropQueuedNotifications(
        in center: UNUserNotificationCenter,
        except identifier: String
    ) async {
        let delivered = await center.deliveredNotifications()
        let staleDelivered = delivered.map(\.request.identifier).filter { $0 != identifier }
        if !staleDelivered.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: staleDelivered)
        }
    }

    /// Silent wake, when a push asks for one. Also refreshes the Clerk session.
    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        Task { @MainActor in
            await SessionKeepAlive.run()
            if AdminPushPayload.isConfirmedBookingPush(userInfo)
                || AdminPushPayload.isConsentSignedPush(userInfo) {
                PushRegistration.shared.handleIncomingBookingPush(userInfo: userInfo)
                completionHandler(.newData)
            } else {
                completionHandler(.noData)
            }
        }
    }
}
