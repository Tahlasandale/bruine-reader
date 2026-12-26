/// Découpage d'un paragraphe français en phrases, avec offsets sur le texte
/// d'origine. Fonction pure, testée dans test/sentence_splitter_test.dart.
/// Voir SPEC.md pour les cas limites traités.
library;

class SentenceSpan {
  final String text;
  final int startOffset;
  final int endOffset;
  const SentenceSpan(this.text, this.startOffset, this.endOffset);

  @override
  String toString() => 'SentenceSpan($startOffset, $endOffset, "$text")';
}

/// Abréviations qui ne terminent jamais une phrase (suivies d'un nom propre
/// ou d'un complément). Comparées en minuscules, sans le point final.
const _neverBreak = {
  'm',
  'mme',
  'mlle',
  'mmes',
  'mm',
  'dr',
  'pr',
  'me',
  'mgr',
  'st',
  'ste',
  'vol',
  'chap',
  'art',
  'fig',
  'cf',
  'ex',
  'p',
  'n',
  'no',
  'éd',
  'trad',
};

/// Abréviations qui terminent une phrase seulement si une majuscule suit.
const _breakBeforeCapital = {'etc', 'env', 'approx', 'av', 'apr', 'j.-c'};

bool _isUpper(String ch) => ch.toUpperCase() == ch && ch.toLowerCase() != ch;
bool _isDigit(String ch) => ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57;
bool _isSpace(String ch) =>
    ch == ' ' || ch == '\n' || ch == '\t' || ch == '\u00A0' || ch == '\u202F';

/// Mot (lettres, tirets, points internes) se terminant juste avant [dotIndex].
String _wordBefore(String s, int dotIndex) {
  var i = dotIndex - 1;
  while (i >= 0) {
    final ch = s[i];
    final isLetter = ch.toLowerCase() != ch.toUpperCase();
    if (!isLetter && ch != '-' && ch != '.') break;
    i--;
  }
  return s.substring(i + 1, dotIndex).toLowerCase();
}

List<SentenceSpan> splitSentences(String input) {
  final result = <SentenceSpan>[];
  final n = input.length;
  var start = 0;
  while (start < n && _isSpace(input[start])) {
    start++;
  }

  var i = start;
  while (i < n) {
    final ch = input[i];
    final isEllipsis =
        ch == '…' ||
        (ch == '.' && i + 2 < n && input[i + 1] == '.' && input[i + 2] == '.');
    final isFinal = ch == '.' || ch == '!' || ch == '?' || ch == '…';
    if (!isFinal) {
      i++;
      continue;
    }

    // Fin du groupe de ponctuation finale (ex. "?!", "...").
    var end = i + 1;
    if (isEllipsis && ch == '.') end = i + 3;
    while (end < n && (input[end] == '!' || input[end] == '?')) {
      end++;
    }

    // Guillemets / parenthèses fermants appartiennent à la phrase,
    // y compris avec l'espace typographique française (« Bonjour. »).
    var after = end;
    while (after < n && '»"”’)]'.contains(input[after])) {
      after++;
    }
    var probe = after;
    while (probe < n && _isSpace(input[probe])) {
      probe++;
    }
    if (probe > after && probe < n && '»”'.contains(input[probe])) {
      after = probe + 1;
      while (after < n && '»"”’)]'.contains(input[after])) {
        after++;
      }
    }

    // Prochain caractère significatif.
    var next = after;
    while (next < n && _isSpace(input[next])) {
      next++;
    }
    final atEnd = next >= n;
    final nextCh = atEnd ? '' : input[next];
    final nextIsUpper = !atEnd && _isUpper(nextCh);
    final nextIsDialogueDash = !atEnd && (nextCh == '—' || nextCh == '–');
    final nextIsOpeningQuote = !atEnd && (nextCh == '«' || nextCh == '"');

    var cut = false;
    if (atEnd) {
      cut = true;
    } else if (ch == '.' && !isEllipsis) {
      final word = _wordBefore(input, i);
      final prevCh = i > 0 ? input[i - 1] : '';
      final digitDotDigit = _isDigit(prevCh) && next == end && _isDigit(nextCh);
      if (digitDotDigit) {
        cut = false; // 3.5
      } else if (_neverBreak.contains(word)) {
        cut = false;
      } else if (word.length == 1 && _isUpper(prevCh)) {
        cut = false; // initiale : J. R. R. Tolkien
      } else if (_breakBeforeCapital.contains(word)) {
        cut = nextIsUpper || nextIsDialogueDash;
      } else {
        cut =
            nextIsUpper ||
            nextIsDialogueDash ||
            nextIsOpeningQuote ||
            _isDigit(nextCh);
      }
    } else if (isEllipsis) {
      cut = nextIsUpper || nextIsDialogueDash;
    } else {
      // ! ou ? : incise de dialogue si minuscule suit (« Viens-tu ? demanda-t-elle. »)
      cut = nextIsUpper || nextIsDialogueDash || nextIsOpeningQuote;
    }

    if (cut) {
      final text = input.substring(start, after).trim();
      if (text.isNotEmpty) {
        result.add(SentenceSpan(text, start, after));
      }
      start = next;
      i = next;
    } else {
      i = end;
    }
  }

  if (start < n) {
    final text = input.substring(start).trim();
    if (text.isNotEmpty) {
      result.add(SentenceSpan(text, start, n));
    }
  }
  return result;
}
