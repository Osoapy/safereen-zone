# Safereen Zone

App Flutter de organização pessoal. Inclui uma lista de tarefas reordenável,
contadores, notas, diário com registros sincronizados por usuário no Cloud
Firestore e um jogo de Sudoku com níveis de dificuldade.

Na lista de tarefas, arraste o número à esquerda de uma tarefa para mudar sua
posição. A numeração acompanha automaticamente a nova ordem.

Nos contadores, o cadeado bloqueia: fica só o número, sem aumentar, diminuir nem
apagar, até você desbloquear.

No Sudoku, escolha entre fácil, intermediário e difícil. Cada tabuleiro gerado
tem uma única solução; cada nível guarda a própria partida, os erros ficam em
vermelho com contador e um número trava quando todos estão no lugar certo.

As tarefas podem ter **lembrete** (uma vez ou em dias da semana), que toca com
o som de notificação padrão do aparelho.

As tarefas aceitam **subtarefas**, e as concluídas ficam numa seção à parte. Os
contadores têm **passo**, **meta** e histórico por dia. Excluir algo em qualquer
lista mostra **Desfazer**.

**Notas** (no estilo do Google Keep): texto com formatação, listas com caixas,
cores e fundos, marcadores, fixar, arquivar, lixeira de 7 dias, lembretes,
imagens, desenhos, gravações e busca. "Compartilhar" de outro app cria uma nota.
Segure uma nota e arraste para reordenar (vira **Minha ordem**).

**Colaboradores**: em Notas, abra a nota › menu › **Colaboradores** e convide
pelo e-mail da conta Safereen Zone. A pessoa aceita em Notas, já logada e com o
e-mail confirmado, e todos editam juntos. O conteúdo mora em `sharedNotes`; cor,
marcadores, lembrete e ordem são de cada um. Precisa das regras de
`firestore.rules` publicadas.

**Diário**: busca, calendário de humor, "neste dia" de anos anteriores e
bloqueio pela digital ou senha do celular.

A tela inicial mostra o resumo de **Hoje** e busca em tudo. O **tema escuro**
fica em Configurações e a cópia dos dados (JSON ou CSV) em **Conta > Exportar
meus dados**.

**Widgets** do Android: Tarefas, Contadores e Notas. O que é tocado neles
aparece na hora e vai para a conta quando o app é aberto.

**Flashcards**: crie decks, leia a frente, digite o que acha e a carta vira.
Usa repetição espaçada (SM-2, a base do Anki): depois de acertar você diz se
foi Difícil, Bom ou Fácil, e isso decide em quantos dias a carta volta
(sempre "Bom": 1 → 6 → 15 → 38 → 95 dias); errar faz ela voltar na hora e
amanhã. O limite diário (20 cartas por padrão) muda por deck, dá para estudar ao
contrário (do verso para a frente) e importar listas ou CSV. Capitais do Brasil e Capitais
do mundo já vêm prontos; Morse e Tabela periódica ficam em **Adicionar deck
pronto**. Segure um deck para apagá-lo (os prontos voltam por ali) e arraste
para mudar a ordem. Capitais do mundo traz todos os países (193 da ONU, Vaticano
e Palestina) e a Tabela periódica, os 118 elementos; dentro do deck, **Mais
famosos** reduz aos principais sem perder o progresso dos outros. Um aviso diário lembra quando há cartas
pendentes, cada vez mais frequente e chamativo se você ignorar (intensidade no
sino da tela: Desligado, Leve, Normal ou Insistente).

Apps extras: **Timer** (timers salvos, em qualquer
ordem, que tocam o alarme no zero) e **Foco** (timer Pomodoro com durações
livres, notificação no fim e gráfico da semana). Todos podem ser escondidos em
Configurações.

O app também permite agendar alarmes locais no Android. O som é escolhido em
**Alarmes > Som do alarme** (qualquer arquivo de áudio do celular, copiado para
dentro do app). Sem escolha, a conta mestre usa
`assets/android_res/raw/safereen_alarm_v2.mp3` e as demais contas usam
`assets/android_res/raw/alarm_default.mp3` (faixa NCS; se o arquivo não existir
no build, cai no som de alarme do Android). Toque num alarme para editá-lo,
inclusive os que já passaram, para reutilizar sem criar outro. Ao desligar um
alarme que repete, dá para pular só a próxima vez ou desligar todas. Ele é agendado com `AlarmManager.setAlarmClock()` e toca num
serviço em primeiro plano pelo **stream de alarme** (`USAGE_ALARM`): só o volume
de alarme controla o som, e ele toca no modo silencioso/vibrar, com o volume de
mídia zerado e no Não Perturbe em "somente alarmes". Para quando você dispensa
(ou adia, pelo tempo escolhido) na tela cheia ou na notificação. A lista mostra primeiro o que
toca antes; os que já passaram ficam no fim.

