import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

class WorldView extends StatefulWidget {
  final Map<String, Map<String, dynamic>> agents;

  /// Tamaño real del mundo (del backend)
  final int worldW;
  final int worldH;

  final String? selectedId;
  final void Function(String id)? onSelect;

  const WorldView({
    super.key,
    required this.agents,
    required this.worldW,
    required this.worldH,
    this.selectedId,
    this.onSelect,
  });

  @override
  State<WorldView> createState() => _WorldViewState();
}

class _WorldViewState extends State<WorldView> {
  final TransformationController _tc = TransformationController();

  int _asInt(dynamic v, int fallback) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return fallback;
  }

  bool _asBool(dynamic v) => v == true;

  int _clamp(int v, int min, int max) {
    if (max < min) return min;
    return v < min ? min : (v > max ? max : v);
  }

  void _resetView() {
    _tc.value = Matrix4.identity();
  }

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = math.max(1, widget.worldW);
    final h = math.max(1, widget.worldH);

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.55),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final hasFiniteW = constraints.maxWidth.isFinite && constraints.maxWidth > 0;
            final hasFiniteH = constraints.maxHeight.isFinite && constraints.maxHeight > 0;

            final pad = 10.0;
            final usableW = hasFiniteW ? math.max(50.0, constraints.maxWidth - pad * 2) : 600.0;
            final usableH = hasFiniteH ? math.max(50.0, constraints.maxHeight - pad * 2) : 600.0;

            // ✅ cell calculada para que SIEMPRE quepa TODO el mapa sin zoom inicial
            final cell = math.max(10.0, math.min(usableW / w, usableH / h));

            final mapW = w * cell;
            final mapH = h * cell;

            final child = SizedBox(
              width: mapW,
              height: mapH,
              child: Stack(
                children: [
                  CustomPaint(
                    size: Size(mapW, mapH),
                    painter: _GridPainter(worldW: w, worldH: h, cell: cell),
                  ),

                  // agents
                  ...widget.agents.entries.map((e) {
                    final id = e.key;
                    final a = e.value;

                    // ultra-safe clamp (por si llega basura)
                    final x = _clamp(_asInt(a['x'], 0), 0, w - 1);
                    final y = _clamp(_asInt(a['y'], 0), 0, h - 1);

                    final auto = _asBool(a['auto']);
                    final alive = _asBool(a['alive']);

                    // eje Y: 0 abajo
                    final left = x * cell;
                    final top = (h - 1 - y) * cell;

                    final isSel = widget.selectedId == id;

                    return AnimatedPositioned(
                      key: ValueKey('agent-$id'),
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      left: left,
                      top: top,
                      width: cell,
                      height: cell,
                      child: _AgentToken(
                        id: id,
                        auto: auto,
                        alive: alive,
                        selected: isSel,
                        onTap: () => widget.onSelect?.call(id),
                      ),
                    );
                  }),
                ],
              ),
            );

            return Stack(
              children: [
                Padding(
                  padding: EdgeInsets.all(pad),
                  child: InteractiveViewer(
                    transformationController: _tc,
                    // ✅ Al inicio el mapa ya cabe completo.
                    // minScale permite alejar un poquito si quieres.
                    minScale: 0.8,
                    maxScale: 6.0,

                    // ✅ Cuando el mapa cabe completo no hay pan; al hacer zoom sí.
                    boundaryMargin: EdgeInsets.zero,
                    clipBehavior: Clip.hardEdge,

                    child: child,
                  ),
                ),

                // ✅ Minimap SOLO si estás “zoomeado” o no ves todo el mapa
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: AnimatedBuilder(
                    animation: _tc,
                    builder: (context, _) {
                      final m = _tc.value;
                      final scale = m.getMaxScaleOnAxis();
                      final tx = m.storage[12];
                      final ty = m.storage[13];

                      // visibleRect en coords del child
                      // (0,0) .. (viewportW, viewportH) -> inversa
                      final vpW = usableW;
                      final vpH = usableH;
                      final inv = Matrix4.inverted(m);

                      final tl = MatrixUtils.transformPoint(inv, const Offset(0, 0));
                      final br = MatrixUtils.transformPoint(inv, Offset(vpW, vpH));
                      final vis = Rect.fromPoints(tl, br);

                      final childRect = Rect.fromLTWH(0, 0, mapW, mapH);

                      final seesAll = vis.left <= 0 &&
                          vis.top <= 0 &&
                          vis.right >= childRect.right &&
                          vis.bottom >= childRect.bottom;

                      final moved = tx.abs() > 0.5 || ty.abs() > 0.5;
                      final show = !seesAll || scale > 1.02 || moved;

                      if (!show) return const SizedBox.shrink();

                      return _MiniMap(
                        worldW: w,
                        worldH: h,
                        agents: widget.agents,
                        visibleRect: vis.intersect(childRect),
                        childSize: Size(mapW, mapH),
                      );
                    },
                  ),
                ),

                // botón reset view
                Positioned(
                  right: 10,
                  top: 10,
                  child: Material(
                    color: Colors.black.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _resetView,
                      child: const Padding(
                        padding: EdgeInsets.all(10),
                        child: Icon(Icons.center_focus_strong, size: 18),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  final int worldW;
  final int worldH;
  final double cell;

  _GridPainter({required this.worldW, required this.worldH, required this.cell});

  @override
  void paint(Canvas canvas, Size size) {
    final minor = Paint()
      ..color = Colors.black.withOpacity(0.06)
      ..strokeWidth = 1;

    final major = Paint()
      ..color = Colors.black.withOpacity(0.12)
      ..strokeWidth = 1.5;

    // vertical
    for (int i = 0; i <= worldW; i++) {
      final x = i * cell;
      final p = (i % 5 == 0) ? major : minor;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }

    // horizontal
    for (int j = 0; j <= worldH; j++) {
      final y = j * cell;
      final p = (j % 5 == 0) ? major : minor;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }

    // border
    final border = Paint()
      ..color = Colors.black.withOpacity(0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRect(Offset.zero & size, border);
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) {
    return oldDelegate.worldW != worldW || oldDelegate.worldH != worldH || oldDelegate.cell != cell;
  }
}

class _AgentToken extends StatefulWidget {
  final String id;
  final bool auto;
  final bool alive;
  final bool selected;
  final VoidCallback? onTap;

  const _AgentToken({
    required this.id,
    required this.auto,
    required this.alive,
    required this.selected,
    this.onTap,
  });

  @override
  State<_AgentToken> createState() => _AgentTokenState();
}

class _AgentTokenState extends State<_AgentToken> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  @override
  void didUpdateWidget(covariant _AgentToken oldWidget) {
    super.didUpdateWidget(oldWidget);
    _pulse.forward(from: 0);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.alive
        ? (widget.auto ? Colors.teal : Colors.deepPurple)
        : Colors.grey;

    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 160),
        scale: widget.selected ? 1.12 : 1.0,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          opacity: widget.alive ? 1.0 : 0.45,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1.0)
                .chain(CurveTween(curve: Curves.easeOut))
                .animate(_pulse),
            child: Container(
              decoration: BoxDecoration(
                color: base.withOpacity(0.85),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: widget.selected ? Colors.amber : Colors.white.withOpacity(0.25),
                  width: widget.selected ? 2.2 : 1,
                ),
                boxShadow: [
                  BoxShadow(
                    blurRadius: widget.selected ? 18 : 10,
                    spreadRadius: 0,
                    color: base.withOpacity(widget.selected ? 0.35 : 0.18),
                  )
                ],
              ),
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    widget.id,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniMap extends StatelessWidget {
  final int worldW;
  final int worldH;
  final Map<String, Map<String, dynamic>> agents;

  /// visibleRect en coords del child (px)
  final Rect visibleRect;

  /// tamaño del child completo (px)
  final Size childSize;

  const _MiniMap({
    required this.worldW,
    required this.worldH,
    required this.agents,
    required this.visibleRect,
    required this.childSize,
  });

  int _asInt(dynamic v, int fallback) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return fallback;
  }

  bool _asBool(dynamic v) => v == true;

  @override
  Widget build(BuildContext context) {
    final miniW = 150.0;
    final miniH = 150.0 * (worldH / worldW);

    return Container(
      width: miniW,
      height: miniH,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.75),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black.withOpacity(0.12)),
        boxShadow: [
          BoxShadow(
            blurRadius: 14,
            color: Colors.black.withOpacity(0.12),
          ),
        ],
      ),
      padding: const EdgeInsets.all(8),
      child: CustomPaint(
        painter: _MiniMapPainter(
          worldW: worldW,
          worldH: worldH,
          agents: agents,
          visibleRect: visibleRect,
          childSize: childSize,
          asInt: _asInt,
          asBool: _asBool,
        ),
      ),
    );
  }
}

