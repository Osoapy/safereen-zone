import 'dart:async';

/// Gravações no Firestore valem na hora no aparelho, mas o Future só termina
/// quando o servidor confirma. Sem internet ele nunca termina, e quem espera
/// por ele trava a tela ou não chega ao passo seguinte.
extension OfflineWrite on Future<void> {
  /// Espera a confirmação por até [wait]; depois disso segue em frente, com a
  /// gravação já na fila local para ser enviada quando a rede voltar. Erros
  /// que cheguem nesse prazo (ex.: sem permissão) continuam sendo lançados.
  Future<void> orQueued([Duration wait = const Duration(seconds: 3)]) {
    // Future<void> próprio: o original pode ser Future<DocumentReference>.
    Future<void> confirmed() async => await this;
    return confirmed().timeout(wait, onTimeout: () {});
  }
}
