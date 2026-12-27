import 'dart:io';
import 'package:flutter/foundation.dart';
import '../constants/api_constants.dart';
import 'api_client.dart';
import 'app_version.dart';

class AppLaunchService {
  AppLaunchService([ApiClient? client]) : _api = client ?? ApiClient.instance;
  final ApiClient _api;

  Future<Map<String, dynamic>> maintenance() =>
      _api.get(ApiConstants.appMaintenance, query: {'app': 'worker'});

  Future<Map<String, dynamic>> update() async {
    final version = await installedAppVersion();
    return _api.get(
      ApiConstants.appUpdate,
      query: {
        'app': 'worker',
        'platform': Platform.isIOS ? 'ios' : 'android',
        'version': ?version,
      },
    );
  }
}

class AppLaunchState {
  static final update = ValueNotifier<Map<String, dynamic>?>(null);
}
