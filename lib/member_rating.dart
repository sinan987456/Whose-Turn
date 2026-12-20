class MemberRatingSummary {
  const MemberRatingSummary({required this.average, required this.count});

  const MemberRatingSummary.empty() : average = 0, count = 0;

  final double average;
  final int count;

  factory MemberRatingSummary.fromProfileData(Object? profileData) {
    if (profileData is! Map) return const MemberRatingSummary.empty();

    final rawTotal = profileData['ratingTotal'];
    final rawCount = profileData['ratingCount'];
    if (rawTotal is! num || rawCount is! num) {
      return const MemberRatingSummary.empty();
    }

    final total = rawTotal.toDouble();
    final count = rawCount.toInt();
    if (count <= 0 || total < count || total > count * 5) {
      return const MemberRatingSummary.empty();
    }

    return MemberRatingSummary(average: total / count, count: count);
  }
}

int compareMemberRecommendations({
  required String leftName,
  required MemberRatingSummary leftRating,
  required String rightName,
  required MemberRatingSummary rightRating,
}) {
  if (leftRating.count == 0 && rightRating.count != 0) return 1;
  if (rightRating.count == 0 && leftRating.count != 0) return -1;

  final averageComparison = rightRating.average.compareTo(leftRating.average);
  if (averageComparison != 0) return averageComparison;

  final countComparison = rightRating.count.compareTo(leftRating.count);
  if (countComparison != 0) return countComparison;

  return leftName.toLowerCase().compareTo(rightName.toLowerCase());
}
