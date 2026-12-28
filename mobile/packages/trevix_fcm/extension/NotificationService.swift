import Foundation
import UIKit
import UserNotifications

/// Extensión que descarga la vista previa del aviso y la adjunta antes de mostrarlo.
final class NotificationService: UNNotificationServiceExtension {
  private var handler: ((UNNotificationContent) -> Void)?
  private var content: UNMutableNotificationContent?
  private var task: URLSessionDownloadTask?
  private let lock = NSLock()

  override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
    handler = contentHandler
    guard let copy = request.content.mutableCopy() as? UNMutableNotificationContent else {
      handler = nil
      return contentHandler(request.content)
    }
    content = copy
    guard let raw = copy.userInfo["trevix_image"] as? String, let url = URL(string: raw), url.scheme == "https" else {
      return finish()
    }
    var req = URLRequest(url: url, timeoutInterval: 15)
    req.cachePolicy = .returnCacheDataElseLoad
    task = URLSession.shared.downloadTask(with: req) { [weak self] file, response, _ in
      guard let self = self else { return }
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      if let file = file, (200..<300).contains(code), let attachment = NotificationService.attachment(file) {
        self.lock.lock()
        self.content?.attachments = [attachment]
        self.lock.unlock()
      }
      self.finish()
    }
    task?.resume()
  }

  override func serviceExtensionTimeWillExpire() {
    task?.cancel()
    finish()
  }

  private func finish() {
    lock.lock()
    let done = handler
    handler = nil
    let body = content
    lock.unlock()
    if let done = done, let body = body { done(body) }
  }

  /// Los avisos solo admiten JPEG, PNG o GIF: el resto se convierte a JPEG y se reduce.
  private static func attachment(_ file: URL) -> UNNotificationAttachment? {
    guard let data = try? Data(contentsOf: file), data.count < 10_000_000, let image = UIImage(data: data),
          image.size.width > 0, image.size.height > 0 else { return nil }
    let scale = min(1, 1024 / max(image.size.width, image.size.height))
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let jpeg = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.82) { _ in
      image.draw(in: CGRect(origin: .zero, size: size))
    }
    let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
    do {
      try jpeg.write(to: out)
      return try UNNotificationAttachment(identifier: "trevix", url: out, options: nil)
    } catch {
      return nil
    }
  }
}
