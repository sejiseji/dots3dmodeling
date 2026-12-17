import Lean
open Lean

/- Offline protocol. Coordinates in nanometres, controls in integer thousandths. -/
namespace Strand

structure V where
  x : Int
  y : Int
  z : Int
  deriving BEq, FromJson, ToJson, Repr, Inhabited

def sub (a b : V) : V := ⟨a.x-b.x, a.y-b.y, a.z-b.z⟩
def add (a b : V) : V := ⟨a.x+b.x, a.y+b.y, a.z+b.z⟩
def mul (k : Int) (a : V) : V := ⟨k*a.x,k*a.y,k*a.z⟩
def dot (a b : V) := a.x*b.x + a.y*b.y + a.z*b.z
def sq (a : V) := dot a a
def cross (a b : V) : V := ⟨a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x⟩

inductive Region where
  | front | left | right | back | hold
  deriving BEq, FromJson, ToJson, Repr, Inhabited

structure Basis where
  origin : V
  left : V
  rear : V
  up : V
  height : Nat
  deriving FromJson, ToJson

structure Ring where
  center : V
  ids : Array Nat
  deriving FromJson, ToJson, Inhabited

structure Lock where
  uid : String
  region : Region
  rings : Array Ring
  deriving FromJson, ToJson, Inhabited

structure Probe where
  label : String
  base : Nat
  fringe : Nat
  side : Nat
  deriving BEq, FromJson, ToJson, Inhabited

def plan : Array Probe := #[
  ⟨"cal",0,0,0⟩, ⟨"short",1000,0,0⟩, ⟨"frontOnly",1000,1000,0⟩,
  ⟨"sideOnly",1000,0,1000⟩, ⟨"bold",1000,1000,1000⟩,
  ⟨"quarter",1000,1000,250⟩, ⟨"middle",1000,1000,500⟩, ⟨"threeQuarter",1000,1000,750⟩,
  ⟨"halfFront",1000,500,1000⟩, ⟨"undoShort",1000,0,0⟩, ⟨"undoCal",0,0,0⟩,
  ⟨"saveBold",1000,1000,1000⟩, ⟨"reopenBold",1000,1000,1000⟩,
  ⟨"reopenShort",1000,0,0⟩, ⟨"reopenCal",0,0,0⟩, ⟨"restoreBold",1000,1000,1000⟩]

structure Seal where
  vertices : Nat
  edges : Nat
  faces : Nat
  topology : String
  layout : String
  paint : String
  binding : String
  scene : String
  deriving BEq, FromJson, ToJson, Inhabited

structure Observation where
  probe : Probe
  sigs : Seal
  xyz : Array V
  earHits : Nat
  deriving FromJson, ToJson, Inhabited

structure Mask where
  visible : Nat
  total : Nat
  deriving FromJson, ToJson, Inhabited

structure Evidence where
  protocol : String
  source : String
  basis : Basis
  locks : Array Lock
  runs : Array Observation
  brows : Array Mask
  ears : Array Mask
  deriving FromJson, ToJson

abbrev Check := Except String
def guardMsg (ok : Bool) (msg : String) : Check Unit :=
  if ok then .ok () else .error msg

def digest (s : String) : Bool :=
  s.length == 64 && s.toList.all (fun c => c.isDigit || ('a' <= c && c <= 'f'))

def checkBasis (b : Basis) : Check Unit := do
  guardMsg (b.height >= 1000000 && b.height <= 10000000000) "height or units"
  for a in [b.left,b.rear,b.up] do
    guardMsg ((sq a - 1000000000000).natAbs <= 3000000) "frame norm"
  for (a,c) in [(b.left,b.rear),(b.left,b.up),(b.rear,b.up)] do
    guardMsg ((dot a c).natAbs <= 3000000) "frame angle"
  guardMsg (dot (cross b.left b.rear) b.up > 0) "frame handedness"

