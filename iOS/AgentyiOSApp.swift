import SwiftUI

@main
struct AgentyiOSApp: App {
    @State private var model = iOSAppModel()

    var body: some Scene {
        WindowGroup {
            RootTabView(model: model)
        }
    }
}
