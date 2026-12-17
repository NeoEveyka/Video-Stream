import 'dart:math' as math;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

class _MasonryLayoutEntry {
  final int column;
  final double top;
  final double height;

  const _MasonryLayoutEntry({
    required this.column,
    required this.top,
    required this.height,
  });
}

class _MasonryParentData extends SliverMultiBoxAdaptorParentData {
  double crossAxisOffset = 0.0;
}

/// True lazy-loaded Pinterest-style masonry sliver.
/// Places every item into whichever column currently has the smallest bottom offset
/// using its actual measured height, eliminating horizontal chunk gaps.
class SliverMasonryGrid extends SliverMultiBoxAdaptorWidget {
  final int crossAxisCount;
  final double mainAxisSpacing;
  final double crossAxisSpacing;
  final int cacheGeneration;

  const SliverMasonryGrid({
    super.key,
    required super.delegate,
    required this.crossAxisCount,
    this.mainAxisSpacing = 0.0,
    this.crossAxisSpacing = 0.0,
    this.cacheGeneration = 0,
  }) : assert(crossAxisCount > 0);

  @override
  SliverMultiBoxAdaptorElement createElement() =>
      SliverMultiBoxAdaptorElement(this);

  @override
  RenderSliverMasonryGrid createRenderObject(BuildContext context) {
    final element = context as SliverMultiBoxAdaptorElement;
    return RenderSliverMasonryGrid(
      childManager: element,
      crossAxisCount: crossAxisCount,
      mainAxisSpacing: mainAxisSpacing,
      crossAxisSpacing: crossAxisSpacing,
      cacheGeneration: cacheGeneration,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSliverMasonryGrid renderObject,
  ) {
    renderObject
      ..crossAxisCount = crossAxisCount
      ..mainAxisSpacing = mainAxisSpacing
      ..crossAxisSpacing = crossAxisSpacing
      ..cacheGeneration = cacheGeneration;
  }
}

class RenderSliverMasonryGrid extends RenderSliverMultiBoxAdaptor {
  int _crossAxisCount;
  double _mainAxisSpacing;
  double _crossAxisSpacing;
  int _cacheGeneration;

  final List<_MasonryLayoutEntry> _layoutCache = [];
  double? _lastCrossAxisExtent;
  int? _lastChildCount;

  RenderSliverMasonryGrid({
    required super.childManager,
    required int crossAxisCount,
    double mainAxisSpacing = 0.0,
    double crossAxisSpacing = 0.0,
    int cacheGeneration = 0,
  })  : _crossAxisCount = crossAxisCount,
        _mainAxisSpacing = mainAxisSpacing,
        _crossAxisSpacing = crossAxisSpacing,
        _cacheGeneration = cacheGeneration;

  int get crossAxisCount => _crossAxisCount;
  set crossAxisCount(int value) {
    if (_crossAxisCount == value) return;
    _crossAxisCount = value;
    _layoutCache.clear();
    _lastChildCount = null;
    markNeedsLayout();
  }

  double get mainAxisSpacing => _mainAxisSpacing;
  set mainAxisSpacing(double value) {
    if (_mainAxisSpacing == value) return;
    _mainAxisSpacing = value;
    _layoutCache.clear();
    _lastChildCount = null;
    markNeedsLayout();
  }

  double get crossAxisSpacing => _crossAxisSpacing;
  set crossAxisSpacing(double value) {
    if (_crossAxisSpacing == value) return;
    _crossAxisSpacing = value;
    _layoutCache.clear();
    _lastChildCount = null;
    markNeedsLayout();
  }

  int get cacheGeneration => _cacheGeneration;
  set cacheGeneration(int value) {
    if (_cacheGeneration == value) return;
    _cacheGeneration = value;
    invalidateMasonryCache();
  }

  void invalidateMasonryCache() {
    _layoutCache.clear();
    _lastChildCount = null;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderObject child) {
    if (child.parentData is! _MasonryParentData) {
      child.parentData = _MasonryParentData();
    }
  }

