package com.giladtamam.zigdash

import com.giladtamam.zigdash.ShortcutOutcomes.Keep
import com.giladtamam.zigdash.ShortcutOutcomes.Word
import com.giladtamam.zigdash.ShortcutOutcomes.gateOutcomeWord
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ShortcutOutcomesTest {
    @Test
    fun everyGateOutcomeHasItsOwnWord() {
        assertEquals(Word("gatePressed", "Pressed", ok = true), gateOutcomeWord("gate_pressed"))
        assertEquals(Word("gateOpenApp", "Open ZigDash to press"), gateOutcomeWord("gate_refused"))
        assertEquals(Word("gateOpenApp", "Open ZigDash to press"), gateOutcomeWord("gate_off"))
        assertEquals(Word("gatePressAgain", "Press again", retry = true), gateOutcomeWord("gate_late"))
        assertEquals(Word("gateNoAnswer", "Not responding", retry = true), gateOutcomeWord("gate_no_answer"))
        assertEquals(Word("gateJustPressed", "Just pressed"), gateOutcomeWord("gate_elsewhere"))
    }

    @Test
    fun aPressAlreadyOnItsWayLeavesTheSurfaceAsItIs() {
        assertEquals(Keep, gateOutcomeWord("gate_busy"))
    }

    @Test
    fun otherOutcomesAreNotGateOutcomes() {
        for (o in listOf("confirmed", "unconfirmed", "sent", "unreachable", "removed", "error", "")) {
            assertNull(o, gateOutcomeWord(o))
        }
    }

    @Test
    fun onlyAPressIsShownAsDone() {
        val all = listOf("gate_pressed", "gate_refused", "gate_off", "gate_late",
            "gate_no_answer", "gate_elsewhere")
        assertEquals(listOf("gate_pressed"),
            all.filter { (gateOutcomeWord(it) as Word).ok })
    }
}
