"""Blackwater Station 2.0: Blackwater with an east wing, written once from the original.

Run from unstable/:  python tools/make_blackwater2.py
It reads scenes/facility/blackwater_station.tscn and writes scenes/facility/blackwater_station_2.tscn.
After that, the new scene is edited directly like any other (this script is how it was first made;
re-running it overwrites any edits made to the 2.0 scene since).

Coordinates: north is -Z, the pit floor is y = -3, hall floors y = 0. The original station spans
x -16..23 (the service tunnel and its annex end at x 23); the wing is x 23..44:
  hall 2 (floor 0) with a mezzanine on its east side (3.5 m up a stair along its west face, landing at its south end),
  hoist 2 from over the mezzanine to over the hall floor, motor 2 on the mezzanine, trolley 2;
  north of it a 10 m channel (floor -3) spanned by the flooded bridge (a DamagedCorridor) to the bay;
  south of it the switchgear basement (floor -3) by a ramp, joined to the annex by a doorway.
"""
import math, re

SRC = 'scenes/facility/blackwater_station.tscn'
DST = 'scenes/facility/blackwater_station_2.tscn'

s = open(SRC, encoding='utf-8').read()


def num(v):
    v = round(v, 5)
    return ('%d' % v) if v == int(v) else ('%g' % v)


def tf(rows=((1, 0, 0), (0, 1, 0), (0, 0, 1)), at=(0, 0, 0)):
    vals = [*rows[0], *rows[1], *rows[2], *at]
    return 'Transform3D(%s)' % ', '.join(num(v) for v in vals)


def box(name, at, size, mat, rows=None, collide=True, desc=None):
    out = '[node name="%s" type="CSGBox3D" parent="Geometry"]\n' % name
    out += 'transform = %s\n' % tf(rows or ((1, 0, 0), (0, 1, 0), (0, 0, 1)), at)
    if desc:
        out += 'editor_description = "%s"\n' % desc
    if collide:
        out += 'use_collision = true\n'
    out += 'size = Vector3(%s)\nmaterial = SubResource("%s")\n\n' % (', '.join(num(v) for v in size), mat)
    return out


def span(name, x0, x1, y0, y1, z0, z1, mat, **kw):
    """A box from corner to corner."""
    return box(name, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), mat, **kw)


def ramp_z(name, x, width, z_top, y_top, z_low, y_low, thick, mat, desc=None):
    """A sloping slab along Z, its top surface from (z_top, y_top) to (z_low, y_low)."""
    dz, dy = z_low - z_top, y_low - y_top
    length = math.hypot(dz, dy)
    c, si = abs(dz) / length, abs(dy) / length
    # Lower toward +Z: rows (1,0,0),(0,c,-s),(0,s,c). Lower toward -Z: flip the sign.
    sgn = 1 if (dz > 0) == (dy < 0) else -1
    rows = ((1, 0, 0), (0, c, -si * sgn), (0, si * sgn, c))
    mid = ((z_top + z_low) / 2, (y_top + y_low) / 2 - thick / 2 / c)
    return box(name, (x, mid[1], mid[0]), (width, thick, length), mat, rows=rows, desc=desc)


def ramp_x(name, z, width, x_low, y_low, x_top, y_top, thick, mat, desc=None):
    """A sloping slab along X rising toward +X."""
    dx, dy = x_top - x_low, y_top - y_low
    length = math.hypot(dx, dy)
    c, si = dx / length, dy / length
    rows = ((c, -si, 0), (si, c, 0), (0, 0, 1))
    return box(name, ((x_low + x_top) / 2, (y_low + y_top) / 2 - thick / 2 / c, z), (length, thick, width), mat, rows=rows, desc=desc)


def node(text):
    return text.strip('\n') + '\n\n'


def replace(old, new):
    global s
    assert old in s, old[:80]
    s = s.replace(old, new, 1)


def cut_node(name, parent):
    """Remove one node block (no children)."""
    global s
    head = '[node name="%s" type="CSGBox3D" parent="%s"]' % (name, parent)
    a = s.index(head)
    b = s.index('\n[', a + len(head))
    s = s[:a] + s[b + 1:]


