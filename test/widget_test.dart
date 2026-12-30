import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:noticias_judiciales/datos.dart';
import 'package:noticias_judiciales/herramientas.dart';
import 'package:noticias_judiciales/hechos.dart';
import 'package:noticias_judiciales/main.dart';
import 'package:noticias_judiciales/movimiento.dart';
import 'package:noticias_judiciales/portada.dart';

Ficha f(
  String tipo,
  String t,
  int dia, {
  String tema = 'Amparo',
  String medio = 'CDN',
  bool pn = false,
  String c = '',
  String i = '',
}) => Ficha.deJson({
  'tipo': tipo,
  'titulo': t,
  'url': 'https://a.do/${Uri.encodeComponent(t)}',
  'medio': medio,
  'resumen': tipo == 'sentencia' ? 'Recurso de la parte recurrente' : '',
  'criterio': c,
  'referencia': tipo == 'noticia' ? '' : 'SCJ-TS-26-0001',
  'tema': tema,
  'imagen': i,
  'policial': pn,
  'publicada': '2026-12-${dia.toString().padLeft(2, '0')}T12:00:00-04:00',
});
final lista = [
  f('noticia', 'Tribunal aplaza audiencia', 28, tema: 'Juicios y audiencias'),
  f('sentencia', 'Sentencia TC/1553/26', 27, medio: 'Tribunal Constitucional', pn: true),
  f('sentencia', 'Sentencia TC/1001/26', 2, medio: 'Tribunal Constitucional', tema: 'Hábeas data'),
  f(
    'jurisprudencia',
    'Casación, Plazo',
    1,
    medio: 'Suprema Corte, Tercera Sala',
    tema: 'Casación',
    c: 'El plazo corre desde la notificación.',
  ),
];

final filaPN = [
  'SCJ, Tercera Sala',
  'SCJ-TS-24-2722',
  '2024-12-27',
  'Administrativo y tributario',
  'José Núñez Peña',
  'Policía Nacional',
  'Casa',
  '0#12', //
];
final filaMes = ['SCJ, Segunda Sala', '001-022-2025-SRES-00638', '2025-04', 'Penal', '', '', 'Admisible', '0#7'];
Future<Archivo> archivo() async => Archivo(
  {2025: (1, 'a'), 2024: (1, 'b')},
  (ano, _) async => [
    Ficha.deArchivo(ano == 2025 ? filaMes : filaPN, ['https://a.do/b.pdf']),
  ],
);

