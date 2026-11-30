import SwiftData
import SwiftUI

@main
struct AudioImmersionApp: App {
    @State private var playerService = AudioPlayerService()

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Album.self,
            Track.self,
            Playlist.self,
            ListeningSession.self
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(playerService)
                .onAppear {
                    playerService.attachModelContext(sharedModelContainer.mainContext)
                }
        }
        .modelContainer(sharedModelContainer)
    }
}
