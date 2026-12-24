import 'package:firebase_auth/firebase_auth.dart';

/// Conta do dono do app. Usa um som de alarme próprio e pode ter dados do
/// antigo módulo de RPG no Firestore (apagados junto com a conta).
abstract final class MasterAccount {
  static const email = 'oosoapy@gmail.com';

  static bool isMaster(User? user) =>
      user?.email?.trim().toLowerCase() == email;
}
