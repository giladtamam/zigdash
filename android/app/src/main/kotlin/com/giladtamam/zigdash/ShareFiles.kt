package com.giladtamam.zigdash

import androidx.core.content.FileProvider
import java.io.File

/**
 * Sharing a picture (3.13.0, docs/design/network-map.md 4.7): Dart writes it
 * into the cache's `share/` folder and names it; nothing else of the app's
 * files can be handed out.
 */
object ShareFiles {
    const val FOLDER = "share"

    /**
     * The file called [name] inside [cacheDir]'s share folder, or null when
     * [name] is not a plain file name or would land outside that folder.
     */
    fun resolve(cacheDir: File, name: String?): File? {
        if (name.isNullOrEmpty() || name == "." || name == "..") return null
        if (name.contains('/') || name.contains('\\') || name.contains('\u0000')) return null
        val folder = File(cacheDir, FOLDER).canonicalFile
        val file = File(folder, name).canonicalFile
        return if (file.parentFile == folder) file else null
    }
}

/**
 * Hands out files of the cache's share folder only (res/xml/share_paths.xml).
 * Its own class, so a library that declares the stock provider can't clash.
 */
class ShareFileProvider : FileProvider()
