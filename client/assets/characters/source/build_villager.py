"""Rebuild the original Bellwater villager with Python 3.10+ and no external modules.
Units are metres, Y is up and the character faces +Z. Rings describe cross sections
from hem to collar. Write a glTF skin with explicit rest poses and shared vertices.
"""
from collections import defaultdict
from math import cos, sin, tau, pi, sqrt, exp
from pathlib import Path
import json
import struct

OUTPUT = Path(__file__).resolve().parents[1] / "villager.glb"
layers = defaultdict(lambda: ([], []))
bones = {}
nodes = []


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def mul(a, t):
    return tuple(x * t for x in a)


def cross(u, v):
    a, b, c = u
    x, y, z = v
    return b*z-c*y, c*x-a*z, a*y-b*x


def unit(v):
    return mul(v, 1 / max(1e-9, sqrt(sum(x*x for x in v))))


def joint(name, point, parent=None):
    idx = len(nodes)
    bones[name] = (idx, point)
    if parent:
        p, origin = bones[parent]
        nodes[p].setdefault("children", []).append(idx)
        point = sub(point, origin)
    nodes.append(dict(name=name, translation=point))


joint("Pelvis", (0, .95, 0))
joint("Chest", (0, 1.12, 0), "Pelvis")
joint("Head", (0, 1.51, 0), "Chest")
joint("Mantle", (0, 1.45, -.12), "Chest")
for sign, suffix in [(-1, "R"), (1, "L")]:
    joint("Hip"+suffix, (sign*.096, .927, 0), "Pelvis")
    joint("Knee"+suffix, (sign*.096, .508, .023), "Hip"+suffix)
    joint("Ankle"+suffix, (sign*.096, .093, 0), "Knee"+suffix)
    joint("Arm"+suffix, (sign*.221, 1.413, 0), "Chest")
    joint("Elbow"+suffix, (sign*.263, 1.1, -.006), "Arm"+suffix)
    joint("Wrist"+suffix, (sign*.273, .857, .022), "Elbow"+suffix)


def weight(binding, y):
    if isinstance(binding, str):
        return bones[binding][0], 0, 1., 0.
    low, high, pivot, radius = binding
    t = min(1., max(0., (y-pivot+radius)/(2*radius)))
    t = t*t*(3-2*t)
    return bones[low][0], bones[high][0], 1-t, t


def surface(layer, bind, rows, width=1, length=1):
    # Use the same normal on both sides of the UV seam.
    verts, faces = layers[layer]
    start = len(verts)
    n = len(rows[0])
    for j, row in enumerate(rows):
        for i in range(n+1):
            k = i % n
            dp = sub(row[(k+1) % n], row[k-1])
            dh = sub(rows[min(len(rows)-1, j+1)][k], rows[max(0, j-1)][k])
            normal = unit(cross(dp, dh))
            uv = (width*i/n, length*(1-j/(len(rows)-1)))
            point = row[k]
            # Let the hem follow the two thighs without pulling the belt.
            skin = bind
            if layer in ("Edge", "Coat") and .78 < point[1] < .97 and abs(point[0]) < .245:
                side = "L" if point[0] > 0 else "R"
                skin = ("Hip"+side, "Pelvis", .875, .102)
            verts.append((point, normal, uv, weight(skin, point[1])))
            if i < n and j > 0:
                b = start + j*(n+1) + i
                a = b - n - 1
                faces.extend([a, a+1, b, b, a+1, b+1])


def loft(mat, bind, profile, n=24, form=None, folds=0, uv=(1, 1)):
    rows = []
    for y, rx, rz, *center in profile:
        x0, z0 = (center + [0, 0])[:2]
        row = []
        for i in range(n):
            t = tau*i/n
            r = 1 + folds*(sin(11*t+4*y)+.42*sin(17*t-6*y)+.3*cos(6*t-17*y))
            p = (x0+rx*r*sin(t), y, z0+rz*r*cos(t))
            row.append(form(*p, t) if form else p)
        rows.append(row)
    surface(mat, bind, rows, *uv)


