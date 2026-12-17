import 'package:http/http.dart' as http;

const bool usesBrowserCookies = false;

http.Client createClient() => http.Client();