  @override
  double childMainAxisPosition(RenderBox child) {
    final parentData = child.parentData as _MasonryParentData;
    return (parentData.layoutOffset ?? 0.0) - constraints.scrollOffset;
  }

  @override
  double childCrossAxisPosition(RenderBox child) {
    final parentData = child.parentData as _MasonryParentData;
    return parentData.crossAxisOffset;
  }

  @override
  void performLayout() {
    final SliverConstraints constraints = this.constraints;
    childManager.didStartLayout();
    childManager.setDidUnderflow(false);

    final int childCount = childManager.childCount;
    if (childCount == 0) {
      collectGarbage(0, 0);
      _layoutCache.clear();
      geometry = SliverGeometry.zero;
      childManager.didFinishLayout();
      return;
    }

    final double crossAxisExtent = constraints.crossAxisExtent;
    if (_lastCrossAxisExtent != crossAxisExtent ||
        (_lastChildCount != null && childCount < _lastChildCount!)) {
      _layoutCache.clear();
    }
    _lastCrossAxisExtent = crossAxisExtent;
    _lastChildCount = childCount;

    final double totalSpacing = (_crossAxisCount - 1) * _crossAxisSpacing;
    final double columnWidth =
        math.max(0.0, (crossAxisExtent - totalSpacing) / _crossAxisCount);
    final BoxConstraints childConstraints =
        BoxConstraints.tightFor(width: columnWidth);

    final double scrollOffset = constraints.scrollOffset + constraints.cacheOrigin;
    final double remainingExtent = constraints.remainingCacheExtent;
    final double targetEndScrollOffset = scrollOffset + remainingExtent;

    final List<double> colOffsets = List<double>.filled(_crossAxisCount, 0.0);

    // Determine first index we must materialize so every visible/cached item is laid out.
    int firstNeededIndex = 0;
    while (firstNeededIndex < _layoutCache.length) {
      final cached = _layoutCache[firstNeededIndex];
      if (cached.top + cached.height >= scrollOffset) {
        break;
      }
      final nextBottom = cached.top + cached.height + _mainAxisSpacing;
      if (nextBottom > colOffsets[cached.column]) {
        colOffsets[cached.column] = nextBottom;
      }
      firstNeededIndex++;
    }

    // Collect leading children before firstNeededIndex.
    int leadingGarbage = 0;
    RenderBox? currentChild = firstChild;
    while (currentChild != null && indexOf(currentChild) < firstNeededIndex) {
      leadingGarbage++;
      currentChild = childAfter(currentChild);
    }

    // Ensure firstChild starts at firstNeededIndex (or create it if needed).
    if (firstChild == null) {
      if (!addInitialChild(index: firstNeededIndex, layoutOffset: 0.0)) {
        geometry = SliverGeometry.zero;
        childManager.didFinishLayout();
        return;
      }
    } else if (indexOf(firstChild!) > firstNeededIndex) {
      // User scrolled up into cached region: prepend missing leading children.
      while (indexOf(firstChild!) > firstNeededIndex) {
        final prevIndex = indexOf(firstChild!) - 1;
        final inserted = insertAndLayoutLeadingChild(
          childConstraints,
          parentUsesSize: true,
        );
        if (inserted == null) break;
        final cached = prevIndex < _layoutCache.length ? _layoutCache[prevIndex] : null;
        final pd = inserted.parentData as _MasonryParentData;
        if (cached != null) {
          pd.layoutOffset = cached.top;
          pd.crossAxisOffset = cached.column * (columnWidth + _crossAxisSpacing);
        }
      }
    }

    // Walk forward from firstNeededIndex until all columns pass targetEndScrollOffset or we reach childCount.
    int index = firstNeededIndex;
    RenderBox? child = firstChild;
    while (child != null && indexOf(child) < firstNeededIndex) {
      child = childAfter(child);
    }
    if (child == null && leadingGarbage > 0) {
      collectGarbage(leadingGarbage, 0);
      leadingGarbage = 0;
      if (!addInitialChild(index: firstNeededIndex, layoutOffset: 0.0)) {
        geometry = SliverGeometry.zero;
        childManager.didFinishLayout();
        return;
      }
      child = firstChild;
    }

    int lastLaidOutIndex = firstNeededIndex - 1;
    while (index < childCount) {
      // Stop once the shortest column already exceeds targetEndScrollOffset.
      final double minColOffset = colOffsets.reduce(math.min);
      if (minColOffset >= targetEndScrollOffset && index > firstNeededIndex) {
        break;
      }

      if (child == null) {
        child = insertAndLayoutChild(
          childConstraints,
          after: lastChild,
          parentUsesSize: true,
        );
        if (child == null) break;
      } else {
        child.layout(childConstraints, parentUsesSize: true);
      }

      // Pick column with smallest current bottom offset.
      int targetCol = 0;
      for (int c = 1; c < _crossAxisCount; c++) {
        if (colOffsets[c] < colOffsets[targetCol]) {
          targetCol = c;
        }
      }

      final double top = colOffsets[targetCol];
      final double height = paintExtentOf(child);
      final double crossOffset = targetCol * (columnWidth + _crossAxisSpacing);

      final parentData = child.parentData as _MasonryParentData;
      parentData.layoutOffset = top;
      parentData.crossAxisOffset = crossOffset;

      final entry = _MasonryLayoutEntry(
        column: targetCol,
        top: top,
        height: height,
      );
      if (index < _layoutCache.length) {
        _layoutCache[index] = entry;
      } else {
        _layoutCache.add(entry);
      }

      colOffsets[targetCol] = top + height + _mainAxisSpacing;
      lastLaidOutIndex = index;
      index++;
      child = childAfter(child);
    }

    // Collect trailing children beyond lastLaidOutIndex.
    int trailingGarbage = 0;
    RenderBox? trailing = child;
    while (trailing != null) {
      trailingGarbage++;
      trailing = childAfter(trailing);
    }
    collectGarbage(leadingGarbage, trailingGarbage);

    double maxLayoutExtent = 0.0;
    for (int c = 0; c < _crossAxisCount; c++) {
      if (colOffsets[c] > maxLayoutExtent) {
        maxLayoutExtent = colOffsets[c];
      }
    }
    if (maxLayoutExtent > _mainAxisSpacing) {
      maxLayoutExtent -= _mainAxisSpacing;
    }

    final bool reachedEnd = lastLaidOutIndex >= childCount - 1;
    final double estimatedMaxScrollOffset = reachedEnd
        ? maxLayoutExtent
        : maxLayoutExtent +
            ((childCount - 1 - lastLaidOutIndex) / _crossAxisCount) * 240.0;

    final double paintExtent = calculatePaintOffset(
      constraints,
      from: 0.0,
      to: maxLayoutExtent,
    );
    final double cacheExtent = calculateCacheOffset(
      constraints,
      from: 0.0,
      to: maxLayoutExtent,
    );

    geometry = SliverGeometry(
      scrollExtent: estimatedMaxScrollOffset,
      paintExtent: paintExtent,
      cacheExtent: cacheExtent,
      maxPaintExtent: estimatedMaxScrollOffset,
      hasVisualOverflow: estimatedMaxScrollOffset > constraints.remainingPaintExtent ||
          constraints.scrollOffset > 0.0,
    );

    if (reachedEnd) {
      childManager.setDidUnderflow(true);
    }
    childManager.didFinishLayout();
  }

  @override
  bool hitTestChildren(
    SliverHitTestResult result, {
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) {
    RenderBox? child = lastChild;
    final BoxHitTestResult boxResult = BoxHitTestResult.wrap(result);
    while (child != null) {
      final bool isHit = hitTestBoxChild(
        boxResult,
        child,
        mainAxisPosition: mainAxisPosition,
        crossAxisPosition: crossAxisPosition,
      );
      if (isHit) return true;
      child = childBefore(child);
    }
    return false;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    RenderBox? child = firstChild;
    while (child != null) {
      final double mainAxisDelta = childMainAxisPosition(child);
      final double crossAxisDelta = childCrossAxisPosition(child);
      context.paintChild(child, offset + Offset(crossAxisDelta, mainAxisDelta));
      child = childAfter(child);
    }
  }
}
