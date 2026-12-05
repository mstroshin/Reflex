package reflex.mobile

import android.app.Application
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.AndroidViewModel
import java.io.Closeable
import reflex.core.InventoryApp
import reflex.core.InventoryDetailViewModel
import reflex.core.InventoryListViewModel
import reflex.core.InventoryNavigator

class InventoryHost(application: Application) : AndroidViewModel(application) {
    val app = InventoryApp(FileInventoryRepository(application.filesDir))
}

class MainActivity : ComponentActivity() {
    private val host by viewModels<InventoryHost>()
    private var debugConnection: Closeable? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val app = host.app
        if (intent.getBooleanExtra("reflex_debug", false)) debugConnection = DebugIntrospection.start(app)
        setContent {
            MaterialTheme { InventoryNavigation(app.navigator) }
        }
    }

    override fun onDestroy() {
        debugConnection?.close()
        super.onDestroy()
    }
}

@Composable
private fun InventoryNavigation(navigator: InventoryNavigator) {
    val detail by navigator.detail.collectAsState()
    val goBack = { navigator.send(InventoryNavigator.Action.GoBack) }
    BackHandler(enabled = detail != null, onBack = goBack)
    val model = detail
    if (model == null) {
        InventoryList(navigator.list)
    } else {
        InventoryDetail(model, goBack)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun InventoryList(model: InventoryListViewModel) {
    val state by model.state.collectAsState()
    Scaffold(topBar = {
        TopAppBar(
            title = { Text("Inventory") },
            actions = { TextButton(onClick = { model.send(InventoryListViewModel.Action.Reload) }) { Text("Reload") } },
        )
    }) { padding ->
        LazyColumn(Modifier.fillMaxSize().padding(padding)) {
            state.error?.let { error ->
                item { Text(error, Modifier.padding(16.dp), color = MaterialTheme.colorScheme.error) }
            }
            items(state.products, key = { it.id }) { product ->
                ListItem(
                    headlineContent = { Text(product.name) },
                    trailingContent = { Text(product.quantity.toString()) },
                    modifier = Modifier.clickable {
                        model.send(InventoryListViewModel.Action.OpenProduct(product.id))
                    },
                )
                HorizontalDivider()
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun InventoryDetail(model: InventoryDetailViewModel, goBack: () -> Unit) {
    val state by model.state.collectAsState()
    Scaffold(topBar = {
        TopAppBar(
            title = { Text(state.product.name) },
            navigationIcon = { TextButton(onClick = goBack) { Text("Back") } },
        )
    }) { padding ->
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
                    onClick = { model.send(InventoryDetailViewModel.Action.Decrement) },
                    modifier = Modifier.semantics { contentDescription = "Decrease quantity" },
                    enabled = state.canDecrement,
                ) { Text("−") }
                OutlinedTextField(
                    value = state.quantity.toString(),
                    onValueChange = { text ->
                        val quantity = if (text.isEmpty()) 0 else text.toIntOrNull()
                        quantity?.let { model.send(InventoryDetailViewModel.Action.SetQuantity(it)) }
                    },
                    modifier = Modifier.weight(1f),
                    label = { Text("Quantity") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    singleLine = true,
                    isError = state.error != null,
                )
                OutlinedButton(
                    onClick = { model.send(InventoryDetailViewModel.Action.Increment) },
                    modifier = Modifier.semantics { contentDescription = "Increase quantity" },
                    enabled = state.canIncrement,
                ) { Text("+") }
            }
            state.error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            Button(
                onClick = { model.send(InventoryDetailViewModel.Action.Save) },
                enabled = state.canSave,
            ) { Text("Save quantity") }
        }
    }
}
