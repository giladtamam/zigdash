package com.giladtamam.zigdash

import android.content.Context
import org.json.JSONObject

/**
 * What the Dart side wrote for shortcuts, read from the shared_preferences
 * plugin's file (keys carry its "flutter." prefix):
 * - shortcut.tile.<slot>: {"connectionId","ieee","name"}
 * - shortcut.widget.<id>: a device widget's device, or {"kind":"scene",…}
 * - shortcut.scenes: the scenes a scene widget can run
 * - shortcut.state.<connectionId>.<ieee>: {"line","on","at"}
 * - shortcut.gate.<connectionId>.<ieee>: "1" for a gate, "app" for a gate
 *   only the app can press (drawing only; the hub decides any press)
 * - shortcut.strings: the native side's words, in the app's language.
 */
object ShortcutPrefs {
    private fun prefs(ctx: Context) =
        ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    private fun json(ctx: Context, key: String): JSONObject? =
        prefs(ctx).getString("flutter.$key", null)?.let {
            try { JSONObject(it) } catch (_: Exception) { null }
        }

    data class Tile(
        val connectionId: String, val ieee: String, val name: String,
        val cover: Boolean = false, val position: Boolean = false,
        val deviceClass: String = "",
        /** Picked as the device's gate: a tap presses the gate (C8). */
        val pickedAsGate: Boolean = false,
    ) {
        /** The tile and widget icon for this kind of device. */
        val icon: Int get() = when (deviceClass) {
            "cover" -> R.drawable.w_ic_cover
            "light", "colorLight" -> R.drawable.w_ic_light
            "switchPlug" -> R.drawable.w_ic_plug
            "contact" -> R.drawable.w_ic_door
            "leakSmoke" -> R.drawable.w_ic_drop
            "climate", "motion" -> R.drawable.w_ic_sensor
            else -> R.drawable.ic_shortcut_tile
        }
    }

    /** A device offered to Device Controls (shortcut.controls). */
    data class ControlEntry(
        val connectionId: String, val home: String, val ieee: String,
        val name: String, val cls: String, val kind: String, val position: Boolean,
    ) {
        val id: String get() = "$connectionId/$ieee"
    }

    fun controls(ctx: Context): List<ControlEntry> {
        val raw = prefs(ctx).getString("flutter.shortcut.controls", null) ?: return emptyList()
        return try {
            val list = org.json.JSONArray(raw)
            (0 until list.length()).map { i ->
                val o = list.getJSONObject(i)
                ControlEntry(o.optString("connectionId"), o.optString("home"),
                    o.optString("ieee"), o.optString("name"), o.optString("class"),
                    o.optString("kind"), o.optBoolean("position"))
            }
        } catch (_: Exception) { emptyList() }
    }

    /** The device home-screen widget [id] shows (shortcut.widget.<id>). */
    fun widget(ctx: Context, id: Int): Tile? = json(ctx, "shortcut.widget.$id")
        // Only a device widget's pref; scene and group widgets name a kind.
        ?.takeIf { it.optString("kind").let { k -> k.isEmpty() || k == "device" } }?.let {
        Tile(it.optString("connectionId"), it.optString("ieee"), it.optString("name"),
            it.optBoolean("cover"), it.optBoolean("position"), it.optString("class"),
            it.optBoolean("pickedAsGate"))
    }

    /**
     * Assigns [e] to widget [id], in the same format as a tile slot. A
     * gate's device is picked as its gate (the only place this is written).
     */
    fun setWidget(ctx: Context, id: Int, e: ControlEntry) {
        val o = JSONObject()
            .put("connectionId", e.connectionId).put("ieee", e.ieee).put("name", e.name)
            .put("class", e.cls)
        if (e.kind == "cover") o.put("cover", true)
        if (e.position) o.put("position", true)
        if (gate(ctx, e.connectionId, e.ieee) == GATE_PRESS) o.put("pickedAsGate", true)
        prefs(ctx).edit().putString("flutter.shortcut.widget.$id", o.toString()).apply()
    }

    const val GATE_PRESS = "1"
    const val GATE_APP_ONLY = "app"

    /**
     * Whether device [ieee] is a gate: [GATE_PRESS], [GATE_APP_ONLY] (step-by-step
     * with no sensor: only the app presses it), or null. For drawing only.
     */
    fun gate(ctx: Context, connectionId: String, ieee: String): String? =
        prefs(ctx).getString("flutter.shortcut.gate.$connectionId.${ieee.lowercase()}", null)

