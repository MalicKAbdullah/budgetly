package dev.abdullah.budgetly

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.security.KeyStore
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * A text file encrypted with AES-GCM under a key that never leaves the Android
 * Keystore. The key needs no unlock: bank notifications arrive while both the
 * phone and the app are locked.
 */
class SealedFile(file: File) : TextStore {
    private val file = AtomicFile(file)

    /**
     * Null also when the text was sealed with a key this phone no longer has:
     * nothing can open it again.
     */
    override fun read(): String? {
        if (!file.baseFile.exists()) return null
        val bytes = file.readFully()
        val key = keystore().getKey(KEY_ALIAS, null) as SecretKey? ?: return null
        val cipher = Cipher.getInstance(TRANSFORMATION)
        return try {
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_BITS, bytes, 0, IV_BYTES))
            String(cipher.doFinal(bytes, IV_BYTES, bytes.size - IV_BYTES), Charsets.UTF_8)
        } catch (_: AEADBadTagException) {
            null
        }
    }

    override fun write(text: String) {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val sealed = cipher.iv + cipher.doFinal(text.toByteArray(Charsets.UTF_8))
        val stream = file.startWrite()
        try {
            stream.write(sealed)
            file.finishWrite(stream)
        } catch (e: java.io.IOException) {
            file.failWrite(stream)
            throw e
        }
    }

    override fun delete() = file.delete()

    private fun key(): SecretKey = keystore().getKey(KEY_ALIAS, null) as SecretKey? ?: createKey()

    private fun createKey(): SecretKey =
        KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, PROVIDER).run {
            init(
                KeyGenParameterSpec.Builder(
                    KEY_ALIAS,
                    KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
                )
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build(),
            )
            generateKey()
        }

    private fun keystore(): KeyStore = KeyStore.getInstance(PROVIDER).apply { load(null) }

    private companion object {
        const val PROVIDER = "AndroidKeyStore"
        const val KEY_ALIAS = "captured_notices"
        const val TRANSFORMATION = "AES/GCM/NoPadding"

        // The IV the Keystore generates for GCM, and GCM's full tag.
        const val IV_BYTES = 12
        const val TAG_BITS = 128
    }
}