def checkHeader (e : Evidence) : Check Unit := do
  guardMsg (e.protocol == "cut/1" && digest e.source) "protocol or source"
  checkBasis e.basis
  guardMsg (e.runs.size == plan.size) "probe count"
  let s := e.runs[0]!.sigs
  guardMsg (s.vertices > 0 && s.edges > 0 && s.faces > 0) "empty mesh"
  guardMsg ([s.topology,s.layout,s.paint,s.binding,s.scene].all digest) "sigs format"
  for i in [:plan.size] do
    let r := e.runs[i]!
    guardMsg (r.probe == plan[i]!) s!"order or controls at {i}"
    guardMsg (r.sigs == s && r.xyz.size == s.vertices) s!"sigs or count at {i}"
  let mut names : Std.HashSet String := {}
  let mut used : Std.HashSet Nat := {}
  for strand in e.locks do
    guardMsg (!strand.uid.trim.isEmpty && !names.contains strand.uid) "empty or repeated strand"
    names := names.insert strand.uid
    guardMsg (strand.rings.size >= 3) "too few sections"
    for ring in strand.rings do
      guardMsg (ring.ids.size >= 2) "insufficient corner samples"
      for k in ring.ids do
        guardMsg (k < s.vertices && !used.contains k) "vertex index duplicate or invalid"
        used := used.insert k
  guardMsg (used.size == s.vertices) "unassigned vertex"

def sectionCenter (p q : Array V) (ring : Ring) : V :=
  add ring.center (sub q[ring.ids[0]!]! p[ring.ids[0]!]!)

/- Verify signed offsets on every sample. Root and untargeted data are exact
   in the grid. Direction and compression are checked with integers. -/
def checkStep (e : Evidence) (second : Bool) : Check Unit := do
  let cal := e.runs[0]!.xyz
  let p := if second then e.runs[1]!.xyz else cal
  let q := if second then e.runs[4]!.xyz else e.runs[1]!.xyz
  let h : Int := e.basis.height
  let tol := max 10 (h / 100000)
  let mut raised : Array Region := #[]
  for lock in e.locks do
    let r := lock.region
    let target := r == .left || r == .right || (if second then r == .front else r == .back)
    let mut prevA := lock.rings[0]!.center
    let mut prevB := prevA
    for j in [:lock.rings.size] do
      let ring := lock.rings[j]!
      let a := sectionCenter cal p ring
      let b := sectionCenter cal q ring
      for k in ring.ids do
        if j < 2 then guardMsg (cal[k]! == q[k]!) s!"root {lock.uid}"
        if !target then guardMsg (p[k]! == q[k]!) s!"out of scope {lock.uid}"
        let err := sub (sub q[k]! b) (sub cal[k]! ring.center)
        guardMsg (sq err <= tol*tol) s!"section offset {lock.uid}/{j}"
      if j > 0 then
        let u := sub a prevA
        let v := sub b prevB
        if sq u < (h/10000)^2 then
          guardMsg (u == v) s!"tiny segment {lock.uid}"
        else
          let w := dot u v
          guardMsg (5*w >= sq u && sq v*1000000 <= sq u*1001001)
            s!"compression or extension {lock.uid}/{j}"
          guardMsg (10000*sq (cross u v) <= w*w) s!"redirect {lock.uid}/{j}"
      prevA := a
      prevB := b
    let threshold := if second then 5 else if r == .back then 4 else 2
    if target && 100*(prevB.z-prevA.z) >= threshold*h then raised := raised.push r
  for r in [Region.left,Region.right,(if second then Region.front else Region.back)] do
    guardMsg (raised.contains r) s!"insufficient rise {repr r} in step {if second then 2 else 1}"

def checkControls (e : Evidence) : Check Unit := do
  let cal := e.runs[0]!.xyz
  let s := e.runs[1]!.xyz
  let t := e.runs[4]!.xyz
  let eps : Int := max 10 (e.basis.height / 100000)
  for r in e.runs do
    let c := r.probe
    if c.base == 0 then
      guardMsg (r.xyz == cal) s!"restore cal {c.label}"
    else if c.fringe == 0 && c.side == 0 then
      guardMsg (r.xyz == s) s!"restore short {c.label}"
    else if c.fringe == 1000 && c.side == 1000 then
      guardMsg (r.xyz == t) s!"restore bold {c.label}"
    else
      for lock in e.locks do
        let z : Int := match lock.region with
          | .front => c.fringe
          | .left | .right => c.side
          | _ => 0
        for ring in lock.rings do
          for k in ring.ids do
            let x := r.xyz[k]!
            if z == 0 || s[k]! == t[k]! then
              guardMsg (x == s[k]!) s!"leak {c.label}/{k}"
            else if z == 1000 then
              guardMsg (x == t[k]!) s!"endpoint {c.label}/{k}"
            else
              let err := sub (mul 1000 (sub x s[k]!)) (mul z (sub t[k]! s[k]!))
              guardMsg (sq err <= (1000*eps)^2) s!"path {c.label}/{k}"

