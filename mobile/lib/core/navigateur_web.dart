import 'package:dio/browser.dart';
import 'package:dio/dio.dart';

/// Aperçu de développement dans un navigateur : le cookie de session y est géré par le navigateur.
void preparerNavigateur(Dio dio) => dio.httpClientAdapter = BrowserHttpClientAdapter(withCredentials: true);
