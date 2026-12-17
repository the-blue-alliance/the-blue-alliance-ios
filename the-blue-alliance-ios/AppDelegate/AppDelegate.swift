import FirebaseAnalytics
import FirebaseAppCheck
import FirebaseCore
import FirebaseCrashlytics
import FirebaseInstallations
import FirebaseMessaging
import MyTBAKit
import TBAAPI
import TBAAuth
import TBAUtils
import UIKit
import UserNotifications

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    // MARK: - Owned services

    private let reporter = FirebaseReporter()
    let favoritesStore = FavoritesStore()
    let subscriptionsStore = SubscriptionsStore()
    let urlOpener: any URLOpener = UIApplication.shared
    let idTokenProvider = FirebaseIDTokenProvider()

    let appSettings = AppSettings()

    lazy var api = TBAAPI(apiKey: Secrets().tbaAPIKey, cachePolicy: appSettings.cachePolicy.current)

    lazy var messaging: Messaging = .messaging()
    lazy var myTBAStores: MyTBAStores = MyTBAStores(
        favorites: favoritesStore,
        subscriptions: subscriptionsStore
    )
    lazy var myTBA: any MyTBAProtocol = MyTBA(
        uuid: UIDevice.current.identifierForVendor!.uuidString,
        deviceName: UIDevice.current.name,
        fidProvider: FirebaseFIDProvider(),
        idTokenProvider: idTokenProvider,
        appCheckTokenProvider: FirebaseAppCheckTokenProvider()
    )
    lazy var pushService: PushService = PushService(
        reporter: reporter,
        authService: authService,
        myTBA: myTBA,
        registrar: self
    )
    lazy var pushNotificationRouter: PushNotificationRouter = PushNotificationRouter(
        dependencies: dependencies
    )
    lazy var statusService: any StatusServiceProtocol = StatusService(
        reporter: reporter,
        api: api
    )
    lazy var authService: any AuthServiceProtocol = AuthService(reporter: reporter)
    lazy var myTBASession = MyTBASessionService(
        authService: authService,
        myTBA: myTBA,
        myTBAStores: myTBAStores,
        pushService: pushService,
        reporter: reporter
    )

    lazy var dependencies = Dependencies(
        api: api,
        appSettings: appSettings,
        authService: authService,
        myTBA: myTBA,
        myTBAStores: myTBAStores,
        myTBASession: myTBASession,
        reporter: reporter,
        statusService: statusService,
        urlOpener: urlOpener
    )

    // MARK: - AppServicesProviding state

    var pendingAlerts: [PendingAlert] = []

    private var statusObservation: Task<Void, Never>?

    // MARK: - Push registration callback

    // Holds the completion passed to `registerForRemoteNotifications` until
    // APNS calls back into one of our `application(_:didRegister...)` methods.
    var registerForRemoteNotificationsCompletion: (((any Error)?) -> ())?

    // MARK: - UIApplicationDelegate

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        LegacyCoreDataCleanup.run()
        appSettings.featureFlags.pruneRetiredFlags()
        Self.setupAppearance()

        configureFirebase()
        configurePushNotifications()
        configureAuth()
        configureStatusService()

        return true
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: any Error
    ) {
        registerForRemoteNotificationsCompletion?(error)
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        pushService.didReceiveAPNSToken()
        registerForRemoteNotificationsCompletion?(nil)
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        guard
            let payload = PushNotificationPayload.parse(userInfo),
            case .silentRefresh(let kind) = payload
        else {
            completionHandler(.noData)
            return
        }
        Task {
            await pushNotificationRouter.performSilentRefresh(kind)
            completionHandler(.newData)
        }
    }

}

// MARK: - Launch setup

private extension AppDelegate {

    func configureFirebase() {
        #if targetEnvironment(simulator)
            AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
            AppCheck.setAppCheckProviderFactory(AppAttestProviderFactory())
        #endif
        FirebaseApp.configure()
        #if DEBUG
            Analytics.setAnalyticsCollectionEnabled(false)
            Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(false)
        #else
            Analytics.setAnalyticsCollectionEnabled(appSettings.firebaseCollection.analyticsEnabled)
            Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(
                appSettings.firebaseCollection.crashlyticsEnabled
            )
        #endif
    }

