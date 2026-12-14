package com.ondsc.trevix

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Person
import android.app.RemoteInput
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.media.AudioAttributes
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Shader
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.util.LruCache
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

/**
 * Avisos al instante: un aviso de Firebase (TrevixMessagingService) o, sin Firebase, PushService cada pocos segundos
 * consultan GET me/push y aquí se convierten en notificaciones del sistema (una por chat con sus últimos mensajes, y
 * una por cada aviso de actividad).
 * El token de la sesión llega desde Flutter (MainActivity) y se guarda en las preferencias privadas de la app.
 */
object Push {
    // El sonido de un canal no se puede cambiar después de crearlo: los tonos propios usan canales nuevos.
    const val CHANNEL_MESSAGES = "trevix_mensajes_tono"
    const val CHANNEL_ACTIVITY = "trevix_actividad_tono"
    const val CHANNEL_CALLS = "trevix_llamadas_tono"
    const val CHANNEL_CALL_ONGOING = "trevix_llamada_en_curso"
    private val OLD_CHANNELS = listOf("trevix_mensajes", "trevix_actividad", "trevix_llamadas")
    const val CHANNEL_SERVICE = "trevix_conexion"
    const val SERVICE_ID = 7000
    const val KEY_REPLY = "reply"
    const val EXTRA_CONVERSATION = "conversation_id"
    private const val TAG_ACTIVITY = "actividad"
    private const val GROUP_ACTIVITY = "trevix_activity_group"
    private const val TAG_BROADCAST = "trevix"
    private const val TAG_PRIVATE = "privado"
    private const val TAG_CALL = "llamada"
    private const val PREFS = "trevix_push"
    private const val COLOR = 0xFF8B5CF6.toInt()

    @Volatile var appVisible = false
    @Volatile var activeChat = 0L

    private class Line(val sender: String, val text: String, val time: Long)

    private val history = HashMap<Long, MutableList<Line>>()
    private val avatars = LruCache<String, Bitmap>(40)

    fun prefs(c: Context): SharedPreferences = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun token(c: Context) = prefs(c).getString("token", null)
    private fun api(c: Context) = prefs(c).getString("api", null)

    fun enabled(c: Context) = prefs(c).getBoolean("enabled", false) && !token(c).isNullOrEmpty() && !api(c).isNullOrEmpty()

    /** Otra cuenta (otro token) empieza de cero: sin cursores, no avisa de lo que ya existía. */
    fun configure(c: Context, token: String, api: String) {
        val p = prefs(c)
        val e = p.edit()
        if (p.getString("token", null) != token) {
            e.remove("n").remove("m").remove("f").remove("r").remove("uid").remove("seen")
            synchronized(history) { history.clear() }
        }
        e.putString("token", token).putString("api", api).putBoolean("enabled", true).apply()
    }

    /** forget: al cerrar sesión se borran el token, los cursores y la clave de los chats cifrados. */
    fun disable(c: Context, forget: Boolean) {
        if (forget) {
            prefs(c).edit().clear().apply()
            E2ee.clearMemory()
        } else {
            prefs(c).edit().putBoolean("enabled", false).apply()
        }
    }

    class Result(val code: Int, val body: String)

