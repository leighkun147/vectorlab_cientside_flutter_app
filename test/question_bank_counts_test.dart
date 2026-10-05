import 'package:flutter_test/flutter_test.dart';

import 'package:vectorlab_cientside_flutter_app/data/question_bank_counts.dart';

void main() {
  final bank = {
    'version': 1,
    'grades': {
      '10': {
        'biology': {
          'Unit 1 Cells': {
            '1.1 Cell theory': 12,
            '1.2 Organelles': 8,
          },
          'Unit 2 Genetics': {
            '2.1 DNA': 20,
          },
        },
        'mathematics': {
          'Unit 1 Relations': {
            '1.1 Relations': {
              '1.1.1 Domain': 5,
              '1.1.2 Range': 7,
            },
          },
        },
      },
    },
  };

  test('countAvailableFromBank sums chapter and subchapter', () {
    expect(
      countAvailableFromBank(
        bank: bank,
        grade: 10,
        subject: 'biology',
        chapter: 'Unit 1 Cells',
      ),
      20,
    );
    expect(
      countAvailableFromBank(
        bank: bank,
        grade: 10,
        subject: 'biology',
        chapter: 'Unit 1 Cells',
        subChapter: '1.2 Organelles',
      ),
      8,
    );
  });

  test('countAvailableFromBank sums nested hub leaves', () {
    expect(
      countAvailableFromBank(
        bank: bank,
        grade: '10',
        subject: 'mathematics',
        chapter: 'Unit 1 Relations',
        subChapter: '1.1 Relations',
      ),
      12,
    );
  });

  test('countAvailableFromBank returns 0 when bank missing', () {
    expect(
      countAvailableFromBank(
        bank: null,
        grade: 10,
        subject: 'biology',
        chapter: 'Unit 1 Cells',
      ),
      0,
    );
  });
}
