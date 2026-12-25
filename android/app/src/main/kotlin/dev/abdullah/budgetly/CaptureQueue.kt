package dev.abdullah.budgetly

import android.content.Context
import org.json.JSONArray
import java.io.File

/** Somewhere to keep one text; null when there is nothing. */
interface TextStore {
    fun read(): String?
    fun write(text: String)
    fun delete()
}

/**
 * Notification texts waiting for the app to move them into its encrypted store.
 * They are kept until the app says which ones it has saved.
 *
 * [plaintext] is where versions up to 0.27.0 kept them unencrypted. Its texts
 * move into [sealed] the first time the queue is used.
 */
class CaptureQueue(private val sealed: TextStore, private val plaintext: TextStore) {
    @Synchronized
    fun pending(): List<String> {
        val queued = parse(sealed.read())
        val old = plaintext.read() ?: return queued
        // Sealed first, deleted second: a crash in between repeats the move.
        val merged = (parse(old) + queued).distinct()
        write(merged)
        plaintext.delete()
        return merged
    }

    @Synchronized
    fun add(text: String) {
        val queued = pending()
        if (text !in queued) write(queued + text)
    }

    @Synchronized
    fun remove(saved: Set<String>) {
        val left = pending().filterNot { it in saved }
        if (left.isEmpty()) sealed.delete() else write(left)
    }

    private fun write(texts: List<String>) = sealed.write(JSONArray(texts).toString())

    private fun parse(json: String?): List<String> {
        if (json == null) return emptyList()
        val array = JSONArray(json)
        return List(array.length()) { array.getString(it) }
    }

    companion object {
        private var instance: CaptureQueue? = null

        /** One per process: the listener and the app use it at the same time. */
        @Synchronized
        fun of(context: Context): CaptureQueue =
            instance ?: CaptureQueue(
                sealed = SealedFile(File(context.noBackupFilesDir, "captured_notices")),
                plaintext = PlaintextQueue(context.applicationContext),
            ).also { instance = it }
    }
}

private class PlaintextQueue(private val context: Context) : TextStore {
    private val prefs
        get() = context.getSharedPreferences(NAME, Context.MODE_PRIVATE)

    override fun read(): String? = prefs.getString("queue", null)

    override fun write(text: String) = throw UnsupportedOperationException("Read-only")

    override fun delete() {
        context.deleteSharedPreferences(NAME)
    }

    private companion object {
        const val NAME = "budgetly_capture"
    }
}
