import FirebaseAnalytics
import FirebaseCrashlytics
import TBAAPI
import TBAAuth
import UIKit
import TBAUtils

private enum SettingsSection: Int, CaseIterable {
    case info
    case networking
    case icons
    case privacy
    case account
    case experimental
    case debug
}

private enum InfoRow: String, CaseIterable {
    case website = "https://www.thebluealliance.com"
    case github = "https://github.com/the-blue-alliance/the-blue-alliance-ios"
    case testFlight = "https://testflight.apple.com/join/gz7RmdS7"
}

private enum NetworkingRow: Int, CaseIterable {
    case cachePolicy
    case deleteNetworkCache
}
/// A selectable app icon, backed by the `CFBundleIcons` entries the asset catalog
/// compiler generates from `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`.
private struct AppIconOption {
    /// The name passed to `setAlternateIconName`. `nil` represents the primary icon.
    let alternateName: String?
    let displayName: String
    let imageName: String
}

private enum PrivacyRow: Int, CaseIterable {
    case policy
    case analytics
    case crashlytics
}

private enum AccountRow: Int, CaseIterable {
    case delete
}

private enum DebugRow: Int, CaseIterable {
    case troubleshootNotifications
}

private extension TBAAPI.CachePolicy {
    var displayName: String {
        switch self {
        case .default: return "Default"
        case .bypass: return "Bypass Cache"
        }
    }
}

class SettingsViewController: TBATableViewController {

    private let pushService: any PushServiceProtocol

    private var isDeletingAccount = false {
        didSet {
            setNeedsUpdateProperties()
        }
    }

    // MARK: - Init

