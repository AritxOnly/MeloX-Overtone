import SwiftUI

/// Secondary explanatory text. Used inside section footers so a note does not
/// become a setting row of its own.
struct SettingsNote: View {
    private let text: Text

    init(_ key: LocalizedStringKey) {
        text = Text(key)
    }

    init(text value: String) {
        text = Text(value)
    }

    var body: some View {
        text
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Title with an explanatory subtitle, used as the label of a setting control
/// so the explanation stays attached to what it describes.
struct SettingsControlLabel: View {
    private let title: LocalizedStringKey
    private let subtitle: String?
    private let detail: LocalizedStringKey?

    /// - Parameter detail: Longer explanation kept behind an info button so
    ///   the row stays one short line.
    init(
        _ title: LocalizedStringKey,
        subtitle: String? = nil,
        detail: LocalizedStringKey? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(title)

                if let detail {
                    SettingsDetailButton(detail)
                }
            }

            if let subtitle {
                SettingsNote(text: subtitle)
            }
        }
    }
}

/// A small info button that reveals a longer explanation in a popover.
struct SettingsDetailButton: View {
    private let detail: LocalizedStringKey
    @State private var isPresented = false

    init(_ detail: LocalizedStringKey) {
        self.detail = detail
    }

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(detail))
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            Text(detail)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 280, alignment: .leading)
                .padding(12)
        }
    }
}

/// A command presented the way macOS System Settings does it: the title and
/// an explanation on the left, a standard push button with a short verb on
/// the trailing edge. Keeps the row the same shape as the toggles and pickers
/// around it instead of turning the whole row into a large custom button.
struct SettingsActionRow: View {
    private let title: LocalizedStringKey
    private let subtitle: String?
    private let buttonTitle: LocalizedStringKey
    private let role: ButtonRole?
    private let action: () -> Void

    init(
        _ title: LocalizedStringKey,
        subtitle: String? = nil,
        button buttonTitle: LocalizedStringKey,
        role: ButtonRole? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.buttonTitle = buttonTitle
        self.role = role
        self.action = action
    }

    var body: some View {
        LabeledContent {
            Button(buttonTitle, role: role, action: action)
                .fixedSize()
        } label: {
            SettingsControlLabel(title, subtitle: subtitle)
        }
    }
}
