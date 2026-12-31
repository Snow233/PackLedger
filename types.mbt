///|
/// One layer contains `count` copies of the preceding (smaller) layer.
/// Reuse the same type for quantities expressed in a named unit.
#derive(Eq)
pub(all) struct Quantity {
  unit : String
  count : Int32
}

///|
/// Layers run from smallest to largest, starting above the implicit piece.
#derive(Eq)
pub(all) struct Spec {
  sku : String
  revision : String
  layers : Array[Quantity]
}

///|
/// A tagged amount. Every quantity belongs to this SKU/revision pair.
#derive(Eq)
pub(all) struct Lot {
  sku : String
  revision : String
  amounts : Array[Quantity]
}

///|
/// State the invariant rather than guessing from a changed multiplier.
#derive(Eq)
pub(all) enum Invariant {
  KeepPieces
  KeepCount(String)
}

///|
/// Controls whether smaller units may appear below the shipping level.
#derive(Eq)
pub(all) enum Policy {
  WholeOnly
  AllowLoose
}

///|
/// Empty or multiple instructions require clarification.
#derive(Eq)
pub(all) struct Change {
  previous : Spec
  target : Spec
  order : Lot
  instructions : Array[Invariant]
  ship_unit : String
  policy : Policy
}

///|
/// Quantities and factors supporting the decision. Delta = new minus old.
/// The proposed lot is canonical, with larger non-empty units first.
#derive(Eq)
pub(all) struct Plan {
  before : Int32
  after : Int32
  delta : Int32
  kept : Quantity
  old_factor : Int32
  new_factor : Int32
  ship_factor : Int32
  proposal : Lot
}

///|
/// The two strings in a mismatch are the expected and observed identifiers.
#derive(Eq)
pub(all) enum Issue {
  InvalidName(String)
  DuplicateUnit(String)
  InvalidFactor(String, Int32)
  UnknownUnit(String)
  UnknownInstruction
  ConflictingInstructions
  SkuMismatch(String, String)
  RevisionMismatch(String, String)
  RevisedInPlace(String)
  EmptyLot
  NegativeAmount(String, Int32)
  Overflow(String)
  InexactSource(String, Int32)
  SplitRequired(String, Int32, Int32)
}

///|
/// Compact operator-facing explanation. Match on Issue for automated handling.
pub fn Issue::explain(self : Issue) -> String {
  match self {
    InvalidName(field) => "\{field}为空或含有首尾空白"
    DuplicateUnit(u) => "重复或保留的单位 \{u}"
    InvalidFactor(u, n) => "\{u} 的换算倍率 \{n} 必须为正整数"
    UnknownUnit(u) => "包装规格里没有单位 \{u}"
    UnknownInstruction =>
      "请确认保留总件数或某一包装层级的数量"
    ConflictingInstructions =>
      "收到多条约束，请确认唯一的保留量"
    SkuMismatch(want, got) => "要求商品 \{want}，收到 \{got}"
    RevisionMismatch(want, got) => "要求版本 \{want}，收到 \{got}"
    RevisedInPlace(v) => "版本 \{v} 对应多种箱规，须创建新版本"
    EmptyLot => "缺少数量明细，不能按 0 件处理"
    NegativeAmount(u, n) => "\{u} 的数量 \{n} 不能为负数"
    Overflow(u) => "换算 \{u} 时超过 2147483647 件"
    InexactSource(u, rest) =>
      "原单折成 \{u} 后余 \{rest} 件，无法确定保留量"
    SplitRequired(u, rest, gap) =>
      "按 \{u} 出货余 \{rest} 件，再加 \{gap} 件可凑整，须先确认"
  }
}
