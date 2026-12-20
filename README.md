# KeysideKeyboard

An iOS keyboard extension UI for apps that provide suggested replies. Users can type normally, tap a spelling suggestion, or insert an editable draft. Only the user decides when to send a message.

KeyboardKit 11.3.3 supplies the keys, gestures, feedback and spacebar cursor movement. Keyside supplies the reply row, insertion logic and local English spelling suggestions via UIKit. This example does not enable Pro autocorrect. It requires iOS 16 or later and a Swift 6.2 or newer toolchain for the SDK.

## What you can audit

Keyside’s code is MIT licensed. [KeyboardKit](https://github.com/KeyboardKit/KeyboardKit/tree/11.3.3) and its LicenseKit dependency include proprietary binary frameworks. The source here covers the integration and draft handling. It cannot establish what happens inside those binaries. The demo uses a local provider, has Full Access disabled and contains no license key.

## Try the local demo

1. Open [KeysideDemo.xcodeproj](Examples/KeysideDemo.xcodeproj) in Xcode. Select the KeysideDemo scheme and an iPhone simulator. The project references this package by relative path. Initial Swift package resolution requires access to the external SDKs unless cached.
2. Run the demo. In Settings → General → Keyboard → Keyboards → Add New Keyboard, choose Keyside Demo. Leave Full Access off.
3. Return to the demo, tap the empty field, and choose Keyside Demo with the globe. If a hardware keyboard is connected, show the software keyboard.
4. Type “I can” and tap the reply. Only the remainder is inserted. Edit it or clear the field. The sample expires after a minute. Switch away and back with an empty field to try again.

The [sample provider](Examples/Keyboard/KeyboardViewController.swift) supplies a fictional reply in any eligible field, including outside the demo. Remove the demo keyboard in Settings when finished.

## Add it to an app

1. Add a Custom Keyboard Extension target to your iOS app. Set the deployment target to iOS 16 or later.
2. In Xcode, choose File → Add Package Dependencies → Add Local and select the folder containing Package.swift. Link the KeysideKeyboard product to your keyboard extension target. Add the [KeyboardKit package](https://github.com/KeyboardKit/KeyboardKit.git) at exactly 11.3.3 to the containing app target. As in the example, let the app embed the frameworks and use `@executable_path/../../Frameworks` in the extension’s runpath.
3. Replace the generated controller with the [sample controller](Examples/Keyboard/KeyboardViewController.swift). Keep the principal class and keyboard attributes in the extension's [Info.plist](Examples/Keyboard/Info.plist). Keep RequestsOpenAccess false for local use.
4. Replace SampleProvider with your own implementation of KeysideSuggestionProvider. Without a provider the keyboard still offers typing and spelling suggestions.

The extension calls suggestion() when it becomes active in an empty eligible field or switches to one. Call reloadSuggestion() on the controller if another draft becomes available while the field is empty. Return nil when there is no suitable draft. A nil result or thrown error clears the preview and leaves typing available. Call dismissSuggestion() to revoke a draft and cancel any pending result.

Use a stable UUID for each draft and an expiration no more than five minutes away. Keep replies to one line of up to 240 UTF-16 units. The preview expands on the first tap if it overflows four lines. A matching prefix is preserved, including its capitalization. The draft disappears when the visible text stops matching. The keyboard checks the current field, prefix and expiration again on tap. It ignores already offered IDs until expiry while the controller lives.

## What the keyboard can see

UIKit exposes the current text field, selection state and limited text around the cursor. The keyboard uses these locally for capitalization, spelling and prefix matching. The provider receives no arguments. Keyside’s draft code has no network client, analytics, persistent storage, or clipboard access. Review the SDK and any enabled features separately. The demo requires no account or Full Access.

An editing context can change or be reused. Its identifier does not identify a chat or recipient. The keyboard cannot read a Messages thread. A draft could appear in the wrong field. Avoid sensitive previews and ask the user to choose a source when the destination is uncertain.

This repository contains the reusable keyboard integration and an offline example. Reply generation, user profiles and hosted services are outside its scope. Review the host app and any provider separately. Adding a network provider changes the privacy model and requires [open access](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard).

## Check the package

Run `swift test` on macOS for draft validation, prefix matching, expiry and document changes. Build the example in Xcode to compile the iOS views and embedded keyboard extension.

## Licensing

The [MIT license](LICENSE) covers Keyside code only. [KeyboardKit’s license](https://github.com/KeyboardKit/KeyboardKit/blob/11.3.3/LICENSE) allows using its free features without a paid key. A person installing your app does not need to buy an SDK license. A developer using Pro features needs coverage for their own app. This package does not grant that coverage.

To use Pro, override `keyboardConfiguration` in the host extension and return your own `KeyboardApp` with the license configuration for your bundle. For example, a host using a Gumroad license would supply `.gumroad(licenseKey: key)` to the `license` parameter. Keep the actual value outside source control. A key shipped to a client can be extracted. Follow the [vendor’s licensing guidance](https://keyboardkit.com/pricing) and review validation and networking requirements before release.

The sample uses the free configuration. Setting a license alone does not replace Keyside’s custom spelling row with KeyboardKit’s Pro suggestions.
