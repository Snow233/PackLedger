///|
fn read(text : String) -> Json raise {
  @json.parse(text[:])
}

///|
test "the order delta and the warehouse delta have opposite signs" {
  let doc = read(compare("20", "10", "3", "4", "200"))
  assert_true(
    doc
    is {
      "before": 200,
      "size": 12,
      "staged": 200,
      "cases": {
        "after": 240,
        "delta": 40,
        "stagedDelta": -40,
        "packed": "20 箱",
        ..
      },
      "loose": {
        "after": 200,
        "delta": 0,
        "stagedDelta": 0,
        "packed": "16 箱 + 2 盒 + 2 件",
        ..
      },
      "whole": { "remainder": 8, "shortfall": 4, .. },
      ..
    },
  )
}

///|
test "an exact whole case, a surplus and explicit zeros" {
  assert_true(
    read(compare("18", "10", "3", "4", "190"))
    is {
      "whole": { "after": 180, "packed": "15 箱", "stagedDelta": 10, .. },
      ..
    },
  )
  assert_true(
    read(compare("0", "10", "3", "4", "0"))
    is {
      "cases": { "after": 0, "packed": "0 箱", .. },
      "whole": { "after": 0, .. },
      ..
    },
  )
}

///|
test "no implicit rounding, missing inputs, zero or overflowing factors" {
  for
    token in [
      "", "+1", " 2", "-1", "0.1", "1e2", "0x10", "2_5", "2147483648", "十",
    ] {
    assert_true(
      read(compare(token, "10", "2", "3", "200")) is { "error": _, .. },
    )
    assert_true(
      read(compare("20", "10", "2", "3", token)) is { "error": _, .. },
    )
  }
  assert_true(read(compare("20", "0", "2", "3", "0")) is { "error": _, .. })
  assert_true(read(compare("20", "1", "0", "3", "0")) is { "error": _, .. })
  assert_true(read(compare("20", "1", "1", "0", "0")) is { "error": _, .. })
  assert_true(
    read(compare("20", "1", "2147483647", "2", "0")) is { "error": _, .. },
  )
  assert_true(
    read(compare("2147483647", "2", "1", "2", "0")) is { "error": _, .. },
  )
}

///|
test "overflowing one policy does not hide an independent feasible policy" {
  assert_true(
    read(compare("2147483647", "1", "1", "2", "0"))
    is {
      "cases": { "error": _, .. },
      "loose": { "after": 2147483647, "stagedDelta": -2147483647, .. },
      "whole": { "remainder": 1, "shortfall": 1, .. },
      ..
    },
  )
}
