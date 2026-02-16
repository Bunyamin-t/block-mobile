import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import 'game_logic.dart';

// ─── Colors ──────────────────────────────────────────────────────────────────

const _bgColor = Color(0xFF0F172A);
const _gridBgColor = Color(0xFF1E293B);
const _emptyCellColor = Color(0xFF253349);

const _blockBase = [
  Color(0xFF3B82F6), // Electric Blue
  Color(0xFFF97316), // Vivid Orange
  Color(0xFFEC4899), // Magenta
  Color(0xFF84CC16), // Lime Green
  Color(0xFFA855F7), // Bright Purple
];
const _blockLight = [
  Color(0xFF60A5FA),
  Color(0xFFFB923C),
  Color(0xFFF472B6),
  Color(0xFFA3E635),
  Color(0xFFC084FC),
];
const _blockDark = [
  Color(0xFF2563EB),
  Color(0xFFEA580C),
  Color(0xFFDB2777),
  Color(0xFF65A30D),
  Color(0xFF9333EA),
];

// ─── Entry Point ─────────────────────────────────────────────────────────────

void main() {
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: GameWidget<BlockPuzzleGame>.controlled(
          gameFactory: BlockPuzzleGame.new,
          overlayBuilderMap: {
            'GameOver': (context, game) => _GameOverOverlay(game: game),
          },
        ),
      ),
    ),
  );
}

// ─── Game Over Overlay ───────────────────────────────────────────────────────

class _GameOverOverlay extends StatelessWidget {
  final BlockPuzzleGame game;
  const _GameOverOverlay({required this.game});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 40),
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 32),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFF334155)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 30,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'GAME OVER',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              '${game.grid.score}',
              style: const TextStyle(
                fontSize: 48,
                fontWeight: FontWeight.w900,
                color: Color(0xFF3B82F6),
              ),
            ),
            const Text(
              'SCORE',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF64748B),
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Best: ${game.grid.bestScore}',
              style: const TextStyle(fontSize: 16, color: Color(0xFF94A3B8)),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  game.overlays.remove('GameOver');
                  game.resetGame();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF3B82F6),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'PLAY AGAIN',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Particle ────────────────────────────────────────────────────────────────

class _Particle {
  double x, y, vx, vy, life, maxLife, sz;
  Color color;

  _Particle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.life,
    required this.sz,
    required this.color,
  }) : maxLife = life;
}

// ─── Game Phase ──────────────────────────────────────────────────────────────

enum _Phase { idle, squishing, clearing }

// ─── Block Puzzle Game ───────────────────────────────────────────────────────

class BlockPuzzleGame extends FlameGame with PanDetector {
  late GridModel grid;
  final _rng = Random();

  // Layout
  double cellSize = 0;
  Offset gridOrigin = Offset.zero;
  Offset trayOrigin = Offset.zero;
  double traySlotSize = 0;
  double _trayGap = 12;

  // Phase
  _Phase _phase = _Phase.idle;

  // Squish animation
  double _squishTimer = 0;
  static const _squishDur = 0.3;
  List<(int, int)> _squishCells = [];

  // Clear animation
  double _clearTimer = 0;
  static const _clearDur = 0.5;
  Map<(int, int), int> _clearCells = {};
  ClearInfo? _pendingClear;

  // Particles
  final List<_Particle> _particles = [];

  // Drag state
  int? _dragIdx;
  Offset? _dragPos;
  (int, int)? _hoverPos;

  // ── Lifecycle ─────────────────────────────────────────────────────────

  @override
  Future<void> onLoad() async {
    grid = GridModel();
    await grid.loadBestScore();
    grid.startNewGame();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _computeLayout();
  }

  void _computeLayout() {
    final w = size.x;
    final h = size.y;
    final topBar = h * 0.10;
    final pad = w * 0.04;

    final maxW = w - pad * 2;
    final maxH = (h - topBar) * 0.58;
    cellSize = min(maxW, maxH) / GridModel.gridSize;
    final gridTotal = cellSize * GridModel.gridSize;

    gridOrigin = Offset(
      (w - gridTotal) / 2,
      topBar + ((h - topBar) * 0.55 - gridTotal) / 2 + h * 0.02,
    );

    traySlotSize = min(cellSize * 2.2, (w - 4 * 16) / 3);
    _trayGap = (w - traySlotSize * 3) / 4;
    _trayGap = _trayGap.clamp(8, 24);
    final trayTotalW = traySlotSize * 3 + _trayGap * 2;
    trayOrigin = Offset(
      (w - trayTotalW) / 2,
      gridOrigin.dy + gridTotal + h * 0.035,
    );
  }