# --- The root and the rules ------------------------------------------------------------------
replace('[node name="BlackwaterStation" type="Node3D"]', '[node name="BlackwaterStation2" type="Node3D"]')
replace('''editor_description = "LEVEL ROOT (Mission): BLACKWATER PUMPING STATION, prototype 01.''',
        '''editor_description = "LEVEL ROOT (Mission): BLACKWATER PUMPING STATION 2.0. The original station plus an east wing: G pump hall 2 (motor 2 on a mezzanine, hoist 2 lowers it to trolley 2), H the flooded bridge to the bay (a second damaged deck, its jack point down in the channel), J the switchgear basement (VFD 3; floods with the pit; a doorway into the tunnel annex). VFD 2 sits on a platform in the control room.''')
replace('''[node name="Contract" type="Node" parent="." node_paths=PackedStringArray("deposit", "departure", "corridor", "flood_zone")]''',
        '''[node name="Contract" type="Node" parent="." node_paths=PackedStringArray("deposit", "departure", "corridor", "flood_zone", "more_deposits", "more_corridors")]''')
replace('''CONTRACT: VFD power module · JACKPOT: pump motor · BONUS: pressure transmitters.''',
        '''CONTRACT: 2 of the 3 VFD power modules · JACKPOT: the pump motors · BONUS: pressure transmitters and spare-part crates.''')
replace('''flood_zone = NodePath("../Water/StationFlood")
briefing_text = "THE JOB
VFD module · control room
Pump motor · pit (hoist it up to the trolley)
Sensors · maintenance pit
Bring salvage to the green zone.
Start the truck to leave.
Wrench [1]: hold LMB on bolts"''', '''flood_zone = NodePath("../Water/StationFlood")
briefing_text = "THE JOB
VFD modules · control room, switchgear basement (2 of 3)
Pump motors · pit, pump hall 2 mezzanine
Sensors, spare-part crates
Bring salvage to a green zone.
Start the truck to leave.
Wrench [1]: hold LMB on bolts"
contract_needed = 2
contract_name = "VFD power modules"
jackpot_name = "pump motors"
bonus_name = "sensors and spare parts"
bonus_short = "salvage"
bonus_kinds = {
"Pressure transmitter": "sensors",
"Spare-part crate": "crates"
}
more_deposits = [NodePath("../Bay/DepositZone2")]
more_corridors = [NodePath("../FloodedBridge")]''')
replace('''editor_description = "15 min to station failure.''', '''editor_description = "20 min to station failure (a bigger station).''')
replace('collapse_time = 900', 'collapse_time = 1200')