def visibility (ms : Array Mask) (pct : Nat) : Check String := do
  guardMsg (ms.size == 2 && ms.all (fun m => m.visible <= m.total)) "mask denominator"
  if ms.any (fun m => m.total == 0) then return "unmeasured"
  if ms.all (fun m => 100*m.visible >= pct*m.total) then return "target"
  return "below"

def audit (e : Evidence) : Check String := do
  checkHeader e
  checkStep e false
  checkStep e true
  checkControls e
  let brows ← visibility e.brows 80
  let ears ← visibility e.ears 70
  let atEnd := e.runs[4]!.earHits
  let after := e.runs[12]!.earHits
  guardMsg (atEnd == after) "ear count after reload"
  let mid := [5,6,7,8].any (fun i => e.runs[i]!.earHits > 0)
  return s!"STRUCTURE_OK strands={e.locks.size} vertices={e.runs[0]!.sigs.vertices} brow={brows} ear={ears} finalEarHits={atEnd} sampledMiddleContact={mid} visual=REVIEW continuous=UNPROVEN"

inductive Phase where
  | inventory | headFrame | decompose | fitSections | rebuildNodes
  | compareSource | freeze | singleProbe | neckAndCheek | browAndEar
  | isolatedControls | roundTrip | inspect
  deriving Repr, ToJson

structure Contract where
  version : String
  order : Array Phase
  firstPass : Array Region
  secondPass : Array Region
  fixedRings : Nat
  minimumKeptPermille : Nat
  units : String
  probes : Array Probe
  deriving ToJson

def contract : Contract :=
  ⟨"cut/1", #[.inventory,.headFrame,.decompose,.fitSections,.rebuildNodes,
    .compareSource,.freeze,.singleProbe,.neckAndCheek,.browAndEar,
    .isolatedControls,.roundTrip,.inspect],
    #[.back,.left,.right], #[.front,.left,.right], 2, 200, "nm", plan⟩

