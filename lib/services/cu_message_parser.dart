import 'package:flutter/foundation.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CU Poll Result model
//
// Represents one complete POLLRESULT block received from CU hardware.
// ─────────────────────────────────────────────────────────────────────────────

class CuPollResult {
  /// CU serial number extracted from the SLNUM line.
  /// Used as the unique device identifier for deduplication and DB storage.
  final String slNum;

  /// Raw timestamp string from the POLLRESULT line (e.g. 'PDT27-07-2S PST11-17-15,').
  final String pollDateTime;

  /// Raw poll end time string from the PET line (e.g. 'PET11-17-40').
  final String pollEndTime;

  /// Number of candidates as declared in the CANDIDATES line.
  final int totalCandidates;

  /// Total votes polled from the TOTALPOLLED,VOTES-N line.
  final int totalPolled;

  /// Map of candidate label → vote count.
  /// Keys are exactly as received, e.g. { 'CAND-1': 0, 'CAND-2': 5, ... }.
  final Map<String, int> candidateVotes;

  /// Deterministic dedup key: SLNUM + totalPolled + sorted candidate votes.
  /// Two identical poll blocks from the same CU produce the same key.
  final String dedupKey;

  const CuPollResult({
    required this.slNum,
    required this.pollDateTime,
    required this.pollEndTime,
    required this.totalCandidates,
    required this.totalPolled,
    required this.candidateVotes,
    required this.dedupKey,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// CU Message Parser
//
// Parses the plain-text, multi-line format sent by the CU (Raspberry Pi) hardware.
//
// Expected format (newline-delimited, terminates with 'END'):
//
//   POLLRESULT,PDT27-07-2S PST11-17-15,
//   PET11-17-40
//   SLNUM,BCUEI41061
//   CANDIDATES,16
//   TOTALPOLLED,VOTES-2
//   CAND-1,VOTES-0
//   CAND-2,VOTES-0
//   CAND-3,VOTES-0
//   CAND-4,VOTES-1
//   ...
//   END
//
// Protocol notes:
//   - The master sends 'TEXT\n' to trigger counting; CU then starts sending.
//   - 'END' terminates each complete poll result block.
//   - No JSON ACK/NACK is expected by the CU hardware.
// ─────────────────────────────────────────────────────────────────────────────

class CuMessageParser {
  CuMessageParser._(); // Prevent instantiation.

  /// Returns true if [line] marks the end of a POLLRESULT block
  /// (either bare 'END' or 'END,None' / 'END,...').
  static bool isEndLine(String line) =>
      line == 'END' || line.startsWith('END,');

  /// Parses a single 'CAND-N,VOTES-M' line into a candidate name & vote count,
  /// or returns null if [line] is not a candidate vote line.
  static MapEntry<String, int>? parseCandidateLine(String line) {
    if (!line.startsWith('CAND-')) return null;
    final comma = line.indexOf(',');
    if (comma == -1) return null;
    final candName = line.substring(0, comma).trim();
    if (candName.isEmpty) return null;
    final votes = _parseVotes(line.substring(comma + 1));
    return MapEntry(candName, votes);
  }

  /// Parse a complete raw block string (from POLLRESULT line through END).
  /// Returns a [CuPollResult] on success, or null if the block is malformed.
  static CuPollResult? parse(String block) {
    try {
      final lines = block
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();

      String pollDateTime = '';
      String pollEndTime = '';
      String slNum = '';
      int totalCandidates = 0;
      int totalPolled = 0;
      final candidateVotes = <String, int>{};

      for (final line in lines) {
        // Stop at END / END,None sentinel.
        if (isEndLine(line)) break;

        if (line.startsWith('POLLRESULT,')) {
          // POLLRESULT,PDT27-07-2S PST11-17-15,
          pollDateTime = line.substring('POLLRESULT,'.length).trim();
        } else if (line.startsWith('PET') || line.startsWith('PST')) {
          // PET11-17-40 or PST11-17-15,PET11-17-40
          pollEndTime = line;
        } else if (line.startsWith('SLNUM,')) {
          // SLNUM,BCUEI41061
          slNum = line.substring('SLNUM,'.length).trim();
        } else if (line.startsWith('CANDIDATES,')) {
          // CANDIDATES,16
          totalCandidates = _parseInt(line.substring('CANDIDATES,'.length));
        } else if (line.startsWith('TOTALPOLLED,')) {
          // TOTALPOLLED,VOTES-2
          totalPolled = _parseVotes(line.substring('TOTALPOLLED,'.length));
        } else {
          final candEntry = parseCandidateLine(line);
          if (candEntry != null) {
            candidateVotes[candEntry.key] = candEntry.value;
          }
        }
      }

      if (slNum.isEmpty) {
        debugPrint('[CuParser] Malformed block — missing SLNUM');
        return null;
      }

      return CuPollResult(
        slNum: slNum,
        pollDateTime: pollDateTime,
        pollEndTime: pollEndTime,
        totalCandidates: totalCandidates,
        totalPolled: totalPolled,
        candidateVotes: Map.unmodifiable(candidateVotes),
        dedupKey: _makeDedupKey(slNum, totalPolled, candidateVotes),
      );
    } catch (e, st) {
      debugPrint('[CuParser] Parse error: $e\n$st');
      return null;
    }
  }

  // ── Helpers ─────────────────────────────────────────────────────────────────

  /// Parse "VOTES-5" → 5, or a bare integer string → int.
  static int _parseVotes(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('VOTES-')) {
      return int.tryParse(trimmed.substring('VOTES-'.length)) ?? 0;
    }
    return int.tryParse(trimmed) ?? 0;
  }

  static int _parseInt(String raw) => int.tryParse(raw.trim()) ?? 0;

  /// Builds a stable dedup key from SLNUM + totalPolled + sorted candidate votes.
  /// Identical poll result blocks from the same physical CU produce the same key.
  static String _makeDedupKey(
    String slNum,
    int totalPolled,
    Map<String, int> votes,
  ) {
    final sortedVotes = votes.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final voteStr = sortedVotes.map((e) => '${e.key}:${e.value}').join(',');
    return '$slNum|$totalPolled|$voteStr';
  }
}

