"""Hit zones of the jets of spec_jet.py, from sizes read off their models (`report`): data/damage/<id>.json.
    python3 tools/jets/damage_zones.py
Model frame: -Z nose, +Y up, +X right, origin on the ground."""
import copy, json
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / 'data' / 'damage'
BASE = json.loads((OUT / 'f16.json').read_text())
ZONE = {z['id']: z for z in BASE['zones']}

JETS = {
    'f15': dict(name='F-15C', kg=5000, burn=1.6, systems='Three systems; any one of them flies it.', authority=.4,
        armour='F-15C: no armour to speak of, but two engines side by side, three hydraulic systems and two fins: one came home with a wing missing.',
        fuselage=[(0, 2.0, -2.5), (1.6, 1.5, 13.0), 1250], wing=[(4.0, 2.37, 1.8), (4.6, .3, 3.5), 520], boom=[(0, 2.2, 6.3), (2.6, .9, 2.4), 420],
        fin=[(1.65, 4.2, 6.0), (.25, 3.0, 2.2), 230], pilot=(0, 3.05, -5.9), engine=[(.78, 2.25, 4.0), (1.1, 1.2, 5.5), 240], hyd=(.4, 2.3, 1.2),
        fuel=[(0, 2.3, -1.5), (1.4, .8, 4.5)], tanks=[(0, 2.37, 1.5), (7.0, .2, 2.0)]),
    'mig29': dict(name='MIG-29', kg=3400, burn=1.4, systems='Two systems move the controls through rods; without both it cannot be flown.', authority=.2,
        armour='MiG-29: a plate behind the seat and little else; two engines far apart, so one hit seldom takes both.',
        fuselage=[(0, 1.9, -2.5), (1.3, 1.3, 12.0), 1000], wing=[(3.8, 1.79, 1.6), (4.0, .28, 3.0), 420], boom=[(0, 1.9, 5.6), (2.6, .6, 2.2), 340],
        fin=[(1.88, 3.3, 4.3), (.25, 2.6, 2.4), 200], pilot=(0, 2.6, -4.4), engine=[(.97, 1.6, 3.0), (1.0, 1.0, 5.0), 220], hyd=(.4, 2.0, 1.0),
        fuel=[(0, 2.1, -1.0), (1.2, .7, 3.6)], tanks=[(0, 1.79, 1.4), (6.0, .2, 1.8)]),
    'tornado': dict(name='TORNADO GR.1', kg=4600, burn=1.2, systems='Two systems, one on each engine; it needs one of them.', authority=.3,
        armour='Tornado GR.1: hardly any armour; speed at treetop height is its protection. Two small engines side by side.',
        fuselage=[(0, 2.0, -1.5), (1.5, 1.5, 13.0), 1250], wing=[(3.8, 2.44, 1.6), (4.4, .3, 2.2), 480], boom=[(0, 2.3, 4.9), (1.8, 1.0, 1.8), 420],
        fin=[(0, 4.5, 5.4), (.25, 3.0, 2.6), 260], pilot=(0, 2.75, -4.8), engine=[(.56, 2.2, 3.2), (1.0, 1.1, 4.2), 220], hyd=(.4, 1.7, .6),
        fuel=[(0, 2.3, -.8), (1.3, .8, 4.0)], tanks=[(0, 2.44, 1.4), (6.0, .2, 1.4)]),
    'su24': dict(name='SU-24M', kg=8000, burn=2.2, systems='Three systems; any one of them flies it.', authority=.4,
        armour='Su-24M: a big, strong airframe with plates under the crew, but the fuel sits all along the body.',
        fuselage=[(0, 2.4, -2.0), (2.2, 1.6, 17.0), 1650], wing=[(4.8, 2.76, 3.0), (5.4, .32, 3.0), 600], boom=[(0, 2.6, 9.0), (2.0, 1.1, 2.6), 520],
        fin=[(0, 5.1, 8.8), (.28, 3.2, 3.0), 300], pilot=(-.36, 3.0, -7.4), engine=[(.57, 2.5, 6.0), (1.1, 1.2, 6.0), 260], hyd=(.5, 2.1, 1.0),
        fuel=[(0, 2.7, -.5), (1.9, .9, 6.0)], tanks=[(0, 2.76, 2.8), (6.4, .2, 1.8)]),
    'rf4': dict(name='RF-4C', kg=5400, burn=1.6, systems='Three systems that ran close together: in Vietnam one hit often took all of them.', authority=.2,
        armour='RF-4C: no guns, no missiles and no armour: it takes its pictures and runs.',
        fuselage=[(0, 1.75, -1.5), (1.5, 1.4, 14.0), 1150], wing=[(3.6, 1.8, 2.4), (4.2, .3, 3.0), 480], boom=[(0, 2.1, 6.3), (.9, .8, 3.0), 360],
        fin=[(0, 3.7, 6.6), (.25, 2.2, 2.6), 240], pilot=(0, 2.65, -5.4), engine=[(.6, 1.65, 2.4), (1.0, 1.1, 5.0), 230], hyd=(.35, 2.2, 2.0),
        fuel=[(0, 2.3, 0.0), (1.2, .7, 5.0)], tanks=[(0, 1.8, 2.0), (5.6, .2, 2.0)]),
    'su17': dict(name='SU-17M4R', kg=3700, burn=1.5, systems='Two systems; it needs one of them.', authority=.3,
        armour='Su-17M4R: plates beside and under the pilot, one big engine in a strong round body.',
        fuselage=[(0, 1.95, -.8), (1.3, 1.4, 13.0), 1200], wing=[(3.8, 1.7, 2.0), (4.4, .3, 2.6), 460], boom=[(0, 2.0, 7.0), (1.2, 1.2, 2.0), 400],
        fin=[(0, 4.0, 6.6), (.25, 2.4, 2.4), 240], pilot=(0, 2.7, -5.0), engine=[(0, 1.95, 4.6), (1.2, 1.2, 4.6), 260], hyd=(.4, 1.6, 1.6),
        fuel=[(0, 2.2, -1.0), (1.1, .8, 4.4)], tanks=[(0, 1.7, 1.8), (5.6, .2, 1.6)]),
    'f104': dict(name='F-104G', kg=3900, burn=1.25, systems='Two systems; it needs one of them.', authority=.3,
        armour='F-104G: a thin skin round one big engine and no armour; nothing is spare.',
        fuselage=[(0, 1.55, -2.0), (1.4, 1.2, 13.0), 950], wing=[(2.2, 1.35, 1.1), (2.4, .22, 2.2), 380], boom=[(0, 1.75, 4.8), (1.5, 1.2, 2.4), 340],
        fin=[(0, 3.0, 5.4), (.22, 2.2, 2.6), 210], pilot=(0, 1.95, -5.3), engine=[(0, 1.7, 3.6), (1.1, 1.1, 4.4), 230], hyd=(.35, 1.4, .6),
        fuel=[(0, 1.9, -1.0), (1.1, .7, 3.6)], tanks=[(0, 1.1, .7), (7.1, .5, 4.5)]),
    'mig21': dict(name='MIG-21SM', kg=2600, burn=.85, systems='Two systems; it needs one of them.', authority=.3,
        armour='MiG-21SM: a plate behind the seat and thick glass ahead; the fuel sits all round the one engine.',
        fuselage=[(0, 1.65, -1.2), (1.2, 1.2, 10.5), 820], wing=[(2.0, 1.55, 1.4), (2.6, .2, 2.8), 340], boom=[(0, 1.67, 4.4), (1.2, 1.1, 2.2), 300],
        fin=[(0, 3.2, 5.4), (.22, 1.9, 2.8), 190], pilot=(0, 2.1, -2.9), engine=[(0, 1.65, 3.4), (1.0, 1.0, 4.0), 210], hyd=(.3, 1.4, .6),
        fuel=[(0, 2.0, -.2), (.9, .7, 3.2)], tanks=[(0, 1.58, 1.0), (4.0, .2, 1.8)]),
    'mig23': dict(name='MIG-23M', kg=4600, burn=1.5, systems='Two systems; it needs one of them.', authority=.3,
        armour='MiG-23M: a strong frame round the wing hinges, a plate behind the seat, one big engine.',
        fuselage=[(0, 2.1, -1.5), (1.6, 1.4, 13.0), 1150], wing=[(3.6, 2.4, 1.8), (4.2, .26, 2.2), 430], boom=[(0, 2.2, 5.4), (1.5, 1.3, 2.6), 380],
        fin=[(0, 3.9, 5.3), (.24, 2.2, 3.2), 230], pilot=(0, 2.35, -4.3), engine=[(0, 2.15, 4.0), (1.2, 1.2, 5.0), 240], hyd=(.4, 1.8, 1.0),
        fuel=[(0, 2.2, .4), (1.3, .8, 3.6)], tanks=[(0, 2.5, .6), (3.6, .25, 2.2)]),
}


