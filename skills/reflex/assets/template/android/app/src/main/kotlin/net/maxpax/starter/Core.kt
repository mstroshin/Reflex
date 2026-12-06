package net.maxpax.starter

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import net.maxpax.starter.bridge.AppSession
import net.maxpax.starter.bridge.NoteRow
import net.maxpax.starter.bridge.NoteScreen
import net.maxpax.starter.bridge.NotesScreen
import org.swift.swiftkit.core.SwiftArena

data class NoteUi(val id: String, val text: String)

data class NotesUi(val notes: List<NoteUi>, val draft: String, val canAdd: Boolean, val error: String?)

data class NoteDetailUi(val note: NoteUi, val error: String?)

/**
 * The Swift Core seen from Compose. Every action goes to Swift, then the screens' state is copied back
 * into Compose state. Call it on the main thread only: the Swift Core is main-actor isolated.
 */
class Core(directory: String, reset: Boolean, saveFailures: Int) : AutoCloseable {
    private val arena = SwiftArena.ofConfined()
    private val session = AppSession.init(directory, reset, saveFailures.toLong(), arena)

    var notes by mutableStateOf(NotesUi(emptyList(), "", false, null))
        private set
    /** The open note, or null while the list is showing. */
    var note by mutableStateOf<NoteDetailUi?>(null)
        private set

    init {
        refresh()
    }

    fun setDraft(text: String) = send { session.setDraft(text) }
    fun add() = send { session.add() }
    fun openNote(id: String) = send { session.openNote(id) }
    fun deleteNote() = send { session.deleteNote() }
    fun goBack() = send { session.goBack() }

    /** Answers a debug introspection request; the action it runs shows up on screen too. */
    fun introspect(request: String): String = session.introspect(request).also { refresh() }

    override fun close() = arena.close()

    private fun send(action: () -> Unit) {
        action()
        refresh()
    }

    private fun refresh() {
        SwiftArena.ofConfined().use { arena ->
            notes = session.notes(arena).toUi(arena)
            note = session.note(arena).map { it.toUi(arena) }.orElse(null)
        }
    }
}

private fun NoteRow.toUi() = NoteUi(id, text)

private fun NotesScreen.toUi(arena: SwiftArena) =
    NotesUi(getNotes(arena).map { it.toUi() }, draft, isCanAdd, error.orElse(null))

private fun NoteScreen.toUi(arena: SwiftArena) = NoteDetailUi(getNote(arena).toUi(), error.orElse(null))
