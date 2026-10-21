import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/query/query.dart';

void main() {
  group('Query primitives', () {
    test('FindAllQuery stores filter, limit and offset', () {
      final q = FindAllQuery<int>(where: (e) => e > 2, limit: 5, offset: 1);
      expect(q.where!(3), isTrue);
      expect(q.where!(1), isFalse);
      expect(q.limit, 5);
      expect(q.offset, 1);
    });

    test('FindAllQuery defaults are null', () {
      const q = FindAllQuery<int>();
      expect(q.where, isNull);
      expect(q.limit, isNull);
      expect(q.offset, isNull);
    });

    test('FindOneQuery stores predicate', () {
      final q = FindOneQuery<String>(where: (s) => s == 'a');
      expect(q.where!('a'), isTrue);
      expect(q.where!('b'), isFalse);
    });

    test('FindOneQuery default predicate is null', () {
      const q = FindOneQuery<String>();
      expect(q.where, isNull);
    });

    test('ExistByQuery stores predicate', () {
      final q = ExistByQuery<double>(where: (d) => d > 0);
      expect(q.where(1.5), isTrue);
      expect(q.where(-1), isFalse);
    });

    test('SaveCommand stores value', () {
      const q = SaveCommand<int>(7);
      expect(q.value, 7);
    });

    test('DeleteCommand stores predicate', () {
      final q = DeleteCommand<int>(where: (e) => e == 0);
      expect(q.where(0), isTrue);
      expect(q.where(1), isFalse);
    });
  });
}