# --- Geometry --------------------------------------------------------------------------------
cut_node('BayFenceEast', 'Geometry')
cut_node('AnnexEastWall', 'Geometry')
geo = ''
geo += span('BayGround2', 21, 46, -4, 0, -32, -18, 'Mat_yard', desc='The bay, east of the tunnel exit: the bridge comes out here, by the second deposit zone.')
geo += span('BayFenceNorth2', 22, 46, 0, 1.5, -30.2, -30.0, 'Mat_rack', collide=True)
geo += span('BayFenceEast2', 45.8, 46.0, 0, 1.5, -30.0, -18.5, 'Mat_rack')
# The wing's north wall, on the bay: only the bridge goes through.
geo += span('WingNorthWallWest', 21.3, 30.5, 0, 7, -18.5, -18.0, 'Mat_wall')
geo += span('WingNorthWallEast', 33.5, 44.5, 0, 7, -18.5, -18.0, 'Mat_wall')
geo += span('BridgeMouthLintel', 30.5, 33.5, 3.5, 7, -18.5, -18.0, 'Mat_wall')
geo += span('WingEastWall', 44.0, 44.5, -3.5, 9, -18.5, 16.5, 'Mat_wall')
# H: the channel under the flooded bridge.
geo += span('ChannelFloor', 29.5, 34.5, -4, -3, -18, -8, 'Mat_pit', desc='H: the channel the flooded bridge spans (floods with the pit). The bridge jack point is down here.')
geo += span('ChannelWallWest', 29.0, 29.5, -3.5, 5, -18.0, -8.5, 'Mat_wall')
geo += span('ChannelWallEast', 34.5, 35.0, -3.5, 5, -18.0, -8.5, 'Mat_wall')
geo += span('ChannelRoof', 29.0, 35.0, 5, 5.3, -18.0, -8.0, 'Mat_ceiling')
geo += ramp_z('ChannelStair', 29.95, 0.9, -8.0, 0.0, -14.0, -3.0, 0.3, 'Mat_plinth', desc='A narrow stair from hall 2 down into the channel, beside the bridge: carry a jack down to the jack point.')
# G: pump hall 2.
geo += span('Hall2Floor', 23.75, 44.0, -4, 0, -8, 4, 'Mat_floor', desc='G: pump hall 2. Motor 2 sits on the mezzanine to the east; hoist 2 lowers it to trolley 2 on this floor.')
geo += span('Hall2WestWall', 23.5, 24.0, 0, 9, -8.5, 4.5, 'Mat_wall')
geo += span('Hall2NorthWallWest', 24.0, 29.0, 0, 9, -8.5, -8.0, 'Mat_wall')
geo += span('Hall2NorthWallEast', 35.0, 44.0, 0, 9, -8.5, -8.0, 'Mat_wall')
geo += span('ChannelMouthLintel', 29.0, 35.0, 5.3, 9, -8.5, -8.0, 'Mat_wall')
geo += span('Hall2SouthWallWest', 24.0, 32.0, -3.5, 9, 4.0, 4.5, 'Mat_wall')
geo += span('Hall2SouthWallEast', 35.0, 44.0, -3.5, 9, 4.0, 4.5, 'Mat_wall')
geo += span('RampMouthLintel', 32.0, 35.0, 2.6, 9, 4.0, 4.5, 'Mat_wall')
geo += span('Hall2Roof', 23.5, 44.5, 9, 9.3, -8.5, 4.5, 'Mat_ceiling')
geo += span('Mezzanine', 38.5, 44.0, 0, 3.5, -8, 4, 'Mat_plinth', desc='The mezzanine, 3.5 m up: motor 2 on its pump base, the hoist 2 controls. A stair runs up its west face.')
geo += ramp_z('MezzanineStair', 37.9, 1.2, 4.0, 3.5, -6.5, 0.0, 0.3, 'Mat_plinth', desc='Up the mezzanine west face: it starts on the open floor at the north end and climbs south to the landing.')
geo += span('MezzRailNorth', 38.5, 38.65, 3.5, 4.6, -8.0, -2.5, 'Mat_rack')
geo += span('MezzRailSouth', 38.5, 38.65, 3.5, 4.6, 0.5, 2.6, 'Mat_rack')
geo += span('MezzGapStripe', 38.5, 39.0, 3.5, 3.52, -2.5, 0.5, 'Mat_hazard', collide=False)
geo += box('PumpBase2', (41.5, 3.8, -1), (1.8, 0.6, 1.4), 'Mat_plinth')
geo += box('PumpBase2Stripe', (41.5, 4.11, -1), (1.9, 0.02, 1.5), 'Mat_hazard', collide=False)
# J: the switchgear basement.
geo += span('BasementFloor', 23.15, 44.0, -4, -3, 4.0, 16.0, 'Mat_pit', desc='J: the switchgear basement, at pit level: it floods with the pit. VFD 3 is low on its south wall. Ramp up to hall 2; doorway west into the tunnel annex.')
geo += ramp_z('BasementRamp', 33.5, 3.0, 4.0, 0.0, 13.5, -3.0, 0.4, 'Mat_pit', desc='Hall 2 down into the basement: the trolley can go this way to the annex and the service tunnel.')
geo += span('BasementWestWall', 23.15, 23.65, -3.5, 2.9, 7.35, 16.5, 'Mat_wall')
geo += span('BasementSouthWall', 23.15, 44.5, -3.5, 2.9, 16.0, 16.5, 'Mat_wall')
geo += span('BasementCeiling', 23.15, 44.0, 2.6, 2.9, 4.5, 16.0, 'Mat_ceiling')
geo += span('AnnexEastWallNorth', 23.0, 23.3, -3.5, 3.5, 1.0, 4.5, 'Mat_wall', desc='The annex east wall, with a 2.5 m doorway into the switchgear basement.')
geo += span('AnnexEastWallSouth', 23.0, 23.3, -3.5, 3.5, 7.0, 7.5, 'Mat_wall')
geo += span('AnnexBasementLintel', 23.0, 23.3, 0.6, 3.5, 4.5, 7.0, 'Mat_wall')
# Cabinets: VFD 3 on the basement's south wall, VFD 2 on a platform in the control room.
geo += span('Cabinet3Back', 29.0, 31.0, -3.0, -0.8, 15.5, 16.0, 'Mat_cabinet')
geo += span('Cabinet3Shelf', 29.5, 30.5, -3.0, -2.2, 14.7, 15.5, 'Mat_cabinet')
geo += span('Cabinet3SideWest', 29.0, 29.5, -3.0, -0.8, 15.1, 15.7, 'Mat_cabinet')
geo += span('Cabinet3SideEast', 30.5, 31.0, -3.0, -0.8, 15.1, 15.7, 'Mat_cabinet')
geo += span('Cabinet3Top', 29.5, 30.5, -1.2, -0.8, 15.1, 15.7, 'Mat_cabinet')
geo += span('ControlPlatform', -7.5, -3.25, 0, 1.4, -8.5, -6.0, 'Mat_plinth', desc='A raised platform in the control room: VFD 2 in its cabinet. Carry it down the stair (it is fragile).')
geo += ramp_x('ControlPlatformStair', -6.55, 1.0, -11.5, 0.0, -7.5, 1.4, 0.3, 'Mat_plinth')
geo += span('Cabinet2Back', -3.75, -3.25, 1.4, 3.6, -8.25, -6.25, 'Mat_cabinet')
geo += span('Cabinet2Shelf', -4.55, -3.75, 1.4, 2.2, -7.75, -6.75, 'Mat_cabinet')
geo += span('Cabinet2SideNorth', -4.15, -3.55, 1.4, 3.6, -8.25, -7.75, 'Mat_cabinet')
geo += span('Cabinet2SideSouth', -4.15, -3.55, 1.4, 3.6, -6.75, -6.25, 'Mat_cabinet')
geo += span('Cabinet2Top', -4.15, -3.55, 3.2, 3.6, -7.75, -6.75, 'Mat_cabinet')
replace('[node name="SignHoistBooth" type="Label3D" parent="Geometry"]', geo + '[node name="SignHoistBooth" type="Label3D" parent="Geometry"]')

