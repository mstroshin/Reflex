plugins {
    application
    kotlin("jvm")
}

kotlin { jvmToolchain(17) }

application {
    mainClass = "reflex.cli.MainKt"
    applicationName = "reflex-kotlin"
}

dependencies {
    implementation(project(":core"))
    implementation(project(":introspection"))
}
