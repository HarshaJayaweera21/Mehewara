import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class ApiConstants {
  /// Base API URL resolving appropriately across Web, Android Emulator, and iOS
  static String get baseUrl {
    const fromEnv = String.fromEnvironment('API_BASE_URL');
    if (fromEnv.isNotEmpty) {
      return fromEnv;
    }
    if (dotenv.isInitialized &&
        dotenv.env['API_BASE_URL'] != null &&
        dotenv.env['API_BASE_URL']!.trim().isNotEmpty) {
      return dotenv.env['API_BASE_URL']!.trim();
    }
    if (kIsWeb) {
      return 'http://51.79.240.142/api';
    } else {
      return 'http://51.79.240.142/api';
    }
  }

  // Endpoints
  static const String login = '/auth/login';
  static const String register = '/auth/register';
  static const String reports = '/reports';
  static const String reportPhotos = '/reports/photos';
  static const String residentReports = '/resident/reports';
  static const String crewProfile = '/crew/profile';
  static const String crewStatus = '/crew/status';
  static const String crewWorkOrders = '/crew/work-orders';
  static const String crews = '/crews';
  static const String crewAvailability = '/crews/availability';
}
