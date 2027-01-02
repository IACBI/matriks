import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix_engine/matrix_engine.dart';

import '../../../core/number_format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/math_colors.dart';
import '../../../core/widgets/math_text.dart';
import '../../../core/widgets/matrix_bracket.dart';
import '../../../core/widgets/reserved_room.dart';
import '../../../core/widgets/sideways_scroll.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'determinant_lines_painter.dart';
import 'matrix_cell_widget.dart';
import 'multiplication_sources.dart';
import 'raised_flex.dart';
import 'row_swap_brackets_painter.dart';
import 'step_card.dart';
import 'instruction_timeline.dart';
import 'instruction_lesson.dart';
import '../../../core/widgets/slider_while_shown.dart';

/// What a step shows above the matrix: a formula of the scene, the entries
/// being combined, or the row operation.
class SceneHeader {
  final StepTransformation? transformation;
  final String? formula;
  const SceneHeader(this.transformation, [this.formula]);

  factory SceneHeader.of(MatrixStep step) =>
      SceneHeader(step.transformation, switch (step.transformation) {
        InformationalStepTransformation(:final sceneLatex?) => sceneLatex,
        InformationalStepTransformation() =>
          (step.explanationParams['vector'] ??
                  step.explanationParams['poly'] ??
                  step.explanationParams['formula'])
              ?.toString(),
        _ => null,
      });
}

/// Geometry that must stay the same for every step of one solution.
///
/// Without it each step sizes itself: a swap is narrower than an elimination
/// that reserves room for its cell expression, so the matrix jumps between
/// steps. The player measures the whole solution once and passes this.
class MatrixLayoutHint {
  /// Widest numerator, denominator or decimal text in any step. Beyond the
  /// width at which a cell stops growing this is a lower bound (see
  /// [layoutLength]).
  final int minimumDigits;

  /// Some step shows an arithmetic expression inside a cell.
  final bool reserveOperationWidth;

  /// Some step swaps rows and draws its connector beside the matrix.
  final bool reserveSwapLane;

  /// Some row operation uses a fraction, whose formula is taller than one
  /// with a whole number or a swap's.
  final bool reserveFormulaHeight;

  /// The largest of each kind of header in the solution. Every step keeps
  /// room for all of them, so the matrix below stays where it is.
  final List<SceneHeader> headers;

  const MatrixLayoutHint({
    this.minimumDigits = 1,
    this.reserveOperationWidth = false,
    this.reserveSwapLane = false,
    this.reserveFormulaHeight = false,
    this.headers = const [],
  });

  factory MatrixLayoutHint.forSolution(
    StepSolution solution, {
    required bool decimal,
  }) {
    var digits = 1;
    var operation = false;
    var swap = false;
    var fraction = false;
    for (final step in solution.steps) {
      for (final snapshot in [step.matrixBefore, step.matrixAfter]) {
        digits = math.max(digits, _widestEntry(snapshot, decimal));
      }
      final t = step.transformation;
      operation =
          operation ||
          t is RowEliminationTransformation ||
          t is RowScaleTransformation ||
          t is MatrixElementAdditionTransformation ||
          t is MatrixElementMultiplicationTransformation ||
          t is AdjugateTransformation ||
          t is MatrixScaleTransformation;
      swap = swap || t is RowSwapTransformation;
      fraction =
          fraction ||
          switch (t) {
            RowEliminationTransformation(:final factor) => !factor.isInteger,
            RowScaleTransformation(:final scalar) => !scalar.isInteger,
            _ => false,
          };
    }
    return MatrixLayoutHint(
      minimumDigits: digits,
      reserveOperationWidth: operation,
      reserveSwapLane: swap,
      reserveFormulaHeight: fraction,
      headers: _largestHeaders(solution, decimal),
    );
  }

