import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'datos.dart';
import 'main.dart' show Marcado;

Future<void> _abrir(String url) => launchUrl(Uri.parse(url), webOnlyWindowName: '_blank');
final _miles = NumberFormat.decimalPattern('en');

InputDecoration _buscador(String pista) =>
    InputDecoration(hintText: pista, prefixIcon: const Icon(Icons.search), border: const OutlineInputBorder(), isDense: true);

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(
        texto,
        style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: t.colorScheme.primary),
      ),
    );
  }
}

/// Carga un archivo de datos y ofrece reintentar si falla.
class _Carga extends StatefulWidget {
  const _Carga(this.leer, this.construir);
  final Future<Map<String, dynamic>> Function() leer;
  final Widget Function(Map<String, dynamic>) construir;
  @override
  State<_Carga> createState() => _CargaState();
}

class _CargaState extends State<_Carga> {
  late Future<Map<String, dynamic>> _f = widget.leer();
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _f,
    builder: (_, s) {
      if (s.hasData) return widget.construir(s.data!);
      if (s.hasError) {
        return TextButton.icon(
          onPressed: () => setState(() {
            _f = widget.leer();
          }),
          icon: const Icon(Icons.refresh),
          label: const Text('No se pudo cargar. Reintentar'),
        );
      }
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    },
  );
}

// ---------------------------------------------------------------- Leyes

const _principales = [
  'Constitución de la República Dominicana 2024',
  'Ley núm. 590-16 ',
  'Decreto núm. 20-22 ',
  'Ley núm. 74-25,',
  'Ley núm. 97-25 ',
  'Ley núm. 107-13,',
  'Ley núm. 137-11 ',
];

class Leyes extends StatefulWidget {
  const Leyes({super.key, this.leer = leerLeyes, this.inicial = ''});
  final String inicial;
  final Future<Map<String, dynamic>> Function() leer;
  @override
  State<Leyes> createState() => _LeyesState();
}

class _LeyesState extends State<Leyes> {
  late String _buscado = widget.inicial;
  int _cuantas = 40;
  bool _policia = false;

  @override
  Widget build(BuildContext context) => _Carga(widget.leer, (j) {
    // 'policia': decretos y reglamentos policiales, [título, año, enlace, grupo].
    final policia = [for (final x in (j['policia'] ?? const []) as List) (x[0] as String, x[2] as String, x[3] as String)];
    final todas = [
      for (final x in policia) (x.$1, x.$2),
      if (!_policia)
        for (final x in j['leyes'] as List) (x[0] as String, x[2] as String),
    ];
    final palabras = palabrasDe(_buscado);
    final lista = todas.where((l) => palabras.every(sinTildes(l.$1).contains)).toList();
    final gris = Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    Widget fila((String, String) l) => ListTile(
      contentPadding: EdgeInsets.zero,
      title: Marcado(l.$1, _buscado),
      trailing: const Icon(Icons.open_in_new, size: 18),
      onTap: () => _abrir(l.$2),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (policia.isNotEmpty) ...[
          SegmentedButton(
            segments: const [
              ButtonSegment(value: false, label: Text('Todas')),
              ButtonSegment(value: true, label: Text('Decretos policiales')),
            ],
            selected: {_policia},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _policia = s.first),
          ),
          const SizedBox(height: 12),
        ],
        TextFormField(
          initialValue: widget.inicial,
          decoration: _buscador(_policia ? 'Número o tema del decreto' : 'Número o tema de la norma'),
          onChanged: (t) => setState(() {
            _buscado = t;
            _cuantas = 40;
          }),
        ),
        const SizedBox(height: 12),
        Text(
          lista.length == 1
              ? '1 norma'
              : '${_miles.format(lista.length)} normas. El texto se abre en la web oficial que lo publica.',
          style: gris,
        ),
        if (_policia) Text('Los avisos de derogación salen de los propios decretos; confirma siempre la vigencia.', style: gris),
        if (_policia && palabras.isEmpty)
          for (final g in {for (final x in policia) x.$3}) ...[
            _Titulo(g),
            for (final x in policia.where((x) => x.$3 == g)) fila((x.$1, x.$2)),
          ]
        else if (palabras.isEmpty) ...[
          const _Titulo('Las más usadas'),
          for (final p in _principales) ...todas.where((l) => l.$1.startsWith(p)).take(1).map(fila),
          const _Titulo('Leyes, de la más nueva a la más antigua'),
          for (final l in lista.skip(policia.length).take(_cuantas)) fila(l),
        ] else
          for (final l in lista.take(_cuantas)) fila(l),
        if (!(_policia && palabras.isEmpty) && lista.length - (palabras.isEmpty ? policia.length : 0) > _cuantas)
          TextButton(onPressed: () => setState(() => _cuantas += 100), child: const Text('Ver más')),
      ],
    );
  });
}

