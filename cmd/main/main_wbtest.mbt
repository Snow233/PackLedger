///|
test "CLI choices are explicit" {
  assert_true(decide(20, 10, 3, 4, "case", "whole") is Err(_))
  assert_true(decide(20, 10, 3, 4, "cases", "maybe") is Err(_))
  assert_true(decide(20, 10, 3, 4, "pieces", "whole") is Err(_))
  assert_true(decide(-1, 10, 3, 4, "cases", "whole") is Err(_))
  guard decide(20, 10, 3, 4, "cases", "whole") is Ok(a) else {
    fail("expected 20 cases")
  }
  assert_true(a.after == 240)
  guard decide(21, 10, 3, 4, "pieces", "loose") is Ok(b) else {
    fail("expected mixed plan")
  }
  assert_true(b.after == 210 && b.proposal.amounts.length() == 2)
}

///|
test "the three demo outcomes are reproducible as separate commands" {
  let (all, status) = command(["packledger"])
  assert_true(status == 0)
  for
    item in [
      ("cases", "whole", 0, "应发 240 件"),
      ("pieces", "loose", 0, "16 箱 + 2 盒 + 2 件"),
      ("pieces", "whole", 1, "余 8 件，再加 4 件"),
    ] {
    let (keep, policy, code, expected) = item
    let (output, actual) = command(["app", "20", "10", "3", "4", keep, policy])
    assert_true(
      actual == code && output.contains(expected) && all.contains(output),
    )
  }
  assert_true(command([]) == (all, 0))
}

///|
test "usage errors identify the field without turning the order into zero" {
  let (help, status) = command(["app", "--help"])
  assert_true(status == 0 && help.contains("pieces loose"))
  assert_true(command(["app", "20"]) == (help, 2))
  for raw in ["", "-1", "2.0", "2e2", "1_0", " 2", "2147483648"] {
    let (reason, code) = command(["app", "1", "10", raw, "4", "pieces", "whole"])
    assert_true(code == 2 && reason.contains("新每盒件数"))
  }
  for item in [("case", "whole"), ("pieces", "partial")] {
    let (keep, policy) = item
    let (_, code) = command(["app", "1", "10", "2", "4", keep, policy])
    assert_true(code == 2)
  }
  let (zero, code) = command(["app", "0", "10", "2", "4", "pieces", "whole"])
  assert_true(code == 0 && zero.contains("应发 0 件"))
}