    fun request(c: Context, method: String, path: String, json: JSONObject? = null): Result {
        val conn = URL(api(c) + path).openConnection() as HttpURLConnection
        try {
            conn.requestMethod = method
            conn.connectTimeout = 15_000
            conn.readTimeout = 20_000
            conn.setRequestProperty("Accept", "application/json")
            conn.setRequestProperty("Authorization", "Bearer " + token(c))
            conn.setRequestProperty("X-Trevix-Background", "1")
            if (json != null) {
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/json; charset=utf-8")
                conn.outputStream.use { it.write(json.toString().toByteArray(Charsets.UTF_8)) }
            }
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            return Result(code, stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() } ?: "")
        } finally {
            conn.disconnect()
        }
    }

    /**
     * Una consulta: guarda los cursores nuevos y muestra lo que llegó. Devuelve false si la sesión ya no vale.
     * Una a la vez (Firebase y PushService pueden coincidir): la siguiente parte de los cursores ya guardados.
     */
    @Synchronized
    fun poll(c: Context): Boolean {
        val p = prefs(c)
        val since = p.getString("r", "") ?: ""
        val path = if (since.isEmpty()) "me/push" else
            "me/push?n=${p.getLong("n", 0)}&m=${p.getLong("m", 0)}&f=${p.getLong("f", 0)}&r=" + URLEncoder.encode(since, "UTF-8")
        val res = request(c, "GET", path)
        if (res.code == 401) return false
        if (res.code != 200) throw IllegalStateException("HTTP ${res.code}")
        val root = JSONObject(res.body)
        val meta = root.optJSONObject("meta")
        val cursor = meta?.optJSONObject("cursor") ?: return true
        p.edit()
            .putLong("uid", meta.optLong("uid"))
            .putLong("n", cursor.optLong("n"))
            .putLong("m", cursor.optLong("m"))
            .putLong("f", cursor.optLong("f"))
            .putString("r", cursor.optString("r"))
            .apply()
        if (since.isEmpty()) return true
        val items = root.optJSONArray("data") ?: return true
        for (i in 0 until items.length()) {
            try {
                show(c, items.getJSONObject(i))
            } catch (_: Exception) {
            }
        }
        if (items.length() > 0) MainActivity.forwardActivitySync()
        return true
    }

    /** Mensajes/actividad que llegaron dentro del aviso de Firebase (mismo formato que GET me/push). */
    @Synchronized
    fun showInline(c: Context, json: String) {
        // Si aún no hay cursor local, inicializarlo sin mostrar histórico y luego sí pintar lo nuevo del push.
        if (prefs(c).getString("r", "").isNullOrEmpty()) {
            try {
                poll(c)
            } catch (_: Exception) {
            }
            if (prefs(c).getString("r", "").isNullOrEmpty()) return
        }
        val items = try {
            JSONArray(json)
        } catch (_: Exception) {
            return
        }
        for (i in 0 until items.length()) {
            try {
                show(c, items.getJSONObject(i))
            } catch (_: Exception) {
            }
        }
        if (items.length() > 0) MainActivity.forwardActivitySync()
    }

    /** Claves ya mostradas (las últimas 80): lo que llegó dentro del aviso no se repite al consultar GET me/push. */
    private fun firstTime(c: Context, key: String): Boolean {
        if (key.isEmpty()) return true
        val p = prefs(c)
        val seen = (p.getString("seen", "") ?: "").split(' ').filter { it.isNotEmpty() }
        if (key in seen) return false
        p.edit().putString("seen", (seen.takeLast(79) + key).joinToString(" ")).apply()
        return true
    }

    private fun JSONObject.str(key: String) = if (isNull(key)) "" else optString(key)

    private fun manager(c: Context) = c.getSystemService(NotificationManager::class.java)

    /** Tonos propios (res/raw): chats, actividad y llamadas. */
    private fun tone(c: Context, channel: String): Uri {
        val raw = when (channel) {
            CHANNEL_MESSAGES -> R.raw.trevix_mensaje
            CHANNEL_CALLS -> R.raw.trevix_llamada
            else -> R.raw.trevix_aviso
        }
        return Uri.parse("android.resource://${c.packageName}/$raw")
    }

    @Volatile private var channelsReady = false

    fun ensureChannels(c: Context) {
        if (Build.VERSION.SDK_INT < 26 || channelsReady) return
        val nm = manager(c)
        for (old in OLD_CHANNELS) nm.deleteNotificationChannel(old)
        val chat = AudioAttributes.Builder()
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_COMMUNICATION_INSTANT)
            .build()
        val activity = AudioAttributes.Builder()
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .build()
        val call = AudioAttributes.Builder()
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
            .build()
        nm.createNotificationChannels(listOf(
            NotificationChannel(CHANNEL_MESSAGES, "Mensajes", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Mensajes y reacciones en tus chats"
                setSound(tone(c, CHANNEL_MESSAGES), chat)
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 120, 80, 120)
            },
            NotificationChannel(CHANNEL_ACTIVITY, "Actividad", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Me gusta, comentarios, menciones, seguidores y avisos de TREVIX"
                setSound(tone(c, CHANNEL_ACTIVITY), activity)
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 90)
            },
            NotificationChannel(CHANNEL_CALLS, "Llamadas", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Llamadas y videollamadas entrantes"
                setSound(tone(c, CHANNEL_CALLS), call)
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 400, 200, 400, 200, 400)
                setBypassDnd(true)
            },
            NotificationChannel(CHANNEL_CALL_ONGOING, "Llamada en curso", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Aviso fijo mientras estás en una llamada (colgar y volver a la llamada)"
                setShowBadge(false)
            },
            NotificationChannel(CHANNEL_SERVICE, "Conexión en segundo plano", NotificationManager.IMPORTANCE_MIN).apply {
                description = "Mantiene TREVIX atento a tus mensajes y avisos con la app cerrada"
                setShowBadge(false)
            },
        ))
        channelsReady = true
    }

    /** Llamada LiveKit entrante: notificación de alta prioridad que abre la app. */
    fun showIncomingCall(c: Context, sessionId: String, kind: String, callerName: String, link: String, avatarUrl: String = "") {
        if (sessionId.isEmpty()) return
        ensureChannels(c)
        val title = callerName.ifEmpty { "TREVIX" }
        val text = if (kind == "video") "Videollamada entrante" else "Llamada entrante"
        val openLink = link.ifEmpty { "livekit-call.php?id=$sessionId" }
        val content = open(c, openLink, sessionId.hashCode())
        // Pantalla completa sobre el bloqueo: MainActivity enciende la pantalla y se muestra encima (setCallWindow).
        val fullScreen = Intent(Intent.ACTION_VIEW, Uri.parse("trevix://open/$openLink"), c, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val fullPi = PendingIntent.getActivity(
            c,
            sessionId.hashCode() + 17,
            fullScreen,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        // «Contestar» abre la app y contesta sola (desde un receiver Android 12+ no deja abrir pantallas).
        val answer = Intent(Intent.ACTION_VIEW, Uri.parse("trevix://open/livekit-call.php?id=$sessionId&answer=1"), c, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val answerPi = PendingIntent.getActivity(
            c,
            sessionId.hashCode() + 3,
            answer,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val declineExtras = android.os.Bundle().apply {
            putString(LiveKitCallReceiver.EXTRA_SESSION, sessionId)
        }
        val declinePi = PendingIntent.getBroadcast(
            c,
            sessionId.hashCode() + 5,
            Intent(c, LiveKitCallReceiver::class.java).setAction(LiveKitCallReceiver.ACTION_DECLINE).putExtras(declineExtras),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val shownAt = System.currentTimeMillis()
        fun post(avatar: Bitmap?) {
            val b = builder(c, CHANNEL_CALLS)
                .setContentTitle(title)
                .setContentText(text)
                .setAutoCancel(false)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setCategory(Notification.CATEGORY_CALL)
                .setPriority(Notification.PRIORITY_MAX)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setWhen(shownAt)
                .setShowWhen(true)
                .setContentIntent(content)
                .setFullScreenIntent(fullPi, true)
                .setTimeoutAfter(120_000)
            if (avatar != null) b.setLargeIcon(avatar)
            if (Build.VERSION.SDK_INT >= 31) {
                // Estilo de llamada del sistema: botones verde/rojo con foto de quien llama.
                val person = Person.Builder().setName(title).setImportant(true)
                    .apply { if (avatar != null) setIcon(Icon.createWithBitmap(avatar)) }
                    .build()
                b.setStyle(Notification.CallStyle.forIncomingCall(person, declinePi, answerPi))
                b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            } else {
                b.setStyle(Notification.BigTextStyle().bigText(text))
                b.addAction(Notification.Action.Builder(null, "Contestar", answerPi).build())
                b.addAction(Notification.Action.Builder(null, "Rechazar", declinePi).build())
            }
            manager(c).notify(TAG_CALL, sessionId.hashCode(), b.build())
        }
        post(avatars.get(avatarUrl))
        if (avatarUrl.isNotEmpty() && avatars.get(avatarUrl) == null) {
            Thread {
                val bmp = avatar(avatarUrl) ?: return@Thread
                // Solo si la llamada sigue sonando.
                val live = manager(c).activeNotifications.any { it.tag == TAG_CALL && it.id == sessionId.hashCode() }
                if (live) post(bmp)
            }.start()
        }
        if (!appVisible) CallRing.start(c, sessionId)
        c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString("pending_livekit_call", sessionId)
            .putString("pending_livekit_kind", kind)
            .putString("pending_livekit_name", callerName)
            .putString("pending_livekit_link", openLink)
            .apply()
    }

    fun cancelIncomingCall(c: Context, sessionId: String) {
        CallRing.stop()
        manager(c).cancel(TAG_CALL, sessionId.hashCode())
    }

    fun consumePendingLiveKitCall(c: Context): Pair<String, android.os.Bundle>? {
        val p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val id = p.getString("pending_livekit_call", null) ?: return null
        val meta = android.os.Bundle().apply {
            putString("kind", p.getString("pending_livekit_kind", ""))
            putString("caller_name", p.getString("pending_livekit_name", ""))
            putString("trevix_link", p.getString("pending_livekit_link", ""))
        }
        p.edit()
            .remove("pending_livekit_call")
            .remove("pending_livekit_kind")
            .remove("pending_livekit_name")
            .remove("pending_livekit_link")
            .apply()
        return id to meta
    }

    @Suppress("DEPRECATION")
    fun builder(c: Context, channel: String): Notification.Builder {
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, channel) else Notification.Builder(c)
        b.setSmallIcon(R.drawable.ic_stat_trevix).setColor(COLOR)
        if (Build.VERSION.SDK_INT < 26) {
            b.setPriority(
                when (channel) {
                    CHANNEL_SERVICE -> Notification.PRIORITY_MIN
                    CHANNEL_CALL_ONGOING -> Notification.PRIORITY_LOW
                    else -> Notification.PRIORITY_HIGH
                },
            )
            if (channel != CHANNEL_SERVICE && channel != CHANNEL_CALL_ONGOING) {
                b.setDefaults(Notification.DEFAULT_LIGHTS or Notification.DEFAULT_VIBRATE)
                b.setSound(tone(c, channel))
            }
        }
        return b
    }

    /** Abre la pantalla de la app (trevix://open/<link>, lo resuelve lib/core/deeplinks.dart). */
    fun open(c: Context, link: String, code: Int): PendingIntent {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("trevix://open/$link"), c, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(c, code, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun show(c: Context, item: JSONObject) {
        val kind = item.str("kind")
        val conversation = item.optLong("conversation_id")
        val chat = kind == "message" || kind == "reaction"
        if (!firstTime(c, item.str("key"))) return
        if (chat && appVisible && conversation == activeChat) return
        ensureChannels(c)
        val title = item.str("title").ifEmpty { "TREVIX" }
        val clear = item.optJSONObject("e2ee")?.let { E2ee.summary(c, conversation, it) }
        val text = when {
            clear == null -> item.str("text")
            kind == "reaction" -> "Reaccionó ${item.str("emoji")} a tu mensaje: «$clear»"
            else -> item.str("prefix") + clear
        }
        val avatar = avatar(item.str("avatar_url"))
        val link = item.str("link").ifEmpty { "notifications.php" }
        if (kind == "private") {
            showPrivate(c, title, text, link)
            return
        }
        if (kind == "message") {
            showMessage(c, conversation, title, text, avatar, link, item.optBoolean("encrypted"))
            return
        }
        val key = item.str("key")
        if (chat) {
            val b = builder(c, CHANNEL_MESSAGES)
                .setContentTitle(title)
                .setContentText(text)
                .setStyle(Notification.BigTextStyle().bigText(text))
                .setAutoCancel(true)
                .setWhen(System.currentTimeMillis())
                .setShowWhen(true)
                .setCategory(Notification.CATEGORY_MESSAGE)
                .setContentIntent(open(c, link, key.hashCode()))
            if (avatar != null) b.setLargeIcon(avatar)
            manager(c).notify("chat:$conversation", key.hashCode(), b.build())
            return
        }
        showActivity(c, item, title, text, avatar, link, key)
    }

    /** Seguidores, likes, comentarios…: foto grande, texto natural y agrupadas. */
    private fun showActivity(
        c: Context,
        item: JSONObject,
        title: String,
        text: String,
        avatarBmp: Bitmap?,
        link: String,
        key: String,
    ) {
        val headline = item.str("headline").ifEmpty { "$title $text".trim() }
        val type = item.str("type")
        val contentTitle = when {
            type == "follow" || type == "follow_accepted" || type == "follow_request" -> title
            title.isNotEmpty() && title != "TREVIX" -> title
            else -> "TREVIX"
        }
        val contentText = when {
            type == "follow" -> text.ifEmpty { "te ha seguido." }
            type == "follow_request" -> text.ifEmpty { "quiere seguirte." }
            text.isNotEmpty() -> text
            else -> headline
        }
        val now = System.currentTimeMillis()
        val id = key.hashCode()
        val openPi = open(c, link.ifEmpty { "notifications.php" }, id)
        fun post(bmp: Bitmap?) {
            val b = builder(c, CHANNEL_ACTIVITY)
                .setContentTitle(contentTitle)
                .setContentText(contentText)
                .setStyle(
                    Notification.BigTextStyle()
                        .bigText(contentText)
                        .setBigContentTitle(contentTitle)
                        .setSummaryText(
                            when (type) {
                                "follow", "follow_accepted" -> "Nuevo seguidor"
                                "follow_request" -> "Solicitud"
                                "like", "comment_like", "note_like", "profile_photo_like" -> "Me gusta"
                                "comment", "reply", "profile_photo_comment" -> "Comentario"
                                "mention", "story_mention" -> "Mención"
                                "live_started" -> "En vivo"
                                else -> "Actividad"
                            },
                        ),
                )
                .setAutoCancel(true)
                .setOnlyAlertOnce(true)
                .setWhen(now)
                .setShowWhen(true)
                .setCategory(Notification.CATEGORY_SOCIAL)
                .setGroup(GROUP_ACTIVITY)
                .setContentIntent(openPi)
            if (bmp != null) b.setLargeIcon(bmp)
            if (Build.VERSION.SDK_INT >= 28 && bmp != null) {
                val person = Person.Builder()
                    .setName(contentTitle)
                    .setIcon(Icon.createWithBitmap(bmp))
                    .setImportant(true)
                    .build()
                b.addPerson(person)
            }
            val actionIcon = Icon.createWithResource(c, R.drawable.ic_stat_trevix)
            b.addAction(Notification.Action.Builder(actionIcon, "Abrir", openPi).build())
            manager(c).notify(TAG_ACTIVITY, id, b.build())
            postActivitySummary(c)
        }
        post(avatarBmp)
        val avatarUrl = item.str("avatar_url")
        if (avatarUrl.isNotEmpty() && avatarBmp == null) {
            Thread {
                val bmp = avatar(avatarUrl) ?: return@Thread
                val live = manager(c).activeNotifications.any { it.tag == TAG_ACTIVITY && it.id == id }
                if (live) post(bmp)
            }.start()
        }
    }

    /** Resumen del grupo de actividad (Android 7+). */
    private fun postActivitySummary(c: Context) {
        if (Build.VERSION.SDK_INT < 24) return
        val active = manager(c).activeNotifications.count { it.tag == TAG_ACTIVITY && it.notification.group == GROUP_ACTIVITY }
        if (active < 2) {
            manager(c).cancel(TAG_ACTIVITY, GROUP_ACTIVITY.hashCode())
            return
        }
        val summary = builder(c, CHANNEL_ACTIVITY)
            .setContentTitle("TREVIX")
            .setContentText("$active avisos nuevos")
            .setStyle(Notification.InboxStyle().setSummaryText("$active avisos nuevos"))
            .setGroup(GROUP_ACTIVITY)
            .setGroupSummary(true)
            .setAutoCancel(true)
            .setContentIntent(open(c, "notifications.php", GROUP_ACTIVITY.hashCode()))
            .build()
        manager(c).notify(TAG_ACTIVITY, GROUP_ACTIVITY.hashCode(), summary)
    }

    /** Mensaje de un chat privado: un solo aviso discreto (sin quién ni qué, sin «Responder») que se reemplaza. */
    private fun showPrivate(c: Context, title: String, text: String, link: String) {
        val b = builder(c, CHANNEL_MESSAGES)
            .setContentTitle(title)
            .setContentText(text)
            .setAutoCancel(true)
            .setWhen(System.currentTimeMillis())
            .setShowWhen(true)
            .setCategory(Notification.CATEGORY_MESSAGE)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setContentIntent(open(c, link, TAG_PRIVATE.hashCode()))
        manager(c).notify(TAG_PRIVATE, 0, b.build())
    }

    /** [encrypted]: chat cifrado de extremo a extremo; «Responder» solo si este teléfono tiene la clave (E2ee). */
    private fun showMessage(c: Context, conversation: Long, title: String, text: String, avatar: Bitmap?, link: String, encrypted: Boolean) {
        val now = System.currentTimeMillis()
        val lines = synchronized(history) {
            val list = history.getOrPut(conversation) { mutableListOf() }
            list.add(Line(title, text, now))
            while (list.size > 6) list.removeAt(0)
            list.toList()
        }
        val code = conversation.toInt()
        val b = builder(c, CHANNEL_MESSAGES)
            .setContentTitle(title)
            .setContentText(text)
            .setAutoCancel(true)
            .setWhen(now)
            .setShowWhen(true)
            .setCategory(Notification.CATEGORY_MESSAGE)
            .setContentIntent(open(c, link, code))
            .setNumber(lines.size)
        if (avatar != null) b.setLargeIcon(avatar)
        if (Build.VERSION.SDK_INT >= 28) {
            val icon = avatar?.let { Icon.createWithBitmap(it) }
            val style = Notification.MessagingStyle(Person.Builder().setName("Tú").build())
            for (l in lines) {
                val sender = Person.Builder().setName(l.sender).apply { if (icon != null) setIcon(icon) }.build()
                style.addMessage(Notification.MessagingStyle.Message(l.text, l.time, sender))
            }
            b.setStyle(style)
        } else if (Build.VERSION.SDK_INT >= 24) {
            @Suppress("DEPRECATION")
            val style = Notification.MessagingStyle("Tú")
            @Suppress("DEPRECATION")
            for (l in lines) style.addMessage(l.text, l.time, l.sender)
            b.setStyle(style)
        } else {
            b.setStyle(Notification.BigTextStyle().bigText(lines.joinToString("\n") { it.text }))
        }

        val mutable = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
        val reply = PendingIntent.getBroadcast(
            c, code,
            Intent(c, PushReceiver::class.java).setAction(PushReceiver.REPLY).putExtra(EXTRA_CONVERSATION, conversation),
            PendingIntent.FLAG_UPDATE_CURRENT or mutable,
        )
        val read = PendingIntent.getBroadcast(
            c, code,
            Intent(c, PushReceiver::class.java).setAction(PushReceiver.READ).putExtra(EXTRA_CONVERSATION, conversation),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val actionIcon = Icon.createWithResource(c, R.drawable.ic_stat_trevix)
        if (!encrypted || E2ee.ready(c)) {
            b.addAction(
                Notification.Action.Builder(actionIcon, "Responder", reply)
                    .addRemoteInput(RemoteInput.Builder(KEY_REPLY).setLabel("Escribe una respuesta…").build())
                    .build()
            )
        }
        b.addAction(Notification.Action.Builder(actionIcon, "Marcar como leído", read).build())
        manager(c).notify("chat:$conversation", 0, b.build())
    }

    /** Aviso del panel de administración (por Firebase). La misma clave reemplaza al anterior en vez de repetirlo. */
    fun showBroadcast(c: Context, key: String, title: String, body: String, link: String) {
        if (body.isEmpty()) return
        ensureChannels(c)
        val intent = if (link.isNotEmpty()) open(c, link, key.hashCode()) else c.packageManager.getLaunchIntentForPackage(c.packageName)?.let {
            PendingIntent.getActivity(c, key.hashCode(), it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }
        val b = builder(c, CHANNEL_ACTIVITY)
            .setContentTitle(title.ifEmpty { "TREVIX" })
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setWhen(System.currentTimeMillis())
            .setShowWhen(true)
            .setCategory(Notification.CATEGORY_PROMO)
        if (intent != null) b.setContentIntent(intent)
        manager(c).notify(TAG_BROADCAST, key.hashCode(), b.build())
    }

    /** La respuesta desde la notificación no se pudo enviar: se avisa en el mismo lugar. */
    fun replyFailed(c: Context, conversation: Long) {
        val b = builder(c, CHANNEL_MESSAGES)
            .setContentTitle("No se envió tu respuesta")
            .setContentText("Toca para abrir el chat e intentarlo de nuevo.")
            .setAutoCancel(true)
            .setContentIntent(open(c, "messages.php?c=$conversation", conversation.toInt()))
        manager(c).notify("chat:$conversation", 0, b.build())
    }

    fun cancelChat(c: Context, conversation: Long) {
        synchronized(history) { history.remove(conversation) }
        cancelTag(c, "chat:$conversation")
    }

    fun cancelActivity(c: Context) = cancelTag(c, TAG_ACTIVITY)

    fun cancelAll(c: Context) {
        synchronized(history) { history.clear() }
        val nm = manager(c)
        for (n in nm.activeNotifications) if (n.id != SERVICE_ID) nm.cancel(n.tag, n.id)
    }

    private fun cancelTag(c: Context, tag: String) {
        val nm = manager(c)
        for (n in nm.activeNotifications) if (n.tag == tag) nm.cancel(n.tag, n.id)
    }

    /** Foto de perfil redonda para la notificación (en caché; sin foto si no se puede descargar). */
    internal fun avatarCached(url: String): Bitmap? = if (url.isEmpty()) null else avatars.get(url)

    internal fun avatar(url: String): Bitmap? {
        if (url.isEmpty()) return null
        avatars.get(url)?.let { return it }
        return try {
            val conn = URL(url).openConnection() as HttpURLConnection
            conn.connectTimeout = 8_000
            conn.readTimeout = 8_000
            val bytes = try {
                conn.inputStream.use { it.readBytes() }
            } finally {
                conn.disconnect()
            }
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            var sample = 1
            while (bounds.outWidth / (sample * 2) >= 192 && bounds.outHeight / (sample * 2) >= 192) sample *= 2
            val src = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
                ?: return null
            circle(src).also { avatars.put(url, it) }
        } catch (_: Exception) {
            null
        }
    }

    private fun circle(src: Bitmap): Bitmap {
        val size = minOf(src.width, src.height)
        val out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val shader = BitmapShader(src, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
            setLocalMatrix(Matrix().apply { setTranslate(-(src.width - size) / 2f, -(src.height - size) / 2f) })
        }
        Canvas(out).drawCircle(size / 2f, size / 2f, size / 2f, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.shader = shader })
        return out
    }
}
