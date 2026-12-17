"""Generate small invented meshes; no Blender, real mesh, or external inputs."""
from copy import deepcopy
from hashlib import sha256
from pathlib import Path
import json

POSES = ("neutral", "headLeft", "headRight", "headDown", "headUp", "shrug", "reach", "armsLevel", "combined")
ZONES = ("collar", "shoulder")
NM = 1_000_000
ROOT = Path(__file__).resolve().parent
FIXTURES = ROOT / "fixtures"

def digest(value):
    return sha256(json.dumps(value, separators=(",", ":"), sort_keys=True).encode()).hexdigest()

def dial(side, back):
    return dict(side=side, back=back)

def vec(pt):
    return dict(zip("xyz", pt))

def make(style):
    if style == "ribbon":
        # Three narrow ribbons: straight active side/back and a protected fringe.
        centers = [
            [(0, 0, 0), (0, 0, -8), (0, .5, -16), (0, 1, -22)],
            [(8, 4, 0), (8, 4, -8), (8, 4, -15), (8, 4, -21)],
            [(-7, -4, 0), (-7, -4, -6), (-7, -4, -10)],
        ]
        roles = ["side", "back", "front"]
        names = ["straight-side", "straight-back", "fixed-fringe"]
        offsets = [(-1, 0, 0), (1, 0, 0)]
        stages = [[0, 0, -2, -5], [0, 0, -2, -5], [0, 0, 0]]
        dials = [dial(1000, 0), dial(0, 1000), dial(500, 500)]
    else:
        # Irregular triangular section locks following a curved center and a held accent.
        centers = [
            [(0, -5, 3), (1, -4, -2), (3, -3, -7), (6, -3, -12), (7, -2, -17)],
            [(5, 5, 5), (5, 6, 0), (4, 8, -4), (2, 9, -8), (1, 10, -13), (-.5, 11, -17)],
            [(-8, -3, 1), (-8, -4, -4)],
        ]
        roles = ["side", "back", "hold"]
        names = ["offset-side", "curved-back", "held-accent"]
        offsets = [(-1.25, -.25, 0), (1, -.25, 0), (.25, .5, 0)]
        stages = [[0, 0, -1, -2.5, -5], [0, 0, -1, -2, -3, -6], [0, 0]]
        dials = [dial(1000, 0), dial(0, 1000), dial(250, 750), dial(500, 500), dial(750, 250)]
    parts = []
    count = 0
    for name, zone, rows, shifts in zip(names, roles, centers, stages):
        stations = []
        for _loc, shift in zip(rows, shifts):
            # The weights are caps, not a prescribed solver. Dials are evaluated per region.
            amount = 0 if shift == 0 else (400 if abs(shift) < 3 else 1000)
            stations.append(dict(
                ids=list(range(count, count + len(offsets))),
                blendPermille=amount,
                maxFullShiftNm=0 if not amount else 8 * NM,
            ))
            count += len(offsets)
        active = zone in {"side", "back"}
        parts.append(dict(uid=name, zone=zone, stations=stations,
                          minArcGainNm=2 * NM if active else 0,
                          minTipDropNm=4 * NM if active else 0,
                          maxTipZNm=round((rows[-1][2] - 4) * NM) if active else None))

    release_dial = dial(1000, 1000)
    transfers = [] if style == "ribbon" else [
        dict(vertex=parts[0]["stations"][-1]["ids"][0], donor="upper", receiver="lower", maxTransferMicros=300000),
        dict(vertex=parts[1]["stations"][-1]["ids"][-1], donor="upper", receiver="lower", maxTransferMicros=160000),
    ]
    frame = digest(["synthetic-frame", style])
    plan = dict(
        schema="extension/plan-1", frame=frame, releaseDial=release_dial, sampleDials=dials,
        sectionToleranceNm=2, strands=parts,
        skinPolicy="distal-transfer" if transfers else "locked",
        keepTransferOnReset=bool(transfers), transfers=transfers,
    )

    w = len(offsets)
    # Invented topology: two-vertex ribbons or tubes of three ordered corners.
    faces = []
    for strand in parts:
        for a, b in zip(strand["stations"], strand["stations"][1:]):
            ids0, ids1 = a["ids"], b["ids"]
            for j in range(1 if w == 2 else w):
                k = (j + 1) % w
                faces.append([ids0[j], ids0[k], ids1[k], ids1[j]])
    edges = {tuple(sorted((a,b))) for poly in faces for a,b in zip(poly, poly[1:] + poly[:1])}
    sig = dict(
        vertices=count, edges=len(edges), faces=len(faces), triangles=2*len(faces),
        topology=digest(faces), uv=digest(["synthetic-UV", style]),
        materials=digest(["synthetic-shader", style]), rigLayout=digest(["synthetic-rig", style]),
        binding=digest(["synthetic-bind", style]),
    )
    def frame_mesh(state, original=False):
        vertices = []
        for zone, rows, shifts in zip(roles, centers, stages):
            k = state.get(zone, 0)
            for j, ((x, y, z), shift) in enumerate(zip(rows, shifts)):
                for ox, oy, oz in offsets:
                    # A second shape includes rigid transport, not just translation.
                    if style == "tube" and k > 0 and j >= 2:
                        ox, oy = -oy, ox
                    vertices.append(vec(tuple(round(NM*t) for t in (x+ox, y+oy, z+oz+shift*k/1000))))
        weights = None
        signature = deepcopy(sig)
        if transfers:
            weights = [[dict(bone="upper", micros=1000000)] for _ in range(count)]
            weights[transfers[0]["vertex"]] = [dict(bone="upper", micros=950000), dict(bone="side-support", micros=50000)]
            if not original:
                for x, amount in zip(transfers, (240000, 125000)):
                    row = weights[x["vertex"]]
                    row[0]["micros"] -= amount
                    row.append(dict(bone="lower", micros=amount))
            signature["binding"] = digest(weights)
        return dict(signature=signature, frame=frame, xyz=vertices, weights=weights)
    def sample(k):
        return dict(dial=k, mesh=frame_mesh(k))
    baseline = frame_mesh(dial(0, 0), True)
    release = sample(release_dial)
    evidence = dict(
        schema="extension/evidence-1", calibrated=baseline, release=release,
        intermediate=[sample(k) for k in dials],
        reopen=deepcopy(release["mesh"]), reset=frame_mesh(dial(0, 0)),
        garment=[],
    )
    for pose in POSES:
        for zone in ZONES:
            for k in [dial(0, 0), release_dial, *dials]:
                pairs = []
                if pose in ("neutral", "headUp") and zone == "collar":
                    pairs = [dict(hairTri=1, objectKey="toy-shell", garmentTri=3)]
                if style == "tube" and pose in ("shrug", "combined") and zone == "shoulder":
                    pairs = [dict(hairTri=2, objectKey="toy-shell", garmentTri=6)]
                evidence["garment"].append(dict(pose=pose, zone=zone, dial=k,
                                            poseSeal=digest(["synthetic-pose", style, pose]),
                                            coverageSeal=digest(["synthetic-zone", style, zone]),
                                            coveredTriangles=8 if zone=="collar" else 12, pairs=pairs))
    return plan, evidence

def write(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, separators=(",", ":"))+"\n", encoding="utf-8")

if __name__ == "__main__":
    FIXTURES.mkdir(exist_ok=True)
    for style in ("ribbon", "tube"):
        p, e = make(style)
        write(FIXTURES / (style+"-plan.json"), p)
        write(FIXTURES / (style+"-evidence.json"), e)

