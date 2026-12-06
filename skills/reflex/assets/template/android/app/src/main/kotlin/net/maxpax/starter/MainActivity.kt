package net.maxpax.starter

import android.app.Application
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewmodel.CreationExtras
import java.io.Closeable

/** Keeps one Swift Core for the activity's lifetime, across configuration changes. */
class CoreHolder(application: Application, options: LaunchOptions) : AndroidViewModel(application) {
    val core = Core(application.filesDir.path, options.reset, options.saveFailures)

    override fun onCleared() = core.close()
}

class MainActivity : ComponentActivity() {
    private val holder by viewModels<CoreHolder> {
        object : ViewModelProvider.Factory {
            @Suppress("UNCHECKED_CAST")
            override fun <T : androidx.lifecycle.ViewModel> create(modelClass: Class<T>, extras: CreationExtras): T =
                CoreHolder(application, DebugSupport.options(intent)) as T
        }
    }
    private var debugServer: Closeable? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val core = holder.core
        debugServer = DebugSupport.start(intent, core)
        setContent {
            MaterialTheme { AppNavigation(core) }
        }
    }

    override fun onDestroy() {
        debugServer?.close()
        super.onDestroy()
    }
}

/** Shows the screen on top of the Core's stack. Add a branch for every new route. */
@Composable
private fun AppNavigation(core: Core) {
    val note = core.note
    BackHandler(enabled = note != null, onBack = core::goBack)
    if (note == null) {
        NotesScreen(core.notes, core)
    } else {
        NoteScreen(note, core)
    }
}

/** A shown keyboard hides on a tap outside a text field. */
private fun Modifier.dismissKeyboardOnTap(focusManager: FocusManager) =
    pointerInput(focusManager) { detectTapGestures { focusManager.clearFocus() } }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun NotesScreen(state: NotesUi, core: Core) {
    val focusManager = LocalFocusManager.current
    val listState = rememberLazyListState()
    // A list with a composer: scrolling the list hides the keyboard.
    LaunchedEffect(listState) {
        snapshotFlow { listState.isScrollInProgress }.collect { scrolling -> if (scrolling) focusManager.clearFocus() }
    }
    Scaffold(
        modifier = Modifier.dismissKeyboardOnTap(focusManager),
        topBar = { TopAppBar(title = { Text("Notes") }) },
        bottomBar = {
            Row(
                modifier = Modifier.fillMaxWidth().imePadding().navigationBarsPadding().padding(12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                OutlinedTextField(
                    value = state.draft,
                    onValueChange = core::setDraft,
                    modifier = Modifier.weight(1f),
                    placeholder = { Text("New note") },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { if (state.canAdd) core.add() else focusManager.clearFocus() }),
                )
                FilledIconButton(
                    onClick = core::add,
                    enabled = state.canAdd,
                    modifier = Modifier.semantics { contentDescription = "Add the note" },
                ) { Text("+") }
            }
        },
    ) { padding ->
        LazyColumn(Modifier.fillMaxSize().padding(padding), state = listState) {
            state.error?.let { error ->
                item { Text(error, Modifier.padding(16.dp), color = MaterialTheme.colorScheme.error) }
            }
            items(state.notes, key = { it.id }) { note ->
                ListItem(
                    headlineContent = { Text(note.text, maxLines = 2) },
                    modifier = Modifier.clickable {
                        focusManager.clearFocus()
                        core.openNote(note.id)
                    },
                )
                HorizontalDivider()
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun NoteScreen(state: NoteDetailUi, core: Core) {
    Scaffold(topBar = {
        TopAppBar(
            title = { Text("Note") },
            navigationIcon = { TextButton(onClick = core::goBack) { Text("Back") } },
        )
    }) { padding ->
        Column(
            modifier = Modifier.fillMaxSize().padding(padding).verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(state.note.text, style = MaterialTheme.typography.headlineSmall)
            state.error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            OutlinedButton(onClick = core::deleteNote) {
                Text("Delete note", color = MaterialTheme.colorScheme.error)
            }
        }
    }
}
