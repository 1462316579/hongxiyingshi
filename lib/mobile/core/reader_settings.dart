import 'package:shared_preferences/shared_preferences.dart';

enum ReaderPageTurn { simulation, cover, smooth, vertical }

class ReaderSettings {
  ReaderSettings({
    this.pageTurn = ReaderPageTurn.smooth,
    this.japaneseMode = false,
  });

  ReaderPageTurn pageTurn;
  bool japaneseMode;

  static const _key = 'mobile_reader_settings';

  static Future<ReaderSettings> load() async {
    final preferences = await SharedPreferences.getInstance();
    final name = preferences.getString('${_key}_turn');
    return ReaderSettings(
      pageTurn: ReaderPageTurn.values.firstWhere(
        (mode) => mode.name == name,
        orElse: () => ReaderPageTurn.smooth,
      ),
      japaneseMode: preferences.getBool('${_key}_japanese') ?? false,
    );
  }

  Future<void> save() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('${_key}_turn', pageTurn.name);
    await preferences.setBool('${_key}_japanese', japaneseMode);
  }
}