    init(
        pushService: any PushServiceProtocol,
        dependencies: Dependencies
    ) {
        self.pushService = pushService

        super.init(style: .grouped, dependencies: dependencies)

        title = RootType.settings.title
        tabBarItem.image = RootType.settings.icon

        hidesBottomBarWhenPushed = false
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        tableView.registerReusableCell(IconTableViewCell.self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        dependencies.reporter.log("Settings")
    }

    override func updateProperties() {
        super.updateProperties()

        // Reading these here reloads the table when either one changes.
        _ = (isSignedIn, isMissingNotifications)
        view.isUserInteractionEnabled = !isDeletingAccount
        visibleSections = makeVisibleSections()
        tableView.reloadData()
    }

    private var isSignedIn: Bool { dependencies.authService.isSignedIn }
    private var isMissingNotifications: Bool { dependencies.myTBASession.isMissingNotifications }

    // MARK: - Table View Data Source

    /// Sections in display order. The icon picker is dropped when the system can't switch
    /// icons, or when no alternates ship, so we never render a section that can't do anything.
    private lazy var visibleSections = makeVisibleSections()

    private func makeVisibleSections() -> [SettingsSection] {
        let canSwitchIcons =
            UIApplication.shared.supportsAlternateIcons && !alternateAppIconNames.isEmpty
        return SettingsSection.allCases.filter { section in
            switch section {
            case .icons: return canSwitchIcons
            case .account: return isSignedIn
            case .experimental:
                return Self.showsExperimentalFeatures && !FeatureFlag.all.isEmpty
            default: return true
            }
        }
    }

    // Nothing behind a flag is ready for testers yet.
    private static var showsExperimentalFeatures: Bool {
        #if DEBUG && targetEnvironment(simulator)
            return true
        #else
            return false
        #endif
    }

    private func section(at index: Int) -> SettingsSection? {
        guard visibleSections.indices.contains(index) else {
            return nil
        }
        return visibleSections[index]
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        return visibleSections.count
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        guard let section = self.section(at: section) else {
            return 0
        }

        switch section {
        case .info:
            return InfoRow.allCases.count
        case .networking:
            return NetworkingRow.allCases.count
        case .icons:
            return appIconOptions.count
        case .privacy:
            return PrivacyRow.allCases.count
        case .account:
            return AccountRow.allCases.count
        case .experimental:
            return FeatureFlag.all.count
        case .debug:
            return isSignedIn ? DebugRow.allCases.count : 0
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int)
        -> String?
    {
        guard let section = self.section(at: section) else {
            return nil
        }

        switch section {
        case .info:
            return "Info"
        case .networking:
            return "Networking"
        case .icons:
            return "App Icon"
        case .privacy:
            return "Privacy"
        case .account:
            return "Account"
        case .experimental:
            return "Experimental"
        case .debug:
            return isSignedIn ? "Debug" : nil
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int)
        -> String?
    {
        switch self.section(at: section) {
        case .privacy:
            return
                "Analytics helps us understand how the app is used. Crash reports help us find and fix bugs. Both are sent to Firebase."
        case .experimental:
            return "Early looks at features still in progress."
        case .debug:
            return "The Blue Alliance for iOS - \(Bundle.main.displayVersionString)"
        default:
            return nil
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath)
        -> UITableViewCell
    {
        guard let section = self.section(at: indexPath.section) else {
            fatalError("This section does not exist")
        }

        switch section {
        case .info:
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)

            let infoRow = InfoRow.allCases[indexPath.row]
            let titleString: String = {
                switch infoRow {
                case .website:
                    return "The Blue Alliance website"
                case .github:
                    return "The Blue Alliance for iOS is open source"
                case .testFlight:
                    return "Join The Blue Alliance TestFlight"
                }
            }()

            cell.accessoryType = .disclosureIndicator
            cell.textLabel?.text = titleString

            return cell
        case .networking:
            let networkingRow = NetworkingRow.allCases[indexPath.row]
            switch networkingRow {
            case .cachePolicy:
                let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
                cell.textLabel?.text = "Cache Policy"
                cell.detailTextLabel?.text =
                    dependencies.appSettings.cachePolicy.current.displayName
                cell.accessoryType = .disclosureIndicator
                return cell
            case .deleteNetworkCache:
                let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
                cell.textLabel?.text = "Delete network cache"
                cell.accessoryType = .disclosureIndicator
                return cell
            }
        case .icons:
            let cell = tableView.dequeueReusableCell(indexPath: indexPath) as IconTableViewCell
            let option = appIconOptions[indexPath.row]

            cell.viewModel = IconCellViewModel(
                name: option.displayName,
                imageName: option.imageName
            )
            cell.accessoryType = isCurrentAppIcon(option.alternateName) ? .checkmark : .none

            return cell
        case .privacy:
            let privacyRow = PrivacyRow.allCases[indexPath.row]
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            let toggle = UISwitch()
            switch privacyRow {
            case .policy:
                cell.textLabel?.text = "Privacy Policy"
                cell.accessoryType = .disclosureIndicator
                return cell
            case .analytics:
                cell.textLabel?.text = "Share Analytics"
                toggle.isOn = dependencies.appSettings.firebaseCollection.analyticsEnabled
                toggle.addAction(
                    UIAction { [weak self] action in
                        guard let toggle = action.sender as? UISwitch else { return }
                        self?.analyticsToggleChanged(toggle)
                    },
                    for: .valueChanged
                )
            case .crashlytics:
                cell.textLabel?.text = "Share Crash Reports"
                toggle.isOn = dependencies.appSettings.firebaseCollection.crashlyticsEnabled
                toggle.addAction(
                    UIAction { [weak self] action in
                        guard let toggle = action.sender as? UISwitch else { return }
                        self?.crashlyticsToggleChanged(toggle)
                    },
                    for: .valueChanged
                )
            }
            cell.accessoryView = toggle
            cell.selectionStyle = .none
            return cell
        case .account:
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            switch AccountRow.allCases[indexPath.row] {
            case .delete:
                cell.textLabel?.text = "Delete Account"
                cell.textLabel?.textColor = .systemRed
                if isDeletingAccount {
                    let activityIndicator = UIActivityIndicatorView(style: .medium)
                    activityIndicator.startAnimating()
                    cell.accessoryView = activityIndicator
                }
            }
            return cell
        case .experimental:
            let flag = FeatureFlag.all[indexPath.row]
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            let toggle = UISwitch()
            cell.textLabel?.text = flag.title
            toggle.isOn = dependencies.appSettings.featureFlags.isEnabled(flag)
            toggle.addAction(
                UIAction { [weak self] action in
                    guard let toggle = action.sender as? UISwitch else { return }
                    self?.experimentalToggleChanged(toggle, flag: flag)
                },
                for: .valueChanged
            )
            cell.accessoryView = toggle
            cell.selectionStyle = .none
            return cell
        case .debug:
            let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)

            let debugRow = DebugRow.allCases[indexPath.row]
            let titleString: String = {
                switch debugRow {
                case .troubleshootNotifications:
                    return "Troubleshoot notifications"
                }
            }()

            cell.accessoryType = .disclosureIndicator
            cell.textLabel?.text = titleString
            if isMissingNotifications,
                let badge = UIImage(systemName: "exclamationmark.circle.fill")
            {
                cell.detailTextLabel?.attributedText = NSAttributedString(
                    attachment: NSTextAttachment(image: badge.withTintColor(.systemRed))
                )
                cell.detailTextLabel?.accessibilityLabel = "Notifications are off"
            }
            return cell
        }
    }

    // MARK: - Table View Delegate

    override func tableView(
        _ tableView: UITableView,
        willDisplayHeaderView view: UIView,
        forSection section: Int
    ) {
        // Override so we don't get colored headers
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)

        guard let section = self.section(at: indexPath.section) else {
            fatalError("This section does not exist")
        }

        switch section {
        case .info:
            let infoRow = InfoRow.allCases[indexPath.row]
            if let url = URL(string: infoRow.rawValue) {
                openURL(url: url)
            }
        case .networking:
            let networkingRow = NetworkingRow.allCases[indexPath.row]
            switch networkingRow {
            case .cachePolicy:
                showCachePolicyPicker(from: indexPath)
            case .deleteNetworkCache:
                showDeleteNetworkCache()
            }
        case .icons:
            setAppIcon(appIconOptions[indexPath.row].alternateName)
        case .privacy:
            let privacyRow = PrivacyRow.allCases[indexPath.row]
            switch privacyRow {
            case .policy:
                if let url = URL(string: "https://www.thebluealliance.com/privacy") {
                    openURL(url: url)
                }
            case .analytics, .crashlytics:
                break
            }
        case .account:
            switch AccountRow.allCases[indexPath.row] {
            case .delete:
                confirmDeleteAccount()
            }
        case .experimental:
            break
        case .debug:
            let debugRow = DebugRow.allCases[indexPath.row]
            switch debugRow {
            case .troubleshootNotifications:
                pushTroubleshootNotifications()
            }
        }
    }

    // MARK: - Private Methods

    // MARK: - Info Methods

    private func openURL(url: URL) {
        if urlOpener.canOpenURL(url) {
            urlOpener.open(url)
        }
    }

    // MARK: - Icons Methods

    /// Check if the current app icon is the same as the passed app icon name.
    ///
    /// Used to show which app icon we currently have set.
    private func isCurrentAppIcon(_ icon: String?) -> Bool {
        return icon == UIApplication.shared.alternateIconName
    }

    private var primaryAppIconName: String? {
        guard let iconsDictionary = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any],
            let primaryIconsDictionary = iconsDictionary["CFBundlePrimaryIcon"] as? [String: Any]
        else { return nil }
        return primaryIconsDictionary["CFBundleIconName"] as? String
    }

