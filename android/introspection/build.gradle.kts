plugins {
    `java-library`
    kotlin("jvm")
}

kotlin { jvmToolchain(17) }

dependencies {
    implementation(project(":core"))
    api("org.jetbrains.kotlinx:kotlinx-serialization-json:1.9.0")
}
