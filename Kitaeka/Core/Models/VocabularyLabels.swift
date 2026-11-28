import Foundation

// Chinese names for the fixed vocabularies, for display only; stored values stay in English (SPEC §2).

extension Muscle {
    var title: String {
        switch self {
        case .chest: "胸"
        case .lats: "背闊肌"
        case .upperBack: "上背"
        case .lowerBack: "下背"
        case .shoulders: "肩"
        case .biceps: "二頭肌"
        case .triceps: "三頭肌"
        case .forearms: "前臂"
        case .abs: "腹肌"
        case .obliques: "腹斜肌"
        case .glutes: "臀"
        case .quadriceps: "股四頭肌"
        case .hamstrings: "腿後肌"
        case .adductors: "內收肌"
        case .calves: "小腿"
        }
    }
}

extension MovementPattern {
    var title: String {
        switch self {
        case .squat: "蹲"
        case .hinge: "髖關節屈伸"
        case .lunge: "弓步"
        case .horizontalPush: "水平推"
        case .verticalPush: "垂直推"
        case .horizontalPull: "水平拉"
        case .verticalPull: "垂直拉"
        case .core: "核心"
        case .isolation: "單關節"
        case .locomotion: "有氧移動"
        case .mobility: "活動度"
        }
    }
}

extension RestrictionTag {
    var title: String {
        switch self {
        case .overhead: "手舉過頭"
        case .gripRequired: "需要握力"
        case .spinalLoading: "脊椎負重"
        case .spinalFlexion: "脊椎彎曲"
        case .deepKneeFlexion: "膝蓋深彎"
        case .kneeLoad: "膝蓋負荷"
        case .wristLoad: "手腕負荷"
        case .shoulderLoad: "肩膀負荷"
        case .impact: "衝擊（跳、跑）"
        case .balanceRequired: "需要平衡"
        case .floorRequired: "需要在地上做"
        case .proneOrSupine: "趴姿或仰躺"
        }
    }
}

extension ExerciseRole {
    var title: String {
        switch self {
        case .warmup: "暖身"
        case .main: "主項"
        case .cooldown: "收操"
        }
    }
}

extension Difficulty {
    var title: String {
        switch self {
        case .beginner: "新手"
        case .intermediate: "中階"
        case .advanced: "進階"
        }
    }
}

extension ReviewStatus {
    var title: String {
        switch self {
        case .unverified: "未檢核"
        case .reviewed: "已檢核"
        case .rejected: "不採用"
        }
    }
}
