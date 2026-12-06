import DefaultBackend
// DefaultBackend picks the toolkit; the app imports it too so its conformances are visible here.
#if canImport(GtkBackend)
import GtkBackend
#elseif canImport(WinUIBackend)
import WinUIBackend
#elseif canImport(AppKitBackend)
import AppKitBackend
#endif
import AppCore
import SwiftCrossUI

@main
struct DesktopApp: App {
    @State var host = DesktopHost(options: LaunchOptions(CommandLine.arguments))

    var body: some Scene {
        WindowGroup("Starter") {
            RootView(host: host)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(16)
        }
        .defaultSize(width: 460, height: 420)
    }
}

/// Shows the screen on top of the Core's stack. Add a case for every new route.
struct RootView: View {
    var host: DesktopHost

    var body: some View {
        switch host.screen {
        case .notes:
            NotesView(host: host, state: host.notes)
        case .note(let state):
            NoteView(host: host, state: state)
        }
    }
}

struct NotesView: View {
    var host: DesktopHost
    var state: NotesViewModel.State

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Notes")
                .font(.title)
            HStack(spacing: 8) {
                TextField("New note", text: Binding(
                    get: { state.draft },
                    set: { text in
                        if text != state.draft { host.send(.setDraft(text)) }
                    }
                ))
                Button("Add") { host.send(.add) }
                    .disabled(!state.canAdd)
            }
            if let error = state.error {
                Text(error).foregroundColor(.red)
            }
            List(state.notes, id: { $0.id }, selection: Binding(
                get: { nil },
                set: { id in
                    if let id { host.send(.openNote(id: id)) }
                }
            )) { note in
                Text(note.text)
            }
        }
    }
}

struct NoteView: View {
    var host: DesktopHost
    var state: NoteViewModel.State

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button("‹ Notes") { host.send(.goBack) }
                Text("Note")
                    .font(.title)
            }
            Text(state.note.text)
            if let error = state.error {
                Text(error).foregroundColor(.red)
            }
            Button("Delete note") { host.send(.delete) }
        }
    }
}
