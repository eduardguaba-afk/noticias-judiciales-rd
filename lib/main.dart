import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'datos.dart';
import 'hechos.dart';
import 'herramientas.dart';
import 'portada.dart';
import 'resumen.dart';

const departamento = 'Departamento de Litigación y Defensoría Policial';

Future<void> main() async {
  await initializeDateFormatting('es');
  Intl.defaultLocale = 'es';
  runApp(const App());
}

// Los mismos colores institucionales del monitor de noticias policiales.
const azul = Color(0xFF003670), dorado = Color(0xFFFFCC00);

ThemeData _tema() {
  final c = ColorScheme.fromSeed(seedColor: azul).copyWith(
    primary: azul,
    secondaryContainer: azul,
    onSecondaryContainer: Colors.white,
    surface: Colors.white,
    surfaceContainer: const Color(0xFFF5F7FA),
    onSurface: const Color(0xFF18202A),
    onSurfaceVariant: const Color(0xFF55606E),
    outlineVariant: const Color(0xFFDDE2E8),
  );
  return ThemeData(colorScheme: c, scaffoldBackgroundColor: c.surface);
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) =>
      MaterialApp(title: 'Monitor judicial RD', debugShowCheckedModeBanner: false, theme: _tema(), home: const Inicio());
}

enum _Vista { inicio, noticias, sentencias, jurisprudencia, policia, leyes, fallos, agenda, resumen }

