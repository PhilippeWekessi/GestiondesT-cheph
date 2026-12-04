/// Règle des mots de passe : 8 caractères minimum, une lettre et un chiffre.
String? validateNewPassword(String? value) {
  final v = value ?? '';
  if (v.isEmpty) return 'Le mot de passe est obligatoire';
  if (v.length < 8) return '8 caractères minimum';
  if (!RegExp(r'[A-Za-z]').hasMatch(v)) return 'Ajoutez au moins une lettre';
  if (!RegExp(r'\d').hasMatch(v)) return 'Ajoutez au moins un chiffre';
  return null;
}

/// Score de force de 0 (vide) à 4 (très fort).
int passwordScore(String v) {
  if (v.isEmpty) return 0;
  var score = 0;
  if (v.length >= 8) score++;
  if (RegExp(r'[a-z]').hasMatch(v) && RegExp(r'[A-Z]').hasMatch(v)) score++;
  if (RegExp(r'\d').hasMatch(v)) score++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(v)) score++;
  if (v.length < 8 && score > 1) score = 1; // trop court : faible
  return score == 0 ? 1 : score;
}