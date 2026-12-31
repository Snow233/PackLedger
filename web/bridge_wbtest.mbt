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

///|
test "structured counts carry both the base packing and complete replacement lots" {
  assert_true(
    read(compare("20", "10", "3", "4", "200"))
    is {
      "loose": { "pack": { "cases": 16, "boxes": 2, "pieces": 2, .. }, .. },
      ..
    },
  )
  assert_true(
    read(materials("200", "3", "4", "15", "4", "2", "loose"))
    is {
      "assigned": 194,
      "remaining": 6,
      "pack": { "cases": 15, "boxes": 4, "pieces": 2, .. },
      "alternatives": [
        { "unit": "箱", "add": 1, "limit": 16, "pack": { "boxes": 2, .. }, .. },
        { "unit": "盒", "add": 2, "limit": 6, .. },
        { "unit": "piece", "add": 6, "limit": 8, .. },
      ],
      ..
    },
  )
}

///|
test "policy disables tiers, invalid enabled limits and overflowing factors fail" {
  assert_true(
    read(materials("200", "3", "4", "16", "", "", "cases"))
    is { "assigned": 192, "remaining": 8, "alternatives": [], .. },
  )
  assert_true(
    read(materials("204", "3", "4", "16", "0", "", "boxes"))
    is {
      "alternatives": [
        { "unit": "箱", "add": 1, .. },
        { "unit": "盒", "add": 4, .. },
      ],
      ..
    },
  )
  for
    entry in [
      materials("200", "3", "4", "16", "", "", "loose"),
      materials("1", "3", "4", "1", "0", "0", "bad"),
      materials("4", "0", "4", "1", "1", "2", "loose"),
      materials("0", "2147483647", "4", "0", "0", "0", "cases"),
    ] {
    assert_true(read(entry) is { "error": _, .. })
  }
}

///|
test "dispatch replay reports sent, remaining, and a voided batch" {
  assert_true(
    read(dispatch("20", "10", "3", "4", "7", "5", "no"))
    is {
      "expected": 240,
      "sent": 144,
      "remaining": 96,
      "excess": 0,
      "active": ["dispatch-1", "dispatch-2"],
      "voided": [],
      ..
    },
  )
  assert_true(
    read(dispatch("20", "10", "3", "4", "7", "5", "yes"))
    is {
      "expected": 240,
      "sent": 84,
      "remaining": 156,
      "excess": 0,
      "active": ["dispatch-1"],
      "voided": ["dispatch-2"],
      ..
    },
  )
  assert_true(
    read(dispatch("20", "10", "3", "4", "21", "0", "no"))
    is { "expected": 240, "sent": 252, "remaining": 0, "excess": 12, .. },
  )
}

///|
test "whole carton previews use inclusive limits but never auto-select a change" {
  let pairs =
    #|[["3","4"],["5","4"]]
  let result = read(alternatives("20", "10", pairs, "7", "4"))
  assert_true(
    result
    is {
      "requested": 200,
      "versions": [
        {
          "size": 12,
          "choices": [
            { "pieces": 192, "delta": -8, "decision": "outside", .. },
            { "pieces": 204, "delta": 4, "decision": "confirm", .. },
          ],
          ..
        },
        {
          "size": 20,
          "choices": [{ "pieces": 200, "packs": 10, "decision": "exact", .. }],
          ..
        },
      ],
      ..
    },
  )
}

///|
test "reject bad candidate rows, unsafe factors, negative tolerance and overflow" {
  for
    text in [
      "",
      "[]",
      "[[]]",
      "[[1,2]]",
      (
        #|[["1","0"]]
      ),
      (
        #|[["1","2"],["2147483647","2"]]
      ),
      (
        #|[["10","2","1"]]
      ),
    ] {
    assert_true(
      read(alternatives("1", "10", text, "0", "0")) is { "error": _, .. },
    )
  }
  let pair =
    #|[["1","2"]]
  assert_true(
    read(alternatives("1", "10", pair, "-1", "0")) is { "error": _, .. },
  )
  assert_true(
    read(alternatives("2147483647", "2", pair, "0", "0")) is { "error": _, .. },
  )
  assert_true(
    read(alternatives("2147483647", "1", pair, "1", "1"))
    is {
      "versions": [
        {
          "overflowGap": 1,
          "choices": [{ "pieces": 2147483646, "decision": "confirm", .. }],
          ..
        },
      ],
      ..
    },
  )
}