    /// The names of every alternate icon, as passed to `setAlternateIconName`, in the order
    /// they're listed in `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`.
    private lazy var alternateAppIconNames: [String] = {
        guard let iconsDictionary = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any],
            let alternateIconsDictionary = iconsDictionary["CFBundleAlternateIcons"]
                as? [String: Any]
        else { return [] }
        // `CFBundleAlternateIcons` is a dictionary, so the build setting's order is lost there.
        // Info.plist carries the setting through verbatim to recover it.
        let order =
            (Bundle.main.infoDictionary?["TBAAlternateAppIconOrder"] as? String)?
            .split(separator: " ").map(String.init) ?? []
        let unordered = alternateIconsDictionary.keys.filter { !order.contains($0) }.sorted()
        return order.filter { alternateIconsDictionary[$0] != nil } + unordered
    }()

    /// The primary icon followed by every alternate icon.
    private lazy var appIconOptions: [AppIconOption] = {
        let primary = AppIconOption(
            alternateName: nil,
            displayName: "The Blue Alliance",
            imageName: Self.previewImageName(for: primaryAppIconName ?? "AppIcon")
        )
        let alternates =
            alternateAppIconNames
            .map {
                AppIconOption(
                    alternateName: $0,
                    displayName: Self.displayName(for: $0),
                    imageName: Self.previewImageName(for: $0)
                )
            }
        return [primary] + alternates
    }()

    /// Icon Composer `.icon` files are compiled into a form that `UIImage(named:)` cannot load —
    /// asking for the icon's own name throws rather than returning `nil`. Each icon therefore
    /// ships a matching `<name>Preview` image set, rendered from the icon itself, for display here.
    private static func previewImageName(for iconName: String) -> String {
        return "\(iconName)Preview"
    }

    /// Turns an icon key like `ZachOrr` into a readable `Zach Orr`.
    private static func displayName(for iconName: String) -> String {
        return
            iconName
            .replacingOccurrences(
                of: "([a-z0-9])([A-Z])",
                with: "$1 $2",
                options: .regularExpression
            )
    }

    // `nil` is the primary icon. Reload after either outcome: a failed change leaves the
    // system's icon unchanged and the row has to show that.
    private func setAppIcon(_ alternateName: String?) {
        guard UIApplication.shared.supportsAlternateIcons,
            UIApplication.shared.alternateIconName != alternateName
        else {
            return
        }
        Task {
            do {
                try await UIApplication.shared.setAlternateIconName(alternateName)
            } catch {
                dependencies.reporter.record(error)
            }
            tableView.reloadData()
        }
    }

    // MARK: - Networking Methods

    private func showCachePolicyPicker(from indexPath: IndexPath) {
        let alertController = UIAlertController(
            title: "Cache Policy",
            message: nil,
            preferredStyle: .actionSheet
        )

        for policy in TBAAPI.CachePolicy.allCases {
            let action = UIAlertAction(title: policy.displayName, style: .default) { _ in
                self.dependencies.appSettings.cachePolicy.current = policy
                Task { await self.api.setCachePolicy(policy) }
                self.tableView.reloadRows(at: [indexPath], with: .none)
            }
            if dependencies.appSettings.cachePolicy.current == policy {
                action.setValue(true, forKey: "checked")
            }
            alertController.addAction(action)
        }
        alertController.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))

        if let popover = alertController.popoverPresentationController,
            let cell = tableView.cellForRow(at: indexPath)
        {
            popover.sourceView = cell
            popover.sourceRect = cell.bounds
        }

        present(alertController, animated: true)
    }

    private func showDeleteNetworkCache() {
        let alertController = UIAlertController(
            title: "Delete Network Cache",
            message: "Are you sure you want to delete all the network cache data?",
            preferredStyle: .alert
        )

        let deleteCacheAction = UIAlertAction(title: "Delete", style: .destructive) { _ in
            Task { await self.api.clearCache() }
        }
        let cancelAction = UIAlertAction(title: "Cancel", style: .cancel, handler: nil)

        alertController.addAction(deleteCacheAction)
        alertController.addAction(cancelAction)

        self.present(alertController, animated: true, completion: nil)
    }

    // MARK: - Experimental Methods

    private func experimentalToggleChanged(_ sender: UISwitch, flag: FeatureFlag) {
        dependencies.appSettings.featureFlags.setEnabled(sender.isOn, for: flag)
        guard flag.requiresRelaunch else { return }

        let alert = UIAlertController(
            title: "Relaunch to Apply",
            message: "Quit and reopen The Blue Alliance to see this change.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Okay", style: .default))
        present(alert, animated: true)
    }

    // MARK: - Privacy Methods

    private func analyticsToggleChanged(_ sender: UISwitch) {
        dependencies.appSettings.firebaseCollection.analyticsEnabled = sender.isOn
        Analytics.setAnalyticsCollectionEnabled(sender.isOn)
    }

    private func crashlyticsToggleChanged(_ sender: UISwitch) {
        if sender.isOn {
            applyCrashlyticsEnabled(true)
            return
        }

        let alert = UIAlertController(
            title: "Turn off crash reports?",
            message:
                "If the app crashes, we won't receive a crash log to help us investigate and fix the issue.",
            preferredStyle: .alert
        )
        alert.addAction(
            UIAlertAction(title: "Cancel", style: .cancel) { _ in
                sender.setOn(true, animated: true)
                self.applyCrashlyticsEnabled(true)
            }
        )
        alert.addAction(
            UIAlertAction(title: "Turn Off", style: .destructive) { _ in
                self.applyCrashlyticsEnabled(false)
            }
        )
        present(alert, animated: true)
    }

    private func applyCrashlyticsEnabled(_ enabled: Bool) {
        dependencies.appSettings.firebaseCollection.crashlyticsEnabled = enabled
        Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(enabled)
    }

    // MARK: - Account Methods

    private func confirmDeleteAccount() {
        let alert = UIAlertController(
            title: "Delete Account?",
            message:
                "This deletes your TBA account everywhere, including your myTBA favorites and subscriptions, the devices that get your notifications, and your API keys. You can't undo this.",
            preferredStyle: .alert
        )
        alert.addAction(
            UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
                self?.deleteAccount()
            }
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }

    private func deleteAccount() {
        isDeletingAccount = true
        Task {
            defer { isDeletingAccount = false }
            do {
                try await dependencies.myTBASession.deleteAccount(presenting: self)
                showAccountDeleted()
            } catch AuthError.canceled {
                return
            } catch {
                showDeleteAccountFailed(error)
            }
        }
    }

    private func showAccountDeleted() {
        let alert = UIAlertController(
            title: "Account Deleted",
            message: "Your TBA account has been deleted.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Okay", style: .default))
        present(alert, animated: true)
    }

    private func showDeleteAccountFailed(_ error: any Error) {
        let alert = UIAlertController(
            title: "Unable to Delete Account",
            message:
                "\(error.localizedDescription)\n\nYou can also delete your account on the website.",
            preferredStyle: .alert
        )
        alert.addAction(
            UIAlertAction(title: "Open Website", style: .default) { [weak self] _ in
                if let url = URL(string: "https://www.thebluealliance.com/account/delete") {
                    self?.openURL(url: url)
                }
            }
        )
        alert.addAction(UIAlertAction(title: "Okay", style: .cancel))
        present(alert, animated: true)
    }

    // MARK: - Debug Methods

    private func pushTroubleshootNotifications() {
        let notificationsViewController = NotificationsViewController(
            pushService: pushService,
            dependencies: dependencies
        )
        navigationController?.pushViewController(notificationsViewController, animated: true)
    }

}
