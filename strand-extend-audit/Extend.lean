import Lean
open Lean

/-! extension/1: an audit of observations at a frozen extension plan.
    This checker neither edits a mesh nor computes contact from triangles.
    Coordinates are integer nanometres in a frozen head-local frame (+Z up).
    Geometry controls and optional audited distal armature weights are separate. -/
namespace Strand.Extend

structure V where
  x : Int
  y : Int
  z : Int
  deriving BEq, Inhabited, FromJson

def sub (a b : V) : V := ⟨a.x-b.x, a.y-b.y, a.z-b.z⟩
def add (a b : V) : V := ⟨a.x+b.x, a.y+b.y, a.z+b.z⟩
def sq (a : V) : Nat := a.x.natAbs*a.x.natAbs + a.y.natAbs*a.y.natAbs + a.z.natAbs*a.z.natAbs
def isqrt (n : Nat) : Nat := Id.run do
  let mut l := 0
  let mut h := 2^(n.log2/2+1)
  for _ in [:h.log2+1] do
    let m := (l+h)/2
    if m*m <= n then l := m else h := m
  return l
def distance (a b : V) : Nat := isqrt (sq (sub a b))
def dnat (a b : Nat) : Nat := max (a-b) (b-a)

structure Signature where
  vertices : Nat
  edges : Nat
  faces : Nat
  triangles : Nat
  topology : String
  uv : String
  materials : String
  rigLayout : String
  binding : String
  deriving BEq, Inhabited, FromJson

structure Station where
  ids : Array Nat
  blendPermille : Nat
  maxFullShiftNm : Nat
  deriving Inhabited, FromJson

structure StrandPlan where
  uid : String
  zone : String
  stations : Array Station
  minArcGainNm : Nat
  minTipDropNm : Nat
  maxTipZNm : Option Int := none
  deriving Inhabited, FromJson

structure Dial where
  side : Nat
  back : Nat
  deriving BEq, Hashable, Inhabited, FromJson, Repr

def firstDial : Dial := ⟨0,0⟩
def control (d : Dial) (zone : String) : Nat :=
  if zone == "side" then d.side else if zone == "back" then d.back else 0

structure Transfer where
  vertex : Nat
  donor : String
  receiver : String
  maxTransferMicros : Nat
  deriving Inhabited, FromJson

structure Weight where
  bone : String
  micros : Nat
  deriving BEq, Inhabited, FromJson

structure Plan where
  schema : String
  frame : String
  releaseDial : Dial
  sampleDials : Array Dial
  skinPolicy : String := "locked"
  keepTransferOnReset : Bool := false
  transfers : Array Transfer := #[]
  sectionToleranceNm : Nat
  strands : Array StrandPlan
  deriving FromJson

structure Mesh where
  signature : Signature
  frame : String
  xyz : Array V
  weights : Option (Array (Array Weight)) := none
  deriving Inhabited, FromJson

structure Sample where
  dial : Dial
  mesh : Mesh
  deriving Inhabited, FromJson

structure Pair where
  hairTri : Nat
  objectKey : String
  garmentTri : Nat
  deriving BEq, Hashable, Inhabited, FromJson

structure Garment where
  pose : String
  poseSeal : String
  coverageSeal : String
  coveredTriangles : Nat
  zone : String
  dial : Dial
  pairs : Array Pair
  deriving Inhabited, FromJson

structure Evidence where
  schema : String
  calibrated : Mesh
  release : Sample
  intermediate : Array Sample
  reopen : Mesh
  reset : Mesh
  garment : Array Garment
  deriving FromJson

def requiredPoses : List String :=
  ["neutral","headLeft","headRight","headDown","headUp","shrug","reach","armsLevel","combined"]
def requiredGarments : List String := ["collar","shoulder"]

def hexDigest (x : String) : Bool :=
  x.length == 64 && x.toList.all (fun c => ('0' <= c && c <= '9') || ('a' <= c && c <= 'f'))

def unique [BEq α] [Hashable α] (xs : Array α) : Bool :=
  (xs.foldl (init := ({} : Std.HashSet α)) (fun a x => a.insert x)).size == xs.size

