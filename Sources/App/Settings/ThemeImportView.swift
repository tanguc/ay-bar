import SwiftUI
import Infrastructure
import UniformTypeIdentifiers

/// Imports a colour scheme exported by iTerm2 (`.itermcolors`). More formats
/// need a parser in `ThemeRegistry`, not here.
struct ThemeImportRow: View {
    @State private var isChoosing = false
    @State private var result: (text: String, tone: SettingsNote.Tone)?

    var body: some View {
        SettingsRow(.importTheme, subtitle: "Reads .itermcolors files. ay-bar keeps its status colors.") {
            AyButton("Choose file", height: 24) { isChoosing = true }
                .accessibilityLabel("Choose a theme file")
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [UTType(filenameExtension: "itermcolors") ?? .propertyList],
                      allowsMultipleSelection: false, onCompletion: load)
        if let result {
            SettingsNote(result.text, tone: result.tone).settingsRowPadding()
        }
    }

    private func load(_ choice: Result<[URL], Error>) {
        do {
            guard let url = try choice.get().first else { return }
            guard url.startAccessingSecurityScopedResource() else {
                result = ("ay-bar can't read that file.", .error)
                return
            }
            defer { url.stopAccessingSecurityScopedResource() }
            result = ("Imported \(try ThemeRegistry.shared.importItermcolors(from: url).displayName).", .good)
        } catch {
            result = ("The import failed: \(error.localizedDescription)", .error)
        }
    }
}
