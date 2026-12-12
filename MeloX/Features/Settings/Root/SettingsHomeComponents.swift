import SwiftUI

struct SettingsHomeSection: View {
    let section: SettingsCatalogSection

    var body: some View {
        Section(section.title) {
            ForEach(section.items, id: \.route) { item in
                NavigationLink(value: item.route) {
                    Label {
                        Text(item.title)
                    } icon: {
                        Image(systemName: item.systemImage)
                            .foregroundStyle(.tint)
                    }
                }
            }
        }
    }
}

struct SettingsResetSection: View {
    let isResetting: Bool
    let action: () -> Void

    var body: some View {
        Section {
            Button("ui.settings.reset.card.title", role: .destructive, action: action)
                .disabled(isResetting)
        }
    }
}
