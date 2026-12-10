import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:gharvest/models/community_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StaffContentEntry {
  const StaffContentEntry({
    required this.id,
    required this.type,
    required this.title,
    required this.description,
    required this.author,
    required this.createdAt,
    this.category,
    this.imageBytes,
  });

  final String id;
  final String type;
  final String title;
  final String description;
  final String author;
  final DateTime createdAt;
  final String? category;
  final Uint8List? imageBytes;

  factory StaffContentEntry.fromJson(Map<String, dynamic> json) {
    final image = json['image'] as String?;
    return StaffContentEntry(
      id: json['id'] as String,
      type: json['type'] as String,
      title: json['title'] as String,
      description: json['description'] as String,
      author: json['author'] as String? ?? 'GHarvest Staff',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      category: json['category'] as String?,
      imageBytes: image == null ? null : base64Decode(image),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'title': title,
    'description': description,
    'author': author,
    'createdAt': createdAt.toIso8601String(),
    'category': category,
    'image': imageBytes == null ? null : base64Encode(imageBytes!),
  };
}

class StaffVerificationRequest {
  const StaffVerificationRequest({
    required this.fullName,
    required this.idType,
    required this.idNumber,
    required this.dateOfBirth,
    required this.address,
    required this.selfieBytes,
    required this.idFrontBytes,
    required this.idBackBytes,
    required this.submittedAt,
  });

  final String fullName;
  final String idType;
  final String idNumber;
  final String dateOfBirth;
  final String address;
  final Uint8List selfieBytes;
  final Uint8List idFrontBytes;
  final Uint8List idBackBytes;
  final DateTime submittedAt;
}

class StaffTransportRequest {
  const StaffTransportRequest({
    required this.id,
    required this.driverName,
    required this.phone,
    required this.vehicleType,
    required this.vehicleName,
    required this.plateNumber,
    required this.plateImageBytes,
    required this.vehicleImageBytes,
    required this.submittedAt,
    this.verified = false,
  });

  final String id;
  final String driverName;
  final String phone;
  final String vehicleType;
  final String vehicleName;
  final String plateNumber;
  final Uint8List? plateImageBytes;
  final Uint8List? vehicleImageBytes;
  final DateTime submittedAt;
  final bool verified;

  StaffTransportRequest copyWith({bool? verified}) => StaffTransportRequest(
    id: id,
    driverName: driverName,
    phone: phone,
    vehicleType: vehicleType,
    vehicleName: vehicleName,
    plateNumber: plateNumber,
    plateImageBytes: plateImageBytes,
    vehicleImageBytes: vehicleImageBytes,
    submittedAt: submittedAt,
    verified: verified ?? this.verified,
  );
}

class StaffOperationsService {
  StaffOperationsService._();
  static final StaffOperationsService instance = StaffOperationsService._();

  static const _contentKey = 'gharvest_staff_content_v1';
  static const _sellerDraftsKey = 'gharvest_staff_seller_drafts_v1';
  static const _communityKey = 'gharvest_community_posts_v1';
  static const _verificationStatusKey = 'gharvest_verification_status';
  static const _maxStoredListCharacters = 1100000;
  StaffVerificationRequest? _verificationRequest;
  final List<StaffTransportRequest> _transportRequests = [];

  StaffVerificationRequest? get pendingVerificationRequest =>
      _verificationRequest;
  List<StaffTransportRequest> get transportRequests =>
      List.unmodifiable(_transportRequests);

  void submitVerificationRequest(StaffVerificationRequest request) {
    _verificationRequest = request;
  }

  Future<void> reviewVerificationRequest({required bool approve}) async {
    if (_verificationRequest == null) {
      throw StateError('There is no document submission to review.');
    }
    await setVerificationStatus(approve ? 'verified' : 'notSubmitted');
    _verificationRequest = null;
  }

  void submitTransportRequest(StaffTransportRequest request) {
    _transportRequests.insert(0, request);
  }

  void verifyTransportRequest(String id) {
    final index = _transportRequests.indexWhere((request) => request.id == id);
    if (index < 0) throw StateError('Transport request was not found.');
    _transportRequests[index] = _transportRequests[index].copyWith(
      verified: true,
    );
  }

  Future<List<StaffContentEntry>> loadContent({String? type}) async {
    final entries = await _loadEntries(_contentKey);
    if (type == null) return entries;
    return entries.where((entry) => entry.type == type).toList();
  }

  Future<List<StaffContentEntry>> loadSellerDrafts() =>
      _loadEntries(_sellerDraftsKey);

  Future<List<StaffContentEntry>> _loadEntries(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getStringList(key) ?? const [];
    final entries = <StaffContentEntry>[];
    for (final item in encoded) {
      try {
        final entry = StaffContentEntry.fromJson(
          Map<String, dynamic>.from(jsonDecode(item) as Map),
        );
        entries.add(entry);
      } on FormatException {
        debugPrint('Ignoring a malformed staff content record.');
        continue;
      } on TypeError {
        debugPrint('Ignoring a staff content record with an invalid shape.');
        continue;
      }
    }
    entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return entries;
  }

  Future<void> publishContent(StaffContentEntry entry) async {
    final prefs = await SharedPreferences.getInstance();
    final entries = await loadContent();
    entries.removeWhere((existing) => existing.id == entry.id);
    entries.insert(0, entry);
    await _saveList(
      prefs,
      _contentKey,
      entries.map((item) => jsonEncode(item.toJson())),
    );
    if (entry.type == 'community') {
      await saveCommunityPost(
        CommunityPost(
          id: entry.id,
          author: entry.author,
          text: '${entry.title}\n${entry.description}'.trim(),
          imageBytes: entry.imageBytes,
          time: entry.createdAt,
        ),
      );
    }
  }

  Future<void> saveSellerDraft(StaffContentEntry entry) async {
    if (entry.type != 'sellerDraft') {
      throw ArgumentError.value(entry.type, 'entry.type');
    }
    final prefs = await SharedPreferences.getInstance();
    final entries = await loadSellerDrafts();
    entries.removeWhere((existing) => existing.id == entry.id);
    entries.insert(0, entry);
    await _saveList(
      prefs,
      _sellerDraftsKey,
      entries.map((item) => jsonEncode(item.toJson())),
    );
  }

  Future<void> deleteSellerDraft(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final entries = await loadSellerDrafts();
    entries.removeWhere((entry) => entry.id == id);
    await _saveList(
      prefs,
      _sellerDraftsKey,
      entries.map((item) => jsonEncode(item.toJson())),
    );
  }

  Future<void> deleteContent(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final entries = await loadContent();
    entries.removeWhere((entry) => entry.id == id);
    await _saveList(
      prefs,
      _contentKey,
      entries.map((item) => jsonEncode(item.toJson())),
    );
    await removeCommunityPost(id);
  }

  Future<List<CommunityPost>> loadCommunityPosts() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getStringList(_communityKey) ?? const [];
    final posts = <CommunityPost>[];
    for (final item in encoded) {
      try {
        final json = Map<String, dynamic>.from(jsonDecode(item) as Map);
        final encodedImage = json['image'] as String?;
        final time =
            DateTime.tryParse(json['time'] as String? ?? '') ?? DateTime.now();
        posts.add(
          CommunityPost(
            id: json['id'] as String,
            author: json['author'] as String? ?? 'GHarvest Farmer',
            text: json['text'] as String? ?? '',
            isVideo: json['isVideo'] as bool? ?? false,
            imageBytes: encodedImage == null
                ? null
                : base64Decode(encodedImage),
            time: time,
          ),
        );
      } on FormatException {
        debugPrint('Ignoring a malformed saved community post.');
        continue;
      } on TypeError {
        debugPrint('Ignoring a saved community post with an invalid shape.');
        continue;
      }
    }
    posts.sort((a, b) => b.time.compareTo(a.time));
    return posts;
  }

  Future<void> saveCommunityPost(CommunityPost post) async {
    final prefs = await SharedPreferences.getInstance();
    final posts = await loadCommunityPosts();
    posts.removeWhere((existing) => existing.id == post.id);
    posts.insert(0, post);
    await _saveList(
      prefs,
      _communityKey,
      posts.map((item) {
        return jsonEncode({
          'id': item.id,
          'author': item.author,
          'text': item.text,
          'isVideo': item.isVideo,
          'time': item.time.toIso8601String(),
          'image': item.imageBytes == null
              ? null
              : base64Encode(item.imageBytes!),
        });
      }),
    );
  }

  Future<void> removeCommunityPost(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final posts = await loadCommunityPosts();
    posts.removeWhere((post) => post.id == id);
    await _saveList(
      prefs,
      _communityKey,
      posts.map((item) {
        return jsonEncode({
          'id': item.id,
          'author': item.author,
          'text': item.text,
          'isVideo': item.isVideo,
          'time': item.time.toIso8601String(),
          'image': item.imageBytes == null
              ? null
              : base64Encode(item.imageBytes!),
        });
      }),
    );
  }

  Future<String?> loadVerificationStatus() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_verificationStatusKey);
  }

  Future<void> setVerificationStatus(String status) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString(_verificationStatusKey, status);
    if (!saved) throw StateError('Could not save the verification status.');
  }

  Future<void> _saveList(
    SharedPreferences prefs,
    String key,
    Iterable<String> records,
  ) async {
    final encoded = records.toList();
    final size = encoded.fold<int>(0, (total, value) => total + value.length);
    if (size > _maxStoredListCharacters) {
      throw StateError(
        'Local storage is full. Remove older staff content or seller drafts and try again.',
      );
    }
    final saved = await prefs.setStringList(key, encoded);
    if (!saved) {
      throw StateError('The device did not save this staff update.');
    }
  }
}
