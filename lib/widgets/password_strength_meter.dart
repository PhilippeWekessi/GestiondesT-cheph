import 'package:flutter/material.dart';

import '../utils/password_policy.dart';

/// Indicateur de force + liste des règles, mis à jour pendant la saisie.
class PasswordStrengthMeter extends StatelessWidget {
  final TextEditingController controller;

  const PasswordStrengthMeter({super.key, required this.controller});

  static const _labels = ['', 'Faible', 'Moyen', 'Fort', 'Très fort'];
  static const _colors = [
    Color(0xFFE0E0E0),
    Color(0xFFE53935),
    Color(0xFFFB8C00),
    Color(0xFF7CB342),
    Color(0xFF43A047),
  ];

  Widget _rule(String text, bool ok) {
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 15,
            color: ok ? const Color(0xFF43A047) : Colors.black38,
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              color: ok ? Colors.black87 : Colors.black54,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final pwd = value.text;
        final score = passwordScore(pwd);
        final color = _colors[score];

        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  for (var i = 0; i < 4; i++)
                    Expanded(
                      child: Container(
                        height: 5,
                        margin: EdgeInsets.only(right: i < 3 ? 4 : 0),
                        decoration: BoxDecoration(
                          color: i < score ? color : const Color(0xFFE0E0E0),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 64,
                    child: Text(
                      _labels[score],
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
              _rule('8 caractères minimum', pwd.length >= 8),
              _rule('Au moins une lettre', RegExp(r'[A-Za-z]').hasMatch(pwd)),
              _rule('Au moins un chiffre', RegExp(r'\d').hasMatch(pwd)),
            ],
          ),
        );
      },
    );
  }
}