### Testar o alarme

1. Crie um alarme para daqui a 2 minutos e bloqueie a tela.
2. Ative **Não Perturbe** com exceção só para **Alarmes**, coloque o celular no
   **silencioso** e zere o **volume de mídia** (deixe o de alarme alto).
3. O alarme deve tocar, vibrar e abrir a tela cheia sobre a tela de bloqueio.
4. No Android 14+, se a tela cheia não abrir, toque em **Permitir tela cheia**
   na tela de Alarmes.

Cada alarme pode ter **volume gradual**, tempo de **soneca** próprio e **contas
para desligar**.

**Alarme próximo**: 2 horas antes de tocar aparece uma notificação no celular
(sem som, também na tela de bloqueio) com contagem regressiva e o botão **Desativar** (pula só esta vez: alarme
único desliga, alarme que repete vai para a próxima). Dentro do app, uma faixa
laranja "Alarme em X min" aparece na tela inicial e na tela de Alarmes, com o
mesmo botão.

## Safereen Launcher (tela inicial)

O app traz uma tela inicial própria (card **Launcher**, só no Android):
relógio, favoritos e, deslizando para cima, a gaveta com busca e barra A–Z.
Segurar o dedo na tela inicial abre as configurações.

**Ativar**: Launcher › ligue **Usar como tela inicial** › **Definir como tela
inicial padrão** › escolha "Safereen Launcher" e "Sempre". Para voltar ao da
Xiaomi, desligue a chave (ou Configurações › Apps › Apps padrão › Tela inicial).

**O que dá para personalizar**
- Estilos prontos: Clássico, Minimalista, Centralizado, Grade e Monocromático.
- Favoritos: adicionar, tirar, renomear e reordenar; com ou sem ícone;
  tamanho, peso e espaçamento do texto; alinhamento (esquerda, centro,
  direita) e posição (em cima, meio, embaixo).
- Relógio: digital, empilhado, analógico ou nenhum; tamanho, peso, 24 h,
  segundos; data curta ou longa; próximo alarme (de qualquer app) e bateria.
- Texto: fonte (padrão, condensada, serifada, mono, Fredoka), cor, sombra e
  maiúsculas.
- Fundo: papel de parede (com escurecimento) ou cor sólida; escurecer ao abrir
  a gaveta; esconder a barra de status; **papel de parede separado para a tela
  inicial e para a tela de bloqueio**.
- Ícones: pacotes de ícones da Play Store (formato Nova/ADW), formato
  (sistema, círculo, squircle, arredondado, quadrado), tamanho e ícones
  monocromáticos (temáticos do Android 13+) com cor do desenho e do fundo.
- Gaveta: lista ou grade (3–6 colunas), ícones, tamanho do texto, ordem A–Z
  ou mais usados, linha de mais usados, barra A–Z (esquerda/direita), teclado
  automático, Enter abre o primeiro resultado, apps ocultos na busca. A busca
  ignora acentos e acha por iniciais ("yt" → YouTube); sem resultado, oferece
  buscar na web ou na Play Store.
- Gestos: deslizar para baixo (busca, notificações ou nada), toque duplo
  (bloquear tela ou abrir app), deslizar para os lados (abrir app), tocar no
  relógio (alarmes ou app) e na data (agenda).
- Apps: renomear, ocultar, favoritar, informações e desinstalar (segure o app).
- Backup: copiar/colar a configuração (texto) e voltar ao visual padrão.

A configuração fica só no aparelho (trocar de celular = use o Backup).

**Tela de bloqueio**: nenhum launcher troca o relógio ou os atalhos da tela de
bloqueio (são do MIUI/HyperOS); o que muda por tela é o papel de parede.

**Bloquear com toque duplo**: precisa ligar *Safereen Launcher: bloquear tela*
em Configurações › Acessibilidade. Como o APK não vem da Play Store, o Android
13+ pode deixar a opção cinza: Informações do app › ⋮ › **Permitir
configurações restritas** e tente de novo.

### Gestos do Safereen (recomendado no Xiaomi, sem root)

