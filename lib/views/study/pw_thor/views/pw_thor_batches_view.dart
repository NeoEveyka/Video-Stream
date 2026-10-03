import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../providers/study_course_provider.dart';
import '../pw_thor_batch_card.dart';
import '../pw_thor_theme.dart';

class PWThorBatchesView extends StatefulWidget {
  const PWThorBatchesView({super.key});

  @override
  State<PWThorBatchesView> createState() => _PWThorBatchesViewState();
}

class _PWThorBatchesViewState extends State<PWThorBatchesView> {
  final TextEditingController _searchController = TextEditingController();
  int _currentBannerIndex = 0;

  final List<Map<String, dynamic>> _featuredPromos = [
    {
      'title': 'ARJUNA JEE 2026 BATCH',
      'sub': 'For Class 11th',
      'tag': '#5YearsOfPW',
      'price': '₹4,799/-',
      'oldPrice': '₹5,600/-',
      'color1': const Color(0xFF1E1B4B),
      'color2': const Color(0xFF431407),
    },
    {
      'title': 'YAKEEN NEET 2026 DROPPER',
      'sub': 'Complete Syllabus Mastery',
      'tag': '#PWStars',
      'price': 'FREE',
      'oldPrice': '₹4,999/-',
      'color1': const Color(0xFF0F172A),
      'color2': const Color(0xFF064E3B),
    },
    {
      'title': 'CA INTER UDESH 2027',
      'sub': 'Group 1 & 2 Regular',
      'tag': '#TopRankers',
      'price': 'FREE',
      'oldPrice': '₹6,500/-',
      'color1': const Color(0xFF1E1E24),
      'color2': const Color(0xFF2E1065),
    },
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearch() {
    final query = _searchController.text.trim();
    context.read<StudyCourseProvider>().setSearchQuery(query);
  }

  @override
  Widget build(BuildContext context) {
    final studyProvider = context.watch<StudyCourseProvider>();
    final batches = studyProvider.batches;
    final isLoading = studyProvider.isLoading;

    return RefreshIndicator(
      color: PWThorColors.greenLight,
      backgroundColor: PWThorColors.surfaceCard,
      onRefresh: () async {
        await studyProvider.loadBatches(refresh: true);
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Section Title ────────────────────────────────────────────────
            const Text(
              "Batches",
              style: TextStyle(
                color: PWThorColors.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 16),

            // ── Search Bar ───────────────────────────────────────────────────
            Container(
              height: 46,
              decoration: BoxDecoration(
                color: const Color(0xFF0F141F),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: PWThorColors.border),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  const Icon(Icons.search_rounded, color: PWThorColors.textSecondary, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      style: const TextStyle(color: PWThorColors.textPrimary, fontSize: 14),
                      decoration: const InputDecoration(
                        hintText: "Search Your Batch",
                        hintStyle: TextStyle(color: PWThorColors.textMuted, fontSize: 14),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      onSubmitted: (_) => _onSearch(),
                    ),
                  ),
                  if (_searchController.text.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: PWThorColors.textSecondary, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        _onSearch();
                      },
                    ),
                  // Green Search Button
                  InkWell(
                    onTap: _onSearch,
                    borderRadius: const BorderRadius.horizontal(right: Radius.circular(8)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      height: double.infinity,
                      decoration: const BoxDecoration(
                        color: Color(0xFF10B981),
                        borderRadius: BorderRadius.horizontal(right: Radius.circular(7)),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        "Search",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // ── Featured Promotional Banner Carousel ─────────────────────────
            _buildPromoBannerCarousel(),

            const SizedBox(height: 24),

            // ── Batches Grid ─────────────────────────────────────────────────
            if (isLoading && batches.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 60),
                  child: CircularProgressIndicator(color: PWThorColors.greenLight),
                ),
              )
            else if (batches.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 60),
                  child: Column(
                    children: const [
                      Icon(Icons.search_off_rounded, color: PWThorColors.textMuted, size: 48),
                      SizedBox(height: 12),
                      Text(
                        "No batches found matching your search.",
                        style: TextStyle(color: PWThorColors.textSecondary, fontSize: 15),
                      ),
                    ],
                  ),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  int crossAxisCount = 3;
                  if (constraints.maxWidth < 650) {
                    crossAxisCount = 1;
                  } else if (constraints.maxWidth < 1000) {
                    crossAxisCount = 2;
                  }

                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      childAspectRatio: crossAxisCount == 1 ? 0.95 : 0.85,
                    ),
                    itemCount: batches.length,
                    itemBuilder: (context, index) {
                      return PWThorBatchCard(
                        batch: batches[index],
                        isEnrolledView: false,
                      );
                    },
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPromoBannerCarousel() {
    final promo = _featuredPromos[_currentBannerIndex];

    return Container(
      width: double.infinity,
      height: 160,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [promo['color1'], promo['color2']],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: PWThorColors.border),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          promo['tag'],
                          style: const TextStyle(
                            color: Colors.amber,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        promo['title'],
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        promo['sub'],
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black45,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  promo['oldPrice'],
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  promo['price'],
                                  style: const TextStyle(
                                    color: Colors.amberAccent,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            onPressed: () {},
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Text("Join Now", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                                SizedBox(width: 4),
                                Icon(Icons.arrow_forward_rounded, size: 14, color: Colors.black),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Teacher / Icon Graphic
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.school_rounded,
                    color: Colors.white70,
                    size: 44,
                  ),
                ),
              ],
            ),
          ),

          // Dots Indicator
          Positioned(
            bottom: 10,
            right: 20,
            child: Row(
              children: List.generate(_featuredPromos.length, (i) {
                return GestureDetector(
                  onTap: () => setState(() => _currentBannerIndex = i),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: _currentBannerIndex == i ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: _currentBannerIndex == i ? Colors.white : Colors.white38,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}
