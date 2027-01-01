import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    kotlin("jvm") version "2.4.10"
    application
}

repositories { mavenCentral() }

dependencies {
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.11.0")
    implementation("org.jetbrains.kotlinx:kotlinx-datetime:0.8.0")
}

// Mihon's own search code, from a checkout at -Pmihon (v0.21.3).
val mihon = providers.gradleProperty("mihon").get()

val upstream = tasks.register<Copy>("upstream") {
    val search = "domain/src/main/java/mihon/domain/library/model/search"
    from("$mihon/$search")
    from("$mihon/app/src/main/java/mihon/feature/library/QueryNodeExtensions.kt")
    into(layout.buildDirectory.dir("upstream"))
    // The one change: Android's regex reads \s as any Unicode space, a desktop JVM only with (?U).
    filter { line -> line.replace("# Operators", "(?U)# Operators\n") }
}

sourceSets.main { kotlin.srcDir(upstream) }

java {
    sourceCompatibility = JavaVersion.VERSION_21
    targetCompatibility = JavaVersion.VERSION_21
}

kotlin { compilerOptions { jvmTarget.set(JvmTarget.JVM_21) } }

application {
    mainClass.set("MainKt")
    // Dates compare in local time; the test reads them in the same zone.
    applicationDefaultJvmArgs = listOf("-Duser.timezone=Asia/Kolkata")
}
