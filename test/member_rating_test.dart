import 'package:flutter_test/flutter_test.dart';
import 'package:sira_kimde/member_rating.dart';

void main() {
  group('MemberRatingSummary', () {
    test('calculates the average and count from stored totals', () {
      final summary = MemberRatingSummary.fromProfileData({
        'ratingTotal': 8,
        'ratingCount': 2,
      });

      expect(summary.average, 4);
      expect(summary.count, 2);
    });

    test('ignores malformed values and reports no ratings when empty', () {
      final summary = MemberRatingSummary.fromProfileData({
        'ratingTotal': 8,
        'ratingCount': 0,
      });

      expect(summary.average, 0);
      expect(summary.count, 0);
      expect(MemberRatingSummary.fromProfileData(null).count, 0);
    });
  });

  test(
    'ranks average first, rating count second, and unrated members last',
    () {
      final popular = MemberRatingSummary.fromProfileData({
        'ratingTotal': 12,
        'ratingCount': 3,
      });
      final higherAverage = MemberRatingSummary.fromProfileData({
        'ratingTotal': 9,
        'ratingCount': 2,
      });
      final equallyRated = MemberRatingSummary.fromProfileData({
        'ratingTotal': 8,
        'ratingCount': 2,
      });
      final unrated = const MemberRatingSummary.empty();

      expect(
        compareMemberRecommendations(
          leftName: 'Ada',
          leftRating: popular,
          rightName: 'Bora',
          rightRating: higherAverage,
        ),
        greaterThan(0),
      );
      expect(
        compareMemberRecommendations(
          leftName: 'Zeynep',
          leftRating: unrated,
          rightName: 'Bora',
          rightRating: higherAverage,
        ),
        greaterThan(0),
      );
      expect(
        compareMemberRecommendations(
          leftName: 'Zeynep',
          leftRating: popular,
          rightName: 'Bora',
          rightRating: equallyRated,
        ),
        lessThan(0),
      );
      expect(
        compareMemberRecommendations(
          leftName: 'Bora',
          leftRating: equallyRated,
          rightName: 'Ada',
          rightRating: equallyRated,
        ),
        greaterThan(0),
      );
    },
  );
}
