import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AuthRole { user, staff }

class UserProfile {
  final String name;
  final String email;
  final AuthRole role;
  const UserProfile({
    required this.name,
    required this.email,
    required this.role,
  });

  Map<String, String> toJson() => {
    'name': name,
    'email': email,
    'role': role.name,
  };

  static UserProfile? fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    final email = json['email'];
    final role = json['role'];
    if (name is! String || email is! String || role != AuthRole.user.name) {
      return null;
    }
    return UserProfile(name: name, email: email, role: AuthRole.user);
  }
}

/// Local session/auth facade for the standalone GHarvest build.
///
/// Normal user accounts are stored locally because this app is intentionally
/// testable without a production identity server. The standalone build ships
/// with demo staff credentials so staff can be opened without setup.
class AuthService extends ChangeNotifier {
  AuthService._();
  static final AuthService instance = AuthService._();

  static const _nameKey = 'gh_user_name';
  static const _emailKey = 'gh_user_email';
  static const _roleKey = 'gh_user_role';
  static const _profileImageKey = 'gh_profile_image';
  static const _userDirectoryKey = 'gh_user_directory_v1';
  static const _configuredStaffName = String.fromEnvironment(
    'GHARVEST_STAFF_NAME',
    defaultValue: 'GHarvest Staff',
  );
  static const _configuredStaffEmail = String.fromEnvironment(
    'GHARVEST_STAFF_EMAIL',
    defaultValue: '',
  );
  static const _configuredStaffId = String.fromEnvironment(
    'GHARVEST_STAFF_ID',
    defaultValue: 'GHARVEST-STAFF',
  );
  static const _configuredStaffPassword = String.fromEnvironment(
    'GHARVEST_STAFF_PASSWORD',
    defaultValue: 'staff123',
  );

  UserProfile? _currentUser;
  final List<UserProfile> _userDirectory = [];
  bool _directoryLoaded = false;
  Uint8List? _profileImageBytes;
  String staffDisplayName = _configuredStaffName;
  String staffEmail = _configuredStaffEmail;

  String get staffId => _configuredStaffId;
  bool get staffAuthConfigured =>
      _configuredStaffId.trim().isNotEmpty &&
      _configuredStaffPassword.trim().isNotEmpty;

  UserProfile? get currentUser => _currentUser;
  Uint8List? get profileImageBytes => _profileImageBytes;
  bool get isSignedIn => _currentUser != null;
  bool get isStaff => _currentUser?.role == AuthRole.staff;
  List<UserProfile> get userDirectory => List.unmodifiable(_userDirectory);

  Future<void>? _restoreFuture;

  Future<void> restoreSession() {
    return _restoreFuture ??= _restoreSession();
  }

