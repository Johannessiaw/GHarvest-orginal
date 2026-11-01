/// Community models for posts, comments, and outbreak alerts.
library;

import 'dart:typed_data';

/// Telegram-style reaction emojis supported across the app.
const List<String> kReactionEmojis = ['👍', '❤️', '😍', '😂', '😮', '😢'];

/// Safely converts a dynamic reaction map (which on web may surface as a
/// JS-interop map) into a stable `Map<String,int>` so callers never crash.
Map<String, int> toReactionMap(dynamic value) {
  if (value == null) return const {};
  if (value is Map<String, int>) return value;
  if (value is Map) {
    final result = <String, int>{};
    value.forEach((key, val) {
      result['$key'] = (val is num) ? val.toInt() : 0;
    });
    return result;
  }
  return const {};
}

/// A single comment on a post / weather / market / outbreak item.
class Comment {
  final String author;
  final String text;
  final DateTime time;
  final bool isMe;
  final Map<String, int> reactions;

  const Comment({
    required this.author,
    required this.text,
    required this.time,
    this.isMe = false,
    this.reactions = const {},
  });

  Comment copyWith({Map<String, int>? reactions}) {
    return Comment(
      author: author,
      text: text,
      time: time,
      isMe: isMe,
      reactions: reactions ?? this.reactions,
    );
  }
}

/// Safely converts any list of comments into a properly-typed `List<Comment>`.
///
/// On Flutter web, JSON decoded arrays can surface as a JS-interop type
/// (`JArray<dynamic>`) that only satisfies `List<dynamic>` at runtime, not
/// `List<Comment>`. This helper normalises the incoming value (which may be a
/// `List<Comment>`, a `List<dynamic>`, a `JArray`, or `null`) into a stable
/// `List<Comment>` so callers never hit a runtime subtype error.
List<Comment> toCommentList(dynamic value) {
  if (value == null) return const [];
  if (value is List<Comment>) return value;
  // Iterate generically so a `List<dynamic>` / `JArray<dynamic>` is converted
  // element-by-element, retaining only genuine Comment instances.
  final result = <Comment>[];
  if (value is List) {
    for (final element in value) {
      if (element is Comment) {
        result.add(element);
      }
    }
  }
  return result;
}

/// A user post published from the "post" button on the home screen.
class CommunityPost {
  final String id;
  final String author;
  final String text;
  final String? imageUrl;
  final Uint8List? imageBytes;
  final bool isVideo;
  final DateTime time;
  final List<Comment> comments;
  final Map<String, int> reactions;
  final int views;

  const CommunityPost({
    required this.id,
    required this.author,
    required this.text,
    this.imageUrl,
    this.imageBytes,
    this.isVideo = false,
    required this.time,
    this.comments = const [],
    this.reactions = const {},
    this.views = 0,
  });

  CommunityPost copyWith({
    List<Comment>? comments,
    Map<String, int>? reactions,
    int? views,
  }) {
    return CommunityPost(
      id: id,
      author: author,
      text: text,
      imageUrl: imageUrl,
      imageBytes: imageBytes,
      isVideo: isVideo,
      time: time,
      comments: comments ?? this.comments,
      reactions: reactions ?? this.reactions,
      views: views ?? this.views,
    );
  }
}

/// An outbreak / crop alert displayed as a square card with an image.
class OutbreakItem {
  final String id;
  final String title;
  final String description;
  final String imageUrl;
  final DateTime timestamp;
  final List<Comment> comments;

  const OutbreakItem({
    required this.id,
    required this.title,
    required this.description,
    required this.imageUrl,
    required this.timestamp,
    this.comments = const [],
  });
}

/// Sample outbreak items (okra, tomatoes, plantain, pawpaw, etc.).
final List<OutbreakItem> sampleOutbreaks = [
  OutbreakItem(
    id: 'ob-1',
    title: 'Okra',
    description: 'Okra Leaf Curl Virus spreading in the Ashanti region.',
    imageUrl:
        'https://images.unsplash.com/photo-1570272817931-4cf8e9480969?auto=format&fit=crop&w=600&q=80',
    timestamp: DateTime.now().subtract(const Duration(hours: 1)),
    comments: [
      Comment(
        author: 'Ama Mensah',
        text: 'I noticed this on my farm too. Any spray recommendations?',
        time: DateTime.now().subtract(const Duration(hours: 2)),
      ),
    ],
  ),
  OutbreakItem(
    id: 'ob-2',
    title: 'Tomatoes',
    description: 'Late blight reported in tomato farms near Techiman.',
    imageUrl:
        'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?auto=format&fit=crop&w=600&q=80',
    timestamp: DateTime.now().subtract(const Duration(hours: 3)),
    comments: [
      Comment(
        author: 'Kojo Owusu',
        text: 'Spray with copper fungicide early morning. It works.',
        time: DateTime.now().subtract(const Duration(hours: 5)),
      ),
    ],
  ),
  OutbreakItem(
    id: 'ob-3',
    title: 'Plantain',
    description: 'Black sigatoka disease affecting young plantain leaves.',
    imageUrl:
        'https://images.unsplash.com/photo-1518976024611-4882fca5d246?auto=format&fit=crop&w=600&q=80',
    timestamp: DateTime.now().subtract(const Duration(days: 2)),
    comments: [
      Comment(
        author: 'Nana Adjei',
        text: 'Remove infected leaves and improve drainage.',
        time: DateTime.now().subtract(const Duration(days: 1)),
      ),
    ],
  ),
  OutbreakItem(
    id: 'ob-4',
    title: 'Pawpaw',
    description: 'Papaya ringspot virus alert in the Central Region.',
    imageUrl:
        'https://images.unsplash.com/photo-1541348263662-e068662d82af?auto=format&fit=crop&w=600&q=80',
    timestamp: DateTime.now().subtract(const Duration(hours: 8)),
    comments: [
      Comment(
        author: 'Abena Kusi',
        text: 'Is my whole farm at risk? Please advise.',
        time: DateTime.now().subtract(const Duration(hours: 8)),
      ),
    ],
  ),
  OutbreakItem(
    id: 'ob-5',
    title: 'Maize',
    description: 'Fall armyworm detected in Northern Region maize fields.',
    imageUrl:
        'https://images.unsplash.com/photo-1501004318641-b39e6451bec6?auto=format&fit=crop&w=600&q=80',
    timestamp: DateTime.now().subtract(const Duration(days: 4)),
    comments: const [],
  ),
  OutbreakItem(
    id: 'ob-6',
    title: 'Cassava',
    description:
        'Cassava mosaic disease alert — spray and use resistant varieties.',
    imageUrl:
        'https://images.unsplash.com/photo-1543332164-8c0071bb0a87?auto=format&fit=crop&w=600&q=80',
    timestamp: DateTime.now().subtract(const Duration(days: 6)),
    comments: const [],
  ),
];