def orb(mat, bind, center, size, n=12, m=8, tilt=0):
    rx, ry, rz = size
    def transform(x, y, z, t):
        return add(center, (x*cos(tilt)-y*sin(tilt), x*sin(tilt)+y*cos(tilt), z))
    profile = []
    for j in range(m+1):
        angle = (j/m-.5)*(pi-.003)
        profile.append((ry*sin(angle), rx*cos(angle), rz*cos(angle)))
    loft(mat, bind, profile, n, transform)


def cord(mat, bind, points, radius, n=8):
    rows = []
    old = (0, 0, 1)
    for i, pos in enumerate(points):
        axis = unit(sub(points[min(i+1, len(points)-1)], points[max(i-1, 0)]))
        tangent = cross(axis, old)
        if sum(v*v for v in tangent) < .001:
            tangent = cross(axis, (0, 1, 0))
        tangent = unit(tangent)
        old = unit(cross(tangent, axis))
        r = radius[i] if isinstance(radius, list) else radius
        rows.append([add(pos, mul(add(mul(tangent, sin(tau*k/n)), mul(old, cos(tau*k/n))), r)) for k in range(n)])
    surface(mat, bind, rows)


def band(mat, bone, y, x, z, w, d, height, slant=0):
    def tilt(a, b, c, theta):
        return a, b+slant*(a-x), c
    loft(mat, bone, [(y+height*f, w*r, d*r, x, z)
        for f, r in [(-.5,.89),(-.4,1),(.4,1),(.5,.89)]], 24, tilt)


def limb(s, side):
    thigh, knee, foot = [name+side for name in ("Hip", "Knee", "Ankle")]
    arm, elbow, hand = [name+side for name in ("Arm", "Elbow", "Wrist")]
    x = s*.096
    # Tapered linen breeches, tall stitched boots, folded cuffs and stacked soles.
    loft("Breeches", (knee, thigh, .51, .09), [
        (.32,.047,.06,x), (.40,.065,.069,x,.012), (.43,.081,.089,x,.01),
        (.47,.068,.078,x,.022), (.53,.075,.087,x,.022), (.58,.076,.08,x,.008),
        (.69,.08,.094,x), (.82,.086,.097,x), (.94,.079,.086,x), (.97,.02,.02,x)
    ], 24, folds=.028, uv=(2, 2))
    loft("Hide", (foot, knee, .094, .036), [
        (.044,.062,.141,x,.069), (.064,.067,.149,x,.073), (.09,.065,.138,x,.071),
        (.11,.056,.115,x,.05), (.138,.054,.075,x,.005), (.16,.058,.066,x,.002),
        (.177,.057,.062,x), (.19,.05,.058,x), (.215,.055,.061,x), (.30,.065,.073,x),
        (.34,.068,.077,x,.004), (.402,.073,.077,x,.012)
    ], 20)
    loft("Sole", foot, [(.002,.001,.001,x,.073),(.002,.064,.146,x,.073),
        (.006,.07,.155,x,.073),(.049,.07,.155,x,.073),(.055,.063,.14,x,.073)])
    band("Strap", knee,.391,x,.011,.079,.086,.054, s*.16)
    band("Strap", knee,.185,x,.002,.061,.068,.021)
    for j in range(4):
        y = .219+j*.039
        cord("Edge", knee, [(x-s*.020,y,.061+j*.006),(x+s*.020,y+.015,.061+j*.006)],.0025,5)
    # Blended elbows, gathered sleeves and bracers.
    loft("Coat", (elbow, arm, 1.10, .070), [
        (1.015,.056,.056,s*.268,.008), (1.031,.08,.079,s*.267,.008),
        (1.059,.072,.077,s*.266), (1.095,.068,.07,s*.262,-.007),
        (1.13,.075,.081,s*.26), (1.21,.07,.075,s*.25),
        (1.32,.086,.09,s*.24), (1.383,.064,.064,s*.203),
        (1.419,.043,.042,s*.194), (1.432,.028,.022,s*.177), (1.444,.004,.005,s*.162)
    ], 24, folds=.038, uv=(1.5,1.8))
    loft("Hide", elbow, [(.832,.043,.045,s*.273,.023),(.864,.046,.05,s*.273,.021),
        (.956,.06,.062,s*.27,.012),(1.023,.068,.071,s*.267,.004)],18)
    for y,r,z in [(.85,.05,.023),(1.011,.077,.007)]:
        band("Strap",elbow,y,s*.27,z,r,r+.005,.024)
        orb("Brass",elbow,(s*(.27+r),y,z),(.006,.008,.008),8,5)
    # Wrists, palms, individual fingers and thumb.
    orb("Skin",hand,(s*.274,.798,.03),(.038,.073,.049),14)
    for j in range(4):
        z = -.002+j*.021
        cord("Skin", hand, [(s*.277,.783,z),(s*.271,.733,z),(s*.254,.704+.007*abs(j-2),z),
            (s*.244,.709+.007*abs(j-2),z)],[.013,.012,.009,.002],7)
    orb("Skin",hand,(s*.252,.793,.069),(.016,.038,.018),10,6,-.35*s)


