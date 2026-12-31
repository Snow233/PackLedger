///|
test "mixed orders remain in source order, including repeated SKUs" {
  let (out, status) = batch(
    (
      #|[
      #| {"sku":"A","cases":20,"old":10,"inner":3,"boxes":4,"keep":"cases","policy":"whole"},
      #| {"sku":"B","cases":20,"old":10,"inner":3,"boxes":4,"keep":"pieces","policy":"whole"},
      #| null,
      #| {"sku":"B","cases":20,"old":10,"inner":3,"boxes":4,"keep":"pieces","policy":"loose"}
      #|]
    ),
  )
  assert_true(status == 1)
  guard out is { "accepted": 2, "blocked": 2, "rows": Array([a, b, c, d]), .. } else {
    fail("unexpected totals")
  }
  assert_true(
    a
    is {
      "row": 1,
      "sku": "A",
      "ok": true,
      "plan": { "before": 200, "after": 240, "delta": 40, .. },
      ..
    },
  )
  assert_true(
    b
    is {
      "row": 2,
      "sku": "B",
      "ok": false,
      "error": { "code": "split_required", "remainder": 8, "shortfall": 4, .. },
      ..
    },
  )
  assert_true(
    c
    is {
      "row": 3,
      "sku": Null,
      "error": { "code": "type", "field": "$", .. },
      ..
    },
  )
  assert_true(
    d
    is {
      "row": 4,
      "sku": "B",
      "plan": {
        "after": 200,
        "proposal": Array(
          [
            { "unit": "箱", "count": 16, .. },
            { "unit": "盒", "count": 2, .. },
            { "unit": "piece", "count": 2, .. },
          ],
        ),
        ..
      },
      ..
    },
  )
}

///|
test "invalid documents cannot produce partial results" {
  for text in ["", "[", "[]", "{}", "[{\"sku\":\"A\",\"sku\":\"B\"}]"] {
    let (doc, status) = batch(text)
    assert_true(status == 2 && doc is { "error": _, .. })
  }
}

///|
test "reject coerced, rounded, fractional or unsafe quantities" {
  for
    token in [
      "\"10\"", "1.0", "1e1", "true", "null", "[]", "{}", "-1", "2147483648", "0.9999999999999999999999",
    ] {
    let (doc, status) = batch("[{\"sku\":\"A\",\"cases\":" + token + "}]")
    assert_true(
      status == 1 &&
      doc is { "rows": Array([{ "error": { "field": "cases", .. }, .. }]), .. },
    )
  }
}

///|
test "field errors, invalid SKU and factor overflow are distinct" {
  let (doc, status) = batch(
    (
      #|[
      #| {"sku":"C","case":2},
      #| {"sku":"C","cases":2},
      #| {"sku":"C","cases":2,"old":0},
      #| {"sku":"C","cases":2,"old":1,"inner":1,"boxes":1,"keep":"x","policy":"whole"},
      #| {"sku":"C ","cases":2,"old":1,"inner":1,"boxes":1,"keep":"cases","policy":"whole"},
      #| {"sku":"C","cases":2,"old":1,"inner":2147483647,"boxes":2,"keep":"cases","policy":"whole"}
      #|]
    ),
  )
  assert_true(status == 1)
  guard doc is { "blocked": 6, "rows": Array([a, b, c, d, e, f]), .. } else {
    fail("missing errors")
  }
  assert_true(a is { "error": { "code": "unknown", "field": "case", .. }, .. })
  assert_true(b is { "error": { "code": "missing", "field": "old", .. }, .. })
  assert_true(c is { "error": { "code": "range", "field": "old", .. }, .. })
  assert_true(d is { "error": { "code": "choice", "field": "keep", .. }, .. })
  assert_true(e is { "error": { "code": "invalid_sku", .. }, .. })
  assert_true(f is { "error": { "code": "overflow", .. }, .. })
}

///|
test "explicit zero is valid and distinct from missing input" {
  let (doc, status) = batch(
    (
      #|[{"sku":"零","cases":0,"old":2,"inner":2,"boxes":4,"keep":"cases","policy":"whole"}]
    ),
  )
  assert_true(
    status == 0 &&
    doc
    is {
      "accepted": 1,
      "rows": Array(
        [{ "plan": { "proposal": Array([{ "count": 0, .. }]), .. }, .. }],
      ),
      ..
    },
  )
}

///|
test "missing SKU, wrong label type and unsupported policy have row diagnostics" {
  let (document, status) = batch(
    (
      #|[
      #| {"cases":9},
      #| {"sku":123},
      #| {"sku":"004","cases":2,"old":10,"inner":2,"boxes":4,"keep":"pieces","policy":"exact"},
      #| {"sku":"005","cases":2,"old":10,"inner":2,"boxes":5,"keep":"pieces","policy":"whole"}
      #|]
    ),
  )
  guard document is { "rows": Array([a, b, c, d]), "blocked": 3, .. } else {
    fail("expected four rows")
  }
  assert_true(status == 1)
  assert_true(
    a is { "sku": Null, "error": { "field": "sku", "code": "missing", .. }, .. },
  )
  assert_true(
    b is { "sku": Null, "error": { "field": "sku", "code": "type", .. }, .. },
  )
  assert_true(
    c
    is {
      "sku": "004",
      "error": { "field": "policy", "code": "choice", .. },
      ..
    },
  )
  assert_true(d is { "sku": "005", "ok": true, .. })
}