# --- Water: the wing's rooms flood with the station -------------------------------------------
replace('''[node name="WaterMain" type="Node" parent="Water"''', node('''
[node name="Hall2Water" parent="Water/StationFlood" instance=ExtResource("13_flood_")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 33.9, 0, -2)
size = Vector2(20.25, 12)

[node name="ChannelWater" parent="Water/StationFlood" instance=ExtResource("13_flood_")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 32, 0, -13)
size = Vector2(5, 10)

[node name="BasementWater" parent="Water/StationFlood" instance=ExtResource("13_flood_")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 33.6, 0, 10)
size = Vector2(20.85, 12)
''') + '[node name="WaterMain" type="Node" parent="Water"')

# --- Lights, ambience, rubble ----------------------------------------------------------------
lights = ''
for name, at, energy, rng in [('LampHall2West', (29, 8.3, -2), 1.8, 14), ('LampHall2Mezz', (40, 8.3, -3), 1.6, 12),
                              ('LampChannel', (32, 4.5, -13), 1.2, 9), ('LampBasement', (30, 2.2, 10), 1.3, 11),
                              ('LampBasementEast', (40, 2.2, 10), 1.1, 10)]:
    lights += node('''
[node name="%s" type="OmniLight3D" parent="Environment/Lights" groups=["facility_lights"]]
transform = %s
light_color = Color(1, 0.9, 0.75, 1)
light_energy = %s
shadow_enabled = true
omni_range = %s
''' % (name, tf(at=at), num(energy), num(rng)))
replace('[node name="Geometry" type="Node3D" parent="."]', lights + '[node name="Geometry" type="Node3D" parent="."]')
replace('[node name="PumpHall" type="Node3D" parent="."]', node('''
[node name="Hall2Hum" type="AudioStreamPlayer3D" parent="Ambience"]
script = ExtResource("snd_6")
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 34, 4, -2)
stream = ExtResource("snd_10")
constant_level = 1.0
full_db = -20.0
pitch_low = 0.95
pitch_high = 0.95
unit_size = 9.0
max_distance = 45.0
''') + '[node name="PumpHall" type="Node3D" parent="."]')
s = s.rstrip('\n')
rubble_add = node('''
[node name="Rubble7" parent="Rubble" instance=ExtResource("27_rubble")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 30, 8.75, -3)

[node name="Rubble8" parent="Rubble" instance=ExtResource("27_rubble")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 36, 8.75, 1)

[node name="Rubble9" parent="Rubble" instance=ExtResource("27_rubble")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 30, 2.35, 9)
''')

