///|
fn help() -> String {
  [
    "PackLedger  读入表格，核对订单、出库或库存", "moon run cmd/audit --target js -- [--csv] [--text] order 订单表 待发表",
    "moon run cmd/audit --target js -- [--csv] [--text] inventory 规格表 账面表 实盘表",
    "moon run cmd/audit --target js -- [--csv] [--text] dispatch 单行订单表 出库日志",
    "moon run cmd/audit --target js -- [--csv] [--text] recheck-order 订单表 上轮待发表 本轮待发表",
    "moon run cmd/audit --target js -- [--csv] [--text] recheck-inventory 规格表 账面表 上轮实盘表 本轮实盘表",
    "用 JS 后端时，传 UTF-8 文件路径。其中一张表可以用 - 从标准输入读取。\n加 --text 后，每个参数直接放一张表的全文，四个后端都能用。",
    "默认输出 JSON。加 --csv 后，报告写到标准输出，出错时 JSON 诊断写到标准错误。",
    "退出码  0 全部相符  1 已出报告，仍有待查项  2 输入有误，未出报告",
  ].join("\n")
}

///|
fn error(code : String, message : String, number : Int32) -> (String, Int32) {
  let value : Json = {
    "error": {
      "code": @json.to_json(code),
      "reason": @json.to_json(message),
      "input": @json.to_json(number),
    },
  }
  (value.stringify(), 2)
}

///|
#cfg(target="js")
extern "js" fn read_file(path : String) -> String =
  #| path => {
  #|   try {
  #|     const fs = process.getBuiltinModule('fs');
  #|     const data = fs.readFileSync(path === '-' ? 0 : path);
  #|     return new TextDecoder('utf-8', {fatal:true, ignoreBOM:true}).decode(data);
  #|   } catch { return "\0"; }
  #| }

///|
#cfg(target="js")
fn file_inputs(paths : Array[String]) -> Result[Array[String], (String, Int32)] {
  let sources = []
  let mut used = false
  for i, path in paths {
    if path == "-" {
      if used {
        return Err(
          error(
            "usage",
            "只有一张表能用 -，其余请填文件路径",
            i + 1,
          ),
        )
      }
      used = true
    }
  }
  for i, path in paths {
    let text = read_file(path)
    if text == "\u0000" {
      return Err(
        error(
          "input",
          "读不到这张表。请检查路径、读取权限和 UTF-8 编码",
          i + 1,
        ),
      )
    }
    sources.push(text)
  }
  Ok(sources)
}

///|
#cfg(not(target="js"))
fn file_inputs(
  _paths : Array[String],
) -> Result[Array[String], (String, Int32)] {
  Err(
    error(
      "usage", "读文件请加 --target js。直接传表格内容时加 --text",
      0,
    ),
  )
}

///|
fn command(args : Array[String]) -> (String, Int32) {
  if args == ["--help"] || args == ["-h"] {
    return (help(), 0)
  }
  let mut csv = false
  let mut inline = false
  let mut pos = 0
  for flag in args {
    match flag {
      "--csv" if !csv => csv = true
      "--text" if !inline => inline = true
      _ => break
    }
    pos += 1
  }
  guard args.get(pos) is Some(kind) &&
    @report.arity(kind) > 0 &&
    args.length() - pos - 1 == @report.arity(kind) else {
    return error("usage", help(), 0)
  }
  let inputs = args[pos + 1:].to_owned()
  if inline {
    return @report.run(kind, inputs, csv)
  }
  match file_inputs(inputs) {
    Ok(sheets) => @report.run(kind, sheets, csv)
    Err(e) => e
  }
}

///|
#cfg(target="js")
extern "js" fn finish(code : Int32) -> Unit =
  #| code => { process.exitCode = code; }

///|
#cfg(not(target="js"))
fn finish(code : Int32) -> Unit {
  if code != 0 {
    @env.exit(code)
  }
}

///|
#cfg(target="js")
fn arguments() -> Array[String] {
  @env.args()[2:].to_owned()
}

///|
#cfg(not(target="js"))
fn arguments() -> Array[String] {
  @env.args()[1:].to_owned()
}

///|
fn main {
  let args = arguments()
  let (output, status) = command(args)
  if status == 2 && args.contains("--csv") {
    eprintln(output)
  } else if output.has_suffix("\r\n") {
    println(output[:output.length() - 1])
  } else {
    println(output)
  }
  finish(status)
}
