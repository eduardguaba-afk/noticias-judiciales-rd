import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'datos.dart';
import 'movimiento.dart';

/// Cuenta repeticiones, de mayor a menor.
Map<String, int> conteo(Iterable<String> xs) {
  final m = <String, int>{};
  for (final x in xs) {
    m[x] = (m[x] ?? 0) + 1;
  }
  return Map.fromEntries(m.entries.toList()..sort((a, b) => b.value - a.value));
}

class Resumen extends StatelessWidget {
  const Resumen({super.key, required this.datos, required this.alElegir});
  final Datos datos;
  final void Function(Tipo, String) alElegir;

  @override
  Widget build(BuildContext context) {
    final sentencias = datos.de(Tipo.sentencia), criterios = datos.de(Tipo.jurisprudencia), noticias = datos.de(Tipo.noticia);
    final meses = <String, int>{};
    for (final n in sentencias.reversed) {
      final m = DateFormat('MMMM y').format(n.publicada);
      meses[m] = (meses[m] ?? 0) + 1;
    }
    Map<String, int> primeros(Iterable<String> xs) => Map.fromEntries(conteo(xs).entries.take(12));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Barras('Sentencias del Tribunal Constitucional por mes', meses),
        _Barras('Tipo de proceso ante el Tribunal Constitucional', conteo(sentencias.map((n) => n.detalle))),
        _Barras(
          'Materias con más criterios de la Suprema Corte',
          primeros(criterios.map((n) => n.tema)),
          alElegir: (t) => alElegir(Tipo.jurisprudencia, t),
        ),
        _Barras('Noticias por tema', conteo(noticias.map((n) => n.tema)), alElegir: (t) => alElegir(Tipo.noticia, t)),
        _Barras('Medios con más noticias', primeros(noticias.map((n) => n.medio))),
      ],
    );
  }
}

class _Barras extends StatelessWidget {
  const _Barras(this.titulo, this.valores, {this.alElegir});
  final String titulo;
  final Map<String, int> valores;
  final void Function(String)? alElegir;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    final maximo = valores.values.fold(1, (a, b) => a > b ? a : b);
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: c.primary),
          ),
          const SizedBox(height: 8),
          for (final e in valores.entries)
            InkWell(
              onTap: alElegir == null ? null : () => alElegir!(e.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(flex: 4, child: Text(e.key, style: t.textTheme.bodyMedium)),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 6,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Crece(
                          e.value / maximo,
                          builder: (v) => FractionallySizedBox(
                            widthFactor: v,
                            child: Container(
                              height: 14,
                              decoration: BoxDecoration(
                                color: c.primary,
                                borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 52,
                      child: Text(
                        '${e.value}',
                        textAlign: TextAlign.right,
                        style: t.textTheme.bodyMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
