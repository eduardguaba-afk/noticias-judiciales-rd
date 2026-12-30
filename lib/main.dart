import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'datos.dart';
import 'hechos.dart';
import 'herramientas.dart';
import 'movimiento.dart';
import 'portada.dart';
import 'resumen.dart';
import 'sitio.dart';

const departamento = 'Departamento de Litigación y Defensoría Policial';

Future<void> main() async {
  await initializeDateFormatting('es');
  Intl.defaultLocale = 'es';
  runApp(const App());
}

// Blanco, dorado, casi negro y crema. El dorado va en fondos y líneas; para letras se usa el bronce, que sí se lee sobre blanco.
const tinta = Color(0xFF222222), dorado = Color(0xFFD99B29), bronce = Color(0xFF875800), crema = Color(0xFFFAF5EF);

ThemeData _tema() {
  final c = ColorScheme.fromSeed(seedColor: dorado).copyWith(
    primary: bronce,
    onPrimary: Colors.white,
    secondaryContainer: dorado,
    onSecondaryContainer: tinta,
    surface: Colors.white,
    surfaceContainer: crema,
    onSurface: tinta,
    onSurfaceVariant: const Color(0xFF636363),
    outlineVariant: const Color(0xFFE6DDD0),
  );
  return ThemeData(colorScheme: c, scaffoldBackgroundColor: c.surface);
}

class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  final _rutas = Rutas();

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Monitor judicial RD',
    debugShowCheckedModeBanner: false,
    theme: _tema(),
    locale: const Locale('es'), // calendario y avisos del sistema en español
    supportedLocales: const [Locale('es')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    routerDelegate: _rutas,
    routeInformationParser: const LectorDeRutas(),
  );
}

enum _Vista {
  inicio('Inicio', 'Inicio', ''),
  sentencias('Sentencias', 'Sentencias', 'Por parte, número, tribunal y año. El nombre buscado sale en amarillo.', Icons.gavel),
  leyes('Leyes', 'Leyes y decretos', 'Constitución, códigos, leyes y decretos policiales.', Icons.menu_book),
  jurisprudencia(
    'Jurisprudencia',
    'Jurisprudencia',
    'Criterios de la Suprema Corte y la sentencia de donde salen.',
    Icons.format_quote,
  ),
  fallos('Cómo fallan', 'Cómo fallan', 'Qué decide cada sala y cada juez, en porcentajes.', Icons.balance),
  policia('Policía', 'Policía', 'Decisiones de los tribunales que mencionan a la Policía.', Icons.local_police),
  noticias('Noticias', 'Noticias', 'Policiales y judiciales, de la prensa y de las instituciones.', Icons.newspaper),
  agenda('Mi agenda', 'Mi agenda', 'Tus audiencias, plazos y alertas, solo en tu dispositivo.', Icons.event_note),
  resumen('Resumen', 'Resumen', 'Los temas y materias que más se repiten.', Icons.bar_chart);

  const _Vista(this.menu, this.titulo, this.para, [this.icono = Icons.home]);
  final String menu, titulo, para;
  final IconData icono;

  String get ruta => this == inicio ? '/' : '/$name';
  static _Vista de(String ruta) => values.firstWhere((v) => v.ruta == ruta, orElse: () => inicio);
  static final secciones = [for (final v in values) (v, v.menu)];
}

/// Lo que se puede ver dentro de Noticias.
enum _Clase {
  todas('Todas'),
  policiales('Policiales'),
  judiciales('Judiciales'),
  director('Director de la Policía'),
  importantes('Importantes');

  const _Clase(this.nombre);
  final String nombre;

  bool incluye(Ficha f) => switch (this) {
    policiales => f.policial,
    judiciales => f.judicial,
    director => f.sobreDirector,
    _ => true,
  };
}

class Inicio extends StatefulWidget {
  const Inicio({
    super.key,
    this.cargador = cargar,
    this.archivador = abrirArchivo,
    this.agrupador = abrirGrupos,
    this.ruta = '/',
    this.alNavegar,
  });