class _MiniMapPainter extends CustomPainter {
  final int worldW;
  final int worldH;
  final Map<String, Map<String, dynamic>> agents;
  final Rect visibleRect;
  final Size childSize;

  final int Function(dynamic, int) asInt;
  final bool Function(dynamic) asBool;

  _MiniMapPainter({
    required this.worldW,
    required this.worldH,
    required this.agents,
    required this.visibleRect,
    required this.childSize,
    required this.asInt,
    required this.asBool,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // normaliza visibleRect al minimap
    final sx = size.width / childSize.width;
    final sy = size.height / childSize.height;

    final rect = Rect.fromLTRB(
      visibleRect.left * sx,
      visibleRect.top * sy,
      visibleRect.right * sx,
      visibleRect.bottom * sy,
    );

    // background
    final bg = Paint()..color = Colors.black.withOpacity(0.03);
    canvas.drawRect(Offset.zero & size, bg);

    // agent dots
    for (final e in agents.entries) {
      final a = e.value;
      final alive = asBool(a['alive']);
      final auto = asBool(a['auto']);

      if (!alive) continue;

      final x = asInt(a['x'], 0).clamp(0, worldW - 1);
      final y = asInt(a['y'], 0).clamp(0, worldH - 1);

      // coords en el child (px)
      final px = ((x + 0.5) / worldW) * childSize.width;
      final py = ((worldH - 1 - y + 0.5) / worldH) * childSize.height;

      // map to minimap
      final dx = px * sx;
      final dy = py * sy;

      final p = Paint()
        ..color = (auto ? Colors.teal : Colors.deepPurple).withOpacity(0.9);
      canvas.drawCircle(Offset(dx, dy), 3.0, p);
    }

    // viewport rect
    final vp = Paint()
      ..color = Colors.amber.withOpacity(0.18)
      ..style = PaintingStyle.fill;
    canvas.drawRect(rect, vp);

    final stroke = Paint()
      ..color = Colors.amber.withOpacity(0.95)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawRect(rect, stroke);

    // border
    final border = Paint()
      ..color = Colors.black.withOpacity(0.10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawRect(Offset.zero & size, border);
  }

  @override
  bool shouldRepaint(covariant _MiniMapPainter oldDelegate) {
    return oldDelegate.worldW != worldW ||
        oldDelegate.worldH != worldH ||
        oldDelegate.visibleRect != visibleRect ||
        oldDelegate.childSize != childSize ||
        oldDelegate.agents.length != agents.length;
  }
}
