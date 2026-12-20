import SwiftUI

@main
struct DemoApp: App {
  @State private var message = ""

  var body: some Scene {
    WindowGroup {
      NavigationStack {
        Form {
          Section("Try the keyboard") {
            Text("In Settings, open General › Keyboard › Keyboards › Add New Keyboard and select Keyside Demo. Leave Full Access off.")
            Text("Tap the empty field and use the globe to choose Keyside Demo. Type ‘I can’ or tap the suggested reply.")
            TextField("Draft a message", text: $message, axis: .vertical)
              .lineLimit(1...5)
            Button("Clear draft") { message = "" }
          }
          Section {
            Text("This demo offers a sample reply in any empty text field. It has no chat history and sends nothing. Switch back with the globe when you’re done.")
          }
        }.navigationTitle("Keyside Demo")
      }
    }
  }
}
