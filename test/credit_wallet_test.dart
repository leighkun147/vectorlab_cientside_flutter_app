import 'package:flutter_test/flutter_test.dart';
import 'package:vectorlab_cientside_flutter_app/data/credit_wallet.dart';

void main() {
  test('spends grant before the reserved chunk', () {
    final w = CreditWallet()
      ..availableGrantAmount = 5
      ..reservedCreditsRemaining = 20;
    w.applyLocalCreditReservation(8);
    expect(w.availableGrantAmount, 0);
    expect(w.pendingGrantSpent, 5);
    expect(w.reservedCreditsRemaining, 17);
    expect(w.pendingCreditsSpent, 8);
  });

  test('release restores grant before reserve', () {
    final w = CreditWallet()
      ..availableGrantAmount = 0
      ..pendingGrantSpent = 5
      ..reservedCreditsRemaining = 17
      ..pendingCreditsSpent = 8;
    w.releaseLocalCreditReservation(8);
    expect(w.availableGrantAmount, 5);
    expect(w.pendingGrantSpent, 0);
    expect(w.reservedCreditsRemaining, 20);
    expect(w.pendingCreditsSpent, 0);
  });

  test('syncs at 20 and peels only when the phone chunk is empty', () {
    final w = CreditWallet()
      ..pendingCreditsSpent = 20
      ..reservedCreditsRemaining = 4;
    final hold = w.resolveProfileSyncDecision(
      dbCreditsBalance: 100,
      force: true,
    );
    expect(hold.shouldSync, isTrue);
    expect(hold.shouldPeel, isFalse);

    w.reservedCreditsRemaining = 0;
    w.availableGrantAmount = 0;
    final peel = w.resolveProfileSyncDecision(
      dbCreditsBalance: 100,
      reserveReload: true,
    );
    expect(peel.shouldPeel, isTrue);
    final payload = w.buildSyncPayload(reserveReload: peel.shouldPeel);
    expect(payload['creditsSpent'], 20);
    expect(payload['reserveReload'], isTrue);
    expect(payload['pendingCreditsSpent'], 20);
  });

  test('does not peel when D1 is empty and the depleted flag is set', () {
    final w = CreditWallet()
      ..creditReserveDepleted = true
      ..creditReserveDepletedUntil = '2099-01-01T00:00:00.000Z'
      ..pendingCreditsSpent = 20;
    final d = w.resolveProfileSyncDecision(
      dbCreditsBalance: 0,
      reserveReload: true,
    );
    expect(d.depletedBlock, isTrue);
    expect(w.shouldBlockReserveReload(0), isTrue);
    expect(d.needPeel, isFalse);
  });

  test('same-month boot does not refill a spent local chunk', () {
    final w = CreditWallet()
      ..reservedCreditsRemaining = 3
      ..creditReserveMonthKey = '2026-10';
    w.applyCreditReserveFromBoot({
      'credits_balance': 80,
      'reserved_chunk': 20,
      'budget_month_key': '2026-10',
      'month_reset': false,
    });
    expect(w.reservedCreditsRemaining, 3);
  });

  test('month change accepts the server chunk', () {
    final w = CreditWallet()
      ..reservedCreditsRemaining = 3
      ..creditReserveMonthKey = '2026-09';
    w.applyCreditReserveFromBoot({
      'credits_balance': 100,
      'reserved_chunk': 20,
      'budget_month_key': '2026-10',
      'month_reset': true,
    });
    expect(w.reservedCreditsRemaining, 20);
    expect(w.creditReserveDepleted, isFalse);
  });

  test('display adds the local chunk on top of the D1 pool', () {
    final w = CreditWallet()..reservedCreditsRemaining = 12;
    final shown = w.creditsForDisplay({
      'credits_balance': 80,
      'allowance': 100,
      'tier_level': 'free',
    });
    expect(shown['remaining'], 92);
    expect(shown['monthly_remaining'], 92);
  });

  test('channel receipt expires and rejects an oversized TTL', () {
    final now = DateTime.utc(2026, 10, 4, 12);
    final w = CreditWallet()
      ..channelMemberUntil =
          now.millisecondsSinceEpoch + channelMemberTtlMs + 5000;
    expect(w.channelReceiptValid(now), isFalse);
    w.writeChannelReceipt(now);
    expect(w.channelReceiptValid(now), isTrue);
    expect(
      w.channelReceiptValid(now.add(const Duration(minutes: 2))),
      isFalse,
    );
  });
}
