import UserNotifications

/// Notification Service Extension — placeholder for rich push handling (booking alerts, etc.).
final class NotificationService: UNNotificationServiceExtension {

    private var contentHandler: ((UNNotificationContent) -> Void)?
    private var bestAttemptContent: UNMutableNotificationContent?

    override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        self.contentHandler = contentHandler
        bestAttemptContent = (request.content.mutableCopy() as? UNMutableNotificationContent)

        guard let bestAttemptContent else {
            contentHandler(request.content)
            self.contentHandler = nil
            return
        }

        // Future: download attachments, merge app-group payload, customize title/body.
        contentHandler(bestAttemptContent)
        self.contentHandler = nil
    }

    override func serviceExtensionTimeWillExpire() {
        // didReceive already delivered the content. Calling the handler
        // again makes iOS present the same alert a second time.
        guard let contentHandler, let bestAttemptContent else { return }
        contentHandler(bestAttemptContent)
        self.contentHandler = nil
    }
}