def validatePlan (p : Plan) (v : Nat) : Except String Unit := do
  let r := p.releaseDial
  unless p.schema == "extension/plan-1" && hexDigest p.frame &&
    r.side > 0 && r.side <= 1000 && r.back > 0 && r.back <= 1000 &&
    unique p.sampleDials && p.sampleDials.contains ⟨r.side,0⟩ &&
    p.sampleDials.contains ⟨0,r.back⟩ &&
    p.sampleDials.any (fun k => 0 < k.side && k.side < r.side && 0 < k.back && k.back < r.back) &&
    p.sampleDials.all (fun k => k != firstDial && k != r && k.side <= r.side && k.back <= r.back) do
    throw "plan schema/frame or Side/Back slider schedule"
  unless (p.skinPolicy == "locked" && p.transfers.isEmpty && !p.keepTransferOnReset) ||
         (p.skinPolicy == "distal-transfer" && !p.transfers.isEmpty && unique (p.transfers.map (·.vertex))) do
    throw "plan skin policy or transfer approvals"
  unless p.sectionToleranceNm <= 100000 && !p.strands.isEmpty && unique (p.strands.map (·.uid)) do
    throw "plan section tolerance or strand ids"
  let mut visited : Std.HashSet Nat := {}
  let mut selected := 0
  let mut distal : Std.HashSet Nat := {}
  for strand in p.strands do
    let label := strand.uid
    unless !label.isEmpty && ["front","side","back","hold"].contains strand.zone &&
      !strand.stations.isEmpty do throw s!"invalid strand: {label}"
    let active := strand.stations.any (fun s => s.blendPermille > 0)
    if active then
      selected := selected+1
      unless strand.zone == "side" || strand.zone == "back" do throw s!"scope: {label}"
      unless strand.stations.size >= 3 && strand.stations[0]!.blendPermille == 0 &&
        strand.stations[1]!.blendPermille == 0 && strand.minArcGainNm > 0 &&
        strand.minTipDropNm > 0 do throw s!"missing root pins or length goal: {label}"
    else
      unless strand.minArcGainNm == 0 && strand.minTipDropNm == 0 &&
        strand.maxTipZNm.isNone do throw s!"held strand has active length goals: {label}"
    for st in [:strand.stations.size] do
      let ring := strand.stations[st]!
      unless !ring.ids.isEmpty && ring.blendPermille <= 1000 &&
        ((ring.blendPermille == 0 && ring.maxFullShiftNm == 0) ||
        (ring.blendPermille > 0 && ring.maxFullShiftNm > 0)) do
        throw s!"invalid station approval: {label}"
      for id in ring.ids do
        unless id < v && !visited.contains id do throw s!"station vertex partition: {id}"
        visited := visited.insert id
        if active && ring.blendPermille > 0 && st >= 2 && st*2 >= strand.stations.size then
          distal := distal.insert id
  unless selected > 0 && visited.size == v do throw "missing eligible strands or vertex coverage"
  for t in p.transfers do
    unless distal.contains t.vertex && t.donor != t.receiver && !t.donor.isEmpty &&
      !t.receiver.isEmpty && t.maxTransferMicros > 0 && t.maxTransferMicros <= 1000000 do
      throw s!"transfer not approved on a movable distal station: {t.vertex}"

def stable (a b : Signature) : Bool :=
  {a with binding := b.binding} == b

def validWeights (r : Array Weight) : Bool :=
  !r.isEmpty && unique (r.map (·.bone)) &&
  r.all (fun w => !w.bone.isEmpty && 0 < w.micros && w.micros <= 1000000) &&
  r.foldl (fun sum w => sum + w.micros) 0 == 1000000

def amount (r : Array Weight) (key : String) : Nat :=
  (r.find? (fun w => w.bone == key)).map (·.micros) |>.getD 0

