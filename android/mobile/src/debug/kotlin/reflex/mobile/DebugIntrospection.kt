package reflex.mobile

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
import reflex.core.InventoryApp
import reflex.introspection.introspectionReply

internal object DebugIntrospection {
    private const val LIMIT = 65_536

    fun start(app: InventoryApp): Closeable {
        val server = ServerSocket()
        val main = Handler(Looper.getMainLooper())
        val reply = app.introspectionReply()
        thread(isDaemon = true, name = "reflex-introspection") {
            try {
                server.reuseAddress = true
                server.bind(InetSocketAddress("127.0.0.1", 7332))
                while (!server.isClosed) {
                    server.accept().use { client ->
                        try {
                            handle(client, main, reply)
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

    private fun handle(client: Socket, main: Handler, reply: (String) -> String) {
        client.soTimeout = 5_000
        val source = client.getInputStream().buffered()
        val buffer = ByteArrayOutputStream()
        while (buffer.size() < LIMIT) {
            when (val byte = source.read()) {
                -1 -> return
                10 -> {
                    val line = buffer.toString(Charsets.UTF_8.name())
                    val response = FutureTask { reply(line) }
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
