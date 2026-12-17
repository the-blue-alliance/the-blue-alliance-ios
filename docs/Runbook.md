## Updating Dependencies

### Swift Package Manager

Swift package versions are managed via Xcode.

**File → Packages → Update to Latest Package Versions**

If a major version is pinned in **Project → Package Dependencies**, bump it there first.

## Updating OS Versions

To bump the minimum supported iOS version, change the [Xcode deployment target](https://developer.apple.com/documentation/xcode/configuring-the-build-settings-of-a-target) on the project and on every target.

The minimum OS version is generally kept as close to the most recent major iOS release as possible. Supporting old OS versions adds gating overhead and multi-version testing for what is, ultimately, a volunteer-maintained app, so we err on the side of dropping older versions promptly.

## Generate Distribution Certificate

Distribution certificates are valid for one year. The expired certificate must be deleted before generating a new one. You'll need access to the Apple Developer account and the certificates repo to do this.

Signing is the only work left that needs Ruby locally — `match` has no first-party
equivalent, and fastlane is not installed on developer machines. Install it first. The `export`
is needed in each new terminal, since macOS's own Ruby is too old and Homebrew doesn't replace it:

```
$ brew install ruby
$ export PATH="/opt/homebrew/opt/ruby/bin:$PATH"

$ git clone git@github.com:ZachOrr/tba-ios-certificates.git
$ cd tba-ios-certificates
$ bundle install
$ bundle exec fastlane match nuke distribution
$ bundle exec fastlane match --app_identifier com.the-blue-alliance.tba
$ git pull
```

Run `git pull` at the end so the new certs/keys land on your machine.

Other machines pulling the new certs can do so via match from the iOS repo, with the same
Ruby install:

```
$ cd the-blue-alliance-ios
$ export BUNDLE_GEMFILE=fastlane/Gemfile
$ bundle install
$ bundle exec fastlane match --app_identifier com.the-blue-alliance.tba
```

This is only necessary if you intend to ship a build manually from your local machine — under normal operation CI handles signing.

## Regenerate the Provisioning Profile

Changing a capability on the App ID in the Apple Developer portal (App Attest, for example) invalidates the App Store provisioning profile, and CI can't sign a release until it's regenerated. The certificate stays the same. With Ruby and the certificates repo set up as above:

```
$ cd tba-ios-certificates
$ bundle install
$ bundle exec fastlane match --force --app_identifier com.the-blue-alliance.tba
$ git pull
```

## Generate APNs Authentication Key

We use a long-lived APNs authentication key (which does not expire) instead of APNs certificates (which expire annually). Under normal circumstances this key should not need to be regenerated or reconfigured.

If the APNs key needs to be reconfigured, follow the steps in [Firebase's Configuring APNs with FCM](https://firebase.google.com/docs/cloud-messaging/ios/certs) guide.

## Symbolicate Crash Logs

dSYM files for every Release CI run are uploaded as a workflow artifact (see [`release.yml`](https://github.com/the-blue-alliance/the-blue-alliance-ios/blob/main/.github/workflows/release.yml)) and retained for 90 days. Firebase Crashlytics also receives dSYMs automatically as part of the build/upload process. The source of truth for everything below is [Firebase's Crashlytics docs](https://firebase.google.com/docs/crashlytics/get-deobfuscated-reports); the steps here are an abbreviated cheat sheet.

### Re-fetching dSYMs from App Store Connect

If the workflow artifact has expired (or the build was shipped manually), download the dSYMs from App Store Connect directly: pick the app, open the build under **Activity**, and use **Download dSYM**. See [Apple's docs](https://developer.apple.com/help/app-store-connect/manage-builds/download-dsym-files) for the full flow.

There is no local command for this — fastlane only runs on CI.

### Uploading to Firebase manually

If Crashlytics is missing symbols for a build, upload the dSYM bundle with the bundled `upload-symbols` script:

```
$ ./scripts/upload-symbols -gsp the-blue-alliance-ios/GoogleService-Info.plist -p ios {path_to_dsym_or_zip}
```

Both individual `.dSYM` directories and `.dSYM.zip` bundles are accepted.