Com o Safereen como tela inicial padrão, o HyperOS troca os gestos pelos 3
botões. Em Launcher › **Gestos do Safereen**, o próprio app faz os gestos com
faixas invisíveis nas bordas (pelo serviço de acessibilidade):

- Deslizar rápido de baixo para cima: início.
- Deslizar mais devagar (ou segurar) de baixo para cima: apps abertos.
- Deslizar de uma borda lateral para dentro: voltar.

Para os 3 botões sumirem, dê uma vez pelo PC a permissão
`WRITE_SECURE_SETTINGS`:
```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" shell pm grant com.safereenzone.safereen_hub android.permission.WRITE_SECURE_SETTINGS
```

- Ligue o serviço em Acessibilidade › Apps baixados › Safereen Launcher. Se a
  opção estiver cinza: Informações do app › ⋮ › Permitir configurações
  restritas.
- Os gestos rodam num processo próprio. Se o HyperOS fechar o app (ex.: ao
  arrastar o card nos recentes), o Safereen religa o serviço sozinho ao voltar
  para a tela inicial. Para evitar isso, segure o card do Safereen nos
  recentes e toque no cadeado.
- Desligando os gestos (ou o serviço), os 3 botões voltam.

### Modo banco

Apps de banco costumam recusar o acesso quando há um serviço de acessibilidade
ligado, porque golpes usam essa mesma permissão. O **Modo banco** desliga de
verdade o serviço do Safereen (os gestos param e os 3 botões voltam) e religa
depois. Fica na notificação fixa, no menu da tela inicial do app e em
Launcher › Banco. Sem a permissão `WRITE_SECURE_SETTINGS`, religar abre as
configurações de acessibilidade. Se o banco ainda reclamar, tire também a
permissão "Sobrepor a outros apps".

O modo banco só aparece para quem usa os gestos do Safereen ou tem HyperOS. A
notificação fixa é uma caixa de seleção (já marcada no HyperOS, desmarcada nos
outros) e fica entre as primeiras; se for dispensada, volta.

### Teclado

Card **Teclado** (segurar a vírgula ou a engrenagem do teclado também abre).
Português, inglês e espanhol, emojis, GIFs, acentos ao segurar, vibração e som.
Os GIFs vêm do GIPHY e precisam de uma chave grátis (developers.giphy.com),
colada em Teclado › GIFs. Para já vir no APK e valer para todos, copie
`.env.example` para `.env` e preencha `GIPHY_API_KEY` (build no PC) ou crie o
secret de mesmo nome (releases do GitHub). Dá para extrair a chave de um APK
público: use uma só para isso.

**Área de transferência**: o botão de colar abre os últimos textos copiados, que
ficam só no celular por 1 dia (dá para fixar). Senhas marcadas pelos apps, ou
que parecem senha, não entram.

**Ditado**: o microfone usa o reconhecedor de voz do celular. No Android 13+ o
teclado pede o texto já pontuado; se vier sem pontuação, `DictationText.kt` põe
vírgula, ponto e interrogação por regras simples. Também dá para falar
"vírgula", "ponto final", "interrogação", "nova linha" e "novo parágrafo".

**Corretor**: corrige ao apertar espaço (acentos, letras trocadas, tecla
vizinha) e sugere palavras acima das teclas. Apagar logo depois desfaz. Gírias e
abreviações (pqp, wtf, rt, dd, prc, pprt, fdp, mn, vc, tmj…) não são corrigidas;
a lista fica em `Slang`, no `Speller.kt`. Tocar na palavra digitada, acima das
teclas, ensina o teclado. Em Teclado › **Sublinhado vermelho**, o corretor do
Safereen substitui o do Android nos outros apps. Tudo roda no celular.

