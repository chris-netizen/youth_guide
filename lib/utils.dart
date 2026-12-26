int getDayOfYear(DateTime date) {
  final startOfYear = DateTime(date.year, 1, 1);
  return date.difference(startOfYear).inDays + 1;
}

String getOrdinal(int day) {
  if (day >= 11 && day <= 13) {
    return '${day}th';
  }
  switch (day % 10) {
    case 1:
      return '${day}st';
    case 2:
      return '${day}nd';
    case 3:
      return '${day}rd';
    default:
      return '${day}th';
  }
}

String shareDevotion({
  required int year,
  required String date,
  required String topic,
  required String text,
  required String memoryVerse,
  required String message,
  required String wisdomShot,
  required String prayer,
}) {
  // The year was hardcoded to 2025, so every devotional shared from the 2026 or
  // 2027 edition announced itself as the 2025 one.
  return '''
*METHODIST CHURCH NIGERIA*
*$year YOUNG MIND REFLECTION*
*$date*

*TOPIC:* $topic

*TEXT:* $text

*MEMORY VERSE:* $memoryVerse

*MESSAGE:* $message

*WISDOM SHOT:* $wisdomShot

*PRAYER:* $prayer
''';
}

class BibleVerseParser {
  static Map<String, String> parseVerse(String verse) {
    // Trim any extra whitespace
    verse = verse.trim();

    // Initialize variables for storing parts
    String reference = '';
    String content = '';

    // Regular expression to match bible references
    final referenceRegex = RegExp(
      r'^(?:\d*\s*[A-Za-z]+\s*\d+:\d+(?:[-,;]\d+)*)',
      caseSensitive: true,
    );

    // Find the reference match
    final referenceMatch = referenceRegex.firstMatch(verse);

    if (referenceMatch != null) {
      reference = referenceMatch.group(0)!.trim();

      // Get the content by removing the reference and any leading separators
      content =
          verse
              .substring(referenceMatch.end)
              .trim()
              .replaceFirst(RegExp(r'^[;:\s]+'), '')
              .trim();
    } else {
      // If no match found, return empty reference and full text as content
      content = verse;
    }

    return {'reference': reference, 'content': content};
  }

  // Helper method to clean up the verse text
  static String cleanVerseText(String verse) {
    return verse
        .trim()
        .replaceAll(
          RegExp(r'\s+'),
          ' ',
        ) // Replace multiple spaces with single space
        .replaceAll(
          RegExp(r'\s*([;:])\s*'),
          r'\1 ',
        ); // Ensure proper spacing around separators
  }
}

/// Bundled 2027 edition front-matter, used as the immediate default on first
/// launch and before an edition's metadata is fetched from Supabase.
class EditionDefaults {
  EditionDefaults._();

  static const int year = 2027;
  static const String title = '2027 Young Mind Reflection';
  static const String conferenceTheme =
      'Your SEASON OF DIVINE VISITATION has come.';
  static const String themeReference = 'John 5:8';
  static const String watchword =
      'Blessed be the Lord God of Israel, for He has visited us and accomplished redemption for His people';

  static const String foreword = '''Dearly beloved in the Lord, count it all joy that we made it to this year amidst numerous challenges that bedeviled our world, especially our country Nigeria. The Theme of this past year “I will fight for you” was released to the Church as a revelation of what the year had in stock. If the Lord had not been on our side, we would have been consumed. Hell was let loosed as the posterity of ‘Ishmael’ employed so many ways to overrun the descendants of ‘Isaac’ but God was faithful to His promises. Praise the Lord! The several challenges of our nation in the last one year were such that only God can save His church and His people. We bless God for His mercies upon us all.

The Directorate of Evangelism, the body that is constitutionally empowered to promote the spiritual development of the Church, is grateful to God for His enabling grace in coordinating and harmonizing divine resources to produce instructional materials for the edification of the body of Christ. The production of Publications like Discipleship Guide, Sunday Tonic, Young Mind Reflection, etcetera, is part of the strategies for accomplishing the core mandates of the Directorate. We bless God for the privilege to do this and we appreciate the leadership of the Church for counting us worthy to be vested with the responsibility.

The Theme of Conference for Methodist Church Nigeria in 2027 is “Your SEASON OF DIVINE VISITATION has come” (John 5:8). The scriptures of the Old and New Testaments are replete with instances of God visiting His people. The experience of the man in John 5:1 - 16, which is the main text for this year’s Conference Theme, was awful and hopeless. Thirty-eight years at the same spot with no solution in sight! No wonder he said ‘I have no man…’. And truly he would have died in that precarious condition if the Lord had not visited.

A divine visitation is a supernatural event where God, or His representative, directly intervenes in human affairs to bring about judgment, deliverance, or a significant shift in destiny. The purpose of divine visitation may be to terminate satanic manifestations or to fulfill an earlier word or promise of God (John 10:10).

A classic example of Divine visitation in the Old Testament is in Genesis 18 where the Lord, accompanied by two angels, visited Abraham near the great trees of Mamre. God tangibly appeared, shared a meal, and miraculously reaffirmed the promise that Abraham and his elderly wife, Sarah, would have a son. It happened exactly as it was pronounced. When the Divine visits, and intervene in, the affairs of mortals, miracle and testimonies would definitely follow. Divine visitation shall be the experience of every Methodist faithful in 2027, in Jesus name. Amen.

Beloved in Christ, I urge you to make time with God and obey Him totally as you participate actively in the systematic study of the Word of God, in the use of Adult Daily Reflections, Young Mind Reflections, Discipleship Guide and Sunday Tonic and other Church Publications. This will engender spiritual growth, and it would be a good way to appreciate the efforts of our contributors, editorial team, resource persons and the Directorate staff. Many of the studies and Reflections are tailored towards the central theme for the year.

My sincere gratitude to His Eminence Dr. Oliver Ali Aba, JP, Prelate, Methodist Church Nigeria, for his fatherly support and encouragement in all matters relating to Evangelism, Soul winning and spiritual development which are the core mandates of the Church.''';

  static const String forewordAuthor = '''Rt. Rev. Dr. Inyang Okon Effiong, JP
Connexional Secretary for Evangelism & Discipleship
Methodist Church Nigeria
Wesley House
21/22 Marina.
Lagos''';
}

class TextToSpeech {
  static const String textToSpeech = EditionDefaults.foreword;
}
