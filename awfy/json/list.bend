# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/json.js
# (Are We Fast Yet, Json: a port of the minimal-json parser); deviations in
# awfy/README.md. The document at the end is json.js' RAP_BENCHMARK_MINIFIED,
# split into 200-character literals joined by ++.
# Licence: MIT (LICENSES/awfy-MIT, for the program it ports and its document).
#
# Json: parse a 25,820-character JSON document (a recorded RAP web-UI
# message) into JsonObject, JsonArray, JsonNumber, JsonString and literal
# values, then check that its "head" is an object and its "operations" an
# array of 156. The parser is the reference's recursive descent: its state,
# the input string and the index of `current`, is the rest of the input (a
# String, whose head is `current`), handed from reader to reader. A
# JsonObject keeps the reference's fields: names and values (Vectors, here
# lists built in order with their size) and the HashIndexTable (a 32-slot
# Array<U32> keyed by name length). A ParseException is a failure value that
# every reader passes up. The harness loop parses the document
# 2,000 x length(IO.args) times and prints what it verified.

import Base

# JsonValue: one constructor per class of the reference. JsonObject keeps the
# reference's three fields (the names and values Vectors, here lists built in
# order, with their size, and the HashIndexTable, a 32-slot Array<U32>);
# JsonArray its values Vector. JsonLiteral's three shared instances are three
# constructors.
type JsonValue is Type:
  JObject{names: List<&1, String>, values: List<&1, JsonValue>, size: U32, table: Array<U32>}
  JArray{values: List<&1, JsonValue>, size: U32}
  JNumber{string: String}
  JString{string: String}
  JNull{}
  JTrue{}
  JFalse{}

# A reader's answer: the value and the rest of the input (the Parser's
# `current` is the head of the rest), or a ParseException's message, which
# every reader passes up untouched, as the reference's throw would.
type Res is Type:
  Res{value: JsonValue, rest: String}
  RFail{message: String}

# A captured run of characters (the reference's startCapture .. endCapture),
# its length, and the rest of the input; or a ParseException's message.
type Cap is Data:
  Cap{text: String, len: U32, rest: String}
  CapFail{message: String}

# the members of an array being read: values in order, their count, the rest
type Elems is Type:
  Elems{values: List<&1, JsonValue>, size: U32, rest: String}
  EFail{message: String}

# the members of an object being read, with its HashIndexTable
type Members is Type:
  Members{names: List<&1, String>, values: List<&1, JsonValue>, size: U32, table: Array<U32>, rest: String}
  MFail{message: String}

def cap.cons(c: Char, r: Cap) -> Cap:
  match r:
    case Cap{text, len, rest}:
      Cap{SCon{c, text}, U32.inc(len), rest}
    case CapFail{m}:
      CapFail{m}

def cap.end(s: String) -> Cap:
  Cap{"", 0, s}

# skipWhiteSpace
def skip_ws(s: String) -> String:
  match s:
    case SCon{' ', t}:
      skip_ws(t)
    case SCon{'\t', t}:
      skip_ws(t)
    case SCon{'\n', t}:
      skip_ws(t)
    case SCon{'\r', t}:
      skip_ws(t)
    case s:
      s

# HashIndexTable
# --------------

# stringHash(name) & 31: the name's length times 1402589
def hash_slot(+len: U32) -> U32:
  U32.and(U32.mul(len, 1402589), 31)

# add(name, index): index + 1, or 0 (empty) past 254
def table.add(table: Array<U32>, +len: U32, +index: U32) -> Array<U32>:
  table[hash_slot(len)] <- Bool.pick(U32, U32.is_lt(index, 255), U32.and(U32.inc(index), 255), 0)

# Strings
# -------

# readStringInternal, after the opening quote: the characters up to the
# closing quote, escapes resolved (readEscape)
def read_chars(s: String) -> Cap:
  match s:
    case SCon{'"', t}:
      Cap{"", 0, t}
    case SCon{'\\', SCon{'"', t}}:
      cap.cons('"', read_chars(t))
    case SCon{'\\', SCon{'/', t}}:
      cap.cons('/', read_chars(t))
    case SCon{'\\', SCon{'\\', t}}:
      cap.cons('\\', read_chars(t))
    case SCon{'\\', SCon{'b', t}}:
      cap.cons(Chr{8}, read_chars(t))
    case SCon{'\\', SCon{'f', t}}:
      cap.cons(Chr{12}, read_chars(t))
    case SCon{'\\', SCon{'n', t}}:
      cap.cons('\n', read_chars(t))
    case SCon{'\\', SCon{'r', t}}:
      cap.cons('\r', read_chars(t))
    case SCon{'\\', SCon{'t', t}}:
      cap.cons('\t', read_chars(t))
    case SCon{'\\', t}:
      CapFail{"Expected valid escape sequence"}
    case SCon{c, t}:
      cap.cons(c, read_chars(t))
    case SNil{}:
      CapFail{"Unexpected end of input"}

# Numbers
# -------
# readNumber's capture, one def per stage; `k` is the stage after a run of
# digits

# while (readDigit())
def digits(~k: String -> Cap, s: String) -> Cap:
  match s:
    case SCon{'0', t}:
      cap.cons('0', digits(~k, t))
    case SCon{'1', t}:
      cap.cons('1', digits(~k, t))
    case SCon{'2', t}:
      cap.cons('2', digits(~k, t))
    case SCon{'3', t}:
      cap.cons('3', digits(~k, t))
    case SCon{'4', t}:
      cap.cons('4', digits(~k, t))
    case SCon{'5', t}:
      cap.cons('5', digits(~k, t))
    case SCon{'6', t}:
      cap.cons('6', digits(~k, t))
    case SCon{'7', t}:
      cap.cons('7', digits(~k, t))
    case SCon{'8', t}:
      cap.cons('8', digits(~k, t))
    case SCon{'9', t}:
      cap.cons('9', digits(~k, t))
    case s:
      k(s)

