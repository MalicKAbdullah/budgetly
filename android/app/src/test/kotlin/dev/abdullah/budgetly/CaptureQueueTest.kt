package dev.abdullah.budgetly

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class CaptureQueueTest {
    private class Memory(var text: String? = null) : TextStore {
        override fun read() = text
        override fun write(text: String) {
            this.text = text
        }

        override fun delete() {
            text = null
        }
    }

    @Test
    fun `keeps every notice until the app has saved it`() {
        val queue = CaptureQueue(Memory(), Memory())
        val texts = List(200) { "PKR $it sent to ALI" }
        texts.forEach(queue::add)
        assertEquals(texts, queue.pending())
    }

    @Test
    fun `a notice repeated by the messaging app is queued once`() {
        val queue = CaptureQueue(Memory(), Memory())
        repeat(3) { queue.add("PKR 5 sent to ALI") }
        assertEquals(listOf("PKR 5 sent to ALI"), queue.pending())
    }

    @Test
    fun `a notice captured while the app was saving stays`() {
        val queue = CaptureQueue(Memory(), Memory())
        queue.add("first")
        val saved = queue.pending()
        queue.add("second")
        queue.remove(saved.toSet())
        assertEquals(listOf("second"), queue.pending())
    }

    @Test
    fun `an emptied queue leaves nothing behind`() {
        val sealed = Memory()
        val queue = CaptureQueue(sealed, Memory())
        queue.add("first")
        queue.remove(setOf("first"))
        assertNull(sealed.text)
    }

    @Test
    fun `the unencrypted queue of an older version moves over and is deleted`() {
        val plaintext = Memory("""["old one","old two"]""")
        val queue = CaptureQueue(Memory(), plaintext)
        queue.add("new")
        assertEquals(listOf("old one", "old two", "new"), queue.pending())
        assertNull(plaintext.text)
    }
}
