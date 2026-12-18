import 'package:domino_counter/detection_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('calculateTotalDots', () {
    test('sums valid d-0..d-6 tags and ignores invalid ones', () {
      final results = [
        {'tag': 'd-0'},
        {'tag': 'd-6'},
        {'tag': 'd-4'},
        {'tag': 'unknown'},
        {'tag': 'd-abc'},
        {'tag': null},
        {'tag': 5},
      ];
      expect(calculateTotalDots(results), 10);
    });

    test('returns 0 for empty results', () {
      expect(calculateTotalDots([]), 0);
    });
  });

  group('computeCropRect', () {
    test('centers crop box for matching portrait aspect ratio', () {
      final rect = computeCropRect(
        imageWidth: 1080,
        imageHeight: 1920,
        screenWidth: 360,
        screenHeight: 640,
      );
      expect(rect.width, 972);
      expect(rect.height, 288);
      expect(rect.x, 54);
      expect(rect.y, 816);
    });

    test('clamps crop box inside image bounds when screen is wider', () {
      final rect = computeCropRect(
        imageWidth: 400,
        imageHeight: 1000,
        screenWidth: 600,
        screenHeight: 400,
      );
      expect(rect.x, greaterThanOrEqualTo(0));
      expect(rect.y, greaterThanOrEqualTo(0));
      expect(rect.x + rect.width, lessThanOrEqualTo(400));
      expect(rect.y + rect.height, lessThanOrEqualTo(1000));
      expect(rect.width, greaterThan(0));
      expect(rect.height, greaterThan(0));
    });
  });
}
