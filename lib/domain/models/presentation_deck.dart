import 'package:flutter/foundation.dart';

import 'projection_slide.dart';
import 'service_playlist.dart';

/// Standalone presentation deck containing a collection of ordered slides,
/// speaker metadata, and optional default background styling.
@immutable
class PresentationDeck {
  static const String zdeckFormat = 'zestage.presentation.v1';
  static const String manifestFileName = 'deck.json';

  final String id;
  final String title;
  final String speaker;
  final String description;
  final List<String> tags;
  final List<ProjectionSlide> slides;
  final BackgroundSpec? defaultBackground;
  final DateTime createdAt;
  final DateTime updatedAt;

  const PresentationDeck({
    required this.id,
    required this.title,
    this.speaker = '',
    this.description = '',
    this.tags = const [],
    this.slides = const [],
    this.defaultBackground,
    required this.createdAt,
    required this.updatedAt,
  });

  static int _nextDeckSequence = 0;

  /// Creates a new empty deck with fresh timestamps.
  factory PresentationDeck.create({
    required String title,
    String speaker = '',
    String description = '',
    List<String> tags = const [],
    BackgroundSpec? defaultBackground,
  }) {
    final now = DateTime.now();
    return PresentationDeck(
      id: 'deck_${now.microsecondsSinceEpoch}_${_nextDeckSequence++}',
      title: title,
      speaker: speaker,
      description: description,
      tags: tags,
      slides: const [],
      defaultBackground: defaultBackground ?? BackgroundSpec.shaderAurora,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Creates a [PresentationDeck] from an existing [PlaylistItem].
  factory PresentationDeck.fromPlaylistItem(
    PlaylistItem item, {
    String speaker = '',
    String description = '',
    List<String>? tags,
  }) {
    final now = DateTime.now();
    return PresentationDeck(
      id: item.presentationDeckId ?? 'deck_${now.microsecondsSinceEpoch}',
      title: item.title,
      speaker: speaker,
      description: description,
      tags: tags ?? const [],
      slides: List.unmodifiable(item.slides),
      defaultBackground: item.slides.isNotEmpty
          ? item.slides.first.background
          : BackgroundSpec.shaderAurora,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Converts this deck into a runnable [PlaylistItem] for the service queue.
  PlaylistItem toPlaylistItem() {
    return PlaylistItem.fromPresentationDeck(this);
  }

  PresentationDeck copyWith({
    String? id,
    String? title,
    String? speaker,
    String? description,
    List<String>? tags,
    List<ProjectionSlide>? slides,
    BackgroundSpec? defaultBackground,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return PresentationDeck(
      id: id ?? this.id,
      title: title ?? this.title,
      speaker: speaker ?? this.speaker,
      description: description ?? this.description,
      tags: tags ?? this.tags,
      slides: slides ?? this.slides,
      defaultBackground: defaultBackground ?? this.defaultBackground,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'speaker': speaker,
    'description': description,
    'tags': tags,
    'slides': slides.map((s) => s.toJson()).toList(),
    if (defaultBackground != null)
      'defaultBackground': defaultBackground!.toJson(),
    'createdAt': createdAt.millisecondsSinceEpoch,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
  };

  factory PresentationDeck.fromJson(Map<String, dynamic> json) {
    return PresentationDeck(
      id: json['id'] as String,
      title: json['title'] as String? ?? 'Untitled Deck',
      speaker: json['speaker'] as String? ?? '',
      description: json['description'] as String? ?? '',
      tags: (json['tags'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      slides: (json['slides'] as List<dynamic>? ?? const [])
          .map((s) => ProjectionSlide.fromJson(s as Map<String, dynamic>))
          .toList(),
      defaultBackground: json['defaultBackground'] is Map<String, dynamic>
          ? BackgroundSpec.fromJson(
              json['defaultBackground'] as Map<String, dynamic>,
            )
          : null,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (json['createdAt'] as int?) ?? 0,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['updatedAt'] as int?) ?? 0,
      ),
    );
  }
}
