import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/config/api_config.dart';

/// Picks a photo, shrinks it on the phone, and uploads it to /media.
///
/// Answers with a `media://` reference to save on a plan or profile, or null
/// when the member backed out of the picker.
abstract final class PhotoUpload {
  static const scheme = 'media://';

  /// Where a `media://` reference is served from.
  static String urlOf(String ref) => '${ApiConfig.baseUrl}/media/${ref.substring(scheme.length)}';

  static Future<String?> pick({ImageSource source = ImageSource.gallery, double maxSide = 1600}) async {
    final file = await ImagePicker().pickImage(source: source, maxWidth: maxSide, maxHeight: maxSide, imageQuality: 82);
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    final name = file.name.toLowerCase();
    final mime = name.endsWith('.png')
        ? 'image/png'
        : name.endsWith('.webp')
        ? 'image/webp'
        : 'image/jpeg';
    final res = await apiClient.post('/media', auth: true, body: {'mime': mime, 'data': base64Encode(bytes)});
    return res['url'] as String;
  }
}
