import SwiftUI
import Providers

/// One `Setting`, drawn by its kind: a list for a choice, a secure field for a
/// secret, a text field otherwise, with the default as its placeholder. A new
/// account and a provider's settings both draw it.
struct SettingField: View {
    let setting: Setting
    @Binding var value: String
    /// What an empty secret field says once a key is kept
    var secretPlaceholder: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            SettingsFieldLabel(text: setting.label)
            switch setting.kind {
            case .choice(let options):
                SettingsPicker(label: setting.label, selection: $value, options: options.map(\.id), height: 28) { id in
                    options.first { $0.id == id }?.label ?? id
                }
            case .secret:
                SettingsSecretField(placeholder: secretPlaceholder ?? setting.label, text: $value, label: setting.label)
            case .text, .path:
                SettingsTextField(placeholder: setting.default ?? setting.label, text: $value, label: setting.label)
            }
        }
    }
}
