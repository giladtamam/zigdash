package com.giladtamam.zigdash

import com.giladtamam.zigdash.ShortcutOutcomes.Keep
import com.giladtamam.zigdash.ShortcutOutcomes.Word
import com.giladtamam.zigdash.ShortcutOutcomes.controlPresses
import com.giladtamam.zigdash.ShortcutOutcomes.gateOutcomeWord
import com.giladtamam.zigdash.ShortcutOutcomes.pickedAsGate
import com.giladtamam.zigdash.ShortcutOutcomes.unlockedInTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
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

    @Test
    fun aWidgetOrTilePickIsTheGateOnlyWhereAShortcutMayPressIt() {
        assertTrue(pickedAsGate("state_l2"))
        assertTrue(pickedAsGate("state"))
        assertTrue(pickedAsGate("trigger"))
        assertFalse(pickedAsGate("app"))
        assertFalse(pickedAsGate(null))
    }

    @Test
    fun aDeviceControlPressesOnlyOnTheGatesOwnSwitch() {
        // A garden light on l1 of a relay whose gate is on l2.
        assertFalse(controlPresses("state_l2", "state_l1"))
        assertTrue(controlPresses("state_l1", "state_l1"))
        // A whole-device gate: every state key.
        assertTrue(controlPresses("state", "state"))
        assertTrue(controlPresses("state", "state_l1"))
        // A controller: its trigger, when it has no switch.
        assertTrue(controlPresses("trigger", null))
        assertFalse(controlPresses("trigger", "state"))
        assertFalse(controlPresses("state_l2", null))
        // Only the app.
        assertFalse(controlPresses("app", "state"))
        assertFalse(controlPresses("app", null))
    }

    @Test
    fun aLockedTileWaitsThirtySecondsForTheUnlock() {
        assertTrue(unlockedInTime(1_000L, 31_000L))
        assertFalse(unlockedInTime(1_000L, 31_001L))
        // In time: the unlock is the tap; later: the tap itself, so a gate
        // press is past its 8 s.
        assertEquals(31_000L, ShortcutOutcomes.tapTime(1_000L, 31_000L))
        assertEquals(1_000L, ShortcutOutcomes.tapTime(1_000L, 31_001L))
    }
}