/// Texto con fondo amarillo que hay en pantalla.
List<String> amarillos(WidgetTester t) {
  final r = <String>[];
  for (final w in t.widgetList<RichText>(find.byType(RichText))) {
    w.text.visitChildren((s) {
      if (s is TextSpan && s.style?.backgroundColor == const Color(0xFFFFEB3B)) r.add(s.text!);
      return true;
    });
  }
  return r;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('agenda: añade una audiencia, la conserva y la borra', (t) async {
    final l = await Libreta.abrir();
    await initializeDateFormatting('es');
    l.alertas['policia'] = 3;
    String? visto;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Agenda(libreta: l, listo: true, contar: (_) => 5, alVer: (x) => visto = x),
          ),
        ),
      ),
    );
    expect(find.text('2 nuevas desde la última vez'), findsOneWidget);
    await t.tap(find.text('policia'));
    expect((visto, l.alertas['policia']), ('policia', 5));
    await t.tap(find.text('Añadir audiencia o plazo'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Caso Pérez');
    await t.pump();
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(find.text('Caso Pérez'), findsOneWidget);
    expect((await Libreta.abrir()).fechas.single.$3, 'Caso Pérez');
    await t.tap(find.byTooltip('Borrar'));
    await t.pumpAndSettle();
    expect((await Libreta.abrir()).fechas, isEmpty);
  });

  test('la portada distingue leyes de sentencias', () {
    for (final x in ['590-16', 'Ley 590-16', 'decreto 20-22', 'Reglamento uso de la fuerza', 'código penal', 'Constitución']) {
      expect(pideLey(x), isTrue, reason: x);
    }
    for (final x in ['José Leyba', 'SCJ-SS-25-0094', 'amparo', '030-2024-SSEN-00409']) {
      expect(pideLey(x), isFalse, reason: x);
    }
  });

  testWidgets('leyes y cómo fallan', (t) async {
    Future<void> poner(Widget w) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: w)),
        ),
      );
      await t.pumpAndSettle();
    }

    await poner(
      Leyes(
        leer: () async => {
          'leyes': [
            ['Ley núm. 590-16 Orgánica de la Policía Nacional', 2016, 'u'],
            ['Ley núm. 5-23 de Comercio Marítimo', 2023, 'v'],
          ],
        },
      ),
    );
    await t.enterText(find.byType(TextField), 'policia');
    await t.pump();
    expect(find.text('1 norma'), findsOneWidget);
    expect(amarillos(t), ['Policía']);
    await poner(
      Leyes(
        key: const Key('decretos'),
        leer: () async => {
          'leyes': [
            ['Ley núm. 5-23 de Comercio Marítimo', 2023, 'v'],
          ],
          'policia': [
            ['Decreto núm. 20-22 que establece el Reglamento', 2022, 'w', 'Reglamentos'],
            ['Decreto núm. 104-22 que coloca en retiro', 2022, 'x', 'Retiros'],
          ],
        },
      ),
    );
    expect(find.text('3 normas. El texto se abre en la web oficial que lo publica.'), findsOneWidget);
    await t.tap(find.text('Decretos policiales'));
    await t.pump();
    expect(find.text('Retiros'), findsOneWidget);
    expect(find.textContaining('Comercio'), findsNothing);
    await t.enterText(find.byType(TextField), '104-22');
    await t.pump();
    expect(find.text('1 norma'), findsOneWidget);
    await poner(
      Fallos(
        leer: () async => {
          'nota': 'N.',
          'salas': [
            [
              'Sala Uno',
              'Penal',
              40,
              {'Rechaza': 30, 'Acoge': 10},
            ],
          ],
          'jueces': [],
        },
      ),
    );
    expect(find.text('75 %'), findsOneWidget);
  });

  setUpAll(() => initializeDateFormatting('es'));

  test('filtra por texto sin tildes, número, tema y fecha', () {
    expect(filtrar(lista, texto: 'habeas').single.titulo, 'Sentencia TC/1001/26');
    expect(filtrar(lista, texto: 'tc/1553/26').length, 1);
    expect(filtrar(lista, texto: 'notificacion plazo').length, 1);
    expect(filtrar(lista, tema: 'Casación').length, 1);
    expect(filtrar(lista, dias: 7, hoy: DateTime.utc(2026, 12, 28)).length, 2);
  });

  test('marca la parte buscada sin importar tildes ni mayúsculas', () {
    List<String> m(String t, String b) => [for (final (i, f) in coincidencias(t, b)) t.substring(i, f)];
    expect(m('Recurso de José Núñez Peña contra la Policía', 'jose nunez'), ['José Núñez']);
    expect(m('Núñez Peña, José Antonio', 'jose nuñez'), ['Núñez', 'José']);
    expect(m('Ana Mariana', 'ana'), ['Ana']);
    expect(m('Lo que sea (S.R.L.)', '(s.r'), ['(S.R']);
    expect(m('Nada', ''), isEmpty);
  });

  test('lee las filas del archivo', () {
    final a = Ficha.deArchivo(filaPN, ['https://a.do/b.pdf']), b = Ficha.deArchivo(filaMes, ['https://a.do/b.pdf']);
    expect((a.url, a.policial, a.conDia, a.titulo), ('https://a.do/b.pdf#page=12', true, true, 'Sentencia SCJ-TS-24-2722'));
    expect((b.titulo, b.conDia, b.publicada.month), ('Resolución 001-022-2025-SRES-00638', false, 4));
    expect(filtrar([a, b], ano: 2024).single, a);
    expect(cita(a), contains('Recurrente: José Núñez Peña. Recurrido: Policía Nacional. https://a.do/b.pdf#page=12'));
  });

  test('agrupa noticias iguales y elige la que tiene foto', () {
    final h = agrupar([
      f('noticia', 'Tribunal condena a Ayuntamiento de San Cristóbal por explosión', 22),
      f('noticia', 'Condenan al Ayuntamiento de San Cristóbal por la explosión', 22, medio: 'Acento', i: 'https://a.do/f.jpg'),
      f('noticia', 'Aplazan juicio por robo en Azua', 22),
    ]);
    expect(h.map((x) => x.notas.length).toList()..sort(), [1, 2]);
    expect(Hecho.portada(h.firstWhere((x) => x.notas.length == 2).notas).medio, 'Acento');
  });

  test('arma la cita', () {
    expect(
      cita(lista[3]),
      startsWith(
        '«El plazo corre desde la notificación.» (Suprema Corte de Justicia, Tercera Sala, sentencia núm. SCJ-TS-26-0001, '
        '1 de diciembre de 2026).',
      ),
    );
    expect(cita(lista[1]), contains('sentencia TC/1553/26, expediente SCJ-TS-26-0001, publicada el 27 de diciembre de 2026.'));
  });

  test('detecta una versión publicada más nueva sin entrar en bucle', () {
    final u = Uri.parse('https://x.github.io/app/');
    expect(direccionNueva(u, 'a', 'b').toString(), 'https://x.github.io/app/?v=b');
    expect(direccionNueva(u, 'a', 'a'), null);
    expect(direccionNueva(Uri.parse('https://x.github.io/app/?v=b'), 'a', 'b'), null);
    expect(direccionNueva(u, '', 'b'), null);
  });

  void pantalla(WidgetTester t, double ancho) {
    t.view.physicalSize = Size(ancho, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  testWidgets('trae lo nuevo sola cada 5 minutos', (t) async {
    pantalla(t, 1200);
    var veces = 0;
    Datos datos() => Datos(veces++ == 0 ? lista.sublist(1) : lista, DateTime.utc(2026, 12, 28));
    await t.pumpWidget(
      MaterialApp(
        home: Inicio(
          cargador: () async => datos(),
          archivador: archivo,
          agrupador: () async => [
            Grupo('penal-2026', 'Penal 2026', [
              ['penal-2026-12', 65686, 'x'],
            ]),
          ],
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Noticias').first);
    await t.pumpAndSettle();
    expect(find.text('Tribunal aplaza audiencia'), findsNothing);
    await t.pump(const Duration(minutes: 5));
    await t.pumpAndSettle();
    expect(find.text('Tribunal aplaza audiencia'), findsOneWidget);
  });

  Map<String, dynamic> nota(String t, String url, int hora, {String tema = 'Otras', bool? dir, String medio = 'CDN'}) => {
    'tipo': 'noticia', 'titulo': t, 'url': url, 'medio': medio, 'tema': tema, 'sobre_director': ?dir,
    'publicada': hoyRD().add(Duration(hours: 4 + hora)).toIso8601String(), //
  };

  testWidgets('volver arriba sale al bajar, y sin animaciones todo aparece de una vez', (t) async {
    pantalla(t, 360);
    t.view.physicalSize = const Size(360, 640);
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await t.pumpWidget(
      MaterialApp(
        home: Inicio(
          cargador: () async => Datos(lista, DateTime.utc(2026, 12, 28)),
          archivador: archivo,
          agrupador: () async => const [],
        ),
      ),
    );
    await t.pump();
    await t.pump();
    for (final x in t.widgetList<FadeTransition>(
      find.descendant(of: find.byType(Aparece), matching: find.byType(FadeTransition)),
    )) {
      expect(x.opacity.value, 1);
    }
    final boton = find.byTooltip('Volver arriba').hitTestable();
    expect(boton, findsNothing);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -1200));
    await t.pumpAndSettle();
    await t.tap(boton);
    await t.pumpAndSettle();
    expect(boton, findsNothing);
    expect(find.byKey(const Key('buscador')).hitTestable(), findsOneWidget);
  });

  testWidgets('Noticias une policiales y judiciales sin repetir', (t) async {
    pantalla(t, 360);
    final unidas = unir(
      [nota('Corte confirma condena', 'https://a.do/1', 1), nota('Juicio al exagente', 'https://a.do/2', 2)],
      [
        nota('Juicio al exagente', 'https://a.do/2', 2, dir: false),
        nota('Director visita Santiago', 'https://a.do/3', 3, dir: true, tema: 'Institucional y otras'),
        nota('Muere hombre en operativo', 'https://a.do/4', 4, dir: false, tema: 'Muertes y uso de la fuerza'),
      ],
    );
    expect(unidas.length, 4);
    final director = Director.deJson({'nombre': 'Ana Paz', 'rango': 'General', 'desde': '2026-08-16', 'decreto': '557-26'});
    await t.pumpWidget(
      MaterialApp(
        home: Inicio(
          cargador: () async => Datos([for (final x in unidas) Ficha.deJson(x)], hoyRD(), director: director),
          archivador: archivo,
          agrupador: () async => const [],
          ruta: '/noticias',
        ),
      ),
    );
    await t.pumpAndSettle();
    const titulos = ['Corte confirma condena', 'Juicio al exagente', 'Director visita Santiago', 'Muere hombre en operativo'];
    Future<void> ver(String clase, List<int> cuales) async {
      await t.tap(find.descendant(of: find.byKey(const Key('clases')), matching: find.text(clase)));
      await t.pumpAndSettle();
      for (final (i, x) in titulos.indexed) {
        expect(find.text(x), cuales.contains(i) ? findsOneWidget : findsNothing, reason: '$clase: $x');
      }
    }

    await ver('Todas', [0, 1, 2, 3]);
    await ver('Policiales', [1, 2, 3]);
    await ver('Judiciales', [0, 1]);
    await ver('Director de la Policía', [2]);
    expect(find.textContaining('Ana Paz', findRichText: true), findsWidgets);
    await ver('Importantes', [3]);
  });

  testWidgets('cada sección tiene su dirección y «Atrás» vuelve a la anterior', (t) async {
    pantalla(t, 1200);
    final rutas = <String>[];
    Widget sitio(String ruta) => MaterialApp(
      home: Inicio(
        cargador: () async => Datos(lista, DateTime.utc(2026, 12, 28)),
        archivador: archivo,
        agrupador: () async => const [],
        ruta: ruta,
        alNavegar: rutas.add,
      ),
    );
    await t.pumpWidget(sitio('/policia'));
    await t.pumpAndSettle();
    expect(find.text('Decisiones de los tribunales que mencionan a la Policía.'), findsOneWidget);
    await t.tap(find.text('Noticias').first);
    await t.pumpAndSettle();
    expect(rutas, ['/noticias']);
    await t.pumpWidget(sitio('/noticias'));
    await t.pumpWidget(sitio('/policia'));
    await t.pumpAndSettle();
    expect(find.text('Decisiones de los tribunales que mencionan a la Policía.'), findsOneWidget);
    await t.pumpWidget(sitio('/no-existe'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('buscador')), findsOneWidget);
  });

  for (final ancho in [360.0, 1200.0]) {
    testWidgets('secciones y búsqueda a $ancho px', (t) async {
      pantalla(t, ancho);
      Future<void> ir(String s) async {
        if (ancho < 1100) {
          await t.tap(find.byTooltip('Menú'));
          await t.pumpAndSettle();
        }
        final b = find.descendant(of: find.byKey(const Key('secciones')), matching: find.text(s));
        await t.ensureVisible(b);
        await t.tap(b);
        await t.pumpAndSettle();
      }

      await t.pumpWidget(
        MaterialApp(
          home: Inicio(
            cargador: () async => Datos(lista, DateTime.utc(2026, 12, 28)),
            archivador: archivo,
            agrupador: () async => [
              Grupo('penal-2026', 'Penal 2026', [
                ['penal-2026-12', 65686, 'x'],
              ]),
            ],
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text(departamento), findsOneWidget);
      // Portada: buscar lleva a las sentencias ya filtradas; una ley, a Leyes.
      await t.enterText(find.byKey(const Key('buscador')), 'jose nunez');
      await t.tap(find.byTooltip('Buscar'));
      await t.pumpAndSettle();
      expect(amarillos(t), ['José Núñez']);
      await ir('Inicio');
      expect(find.byKey(const Key('buscador')), findsOneWidget);
      final agenda = find.descendant(of: find.byType(SliverToBoxAdapter), matching: find.text('Mi agenda'));
      await t.ensureVisible(agenda);
      await t.pumpAndSettle();
      await t.tap(agenda);
      await t.pumpAndSettle();
      expect(find.text('Audiencias y plazos'), findsOneWidget);
      await ir('Sentencias');
      await t.enterText(find.byType(TextField), '');
      await t.pump(const Duration(milliseconds: 300));
      await ir('Noticias');
      expect(find.text('Tribunal aplaza audiencia'), findsOneWidget);
      await ir('Sentencias');
      expect(find.text('Sentencia TC/1553/26'), findsOneWidget);
      expect(find.text('Tribunal aplaza audiencia'), findsNothing);
      await t.scrollUntilVisible(find.text('Sentencia SCJ-TS-24-2722'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Sentencia SCJ-TS-24-2722'), findsOneWidget);
      expect(find.text('El documento oficial no muestra aquí los nombres de las partes.'), findsOneWidget);
      await t.scrollUntilVisible(find.byType(TextField), -200, scrollable: find.byType(Scrollable).first);
      await t.enterText(find.byType(TextField), 'jose nunez');
      await t.pump(const Duration(milliseconds: 300));
      await t.pumpAndSettle();
      expect(find.text('Sentencia TC/1553/26'), findsNothing);
      expect(amarillos(t), ['José Núñez']);
      await t.enterText(find.byType(TextField), '');
      await t.pump(const Duration(milliseconds: 300));
      await ir('Jurisprudencia');
      expect(find.text('Casación, Plazo'), findsOneWidget);
      await ir('Policía');
      expect(find.text('Sentencia TC/1553/26'), findsOneWidget);
      expect(find.text('Sentencia TC/1001/26'), findsNothing);
      await t.enterText(find.byType(TextField), 'zzz');
      await t.pump(const Duration(milliseconds: 300));
      await t.pumpAndSettle();
      expect(find.text('Nada coincide con estos filtros.'), findsOneWidget);
      await ir('Resumen');
      expect(find.text('Sentencias del Tribunal Constitucional por mes'), findsOneWidget);
    });
  }
}
