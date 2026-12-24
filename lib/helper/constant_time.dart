/// Whether two secrets, MACs or digests are the same, in a time that does not
/// tell how much of them matched. Their length is not a secret.
bool constantTimeEquals(List<int> first, List<int> second) {
  if (first.length != second.length) return false;
  var difference = 0;
  for (var index = 0; index < first.length; index += 1) {
    difference |= first[index] ^ second[index];
  }
  return difference == 0;
}