// ---------------------------------------------------------------- Cómo fallan

class Fallos extends StatefulWidget {
  const Fallos({super.key, this.leer = leerFallos});
  final Future<Map<String, dynamic>> Function() leer;
  @override
  State<Fallos> createState() => _FallosState();
}

class _FallosState extends State<Fallos> {
  String _buscado = '';
  bool _jueces = false;

  @override
  Widget build(BuildContext context) => _Carga(widget.leer, (j) {
    final t = Theme.of(context), gris = t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant);
    final palabras = palabrasDe(_buscado);
    // [nombre, materia, total, {sentido del fallo: cantidad}]
    final lista = (j[_jueces ? 'jueces' : 'salas'] as List)
        .where((x) => palabras.every(sinTildes('${x[0]} ${x[1]}').contains))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton(
          segments: const [
            ButtonSegment(value: false, label: Text('Salas y tribunales')),
            ButtonSegment(value: true, label: Text('Jueces ponentes')),
          ],
          selected: {_jueces},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _jueces = s.first),
        ),
        const SizedBox(height: 12),
        TextField(
          decoration: _buscador(_jueces ? 'Nombre del juez' : 'Tribunal, sala o materia'),
          onChanged: (x) => setState(() => _buscado = x),
        ),
        const SizedBox(height: 12),
        Text('${j['nota']} Son conteos de decisiones ya publicadas: no predicen cómo se fallará un caso.', style: gris),
        for (final x in lista.take(40))
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Marcado(x[0] as String, _buscado, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                Text('${x[1]}, ${_miles.format(x[2])} decisiones', style: gris),
                const SizedBox(height: 6),
                for (final e in (x[3] as Map<String, dynamic>).entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Expanded(flex: 4, child: Text(e.key)),
                        Expanded(
                          flex: 5,
                          child: LinearProgressIndicator(
                            value: (e.value as int) / (x[2] as int),
                            minHeight: 10,
                            backgroundColor: t.colorScheme.surfaceContainer,
                          ),
                        ),
                        SizedBox(width: 52, child: Text('${(e.value * 100 / x[2]).round()} %', textAlign: TextAlign.right)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        if (lista.length > 40)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Text('Hay ${_miles.format(lista.length - 40)} más. Escribe un nombre para encontrarlos.', style: gris),
          ),
      ],
    );
  });
}

// ---------------------------------------------------------------- Agenda y alertas

/// Lo que el usuario guarda en su propio teléfono o PC. No se envía a ningún sitio.
class Libreta {
  Libreta._(this._p)
    : fechas = [for (final x in _lista(_p, 'fechas')) (x[0] as String, DateTime.parse(x[1] as String), x[2] as String)],
      alertas = {for (final x in _lista(_p, 'alertas')) x[0] as String: x[1] as int};
  final SharedPreferences _p;

  /// (tipo, día y hora, nota)
  final List<(String, DateTime, String)> fechas;

  /// Texto seguido → cuántos resultados había la última vez que se miró.
  final Map<String, int> alertas;

  static List _lista(SharedPreferences p, String clave) => jsonDecode(p.getString(clave) ?? '[]') as List;
  static Future<Libreta> abrir() async => Libreta._(await SharedPreferences.getInstance());

  Future<void> guardar() async {
    fechas.sort((a, b) => a.$2.compareTo(b.$2));
    await _p.setString(
      'fechas',
      jsonEncode([
        for (final f in fechas) [f.$1, f.$2.toIso8601String(), f.$3],
      ]),
    );
    await _p.setString(
      'alertas',
      jsonEncode([
        for (final a in alertas.entries) [a.key, a.value],
      ]),
    );
  }
}

class Agenda extends StatefulWidget {
  const Agenda({super.key, required this.libreta, required this.contar, required this.alVer, required this.listo});
  final Libreta libreta;

  /// Cuántos resultados tiene hoy una búsqueda seguida.
  final int Function(String) contar;
  final void Function(String) alVer;

  /// Falso mientras se cargan las sentencias: aún no se puede contar.
  final bool listo;
  @override
  State<Agenda> createState() => _AgendaState();
}

class _AgendaState extends State<Agenda> {
  Future<void> _nueva() async {
    final f = await showDialog<(String, DateTime, String)>(context: context, builder: (_) => const _NuevaFecha());
    if (f == null) return;
    widget.libreta.fechas.add(f);
    await widget.libreta.guardar();
    if (mounted) setState(() {});
  }

