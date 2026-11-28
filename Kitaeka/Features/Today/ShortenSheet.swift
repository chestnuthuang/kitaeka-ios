import SwiftUI

/// 「今天時間不足」: minutes left from now, a preview of the cuts, and confirmation; only today changes (SPEC §8.8).
struct ShortenSheet: View {
    let items: [SessionItemSnapshot]
    let completeSets: [UUID: Int]
    let cardioMode: CardioMode
    let level: TrainingPolicy.Level
    let minCooldownMinutes: Int
    let isPerSide: (String) -> Bool
    let isCardio: (String) -> Bool
    let onApply: ([SessionItemSnapshot]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 20
    @State private var dropCardio = false

    private var currentMinutes: Int {
        let seconds = items.reduce(0) { $0 + PlanShortener.remainingSeconds($1, completeSets: completeSets[$1.plannedItemID] ?? 0, isPerSide: isPerSide($1.performedExerciseID)) }
        return Int((Double(seconds) / 60).rounded(.up))
    }

    private var outcome: PlanShortener.Outcome {
        PlanShortener.shorten(items, completeSets: completeSets, context: .init(
            minutesLeft: minutes, cardioMode: cardioMode, level: level, minCooldownMinutes: minCooldownMinutes,
            allowDroppingRequiredCardio: dropCardio, isPerSide: isPerSide, isCardio: isCardio
        ))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $minutes, in: 5...180, step: 5) {
                        LabeledContent("從現在起還有", value: "\(minutes) 分鐘")
                    }
                    if cardioMode == .required {
                        Toggle("這次可以略過有氧", isOn: $dropCardio)
                    }
                } footer: {
                    Text("剩下的內容約需 \(currentMinutes) 分鐘。已完成的組數會保留。")
                }
                preview
            }
            .scrollContentBackground(.hidden)
            .background(Palette.background)
            .navigationTitle("今天時間不足")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                if case .shortened(let shortened, _, _) = outcome {
                    PrimaryButton("套用到今天") {
                        onApply(shortened)
                        dismiss()
                    }
                    .padding(.horizontal, Metrics.screenPadding)
                    .padding(.vertical, 8)
                    .background(Palette.background)
                }
            }
        }
        .onAppear { minutes = max(5, min(180, (currentMinutes / 2 / 5) * 5)) }
    }

    @ViewBuilder private var preview: some View {
        switch outcome {
        case .fits:
            Section { Text("時間夠，不用縮短。").foregroundStyle(Palette.textSecondary) }
        case .suggestRest(let needed):
            Section {
                Text("最少也要約 \(Int((Double(needed) / 60).rounded(.up))) 分鐘（暖身、一個主項與收操）。時間不夠的話，今天休息就好。")
                    .foregroundStyle(Palette.text)
            }
        case .shortened(_, let changes, let seconds):
            Section {
                ForEach(Array(changes.enumerated()), id: \.offset) { _, change in
                    Text(Self.describe(change))
                }
            } header: {
                Text("縮短後約 \(Int((Double(seconds) / 60).rounded(.up))) 分鐘")
            } footer: {
                Text("只改今天，原本的課表不變。")
            }
        }
    }

    static func describe(_ change: PlanShortener.Change) -> String {
        switch change {
        case .removed(let name): "移除：\(name)"
        case .fewerSets(let name, let from, let to): "\(name)：\(from) 組 → \(to) 組"
        case .shorter(let name, let from, let to): "\(name)：\(clock(from)) → \(clock(to))"
        }
    }

    private static func clock(_ seconds: Int) -> String {
        seconds % 60 == 0 ? "\(seconds / 60) 分鐘" : "\(seconds) 秒"
    }
}
