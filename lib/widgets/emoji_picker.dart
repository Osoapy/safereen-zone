import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

const _categories = <(String, IconData, String)>[
  (
    'Rostos',
    Icons.emoji_emotions_outlined,
    '😀 😃 😄 😁 😆 🥹 😅 😂 🤣 🥲 😊 😇 🙂 🙃 😉 😌 😍 🥰 😘 😋 😛 😜 🤪 😎 🤩 🥳 😏 😒 😞 😔 😟 😕 🙁 😣 😖 😫 😩 🥺 😢 😭 😤 😠 😡 🤯 😳 🥵 🥶 😱 😨 😰 😥 😓 🤗 🤔 🫡 🤭 🤫 😶 😐 😑 😬 🙄 😯 😴 🤤 😪 😵 🤐 🥴 🤢 🤮 🤧 😷 🤒 🤕 🤑 🤠 😈 👻 💀 🤡 💩 🤖',
  ),
  (
    'Gestos',
    Icons.waving_hand_outlined,
    '👍 👎 👌 ✌️ 🤞 🤟 🤘 🤙 👈 👉 👆 👇 ☝️ ✋ 🤚 🖐️ 🖖 👋 🙌 👏 🫶 🤝 🙏 💪 🧠 👀 🫠 🧘 🏃 🚶 🛌 💃 🕺',
  ),
  (
    'Corações',
    Icons.favorite_border_rounded,
    '❤️ 🧡 💛 💚 💙 💜 🖤 🤍 🤎 💔 ❤️‍🔥 ❤️‍🩹 💕 💞 💓 💗 💖 💘 💝 ✨ ⭐ 🌟 💫 🔥 💯 💢 💤 💭',
  ),
  (
    'Natureza',
    Icons.park_outlined,
    '☀️ 🌤️ ⛅ 🌧️ ⛈️ 🌩️ ❄️ 🌈 🌙 🌊 🌸 🌻 🌹 🌷 🍀 🌱 🌳 🍂 🐶 🐱 🐰 🦊 🐻 🐼 🐨 🐯 🦁 🐸 🐵 🐧 🐦 🦋 🐝 🐢 🐙',
  ),
  (
    'Comida',
    Icons.restaurant_outlined,
    '☕ 🍵 🧋 🍺 🍷 🍕 🍔 🍟 🌭 🌮 🍣 🍜 🍝 🥗 🍎 🍓 🍉 🍌 🥑 🍫 🍩 🍪 🎂 🍰 🍿',
  ),
  (
    'Coisas',
    Icons.lightbulb_outline_rounded,
    '🎉 🎁 🎈 🏆 🎮 🎧 🎵 🎨 📚 📖 ✏️ 💻 📱 💡 💰 🏠 🚗 ✈️ 🏖️ ⏰ 💊 🏋️ ⚽ 🎬 📷 🛒 🧹 💼 🎯 🧩',
  ),
];

/// Seletor de emojis. O Android não deixa um app abrir direto a aba de
/// emojis do teclado, então mostramos a nossa própria grade.
Future<String?> showEmojiPicker(BuildContext context) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.softCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => const _EmojiSheet(),
    );

class _EmojiSheet extends StatefulWidget {
  const _EmojiSheet();

  @override
  State<_EmojiSheet> createState() => _EmojiSheetState();
}

class _EmojiSheetState extends State<_EmojiSheet> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: _categories.length,
    child: SizedBox(
      height:
          MediaQuery.sizeOf(context).height * .6 +
          MediaQuery.viewInsetsOf(context).bottom,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
            child: TextField(
              controller: _typed,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22),
              decoration: InputDecoration(
                hintText: 'ou digite / cole outro emoji',
                isDense: true,
                suffixIcon: IconButton(
                  tooltip: 'Usar',
                  icon: const Icon(Icons.check_rounded),
                  onPressed: () {
                    final value = _typed.text.trim();
                    if (value.isNotEmpty) Navigator.pop(context, value);
                  },
                ),
              ),
              onSubmitted: (value) {
                if (value.trim().isNotEmpty) {
                  Navigator.pop(context, value.trim());
                }
              },
            ),
          ),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: AppColors.orange,
            indicatorColor: AppColors.orange,
            unselectedLabelColor: AppColors.muted,
            tabs: [
              for (final (name, icon, _) in _categories)
                Tab(icon: Icon(icon), text: name),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                for (final (_, _, emojis) in _categories)
                  GridView.extent(
                    maxCrossAxisExtent: 52,
                    padding: const EdgeInsets.all(12),
                    children: [
                      for (final emoji in emojis.split(' '))
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.pop(context, emoji),
                          child: Center(
                            child: Text(
                              emoji,
                              style: const TextStyle(fontSize: 28),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
