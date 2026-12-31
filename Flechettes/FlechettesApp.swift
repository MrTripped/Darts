import SwiftUI

@main
struct FlechettesApp: App {
    var body: some Scene {
        WindowGroup {
            WebAppView()
                .ignoresSafeArea(.container)
                .background(Color(red: 18 / 255, green: 21 / 255, blue: 23 / 255).ignoresSafeArea())
                .preferredColorScheme(.dark)
        }
    }
}
