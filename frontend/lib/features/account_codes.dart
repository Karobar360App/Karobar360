String accountCodeForId(
  Iterable<String> databaseIds,
  String databaseId, {
  required String prefix,
}) =>
    accountCodesById(databaseIds, prefix: prefix)[databaseId] ??
    (throw StateError('Account ID is not present in the database result.'));

Map<String, String> accountCodesById(
  Iterable<String> databaseIds, {
  required String prefix,
}) {
  final sortedIds = databaseIds.toList()..sort();
  return {
    for (var index = 0; index < sortedIds.length; index++)
      sortedIds[index]: '$prefix-${1001 + index}',
  };
}