def checkSkin (p : Plan) (base candidate : Mesh) : Except String Unit := do
  if p.skinPolicy == "locked" then
    unless candidate.signature.binding == base.signature.binding &&
      candidate.weights.isNone && base.weights.isNone do throw "locked skin binding changed or unexpected weight rows"
    return
  let some old := base.weights | throw "missing baseline skin weights"
  let some new := candidate.weights | throw "missing candidate skin weights"
  unless old.size == base.xyz.size && new.size == old.size do throw "skin weights lack vertex coverage"
  let transfers := p.transfers.foldl (init := ({} : Std.HashMap Nat Transfer)) (fun m t => m.insert t.vertex t)
  for i in [:old.size] do
    let u := old[i]!
    let v := new[i]!
    unless validWeights u && validWeights v do throw s!"invalid skin weight sum/influence: {i}"
    let keys := (u ++ v).map (·.bone)
    if let some t := transfers[i]? then
      let d0 := amount u t.donor
      let d1 := amount v t.donor
      let r0 := amount u t.receiver
      let r1 := amount v t.receiver
      unless d0 >= d1 && r1 >= r0 && d0-d1 == r1-r0 &&
        d0-d1 <= t.maxTransferMicros do throw s!"distal transfer exceeds approval: {i}"
      for b in keys do
        unless b == t.donor || b == t.receiver || amount u b == amount v b do
          throw s!"unapproved weight influence: {i}"
    else
      unless keys.all (fun b => amount u b == amount v b) do throw s!"unapproved skin vertex changed: {i}"

def center (ps : Array V) (r : Station) : V :=
  let s := r.ids.foldl (fun sum ix => add sum ps[ix]!) ⟨0,0,0⟩
  let d := Int.ofNat r.ids.size
  ⟨s.x/d,s.y/d,s.z/d⟩

def arc (x : Array V) : Nat := Id.run do
  let mut total := 0
  for i in [1:x.size] do
    total := total + distance x[i-1]! x[i]!
  return total

def mesh (p : Plan) (base candidate : Mesh) (dial : Dial) (endpoint : Bool) :
    Except String Unit := do
  unless stable candidate.signature base.signature && candidate.xyz.size == base.xyz.size &&
    candidate.frame == base.frame do throw "topology, UV, material, binding, frame or vertex signature changed"
  checkSkin p base candidate
  for strand in p.strands do
    let slider := control dial strand.zone
    let label := strand.uid
    let before := strand.stations.map (center base.xyz)
    let after := strand.stations.map (center candidate.xyz)
    for j in [:strand.stations.size] do
      let ring := strand.stations[j]!
      if ring.blendPermille == 0 || slider == 0 then
        unless ring.ids.all (fun v => base.xyz[v]! == candidate.xyz[v]!) do
          throw s!"protected root/fringe/station moved: {label}/{j}"
      else
        -- Frozen approval envelope per station; no claim that an editor used a specific solver.
        -- Compare squared quantities exactly: motion <= cap * local blend * slider / 10^6.
        let limit := ring.maxFullShiftNm*ring.blendPermille*slider
        unless sq (sub after[j]! before[j]!)*1000000000000 <= limit*limit do
          throw s!"local blend motion exceeds approval: {label}/{j}"
      for x in [:ring.ids.size] do
        let u := ring.ids[x]!
        for y in [x+1:ring.ids.size] do
          let v := ring.ids[y]!
          unless dnat (distance base.xyz[u]! base.xyz[v]!)
                       (distance candidate.xyz[u]! candidate.xyz[v]!) <= p.sectionToleranceNm do
            throw s!"section relief changed: {label}/{j}"
    if endpoint && strand.minArcGainNm > 0 then
      let i := strand.stations.size-1
      unless arc after >= arc before+strand.minArcGainNm do throw s!"arc length did not increase: {label}"
      unless before[i]!.z-after[i]!.z >= Int.ofNat strand.minTipDropNm do
        throw s!"tip drop missed: {label}"
      if let some height := strand.maxTipZNm then
        unless after[i]!.z <= height do throw s!"final tip landmark missed: {label}"

