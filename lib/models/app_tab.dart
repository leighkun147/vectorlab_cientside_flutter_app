import 'package:flutter/material.dart';

enum AppTab {
  study,
  community,
  leaderboard,
  exams,
  profile,
}

extension AppTabX on AppTab {
  String get label => switch (this) {
        AppTab.study => 'Study',
        AppTab.community => 'Community',
        AppTab.leaderboard => 'Rankings',
        AppTab.exams => 'Exams',
        AppTab.profile => 'Profile',
      };

  IconData get icon => switch (this) {
        AppTab.study => Icons.menu_book_outlined,
        AppTab.community => Icons.sports_mma_outlined,
        AppTab.leaderboard => Icons.emoji_events_outlined,
        AppTab.exams => Icons.assignment_outlined,
        AppTab.profile => Icons.person_outline,
      };

  IconData get activeIcon => switch (this) {
        AppTab.study => Icons.menu_book,
        AppTab.community => Icons.sports_mma,
        AppTab.leaderboard => Icons.emoji_events,
        AppTab.exams => Icons.assignment,
        AppTab.profile => Icons.person,
      };
}
