import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/src/lab/domain/semantic.dart';

String _nav(String metres) =>
    '{"domain":"navigation","direction":"left","distance_m":$metres}';

NavigationMessage _parseNav(String metres) =>
    parseMessage(_nav(metres)) as NavigationMessage;

void main() {
  group('distance_m whole-metre parsing', () {
    test('rejects fractional metres instead of rounding across a band', () {
      for (final input in ['49.9', '49.5', '200.1', '0.5', '150.25']) {
        expect(
          () => parseMessage(_nav(input)),
          throwsA(
            isA<MessageFormatException>().having(
              (e) => e.detail,
              'detail',
              allOf(contains('whole metres'), contains(input)),
            ),
          ),
          reason: input,
        );
      }
    });

    test('accepts integral JSON doubles as whole metres', () {
      final m = _parseNav('50.0');
      expect(m.metres, 50);
      expect(m.distance, DistanceBand.mid);
      expect(_parseNav('1e2').metres, 100);
      expect(_parseNav('100000.0').metres, 100000);
    });

    test('maps band boundaries exactly', () {
      const cases = {
        '0': DistanceBand.near,
        '49': DistanceBand.near,
        '50': DistanceBand.mid,
        '200': DistanceBand.mid,
        '201': DistanceBand.far,
        '100000': DistanceBand.far,
      };
      cases.forEach((input, band) {
        expect(_parseNav(input).distance, band, reason: input);
      });
    });

    test('still rejects out-of-range values', () {
      for (final input in ['-1', '100001', '100000.5', '"50"']) {
        expect(
          () => parseMessage(_nav(input)),
          throwsA(isA<MessageFormatException>()),
          reason: input,
        );
      }
    });

    test('encode then parse keeps metres and band', () {
      for (final input in ['0', '49', '49.0', '50', '200', '201', '100000']) {
        final first = _parseNav(input);
        final again = parseMessage(first.encode()) as NavigationMessage;
        expect(again, first, reason: input);
        expect(again.metres, first.metres, reason: input);
        expect(again.distance, first.distance, reason: input);
      }
    });
  });
}