def checkGarment (p : Plan) (xs : Array Garment) (triangles : Nat) :
    Except String (Array String) := do
  let probes := #[firstDial,p.releaseDial] ++ p.sampleDials
  unless xs.size == requiredPoses.length*requiredGarments.length*probes.size do
    throw "garment sample count / coverage"
  let mut warnings := #[]
  for pose in requiredPoses do
    let mut setupRef : Option String := none
    for zone in requiredGarments do
      let rows := fun k => xs.filter (fun r => r.pose == pose && r.zone == zone && r.dial == k)
      let base := rows firstDial
      unless base.size == 1 do throw s!"missing/duplicate garment baseline: {pose}/{zone}"
      let root := base[0]!
      unless hexDigest root.coverageSeal && root.coveredTriangles > 0 &&
        (xs.filter (fun r => r.zone == zone)).all
          (fun r => r.coverageSeal == root.coverageSeal && r.coveredTriangles == root.coveredTriangles) do
        throw s!"missing or changed garment coverage: {pose}/{zone}"
      let allowed : Std.HashSet Pair := root.pairs.foldl (fun a x => a.insert x) {}
      for k in probes do
        let candidates := rows k
        unless candidates.size == 1 do throw s!"missing/duplicate garment sample: {pose}/{zone}/{repr k}"
        let row := candidates[0]!
        if setupRef.isNone then setupRef := some row.poseSeal
        unless hexDigest row.poseSeal && setupRef == some row.poseSeal do
          throw s!"pose or inspection geometry changed: {pose}/{zone}/{repr k}"
        unless unique row.pairs && row.pairs.all (fun x => !x.objectKey.isEmpty && x.hairTri < triangles) do
          throw s!"bad/duplicate triangle pair: {pose}/{zone}/{repr k}"
        let additions := row.pairs.filter (fun x => !allowed.contains x)
        if !additions.isEmpty then
          let a := additions[0]!
          let msg := s!"new garment pairs: {pose}/{zone}/{repr k} (+{additions.size}; e.g. {a.objectKey}:{a.hairTri}:{a.garmentTri})"
          if k == p.releaseDial then throw msg
          else warnings := warnings.push msg
  return warnings

def audit (p : Plan) (e : Evidence) : Except String (Array String) := do
  unless e.schema == "extension/evidence-1" do throw "evidence schema"
  let base := e.calibrated
  let sig := base.signature
  unless sig.vertices == base.xyz.size && sig.vertices > 0 && sig.edges > 0 &&
    sig.faces > 0 && sig.triangles >= sig.faces &&
    [sig.topology,sig.uv,sig.materials,sig.rigLayout,sig.binding].all hexDigest && base.frame == p.frame do
    throw "calibrated mesh metadata"
  validatePlan p sig.vertices
  unless e.release.dial == p.releaseDial do throw "release slider differs from plan"
  mesh p base e.release.mesh p.releaseDial true
  unless e.reopen.signature == e.release.mesh.signature && e.reopen.frame == e.release.mesh.frame &&
    e.reopen.xyz == e.release.mesh.xyz && e.reopen.weights == e.release.mesh.weights do throw "saved/reopened endpoint did not round-trip"
  let resetBinding := if p.keepTransferOnReset then e.release.mesh else base
  unless e.reset.signature == resetBinding.signature && e.reset.frame == base.frame &&
    e.reset.xyz == base.xyz && e.reset.weights == resetBinding.weights do
    throw "slider reset did not restore geometry and configured binding"
  unless e.intermediate.size == p.sampleDials.size do throw "intermediate mesh coverage"
  let mut warnings := #[]
  for k in p.sampleDials do
    let r := e.intermediate.filter (fun s => s.dial == k)
    unless r.size == 1 do throw s!"missing/duplicate intermediate mesh: {repr k}"
    if let .error msg := mesh p base r[0]!.mesh k false then
      warnings := warnings.push s!"intermediate mesh {repr k}: {msg}"
  let collisionWarnings ← checkGarment p e.garment sig.triangles
  return warnings ++ collisionWarnings

end Strand.Extend

def main (args : List String) : IO UInt32 := do
  let [mode, plan, evidence] := args |
    IO.eprintln "lean --run Extend.lean (check|check-strict) PLAN.json EVIDENCE.json"
    return 2
  unless mode == "check" || mode == "check-strict" do
    IO.eprintln "mode must be check or check-strict"
    return 2
  let p ← IO.FS.readFile plan
  let e ← IO.FS.readFile evidence
  let result : Except String (Array String) := do
    let q : Strand.Extend.Plan ← fromJson? (← Json.parse p)
    let r : Strand.Extend.Evidence ← fromJson? (← Json.parse e)
    Strand.Extend.audit q r
  match result with
  | .error msg => IO.eprintln s!"FAIL: {msg}"; return 1
  | .ok warnings =>
    for w in warnings do IO.println s!"WARN: {w}"
    if warnings.isEmpty then IO.println "PASS extension/1: endpoint and sampled intermediate checks"
    else if mode == "check-strict" then
      IO.eprintln "FAIL strict: endpoint passed; observed intermediate failures"
      return 1
    else IO.println "PASS endpoint only; observed intermediate failures"
    return 0

