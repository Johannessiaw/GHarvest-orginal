import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/auth_service.dart';

class StaffAccountScreen extends StatefulWidget {
  const StaffAccountScreen({super.key});

  @override
  State<StaffAccountScreen> createState() => _StaffAccountScreenState();
}

class _StaffAccountScreenState extends State<StaffAccountScreen> {
  final TextEditingController _usernameController = TextEditingController();
  bool _isLoading = false;

  Future<void> _saveUsername() async {
    final text = _usernameController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a username to update.')));
      return;
    }
    setState(() => _isLoading = true);
    try {
      await AuthService.instance.updateStaffUsername(text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Username updated successfully.')));
      _usernameController.clear();
      setState(() {});
    } catch (error) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      setState(() => _isLoading = false);
    }
  }


  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final staffId = AuthService.instance.staffId;
    final displayName = AuthService.instance.staffDisplayName;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff Account'),
        backgroundColor: AppColors.secondary,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Staff credentials', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                child: Padding(
                  padding: const EdgeInsets.all(18.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Staff ID: ${staffId.isEmpty ? 'Configured at run time' : staffId}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      const Text('Password: managed outside the app', style: TextStyle(fontSize: 16, color: Colors.black87)),
                      const SizedBox(height: 8),
                      Text('Current username: $displayName', style: const TextStyle(fontSize: 16, color: Colors.black87)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text('Change staff username', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              TextField(
                controller: _usernameController,
                decoration: InputDecoration(
                  labelText: 'New username',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _isLoading ? null : _saveUsername,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: _isLoading ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Update username'),
              ),
              const SizedBox(height: 10),
              const Text('Staff passwords are managed by the configured identity provider.', style: TextStyle(color: Colors.black54)),
            ],
          ),
        ),
      ),
    );
  }
}
