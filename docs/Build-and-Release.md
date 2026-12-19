## Create New Version
Version numbers in App Store Connect must be unique, so each new App Store release needs a fresh version number. CI bumps the **build number** automatically (see below), but the **version number** is bumped manually whenever you want to cut a new release.

First, decide what type of version the new version should be

|version_type|version before|version after|
|---|---|---|
|major|v2.3.1|v**3.0.0**|
|minor|v2.3.1|v2.**4.0**|
|patch|v2.3.1|v2.3.**2**|

Once you've decided the type of version, bump it with `make`.

```
$ make new-version BUMP={version_type}
```

This edits `Info.plist` in place via `agvtool` and resets the build number to 1. It does
not commit — review the diff and commit it yourself.

CI manages build numbers for both TestFlight and App Store builds — bumping incrementally based on the latest build in App Store Connect. You don't need to set them manually.

## TestFlight Release Notes

TestFlight (beta) release notes live in [`fastlane/release_notes/beta.md`](https://github.com/the-blue-alliance/the-blue-alliance-ios/blob/main/fastlane/release_notes/beta.md). The file is read verbatim by the `beta_ci` lane and shown to TestFlight testers as the "What to Test" notes for the build.

Update `beta.md` in the same PR (or a preceding PR) as the changes you want testers to exercise. A good entry covers:

- **Header line** with the version (e.g. `The Blue Alliance v3.4.0`).
- **What's new** — user-visible changes shipping in this build.
- **Bug fixes** — notable fixes since the last beta.
- **Please poke at** — specific flows you want testers to validate. This is the most important section; without it testers don't know what changed or where to look.
- **Under the hood** (optional) — refactors or infra changes worth flagging to technical testers.

Keep entries terse and scannable — testers read these on a phone. Replace the contents wholesale for each new beta; the file is not append-only.

## App Store Release Notes

Before shipping an App Store build, update the [release notes](https://github.com/the-blue-alliance/the-blue-alliance-ios/blob/main/fastlane/metadata/en-US/release_notes.txt) at `fastlane/metadata/en-US/release_notes.txt`. These notes describe what changed between the previous App Store version and the new one and are shown on the App Store listing.

## Updating Metadata

All [metadata](https://github.com/the-blue-alliance/the-blue-alliance-ios/tree/main/fastlane/metadata) (app name, categories, release notes, etc.) is stored in the `fastlane/metadata` folder. App-wide metadata is in the root of the folder, while locale-specific metadata is in sub-folders (ex: `en-US`). To update app metadata, change the corresponding file in `fastlane/metadata` and [submit a new App Store build](#ship-an-app-store-build) — CI will push the updated metadata to App Store Connect alongside the new release. Metadata can only be updated by releasing a new version of the app.

Metadata is plain text — edit the files directly. There is no local download command:
fastlane only runs on CI, so the App Store Connect web UI is the source of truth if the
two ever drift.

NOTE: Some metadata is deliberately not in the repo, such as emails and addresses. If you
copy anything out of App Store Connect, review it before pushing so you're not doxing
anyone.

## Updating Screenshots

The App Store screenshots live in `fastlane/screenshots/en-US`, and the `app_store` lane uploads them with every
release. `overwrite_screenshots(true)` in the
[`Deliverfile`](https://github.com/the-blue-alliance/the-blue-alliance-ios/blob/main/fastlane/Deliverfile)
clears the listing first, so the listing always matches the folder.

There are three sets of ten. Apple scales them down for smaller devices.

| Files | Size | Made from |
|---|---|---|
| `iphone69-*.jpg` | 1320x2868 | iPhone 18 Pro Max capture |
| `iphone61-*.jpg` | 1206x2622 | the same iPhone capture |
| `ipad13-*.jpg` | 2064x2752 | iPad Pro 13-inch capture, portrait |

To refresh them:

1. Boot both simulators in light appearance and set the status bar:

    ```
    xcrun simctl status_bar booted override --time "9:41" --batteryState discharging --batteryLevel 100 --wifiBars 3 --cellularBars 4
    ```

2. Capture each screen with `xcrun simctl io <device> screenshot <file>`. Name the files `iphone-events.png`,
   `ipad-events.png` and so on, after the names in the list at the top of
   [`scripts/app-store-screenshots.swift`](https://github.com/the-blue-alliance/the-blue-alliance-ios/blob/main/scripts/app-store-screenshots.swift).
   That list also sets the order and the captions.
3. Run `make screenshots CAPTURES=<folder of captures>`. It adds the captions and replaces all three sets in
   `fastlane/screenshots/en-US`.
4. Commit the new files. The next App Store release uploads them.

## Ship a TestFlight Build

TestFlight builds are shipped manually from the GitHub Actions UI:

1. Make sure `main` is at the commit you want to ship and that [`beta.md`](#testflight-release-notes) reflects this build.
2. Go to **Actions → Release → Run workflow** on GitHub.
3. Select branch `main`.
4. For **What to build**, choose `TestFlight`.
5. For **Retype the selection to confirm**, type `TestFlight` exactly.
6. Click **Run workflow**.

CI will bump the build number, run the `beta_ci` fastlane lane, and distribute the build to the "Beta" group in TestFlight using the contents of `beta.md` as the test notes.

If you need to bump the version (vs. just shipping another beta of the current version), do that first via [`make new-version`](#create-new-version) and merge the bump to `main` before kicking off the workflow.

## Ship an App Store Build

App Store builds are shipped manually from the GitHub Actions UI:

1. Make sure `main` is at the commit you want to ship and that [`fastlane/metadata/en-US/release_notes.txt`](#app-store-release-notes) reflects this release.
2. Go to **Actions → Release → Run workflow** on GitHub.
3. Select branch `main`.
4. For **What to build**, choose `App Store`.
5. For **Retype the selection to confirm**, type `App Store` exactly (the workflow refuses to run if this doesn't match).
6. Click **Run workflow**.

CI will bump the build number, run the `app_store` fastlane lane, create a new [GitHub release](https://github.com/the-blue-alliance/the-blue-alliance-ios/releases), upload the build to App Store Connect, push updated metadata, submit the new release for review, and bump the patch version for the next cycle.

The confirmation field exists because App Store submissions are public and hard to undo — re-typing the lane is a deliberate guard against accidentally selecting the wrong option in the dropdown.

## Configuring Code Signing via Xcode
If something on CI fails and a beta or release build has to be shipped manually, you'll need to configure code signing locally.

This is the one workflow that still needs Ruby. `match` is not part of the Makefile and
fastlane is not installed locally. The `Gemfile` lives in `fastlane/`, so `bundle` needs
`BUNDLE_GEMFILE` pointed at it:

```
$ brew install ruby
$ export PATH="/opt/homebrew/opt/ruby/bin:$PATH"
$ export BUNDLE_GEMFILE=fastlane/Gemfile
$ bundle install
$ bundle exec fastlane match
```

1. Open the project file (`the-blue-alliance-ios.xcodeproj`)
2. Click `the-blue-alliance-ios` project in the project navigator
3. On the left sidebar, under `Targets` click `The Blue Alliance`
4. Click the `General` tab along the top bar
5. Under the `Signing (Release)` section, select the provision profile downloaded by `match` (`match AppStore com.the-blue-alliance.tba`)
6. The `Team` and `Signing Certificate` should update according to the selected provisioning profile.
