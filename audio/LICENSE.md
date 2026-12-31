# Sound sources and licence

Every sound in this folder is original and was synthesised from scratch by
`tools/audio/make_sounds.py` (filtered noise, tones and impulse trains in numpy). No recordings
from other people are used. They are released under **CC0 1.0** (public domain dedication):
https://creativecommons.org/publicdomain/zero/1.0/

The radio voice lines (`radio_*.ogg`) were spoken by **espeak-ng** 1.51 and then band-passed,
overdriven and given squelch by the same script. espeak-ng is GPL-3.0 software; its licence
covers the program, not the speech it outputs, so the lines are CC0 too.

| File | What it is | Source | Licence |
| --- | --- | --- | --- |
| rotor_loop | Main rotor blade slap, 16 Hz, 2 s loop | synthesised | CC0 |
| turbine_loop | T700 turbine whine and exhaust roar, 2 s loop | synthesised | CC0 |
| turbine_start | Starter, light-off and spool-up, 9 s | synthesised | CC0 |
| wind_loop | Airflow, 4 s loop | synthesised | CC0 |
| minigun_loop, minigun_spinup, minigun_spindown | M134 at 3000 rpm and its motor | synthesised | CC0 |
| rifle_0..2, mg_shot, sniper_shot | Small-arms shots with outdoor tail | synthesised | CC0 |
| rpg_launch, explosion_0..1 | RPG launch, blasts | synthesised | CC0 |
| hit_metal_0..2, bullet_crack | Rounds hitting the airframe, rounds passing close | synthesised | CC0 |
| caution_chime, warning_loop, hit_alarm | Cockpit caution and warning tones | synthesised | CC0 |
| missile_warning, flare_pop | Missile launch warning tone, flare cartridge firing | synthesised (make_sounds.py missile_warning) | CC0 |
| low_rotor_horn | Low rotor RPM horn, 0.5 s loop | synthesised (make_sounds.py low_rotor) | CC0 |
| radio_* | Squad and crew radio calls | espeak-ng + radio filter | CC0 |
| rotor_loop, turbine_loop, turbine_start, minigun_* (v2) | Remade by tools/audio/make_bh_sounds.py | synthesised | CC0 |
| bh_tailrotor_loop, bh_turbine_stop, bh_cabin_loop, bh_door_open, bh_door_close | Black Hawk tail rotor, shutdown, cabin, sliding door | synthesised | CC0 |
| mi8_rotor_loop, mi8_tailrotor_loop, mi8_turbine_loop, mi8_turbine_start, mi8_turbine_stop, mi8_cabin_loop | Mi-8 rotor (15 Hz loop), tail rotor, TV3-117 engines, cabin | synthesised (make_mi8_sounds.py) | CC0 |
| dshk_shot_0..1, dshk_burst_loop | DShK 12.7 mm single shots and 600 rpm loop | synthesised | CC0 |
| s5_rocket_0..1 | S-5 rocket leaving a UB-32 pod | synthesised | CC0 |
| mi8_door_open, mi8_door_close, cockpit_switch | Mi-8 sliding door, cockpit switch click | synthesised | CC0 |

