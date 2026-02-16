import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';

// ─── Piece Shape ─────────────────────────────────────────────────────────────

class PieceShape {
  final List<(int, int)> cells; // (row, col) offsets from top-left
  final int colorIndex;

  const PieceShape({required this.cells, required this.colorIndex});

  int get rows => cells.fold(0, (m, c) => max(m, c.$1)) + 1;
  int get cols => cells.fold(0, (m, c) => max(m, c.$2)) + 1;
}

// ─── Piece Templates ─────────────────────────────────────────────────────────

const _pieceTemplates = <List<(int, int)>>[
  // 1-cell
  [(0, 0)],
  // 2-cell
  [(0, 0), (0, 1)],
  [(0, 0), (1, 0)],
  // 3-cell lines
  [(0, 0), (0, 1), (0, 2)],
  [(0, 0), (1, 0), (2, 0)],
  // 3-cell L-shapes (4 rotations)
  [(0, 0), (1, 0), (1, 1)],
  [(0, 0), (0, 1), (1, 0)],
  [(0, 0), (0, 1), (1, 1)],
  [(0, 1), (1, 0), (1, 1)],
  // 4-cell lines
  [(0, 0), (0, 1), (0, 2), (0, 3)],
  [(0, 0), (1, 0), (2, 0), (3, 0)],
  // 4-cell square
  [(0, 0), (0, 1), (1, 0), (1, 1)],
  // 4-cell T (4 rotations)
  [(0, 0), (0, 1), (0, 2), (1, 1)],
  [(0, 0), (1, 0), (1, 1), (2, 0)],
  [(1, 0), (1, 1), (1, 2), (0, 1)],
  [(0, 1), (1, 0), (1, 1), (2, 1)],
  // 4-cell S/Z
  [(0, 0), (0, 1), (1, 1), (1, 2)],
  [(0, 1), (0, 2), (1, 0), (1, 1)],
  // 4-cell L/J (4 rotations each)
  [(0, 0), (1, 0), (2, 0), (2, 1)],
  [(0, 0), (0, 1), (0, 2), (1, 0)],
  [(0, 0), (0, 1), (1, 1), (2, 1)],
  [(1, 0), (1, 1), (1, 2), (0, 2)],
  // 5-cell lines
  [(0, 0), (0, 1), (0, 2), (0, 3), (0, 4)],
  [(0, 0), (1, 0), (2, 0), (3, 0), (4, 0)],
  // 3x3 square
  [(0, 0), (0, 1), (0, 2), (1, 0), (1, 1), (1, 2), (2, 0), (2, 1), (2, 2)],
];

PieceShape generateRandomPiece(Random rng) {
  final template = _pieceTemplates[rng.nextInt(_pieceTemplates.length)];
  return PieceShape(cells: template, colorIndex: rng.nextInt(5));
}

// ─── Clear Info ──────────────────────────────────────────────────────────────

class ClearInfo {
  final Map<(int, int), int> cellColors; // position → colorIndex
  final int lineCount;
  final int scoreGained;

  const ClearInfo({
    required this.cellColors,
    required this.lineCount,
    required this.scoreGained,
  });
}

// ─── Placement Result ────────────────────────────────────────────────────────

class PlacementResult {
  final bool success;
  final List<(int, int)> placedCells;
  final ClearInfo? clearInfo;

  const PlacementResult({
    required this.success,
    this.placedCells = const [],
    this.clearInfo,
  });
}

// ─── Grid Model ──────────────────────────────────────────────────────────────

class GridModel {
  static const int gridSize = 8;

  final List<List<int?>> cells; // null = empty, int = colorIndex (0-4)
  final List<PieceShape?> trayPieces;
  int score;
  int bestScore;
  final Random _rng;

  GridModel({Random? rng})
    : cells = List.generate(gridSize, (_) => List.filled(gridSize, null)),
      trayPieces = List.filled(3, null),
      score = 0,
      bestScore = 0,
      _rng = rng ?? Random();

