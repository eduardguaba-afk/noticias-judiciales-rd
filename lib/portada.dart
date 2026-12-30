import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'datos.dart';
import 'movimiento.dart';
import 'main.dart' show bronce, crema, dorado, tinta;
import 'sitio.dart' show claro;

/// «590-16», «ley de armas», «código penal», «decreto 20-22»: eso se busca en las leyes; lo demás, en las sentencias.
bool pideLey(String t) =>
    RegExp(r'^\s*((ley|codigo|constitucion|decreto|reglamento)\b|\d{1,4}-\d{2}\s*$)').hasMatch(sinTildes(t));

/// Cabecera oscura con el buscador.
class Entrada extends StatefulWidget {
  const Entrada({super.key, required this.alBuscar});
  final void Function(String) alBuscar;
  @override
  State<Entrada> createState() => _EntradaState();
}

class _EntradaState extends State<Entrada> {
  final _texto = TextEditingController();

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  void _buscar([String? t]) {
    final q = (t ?? _texto.text).trim();
    if (q.isNotEmpty) widget.alBuscar(q);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, ancho = MediaQuery.sizeOf(context).width >= 800;
    const redondo = BorderRadius.all(Radius.circular(32));
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 760),
        padding: EdgeInsets.only(top: ancho ? 80 : 40, bottom: ancho ? 112 : 88),
        child: Column(
          children: [
            Semantics(
              headingLevel: 1,
              child: Text(
                'Encuentra la sentencia que tu caso necesita',
                textAlign: TextAlign.center,
                style: (ancho ? t.displaySmall : t.headlineMedium)?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Decisiones de los tribunales dominicanos y leyes, con el enlace al documento oficial.',
              textAlign: TextAlign.center,
              style: t.bodyLarge?.copyWith(color: claro),
            ),
            const SizedBox(height: 28),
            TextField(
              key: const Key('buscador'),
              controller: _texto,
              onSubmitted: _buscar,
              textInputAction: TextInputAction.search,
              style: t.titleMedium,
              decoration: InputDecoration(
                hintText: ancho ? 'Nombre de una parte, número de sentencia o ley' : 'Nombre, sentencia o ley',
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 26, vertical: 20),
                border: const OutlineInputBorder(borderSide: BorderSide.none, borderRadius: redondo),
                focusedBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: dorado, width: 3),
                  borderRadius: redondo,
                ),
                suffixIcon: Padding(
                  padding: const EdgeInsets.all(8),
                  child: IconButton.filled(
                    onPressed: _buscar,
                    tooltip: 'Buscar',
                    icon: const Icon(Icons.search),
                    style: IconButton.styleFrom(backgroundColor: dorado, foregroundColor: tinta),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final x in const ['Policía Nacional', 'amparo', 'Ley 590-16'])
                  TextButton(
                    onPressed: () => _buscar(x),
                    style: TextButton.styleFrom(foregroundColor: dorado, padding: const EdgeInsets.symmetric(horizontal: 12)),
                    child: Text(x),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

const _sombra = [BoxShadow(color: Color(0x1F3B2A10), blurRadius: 24, offset: Offset(0, 8))];

/// Franja crema con lo que hay dentro, montada sobre la cabecera.
class Cifras extends StatelessWidget {
  const Cifras(this.cifras, {super.key});
  final List<(int, String)> cifras;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, ancho = MediaQuery.sizeOf(context).width >= 800;
    final n = NumberFormat.decimalPattern('en');
    final cifra = (ancho ? t.headlineMedium : t.titleLarge)?.copyWith(
      fontWeight: FontWeight.w700,
      color: tinta,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20),
      decoration: const BoxDecoration(color: crema, borderRadius: BorderRadius.all(Radius.circular(16)), boxShadow: _sombra),
      child: Row(
        children: [
          for (final (i, (c, que)) in cifras.indexed)
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  border: i == 0 ? null : Border(left: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    children: [
                      // El ancho lo reserva la cifra final, para que nada se mueva mientras sube.
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          Visibility.maintain(visible: false, child: Text(n.format(c), style: cifra)),
                          Crece(
                            c.toDouble(),
                            builder: (v) => Text(n.format(v.round()), semanticsLabel: n.format(c), style: cifra),
                          ),
                        ],
                      ),
                      Text(que, style: t.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Debajo del buscador: qué se puede hacer, lo último publicado, las fuentes y el uso con Claude.
class Portada<T> extends StatelessWidget {
  const Portada({super.key, required this.secciones, required this.alAbrir, required this.ultimas, required this.alLeer});

  /// (sección, icono, nombre, para qué sirve)
  final List<(T, IconData, String, String)> secciones;
  final void Function(T) alAbrir;
  final List<Ficha> ultimas;
  final void Function(Ficha) alLeer;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, gris = Theme.of(context).colorScheme.onSurfaceVariant;
    Widget titulo(String x) => Padding(
      padding: const EdgeInsets.only(top: 40, bottom: 12),
      child: Semantics(
        headingLevel: 2,
        child: Text(
          x,
          style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: tinta),
        ),
      ),
    );
    Widget parrafo(String x) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(x, style: t.bodyLarge?.copyWith(height: 1.45)),
    );
    return LayoutBuilder(
      builder: (_, c) {
        final columnas = c.maxWidth >= 960 ? 4 : (c.maxWidth >= 600 ? 2 : 1);
        final novedades = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (ultimas.isNotEmpty) ...[
              titulo('Últimas del Tribunal Constitucional'),
              for (final f in ultimas.take(columnas == 4 ? 6 : 3))
                InkWell(
                  onTap: () => alLeer(f),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: f.titulo,
                                style: const TextStyle(fontWeight: FontWeight.w700, color: bronce),
                              ),
                              TextSpan(
                                text: '   ${DateFormat("d 'de' MMMM").format(f.publicada)}',
                                style: TextStyle(color: gris),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(f.resumen, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodyMedium),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        );
        final ayuda = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            titulo('De dónde sale'),
            parrafo(
              'Suprema Corte de Justicia, Tribunal Constitucional, Tribunal Superior Administrativo y Juristeca, la base de la '
              'Escuela Nacional de la Judicatura. Los resultados abren el documento oficial; algunos del Tribunal Superior Administrativo abren su buscador, donde se escribe el número.',
            ),
            parrafo(
              'Desde 2019 muchas decisiones se publican sin los nombres de las partes. Si no aparece un nombre, busca por número o expediente.',
            ),
            titulo('Pregúntale a Claude'),
            parrafo(
              'En una computadora con el conector «Monitor judicial RD» instalado, escribe tu pregunta en la app de Claude y te '
              'responderá con los números y enlaces de este archivo.',
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              color: Theme.of(context).colorScheme.surfaceContainer,
              child: Text('Busca sentencias de amparo contra la Policía Nacional desde 2024', style: t.bodyLarge),
            ),
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            titulo('Qué puedes hacer'),
            for (var i = 0; i < secciones.length; i += columnas)
              Padding(
                padding: EdgeInsets.only(bottom: columnas == 1 ? 12 : 24),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 24,
                    children: [
                      for (final (j, s) in secciones.skip(i).take(columnas).indexed)
                        Expanded(
                          child: Aparece(orden: i + j, child: _tarjeta(context, s, columnas == 1)),
                        ),
                    ],
                  ),
                ),
              ),
            if (columnas == 4)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: novedades),
                  const SizedBox(width: 64),
                  Expanded(flex: 2, child: ayuda),
                ],
              )
            else ...[
              novedades,
              ayuda,
            ],
          ],
        );
      },
    );
  }

  Widget _tarjeta(BuildContext context, (T, IconData, String, String) s, bool enFila) {
    final (v, icono, nombre, para) = s;
    final t = Theme.of(context).textTheme, lado = enFila ? TextAlign.start : TextAlign.center;
    final dibujo = Container(
      width: enFila ? 48 : 60,
      height: enFila ? 48 : 60,
      decoration: const BoxDecoration(color: dorado, shape: BoxShape.circle),
      child: Icon(icono, color: tinta, size: enFila ? 24 : 30),
    );
    final letras = Column(
      crossAxisAlignment: enFila ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Text(
          nombre,
          textAlign: lado,
          style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          para,
          textAlign: lado,
          style: t.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
    return Tarjeta(
      alTocar: () => alAbrir(v),
      child: Padding(
        padding: EdgeInsets.all(enFila ? 16 : 24),
        child: enFila
            ? Row(
                children: [
                  dibujo,
                  const SizedBox(width: 16),
                  Expanded(child: letras),
                ],
              )
            : Column(children: [dibujo, const SizedBox(height: 14), letras]),
      ),
    );
  }
}
