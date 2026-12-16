import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'service_playlist.dart';

/// A saved, named service order with metadata, persisted in SQLite and
/// portable as a `.zsp` (Zestage Service Plan) file.
@immutable
class ServicePlan {
  static const String zspFormat = 'zestage.serviceplan.v1';

  final String id;
  final String title;
  final DateTime? serviceDate;
  final String notes;
  final List<PlaylistItem> items;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ServicePlan({
    required this.id,
    required this.title,
    this.serviceDate,
    this.notes = '',
    this.items = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  /// Creates an empty plan with a time-based id.
  factory ServicePlan.create({String title = 'Untitled Service'}) {
    final now = DateTime.now();
    return ServicePlan(
      id: 'plan_${now.microsecondsSinceEpoch}',
      title: title,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Snapshots the live [playlist] into a plan, keeping [base] metadata.
  factory ServicePlan.fromPlaylist(
    ServicePlaylist playlist, {
    ServicePlan? base,
  }) {
    final now = DateTime.now();
    return ServicePlan(
      id: base?.id ?? 'plan_${now.microsecondsSinceEpoch}',
      title: playlist.name,
      serviceDate: base?.serviceDate,
      notes: base?.notes ?? '',
      items: List.of(playlist.items),
      createdAt: base?.createdAt ?? now,
      updatedAt: now,
    );
  }

  ServicePlan copyWith({
    String? id,
    String? title,
    DateTime? serviceDate,
    String? notes,
    List<PlaylistItem>? items,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ServicePlan(
      id: id ?? this.id,
      title: title ?? this.title,
      serviceDate: serviceDate ?? this.serviceDate,
      notes: notes ?? this.notes,
      items: items ?? this.items,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Loads this plan into the live [playlist].
  void applyTo(ServicePlaylist playlist) =>
      playlist.replaceWith(title, List.of(items));

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        if (serviceDate != null)
          'serviceDate': serviceDate!.millisecondsSinceEpoch,
        'notes': notes,
        'items': items.map((i) => i.toJson()).toList(),
        'createdAt': createdAt.millisecondsSinceEpoch,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  factory ServicePlan.fromJson(Map<String, dynamic> json) {
    return ServicePlan(
      id: json['id'] as String,
      title: json['title'] as String? ?? 'Untitled Service',
      serviceDate: json['serviceDate'] is int
          ? DateTime.fromMillisecondsSinceEpoch(json['serviceDate'] as int)
          : null,
      notes: json['notes'] as String? ?? '',
      items: (json['items'] as List<dynamic>? ?? const [])
          .map((i) => PlaylistItem.fromJson(i as Map<String, dynamic>))
          .toList(),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (json['createdAt'] as int?) ?? 0,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['updatedAt'] as int?) ?? 0,
      ),
    );
  }

  /// Serializes to the portable `.zsp` JSON envelope.
  String exportZsp() => const JsonEncoder.withIndent('  ').convert({
        'format': zspFormat,
        'exportedAt': DateTime.now().millisecondsSinceEpoch,
        'plan': toJson(),
      });

  /// Parses a `.zsp` document. Throws [FormatException] on invalid input.
  /// A fresh id is assigned when [asCopy] is true so imports never overwrite
  /// an existing plan.
  static ServicePlan parseZsp(String raw, {bool asCopy = true}) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const FormatException('Not a valid .zsp file (invalid JSON).');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != zspFormat ||
        decoded['plan'] is! Map<String, dynamic>) {
      throw const FormatException('Not a valid Zestage service plan.');
    }
    final plan = ServicePlan.fromJson(decoded['plan'] as Map<String, dynamic>);
    if (!asCopy) return plan;
    final now = DateTime.now();
    return plan.copyWith(
      id: 'plan_${now.microsecondsSinceEpoch}',
      createdAt: now,
      updatedAt: now,
    );
  }
}