    /** A scene offered to the scene widget's picker (shortcut.scenes). */
    data class SceneEntry(
        val connectionId: String, val home: String, val sceneId: String, val name: String,
    )

    fun scenes(ctx: Context): List<SceneEntry> {
        val raw = prefs(ctx).getString("flutter.shortcut.scenes", null) ?: return emptyList()
        return try {
            val list = org.json.JSONArray(raw)
            (0 until list.length()).map { i ->
                val o = list.getJSONObject(i)
                SceneEntry(o.optString("connectionId"), o.optString("home"),
                    o.optString("sceneId"), o.optString("name"))
            }
        } catch (_: Exception) { emptyList() }
    }

    /**
     * The scene home-screen widget [id] runs, named as the app now names it
     * (a rename reaches the widget without setting it up again).
     */
    fun sceneWidget(ctx: Context, id: Int): SceneEntry? = json(ctx, "shortcut.widget.$id")
        ?.takeIf { it.optString("kind") == "scene" }?.let { w ->
            val conn = w.optString("connectionId")
            val sceneId = w.optString("sceneId")
            scenes(ctx).firstOrNull { it.connectionId == conn && it.sceneId == sceneId }
                ?: SceneEntry(conn, "", sceneId, w.optString("name"))
        }

    /** A group offered to the group widget's picker (shortcut.groups), or a
     *  group widget's own devices and scenes. */
    data class GroupEntry(
        val connectionId: String, val home: String, val dashboard: String, val name: String,
        val ieees: List<String>, val scenes: List<String>,
        /** Its section's id (or "dashboard:<id>"), in the picker's list only. */
        val id: String = "",
        /** Of [ieees], the gates' devices picked as their gate (C8). */
        val gates: List<String> = emptyList(),
    )

    private fun strings(a: org.json.JSONArray?): List<String> =
        if (a == null) emptyList() else (0 until a.length()).map { a.optString(it) }

    fun groups(ctx: Context): List<GroupEntry> {
        val raw = prefs(ctx).getString("flutter.shortcut.groups", null) ?: return emptyList()
        return try {
            val list = org.json.JSONArray(raw)
            (0 until list.length()).map { i ->
                val o = list.getJSONObject(i)
                GroupEntry(o.optString("connectionId"), o.optString("home"),
                    o.optString("dashboard"), o.optString("name"),
                    strings(o.optJSONArray("ieees")), strings(o.optJSONArray("scenes")),
                    o.optString("id"))
            }
        } catch (_: Exception) { emptyList() }
    }

    fun groupWidget(ctx: Context, id: Int): GroupEntry? = json(ctx, "shortcut.widget.$id")
        ?.takeIf { it.optString("kind") == "group" }?.let {
            GroupEntry(it.optString("connectionId"), "", "", it.optString("name"),
                strings(it.optJSONArray("ieees")), strings(it.optJSONArray("scenes")),
                gates = strings(it.optJSONArray("gates")))
        }

    fun setGroupWidget(ctx: Context, id: Int, g: GroupEntry) {
        val o = JSONObject().put("kind", "group")
            .put("connectionId", g.connectionId).put("name", g.name)
            .put("ieees", org.json.JSONArray(g.ieees)).put("scenes", org.json.JSONArray(g.scenes))
        // A gate's device in the group is picked as its gate.
        val gates = g.ieees.filter { gate(ctx, g.connectionId, it) == GATE_PRESS }
        if (gates.isNotEmpty()) o.put("gates", org.json.JSONArray(gates))
        prefs(ctx).edit().putString("flutter.shortcut.widget.$id", o.toString()).apply()
    }

    /** Device [ieee] of Home [connectionId] as Device Controls offer it. */
    fun control(ctx: Context, connectionId: String, ieee: String): ControlEntry? =
        controls(ctx).firstOrNull { it.connectionId == connectionId && it.ieee == ieee }

    /** Scene [sceneId]'s current name, if the app still has it. */
    fun sceneName(ctx: Context, connectionId: String, sceneId: String): String? =
        scenes(ctx).firstOrNull { it.connectionId == connectionId && it.sceneId == sceneId }?.name

