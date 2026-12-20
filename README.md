# KeysideKeyboard

An iOS keyboard extension UI for apps that provide suggested replies. Users can type normally, tap a spelling suggestion, or insert an editable draft. Only the user decides when to send a message.

The Swift package includes English QWERTY, numbers, symbols, shift, repeat delete, a globe key when requested by iOS, and local English spelling suggestions from UIKit. It requires iOS 16+ and Swift 5.9+. It has no third-party dependencies. It does not include Apple's predictive keyboard, swipe typing, or automatic typo replacement.

## Try it offline

1. Open [KeysideDemo.xcodeproj](Examples/KeysideDemo.xcodeproj) in Xcode. Select the KeysideDemo scheme and an iPhone simulator. The project references this package by relative path.
2. Run the demo. In Settings → General → Keyboard → Keyboards → Add New Keyboard, choose Keyside Demo. Leave Full Access off.
3. Return to the demo, tap the empty field, and choose Keyside Demo with the globe. If a hardware keyboard is connected, show the software keyboard.
4. Type “I can” and tap the reply. Only the remainder is inserted. Edit it or clear the field. The sample expires after a minute. Switch away and back with an empty field to try again.

The [sample provider](Examples/Keyboard/KeyboardViewController.swift) supplies a fictional reply in any eligible field, including outside the demo. Remove the demo keyboard in Settings when finished.

## Add it to an app

1. Add a Custom Keyboard Extension target to your iOS app. Set the deployment target to iOS 16 or later.
2. In Xcode, choose File → Add Package Dependencies → Add Local and select the folder containing Package.swift. Link the KeysideKeyboard product to your keyboard extension target.
3. Replace the generated controller with the [sample controller](Examples/Keyboard/KeyboardViewController.swift). Keep the principal class and keyboard attributes in the extension's [Info.plist](Examples/Keyboard/Info.plist). Keep RequestsOpenAccess false for local use.
4. Replace SampleProvider with your own implementation of KeysideSuggestionProvider. Without a provider the keyboard still offers typing and spelling suggestions.

The extension calls suggestion() when it becomes active in an empty eligible field or switches to one. Call reloadSuggestion() on the controller if another draft becomes available while the field is empty. Return nil when there is no suitable draft. A nil result or thrown error clears the preview and leaves typing available. Call dismissSuggestion() to revoke a draft and cancel any pending result.

Use a stable UUID for each draft and an expiration no more than five minutes away. Keep replies to one line of up to 240 UTF-16 units. The preview expands on the first tap if it overflows four lines. A matching prefix is preserved, including its capitalization. The draft disappears when the visible text stops matching. The keyboard checks the current field, prefix and expiration again on tap. It ignores already offered IDs until expiry while the controller lives.

## What the keyboard can see

UIKit exposes the current text field, selection state and limited text around the cursor. The keyboard uses these locally for capitalization, spelling and prefix matching. The provider receives no arguments. The package has no network client, analytics, persistent storage, or clipboard access. The demo requires no account or Full Access.

An editing context can change or be reused. Its identifier does not identify a chat or recipient. The keyboard cannot read a Messages thread. A draft could appear in the wrong field. Avoid sensitive previews and ask the user to choose a source when the destination is uncertain.

This repository contains the reusable UIKit client and an offline example. Reply generation, user profiles and hosted services are outside its scope. Review the host app and any provider separately. Adding a network provider changes the privacy model and requires [open access](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard).

## Check the package

Run `swift test` on macOS for draft validation, prefix matching, expiry and document changes. Build the example in Xcode to compile the iOS views and embedded keyboard extension.

## License

[MIT](LICENSE). Neither users nor app developers need KeyboardKit for this package. If you add KeyboardKit separately, its [license](https://github.com/KeyboardKit/KeyboardKit/blob/11.3.3/LICENSE) applies to that SDK.