Os dicionários (`android/app/src/main/assets/keyboard`) são gerados por
`tool/keyboard_words.py` a partir do
[FrequencyWords](https://github.com/hermitdave/FrequencyWords), de Hermit Dave,
com filtros, sob a licença
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Testes:
`cd android; ./gradlew app:testDebugUnitTest`.

### Chamadas (filtro de golpes)

Card **Chamadas** (Android 10+). Ao ligar, o Android pede para escolher o
Safereen Zone como app de identificação de chamadas e spam. Recusa (ou só
silencia) números ocultos, de origem falsa segundo a operadora, com começos
como 0303, do exterior ou, se você quiser, todos fora dos contatos. Dá para
bloquear e liberar números, também pela lista das últimas chamadas.

O app não pede acesso aos contatos: por isso o Android nem manda para o filtro
as chamadas de quem está neles. Não há consulta a listas de golpistas na
internet. As regras ficam na conta e o histórico só no celular. As decisões
estão em `CallRules.kt`.

### Bismuto

Card **Bismuto** (Android), escondido até ser ligado em Configurações › **Apps
visíveis**. Abre o [Bismuto](https://github.com/Brasilianite/Bismuto) de quem
hospeda: cole o endereço ou o link de convite uma vez. Para trocar, use
**Endereço do Bismuto** nas Configurações.

É o próprio site do servidor num WebView (`BismutoActivity.kt`), então segue a
versão dele sem precisar atualizar o app. O que o WebView não faz sozinho está
em `assets/bismuto/bridge.js`: entrar com o Google pelo navegador, salvar
arquivos em Downloads, transmitir a tela do celular na chamada (sem o som dela)
e mostrar os avisos como notificações.

O Bismuto fica numa tarefa própria: voltar só minimiza. Enquanto ele está nos
recentes, um serviço (`BismutoService.kt`, com a notificação **Bismuto ligado**)
mantém a chamada e a espera por mensagens. Deslizar para fora dos recentes
desliga tudo, e **Me avisar** nos ajustes do Bismuto desliga só os avisos.

### Gestos no Xiaomi / Redmi / POCO

Quando outro launcher vira o padrão, o MIUI/HyperOS troca os gestos pelos 3
botões.

**HyperOS 2/3 (precisa de root).** Os gestos de início, voltar e recentes são
feitos pelo launcher da Xiaomi (`com.miui.home`), que se desliga quando não é
o padrão. A chave `force_fsg_nav_bar` só mostra a barrinha; os gestos não
respondem. Sem root não há como contornar: mantenha os 3 botões ou a tela
inicial da Xiaomi. Com root:

1. Root com Magisk, KernelSU ou APatch e **LSPosed** (Zygisk) instalado.
2. Instale o módulo [HyperLauncher](https://github.com/drake-lol/HyperLauncher/releases)
   e ative no LSPosed com **Launcher do sistema** e **Safereen Zone** marcados
   no escopo. Reinicie.
3. No app: Launcher › Gestos no Xiaomi › **Verificar root** › **Ligar gestos**
   (dá a permissão ao app, liga a chave e reinicia o launcher da Xiaomi). A
   partir daí o Safereen religa os gestos se o sistema desligar.

Sem o módulo instalado, o app nunca liga a chave no HyperOS (a barra ficaria
sem resposta). Para desfazer pelo PC:
```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" shell settings put global force_fsg_nav_bar 0
```

**MIUI (sem HyperOS).** Basta a permissão `WRITE_SECURE_SETTINGS`, dada uma
vez pelo computador (Depuração USB e "Depuração USB (Configurações de
segurança)" ligadas):
```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" shell pm grant com.safereenzone.safereen_hub android.permission.WRITE_SECURE_SETTINGS
```
Depois, no app: Launcher › **Gestos com este launcher**.

## Baixar

Cada versão em **Releases** traz:

- `safereen-zone-vX.Y.Z.apk`: Android de 64 bits (instala e se atualiza sozinho).
- `safereen-zone-vX.Y.Z-windows.zip`: PC com Windows. Extraia a pasta e abra
  `safereen_zone.exe`. Se o Windows reclamar de DLL, instale o
  "Microsoft Visual C++ Redistributable" (x64). No PC não há atualização
  automática: baixe o zip novo quando sair versão.

## Testes automáticos

O workflow `.github/workflows/tests.yml` roda tudo a cada push e pull request:

- **App**: `flutter analyze` e `flutter test`. Usa um Firestore em memória, então
  não precisa de internet, conta nem `firebase.json`.
- **Alarmes**: `tool/test_android.sh`, num emulador Android. Confere que os alarmes
  e o som sobrevivem à atualização, que sair da conta cancela tudo e que o alarme
  toca com som depois de reiniciar o celular, antes do primeiro desbloqueio.
  Também confere os gestos da borda de baixo.

Para rodar os alarmes no PC, ligue um emulador e use (no Git Bash):

```bash
flutter build apk --debug --target-platform android-x64
(cd android && ./gradlew app:assembleDebug app:assembleDebugAndroidTest -Ptarget-platform=android-x64)
bash tool/test_android.sh build/app/outputs/apk/debug/app-debug.apk build/app/outputs/apk/androidTest/debug/app-debug-androidTest.apk
```

O script reinstala o app e reinicia o aparelho, por isso só aceita emulador.

## Gerar APK no Windows

Neste computador, o caminho do Flutter contém espaços. Execute na raiz do
projeto após preencher `firebase.json`:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build-apk.ps1
```

O APK fica em `build/app/outputs/flutter-apk/app-release.apk`.
O script local `build-apk.ps1` está ignorado pelo Git e passa as configurações
do Firebase ao Flutter durante a compilação.

## Atualização automática (GitHub Releases, sem Play Store)

O app **não** é publicado na Play Store. Cada tag `vX.Y.Z` enviada ao GitHub
dispara o workflow [`.github/workflows/release.yml`](.github/workflows/release.yml),
que compila o APK assinado e o publica no GitHub Releases. Ao abrir, o app
consulta `https://api.github.com/repos/<repo>/releases/latest`, compara com a
versão instalada e mostra o diálogo **Nova versão disponível** com as notas da
release. Também dá para verificar em **Configurações > Procurar atualizações**.
O app lê o `latest.json` publicado junto do APK pelo link de download do
GitHub, que não tem o limite de 60 consultas/hora da API (a API só é usada
como reserva).

O Android sempre pede um toque em **Instalar** — fora da Play Store não existe
atualização 100% silenciosa. Na primeira vez ele também pede para permitir
**Instalar apps desconhecidos** para o Safereen Zone.

### Configuração inicial (uma vez só)

O repositório é público, então o app lê as releases dele mesmo, e o workflow
publica com o `GITHUB_TOKEN` automático (nenhum token extra).

1. **Gere a keystore** (precisa do JDK; o do Android Studio serve):

   ```powershell
   keytool -genkeypair -v -keystore $HOME\safereen-release.jks -alias safereen -keyalg RSA -keysize 4096 -validity 36500
   ```

   > ⚠️ **Faça backup** do `.jks` e das senhas (gerenciador de senhas + um
   > pendrive/nuvem privada). Se perder a keystore, nenhuma atualização futura
   > instala por cima do app: será preciso desinstalar e perder os dados locais.
   > Nunca coloque a keystore neste repositório (`*.jks` já está no `.gitignore`).

2. **Converta a keystore para base64**:

   ```powershell
   [Convert]::ToBase64String([IO.File]::ReadAllBytes("$HOME\safereen-release.jks")) | Set-Clipboard
   ```

3. Neste repositório, em **Settings > Secrets and variables > Actions**, cadastre:

   | Secret | Valor |
   | --- | --- |
   | `ANDROID_KEYSTORE_BASE64` | o base64 copiado no passo 2 |
   | `ANDROID_KEYSTORE_PASSWORD` | senha da keystore |
   | `ANDROID_KEY_ALIAS` | `safereen` (o alias do passo 1) |
   | `ANDROID_KEY_PASSWORD` | senha da chave (igual à da keystore, se não mudou) |
   | `FIREBASE_JSON` | o conteúdo inteiro do seu `firebase.json` |
4. **Builds locais com a mesma chave**: crie `android/key.properties` (ignorado
   pelo Git):

   ```properties
   storeFile=C:/Users/SEU_USUARIO/safereen-release.jks
   storePassword=...
   keyAlias=safereen
   keyPassword=...
   ```

   Sem esse arquivo o build de release cai na chave de debug, e esse APK não
   atualiza o app instalado.
5. **Uma única vez**: o APK que está no seu celular hoje foi assinado com a chave
   de debug. Desinstale-o e instale o primeiro APK gerado pelo workflow. Os dados
   ficam no Firestore e voltam ao entrar na conta (os alarmes são reagendados ao
   abrir o app). Daí em diante as atualizações instalam por cima.

### Lançar uma versão nova

```powershell
git tag -a v1.2.0 -m "- Alarme toca no Não Perturbe`n- Correções"
```

```powershell
git push origin v1.2.0
```

A mensagem da tag vira a nota da release (use linhas com `- ` para listas). Sem
mensagem, o workflow usa os commits desde a tag anterior. Em uns 10 minutos o
APK aparece em **Releases** deste repositório e o celular oferece a atualização ao
abrir o app. O `versionCode` é calculado da tag (`v1.2.3` → `1002003`), então
cada tag precisa ser maior que a anterior; `minor` e `patch` vão até 999.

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

## Regras do Firestore

Copie o conteúdo de [`firestore.rules`](firestore.rules) em **Firebase Console >
Firestore Database > Regras** e publique. Elas mantêm cada usuário restrito aos
próprios dados. A regra de `rpg/` protege os dados antigos do
Grimório, que saiu do app.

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
