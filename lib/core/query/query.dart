/// Repository query and command primitives.
///
/// Mirrors the backend `IQuery` / `FindAllQuery` / `FindOneQuery` / `SaveCommand`
/// abstractions: every repository read is expressed as a query, every write as
/// a command. Repositories expose narrow methods `findAll(query)`,
/// `findOne(query)`, `existsBy(query)`, `save(command)`, `delete(command)` and
/// return a `Result`.
library;

/// Base marker for all queries and commands over a box element of type [T].
sealed class Query<T> {
  const Query();
}

/// Read a (possibly filtered and paginated) collection of [T].
final class FindAllQuery<T> extends Query<T> {
  const FindAllQuery({this.where, this.limit, this.offset});

  /// Predicate applied to each element. `null` means "no filter".
  final bool Function(T element)? where;

  /// Maximum number of elements to return. `null` means "no limit".
  final int? limit;

  /// Number of elements to skip. `null` means "start from the beginning".
  final int? offset;
}

/// Read a single [T] matching [where]. `null` means "the first element".
final class FindOneQuery<T> extends Query<T> {
  const FindOneQuery({this.where});

  final bool Function(T element)? where;
}

/// Check whether any element satisfies [where].
final class ExistByQuery<T> extends Query<T> {
  const ExistByQuery({required this.where});

  final bool Function(T element) where;
}

/// Persist [value] (create or update).
final class SaveCommand<T> extends Query<T> {
  const SaveCommand(this.value);

  final T value;
}

/// Delete every element satisfying [where].
final class DeleteCommand<T> extends Query<T> {
  const DeleteCommand({required this.where});

  final bool Function(T element) where;
}
