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
      tema = j['tema'] as String,
      policial = j['policial'] as bool? ?? false,
      publicada = DateTime.parse(j['publicada'] as String).toUtc().subtract(const Duration(hours: 4)); // hora dominicana

  final Tipo tipo;
  final String titulo, url, medio, resumen, criterio, referencia, imagen, tema;
  final bool policial;
  final DateTime publicada;
  late final String _busqueda = sinTildes('$titulo $medio $referencia $tema $resumen $criterio');

  DateTime get dia => DateTime.utc(publicada.year, publicada.month, publicada.day);
  bool contiene(String texto) => sinTildes(texto).split(RegExp(r'\s+')).every(_busqueda.contains);
}

class Datos {
  Datos(this.fichas, this.actualizado);
  final List<Ficha> fichas;
  final DateTime actualizado;
  late final List<Hecho> hechos = agrupar(de(Tipo.noticia));

  List<Ficha> de(Tipo t) => fichas.where((f) => f.tipo == t).toList();
}

String sinTildes(String t) {
  const de = 'áéíóúüñ', a = 'aeiouun';
  var r = t.toLowerCase().trim();
  for (var i = 0; i < de.length; i++) {
    r = r.replaceAll(de[i], a[i]);
  }
  return r;
}

DateTime hoyRD() {
  final a = DateTime.now().toUtc().subtract(const Duration(hours: 4));
  return DateTime.utc(a.year, a.month, a.day);
}

List<Ficha> filtrar(List<Ficha> todas, {String texto = '', String? tema, String? medio, int? dias, DateTime? hoy}) {
  final limite = dias == null ? null : (hoy ?? hoyRD()).subtract(Duration(days: dias - 1));
  return todas
      .where(
        (n) =>
            (tema == null || n.tema == tema) &&
            (medio == null || n.medio == medio) &&
            (limite == null || !n.dia.isBefore(limite)) &&
            (texto.trim().isEmpty || n.contiene(texto)),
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

Future<Datos> cargar() async {
  final r = await http
      .get(Uri.base.resolve('datos/noticias.json?t=${DateTime.now().millisecondsSinceEpoch ~/ 60000}'))
      .timeout(const Duration(seconds: 40));
  if (r.statusCode != 200) throw Exception('Respuesta ${r.statusCode}');
  final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  return Datos([
    for (final f in j['noticias'] as List) Ficha.deJson(f as Map<String, dynamic>),
  ], DateTime.parse(j['actualizado'] as String).toUtc().subtract(const Duration(hours: 4)));
}
