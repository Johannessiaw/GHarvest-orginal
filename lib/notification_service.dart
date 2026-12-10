import 'package:gharvest/auth_service.dart';

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final List<String> _messages = [];

  List<String> get messages => List.unmodifiable(_messages);

  void send(String message) {
    if (!AuthService.instance.isStaff) {
      throw StateError('Only authenticated staff can send user updates.');
    }
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;
    _messages.insert(0, trimmed);
  }

  void clear() {
    _messages.clear();
  }
}
