import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../widgets/brand_mark.dart';

class FirebaseSetupPage extends StatelessWidget {
  const FirebaseSetupPage({super.key, this.error});
  final Object? error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: AppColors.softCream,
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: AppColors.sand),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const BrandMark(),
                  const SizedBox(height: 30),
                  const Text(
                    'Conecte seu Firebase',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'As credenciais do projeto antigo não estavam no repositório. '
                    'Adicione-as ao arquivo firebase.json e execute usando '
                    '--dart-define-from-file=firebase.json.',
                    style: TextStyle(color: AppColors.muted, height: 1.5),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 18),
                    Text(
                      'Erro: $error',
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
