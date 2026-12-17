import 'dart:io';

import 'package:exif/exif.dart' as exif;

/// Parsed EXIF metadata for a single media file.
class ExifData {
  const ExifData({
    this.cameraMake,
    this.cameraModel,
    this.iso,
    this.shutterSpeed,
    this.focalLength,
    this.aperture,
    this.latitude,
    this.longitude,
  });

  /// Camera manufacturer, if recorded.
  final String? cameraMake;

  /// Camera model, if recorded.
  final String? cameraModel;

  /// ISO speed rating, if recorded.
  final int? iso;

  /// Exposure time as recorded by the camera (e.g. `1/250`).
  final String? shutterSpeed;

  /// Focal length in millimeters, if recorded.
  final double? focalLength;

  /// Aperture formatted as `f/<number>`, if recorded.
  final String? aperture;

  /// GPS latitude in decimal degrees, if recorded.
  final double? latitude;

  /// GPS longitude in decimal degrees, if recorded.
  final double? longitude;
}

/// Reads and parses EXIF metadata from [filePath], or null if unreadable.
Future<ExifData?> readExifFromPath(String? filePath) async {
  final bytes = await _readFileBytesOrNull(filePath);
  if (bytes == null) return null;
  try {
    return await parseExifData(bytes);
  } catch (_) {
    return null;
  }
}

/// Reads EXIF capture time as epoch milliseconds, if present.
Future<int?> readExifDateTakenMsFromPath(String? filePath) async {
  final bytes = await _readFileBytesOrNull(filePath);
  if (bytes == null) return null;
  try {
    return await readExifDateTakenMsFromBytes(bytes);
  } catch (_) {
    return null;
  }
}

/// Reads bytes of [filePath] if it exists, otherwise null.
Future<List<int>?> _readFileBytesOrNull(String? filePath) async {
  if (filePath == null || filePath.isEmpty) return null;
  try {
    final file = File(filePath);
    if (!file.existsSync()) return null;
    return await file.readAsBytes();
  } catch (_) {
    return null;
  }
}

/// Reads EXIF capture time from raw image [bytes] as epoch milliseconds.
Future<int?> readExifDateTakenMsFromBytes(List<int> bytes) async {
  try {
    final tags = await exif.readExifFromBytes(bytes);
    if (tags.isEmpty) return null;

    final original = tags['EXIF DateTimeOriginal']?.printable;
    final digitized = tags['EXIF DateTimeDigitized']?.printable;
    final imageDate = tags['Image DateTime']?.printable;
    final parsed =
        _parseExifDateTime(original) ??
        _parseExifDateTime(digitized) ??
        _parseExifDateTime(imageDate);
    return parsed?.millisecondsSinceEpoch;
  } catch (_) {
    return null;
  }
}

DateTime? _parseExifDateTime(String? value) {
  if (value == null || value.isEmpty) return null;
  final parts = value.trim().split(' ');
  if (parts.length != 2) return null;

  final dateParts = parts[0].split(':');
  if (dateParts.length != 3) return null;

  final year = int.tryParse(dateParts[0]);
  final month = int.tryParse(dateParts[1]);
  final day = int.tryParse(dateParts[2]);
  if (year == null || month == null || day == null) return null;

  final timeParts = parts[1].split(':');
  if (timeParts.length != 3) return null;

  final hour = int.tryParse(timeParts[0]);
  final minute = int.tryParse(timeParts[1]);
  final second = int.tryParse(timeParts[2]);
  if (hour == null || minute == null || second == null) return null;

  return DateTime(year, month, day, hour, minute, second);
}

/// Parses EXIF metadata from raw image [bytes], or null if none is present.
Future<ExifData?> parseExifData(List<int> bytes) async {
  try {
    final tags = await exif.readExifFromBytes(bytes);
    if (tags.isEmpty) return null;

    final make = tags['Image Make']?.printable;
    final model = tags['Image Model']?.printable;
    final isoStr = tags['EXIF ISOSpeedRatings']?.printable;
    final shutter = tags['EXIF ExposureTime']?.printable;
    final focalStr = tags['EXIF FocalLength']?.printable;
    final apertureStr = tags['EXIF FNumber']?.printable;

    double? lat;
    double? lng;
    final latRef = tags['GPS GPSLatitudeRef']?.printable;
    final latVals = tags['GPS GPSLatitude']?.values;
    final lngRef = tags['GPS GPSLongitudeRef']?.printable;
    final lngVals = tags['GPS GPSLongitude']?.values;
    if (latVals != null && latVals.length >= 3) {
      lat = _dmsToDecimal(latVals.toList(), latRef == 'S');
    }
    if (lngVals != null && lngVals.length >= 3) {
      lng = _dmsToDecimal(lngVals.toList(), lngRef == 'W');
    }

    return ExifData(
      cameraMake: make,
      cameraModel: model,
      iso: int.tryParse(isoStr ?? ''),
      shutterSpeed: shutter,
      focalLength: double.tryParse(focalStr ?? ''),
      aperture: apertureStr != null ? 'f/$apertureStr' : null,
      latitude: lat,
      longitude: lng,
    );
  } catch (_) {
    return null;
  }
}

double _dmsToDecimal(List<dynamic> values, bool negative) {
  double d = 0;
  if (values.isNotEmpty) d += _toDouble(values[0]);
  if (values.length > 1) d += _toDouble(values[1]) / 60;
  if (values.length > 2) d += _toDouble(values[2]) / 3600;
  return negative ? -d : d;
}

double _toDouble(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is exif.Ratio) return value.toDouble();
  return double.tryParse(value.toString()) ?? 0;
}
