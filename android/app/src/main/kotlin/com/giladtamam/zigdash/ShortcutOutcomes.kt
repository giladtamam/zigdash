package com.giladtamam.zigdash

/**
 * What a surface (Quick Settings tile, widget, Device Controls, NFC tag)
 * shows for a gate press's outcome from the headless engine
 * (docs/design/gate-press.md §3.5, C8; lib/shortcuts/shortcut_gates.dart).
 * Pure, so every outcome is checked by a unit test.
 */
object ShortcutOutcomes {
    /** What to show for a gate outcome. */
    sealed interface GateShow

    /**
     * The word [key] (ShortcutPrefs.word, English [fallback]); [ok] when the
     * gate was pressed (not drawn as a problem); [retry] when trying again
     * may work.
     */
    data class Word(
        val key: String,
        val fallback: String,
        val ok: Boolean = false,
        val retry: Boolean = false,
    ) : GateShow

    /** A press of this gate is already on its way: the surface keeps
     *  what it shows, and the first press's result follows. */
    data object Keep : GateShow

    /** shortcut.gate.<home>.<ieee> for a gate only the app can press; any
     *  other value is the gate's own switch key (state, state_<endpoint>,
     *  trigger). */
    const val APP_ONLY = "app"

    /** Whether a shortcut picked for a device whose gate key is [gate] is
     *  picked as its gate (a widget or a tile, never Device Controls or a
     *  group widget's row). */
    fun pickedAsGate(gate: String?): Boolean = gate != null && gate != APP_ONLY

    /**
     * Whether a gate device's Device Control (its "on": the device's first
     * switch, [firstSwitch], or the trigger of a device with none) presses
     * the gate whose key is [gate]. A control is never picked as a gate: a
     * garden light on l1 of a relay whose gate is on l2 never opens it.
     */
    fun controlPresses(gate: String, firstSwitch: String?): Boolean = when {
        gate == APP_ONLY -> false
        firstSwitch == null -> gate == "trigger"
        // A whole-device gate: every state key is the gate.
        gate == "state" -> firstSwitch == "state" || firstSwitch.startsWith("state_")
        else -> firstSwitch == gate
    }

    /** A locked Quick Settings tap waits this long for the unlock. */
    const val UNLOCK_WAIT_MS = 30_000L

    fun unlockedInTime(tapAt: Long, unlockedAt: Long): Boolean =
        unlockedAt - tapAt <= UNLOCK_WAIT_MS

    /**
     * When a locked tap at [tapAt] counts, unlocked at [unlockedAt]: the
     * unlock, if it came within [UNLOCK_WAIT_MS]; else the tap itself, so a
     * gate press is past its 8 s and refused (Press again). Only gate
     * presses read the time: a lamp is switched either way.
     */
    fun tapTime(tapAt: Long, unlockedAt: Long): Long =
        if (unlockedInTime(tapAt, unlockedAt)) unlockedAt else tapAt

    /** [outcome]'s gate word, or null when it isn't a gate outcome. */
    fun gateOutcomeWord(outcome: String): GateShow? = when (outcome) {
        "gate_pressed" -> Word("gatePressed", "Pressed", ok = true)
        "gate_refused", "gate_off" -> Word("gateOpenApp", "Open ZigDash to press")
        "gate_late" -> Word("gatePressAgain", "Press again", retry = true)
        "gate_no_answer" -> Word("gateNoAnswer", "Not responding", retry = true)
        "gate_elsewhere" -> Word("gateJustPressed", "Just pressed")
        "gate_busy" -> Keep
        else -> null
    }
}
