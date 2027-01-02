# Fulda Gap map data

`fetch.py <folder>` downloads the real-world data; `build_map.py <folder>` turns it into what the
game reads: `data/germany/fulda.bin` (ground, land cover, roads, rivers, buildings, trees, one
compressed blob per 768 m section), `data/germany/fulda.json` (place names, main roads, border) and
`textures/germany/ground.webp` (the land seen from the air, 6 m a pixel).

Needs `pip install numpy scipy pillow shapely pyarrow zstandard`.

World coordinates: metres, +X east, +Z south, (0, 0) = the main pad of Sickels Army Airfield, Fulda.
Real scale. The map runs from (-6144, -27648) to (30720, 9216).

Sources: Overture Maps (OpenStreetMap contributors, ODbL; land cover from ESA WorldCover, CC BY 4.0)
and the AWS Terrain Tiles (see models/licenses/germany_map_data.txt).

What is invented or changed on purpose: the A7 is straightened a little (up to 30 m) for the 1.6 km
highway strip; the 1996+ housing on the old airfield is removed; the A66 (built later) is left out;
the airfield's buildings are placed by reasoning (only the tower's and the old runway's place and
length are known); its runway is 1,800 m instead of the real 600 m, so that jets have room; the Soviet
airfield near Oechsen (2,000 m) is invented; through roads are led round both, and the woods under their
approaches are meadow; field colours are random. `AIRFIELDS` in build_map.py and in
scripts/world/germany_layout.gd must agree.

Close-up detail: `python3 tools/germany/surfaces.py` makes textures/germany/surface.png (asphalt, cracks, gravel) and turf.png
(grass, soil, straw); import afterwards. `road_gaps.gd` measures how far the drawn roads lie from the drawn ground.

Winter: `python3 tools/germany/bare_tree.py` makes textures/germany/bare_tree.png, the bare broadleaf tree. Pictures of the map in
another weather: `WEATHER=winter` (or snow, blizzard) before the command in tools/germany_screenshots.gd.

What the enemy's eyes know of the land's colours (`scripts/ai/sight.gd`): `data/germany/colours.bin` is ground.webp made small, 36 m a pixel.
After a new ground.webp: `python3 -c "from PIL import Image; Image.open('textures/germany/ground.webp').convert('RGB').resize((1024, 1024), Image.BOX).save('data/germany/colours.bin', 'WEBP', quality=88)"`.
