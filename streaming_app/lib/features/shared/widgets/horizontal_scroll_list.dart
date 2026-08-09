import 'package:palm_tv/core/constants/theme_extension.dart';
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';

class HorizontalScrollList extends StatelessWidget {
  final String? title;
  final List<Widget> children;
  final EdgeInsets padding;
  final ScrollController? scrollController;
  final VoidCallback? onSeeAll;

  /// Approximate width of each child + trailing gap (for cacheExtent).
  final double itemExtentHint;

  /// Total height of the horizontal list viewport (thumb + title + padding).
  final double? listHeight;

  const HorizontalScrollList({
    super.key,
    this.title,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    this.scrollController,
    this.onSeeAll,
    this.itemExtentHint = 160,
    this.listHeight,
  });

  @override
  Widget build(BuildContext context) {
    // Default VideoCard: 210 thumb + 8 gap + ~40 title (2 lines) + vertical padding.
    final height = listHeight ?? (210 + 8 + 40 + padding.vertical);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 16, bottom: 12),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    color: AppColors.primaryAccent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title!,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: context.textPrimary,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: onSeeAll ?? () {},
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'See All',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: onSeeAll != null
                              ? AppColors.primaryAccent
                              : context.textTertiary,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: onSeeAll != null
                            ? AppColors.primaryAccent
                            : context.textTertiary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        SizedBox(
          height: height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            controller: scrollController,
            physics: const BouncingScrollPhysics(),
            padding: padding,
            itemCount: children.length,
            cacheExtent: itemExtentHint * 4,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              return Align(
                alignment: Alignment.topCenter,
                child: children[index],
              );
            },
          ),
        ),
      ],
    );
  }
}
