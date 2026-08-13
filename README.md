# Safereen Zone

App Flutter de automações pessoais. Inclui contador e diário com registros
diários sincronizados por usuário no Cloud Firestore.

## Firebase

1. No Firebase Console, habilite **Authentication > E-mail/senha** e crie o
   banco **Cloud Firestore**.
2. Copie `firebase.example.json` para `firebase.json`.
3. Preencha os valores com as mesmas variáveis `VITE_FIREBASE_*` usadas pelo
   projeto antigo.
4. Execute:

```powershell
flutter run --dart-define-from-file=firebase.json
```

O arquivo real `firebase.json` está ignorado pelo Git.

## Regras recomendadas do Firestore

```text
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{userId}/{document=**} {
      allow read, write: if request.auth != null && request.auth.uid == userId;
    }
  }
}
```

As fotos de perfil são compactadas e armazenadas no documento privado do
usuário no Firestore. Isso evita exigir o plano Blaze, atualmente obrigatório
para usar o Firebase Storage.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