  static List<SceneHeader> _largestHeaders(
    StepSolution solution,
    bool decimal,
  ) {
    int width(Rational v) => decimal ? decimalWidth(v) : fractionWidth(v);
    // A fraction takes two lines; among equals the wider one may wrap.
    int room(Rational v) => width(v) + (_isStacked(v, decimal) ? 1 << 16 : 0);
    final largest = <Object, (int, SceneHeader)>{};
    void keep(Object kind, int size, SceneHeader header) {
      final kept = largest[kind];
      if (kept == null || size > kept.$1) largest[kind] = (size, header);
    }

    // A product's row and column are as tall as their entries together, so
    // the largest header takes the largest entry of each place.
    MatrixElementMultiplicationTransformation? widest;
    MatrixElementMultiplicationTransformation? tallest;
    MatrixElementMultiplicationTransformation merge(
      MatrixElementMultiplicationTransformation? kept,
      MatrixElementMultiplicationTransformation next,
      int Function(Rational) size,
    ) {
      if (kept == null) return next;
      List<Rational> larger(List<Rational> a, List<Rational> b) => [
        for (var i = 0; i < a.length; i++)
          size(b[i]) > size(a[i]) ? b[i] : a[i],
      ];
      return MatrixElementMultiplicationTransformation(
        targetRow: kept.targetRow,
        targetCol: kept.targetCol,
        rowElements: larger(kept.rowElements, next.rowElements),
        colElements: larger(kept.colElements, next.colElements),
        result: kept.result,
      );
    }

    for (final step in solution.steps) {
      final header = SceneHeader.of(step);
      switch (step.transformation) {
        case LUEliminationTransformation(:final factor, :final lower):
          var size = fractionWidth(factor);
          for (final row in lower.values) {
            for (final value in row) {
              size += width(value);
            }
          }
          keep(('lu', factor.isInteger), size, header);
        case RowEliminationTransformation(:final factor):
          keep(('row', factor.isInteger), fractionWidth(factor), header);
        case RowScaleTransformation(:final scalar):
          keep(
            ('scale', scalar.isInteger, scalar.isNegative),
            fractionWidth(scalar),
            header,
          );
        case MatrixElementAdditionTransformation(:final left, :final right):
          keep('wide sum', width(left) + width(right), header);
          keep('tall sum', room(left) + room(right), header);
        case final MatrixElementMultiplicationTransformation product:
          widest = merge(widest, product, width);
          tallest = merge(tallest, product, room);
        default:
          keep((step.transformation.runtimeType, header.formula), 0, header);
      }
    }
    return [
      for (final (_, header) in largest.values) header,
      for (final product in [widest, tallest])
        if (product != null) SceneHeader(product),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is MatrixLayoutHint &&
      other.minimumDigits == minimumDigits &&
      other.reserveOperationWidth == reserveOperationWidth &&
      other.reserveSwapLane == reserveSwapLane &&
      other.reserveFormulaHeight == reserveFormulaHeight;

  @override
  int get hashCode => Object.hash(
    minimumDigits,
    reserveOperationWidth,
    reserveSwapLane,
    reserveFormulaHeight,
  );
}

/// Whether [value] is drawn as a fraction in the chosen number view.
bool _isStacked(Rational value, bool decimal) =>
    !value.isInteger && (!decimal || decimalLatex(value).contains(r'\frac'));

int _widestEntry(MatrixSnapshot snapshot, bool decimal) {
  var digits = 1;
  for (var r = 0; r < snapshot.rows; r++) {
    for (var c = 0; c < snapshot.cols; c++) {
      final value = snapshot.get(r, c);
      digits = math.max(
        digits,
        decimal ? decimalWidth(value) : fractionWidth(value),
      );
    }
  }
  return digits;
}

class MatrixDisplayGrid extends StatefulWidget {
  final String? sceneFormula;
  final bool staticStep;
  final bool showExplanation;
  final MatrixSnapshot snapshot;
  final MatrixSnapshot? snapshotBefore;
  final List<CellHighlight> highlights;
  final List<SubCalculation> subCalculations;
  final StepTransformation? transformation;
  final bool isDecimalView;
  final double playbackSpeed;
  final int? stepIndex;
  final bool? isAnimating;
  final int animationRevision;
  final ValueChanged<int>? onAnimationCompleted;
  final VoidCallback? onScrubStart;
  final VoidCallback? onReplay;
  final void Function(int row, int col)? onCellTap;
  final MatrixLayoutHint? layoutHint;

  /// Why the operation works and the cell formulas, kept in the drawer under
  /// the caption together with scrubbing and replay.
  final Widget? details;
  final bool detailsInitiallyExpanded;

  /// Text that belongs directly under the caption, such as the solver's
  /// reason for the step when the caption does not already give it.
  final Widget? note;

  /// Called when the learner opens the drawer or drags the matrix sideways;
  /// the lesson pauses so nothing scrolls away under them.
  final VoidCallback? onPause;

  /// A question about this row operation is open. The scene stays at its
  /// start, also with reduced motion, and nothing in it (the operation label,
  /// L, the calculations, the drawer) gives the factor away.
  final bool concealOperation;

  const MatrixDisplayGrid({
    this.sceneFormula,
    this.staticStep = false,
    this.showExplanation = true,
    super.key,
    required this.snapshot,
    this.snapshotBefore,
    required this.highlights,
    this.subCalculations = const [],
    this.transformation,
    this.isDecimalView = false,
    this.playbackSpeed = 1.0,
    this.stepIndex,
    this.isAnimating,
    this.animationRevision = 0,
    this.onAnimationCompleted,
    this.onScrubStart,
    this.onReplay,
    this.onCellTap,
    this.layoutHint,
    this.details,
    this.detailsInitiallyExpanded = false,
    this.note,
    this.onPause,
    this.concealOperation = false,
  });

  @override
  State<MatrixDisplayGrid> createState() => _MatrixDisplayGridState();
}

/// One row of cells as drawn, with the text in each of them.
typedef _GridRow = ({List<Widget> cells, Widget row, List<Object?> texts});

class _MatrixDisplayGridState extends State<MatrixDisplayGrid>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late InstructionTimeline _timeline;
  final Map<(InstructionPhase, int, bool), Widget> _explanationCache = {};
  final Map<int, Widget> _sourceCache = {};
  bool _scrubbing = false;
  bool _completionSent = false;
  Map<Object, Widget> _cellCache = {};
  // The previous update's cells. Their keys hold every input of a cell, so a
  // step change reuses the widgets of entries it leaves alone and rebuilds
  // only the ones it touches. Replaced on each update, so at most two steps'
  // cells are held.
  Map<Object, Widget> _carriedCells = const {};
  final Map<int, _GridRow> _rowCache = {};
  final Map<(int, int, bool), List<_GridRow>> _stageRows = {};
  final ScrollController _matrixScroll = ScrollController();
  (int, int, int)? _followedColumn;
  Object? _revealedStep;

  /// Hidden headers of the lesson's other steps; see [MatrixLayoutHint].
  List<Widget>? _reservedHeaders;

  /// Which row of cells stands in each row of the matrix. Two rows that
  /// trade places take their cells along, fading boxes included.
  List<int> _rowIds = const [];

  /// The rows drawn last, and what the step before left standing in each
  /// cell. Where a new step starts with another text, that text is there at
  /// once (see [MatrixCellWidget.textEpoch]).
  List<_GridRow> _shownRows = const [];
  Map<(int, int), Object?>? _leftTexts;
  final Map<(int, int), int> _textEpochs = {};

  double _cellWidth = 88;
  double _cellHeight = 64;
  double _fontSize = 20;
  double get cellWidth => _cellWidth;
  double get cellHeight => _cellHeight;

  InstructionTimeline _timelineFor(MatrixDisplayGrid grid) =>
      InstructionTimeline.forTransformation(
        grid.transformation,
        columns: changingColumns(
          grid.transformation,
          grid.snapshotBefore,
          grid.snapshot.cols,
        ).length,
        cells: grid.snapshot.rows * grid.snapshot.cols,
      );

  bool get _reserveSwapLane =>
      widget.transformation is RowSwapTransformation ||
      (widget.layoutHint?.reserveSwapLane ?? false);

  /// Shown in every mode, including the recap step, so the Sarrus diagonals
  /// stay straight and the matrix keeps its width across the three steps.
  bool get _showSarrusCopies =>
      widget.transformation is DeterminantSarrusTransformation &&
      widget.snapshot.rows == 3 &&
      widget.snapshot.cols == 3;

  /// Horizontal space between the last real column and the first copied
  /// column of a Sarrus scene: bracket margin, bracket and a gap.
  static const _sarrusGap = 4.0 + 10 + 8;

  /// The augmented matrix's divider with its margins; see [_newCell].
  static const _dividerWidth = 2.0 + 2 * 4;

  /// A bracket with the gap between it and the cells.
  static const _bracketWidth = 10.0 + 4;
  static const _swapLane = 20.0;
  static const _labelGap = 6.0;

  /// The same for every row label, highlighted or not, so the matrix stays
  /// where it is and [_columnLeft] knows where that is.
  double get _labelWidth => 14 + 16 * MediaQuery.textScalerOf(context).scale(1);

  /// What stands left of the first column.
  double get _leadWidth =>
      _labelWidth +
      _labelGap +
      (_reserveSwapLane ? _swapLane : 0) +
      _bracketWidth;

  double get _minCellWidth => _showSarrusCopies ? 42 : 52;

  double _measureCellWidth({bool tight = false}) {
    var digits = widget.layoutHint?.minimumDigits ?? 1;
    for (final snapshot in [widget.snapshot, widget.snapshotBefore]) {
      if (snapshot == null) continue;
      digits = math.max(digits, _widestEntry(snapshot, widget.isDecimalView));
    }
    // Five columns of a Sarrus scene share a phone's width, so its cells keep
    // only the room their own margin, border and padding take.
    final frame = tight || _showSarrusCopies ? 24.0 : 32.0;
    return (frame + digits * _fontSize * .65).clamp(_minCellWidth, 400.0) *
        MediaQuery.textScalerOf(context).scale(1);
  }

  double get _operationProgress => widget.concealOperation
      ? 0
      : _timeline.operationProgress(_animController.value);

  bool get _running => !widget.staticStep && (widget.isAnimating ?? true);

  @override
  void initState() {
    super.initState();
    _timeline = _timelineFor(widget);
    _animController = AnimationController(
      vsync: this,
      animationBehavior: AnimationBehavior.preserve,
      duration: _timeline.duration(widget.playbackSpeed),
    )..addStatusListener(_statusChanged);
    _scheduleStart();
  }

  void _statusChanged(AnimationStatus status) {
    if (status != AnimationStatus.completed || _scrubbing || _completionSent) {
      return;
    }
    _completionSent = true;
    final revision = widget.animationRevision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.animationRevision == revision && !_scrubbing) {
        widget.onAnimationCompleted?.call(revision);
      }
    });
  }

  void _scheduleStart() {
    final revision = widget.animationRevision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.animationRevision != revision) return;
      _completionSent = false;
      _animController.value = widget.staticStep ? 1 : 0;
      if (_running) _animController.forward();
    });
  }

  @override
  void didUpdateWidget(covariant MatrixDisplayGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    _timeline = _timelineFor(widget);
    _carriedCells = _cellCache;
    _cellCache = {};
    _explanationCache.clear();
    _sourceCache.clear();
    _stageRows.clear();
    _followedColumn = null;
    if (!identical(widget.layoutHint, oldWidget.layoutHint) ||
        widget.isDecimalView != oldWidget.isDecimalView) {
      _reservedHeaders = null;
    }
    _animController.duration = _timeline.duration(widget.playbackSpeed);
    if (widget.staticStep != oldWidget.staticStep ||
        widget.animationRevision != oldWidget.animationRevision ||
        widget.snapshot != oldWidget.snapshot ||
        widget.stepIndex != oldWidget.stepIndex) {
      _scrubbing = false;
      _animController.stop();
      _leftTexts = {
        for (final (r, row) in _shownRows.indexed)
          for (final (c, text) in row.texts.indexed) (_rowIds[r], c): text,
      };
      final trans = widget.transformation;
      if (trans is RowSwapTransformation &&
          !identical(trans, oldWidget.transformation) &&
          !_stepIsShownAtOnce &&
          _rowIds.length == widget.snapshot.rows) {
        final moved = _rowIds[trans.rowA];
        _rowIds[trans.rowA] = _rowIds[trans.rowB];
        _rowIds[trans.rowB] = moved;
      }
      // This build already draws the new step; left at the old position, a
      // finished step would show the next one's result for one frame.
      if (!widget.staticStep) _animController.value = 0;
      _scheduleStart();
      return;
    }
    if (widget.playbackSpeed != oldWidget.playbackSpeed) {
      _animController.duration = _timeline.duration(widget.playbackSpeed);
      if (_animController.isAnimating) _animController.forward();
    }
    if (_running && !(oldWidget.isAnimating ?? true)) {
      _scrubbing = false;
      _completionSent = false;
      if (_animController.value == 1) _animController.value = 0;
      _animController.forward();
    } else if (!_running) {
      _animController.stop();
    }
  }

  void _onScrub(double value) {
    _scrubbing = true;
    _animController.stop();
    widget.onScrubStart?.call();
    _animController.value = value.clamp(0.0, 1.0);
  }

  void _replay() {
    if (widget.onReplay != null) {
      widget.onReplay!();
      return;
    }
    _scrubbing = false;
    _completionSent = false;
    _animController.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cellCache.clear();
    _carriedCells = const {};
    _rowCache.clear();
    _explanationCache.clear();
    _sourceCache.clear();
    _stageRows.clear();
    _followedColumn = null;
    _reservedHeaders = null;
  }

  @override
  void dispose() {
    _matrixScroll.dispose();
    _animController.dispose();
    super.dispose();
  }

  /// Whether the finished step is shown at once instead of being played.
  bool get _stepIsShownAtOnce =>
      !widget.concealOperation &&
      (widget.staticStep || MediaQuery.disableAnimationsOf(context));

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _buildLayout);

  Widget _buildLayout(BuildContext context, BoxConstraints constraints) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final available = constraints.maxWidth;
    final extras =
        _leadWidth +
        _bracketWidth +
        (widget.snapshot.augmentedColIndex != null ? _dividerWidth : 0) +
        (_showSarrusCopies ? _sarrusGap - _bracketWidth : 0);
    // The two copied columns of a Sarrus scene need room like the others.
    final columns = widget.snapshot.cols + (_showSarrusCopies ? 2 : 0);
    final previousGeometry = (_cellWidth, _cellHeight, _fontSize);
    _fontSize = 22;
    var naturalWidth = _measureCellWidth();
    if (naturalWidth * columns + extras > available) {
      _fontSize = 18;
      naturalWidth = _measureCellWidth();
      // Cells give up their slack where that saves the matrix from scrolling.
      final fitting = (available - extras) / columns;
      if (fitting < naturalWidth && fitting >= _measureCellWidth(tight: true)) {
        naturalWidth = fitting;
      }
    }
    final preferredWidth = available.isFinite
        ? ((available - extras) / columns).clamp(
            _minCellWidth * scale,
            96 * scale,
          )
        : 88 * scale;
    _cellWidth = math.max(naturalWidth, preferredWidth);
    final transformation = widget.transformation;
    final hasCellCalculation =
        transformation is RowEliminationTransformation ||
        transformation is RowScaleTransformation ||
        transformation is MatrixElementAdditionTransformation ||
        transformation is MatrixElementMultiplicationTransformation ||
        transformation is AdjugateTransformation ||
        transformation is MatrixScaleTransformation;
    final reserveOperation =
        widget.layoutHint?.reserveOperationWidth ?? hasCellCalculation;
    if (reserveOperation &&
        !widget.staticStep &&
        !MediaQuery.disableAnimationsOf(context)) {
      // Reserve space for a readable operation and keep geometry stable
      // through its result, but only as much as the width allows: a formula
      // that does not fit shrinks to 14 px and then scrolls inside its cell,
      // which is better than pushing a whole column off a phone screen.
      final fitting = available.isFinite
          ? (available - extras) / columns
          : double.infinity;
      _cellWidth = math.max(_cellWidth, math.min(120 * scale, fitting));
    }
    _cellHeight = 64 * scale;
    if (previousGeometry != (_cellWidth, _cellHeight, _fontSize)) {
      _cellCache.clear();
      _carriedCells = const {};
      _rowCache.clear();
      _stageRows.clear();
    }
    final theme = Theme.of(context);
    final colors = MathColors.of(context);
    final l10n = AppLocalizations.of(context);
    final dividerCol = widget.snapshot.augmentedColIndex;
    final gridHeight = widget.snapshot.rows * cellHeight;
    final bracketHeight = (widget.snapshot.rows * cellHeight) - 8.0;
    final gridWidth = widget.snapshot.cols * cellWidth;
    final reduceMotion = _stepIsShownAtOnce;
    final sarrusCopies = _showSarrusCopies;
    final trans = widget.transformation;
    final rows = widget.snapshot.rows;
    if (_rowIds.length != rows) {
      _rowIds = List.generate(rows, (r) => r);
      _textEpochs.clear();
    }
    final rowLabels = [
      for (var r = 0; r < rows; r++) _buildRowLabel(r, colors, roleOf: r),
    ];
    // Until two rows have crossed, each label still names the other one.
    final labelsBeforeSwap = trans is RowSwapTransformation && !reduceMotion
        ? [
            for (var r = 0; r < rows; r++)
              _buildRowLabel(
                r,
                colors,
                roleOf: r == trans.rowA
                    ? trans.rowB
                    : r == trans.rowB
                    ? trans.rowA
                    : r,
              ),
          ]
        : rowLabels;
    final lesson = InstructionLesson.forStep(
      transformation: trans,
      after: widget.snapshot,
      before: widget.snapshotBefore,
      l10n: l10n,
    );
    final termCount = trans is MatrixElementMultiplicationTransformation
        ? trans.rowElements.length
        // The total after the products is not a product: it appears with the
        // result, so every line shows while its own diagonal is traced.
        : tracedProducts(trans) ?? lesson.progressiveCount;
    final changing = changingColumns(
      trans,
      widget.snapshotBefore,
      widget.snapshot.cols,
    );
    final cellCount = widget.snapshot.rows * widget.snapshot.cols;
    // How many discrete moments the operation has; cells only change there.
    final stageCount =
        trans is RowEliminationTransformation || trans is RowScaleTransformation
        ? changing.length
        : trans is MatrixScaleTransformation
        ? cellCount
        : widget.snapshot.cols;
    final drawsDiagonals =
        (trans is DeterminantCrossProductTransformation && !trans.recap) ||
        (trans is DeterminantSarrusTransformation && !trans.recap);
    final stacked =
        drawsDiagonals &&
        widget.snapshot.values.any(
          (row) => row.any((v) => _isStacked(v, widget.isDecimalView)),
        );
    // Only a row operation marks the zeros it makes; elsewhere no cell has
    // the badge the legend would explain.
    final roles = [
      for (final h in widget.highlights)
        if (h.type != HighlightType.zeroed ||
            trans is RowEliminationTransformation)
          h,
    ];
    return RepaintBoundary(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            alignment: Alignment.bottomCenter,
            children: [
              ..._reservedHeaders ??= [
                for (final header in widget.layoutHint?.headers ?? const [])
                  ReservedRoom(
                    // The solution of a large system, shown once at the end,
                    // can be as tall as the matrix. Its room would push the
                    // matrix off a phone in every step before it.
                    limit: header.transformation is LinearSystemTransformation
                        ? 96 * scale
                        : double.infinity,
                    child: _buildHeader(header, blank: true),
                  ),
              ],
              _buildHeader(SceneHeader(trans, widget.sceneFormula)),
            ],
          ),
          _buildMatrixViewport(
            child: AnimatedBuilder(
              animation: _animController,
              builder: (context, _) {
                final progress = reduceMotion ? 1.0 : _operationProgress;
                // Numeric cells change at column boundaries, not on every frame.
                final stage = (progress * stageCount).floor();
                if (!reduceMotion) {
                  _followActiveColumn(trans, progress, changing);
                }
                _revealHighlights();
                final term = trans is MatrixElementMultiplicationTransformation
                    ? (progress * trans.rowElements.length).floor()
                    : 0;
                final gridRows = _stageRows.putIfAbsent(
                  (stage, term, progress > 0 && progress < 1),
                  () {
                    return List.generate(rows, (r) {
                      final entries = [
                        for (var c = 0; c < widget.snapshot.cols; c++)
                          _buildCellAt(
                            r,
                            c,
                            trans,
                            progress,
                            dividerCol,
                            reduceMotion,
                            changing,
                          ),
                      ];
                      final cells = [for (final (cell, _) in entries) cell];
                      final texts = [for (final (_, text) in entries) text];
                      final previous = _rowCache[r];
                      final row =
                          previous != null && listEquals(previous.cells, cells)
                          ? previous.row
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: cells,
                            );
                      return _rowCache[r] = (
                        cells: cells,
                        row: row,
                        texts: texts,
                      );
                    });
                  },
                );
                _shownRows = gridRows;
                _leftTexts = null;
                final moving = progress > 0 && progress < 1;
                final labels = progress < .5 ? labelsBeforeSwap : rowLabels;
                return
                // Main Matrix Grid with Side Brackets and Animated Overlays
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Row Index Headers (R1, R2, ...) on the left (fixed grid coordinates)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(rows, (r) {
                        return SizedBox(
                          width: _labelWidth,
                          height: cellHeight,
                          child: Center(child: labels[r]),
                        );
                      }),
                    ),
                    const SizedBox(width: _labelGap),

                    // Left Swap Brackets Painter (for Row Swap)
                    if (trans is RowSwapTransformation)
                      CustomPaint(
                        size: Size(_swapLane, gridHeight),
                        painter: RowSwapBracketsPainter(
                          rowA: trans.rowA,
                          rowB: trans.rowB,
                          cellHeight: cellHeight,
                          color: colors.used,
                        ),
                      )
                    else if (_reserveSwapLane)
                      const SizedBox(width: _swapLane),

                    // Left Matrix Bracket [
                    MatrixBracket(height: bracketHeight, isLeft: true),
                    const SizedBox(width: 4),

                    // Matrix Grid Cells with CustomPainter Overlay
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // Base Cells Column
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RaisedFlex(
                              direction: Axis.vertical,
                              raised:
                                  trans is RowSwapTransformation &&
                                      !reduceMotion
                                  ? {trans.rowA, trans.rowB}
                                  : const {},
                              // Built alike in every step, or the cells of
                              // a row that starts or stops moving would be
                              // new ones and their boxes would snap.
                              children: [
                                for (final (r, row) in gridRows.indexed)
                                  Transform.translate(
                                    key: ValueKey(_rowIds[r]),
                                    offset: _computeRowOffset(
                                      r,
                                      trans,
                                      progress,
                                      reduceMotion,
                                    ),
                                    child: _movingBackdrop(
                                      rows == 2 && widget.snapshot.cols == 2
                                          ? _adjugateRow(
                                              r,
                                              row.cells,
                                              trans is AdjugateTransformation
                                                  ? progress
                                                  : 1,
                                            )
                                          : row.row,
                                      moving:
                                          moving &&
                                          trans is RowSwapTransformation &&
                                          (r == trans.rowA || r == trans.rowB),
                                    ),
                                  ),
                              ],
                            ),
                            // Sarrus: the first two columns written again to
                            // the right of the matrix, so every product runs
                            // along a straight diagonal.
                            if (sarrusCopies) ...[
                              const SizedBox(width: 4),
                              MatrixBracket(
                                height: bracketHeight,
                                isLeft: false,
                              ),
                              const SizedBox(width: 8),
                              _buildSarrusCopies(colors.muted),
                            ],
                          ],
                        ),

                        // Ghost Row Projection (Phase 1 of Row Elimination: R_t <- R_t - c*R_s)
                        if (trans is RowEliminationTransformation &&
                            !reduceMotion) ...[
                          _buildGhostRowOverlay(
                            trans,
                            // Gone before the first column has its result.
                            progress / math.min(.4, 1 / changing.length),
                            // The augmented divider widens the row.
                            gridWidth +
                                (dividerCol == null ? 0 : _dividerWidth),
                            colors.used,
                          ),
                        ],

                        // Determinant Lines Overlay (2x2 and 3x3 Sarrus)
                        // Reduced motion and static steps draw every product
                        // of the step at once instead of tracing them.
                        if (drawsDiagonals) ...[
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                size: Size(gridWidth, gridHeight),
                                painter: DeterminantLinesPainter(
                                  rows: widget.snapshot.rows,
                                  cols: widget.snapshot.cols,
                                  cellWidth: cellWidth,
                                  cellHeight: cellHeight,
                                  transformation: trans!,
                                  progress: progress,
                                  colors: colors,
                                  // A fraction's sign stands beside its bar,
                                  // not over the digits it is counted with.
                                  valueWidth:
                                      (_widestEntry(
                                                widget.snapshot,
                                                widget.isDecimalView,
                                              ) *
                                              .55 +
                                          (stacked ? .5 : 0)) *
                                      _fontSize *
                                      scale,
                                  valueHeight: stacked
                                      ? 2 * _fontSize * scale
                                      : 0,
                                  showAll: reduceMotion,
                                  copiedColumnsGap: sarrusCopies
                                      ? _sarrusGap
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),

                    if (!sarrusCopies) ...[
                      const SizedBox(width: 4),
                      // Right Matrix Bracket ]
                      MatrixBracket(height: bracketHeight, isLeft: false),
                    ],
                  ],
                );
              },
            ),
          ),
          if (RoleLegend.hasRoles(roles)) ...[
            const SizedBox(height: 8),
            RoleLegend(highlights: roles),
          ],
          // Steps without step-specific teaching text rely on the solver's
          // description; three placeholder phases would add nothing.
          if (widget.showExplanation && !lesson.generic)
            const SizedBox(height: 20),
          if (widget.showExplanation && !lesson.generic)
            AnimatedBuilder(
              animation: _animController,
              builder: (context, _) {
                final phase = reduceMotion
                    ? InstructionPhase.result
                    : widget.concealOperation
                    ? InstructionPhase.source
                    : _timeline.phase(_animController.value);
                final progress = _operationProgress;
                final active = termCount <= 0
                    ? -1
                    : (progress * termCount).floor().clamp(0, termCount - 1);
                // Announcing every phase while the lesson plays would talk over
                // itself; the step title announces progress instead.
                final announce = !_running;
                return _explanationCache.putIfAbsent(
                  (phase, active, announce),
                  () => InstructionExplanation(
                    // A new step starts with its own sentence. Fading the
                    // last one out would show it under the new title, and
                    // move the page again once its lines are gone.
                    key: ValueKey((widget.stepIndex, widget.animationRevision)),
                    lesson: lesson,
                    phase: phase,
                    activeCalculation: active,
                    showAllPhases: reduceMotion,
                    announce: announce,
                  ),
                );
              },
            ),
          if (widget.note != null) ...[
            const SizedBox(height: 16),
            widget.note!,
          ],
          const SizedBox(height: 8),
          if (!widget.concealOperation &&
              (!widget.staticStep || widget.details != null))
            // A Slider keeps an OverlayPortal open whose semantics node hangs
            // off the slider's own. Collapsed (offstage) or clipped to zero at
            // the start of an expand animation, the slider has no node and the
            // portal's is orphaned; the Windows accessibility bridge rejects
            // that update and every one after it. So the body is built only
            // while open, and opens and closes without an animation.
            ExpansionTile(
              // A button, so Windows UI Automation can invoke it.
              internalAddSemanticForOnTap: true,
              key: const ValueKey('operation-inspector'),
              expansionAnimationStyle: AnimationStyle.noAnimation,
              initiallyExpanded: widget.detailsInitiallyExpanded,
              tilePadding: EdgeInsets.zero,
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              title: Text(
                widget.details != null
                    ? l10n?.stepDetails ?? 'Details'
                    : l10n?.inspectOperation ?? 'Inspect this operation',
                style: theme.textTheme.labelLarge,
              ),
              onExpansionChanged: (open) {
                if (!open || widget.staticStep) return;
                (widget.onPause ?? widget.onScrubStart)?.call();
              },
              children: [
                ?widget.details,
                if (!widget.staticStep)
                  Row(
                    children: [
                      Expanded(
                        child: SliderWhileShown(
                          // Merged, so the name is the slider's own and
                          // not its parent group's.
                          child: MergeSemantics(
                            child: Semantics(
                              label:
                                  l10n?.instructionProgress ?? 'This operation',
                              child: AnimatedBuilder(
                                animation: _animController,
                                builder: (context, _) => Slider(
                                  key: const ValueKey('instruction-progress'),
                                  semanticFormatterCallback: (value) =>
                                      '${(value * 100).round()}%',
                                  value: _animController.value,
                                  onChanged: _onScrub,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n?.replayAnimation ?? 'Replay animation',
                        onPressed: _replay,
                        icon: const Icon(Icons.replay_rounded),
                      ),
                    ],
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// [header] as it stands above the matrix. A [blank] one only reserves its
  /// room: it has zeros for digits, so it gives nothing away.
  Widget _buildHeader(SceneHeader header, {bool blank = false}) {
    final trans = header.transformation;
    final formula = header.formula;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (formula != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: SidewaysScroll(child: _headerMath(formula, blank: blank)),
          ),
        if (trans is MatrixElementAdditionTransformation)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 8,
              // Each entry scrolls on its own when a long fraction is
              // wider than a phone at large text.
              children: [
                for (final (name, value) in [
                  ('A', trans.left),
                  ('B', trans.right),
                ])
                  SidewaysScroll(
                    child: _headerMath(
                      '${name}_{${trans.row + 1},${trans.col + 1}} = ${_number(value)}',
                      blank: blank,
                    ),
                  ),
              ],
            ),
          ),
        if (trans is MatrixElementMultiplicationTransformation) ...[
          if (blank)
            MultiplicationSources(
              transformation: trans,
              decimal: widget.isDecimalView,
            )
          else
            AnimatedBuilder(
              animation: _animController,
              builder: (context, _) {
                final phase = _timeline.phase(_animController.value);
                final active =
                    !_stepIsShownAtOnce && phase == InstructionPhase.operation
                    ? (_timeline.operationProgress(_animController.value) *
                              trans.rowElements.length)
                          .floor()
                          .clamp(0, trans.rowElements.length - 1)
                    : -1;
                return _sourceCache.putIfAbsent(
                  active,
                  () => MultiplicationSources(
                    transformation: trans,
                    activeTerm: active,
                    decimal: widget.isDecimalView,
                  ),
                );
              },
            ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              AppLocalizations.of(context)!.multiplicationOutput,
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
        ],
        if (trans != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SidewaysScroll(
              child: _buildOperationBadge(trans, blank: blank),
            ),
          ),
      ],
    );
  }

  static final _digit = RegExp(r'\d');

  Widget _headerMath(
    String latex, {
    double fontSize = 20,
    bool blank = false,
  }) => MathText(
    blank ? latex.replaceAll(_digit, '0') : latex,
    fontSize: fontSize,
  );

  Widget _buildMatrixViewport({required Widget child}) {
    return NotificationListener<ScrollStartNotification>(
      onNotification: (notification) {
        // Looking around a wide matrix pauses the lesson; it is not a scrub,
        // which would take back a finished step's completion.
        if (notification.dragDetails != null) {
          (widget.onPause ?? widget.onScrubStart)?.call();
        }
        return false;
      },
      child: Scrollbar(
        controller: _matrixScroll,
        thumbVisibility: true,
        child: SingleChildScrollView(
          key: const ValueKey('matrix-viewport'),
          controller: _matrixScroll,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 10),
          child: child,
        ),
      ),
    );
  }

  void _followActiveColumn(
    StepTransformation? transformation,
    double progress,
    List<int> changing,
  ) {
    if (!_running || _scrubbing) return;
    // A Sarrus diagonal runs over three columns, two of them possibly copies
    // right of the matrix, which on a phone start out of sight.
    if (transformation is DeterminantSarrusTransformation &&
        _showSarrusCopies &&
        !transformation.recap) {
      final count = transformation.phase == 3 ? 6 : 3;
      final first = (progress * count).floor().clamp(0, count - 1) % 3;
      _followColumns(first, first + 2);
      return;
    }
    final column = switch (transformation) {
      MatrixElementMultiplicationTransformation t => t.targetCol,
      MatrixElementAdditionTransformation t => t.col,
      // The last result has been read, and the text speaks of the pivot's
      // column again.
      RowEliminationTransformation() || RowScaleTransformation()
          when _animController.value * _timeline.totalMs >
              _timeline.sourceMs + _timeline.operationMs + 800 =>
        widget.highlights
                .where(
                  (h) =>
                      h.type == HighlightType.pivot ||
                      h.type == HighlightType.zeroed,
                )
                .firstOrNull
                ?.col ??
            changing.first,
      RowEliminationTransformation() || RowScaleTransformation() =>
        changing[(progress * changing.length).floor().clamp(
          0,
          changing.length - 1,
        )],
      MatrixScaleTransformation() =>
        ((progress * widget.snapshot.rows * widget.snapshot.cols).floor() %
                widget.snapshot.cols)
            .clamp(0, widget.snapshot.cols - 1),
      _ => _highlightedColumns?.$1 ?? 0,
    };
    _followColumns(column, column);
  }

  /// Scrolls columns [first]–[last] into view once per animation revision,
  /// keeping [first] in sight when the range is wider than the screen.
  void _followColumns(int first, int last) {
    final token = (widget.animationRevision, first, last);
    if (_followedColumn == token) return;
    _followedColumn = token;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _followedColumn != token ||
          !_running ||
          !_matrixScroll.hasClients) {
        return;
      }
      final position = _matrixScroll.position;
      final left = _columnLeft(first);
      final right = _columnLeft(last) + cellWidth;
      var offset = position.pixels;
      if (right > offset + position.viewportDimension) {
        offset = right - position.viewportDimension;
      }
      if (left < offset) offset = left;
      // With the first column come its bracket and the row labels.
      if (first == 0 && right <= position.viewportDimension) offset = 0;
      offset = offset.clamp(0.0, position.maxScrollExtent);
      if ((offset - position.pixels).abs() < 1) return;
      _matrixScroll.animateTo(
        offset,
        duration: const Duration(milliseconds: AppTheme.stateMs),
        curve: Curves.easeInOut,
      );
    });
  }

  /// Left edge of [column] inside the horizontally scrolling matrix.
  double _columnLeft(int column) {
    final divider = widget.snapshot.augmentedColIndex;
    return _leadWidth +
        column * cellWidth +
        (divider != null && column >= divider ? _dividerWidth : 0) +
        (_showSarrusCopies && column >= widget.snapshot.cols ? _sarrusGap : 0);
  }

  /// The first and last columns this step highlights.
  (int, int)? get _highlightedColumns {
    if (widget.highlights.isEmpty) return null;
    final columns = [for (final h in widget.highlights) h.col];
    return (columns.reduce(math.min), columns.reduce(math.max));
  }

  /// A step that is not animating (static steps, reduced motion, a paused or
  /// finished lesson) opens scrolled to the cells it is about. On a phone the matrix
  /// [I | A⁻¹] or a contradiction row [0 … 0 | b] is wider than the screen,
  /// and the highlighted block would otherwise start out of sight. Once per
  /// step, so a learner's own scrolling is left alone.
  void _revealHighlights() {
    if (_running && !_stepIsShownAtOnce) return;
    final range = _highlightedColumns;
    final token = (widget.stepIndex, widget.animationRevision, widget.snapshot);
    if (range == null || _revealedStep == token) return;
    _revealedStep = token;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _revealedStep != token || !_matrixScroll.hasClients) {
        return;
      }
      final position = _matrixScroll.position;
      final viewport = position.viewportDimension;
      final left = _columnLeft(range.$1);
      final right = _columnLeft(range.$2) + cellWidth;
      var offset = position.pixels;
      if (right - left <= viewport) {
        if (right > offset + viewport) offset = right - viewport;
        if (left < offset) offset = left;
      } else {
        // A whole row that does not fit is centred on the cell the step is
        // about: its pivot, or the entry that carries a badge (the b of a
        // contradiction row). Without one, its start.
        final key = widget.highlights
            .where((h) => h.type == HighlightType.pivot || h.badgeText != null)
            .firstOrNull;
        offset = key == null
            ? left
            : _columnLeft(key.col) + cellWidth / 2 - viewport / 2;
      }
      offset = offset.clamp(0.0, position.maxScrollExtent);
      if ((offset - position.pixels).abs() >= 1) _matrixScroll.jumpTo(offset);
    });
  }

  /// How far a swapped row leans aside on its way: the room between the cells
  /// and the brackets, so it never covers one or leaves the scene.
  static const _swapBend = 8.0;

  /// What [child] passes over stays hidden behind it. The cells are tinted
  /// but see-through, and numbers showing through numbers cannot be read.
  Widget _movingBackdrop(Widget child, {required bool moving}) => Stack(
    children: [
      Positioned.fill(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: DecoratedBox(
            decoration: moving
                ? BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceDim,
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  )
                : const BoxDecoration(),
          ),
        ),
      ),
      child,
    ],
  );

  /// Calculates physical curved vertical translation for Row Swap
  Offset _computeRowOffset(
    int r,
    StepTransformation? trans,
    double progress,
    bool reduceMotion,
  ) {
    if (reduceMotion || trans is! RowSwapTransformation) return Offset.zero;

    final topRow = math.min(trans.rowA, trans.rowB);
    final bottomRow = math.max(trans.rowA, trans.rowB);

    if (r != topRow && r != bottomRow) return Offset.zero;

    final curved = Curves.easeInOutCubic.transform(progress);
    final deltaY = (bottomRow - topRow) * cellHeight;

    if (r == topRow) {
      // Row slot topRow contains matrixAfter.row(topRow) which came from bottomRow.
      // At progress = 0: offset is +deltaY (physically located at bottomRow).
      // At progress = 1: offset is 0.0 (snapped into topRow).
      final dy = deltaY * (1.0 - curved);
      // Curve to the right during transit
      final dx = _swapBend * math.sin(curved * math.pi);
      return Offset(dx, dy);
    } else {
      // Row slot bottomRow contains matrixAfter.row(bottomRow) which came from topRow.
      // At progress = 0: offset is -deltaY (physically located at topRow).
      // At progress = 1: offset is 0.0 (snapped into bottomRow).
      final dy = -deltaY * (1.0 - curved);
      // Curve to the left during transit
      final dx = -_swapBend * math.sin(curved * math.pi);
      return Offset(dx, dy);
    }
  }

  /// Builds a single cell with its instructional state, and the text in it.
  (Widget, Object?) _buildCellAt(
    int r,
    int c,
    StepTransformation? trans,
    double progress,
    int? dividerCol,
    bool reduceMotion,
    List<int> changing,
  ) {
    // A row operation reaches its changing columns one after another; a
    // column it cannot change (source entry 0) is finished from the start.
    bool columnDone(int column) {
      final index = changing.indexOf(column);
      return index < 0 || progress >= (index + 1) / changing.length;
    }

    CellHighlight? matchHighlight;
    for (final h in widget.highlights) {
      if (h.row == r && h.col == c) {
        matchHighlight = h;
        break;
      }
    }

    bool hasSub = false;
    for (final sub in widget.subCalculations) {
      if (sub.targetRow == r && sub.targetCol == c) {
        hasSub = true;
        break;
      }
    }

    Rational? valBefore;
    if (widget.snapshotBefore != null &&
        r < widget.snapshotBefore!.rows &&
        c < widget.snapshotBefore!.cols) {
      valBefore = widget.snapshotBefore!.get(r, c);
    }

    final valAfter = widget.snapshot.get(r, c);

    // Dynamic display value transitioning from before to after
    Rational displayVal = valAfter;
    if (!reduceMotion && valBefore != null && trans is! RowSwapTransformation) {
      if (trans is RowEliminationTransformation && trans.targetRow == r) {
        if (!columnDone(c)) displayVal = valBefore;
      } else if (trans is RowScaleTransformation && trans.row == r) {
        if (!columnDone(c)) displayVal = valBefore;
      } else if (trans is RowEliminationTransformation ||
          trans is RowScaleTransformation) {
        // Other rows are untouched.
      } else if (trans is MatrixScaleTransformation) {
        final order = r * widget.snapshot.cols + c;
        final count = widget.snapshot.rows * widget.snapshot.cols;
        if (progress < (order + 1) / count) displayVal = valBefore;
      } else if (trans is AdjugateTransformation && r == c) {
        // The diagonal entries move into place instead of changing value.
      } else if (trans is MatrixElementMultiplicationTransformation) {
        if (progress < 1) displayVal = valBefore;
      } else {
        if (progress < 1) {
          displayVal = valBefore;
        }
      }
    }

    if (!reduceMotion &&
        matchHighlight?.type == HighlightType.zeroed &&
        !columnDone(c)) {
      matchHighlight = CellHighlight(
        row: r,
        col: c,
        type: HighlightType.target,
      );
    }

    // A badge names a result. A step that only points something out has none
    // to wait for.
    final informs =
        trans is InformationalStepTransformation ||
        trans is LinearSystemTransformation ||
        trans is RankNullityTransformation ||
        trans is EigenTransformation;
    if (!reduceMotion && !informs && progress < 1 && matchHighlight != null) {
      matchHighlight = CellHighlight(row: r, col: c, type: matchHighlight.type);
    }

    // The full calculation lives in the stable explanation area below the matrix.
    // Only a zero this operation produced is marked; an entry that was
    // already 0 and did not change is not a result of it.
    final isZeroResult =
        trans is RowEliminationTransformation &&
        trans.targetRow == r &&
        valAfter == Rational.zero &&
        !(valBefore?.isZero ?? false) &&
        (reduceMotion || columnDone(c));

    final calculation = !reduceMotion && progress > 0 && progress < 1
        ? _calculationAt(r, c, trans, progress, changing)
        : null;
    // Addition and multiplication fill the output one entry at a time in row
    // order; entries after the current one hold a placeholder zero.
    final order = r * widget.snapshot.cols + c;
    final current = switch (trans) {
      MatrixElementMultiplicationTransformation t =>
        t.targetRow * widget.snapshot.cols + t.targetCol,
      MatrixElementAdditionTransformation t =>
        t.row * widget.snapshot.cols + t.col,
      _ => null,
    };
    final pending =
        current != null &&
        (order > current ||
            (order == current && !reduceMotion && progress < 1));
    final tappable = hasSub && widget.onCellTap != null;
    final divided = dividerCol != null && c == dividerCol - 1;
    final growing =
        calculation != null &&
        trans is MatrixElementMultiplicationTransformation;
    final text = calculation ?? (pending ? null : displayVal);
    final place = (_rowIds[r], c);
    final left = _leftTexts;
    if (left != null && left.containsKey(place) && left[place] != text) {
      _textEpochs.update(place, (epoch) => epoch + 1, ifAbsent: () => 1);
    }
    final epoch = _textEpochs[place] ?? 0;
    // Everything the cell below is built from; geometry, theme and
    // localizations clear the caches when they change.
    final cacheKey = (
      (r, c),
      (displayVal, valBefore, calculation, pending),
      (isZeroResult, matchHighlight?.type, matchHighlight?.badgeText),
      (widget.isDecimalView, hasSub, tappable, divided),
      (epoch, growing),
    );
    final l10n = AppLocalizations.of(context);
    final cell = _cellCache[cacheKey] ??=
        _carriedCells[cacheKey] ??
        _newCell(
          r,
          c,
          displayVal,
          valBefore,
          calculation,
          matchHighlight,
          hasSub: hasSub,
          isZeroResult: isZeroResult,
          pending: pending,
          tappable: tappable,
          divided: divided,
          epoch: epoch,
          growing: growing,
          l10n: l10n,
        );
    return (cell, text);
  }

  Widget _newCell(
    int r,
    int c,
    Rational displayVal,
    Rational? valBefore,
    String? calculation,
    CellHighlight? matchHighlight, {
    required bool hasSub,
    required bool isZeroResult,
    required bool pending,
    required bool tappable,
    required bool divided,
    required int epoch,
    required bool growing,
    required AppLocalizations? l10n,
  }) {
    final spoken = widget.isDecimalView
        ? mathSemanticsLabel(
            decimalLatex(displayVal),
            repeating: l10n?.mathRepeating ?? 'repeating',
          )
        : '$displayVal';
    final cell = SizedBox(
      width: cellWidth,
      height: cellHeight,
      child: MatrixCellWidget(
        calculationLatex: calculation,
        value: displayVal,
        fontSize: _fontSize,
        valueBefore: valBefore,
        highlight: matchHighlight,
        isDecimalView: widget.isDecimalView,
        hasSubCalculation: hasSub,
        isZeroResult: isZeroResult,
        pending: pending,
        textEpoch: epoch,
        growingCalculation: growing,
        // Tests host bare grids without localizations; keep a fallback.
        semanticLabel: pending
            ? (l10n?.matrixCellPendingLabel(r + 1, c + 1) ??
                  'Row ${r + 1}, column ${c + 1}, not calculated yet')
            : (l10n?.matrixCellLabel(r + 1, c + 1, spoken) ??
                  'Row ${r + 1}, column ${c + 1}, $spoken'),
        // Reads the current callback when tapped, so a cell carried over
        // from an earlier update never calls a stale one.
        onTap: tappable ? () => widget.onCellTap?.call(r, c) : null,
      ),
    );

    // Augmented separator vertical divider line
    if (divided) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          cell,
          Container(
            width: 2,
            height: 42,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.outline,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
        ],
      );
    }

    return cell;
  }

  String? _calculationAt(
    int row,
    int col,
    StepTransformation? trans,
    double progress,
    List<int> changing,
  ) {
    const factor = formulaOperandLatex;
    final before = widget.snapshotBefore;
    final activeColumn =
        changing[(progress * changing.length).floor().clamp(
          0,
          changing.length - 1,
        )];
    if (before != null &&
        row < before.rows &&
        col < before.cols &&
        col == activeColumn) {
      final value = before.get(row, col);
      if (trans is RowEliminationTransformation && row == trans.targetRow) {
        final sign = trans.factor.isNegative ? '-' : '+';
        return '${factor(value)} $sign ${factor(trans.factor.abs())} \\cdot ${factor(before.get(trans.sourceRow, col))}';
      }
      if (trans is RowScaleTransformation && row == trans.row) {
        return '${factor(trans.scalar)} \\cdot ${factor(value)}';
      }
    }
    if (trans is MatrixElementAdditionTransformation &&
        row == trans.row &&
        col == trans.col) {
      return '${factor(trans.left)} + ${factor(trans.right)}';
    }
    if (before != null && row < before.rows && col < before.cols) {
      if (trans is AdjugateTransformation && row != col) {
        return '-${factor(before.get(row, col))}';
      }
      if (trans is MatrixScaleTransformation) {
        final count = widget.snapshot.rows * widget.snapshot.cols;
        final active = (progress * count).floor().clamp(0, count - 1);
        if (row * widget.snapshot.cols + col == active) {
          return '${factor(before.get(row, col))} \\cdot ${factor(trans.scalar)}';
        }
      }
    }
    if (trans is MatrixElementMultiplicationTransformation &&
        row == trans.targetRow &&
        col == trans.targetCol) {
      final count = ((progress * trans.rowElements.length).floor() + 1).clamp(
        1,
        trans.rowElements.length,
      );
      return List.generate(
        count,
        (index) =>
            '${factor(trans.rowElements[index])} \\cdot ${factor(trans.colElements[index])}',
      ).join(' + ');
    }
    return null;
  }

  /// Adjugate motion: the two diagonal entries travel to each other's place,
  /// one over the top and one under the bottom, so that they overlap only
  /// briefly. At the end, and in every other step of a 2×2 matrix, they rest.
  Widget _adjugateRow(int r, List<Widget> cells, double progress) {
    final eased = Curves.easeInOutCubic.transform(progress);
    final direction = r == 0 ? 1.0 : -1.0;
    final travel = Offset(cellWidth, cellHeight) * direction * (1 - eased);
    final bend =
        Offset(0, -.45 * cellHeight) * direction * math.sin(eased * math.pi);
    return RaisedFlex(
      direction: Axis.horizontal,
      raised: {r},
      children: [
        // Built alike in both rows, so a swap moves their cells along.
        for (var c = 0; c < cells.length; c++)
          Transform.translate(
            offset: c == r ? travel + bend : Offset.zero,
            child: _movingBackdrop(
              cells[c],
              moving: c == r && progress > 0 && progress < 1,
            ),
          ),
      ],
    );
  }

  /// L as it stands after this LU step. The entry just written is framed;
  /// entries below the diagonal that later steps will fill show a dot, not a
  /// zero that would read as a result.
  Widget _buildLowerMatrix(
    LUEliminationTransformation trans, {
    required bool blank,
  }) {
    final lower = trans.lower;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    // An entry with its margin.
    final height = lower.rows * (40 * scale + 2);
    final theme = Theme.of(context);
    final muted = MathColors.of(context).muted;
    bool pending(int r, int c) =>
        r > c &&
        (c > trans.lowerCol || (c == trans.lowerCol && r > trans.lowerRow));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const MathText('L =', fontSize: 18),
        const SizedBox(width: 8),
        MatrixBracket(height: height, isLeft: true, width: 6, thickness: 2),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var r = 0; r < lower.rows; r++)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var c = 0; c < lower.cols; c++)
                    Container(
                      constraints: BoxConstraints(
                        minWidth: 44 * scale,
                        minHeight: 40 * scale,
                      ),
                      margin: const EdgeInsets.all(1),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border.all(
                          width: 2,
                          color: r == trans.lowerRow && c == trans.lowerCol
                              ? theme.colorScheme.primary
                              : Colors.transparent,
                        ),
                        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                      ),
                      child: pending(r, c)
                          ? MathText(r'\cdot', fontSize: 16, color: muted)
                          : _headerMath(
                              !blank &&
                                      widget.concealOperation &&
                                      r == trans.lowerRow &&
                                      c == trans.lowerCol
                                  ? '?'
                                  : _number(lower.get(r, c)),
                              fontSize: 16,
                              blank: blank,
                            ),
                    ),
                ],
              ),
          ],
        ),
        MatrixBracket(height: height, isLeft: false, width: 6, thickness: 2),
      ],
    );
  }

  /// Entries, operands and results follow the number view. The worked
  /// arithmetic stays in fractions, where it can be followed by hand.
  String _number(Rational value) =>
      widget.isDecimalView ? decimalLatex(value) : value.toLatex();

  String _result(String latex) =>
      widget.isDecimalView ? decimalFractions(latex) : latex;

  /// A lightweight outline links the source and target without covering numbers.
  Widget _buildGhostRowOverlay(
    RowEliminationTransformation trans,
    double travelled,
    double rowWidth,
    Color color,
  ) {
    final movement = travelled.clamp(0.0, 1.0);
    final eased = Curves.easeInOutCubic.transform(movement);
    return Positioned(
      top:
          (trans.sourceRow + (trans.targetRow - trans.sourceRow) * eased) *
          cellHeight,
      left: 0,
      child: IgnorePointer(
        // A new step's outline comes in with the boxes it surrounds.
        child: TweenAnimationBuilder(
          key: ValueKey(widget.stepIndex),
          tween: Tween<double>(begin: 0, end: 1),
          duration: const Duration(milliseconds: AppTheme.stateMs),
          builder: (context, shown, child) =>
              Opacity(opacity: shown * (1 - movement) * .7, child: child),
          child: Container(
            width: rowWidth,
            height: cellHeight,
            decoration: BoxDecoration(
              border: Border.all(color: color, width: 2),
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            ),
          ),
        ),
      ),
    );
  }

  /// Gives every row operation of a solution the height of its tallest one,
  /// so the matrix below does not move from step to step.
  Widget _formulaLine(Widget formula) {
    if (!(widget.layoutHint?.reserveFormulaHeight ?? false)) return formula;
    return Stack(
      alignment: Alignment.center,
      children: [
        const Visibility(
          visible: false,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: MathText(r'\frac{0}{0}', fontSize: 20),
        ),
        formula,
      ],
    );
  }

  Widget _buildOperationBadge(StepTransformation trans, {bool blank = false}) {
    Widget math(String latex, {double fontSize = 20}) =>
        _headerMath(latex, fontSize: fontSize, blank: blank);
    if (trans is LUDecompositionTransformation) {
      return math(_result('L = ${trans.lSnapshot.toMatrix().toLatex()}'));
    }
    if (trans is LinearSystemTransformation) {
      final l10n = AppLocalizations.of(context);
      // The engine's summary for a system with no solution is English prose.
      if (trans.type == LinearSystemType.inconsistent && l10n != null) {
        return Text(
          l10n.systemNoSolution,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        );
      }
      return math(_result(trans.summaryLatex));
    }
    if (trans is EigenTransformation) return math(trans.polynomialLatex);
    if (trans is RankNullityTransformation) {
      return math('${trans.rank} + ${trans.nullity} = ${trans.totalCols}');
    }
    if (trans is RowSwapTransformation) {
      return _formulaLine(
        Text(
          'R${trans.rowA + 1} ↔ R${trans.rowB + 1}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
      );
    }
    if (trans is RowEliminationTransformation) {
      final sign = trans.factor.isNegative ? '-' : '+';
      // The factor is written without its sign, so it needs no brackets.
      final factor = trans.factor.abs() == Rational.one
          ? ''
          : trans.factor.abs().toLatex();
      // "- ? R" also states the form the question asks for: the multiple of
      // the source row that is subtracted. In braces, or TeX would space the
      // mark as punctuation and close it up to the minus sign.
      final term = widget.concealOperation && !blank
          ? '- {?}'
          : '$sign $factor';
      final operation = _formulaLine(
        math(
          'R_{${trans.targetRow + 1}} \\leftarrow R_{${trans.targetRow + 1}} $term R_{${trans.sourceRow + 1}}',
        ),
      );
      if (trans is! LUEliminationTransformation) return operation;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          operation,
          const SizedBox(height: 12),
          _buildLowerMatrix(trans, blank: blank),
        ],
      );
    }
    if (trans is AdjugateTransformation) {
      return const MathText(
        r'\begin{pmatrix} a & b \\ c & d \end{pmatrix} \rightarrow \begin{pmatrix} d & -b \\ -c & a \end{pmatrix}',
        fontSize: 18,
      );
    }
    if (trans is MatrixScaleTransformation) {
      return math('A^{-1} = ${trans.scalar.toLatex()} \\cdot \\text{adj}(A)');
    }
    if (trans is RowScaleTransformation) {
      return _formulaLine(
        math(
          'R_{${trans.row + 1}} \\leftarrow ${formulaOperandLatex(trans.scalar)} R_{${trans.row + 1}}',
        ),
      );
    }
    return const SizedBox.shrink();
  }

  /// The label of row [r] in the colour of the row [roleOf]'s part in the
  /// step. A row that is scaled holds the pivot too, but it changes.
  Widget _buildRowLabel(int r, MathColors colors, {required int roleOf}) {
    final types = {
      for (final h in widget.highlights)
        if (h.row == roleOf) h.type,
    };
    final activeColor = types.contains(HighlightType.target)
        ? colors.changed
        : types.contains(HighlightType.pivot) ||
              types.contains(HighlightType.source)
        ? colors.used
        : null;
    final isHighlighted = activeColor != null;
    final unseen = Theme.of(context).colorScheme.surfaceDim
        .withValues(alpha: 0);
    return AnimatedContainer(
      duration: AppTheme.motion(context, 180),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: isHighlighted ? colors.strong(activeColor) : unseen,
        borderRadius: BorderRadius.circular(AppTheme.radiusXs),
        border: Border.all(
          color: isHighlighted ? activeColor.withValues(alpha: 0.6) : unseen,
        ),
      ),
      child: Text(
        'R${r + 1}',
        softWrap: false,
        overflow: TextOverflow.visible,
        style: TextStyle(
          fontSize: 12,
          fontWeight: isHighlighted ? FontWeight.w800 : FontWeight.w500,
          color: isHighlighted
              ? Theme.of(context).colorScheme.onSurface
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _buildSarrusCopies(Color color) {
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var c = 0; c < 2; c++)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var r = 0; r < 3; r++)
                  SizedBox(
                    width: cellWidth,
                    height: cellHeight,
                    child: Center(
                      child: MathText(
                        widget.isDecimalView
                            ? decimalLatex(widget.snapshot.get(r, c))
                            : widget.snapshot.get(r, c).toLatex(),
                        fontSize: _fontSize,
                        color: color,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