  Future<void> _restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    await _loadUserDirectory(prefs);
    final name = prefs.getString(_nameKey);
    final email = prefs.getString(_emailKey);
    final role = prefs.getString(_roleKey);
    final encodedImage = prefs.getString(_profileImageKey);
    if (encodedImage?.isNotEmpty ?? false) {
      try {
        _profileImageBytes = base64Decode(encodedImage!);
      } catch (_) {
        await prefs.remove(_profileImageKey);
      }
    }
    if (name == null || email == null || role == null) {
      notifyListeners();
      return;
    }
    _currentUser = UserProfile(
      name: name,
      email: email,
      role: role == 'staff' ? AuthRole.staff : AuthRole.user,
    );
    notifyListeners();
  }

  Future<UserProfile> _setSession(UserProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await _loadUserDirectory(prefs);
    await prefs.setString(_nameKey, profile.name);
    await prefs.setString(_emailKey, profile.email);
    await prefs.setString(_roleKey, profile.role.name);
    if (profile.role == AuthRole.user) {
      _userDirectory.removeWhere(
        (user) => user.email.toLowerCase() == profile.email.toLowerCase(),
      );
      _userDirectory.insert(0, profile);
      final saved = await prefs.setStringList(
        _userDirectoryKey,
        _userDirectory.map((user) => jsonEncode(user.toJson())).toList(),
      );
      if (!saved) throw StateError('Could not save this user on the device.');
    }
    _currentUser = profile;
    notifyListeners();
    return profile;
  }

  Future<void> _loadUserDirectory(SharedPreferences prefs) async {
    if (_directoryLoaded) return;
    final savedUsers = prefs.getStringList(_userDirectoryKey) ?? const [];
    for (final encoded in savedUsers) {
      try {
        final value = Map<String, dynamic>.from(jsonDecode(encoded) as Map);
        final user = UserProfile.fromJson(value);
        if (user != null) _userDirectory.add(user);
      } on FormatException catch (error) {
        debugPrint('Ignoring malformed local user record: $error');
      } on TypeError catch (error) {
        debugPrint('Ignoring invalid local user record: $error');
      }
    }
    _directoryLoaded = true;
  }

  Future<void> setProfileImage(Uint8List bytes) async {
    _profileImageBytes = bytes;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profileImageKey, base64Encode(bytes));
  }

  Future<void> clearProfileImage() async {
    _profileImageBytes = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_profileImageKey);
  }

  Future<UserProfile> signInWithPhone(String phone, String code) async {
    final normalizedPhone = phone.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalizedPhone.length < 8) {
      throw Exception('Enter a valid Ghana phone number.');
    }
    if (code.trim().length < 4) throw Exception('Enter the verification code.');
    return _setSession(
      UserProfile(
        name: 'GHarvest Farmer',
        email: '$normalizedPhone@local.gharvest',
        role: AuthRole.user,
      ),
    );
  }

  Future<UserProfile> signInWithGoogle(String email, String password) async {
    if (!email.contains('@')) throw Exception('Enter a valid email address.');
    if (password.isEmpty) throw Exception('Enter your password.');
    return _setSession(
      UserProfile(
        name: email.split('@').first,
        email: email.trim(),
        role: AuthRole.user,
      ),
    );
  }

  Future<UserProfile> createAccount(
    String name,
    String email,
    String password,
  ) async {
    if (name.trim().length < 2) throw Exception('Enter your full name.');
    if (!email.contains('@')) throw Exception('Enter a valid email address.');
    if (password.length < 6) {
      throw Exception('Password must contain at least 6 characters.');
    }
    return _setSession(
      UserProfile(name: name.trim(), email: email.trim(), role: AuthRole.user),
    );
  }

  Future<UserProfile> signInStaff(
    String staffIdInput,
    String passwordInput,
  ) async {
    if (!staffAuthConfigured) {
      throw Exception(
        'Staff access is not configured in this standalone build. Start it with GHARVEST_STAFF_ID and GHARVEST_STAFF_PASSWORD.',
      );
    }
    final expectedId = staffId.trim().toUpperCase();
    final expectedPassword = _configuredStaffPassword;
    if (staffIdInput.trim().toUpperCase() != expectedId ||
        passwordInput != expectedPassword) {
      throw Exception('Incorrect staff ID or password.');
    }
    return _setSession(
      UserProfile(
        name: staffDisplayName,
        email: staffEmail,
        role: AuthRole.staff,
      ),
    );
  }

  Future<void> resetStaffPassword(String _, String _) async {
    throw Exception(
      'Staff passwords are managed by the configured staff identity provider and cannot be reset locally.',
    );
  }

  Future<void> updateStaffUsername(String newName) async {
    if (newName.trim().length < 2) {
      throw Exception('Username must contain at least 2 characters.');
    }
    staffDisplayName = newName.trim();
    if (isStaff) {
      await _setSession(
        UserProfile(
          name: staffDisplayName,
          email: staffEmail,
          role: AuthRole.staff,
        ),
      );
    }
  }

  Future<void> signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_nameKey);
    await prefs.remove(_emailKey);
    await prefs.remove(_roleKey);
    await prefs.remove(_profileImageKey);
    _currentUser = null;
    _profileImageBytes = null;
    notifyListeners();
  }
}