# --- The wing's machines and salvage ------------------------------------------------------------
wing = node('''
[node name="PumpHall2" type="Node3D" parent="."]
editor_description = "G: the second jackpot. Motor 2 sits on its pump base up on the mezzanine. Hook it there (someone on the mezzanine), haul it up clear of the railing, run it west and LOWER it onto trolley 2 on the hall floor, where someone unhooks it. Then out across the flooded bridge (jack it first) or down the ramp, through the basement and the annex, and up the service tunnel."

[node name="Hoist2" parent="PumpHall2" instance=ExtResource("15_overhe")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 36, 8.4, -1)
editor_description = "Hoist 2. Rail runs east-west (local +X = east): x = +5.5 is over motor 2 on the mezzanine, x = -5 over trolley 2 on the floor. The controls are on the mezzanine."
display_name = "Hoist 2"
flip_controls = true
rail_length = 14.0
max_length = 7.6
start_x = 0
start_length = 2

[node name="Rail" parent="PumpHall2/Hoist2"]
transform = Transform3D(1.0746, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0)

[node name="Flange" parent="PumpHall2/Hoist2"]
transform = Transform3D(1.0746, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.17, 0)

[node name="EndStopA" parent="PumpHall2/Hoist2"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -7.2, -0.1, 0)

[node name="EndStopB" parent="PumpHall2/Hoist2"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 7.2, -0.1, 0)

[node name="Pendant" parent="PumpHall2/Hoist2"]
transform = Transform3D(-1, 0, 0, 0, 1, 0, 0, 0, -1, 3.5, -4.9, -4.2)

[node name="PumpMotor2" parent="PumpHall2" instance=ExtResource("21_pump_m")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 41.5, 4.6, -1)

[node name="Motor2Mounting" parent="PumpHall2" node_paths=PackedStringArray("item") instance=ExtResource("16_mounti")]
transform = Transform3D(1, 0, 0, 0, 0, 1, 0, -1, 0, 41.5, 4.12, -1)
item = NodePath("../PumpMotor2")
display_name = "Motor hold-down bolts"
bolt_time = 1.5
bolt_spread = Vector2(0.6, 0.42)
bolt_depth = 0.1
bolt_scale = 1.6
bolt_aim_radius = 0.15

[node name="Trolley2" parent="PumpHall2" instance=ExtResource("24_trolle")]
transform = Transform3D(0, 0, -1, 0, 1, 0, 1, 0, 0, 31, 0.45, -1)

[node name="Crate1" parent="PumpHall2" instance=ExtResource("28_crate")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 26, 0.4, 2)
mass = 90.0
display_name = "Spare-part crate"
value = 300

[node name="Crate2" parent="PumpHall2" instance=ExtResource("28_crate")]
transform = Transform3D(0.9, 0, 0.43589, 0, 1, 0, -0.43589, 0, 0.9, 26.2, 0.4, -6)
mass = 90.0
display_name = "Spare-part crate"
value = 300

[node name="FloodedBridge" parent="." instance=ExtResource("18_damage")]
transform = Transform3D(0, 0, 1, 0, 1, 0, -1, 0, 0, 32, 0, -13)
editor_description = "H: the flooded bridge, from hall 2 north to the bay over the channel. A second damaged deck: about 280 kg, or 800 with a support jack at its JackPoint down in the channel (the narrow stair beside it)."
display_name = "Flooded bridge"

[node name="Basement" type="Node3D" parent="."]
editor_description = "J: the switchgear basement, at pit level, so it floods early. VFD 3 is bolted low on the south wall: get it up the ramp before the water reaches it."

[node name="VfdModule3" parent="Basement" instance=ExtResource("22_vfd_mo")]
transform = Transform3D(0, 0, 1, 0, 1, 0, -1, 0, 0, 30, -1.9, 15)

[node name="Vfd3Mounting" parent="Basement" node_paths=PackedStringArray("item") instance=ExtResource("16_mounti")]
transform = Transform3D(-1, 0, 0, 0, 1, 0, 0, 0, -1, 30, -1.9, 14.75)
item = NodePath("../VfdModule3")
display_name = "Cabinet bolts"
bolt_time = 1
bolt_spread = Vector2(0.33, 0.24)
bolt_aim_radius = 0.12

[node name="Transmitter5" parent="Basement" instance=ExtResource("23_pressu")]
transform = Transform3D(0, 0, -1, 0, 1, 0, 1, 0, 0, 43.85, -2, 12)

[node name="Transmitter5Mounting" parent="Basement" node_paths=PackedStringArray("item") instance=ExtResource("16_mounti")]
transform = Transform3D(0, 0, -1, 0, 1, 0, 1, 0, 0, 43.85, -2, 12)
item = NodePath("../Transmitter5")
display_name = "Sensor clamp"
bolt_time = 0.4
bolt_spread = Vector2(0.08, 0.12)
bolt_depth = 0.1
bolt_scale = 0.6
bolt_aim_radius = 0.07

[node name="Transmitter6" parent="Basement" instance=ExtResource("23_pressu")]
transform = Transform3D(0, 0, -1, 0, 1, 0, 1, 0, 0, 34.35, -2, -11)

[node name="Transmitter6Mounting" parent="Basement" node_paths=PackedStringArray("item") instance=ExtResource("16_mounti")]
transform = Transform3D(0, 0, -1, 0, 1, 0, 1, 0, 0, 34.35, -2, -11)
item = NodePath("../Transmitter6")
display_name = "Sensor clamp"
bolt_time = 0.4
bolt_spread = Vector2(0.08, 0.12)
bolt_depth = 0.1
bolt_scale = 0.6
bolt_aim_radius = 0.07
''')
replace('[node name="Pit" type="Node3D" parent="."]', wing + '[node name="Pit" type="Node3D" parent="."]')