def outfit():
    spine = ("Pelvis","Chest",1.115,.105)
    loft("Coat",spine,[
        (.848,.19,.16),(.85,.234,.189),(.881,.225,.18),(.901,.218,.175),
        (.925,.2,.151),(.987,.181,.142),(1.05,.166,.125),(1.091,.167,.127),
        (1.117,.171,.129),(1.152,.166,.121),(1.24,.18,.123),(1.332,.21,.139,0,.009),
        (1.402,.229,.132),(1.448,.22,.117),(1.481,.126,.092),(1.51,.068,.068)
    ],48,folds=.019,uv=(3,2))
    band("Edge","Pelvis",.87,0,0,.242,.193,.023)
    band("Strap","Pelvis",1.039,0,0,.182,.143,.080,.074)
    # Buckle, welt, belt studs and leather pouch.
    cord("Brass","Pelvis",[(-.04,1.015,.145),(.04,1.021,.145),(.04,1.07,.145),
                            (-.04,1.064,.145),(-.04,1.015,.145)],.007)
    for k in (-.10,-.074,.074,.1):
        orb("Brass","Pelvis",(k,1.039+.074*k,.144*sqrt(1-(k/.182)**2)),(.006,.006,.005),8,4)
    orb("Hide","Pelvis",(.193,.942,.081),(.067,.092,.072),16,9)
    orb("Strap","Pelvis",(.2,.978,.096),(.069,.047,.068),16)
    orb("Brass","Pelvis",(.212,.959,.161),(.011,.011,.006))
    # Overlapping wool mantle over a short moving back panel.
    loft("Cape","Mantle",[(.83,.004,.003,0,-.23),(.87,.205,.024,0,-.218),
        (1.09,.205,.035,0,-.175),(1.30,.231,.046,0,-.14),(1.45,.173,.042,0,-.103)],
        40,folds=.055,uv=(2,3))
    def drape(x,y,z,t):
        return x,y+.031*sin(t)+.026*cos(t*3)-.022*cos(2*t),z
    loft("Cape","Chest",[(1.338,.341,.19),(1.362,.34,.19),(1.41,.336,.182),
        (1.466,.304,.172),(1.508,.168,.138),(1.542,.101,.103)],
        56,drape,.013,(3,1))
    loft("Edge","Chest",[(1.332,.345,.192),(1.349,.345,.193)],56,drape,.021)
    band("Collar","Chest",1.488,0,0,.149,.15,.088,.13)
    band("Cape","Chest",1.516,0,0,.145,.127,.069,-.12)
    # Bound edges at the neck and a line of stitched braid on the cape.
    band("Edge","Chest",1.534,0,0,.148,.132,.007,-.12)
    loft("Edge","Chest",[(1.357,.342,.192),(1.361,.342,.192)],56,drape,.013)
    # Hammered pin and a row of buttons down the doublet.
    orb("Brass","Chest",(-.105,1.365,.185),(.036,.038,.011),20)
    orb("Enamel","Chest",(-.105,1.365,.195),(.022,.024,.008),16)
    for j in range(4):
        orb("Brass",spine,(0,1.13+j*.052,.131+j*.005),(.009,.009,.006),10,6)
    for s in [-1,1]:
        cord("Edge",spine,[(s*.022,1.065,.132),(s*.024,1.22,.127),
                            (s*.025,1.34,.155)],.003)


