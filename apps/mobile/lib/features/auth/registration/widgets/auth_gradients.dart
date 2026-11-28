import 'package:flutter/material.dart';

class AuthGradients {
  // Step 1 & 2 — Blue (145.22deg, #155DFC → #00B8DB)
  static const blue = LinearGradient(
    begin: Alignment(-0.57, -1.0),
    end: Alignment(0.57, 1.0),
    colors: [Color(0xFF155DFC), Color(0xFF00B8DB)],
  );

  // Step 3 — Purple (145.22deg, #7F22FE → #615FFF)
  static const purple = LinearGradient(
    begin: Alignment(-0.57, -1.0),
    end: Alignment(0.57, 1.0),
    colors: [Color(0xFF7F22FE), Color(0xFF615FFF)],
  );

  // Step 4 — Green (142.82deg, #00BC7D → #00D5BE)
  static const green = LinearGradient(
    begin: Alignment(-0.57, -1.0),
    end: Alignment(0.57, 1.0),
    colors: [Color(0xFF00BC7D), Color(0xFF00D5BE)],
  );
}
