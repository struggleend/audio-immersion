import SwiftUI

struct ContentView: View {
    @Environment(AudioPlayerService.self) private var player
    @State private var selectedTab: Int = 0
    @State private var showFullPlayer: Bool = false

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                LibraryView()
                    .tabItem {
                        Label("书架", systemImage: "books.vertical.fill")
                    }
                    .tag(0)

                PlaylistListView()
                    .tabItem {
                        Label("歌单", systemImage: "music.note.list")
                    }
                    .tag(1)

                StatsView()
                    .tabItem {
                        Label("统计", systemImage: "chart.bar.fill")
                    }
                    .tag(2)
            }

            if player.currentTrack != nil {
                MiniPlayerBar {
                    showFullPlayer = true
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 56)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $showFullPlayer) {
            FullPlayerView()
        }
        .alert(
            "播放提示",
            isPresented: Binding(
                get: { player.errorMessage != nil },
                set: { if !$0 { player.errorMessage = nil } }
            )
        ) {
            Button("好的", role: .cancel) {
                player.errorMessage = nil
            }
        } message: {
            Text(player.errorMessage ?? "")
        }
    }
}
