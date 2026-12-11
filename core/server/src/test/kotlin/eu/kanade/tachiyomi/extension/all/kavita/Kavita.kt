package eu.kanade.tachiyomi.extension.all.kavita

import miharchy.core.ServerSource

/** Stands for Keiyoushi's Kavita source: the enhanced tracker accepts it by this class name and reads its settings. */
class Kavita(baseUrl: String, name: String = "Kavita") : ServerSource(baseUrl, name)