  /// Dirección que muestra el navegador, y a quién avisar cuando se cambia de sección.
  final String ruta;
  final void Function(String)? alNavegar;
  final Future<Datos> Function() cargador;
  final Future<Archivo> Function() archivador;
  final Future<List<Grupo>> Function() agrupador;
  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> with WidgetsBindingObserver {
  late Future<Datos> _datos = widget.cargador();
  final _texto = TextEditingController();
  late _Vista _vista = _Vista.de(widget.ruta);
  final _scroll = ScrollController();
  final _buscador = GlobalKey();
  _Clase _clase = _Clase.todas;
  int _normas = 0;
  String _ley = '';
  String? _tema, _medio;
  int? _dias, _ano;
  Archivo? _archivo;
  bool _archivoFallo = false;
  Timer? _espera;
  String _buscado = '';
  Libreta? _libreta;
  List<Grupo> _grupos = [];
  final Map<String, List<Ficha>> _anadidos = {};
  String? _trayendo;

  Timer? _reloj;
  DateTime _ultima = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reloj = Timer.periodic(const Duration(minutes: 5), (_) => _renovar());
    _abrirVersionNueva();
    _abrirArchivo();
    Libreta.abrir().then((l) => mounted ? setState(() => _libreta = l) : null).ignore();
    leerLeyes()
        .then(
          (j) => mounted
              ? setState(() => _normas = (j['leyes'] as List).length + ((j['policia'] ?? const []) as List).length)
              : null,
        )
        .ignore();
    widget.agrupador().then((g) => mounted ? setState(() => _grupos = g) : null).ignore();
  }

  @override
  void didUpdateWidget(Inicio vieja) {
    super.didUpdateWidget(vieja);
    // «Atrás» y «Adelante» del navegador, o una dirección escrita a mano.
    if (widget.ruta != vieja.ruta && _Vista.de(widget.ruta) != _vista) _mostrar(_Vista.de(widget.ruta));
  }

