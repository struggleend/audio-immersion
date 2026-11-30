import SwiftUI

struct SleepTimerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AudioPlayerService.self) private var player

    var body: some View {
        NavigationStack {
            List {
                if let remaining = player.sleepTimerRemaining {
                    Section {
                        HStack {
                            Label("剩余时间", systemImage: "moon.zzz.fill")
                                .foregroundStyle(Color.accentColor)
                            Spacer()
                            Text(TimeFormatter.formatTrackTime(remaining))
                                .font(.headline.monospacedDigit())
                        }
                    } footer: {
                        Text("结束前最后 5 秒音量会自动渐弱，避免惊醒入睡的孩子。")
                    }
                }

                Section("选择定时关闭方式") {
                    ForEach(SleepTimerOption.allOptions) { option in
                        Button {
                            player.setSleepTimer(option)
                            dismiss()
                        } label: {
                            HStack {
                                Text(option.displayName)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if player.sleepTimerOption == option {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("睡眠定时")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
