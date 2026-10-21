/// Query for the current host snapshot.
///
/// System info is a singleton snapshot (no filter), so this query carries no
/// fields. It exists to keep the repository contract uniform: every read takes
/// an explicit query and returns a `Result`.
final class GetSystemInfoQuery {
  const GetSystemInfoQuery();
}
