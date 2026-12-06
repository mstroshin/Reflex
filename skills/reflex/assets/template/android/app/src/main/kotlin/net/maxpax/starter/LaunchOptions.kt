package net.maxpax.starter

/** Test options from the launch intent. Release builds ignore them. */
data class LaunchOptions(val reset: Boolean = false, val saveFailures: Int = 0)
