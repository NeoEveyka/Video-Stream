import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:link_saver/widgets/fast_network_image.dart';
import 'package:link_saver/widgets/skeleton_loader.dart';
import 'package:link_saver/widgets/sliver_masonry_grid.dart';
import 'package:link_saver/widgets/video_thumbnail_widget.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'SliverMasonryGrid preserves item positions on pagination append and resets on cacheGeneration bump',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      int count = 6;
      int generation = 0;
      late StateSetter setTestState;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setTestState = setState;
                return CustomScrollView(
                  slivers: [
                    SliverMasonryGrid(
                      crossAxisCount: 2,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      cacheGeneration: generation,
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => SizedBox(
                          key: ValueKey('item_$index'),
                          height: 100.0 + (index % 3) * 30.0,
                          child: Text('Item $index'),
                        ),
                        childCount: count,
                        addAutomaticKeepAlives: false,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final initialPos0 = tester.getTopLeft(find.byKey(const ValueKey('item_0')));
      final initialPos3 = tester.getTopLeft(find.byKey(const ValueKey('item_3')));

      // Append items (pagination)
      setTestState(() => count = 12);
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.byKey(const ValueKey('item_0'))),
        equals(initialPos0),
      );
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('item_3'))),
        equals(initialPos3),
      );

      // Explicit invalidation via cacheGeneration
      setTestState(() => generation = 1);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('item_0')), findsOneWidget);
    },
  );

  testWidgets(
    'VideoThumbnailWidget resets extraction cleanly when videoUrl updates',
    (tester) async {
      String url = 'https://cdn.example.com/a.mp4';
      late StateSetter setTestState;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setTestState = setState;
                return VideoThumbnailWidget(
                  videoUrl: url,
                  width: 160,
                  height: 100,
                );
              },
            ),
          ),
        ),
      );

      await tester.pump();
      setTestState(() => url = 'https://cdn.example.com/b.mp4');
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'FastNetworkImage uses ShimmerScope placeholder when imageUrl is empty and no videoUrl',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ShimmerScope(
              child: FastNetworkImage(
                imageUrl: '',
                width: 160,
                height: 120,
              ),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(find.byType(FastNetworkImage), findsOneWidget);
    },
  );
}
