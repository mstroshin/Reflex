package reflex.mobile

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
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewmodel.CreationExtras
import java.io.Closeable

/** Keeps one Swift Core for the activity's lifetime, across configuration changes. */
class InventoryHost(application: Application, options: LaunchOptions) : AndroidViewModel(application) {
    val inventory = Inventory(application.filesDir.path, options.reset, options.saveFailures)

    override fun onCleared() = inventory.close()
}

class MainActivity : ComponentActivity() {
    private val host by viewModels<InventoryHost> {
        object : ViewModelProvider.Factory {
            @Suppress("UNCHECKED_CAST")
            override fun <T : androidx.lifecycle.ViewModel> create(modelClass: Class<T>, extras: CreationExtras): T =
                InventoryHost(application, DebugSupport.options(intent)) as T
        }
    }
    private var debugServer: Closeable? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val inventory = host.inventory
        debugServer = DebugSupport.start(intent, inventory)
        setContent {
            MaterialTheme { InventoryNavigation(inventory) }
        }
    }

    override fun onDestroy() {
        debugServer?.close()
        super.onDestroy()
    }
}

@Composable
private fun InventoryNavigation(inventory: Inventory) {
    val detail = inventory.detail
    BackHandler(enabled = detail != null, onBack = inventory::goBack)
    if (detail == null) {
        InventoryList(inventory.list, inventory)
    } else {
        InventoryDetail(detail, inventory)
    }
}

/** A shown keyboard hides on a tap outside a text field. */
private fun Modifier.dismissKeyboardOnTap(focusManager: FocusManager) =
    pointerInput(focusManager) { detectTapGestures { focusManager.clearFocus() } }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun InventoryList(state: ListUi, inventory: Inventory) {
    val focusManager = LocalFocusManager.current
    val listState = rememberLazyListState()
    // Scrolling the list hides the keyboard.
    LaunchedEffect(listState) {
        snapshotFlow { listState.isScrollInProgress }.collect { scrolling -> if (scrolling) focusManager.clearFocus() }
    }
    Scaffold(
        modifier = Modifier.dismissKeyboardOnTap(focusManager),
        topBar = {
            TopAppBar(
                title = { Text("Inventory") },
                actions = { TextButton(onClick = inventory::reload) { Text("Reload") } },
            )
        },
    ) { padding ->
        LazyColumn(Modifier.fillMaxSize().padding(padding), state = listState) {
            state.error?.let { error ->
                item { Text(error, Modifier.padding(16.dp), color = MaterialTheme.colorScheme.error) }
            }
            items(state.products, key = { it.id }) { product ->
                ListItem(
                    headlineContent = { Text(product.name) },
                    trailingContent = { Text(product.quantity.toString()) },
                    modifier = Modifier.clickable { inventory.openProduct(product.id) },
                )
                HorizontalDivider()
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun InventoryDetail(state: DetailUi, inventory: Inventory) {
    val focusManager = LocalFocusManager.current
    Scaffold(
        modifier = Modifier.dismissKeyboardOnTap(focusManager),
        topBar = {
            TopAppBar(
                title = { Text(state.product.name) },
                navigationIcon = { TextButton(onClick = inventory::goBack) { Text("Back") } },
            )
        },
    ) { padding ->
        Column(
            modifier = Modifier.fillMaxSize().padding(padding).verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text("Saved quantity: ${state.product.quantity}")
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                OutlinedButton(
                    onClick = inventory::decrement,
                    modifier = Modifier.semantics { contentDescription = "Decrease quantity" },
                    enabled = state.canDecrement,
                ) { Text("−") }
                OutlinedTextField(
                    value = state.quantity.toString(),
                    onValueChange = { text ->
                        val quantity = if (text.isEmpty()) 0L else text.toLongOrNull()
                        quantity?.let(inventory::setQuantity)
                    },
                    modifier = Modifier.weight(1f),
                    label = { Text("Quantity") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    singleLine = true,
                    isError = state.error != null,
                )
                OutlinedButton(
                    onClick = inventory::increment,
                    modifier = Modifier.semantics { contentDescription = "Increase quantity" },
                    enabled = state.canIncrement,
                ) { Text("+") }
            }
            state.error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            // Saving ends editing, like the iOS app.
            Button(
                onClick = {
                    focusManager.clearFocus()
                    inventory.save()
                },
                enabled = state.canSave,
            ) { Text("Save quantity") }
        }
    }
}