def face():
    loft("Skin",("Chest","Head",1.52,.05),[(1.43,.067,.065),(1.62,.058,.059)])
    def features(x,y,z,t):
        if z>0:
            # Recess the orbits, shape the cheekbones, brow ridge, muzzle and chin.
            orbit = exp(-((abs(x)-.043)/.025)**2)
            z += (.009*exp(-((y-1.674)/.013)**2)-.009*exp(-((y-1.647)/.012)**2))*orbit
            z += .011*exp(-((y-1.612)/.022)**2)*exp(-((abs(x)-.052)/.024)**2)
            z += .006*exp(-((y-1.584)/.023)**2)*exp(-(x/.039)**2)
        return x,y,z
    loft("Skin","Head",[(1.527,.01,.012,0,.074),(1.539,.041,.043,0,.055),
        (1.56,.062,.066,0,.036),(1.582,.078,.082,0,.018),(1.605,.086,.092,0,.009),
        (1.62,.094,.095,0,.006),(1.638,.096,.099,0,.001),(1.65,.095,.103),
        (1.661,.094,.106),(1.674,.094,.108),(1.69,.096,.109),(1.72,.093,.105),
        (1.75,.081,.094),(1.776,.05,.062),(1.79,.005,.005)],48,features)
    loft("Skin","Head",[(1.599,.007,.01,0,.104),(1.607,.02,.017,0,.11),
        (1.615,.016,.023,0,.111),(1.626,.011,.015,0,.106),
        (1.654,.011,.01,0,.102),(1.674,.015,.008,0,.098)],16)
    for s in [-1,1]:
        orb("Skin","Head",(s*.094,1.626,-.002),(.019,.035,.018),14,8,s*-.19)
        orb("Lip","Head",(s*.106,1.626,.008),(.006,.02,.009))
        orb("Brass","Head",(s*.101,1.6,.004),(.005,.008,.005))
        orb("Eye","Head",(s*.04,1.646,.093),(.018,.007,.007))
        orb("Enamel","Head",(s*.039,1.646,.1),(.0065,.0065,.003))
        orb("Lash","Head",(s*.039,1.646,.103),(.0039,.004,.0016))
        orb("Eye","Head",(s*.039+.002,1.649,.104),(.0015,.0015,.0013),8,4)
        cord("Lash","Head",[(s*.018,1.646,.1),(s*.03,1.654,.101),
            (s*.046,1.654,.099),(s*.063,1.648,.087)],[.0007,.002,.0025,.001])
        cord("Hair","Head",[(s*.017,1.669,.107),(s*.039,1.674,.108),
            (s*.053,1.675,.099),(s*.071,1.666,.081)],[.003,.005,.004,.001])
        orb("Lip","Head",(s*.013,1.58,.104),(.017,.0045,.005),14,6,-.11*s)
    orb("Lip","Head",(0,1.573,.103),(.024,.005,.006),20)
    cord("Lash","Head",[(-.027,1.578,.104),(0,1.576,.109),(.027,1.578,.104)],.001)
    # Scalp and brushed-back locks. Hairline rises above the eyebrows.
    def hairline(x,y,z,t):
        return x,y-max(0,1-(y-1.706)/.092)*(.045*(1-cos(t))+.025*sin(t)**2),z
    loft("Hair","Head",[(1.706,.104,.114),(1.726,.108,.119),
        (1.75,.098,.107),(1.784,.075,.079),(1.804,.042,.043),(1.811,.001,.001)],
         36,hairline,.013)
    for i in range(-12,13):
        k=i/12
        r=sqrt(max(0,1-k*k))
        cord("HairLight" if i%3==0 else "Hair", "Head", [
            (.094*k,1.652+.046*r,.104*r),(.092*k+.01,1.726+.026*r,.096*r),
            (.093*k+.012,1.757+.053*r,.018),(.071*k,1.745+.043*r,-.06),
            (.038*k,1.675,-.109)],[.004,.011,.011,.012,.006],8)
    orb("Hair","Head",(0,1.695,-.064),(.09,.084,.061),24,10)
    orb("Hair","Head",(0,1.714,-.135),(.073,.079,.069),20,12)
    band("Edge","Head",1.69,0,-.135,.075,.07,.014)


