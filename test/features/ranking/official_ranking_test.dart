import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/friends/domain/friends_domain.dart';
import 'package:limit_breaker/features/ranking/domain/official_ranking.dart';

void main() {
  test('OfficialRanking parses numeric strings, categories and date', () {
    final ranking = OfficialRanking.fromJson({
      'totalScore': '42.5',
      'baseScore': 40,
      'achievementPoints': '25',
      'achievementBonus': '2.5',
      'provisional': true,
      'stage': {'metal': 'gold', 'number': '2'},
      'categories': [
        {'sport': 'running', 'weightPercent': '75', 'score': '30.5'},
        'invalid',
      ],
      'calculatedAt': '2026-10-01T12:00:00Z',
    });
    expect(ranking.totalScore, 42.5);
    expect(ranking.baseScore, 40);
    expect(ranking.achievementPoints, 25);
    expect(ranking.achievementBonus, 2.5);
    expect(ranking.provisional, isTrue);
    expect(ranking.stage.displayLabel, 'Ouro 2');
    expect(ranking.categories, hasLength(1));
    expect(ranking.categories.single.label, 'Corrida');
    expect(ranking.categories.single.score, 30.5);
    expect(ranking.calculatedAt, DateTime.utc(2026, 10, 1, 12));
    expect(ranking.hasScore, isTrue);

    final empty = OfficialRanking.fromJson({});
    expect(empty.hasScore, isFalse);
    expect(empty.stage.displayLabel, 'Sem estágio');
    expect(empty.categories, isEmpty);
    expect(empty.calculatedAt, isNull);
  });

  test('stage and localized sport/metal labels', () {
    expect(
      StageInfo.fromJson({'label': 'Lenda', 'metal': 'iron'}).displayLabel,
      'Lenda',
    );
    expect(StageInfo.fromJson({'metal': 'silver'}).displayLabel, 'Prata');
    expect(metalLabelPt(' DIAMOND '), 'Diamante');
    expect(metalLabelPt('custom'), 'custom');
    expect(sportLabelPt('bike'), 'Ciclismo');
    expect(sportLabelPt('martial_arts'), 'Artes marciais');
    expect(sportLabelPt('trail_running'), 'Trail running');
    expect(sportLabelPt(''), 'Modalidade');
  });

  test('official friend rank uses score, streak, then insertion order', () {
    FriendEntry entry(String id, double score, int streak) => FriendEntry(
      profileId: id,
      displayName: id,
      username: id,
      workoutsLast30Days: 0,
      streakDays: streak,
      totalScore: score,
    );
    final ranked = rankFriendsOfficial(entry('me', 10, 2), [
      entry('a', 20, 0),
      entry('b', 10, 3),
      entry('c', 10, 2),
    ]);
    expect(ranked.map((r) => r.entry.profileId), ['a', 'b', 'me', 'c']);
    expect(ranked.map((r) => r.position), [1, 2, 3, 4]);
    expect(ranked[2].isMe, isTrue);
  });

  test('ProgressSummary accepts missing and malformed fields', () {
    final empty = ProgressSummary.fromJson({});
    expect(empty.name, '');
    expect(empty.totalScore, 0);
    expect(empty.sports, isEmpty);
    expect(empty.weeks, isEmpty);
    expect(empty.stage.displayLabel, 'Sem estágio');

    final progress = ProgressSummary.fromJson({
      'username': 'ana',
      'streakDays': '4',
      'sports': [
        {'sport': 'swimming', 'weightPercent': '25'},
        9,
      ],
      'weeks': [
        {'weekStart': '2026-10-05', 'workouts': '3'},
        {'weekStart': 'invalid', 'workouts': null},
      ],
    });
    expect(progress.name, 'ana');
    expect(progress.streakDays, 4);
    expect(progress.sports.single.label, 'Natação');
    expect(progress.weeks.first.workouts, 3);
    expect(progress.weeks.last.weekStart, isNull);
    expect(progress.weeks.last.workouts, 0);
  });

  test('alignWeeks pads short lists and keeps last eight of long lists', () {
    WeekCount week(int count) => WeekCount(weekStart: null, workouts: count);
    final short = alignWeeks([week(2)], [week(3), week(4)]);
    expect(short, hasLength(8));
    expect(short.first, (mine: 0, theirs: 0));
    expect(short[6], (mine: 0, theirs: 3));
    expect(short.last, (mine: 2, theirs: 4));
    final long = alignWeeks([for (var i = 0; i < 10; i++) week(i)], []);
    expect(long.map((w) => w.mine), [2, 3, 4, 5, 6, 7, 8, 9]);
  });

  test(
    'progress messages and weekly chart description are safe and complete',
    () {
      expect(
        progressErrorMessage('friend_not_found'),
        contains('não está mais'),
      );
      expect(progressErrorMessage('unauthorized'), contains('sessão expirou'));
      expect(
        progressErrorMessage('rate_limited'),
        contains('Muitas tentativas'),
      );
      expect(progressErrorMessage('raw server data'), isNot(contains('raw')));
      expect(
        weeklyComparisonSemantics(
          myName: 'Você',
          theirName: 'Ana',
          weeks: [(mine: 2, theirs: 3), (mine: 0, theirs: 1)],
        ),
        'Treinos por semana nas últimas 2 semanas. '
        'semana 1: Você 2, Ana 3; semana 2: Você 0, Ana 1.',
      );
    },
  );
}
