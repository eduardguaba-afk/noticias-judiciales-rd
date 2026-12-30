import 'dart:convert';

import 'package:http/http.dart' as http;

import 'hechos.dart';

enum Tipo { sentencia, jurisprudencia, noticia }

/// Una sentencia, un criterio jurisprudencial o una noticia.
class Ficha {
  Ficha.deJson(Map<String, dynamic> j)
    : tipo = Tipo.values.byName(j['tipo'] as String),
      titulo = j['titulo'] as String,
      url = j['url'] as String,
      medio = j['medio'] as String,
      resumen = j['resumen'] as String? ?? '',
      criterio = j['criterio'] as String? ?? '',
      referencia = j['referencia'] as String? ?? '',
      imagen = j['imagen'] as String? ?? '',
      // En las sentencias se filtra por ámbito; el tipo de proceso va aparte.
      tema = j['tipo'] == 'sentencia' ? 'Constitucional' : j['tema'] as String,
      detalle = j['tipo'] == 'sentencia' ? j['tema'] as String : '',
      recurrente = '',
      recurrido = '',
      conDia = true,
      policial = j['policial'] as bool? ?? false,
      judicial = j['judicial'] as bool? ?? true,
      sobreDirector = j['sobre_director'] as bool? ?? false,
      publicada = DateTime.parse(j['publicada'] as String).toUtc().subtract(const Duration(hours: 4)); // hora dominicana

  /// Una fila del archivo: [tribunal, número, fecha, ámbito, recurrente, recurrido, detalle, enlace].
  factory Ficha.deArchivo(List fila, List urls) {
    final [medio, numero, fecha, tema, rte, rdo, detalle, enlace] = fila.cast<String>();
    final corte = enlace.indexOf('#'), juristeca = enlace.startsWith('@');
    final f = fecha.split('-').map(int.parse).toList();
    return Ficha._archivo(
      medio,
      '${numero.contains('SRES') ? 'Resolución' : 'Sentencia'} ${RegExp(r'^\d+$').hasMatch(numero) ? 'núm. ' : ''}$numero',
      // «3#1417» es la página 1417 del tercer documento de la lista.
      juristeca
          ? 'https://juristeca.edu.do/base/domenj/documents/${enlace.substring(1)}'
          : corte > 0
          ? '${urls[int.parse(enlace.substring(0, corte))]}#page=${enlace.substring(corte + 1)}'
          : enlace,
      tema,
      rte,
      rdo,
      detalle,
      DateTime.utc(f[0], f[1], f.length > 2 ? f[2] : 1),
      f.length > 2,
    );
  }

  Ficha._archivo(
    this.medio,
    this.titulo,
    this.url,
    this.tema,
    this.recurrente,
    this.recurrido,
    this.detalle,
    this.publicada,
    this.conDia,
  ) : tipo = Tipo.sentencia,
      resumen = medio == 'Tribunal Constitucional' ? recurrente : '',
      criterio = '',
      referencia = '',
      imagen = '',
      judicial = true,
      sobreDirector = false,
      policial = _policia.hasMatch(sinTildes('$recurrente $recurrido').replaceAll('interior y policia', ''));

  static final _policia = RegExp(r'\bpolici(a|as|al|ales)\b');

  final Tipo tipo;
  final String titulo, url, medio, resumen, criterio, referencia, imagen, tema, detalle, recurrente, recurrido;
  final bool conDia;
  final bool policial;

  /// De las noticias: si vienen del monitor judicial y si mencionan al director de la Policía.
  final bool judicial, sobreDirector;
  final DateTime publicada;
  late final String _busqueda = sinTildes('$titulo $medio $referencia $tema $detalle $resumen $criterio $recurrente $recurrido');

  DateTime get dia => DateTime.utc(publicada.year, publicada.month, publicada.day);
  bool contiene(List<String> palabras) => palabras.every(_busqueda.contains);
}

class Director {
  Director.deJson(Map<String, dynamic> j)
    : nombre = j['nombre'] as String,
      rango = j['rango'] as String,
      decreto = j['decreto'] as String,
      desde = DateTime.parse('${j['desde']}T00:00:00Z');
  final String nombre, rango, decreto;
  final DateTime desde;
}

class Datos {
  Datos(this.fichas, this.actualizado, {this.director});
  final List<Ficha> fichas;
  final DateTime actualizado;

