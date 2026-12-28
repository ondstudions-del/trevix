import Flutter
import Foundation
import Security
import UIKit
import UserNotifications

/// Acciones rápidas de los avisos en iPhone. Se instala al arrancar, antes que los plugins, para atender botones
/// pulsados con la app cerrada; lo demás lo entrega al delegado original.
public final class TrevixNoticeHub: NSObject, UNUserNotificationCenterDelegate {
  public static let shared = TrevixNoticeHub()

  private weak var next: UNUserNotificationCenterDelegate?
  weak var channel: FlutterMethodChannel?
  private var pendingLink: String?
  private let defaults = UserDefaults.standard
  private let repliesKey = "trevix_pending_replies"

  public static func install(forwarding next: UNUserNotificationCenterDelegate?) {
    if next !== shared { shared.next = next }
    UNUserNotificationCenter.current().delegate = shared
    shared.registerCategories(shared.labels)
  }

  /// Recupera el delegado si otro plugin lo reemplazó al arrancar.
  func ensureInstalled() {
    let current = UNUserNotificationCenter.current().delegate
    if current !== self && current != nil { TrevixNoticeHub.install(forwarding: current) }
  }

  private func label(_ labels: [String: String], _ key: String, _ fallback: String) -> String {
    let v = labels[key] ?? ""
    return v.isEmpty ? fallback : v
  }

  func registerCategories(_ labels: [String: String]) {
    if !labels.isEmpty { defaults.set(labels, forKey: "trevix_notice_labels") }
    func l(_ k: String, _ f: String) -> String { label(labels, k, f) }
    func act(_ id: String, _ title: String, destructive: Bool = false) -> UNNotificationAction {
      UNNotificationAction(identifier: id, title: title, options: destructive ? [.destructive, .authenticationRequired] : [.authenticationRequired])
    }
    func input(_ id: String) -> UNTextInputNotificationAction {
      UNTextInputNotificationAction(identifier: id, title: l("reply", "Responder"), options: [.authenticationRequired],
                                    textInputButtonTitle: l("send", "Enviar"), textInputPlaceholder: l("hint", "Escribe una respuesta…"))
    }
    let read = act("read", l("read", "Marcar como leído"))
    let like = act("like", l("like", "Me gusta"))
    let follow = act("follow", l("follow", "Seguir"))
    let join = act("join", l("join", "Unirse"))
    let dismiss = act("not_interested", l("not_interested", "No me interesa"))
    let map: [(String, [UNNotificationAction])] = [
      ("tx_message", [input("message_reply"), act("message_read", l("read", "Marcar como leído"))]),
      ("tx_request", [act("accept", l("accept", "Aceptar")), act("reject", l("reject", "Rechazar"), destructive: true)]),
      ("tx_comment", [input("comment_reply"), act("comment_like", l("like", "Me gusta")), read]),
      ("tx_post", [like, read]),
      ("tx_suggest_post", [like, dismiss]),
      ("tx_follow", [follow, read]),
      ("tx_suggest_user", [follow, dismiss]),
      ("tx_invite", [join, read]),
      ("tx_suggest_join", [join, dismiss]),
      ("tx_read", [read]),
    ]
    let categories = Set(map.map { UNNotificationCategory(identifier: $0.0, actions: $0.1, intentIdentifiers: [], options: []) })
    UNUserNotificationCenter.current().setNotificationCategories(categories)
  }

  // MARK: Sesión

