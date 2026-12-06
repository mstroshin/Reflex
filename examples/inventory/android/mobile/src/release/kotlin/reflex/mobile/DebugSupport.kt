package reflex.mobile

import android.content.Intent
import java.io.Closeable

/** Release builds have no launch options and no debug socket. */
internal object DebugSupport {
    @Suppress("UNUSED_PARAMETER")
    fun options(intent: Intent) = LaunchOptions()

    @Suppress("UNUSED_PARAMETER")
    fun start(intent: Intent, inventory: Inventory): Closeable? = null
}
