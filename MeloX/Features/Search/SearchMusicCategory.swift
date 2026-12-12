import SwiftUI

struct SearchMusicCategory: Identifiable {
    let requestName: String
    let localizationKey: String
    let systemImage: String
    let colors: [Color]

    var id: String { requestName }

    var localizedName: String {
        L10n.string(localizationKey)
    }

    var requiredContentFeature: ContentFeature? {
        localizationKey == "ui.navigation.podcasts" ? .podcasts : nil
    }

    static let all: [SearchMusicCategory] = [
        .init(requestName: "排行榜", localizationKey: "ui.category.toplists", systemImage: "chart.bar.fill", colors: [.orange, .red]),
        .init(requestName: "播客", localizationKey: "ui.navigation.podcasts", systemImage: "mic.fill", colors: [.purple, .indigo]),
        .init(requestName: "华语", localizationKey: "ui.category.chinese", systemImage: "character.book.closed.fill", colors: [.pink, .red]),
        .init(requestName: "欧美", localizationKey: "ui.category.europe_america", systemImage: "globe.americas.fill", colors: [.blue, .indigo]),
        .init(requestName: "日语", localizationKey: "ui.category.japanese", systemImage: "sun.max.fill", colors: [.orange, .pink]),
        .init(requestName: "韩语", localizationKey: "ui.category.korean", systemImage: "sparkles", colors: [.purple, .pink]),
        .init(requestName: "粤语", localizationKey: "ui.category.cantonese", systemImage: "waveform", colors: [.teal, .blue]),
        .init(requestName: "流行", localizationKey: "ui.category.pop", systemImage: "music.mic", colors: [.pink, .purple]),
        .init(requestName: "摇滚", localizationKey: "ui.category.rock", systemImage: "guitars.fill", colors: [.red, .black]),
        .init(requestName: "民谣", localizationKey: "ui.category.folk", systemImage: "music.note", colors: [.brown, .orange]),
        .init(requestName: "电子", localizationKey: "ui.category.electronic", systemImage: "waveform.path.ecg", colors: [.cyan, .blue]),
        .init(requestName: "说唱", localizationKey: "ui.category.hip_hop", systemImage: "mic.fill", colors: [.indigo, .black]),
        .init(requestName: "R&B/Soul", localizationKey: "ui.category.rnb_soul", systemImage: "heart.fill", colors: [.purple, .indigo]),
        .init(requestName: "古典", localizationKey: "ui.category.classical", systemImage: "pianokeys", colors: [.mint, .green]),
        .init(requestName: "ACG", localizationKey: "ui.category.acg", systemImage: "gamecontroller.fill", colors: [.pink, .blue]),
        .init(requestName: "影视原声", localizationKey: "ui.category.soundtrack", systemImage: "film.fill", colors: [.orange, .red]),
        .init(requestName: "学习", localizationKey: "ui.category.study", systemImage: "book.closed.fill", colors: [.green, .teal]),
        .init(requestName: "工作", localizationKey: "ui.category.work", systemImage: "laptopcomputer", colors: [.teal, .cyan]),
        .init(requestName: "放松", localizationKey: "ui.category.relax", systemImage: "leaf.fill", colors: [.mint, .blue]),
        .init(requestName: "夜晚", localizationKey: "ui.category.night", systemImage: "moon.stars.fill", colors: [.indigo, .purple]),
    ]
}