/- Five synthetic open strips, no asset coordinates. Digests are placeholders here only. -/
def marker (ch : Char) : String := String.mk (List.replicate 64 ch)
def toy : Evidence := Id.run do
  let mut locks := #[]
  let roles := #[Region.front,.left,.right,.back,.hold]
  for j in [:roles.size] do
    let mut rings := #[]
    for i in [:4] do
      let k := 8*j+2*i
      let center : V := ⟨(Int.ofNat j)*10000000,0,60000000-(Int.ofNat i)*20000000⟩
      rings := rings.push (Ring.mk center #[k,k+1])
    locks := locks.push (Lock.mk s!"strip-{j}" roles[j]! rings)
  let mut runs := #[]
  for c in plan do
    let mut pts := #[]
    for lock in locks do
      let first := match lock.region with
        | .left | .right | .back => c.base
        | _ => 0
      let next := match lock.region with
        | .left | .right => c.side
        | .front => c.fringe
        | _ => 0
      for j in [:4] do
        let ring := lock.rings[j]!
        let rise : Int := Int.ofNat ((j-1)*(first*3000+next*4000))
        let w : Int := if j == 3 then 500000 else 2000000
        pts := (pts.push (add ring.center ⟨-w,0,rise⟩)).push (add ring.center ⟨w,0,rise⟩)
    let sigs : Seal := ⟨40,50,15,marker 'a',marker 'b',marker 'c',marker 'd',marker 'e'⟩
    runs := runs.push (Observation.mk c sigs pts 0)
  let b : Basis := ⟨⟨0,0,0⟩,⟨1000000,0,0⟩,⟨0,1000000,0⟩,⟨0,0,1000000⟩,100000000⟩
  return ⟨"cut/1",marker 'f',b,locks,runs,#[⟨9,10⟩,⟨8,10⟩],#[⟨7,10⟩,⟨10,10⟩]⟩

def mutate (e : Evidence) (n : Nat) (f : Observation → Observation) : Evidence :=
  { e with runs := e.runs.modify n f }
def move (n k : Nat) (v : V) : Evidence :=
  mutate toy n fun r => {r with xyz := r.xyz.modify k (fun p => add p v)}

def tests : Array (String × Evidence) :=
  #[("order",mutate toy 1 fun r => {r with probe := plan[2]!}),
    ("frame handedness",{toy with basis := {toy.basis with left := ⟨-1000000,0,0⟩}}),
    ("sigs",mutate toy 4 fun r => {r with sigs := {r.sigs with topology := marker '1'}}),
    ("sigs",mutate toy 3 fun r => {r with sigs := {r.sigs with paint := marker '0'}}),
    ("sigs",mutate toy 12 fun r => {r with sigs := {r.sigs with scene := marker '1'}}),
    ("empty or repeated",{toy with locks := toy.locks.push toy.locks[0]!}),
    ("vertex index",{toy with locks := toy.locks.modify 1 (fun a =>
      {a with rings := a.rings.modify 0 (fun b => {b with ids := #[0,9]})})}),
    ("root",move 4 0 ⟨0,0,1⟩),
    ("section offset",move 4 7 ⟨100000,0,0⟩),
    ("out of scope",move 4 30 ⟨0,0,1⟩),
    ("out of scope",move 1 6 ⟨0,0,1⟩),
    ("leak",move 2 12 ⟨0,100,0⟩),
    ("path",move 6 14 ⟨0,0,100000⟩),
    ("restore short",move 13 8 ⟨0,0,1⟩),
    ("restore bold",move 12 9 ⟨0,0,1⟩),
    ("insufficient rise",mutate toy 4 fun r => {r with xyz := toy.runs[1]!.xyz}),
    ("redirect",mutate (move 4 6 ⟨1000000,0,100000⟩) 4 fun r =>
      {r with xyz := r.xyz.modify 7 fun p => add p ⟨1000000,0,100000⟩}),
    ("compression",mutate (move 4 6 ⟨0,0,-8000000⟩) 4 fun r =>
      {r with xyz := r.xyz.modify 7 fun p => add p ⟨0,0,-8000000⟩}),
    ("mask denominator",{toy with brows := #[⟨1,0⟩,⟨0,0⟩]})]

def decode (s : String) : Check Evidence := do
  let json ← Json.parse s
  fromJson? json

def selfTest : IO Unit := do
  let r := (decode (toJson toy).compress).bind audit
  match r with
  | .error m => throw (IO.userError m)
  | .ok s => IO.println s
  for (label,bad) in tests do
    match audit bad with
    | .ok _ => throw (IO.userError s!"unexpected success {label}")
    | .error s =>
      unless s.startsWith label do throw (IO.userError s!"wanted {label}, got {s}")
      IO.println s!"rejected: {s}"
  let mid := mutate toy 6 fun r => {r with earHits := 3}
  match audit mid with
  | .error m => throw (IO.userError m)
  | .ok s =>
    unless (s.splitOn "sampledMiddleContact=true").length == 2 do
      throw (IO.userError "missing intermediate warning")
    IO.println s
  IO.println s!"TEST_OK {tests.size} expected rejections, 1 accepted, 1 warned"

end Strand
open Strand
def main (args : List String) : IO UInt32 := do
  if Lean.versionString != "4.19.0" then
    IO.eprintln "Lean 4.19.0 required"
    return 3
  match args with
  | ["plan"] => IO.println (toJson contract).pretty
  | ["toy"] => IO.println (toJson toy).compress
  | ["test"] => selfTest
  | ["check", path] =>
    let txt ← IO.FS.readFile path
    match (decode txt).bind audit with
    | .ok msg => IO.println msg
    | .error msg =>
      IO.eprintln ("REJECT " ++ msg)
      return 1
  | _ =>
    IO.eprintln "lean --run Audit.lean plan | toy | test | check EVIDENCE.json"
    return 2
  return 0

