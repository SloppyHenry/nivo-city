"""Track network: one connected graph instead of loose pieces.

The main station is a terminus with 6 tracks to the south. Three tracks each
merge via switches into one line:
- Talbahn West: from the track field southwest onto the Talbahn of the
  world map (railway bridge, Kronhöhe) up to the map edge.
- Talbahn Ost: east to the freight yard of Industrie Ost and on along
  the Talbahn of the world map up to the map edge.
Branches: three sidings in the freight yard (both ends on the line),
the harbor railway from Talbahn West to the quay tracks in the Velahafen.
Every track end lies on another track, at the buffer stop in the station or
at the quay, or beyond FAR_END (the line continues in the fog).
"""

HBF_Z = 352.0
HBF_X = (-24.5, -11.5, -6.5, 6.5, 11.5, 24.5)
FAN_Z = 640.0
HAFEN_X = -760.0


def _on(pts, x):
    """Point on the polyline [pts] at x (linear interpolation)."""
    for a, b in zip(pts, pts[1:]):
        if min(a[0], b[0]) <= x <= max(a[0], b[0]) and a[0] != b[0]:
            t = (x - a[0]) / (b[0] - a[0])
            return (x, a[1] + t * (b[1] - a[1]))
    raise ValueError(x)


def add(road, world, thin, bez):
    """[world]: points of the Talbahn (world map); [thin], [bez] from the template."""
    west_world = [p for p in world if p[0] < -691]
    west = [(-6.5, HBF_Z), (-6.5, FAN_Z)] + bez((-6.5, FAN_Z), (-6.5, 760), (-360, 760), west_world[0])[1:]
    west += thin(west_world)[1:]
    road("bahn", west, "Talbahn West")
    east_world = [p for p in world if p[0] > 1960][::-1]
    east = [(6.5, HBF_Z), (6.5, FAN_Z)] + bez((6.5, FAN_Z), (6.5, 760), (300, 700), (430, 450))[1:]
    east += bez((430, 450), (480, 330), (500, 258), (580, 240))[1:]
    east += [(1000, 184), (1500, 120), (1890, 72)] + thin(east_world)[1:]
    road("bahn", east, "Talbahn Ost")
    for gx in HBF_X:
        if abs(gx) == 6.5:
            continue
        mx = -6.5 if gx < 0 else 6.5
        road("bahn", [(gx, HBF_Z), (gx, 520)] + bez((gx, 520), (gx, 570), (mx, 570), (mx, 615))[1:], "Hbf Gleis")
    for k, off in enumerate((7, 13, 19)):
        a, b = _on(east, 800), _on(east, 1480)
        siding = [a, (880, _on(east, 880)[1] - off), (1420, _on(east, 1420)[1] - off), b]
        road("bahn", siding, f"Güterbahnhof Gleis {k + 1}")
    j = west_world[0]
    hafen = [j] + bez(j, (HAFEN_X, 600), (HAFEN_X, 450), (HAFEN_X, 300))[1:] + [(HAFEN_X, -64)]
    road("bahn", hafen, "Hafenbahn")
    road("bahn", [(HAFEN_X, -64), (-940, -64)], "Kranmole Gleis")
    road("bahn", [(HAFEN_X, 188), (-980, 188)], "Containerkai Gleis")
