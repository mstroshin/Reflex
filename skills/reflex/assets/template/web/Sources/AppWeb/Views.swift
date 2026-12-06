import AppCore
import ElementaryUI

/// Shows the screen on top of the Core's stack. Add a case for every new route.
@View
struct RootView {
    @ViewEquatableIgnored var host: WebHost

    var body: some View {
        switch host.snapshot.screen {
        case .notes:
            NotesView(host: host, state: host.snapshot.notes)
        case .note(let state):
            NoteView(host: host, state: state)
        }
    }
}

@View
struct NotesView {
    @ViewEquatableIgnored var host: WebHost
    var state: NotesViewModel.State

    var body: some View {
        header(.class("bar")) {
            h1 { "Notes" }
        }
        main {
            if let error = state.error {
                p(.class("error"), .custom(name: "role", value: "alert")) { error }
            }
            ul(.class("list")) {
                ForEach(state.notes) { note in
                    li {
                        button(.class("row")) {
                            span(.class("text")) { note.text }
                            span(.class("chevron"), .custom(name: "aria-hidden", value: "true")) { "›" }
                        }
                        .onClick { host.send(NotesViewModel.Action.openNote(id: note.id)) }
                    }
                }
            }
        }
        footer(.class("composer")) {
            input(.type(.text), .custom(name: "placeholder", value: "New note"), .custom(name: "aria-label", value: "New note"))
                .bindValue(Binding(
                    get: { state.draft },
                    set: { text in
                        if text != state.draft { host.send(NotesViewModel.Action.setDraft(text)) }
                    }
                ))
                .onKeyDown { event in
                    if event.key == "Enter" { host.send(NotesViewModel.Action.add) }
                }
            button(.class("add"), .custom(name: "aria-label", value: "Add the note")) { "+" }
                .attributes(.disabled, when: !state.canAdd)
                .onClick { host.send(NotesViewModel.Action.add) }
        }
    }
}

@View
struct NoteView {
    @ViewEquatableIgnored var host: WebHost
    var state: NoteViewModel.State

    var body: some View {
        header(.class("bar")) {
            button(.class("plain back")) { "‹ Notes" }
                .onClick { host.send(AppNavigator.Action.goBack) }
            h1 { "Note" }
        }
        main {
            section(.class("card")) {
                p(.class("note-text")) { state.note.text }
            }
            if let error = state.error {
                p(.class("error"), .custom(name: "role", value: "alert")) { error }
            }
            button(.class("destructive")) { "Delete note" }
                .onClick { host.send(NoteViewModel.Action.delete) }
        }
        .onKeyDown { event in
            if event.key == "Escape" { host.send(AppNavigator.Action.goBack) }
        }
    }
}