  /// Director general de la Policía; null si no se pudo leer el monitor policial.
  final Director? director;
  late final List<Hecho> hechos = agrupar(de(Tipo.noticia));

  List<Ficha> de(Tipo t) => fichas.where((f) => f.tipo == t).toList();
}

final _conTilde = RegExp('[áéíóúüñ]');
const _sinTilde = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n'};

/// Minúsculas y sin tildes, con el mismo largo que el original.
String sinTildes(String t) => t.toLowerCase().replaceAllMapped(_conTilde, (m) => _sinTilde[m[0]]!);

List<String> palabrasDe(String texto) => sinTildes(texto).split(RegExp(r'[\s,;]+')).where((p) => p.isNotEmpty).toList();

/// Los tramos [inicio, fin) de `texto` que coinciden con lo buscado, sin importar tildes ni mayúsculas.
/// Si aparece la frase completa se marca entera; si no, cada palabra desde su comienzo.
List<(int, int)> coincidencias(String texto, String buscado) {
  final palabras = palabrasDe(buscado);
  final t = sinTildes(texto);
  if (palabras.isEmpty || t.length != texto.length) return const [];
  List<(int, int)> buscar(String patron) => [for (final m in RegExp(patron).allMatches(t)) (m.start, m.end)];
  final patron = palabras.map(RegExp.escape).join(r'[\s,;.]+');
  final frase = buscar('(?<![a-z0-9])$patron');
  if (frase.isNotEmpty) return frase;
  final sueltas = palabras.where((p) => p.length > 2 || palabras.length == 1).map(RegExp.escape).toList()
    ..sort((a, b) => b.length - a.length);
  final comienzos = sueltas.isEmpty ? const <(int, int)>[] : buscar('(?<![a-z0-9])(?:${sueltas.join('|')})');
  // Si solo aparece dentro de otra palabra, se marca ahí: es lo que hizo salir el resultado.
  return comienzos.isNotEmpty ? comienzos : buscar(patron);
}

DateTime hoyRD() {
  final a = DateTime.now().toUtc().subtract(const Duration(hours: 4));
  return DateTime.utc(a.year, a.month, a.day);
}

List<Ficha> filtrar(Iterable<Ficha> todas, {String texto = '', String? tema, String? medio, int? dias, int? ano, DateTime? hoy}) {
  final palabras = palabrasDe(texto);
  final limite = dias == null ? null : (hoy ?? hoyRD()).subtract(Duration(days: dias - 1));
  return todas
      .where(
        (n) =>
            (tema == null || n.tema == tema) &&
            (medio == null || n.medio == medio) &&
            (limite == null || !n.dia.isBefore(limite)) &&
            (ano == null || n.publicada.year == ano) &&
            (palabras.isEmpty || n.contiene(palabras)),
      )
      .toList();
}

/// Huella del código con que se compiló la app; vacía al probar en local.
const version = String.fromEnvironment('VERSION');

/// Dirección para abrir la versión publicada si es más nueva que esta, o null.
/// Con `?v=` en la dirección el navegador no puede usar la copia que tenía guardada.
Uri? direccionNueva(Uri actual, String propia, String publicada) =>
    propia.isEmpty || publicada.isEmpty || publicada == propia || actual.queryParameters['v'] == publicada
    ? null
    : actual.replace(queryParameters: {'v': publicada});

Future<Uri?> buscarVersionNueva() async {
  if (version.isEmpty) return null;
  final r = await http.get(Uri.base.resolve('version.txt?t=${DateTime.now().millisecondsSinceEpoch}'));
  return r.statusCode == 200 ? direccionNueva(Uri.base, version, r.body.trim()) : null;
}

Future<Map<String, dynamic>> _json(String ruta) async {
  final r = await http.get(Uri.base.resolve(ruta)).timeout(const Duration(seconds: 60));
  if (r.statusCode != 200) throw Exception('Respuesta ${r.statusCode}');
  return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
}

/// El archivo histórico de sentencias, un año por archivo y del más nuevo al más viejo.
class Archivo {
  Archivo(this.anos, this._leer);

  /// Año → (cantidad, huella del archivo, para no usar una copia vieja del navegador).
  final Map<int, (int, String)> anos;
  final Future<List<Ficha>> Function(int ano, String huella) _leer;
  final List<Ficha> fichas = [];
  final Set<int> leidos = {};
  bool _trabajando = false;