  func saveSession(token: String, api: String) {
    clearSession()
    guard !token.isEmpty, !api.isEmpty else { return }
    let q: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: "trevix_notice_token",
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
      kSecValueData as String: Data(token.utf8),
    ]
    SecItemAdd(q as CFDictionary, nil)
    defaults.set(api, forKey: "trevix_notice_api")
  }

  func clearSession() {
    SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "trevix_notice_token"] as CFDictionary)
    defaults.removeObject(forKey: "trevix_notice_api")
  }

  func clearPending() {
    defaults.removeObject(forKey: repliesKey)
    pendingLink = nil
  }

  private func session() -> (String, String)? {
    var out: CFTypeRef?
    let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "trevix_notice_token",
                            kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data,
          let token = String(data: data, encoding: .utf8), let api = defaults.string(forKey: "trevix_notice_api") else { return nil }
    return (token, api)
  }

  private func post(_ path: String, _ body: [String: Any], done: @escaping (Bool) -> Void) {
    guard let (token, api) = session(), let url = URL(string: api + path),
          let payload = try? JSONSerialization.data(withJSONObject: body) else { return done(false) }
    var req = URLRequest(url: url, timeoutInterval: 20)
    req.httpMethod = "POST"
    req.setValue("application/json", forHTTPHeaderField: "Accept")
    req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
    req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
    req.setValue("1", forHTTPHeaderField: "X-Trevix-Background")
    req.httpBody = payload
    URLSession.shared.dataTask(with: req) { _, res, _ in
      let code = (res as? HTTPURLResponse)?.statusCode ?? 0
      done((200..<300).contains(code))
    }.resume()
  }

  private func notice(_ title: String, _ body: String, link: String) {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    content.userInfo = ["trevix_link": link]
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
  }

  private var labels: [String: String] { defaults.dictionary(forKey: "trevix_notice_labels") as? [String: String] ?? [:] }

  func takeReplies() -> [[String: String]] {
    let list = defaults.array(forKey: repliesKey) as? [[String: String]] ?? []
    defaults.removeObject(forKey: repliesKey)
    return list
  }

  func queueReply(_ item: [String: String]) {
    var list = defaults.array(forKey: repliesKey) as? [[String: String]] ?? []
    list.append(item)
    defaults.set(Array(list.suffix(10)), forKey: repliesKey)
  }

  private func remindPending(link: String) {
    guard let list = defaults.array(forKey: repliesKey), !list.isEmpty else { return }
    notice(label(labels, "pending", "Tu respuesta está lista para enviarse"), label(labels, "pending_tap", "Toca para abrir el chat y enviarla."), link: link)
  }

  func takeLink() -> String? {
    defer { pendingLink = nil }
    return pendingLink
  }

  static func setBadge(_ n: Int) {
    DispatchQueue.main.async {
      if #available(iOS 16.0, *) {
        UNUserNotificationCenter.current().setBadgeCount(max(0, n))
      } else {
        UIApplication.shared.applicationIconBadgeNumber = max(0, n)
      }
    }
  }

  // MARK: UNUserNotificationCenterDelegate

  public func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                     withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    if let next = next, next.responds(to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:willPresent:withCompletionHandler:))) {
      next.userNotificationCenter?(center, willPresent: notification, withCompletionHandler: completionHandler)
    } else {
      completionHandler([.banner, .list, .sound])
    }
  }

  public func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                     withCompletionHandler completionHandler: @escaping () -> Void) {
    let info = response.notification.request.content.userInfo
    let action = response.actionIdentifier
    func s(_ k: String) -> String { (info[k] as? String) ?? ((info[k] as? NSNumber)?.stringValue ?? "") }
    let link = s("trevix_link")
    let custom = action != UNNotificationDefaultActionIdentifier && action != UNNotificationDismissActionIdentifier

    if custom && info["trevix_link"] != nil && response.notification.request.content.categoryIdentifier.hasPrefix("tx_") {
      let text = ((response as? UNTextInputNotificationResponse)?.userText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      if action == "message_reply" {
        let chat = s("trevix_conversation_id")
        guard !text.isEmpty, !chat.isEmpty else { return completionHandler() }
        queueReply(["conversation_id": chat, "text": text])
        guard let channel = channel else {
          remindPending(link: link)
          return completionHandler()
        }
        var finished = false
        let finish = { if !finished { finished = true; completionHandler() } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: finish)
        channel.invokeMethod("pending_replies", arguments: nil) { _ in
          DispatchQueue.main.async {
            self.remindPending(link: link)
            finish()
          }
        }
        return
      }
      let done: (Bool) -> Void = { ok in
        if !ok {
          self.notice(self.label(self.labels, "failed", "No se pudo completar la acción"),
                      self.label(self.labels, "failed_tap", "Toca para abrir TREVIX e intentarlo de nuevo."), link: link)
        }
        DispatchQueue.main.async {
          self.channel?.invokeMethod("activity_sync", arguments: nil)
          completionHandler()
        }
      }
      if action == "message_read" {
        let chat = s("trevix_conversation_id")
        clearThread("chat-" + chat)
        return post("conversations/\(chat)/read", [:], done: done)
      }
      let id = s("trevix_kind") == "request" ? "0" : s("trevix_id")
      var body: [String: Any] = ["action": action, "actor_id": Int(s("trevix_actor_id")) ?? 0]
      if action == "comment_reply" {
        if text.isEmpty { return completionHandler() }
        body["body"] = text
      }
      return post("notifications/\(id.isEmpty ? "0" : id)/action", body, done: done)
    }

    handled = false
    let settle = {
      // Arranque en frío: los plugins aún no existen y Flutter recoge el enlace al iniciar.
      if action == UNNotificationDefaultActionIdentifier, !link.isEmpty, !self.handled {
        self.pendingLink = "trevix://open/" + link
      }
      completionHandler()
    }
    if let next = next, next.responds(to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:didReceive:withCompletionHandler:))) {
      next.userNotificationCenter?(center, didReceive: response, withCompletionHandler: settle)
    } else {
      settle()
    }
  }

  var handled = false

  func clearThread(_ thread: String) {
    let center = UNUserNotificationCenter.current()
    center.getDeliveredNotifications { list in
      let ids = list.filter { $0.request.content.threadIdentifier == thread }.map { $0.request.identifier }
      if !ids.isEmpty { center.removeDeliveredNotifications(withIdentifiers: ids) }
    }
  }
}