# if (!readDigit()) throw expected('digit'); while (readDigit())
def digit1(~k: String -> Cap, s: String) -> Cap:
  match s:
    case SCon{'0', t}:
      cap.cons('0', digits(~k, t))
    case SCon{'1', t}:
      cap.cons('1', digits(~k, t))
    case SCon{'2', t}:
      cap.cons('2', digits(~k, t))
    case SCon{'3', t}:
      cap.cons('3', digits(~k, t))
    case SCon{'4', t}:
      cap.cons('4', digits(~k, t))
    case SCon{'5', t}:
      cap.cons('5', digits(~k, t))
    case SCon{'6', t}:
      cap.cons('6', digits(~k, t))
    case SCon{'7', t}:
      cap.cons('7', digits(~k, t))
    case SCon{'8', t}:
      cap.cons('8', digits(~k, t))
    case SCon{'9', t}:
      cap.cons('9', digits(~k, t))
    case SNil{}:
      CapFail{"Unexpected end of input"}
    case s:
      CapFail{"Expected digit"}

# readExponent, after the e: an optional sign, then digits
def num.sign(s: String) -> Cap:
  match s:
    case SCon{'+', t}:
      cap.cons('+', digit1(~cap.end, t))
    case SCon{'-', t}:
      cap.cons('-', digit1(~cap.end, t))
    case s:
      digit1(~cap.end, s)

# readExponent
def num.exp(s: String) -> Cap:
  match s:
    case SCon{'e', t}:
      cap.cons('e', num.sign(t))
    case SCon{'E', t}:
      cap.cons('E', num.sign(t))
    case s:
      cap.end(s)

# readFraction, then readExponent
def num.frac(s: String) -> Cap:
  match s:
    case SCon{'.', t}:
      cap.cons('.', digit1(~num.exp, t))
    case s:
      num.exp(s)

# the first digit: a 0 stands alone, any other digit starts a run
def num.first(s: String, msg: String) -> Cap:
  match s:
    case SCon{'0', t}:
      cap.cons('0', num.frac(t))
    case SCon{'1', t}:
      cap.cons('1', digits(~num.frac, t))
    case SCon{'2', t}:
      cap.cons('2', digits(~num.frac, t))
    case SCon{'3', t}:
      cap.cons('3', digits(~num.frac, t))
    case SCon{'4', t}:
      cap.cons('4', digits(~num.frac, t))
    case SCon{'5', t}:
      cap.cons('5', digits(~num.frac, t))
    case SCon{'6', t}:
      cap.cons('6', digits(~num.frac, t))
    case SCon{'7', t}:
      cap.cons('7', digits(~num.frac, t))
    case SCon{'8', t}:
      cap.cons('8', digits(~num.frac, t))
    case SCon{'9', t}:
      cap.cons('9', digits(~num.frac, t))
    case SNil{}:
      CapFail{"Unexpected end of input"}
    case s:
      CapFail{msg}

def num.wrap(r: Cap) -> Res:
  match r:
    case Cap{text, len, rest}:
      Res{JNumber{text}, rest}
    case CapFail{m}:
      RFail{m}

def str.wrap(r: Cap) -> Res:
  match r:
    case Cap{text, len, rest}:
      Res{JString{text}, rest}
    case CapFail{m}:
      RFail{m}

# The recursive descent
# ---------------------
# readValue, readArray and readObject call each other on the rest of the
# input, which is not a structural part of their argument: @unsafe, as the
# reference's recursion is unbounded.

# readValue
@unsafe def read_value(s: String) -> Res:
  match s:
    case SCon{'n', SCon{'u', SCon{'l', SCon{'l', t}}}}:
      Res{JNull{}, t}
    case SCon{'t', SCon{'r', SCon{'u', SCon{'e', t}}}}:
      Res{JTrue{}, t}
    case SCon{'f', SCon{'a', SCon{'l', SCon{'s', SCon{'e', t}}}}}:
      Res{JFalse{}, t}
    case SCon{'n', t}:
      RFail{"Expected literal null"}
    case SCon{'t', t}:
      RFail{"Expected literal true"}
    case SCon{'f', t}:
      RFail{"Expected literal false"}
    case SCon{'"', t}:
      str.wrap(read_chars(t))
    case SCon{'[', t}:
      read_array(skip_ws(t))
    case SCon{'{', t}:
      read_object(skip_ws(t))
    case SCon{'-', t}:
      num.wrap(cap.cons('-', num.first(t, "Expected digit")))
    case SNil{}:
      RFail{"Unexpected end of input"}
    case s:
      num.wrap(num.first(s, "Expected value"))

# readArray, after the [ and white space
@unsafe def read_array(s: String) -> Res:
  match s:
    case SCon{']', t}:
      Res{JArray{[], 0}, t}
    case s:
      arr.close(arr.elems(s, 0))

# readArray's do .. while (readChar(',')): one value, then a comma and more
@unsafe def arr.elems(s: String, +n: U32) -> Elems:
  arr.elem(n, read_value(skip_ws(s)))

@unsafe def arr.elem(+n: U32, r: Res) -> Elems:
  match r:
    case Res{v, rest}:
      arr.next(v, n, skip_ws(rest))
    case RFail{m}:
      EFail{m}

@unsafe def arr.next(v: JsonValue, +n: U32, s: String) -> Elems:
  match s:
    case SCon{',', t}:
      arr.cons(v, arr.elems(t, U32.inc(n)))
    case s:
      Elems{[v], U32.inc(n), s}

def arr.cons(v: JsonValue, r: Elems) -> Elems:
  match r:
    case Elems{vs, k, rest}:
      Elems{v <> vs, k, rest}
    case EFail{m}:
      EFail{m}

# if (!readChar(']')) throw expected("',' or ']'")
def arr.close(r: Elems) -> Res:
  match r:
    case Elems{vs, k, SCon{']', t}}:
      Res{JArray{vs, k}, t}
    case Elems{vs, k, SNil{}}:
      RFail{"Unexpected end of input"}
    case Elems{vs, k, t}:
      RFail{"Expected ',' or ']'"}
    case EFail{m}:
      RFail{m}

# readObject, after the { and white space
@unsafe def read_object(s: String) -> Res:
  match s:
    case SCon{'}', t}:
      Res{JObject{[], [], 0, [0 : U32*32n]}, t}
    case s:
      obj.close(obj.members(s, 0, [0 : U32*32n]))

# readObject's do .. while (readChar(',')): readName, ':', readValue, then
# object.add(name, value), then a comma and more
@unsafe def obj.members(s: String, +n: U32, table: Array<U32>) -> Members:
  match s:
    case SCon{'"', t}:
      obj.name(n, table, read_chars(t))
    case SNil{}:
      MFail{"Unexpected end of input"}
    case s:
      MFail{"Expected name"}

