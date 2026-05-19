import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playx/services/match_ocr/match_ocr_service.dart';

void main() {
  test('Match OCR fixture regression', () async {
    final fixtureDir = Directory('test/fixtures/scoreboard_ocr');
    expect(fixtureDir.existsSync(), isTrue);

    final service = MatchOcrService.offline();
    final files =
        fixtureDir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.toLowerCase().endsWith('.json'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));

    final entries = <Map<String, dynamic>>[];
    var fixturesWithScore = 0;

    for (final file in files) {
      final obj = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final blocks = (obj['blocks'] as List<dynamic>? ?? const []);

      final lines = <String>[];
      final geometry = <Map<String, dynamic>>[];

      for (final block in blocks.whereType<Map<String, dynamic>>()) {
        final blockLines = (block['lines'] as List<dynamic>? ?? const []);
        for (final line in blockLines.whereType<Map<String, dynamic>>()) {
          final text = (line['text'] as String? ?? '').trim();
          if (text.isEmpty) continue;

          final box =
              (line['bounding_box'] as Map<String, dynamic>? ?? const {});
          final left = (box['left'] as num?)?.toDouble() ?? 0;
          final top = (box['top'] as num?)?.toDouble() ?? 0;
          final right = (box['right'] as num?)?.toDouble() ?? left;
          final bottom = (box['bottom'] as num?)?.toDouble() ?? top;
          final width = (right - left).abs();
          final height = (bottom - top).abs();

          lines.add(text);
          geometry.add({
            'text': text,
            'left': left,
            'top': top,
            'right': right,
            'bottom': bottom,
            'width': width,
            'height': height,
            'centerX': left + width / 2,
            'centerY': top + height / 2,
          });
        }
      }

      final result = service.parseFromOcrLines(
        rawText: lines.join('\n'),
        ocrGeometryLines: geometry,
        lines: lines,
      );

      final leftScore = result.leftTeam.score;
      final rightScore = result.rightTeam.score;
      final hasScore = leftScore != null && rightScore != null;
      if (hasScore) {
        fixturesWithScore++;
      }

      entries.add({
        'fixture': file.uri.pathSegments.last,
        'score': hasScore ? '$leftScore:$rightScore' : null,
        'leftPlayers': result.leftTeam.players.length,
        'rightPlayers': result.rightTeam.players.length,
        'leftPlayersDetailed': result.leftTeam.players
            .map(
              (p) => {
                'nickname': p.nickname,
                'clanTag': p.clanTag,
                'money': p.stats.money,
                'kills': p.stats.kills,
                'deaths': p.stats.deaths,
                'assists': p.stats.assists,
                'score': p.stats.score,
                'ping': p.stats.ping,
              },
            )
            .toList(),
        'rightPlayersDetailed': result.rightTeam.players
            .map(
              (p) => {
                'nickname': p.nickname,
                'clanTag': p.clanTag,
                'money': p.stats.money,
                'kills': p.stats.kills,
                'deaths': p.stats.deaths,
                'assists': p.stats.assists,
                'score': p.stats.score,
                'ping': p.stats.ping,
              },
            )
            .toList(),
        'leftLabel': result.leftTeam.label,
        'rightLabel': result.rightTeam.label,
        'winnerLabel': result.winnerLabel,
        'map': result.mapName,
        'region': result.region,
        'confidence': result.confidence,
      });
    }

    final report = {
      'generated_at_utc': DateTime.now().toUtc().toIso8601String(),
      'fixtures_total': files.length,
      'fixtures_with_score': fixturesWithScore,
      'entries': entries,
    };

    final outFile = File('build/match_ocr_fixture_regression.json');
    outFile.parent.createSync(recursive: true);
    await outFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
    );

    print('MATCH_OCR_FIXTURE_REPORT: ${outFile.path}');
    print(
      'MATCH_OCR_FIXTURE_SUMMARY: total=${files.length}, with_score=$fixturesWithScore',
    );

    expect(entries, isNotEmpty);
  });
}
