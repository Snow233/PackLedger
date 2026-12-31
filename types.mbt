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
    InvalidName(field) => "请填写\{field}，首尾不要留空格"
    DuplicateUnit("piece") =>
      "piece 是基础单位。检查包装层级和散件上限是否重复填写"
    DuplicateUnit(u) => "单位「\{u}」重复了，每种单位只填一次"
    InvalidFactor("盒", n) => "每盒件数填了 \{n}，至少要填 1"
    InvalidFactor(u, n) =>
      "「\{u}」的包装倍率填了 \{n}，至少要填 1"
    UnknownUnit(u) => "这版包装里找不到「\{u}」，请核对单位名"
    UnknownInstruction =>
      "请先确认要保留的是总件数，还是箱、盒等包装的数量"
    ConflictingInstructions =>
      "这笔订单有多条换算要求。请确认后只留一条"
    SkuMismatch(want, got) =>
      "应为商品「\{want}」，表里填的是「\{got}」"
    RevisionMismatch(want, got) =>
      "应为版本「\{want}」，记录里写的是「\{got}」"
    RevisedInPlace(v) =>
      "「\{v}」下有两种箱规。换包装请另建新版本"
    EmptyLot => "缺少数量记录。数量为零时请填 0 件"
    NegativeAmount("piece", n) => "散件数填了 \{n}，不能小于 0"
    NegativeAmount(u, n) => "「\{u}」的数量填了 \{n}，不能小于 0"
    Overflow(u) =>
      "「\{u}」折算后会超过 2147483647 件，请查数量和包装倍率"
    InexactSource(u, rest) =>
      "原单按「\{u}」折算还余 \{rest} 件，先确认余下的货怎么发"
    SplitRequired(u, rest, gap) => {
      let start = match u {
        "箱" => "只发整箱"
        "盒" => "只发整盒"
        _ => "按「\{u}」整包发货"
      }
      "\{start}会余 \{rest} 件，再加 \{gap} 件才能装满。请确认能否拆包或换规格"
    }
  }
}
