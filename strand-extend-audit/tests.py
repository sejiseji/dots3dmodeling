"""End-to-end Lean command checks for generated, model-free fixtures."""
import copy
import json
import os
from pathlib import Path
import subprocess
import tempfile

from synthetic import make, write

HERE = Path(__file__).resolve().parent
CHECKER = HERE / "Extend.lean"
LEAN = os.environ.get("LEAN", "lean")
TRIALS = 0

def test(p, e, tmp, label, expected=0, match="PASS", mode="check-strict"):
    global TRIALS
    write(tmp / "plan.json", p)
    write(tmp / "sample.json", e)
    proc = subprocess.run(
        [LEAN, "--run", str(CHECKER), mode, str(tmp/"plan.json"), str(tmp/"sample.json")],
        cwd=HERE, text=True, capture_output=True, timeout=60, check=False,
    )
    message = proc.stdout + proc.stderr
    if (proc.returncode != expected) or match not in message:
        raise AssertionError(f"{label}: expected {expected}, {match!r}; got {proc.returncode}:\n{message}")
    print("ok:", label, flush=True)
    TRIALS += 1

def change_evidence(base, fn):
    e = copy.deepcopy(base)
    fn(e)
    return e

def m(e):
    return e["release"]["mesh"]

def pose(e, name, zone, side=1000, back=1000):
    return next(row for row in e["garment"] if row["pose"] == name and row["zone"] == zone
                and row["dial"] == dict(side=side, back=back))

def transfer(weights, idx, n):
    carry = [w for w in weights[idx] if w["bone"] not in {"upper", "lower"}]
    weights[idx] = [dict(bone="upper", micros=1000000-n-sum(x["micros"] for x in carry)),
                    dict(bone="lower", micros=n), *carry]

def main():
    ribbon, a = make("ribbon")
    tube, b = make("tube")
    with tempfile.TemporaryDirectory() as folder:
        tmp = Path(folder)
        for label, plan, sample in (("ribbon", ribbon, a), ("tube", tube, b)):
            actual_p = json.loads((HERE/"fixtures"/(label+"-plan.json")).read_text())
            actual_e = json.loads((HERE/"fixtures"/(label+"-evidence.json")).read_text())
            assert (actual_p, actual_e) == (plan, sample), "regenerate fixtures with python3 synthetic.py"
            test(plan, sample, tmp, "positive "+label)

        for field in ("topology", "uv", "materials", "rigLayout"):
            bad = change_evidence(a, lambda e: m(e)["signature"].update({field:"a"*64}))
            test(ribbon,bad,tmp,"signature "+field,1,"signature changed")

        test(ribbon,change_evidence(a,lambda e: m(e)["signature"].update(binding="b"*64)),
             tmp,"strict binding",1,"locked skin binding")
        test(ribbon,change_evidence(a,lambda e: m(e)["xyz"][0].update(z=1)),
             tmp,"root lock",1,"protected root")
        tip = ribbon["strands"][0]["stations"][-1]["ids"]
        def swell(e):
            m(e)["xyz"][tip[0]]["x"] += 100000
        test(ribbon,change_evidence(a,swell),tmp,"section shape",1,"section relief")
        def shift(e):
            for i in tip:
                m(e)["xyz"][i]["x"] += 9000000
        test(ribbon,change_evidence(a,shift),tmp,"blend envelope",1,"exceeds approval")
        flat = change_evidence(a,lambda e: m(e).update(xyz=e["calibrated"]["xyz"]))
        test(ribbon,flat,tmp,"no length added",1,"arc length did not increase")
        bad_plan = copy.deepcopy(ribbon)
        bad_plan["strands"][0]["maxTipZNm"] = -120000000
        test(bad_plan,a,tmp,"endpoint landmark missed",1,"tip landmark")
        bad_plan = copy.deepcopy(tube)
        bad_plan["transfers"][0]["vertex"] = 0
        test(bad_plan,b,tmp,"transfer plan touches root",1,"not approved on a movable distal station")
        idx = tube["transfers"][0]["vertex"]
        test(tube,change_evidence(b,lambda e: transfer(m(e)["weights"],idx,450000)),
             tmp,"transfer exceeds approval",1,"transfer exceeds approval")
        test(tube,change_evidence(b,lambda e: transfer(m(e)["weights"],0,180000)),
             tmp,"skin root weight changed",1,"unapproved skin vertex")
        def new_bone(e):
            m(e)["weights"][idx].append(dict(bone="unapproved", micros=1000))
            m(e)["weights"][idx][1]["micros"] -= 1000
        test(tube,change_evidence(b,new_bone),tmp,"unapproved extra bone",1,"unapproved weight influence")

        for sample, plan, name, zone in ((a,ribbon,"neutral","collar"),(b,tube,"shrug","shoulder")):
            def swapped(e):
                row = pose(e,name,zone)
                row["pairs"][0]["garmentTri"] += 1
            test(plan,change_evidence(sample,swapped),tmp,"equal-count "+zone+" pair swap",1,"new garment pairs")
        duplicate = change_evidence(a,lambda e: pose(e,"neutral","collar")["pairs"].append(
            copy.deepcopy(pose(e,"neutral","collar")["pairs"][0])))
        test(ribbon,duplicate,tmp,"duplicate contact pair",1,"bad/duplicate triangle pair")
        empty_scope = change_evidence(a, lambda e: pose(e,"neutral","collar") .update(coveredTriangles=0))
        test(ribbon,empty_scope,tmp,"missing measured garment region",1,"garment coverage")
        test(ribbon,change_evidence(a,lambda e: e["garment"].pop()),
             tmp,"missing required garment row",1,"sample count / coverage")
        test(ribbon,change_evidence(a,lambda e: pose(e,"combined","collar").update(poseSeal="a"*64)),
             tmp,"changed pose geometry",1,"pose or inspection geometry changed")
        test(ribbon,change_evidence(a,lambda e: e["reset"]["xyz"][0].update(z=1)),
             tmp,"reset geometry",1,"slider reset")
        test(tube,change_evidence(b,lambda e: e["reopen"]["weights"][idx][0].update(micros=9)),
             tmp,"reopen weight",1,"did not round-trip")
        inter_contact = change_evidence(a, lambda e: pose(e,"neutral","shoulder",500,500)["pairs"].append(
            dict(hairTri=1,objectKey="toy-shell",garmentTri=17)))
        test(ribbon,inter_contact,tmp,"intermediate collision is explicit",0,"PASS endpoint only",mode="check")
        test(ribbon,inter_contact,tmp,"intermediate collision strict",1,"FAIL strict")
        def leak(e):
            ix = ribbon["strands"][1]["stations"][-1]["ids"][0]
            e["intermediate"][0]["mesh"]["xyz"][ix]["z"] -= 1
        test(ribbon,change_evidence(a,leak),tmp,"isolated slider leakage strict",1,"intermediate mesh")
        print(f"{TRIALS} extension CLI cases verified")

if __name__ == "__main__":
    main()

