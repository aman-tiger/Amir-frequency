import 'package:flutter/material.dart';
import 'track_model.dart';

class Category {
  final String id;
  final String name;
  final String description;
  final IconData icon;
  final Color? color;
  final List<Track> tracks;

  Category({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.tracks,
    this.color,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'tracks': tracks.map((t) => t.toJson()).toList(),
    };
  }
}