To swap in real recordings later, drop an .ogg with the same name in this folder (and add a row
here with its source and licence). GameAudio picks up whatever is in the folder by name.
| uh1b_rotor_loop, uh1b_rotor_slap_loop | UH-1B two-blade rotor (11 Hz, 2 s loops), normal and blade slap | synthesised by tools/audio/make_uh1b_sounds.py | CC0 |
| uh1b_tailrotor_loop, uh1b_turbine_loop, uh1b_cabin_loop | Huey tail rotor, T53 whine, open-door cabin | synthesised | CC0 |
| uh1b_startup, uh1b_shutdown | Huey start-up and shutdown with rotor run-up/run-down | synthesised | CC0 |
| m60_shot_0..1, m60_burst_loop | M60D 7.62 mm door gun | synthesised | CC0 |
| ffar_rocket_0..1 | 2.75 in FFAR from the XM-3 | synthesised | CC0 |
| uh1b_door_open/close, uh1b_pilotdoor_open/close | Sliding cabin door, hinged cockpit door | synthesised | CC0 |
| fire_bottle | Engine fire bottle discharge (squib pop + halon rush) | synthesised (make_sounds.py fire_bottle) | CC0 |
| gazelle_rotor_loop, gazelle_turbine_loop | Gazelle 3-blade rotor (19 Hz, 2 s loop), Astazou whine + fenestron buzz | synthesised by tools/audio/make_gazelle_sounds.py | CC0 |
| gazelle_startup, gazelle_shutdown, gazelle_door_open/close | Gazelle start-up, shutdown, hinged doors | synthesised | CC0 |
| m621_burst_loop | GIAT M621 20 mm cannon, 750 rpm loop | synthesised | CC0 |
| sneb_rocket_0..1, hot_launch | 68 mm SNEB rocket; HOT missile eject, boost and sustainer | synthesised | CC0 |
| rwr_new, rwr_track, rwr_lock | Radar warning receiver: a new radar, tracked, locked on | synthesised by tools/audio/make_radar_sounds.py | CC0 |
| c130_prop_loop | Four C-130H propellers out of step (68 Hz, 8 s loop) | synthesised by tools/audio/make_c130_sounds.py | CC0 |
| rotor_*, slap_*, tail_*, turbine_*, prop_c130 | Rotor wash, blade slap, tail rotors, turboshafts and propellers of every helicopter and the C-130, from their blade counts, rotor and shaft speeds; the rotors with real blade passes from the recordings below | tools/audio/make_machines.py | CC0 |
| whine_*, jet_roar, jet_burner | Jet intakes, exhaust, afterburner, with the recordings below | made by tools/audio/make_machines.py | CC0 |
| engine_*, track_steel, track_rubber, tyres | Ground vehicles' engines, tracks and tyres, some with the recordings below | made by tools/audio/make_machines.py | CC0 |
| gun_*_loop, cannon_*, howitzer_*, autocannon_*, heavy_mg_*, blast_* | Aircraft cannons, tank guns, howitzers, autocannons, explosions near and far | synthesised by tools/audio/make_machines.py | CC0 |
| truck_engine_loop, track_engine_loop, track_clatter_loop | Truck diesel, tracked vehicle's V8 diesel with turbocharger, running track (4 s loops) | synthesised by tools/audio/make_vehicle_sounds.py | CC0 |

The A-10 cockpit's sounds (`a10_*.ogg`: APU and engine whine, static, seeker growl, Morse
identifiers, warning tones, breathing, air, gun, switch clicks) are synthesised from scratch by
`tools/audio/make_a10_sounds.py`, also CC0.

The crew's voices (`crew_voice_0..4.ogg`) are made by `tools/audio/make_crew_voices.py` with Piper
(https://github.com/rhasspy/piper, MIT) and its "en-us-libritts-high" voice, trained on LibriTTS
(Zen et al., http://www.openslr.org/60/), which is licensed CC BY 4.0.

The cockpit's warning voice (`cockpit_voice.ogg`) is made by `tools/audio/make_cockpit_voice.py` with the
same Piper voice, so the same CC BY 4.0 credit applies.

## Recordings (tools/audio/recordings/)

Seven-second cuts worked into the rotor, jet, engine and track sounds by `tools/audio/make_machines.py`. All from the
sound effects of the USC Cinema and Sunset Editorial collections on archive.org, each item marked CC0 1.0:

| cut | recording | item |
|---|---|---|
| heli_two_blade | R03-02 Helicopter Flying in Place | https://archive.org/details/Red_Library_Aircraft_Misc |
| heli_turbine | R03-07 Jet Helicopter In and Stop | https://archive.org/details/Red_Library_Aircraft_Misc |
| heli_hover, heli_fast, heli_fast_near | G36-19 Constant Hover, G36-11 In Hovering, G36-20 Hovers | https://archive.org/details/GOLD_TAPE_36_Helicopters |
| jet_far, jet_steady, jet_whine | G08-22, G08-23, G09-18 Constant Jet Noise | https://archive.org/details/GOLD_TAPE_08_09_10_11_Aircraft-Jets |
| jet_taxi, jet_f4, jet_f105 | G08-27 Jet Idle or Taxi, G08-25 4-E Jet Constant Noise, G10-04 F-105 Jet Constant Whine | https://archive.org/details/GOLD_TAPE_08_09_10_11_Aircraft-Jets |
| army_truck, bulldozer, light_tank, tanks_close | G15-02 Steady Army Truck, G15-18 Bulldozer Driving, G15-21 Light Tank, G15-26 Tanks Close Up | https://archive.org/details/GOLD_TAPE_15_Tanks_Bulldozers |