    fun setSceneWidget(ctx: Context, id: Int, e: SceneEntry) {
        val o = JSONObject().put("kind", "scene")
            .put("connectionId", e.connectionId).put("sceneId", e.sceneId).put("name", e.name)
        prefs(ctx).edit().putString("flutter.shortcut.widget.$id", o.toString()).apply()
    }

    fun removeWidget(ctx: Context, id: Int) =
        prefs(ctx).edit().remove("flutter.shortcut.widget.$id").apply()

    /** A shutter's position or a light's brightness, 0–100, if known. */
    fun level(ctx: Context, connectionId: String, ieee: String): Int? =
        json(ctx, "shortcut.state.$connectionId.$ieee")?.let {
            if (it.has("level")) it.optInt("level") else null
        }

    data class State(val line: String?, val on: Boolean?, val at: Long?)

    fun tile(ctx: Context, slot: Int): Tile? = json(ctx, "shortcut.tile.$slot")?.let {
        Tile(it.optString("connectionId"), it.optString("ieee"), it.optString("name"),
            it.optBoolean("cover"), it.optBoolean("position"), it.optString("class"),
            it.optBoolean("pickedAsGate"))
    }

    /** The shutter position (0–100) in the stored state payload, if any. */
    fun position(ctx: Context, connectionId: String, ieee: String): Int? =
        json(ctx, "shortcut.state.$connectionId.$ieee")?.optString("payload")?.let {
            try {
                val p = JSONObject(it)
                if (p.has("position")) p.optInt("position") else null
            } catch (_: Exception) { null }
        }

    fun state(ctx: Context, connectionId: String, ieee: String): State? =
        json(ctx, "shortcut.state.$connectionId.$ieee")?.let {
            State(
                it.optString("line").ifEmpty { null },
                if (it.has("on")) it.optBoolean("on") else null,
                if (it.has("at")) it.optLong("at") else null,
            )
        }

    /**
     * Notes a shortcut use for the app's opt-in analytics (shortcut_usage.dart
     * sends and clears it when the app next starts). [onlyOnce] keeps a
     * note that's already there.
     */
    fun mark(ctx: Context, key: String, onlyOnce: Boolean = false) {
        val p = prefs(ctx)
        if (onlyOnce && p.contains("flutter.$key")) return
        p.edit().putString("flutter.$key", "1").apply()
    }

    fun listen(ctx: Context, l: android.content.SharedPreferences.OnSharedPreferenceChangeListener) =
        prefs(ctx).registerOnSharedPreferenceChangeListener(l)

    fun unlisten(ctx: Context, l: android.content.SharedPreferences.OnSharedPreferenceChangeListener) =
        prefs(ctx).unregisterOnSharedPreferenceChangeListener(l)

    /** The app's word for [key], or the English fallback. */
    /** Whether the NFC tag with this serial number is turned off (3.3). */
    fun nfcTagOff(ctx: Context, serial: String): Boolean {
        if (serial.isEmpty()) return false
        val raw = prefs(ctx).getString("flutter.nfc.tags", null) ?: return false
        return try {
            val a = org.json.JSONArray(raw)
            (0 until a.length()).any {
                val o = a.getJSONObject(it)
                o.optString("serial") == serial && o.optBoolean("off")
            }
        } catch (_: org.json.JSONException) {
            false
        }
    }

    /** A tag's name from the app's list of tags (3.3); empty when not listed. */
    fun nfcTagLabel(ctx: Context, id: String): String {
        if (id.isEmpty()) return ""
        val raw = prefs(ctx).getString("flutter.nfc.tags", null) ?: return ""
        return try {
            val a = org.json.JSONArray(raw)
            (0 until a.length()).map { a.getJSONObject(it) }
                .firstOrNull { it.optString("serial") == id }?.optString("label").orEmpty()
        } catch (_: org.json.JSONException) {
            ""
        }
    }

    /** When a tag was last tapped, for the app's list of tags (3.3). */
    fun nfcTagTapped(ctx: Context, serial: String) {
        if (serial.isEmpty()) return
        prefs(ctx).edit()
            .putString("flutter.nfc.tap.$serial", System.currentTimeMillis().toString())
            .apply()
    }

    fun word(ctx: Context, key: String, fallback: String): String =
        json(ctx, "shortcut.strings")?.optString(key)?.ifEmpty { null } ?: fallback
}
