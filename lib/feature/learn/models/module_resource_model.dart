import 'package:flutter/material.dart';

import 'file_ref.dart';

/// A downloadable/linkable resource on a module — `GET /modules/:id/resources`.
/// The payload is either an inline [url] (e.g. a `link`) or a [files] entry
/// (e.g. a `pdf`).
class ModuleResourceModel {
  const ModuleResourceModel({
    required this.id,
    required this.title,
    this.type = 'link',
    this.description,
    this.url,
    this.files = const [],
    this.order,
  });

  final int id;
  final String title;

  /// `pdf | link | image | video | text | …`.
  final String type;
  final String? description;
  final String? url;
  final List<FileRef> files;
  final int? order;

  /// The thing to actually open: the inline url, else the first file.
  String? get primaryUrl {
    if (url != null && url!.trim().isNotEmpty) return url;
    return files.isNotEmpty ? files.first.url : null;
  }

  IconData get icon {
    switch (type) {
      case 'pdf':
        return Icons.picture_as_pdf_outlined;
      case 'link':
        return Icons.link_rounded;
      case 'image':
        return Icons.image_outlined;
      case 'video':
        return Icons.play_circle_outline_rounded;
      case 'text':
        return Icons.description_outlined;
      default:
        return Icons.insert_drive_file_outlined;
    }
  }

  factory ModuleResourceModel.fromJson(Map<String, dynamic> json) {
    return ModuleResourceModel(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      type: json['type'] as String? ?? 'link',
      description: json['description'] as String?,
      url: json['url'] as String?,
      files: FileRef.listFromJson(json['files']),
      order: json['order'] as int?,
    );
  }
}