    func configurePushNotifications() {
        messaging.delegate = pushService
        UNUserNotificationCenter.current().delegate = pushService
        pushService.router = pushNotificationRouter
        // Best-effort registration; failures will surface later.
        pushService.registerForRemoteNotifications(nil)
    }

    func configureAuth() {
        // Coarse-grained auth state — fires on sign-in / sign-out only.
        // The actual ID token is fetched per-request via `FirebaseIDTokenProvider`,
        // so we no longer listen for (or care about) token refreshes here.
        authService.start()
        myTBASession.start()
        Task { await myTBASession.restorePreviousSignIn() }
    }

    func configureStatusService() {
        statusService.start()

        let statusService = statusService
        statusObservation = Task { [weak self] in
            var wasDatafeedDown = false
            for await status in Observations({ statusService.status }) {
                guard let self else { return }
                if !Self.isAppVersionSupported(minimumAppVersion: status.minAppVersion) {
                    showAlert(.minVersion(currentAppVersion: status.latestAppVersion))
                }
                if status.isDatafeedDown, !wasDatafeedDown {
                    showAlert(.fmsStatus(isDatafeedDown: true))
                }
                wasDatafeedDown = status.isDatafeedDown
            }
        }
    }

}

// MARK: - Minimum app version

extension AppDelegate {

    static func isAppVersionSupported(minimumAppVersion: Int) -> Bool {
        if ProcessInfo.processInfo.arguments.contains("-testUnsupportedVersion") {
            return true
        }
        return Bundle.main.buildVersionNumber >= minimumAppVersion
    }

}

// MARK: - AppServicesProviding

extension AppDelegate: AppServicesProviding {}

private extension AppDelegate {

    func showAlert(_ alert: PendingAlert) {
        let presenter = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.delegate as? any SceneAlertPresenting }
            .first
        if let presenter {
            presenter.present(alert)
        } else {
            pendingAlerts.append(alert)
        }
    }

}

// MARK: - Remote notification registration

extension AppDelegate: RemoteNotificationRegistering {

    func registerForRemoteNotifications(completion: (((any Error)?) -> Void)?) {
        registerForRemoteNotificationsCompletion = completion
        UIApplication.shared.registerForRemoteNotifications()
    }

}

// MARK: - FIDProvider

private final class FirebaseFIDProvider: FIDProvider {

    func fid() async throws -> String {
        try await Installations.installations().installationID()
    }

}

// MARK: - AppCheckTokenProvider

private final class FirebaseAppCheckTokenProvider: AppCheckTokenProvider {

    func appCheckToken() async throws -> String {
        try await AppCheck.appCheck().limitedUseToken().token
    }

}

// MARK: - IDTokenProvider

// TBAAuth vends the token; MyTBAKit declares the protocol. Neither should know
// about the other, so the app is where they meet.
extension FirebaseIDTokenProvider: @retroactive IDTokenProvider {}

// MARK: - Appearance

extension AppDelegate {

    static func setupAppearance() {
        let navigationBarAppearance = UINavigationBarAppearance()
        navigationBarAppearance.configureWithTransparentBackground()
        navigationBarAppearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        navigationBarAppearance.subtitleTextAttributes = [
            .foregroundColor: UIColor.white.withAlphaComponent(0.85)
        ]

        UINavigationBar.appearance().standardAppearance = navigationBarAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navigationBarAppearance
        UINavigationBar.appearance().tintColor = UIColor.white

        let tabBarAppearance = UITabBarAppearance()
        tabBarAppearance.selectionIndicatorTintColor = UIColor.tabBarTintColor

        UITabBar.appearance().standardAppearance = tabBarAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabBarAppearance
        UITabBar.appearance().tintColor = UIColor.tabBarTintColor
    }

}

// MARK: - Reporter

private class FirebaseReporter: Reporter {

    func record(_ error: any Error) {
        #if DEBUG
            print(error)
        #else
            Crashlytics.crashlytics().record(error: error)
        #endif
    }

    func log(_ message: String) {
        #if DEBUG
            print(message)
        #else
            Crashlytics.crashlytics().log(message)
        #endif
    }

}
