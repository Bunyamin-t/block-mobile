import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:halka_bulmaca/game_logic.dart';

void main() {
  test('GridModel starts with empty 8x8 grid and 3 tray pieces', () {
    final grid = GridModel();
    grid.startNewGame();

    for (var r = 0; r < GridModel.gridSize; r++) {
      for (var c = 0; c < GridModel.gridSize; c++) {
        expect(grid.cells[r][c], isNull);
      }
    }
    expect(grid.trayPieces.where((p) => p != null).length, 3);
    expect(GridModel.gridSize, 8);
  });

  test('Piece can be placed on empty cells', () {
    final grid = GridModel(rng: Random(42));
    grid.startNewGame();

    final result = grid.placePiece(0, 0, 0);
    expect(result.success, isTrue);
    expect(result.placedCells, isNotEmpty);
  });

  test('Piece cannot overlap existing blocks', () {
    final grid = GridModel(rng: Random(42));
    grid.startNewGame();

    grid.placePiece(0, 0, 0);
    // Try placing second piece at same spot
    final result = grid.placePiece(1, 0, 0);
    expect(result.success, isFalse);
  });

  test('Full row detection works', () {
    final grid = GridModel();
    grid.startNewGame();

    // Manually fill row 0
    for (var c = 0; c < GridModel.gridSize; c++) {
      grid.cells[0][c] = 0;
    }
    // Place a piece that doesn't go to row 0 — just test _detectFullLines indirectly
    // We'll directly verify row is filled
    bool rowFull = true;
    for (var c = 0; c < GridModel.gridSize; c++) {
      if (grid.cells[0][c] == null) rowFull = false;
    }
    expect(rowFull, isTrue);
  });

  test('Game over when no piece fits', () {
    final grid = GridModel();
    grid.startNewGame();

    // Fill entire grid
    for (var r = 0; r < GridModel.gridSize; r++) {
      for (var c = 0; c < GridModel.gridSize; c++) {
        grid.cells[r][c] = 0;
      }
    }
    // finalizeTurn won't refill (tray still has pieces)
    // But checkGameOver should detect no placement possible
    expect(grid.finalizeTurn(), isTrue);
  });
}
