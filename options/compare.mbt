///|
/// Independent, inclusive limits in pieces. The two fields cannot be negative.
#derive(Eq)
pub(all) struct Tolerance {
  short : Int32
  extra : Int32
}

///|
/// "Within" still requires consent to a different quantity.
/// Exact is a quantity match only, not authorization to change revision.
#derive(Eq)
pub(all) enum Decision {
  Exact
  Confirm
  OutsideTolerance
}

///|
/// Delta = candidate pieces minus the original request.
/// No candidate is a shipment or an edited order.
#derive(Eq)
pub(all) struct Candidate {
  packs : Int32
  pieces : Int32
  delta : Int32
  decision : Decision
}

///|
/// One exact candidate or the adjacent lower and upper counts, in that order.
/// An unrepresentable upper count is omitted and its required increment recorded.
#derive(Eq)
pub(all) struct Alternatives {
  revision : String
  pack_size : Int32
  choices : Array[Candidate]
  overflow_gap : Int32?
}

///|
#derive(Eq)
pub(all) struct Comparison {
  sku : String
  requested : Int32
  ship_unit : String
  versions : Array[Alternatives]
}

///|
/// Target errors carry the zero-based index of the first invalid candidate.
#derive(Eq)
pub(all) enum InputError {
  BadOrder(@packledger.Issue)
  NoAlternatives
  InvalidTolerance(Tolerance)
  BaseUnit
  DuplicateRevision(String)
  BadTarget(Int32, @packledger.Issue)
}

///|
fn decide(delta : Int32, tolerance : Tolerance) -> Decision {
  if delta == 0 {
    Exact
  } else if delta < -tolerance.short || delta > tolerance.extra {
    OutsideTolerance
  } else {
    Confirm
  }
}

///|
/// Ask the core planner for an exact WholeOnly decision. Its validated
/// remainder and gap are complements, so their sum is the pack size.
fn alternatives(
  revision : String,
  requested : Int32,
  rest : Int32,
  gap : Int32,
  limit : Tolerance,
) -> Alternatives {
  let pack_size = rest + gap
  let packs = requested / pack_size
  let choices : Array[Candidate] = [
    {
      packs,
      pieces: requested - rest,
      delta: -rest,
      decision: decide(-rest, limit),
    },
  ]
  let overflow_gap = if gap > 2147483647 - requested {
    Some(gap)
  } else {
    // rest > 0 implies pack_size >= 2, so packs+1 also fits Int32.
    choices.push({
      packs: packs + 1,
      pieces: requested + gap,
      delta: gap,
      decision: decide(gap, limit),
    })
    None
  }
  { revision, pack_size, choices, overflow_gap, }
}

///|
/// Compare several new packaging revisions without picking one or mutating
/// the order. A malformed candidate invalidates the whole comparison.
pub fn compare(
  previous : @packledger.Spec,
  order : @packledger.Lot,
  targets : Array[@packledger.Spec],
  ship_unit : String,
  tolerance : Tolerance,
) -> Result[Comparison, InputError] {
  if tolerance.short < 0 || tolerance.extra < 0 {
    return Err(InvalidTolerance(tolerance))
  }
  if targets.is_empty() {
    return Err(NoAlternatives)
  }
  if ship_unit == "piece" {
    return Err(BaseUnit)
  }
  let requested = match @packledger.pieces(previous, order) {
    Err(e) => return Err(BadOrder(e))
    Ok(n) => n
  }
  let seen : Map[String, Bool] = Map([])
  seen[previous.revision] = true
  let versions : Array[Alternatives] = []
  for i, target in targets {
    let revision = target.revision
    let evaluated = @packledger.plan({
      previous,
      target,
      order,
      ship_unit,
      policy: WholeOnly,
      instructions: [KeepPieces],
    })
    let entry : Alternatives = match evaluated {
      Ok(p) =>
        {
          revision,
          pack_size: p.ship_factor,
          choices: [
            {
              packs: requested / p.ship_factor,
              pieces: requested,
              delta: 0,
              decision: decide(0, tolerance),
            },
          ],
          overflow_gap: None,
        }
      Err(SplitRequired(_, rest, gap)) =>
        alternatives(revision, requested, rest, gap, tolerance)
      Err(e) => return Err(BadTarget(i, e))
    }
    if seen.contains(revision) {
      return Err(DuplicateRevision(revision))
    }
    seen[revision] = true
    versions.push(entry)
  }
  Ok({ sku: previous.sku, requested, ship_unit, versions, })
}

///|
/// Human-readable notes for a review conversation. Never triggers a dispatch.
pub fn Comparison::summary(self : Comparison) -> String {
  let unit = self.ship_unit
  let lines = [
    "商品 \{self.sku}，原单 \{self.requested} 件。以下方案仅供复核。",
  ]
  for v in self.versions {
    lines.push("版本 \{v.revision}，每\{unit} \{v.pack_size} 件")
    for c in v.choices {
      let status = match c.decision {
        Exact => "件数相符，需确认版本"
        Confirm => "容差内，需客户确认"
        OutsideTolerance => "超出容差，不可采用"
      }
      let delta = if c.delta < 0 {
        "少 \{-c.delta} 件"
      } else if c.delta > 0 {
        "多 \{c.delta} 件"
      } else {
        "无差额"
      }
      lines.push(
        "  \{c.packs} \{unit}共 \{c.pieces} 件，\{delta}，\{status}",
      )
    }
    if v.overflow_gap is Some(gap) {
      lines.push(
        "  再加 \{gap} 件会超出计数上限，已排除向上方案",
      )
    }
  }
  lines.join("\n")
}
