import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../l10n/generated/app_localizations.dart';

import 'package:matrix_engine/matrix_engine.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/custom_numpad.dart';
import '../../../core/widgets/matrix_bracket.dart';
import '../../../core/widgets/sideways_scroll.dart';
import '../../settings/cubit/settings_cubit.dart';
import '../../step_player/step_text.dart';
import '../../step_player/views/step_player_screen.dart';
import '../../topics/models/topic_item.dart';
import '../matrix_input_cubit.dart';
import '../models/matrix_input_state.dart';
import '../widgets/editor_cell.dart';

class MatrixInputScreen extends StatelessWidget {
  final TopicItem topic;

  const MatrixInputScreen({super.key, required this.topic});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => MatrixInputCubit(topic),
      // The editor's notices are about this matrix; its own messenger takes
      // them away with the page instead of leaving them over the next one.
      child: ScaffoldMessenger(child: _MatrixInputView(topic: topic)),
    );
  }
}

class _MatrixInputView extends StatefulWidget {
  final TopicItem topic;

  const _MatrixInputView({required this.topic});

  @override
  State<_MatrixInputView> createState() => _MatrixInputViewState();
}

class _MatrixInputViewState extends State<_MatrixInputView> {
  bool _isSolving = false;
  String? _inputError;
  (int, int, int)? _invalidCell;
  TopicItem get topic => widget.topic;

  /// One node per cell of the largest matrix. Only the selected cell is a Tab
  /// stop, so Tab passes the matrix in one press and arrows move inside it.
  final _cellNodes = List.generate(
    5,
    (r) => List.generate(5, (c) => FocusNode(debugLabel: 'Cell $r, $c')),
  );

  bool get _matrixHasFocus =>
      _cellNodes.any((row) => row.any((node) => node.hasPrimaryFocus));

  /// The whole-page scroll of the stacked editor on a short screen.
  final _page = ScrollController();
  bool _movedByKeypad = false;

  /// Scrolls the selected cell into view. A move made on the keypad leaves
  /// the page alone: the key being tapped is on it and would slide away.
  void _revealSelectedCell() {
    final state = context.read<MatrixInputCubit>().state;
    final cell = _cellNodes[state.focusedRow][state.focusedCol].context;
    if (cell == null) return;
    // As Scrollable.ensureVisible does, but it cannot skip the page.
    final target = cell.findRenderObject()!;
    var inner = target;
    var scrollable = Scrollable.maybeOf(cell);
    while (scrollable != null) {
      if (!_movedByKeypad || scrollable.widget.controller != _page) {
        for (final edge in [
          ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        ]) {
          scrollable.position.ensureVisible(
            inner,
            targetRenderObject: target,
            duration: AppTheme.motion(context, 150),
            alignmentPolicy: edge,
          );
        }
      }
      inner = scrollable.context.findRenderObject()!;
      scrollable = Scrollable.maybeOf(scrollable.context);
    }
  }

  void _focusSelectedCell() {
    final state = context.read<MatrixInputCubit>().state;
    _cellNodes[state.focusedRow][state.focusedCol].requestFocus();
  }

  void _selectCell(int row, int col) {
    _movedByKeypad = false;
    context.read<MatrixInputCubit>().setFocus(row, col);
    _focusSelectedCell();
  }

  /// Focus also arrives from Tab and from screen readers; what is typed
  /// always goes to the cell that has it.
  void _onCellFocused(int row, int col) {
    final cubit = context.read<MatrixInputCubit>();
    final now = cubit.state;
    if (now.focusedRow != row || now.focusedCol != col) {
      cubit.setFocus(row, col);
    }
  }

