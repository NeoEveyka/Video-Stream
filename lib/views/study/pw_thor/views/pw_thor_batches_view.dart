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
      'title': 'ARJUNA JEE 2026',
      'sub': 'Class 11th Complete Batch',
      'tag': '#PWStars',
      'price': 'FREE',
      'oldPrice': '₹5,600',
      'color1': const Color(0xFF1E1B4B),
      'color2': const Color(0xFF311042),
    },
    {
      'title': 'YAKEEN NEET 2026',
      'sub': 'Droppers Full Syllabus',
      'tag': '#100%Free',
      'price': 'FREE',
      'oldPrice': '₹4,999',
      'color1': const Color(0xFF0F172A),
      'color2': const Color(0xFF064E3B),
    },
    {
      'title': 'LAKSHYA JEE 2026',
      'sub': 'Class 12th Advanced Prep',
      'tag': '#TopRankers',
      'price': 'FREE',
      'oldPrice': '₹6,500',
      'color1': const Color(0xFF1A1A24),
      'color2': const Color(0xFF1E3A8A),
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
    final selectedCategory = studyProvider.selectedCategory;

    return RefreshIndicator(
      color: PWThorColors.greenLight,
      backgroundColor: PWThorColors.surfaceCard,
      onRefresh: () async {
        await studyProvider.loadBatches(refresh: true);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
        children: [
          // ── 1. Search Bar ─────────────────────────────────────────────────
          Container(
            height: 48,
            decoration: BoxDecoration(
              color: PWThorColors.surfaceCard,
              borderRadius: BorderRadius.circular(12),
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
                      hintText: "Search JEE, NEET, Class 11/12...",
                      hintStyle: TextStyle(color: PWThorColors.textMuted, fontSize: 13.5),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onSubmitted: (_) => _onSearch(),
                    onChanged: (val) {
                      studyProvider.setSearchQuery(val.trim());
                    },
                  ),
                ),
                if (_searchController.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: PWThorColors.textSecondary, size: 18),
                    onPressed: () {
                      _searchController.clear();
                      studyProvider.setSearchQuery('');
                    },
                  ),
                InkWell(
                  onTap: _onSearch,
                  borderRadius: const BorderRadius.horizontal(right: Radius.circular(11)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    height: double.infinity,
                    decoration: const BoxDecoration(
                      color: Color(0xFF10B981),
                      borderRadius: BorderRadius.horizontal(right: Radius.circular(11)),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      "Search",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // ── 2. Category Filter Chips ───────────────────────────────────────
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: StudyCourseProvider.categories.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final cat = StudyCourseProvider.categories[index];
                final isSelected = selectedCategory == cat;
                return ChoiceChip(
                  label: Text(cat),
                  selected: isSelected,
                  onSelected: (_) {
                    studyProvider.setCategory(cat);
                  },
                  selectedColor: const Color(0xFF10B981),
                  backgroundColor: PWThorColors.surfaceCard,
                  labelStyle: TextStyle(
                    color: isSelected ? Colors.white : PWThorColors.textSecondary,
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                  ),
                  side: BorderSide(
                    color: isSelected ? const Color(0xFF10B981) : PWThorColors.border,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                );
              },
            ),
          ),

          const SizedBox(height: 16),

          // ── 3. Featured Promotional Banner (No Overflow!) ──────────────────
          _buildPromoBanner(),

          const SizedBox(height: 20),

          // ── 4. Batches Title & Count ───────────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                selectedCategory == 'All' ? "All Batches" : "$selectedCategory Batches",
                style: const TextStyle(
                  color: PWThorColors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: PWThorColors.surfaceCard,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PWThorColors.border),
                ),
                child: Text(
                  "${batches.length} Available",
                  style: const TextStyle(
                    color: PWThorColors.greenLight,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // ── 5. Batches List / Cards ────────────────────────────────────────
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
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: PWThorColors.surfaceCard,
                        shape: BoxShape.circle,
                        border: Border.all(color: PWThorColors.border),
                      ),
                      child: const Icon(Icons.search_off_rounded, color: PWThorColors.textMuted, size: 40),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      "No batches found",
                      style: TextStyle(color: PWThorColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      "Try searching for another exam or subject",
                      style: TextStyle(color: PWThorColors.textMuted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final isTablet = constraints.maxWidth >= 650;
                if (isTablet) {
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      childAspectRatio: 0.82,
                    ),
                    itemCount: batches.length,
                    itemBuilder: (context, index) {
                      return PWThorBatchCard(batch: batches[index]);
                    },
                  );
                }

                // Phone view: Natural list (Guarantees ZERO overflows)
                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: batches.length,
                  itemBuilder: (context, index) {
                    return PWThorBatchCard(batch: batches[index]);
                  },
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildPromoBanner() {
    final promo = _featuredPromos[_currentBannerIndex];

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [promo['color1'], promo['color2']],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: PWThorColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        promo['tag'],
                        style: const TextStyle(
                          color: Colors.amber,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      promo['title'],
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      promo['sub'],
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.school_rounded,
                  color: Colors.white70,
                  size: 26,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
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
                      fontSize: 14.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              Row(
                children: List.generate(_featuredPromos.length, (i) {
                  return GestureDetector(
                    onTap: () => setState(() => _currentBannerIndex = i),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2.5),
                      width: _currentBannerIndex == i ? 16 : 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: _currentBannerIndex == i ? Colors.white : Colors.white38,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
