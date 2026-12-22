// Only for final speech recognition results. Never rewrite a typed message,
// a model response or a quoted word. Keep ordinary English uses of "blood".
final _possibleBlup = RegExp(
  r'\b(?:bloop|blood|blup)(s?)\b',
  caseSensitive: false,
);
final _blupAddress = RegExp(
  r'^(?:oye|hola|hey|ok|oiga|gracias|adios|hasta luego|bonjour|hallo)?$',
);
final _blupRequest = RegExp(
  r'^(?:que|quien|como|cual|cuando|cuanto|cuantos|donde|me|te|'
  r'puedes|podrias|quiero|ayuda|ayudame|dime|explicame|abre|muestra|muestrame|'
  r'busca|hay|vamos|cambia|llevame|deja|dejar|deten|apaga|desactiva|'
  r'termina|gracias|por|ya|hasta|stop|open|how|can|what)\b',
);
final _blupSubject = RegExp(
  r'(?:^| )(?:que (?:es|hace|ofrece)|quien es|para que sirve|como (?:uso|funciona|se usa)|'
  r'(?:hacer|avisos|mensajes|rutas|cerca|comunidad|transporte) en|'
  r'(?:usar|instalar|descargar|abrir|abre|conectar|actualizar|presentame a)|'
  r'que (?:voz|modelo) usa|(?:la )?(?:app|aplicacion|saia|guardian|asistente)'
  r'|(?:arrecife|mundo|mapa|ajustes|radar|red|comunidad|mensajes|rutas|burbuja) de|'
  r'(?:hablar|platicar|cambiar|pasame|comunicarme) con|'
  r'(?:cambia|cambiame|pasame|pasa|llama|activa|trae|quiero) a|'
  r'(?:switch to|talk to|speak to|the app))$',
);
final _blupFeature = RegExp(
  r'^(?:funciona|sirve|usa|puede|tiene|necesita|sin internet|sin datos|'
  r'cerca|cercanos|en (?:mi|el) (?:celular|telefono|radar)|por bluetooth|'
  r'y (?:como funciona|para que sirve|como lo uso)|por favor|porfa|please)\b',
);
final _blupNearby = RegExp(r'(?:^| )(?:cuantos|hay|hay otros?|hay algun)$');
final _literalBefore = RegExp(
  r'(?:^| )(?:traduce|traducir|significa|pronuncia|escribe|palabra|traduccion de)$',
);

String _words(String text) => text
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u')
    .replaceAll(RegExp(r'[¿?¡!,.:;\s]+'), ' ')
    .trim();

/// Repair likely dictation errors only in a vocative, handoff or app context.
String canonicalizeBlupDictation(String input, {bool speakingToBlup = false}) {
  if (input.length > 800) return input;
  return input.replaceAllMapped(_possibleBlup, (match) {
    final original = match[0]!;
    final plural = match[1]!.isNotEmpty;
    final before = _words(input.substring(0, match.start));
    final after = _words(input.substring(match.end));
    if (_literalBefore.hasMatch(before)) return original;
    final suffix = after.isEmpty || _blupFeature.hasMatch(after);
    if (plural) {
      return _blupNearby.hasMatch(before) &&
              (suffix || after.startsWith('hay cerca'))
          ? 'Blups'
          : original;
    }
    final addressed =
        (speakingToBlup || before.isNotEmpty) &&
        _blupAddress.hasMatch(before) &&
        (suffix || _blupRequest.hasMatch(after));
    if (addressed ||
        (_blupSubject.hasMatch(before) && suffix) ||
        (before.isEmpty && _blupFeature.hasMatch(after)) ||
        (_blupNearby.hasMatch(before) && after.startsWith('cerca')) ||
        (speakingToBlup &&
            suffix &&
            RegExp(
              r'^(?:(?:ya )?deja de escuchar(?:me)?|apaga el microfono|gracias)$',
            ).hasMatch(before))) {
      return 'Blup';
    }
    return original;
  });
}
