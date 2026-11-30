import Charts
import SwiftData
import SwiftUI

struct StatsView: View {
    @Environment(AudioPlayerService.self) private var player
    @Query(sort: \ListeningSession.date, order: .reverse) private var sessions: [ListeningSession]

    @AppStorage(AppPreferences.copyToLocalKey) private var copyToLocalOnImport: Bool = false
    @AppStorage(AppPreferences.dailyGoalMinutesKey) private var dailyGoalMinutes: Int = 30
    @AppStorage(AppPreferences.defaultSpeedKey) private var defaultSpeed: Double = 1.0

    @State private var localCacheBytes: Int64 = 0

    var body: some View {
        NavigationStack {
            List {
                summarySection

                chartSection

                settingsSection

                storageSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle("熏听统计与设置")
            .safeAreaInset(edge: .bottom) {
                if player.currentTrack != nil {
                    Color.clear.frame(height: 76)
                }
            }
            .onAppear {
                localCacheBytes = BookmarkManager.localCacheSizeBytes()
            }
        }
    }

    private var summarySection: some View {
        let todaySec = ListeningStatsService.todaySeconds(from: sessions)
        let totalSec = ListeningStatsService.totalSeconds(from: sessions)
        let streak = ListeningStatsService.streakDays(from: sessions)

        return Section("熏听概览") {
            HStack(spacing: 12) {
                statCard(
                    title: "今日熏听",
                    value: TimeFormatter.formatDurationSummary(todaySec),
                    icon: "sun.max.fill",
                    color: .orange
                )
                statCard(
                    title: "连续打卡",
                    value: "\(streak) 天",
                    icon: "flame.fill",
                    color: .red
                )
                statCard(
                    title: "累计时长",
                    value: TimeFormatter.formatDurationSummary(totalSec),
                    icon: "headphones",
                    color: .blue
                )
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            .listRowBackground(Color.clear)
        }
    }

    private func statCard(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(color)
            Text(value)
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var chartSection: some View {
        let stats = ListeningStatsService.last7DaysStats(from: sessions)

        return Section("近 7 日熏听时长（分钟）") {
            Chart(stats) { item in
                BarMark(
                    x: .value("日期", item.weekdayLabel),
                    y: .value("分钟", item.minutes)
                )
                .foregroundStyle(Color.accentColor.gradient)
                .cornerRadius(6)
            }
            .frame(height: 170)
            .padding(.vertical, 8)
        }
    }

    private var settingsSection: some View {
        Section("熏听偏好设置") {
            Stepper(value: $dailyGoalMinutes, in: 10...180, step: 5) {
                HStack {
                    Text("每日熏听目标")
                    Spacer()
                    Text("\(dailyGoalMinutes) 分钟")
                        .foregroundStyle(.secondary)
                }
            }

            Picker("默认语速", selection: $defaultSpeed) {
                ForEach([0.75, 0.85, 1.0, 1.25, 1.5], id: \.self) { rate in
                    Text(String(format: "%.3gx", rate)).tag(rate)
                }
            }
            .onChange(of: defaultSpeed) { _, newValue in
                player.playbackRate = Float(newValue)
            }

            Toggle(isOn: $copyToLocalOnImport) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("导入时拷贝到手机本地")
                    Text("关闭则直接引用 iCloud 原文件（省空间，播放时按需下载）；开启后完全离线播放。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var storageSection: some View {
        Section("存储信息") {
            HStack {
                Text("本地离线音频占用")
                Spacer()
                Text(ByteCountFormatter.string(fromByteCount: localCacheBytes, countStyle: .file))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