  Future<void> _traer(Grupo g) async {
    setState(() => _trayendo = g.clave);
    try {
      _anadidos[g.clave] = await g.leer();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo cargar ${g.nombre}. Inténtalo otra vez.')));
      }
    }
    if (mounted) setState(() => _trayendo = null);
  }

  /// Todas las sentencias cargadas, sin repetir las que vienen por dos fuentes.
  Iterable<Ficha> _sentencias(Datos d) sync* {
    yield* d.de(Tipo.sentencia);
    yield* _archivo?.fichas ?? const <Ficha>[];
  }

  /// En «Importantes» manda el peso del hecho y no la fecha.
  bool get _porPeso => _vista == _Vista.noticias && _clase == _Clase.importantes;

  bool get _usaArchivo => _vista == _Vista.sentencias || _vista == _Vista.policia;

  Future<void> _abrirArchivo() async {
    try {
      final a = _archivo ??= await widget.archivador();
      if (mounted) setState(() => _archivoFallo = false);
      if (_usaArchivo || _vista == _Vista.agenda) {
        await a.cargar(() {
          if (mounted) setState(() {});
        });
      }
    } catch (_) {
      if (mounted) setState(() => _archivoFallo = true);
    }
  }

  /// Espera un instante a que se termine de escribir: buscar en todo el archivo con cada letra sería lento.
  void _alEscribir(String t) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 250), () => setState(() => _buscado = t.trim()));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    // Al volver a la app después de un rato, traer lo último.
    if (estado == AppLifecycleState.resumed && DateTime.now().difference(_ultima).inMinutes >= 2) _renovar();
  }

  Future<void> _abrirVersionNueva() async {
    try {
      final nueva = await buscarVersionNueva();
      if (nueva != null && mounted) await launchUrl(nueva, webOnlyWindowName: '_self');
    } catch (_) {
      // Sin conexión: se intenta de nuevo en la próxima renovación.
    }
  }

  /// Trae noticias nuevas sin borrar la pantalla ni los filtros.
  Future<void> _renovar() async {
    _ultima = DateTime.now();
    try {
      final d = await widget.cargador();
      if (mounted) {
        setState(() {
          _datos = SynchronousFuture(d);
        });
      }
    } catch (_) {
      return; // se conservan las noticias que ya estaban
    }
    if (_texto.text.isEmpty) await _abrirVersionNueva();
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _espera?.cancel();
    _scroll.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _texto.dispose();
    super.dispose();
  }

  void _recargar() {
    setState(() {
      _datos = widget.cargador();
    });
    _abrirVersionNueva();
    _abrirArchivo();
  }

  void _limpiar() => setState(() {
    _espera?.cancel();
    _texto.clear();
    _buscado = '';
    _tema = _medio = null;
    _dias = _ano = null;
  });

  @override
  Widget build(BuildContext context) => Title(
    title: _vista == _Vista.inicio ? 'Monitor judicial RD' : '${_vista.titulo} | Monitor judicial RD',
    color: tinta,
    child: Scaffold(
      endDrawer: MenuLateral(secciones: _Vista.secciones, actual: _vista, alAbrir: _ir),
      body: SafeArea(
        child: Column(
          children: [
            Barra(secciones: _Vista.secciones, actual: _vista, inicio: _Vista.inicio, alAbrir: _ir),
            Expanded(
              child: FutureBuilder<Datos>(
                future: _datos,
                builder: (context, s) {
                  if (s.connectionState != ConnectionState.done && !s.hasData) {
                    return _cargando();
                  }
                  if (s.hasError) {
                    return _Aviso('No se pudieron cargar los datos. Revisa tu conexión.', 'Reintentar', _recargar);
                  }
                  return Stack(children: [_contenido(s.data!), _volverArriba()]);
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// Mientras llegan los datos el buscador ya está puesto, y lo que se escriba en él no se pierde.
  Widget _cargando() => SingleChildScrollView(
    physics: const NeverScrollableScrollPhysics(),
    child: Column(
      children: [
        if (_vista == _Vista.inicio) _cabecera(),
        const Ancho(lectura: true, child: Esqueleto()),
      ],
    ),
  );

  Widget _volverArriba() => Positioned(
    right: 16,
    bottom: 16,
    child: ListenableBuilder(
      listenable: _scroll,
      builder: (context, _) {
        final lejos = _scroll.positions.length == 1 && _scroll.offset > 900;
        final ms = Duration(milliseconds: quieto(context) ? 0 : 200);
        return ExcludeSemantics(
          excluding: !lejos,
          child: ExcludeFocus(
            excluding: !lejos,
            child: IgnorePointer(
              ignoring: !lejos,
              child: AnimatedScale(
                scale: lejos ? 1 : 0,
                duration: ms,
                curve: Curves.easeOut,
                child: FloatingActionButton.small(
                  heroTag: null,
                  onPressed: () => quieto(context)
                      ? _scroll.jumpTo(0)
                      : _scroll.animateTo(0, duration: const Duration(milliseconds: 450), curve: Curves.easeInOutCubic),
                  tooltip: 'Volver arriba',
                  backgroundColor: dorado,
                  foregroundColor: tinta,
                  child: const Icon(Icons.arrow_upward),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _contenido(Datos d) {
    final base = _base(d);
    final lista = filtrar(base, texto: _buscado, tema: _tema, medio: _medio, dias: _dias ?? (_porPeso ? 7 : null), ano: _ano);
    // Las noticias que cuentan lo mismo van juntas; las sentencias y los criterios, uno por uno.
    final filas = <Object>[];
    DateTime? dia;
    void agregar(DateTime suDia, Object fila) {
      if (suDia != dia) filas.add(dia = suDia);
      filas.add(fila);
    }

    var hechos = 0;
    if (_vista == _Vista.noticias) {
      var v = visibles(d.hechos, lista.toSet());
      if (_porPeso) v = porImportancia(v);
      hechos = v.length;
      for (final h in v) {
        _porPeso ? filas.add(h.$2) : agregar(h.$2.first.dia, h.$2);
      }
    } else {
      // Las decisiones van por mes: de algunas solo se conoce el mes.
      for (final f in lista) {
        agregar(DateTime.utc(f.publicada.year, f.publicada.month), f);
      }
    }
    final n = NumberFormat.decimalPattern('en').format(lista.length), uno = lista.length == 1;
    final total = switch (_vista) {
      _Vista.noticias when _porPeso =>
        '$hechos ${hechos == 1 ? 'hecho importante' : 'hechos importantes'}, de mayor a menor peso',
      _Vista.noticias =>
        '$n ${uno ? 'noticia' : 'noticias'}${hechos < lista.length ? ' sobre ${NumberFormat.decimalPattern('en').format(hechos)} hechos' : ''}',
      _Vista.sentencias => '$n ${uno ? 'sentencia' : 'sentencias'}',
      _Vista.jurisprudencia => '$n ${uno ? 'criterio' : 'criterios'} de la Suprema Corte de Justicia',
      _ => '$n ${uno ? 'resultado' : 'resultados'} que ${uno ? 'menciona' : 'mencionan'} a la Policía',
    };
    return SelectionArea(
      child: Aparece(
        key: ValueKey(_vista),
        sube: 10,
        child: CustomScrollView(
          key: ValueKey(_vista), // cada sección empieza arriba
          controller: _scroll,
          slivers: [
            SliverToBoxAdapter(child: _vista == _Vista.inicio ? _entrada(d) : _encabezado(d)),
            if (_vista == _Vista.inicio)
              _franja(
                ancha: true,
                Portada<_Vista>(
                  secciones: [for (final v in _Vista.values.skip(1)) (v, v.icono, v.titulo, v.para)],
                  alAbrir: _ir,
                  ultimas: d.de(Tipo.sentencia).take(6).toList(),
                  alLeer: (f) => launchUrl(Uri.parse(f.url), webOnlyWindowName: '_blank'),
                ),
              )
            else if (_vista == _Vista.resumen)
              _franja(
                Resumen(
                  datos: d,
                  alElegir: (tipo, t) {
                    _limpiar();
                    _ir(switch (tipo) {
                      Tipo.sentencia => _Vista.sentencias,
                      Tipo.jurisprudencia => _Vista.jurisprudencia,
                      Tipo.noticia => _Vista.noticias,
                    });
                    setState(() => _tema = t);
                  },
                ),
              )
            else if (_vista == _Vista.leyes)
              _franja(Leyes(key: ValueKey(_ley), inicial: _ley))
            else if (_vista == _Vista.fallos)
              _franja(const Fallos())
            else if (_vista == _Vista.agenda)
              _franja(
                _libreta == null
                    ? const Center(child: CircularProgressIndicator())
                    : Agenda(
                        libreta: _libreta!,
                        listo: _archivo?.completo ?? false,
                        contar: (t) => filtrar(_sentencias(d), texto: t).length,
                        alVer: (t) {
                          _limpiar();
                          _ir(_Vista.sentencias);
                          setState(() => _texto.text = _buscado = t);
                        },
                      ),
              )
            else ...[
              if (_vista == _Vista.noticias) _franja(_clases(d)),
              _franja(_filtros(base, total)),
              if (filas.isEmpty)
                _franja(SizedBox(height: 220, child: _Aviso('Nada coincide con estos filtros.', 'Quitar filtros', _limpiar)))
              else
                SliverList.builder(
                  itemCount: filas.length,
                  itemBuilder: (_, i) => _centrado(switch (filas[i]) {
                    DateTime f => _Dia(f, mes: _vista != _Vista.noticias),
                    List<Ficha> v => _FilaHecho(v, _buscado, key: ValueKey(v.first.url), conFecha: _porPeso),
                    Ficha f when f.tipo == Tipo.noticia => _FilaHecho([f], _buscado, key: ValueKey(f.url)),
                    Ficha f => _FilaDecision(f, _buscado, key: ValueKey('${f.url}${f.titulo}')),
                    _ => const SizedBox(),
                  }),
                ),
            ],
            SliverFillRemaining(
              hasScrollBody: false,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Pie(secciones: _Vista.secciones, alAbrir: _ir),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Ficha> _base(Datos d) => switch (_vista) {
    _Vista.inicio || _Vista.leyes || _Vista.fallos || _Vista.agenda || _Vista.resumen => const [],
    _Vista.noticias => d.de(Tipo.noticia).where(_clase.incluye).toList(),
    _Vista.sentencias =>
      _anadidos.isEmpty
          ? _sentencias(d).toList()
          : (_anadidos.values.expand((x) => x).followedBy(_sentencias(d)).toList()
              ..sort((a, b) => b.publicada.compareTo(a.publicada))),
    _Vista.jurisprudencia => d.de(Tipo.jurisprudencia),
    _ => [...d.fichas.where((f) => f.policial && f.tipo != Tipo.noticia), ...?_archivo?.fichas.where((f) => f.policial)],
  };

  Widget _centrado(Widget w) => Ancho(lectura: true, child: w);
  Widget _franja(Widget w, {bool ancha = false}) => SliverToBoxAdapter(
    child: Ancho(lectura: !ancha, child: w),
  );

  void _ir(_Vista v) {
    _mostrar(v);
    widget.alNavegar?.call(v.ruta);
  }

  void _mostrar(_Vista v) => setState(() {
    _vista = v;
    _clase = _Clase.todas;
    _tema = _medio = null; // cada sección tiene sus propios temas
    _dias = _ano = null;
    _ley = '';
    _abrirArchivo();
  });

  Widget _cabecera() => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 48),
    color: tinta,
    child: Ancho(
      child: Entrada(
        key: _buscador,
        alBuscar: (t) {
          _limpiar();
          final ley = pideLey(t);
          _ir(ley ? _Vista.leyes : _Vista.sentencias);
          setState(() => ley ? _ley = t : _texto.text = _buscado = t);
        },
      ),
    ),
  );

  Widget _entrada(Datos d) => Stack(
    children: [
      _cabecera(),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Ancho(
          child: Cifras([
            (d.de(Tipo.sentencia).length + (_archivo?.total ?? 0), 'sentencias'),
            if (_normas > 0) (_normas, 'leyes y normas'),
            (d.de(Tipo.jurisprudencia).length, 'criterios'),
          ]),
        ),
      ),
    ],
  );

  /// Franja con el título de cada sección.
  Widget _encabezado(Datos d) {
    final t = Theme.of(context), gris = t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.symmetric(vertical: 24),
      color: t.colorScheme.surfaceContainer,
      child: Ancho(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    headingLevel: 1,
                    child: Text(
                      _vista.titulo,
                      style: t.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700, color: tinta),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(_vista.para, style: t.textTheme.bodyLarge),
                  const SizedBox(height: 6),
                  Text('Actualizado el ${DateFormat("d 'de' MMMM, h:mm a").format(d.actualizado)}', style: gris),
                ],
              ),
            ),
            IconButton(onPressed: _recargar, color: bronce, icon: const Icon(Icons.refresh), tooltip: 'Volver a cargar'),
          ],
        ),
      ),
    );
  }

  Widget _clases(Datos d) {
    final t = Theme.of(context), x = d.director;
    final gris = t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            key: const Key('clases'),
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in _Clase.values)
                ChoiceChip(
                  label: Text(c.nombre),
                  selected: c == _clase,
                  showCheckmark: false,
                  onSelected: (_) => setState(() {
                    _clase = c;
                    _tema = _medio = null; // cada grupo tiene los suyos
                    if (_porPeso && _dias == 7) _dias = null;
                  }),
                ),
            ],
          ),
          if (x == null)
            TextButton.icon(
              onPressed: _recargar,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('No se pudieron cargar las noticias policiales. Reintentar'),
            )
          else if (_clase == _Clase.director)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${x.rango} ${x.nombre}. ',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: tinta),
                    ),
                    TextSpan(
                      text:
                          'Decreto ${x.decreto}, desde el ${DateFormat("d 'de' MMMM 'de' y").format(x.desde)}: '
                          '${hoyRD().difference(x.desde).inDays} días en el cargo.',
                    ),
                  ],
                ),
                style: gris,
              ),
            )
          else if (_porPeso)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text('El orden se calcula solo, según el tema y cuántos medios lo publicaron. Puede fallar.', style: gris),
            ),
        ],
      ),
    );
  }

  Widget _filtros(List<Ficha> base, String total) {
    final t = Theme.of(context);
    List<String> valores(String Function(Ficha) f) {
      final c = conteo(base.map(f));
      return c.keys.toList();
    }

    final fuentes = valores((n) => n.medio);
    final (pista, todos, todas) = switch (_vista) {
      _Vista.sentencias => ('Nombre de una parte o número de sentencia', 'Todos los ámbitos', 'Todos los tribunales'),
      _Vista.jurisprudencia => ('Buscar en los criterios', 'Todas las materias', 'Todas las salas'),
      _Vista.policia => ('Buscar en estos resultados', 'Todos los temas', 'Todos los tribunales'),
      _ => ('Buscar en los titulares', 'Todos los temas', 'Todos los medios'),
    };
    final activos = _texto.text.isNotEmpty || _tema != null || _medio != null || _dias != null || _ano != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _texto,
          onChanged: _alEscribir,
          decoration: InputDecoration(
            hintText: pista,
            prefixIcon: const Icon(Icons.search),
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_usaArchivo)
              _menu<int>('Todos los años', _ano, {
                for (final a in {hoyRD().year, ...?_archivo?.anos.keys, ?_ano}) a: '$a',
              }, (v) => _ano = v)
            else
              _menu<int>(_porPeso ? 'Última semana' : 'Cualquier fecha', _dias, {
                1: 'Hoy',
                if (!_porPeso) 7: 'Últimos 7 días',
                30: 'Últimos 30 días',
                90: 'Últimos 90 días',
              }, (v) => _dias = v),
            _menu<String>(todos, _tema, {for (final x in valores((n) => n.tema)) x: x}, (v) => _tema = v),
            if (fuentes.length > 1) _menu<String>(todas, _medio, {for (final x in fuentes) x: x}, (v) => _medio = v),
            if (_vista == _Vista.sentencias && _buscado.isNotEmpty && _libreta != null) _seguir(total),
            if (activos) TextButton(onPressed: _limpiar, child: const Text('Quitar filtros')),
          ],
        ),
        const SizedBox(height: 12),
        if (_vista == _Vista.sentencias && _grupos.isNotEmpty) _juzgados(),
        Text(total, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        if (_usaArchivo && !(_archivo?.completo ?? false))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _archivoFallo
                ? TextButton.icon(
                    onPressed: _abrirArchivo,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('No se pudo cargar todo el archivo. Reintentar'),
                  )
                : Row(
                    children: [
                      const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: 10),
                      Flexible(child: Text('Cargando sentencias de ${_archivo?.siguiente ?? 'años anteriores'}…')),
                    ],
                  ),
          ),
      ],
    );
  }

  Widget _seguir(String total) {
    final l = _libreta!, siguiendo = l.alertas.containsKey(_buscado);
    return TextButton.icon(
      icon: Icon(siguiendo ? Icons.notifications_active : Icons.notifications_none, size: 20),
      label: Text(siguiendo ? 'Siguiendo' : 'Seguir'),
      // Sin el archivo completo la cuenta saldría corta y luego daría avisos falsos.
      onPressed: !(_archivo?.completo ?? false)
          ? null
          : () async {
              final d = await _datos;
              setState(
                () => siguiendo
                    ? l.alertas.remove(_buscado)
                    : l.alertas[_buscado] = filtrar(_sentencias(d), texto: _buscado).length,
              );
              await l.guardar();
            },
    );
  }

  Widget _juzgados() => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    shape: const Border(),
    title: const Text('Añadir juzgados y cortes de apelación'),
    subtitle: Text(
      _anadidos.isEmpty
          ? 'Elige qué cargar'
          : '${_anadidos.length} ${_anadidos.length == 1 ? 'grupo añadido' : 'grupos añadidos'}',
    ),
    childrenPadding: const EdgeInsets.only(bottom: 16),
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Los tribunales ocultan aquí los nombres de las personas: busca por número, expediente, juez o tipo de proceso.',
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final g in _grupos)
            FilterChip(
              label: Text(
                '${g.nombre} (${NumberFormat.decimalPattern('en').format(g.cantidad)})${_trayendo == g.clave ? '…' : ''}',
              ),
              selected: _anadidos.containsKey(g.clave),
              onSelected: _trayendo != null ? null : (si) => si ? _traer(g) : setState(() => _anadidos.remove(g.clave)),
            ),
        ],
      ),
    ],
  );

  Widget _menu<T>(String todos, T? valor, Map<T, String> opciones, void Function(T?) poner) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      width: MediaQuery.sizeOf(context).width < 560 ? 158 : 205,
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        border: Border.all(color: valor == null ? c.outlineVariant : c.primary),
        borderRadius: BorderRadius.circular(8),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T?>(
          value: valor,
          isExpanded: true,
          style: Theme.of(context).textTheme.bodyMedium,
          menuMaxHeight: 420,
          items: [
            DropdownMenuItem<T?>(value: null, child: Text(todos, overflow: TextOverflow.ellipsis)),
            for (final e in opciones.entries)
              DropdownMenuItem<T?>(
                value: e.key,
                child: Text(e.value, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() => poner(v)),
        ),
      ),
    );
  }
}