  void startNewGame() {
    for (var r = 0; r < gridSize; r++) {
      for (var c = 0; c < gridSize; c++) {
        cells[r][c] = null;
      }
    }
    score = 0;
    _refillTray();
  }

  void _refillTray() {
    for (var i = 0; i < 3; i++) {
      trayPieces[i] = generateRandomPiece(_rng);
    }
  }

  bool canPlaceAt(PieceShape piece, int row, int col) {
    for (final (dr, dc) in piece.cells) {
      final r = row + dr;
      final c = col + dc;
      if (r < 0 || r >= gridSize || c < 0 || c >= gridSize) return false;
      if (cells[r][c] != null) return false;
    }
    return true;
  }

  bool canPlaceAnywhere(PieceShape piece) {
    for (var r = 0; r < gridSize; r++) {
      for (var c = 0; c < gridSize; c++) {
        if (canPlaceAt(piece, r, c)) return true;
      }
    }
    return false;
  }

  /// Places piece, detects full lines, awards score.
  /// Does NOT clear lines yet — call [commitClear] after animation.
  PlacementResult placePiece(int trayIndex, int row, int col) {
    if (trayIndex < 0 || trayIndex >= 3) {
      return const PlacementResult(success: false);
    }
    final piece = trayPieces[trayIndex];
    if (piece == null) return const PlacementResult(success: false);
    if (!canPlaceAt(piece, row, col)) {
      return const PlacementResult(success: false);
    }

    // Place cells on grid
    final placedCells = <(int, int)>[];
    for (final (dr, dc) in piece.cells) {
      final r = row + dr;
      final c = col + dc;
      cells[r][c] = piece.colorIndex;
      placedCells.add((r, c));
    }
    trayPieces[trayIndex] = null;
    score += piece.cells.length;

    // Detect full lines (don't clear yet)
    final clearInfo = _detectFullLines();
    if (clearInfo != null) {
      score += clearInfo.scoreGained;
    }
    if (score > bestScore) bestScore = score;

    return PlacementResult(
      success: true,
      placedCells: placedCells,
      clearInfo: clearInfo,
    );
  }

  ClearInfo? _detectFullLines() {
    final fullRows = <int>[];
    final fullCols = <int>[];

    for (var r = 0; r < gridSize; r++) {
      if (cells[r].every((c) => c != null)) fullRows.add(r);
    }
    for (var c = 0; c < gridSize; c++) {
      bool full = true;
      for (var r = 0; r < gridSize; r++) {
        if (cells[r][c] == null) { full = false; break; }
      }
      if (full) fullCols.add(c);
    }

    if (fullRows.isEmpty && fullCols.isEmpty) return null;

    final cellColors = <(int, int), int>{};
    for (final r in fullRows) {
      for (var c = 0; c < gridSize; c++) {
        cellColors[(r, c)] = cells[r][c]!;
      }
    }
    for (final c in fullCols) {
      for (var r = 0; r < gridSize; r++) {
        cellColors[(r, c)] = cells[r][c]!;
      }
    }

    final lineCount = fullRows.length + fullCols.length;
    return ClearInfo(
      cellColors: cellColors,
      lineCount: lineCount,
      scoreGained: cellColors.length * 10 * lineCount,
    );
  }

  /// Remove cleared cells from grid (call after animation).
  void commitClear(Set<(int, int)> cellsToClear) {
    for (final (r, c) in cellsToClear) {
      cells[r][c] = null;
    }
  }

  /// Refill tray if all placed; returns true if game is over.
  bool finalizeTurn() {
    if (trayPieces.every((p) => p == null)) {
      _refillTray();
    }
    return _checkGameOver();
  }

  bool _checkGameOver() {
    for (final piece in trayPieces) {
      if (piece == null) continue;
      if (canPlaceAnywhere(piece)) return false;
    }
    return trayPieces.any((p) => p != null);
  }

  Future<void> loadBestScore() async {
    final prefs = await SharedPreferences.getInstance();
    bestScore = prefs.getInt('bestScore') ?? 0;
  }

  Future<void> saveBestScore() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('bestScore', bestScore);
  }
}