  void resetGame() {
    grid.startNewGame();
    _phase = _Phase.idle;
    _dragIdx = null;
    _dragPos = null;
    _hoverPos = null;
    _squishCells = [];
    _clearCells = {};
    _pendingClear = null;
    _particles.clear();
  }

  // ── Update ────────────────────────────────────────────────────────────

  @override
  void update(double dt) {
    super.update(dt);

    // Particles
    for (var i = _particles.length - 1; i >= 0; i--) {
      final p = _particles[i];
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.vy += 400 * dt; // gravity
      p.life -= dt;
      if (p.life <= 0) _particles.removeAt(i);
    }

    switch (_phase) {
      case _Phase.idle:
        break;
      case _Phase.squishing:
        _squishTimer += dt;
        if (_squishTimer >= _squishDur) {
          _squishCells = [];
          if (_pendingClear != null) {
            _startClear();
          } else {
            _finalize();
          }
        }
      case _Phase.clearing:
        _clearTimer += dt;
        if (_clearTimer >= _clearDur) {
          grid.commitClear(_clearCells.keys.toSet());
          _clearCells = {};
          _finalize();
        }
    }
  }

  void _startClear() {
    _phase = _Phase.clearing;
    _clearTimer = 0;
    _clearCells = Map.of(_pendingClear!.cellColors);
    _pendingClear = null;
    _spawnParticles();
  }

  void _spawnParticles() {
    for (final entry in _clearCells.entries) {
      final (r, c) = entry.key;
      final ci = entry.value;
      final cx = gridOrigin.dx + c * cellSize + cellSize / 2;
      final cy = gridOrigin.dy + r * cellSize + cellSize / 2;
      for (var i = 0; i < 6; i++) {
        final angle = _rng.nextDouble() * 2 * pi;
        final speed = 100 + _rng.nextDouble() * 220;
        _particles.add(_Particle(
          x: cx,
          y: cy,
          vx: cos(angle) * speed,
          vy: sin(angle) * speed - 100,
          life: 0.35 + _rng.nextDouble() * 0.4,
          sz: 3 + _rng.nextDouble() * 5,
          color: _blockBase[ci],
        ));
      }
    }
  }

  void _finalize() {
    _phase = _Phase.idle;
    if (grid.finalizeTurn()) {
      grid.saveBestScore();
      overlays.add('GameOver');
    }
  }

  // Bounce curve: 1.3 → 0.95 → 1.02 → 1.0
  double _bounce(double t) {
    if (t < 0.4) return 1.3 - 0.35 * (t / 0.4);
    if (t < 0.7) return 0.95 + 0.07 * ((t - 0.4) / 0.3);
    return 1.02 - 0.02 * ((t - 0.7) / 0.3);
  }

