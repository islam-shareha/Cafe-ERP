import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

const bool usesBrowserCookies = true;

http.Client createClient() => BrowserClient()..withCredentials = true;
