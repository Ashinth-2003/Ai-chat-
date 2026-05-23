import 'dart:convert';
import 'package:http/http.dart' as http;

class GeminiService {
  static const apiKey = "AIzaSyAfPjs2MC5KfDOI-enRyFlkUOwmEsBVjxY";

  static Future<String> sendMessage(String message) async {
    final url =
        "https://generativelanguage.googleapis.com/v1/models/gemini-2.0-flash:generateContent?key=$apiKey";

    final response = await http.post(
      Uri.parse(url),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({
        "contents": [
          {
            "parts": [
              {"text": message},
            ],
          },
        ],
      }),
    );

    final data = jsonDecode(response.body);

    print(data);

    if (data['candidates'] != null) {
      return data['candidates'][0]['content']['parts'][0]['text'];
    } else {
      return data['error']['message'];
    }
  }
}
