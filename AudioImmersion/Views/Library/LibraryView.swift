import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AudioPlayerService.self) private var player
    @Query(sort: \Album.createdAt, order: .reverse) private var albums: [Album]
    @Query(sort: \ListeningSession.date, order: .reverse) private var sessions: [ListeningSession]

    @State private var showFolderImporter = false
    @State private var showFileImporter = false
    @State private var isImporting = false
    @State private var alertMessage: String?
    @State private var renamingAlbum: Album?
    @State private var renameText = ""

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    private var sortedAlbums: [Album] {
        albums.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            let lhsDate = lhs.lastPlayedAt ?? lhs.createdAt
            let rhsDate = rhs.lastPlayedAt ?? rhs.createdAt
            return lhsDate > rhsDate
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    todayBanner

                    if sortedAlbums.isEmpty {
                        emptyStateView
                    } else {
                        LazyVGrid(columns: columns, spacing: 18) {
                            ForEach(sortedAlbums) { album in
                                NavigationLink {
                                    AlbumDetailView(album: album)
                                } label: {
                                    AlbumCardView(
                                        album: album,
                                        isCurrentlyPlaying: player.currentTrack?.album?.id == album.id && player.isPlaying
                                    )
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button {
                                        player.playAlbum(album)
                                    } label: {
                                        Label("立即熏听", systemImage: "play.fill")
                                    }

                                    Button {
                                        album.isPinned.toggle()
                                        try? modelContext.save()
                                    } label: {
                                        Label(
                                            album.isPinned ? "取消置顶" : "置顶专辑",
                                            systemImage: album.isPinned ? "pin.slash" : "pin"
                                        )
                                    }

                                    Button {
                                        renamingAlbum = album
                                        renameText = album.title
                                    } label: {
                                        Label("重命名", systemImage: "pencil")
                                    }

                                    if album.isFolderBacked {
                                        Button {
                                            refreshAlbum(album)
                                        } label: {
                                            Label("从 iCloud 刷新目录", systemImage: "arrow.clockwise.icloud")
                                        }
                                    }

                                    Divider()

                                    Button(role: .destructive) {
                                        ICloudImporter.deleteAlbum(album, modelContext: modelContext)
                                    } label: {
                                        Label("从书架移除", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, player.currentTrack != nil ? 96 : 24)
            }
            .navigationTitle("熏听书架")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showFolderImporter = true
                        } label: {
                            Label("从 iCloud 导入文件夹", systemImage: "folder.badge.plus")
                        }

                        Button {
                            showFileImporter = true
                        } label: {
                            Label("从 iCloud 导入音频文件", systemImage: "doc.badge.plus")
                        }
                    } label: {
                        if isImporting {
                            ProgressView()
                        } else {
                            Label("导入", systemImage: "plus.circle.fill")
                                .font(.title3)
                        }
                    }
                    .disabled(isImporting)
                }
            }
            .fileImporter(
                isPresented: $showFolderImporter,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                handleFolderImport(result)
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: true
            ) { result in
                handleFileImport(result)
            }
            .alert("重命名专辑", isPresented: Binding(
                get: { renamingAlbum != nil },
                set: { if !$0 { renamingAlbum = nil } }
            )) {
                TextField("专辑名称", text: $renameText)
                Button("保存") {
                    if let album = renamingAlbum {
                        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            album.title = trimmed
                            try? modelContext.save()
                        }
                    }
                    renamingAlbum = nil
                }
                Button("取消", role: .cancel) {
                    renamingAlbum = nil
                }
            }
            .alert("提示", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("好的", role: .cancel) { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }

    private var todayBanner: some View {
        let todaySec = ListeningStatsService.todaySeconds(from: sessions)
        let goalSec = TimeInterval(AppPreferences.dailyGoalMinutes * 60)
        let progress = min(1.0, goalSec > 0 ? todaySec / goalSec : 0)

        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("今日已熏听")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(TimeFormatter.formatDurationSummary(todaySec))
                    .font(.title3.weight(.bold))
                ProgressView(value: progress)
                    .tint(.accentColor)
            }

            Spacer()

            if let recent = sortedAlbums.first, !recent.tracks.isEmpty {
                Button {
                    player.playAlbum(recent)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(Color.accentColor)
                        Text("继续听")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "icloud.and.arrow.down")
                .font(.system(size: 52))
                .foregroundStyle(Color.accentColor.opacity(0.85))
                .padding(.top, 36)

            Text("还没有熏听专辑")
                .font(.headline)

            Text("把分级绘本、儿歌或动画音频放进 iCloud Drive，点击下方按钮一键导入文件夹开始磨耳朵。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)

            HStack(spacing: 12) {
                Button {
                    showFolderImporter = true
                } label: {
                    Label("导入 iCloud 文件夹", systemImage: "folder.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    showFileImporter = true
                } label: {
                    Label("选音频文件", systemImage: "doc.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Import Actions

    private func handleFolderImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let folderURL = urls.first else { return }
            isImporting = true
            Task {
                defer { isImporting = false }
                do {
                    let album = try await ICloudImporter.importFolder(
                        url: folderURL,
                        copyLocally: AppPreferences.copyToLocalOnImport,
                        modelContext: modelContext
                    )
                    alertMessage = "已成功导入专辑「\(album.title)」，共 \(album.tracks.count) 首音频。"
                } catch {
                    alertMessage = error.localizedDescription
                }
            }
        case .failure(let error):
            alertMessage = "选择文件夹失败：\(error.localizedDescription)"
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard !urls.isEmpty else { return }
            isImporting = true
            Task {
                defer { isImporting = false }
                do {
                    let album = try await ICloudImporter.importFiles(
                        urls: urls,
                        copyLocally: AppPreferences.copyToLocalOnImport,
                        modelContext: modelContext
                    )
                    alertMessage = "已导入「\(album.title)」，共 \(album.tracks.count) 首音频。"
                } catch {
                    alertMessage = error.localizedDescription
                }
            }
        case .failure(let error):
            alertMessage = "选择文件失败：\(error.localizedDescription)"
        }
    }

    private func refreshAlbum(_ album: Album) {
        isImporting = true
        Task {
            defer { isImporting = false }
            do {
                let res = try await ICloudImporter.refreshFolderAlbum(
                    album,
                    copyLocally: AppPreferences.copyToLocalOnImport,
                    modelContext: modelContext
                )
                alertMessage = "刷新完成：新增 \(res.added) 首，移除 \(res.removed) 首。"
            } catch {
                alertMessage = error.localizedDescription
            }
        }
    }
}
