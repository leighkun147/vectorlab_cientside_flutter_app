import 'package:flutter/material.dart';

import '../core/theme/vl_colors.dart';

class SubjectMeta {
  const SubjectMeta({
    required this.label,
    required this.icon,
    required this.accent,
  });

  final String label;
  final IconData icon;
  final Color accent;
}

abstract final class SubjectMetaCatalog {
  static const Map<String, SubjectMeta> _map = {
    'biology': SubjectMeta(
      label: 'Biology',
      icon: Icons.biotech_outlined,
      accent: Color(0xFF34D399),
    ),
    'mathematics': SubjectMeta(
      label: 'Mathematics',
      icon: Icons.calculate_outlined,
      accent: Color(0xFF38BDF8),
    ),
    'physics': SubjectMeta(
      label: 'Physics',
      icon: Icons.bolt_outlined,
      accent: Color(0xFFFBBF24),
    ),
    'chemistry': SubjectMeta(
      label: 'Chemistry',
      icon: Icons.science_outlined,
      accent: Color(0xFFFB7185),
    ),
    'geography': SubjectMeta(
      label: 'Geography',
      icon: Icons.public_outlined,
      accent: Color(0xFF2DD4BF),
    ),
    'history': SubjectMeta(
      label: 'History',
      icon: Icons.account_balance_outlined,
      accent: Color(0xFFFB923C),
    ),
    'english': SubjectMeta(
      label: 'English',
      icon: Icons.menu_book_outlined,
      accent: Color(0xFFFB7185),
    ),
    'english_sat': SubjectMeta(
      label: 'English',
      icon: Icons.menu_book_outlined,
      accent: Color(0xFFFB7185),
    ),
    'economics': SubjectMeta(
      label: 'Economics',
      icon: Icons.trending_up,
      accent: Color(0xFF2DD4BF),
    ),
    'aptitude': SubjectMeta(
      label: 'Aptitude',
      icon: Icons.psychology_outlined,
      accent: Color(0xFFA78BFA),
    ),
    'reading_comprehension': SubjectMeta(
      label: 'Reading Comprehension',
      icon: Icons.chrome_reader_mode_outlined,
      accent: Color(0xFF38BDF8),
    ),
  };

  static SubjectMeta of(String key) {
    return _map[key] ??
        SubjectMeta(
          label: _titleCase(key),
          icon: Icons.bookmark_outline,
          accent: VlColors.hint,
        );
  }

  static String _titleCase(String key) {
    if (key.isEmpty) return key;
    return key[0].toUpperCase() + key.substring(1);
  }
}
