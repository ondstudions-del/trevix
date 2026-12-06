package com.ondsc.trevix

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Rechazar / colgar desde las notificaciones de llamada (contestar abre MainActivity con la ruta, ver Push.kt). */
class LiveKitCallReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    val sessionId = intent.getStringExtra(EXTRA_SESSION).orEmpty()
    if (sessionId.isEmpty()) return
    when (intent.action) {
      ACTION_DECLINE -> {
        CallRing.stop()
        Push.cancelIncomingCall(context, sessionId)
        background(context) { Push.request(context, "POST", "trevix-stream/calls/$sessionId/decline") }
      }
      ACTION_HANGUP -> {
        // Con la app viva, Flutter cuelga (desconecta el audio y avisa a la otra persona). Si no, se cierra en el servidor.
        val handled = MainActivity.forwardCallHangup(sessionId)
        CallService.stop(context)
        if (!handled) {
          background(context) { Push.request(context, "POST", "trevix-stream/sessions/$sessionId/end") }
        }
      }
      ACTION_ANSWER -> {
        // Compatibilidad: abre la app y contesta (la notificación nueva usa un PendingIntent de actividad).
        CallRing.stop()
        Push.cancelIncomingCall(context, sessionId)
        val open = Intent(
          Intent.ACTION_VIEW,
          android.net.Uri.parse("trevix://open/livekit-call.php?id=$sessionId&answer=1"),
          context,
          MainActivity::class.java,
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        context.startActivity(open)
      }
    }
  }

  /** Red fuera del hilo principal (un receiver corre en él). */
  private fun background(context: Context, work: () -> Unit) {
    val pending = goAsync()
    Thread {
      try {
        if (Push.enabled(context)) work()
      } catch (_: Exception) {
      } finally {
        pending.finish()
      }
    }.start()
  }

  companion object {
    const val ACTION_ANSWER = "com.ondsc.trevix.CALL_ANSWER"
    const val ACTION_DECLINE = "com.ondsc.trevix.CALL_DECLINE"
    const val ACTION_HANGUP = "com.ondsc.trevix.CALL_HANGUP"
    const val EXTRA_SESSION = "session_id"
  }
}