def save():
    data = bytearray()
    views, accessors, materials, parts = [], [], [], []

    def pack(rows, kind, fmt="f", bounds=False):
        while len(data) % 4:
            data.append(0)
        start = len(data)
        for row in rows:
            data.extend(struct.pack("<"+fmt*len(row),*row))
        views.append(dict(buffer=0,byteOffset=start,byteLength=len(data)-start))
        ref = dict(bufferView=len(views)-1,componentType={"f":5126,"H":5123}[fmt],
                   count=len(rows),type=kind)
        if bounds:
            ref.update(min=list(map(min,zip(*rows))),max=list(map(max,zip(*rows))))
        accessors.append(ref)
        return len(accessors)-1

    for material,(v, i) in layers.items():
        materials.append(dict(name=material, pbrMetallicRoughness=dict(metallicFactor=0)))
        attrs = {
            "POSITION":pack([r[0] for r in v],"VEC3",bounds=True),
            "NORMAL":pack([r[1] for r in v],"VEC3"),
            "TEXCOORD_0":pack([r[2] for r in v],"VEC2"),
            "JOINTS_0":pack([(r[3][0],r[3][1],0,0) for r in v],"VEC4","H"),
            "WEIGHTS_0":pack([(r[3][2],r[3][3],0,0) for r in v],"VEC4")
        }
        parts.append(dict(attributes=attrs,indices=pack([(j,) for j in i],"SCALAR","H"),
                          material=len(materials)-1))
    matrices = [(1,0,0,0,0,1,0,0,0,0,1,0,-x,-y,-z,1) for _,(x,y,z) in bones.values()]
    skin = dict(joints=list(range(len(nodes))), skeleton=0,
                inverseBindMatrices=pack(matrices,"MAT4"))
    nodes.append(dict(name="Villager",mesh=0,skin=0))
    doc = dict(asset=dict(version="2.0",generator="Bellwater tailor"),scene=0,
               scenes=[dict(nodes=[0,len(nodes)-1])],nodes=nodes,skins=[skin],
               meshes=[dict(primitives=parts)],materials=materials,
               buffers=[dict(byteLength=len(data))],bufferViews=views,accessors=accessors)
    meta = json.dumps(doc,separators=(",",":")).encode()
    meta += b" "*((-len(meta)) % 4)
    header = struct.pack("<4sIIII",b"glTF",2,28+len(meta)+len(data),len(meta),0x4E4F534A)
    OUTPUT.write_bytes(header+meta+struct.pack("<I4s",len(data),b"BIN\0")+data)
    print(len(bones),"bones,",sum(len(i)//3 for v,i in layers.values()),"triangles")


if __name__ == "__main__":
    limb(-1,"R")
    limb(1,"L")
    outfit()
    face()
    save()