@unsafe def obj.name(+n: U32, table: Array<U32>, r: Cap) -> Members:
  match r:
    case Cap{name, len, rest}:
      obj.colon(name, len, n, table, skip_ws(rest))
    case CapFail{m}:
      MFail{m}

@unsafe def obj.colon(name: String, +len: U32, +n: U32, table: Array<U32>, s: String) -> Members:
  match s:
    case SCon{':', t}:
      obj.value(name, len, n, table, read_value(skip_ws(t)))
    case SNil{}:
      MFail{"Unexpected end of input"}
    case s:
      MFail{"Expected ':'"}

@unsafe def obj.value(name: String, +len: U32, +n: U32, table: Array<U32>, r: Res) -> Members:
  match r:
    case Res{v, rest}:
      obj.next(name, v, n, table.add(table, len, n), skip_ws(rest))
    case RFail{m}:
      MFail{m}

@unsafe def obj.next(name: String, v: JsonValue, +n: U32, table: Array<U32>, s: String) -> Members:
  match s:
    case SCon{',', t}:
      obj.cons(name, v, obj.members(skip_ws(t), U32.inc(n), table))
    case s:
      Members{[name], [v], U32.inc(n), table, s}

def obj.cons(name: String, v: JsonValue, r: Members) -> Members:
  match r:
    case Members{ns, vs, k, table, rest}:
      Members{name <> ns, v <> vs, k, table, rest}
    case MFail{m}:
      MFail{m}

# if (!readChar('}')) throw expected("',' or '}'")
def obj.close(r: Members) -> Res:
  match r:
    case Members{ns, vs, k, table, SCon{'}', t}}:
      Res{JObject{ns, vs, k, table}, t}
    case Members{ns, vs, k, table, SNil{}}:
      RFail{"Unexpected end of input"}
    case Members{ns, vs, k, table, t}:
      RFail{"Expected ',' or '}'"}
    case MFail{m}:
      RFail{m}

# parse: one value between white space, then the end of the text
def parse.eot(v: JsonValue, s: String) -> Res:
  match s:
    case SNil{}:
      Res{v, SNil{}}
    case s:
      RFail{"Unexpected character"}

def parse.end(r: Res) -> Res:
  match r:
    case Res{v, rest}:
      parse.eot(v, skip_ws(rest))
    case RFail{m}:
      RFail{m}

@unsafe def parse(s: String) -> Res:
  parse.end(read_value(skip_ws(s)))

# Json.verifyResult
# -----------------

# what verifyResult asks of a value: is it an object, an array of what size
type Shape is Data:
  KObject{}
  KArray{size: U32}
  KOther{}
  KAbsent{}

def kind(v: JsonValue) -> JsonValue & Shape:
  match v:
    case JObject{ns, vs, k, t}:
      (JObject{ns, vs, k, t}, KObject{})
    case JArray{vs, +k}:
      (JArray{vs, k}, KArray{k})
    case v:
      (v, KOther{})

def at.cons(h: JsonValue, r: List<&1, JsonValue> & Shape) -> List<&1, JsonValue> & Shape:
  (t, k) = r
  (h <> t, k)

def at.here(t: List<&1, JsonValue>, r: JsonValue & Shape) -> List<&1, JsonValue> & Shape:
  (h, k) = r
  (h <> t, k)

# values.at(index), handing the list back
def at(vs: List<&1, JsonValue>, i: Nat) -> List<&1, JsonValue> & Shape:
  match vs i:
    case [] _:
      ([], KAbsent{})
    case h <> t 0n:
      at.here(t, kind(h))
    case h <> t 1n+p:
      at.cons(h, at(t, p))

def name.cons(h: String, r: List<&1, String> & Bool) -> List<&1, String> & Bool:
  (t, b) = r
  (h <> t, b)

# name === names.at(index), handing the list back
def name.is(ns: List<&1, String>, i: Nat, +name: String) -> List<&1, String> & Bool:
  match ns i:
    case [] _:
      ([], False{})
    case +h <> t 0n:
      (h <> t, String.eq(h, name))
    case h <> t 1n+p:
      name.cons(h, name.is(t, p, name))

type Got is Type:
  Got{names: List<&1, String>, values: List<&1, JsonValue>, table: Array<U32>, kind: Shape}

def get.fin(ns: List<&1, String>, table: Array<U32>, r: List<&1, JsonValue> & Shape) -> Got:
  (vs, k) = r
  Got{ns, vs, table, k}

def get.value(vs: List<&1, JsonValue>, table: Array<U32>, i: Nat, r: List<&1, String> & Bool) -> Got:
  match r:
    case (ns, True{}):
      get.fin(ns, table, at(vs, i))
    case (ns, False{}):
      Got{ns, vs, table, KAbsent{}}

def get.found(ns: List<&1, String>, vs: List<&1, JsonValue>, table: Array<U32>, +name: String, +i: Nat, absent: Bool) -> Got:
  match absent:
    case True{}:
      Got{ns, vs, table, KAbsent{}}
    case False{}:
      get.value(vs, table, i, name.is(ns, i, name))

def get.slot(ns: List<&1, String>, vs: List<&1, JsonValue>, +name: String, r: Array<U32> & U32) -> Got:
  (table, +e) = r
  +i = U32.to_nat(U32.sub(U32.and(e, 255), 1))
  get.found(ns, vs, table, name, i, U32.is_zero(U32.and(e, 255)))

# JsonObject.get(name), through indexOf and the HashIndexTable; the
# reference throws 'not implemented' where this answers KAbsent
def get(ns: List<&1, String>, vs: List<&1, JsonValue>, table: Array<U32>, +name: String) -> Got:
  get.slot(ns, vs, name, table[hash_slot(U32.from_nat(String.length(name)))])

def verify.ops(g: Got) -> Bool:
  match g:
    case Got{ns, vs, table, KArray{+n}}:
      U32.is_eq(n, 156)
    case Got{ns, vs, table, k}:
      False{}

def verify.head(g: Got) -> Bool:
  match g:
    case Got{ns, vs, table, KObject{}}:
      verify.ops(get(ns, vs, table, "operations"))
    case Got{ns, vs, table, k}:
      False{}