  /// Runs a keypad action. Focus stays on a keypad key that was pressed from
  /// the keyboard; otherwise it moves to the matrix, so that Enter afterwards
  /// solves instead of pressing a button used earlier.
  void _onKeypad(VoidCallback action) {
    _movedByKeypad = true;
    action();
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused?.findAncestorWidgetOfExactType<CustomNumpad>() == null) {
      _focusSelectedCell();
    }
  }

  @override
  void dispose() {
    _page.dispose();
    for (final row in _cellNodes) {
      for (final node in row) {
        node.dispose();
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final screen = MediaQuery.sizeOf(context);
    // A phone on its side (at most about 440 px tall) cannot stack the
    // matrix, Solve and the keypad: Solve lands below the fold and typing
    // scrolls the cells away. Tablets are at least 600 px tall, so 500
    // separates the two. From 600 px across, the keypad's share of the width
    // still gives each of the five keys in a row its 44 px. Large text keeps
    // this layout, since each pane scrolls on its own.
    final isShortLandscape =
        screen.width > screen.height &&
        screen.height < 500 &&
        screen.width >= 600;
    // An error can take half a phone screen at 200% text, so from here on the
    // hint scrolls with the matrix and the keypad with the page.
    final isLargeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;

    return BlocConsumer<MatrixInputCubit, MatrixInputState>(
      listenWhen: (before, after) =>
          before.focusedRow != after.focusedRow ||
          before.focusedCol != after.focusedCol ||
          before.activeMatrix != after.activeMatrix ||
          before.focusedValue != after.focusedValue,
      listener: (context, state) {
        if (_matrixHasFocus) _focusSelectedCell();
        // After the frame: the matrix, or a message under it, may just be
        // appearing.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _revealSelectedCell();
        });
      },
      builder: (context, state) {
        final cubit = context.read<MatrixInputCubit>();
        final isA = state.activeMatrix == 0;
        final currentRows = isA ? state.rowsA : state.rowsB;
        final currentCols = isA ? state.colsA : state.colsB;
        final currentData = isA ? state.dataA : state.dataB;
        String? visibleError;
        final invalid = _invalidCell;
        if (invalid != null) {
          final data = invalid.$1 == 0 ? state.dataA : state.dataB;
          if (invalid.$2 < data.length &&
              invalid.$3 < data[invalid.$2].length &&
              Rational.tryParse(data[invalid.$2][invalid.$3]) == null) {
            visibleError = _inputError;
          }
        }

        KeyEventResult handleKeyEvent(KeyEvent event) {
          if (event is KeyUpEvent || _isSolving) {
            return KeyEventResult.ignored;
          }
          // Alt+Left is Back in a browser and on Windows.
          if (HardwareKeyboard.instance.isControlPressed ||
              HardwareKeyboard.instance.isAltPressed ||
              HardwareKeyboard.instance.isMetaPressed) {
            return KeyEventResult.ignored;
          }
          final key = event.logicalKey;
          _movedByKeypad = false;
          // Held down, only the keys that delete or move repeat.
          if (event is KeyRepeatEvent &&
              key != LogicalKeyboardKey.backspace &&
              key != LogicalKeyboardKey.arrowLeft &&
              key != LogicalKeyboardKey.arrowRight &&
              key != LogicalKeyboardKey.arrowUp &&
              key != LogicalKeyboardKey.arrowDown) {
            return KeyEventResult.ignored;
          }

          if (key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.numpadEnter) {
            _solveAndAnimate(context);
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.backspace) {
            cubit.onBackspace();
          } else if (key == LogicalKeyboardKey.delete) {
            cubit.onClear();
          } else if (key == LogicalKeyboardKey.arrowRight) {
            cubit.onNextCell();
          } else if (key == LogicalKeyboardKey.arrowLeft) {
            cubit.onPrevCell();
          } else if (key == LogicalKeyboardKey.arrowDown) {
            cubit.onNextRow();
          } else if (key == LogicalKeyboardKey.arrowUp) {
            final now = cubit.state;
            final rows = now.activeMatrix == 0 ? now.rowsA : now.rowsB;
            cubit.setFocus((now.focusedRow - 1 + rows) % rows, now.focusedCol);
          } else if (event.character != null && event.character!.isNotEmpty) {
            final ch = event.character!;
            if (ch.length != 1 || !'0123456789-./,'.contains(ch)) {
              return KeyEventResult.ignored;
            }
            cubit.onKeyPressed(ch);
          } else {
            return KeyEventResult.ignored;
          }
          // A toolbar button may still have focus from before; Enter would
          // press it again and could replace the value just typed.
          _focusSelectedCell();
          return KeyEventResult.handled;
        }

        final minCols = topic.isAugmentedSystem ? 2 : 1;
        final canDecrementRows =
            currentRows > (topic.type == TopicType.eigen ? 2 : 1) &&
            (isA ||
                topic.type == TopicType.add ||
                topic.type != TopicType.multiply);
        final canIncrementRows =
            currentRows < (topic.type == TopicType.eigen ? 3 : 5) &&
            (isA ||
                topic.type == TopicType.add ||
                topic.type != TopicType.multiply);
        final canDecrementCols = currentCols > minCols;
        final canIncrementCols = currentCols < 5;

        // B's rows follow A's columns in a product; say why they are locked.
        final rowsLocked = !isA && topic.type == TopicType.multiply;

        Widget buildDimensionRow({bool showLabel = true}) {
          Widget row = Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 8,
            children: [
              if (showLabel)
                Text(
                  '${l10n.size}: ',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              _buildDimensionChip(
                context,
                label: '$currentRows',
                semanticLabel: l10n.rows,
                canDecrement: canDecrementRows,
                canIncrement: canIncrementRows,
                decrementTooltip: l10n.removeRow,
                incrementTooltip: l10n.addRow,
                onDecrement: () {
                  if (isA || topic.type == TopicType.add) {
                    cubit.setDimensionsA(currentRows - 1, currentCols);
                  } else {
                    cubit.setDimensionsB(currentRows - 1, currentCols);
                  }
                },
                onIncrement: () {
                  if (isA || topic.type == TopicType.add) {
                    cubit.setDimensionsA(currentRows + 1, currentCols);
                  } else {
                    cubit.setDimensionsB(currentRows + 1, currentCols);
                  }
                },
              ),
              // The × stays with the column count, so a wrapped row reads
              // "3" then "× 4" instead of leaving the × at a line end.
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Visual only: each count is announced with its own name.
                  const ExcludeSemantics(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '×',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                    ),
                  ),
                  _buildDimensionChip(
                    context,
                    label: '$currentCols',
                    semanticLabel: l10n.cols,
                    enabled: !topic.requiresSquare,
                    canDecrement: canDecrementCols,
                    canIncrement: canIncrementCols,
                    decrementTooltip: l10n.removeColumn,
                    incrementTooltip: l10n.addColumn,
                    onDecrement: () {
                      if (isA || topic.type == TopicType.add) {
                        cubit.setDimensionsA(currentRows, currentCols - 1);
                      } else {
                        cubit.setDimensionsB(currentRows, currentCols - 1);
                      }
                    },
                    onIncrement: () {
                      if (isA || topic.type == TopicType.add) {
                        cubit.setDimensionsA(currentRows, currentCols + 1);
                      } else {
                        cubit.setDimensionsB(currentRows, currentCols + 1);
                      }
                    },
                  ),
                ],
              ),
            ],
          );
          if (!showLabel) {
            row = Semantics(container: true, label: l10n.size, child: row);
          }
          if (!rowsLocked) return row;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              row,
              const SizedBox(height: 6),
              Text(
                l10n.multiplyRowsLocked,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          );
        }

        void applyPreset(VoidCallback preset) {
          preset();
          final messenger = ScaffoldMessenger.of(context);
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(l10n.presetApplied(isA ? 'A' : 'B')),
                duration: const Duration(seconds: 10),
                // An action keeps a snack bar open for good by default; only
                // a screen reader user needs the unlimited time.
                persist: MediaQuery.accessibleNavigationOf(context),
                action: SnackBarAction(
                  label: l10n.undo,
                  onPressed: () {
                    cubit.undoPreset();
                    _focusSelectedCell();
                  },
                ),
              ),
            );
        }

        Widget buildMatrix() => SidewaysScroll(
          child: Container(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                MatrixBracket(height: currentRows * 60 - 8, isLeft: true),
                const SizedBox(width: 4),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(currentRows, (r) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(currentCols, (c) {
                        final isFocused =
                            r == state.focusedRow && c == state.focusedCol;
                        final cellVal = currentData[r][c];
                        final hasError =
                            _invalidCell == (state.activeMatrix, r, c) &&
                            Rational.tryParse(cellVal) == null;

                        final cellWidget = EditorCell(
                          focusNode: _cellNodes[r][c],
                          label: l10n.inputCell(isA ? 'A' : 'B', r + 1, c + 1),
                          value: cellVal,
                          selected: isFocused,
                          error: hasError ? _inputError : null,
                          onTap: () => _selectCell(r, c),
                          onFocused: () => _onCellFocused(r, c),
                        );

                        if (topic.isAugmentedSystem && c == currentCols - 2) {
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              cellWidget,
                              Container(
                                width: 2,
                                height: 42,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                decoration: BoxDecoration(
                                  // Neutral, as in the player: the
                                  // divider marks structure, not a
                                  // role.
                                  color: theme.colorScheme.outline,
                                  borderRadius: BorderRadius.circular(1),
                                ),
                              ),
                            ],
                          );
                        }

                        return cellWidget;
                      }),
                    );
                  }),
                ),
                const SizedBox(width: 4),
                MatrixBracket(height: currentRows * 60 - 8, isLeft: false),
              ],
            ),
          ),
        );

        // What the learner has to read now: the error, or a long entry in
        // full. It stays in view when the matrix scrolls.
        final message =
            visibleError ??
            (EditorCell.fits(context, state.focusedValue)
                ? null
                : '${l10n.inputCell(isA ? 'A' : 'B', state.focusedRow + 1, state.focusedCol + 1)}: ${state.focusedValue}');

        Widget buildHint() {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Semantics(
              liveRegion: visibleError != null,
              // Not the entry written out below: the cell announces its own
              // value, and a live region would repeat it at every digit.
              label: visibleError ?? l10n.inputHelp,
              excludeSemantics: true,
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  // Keeps its room under a message, so that a centred matrix
                  // does not move while its entry is being typed.
                  Visibility(
                    visible: message == null,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: Text(
                      l10n.inputHelp,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  if (message != null)
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      // An error reads at body size; the hint and an entry
                      // stay secondary.
                      style: visibleError != null
                          ? theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.error,
                            )
                          : theme.textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          );
        }

        // The hint sits under the matrix rather than at the top of the panel:
        // on a wide screen a cell's error stayed a screen away from the cell
        // it names.
        Widget buildMatrixCanvas() {
          if (isLargeText) {
            return Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [buildMatrix(), buildHint()],
                ),
              ),
            );
          }
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [buildMatrix(), if (message == null) buildHint()],
                  ),
                ),
              ),
              if (message != null) buildHint(),
            ],
          );
        }

        // No wider than the keypad's keys under it, so their edges line up
        // on a tablet or a wide window.
        Widget buildSolveButton() {
          return Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 4.0,
            ),
            child: Center(
              child: SizedBox(
                width: CustomNumpad.keysMaxWidth,
                child: ElevatedButton.icon(
                  onPressed: _isSolving
                      ? null
                      : () => _solveAndAnimate(context),
                  icon: _isSolving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow_rounded),
                  label: Text(
                    _isSolving ? (l10n.calculating) : (l10n.calculate),
                  ),
                ),
              ),
            ),
          );
        }

        return Focus(
          // Hears the keys nothing inside used; the focus itself belongs to
          // the cells and the buttons.
          canRequestFocus: false,
          onKeyEvent: (node, event) {
            // AbsorbPointer stops only the pointer. Swallowed here, Enter and
            // Space do not reach a focused size, A/B or keypad button, which
            // would leave the lesson showing another matrix than the editor.
            if (_isSolving &&
                event is! KeyUpEvent &&
                (event.logicalKey == LogicalKeyboardKey.enter ||
                    event.logicalKey == LogicalKeyboardKey.numpadEnter ||
                    event.logicalKey == LogicalKeyboardKey.space)) {
              return KeyEventResult.handled;
            }
            if (!_matrixHasFocus &&
                (event.logicalKey == LogicalKeyboardKey.enter ||
                    event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
              return KeyEventResult.ignored;
            }
            return handleKeyEvent(event);
          },
          child: Scaffold(
            appBar: AppBar(
              // Material's app bar height for a phone in landscape.
              toolbarHeight: isShortLandscape ? 48 : null,
              // The player's title style; two lines keep "Gaussian
              // Elimination (REF)" and "(RREF)" apart on a phone.
              title: Text(
                topic.title(l10n),
                style: theme.textTheme.titleMedium,
                maxLines: 2,
                softWrap: true,
              ),
              actions: [
                IconButton(
                  tooltip: l10n.presetRandom,
                  icon: const Icon(Icons.casino_outlined),
                  onPressed: _isSolving
                      ? null
                      : () => applyPreset(cubit.presetRandom),
                ),
                IconButton(
                  tooltip: l10n.presetIdentity,
                  icon: const Icon(Icons.grid_3x3),
                  onPressed: _isSolving
                      ? null
                      : () => applyPreset(cubit.presetIdentity),
                ),
                IconButton(
                  tooltip: l10n.presetClear,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _isSolving
                      ? null
                      : () => applyPreset(cubit.presetClear),
                ),
              ],
            ),
            body: SafeArea(
              // Stacked, the keypad is the last thing on the page and carries
              // its surface down to the edge of the screen itself.
              bottom: isShortLandscape || screen.width >= 960,
              child: AbsorbPointer(
                absorbing: _isSolving,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isLandscape =
                        MediaQuery.of(context).orientation ==
                        Orientation.landscape;
                    final isWide = constraints.maxWidth >= 960 && !isLargeText;

                    if (isWide || isShortLandscape) {
                      return Row(
                        children: [
                          // Left: Dimension Selector + Matrix Canvas
                          Expanded(
                            // On a phone the keypad side gets the larger
                            // share so the size controls stay on one line,
                            // which lets the whole keypad fit under Solve; a
                            // 3 × 3 matrix still fits beside it from 600 px.
                            flex: isWide ? 5 : 4,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: buildMatrixCanvas(),
                            ),
                          ),
                          VerticalDivider(
                            width: 1,
                            color: isDark
                                ? AppTheme.borderDark
                                : AppTheme.borderLight,
                          ),
                          // Right: Dual matrix tabs, Solve Button & Compact CustomNumpad
                          Expanded(
                            flex: isWide ? 4 : 5,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8.0,
                                vertical: 4.0,
                              ),
                              // The keypad's surface ends with its keys
                              // instead of spanning the whole panel.
                              child: Center(
                                child: ConstrainedBox(
                                  // Keys plus the Solve button's margins.
                                  constraints: const BoxConstraints(
                                    maxWidth: CustomNumpad.keysMaxWidth + 32,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (topic.isDualMatrix) ...[
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16.0,
                                            vertical: 4.0,
                                          ),
                                          child: SegmentedButton<int>(
                                            segments: [
                                              ButtonSegment(
                                                value: 0,
                                                label: Text(l10n.matrixA),
                                              ),
                                              ButtonSegment(
                                                value: 1,
                                                label: Text(l10n.matrixB),
                                              ),
                                            ],
                                            selected: {state.activeMatrix},
                                            onSelectionChanged: (set) =>
                                                cubit.selectMatrix(set.first),
                                          ),
                                        ),
                                      ],
                                      // "Size:" would push the chips to a
                                      // second line on a phone; their
                                      // "3 × 3" reads as the size, and
                                      // screen readers still hear the word.
                                      buildDimensionRow(showLabel: isWide),
                                      SizedBox(height: isWide ? 16 : 8),
                                      buildSolveButton(),
                                      CustomNumpad(
                                        keyHeight:
                                            isLandscape &&
                                                constraints.maxHeight < 420
                                            ? 36.0
                                            : 42.0,
                                        onKeyPressed: (key) => _onKeypad(
                                          () => cubit.onKeyPressed(key),
                                        ),
                                        onBackspace: () =>
                                            _onKeypad(cubit.onBackspace),
                                        onClear: () => _onKeypad(cubit.onClear),
                                        onNextCell: () =>
                                            _onKeypad(cubit.onNextCell),
                                        onNextRow: () =>
                                            _onKeypad(cubit.onNextRow),
                                        onPrevCell: () =>
                                            _onKeypad(cubit.onPrevCell),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    }

                    // Top settings: matrix switcher and size.
                    final settings = Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Column(
                        children: [
                          if (topic.isDualMatrix) ...[
                            SegmentedButton<int>(
                              segments: [
                                ButtonSegment(
                                  value: 0,
                                  label: Text(l10n.matrixA),
                                ),
                                ButtonSegment(
                                  value: 1,
                                  label: Text(l10n.matrixB),
                                ),
                              ],
                              selected: {state.activeMatrix},
                              onSelectionChanged: (set) =>
                                  cubit.selectMatrix(set.first),
                            ),
                            const SizedBox(height: 8),
                          ],
                          buildDimensionRow(),
                        ],
                      ),
                    );
                    final solve = buildSolveButton();
                    final keypad = CustomNumpad(
                      keyHeight: constraints.maxHeight < 620 ? 38.0 : 46.0,
                      onKeyPressed: (key) =>
                          _onKeypad(() => cubit.onKeyPressed(key)),
                      onBackspace: () => _onKeypad(cubit.onBackspace),
                      onClear: () => _onKeypad(cubit.onClear),
                      onNextCell: () => _onKeypad(cubit.onNextCell),
                      onNextRow: () => _onKeypad(cubit.onNextRow),
                      onPrevCell: () => _onKeypad(cubit.onPrevCell),
                    );

                    // Solve and the keypad stay put under a matrix that
                    // scrolls. Where that would leave less than about three
                    // rows of it in view, the whole page scrolls instead.
                    final pinnedHeight =
                        (topic.isDualMatrix ? 560 : 500) *
                        MediaQuery.textScalerOf(context).scale(1);
                    final room =
                        constraints.maxHeight -
                        MediaQuery.paddingOf(context).bottom;
                    if (room >= pinnedHeight && !isLargeText) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Flexible(
                                  child: SingleChildScrollView(
                                    child: Column(
                                      children: [
                                        settings,
                                        buildMatrix(),
                                        if (message == null) buildHint(),
                                      ],
                                    ),
                                  ),
                                ),
                                if (message != null) buildHint(),
                              ],
                            ),
                          ),
                          solve,
                          keypad,
                        ],
                      );
                    }
                    return ListView(
                      controller: _page,
                      // The keypad adds the bottom inset inside its surface.
                      padding: EdgeInsets.zero,
                      children: [
                        settings,
                        // Room for the hint to grow into a message before
                        // it pushes the keypad down.
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight:
                                currentRows * 64 +
                                110 * MediaQuery.textScalerOf(context).scale(1),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [buildMatrix(), buildHint()],
                          ),
                        ),
                        solve,
                        keypad,
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDimensionChip(
    BuildContext context, {
    required String label,
    String? semanticLabel,
    required VoidCallback onDecrement,
    required VoidCallback onIncrement,
    bool enabled = true,
    bool canDecrement = true,
    bool canIncrement = true,
    String? decrementTooltip,
    String? incrementTooltip,
  }) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: decrementTooltip,
            onPressed: (enabled && canDecrement) ? onDecrement : null,
            icon: const Icon(Icons.remove, size: 16),
            visualDensity: VisualDensity.standard,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            // Read as "Rows, 3" rather than a bare number between the
            // remove and add buttons.
            child: Semantics(
              label: semanticLabel,
              value: label,
              excludeSemantics: semanticLabel != null,
              child: Text(
                label,
                style: theme.textTheme.titleSmall?.copyWith(fontSize: 15),
              ),
            ),
          ),
          IconButton(
            tooltip: incrementTooltip,
            onPressed: (enabled && canIncrement) ? onIncrement : null,
            icon: const Icon(Icons.add, size: 16),
            visualDensity: VisualDensity.standard,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          ),
        ],
      ),
    );
  }

  void _solveAndAnimate(BuildContext context) async {
    if (_isSolving) return;
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    final l10n = AppLocalizations.of(context)!;
    // Read now, not from the last build: an edit and Enter can arrive in the
    // same frame, and the stale copy would solve the matrix before that edit.
    final state = context.read<MatrixInputCubit>().state;
    for (var index = 0; index < (topic.isDualMatrix ? 2 : 1); index++) {
      final data = index == 0 ? state.dataA : state.dataB;
      for (var r = 0; r < data.length; r++) {
        for (var c = 0; c < data[r].length; c++) {
          if (Rational.tryParse(data[r][c]) == null) {
            context.read<MatrixInputCubit>().setFocus(r, c, index);
            _invalidCell = (index, r, c);
            setState(
              () => _inputError = l10n.inputInvalid(
                index == 0 ? 'A' : 'B',
                r + 1,
                c + 1,
              ),
            );
            return;
          }
        }
      }
    }
    // A preset's undo notice belongs to the editor: it would change the
    // matrix under a running solve, and sit over the player's controls.
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    // The Solve button is disabled while solving and would drop its focus.
    _focusSelectedCell();
    setState(() {
      _isSolving = true;
      _inputError = null;
      _invalidCell = null;
    });
    StepSolution solution;
    try {
      final matrixA = state.toMatrixA();
      final matrixB = topic.isDualMatrix ? state.toMatrixB() : matrixA;
      switch (topic.type) {
        case TopicType.gauss:
          solution = await compute(_solveGaussTask, matrixA);
          break;
        case TopicType.rref:
          solution = await compute(_solveRrefTask, matrixA);
          break;
        case TopicType.linearSystems:
          solution = await compute(_solveLinearSystemsTask, matrixA);
          break;
        case TopicType.determinant:
          solution = await compute(_solveDeterminantTask, matrixA);
          break;
        case TopicType.inverse:
          solution = await compute(_solveInverseTask, matrixA);
          break;
        case TopicType.rankNullity:
          solution = await compute(_solveRankNullityTask, matrixA);
          break;
        case TopicType.eigen:
          solution = await compute(_solveEigenTask, matrixA);
          break;
        case TopicType.lu:
          solution = await compute(_solveLuTask, matrixA);
          break;
        case TopicType.transform2d:
        case TopicType.practice:
          return;
        case TopicType.add:
          solution = await compute(_solveAddTask, (matrixA, matrixB));
          break;
        case TopicType.multiply:
          solution = await compute(_solveMultiplyTask, (matrixA, matrixB));
          break;
      }
    } catch (error, stack) {
      // An exception text is for developers; the learner gets a plain message.
      debugPrint('Solve failed: $error\n$stack');
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.solveFallbackError)));
      return;
    } finally {
      if (mounted) setState(() => _isSolving = false);
    }

    if (!context.mounted) return;
    // Left with Back while solving: the page stays mounted through its exit
    // transition, and a player opened now would have no editor under it.
    if (route != null && !route.isCurrent) return;

    if (!solution.isSuccess && solution.steps.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            solution.errorMessageKey != null
                ? localizedSolverError(l10n, solution.errorMessageKey!)
                : l10n.solveFallbackError,
          ),
        ),
      );
      return;
    }

    final settings = context.read<SettingsCubit>();
    navigator.push(
      MaterialPageRoute(
        builder: (_) => StepPlayerScreen(
          solution: solution,
          topicTitle: topic.title(l10n),
          onOwnMatrix: navigator.pop,
          onLessonComplete: () => settings.completeTopic(topic.type.name),
        ),
      ),
    );
  }
}

// Background isolate top-level runner functions
StepSolution _solveGaussTask(Matrix m) =>
    GaussJordanSolver.solve(m, const EliminationOptions(toRref: false));

StepSolution _solveRrefTask(Matrix m) =>
    GaussJordanSolver.solve(m, const EliminationOptions(toRref: true));

StepSolution _solveLinearSystemsTask(Matrix m) => LinearSystemsSolver.solve(m);

StepSolution _solveDeterminantTask(Matrix m) => DeterminantSolver.solve(m);

StepSolution _solveInverseTask(Matrix m) => InverseSolver.solve(m);

StepSolution _solveRankNullityTask(Matrix m) => RankNullitySolver.solve(m);

StepSolution _solveEigenTask(Matrix m) => EigenSolver.solve(m);

StepSolution _solveLuTask(Matrix m) => LUDecompositionSolver.solve(m);

StepSolution _solveAddTask((Matrix, Matrix) pair) =>
    MatrixArithmeticSolver.add(pair.$1, pair.$2);

StepSolution _solveMultiplyTask((Matrix, Matrix) pair) =>
    MatrixArithmeticSolver.multiply(pair.$1, pair.$2);