  // ── Render ────────────────────────────────────────────────────────────

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.x, size.y),
      Paint()..color = _bgColor,
    );

    _drawScore(canvas);
    _drawGrid(canvas);
    _drawBlocks(canvas);
    _drawClearAnim(canvas);
    _drawGhost(canvas);
    _drawTray(canvas);
    _drawDragged(canvas);
    _drawParticles(canvas);
  }

  // ── Score ─────────────────────────────────────────────────────────────

  void _drawScore(Canvas canvas) {
    final y = size.y * 0.035;
    _text(canvas, 'SCORE', size.x / 2, y, 11,
        const Color(0xFF64748B), FontWeight.w600, TextAlign.center);
    _text(canvas, '${grid.score}', size.x / 2, y + 14, 30,
        Colors.white, FontWeight.w800, TextAlign.center);
    _text(canvas, 'BEST  ${grid.bestScore}', size.x / 2, y + 50, 11,
        const Color(0xFF475569), FontWeight.w500, TextAlign.center);
  }

  void _text(Canvas c, String s, double x, double y, double fs,
      Color col, FontWeight fw, TextAlign align) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: fs, fontWeight: fw, color: col,
          letterSpacing: fs > 20 ? -1 : 0.8,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    final dx = switch (align) {
      TextAlign.center => x - tp.width / 2,
      TextAlign.right => x - tp.width,
      _ => x,
    };
    tp.paint(c, Offset(dx, y));
  }

  // ── Grid ──────────────────────────────────────────────────────────────

  void _drawGrid(Canvas canvas) {
    final gt = cellSize * GridModel.gridSize;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(gridOrigin.dx, gridOrigin.dy, gt, gt),
        const Radius.circular(12),
      ),
      Paint()..color = _gridBgColor,
    );
    for (var r = 0; r < GridModel.gridSize; r++) {
      for (var c = 0; c < GridModel.gridSize; c++) {
        final rect = Rect.fromLTWH(
          gridOrigin.dx + c * cellSize + 1.5,
          gridOrigin.dy + r * cellSize + 1.5,
          cellSize - 3,
          cellSize - 3,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(cellSize * 0.14)),
          Paint()..color = _emptyCellColor,
        );
      }
    }
  }

  // ── Block Rendering ───────────────────────────────────────────────────

  void _drawBlock(Canvas canvas, double x, double y, double s, int ci,
      {double scale = 1.0, double opacity = 1.0}) {
    final sz = s * scale;
    final ox = x + (s - sz) / 2;
    final oy = y + (s - sz) / 2;
    final m = sz * 0.06;
    final r = sz * 0.2;
    final block = Rect.fromLTWH(ox + m, oy + m, sz - m * 2, sz - m * 2);
    final rr = Radius.circular(r);

    // Drop shadow
    canvas.drawRRect(
      RRect.fromRectAndRadius(block.translate(0, sz * 0.05), rr),
      Paint()..color = Colors.black.withValues(alpha: 0.35 * opacity),
    );
    // Bottom face (darker)
    canvas.drawRRect(
      RRect.fromRectAndRadius(block, rr),
      Paint()..color = _blockDark[ci].withValues(alpha: opacity),
    );
    // Main face
    final face = Rect.fromLTWH(block.left, block.top, block.width, block.height - sz * 0.07);
    canvas.drawRRect(
      RRect.fromRectAndRadius(face, rr),
      Paint()..color = _blockBase[ci].withValues(alpha: opacity),
    );
    // Top shine
    final shine = Rect.fromLTWH(
      face.left + m * 2, face.top + m,
      face.width - m * 4, face.height * 0.38,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(shine, Radius.circular(r * 0.7)),
      Paint()..color = _blockLight[ci].withValues(alpha: opacity * 0.45),
    );
  }

  // ── Placed Blocks ─────────────────────────────────────────────────────

  void _drawBlocks(Canvas canvas) {
    for (var r = 0; r < GridModel.gridSize; r++) {
      for (var c = 0; c < GridModel.gridSize; c++) {
        final ci = grid.cells[r][c];
        if (ci == null) continue;
        if (_clearCells.containsKey((r, c))) continue;

        final bx = gridOrigin.dx + c * cellSize;
        final by = gridOrigin.dy + r * cellSize;
        double scale = 1.0;
        if (_phase == _Phase.squishing && _squishCells.contains((r, c))) {
          scale = _bounce(_squishTimer / _squishDur);
        }
        _drawBlock(canvas, bx, by, cellSize, ci, scale: scale);
      }
    }
  }

  // ── Clear Animation ───────────────────────────────────────────────────

  void _drawClearAnim(Canvas canvas) {
    if (_phase != _Phase.clearing || _clearCells.isEmpty) return;
    final t = _clearTimer / _clearDur;
    final scale = 1.0 - t;
    final op = 1.0 - t;

    for (final entry in _clearCells.entries) {
      final (r, c) = entry.key;
      final ci = entry.value;
      final bx = gridOrigin.dx + c * cellSize;
      final by = gridOrigin.dy + r * cellSize;

      // White flash at start
      if (t < 0.15) {
        final flash = (1.0 - t / 0.15) * 0.6;
        final rect = Rect.fromLTWH(bx + 1.5, by + 1.5, cellSize - 3, cellSize - 3);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(cellSize * 0.14)),
          Paint()..color = Colors.white.withValues(alpha: flash),
        );
      }
      _drawBlock(canvas, bx, by, cellSize, ci, scale: scale, opacity: op);
    }
  }

  // ── Ghost Preview ─────────────────────────────────────────────────────

  void _drawGhost(Canvas canvas) {
    if (_dragIdx == null || _hoverPos == null) return;
    final piece = grid.trayPieces[_dragIdx!];
    if (piece == null) return;
    final (gr, gc) = _hoverPos!;
    if (!grid.canPlaceAt(piece, gr, gc)) return;

    for (final (dr, dc) in piece.cells) {
      final bx = gridOrigin.dx + (gc + dc) * cellSize;
      final by = gridOrigin.dy + (gr + dr) * cellSize;
      _drawBlock(canvas, bx, by, cellSize, piece.colorIndex, opacity: 0.35);
    }
  }

  // ── Tray ──────────────────────────────────────────────────────────────

  void _drawTray(Canvas canvas) {
    for (var i = 0; i < 3; i++) {
      if (_dragIdx == i) continue;
      final sx = trayOrigin.dx + i * (traySlotSize + _trayGap);
      final sy = trayOrigin.dy;

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(sx, sy, traySlotSize, traySlotSize),
          const Radius.circular(14),
        ),
        Paint()..color = _gridBgColor,
      );

      final piece = grid.trayPieces[i];
      if (piece == null) continue;

      final maxDim = max(piece.cols, piece.rows);
      final bs = traySlotSize * 0.75 / max(maxDim, 2);
      final pw = piece.cols * bs;
      final ph = piece.rows * bs;
      final px = sx + (traySlotSize - pw) / 2;
      final py = sy + (traySlotSize - ph) / 2;

      for (final (dr, dc) in piece.cells) {
        _drawBlock(canvas, px + dc * bs, py + dr * bs, bs, piece.colorIndex);
      }
    }
  }

  // ── Dragged Piece ─────────────────────────────────────────────────────

  void _drawDragged(Canvas canvas) {
    if (_dragIdx == null || _dragPos == null) return;
    final piece = grid.trayPieces[_dragIdx!];
    if (piece == null) return;

    final pw = piece.cols * cellSize;
    final ph = piece.rows * cellSize;
    final px = _dragPos!.dx - pw / 2;
    final py = _dragPos!.dy - ph / 2 - cellSize;

    for (final (dr, dc) in piece.cells) {
      _drawBlock(canvas, px + dc * cellSize, py + dr * cellSize,
          cellSize, piece.colorIndex, opacity: 0.9);
    }
  }

  // ── Particles ─────────────────────────────────────────────────────────

  void _drawParticles(Canvas canvas) {
    for (final p in _particles) {
      final t = (p.life / p.maxLife).clamp(0.0, 1.0);
      final s = p.sz * t;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(p.x, p.y), width: s, height: s),
          Radius.circular(s * 0.3),
        ),
        Paint()..color = p.color.withValues(alpha: t),
      );
    }
  }

  // ── Input ─────────────────────────────────────────────────────────────

  @override
  void onPanStart(DragStartInfo info) {
    if (_phase != _Phase.idle) return;
    final pos = info.eventPosition.global;
    for (var i = 0; i < 3; i++) {
      if (grid.trayPieces[i] == null) continue;
      final sx = trayOrigin.dx + i * (traySlotSize + _trayGap);
      final sy = trayOrigin.dy;
      if (Rect.fromLTWH(sx, sy, traySlotSize, traySlotSize)
          .contains(Offset(pos.x, pos.y))) {
        _dragIdx = i;
        _dragPos = Offset(pos.x, pos.y);
        return;
      }
    }
  }

  @override
  void onPanUpdate(DragUpdateInfo info) {
    if (_dragIdx == null) return;
    final pos = info.eventPosition.global;
    _dragPos = Offset(pos.x, pos.y);
    final piece = grid.trayPieces[_dragIdx!];
    if (piece == null) return;

    final pw = piece.cols * cellSize;
    final ph = piece.rows * cellSize;
    final ax = pos.x - pw / 2;
    final ay = pos.y - ph / 2 - cellSize;
    final col = ((ax - gridOrigin.dx) / cellSize).round();
    final row = ((ay - gridOrigin.dy) / cellSize).round();

    if (grid.canPlaceAt(piece, row, col)) {
      _hoverPos = (row, col);
    } else {
      _hoverPos = null;
    }
  }

  @override
  void onPanEnd(DragEndInfo info) {
    if (_dragIdx != null && _hoverPos != null) {
      final (r, c) = _hoverPos!;
      final result = grid.placePiece(_dragIdx!, r, c);
      if (result.success) {
        _squishCells = result.placedCells;
        _squishTimer = 0;
        _pendingClear = result.clearInfo;
        _phase = _Phase.squishing;
      }
    }
    _dragIdx = null;
    _dragPos = null;
    _hoverPos = null;
  }
}
