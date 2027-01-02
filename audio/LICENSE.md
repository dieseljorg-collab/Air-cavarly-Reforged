# Sound sources and licence

The sounds here are made by the scripts in `tools/audio/`: some synthesised from scratch (filtered noise, tones and
impulse trains in numpy), some built from public domain recordings (`tools/audio/recordings/`, listed below with their
sources). All are released under **CC0 1.0** (public domain dedication), except the spoken voices, which carry a
CC BY 4.0 credit, and what is made from the Freesound recordings, whose authors are credited at the end: https://creativecommons.org/publicdomain/zero/1.0/

| File | What it is | Source | Licence |
| --- | --- | --- | --- |
| rotor_loop | Main rotor blade slap, 16 Hz, 2 s loop | synthesised | CC0 |
| turbine_loop | T700 turbine whine and exhaust roar, 2 s loop | synthesised | CC0 |
| turbine_start | Starter, light-off and spool-up, 9 s | synthesised | CC0 |
| minigun_spinup, minigun_spindown | M134's barrel motor | synthesised | CC0 |
| rifle_* (AK-47), m16_*, mg_shot, sniper_shot, m60_*, heavy_mg_*, dshk_*, minigun_loop | Rifles and machine guns; the bursts repeat a real shot at the gun's rate of fire | real recordings (table below) + make_real.py | CC0 |
| autocannon_*, m621_burst_loop, gun_*_loop, a10_gun_loop, a10_gun_end | 20 to 30 mm cannons, from a real 30 mm Mk 46 and a 20 mm Phalanx (the M61 Gatling) at each cannon's rate of fire | real recordings + make_real.py | CC0 |
| cannon_*, howitzer_*, blast_*, explosion_* | Tank guns, howitzers, bombs and grenades, near and far | real recordings + make_real.py | CC0 |
| rpg_launch, ffar_rocket_*, s5_rocket_*, sneb_rocket_*, hot_launch, hellfire_launch, flare_pop | Rockets and missiles leaving, from a real bazooka and rocket; flare cartridge | real recordings + make_real.py | CC0 |
| bullet_crack, hit_metal_*, *_door_open, *_door_close, wind_loop | Bullets passing and hitting metal, doors, wind | real recordings + make_real.py | CC0 |
| radio_* | Squad and crew radio calls | Piper + radio filter (make_radio.py), see below | CC BY 4.0 credit |
| caution_chime, warning_loop, hit_alarm | Cockpit caution and warning tones | synthesised | CC0 |
| missile_warning | Missile launch warning tone | synthesised (make_sounds.py missile_warning) | CC0 |
| low_rotor_horn | Low rotor RPM horn, 0.5 s loop | synthesised (make_sounds.py low_rotor) | CC0 |
| rotor_loop, turbine_loop, turbine_start, minigun_* (v2) | Remade by tools/audio/make_bh_sounds.py | synthesised | CC0 |
| bh_tailrotor_loop, bh_turbine_stop, bh_cabin_loop | Black Hawk tail rotor, shutdown, cabin | synthesised | CC0 |
| mi8_rotor_loop, mi8_tailrotor_loop, mi8_turbine_loop, mi8_turbine_start, mi8_turbine_stop, mi8_cabin_loop | Mi-8 rotor (15 Hz loop), tail rotor, TV3-117 engines, cabin | synthesised (make_mi8_sounds.py) | CC0 |
| chute_open, body_land | An ejected pilot's parachute cracking open, his landing | synthesised (tools/ejection/sounds.py) | CC0 |
| drag_chute | A jet's brake parachute: door, line, canopy filling | synthesised (tools/ejection/sounds.py) | CC0 |
| cockpit_switch | Cockpit switch click | synthesised | CC0 |

To swap in real recordings later, drop an .ogg with the same name in this folder (and add a row
here with its source and licence). GameAudio picks up whatever is in the folder by name.
| uh1b_rotor_loop, uh1b_rotor_slap_loop | UH-1B two-blade rotor (11 Hz, 2 s loops), normal and blade slap | synthesised by tools/audio/make_uh1b_sounds.py | CC0 |
| uh1b_tailrotor_loop, uh1b_turbine_loop, uh1b_cabin_loop | Huey tail rotor, T53 whine, open-door cabin | synthesised | CC0 |
| uh1b_startup | Huey start-up, a minute in 16 s | real recording (table below) + make_real.py | CC BY |
| uh1b_shutdown | Huey shutdown with rotor run-down | synthesised | CC0 |
| fire_bottle | Engine fire bottle discharge (squib pop + halon rush) | synthesised (make_sounds.py fire_bottle) | CC0 |
| gazelle_rotor_loop, gazelle_turbine_loop | Gazelle 3-blade rotor (19 Hz, 2 s loop), Astazou whine + fenestron buzz | synthesised by tools/audio/make_gazelle_sounds.py | CC0 |
| gazelle_startup, gazelle_shutdown | Gazelle start-up, shutdown | synthesised | CC0 |
| rwr_new, rwr_track, rwr_lock | Radar warning receiver: a new radar, tracked, locked on | synthesised by tools/audio/make_radar_sounds.py | CC0 |
| c130_prop_loop | Four C-130H propellers out of step (68 Hz, 8 s loop) | synthesised by tools/audio/make_c130_sounds.py | CC0 |
| rotor_*, slap_*, tail_*, turbine_*, prop_c130 | Rotor wash, blade slap, tail rotors, turboshafts and propellers of every helicopter and the C-130, from their blade counts, rotor and shaft speeds; the rotors with real blade passes from the recordings below | tools/audio/make_machines.py | CC0 |
| whine_*, jet_roar, jet_burner | Jet intakes, exhaust, afterburner, with the recordings below | made by tools/audio/make_machines.py | CC0 |
| engine_*, track_steel, track_rubber, tyres | Ground vehicles' engines, tracks and tyres, some with the recordings below | made by tools/audio/make_machines.py | CC0 |
| truck_engine_loop, track_engine_loop, track_clatter_loop | Truck diesel, tracked vehicle's V8 diesel with turbocharger, running track (4 s loops) | synthesised by tools/audio/make_vehicle_sounds.py | CC0 |