# VFD 2 in the control room, on its platform (facing west, out of the cabinet).
replace('[node name="HallDoor" parent="ControlRoom" instance=ExtResource("26_swing_")]', node('''
[node name="VfdModule2" parent="ControlRoom" instance=ExtResource("22_vfd_mo")]
transform = Transform3D(-1, 0, 0, 0, 1, 0, 0, 0, -1, -4.25, 2.5, -7.25)

[node name="Vfd2Mounting" parent="ControlRoom" node_paths=PackedStringArray("item") instance=ExtResource("16_mounti")]
transform = Transform3D(0, 0, -1, 0, 1, 0, 1, 0, 0, -4.5, 2.5, -7.25)
item = NodePath("../VfdModule2")
display_name = "Cabinet bolts"
bolt_time = 1
bolt_spread = Vector2(0.33, 0.24)
bolt_aim_radius = 0.12
''') + '[node name="HallDoor" parent="ControlRoom" instance=ExtResource("26_swing_")]')

# The bay: a second deposit zone by the bridge, a third jack, and a yard that covers it all.
replace('[node name="Truck" parent="Bay" instance=ExtResource("20_truck")]', node('''
[node name="DepositZone2" parent="Bay" node_paths=PackedStringArray("truck_bed") instance=ExtResource("19_deposi")]
transform = Transform3D(0, 0, 1, 0, 1, 0, -1, 0, 0, 32, 0, -23)
truck_bed = NodePath("../Truck/TruckBed")
''') + '[node name="Truck" parent="Bay" instance=ExtResource("20_truck")]')
replace('''yard_offset = Vector3(-6.5, 0, 2.5)
yard_size = Vector3(37, 8, 12)''', '''yard_offset = Vector3(5.5, 0, 2.5)
yard_size = Vector3(61, 8, 12)''')
replace('[node name="Rubble" type="Node3D" parent="."]', node('''
[node name="SupportJack3" parent="Bay" instance=ExtResource("25_suppor")]
transform = Transform3D(1, 0, 0, 0, 0, -1, 0, 1, 0, 37, 0.5, -20.9)
''') + '[node name="Rubble" type="Node3D" parent="."]')
replace('[editable path="PumpHall/OverheadHoist"]', '[editable path="PumpHall/OverheadHoist"]\n[editable path="PumpHall2/Hoist2"]')
# Rubble goes at the end of the node list (before the connections).
replace('\n[connection signal="phase_changed"', '\n' + rubble_add + '[connection signal="phase_changed"')

# The scene's resource count doesn't change: no new ext/sub resources.
open(DST, 'w', encoding='utf-8', newline='\n').write(s.rstrip('\n') + '\n')
print('wrote', DST)
