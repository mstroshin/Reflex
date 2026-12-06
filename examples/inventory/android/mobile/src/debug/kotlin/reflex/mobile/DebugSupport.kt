package reflex.mobile

import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.util.Log
import java.io.ByteArrayOutputStream
import java.io.Closeable
import java.io.IOException
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/**
 * Debug builds read the test options from intent extras: `reflex_debug` opens the introspection
 * socket on 7332, `reflex_reset` restores the seed inventory, `reflex_save_failures` fails that many saves.
 */
internal object DebugSupport {
    private const val PORT = 7332
    private const val LIMIT = 65_536

    fun options(intent: Intent) = LaunchOptions(
        reset = intent.getBooleanExtra("reflex_reset", false),
        saveFailures = intent.getIntExtra("reflex_save_failures", 0),
    )

    /** One NDJSON request per connection. Swift answers it on the main thread, where the Core lives. */
    fun start(intent: Intent, inventory: Inventory): Closeable? {
        if (!intent.getBooleanExtra("reflex_debug", false)) return null
        val server = ServerSocket()
        val main = Handler(Looper.getMainLooper())
        thread(isDaemon = true, name = "reflex-introspection") {
            try {
                server.reuseAddress = true
                server.bind(InetSocketAddress("127.0.0.1", PORT))
                while (!server.isClosed) {
                    server.accept().use { client ->
                        try {
                            handle(client, main, inventory)
                        } catch (error: Exception) {
                            Log.w("Reflex", "Debug request failed", error)
                        }
                    }
                }
            } catch (error: IOException) {
                if (!server.isClosed) Log.w("Reflex", "Debug listener failed", error)
            } finally {
                server.close()
            }
        }
        return server
    }

    private fun handle(client: Socket, main: Handler, inventory: Inventory) {
        client.soTimeout = 5_000
        val source = client.getInputStream().buffered()
        val buffer = ByteArrayOutputStream()
        while (buffer.size() < LIMIT) {
            when (val byte = source.read()) {
                -1 -> return
                10 -> {
                    val line = buffer.toString(Charsets.UTF_8.name())
                    val response = FutureTask { inventory.introspect(line) }
                    main.post(response)
                    try {
                        client.getOutputStream().write((response.get(5, TimeUnit.SECONDS) + "\n").toByteArray())
                    } finally {
                        response.cancel(false)
                    }
                    return
                }
                else -> buffer.write(byte)
            }
        }
    }
}