The A-10 cockpit's sounds (`a10_*.ogg`: APU and engine whine, static, seeker growl, Morse
identifiers, warning tones, breathing, air, switch clicks) are synthesised from scratch by
`tools/audio/make_a10_sounds.py`, also CC0.

The crew's voices (`crew_voice_0..4.ogg`) are made by `tools/audio/make_crew_voices.py` with Piper
(https://github.com/rhasspy/piper, MIT) and its "en-us-libritts-high" voice, trained on LibriTTS
(Zen et al., http://www.openslr.org/60/), which is licensed CC BY 4.0.

The cockpit's warning voice (`cockpit_voice.ogg`) is made by `tools/audio/make_cockpit_voice.py` with the
same Piper voice, and so are the radio calls (`radio_*.ogg`, `tools/audio/make_radio.py`): the same CC BY 4.0 credit applies.
The Soviet officer who questions a captured pilot (`interrogator.ogg`, `tools/audio/make_interrogator.py`) is that voice too, with the same credit.

## Recordings (tools/audio/recordings/)

Seven-second cuts worked into the rotor, jet, engine and track sounds by `tools/audio/make_machines.py`. All from the
sound effects of the USC Cinema and Sunset Editorial collections on archive.org, each item marked CC0 1.0:

| cut | recording | item |
|---|---|---|
| heli_two_blade | R03-02 Helicopter Flying in Place | https://archive.org/details/Red_Library_Aircraft_Misc |
| heli_turbine | R03-07 Jet Helicopter In and Stop | https://archive.org/details/Red_Library_Aircraft_Misc |
| heli_hover, heli_fast, heli_fast_near | G36-19 Constant Hover, G36-11 In Hovering, G36-20 Hovers | https://archive.org/details/GOLD_TAPE_36_Helicopters |
| jet_steady, jet_whine | G08-23, G09-18 Constant Jet Noise | https://archive.org/details/GOLD_TAPE_08_09_10_11_Aircraft-Jets |
| jet_taxi, jet_f4, jet_f105 | G08-27 Jet Idle or Taxi, G08-25 4-E Jet Constant Noise, G10-04 F-105 Jet Constant Whine | https://archive.org/details/GOLD_TAPE_08_09_10_11_Aircraft-Jets |
| army_truck, bulldozer, light_tank, tanks_close | G15-02 Steady Army Truck, G15-18 Bulldozer Driving, G15-21 Light Tank, G15-26 Tanks Close Up | https://archive.org/details/GOLD_TAPE_15_Tanks_Bulldozers |

The shots, blasts, rockets, impacts, doors and wind that `tools/audio/make_real.py` builds on (same collections, each item marked CC0 1.0):

| cut | recording | from second | item |
|---|---|---|---|
| rifle_open_a | RIFLE/GUNRif_Rifle shots with good reverb_CS_USC | 8.68 | https://archive.org/details/SSE_Library_GUNS |
| gun75_a | R12-37-75mm Gun Firing | 13.68 | https://archive.org/details/Red_Library_Guns_Artillery |
| gun75_b | R12-37-75mm Gun Firing | 9.62 | https://archive.org/details/Red_Library_Guns_Artillery |
| gun155 | R12-36-155mm Howitzer Fires | 8.25 | https://archive.org/details/Red_Library_Guns_Artillery |
| gun_away_a | G33-20-Loud Burst and Roar | 10.22 | https://archive.org/details/GOLD_TAPE_33_Explosions_and_War |
| gun_away_b | G33-20-Loud Burst and Roar | 4.28 | https://archive.org/details/GOLD_TAPE_33_Explosions_and_War |
| blast_a | R30-06-Big Crisp Explosions | 3.15 | https://archive.org/details/Red_Library_Explosions |
| blast_b | R30-06-Big Crisp Explosions | 9.75 | https://archive.org/details/Red_Library_Explosions |
| blast_c | REAL/EXPLReal_Single heavy explosions 1_CS_USC | 0.03 | https://archive.org/details/SSE_Library_EXPLOSIONS |
| blast_away_a | G33-32-Distant Bomb Explosion | 25.69 | https://archive.org/details/GOLD_TAPE_33_Explosions_and_War |
| blast_away_b | G33-32-Distant Bomb Explosion | 15.4 | https://archive.org/details/GOLD_TAPE_33_Explosions_and_War |
| grenade_a | G33-03-Grenades Exploding | 7.9 | https://archive.org/details/GOLD_TAPE_33_Explosions_and_War |
| grenade_b | REAL/EXPLReal_Grenade explodes_CHS_USC | 0.03 | https://archive.org/details/SSE_Library_EXPLOSIONS |
| bazooka_a | ARTILLERY/GUNArtl_Bazooka shooting_CS_USC | 1.34 | https://archive.org/details/SSE_Library_GUNS |
| bazooka_b | ARTILLERY/GUNArtl_Bazooka shooting_CS_USC | 6.18 | https://archive.org/details/SSE_Library_GUNS |
| rocket | ROCKET/AERORckt_Small rocket launch_CS_USC | 0.03 | https://archive.org/details/SSE_Library_AIRCRAFT |
| flare_gun | MISC/GUNMisc-FLARE_Flare gun fires_CS_USC | 0.07 | https://archive.org/details/SSE_Library_GUNS |
| passing_a | IMPACT/BLLTImpt_Bullets flying overhead and hitting objects_CS_USC | 8.54 | https://archive.org/details/SSE_Library_BULLETS |
| metal_a | IMPACT/BLLTImpt_Shooting gallery; hitting metal targets_CS_USC | 2.82 | https://archive.org/details/SSE_Library_BULLETS |
| metal_b | IMPACT/BLLTImpt_Shooting gallery; hitting metal targets_CS_USC | 1.6 | https://archive.org/details/SSE_Library_BULLETS |
| metal_c | IMPACT/BLLTImpt_Shooting gallery; hitting metal targets_CS_USC | 25.67 | https://archive.org/details/SSE_Library_BULLETS |
| slide_door | R19-29-Banging, Open and Close Large Metal Door | 0.42 | https://archive.org/details/Red_Library_Impacts |
| car_door_a | G31-14-Car Door | 3.28 | https://archive.org/details/GOLD_TAPE_31_Doors |
| car_door_b | G31-14-Car Door | 7.13 | https://archive.org/details/GOLD_TAPE_31_Doors |
| wind | GENERAL/WIND_Jim Cook?s wind; bluster; prairie wind_CS_USC | 8 | https://archive.org/details/SSE_Library_WIND |

From Freesound, downloaded there by the project's owner, cut and changed (loops, pitch, loudness) by the same scripts:

| cuts | recording | author | page | licence |
|---|---|---|---|---|
| ak47_a, ak47_b, ak47_c | Rifle Gun Shot AK47 | felix.blume | https://freesound.org/s/136399/ | CC0 |
| m16_a, m16_b, m16_c | Real M16 (shot) | Carmelomike | https://freesound.org/s/255217/ | CC BY |
| m60_burst, m60_a, m60_b, m60_c, m60_last | Authentic M60 Firing | FranklinRook1984 | https://freesound.org/s/538302/ | CC0 |
| m2_a, m2_b, m2_c, m2_d | 50 Caliber MG | qubodup | https://freesound.org/s/183656/ | CC0 |
| mk46_a, mk46_b, mk46_c, mk46_d | Mk 46 30mm gun - automatic fire | qubodup | https://freesound.org/s/162259/ | CC0 |
| phalanx, phalanx_end | Navy MK 15 Phalanx CIWS Anti-Air Fast Burst | qubodup | https://freesound.org/s/163119/ | CC0 |
| m777 | M777 Howitzer 1 | Logicogonist | https://freesound.org/s/685279/ | CC0 |
| abrams_gun_a, abrams_gun_b | M1 Abrams Tank Engine and Shots | qubodup | https://freesound.org/s/169743/ | CC0 |
| hellfire | AGM-114 Hellfire Rocket Missile Launch | qubodup | https://freesound.org/s/162368/ | CC0 |
| bullet | Real Bullet Flyby Sound | qubodup | https://freesound.org/s/855248/ | CC0 |
| uh60_hover | blackhawk.wav | john.sipos | https://freesound.org/s/156678/ | CC0 |
| huey_hover, huey_start | UH-1 "Huey" Iroquois Helicopter | OroborosNZ | https://freesound.org/s/157722/ | CC BY |
| huey_slap | UH-1 helicopter.wav | Rmutt | https://freesound.org/s/156906/ | CC0 |
| chinook | Chinook rotor slap in high wind | surrey_film | https://freesound.org/s/84472/ | CC0 |
| hercules | Hercules C130 | Sandermotions | https://freesound.org/s/330816/ | CC0 |
| f15_takeoff | F-15TakeoffBinaural | daveincamas | https://freesound.org/s/199272/ | CC BY |
| abrams_turbine | Start-up Sound - U.S. Army M1A1 Tank - Gas Turbine Engine | adr1911 | https://freesound.org/s/542582/ | CC0 |
