import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'movimiento.dart';
import 'main.dart' show Inicio, bronce, departamento, dorado, tinta;

/// Texto secundario sobre fondo oscuro.
const claro = Color(0xFFD9D3CA);

/// Todo el sitio va alineado a este ancho.
class Ancho extends StatelessWidget {
  const Ancho({super.key, required this.child, this.lectura = false});
  final Widget child;

  /// Las listas de texto no pasan de un largo de línea cómodo.
  final bool lectura;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      constraints: const BoxConstraints(maxWidth: 1152),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      width: double.infinity,
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: lectura ? 860 : double.infinity),
        child: child,
      ),
    ),
  );
}

/// La dirección del navegador (#/leyes, #/sentencias…) y la sección visible van siempre a la par.
class Rutas extends RouterDelegate<Uri> with ChangeNotifier, PopNavigatorRouterDelegateMixin<Uri> {
  @override
  final navigatorKey = GlobalKey<NavigatorState>();
  Uri _uri = Uri(path: '/');

  @override
  Uri get currentConfiguration => _uri;

  @override
  Future<void> setNewRoutePath(Uri configuration) async => abrir(configuration.path);

  void abrir(String ruta) {
    if (ruta == _uri.path) return;
    _uri = Uri(path: ruta);
    notifyListeners();
  }

  @override
  Widget build(BuildContext context) => Navigator(
    key: navigatorKey,
    pages: [
      MaterialPage(
        child: Inicio(ruta: _uri.path, alNavegar: abrir),
      ),
    ],
    onDidRemovePage: (_) {},
  );
}

class LectorDeRutas extends RouteInformationParser<Uri> {
  const LectorDeRutas();
  @override
  Future<Uri> parseRouteInformation(RouteInformation routeInformation) async => routeInformation.uri;
  @override
  RouteInformation restoreRouteInformation(Uri configuration) => RouteInformation(uri: configuration);
}

