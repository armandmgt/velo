// Top-level build file. Plugin versions are declared here and applied in :app.
plugins {
    id("com.android.application") version "9.2.1" apply false
    id("org.jetbrains.kotlin.plugin.serialization") version "2.4.21" apply false
    id("org.jetbrains.kotlin.plugin.compose") version "2.4.21" apply false
    // KSP runs Room's annotation processor. Since 2.3.0 it versions independently of Kotlin.
    id("com.google.devtools.ksp") version "2.3.14" apply false
}