///|
test "typed bridge returns a complete journal or diagnostics, including CSV mode" {
  let orders = "sku,from,to,cases,old,inner,boxes,keep,policy\nA,v1,v2,1,10,3,4,cases,whole"
  let log = "action,id,sku,revision,cases,boxes,pieces\n"
  let event = log + "send,t1,A,v2,1,0,0"
  assert_true(
    read(audit("dispatch", orders, log, "", "json"))
    is { "clear": false, "remaining": 12, .. },
  )
  assert_true(
    read(audit("dispatch", orders, event, "", "json"))
    is { "clear": true, "remaining": 0, .. },
  )
  assert_true(audit("dispatch", orders, event, "", "csv").contains("已发足"))
  assert_true(
    read(audit("dispatch", orders, event, "unexpected", "json"))
    is { "errors": [{ "code": "usage", .. }], .. },
  )
  assert_true(
    read(audit("dispatch", orders, log + "void,none,,,,,", "", "csv"))
    is { "errors": [{ "code": "unknown_record", .. }], .. },
  )
}

///|
test "inventory passes exactly three sheets and preserves an explicit zero" {
  let spec = "sku,revision,inner,boxes\nX,02,2,6"
  let head = "location,sku,revision,cases,boxes,pieces\n"
  let seen = head + "N,X,02,0,0,0"
  assert_true(
    read(audit("inventory", spec, seen, seen, "json"))
    is { "rows": [{ "code": "ok", "actual": 0, .. }], .. },
  )
  assert_true(
    read(audit("inventory", spec, seen, head, "json"))
    is { "rows": [{ "code": "uncounted", .. }], .. },
  )
  assert_true(
    read(audit("inventory", spec, seen, "", "json"))
    is { "errors": [{ "source": "counted", .. }], .. },
  )
}

///|
test "legacy dispatch and comparisons reject malformed quantities" {
  for
    doc in [
      dispatch("20", "10", "3", "4", "", "0", "no"),
      dispatch("20", "10", "0", "4", "7", "5", "no"),
      dispatch("20", "10", "3", "4", "7", "5", "maybe"),
      dispatch("20", "10", "3", "4", "2147483647", "0", "no"),
      alternatives("1", "0", "[]", "0", "0"),
    ] {
    assert_true(read(doc) is { "error": _, .. })
  }
}

///|
test "rechecking a clean second manifest still flags disappearing extras" {
  let request = "sku,from,to,cases,old,inner,boxes,keep,policy\nA,r1,r2,1,10,3,4,cases,whole"
  let second = "sku,revision,cases,boxes,pieces\nA,r2,1,0,0"
  let first = second + "\nB,r2,0,1,0"
  assert_true(
    read(recheck("order", request, "", first, second, "json"))
    is { "clear": false, "removed": 1, "current_blocked": 0, .. },
  )
  assert_true(
    read(recheck("order", request, "", "", second, "csv"))
    is { "errors": [{ "source": "previous_staged", .. }], .. },
  )
  let spec = "sku,revision,inner,boxes\nA,r2,3,4"
  let header = "location,sku,revision,cases,boxes,pieces\n"
  let book = header + "N,A,r2,1,0,0"
  assert_true(
    recheck("inventory", spec, book, header, book, "csv").contains("已解决"),
  )
  assert_true(
    read(recheck("inventory", spec, book, header, book, "json"))
    is { "clear": true, "resolved": 1, "previous_blocked": 1, .. },
  )
}