  int get total => anos.values.fold(0, (s, x) => s + x.$1);
  bool get completo => leidos.length == anos.length;
  int? get siguiente => anos.keys.where((a) => !leidos.contains(a)).firstOrNull;

  /// Trae los años que faltan y avisa con cada uno. Se detiene si uno falla; al llamarla otra vez, continúa.
  Future<void> cargar(void Function() alAvanzar) async {
    if (_trabajando) return;
    _trabajando = true;
    try {
      for (int? a; (a = siguiente) != null;) {
        fichas.addAll(await _leer(a!, anos[a]!.$2));
        leidos.add(a);
        alAvanzar();
      }
    } finally {
      _trabajando = false;
    }
  }
}

Future<Archivo> abrirArchivo() async {
  final j = await _json('datos/archivo/indice.json?t=${DateTime.now().millisecondsSinceEpoch ~/ 3600000}');
  return Archivo({for (final [ano as int, n as int, huella as String] in (j['anos'] as List).cast<List>()) ano: (n, huella)}, (
    ano,
    huella,
  ) async {
    final a = await _json('datos/archivo/$ano.json?v=$huella');
    return [for (final f in a['filas'] as List) Ficha.deArchivo(f as List, a['urls'] as List)];
  });
}

Future<Map<String, dynamic>> leerLeyes() => _json('datos/leyes.json');
Future<Map<String, dynamic>> leerFallos() => _json('datos/fallos.json');

/// Decisiones de juzgados, cortes y tribunales de 2024 en adelante, tomadas de la Juristeca. Son muchas: se traen por grupos.
class Grupo {
  Grupo(this.clave, this.nombre, this.meses);
  final String clave, nombre;

  /// [archivo, cantidad, huella] de cada mes, del más nuevo al más viejo.
  final List meses;
  int get cantidad => meses.fold(0, (s, m) => s + (m[1] as int));
  Future<List<Ficha>> leer() async {
    final partes = await Future.wait([for (final m in meses) _json('datos/juristeca/${m[0]}.json?v=${m[2]}')]);
    return [
      for (final j in partes)
        for (final f in j['filas'] as List) Ficha.deArchivo(f as List, const []),
    ];
  }
}

Future<List<Grupo>> abrirGrupos() async {
  final j = await _json('datos/juristeca/indice.json?t=${DateTime.now().millisecondsSinceEpoch ~/ 3600000}');
  return [for (final [c as String, n as String, m as List] in (j['grupos'] as List).cast<List>()) Grupo(c, n, m)];
}

/// Las noticias policiales las recoge su propio robot, que las publica aquí cada 40 minutos.
const _policiales = 'https://eduardguaba-afk.github.io/noticias-policia-rd/datos/noticias.json';

/// Junta las noticias policiales con las judiciales. Una nota que está en las dos listas sale una sola vez.
List<Map<String, dynamic>> unir(List judiciales, List policiales) {
  final porUrl = {for (final p in policiales.cast<Map<String, dynamic>>()) p['url']: p};
  return [
    for (final j in judiciales.cast<Map<String, dynamic>>())
      if (j['tipo'] == 'noticia' && porUrl.containsKey(j['url']))
        {...j, 'policial': true, 'sobre_director': porUrl.remove(j['url'])!['sobre_director']}
      else
        j,
    for (final p in porUrl.values) {...p, 'tipo': 'noticia', 'policial': true, 'judicial': false},
  ];
}

Future<Datos> cargar() async {
  final minuto = DateTime.now().millisecondsSinceEpoch ~/ 60000;
  // Si el monitor policial no responde, se muestra lo judicial igualmente.
  final policia = _json('$_policiales?t=$minuto')
      .timeout(const Duration(seconds: 20))
      .then<Map<String, dynamic>?>((j) => j)
      .catchError((_) => null);
  final j = await _json('datos/noticias.json?t=$minuto'), p = await policia;
  return Datos(
    [for (final f in unir(j['noticias'] as List, p?['noticias'] as List? ?? const [])) Ficha.deJson(f)],
    DateTime.parse(j['actualizado'] as String).toUtc().subtract(const Duration(hours: 4)),
    director: p == null ? null : Director.deJson(p['director'] as Map<String, dynamic>),
  );
}