def verify(r: Res) -> Bool:
  match r:
    case Res{JObject{ns, vs, k, table}, rest}:
      verify.head(get(ns, vs, table, "head"))
    case r:
      False{}

def run(n: Nat, +doc: String, ok: Bool) -> Bool:
  match n:
    case 0n:
      ok
    case 1n+p:
      run(p, doc, verify(parse(doc)) && ok)

def report(ok: Bool) -> String:
  Bool.pick(String, ok, "head is an object, operations an array of 156", "incorrect result")

# The document the reference parses, RAP_BENCHMARK_MINIFIED, as a literal
def RAP_BENCHMARK_MINIFIED() -> String:
  "{\"head\":{\"requestCounter\":4},\"operations\":[[\"destroy\",\"w54\"],[\"set\",\"w2\",{\"activeControl\":\"w99\"}],[\"set\",\"w21\",{\"customVariant\":\"variant_navigation\"}],[\"set\",\"w28\",{\"customVariant\":\"variant_selected\"}" ++
  "],[\"set\",\"w53\",{\"children\":[\"w95\"]}],[\"create\",\"w95\",\"rwt.widgets.Composite\",{\"parent\":\"w53\",\"style\":[\"NONE\"],\"bounds\":[0,0,1008,586],\"children\":[\"w96\",\"w97\"],\"tabIndex\":-1,\"clientArea\":[0,0,1008,586]" ++
  "}],[\"create\",\"w96\",\"rwt.widgets.Label\",{\"parent\":\"w95\",\"style\":[\"NONE\"],\"bounds\":[10,30,112,26],\"tabIndex\":-1,\"customVariant\":\"variant_pageHeadline\",\"text\":\"TableViewer\"}],[\"create\",\"w97\",\"rwt.widgets" ++
  ".Composite\",{\"parent\":\"w95\",\"style\":[\"NONE\"],\"bounds\":[0,61,1008,525],\"children\":[\"w98\",\"w99\",\"w226\",\"w228\"],\"tabIndex\":-1,\"clientArea\":[0,0,1008,525]}],[\"create\",\"w98\",\"rwt.widgets.Text\",{\"parent\":\"w" ++
  "97\",\"style\":[\"LEFT\",\"SINGLE\",\"BORDER\"],\"bounds\":[10,10,988,32],\"tabIndex\":22,\"activeKeys\":[\"#13\",\"#27\",\"#40\"]}],[\"listen\",\"w98\",{\"KeyDown\":true,\"Modify\":true}],[\"create\",\"w99\",\"rwt.widgets.Grid\",{\"par" ++
  "ent\":\"w97\",\"style\":[\"SINGLE\",\"BORDER\"],\"appearance\":\"table\",\"indentionWidth\":0,\"treeColumn\":-1,\"markupEnabled\":false}],[\"create\",\"w100\",\"rwt.widgets.ScrollBar\",{\"parent\":\"w99\",\"style\":[\"HORIZONTAL\"]}]" ++
  ",[\"create\",\"w101\",\"rwt.widgets.ScrollBar\",{\"parent\":\"w99\",\"style\":[\"VERTICAL\"]}],[\"set\",\"w99\",{\"bounds\":[10,52,988,402],\"children\":[],\"tabIndex\":23,\"activeKeys\":[\"CTRL+#70\",\"CTRL+#78\",\"CTRL+#82\",\"CTRL" ++
  "+#89\",\"CTRL+#83\",\"CTRL+#71\",\"CTRL+#69\"],\"cancelKeys\":[\"CTRL+#70\",\"CTRL+#78\",\"CTRL+#82\",\"CTRL+#89\",\"CTRL+#83\",\"CTRL+#71\",\"CTRL+#69\"]}],[\"listen\",\"w99\",{\"MouseDown\":true,\"MouseUp\":true,\"MouseDoubleClick" ++
  "\":true,\"KeyDown\":true}],[\"set\",\"w99\",{\"itemCount\":118,\"itemHeight\":28,\"itemMetrics\":[[0,0,50,3,0,3,44],[1,50,50,53,0,53,44],[2,100,140,103,0,103,134],[3,240,180,243,0,243,174],[4,420,50,423,0,423,44]," ++
  "[5,470,50,473,0,473,44]],\"columnCount\":6,\"headerHeight\":35,\"headerVisible\":true,\"linesVisible\":true,\"focusItem\":\"w108\",\"selection\":[\"w108\"]}],[\"listen\",\"w99\",{\"Selection\":true,\"DefaultSelection\":true}" ++
  "],[\"set\",\"w99\",{\"enableCellToolTip\":true}],[\"listen\",\"w100\",{\"Selection\":true}],[\"set\",\"w101\",{\"visibility\":true}],[\"listen\",\"w101\",{\"Selection\":true}],[\"create\",\"w102\",\"rwt.widgets.GridColumn\",{\"pare" ++
  "nt\":\"w99\",\"text\":\"Nr.\",\"width\":50,\"moveable\":true}],[\"listen\",\"w102\",{\"Selection\":true}],[\"create\",\"w103\",\"rwt.widgets.GridColumn\",{\"parent\":\"w99\",\"text\":\"Sym.\",\"index\":1,\"left\":50,\"width\":50,\"moveabl" ++
  "e\":true}],[\"listen\",\"w103\",{\"Selection\":true}],[\"create\",\"w104\",\"rwt.widgets.GridColumn\",{\"parent\":\"w99\",\"text\":\"Name\",\"index\":2,\"left\":100,\"width\":140,\"moveable\":true}],[\"listen\",\"w104\",{\"Selection\":" ++
  "true}],[\"create\",\"w105\",\"rwt.widgets.GridColumn\",{\"parent\":\"w99\",\"text\":\"Series\",\"index\":3,\"left\":240,\"width\":180,\"moveable\":true}],[\"listen\",\"w105\",{\"Selection\":true}],[\"create\",\"w106\",\"rwt.widgets.G" ++
  "ridColumn\",{\"parent\":\"w99\",\"text\":\"Group\",\"index\":4,\"left\":420,\"width\":50,\"moveable\":true}],[\"listen\",\"w106\",{\"Selection\":true}],[\"create\",\"w107\",\"rwt.widgets.GridColumn\",{\"parent\":\"w99\",\"text\":\"Perio" ++
  "d\",\"index\":5,\"left\":470,\"width\":50,\"moveable\":true}],[\"listen\",\"w107\",{\"Selection\":true}],[\"create\",\"w108\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":0,\"texts\":[\"1\",\"H\",\"Hydrogen\",\"Nonmetal\",\"1\",\"" ++
  "1\"],\"cellBackgrounds\":[null,null,null,[138,226,52,255],null,null]}],[\"create\",\"w109\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":1,\"texts\":[\"2\",\"He\",\"Helium\",\"Noble gas\",\"18\",\"1\"],\"cellBackgrounds\"" ++
  ":[null,null,null,[114,159,207,255],null,null]}],[\"create\",\"w110\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":2,\"texts\":[\"3\",\"Li\",\"Lithium\",\"Alkali metal\",\"1\",\"2\"],\"cellBackgrounds\":[null,null,null," ++
  "[239,41,41,255],null,null]}],[\"create\",\"w111\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":3,\"texts\":[\"4\",\"Be\",\"Beryllium\",\"Alkaline earth metal\",\"2\",\"2\"],\"cellBackgrounds\":[null,null,null,[233,185," ++
  "110,255],null,null]}],[\"create\",\"w112\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":4,\"texts\":[\"5\",\"B\",\"Boron\",\"Metalloid\",\"13\",\"2\"],\"cellBackgrounds\":[null,null,null,[156,159,153,255],null,null]}]," ++
  "[\"create\",\"w113\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":5,\"texts\":[\"6\",\"C\",\"Carbon\",\"Nonmetal\",\"14\",\"2\"],\"cellBackgrounds\":[null,null,null,[138,226,52,255],null,null]}],[\"create\",\"w114\",\"rwt.w" ++
  "idgets.GridItem\",{\"parent\":\"w99\",\"index\":6,\"texts\":[\"7\",\"N\",\"Nitrogen\",\"Nonmetal\",\"15\",\"2\"],\"cellBackgrounds\":[null,null,null,[138,226,52,255],null,null]}],[\"create\",\"w115\",\"rwt.widgets.GridItem\",{\"pa" ++
  "rent\":\"w99\",\"index\":7,\"texts\":[\"8\",\"O\",\"Oxygen\",\"Nonmetal\",\"16\",\"2\"],\"cellBackgrounds\":[null,null,null,[138,226,52,255],null,null]}],[\"create\",\"w116\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":8,\"" ++
  "texts\":[\"9\",\"F\",\"Fluorine\",\"Halogen\",\"17\",\"2\"],\"cellBackgrounds\":[null,null,null,[252,233,79,255],null,null]}],[\"create\",\"w117\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":9,\"texts\":[\"10\",\"Ne\",\"Neo" ++
  "n\",\"Noble gas\",\"18\",\"2\"],\"cellBackgrounds\":[null,null,null,[114,159,207,255],null,null]}],[\"create\",\"w118\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":10,\"texts\":[\"11\",\"Na\",\"Sodium\",\"Alkali metal\"," ++
  "\"1\",\"3\"],\"cellBackgrounds\":[null,null,null,[239,41,41,255],null,null]}],[\"create\",\"w119\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":11,\"texts\":[\"12\",\"Mg\",\"Magnesium\",\"Alkaline earth metal\",\"2\",\"3\"" ++
  "],\"cellBackgrounds\":[null,null,null,[233,185,110,255],null,null]}],[\"create\",\"w120\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":12,\"texts\":[\"13\",\"Al\",\"Aluminium\",\"Poor metal\",\"13\",\"3\"],\"cellBackgro" ++
  "unds\":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w121\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":13,\"texts\":[\"14\",\"Si\",\"Silicon\",\"Metalloid\",\"14\",\"3\"],\"cellBackgrounds\":[null,null," ++
  "null,[156,159,153,255],null,null]}],[\"create\",\"w122\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":14,\"texts\":[\"15\",\"P\",\"Phosphorus\",\"Nonmetal\",\"15\",\"3\"],\"cellBackgrounds\":[null,null,null,[138,226,52" ++
  ",255],null,null]}],[\"create\",\"w123\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":15,\"texts\":[\"16\",\"S\",\"Sulfur\",\"Nonmetal\",\"16\",\"3\"],\"cellBackgrounds\":[null,null,null,[138,226,52,255],null,null]}],[\"" ++
  "create\",\"w124\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":16,\"texts\":[\"17\",\"Cl\",\"Chlorine\",\"Halogen\",\"17\",\"3\"],\"cellBackgrounds\":[null,null,null,[252,233,79,255],null,null]}],[\"create\",\"w125\",\"rwt" ++
  ".widgets.GridItem\",{\"parent\":\"w99\",\"index\":17,\"texts\":[\"18\",\"Ar\",\"Argon\",\"Noble gas\",\"18\",\"3\"],\"cellBackgrounds\":[null,null,null,[114,159,207,255],null,null]}],[\"create\",\"w126\",\"rwt.widgets.GridItem\"," ++
  "{\"parent\":\"w99\",\"index\":18,\"texts\":[\"19\",\"K\",\"Potassium\",\"Alkali metal\",\"1\",\"4\"],\"cellBackgrounds\":[null,null,null,[239,41,41,255],null,null]}],[\"create\",\"w127\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\"," ++
  "\"index\":19,\"texts\":[\"20\",\"Ca\",\"Calcium\",\"Alkaline earth metal\",\"2\",\"4\"],\"cellBackgrounds\":[null,null,null,[233,185,110,255],null,null]}],[\"create\",\"w128\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\"" ++
  ":20,\"texts\":[\"21\",\"Sc\",\"Scandium\",\"Transition metal\",\"3\",\"4\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w129\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":21,\"texts\"" ++
  ":[\"22\",\"Ti\",\"Titanium\",\"Transition metal\",\"4\",\"4\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w130\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":22,\"texts\":[\"23\",\"V\"," ++
  "\"Vanadium\",\"Transition metal\",\"5\",\"4\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w131\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":23,\"texts\":[\"24\",\"Cr\",\"Chromium\"," ++
  "\"Transition metal\",\"6\",\"4\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w132\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":24,\"texts\":[\"25\",\"Mn\",\"Manganese\",\"Transitio" ++
  "n metal\",\"7\",\"4\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w133\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":25,\"texts\":[\"26\",\"Fe\",\"Iron\",\"Transition metal\",\"8\",\"4" ++
  "\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w134\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":26,\"texts\":[\"27\",\"Co\",\"Cobalt\",\"Transition metal\",\"9\",\"4\"],\"cellBackg" ++
  "rounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w135\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":27,\"texts\":[\"28\",\"Ni\",\"Nickel\",\"Transition metal\",\"10\",\"4\"],\"cellBackgrounds\":[nul" ++
  "l,null,null,[252,175,62,255],null,null]}],[\"create\",\"w136\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":28,\"texts\":[\"29\",\"Cu\",\"Copper\",\"Transition metal\",\"11\",\"4\"],\"cellBackgrounds\":[null,null,null," ++
  "[252,175,62,255],null,null]}],[\"create\",\"w137\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":29,\"texts\":[\"30\",\"Zn\",\"Zinc\",\"Transition metal\",\"12\",\"4\"],\"cellBackgrounds\":[null,null,null,[252,175,62,25" ++
  "5],null,null]}],[\"create\",\"w138\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":30,\"texts\":[\"31\",\"Ga\",\"Gallium\",\"Poor metal\",\"13\",\"4\"],\"cellBackgrounds\":[null,null,null,[238,238,236,255],null,null]}]," ++
  "[\"create\",\"w139\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":31,\"texts\":[\"32\",\"Ge\",\"Germanium\",\"Metalloid\",\"14\",\"4\"],\"cellBackgrounds\":[null,null,null,[156,159,153,255],null,null]}],[\"create\",\"w140" ++
  "\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":32,\"texts\":[\"33\",\"As\",\"Arsenic\",\"Metalloid\",\"15\",\"4\"],\"cellBackgrounds\":[null,null,null,[156,159,153,255],null,null]}],[\"create\",\"w141\",\"rwt.widgets.Gr" ++
  "idItem\",{\"parent\":\"w99\",\"index\":33,\"texts\":[\"34\",\"Se\",\"Selenium\",\"Nonmetal\",\"16\",\"4\"],\"cellBackgrounds\":[null,null,null,[138,226,52,255],null,null]}],[\"create\",\"w142\",\"rwt.widgets.GridItem\",{\"parent\":" ++
  "\"w99\",\"index\":34,\"texts\":[\"35\",\"Br\",\"Bromine\",\"Halogen\",\"17\",\"4\"],\"cellBackgrounds\":[null,null,null,[252,233,79,255],null,null]}],[\"create\",\"w143\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":35,\"te" ++
  "xts\":[\"36\",\"Kr\",\"Krypton\",\"Noble gas\",\"18\",\"4\"],\"cellBackgrounds\":[null,null,null,[114,159,207,255],null,null]}],[\"create\",\"w144\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":36,\"texts\":[\"37\",\"Rb\",\"" ++
  "Rubidium\",\"Alkali metal\",\"1\",\"5\"],\"cellBackgrounds\":[null,null,null,[239,41,41,255],null,null]}],[\"create\",\"w145\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":37,\"texts\":[\"38\",\"Sr\",\"Strontium\",\"Alka" ++
  "line earth metal\",\"2\",\"5\"],\"cellBackgrounds\":[null,null,null,[233,185,110,255],null,null]}],[\"create\",\"w146\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":38,\"texts\":[\"39\",\"Y\",\"Yttrium\",\"Transition m" ++
  "etal\",\"3\",\"5\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w147\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":39,\"texts\":[\"40\",\"Zr\",\"Zirconium\",\"Transition metal\",\"4\"," ++
  "\"5\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w148\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":40,\"texts\":[\"41\",\"Nb\",\"Niobium\",\"Transition metal\",\"5\",\"5\"],\"cellBa" ++
  "ckgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w149\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":41,\"texts\":[\"42\",\"Mo\",\"Molybdenum\",\"Transition metal\",\"6\",\"5\"],\"cellBackgrounds" ++
  "\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w150\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":42,\"texts\":[\"43\",\"Tc\",\"Technetium\",\"Transition metal\",\"7\",\"5\"],\"cellBackgrounds\":[null,n" ++
  "ull,null,[252,175,62,255],null,null]}],[\"create\",\"w151\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":43,\"texts\":[\"44\",\"Ru\",\"Ruthenium\",\"Transition metal\",\"8\",\"5\"],\"cellBackgrounds\":[null,null,null,[" ++
  "252,175,62,255],null,null]}],[\"create\",\"w152\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":44,\"texts\":[\"45\",\"Rh\",\"Rhodium\",\"Transition metal\",\"9\",\"5\"],\"cellBackgrounds\":[null,null,null,[252,175,62,2" ++
  "55],null,null]}],[\"create\",\"w153\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":45,\"texts\":[\"46\",\"Pd\",\"Palladium\",\"Transition metal\",\"10\",\"5\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null," ++
  "null]}],[\"create\",\"w154\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":46,\"texts\":[\"47\",\"Ag\",\"Silver\",\"Transition metal\",\"11\",\"5\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"cr" ++
  "eate\",\"w155\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":47,\"texts\":[\"48\",\"Cd\",\"Cadmium\",\"Transition metal\",\"12\",\"5\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w156" ++
  "\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":48,\"texts\":[\"49\",\"In\",\"Indium\",\"Poor metal\",\"13\",\"5\"],\"cellBackgrounds\":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w157\",\"rwt.widgets.Gr" ++
  "idItem\",{\"parent\":\"w99\",\"index\":49,\"texts\":[\"50\",\"Sn\",\"Tin\",\"Poor metal\",\"14\",\"5\"],\"cellBackgrounds\":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w158\",\"rwt.widgets.GridItem\",{\"parent\":\"w" ++
  "99\",\"index\":50,\"texts\":[\"51\",\"Sb\",\"Antimony\",\"Metalloid\",\"15\",\"5\"],\"cellBackgrounds\":[null,null,null,[156,159,153,255],null,null]}],[\"create\",\"w159\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":51,\"" ++
  "texts\":[\"52\",\"Te\",\"Tellurium\",\"Metalloid\",\"16\",\"5\"],\"cellBackgrounds\":[null,null,null,[156,159,153,255],null,null]}],[\"create\",\"w160\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":52,\"texts\":[\"53\",\"I" ++
  "\",\"Iodine\",\"Halogen\",\"17\",\"5\"],\"cellBackgrounds\":[null,null,null,[252,233,79,255],null,null]}],[\"create\",\"w161\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":53,\"texts\":[\"54\",\"Xe\",\"Xenon\",\"Noble gas\"" ++
  ",\"18\",\"5\"],\"cellBackgrounds\":[null,null,null,[114,159,207,255],null,null]}],[\"create\",\"w162\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":54,\"texts\":[\"55\",\"Cs\",\"Caesium\",\"Alkali metal\",\"1\",\"6\"],\"cel" ++
  "lBackgrounds\":[null,null,null,[239,41,41,255],null,null]}],[\"create\",\"w163\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":55,\"texts\":[\"56\",\"Ba\",\"Barium\",\"Alkaline earth metal\",\"2\",\"6\"],\"cellBackgroun" ++
  "ds\":[null,null,null,[233,185,110,255],null,null]}],[\"create\",\"w164\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":56,\"texts\":[\"57\",\"La\",\"Lanthanum\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null," ++
  "null,[173,127,168,255],null,null]}],[\"create\",\"w165\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":57,\"texts\":[\"58\",\"Ce\",\"Cerium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168," ++
  "255],null,null]}],[\"create\",\"w166\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":58,\"texts\":[\"59\",\"Pr\",\"Praseodymium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,nu" ++
  "ll]}],[\"create\",\"w167\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":59,\"texts\":[\"60\",\"Nd\",\"Neodymium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\"" ++
  ",\"w168\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":60,\"texts\":[\"61\",\"Pm\",\"Promethium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w169\",\"rwt.w" ++
  "idgets.GridItem\",{\"parent\":\"w99\",\"index\":61,\"texts\":[\"62\",\"Sm\",\"Samarium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w170\",\"rwt.widgets.GridItem\"" ++
  ",{\"parent\":\"w99\",\"index\":62,\"texts\":[\"63\",\"Eu\",\"Europium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w171\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\"" ++
  ",\"index\":63,\"texts\":[\"64\",\"Gd\",\"Gadolinium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w172\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":64,\"t" ++
  "exts\":[\"65\",\"Tb\",\"Terbium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w173\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":65,\"texts\":[\"66\",\"Dy\"," ++
  "\"Dysprosium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w174\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":66,\"texts\":[\"67\",\"Ho\",\"Holmium\",\"Lan" ++
  "thanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w175\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":67,\"texts\":[\"68\",\"Er\",\"Erbium\",\"Lanthanide\",\"3\",\"6\"]," ++
  "\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w176\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":68,\"texts\":[\"69\",\"Tm\",\"Thulium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\"" ++
  ":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w177\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":69,\"texts\":[\"70\",\"Yb\",\"Ytterbium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,nul" ++
  "l,[173,127,168,255],null,null]}],[\"create\",\"w178\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":70,\"texts\":[\"71\",\"Lu\",\"Lutetium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,2" ++
  "55],null,null]}],[\"create\",\"w179\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":71,\"texts\":[\"72\",\"Hf\",\"Hafnium\",\"Transition metal\",\"4\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,nul" ++
  "l]}],[\"create\",\"w180\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":72,\"texts\":[\"73\",\"Ta\",\"Tantalum\",\"Transition metal\",\"5\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"crea" ++
  "te\",\"w181\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":73,\"texts\":[\"74\",\"W\",\"Tungsten\",\"Transition metal\",\"6\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w182\",\"" ++
  "rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":74,\"texts\":[\"75\",\"Re\",\"Rhenium\",\"Transition metal\",\"7\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w183\",\"rwt.widgets." ++
  "GridItem\",{\"parent\":\"w99\",\"index\":75,\"texts\":[\"76\",\"Os\",\"Osmium\",\"Transition metal\",\"8\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w184\",\"rwt.widgets.GridItem\",{\"p" ++
  "arent\":\"w99\",\"index\":76,\"texts\":[\"77\",\"Ir\",\"Iridium\",\"Transition metal\",\"9\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w185\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\"" ++
  ",\"index\":77,\"texts\":[\"78\",\"Pt\",\"Platinum\",\"Transition metal\",\"10\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w186\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":7" ++
  "8,\"texts\":[\"79\",\"Au\",\"Gold\",\"Transition metal\",\"11\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w187\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":79,\"texts\":[\"80" ++
  "\",\"Hg\",\"Mercury\",\"Transition metal\",\"12\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w188\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":80,\"texts\":[\"81\",\"Tl\",\"Tha" ++
  "llium\",\"Poor metal\",\"13\",\"6\"],\"cellBackgrounds\":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w189\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":81,\"texts\":[\"82\",\"Pb\",\"Lead\",\"Poor metal\"" ++
  ",\"14\",\"6\"],\"cellBackgrounds\":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w190\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":82,\"texts\":[\"83\",\"Bi\",\"Bismuth\",\"Poor metal\",\"15\",\"6\"],\"cell" ++
  "Backgrounds\":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w191\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":83,\"texts\":[\"84\",\"Po\",\"Polonium\",\"Metalloid\",\"16\",\"6\"],\"cellBackgrounds\":[nu" ++
  "ll,null,null,[156,159,153,255],null,null]}],[\"create\",\"w192\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":84,\"texts\":[\"85\",\"At\",\"Astatine\",\"Halogen\",\"17\",\"6\"],\"cellBackgrounds\":[null,null,null,[252," ++
  "233,79,255],null,null]}],[\"create\",\"w193\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":85,\"texts\":[\"86\",\"Rn\",\"Radon\",\"Noble gas\",\"18\",\"6\"],\"cellBackgrounds\":[null,null,null,[114,159,207,255],null,nu" ++
  "ll]}],[\"create\",\"w194\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":86,\"texts\":[\"87\",\"Fr\",\"Francium\",\"Alkali metal\",\"1\",\"7\"],\"cellBackgrounds\":[null,null,null,[239,41,41,255],null,null]}],[\"create\"," ++
  "\"w195\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":87,\"texts\":[\"88\",\"Ra\",\"Radium\",\"Alkaline earth metal\",\"2\",\"7\"],\"cellBackgrounds\":[null,null,null,[233,185,110,255],null,null]}],[\"create\",\"w196\",\"" ++
  "rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":88,\"texts\":[\"89\",\"Ac\",\"Actinium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w197\",\"rwt.widgets.GridIt" ++
  "em\",{\"parent\":\"w99\",\"index\":89,\"texts\":[\"90\",\"Th\",\"Thorium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w198\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\"" ++
  ",\"index\":90,\"texts\":[\"91\",\"Pa\",\"Protactinium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w199\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":91,\"t" ++
  "exts\":[\"92\",\"U\",\"Uranium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w200\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":92,\"texts\":[\"93\",\"Np\",\"Ne" ++
  "ptunium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w201\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":93,\"texts\":[\"94\",\"Pu\",\"Plutonium\",\"Actinid" ++
  "e\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w202\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":94,\"texts\":[\"95\",\"Am\",\"Americium\",\"Actinide\",\"3\",\"7\"],\"cell" ++
  "Backgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w203\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":95,\"texts\":[\"96\",\"Cm\",\"Curium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,n" ++
  "ull,null,[173,127,168,255],null,null]}],[\"create\",\"w204\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":96,\"texts\":[\"97\",\"Bk\",\"Berkelium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127" ++
  ",168,255],null,null]}],[\"create\",\"w205\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":97,\"texts\":[\"98\",\"Cf\",\"Californium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null," ++
  "null]}],[\"create\",\"w206\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":98,\"texts\":[\"99\",\"Es\",\"Einsteinium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"creat" ++
  "e\",\"w207\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":99,\"texts\":[\"100\",\"Fm\",\"Fermium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w208\",\"rwt.wid" ++
  "gets.GridItem\",{\"parent\":\"w99\",\"index\":100,\"texts\":[\"101\",\"Md\",\"Mendelevium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w209\",\"rwt.widgets.GridItem" ++
  "\",{\"parent\":\"w99\",\"index\":101,\"texts\":[\"102\",\"No\",\"Nobelium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w210\",\"rwt.widgets.GridItem\",{\"parent\":\"w99" ++
  "\",\"index\":102,\"texts\":[\"103\",\"Lr\",\"Lawrencium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w211\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":103," ++
  "\"texts\":[\"104\",\"Rf\",\"Rutherfordium\",\"Transition metal\",\"4\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w212\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":104,\"tex" ++
  "ts\":[\"105\",\"Db\",\"Dubnium\",\"Transition metal\",\"5\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w213\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":105,\"texts\":[\"106\"" ++
  ",\"Sg\",\"Seaborgium\",\"Transition metal\",\"6\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w214\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":106,\"texts\":[\"107\",\"Bh\",\"" ++
  "Bohrium\",\"Transition metal\",\"7\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w215\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":107,\"texts\":[\"108\",\"Hs\",\"Hassium\",\"" ++
  "Transition metal\",\"8\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w216\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":108,\"texts\":[\"109\",\"Mt\",\"Meitnerium\",\"Transit" ++
  "ion metal\",\"9\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w217\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":109,\"texts\":[\"110\",\"Ds\",\"Darmstadtium\",\"Transition m" ++
  "etal\",\"10\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w218\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":110,\"texts\":[\"111\",\"Rg\",\"Roentgenium\",\"Transition metal\"" ++
  ",\"11\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w219\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":111,\"texts\":[\"112\",\"Uub\",\"Ununbium\",\"Transition metal\",\"12\",\"" ++
  "7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w220\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":112,\"texts\":[\"113\",\"Uut\",\"Ununtrium\",\"Poor metal\",\"13\",\"7\"],\"cellBac" ++
  "kgrounds\":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w221\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":113,\"texts\":[\"114\",\"Uuq\",\"Ununquadium\",\"Poor metal\",\"14\",\"7\"],\"cellBackgrounds\"" ++
  ":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w222\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":114,\"texts\":[\"115\",\"Uup\",\"Ununpentium\",\"Poor metal\",\"15\",\"7\"],\"cellBackgrounds\":[null,nu" ++
  "ll,null,[238,238,236,255],null,null]}],[\"create\",\"w223\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":115,\"texts\":[\"116\",\"Uuh\",\"Ununhexium\",\"Poor metal\",\"16\",\"7\"],\"cellBackgrounds\":[null,null,null,[2" ++
  "38,238,236,255],null,null]}],[\"create\",\"w224\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":116,\"texts\":[\"117\",\"Uus\",\"Ununseptium\",\"Halogen\",\"17\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,233,79,25" ++
  "5],null,null]}],[\"create\",\"w225\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":117,\"texts\":[\"118\",\"Uuo\",\"Ununoctium\",\"Noble gas\",\"18\",\"7\"],\"cellBackgrounds\":[null,null,null,[114,159,207,255],null,nul" ++
  "l]}],[\"create\",\"w226\",\"rwt.widgets.Composite\",{\"parent\":\"w97\",\"style\":[\"BORDER\"],\"bounds\":[10,464,988,25],\"children\":[\"w227\"],\"tabIndex\":-1,\"clientArea\":[0,0,986,23]}],[\"create\",\"w227\",\"rwt.widgets.La" ++
  "bel\",{\"parent\":\"w226\",\"style\":[\"NONE\"],\"bounds\":[10,10,966,3],\"tabIndex\":-1,\"text\":\"Hydrogen (H)\"}],[\"create\",\"w228\",\"rwt.widgets.Label\",{\"parent\":\"w97\",\"style\":[\"WRAP\"],\"bounds\":[10,499,988,16],\"tabI" ++
  "ndex\":-1,\"foreground\":[150,150,150,255],\"font\":[[\"Verdana\",\"Lucida Sans\",\"Arial\",\"Helvetica\",\"sans-serif\"],10,false,false],\"text\":\"Shortcuts: [CTRL+F] - Filter | Sort by: [CTRL+R] - Number, [CTRL+Y] -" ++
  " Symbol, [CTRL+N] - Name, [CTRL+S] - Series, [CTRL+G] - Group, [CTRL+E] - Period\"}],[\"set\",\"w1\",{\"focusControl\":\"w99\"}],[\"call\",\"rwt.client.BrowserNavigation\",\"addToHistory\",{\"entries\":[[\"tableviewer\"" ++
  ",\"TableViewer\"]]}]]}"

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(2000n, List.length(&1, String, args))
    IO.print(report(run(n, RAP_BENCHMARK_MINIFIED(), True{})))