def zone(like, center, size=None, hp=None, **more):
    z = copy.deepcopy(ZONE[like])
    z['center'] = [round(c, 3) for c in center]
    if size:
        z['size'] = list(size)
    if hp:
        z['hp'] = hp
    z.update(more)
    return z


def left(p):
    return (-p[0], p[1], p[2])


for jet, q in JETS.items():
    zones = [zone('fuselage', *q['fuselage'])]
    c, s, hp = q['wing']
    zones += [zone('wing_l', left(c), s, hp), zone('wing_r', c, s, hp), zone('tail_boom', *q['boom'])]
    c, s, hp = q['fin']
    zones.append(zone('tail_fin', c, s, hp))
    if c[0]:
        zones.append(zone('tail_fin', left(c), s, hp, id='tail_fin_l', name='LEFT FIN'))
        zones[-2]['name'] = 'RIGHT FIN'
    zones.append(zone('pilot', q['pilot']))
    c, s, hp = q['engine']
    if c[0]:
        for k, side, p in ((1, 'LEFT', left(c)), (2, 'RIGHT', c)):
            e = zone('engine_1', p, s, hp, id='engine_%d' % k, name=side + ' ENGINE')
            e['params'] = dict(e['params'], power_share=0.5)
            zones.append(e)
    else:
        zones.append(zone('engine_1', c, s, hp))
    zones += [zone('hyd_1', left(q['hyd'])), zone('hyd_2', q['hyd']), zone('fuel', *q['fuel']), zone('fuel_r', *q['tanks'])]
    d = {'_comment': 'Hit zones (see blackhawk.json for what every field means), written by tools/jets/damage_zones.py off models/%s.glb.' % jet,
         'aircraft': q['name'], 'plane': True, 'fuel_kg': float(q['kg']), 'fuel_burn_kg_s': q['burn'], 'armour': q['armour'],
         'boost_off': dict(BASE['boost_off'], authority=q['authority']), 'hydraulics': q['systems'], 'zones': zones}
    (OUT / (jet + '.json')).write_text(json.dumps(d, indent=1) + '\n')
