import 'package:flutter/material.dart';

class Track {
  final String id;
  final String name;
  final double frequency;
  final String categoryId;
  final bool isFree;
  final IconData? icon;
  final Color? color;

  Track({
    required this.id,
    required this.name,
    required this.frequency,
    required this.categoryId,
    this.isFree = false,
    this.icon,
    this.color,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'frequency': frequency,
      'categoryId': categoryId,
      'isFree': isFree,
    };
  }

  factory Track.fromJson(Map<String, dynamic> json) {
    return Track(
      id: json['id'] as String,
      name: json['name'] as String,
      frequency: (json['frequency'] as num).toDouble(),
      categoryId: json['categoryId'] as String,
      isFree: json['isFree'] as bool? ?? false,
    );
  }
}
