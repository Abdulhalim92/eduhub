import 'package:flutter/material.dart';

import 'app/app.dart';
import 'state/app_state.dart';

void main() {
  const apiBaseUrl = String.fromEnvironment('API_BASE_URL');
  final initialMode =
      apiBaseUrl.isNotEmpty ? DataMode.api : DataMode.mock;

  final appState = AppState(
    initialMode: initialMode,
    initialBaseUrl:
        apiBaseUrl.isNotEmpty ? apiBaseUrl : 'http://localhost:8080',
  );

  runApp(LiniyaApp(appState: appState));
}
