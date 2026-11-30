package com.giladtamam.zigdash

import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.text.format.DateUtils
import org.json.JSONObject

/**
 * A Quick Settings tile for one device (docs/design/roadmap-post-2.0.md,
 * 2.1 §2 and §4). ZigDash offers [SLOTS] fixed tiles; the app assigns each
 * slot to a device. A tap goes through [ShortcutEngine]: "working…" until
 * the device confirms, then its state; problems show for 10 s.
 */
abstract class ShortcutTileService : TileService() {
    abstract val slot: Int

    private val main = Handler(Looper.getMainLooper())
    private var flash: String? = null
    private var working = false
    private val clearFlash = Runnable { flash = null; render() }

    // While the panel is open, redraw whenever the app or the engine writes
    // a new state (a shutter moving, a light switched from the dashboard).
    private val changes = android.content.SharedPreferences
        .OnSharedPreferenceChangeListener { _, key ->
            if (key != null && key.startsWith("flutter.shortcut.")) main.post { render() }
        }

    override fun onStartListening() {
        // The panel is open: start the engine now so a tap is quick.
        ShortcutEngine.warm(this)
        ShortcutPrefs.listen(this, changes)
        render()
    }

    override fun onStopListening() {
        ShortcutPrefs.unlisten(this, changes)
    }

    override fun onClick() {
        // On a locked phone, a tap first asks for the unlock (user's choice,
        // 2026-10-10: nobody holding the phone switches lights or opens
        // shutters). Device Controls are guarded by Android's own setting.
        val tappedAt = SystemClock.elapsedRealtime()
        if (isLocked) unlockAndRun { handleClick(tappedAt) } else handleClick(tappedAt)
    }

    private fun handleClick(tappedAt: Long) {
        val t = ShortcutPrefs.tile(this, slot)
        if (t != null) ShortcutPrefs.mark(this, "shortcut.used.tile")
        if (t == null) {
            openApp(Intent(this, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_ACTION, "assignTile")
                .putExtra(MainActivity.EXTRA_SLOT, slot))
            return
        }
        // A shutter has a position, not on/off: open its slider pop-up.
        if (t.cover) {
            openApp(CoverControlActivity.intent(this, t))
            return
        }
        // A gate is pressed only if the unlock came soon after the tap; the
        // unlock is then when the tap counts (C8).
        val tapAt = SystemClock.elapsedRealtime()
        if (ShortcutPrefs.gate(this, t.connectionId, t.ieee) != null &&
            !ShortcutOutcomes.unlockedInTime(tappedAt, tapAt)) {
            showFlash(ShortcutPrefs.word(this, "gatePressAgain", "Press again"))
            return
        }
        working = true
        flash = null
        render()
        val tap = System.currentTimeMillis()
        ShortcutEngine.toggle(this, t.connectionId, t.ieee, { json ->
            android.util.Log.i("ZigDashShortcuts",
                "tile $slot: ${System.currentTimeMillis() - tap} ms $json")
            val outcome = try { JSONObject(json).optString("outcome") } catch (_: Exception) { "error" }
            val gate = ShortcutOutcomes.gateOutcomeWord(outcome)
            working = false
            // A press already on its way: its own result shows; this tap's
            // "working…" goes.
            if (gate == ShortcutOutcomes.Keep) {
                render()
                return@toggle
            }
            flash = when {
                gate is ShortcutOutcomes.Word -> ShortcutPrefs.word(this, gate.key, gate.fallback)
                outcome == "confirmed" -> null
                outcome == "unreachable" -> ShortcutPrefs.word(this, "cantReach", "Can't reach home")
                outcome == "unconfirmed" -> ShortcutPrefs.word(this, "notConfirmed", "Not confirmed")
                outcome == "removed" -> ShortcutPrefs.word(this, "removed", "Removed")
                else -> ShortcutPrefs.word(this, "notConfirmed", "Not confirmed")
            }
            showFlash(flash)
        }, tapAt = tapAt, pickedAsGate = t.pickedAsGate, from = "qs")
    }

    /** Shows [word] ("Pressed" or a problem), cleared after 10 s; only the
     *  newest one clears itself. */
    private fun showFlash(word: String?) {
        flash = word
        render()
        main.removeCallbacks(clearFlash)
        if (flash != null) main.postDelayed(clearFlash, 10_000)
    }

    private fun render() {
        val tile = qsTile ?: return
        val t = ShortcutPrefs.tile(this, slot)
        if (t == null) {
            tile.icon = android.graphics.drawable.Icon.createWithResource(this, R.drawable.ic_shortcut_tile)
            tile.label = "ZigDash"
            setSubtitle(tile, ShortcutPrefs.word(this, "chooseDevice", "Choose a device"))
            tile.state = Tile.STATE_INACTIVE
            tile.updateTile()
            return
        }
        val s = ShortcutPrefs.state(this, t.connectionId, t.ieee)
        // A gate has no on or off: it is pressed, and drawn idle (C8).
        val gate = ShortcutPrefs.gate(this, t.connectionId, t.ieee) != null
        tile.label = t.name
        tile.icon = ShortcutIcons.forTile(this, t)
        setSubtitle(tile, when {
            working -> ShortcutPrefs.word(this, "working", "working…")
            flash != null -> flash
            gate -> null
            else -> withAge(s?.line, s?.at)
        })
        tile.state = if (s?.on == true && !gate) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.updateTile()
    }

    /** The last-known line, with its age once it's over a minute old. */
    private fun withAge(line: String?, at: Long?): String? {
        if (line == null || at == null) return line
        val now = System.currentTimeMillis()
        if (now - at < DateUtils.MINUTE_IN_MILLIS) return line
        val age = DateUtils.getRelativeTimeSpanString(at, now, DateUtils.MINUTE_IN_MILLIS)
        return "$line · $age"
    }

    private fun setSubtitle(tile: Tile, text: String?) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) tile.subtitle = text
    }

    private fun openApp(intent: Intent) {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(PendingIntent.getActivity(
                this, slot, intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }

    companion object {
        const val SLOTS = 4
    }
}

class ShortcutTile1 : ShortcutTileService() { override val slot = 1 }
class ShortcutTile2 : ShortcutTileService() { override val slot = 2 }
class ShortcutTile3 : ShortcutTileService() { override val slot = 3 }
class ShortcutTile4 : ShortcutTileService() { override val slot = 4 }
