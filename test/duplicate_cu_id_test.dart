import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:result_display_system/database/database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('duplicate CU ID handling without message_id error', () async {
    // 1. CU BCUEI111 connects
    const cu1Id = 'BCUEI111';
    await db.updateControlUnitTotalPolled(cu1Id, 400);

    // CAND-5, VOTES-3
    await db.upsertControlUnitResult(
      controlUnitIp: cu1Id,
      candidateName: 'CAND-5',
      voteCount: 3,
      messageId: '$cu1Id|CAND-5|3',
    );

    // 2. CU BCUEI113 connects
    const cu2Id = 'BCUEI113';
    await db.updateControlUnitTotalPolled(cu2Id, 380);

    // CAND-5, VOTES-11
    await db.upsertControlUnitResult(
      controlUnitIp: cu2Id,
      candidateName: 'CAND-5',
      voteCount: 11,
      messageId: '$cu2Id|CAND-5|11',
    );

    var cum = await db.getCumulativeResults();
    expect(cum['CAND-5'], 14); // 3 + 11 = 14

    // 3. Duplicate CU ID: BCUEI111 sends CAND-5, VOTES-3 AGAIN
    await db.upsertControlUnitResult(
      controlUnitIp: cu1Id,
      candidateName: 'CAND-5',
      voteCount: 3,
      messageId: '$cu1Id|CAND-5|3',
    );

    // MUST NOT ADD 3 again! Should stay 14!
    cum = await db.getCumulativeResults();
    expect(cum['CAND-5'], 14, reason: 'Duplicate CU ID must not add to existing result');

    // 4. Duplicate CU ID: BCUEI111 updates CAND-5 to 8 votes
    await db.upsertControlUnitResult(
      controlUnitIp: cu1Id,
      candidateName: 'CAND-5',
      voteCount: 8,
      messageId: '$cu1Id|CAND-5|8',
    );

    // Must adjust: 8 + 11 = 19
    cum = await db.getCumulativeResults();
    expect(cum['CAND-5'], 19, reason: 'Updated vote for old CU must adjust total by delta');

    // Control units count must still be 2
    final allCus = await db.getAllControlUnits();
    expect(allCus.length, 2);

    // All results map check
    final allResults = await db.getAllCuCandidateResults();
    expect(allResults[cu1Id]!['CAND-5'], 8);
    expect(allResults[cu2Id]!['CAND-5'], 11);
  });
}