/// Barra fija de arriba: el nombre y el menú; en pantallas estrechas, un botón que lo abre.
class Barra<T> extends StatelessWidget {
  const Barra({super.key, required this.secciones, required this.actual, required this.inicio, required this.alAbrir});
  final List<(T, String)> secciones;
  final T actual, inicio;
  final void Function(T) alAbrir;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, ancho = MediaQuery.sizeOf(context).width >= 1100;
    return Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: const Color(0x663B2A10),
      child: Ancho(
        child: SizedBox(
          height: ancho ? 76 : 64,
          child: Row(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: ancho ? 230 : MediaQuery.sizeOf(context).width - 96),
                child: InkWell(
                  onTap: () => alAbrir(inicio),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 230),
                    child: Text(
                      departamento,
                      style: t.titleSmall?.copyWith(color: tinta, fontWeight: FontWeight.w700, height: 1.25),
                    ),
                  ),
                ),
              ),
              if (!ancho) const Spacer(),
              if (ancho)
                // Con letra ampliada el menú se encoge en vez de salirse.
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(
                      key: const Key('secciones'),
                      children: [
                        for (final (v, nombre) in secciones)
                          InkWell(
                            onTap: () => alAbrir(v),
                            child: AnimatedContainer(
                              duration: quieto(context) ? Duration.zero : const Duration(milliseconds: 220),
                              curve: Curves.easeOut,
                              height: 76,
                              padding: const EdgeInsets.symmetric(horizontal: 11),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                border: Border(
                                  top: const BorderSide(color: Colors.transparent, width: 4),
                                  bottom: BorderSide(color: v == actual ? dorado : dorado.withValues(alpha: 0), width: 4),
                                ),
                              ),
                              child: Text(
                                nombre,
                                style: t.bodyMedium?.copyWith(
                                  color: v == actual ? bronce : tinta,
                                  fontWeight: v == actual ? FontWeight.w700 : FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                )
              else
                IconButton(
                  onPressed: () => Scaffold.of(context).openEndDrawer(),
                  tooltip: 'Menú',
                  color: tinta,
                  iconSize: 28,
                  icon: const Icon(Icons.menu),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// El mismo menú, desplegado en el celular.
class MenuLateral<T> extends StatelessWidget {
  const MenuLateral({super.key, required this.secciones, required this.actual, required this.alAbrir});
  final List<(T, String)> secciones;
  final T actual;
  final void Function(T) alAbrir;

  @override
  Widget build(BuildContext context) => Drawer(
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(),
    child: SafeArea(
      child: ListView(
        key: const Key('secciones'),
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                tooltip: 'Cerrar el menú',
                icon: const Icon(Icons.close),
              ),
            ),
          ),
          for (final (v, nombre) in secciones)
            ListTile(
              title: Text(nombre),
              titleTextStyle: Theme.of(context).textTheme.titleMedium?.copyWith(color: tinta, fontWeight: FontWeight.w600),
              selected: v == actual,
              selectedTileColor: Theme.of(context).colorScheme.surfaceContainer,
              onTap: () {
                Navigator.pop(context);
                alAbrir(v);
              },
            ),
        ],
      ),
    ),
  );
}

const _fuentes = [
  ('Poder Judicial', 'https://poderjudicial.gob.do/'),
  ('Tribunal Constitucional', 'https://www.tribunalconstitucional.gob.do/'),
  ('Juristeca', 'https://juristeca.edu.do/'),
  ('Decretos de la Presidencia', 'https://presidencia.gob.do/decretos'),
  ('Consultoría Jurídica', 'https://www.consultoria.gov.do/consultas?tab=legislacion'),
  ('Policía Nacional', 'https://www.policianacional.gob.do/'),
];

/// Pie de todas las páginas: secciones, fuentes oficiales y aviso legal.
class Pie<T> extends StatelessWidget {
  const Pie({super.key, required this.secciones, required this.alAbrir});
  final List<(T, String)> secciones;
  final void Function(T) alAbrir;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, ancho = MediaQuery.sizeOf(context).width >= 800;
    Widget grupo(String titulo, List<(String, VoidCallback)> enlaces) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titulo,
          style: t.titleSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        for (final (nombre, abrir) in enlaces)
          InkWell(
            onTap: abrir,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Text(nombre, style: t.bodyMedium?.copyWith(color: claro)),
            ),
          ),
      ],
    );
    final aviso = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Monitor judicial RD',
          style: t.titleMedium?.copyWith(color: dorado, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        for (final x in const [
          'Recopilación automática. No es un sitio oficial del Poder Judicial, del Tribunal Constitucional ni de la Policía Nacional.',
          'Lee siempre el documento completo antes de citarlo y confirma si la norma sigue vigente. Los nombres aparecen como los '
              'publicó cada tribunal.',
          'Los titulares y las fotos pertenecen a cada medio. Una noticia sobre un arresto o una acusación no prueba culpabilidad.',
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(x, style: t.bodyMedium?.copyWith(color: claro, height: 1.45)),
          ),
      ],
    );
    final secc = grupo('Secciones', [for (final (v, n) in secciones) (n, () => alAbrir(v))]);
    final fuentes = grupo('Fuentes oficiales', [
      for (final (n, u) in _fuentes) (n, () => launchUrl(Uri.parse(u), webOnlyWindowName: '_blank')),
    ]);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 56),
      padding: const EdgeInsets.symmetric(vertical: 40),
      decoration: const BoxDecoration(
        color: tinta,
        border: Border(top: BorderSide(color: dorado, width: 5)),
      ),
      child: Ancho(
        child: ancho
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: aviso),
                  const SizedBox(width: 64),
                  Expanded(flex: 2, child: secc),
                  const SizedBox(width: 24),
                  Expanded(flex: 3, child: fuentes),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  aviso,
                  const SizedBox(height: 20),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: secc),
                      const SizedBox(width: 16),
                      Expanded(child: fuentes),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}
