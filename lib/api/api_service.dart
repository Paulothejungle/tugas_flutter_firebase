
import 'package:http/http.dart' as http;

class ApiService {
  static const String baseUrl =
      'https://subject-stoic-confined.ngrok-free.dev';

  static Future<void> testConnection() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/'),
        headers: {
          'ngrok-skip-browser-warning': 'true',
        },
      );

      print('Status: ${response.statusCode}');
      print('Response: ${response.body}');
    } catch (e) {
      print('Connection Error: $e');
    }
  }
}
