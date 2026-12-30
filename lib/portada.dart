import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'datos.dart';

const _azul = Color(0xFF003670), _dorado = Color(0xFFFFCC00), _claro = Color(0xFFC9D9EA);

/// «590-16», «ley de armas», «código penal», «decreto 20-22»: eso se busca en las leyes; lo demás, en las sentencias.
bool pideLey(String t) =>
    RegExp(r'^\s*((ley|codigo|constitucion|decreto|reglamento)\b|\d{1,4}-\d{2}\s*$)').hasMatch(sinTildes(t));

/// Franja azul de entrada: nombre, buscador y cuánto hay dentro.
class Entrada extends StatefulWidget {
  const Entrada({super.key, required this.cifras, required this.alBuscar});
  final List<(int, String)> cifras;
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
    final n = NumberFormat.decimalPattern('en');
    final texto = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Encuentra la sentencia que tu caso necesita',
          style: (ancho ? t.displaySmall : t.headlineMedium)?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Decisiones de los tribunales dominicanos y leyes, con el enlace al documento oficial.',
          style: t.bodyLarge?.copyWith(color: _claro),
        ),
        const SizedBox(height: 24),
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
            contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
            border: const OutlineInputBorder(borderSide: BorderSide.none, borderRadius: BorderRadius.all(Radius.circular(8))),
            focusedBorder: const OutlineInputBorder(
              borderSide: BorderSide(color: _dorado, width: 3),
              borderRadius: BorderRadius.all(Radius.circular(8)),
            ),
            suffixIcon: Padding(
              padding: const EdgeInsets.all(8),
              child: IconButton.filled(
                onPressed: _buscar,
                tooltip: 'Buscar',
                icon: const Icon(Icons.search),
                style: IconButton.styleFrom(
                  backgroundColor: _dorado,
                  foregroundColor: _azul,
                  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(6))),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Prueba con', style: t.bodyMedium?.copyWith(color: _claro)),
            for (final x in const ['Policía Nacional', 'amparo', 'Ley 590-16'])
              TextButton(
                onPressed: () => _buscar(x),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  textStyle: t.bodyMedium?.copyWith(decoration: TextDecoration.underline),
                ),
                child: Text(x),
              ),
          ],
        ),
      ],
    );
    final cifras = [
      for (final (c, que) in widget.cifras)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              n.format(c),
              style: (ancho ? t.headlineMedium : t.headlineSmall)?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
            ),
            Text(que, style: t.bodyMedium?.copyWith(color: _claro)),
          ],
        ),
    ];
    if (!ancho) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            texto,
            const SizedBox(height: 28),
            Wrap(spacing: 32, runSpacing: 16, children: cifras),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 72),
      child: Row(
        children: [
          Expanded(child: texto),
          Container(
            margin: const EdgeInsets.only(left: 64),
            padding: const EdgeInsets.only(left: 32),
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: Color(0xFF2F5F92))),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 24, children: cifras),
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
      child: Text(
        x,
        style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: _azul),
      ),
    );
    Widget parrafo(String x) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(x, style: t.bodyLarge?.copyWith(height: 1.45)),
    );
    return LayoutBuilder(
      builder: (_, c) {
        final columnas = c.maxWidth >= 960 ? 4 : (c.maxWidth >= 600 ? 2 : 1), w = (c.maxWidth - 32 * (columnas - 1)) / columnas;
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
                                style: const TextStyle(fontWeight: FontWeight.w700, color: _azul),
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
            Wrap(
              spacing: 32,
              children: [
                for (final (v, icono, nombre, para) in secciones)
                  SizedBox(
                    width: w,
                    child: InkWell(
                      onTap: () => alAbrir(v),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(icono, color: _azul),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(nombre, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 2),
                                  Text(para, style: t.bodyMedium?.copyWith(color: gris)),
                                ],
                              ),
                            ),
                            if (columnas < 4) const Icon(Icons.chevron_right, color: _azul),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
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
}
