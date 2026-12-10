import 'package:flutter/material.dart';
import 'package:gharvest/auth_service.dart';
import 'package:gharvest/notification_service.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key, this.showAppBar = true});

  final bool showAppBar;

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  final TextEditingController _messageController = TextEditingController();

  void _sendNotification() {
    if (!AuthService.instance.isStaff) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Only staff can send user updates.')),
      );
      return;
    }
    final message = _messageController.text.trim();
    if (message.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a notification message before sending.'),
        ),
      );
      return;
    }
    try {
      NotificationService.instance.send(message);
    } on StateError catch (error) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
      return;
    }
    _messageController.clear();
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Update saved on this device. Global delivery needs a shared staff service.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = NotificationService.instance.messages;
    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(
                AuthService.instance.isStaff ? 'User updates' : 'Notifications',
              ),
              backgroundColor: const Color(0xFF1F7A4A),
            )
          : null,
      body: SafeArea(
        child: Column(
          children: [
            if (AuthService.instance.isStaff)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.amber.shade700),
                ),
                child: const Text(
                  'Send an update to all user categories. In standalone mode it is visible only on this device; global delivery is not connected.',
                ),
              ),
            if (AuthService.instance.isStaff)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _messageController,
                      minLines: 2,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: 'Write an update for all users',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: ElevatedButton.icon(
                        onPressed: _sendNotification,
                        icon: const Icon(Icons.send_outlined),
                        label: const Text('Send update'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1F7A4A),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: messages.isEmpty
                  ? const Center(
                      child: Text(
                        'No notifications yet. Staff notifications will appear here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black54, fontSize: 16),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      itemCount: messages.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final message = messages[index];
                        return Card(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          elevation: 1,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              message,
                              style: const TextStyle(fontSize: 16),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