  String _falta(DateTime d) {
    final hoy = DateTime.now();
    final n = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(hoy.year, hoy.month, hoy.day)).inDays;
    return switch (n) {
      0 => 'Hoy',
      1 => 'Mañana',
      > 1 => 'Faltan $n días',
      -1 => 'Fue ayer',
      _ => 'Pasó hace ${-n} días',
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context),
        gris = t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
        l = widget.libreta;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Titulo('Audiencias y plazos'),
        if (l.fechas.isEmpty) Text('Anota tus audiencias y vencimientos para verlos aquí ordenados.', style: gris),
        for (final f in l.fechas)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(f.$1 == 'Audiencia' ? Icons.gavel : Icons.timer_outlined, color: t.colorScheme.primary),
            title: Text(f.$3),
            subtitle: Text('${f.$1}, ${DateFormat("EEEE d 'de' MMMM 'de' y, h:mm a").format(f.$2)}\n${_falta(f.$2)}'),
            isThreeLine: true,
            trailing: IconButton(
              tooltip: 'Borrar',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                setState(() => l.fechas.remove(f));
                await l.guardar();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('Fecha borrada'),
                      action: SnackBarAction(
                        label: 'Deshacer',
                        onPressed: () async {
                          l.fechas.add(f);
                          await l.guardar();
                          if (mounted) setState(() {});
                        },
                      ),
                    ),
                  );
                }
              },
            ),
          ),
        const SizedBox(height: 8),
        FilledButton.icon(onPressed: _nueva, icon: const Icon(Icons.add), label: const Text('Añadir audiencia o plazo')),
        const _Titulo('Alertas'),
        if (l.alertas.isEmpty)
          Text(
            'En Sentencias, busca un nombre o un tema y toca «Seguir». Aquí verás cuándo aparecen resultados nuevos.',
            style: gris,
          ),
        if (l.alertas.isNotEmpty && !widget.listo) Text('Buscando novedades…', style: gris),
        for (final a in l.alertas.entries.toList())
          Builder(
            builder: (_) {
              final hay = widget.listo ? widget.contar(a.key) : a.value, nuevas = hay - a.value;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(nuevas > 0 ? Icons.notifications_active : Icons.notifications_none, color: t.colorScheme.primary),
                title: Text(a.key),
                subtitle: Text(
                  nuevas > 0
                      ? '${_miles.format(nuevas)} ${nuevas == 1 ? 'nueva' : 'nuevas'} desde la última vez'
                      : '${_miles.format(hay)} resultados, sin novedades',
                  style: nuevas > 0 ? TextStyle(color: t.colorScheme.primary, fontWeight: FontWeight.w700) : null,
                ),
                onTap: () {
                  if (widget.listo) l.alertas[a.key] = hay;
                  l.guardar();
                  widget.alVer(a.key);
                },
                trailing: IconButton(
                  tooltip: 'Dejar de seguir',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    setState(() => l.alertas.remove(a.key));
                    l.guardar();
                  },
                ),
              );
            },
          ),
        const SizedBox(height: 20),
        Text(
          'La agenda y las alertas se guardan solo en este dispositivo: si borras los datos del navegador, se pierden. '
          'La app no envía avisos con la página cerrada ni calcula plazos legales; confirma cada vencimiento.',
          style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _NuevaFecha extends StatefulWidget {
  const _NuevaFecha();
  @override
  State<_NuevaFecha> createState() => _NuevaFechaState();
}

class _NuevaFechaState extends State<_NuevaFecha> {
  final _nota = TextEditingController();
  String _tipo = 'Audiencia';
  DateTime _dia = DateTime.now();
  TimeOfDay _hora = const TimeOfDay(hour: 9, minute: 0);

  @override
  void dispose() {
    _nota.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nueva fecha'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton(
            segments: const [
              ButtonSegment(value: 'Audiencia', label: Text('Audiencia')),
              ButtonSegment(value: 'Plazo', label: Text('Plazo')),
            ],
            selected: {_tipo},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _tipo = s.first),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nota,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Caso o detalle', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            icon: const Icon(Icons.event),
            label: Text(DateFormat("d 'de' MMMM 'de' y").format(_dia)),
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _dia,
                firstDate: DateTime(2020),
                lastDate: DateTime(DateTime.now().year + 10),
              );
              if (d != null) setState(() => _dia = d);
            },
          ),
          TextButton.icon(
            icon: const Icon(Icons.schedule),
            label: Text(DateFormat('h:mm a').format(DateTime(2000, 1, 1, _hora.hour, _hora.minute))),
            onPressed: () async {
              final h = await showTimePicker(context: context, initialTime: _hora);
              if (h != null) setState(() => _hora = h);
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      FilledButton(
        onPressed: _nota.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, (
                _tipo,
                DateTime(_dia.year, _dia.month, _dia.day, _hora.hour, _hora.minute),
                _nota.text.trim(),
              )),
        child: const Text('Guardar'),
      ),
    ],
  );
}