class Inicio extends StatefulWidget {
  const Inicio({super.key, this.cargador = cargar, this.archivador = abrirArchivo, this.agrupador = abrirGrupos});
  final Future<Datos> Function() cargador;
  final Future<Archivo> Function() archivador;
  final Future<List<Grupo>> Function() agrupador;
  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> with WidgetsBindingObserver {
  late Future<Datos> _datos = widget.cargador();
  final _texto = TextEditingController();
  _Vista _vista = _Vista.inicio;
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
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: FutureBuilder<Datos>(
        future: _datos,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done && !s.hasData) return const Center(child: CircularProgressIndicator());
          if (s.hasError) {
            return _Aviso('No se pudieron cargar los datos. Revisa tu conexión.', 'Reintentar', _recargar);
          }
          return _contenido(s.data!);
        },
      ),
    ),
  );

  Widget _contenido(Datos d) {
    final base = _base(d);
    final lista = filtrar(base, texto: _buscado, tema: _tema, medio: _medio, dias: _dias, ano: _ano);
    // Las noticias que cuentan lo mismo van juntas; las sentencias y los criterios, uno por uno.
    final filas = <Object>[];
    DateTime? dia;
    void agregar(DateTime suDia, Object fila) {
      if (suDia != dia) filas.add(dia = suDia);
      filas.add(fila);
    }

    var hechos = 0;
    if (_vista == _Vista.noticias) {
      final v = visibles(d.hechos, lista.toSet());
      hechos = v.length;
      for (final h in v) {
        agregar(h.$2.first.dia, h.$2);
      }
    } else {
      // Las decisiones van por mes: de algunas solo se conoce el mes.
      for (final f in lista) {
        agregar(DateTime.utc(f.publicada.year, f.publicada.month), f);
      }
    }
    final n = NumberFormat.decimalPattern('en').format(lista.length), uno = lista.length == 1;
    final total = switch (_vista) {
      _Vista.noticias =>
        '$n ${uno ? 'noticia' : 'noticias'}${hechos < lista.length ? ' sobre ${NumberFormat.decimalPattern('en').format(hechos)} hechos' : ''}',
      _Vista.sentencias => '$n ${uno ? 'sentencia' : 'sentencias'}',
      _Vista.jurisprudencia => '$n ${uno ? 'criterio' : 'criterios'} de la Suprema Corte de Justicia',
      _ => '$n ${uno ? 'resultado' : 'resultados'} que ${uno ? 'menciona' : 'mencionan'} a la Policía',
    };
    return SelectionArea(
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _vista == _Vista.inicio ? _entrada(d) : _encabezado(d)),
          if (_vista != _Vista.inicio) _franja(_pestanas()),
          if (_vista == _Vista.inicio)
            _franja(
              Portada<_Vista>(
                secciones: const [
                  (
                    _Vista.sentencias,
                    Icons.gavel,
                    'Sentencias',
                    'Por parte, número, tribunal y año. El nombre buscado sale en amarillo.',
                  ),
                  (_Vista.leyes, Icons.menu_book, 'Leyes y decretos', 'Constitución, códigos, leyes y decretos policiales.'),
                  (_Vista.fallos, Icons.balance, 'Cómo fallan', 'Qué decide cada sala y cada juez, en porcentajes.'),
                  (
                    _Vista.jurisprudencia,
                    Icons.format_quote,
                    'Jurisprudencia',
                    'Criterios de la Suprema Corte y la sentencia de donde salen.',
                  ),
                  (_Vista.agenda, Icons.event_note, 'Mi agenda', 'Tus audiencias, plazos y alertas, solo en tu dispositivo.'),
                  (_Vista.policia, Icons.local_police, 'Policía', 'Decisiones y noticias que mencionan a la Policía.'),
                  (_Vista.noticias, Icons.newspaper, 'Noticias', 'Lo que publican los tribunales y la prensa.'),
                  (_Vista.resumen, Icons.bar_chart, 'Resumen', 'Los temas y materias que más se repiten.'),
                ],
                alAbrir: _ir,
                ultimas: d.de(Tipo.sentencia).take(3).toList(),
                alLeer: (f) => launchUrl(Uri.parse(f.url), webOnlyWindowName: '_blank'),
              ),
            )
          else if (_vista == _Vista.resumen)
            _franja(
              Resumen(
                datos: d,
                alElegir: (tipo, t) => setState(() {
                  _limpiar();
                  _tema = t;
                  _vista = switch (tipo) {
                    Tipo.sentencia => _Vista.sentencias,
                    Tipo.jurisprudencia => _Vista.jurisprudencia,
                    Tipo.noticia => _Vista.noticias,
                  };
                }),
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
                      alVer: (t) => setState(() {
                        _limpiar();
                        _texto.text = _buscado = t;
                        _vista = _Vista.sentencias;
                      }),
                    ),
            )
          else ...[
            _franja(_filtros(base, total)),
            if (filas.isEmpty)
              _franja(SizedBox(height: 220, child: _Aviso('Nada coincide con estos filtros.', 'Quitar filtros', _limpiar)))
            else
              SliverList.builder(
                itemCount: filas.length,
                itemBuilder: (_, i) => _centrado(switch (filas[i]) {
                  DateTime f => _Dia(f, mes: _vista != _Vista.noticias),
                  List<Ficha> v => _FilaHecho(v, _buscado, key: ValueKey(v.first.url)),
                  Ficha f when f.tipo == Tipo.noticia => _FilaHecho([f], _buscado, key: ValueKey(f.url)),
                  Ficha f => _FilaDecision(f, _buscado, key: ValueKey('${f.url}${f.titulo}')),
                  _ => const SizedBox(),
                }),
              ),
          ],
          _franja(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text(
                'Recopilación automática; no es un sitio oficial del Poder Judicial ni del Tribunal Constitucional. Las sentencias se '
                'toman del Tribunal Constitucional, de los boletines de la Suprema Corte de Justicia y del buscador del Tribunal Superior '
                'Administrativo; los nombres aparecen como los publicó cada tribunal. Los criterios vienen de «Principales Decisiones». Lee siempre el texto completo de la decisión antes de citarla. Los titulares y las fotos '
                'pertenecen a cada medio. Una noticia sobre un arresto o una acusación no prueba culpabilidad.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Ficha> _base(Datos d) => switch (_vista) {
    _Vista.inicio || _Vista.leyes || _Vista.fallos || _Vista.agenda || _Vista.resumen => const [],
    _Vista.noticias => d.de(Tipo.noticia),
    _Vista.sentencias =>
      _anadidos.isEmpty
          ? _sentencias(d).toList()
          : (_anadidos.values.expand((x) => x).followedBy(_sentencias(d)).toList()
              ..sort((a, b) => b.publicada.compareTo(a.publicada))),
    _Vista.jurisprudencia => d.de(Tipo.jurisprudencia),
    _ => [...d.fichas.where((f) => f.policial), ...?_archivo?.fichas.where((f) => f.policial)],
  };

  Widget _centrado(Widget w) => Center(
    child: Container(
      constraints: const BoxConstraints(maxWidth: 860),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      width: double.infinity,
      child: w,
    ),
  );
  Widget _franja(Widget w) => SliverToBoxAdapter(child: _centrado(w));

  void _ir(_Vista v) => setState(() {
    _vista = v;
    _tema = _medio = null; // cada sección tiene sus propios temas
    _dias = _ano = null;
    _ley = '';
    _abrirArchivo();
  });

  Widget _entrada(Datos d) => ColoredBox(
    color: azul,
    child: Column(
      children: [
        _centrado(
          Entrada(
            departamento: departamento,
            cifras: [
              (d.de(Tipo.sentencia).length + (_archivo?.total ?? 0), 'sentencias'),
              if (_normas > 0) (_normas, 'leyes y normas'),
              (d.de(Tipo.jurisprudencia).length, 'criterios'),
            ],
            alBuscar: (t) {
              _limpiar();
              final ley = pideLey(t);
              _ir(ley ? _Vista.leyes : _Vista.sentencias);
              setState(() => ley ? _ley = t : _texto.text = _buscado = t);
            },
          ),
        ),
        const SizedBox(
          height: 5,
          width: double.infinity,
          child: ColoredBox(color: dorado),
        ),
      ],
    ),
  );

  Widget _encabezado(Datos d) {
    final t = Theme.of(context).textTheme;
    const claro = Color(0xFFC9D9EA);
    final ancho = MediaQuery.sizeOf(context).width >= 800;
    final n = NumberFormat.decimalPattern('en');
    final datos = [
      _dato(n.format(d.de(Tipo.sentencia).length + (_archivo?.total ?? 0)), 'sentencias'),
      _dato(n.format(d.de(Tipo.jurisprudencia).length), 'criterios de la Suprema Corte'),
      _dato(n.format(d.de(Tipo.noticia).length), 'noticias judiciales'),
    ];
    return ColoredBox(
      color: azul,
      child: Column(
        children: [
          _centrado(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 28),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        departamento,
                        style: (ancho ? t.headlineMedium : t.headlineSmall)?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: dorado,
                          height: 1.2,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _recargar,
                      color: Colors.white,
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Volver a cargar',
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Sentencias, jurisprudencia y noticias judiciales',
                  style: t.titleLarge?.copyWith(fontWeight: FontWeight.w500, color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(
                  'República Dominicana. Actualizado el ${DateFormat("d 'de' MMMM, h:mm a").format(d.actualizado)}',
                  style: t.bodyMedium?.copyWith(color: claro),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Divider(height: 1, color: Color(0xFF2F5F92)),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final x in datos)
                      Expanded(
                        child: Padding(padding: const EdgeInsets.only(right: 12), child: x),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
          const SizedBox(
            height: 5,
            width: double.infinity,
            child: ColoredBox(color: dorado),
          ),
        ],
      ),
    );
  }

  Widget _dato(String n, String que) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          n,
          style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: Colors.white),
        ),
        Text(que, style: t.bodySmall?.copyWith(color: const Color(0xFFC9D9EA))),
      ],
    );
  }

  Widget _pestanas() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Wrap(
      key: const Key('secciones'),
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (v, nombre) in const [
          (_Vista.inicio, 'Inicio'),
          (_Vista.noticias, 'Noticias'),
          (_Vista.sentencias, 'Sentencias'),
          (_Vista.jurisprudencia, 'Jurisprudencia'),
          (_Vista.policia, 'Policía'),
          (_Vista.leyes, 'Leyes'),
          (_Vista.fallos, 'Cómo fallan'),
          (_Vista.agenda, 'Mi agenda'),
          (_Vista.resumen, 'Resumen'),
        ])
          ChoiceChip(
            label: Text(nombre),
            selected: _vista == v,
            showCheckmark: false,
            selectedColor: azul,
            labelStyle: TextStyle(color: _vista == v ? Colors.white : azul, fontWeight: FontWeight.w600),
            onSelected: (_) => _ir(v),
          ),
      ],
    ),
  );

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
      _Vista.policia => ('Buscar en estos resultados', 'Todos los temas', 'Todas las fuentes'),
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
              _menu<int>('Cualquier fecha', _dias, const {
                1: 'Hoy',
                7: 'Últimos 7 días',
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
        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: azul),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Marcado(
            f.titulo,
            widget.buscado,
            style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, height: 1.3, color: azul),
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
  const _FilaHecho(this.notas, this.buscado, {super.key});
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
          _Fila(portada, widget.buscado),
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
          if (_abierto)
            Padding(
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
            ),
        ],
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila(this.n, this.buscado);
  final Ficha n;
  final String buscado;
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
                          DateFormat('h:mm a').format(n.publicada),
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
          color: const Color(0xFFE6EDF5),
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
