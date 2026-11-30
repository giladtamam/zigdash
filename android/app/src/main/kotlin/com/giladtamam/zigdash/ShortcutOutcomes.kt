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
