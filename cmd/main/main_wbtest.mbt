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
