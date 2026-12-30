import 'package:flutter/material.dart';

/// Quien pide «reducir movimiento» en su equipo ve todo en su sitio desde el principio.
bool quieto(BuildContext context) => MediaQuery.disableAnimationsOf(context);

/// Entra una sola vez, subiendo un poco mientras aparece. `orden` escalona los elementos de un grupo.
class Aparece extends StatefulWidget {
  const Aparece({super.key, required this.child, this.orden = 0, this.sube = 16});
  final Widget child;
  final int orden;
  final double sube;
  @override
  State<Aparece> createState() => _ApareceState();
}

class _ApareceState extends State<Aparece> with SingleTickerProviderStateMixin {
  static const _dura = 320, _paso = 50;
  late final _total = _dura + widget.orden * _paso;
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _total),
  );
  late final _curva = CurvedAnimation(
    parent: _c,
    curve: Interval(widget.orden * _paso / _total, 1, curve: Curves.easeOutCubic),
  );
  bool _empezo = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_empezo) return;
    _empezo = true;
    quieto(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _curva.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curva,
    child: AnimatedBuilder(
      animation: _curva,
      builder: (_, hijo) => Transform.translate(offset: Offset(0, widget.sube * (1 - _curva.value)), child: hijo),
      child: widget.child,
    ),
  );
}

/// Va de cero al valor, y del valor viejo al nuevo cuando cambia.
class Crece extends StatelessWidget {
  const Crece(this.valor, {super.key, required this.builder, this.ms = 700});
  final double valor;
  final int ms;
  final Widget Function(double) builder;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: quieto(context) ? valor : 0, end: valor),
    duration: quieto(context) ? Duration.zero : Duration(milliseconds: ms),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => builder(v),
  );
}

/// Abre y cierra con suavidad lo que cambia de alto.
class Despliega extends StatelessWidget {
  const Despliega({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => quieto(context)
      ? child
      : AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: child,
        );
}

/// Tarjeta blanca que se levanta un poco al pasar el ratón o llegar con el teclado.
class Tarjeta extends StatefulWidget {
  const Tarjeta({super.key, required this.child, required this.alTocar});
  final Widget child;
  final VoidCallback alTocar;
  @override
  State<Tarjeta> createState() => _TarjetaState();
}

class _TarjetaState extends State<Tarjeta> {
  bool _encima = false, _foco = false;

  @override
  Widget build(BuildContext context) {
    final alta = _encima || _foco;
    const redondo = BorderRadius.all(Radius.circular(16));
    return AnimatedContainer(
      duration: quieto(context) ? Duration.zero : const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, alta ? -4 : 0, 0),
      decoration: BoxDecoration(
        borderRadius: redondo,
        boxShadow: [
          BoxShadow(
            color: alta ? const Color(0x333B2A10) : const Color(0x1F3B2A10),
            blurRadius: alta ? 32 : 24,
            offset: Offset(0, alta ? 14 : 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        borderRadius: redondo,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.alTocar,
          onHover: (x) => setState(() => _encima = x),
          onFocusChange: (x) => setState(() => _foco = x),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Filas grises que laten mientras llegan los datos.
class Esqueleto extends StatefulWidget {
  const Esqueleto({super.key});
  @override
  State<Esqueleto> createState() => _EsqueletoState();
}

class _EsqueletoState extends State<Esqueleto> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    quieto(context) ? _c.stop() : _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.outlineVariant;
    Widget linea(double parte, double alto) => FractionallySizedBox(
      widthFactor: parte,
      child: Container(
        height: alto,
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
      ),
    );
    return Semantics(
      label: 'Cargando',
      child: FadeTransition(
        opacity: Tween(begin: 0.9, end: 0.4).animate(_c),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < 4; i++) ...[const SizedBox(height: 24), linea(0.55, 18), linea(0.95, 12), linea(0.8, 12)],
          ],
        ),
      ),
    );
  }
}
