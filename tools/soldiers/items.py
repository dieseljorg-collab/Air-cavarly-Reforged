"""Puts the items of one side together. Used by bake.py."""
import bpy

import garments
import human
import kit

AFRICAN = {"macrodetails/african-male-young": 1.0, "macrodetails/universal-male-young-averagemuscle-averageweight": 1.0, "nose/nose-scale-horiz-decr": 0.2}
ASIAN = {"macrodetails/asian-male-young": 0.75, "macrodetails/caucasian-male-young": 0.25, "macrodetails/universal-male-young-averagemuscle-averageweight": 1.0}
SLAV = {"macrodetails/caucasian-male-young": 1.0, "macrodetails/universal-male-young-averagemuscle-averageweight": 1.0, "head/head-square": 0.35, "nose/nose-hump-decr": 0.3,
        "cheek/l-cheek-bones-incr": 0.5, "cheek/r-cheek-bones-incr": 0.5}
WEST = dict(human.YOUNG, **{"chin/chin-prominent-incr": 0.4, "head/head-rectangular": 0.25})


def make(side, cloth_dir):
    man = human.Human(human.YOUNG)
    cloth = {}
    for p in ("Jacket", "Trousers"):
        n = side + "_" + p
        with bpy.data.libraries.load("%s/%s.blend" % (cloth_dir, n)) as (_, t):
            t.objects = [n]
        cloth[n] = t.objects[0]
        bpy.context.scene.collection.objects.link(cloth[n])
    jk = cloth[side + "_Jacket"]
    out = {}
    u = kit.uniform(man, cloth, side)
    if side == "US":
        v = kit.vest(man, jk)
        w = kit.us_web(man, v, jk)
        over = [v.high[0], jk]
        a = [kit.head(human.Human(WEST), "HeadA", (0.80, 0.60, 0.48), (0.25, 0.17, 0.10)), kit.head(human.Human(AFRICAN), "HeadB", (0.43, 0.28, 0.20), (0.06, 0.05, 0.045), 0.25)]
        items = [u, v, w, *a, kit.hands(man, "HandsA", (0.77, 0.57, 0.45)), kit.hands(man, "HandsB", (0.41, 0.27, 0.20)), kit.pasgt(man), kit.soft_hat(man, "Boonie", "boonie"),
                 kit.medic(man, jk, over, "US"), kit.gunner(man, over, "US"), kit.pack(man, over, "US")]
    else:
        w = kit.su_web(man, jk, u)
        over = [jk]
        a = [kit.head(human.Human(SLAV), "HeadA", (0.81, 0.62, 0.50), (0.38, 0.27, 0.16)), kit.head(human.Human(ASIAN), "HeadB", (0.70, 0.51, 0.37), (0.07, 0.06, 0.05), 0.2)]
        items = [u, w, *a, kit.hands(man, "HandsA", (0.77, 0.57, 0.45)), kit.ssh68(man), kit.soft_hat(man, "FieldCap", "cap"),
                 kit.medic(man, jk, over, "SU"), kit.gunner(man, over, "SU"), kit.rocket_pack(man, over), kit.pack(man, over, "SU")]
    return man, {i.name: i for i in items}


# what each variant is made of
VARIANTS = {
    "US": {
        "F_Rifleman": ("US_Uniform", "US_Vest", "US_Web", "HeadA", "HandsA", "PASGT"),
        "F_Rifleman2": ("US_Uniform", "US_Vest", "US_Web", "HeadB", "HandsB", "PASGT", "US_Pack"),
        "F_Medic": ("US_Uniform", "US_Vest", "US_Web", "HeadA", "HandsA", "PASGT", "US_MedicKit"),
        "F_Gunner": ("US_Uniform", "US_Vest", "US_Web", "HeadB", "HandsB", "PASGT", "US_GunnerKit"),
        "F_Sniper": ("US_Uniform", "US_Vest", "US_Web", "HeadA", "HandsA", "Boonie"),
    },
    "SU": {
        "E_Rifleman": ("SU_Uniform", "SU_Web", "HeadA", "HandsA", "SSh68"),
        "E_Rifleman2": ("SU_Uniform", "SU_Web", "HeadB", "HandsA", "SSh68", "SU_Pack"),
        "E_Medic": ("SU_Uniform", "SU_Web", "HeadB", "HandsA", "SSh68", "SU_MedicKit"),
        "E_Gunner": ("SU_Uniform", "SU_Web", "HeadA", "HandsA", "SSh68", "SU_GunnerKit"),
        "E_Sniper": ("SU_Uniform", "SU_Web", "HeadA", "HandsA", "FieldCap"),
        "E_Rocket": ("SU_Uniform", "SU_Web", "HeadB", "HandsA", "SSh68", "E_RocketKit"),
    },
}
