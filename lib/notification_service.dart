class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final List<String> _messages = [];

  List<String> get messages => List.unmodifiable(_messages);

  void send(String message) {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;
    _messages.insert(0, trimmed);
  }

  void clear() {
    _messages.clear();
  }
}