class _Dia extends StatelessWidget {
  const _Dia(this.dia, {required this.mes});
  final DateTime dia;
  final bool mes;
  @override
  Widget build(BuildContext context) {
    final hace = mes ? 2 : hoyRD().difference(dia).inDays;
    final f = DateFormat(
      mes
          ? "MMMM 'de' y"
          : dia.year == hoyRD().year
          ? "EEEE d 'de' MMMM"
          : "EEEE d 'de' MMMM 'de' y",
    ).format(dia);
    return Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 6),
      child: Text(
        hace == 0
            ? 'Hoy'
            : hace == 1
            ? 'Ayer'
            : f[0].toUpperCase() + f.substring(1),
        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: tinta),
      ),
    );
  }
}

/// Una sentencia o un criterio jurisprudencial.
class _FilaDecision extends StatefulWidget {
  const _FilaDecision(this.f, this.buscado, {super.key});
  final Ficha f;
  final String buscado;
  @override
  State<_FilaDecision> createState() => _FilaDecisionState();
}

class _FilaDecisionState extends State<_FilaDecision> {
  bool _abierto = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme, f = widget.f;
    final gris = t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant);
    final cuerpo = t.textTheme.bodyMedium?.copyWith(height: 1.45);
    final esCriterio = f.tipo == Tipo.jurisprudencia, deArchivo = !esCriterio && f.medio != 'Tribunal Constitucional';
    // Al buscar se muestra el texto entero: así no queda escondido lo que se marcó.
    final abierto =
        _abierto || (widget.buscado.isNotEmpty && coincidencias('${f.resumen} ${f.criterio}', widget.buscado).isNotEmpty);
    final ancho = MediaQuery.sizeOf(context).width >= 800;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.outlineVariant)),
      ),
      child: Despliega(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Marcado(
              f.titulo,
              widget.buscado,
              style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, height: 1.3, color: bronce),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 14,
              children: [
                Text(f.medio, style: t.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                if (!esCriterio) Text(f.tema, style: gris),
                Text(DateFormat(f.conDia ? "d 'de' MMMM 'de' y" : "MMMM 'de' y").format(f.publicada), style: gris),
                if (f.detalle.isNotEmpty) Marcado(f.detalle, widget.buscado, style: gris),
                if (f.referencia.isNotEmpty) Text(esCriterio ? f.referencia : 'Exp. ${f.referencia}', style: gris),
              ],
            ),
            const SizedBox(height: 8),
            if (deArchivo)
              for (final (que, quien) in [('Recurrente', f.recurrente), ('Recurrido', f.recurrido)])
                if (quien.isNotEmpty) Marcado(quien, widget.buscado, antes: '$que: ', style: cuerpo),
            if (deArchivo && f.recurrente.isEmpty && f.recurrido.isEmpty)
              Text('El documento oficial no muestra aquí los nombres de las partes.', style: gris),
            if (f.resumen.isNotEmpty) Marcado(f.resumen, widget.buscado, style: cuerpo, maxLines: abierto ? null : 4),
            if (f.criterio.isNotEmpty && (esCriterio || abierto))
              Padding(
                padding: EdgeInsets.only(top: esCriterio ? 0 : 10),
                child: Marcado(
                  f.criterio,
                  widget.buscado,
                  antes: esCriterio ? '' : 'Sumario oficial: ',
                  style: cuerpo,
                  maxLines: abierto ? null : 5,
                ),
              ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              children: [
                if (abierto == _abierto &&
                    (_abierto ||
                        (!esCriterio && f.criterio.isNotEmpty) ||
                        f.criterio.length + f.resumen.length > (ancho ? 440 : 170)))
                  _boton(
                    _abierto ? 'Ver menos' : (esCriterio || f.criterio.isEmpty ? 'Ver completo' : 'Ver sumario'),
                    _abierto ? Icons.expand_less : Icons.expand_more,
                    () => setState(() => _abierto = !_abierto),
                  ),
                if (f.url.endsWith('consultatsa.poderjudicial.gob.do/'))
                  // El tribunal no deja abrir estos documentos con un enlace directo: hay que buscarlos por número en su página.
                  _boton('Copiar número y buscar en el TSA', Icons.open_in_new, () async {
                    await Clipboard.setData(ClipboardData(text: f.titulo.split(' ').last));
                    await launchUrl(Uri.parse(f.url), webOnlyWindowName: '_blank');
                  })
                else
                  _boton(
                    // El boletín trae todas las del mes y en algunos celulares abre en la primera página.
                    f.url.contains('#page=') ? 'Abrir boletín, página ${f.url.split('=').last}' : 'Abrir sentencia',
                    Icons.open_in_new,
                    () => launchUrl(Uri.parse(f.url), webOnlyWindowName: '_blank'),
                  ),
                _boton('Copiar cita', Icons.copy, () async {
                  await Clipboard.setData(ClipboardData(text: cita(f)));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(const SnackBar(content: Text('Cita copiada')));
                  }
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _boton(String texto, IconData icono, VoidCallback accion) => TextButton.icon(
    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
    onPressed: accion,
    icon: Icon(icono, size: 18),
    label: Text(texto),
  );
}

/// Texto con lo buscado resaltado en amarillo.
class Marcado extends StatelessWidget {
  const Marcado(this.texto, this.buscado, {super.key, this.antes = '', this.style, this.maxLines, this.overflow});
  final String texto, buscado, antes;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final tramos = <TextSpan>[
      if (antes.isNotEmpty)
        TextSpan(
          text: antes,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
    ];
    var i = 0;
    for (final (a, b) in coincidencias(texto, buscado)) {
      tramos
        ..add(TextSpan(text: texto.substring(i, a)))
        ..add(
          TextSpan(
            text: texto.substring(a, b),
            style: const TextStyle(backgroundColor: Color(0xFFFFEB3B), color: Color(0xFF18202A), fontWeight: FontWeight.w700),
          ),
        );
      i = b;
    }
    tramos.add(TextSpan(text: texto.substring(i)));
    return Text.rich(
      TextSpan(children: tramos),
      style: style,
      maxLines: maxLines,
      overflow: overflow ?? (maxLines == null ? null : TextOverflow.ellipsis),
    );
  }
}

/// Texto listo para pegar en un escrito.
String cita(Ficha f) {
  final fecha = DateFormat(f.conDia ? "d 'de' MMMM 'de' y" : "MMMM 'de' y", 'es').format(f.publicada);
  if (f.tipo == Tipo.sentencia && f.medio != 'Tribunal Constitucional') {
    final partes = [
      if (f.recurrente.isNotEmpty) 'Recurrente: ${f.recurrente}.',
      if (f.recurrido.isNotEmpty) 'Recurrido: ${f.recurrido}.',
    ];
    return [
      '${f.medio.replaceFirst('SCJ', 'Suprema Corte de Justicia')}, ${f.titulo[0].toLowerCase()}${f.titulo.substring(1)}, $fecha.',
      ...partes,
      f.url,
    ].join(' ');
  }
  return f.tipo == Tipo.jurisprudencia
      ? '«${f.criterio}» (${f.medio.replaceFirst('Suprema Corte', 'Suprema Corte de Justicia')}'
            '${f.referencia.isEmpty ? '' : ', sentencia núm. ${f.referencia}'}, $fecha). ${f.url}'
      : '${f.medio}, ${f.titulo[0].toLowerCase()}${f.titulo.substring(1)}'
            '${f.referencia.isEmpty ? '' : ', expediente ${f.referencia}'}, publicada el $fecha. ${f.resumen} ${f.url}';
}

/// Un hecho en la lista: su nota más reciente y, si hay más, un botón para verlas.
class _FilaHecho extends StatefulWidget {
  const _FilaHecho(this.notas, this.buscado, {super.key, this.conFecha = false});
  final bool conFecha;
  final String buscado;
  final List<Ficha> notas;
  @override
  State<_FilaHecho> createState() => _FilaHechoState();
}

class _FilaHechoState extends State<_FilaHecho> {
  bool _abierto = false;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    final portada = Hecho.portada(widget.notas);
    final otras = widget.notas.where((n) => n != portada).toList();
    final medios = widget.notas.map((n) => n.medio).toSet().length;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Fila(portada, widget.buscado, widget.conFecha),
          if (otras.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextButton.icon(
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                onPressed: () => setState(() => _abierto = !_abierto),
                icon: Icon(_abierto ? Icons.expand_less : Icons.expand_more, size: 20),
                label: Text(
                  _abierto
                      ? 'Ocultar las demás notas'
                      : '${otras.length} ${otras.length == 1 ? 'nota más' : 'notas más'}${medios > 1 ? ', $medios medios en total' : ''}',
                ),
              ),
            ),
          Despliega(
            child: _abierto
                ? Padding(
                    padding: const EdgeInsets.only(left: 20, bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final n in otras)
                          Semantics(
                            link: true,
                            child: InkWell(
                              onTap: () => launchUrl(Uri.parse(n.url), webOnlyWindowName: '_blank'),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Marcado(n.titulo, widget.buscado, style: t.textTheme.bodyMedium),
                                    Text(
                                      '${n.medio}, ${DateFormat("d 'de' MMMM").format(n.publicada)}',
                                      style: t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila(this.n, this.buscado, this.conFecha);
  final Ficha n;
  final String buscado;
  final bool conFecha;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    return Semantics(
      link: true,
      child: InkWell(
        onTap: () => launchUrl(Uri.parse(n.url), webOnlyWindowName: '_blank'),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Miniatura(n),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Marcado(
                      n.titulo,
                      buscado,
                      style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, height: 1.3),
                    ),
                    if (n.resumen.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Marcado(
                          n.resumen,
                          buscado,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                        ),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 14,
                      children: [
                        Text(n.medio, style: t.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                        Text(
                          DateFormat(conFecha ? "d 'de' MMMM" : 'h:mm a').format(n.publicada),
                          style: t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
                        ),
                        Text(n.tema, style: t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _iconos = {
  'Tribunal Constitucional': Icons.account_balance_outlined,
  'Suprema Corte y Poder Judicial': Icons.account_balance_outlined,
  'Corrupción administrativa': Icons.request_quote_outlined,
  'Medidas de coerción': Icons.lock_outline,
  'Leyes y códigos': Icons.menu_book_outlined,
  'Institucional y otras': Icons.local_police_outlined,
  'Operativos y capturas': Icons.local_police_outlined,
  'Seguridad ciudadana': Icons.shield_outlined,
  'Reforma y formación': Icons.school_outlined,
  'Nombramientos': Icons.badge_outlined,
  'Muertes y uso de la fuerza': Icons.report_outlined,
  'Agentes muertos o heridos': Icons.report_outlined,
  'Corrupción y disciplina': Icons.request_quote_outlined,
};

/// Foto de la nota o, si el medio no la ofrece, el icono de su tema.
class _Miniatura extends StatelessWidget {
  const _Miniatura(this.n);
  final Ficha n;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final chico = MediaQuery.sizeOf(context).width < 560;
    final icono = Center(
      child: Icon(_iconos[n.tema] ?? Icons.gavel, size: chico ? 28 : 34, color: c.primary.withValues(alpha: 0.55)),
    );
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: chico ? 96 : 144,
          height: chico ? 76 : 96,
          color: const Color(0xFFF3E9DA),
          child: n.imagen.isEmpty
              ? icono
              // <img> del navegador: las fotos de otros sitios no permiten leerse desde Flutter.
              : Image.network(
                  n.imagen,
                  fit: BoxFit.cover,
                  webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
                  errorBuilder: (_, _, _) => icono,
                ),
        ),
      ),
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso(this.texto, this.boton, this.accion);
  final String texto, boton;
  final VoidCallback accion;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(texto, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        FilledButton(onPressed: accion, child: Text(boton)),
      ],
    ),
  );
}
