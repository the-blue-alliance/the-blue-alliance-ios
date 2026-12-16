import MyTBAKit
import UIKit
import TBAAuth

class MyTBAPreferenceViewController: TBATableViewController,
    UIAdaptivePresentationControllerDelegate
{

    var subscribableModel: any MyTBASubscribable

    lazy var notificationTypes: [NotificationType] = {
        let subscribableModelClass = type(of: subscribableModel)
        return subscribableModelClass.notificationTypes
    }()

    private(set) var isFavoriteInitially: Bool
    var isFavorite: Bool {
        didSet {
            setNeedsUpdateProperties()
        }
    }

    private(set) var notificationsInitial: [NotificationType]
    var notifications: [NotificationType] {
        didSet {
            setNeedsUpdateProperties()
        }
    }

    private var favoritesStore: FavoritesStore { myTBAStores.favorites }
    private var subscriptionsStore: SubscriptionsStore { myTBAStores.subscriptions }

    private var preferencesTask: Task<Void, Never>?
    private var loadTask: Task<Void, Never>?

    private var isLoading: Bool = false {
        didSet {
            setNeedsUpdateProperties()
        }
    }
    // Keeps Save disabled, so toggles that never loaded can't overwrite the real subscriptions.
    private var loadFailed: Bool = false

    var hasChanges: Bool {
        return (notifications != notificationsInitial) || (isFavorite != isFavoriteInitially)
    }

    private var isSaving: Bool = false {
        didSet {
            setNeedsUpdateProperties()
            tableView.reloadData()
        }
    }
    internal lazy var closeBarButtonItem = UIBarButtonItem(
        title: "Close",
        primaryAction: UIAction { [weak self] _ in
            self?.close()
        }
    )
    internal lazy var saveBarButtonItem: UIBarButtonItem = {
        let item = UIBarButtonItem(
            title: "Save",
            primaryAction: UIAction { [weak self] _ in
                self?.save()
            }
        )
        item.style = .prominent
        return item
    }()
    internal var saveActivityIndicatorBarButtonItem =
        UIBarButtonItem.activityIndicatorBarButtonItem()

    init(subscribableModel: any MyTBASubscribable, dependencies: Dependencies) {
        self.subscribableModel = subscribableModel

        isFavorite = dependencies.myTBAStores.favorites.contains(subscribableModel)
        isFavoriteInitially = isFavorite

        let existingSubscription = dependencies.myTBAStores.subscriptions.subscription(
            for: subscribableModel
        )
        notifications = existingSubscription?.notifications ?? []
        notificationsInitial = notifications

        super.init(style: .grouped, dependencies: dependencies)

        title = "myTBA Preferences"
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        styleInterface()
        refresh()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        preferencesTask?.cancel()
        loadTask?.cancel()
    }

    // MARK: - Interface Methods

    func styleInterface() {
        navigationItem.leftBarButtonItem = closeBarButtonItem
        setNeedsUpdateProperties()
    }

    override func updateProperties() {
        super.updateProperties()

        let isSaveEnabled = hasChanges && !isLoading && !loadFailed
        if isSaveEnabled != saveBarButtonItem.isEnabled,
            let navigationBar = navigationController?.navigationBar
        {
            // `UIView.animate` can't fade a bar button's background, so cross-dissolve the bar.
            UIView.transition(
                with: navigationBar,
                duration: 0.35,
                options: [.transitionCrossDissolve, .allowUserInteraction]
            ) {
                self.saveBarButtonItem.isEnabled = isSaveEnabled
            }
        } else {
            saveBarButtonItem.isEnabled = isSaveEnabled
        }
        isModalInPresentation = hasChanges

        if isSaving || isLoading {
            navigationItem.rightBarButtonItem = saveActivityIndicatorBarButtonItem
        } else {
            navigationItem.rightBarButtonItem = saveBarButtonItem
        }
    }

    // This can open from a team, event or match, where the local stores may be out of date.
    private func refresh() {
        guard dependencies.authService.isSignedIn else { return }

        isLoading = true
        loadFailed = false
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.dependencies.myTBASession.refresh()

                self.isFavorite = self.favoritesStore.contains(self.subscribableModel)
                self.isFavoriteInitially = self.isFavorite

                let existingSubscription = self.subscriptionsStore.subscription(
                    for: self.subscribableModel
                )
                self.notifications = existingSubscription?.notifications ?? []
                self.notificationsInitial = self.notifications

                self.loadTask = nil
                self.isLoading = false
                self.tableView.reloadData()
            } catch is CancellationError {
                self.loadTask = nil
                self.isLoading = false
            } catch {
                self.loadTask = nil
                self.loadFailed = true
                self.isLoading = false
                self.showErrorAlert(
                    with: "Unable to load myTBA preferences - \(error.localizedDescription)"
                )
            }
        }
    }

    // MARK: Navigation Methods

    func presentationControllerDidAttemptToDismiss(
        _ presentationController: UIPresentationController
    ) {
        if isSaving {
            return
        }
        confirmClose()
    }

    func save() {
        // A saved type with no switch can't be turned off, and would keep the subscription alive.
        let notifications = self.notifications.filter(notificationTypes.contains)
        isSaving = true
        preferencesTask = Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await self.myTBA.updatePreferences(
                    modelKey: self.subscribableModel.modelKey,
                    modelType: self.subscribableModel.modelType,
                    favorite: self.isFavorite,
                    notifications: notifications
                )
                if response.favorite.code < 500 {
                    if self.isFavorite {
                        self.favoritesStore.upsert(
                            MyTBAFavorite(
                                modelKey: self.subscribableModel.modelKey,
                                modelType: self.subscribableModel.modelType
                            )
                        )
                    } else {
                        self.favoritesStore.remove(self.subscribableModel)
                    }
                }
                if response.subscription.code < 500 {
                    if notifications.isEmpty {
                        self.subscriptionsStore.remove(self.subscribableModel)
                    } else {
                        self.subscriptionsStore.upsert(
                            MyTBASubscription(
                                modelKey: self.subscribableModel.modelKey,
                                modelType: self.subscribableModel.modelType,
                                notifications: notifications
                            )
                        )
                    }
                }
                self.preferencesTask = nil
                self.isSaving = false
                self.dismiss(animated: true)
            } catch {
                self.preferencesTask = nil
                self.isSaving = false
                self.showErrorAlert(
                    with: "Unable to save myTBA preferences - \(error.localizedDescription)"
                )
            }
        }
    }

    func close() {
        dismiss(animated: true)
    }

    func confirmClose() {
        let alert = UIAlertController(
            title: "You have unsaved changes",
            message: "Do you want to save your myTBA preferences?",
            preferredStyle: .actionSheet
        )
        alert.addAction(
            UIAlertAction(title: "Save", style: .default) { _ in
                self.save()
            }
        )
        alert.addAction(
            UIAlertAction(title: "Close", style: .destructive) { _ in
                self.close()
            }
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))

        alert.popoverPresentationController?.barButtonItem = closeBarButtonItem

        present(alert, animated: true, completion: nil)
    }

    override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        if let navigationController = navigationController {
            navigationController.dismiss(animated: true, completion: nil)
        } else {
            super.dismiss(animated: flag, completion: completion)
        }
    }

    // MARK: Table View Data Source

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath)
        -> UITableViewCell
    {
        let cell: SwitchTableViewCell = {
            if indexPath.section == 0 {
                let switchCell = SwitchTableViewCell(switchToggled: {
                    [weak self] (_ sender: UISwitch) in
                    self?.isFavorite = sender.isOn
                })
                switchCell.textLabel?.text = "Favorite"
                switchCell.detailTextLabel?.text =
                    "You can save teams, events, and matches for easy access in the myTBA tab by marking them as favorites"
                switchCell.detailTextLabel?.numberOfLines = 0
                switchCell.switchView.isOn = isFavorite
                return switchCell
            } else {
                let switchCell = SwitchTableViewCell(switchToggled: {
                    [weak self] (_ sender: UISwitch) in
                    let index = sender.tag
                    guard let notificationType = self?.notificationTypes[index] else {
                        return
                    }

                    if let removeIndex = self?.notifications.firstIndex(of: notificationType) {
                        self?.notifications.remove(at: removeIndex)
                    } else {
                        self?.notifications.append(notificationType)
                    }
                })
                let notificationType = notificationTypes[indexPath.row]
                switchCell.textLabel?.text = notificationType.displayString()
                switchCell.switchView.tag = indexPath.row
                switchCell.switchView.isOn = notifications.contains(notificationType)
                return switchCell
            }

        }()

        cell.switchView.isEnabled = !isSaving && !isLoading
        cell.selectionStyle = .none

        return cell
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        return 2
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        var rows: Int = 0
        if section == 0 {
            rows = 1
        } else if section == 1 {
            rows = notificationTypes.count
        }
        return rows
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int)
        -> String?
    {
        if section == 1 {
            return "Notification Settings"
        }
        return nil
    }

    override func tableView(
        _ tableView: UITableView,
        willDisplayHeaderView view: UIView,
        forSection section: Int
    ) {
        // Not calling super keeps the default iOS header instead of the app's blue one.
    }

}
